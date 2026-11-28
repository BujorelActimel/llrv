package main

// Emit test program (checkpoint 2 of docs/codegen-roadmap.md). Builds
// physical MIR by hand, emits it with rv64.emit_function, and writes for
// each object both our .o and the MIR printed as assembly (.s), so
// tools/emittest can assemble the .s with llvm-mc and compare the objects:
//
//   emit.o / emit.s   li for ~1300 values (edge cases, powers of two,
//                     masks, random), every branch kind forward and
//                     backward, jal, j (taken and fallthrough), every
//                     encoder format, la with addend, calls, indirect calls
//   run.o / run.s     a program to link and run under qemu: a loop, an
//                     indirect call, a direct call to a local function
//                     defined later (resolved by emit_finish), FP moves,
//                     puts; prints "emit ok" and exits with 113
//
// emit.o also references functions defined later and global functions of
// the same object, through la and call, to check that emit_finish resolves
// exactly the references the assembler resolves, and has branches beyond
// +/-4 KiB (relaxed to the medium form, as llvm-mc does).
//
//   far.o             branches and jumps beyond +/-1 MiB (far form). llvm-mc
//                     cannot assemble those, so it is not compared; it is
//                     linked into run and executed (a wrong target hits
//                     ebreak). run's exit status becomes 115.
//
// Usage: emit_gen <out-dir>

import "core:fmt"
import "core:math/rand"
import "core:os"
import "core:strings"

import "../../src/obj"
import rv64 "../../src/target/rv64"

Module :: struct {
	o:     obj.Object,
	text:  obj.Section_Id,
	funcs: [dynamic]^rv64.MFunction,
	extra: strings.Builder, // assembly for data, appended to the .s
}

new_module :: proc(file_name: string) -> ^Module {
	m := new(Module)
	m.o.file_name = file_name
	m.text = obj.add_section(&m.o, ".text", .Text, 4)
	m.extra = strings.builder_make()
	return m
}

new_func :: proc(m: ^Module, name: string, bind: obj.Bind) -> ^rv64.MFunction {
	f := new(rv64.MFunction)
	f.name = name
	f.id = u32(len(m.funcs))
	f.sym = obj.add_symbol(&m.o, name, obj.UNDEF, bind = bind, kind = .Func)
	append(&m.funcs, f)
	return f
}

// Emits every function and writes <dir>/<name>.o and <dir>/<name>.s.
finish :: proc(m: ^Module, dir, name: string) {
	e := rv64.Emitter{o = &m.o, text = m.text}
	for f in m.funcs {
		rv64.emit_function(&e, f)
	}
	rv64.emit_finish(&e)
	sb := strings.builder_make()
	fmt.sbprintf(&sb, "\t.file\t\"%s\"\n", m.o.file_name)
	rv64.write_asm_module(&sb, &m.o, m.funcs[:])
	strings.write_string(&sb, strings.to_string(m.extra))
	write(fmt.tprintf("%s/%s.s", dir, name), transmute([]u8)strings.to_string(sb))
	write(fmt.tprintf("%s/%s.o", dir, name), obj.write(&m.o))
}

write :: proc(path: string, data: []u8) {
	if err := os.write_entire_file(path, data); err != nil {
		fmt.eprintfln("emit_gen: cannot write '%s': %v", path, err)
		os.exit(1)
	}
}

// --- emit.o ---

li_values :: proc() -> []i64 {
	vals: [dynamic]i64
	edges := []i64{
		0, 1, -1, 2, 42, -42, 2047, 2048, -2048, -2049, 4095, 4096, -4096,
		0x7ff, 0x800, 0xfff, 0x1000, 0x1001, 0x12345, 0x12345678,
		0x7ffff7ff, 0x7ffff800, 0x7fffffff, 0x80000000, -0x80000000, -0x80000001,
		0xffffffff, 0x100000000, 0x100000001, 0xffffffffff, 0xffffffffffff,
		0x123456789, -0x123456789, 0x123456789abcdef0, -0x123456789abcdef0,
		max(i64), min(i64), min(i64) + 1, max(i64) - 1,
		0x5555555555555555, i64(-0x5555555555555556), 0x0f0f0f0f0f0f0f0f,
		0x00ff00ff00ff00ff, 0x0000ffff0000ffff, 0x8000000000000001 - 0x10000000000000000,
		0x7ff0000000000000, 0x4045000000000000, 0x3ff0000000000000, i64(-0x10000000000000), // doubles
		0x800, 0xfffff800, 0x7ffffffff800, 1 << 44 | 0x800,
	}
	append(&vals, ..edges)
	for k in uint(0) ..< 64 {
		p := i64(u64(1) << k)
		append(&vals, p, p - 1, -p, p + 1, p | 0x800, i64(u64(p) - 0x801))
	}
	state := rand.create(7)
	context.random_generator = rand.default_random_generator(&state)
	for _ in 0 ..< 300 {
		append(&vals, i64(rand.uint64())) // any 64-bit value
	}
	for _ in 0 ..< 200 {
		append(&vals, i64(i32(rand.uint32()))) // 32-bit
	}
	for _ in 0 ..< 200 {
		small := i64(rand.int63_max(1 << 20)) - (1 << 19)
		append(&vals, small << uint(rand.int63_max(44))) // shifted small value
	}
	for _ in 0 ..< 150 {
		lo := uint(rand.int63_max(63))
		hi := lo + 1 + uint(rand.int63_max(i64(64 - lo - 1) + 1))
		mask := (u64(1) << (hi - lo) - 1) if hi - lo < 64 else max(u64)
		append(&vals, i64(mask << lo)) // contiguous run of ones
	}
	return vals[:]
}

build_li :: proc(m: ^Module) {
	f := new_func(m, "li_values", .Global)
	b := rv64.new_block(f)
	rv64.begin_block(f, b)
	regs := []rv64.Reg{rv64.A0, rv64.T0, rv64.S11, rv64.T6}
	for v, i in li_values() {
		rv64.push(f, rv64.mk_li(regs[i % len(regs)], v))
	}
	rv64.push(f, rv64.mk_ret())
}

build_branches :: proc(m: ^Module) {
	f := new_func(m, "branches", .Global)
	b0 := rv64.new_block(f)
	b1 := rv64.new_block(f)
	b2 := rv64.new_block(f)
	b3 := rv64.new_block(f)
	b4 := rv64.new_block(f)

	rv64.begin_block(f, b0)
	rv64.push(f, rv64.mk_branch(.Beq, rv64.A0, rv64.A1, b2))  // forward, skipping a block
	rv64.push(f, rv64.mk_branch(.Bne, rv64.A0, rv64.ZERO, b4))
	rv64.push(f, rv64.mk_j(b1))                     // fallthrough: dropped
	rv64.begin_block(f, b1)
	rv64.push(f, rv64.mk_branch(.Blt, rv64.A0, rv64.A1, b1))  // to itself
	rv64.push(f, rv64.mk_branch(.Bge, rv64.T0, rv64.T1, b0))  // backward
	rv64.push(f, rv64.mk_jal(rv64.RA, b3))
	rv64.push(f, rv64.mk_j(b3))                     // taken jump (b3 is not next)
	rv64.begin_block(f, b2)
	rv64.push(f, rv64.mk_branch(.Bltu, rv64.S0, rv64.S1, b0))
	rv64.push(f, rv64.mk_branch(.Bgeu, rv64.A7, rv64.T6, b4))
	rv64.push(f, rv64.mk_i(.Addi, rv64.A0, rv64.A0, 1))
	rv64.begin_block(f, b3)
	rv64.push(f, rv64.mk_j(b1))                     // backward j
	rv64.begin_block(f, b4)
	rv64.push(f, rv64.mk_ret(rv64.RET_A0))
}

build_formats :: proc(m: ^Module) {
	msg := obj.add_symbol(&m.o, "external_data", obj.UNDEF, bind = .Global)
	puts := obj.add_symbol(&m.o, "puts", obj.UNDEF, bind = .Global)
	f := new_func(m, "formats", .Local)
	b := rv64.new_block(f)
	rv64.begin_block(f, b)
	rv64.push(f, rv64.mk_r(.Add, rv64.A0, rv64.A1, rv64.A2))
	rv64.push(f, rv64.mk_r(.Subw, rv64.T0, rv64.T1, rv64.T2))
	rv64.push(f, rv64.mk_r(.Mulhu, rv64.S2, rv64.S11, rv64.T3))
	rv64.push(f, rv64.mk_r(.Remuw, rv64.A5, rv64.A6, rv64.A7))
	rv64.push(f, rv64.mk_r(.Fadd_D, rv64.FA0, rv64.FA0 + 1, rv64.FS0, rv64.RM_RNE))
	rv64.push(f, rv64.mk_r(.Fdiv_S, rv64.FT0, rv64.FT1, rv64.FT2, rv64.RM_DYN))
	rv64.push(f, rv64.mk_r1(.Fsqrt_D, rv64.FS2, rv64.FT11, rv64.RM_RUP))
	rv64.push(f, rv64.mk_r1(.Fcvt_W_D, rv64.A0, rv64.FA0, rv64.RM_RTZ))
	rv64.push(f, rv64.mk_r1(.Fcvt_D_L, rv64.FA0, rv64.A0, rv64.RM_RNE))
	rv64.push(f, rv64.mk_r1(.Fmv_X_D, rv64.T0, rv64.FT0))
	rv64.push(f, rv64.mk_r1(.Fmv_D_X, rv64.FT0, rv64.T0))
	rv64.push(f, rv64.mk_r(.Feq_D, rv64.A0, rv64.FA0, rv64.FT11))
	rv64.push(f, rv64.mk_r(.Fsgnjn_D, rv64.FA0, FA1, FA1))
	rv64.push(f, rv64.mk_i(.Addi, rv64.SP, rv64.SP, -2048))
	rv64.push(f, rv64.mk_i(.Sltiu, rv64.A0, rv64.A1, 2047))
	rv64.push(f, rv64.mk_i(.Ld, rv64.RA, rv64.SP, 2040))
	rv64.push(f, rv64.mk_i(.Lbu, rv64.A0, rv64.A1, -1))
	rv64.push(f, rv64.mk_i(.Fld, rv64.FS2, rv64.S0, -8))
	rv64.push(f, rv64.mk_i(.Flw, rv64.FT0 + 3, rv64.A0, 4))
	rv64.push(f, rv64.mk_i(.Slli, rv64.A0, rv64.A0, 63))
	rv64.push(f, rv64.mk_i(.Srai, rv64.A0, rv64.A0, 1))
	rv64.push(f, rv64.mk_i(.Sraiw, rv64.A0, rv64.A0, 31))
	rv64.push(f, rv64.mk_store(.Sd, rv64.RA, rv64.SP, 8))
	rv64.push(f, rv64.mk_store(.Sb, rv64.A0, rv64.A1, -2048))
	rv64.push(f, rv64.mk_store(.Fsd, rv64.FA0, rv64.SP, 16))
	rv64.push(f, rv64.mk_store(.Fsw, rv64.FT1, rv64.A7, -4))
	rv64.push(f, rv64.mk_lui(rv64.T3, 0xfffff))
	rv64.push(f, rv64.mk_la(rv64.A0, msg))
	rv64.push(f, rv64.mk_la(rv64.A1, msg, 16))
	rv64.push(f, rv64.mk_la(rv64.A2, msg, -8))
	rv64.push(f, rv64.mk_call(f, puts, {args = rv64.reg_set_of(rv64.A0), results = rv64.RET_A0}))
	rv64.push(f, rv64.mk_call_ind(f, rv64.T1, {}))
	rv64.push(f, rv64.mk_mv(rv64.S0, rv64.A0))
	rv64.push(f, rv64.mk_mv(rv64.FS0, rv64.FA0))
	rv64.push(f, rv64.mk_fixed(.Ebreak))
	local_later := obj.add_symbol(&m.o, "local_later", obj.UNDEF, kind = .Func)
	push_refs(f, local_later, m)
	rv64.push(f, rv64.mk_i(.Jalr, rv64.ZERO, rv64.RA, 0))
}

FA1 :: rv64.FA0 + 1

// References from `formats` to functions of the same object: a local one
// defined later (resolved, no relocation) and global ones defined earlier
// (relocations kept). Then defines local_later.
push_refs :: proc(f: ^rv64.MFunction, local_later: obj.Symbol_Id, m: ^Module) {
	li_sym := m.funcs[0].sym // li_values, global, defined earlier
	br_sym := m.funcs[1].sym // branches, global
	rv64.push(f, rv64.mk_la(rv64.T0, local_later))
	rv64.push(f, rv64.mk_la(rv64.T1, local_later, 4))
	rv64.push(f, rv64.mk_call(f, local_later, {}))
	rv64.push(f, rv64.mk_la(rv64.T2, li_sym))
	rv64.push(f, rv64.mk_call(f, br_sym, {}))

	g := new(rv64.MFunction)
	g.name = "local_later"
	g.id = u32(len(m.funcs))
	g.sym = local_later
	append(&m.funcs, g)
	b := rv64.new_block(g)
	rv64.begin_block(g, b)
	rv64.push(g, rv64.mk_ret())
}

// --- run.o: main prints "emit ok" and exits with 104 ---

build_run :: proc(m: ^Module) {
	puts := obj.add_symbol(&m.o, "puts", obj.UNDEF, bind = .Global)

	// msg in .rodata, written by hand (data emission is checkpoint 3)
	rodata := obj.add_section(&m.o, ".rodata", .Rodata, 1)
	text := "emit ok"
	at := obj.append_bytes(&m.o, rodata, transmute([]u8)text)
	obj.append_bytes(&m.o, rodata, {0})
	msg := obj.add_symbol(&m.o, "msg", rodata, at, u64(len(text) + 1), kind = .Object)
	fmt.sbprintf(&m.extra, "\t.section\t.rodata\n\t.type\tmsg,@object\nmsg:\n\t.asciz\t\"%s\"\n\t.size\tmsg, %d\n", text, len(text) + 1)

	// seven: returns 7 (called indirectly)
	seven := new_func(m, "seven", .Local)
	sb := rv64.new_block(seven)
	rv64.begin_block(seven, sb)
	rv64.push(seven, rv64.mk_li(rv64.A0, 7))
	rv64.push(seven, rv64.mk_ret(rv64.RET_A0))

	f := new_func(m, "main", .Global)
	entry := rv64.new_block(f)
	loop := rv64.new_block(f)
	after := rv64.new_block(f)
	bad := rv64.new_block(f)
	good := rv64.new_block(f)
	exit := rv64.new_block(f)

	rv64.begin_block(f, entry)
	rv64.push(f, rv64.mk_i(.Addi, rv64.SP, rv64.SP, -16))
	rv64.push(f, rv64.mk_store(.Sd, rv64.RA, rv64.SP, 8))
	rv64.push(f, rv64.mk_store(.Sd, rv64.S0, rv64.SP, 0))
	rv64.push(f, rv64.mk_li(rv64.S0, 0)) // sum
	rv64.push(f, rv64.mk_li(rv64.T0, 10)) // i
	rv64.push(f, rv64.mk_j(loop)) // fallthrough

	rv64.begin_block(f, loop) // sum = 10 + 9 + ... + 1 = 55
	rv64.push(f, rv64.mk_r(.Add, rv64.S0, rv64.S0, rv64.T0))
	rv64.push(f, rv64.mk_i(.Addi, rv64.T0, rv64.T0, -1))
	rv64.push(f, rv64.mk_branch(.Bne, rv64.T0, rv64.ZERO, loop))

	rv64.begin_block(f, after)
	rv64.push(f, rv64.mk_la(rv64.T2, seven.sym))
	rv64.push(f, rv64.mk_call_ind(f, rv64.T2, {results = rv64.RET_A0})) // a0 = 7
	rv64.push(f, rv64.mk_r(.Add, rv64.S0, rv64.S0, rv64.A0)) // 62
	rv64.push(f, rv64.mk_li(rv64.T3, 0x4045000000000000)) // 42.0
	rv64.push(f, rv64.mk_r1(.Fmv_D_X, rv64.FT0, rv64.T3))
	rv64.push(f, rv64.mk_mv(rv64.FT0 + 1, rv64.FT0))
	rv64.push(f, rv64.mk_r1(.Fcvt_L_D, rv64.T4, rv64.FT0 + 1, rv64.RM_RTZ)) // 42
	rv64.push(f, rv64.mk_r(.Add, rv64.S0, rv64.S0, rv64.T4)) // 104
	nine := obj.add_symbol(&m.o, "nine", obj.UNDEF, kind = .Func) // defined after main
	rv64.push(f, rv64.mk_call(f, nine, {results = rv64.RET_A0}))
	rv64.push(f, rv64.mk_r(.Add, rv64.S0, rv64.S0, rv64.A0)) // 113
	far := obj.add_symbol(&m.o, "far", obj.UNDEF, bind = .Global) // far.o
	rv64.push(f, rv64.mk_call(f, far, {results = rv64.RET_A0}))
	rv64.push(f, rv64.mk_r(.Add, rv64.S0, rv64.S0, rv64.A0)) // 115
	rv64.push(f, rv64.mk_la(rv64.A0, msg))
	rv64.push(f, rv64.mk_call(f, puts, {args = rv64.reg_set_of(rv64.A0), results = rv64.RET_A0}))
	rv64.push(f, rv64.mk_li(rv64.T1, 115))
	rv64.push(f, rv64.mk_branch(.Beq, rv64.S0, rv64.T1, good)) // forward over `bad`

	rv64.begin_block(f, bad)
	rv64.push(f, rv64.mk_li(rv64.A0, 1))
	rv64.push(f, rv64.mk_j(exit))

	rv64.begin_block(f, good)
	rv64.push(f, rv64.mk_mv(rv64.A0, rv64.S0))

	rv64.begin_block(f, exit)
	rv64.push(f, rv64.mk_i(.Ld, rv64.S0, rv64.SP, 0))
	rv64.push(f, rv64.mk_i(.Ld, rv64.RA, rv64.SP, 8))
	rv64.push(f, rv64.mk_i(.Addi, rv64.SP, rv64.SP, 16))
	rv64.push(f, rv64.mk_ret(rv64.RET_A0))

	n := new(rv64.MFunction)
	n.name = "nine"
	n.id = u32(len(m.funcs))
	n.sym = nine
	append(&m.funcs, n)
	nb := rv64.new_block(n)
	rv64.begin_block(n, nb)
	rv64.push(n, rv64.mk_li(rv64.A0, 9))
	rv64.push(n, rv64.mk_ret(rv64.RET_A0))
}

main :: proc() {
	if len(os.args) != 2 {
		fmt.eprintln("usage: emit_gen <out-dir>")
		os.exit(2)
	}
	dir := os.args[1]

	m := new_module("emit.s")
	build_li(m)
	build_branches(m)
	build_formats(m)
	build_relax(m)
	finish(m, dir, "emit")

	fm := new_module("far.s")
	build_far(fm)
	finish(fm, dir, "far")

	r := new_module("run.s")
	build_run(r)
	finish(r, dir, "run")
}

// Branches over about 6 KiB in both directions: medium form.
build_relax :: proc(m: ^Module) {
	f := new_func(m, "relax", .Global)
	b0 := rv64.new_block(f)
	b1 := rv64.new_block(f)
	b2 := rv64.new_block(f)
	b3 := rv64.new_block(f)
	rv64.begin_block(f, b0)
	rv64.push(f, rv64.mk_branch(.Bne, rv64.A0, rv64.ZERO, b2)) // forward over b1
	rv64.begin_block(f, b1)
	for _ in 0 ..< 1500 {
		rv64.push(f, rv64.mk_i(.Addi, rv64.T0, rv64.T0, 1))
	}
	rv64.push(f, rv64.mk_j(b3))
	rv64.begin_block(f, b2)
	rv64.push(f, rv64.mk_branch(.Bltu, rv64.A0, rv64.A1, b1)) // backward over b1
	rv64.push(f, rv64.mk_branch(.Bge, rv64.A0, rv64.A1, b0)) // further back
	rv64.begin_block(f, b3)
	rv64.push(f, rv64.mk_ret())
}

// far() returns 2 after jumping across 1 MiB blocks of ebreak:
//   b0: t1 = 0; branch (always taken) forward over b1        far cond fwd
//   b2: t1 += 1; if t1 < 2 goto b4 (over b3), else goto b6    far cond fwd, far j fwd
//   b4: goto b2 (back over b3)                                 far j back
//   b6: return t1
build_far :: proc(m: ^Module) {
	f := new_func(m, "far", .Global)
	b := [7]u32{}
	for &x in b {
		x = rv64.new_block(f)
	}
	filler :: proc(f: ^rv64.MFunction) {
		for _ in 0 ..< 270_000 {
			rv64.push(f, rv64.mk_fixed(.Ebreak))
		}
	}
	rv64.begin_block(f, b[0])
	rv64.push(f, rv64.mk_li(rv64.T1, 0))
	rv64.push(f, rv64.mk_li(rv64.T0, 1))
	rv64.push(f, rv64.mk_branch(.Bne, rv64.T0, rv64.ZERO, b[2]))
	rv64.begin_block(f, b[1])
	filler(f)
	rv64.begin_block(f, b[2])
	rv64.push(f, rv64.mk_i(.Addi, rv64.T1, rv64.T1, 1))
	rv64.push(f, rv64.mk_li(rv64.T2, 2))
	rv64.push(f, rv64.mk_branch(.Blt, rv64.T1, rv64.T2, b[4]))
	rv64.push(f, rv64.mk_j(b[6]))
	rv64.begin_block(f, b[3])
	filler(f)
	rv64.begin_block(f, b[4])
	rv64.push(f, rv64.mk_j(b[2]))
	rv64.begin_block(f, b[5])
	filler(f)
	rv64.begin_block(f, b[6])
	rv64.push(f, rv64.mk_mv(rv64.A0, rv64.T1))
	rv64.push(f, rv64.mk_ret(rv64.RET_A0))
}
