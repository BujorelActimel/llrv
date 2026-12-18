package rv64

// Machine IR (MIR): RISC-V instructions on virtual or physical registers,
// grouped into blocks, one MFunction per IR function. Isel produces it,
// register allocation and frame lowering rewrite it, emit encodes it.
//
// Three things make it more than assembly:
//   - virtual registers (an unlimited supply, each with a class),
//   - pseudo instructions (li, la, call, mv, j, ret) that expand to real
//     instructions or relocations only in emit,
//   - symbolic operands: branch targets are block indices, call and address
//     targets are obj.Symbol_Ids, stack locations are frame objects,
//   - calls carry their full register contract (argument registers read,
//     result registers written, clobbers, outgoing stack bytes) in a
//     Call_Info, so register allocation never has to guess.
//
// See docs/codegen-roadmap.md, section 2.

import "../../obj"

// A register. 0..31 are x0..x31, 32..63 are f0..f31, VREG_BASE and up are
// virtual registers whose class is MFunction.vreg_class[r - VREG_BASE].
Reg :: distinct u32

VREG_BASE :: Reg(64)
// An unused operand. Not x0: the zero value of Reg is x0, so a field that
// was forgotten would otherwise read as a valid register.
NO_REG :: Reg(0xFFFF_FFFF)

Reg_Class :: enum u8 {
	Int,
	Fp,
}

// Integer registers by ABI name.
ZERO :: Reg(0)
RA   :: Reg(1)
SP   :: Reg(2)
GP   :: Reg(3)
TP   :: Reg(4)
T0   :: Reg(5)
T1   :: Reg(6)
T2   :: Reg(7)
S0   :: Reg(8)
S1   :: Reg(9)
A0   :: Reg(10)
A1   :: Reg(11)
A2   :: Reg(12)
A3   :: Reg(13)
A4   :: Reg(14)
A5   :: Reg(15)
A6   :: Reg(16)
A7   :: Reg(17)
S2   :: Reg(18)
S11  :: Reg(27)
T3   :: Reg(28)
T4   :: Reg(29)
T5   :: Reg(30)
T6   :: Reg(31)

// FP registers by ABI name (f0..f31 are 32..63).
FT0  :: Reg(32)
FT1  :: Reg(33)
FT2  :: Reg(34)
FS0  :: Reg(40)
FA0  :: Reg(42)
FA7  :: Reg(49)
FS2  :: Reg(50)
FT8  :: Reg(60)
FT11 :: Reg(63)

@(rodata)
ARG_INT := [8]Reg{A0, A1, A2, A3, A4, A5, A6, A7}
@(rodata)
ARG_FP := [8]Reg{FA0, FA0 + 1, FA0 + 2, FA0 + 3, FA0 + 4, FA0 + 5, FA0 + 6, FA0 + 7}

// Registers a call may overwrite (lp64d caller-saved): ra, t0-t6, a0-a7,
// ft0-ft11, fa0-fa7.
CALL_CLOBBERS :: Reg_Set{
	1, 5, 6, 7, 10, 11, 12, 13, 14, 15, 16, 17, 28, 29, 30, 31,      // ra t0-t2 a0-a7 t3-t6
	32, 33, 34, 35, 36, 37, 38, 39, 42, 43, 44, 45, 46, 47, 48, 49, // ft0-ft7 fa0-fa7
	60, 61, 62, 63,                                                 // ft8-ft11
}

is_virtual :: #force_inline proc "contextless" (r: Reg) -> bool {
	return r >= VREG_BASE && r != NO_REG
}

is_physical :: #force_inline proc "contextless" (r: Reg) -> bool {
	return r < VREG_BASE
}

// Encoder register number (0-31) of a physical register.
reg_num :: #force_inline proc "contextless" (r: Reg) -> u8 {
	return u8(r) & 31
}

reg_class :: proc(f: ^MFunction, r: Reg) -> Reg_Class {
	if is_virtual(r) {
		return f.vreg_class[r - VREG_BASE]
	}
	assert(r != NO_REG)
	return .Fp if r >= 32 else .Int
}

// A set of physical registers: bit r for r in 0..63 (x0-x31, f0-f31).
// Used for implicit operands; no allocation, 8 bytes.
Reg_Set :: bit_set[0 ..< 64; u64]

reg_set_of :: proc(regs: ..Reg) -> Reg_Set {
	set: Reg_Set
	for r in regs {
		assert(is_physical(r), "Reg_Set holds physical registers only")
		set += {int(r)}
	}
	return set
}

Pseudo :: enum u8 {
	None,     // a real instruction: MInst.op
	Li,       // rd = imm (any 64-bit value)
	La,       // rd = address of `sym` + imm
	Call,     // call `sym`; imm = index into MFunction.calls
	Call_Ind, // call the address in rs1; imm = index into MFunction.calls
	Mv,       // rd = rs1, same class
	J,        // jump to `block`
	Ret,      // return; imm = the Reg_Set of live return registers
	Jt,       // jump to the address in rs1, one of the blocks of MFunction.jump_tables[imm]
}

// A switch lowered to a table of block addresses in .rodata (one R_RISCV_64
// each); emit writes it once block offsets are known.
Jump_Table :: struct {
	sym:     obj.Symbol_Id, // local symbol on the table
	targets: []u32,         // block per entry
}

// The register contract of one call site. Isel fills it in, because only
// isel knows the signature; everything after reads it.
//   - args: argument registers holding values at the call (implicit uses),
//   - results: registers holding the return value afterwards (a0, a1, fa0,
//     fa1); a subset of CALL_CLOBBERS, listed so the result is known live,
//   - stack_bytes: size of the outgoing argument area the caller stores
//     stack-passed arguments into, at 0(sp) upward. Frame lowering reserves
//     the maximum over all calls of the function.
Call_Info :: struct {
	args:        Reg_Set,
	results:     Reg_Set,
	stack_bytes: u32,
}

MFlag :: enum u8 {
	// rs1 is a frame object index, not a register. Frame lowering replaces
	// it with sp and adds the object's offset to imm.
	Frame,
}
MFlags :: bit_set[MFlag; u8]

NO_BLOCK :: u32(0xFFFF_FFFF)
NO_SYM   :: obj.Symbol_Id(0xFFFF_FFFF)

// One machine instruction. Operand meaning follows the encoder (see
// encode.odin): rd destination, rs1 and rs2 sources, stores take the value
// in rs2 and the base in rs1. Branches, jal and J keep the target block in
// `block` (emit computes the offset); La and Call keep their symbol in `sym`.
MInst :: struct {
	op:     Op,            // ignored unless pseudo == .None
	pseudo: Pseudo,
	flags:  MFlags,
	rm:     u8,            // FP rounding mode for R_Rm / R1_Rm formats
	rd:     Reg,
	rs1:    Reg,
	rs2:    Reg,
	block:  u32,           // branch / jal / J target, else NO_BLOCK
	sym:    obj.Symbol_Id, // La / Call target, else NO_SYM
	imm:    i64,
}
#assert(size_of(MInst) == 32)

MBlock :: struct {
	first: u32, // range in MFunction.insts
	n:     u32,
}

FRAME_UNASSIGNED :: min(i64)

// A stack location: alloca, spill slot, or an incoming stack argument.
// Frame lowering fills in offset (from sp after the prologue).
Frame_Object :: struct {
	size:     u64,
	align:    u32,
	offset:   i64,
	// Incoming argument passed on the caller's stack: it lives at
	// in_offset from sp at entry, above this function's frame.
	incoming: bool,
	in_offset: i64,
	// A spill slot of the register allocator: written only by its spill
	// stores (never through a pointer), so copy propagation may forward it.
	spill: bool,
}

Known_Ext :: struct {
	reg: Reg,
	ext: Ext,
}

MFunction :: struct {
	name:       string,
	sym:        obj.Symbol_Id,
	id:         u32, // index in the module, used for unique block labels
	insts:      [dynamic]MInst,
	blocks:     [dynamic]MBlock,
	vreg_class: [dynamic]Reg_Class,
	frame:      [dynamic]Frame_Object,
	calls:      [dynamic]Call_Info,
	// Extension facts isel knows from the ABI (signext / zeroext values
	// received in registers), for ext_elim.
	known_ext:  [dynamic]Known_Ext,
	// Registers holding constants hoisted out of loops (hoist.odin): the
	// allocator gives them only registers that cost nothing extra.
	hoisted:    [dynamic]Reg,
	jump_tables: [dynamic]Jump_Table,
	// Per block: the successor a __builtin_expect hint says is likely
	// (ir.Branch_Hint, set by isel), NO_BLOCK if none. Indexed like blocks
	// up to block layout, which reads it; passes after layout add blocks
	// without extending it.
	block_likely: [dynamic]u32,
	cur_block:  u32,
	frame_size: i64, // set by lower_frame
	// Variadic functions: bytes at the top of the frame where a<n>-a7 are
	// saved, directly below the incoming stack arguments (set by isel).
	va_save_bytes: i64,
	// Calls a returns_twice function (setjmp): values must stay in memory,
	// so the function keeps the naive allocator.
	returns_twice: bool,
}

new_vreg :: proc(f: ^MFunction, class: Reg_Class) -> Reg {
	append(&f.vreg_class, class)
	return VREG_BASE + Reg(len(f.vreg_class) - 1)
}

new_frame_object :: proc(f: ^MFunction, size: u64, align: u32) -> u32 {
	assert(align > 0 && align & (align - 1) == 0, "frame object alignment must be a power of two")
	append(&f.frame, Frame_Object{size = size, align = align, offset = FRAME_UNASSIGNED})
	return u32(len(f.frame) - 1)
}

// The stack slot of an incoming argument at `off` bytes above sp at entry.
new_incoming_object :: proc(f: ^MFunction, off: i64) -> u32 {
	append(&f.frame, Frame_Object{size = 8, align = 8, offset = FRAME_UNASSIGNED, incoming = true, in_offset = off})
	return u32(len(f.frame) - 1)
}

// Creates an empty block. Blocks are filled in layout order with
// begin_block, so a block's instructions are contiguous.
new_block :: proc(f: ^MFunction) -> u32 {
	append(&f.blocks, MBlock{first = u32(len(f.insts))})
	append(&f.block_likely, NO_BLOCK)
	return u32(len(f.blocks) - 1)
}

begin_block :: proc(f: ^MFunction, b: u32) {
	assert(f.blocks[b].n == 0, "block already filled")
	f.blocks[b].first = u32(len(f.insts))
	f.cur_block = b
}

push :: proc(f: ^MFunction, inst: MInst) -> u32 {
	blk := &f.blocks[f.cur_block]
	assert(blk.first + blk.n == u32(len(f.insts)), "instructions of a block must be contiguous")
	append(&f.insts, inst)
	blk.n += 1
	return u32(len(f.insts) - 1)
}

block_insts :: proc(f: ^MFunction, b: u32) -> []MInst {
	blk := f.blocks[b]
	return f.insts[blk.first:blk.first + blk.n]
}

// --- constructors ---
//
// Every constructor sets all operand fields, unused ones to NO_REG,
// NO_BLOCK or NO_SYM, so a missing operand never reads as x0 or block 0.

@(private)
BLANK :: MInst{rd = NO_REG, rs1 = NO_REG, rs2 = NO_REG, block = NO_BLOCK, sym = NO_SYM, rm = RM_DYN}

// Register-register, including FP ops with a rounding mode (rm).
mk_r :: proc(op: Op, rd, rs1, rs2: Reg, rm: u8 = RM_DYN) -> MInst {
	i := BLANK
	i.op, i.rd, i.rs1, i.rs2, i.rm = op, rd, rs1, rs2, rm
	return i
}

// Unary FP (fsqrt, fcvt, fmv): rd, rs1.
mk_r1 :: proc(op: Op, rd, rs1: Reg, rm: u8 = RM_DYN) -> MInst {
	i := BLANK
	i.op, i.rd, i.rs1, i.rm = op, rd, rs1, rm
	return i
}

// Register-immediate (addi, shifts, jalr) and loads: rd, imm(rs1).
mk_i :: proc(op: Op, rd, rs1: Reg, imm: i64) -> MInst {
	i := BLANK
	i.op, i.rd, i.rs1, i.imm = op, rd, rs1, imm
	return i
}

// Store: value rs2 to imm(base).
mk_store :: proc(op: Op, value, base: Reg, imm: i64) -> MInst {
	i := BLANK
	i.op, i.rs1, i.rs2, i.imm = op, base, value, imm
	return i
}

// Load, store or addi whose base is frame object `obj` (+ imm).
mk_frame :: proc(inst: MInst, obj: u32) -> MInst {
	r := inst
	r.flags += {.Frame}
	r.rs1 = Reg(obj)
	return r
}

mk_branch :: proc(op: Op, rs1, rs2: Reg, block: u32) -> MInst {
	i := BLANK
	i.op, i.rs1, i.rs2, i.block = op, rs1, rs2, block
	return i
}

mk_jal :: proc(rd: Reg, block: u32) -> MInst {
	i := BLANK
	i.op, i.rd, i.block = .Jal, rd, block
	return i
}

mk_lui :: proc(rd: Reg, imm20: i64) -> MInst {
	i := BLANK
	i.op, i.rd, i.imm = .Lui, rd, imm20
	return i
}

mk_fixed :: proc(op: Op) -> MInst {
	i := BLANK
	i.op = op
	return i
}

mk_li :: proc(rd: Reg, imm: i64) -> MInst {
	i := BLANK
	i.pseudo, i.rd, i.imm = .Li, rd, imm
	return i
}

mk_la :: proc(rd: Reg, sym: obj.Symbol_Id, addend: i64 = 0) -> MInst {
	i := BLANK
	i.pseudo, i.rd, i.sym, i.imm = .La, rd, sym, addend
	return i
}

// Direct call. Records `info` in f.calls.
mk_call :: proc(f: ^MFunction, sym: obj.Symbol_Id, info: Call_Info) -> MInst {
	check_call_info(info)
	append(&f.calls, info)
	i := BLANK
	i.pseudo, i.sym, i.imm = .Call, sym, i64(len(f.calls) - 1)
	return i
}

// Indirect call through the address in `target`. Records `info` in f.calls.
mk_call_ind :: proc(f: ^MFunction, target: Reg, info: Call_Info) -> MInst {
	check_call_info(info)
	append(&f.calls, info)
	i := BLANK
	i.pseudo, i.rs1, i.imm = .Call_Ind, target, i64(len(f.calls) - 1)
	return i
}

@(private)
check_call_info :: proc(info: Call_Info) {
	ARG_REGS :: Reg_Set{10, 11, 12, 13, 14, 15, 16, 17, 42, 43, 44, 45, 46, 47, 48, 49}
	RESULT_REGS :: Reg_Set{10, 11, 42, 43}
	assert(info.args <= ARG_REGS, "call arguments outside a0-a7 / fa0-fa7")
	assert(info.results <= RESULT_REGS, "call results outside a0-a1 / fa0-fa1")
	assert(info.stack_bytes % 8 == 0, "outgoing argument area must be a multiple of 8")
}

mk_mv :: proc(rd, rs: Reg) -> MInst {
	i := BLANK
	i.pseudo, i.rd, i.rs1 = .Mv, rd, rs
	return i
}

mk_j :: proc(block: u32) -> MInst {
	i := BLANK
	i.pseudo, i.block = .J, block
	return i
}

// Common return-value register sets.
RET_A0  :: Reg_Set{10}
RET_FA0 :: Reg_Set{42}

// Return. `live` holds the registers carrying the return value (empty for
// void, {a0}, {fa0}, ...).
mk_ret :: proc(live: Reg_Set = {}) -> MInst {
	i := BLANK
	i.pseudo, i.imm = .Ret, i64(transmute(u64)live)
	return i
}

call_info :: proc(f: ^MFunction, inst: ^MInst) -> ^Call_Info {
	assert(inst.pseudo == .Call || inst.pseudo == .Call_Ind)
	return &f.calls[inst.imm]
}

// --- defs and uses ---

// Explicit register operands: at most one def and two uses, NO_REG where
// absent. A Frame-flagged rs1 is not a register and is not reported.
// Implicit operands of calls and returns come from implicit_uses and
// implicit_defs.
Operands :: struct {
	def:  Reg,
	uses: [2]Reg,
}

operands :: proc(inst: ^MInst) -> Operands {
	ops := Operands{NO_REG, {NO_REG, NO_REG}}
	rs1 := NO_REG if .Frame in inst.flags else inst.rs1
	switch inst.pseudo {
	case .Li, .La:
		ops.def = inst.rd
	case .Mv:
		ops.def = inst.rd
		ops.uses[0] = inst.rs1
	case .Call_Ind, .Jt:
		ops.uses[0] = inst.rs1
	case .Call, .J, .Ret:
	case .None:
		switch INFO[inst.op].format {
		case .R, .R_Rm:
			ops.def = inst.rd
			ops.uses = {rs1, inst.rs2}
		case .R1, .R1_Rm, .I, .Shift64, .Shift32:
			ops.def = inst.rd
			ops.uses[0] = rs1
		case .S, .B:
			ops.uses = {rs1, inst.rs2}
		case .U, .J:
			ops.def = inst.rd
		case .Fixed:
		}
	}
	return ops
}

// Physical registers an instruction reads without naming them: a call's
// argument registers, a return's value registers.
implicit_uses :: proc(f: ^MFunction, inst: ^MInst) -> Reg_Set {
	#partial switch inst.pseudo {
	case .Call, .Call_Ind:
		return f.calls[inst.imm].args
	case .Ret:
		return transmute(Reg_Set)u64(inst.imm)
	}
	return {}
}

// Physical registers an instruction writes without naming them: every
// caller-saved register for a call (the results are among them).
implicit_defs :: proc(f: ^MFunction, inst: ^MInst) -> Reg_Set {
	#partial switch inst.pseudo {
	case .Call, .Call_Ind:
		return CALL_CLOBBERS
	}
	return {}
}

is_branch :: #force_inline proc(inst: ^MInst) -> bool {
	return inst.pseudo == .None && INFO[inst.op].format == .B
}

is_call :: #force_inline proc(inst: ^MInst) -> bool {
	return inst.pseudo == .Call || inst.pseudo == .Call_Ind
}

// True if the instruction refers to a block in `block`.
has_block_target :: proc(inst: ^MInst) -> bool {
	if inst.pseudo == .J {
		return true
	}
	return inst.pseudo == .None && (INFO[inst.op].format == .B || inst.op == .Jal)
}
