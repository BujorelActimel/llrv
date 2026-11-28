package main

// Generates the encoder test cases from llvm-mc.
//
// For every instruction the backend may emit, builds assembly lines with
// edge-case and random operands (fixed seed), assembles them all with one
// llvm-mc run and writes tests/unit/encoder/cases.odin: a table of
// (op, rd, rs1, rs2, imm, rm) -> expected 32-bit word. The table is
// committed, so the encoder tests need no LLVM.
//
// Usage: gencases               regenerate cases.odin
//        gencases --print-enum  print the Op enum the cases use
// Env:   LLVM_MC

import "core:fmt"
import "core:math/rand"
import "core:os"
import "core:strconv"
import "core:strings"

import "../common"

SEED :: 1
RANDOM_PER_OP :: 8

Instr :: struct {
	mnemonic: string,
	class:    string, // operand class, see operands()
}

// The census instruction set (census/work/results/isa_census_ALL.md) minus
// fclass.d, plus the rest of RV64IM, the F (float) counterparts of the D
// instructions we use, and ebreak (trap for `unreachable`).
INSTRS := []Instr{
	// RV64I
	{"lui", "U"}, {"auipc", "U"},
	{"jal", "J"}, {"jalr", "JALR"},
	{"beq", "B"}, {"bne", "B"}, {"blt", "B"}, {"bge", "B"}, {"bltu", "B"}, {"bgeu", "B"},
	{"lb", "LOAD"}, {"lh", "LOAD"}, {"lw", "LOAD"}, {"ld", "LOAD"},
	{"lbu", "LOAD"}, {"lhu", "LOAD"}, {"lwu", "LOAD"},
	{"sb", "STORE"}, {"sh", "STORE"}, {"sw", "STORE"}, {"sd", "STORE"},
	{"addi", "I"}, {"slti", "I"}, {"sltiu", "I"}, {"xori", "I"}, {"ori", "I"}, {"andi", "I"},
	{"slli", "SH64"}, {"srli", "SH64"}, {"srai", "SH64"},
	{"add", "R"}, {"sub", "R"}, {"sll", "R"}, {"slt", "R"}, {"sltu", "R"},
	{"xor", "R"}, {"srl", "R"}, {"sra", "R"}, {"or", "R"}, {"and", "R"},
	{"addiw", "I"}, {"slliw", "SH32"}, {"srliw", "SH32"}, {"sraiw", "SH32"},
	{"addw", "R"}, {"subw", "R"}, {"sllw", "R"}, {"srlw", "R"}, {"sraw", "R"},
	{"ebreak", "NONE"},
	// M
	{"mul", "R"}, {"mulh", "R"}, {"mulhsu", "R"}, {"mulhu", "R"},
	{"div", "R"}, {"divu", "R"}, {"rem", "R"}, {"remu", "R"},
	{"mulw", "R"}, {"divw", "R"}, {"divuw", "R"}, {"remw", "R"}, {"remuw", "R"},
	// D
	{"fld", "FLOAD"}, {"fsd", "FSTORE"},
	{"fadd.d", "FR_RM"}, {"fsub.d", "FR_RM"}, {"fmul.d", "FR_RM"}, {"fdiv.d", "FR_RM"},
	{"fsqrt.d", "F_F_RM"},
	{"fsgnj.d", "FR"}, {"fsgnjn.d", "FR"}, {"fsgnjx.d", "FR"},
	{"feq.d", "FCMP"}, {"flt.d", "FCMP"}, {"fle.d", "FCMP"},
	{"fcvt.s.d", "F_F_RM"}, {"fcvt.d.s", "F_F_RM"},
	{"fcvt.w.d", "X_F_RM"}, {"fcvt.wu.d", "X_F_RM"}, {"fcvt.l.d", "X_F_RM"}, {"fcvt.lu.d", "X_F_RM"},
	{"fcvt.d.w", "F_X_RM"}, {"fcvt.d.wu", "F_X_RM"}, {"fcvt.d.l", "F_X_RM"}, {"fcvt.d.lu", "F_X_RM"},
	{"fmv.x.d", "X_F"}, {"fmv.d.x", "F_X"},
	// F
	{"flw", "FLOAD"}, {"fsw", "FSTORE"},
	{"fadd.s", "FR_RM"}, {"fsub.s", "FR_RM"}, {"fmul.s", "FR_RM"}, {"fdiv.s", "FR_RM"},
	{"fsqrt.s", "F_F_RM"},
	{"fsgnj.s", "FR"}, {"fsgnjn.s", "FR"}, {"fsgnjx.s", "FR"},
	{"feq.s", "FCMP"}, {"flt.s", "FCMP"}, {"fle.s", "FCMP"},
	{"fcvt.w.s", "X_F_RM"}, {"fcvt.wu.s", "X_F_RM"}, {"fcvt.l.s", "X_F_RM"}, {"fcvt.lu.s", "X_F_RM"},
	{"fcvt.s.w", "F_X_RM"}, {"fcvt.s.wu", "F_X_RM"}, {"fcvt.s.l", "F_X_RM"}, {"fcvt.s.lu", "F_X_RM"},
	{"fmv.x.w", "X_F"}, {"fmv.w.x", "F_X"},
}

ROUNDING := []string{"rne", "rtz", "rdn", "rup", "rmm", "dyn"}

// Register triples chosen so every register field sees 0, 31, and the
// alternating patterns 01010 / 10101.
REGS := [][3]int{
	{0, 0, 0}, {31, 31, 31}, {1, 2, 3}, {10, 21, 10}, {21, 10, 21},
	{31, 0, 1}, {0, 31, 30}, {5, 6, 7}, {8, 9, 18},
}

IMM12 := []i64{0, 1, -1, 2, 42, -42, 1024, -1024, 2047, -2048, 0x555, -0x556, 0x7f0, -0x7f0}
SH64 := []i64{0, 1, 2, 15, 31, 32, 33, 62, 63}
SH32 := []i64{0, 1, 2, 15, 16, 30, 31}
U20 := []i64{0, 1, 2, 0x7ffff, 0x80000, 0xfffff, 0x12345, 0xabcde, 0x55555, 0xaaaaa}
B13 := []i64{0, 2, -2, 4, -4, 8, 2046, -2048, 2048, 4094, -4096, 0x554, -0x556, 0xaaa, -0xaaa}
J21 := []i64{
	0, 2, -2, 4, -4, 2046, 2048, -2048, 4096, -4096, 0x55554, -0x55556,
	0xaaaaa, -0xaaaaa, 1048574, -1048576, 0x7fffe, -0x80000,
}

Case :: struct {
	mnemonic: string,
	class:    string,
	rd, rs1, rs2: int,
	imm:      i64,
	text:     string, // full assembly line
}

op_name :: proc(mnemonic: string) -> string {
	parts := strings.split(mnemonic, ".")
	for &p in parts {
		p = strings.concatenate({strings.to_upper(p[:1]), strings.to_lower(p[1:])})
	}
	return strings.join(parts, "_")
}

randrange :: proc(lo, hi_inclusive: i64) -> i64 {
	return lo + rand.int63_max(hi_inclusive - lo + 1)
}

rand_reg :: proc() -> int { return int(rand.int63_max(32)) }

rand_triple :: proc() -> [3]int { return {rand_reg(), rand_reg(), rand_reg()} }

Imm_Case :: struct {
	v: i64,
	r: [3]int,
}

// Edge values (with rotating register triples) plus random values.
imm_cases :: proc(values: []i64, lo, hi: i64, step: i64 = 1) -> []Imm_Case {
	out: [dynamic]Imm_Case
	for v, i in values {
		append(&out, Imm_Case{v, REGS[i % len(REGS)]})
	}
	for _ in 0 ..< RANDOM_PER_OP {
		v := randrange(lo / step, hi / step) * step
		append(&out, Imm_Case{v, rand_triple()})
	}
	return out[:]
}

reg_cases :: proc() -> [][3]int {
	out: [dynamic][3]int
	append(&out, ..REGS)
	for _ in 0 ..< RANDOM_PER_OP {
		append(&out, rand_triple())
	}
	return out[:]
}

x :: proc(r: int) -> string { return fmt.aprintf("x%d", r) }
f :: proc(r: int) -> string { return fmt.aprintf("f%d", r) }

// Appends the cases of one instruction.
operands :: proc(m: string, cls: string, out: ^[dynamic]Case) {
	add :: proc(out: ^[dynamic]Case, m, cls: string, rd, rs1, rs2: int, imm: i64, ops: string) {
		text := m if ops == "" else fmt.aprintf("%s %s", m, ops)
		append(out, Case{m, cls, rd, rs1, rs2, imm, text})
	}
	switch cls {
	case "NONE":
		add(out, m, cls, 0, 0, 0, 0, "")
	case "R":
		for r in reg_cases() {
			add(out, m, cls, r[0], r[1], r[2], 0, fmt.aprintf("%s, %s, %s", x(r[0]), x(r[1]), x(r[2])))
		}
	case "I", "JALR":
		for c in imm_cases(IMM12, -2048, 2047) {
			v, r := c.v, c.r
			ops := fmt.aprintf("%s, %s, %d", x(r[0]), x(r[1]), v) if cls == "I" else fmt.aprintf("%s, %d(%s)", x(r[0]), v, x(r[1]))
			add(out, m, cls, r[0], r[1], 0, v, ops)
		}
	case "SH64", "SH32":
		vals, hi := SH64, i64(63)
		if cls == "SH32" {
			vals, hi = SH32, 31
		}
		for c in imm_cases(vals, 0, hi) {
			v, r := c.v, c.r
			add(out, m, cls, r[0], r[1], 0, v, fmt.aprintf("%s, %s, %d", x(r[0]), x(r[1]), v))
		}
	case "LOAD", "FLOAD":
		reg := x if cls == "LOAD" else f
		for c in imm_cases(IMM12, -2048, 2047) {
			v, r := c.v, c.r
			add(out, m, cls, r[0], r[1], 0, v, fmt.aprintf("%s, %d(%s)", reg(r[0]), v, x(r[1])))
		}
	case "STORE", "FSTORE":
		reg := x if cls == "STORE" else f
		for c in imm_cases(IMM12, -2048, 2047) {
			v, r := c.v, c.r
			add(out, m, cls, 0, r[1], r[2], v, fmt.aprintf("%s, %d(%s)", reg(r[2]), v, x(r[1])))
		}
	case "B":
		for c in imm_cases(B13, -4096, 4094, 2) {
			v, r := c.v, c.r
			add(out, m, cls, 0, r[1], r[2], v, fmt.aprintf("%s, %s, %d", x(r[1]), x(r[2]), v))
		}
	case "U":
		for c in imm_cases(U20, 0, 0xfffff) {
			v, r := c.v, c.r
			add(out, m, cls, r[0], 0, 0, v, fmt.aprintf("%s, %d", x(r[0]), v))
		}
	case "J":
		for c in imm_cases(J21, -1048576, 1048574, 2) {
			v, r := c.v, c.r
			add(out, m, cls, r[0], 0, 0, v, fmt.aprintf("%s, %d", x(r[0]), v))
		}
	case "FR":
		for r in reg_cases() {
			add(out, m, cls, r[0], r[1], r[2], 0, fmt.aprintf("%s, %s, %s", f(r[0]), f(r[1]), f(r[2])))
		}
	case "FCMP":
		for r in reg_cases() {
			add(out, m, cls, r[0], r[1], r[2], 0, fmt.aprintf("%s, %s, %s", x(r[0]), f(r[1]), f(r[2])))
		}
	case "X_F":
		for r in reg_cases() {
			add(out, m, cls, r[0], r[1], 0, 0, fmt.aprintf("%s, %s", x(r[0]), f(r[1])))
		}
	case "F_X":
		for r in reg_cases() {
			add(out, m, cls, r[0], r[1], 0, 0, fmt.aprintf("%s, %s", f(r[0]), x(r[1])))
		}
	case "FR_RM", "F_F_RM", "X_F_RM", "F_X_RM":
		d := x if cls == "X_F_RM" else f
		s := x if cls == "F_X_RM" else f
		three := cls == "FR_RM"
		for r, i in reg_cases() {
			ops := fmt.aprintf("%s, %s, %s", d(r[0]), s(r[1]), f(r[2])) if three else fmt.aprintf("%s, %s", d(r[0]), s(r[1]))
			rs2 := r[2] if three else 0
			// first case without a rounding mode (llvm-mc's default), then
			// every rounding mode once, then the rest alternate
			if i == 0 {
				add(out, m, cls, r[0], r[1], rs2, 0, ops)
			}
			name := ROUNDING[(i - 1 + len(ROUNDING)) % len(ROUNDING)]
			add(out, m, cls, r[0], r[1], rs2, 0, fmt.aprintf("%s, %s", ops, name))
		}
	case:
		common.die("gencases: unknown operand class %s", cls)
	}
}

// One encoding per line, or -1 where llvm-mc rejected the line (dropped
// after reporting it).
assemble :: proc(lines: []string) -> []i64 {
	words := make([]i64, len(lines))
	for &w in words {
		w = -1
	}
	pending: [dynamic]int
	for i in 0 ..< len(lines) {
		append(&pending, i)
	}
	tmp := common.path(common.fresh_dir(common.repo("build", "gencases")), "input.s")
	for len(pending) > 0 {
		sb := strings.builder_make()
		for i in pending {
			strings.write_string(&sb, lines[i])
			strings.write_byte(&sb, '\n')
		}
		common.write_text(tmp, strings.to_string(sb))
		r := common.run({common.llvm_mc(), "-triple=riscv64", "-mattr=+m,+d", "-show-encoding"}, stdin_path = tmp)

		// "<stdin>:LINE:COL: error: ..."
		bad: map[int]bool
		for line in strings.split_lines(r.stderr) {
			if !strings.has_prefix(line, "<stdin>:") || !strings.contains(line, ": error") {
				continue
			}
			rest := line[len("<stdin>:"):]
			n, ok := strconv.parse_int(rest[:strings.index_byte(rest, ':')], 10)
			if ok {
				bad[n - 1] = true
			}
		}
		if len(bad) > 0 {
			kept: [dynamic]int
			for i, k in pending {
				if bad[k] {
					fmt.eprintfln("gencases: llvm-mc rejected '%s', dropped", lines[i])
				} else {
					append(&kept, i)
				}
			}
			pending = kept
			continue
		}
		if !r.ok {
			common.die("gencases: llvm-mc failed: %s", r.stderr)
		}

		// "... # encoding: [0x37,0x00,0x00,0x00]"
		encs: [dynamic]i64
		for line in strings.split_lines(r.stdout) {
			at := strings.index(line, "encoding: [")
			if at < 0 {
				continue
			}
			body := line[at + len("encoding: ["):]
			body = body[:strings.index_byte(body, ']')]
			bytes := strings.split(body, ",")
			if len(bytes) != 4 {
				common.die("gencases: '%s' encoded to %d bytes (compressed?)", line, len(bytes))
			}
			w: i64
			for b, k in bytes {
				v, ok := strconv.parse_int(strings.trim_space(b), 0)
				if !ok {
					common.die("gencases: bad encoding byte '%s'", b)
				}
				w |= i64(v) << uint(8 * k)
			}
			append(&encs, w)
		}
		if len(encs) != len(pending) {
			common.die("gencases: expected %d encodings, got %d", len(pending), len(encs))
		}
		for i, k in pending {
			words[i] = encs[k]
		}
		break
	}
	return words
}

main :: proc() {
	if len(os.args) > 1 && os.args[1] == "--print-enum" {
		fmt.println("Op :: enum u8 {")
		for in_ in INSTRS {
			fmt.printfln("\t%s,", op_name(in_.mnemonic))
		}
		fmt.println("}")
		return
	}

	state := rand.create(SEED)
	context.random_generator = rand.default_random_generator(&state)

	cases: [dynamic]Case
	for in_ in INSTRS {
		operands(in_.mnemonic, in_.class, &cases)
	}
	texts := make([]string, len(cases))
	for c, i in cases {
		texts[i] = c.text
	}
	words := assemble(texts)

	sb := strings.builder_make()
	strings.write_string(&sb, "// Generated by tools/gencases from llvm-mc output. Do not edit.\n")
	strings.write_string(&sb, "package encoder_test\n\nCASES := [?]Case{\n")
	covered: map[string]bool
	rows := 0
	for c, i in cases {
		w := words[i]
		if w < 0 {
			continue
		}
		// The encoder always gets an explicit rounding mode: take it from the
		// encoding, which also covers llvm-mc's per-instruction default.
		rm := (w >> 12) & 7 if strings.has_suffix(c.class, "_RM") else 0
		fmt.sbprintf(&sb, "\t{{.%s, %d, %d, %d, %d, %d, 0x%08x, \"%s\"}},\n", op_name(c.mnemonic), c.rd, c.rs1, c.rs2, c.imm, rm, w, c.text)
		covered[c.mnemonic] = true
		rows += 1
	}
	strings.write_string(&sb, "}\n")
	for in_ in INSTRS {
		if !covered[in_.mnemonic] {
			common.die("gencases: no valid cases for %s", in_.mnemonic)
		}
	}
	out := common.repo("tests", "unit", "encoder", "cases.odin")
	common.write_text(out, strings.to_string(sb))
	fmt.printfln("gencases: %d cases for %d instructions -> tests/unit/encoder/cases.odin", rows, len(INSTRS))
}
