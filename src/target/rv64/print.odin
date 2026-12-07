package rv64

// MIR printer: assembly-like text for debugging (--emit-asm) and, once all
// registers are physical and frame objects are resolved, valid input for
// llvm-mc (the emit oracle, docs/codegen-roadmap.md section 9).
//
// Virtual registers print as v<N> (integer) or fv<N> (FP), where N is the
// index past VREG_BASE. A Frame-flagged base prints as frame#<k>. Block
// labels are .LBB<function id>_<block>. Calls end in a comment with their
// Call_Info (argument and result registers, outgoing stack bytes), which
// assemblers ignore.

import "core:fmt"
import "core:strings"

import "../../obj"

@(rodata)
OP_NAMES := [Op]string {
	.Lui       = "lui",
	.Auipc     = "auipc",
	.Jal       = "jal",
	.Jalr      = "jalr",
	.Beq       = "beq",
	.Bne       = "bne",
	.Blt       = "blt",
	.Bge       = "bge",
	.Bltu      = "bltu",
	.Bgeu      = "bgeu",
	.Lb        = "lb",
	.Lh        = "lh",
	.Lw        = "lw",
	.Ld        = "ld",
	.Lbu       = "lbu",
	.Lhu       = "lhu",
	.Lwu       = "lwu",
	.Sb        = "sb",
	.Sh        = "sh",
	.Sw        = "sw",
	.Sd        = "sd",
	.Addi      = "addi",
	.Slti      = "slti",
	.Sltiu     = "sltiu",
	.Xori      = "xori",
	.Ori       = "ori",
	.Andi      = "andi",
	.Slli      = "slli",
	.Srli      = "srli",
	.Srai      = "srai",
	.Add       = "add",
	.Sub       = "sub",
	.Sll       = "sll",
	.Slt       = "slt",
	.Sltu      = "sltu",
	.Xor       = "xor",
	.Srl       = "srl",
	.Sra       = "sra",
	.Or        = "or",
	.And       = "and",
	.Addiw     = "addiw",
	.Slliw     = "slliw",
	.Srliw     = "srliw",
	.Sraiw     = "sraiw",
	.Addw      = "addw",
	.Subw      = "subw",
	.Sllw      = "sllw",
	.Srlw      = "srlw",
	.Sraw      = "sraw",
	.Ebreak    = "ebreak",
	.Mul       = "mul",
	.Mulh      = "mulh",
	.Mulhsu    = "mulhsu",
	.Mulhu     = "mulhu",
	.Div       = "div",
	.Divu      = "divu",
	.Rem       = "rem",
	.Remu      = "remu",
	.Mulw      = "mulw",
	.Divw      = "divw",
	.Divuw     = "divuw",
	.Remw      = "remw",
	.Remuw     = "remuw",
	.Fld       = "fld",
	.Fsd       = "fsd",
	.Fadd_D    = "fadd.d",
	.Fsub_D    = "fsub.d",
	.Fmul_D    = "fmul.d",
	.Fdiv_D    = "fdiv.d",
	.Fsqrt_D   = "fsqrt.d",
	.Fsgnj_D   = "fsgnj.d",
	.Fsgnjn_D  = "fsgnjn.d",
	.Fsgnjx_D  = "fsgnjx.d",
	.Feq_D     = "feq.d",
	.Flt_D     = "flt.d",
	.Fle_D     = "fle.d",
	.Fcvt_S_D  = "fcvt.s.d",
	.Fcvt_D_S  = "fcvt.d.s",
	.Fcvt_W_D  = "fcvt.w.d",
	.Fcvt_Wu_D = "fcvt.wu.d",
	.Fcvt_L_D  = "fcvt.l.d",
	.Fcvt_Lu_D = "fcvt.lu.d",
	.Fcvt_D_W  = "fcvt.d.w",
	.Fcvt_D_Wu = "fcvt.d.wu",
	.Fcvt_D_L  = "fcvt.d.l",
	.Fcvt_D_Lu = "fcvt.d.lu",
	.Fmv_X_D   = "fmv.x.d",
	.Fmv_D_X   = "fmv.d.x",
	.Flw       = "flw",
	.Fsw       = "fsw",
	.Fadd_S    = "fadd.s",
	.Fsub_S    = "fsub.s",
	.Fmul_S    = "fmul.s",
	.Fdiv_S    = "fdiv.s",
	.Fsqrt_S   = "fsqrt.s",
	.Fsgnj_S   = "fsgnj.s",
	.Fsgnjn_S  = "fsgnjn.s",
	.Fsgnjx_S  = "fsgnjx.s",
	.Feq_S     = "feq.s",
	.Flt_S     = "flt.s",
	.Fle_S     = "fle.s",
	.Fcvt_W_S  = "fcvt.w.s",
	.Fcvt_Wu_S = "fcvt.wu.s",
	.Fcvt_L_S  = "fcvt.l.s",
	.Fcvt_Lu_S = "fcvt.lu.s",
	.Fcvt_S_W  = "fcvt.s.w",
	.Fcvt_S_Wu = "fcvt.s.wu",
	.Fcvt_S_L  = "fcvt.s.l",
	.Fcvt_S_Lu = "fcvt.s.lu",
	.Fmv_X_W   = "fmv.x.w",
	.Fmv_W_X   = "fmv.w.x",
}

@(rodata)
X_NAMES := [32]string {
	"zero", "ra", "sp", "gp", "tp", "t0", "t1", "t2",
	"s0", "s1", "a0", "a1", "a2", "a3", "a4", "a5",
	"a6", "a7", "s2", "s3", "s4", "s5", "s6", "s7",
	"s8", "s9", "s10", "s11", "t3", "t4", "t5", "t6",
}

@(rodata)
F_NAMES := [32]string {
	"ft0", "ft1", "ft2", "ft3", "ft4", "ft5", "ft6", "ft7",
	"fs0", "fs1", "fa0", "fa1", "fa2", "fa3", "fa4", "fa5",
	"fa6", "fa7", "fs2", "fs3", "fs4", "fs5", "fs6", "fs7",
	"fs8", "fs9", "fs10", "fs11", "ft8", "ft9", "ft10", "ft11",
}

@(rodata)
RM_NAMES := [8]string{"rne", "rtz", "rdn", "rup", "rmm", "rm5?", "rm6?", "dyn"}

write_reg :: proc(sb: ^strings.Builder, f: ^MFunction, r: Reg) {
	switch {
	case r == NO_REG:
		strings.write_string(sb, "<no-reg>")
	case r < 32:
		strings.write_string(sb, X_NAMES[r])
	case r < VREG_BASE:
		strings.write_string(sb, F_NAMES[r - 32])
	case:
		idx := int(r - VREG_BASE)
		if idx < len(f.vreg_class) && f.vreg_class[idx] == .Fp {
			strings.write_string(sb, "f")
		}
		fmt.sbprintf(sb, "v%d", idx)
	}
}

write_block_label :: proc(sb: ^strings.Builder, f: ^MFunction, b: u32) {
	fmt.sbprintf(sb, ".LBB%d_%d", f.id, b)
}

write_symbol :: proc(sb: ^strings.Builder, o: ^obj.Object, sym: obj.Symbol_Id) {
	if o != nil && int(sym) < len(o.symbols) {
		strings.write_string(sb, o.symbols[sym].name)
	} else {
		fmt.sbprintf(sb, "sym#%d", u32(sym))
	}
}

write_reg_set :: proc(sb: ^strings.Builder, f: ^MFunction, set: Reg_Set) {
	if set == {} {
		strings.write_string(sb, "-")
		return
	}
	first := true
	for r in set {
		if !first {
			strings.write_string(sb, " ")
		}
		first = false
		write_reg(sb, f, Reg(r))
	}
}

write_call_comment :: proc(sb: ^strings.Builder, f: ^MFunction, inst: ^MInst) {
	info := call_info(f, inst)
	strings.write_string(sb, "\t# args: ")
	write_reg_set(sb, f, info.args)
	strings.write_string(sb, "; results: ")
	write_reg_set(sb, f, info.results)
	if info.stack_bytes > 0 {
		fmt.sbprintf(sb, "; stack: %d", info.stack_bytes)
	}
}

// imm(base) for loads, stores and jalr; frame#k when Frame-flagged.
write_mem :: proc(sb: ^strings.Builder, f: ^MFunction, inst: ^MInst) {
	fmt.sbprintf(sb, "%d(", inst.imm)
	if .Frame in inst.flags {
		fmt.sbprintf(sb, "frame#%d", u32(inst.rs1))
	} else {
		write_reg(sb, f, inst.rs1)
	}
	strings.write_byte(sb, ')')
}

write_rs1 :: proc(sb: ^strings.Builder, f: ^MFunction, inst: ^MInst) {
	if .Frame in inst.flags {
		fmt.sbprintf(sb, "frame#%d", u32(inst.rs1))
	} else {
		write_reg(sb, f, inst.rs1)
	}
}

// One instruction, without indentation or newline. o may be nil (symbols
// then print as sym#N).
write_inst :: proc(sb: ^strings.Builder, f: ^MFunction, inst: ^MInst, o: ^obj.Object) {
	sep :: proc(sb: ^strings.Builder) { strings.write_string(sb, ", ") }

	switch inst.pseudo {
	case .Li:
		strings.write_string(sb, "li\t")
		write_reg(sb, f, inst.rd)
		fmt.sbprintf(sb, ", %d", inst.imm)
		return
	case .La:
		// lla: always pc-relative (auipc + addi), whatever the assembler's
		// PIC setting.
		strings.write_string(sb, "lla\t")
		write_reg(sb, f, inst.rd)
		sep(sb)
		write_symbol(sb, o, inst.sym)
		if inst.imm != 0 {
			fmt.sbprintf(sb, "%+d", inst.imm)
		}
		return
	case .Call:
		strings.write_string(sb, "call\t")
		write_symbol(sb, o, inst.sym)
		write_call_comment(sb, f, inst)
		return
	case .Call_Ind:
		strings.write_string(sb, "jalr\tra, 0(")
		write_reg(sb, f, inst.rs1)
		strings.write_byte(sb, ')')
		write_call_comment(sb, f, inst)
		return
	case .Mv:
		strings.write_string(sb, "fmv.d\t" if reg_class(f, inst.rd) == .Fp else "mv\t")
		write_reg(sb, f, inst.rd)
		sep(sb)
		write_reg(sb, f, inst.rs1)
		return
	case .J:
		strings.write_string(sb, "j\t")
		write_block_label(sb, f, inst.block)
		return
	case .Jt:
		strings.write_string(sb, "jr\t")
		write_reg(sb, f, inst.rs1)
		fmt.sbprintf(sb, "\t# jump table %d", inst.imm)
		return
	case .Ret:
		strings.write_string(sb, "ret")
		if live := implicit_uses(f, inst); live != {} {
			strings.write_string(sb, "\t# live: ")
			write_reg_set(sb, f, live)
		}
		return
	case .None:
	}

	info := INFO[inst.op]
	strings.write_string(sb, OP_NAMES[inst.op])
	if info.format != .Fixed {
		strings.write_byte(sb, '\t')
	}
	switch info.format {
	case .R, .R_Rm:
		write_reg(sb, f, inst.rd)
		sep(sb)
		write_rs1(sb, f, inst)
		sep(sb)
		write_reg(sb, f, inst.rs2)
		if info.format == .R_Rm {
			sep(sb)
			strings.write_string(sb, RM_NAMES[inst.rm & 7])
		}
	case .R1, .R1_Rm:
		write_reg(sb, f, inst.rd)
		sep(sb)
		write_rs1(sb, f, inst)
		if info.format == .R1_Rm {
			sep(sb)
			strings.write_string(sb, RM_NAMES[inst.rm & 7])
		}
	case .I:
		write_reg(sb, f, inst.rd)
		sep(sb)
		if info.opcode == OP_LOAD || info.opcode == OP_LOAD_FP || inst.op == .Jalr {
			write_mem(sb, f, inst)
		} else {
			write_rs1(sb, f, inst)
			fmt.sbprintf(sb, ", %d", inst.imm)
		}
	case .Shift64, .Shift32:
		write_reg(sb, f, inst.rd)
		sep(sb)
		write_rs1(sb, f, inst)
		fmt.sbprintf(sb, ", %d", inst.imm)
	case .S:
		write_reg(sb, f, inst.rs2)
		sep(sb)
		write_mem(sb, f, inst)
	case .B:
		write_rs1(sb, f, inst)
		sep(sb)
		write_reg(sb, f, inst.rs2)
		sep(sb)
		write_block_label(sb, f, inst.block)
	case .U:
		write_reg(sb, f, inst.rd)
		fmt.sbprintf(sb, ", %d", inst.imm)
	case .J:
		write_reg(sb, f, inst.rd)
		sep(sb)
		write_block_label(sb, f, inst.block)
	case .Fixed:
	}
}

// The function as text: its label, then every block with its label and
// instructions, in layout order.
write_function :: proc(sb: ^strings.Builder, f: ^MFunction, o: ^obj.Object) {
	fmt.sbprintf(sb, "%s:\n", f.name)
	for b in 0 ..< u32(len(f.blocks)) {
		write_block_label(sb, f, b)
		strings.write_string(sb, ":\n")
		for &inst in block_insts(f, b) {
			strings.write_byte(sb, '\t')
			if inst.pseudo == .J && inst.block == b + 1 {
				// emit drops a jump to the next block; keep the dump in sync
				strings.write_string(sb, "# fallthrough to ")
				write_block_label(sb, f, inst.block)
			} else {
				write_inst(sb, f, &inst, o)
			}
			strings.write_byte(sb, '\n')
		}
	}
}

print_function :: proc(f: ^MFunction, o: ^obj.Object, allocator := context.allocator) -> string {
	sb := strings.builder_make(allocator)
	write_function(&sb, f, o)
	return strings.to_string(sb)
}

// A complete assembly file for the given functions: section, symbol
// binding, type and size directives around each function. With physical
// registers and resolved frame objects this is what emit produces, so
// llvm-mc's object for it must equal ours (tools/emittest).
write_asm_module :: proc(sb: ^strings.Builder, o: ^obj.Object, funcs: []^MFunction) {
	strings.write_string(sb, "\t.text\n")
	for f in funcs {
		if f.sym != NO_SYM && o.symbols[f.sym].bind == .Global {
			fmt.sbprintf(sb, "\t.globl\t%s\n", f.name)
		}
		fmt.sbprintf(sb, "\t.p2align\t2\n\t.type\t%s,@function\n", f.name)
		write_function(sb, f, o)
		fmt.sbprintf(sb, "\t.size\t%s, .-%s\n\n", f.name, f.name)
	}
}
