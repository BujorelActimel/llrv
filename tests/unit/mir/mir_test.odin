package mir_test

// MIR data structures and printer (checkpoint 1 of docs/codegen-roadmap.md).
// Run with `make test-unit`, or:
//
//   odin test tests/unit/mir -out:build/mir_test
//
// formats.s is the golden output of the all-formats function. It uses only
// physical registers, so it is also valid assembly; check that llvm-mc
// accepts it with:
//
//   llvm-mc -triple=riscv64 -mattr=+m,+d -filetype=obj tests/unit/mir/formats.s -o /dev/null

import "core:strings"
import "core:testing"

import "../../../src/obj"
import rv64 "../../../src/target/rv64"

FORMATS_GOLDEN :: #load("formats.s", string)

@(test)
ret42 :: proc(t: ^testing.T) {
	f := rv64.MFunction{name = "main"}
	defer destroy(&f)
	b := rv64.new_block(&f)
	rv64.begin_block(&f, b)
	rv64.push(&f, rv64.mk_li(rv64.A0, 42))
	rv64.push(&f, rv64.mk_ret(rv64.RET_A0))

	got := rv64.print_function(&f, nil, context.temp_allocator)
	want := "main:\n.LBB0_0:\n\tli\ta0, 42\n\tret\t# live: a0\n"
	testing.expect_value(t, got, want)
}

// A countdown loop on virtual registers:
//   v0 = 10; do { v0 -= 1 } while (v0 != 0); return v0
@(test)
vreg_loop :: proc(t: ^testing.T) {
	f := rv64.MFunction{name = "loop", id = 3}
	defer destroy(&f)
	entry := rv64.new_block(&f)
	body := rv64.new_block(&f)
	exit := rv64.new_block(&f)
	v0 := rv64.new_vreg(&f, .Int)
	fv := rv64.new_vreg(&f, .Fp)

	rv64.begin_block(&f, entry)
	rv64.push(&f, rv64.mk_li(v0, 10))
	rv64.push(&f, rv64.mk_r1(.Fcvt_D_L, fv, v0, rv64.RM_RNE))
	rv64.push(&f, rv64.mk_j(body))
	rv64.begin_block(&f, body)
	rv64.push(&f, rv64.mk_i(.Addi, v0, v0, -1))
	rv64.push(&f, rv64.mk_branch(.Bne, v0, rv64.ZERO, body))
	rv64.begin_block(&f, exit)
	rv64.push(&f, rv64.mk_mv(rv64.A0, v0))
	rv64.push(&f, rv64.mk_ret(rv64.RET_A0))

	got := rv64.print_function(&f, nil, context.temp_allocator)
	want := `loop:
.LBB3_0:
	li	v0, 10
	fcvt.d.l	fv1, v0, rne
	# fallthrough to .LBB3_1
.LBB3_1:
	addi	v0, v0, -1
	bne	v0, zero, .LBB3_1
.LBB3_2:
	mv	a0, v0
	ret	# live: a0
`
	testing.expect_value(t, got, want)
	testing.expect_value(t, rv64.reg_class(&f, fv), rv64.Reg_Class.Fp)
	testing.expect(t, rv64.is_virtual(v0) && !rv64.is_virtual(rv64.A0) && !rv64.is_virtual(rv64.NO_REG))
	testing.expect_value(t, len(rv64.block_insts(&f, body)), 2)
}

// One instruction of every encoder format, plus every pseudo, on physical
// registers. Output must equal formats.s, which llvm-mc must accept.
@(test)
all_formats :: proc(t: ^testing.T) {
	o: obj.Object
	defer destroy_obj(&o)
	text := obj.add_section(&o, ".text", .Text, 4)
	msg := obj.add_symbol(&o, "msg", obj.UNDEF, bind = .Global)
	puts := obj.add_symbol(&o, "puts", obj.UNDEF, bind = .Global)
	_ = text

	f := rv64.MFunction{name = "formats"}
	defer destroy(&f)
	b0 := rv64.new_block(&f)
	b1 := rv64.new_block(&f)
	rv64.begin_block(&f, b0)
	rv64.push(&f, rv64.mk_r(.Add, rv64.A0, rv64.A1, rv64.A2))                    // R
	rv64.push(&f, rv64.mk_r(.Fadd_D, rv64.FA0, rv64.FA0 + 1, rv64.FS0, rv64.RM_RNE)) // R_Rm
	rv64.push(&f, rv64.mk_r1(.Fcvt_W_D, rv64.A0, rv64.FA0, rv64.RM_RTZ))         // R1_Rm
	rv64.push(&f, rv64.mk_r1(.Fmv_X_D, rv64.T0, rv64.FT0))                      // R1
	rv64.push(&f, rv64.mk_r(.Feq_D, rv64.A0, rv64.FA0, rv64.FT11))              // R (int dest, FP sources)
	rv64.push(&f, rv64.mk_i(.Addi, rv64.SP, rv64.SP, -2048))                    // I
	rv64.push(&f, rv64.mk_i(.Ld, rv64.RA, rv64.SP, 2040))                       // I (load)
	rv64.push(&f, rv64.mk_i(.Fld, rv64.FS2, rv64.S0, -8))                       // I (FP load)
	rv64.push(&f, rv64.mk_i(.Jalr, rv64.ZERO, rv64.T6, 0))                      // I (jalr)
	rv64.push(&f, rv64.mk_i(.Slli, rv64.A0, rv64.A0, 63))                       // Shift64
	rv64.push(&f, rv64.mk_i(.Sraiw, rv64.A0, rv64.A0, 31))                      // Shift32
	rv64.push(&f, rv64.mk_store(.Sd, rv64.RA, rv64.SP, 8))                      // S
	rv64.push(&f, rv64.mk_store(.Fsw, rv64.FT1, rv64.A7, -4))                   // S (FP)
	rv64.push(&f, rv64.mk_branch(.Bltu, rv64.A0, rv64.S11, b1))                 // B
	rv64.push(&f, rv64.mk_lui(rv64.T3, 0xFFFFF))                                // U
	rv64.push(&f, rv64.mk_jal(rv64.RA, b1))                                     // J
	rv64.push(&f, rv64.mk_fixed(.Ebreak))                                       // Fixed
	rv64.begin_block(&f, b1)
	rv64.push(&f, rv64.mk_li(rv64.T0, -0x123456789))
	rv64.push(&f, rv64.mk_la(rv64.A0, msg))
	rv64.push(&f, rv64.mk_la(rv64.A1, msg, 16))
	rv64.push(&f, rv64.mk_call(&f, puts, {args = rv64.reg_set_of(rv64.A0, rv64.A1), results = rv64.RET_A0}))
	rv64.push(&f, rv64.mk_call_ind(&f, rv64.T1, {args = rv64.reg_set_of(rv64.A0, rv64.FA0), results = rv64.RET_FA0, stack_bytes = 16}))
	rv64.push(&f, rv64.mk_call(&f, puts, {}))
	rv64.push(&f, rv64.mk_mv(rv64.S0, rv64.A0))
	rv64.push(&f, rv64.mk_mv(rv64.FS0, rv64.FA0))
	rv64.push(&f, rv64.mk_j(b0))
	rv64.push(&f, rv64.mk_ret(rv64.RET_FA0))
	rv64.push(&f, rv64.mk_ret())

	got := rv64.print_function(&f, &o, context.temp_allocator)
	want := golden_body(FORMATS_GOLDEN)
	testing.expect_value(t, got, want)
}

@(test)
operands :: proc(t: ^testing.T) {
	f := rv64.MFunction{name = "ops"}
	defer destroy(&f)
	v0 := rv64.new_vreg(&f, .Int)
	v1 := rv64.new_vreg(&f, .Int)
	N :: rv64.NO_REG

	check :: proc(t: ^testing.T, inst: rv64.MInst, def: rv64.Reg, uses: [2]rv64.Reg, loc := #caller_location) {
		inst := inst
		ops := rv64.operands(&inst)
		testing.expect_value(t, ops.def, def, loc)
		testing.expect_value(t, ops.uses, uses, loc)
	}
	check(t, rv64.mk_r(.Add, v0, v1, rv64.A0), v0, {v1, rv64.A0})
	check(t, rv64.mk_i(.Lw, v0, v1, 4), v0, {v1, N})
	check(t, rv64.mk_store(.Sw, v0, v1, 4), N, {v1, v0})
	check(t, rv64.mk_branch(.Beq, v0, v1, 0), N, {v0, v1})
	check(t, rv64.mk_frame(rv64.mk_i(.Ld, v0, N, 0), 2), v0, {N, N}) // frame base is not a register
	check(t, rv64.mk_frame(rv64.mk_store(.Sd, v1, N, 8), 0), N, {N, v1})
	check(t, rv64.mk_li(v0, 1), v0, {N, N})
	check(t, rv64.mk_mv(rv64.A0, v1), rv64.A0, {v1, N})
	check(t, rv64.mk_lui(v0, 1), v0, {N, N})

	info := rv64.Call_Info{args = rv64.reg_set_of(rv64.A0, rv64.A1, rv64.A2, rv64.FA0), results = rv64.RET_A0}
	call := rv64.mk_call(&f, obj.Symbol_Id(0), info)
	check(t, call, N, {N, N})
	testing.expect_value(t, rv64.implicit_uses(&f, &call), info.args)
	testing.expect_value(t, rv64.implicit_defs(&f, &call), rv64.CALL_CLOBBERS)
	testing.expect(t, info.results <= rv64.CALL_CLOBBERS, "results must be among the clobbers")

	ind := rv64.mk_call_ind(&f, v0, {stack_bytes = 8})
	check(t, ind, N, {v0, N})
	testing.expect_value(t, rv64.call_info(&f, &ind).stack_bytes, 8)
	testing.expect_value(t, rv64.call_info(&f, &call)^, info)

	ret := rv64.mk_ret(rv64.RET_FA0)
	check(t, ret, N, {N, N})
	testing.expect_value(t, rv64.implicit_uses(&f, &ret), rv64.Reg_Set{int(rv64.FA0)})
	testing.expect_value(t, rv64.implicit_defs(&f, &ret), rv64.Reg_Set{})

	// Fields not used by an instruction are NO_* sentinels, never x0 / block 0.
	li := rv64.mk_li(v0, 5)
	testing.expect(t, li.rs1 == N && li.rs2 == N && li.block == rv64.NO_BLOCK && li.sym == rv64.NO_SYM)
}

// formats.s minus its leading comment lines.
golden_body :: proc(s: string) -> string {
	rest := s
	for strings.has_prefix(rest, "#") {
		nl := strings.index_byte(rest, '\n')
		rest = rest[nl + 1:]
	}
	return rest
}

destroy :: proc(f: ^rv64.MFunction) {
	delete(f.insts)
	delete(f.blocks)
	delete(f.vreg_class)
	delete(f.frame)
	delete(f.calls)
}

destroy_obj :: proc(o: ^obj.Object) {
	for &s in o.sections {
		delete(s.data)
		delete(s.relocs)
	}
	delete(o.sections)
	delete(o.symbols)
}
