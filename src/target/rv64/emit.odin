package rv64

// Emission: physical MIR -> bytes in an obj.Object (checkpoint 2 of
// docs/codegen-roadmap.md).
//
// Input: an MFunction whose registers are all physical and whose frame
// objects are resolved (no .Frame flags). Output: the function's code
// appended to the text section, its symbol defined, and relocations for
// global addresses and calls.
//
// Two passes over the function:
//   1. layout: the byte offset of every block, from fixed instruction sizes
//      (li has a known expansion length, la and call are 8 bytes, a j to
//      the next block is dropped);
//   2. encode: pseudos are expanded, branch and jal offsets computed from
//      the layout; la and call sites are recorded as fixups.
//
// After the last function, emit_finish settles the fixups the way the
// assembler does: a la or call whose target is a local symbol in the same
// section is resolved here (the offset is known, no relocation); any other
// target gets relocations (PCREL_HI20 + PCREL_LO12_I with a .Lpcrel_hiN
// label, or CALL_PLT). Global symbols always keep their relocation, since
// the linker may bind them elsewhere.
//
// Branches are not relaxed yet: an out-of-range branch is a fatal error.

import "core:encoding/endian"
import "core:fmt"

import "../../obj"

Emitter :: struct {
	o:        ^obj.Object,
	text:     obj.Section_Id,
	n_labels: u32, // .Lpcrel_hiN counter, per object like the assembler's
	fixups:   [dynamic]Fixup,
	finished: bool,
}

Fixup_Kind :: enum u8 {
	Pcrel, // auipc rd + addi rd, rd (la)
	Call,  // auipc ra + jalr ra, ra (call)
}

// An auipc pair whose immediates depend on where its symbol ends up.
Fixup :: struct {
	kind:   Fixup_Kind,
	offset: u64, // of the auipc, in the text section
	sym:    obj.Symbol_Id,
	addend: i64,
	label:  u32, // Pcrel: number of its .Lpcrel_hi label
}

// --- li: constant materialization ---
//
// Same sequences as LLVM's RISCVMatInt for RV64 without Zba/Zbb/Zbs (what
// llvm-mc emits for `li`), so our objects compare byte for byte with
// llvm-mc's. Up to 8 instructions.

Li_Step :: struct {
	op:  Op, // .Lui, .Addi, .Addiw, .Slli, .Srli or .Xori
	imm: i64,
}

Li_Seq :: struct {
	steps: [8]Li_Step,
	n:     int,
}

@(private)
li_push :: proc(s: ^Li_Seq, op: Op, imm: i64) {
	assert(s.n < len(s.steps), "li sequence longer than 8 instructions")
	s.steps[s.n] = {op, imm}
	s.n += 1
}

@(private)
sext :: #force_inline proc(v: i64, bits: uint) -> i64 {
	shift := 64 - bits
	return (v << shift) >> shift
}

@(private)
is_int :: #force_inline proc(v: i64, bits: uint) -> bool {
	return fits_signed(v, bits)
}

@(private)
ctz :: proc(v: u64) -> uint {
	if v == 0 {
		return 64
	}
	n: uint
	x := v
	for x & 1 == 0 {
		x >>= 1
		n += 1
	}
	return n
}

@(private)
clz :: proc(v: u64) -> uint {
	if v == 0 {
		return 64
	}
	n: uint
	x := v
	for x & (1 << 63) == 0 {
		x <<= 1
		n += 1
	}
	return n
}

// RISCVMatInt::generateInstSeqImpl.
@(private)
li_impl :: proc(val: i64, s: ^Li_Seq) {
	if is_int(val, 32) {
		// lui + addi(w), with the +0x800 carry: addi sign-extends its 12-bit
		// immediate, so a negative lo12 needs hi20 one larger.
		hi20 := ((val + 0x800) >> 12) & 0xFFFFF
		lo12 := sext(val, 12)
		if hi20 != 0 {
			li_push(s, .Lui, hi20)
		}
		if lo12 != 0 || hi20 == 0 {
			// lui sign-extends bit 31. addiw (32-bit add, result
			// sign-extended) is needed only when lui + lo12 leaves the
			// 32-bit range, e.g. 0x7fffffff = lui 0x80000 + -1; otherwise
			// addi gives the same value. LLVM picks addi then too.
			op := Op.Addi
			if hi20 != 0 && !is_int(sext(hi20 << 12, 32) + lo12, 32) {
				op = .Addiw
			}
			li_push(s, op, lo12)
		}
		return
	}

	// 64-bit: peel off the low 12 bits (added back last with addi), shift
	// out trailing zeros, materialize the rest recursively.
	lo12 := sext(val, 12)
	v := i64(u64(val) - u64(lo12))
	shift: uint
	if !is_int(v, 32) {
		shift = ctz(u64(v))
		v >>= shift // arithmetic
		// If the rest does not fit in 12 bits, shift less so lui can
		// produce the low zeros.
		if shift > 12 && !is_int(v, 12) && is_int(i64(u64(v) << 12), 32) {
			shift -= 12
			v = i64(u64(v) << 12)
		}
	}
	li_impl(v, s)
	if shift != 0 {
		li_push(s, .Slli, i64(shift))
	}
	if lo12 != 0 {
		li_push(s, .Addi, lo12)
	}
}

// generateInstSeqLeadingZeros: for positive val, build val shifted left
// (low bits filled with ones, then with zeros) and finish with srli. Replaces
// res when shorter, or when res is empty and the result fits in 8.
@(private)
li_leading_zeros :: proc(val: i64, res: ^Li_Seq) {
	assert(val > 0)
	lz := clz(u64(val))
	shifted := (u64(val) << lz) | ((u64(1) << lz) - 1)
	try :: proc(v: u64, lz: uint, res: ^Li_Seq) {
		tmp: Li_Seq
		li_impl(i64(v), &tmp)
		if tmp.n + 1 < res.n || (res.n == 0 && tmp.n < 8) {
			li_push(&tmp, .Srli, i64(lz))
			res^ = tmp
		}
	}
	try(shifted, lz, res)
	try(shifted & ~((u64(1) << lz) - 1), lz, res) // low bits zero instead
}

// RISCVMatInt::generateInstSeq, base-ISA parts (everything guarded by Zba,
// Zbb, Zbs, Zbkb, P or vendor extensions is left out: rv64imd has none).
li_sequence :: proc(val: i64) -> Li_Seq {
	res: Li_Seq
	li_impl(val, &res)

	// Trailing zeros with nonzero low bits: build the value without them
	// and finish with slli, if that is shorter.
	if val & 0xFFF != 0 && val & 1 == 0 && res.n >= 2 {
		tz := ctz(u64(val))
		shifted := val >> tz
		// LLVM also takes this form when the shifted value fits in 6 bits
		// (c.li + c.slli), without checking for the C extension, "to
		// minimize differences in generated code". Same here, to match.
		compressible := is_int(shifted, 6)
		tmp: Li_Seq
		li_impl(shifted, &tmp)
		if tmp.n + 1 < res.n || compressible {
			li_push(&tmp, .Slli, i64(tz))
			res = tmp
		}
	}

	if res.n <= 2 {
		return res
	}

	// Low 13 bits like 0x17ff: add 1 - 0x800 + ... so the rest gets more
	// trailing zeros, and restore with a final addi (often two addis end
	// the sequence: the recursion peels off -0x800, this adds the rest).
	if val & 0xFFF != 0 && val & 0x1800 == 0x1000 {
		imm12 := -(0x800 - (val & 0xFFF))
		tmp: Li_Seq
		li_impl(val - imm12, &tmp)
		if tmp.n + 1 < res.n {
			li_push(&tmp, .Addi, imm12)
			res = tmp
		}
	}

	if val > 0 && res.n > 2 {
		li_leading_zeros(val, &res)
	}

	// Negative: invert, use the leading-zeros forms, finish with xori -1.
	if val < 0 && res.n > 3 {
		tmp: Li_Seq
		li_leading_zeros(i64(~u64(val)), &tmp)
		if tmp.n != 0 && tmp.n + 1 < res.n {
			li_push(&tmp, .Xori, -1)
			res = tmp
		}
	}
	return res
}

// --- sizes and layout ---

// True for a J to the block that follows in layout: emitted as nothing.
@(private)
is_fallthrough :: proc(inst: ^MInst, block: u32) -> bool {
	return inst.pseudo == .J && inst.block == block + 1
}

// Encoded size in bytes of one instruction in block `block`.
inst_size :: proc(inst: ^MInst, block: u32) -> u64 {
	switch inst.pseudo {
	case .Li:
		seq := li_sequence(inst.imm)
		return u64(4 * seq.n)
	case .La, .Call:
		return 8
	case .J:
		return 0 if is_fallthrough(inst, block) else 4
	case .Call_Ind, .Mv, .Ret, .None:
		return 4
	}
	unreachable()
}

// --- encoding ---

@(private)
emit_fatal :: proc(f: ^MFunction, format: string, args: ..any) -> ! {
	msg := fmt.tprintf(format, ..args)
	fmt.panicf("emit: %s in %s", msg, f.name)
}

// Encoder register number of an operand that must be present and physical.
@(private)
need :: proc(f: ^MFunction, r: Reg, what: string) -> u8 {
	if r == NO_REG {
		emit_fatal(f, "missing %s operand", what)
	}
	if !is_physical(r) {
		emit_fatal(f, "virtual register v%d reached emit", u32(r - VREG_BASE))
	}
	return reg_num(r)
}

@(private)
word :: proc(e: ^Emitter, op: Op, rd, rs1, rs2: u8, imm: i64, rm: u8 = 0) -> u64 {
	return obj.append_u32(e.o, e.text, encode(op, rd, rs1, rs2, imm, rm))
}

// Settles every la and call fixup; call once, after the last
// emit_function of the object and before obj.write.
emit_finish :: proc(e: ^Emitter) {
	assert(!e.finished, "emit_finish called twice")
	e.finished = true
	data := e.o.sections[e.text].data[:]
	for fx in e.fixups {
		s := e.o.symbols[fx.sym]
		if s.bind == .Local && s.section == e.text {
			// Same section, fixed distance: patch the immediates.
			delta := i64(s.value) + fx.addend - i64(fx.offset)
			assert(fits_signed(delta + 0x800, 32), "pc-relative offset out of the +/-2 GiB range")
			hi20 := u32((delta + 0x800) >> 12) & 0xFFFFF
			lo12 := u32(sext(delta, 12)) & 0xFFF
			auipc := endian.unchecked_get_u32le(data[fx.offset:])
			endian.unchecked_put_u32le(data[fx.offset:], auipc | hi20 << 12)
			second := endian.unchecked_get_u32le(data[fx.offset + 4:])
			endian.unchecked_put_u32le(data[fx.offset + 4:], second | lo12 << 20)
			continue
		}
		switch fx.kind {
		case .Pcrel:
			obj.add_reloc(e.o, e.text, fx.offset, .Pcrel_Hi20, fx.sym, fx.addend)
			label := obj.add_symbol(e.o, fmt.aprintf(".Lpcrel_hi%d", fx.label), e.text, fx.offset)
			obj.add_reloc(e.o, e.text, fx.offset + 4, .Pcrel_Lo12_I, label)
		case .Call:
			obj.add_reloc(e.o, e.text, fx.offset, .Call_Plt, fx.sym)
		}
	}
	clear(&e.fixups)
}

// Appends f's code to the text section and defines f.sym (if set) as a
// function symbol covering it.
emit_function :: proc(e: ^Emitter, f: ^MFunction) {
	obj.align_section(e.o, e.text, 4)
	start := obj.section_size(e.o, e.text)

	// Pass 1: block offsets relative to the function start.
	block_off := make([]u64, len(f.blocks), context.temp_allocator)
	off: u64
	for b in 0 ..< u32(len(f.blocks)) {
		block_off[b] = off
		for &inst in block_insts(f, b) {
			off += inst_size(&inst, b)
		}
	}
	size := off

	// Pass 2: encode.
	for b in 0 ..< u32(len(f.blocks)) {
		for &inst in block_insts(f, b) {
			here := obj.section_size(e.o, e.text) - start
			if .Frame in inst.flags {
				emit_fatal(f, "unresolved frame object operand")
			}
			switch inst.pseudo {
			case .None:
				emit_real(e, f, &inst, here, block_off)
			case .Li:
				rd := need(f, inst.rd, "li destination")
				seq := li_sequence(inst.imm)
				src: u8 = 0 // first step reads x0 (addi) or nothing (lui)
				for step in seq.steps[:seq.n] {
					if step.op == .Lui {
						word(e, .Lui, rd, 0, 0, step.imm)
					} else {
						word(e, step.op, rd, src, 0, step.imm)
					}
					src = rd
				}
			case .La:
				rd := need(f, inst.rd, "la destination")
				if inst.sym == NO_SYM {
					emit_fatal(f, "la without a symbol")
				}
				at := word(e, .Auipc, rd, 0, 0, 0)
				word(e, .Addi, rd, rd, 0, 0)
				append(&e.fixups, Fixup{.Pcrel, at, inst.sym, inst.imm, e.n_labels})
				e.n_labels += 1
			case .Call:
				if inst.sym == NO_SYM {
					emit_fatal(f, "call without a symbol")
				}
				at := word(e, .Auipc, reg_num(RA), 0, 0, 0)
				word(e, .Jalr, reg_num(RA), reg_num(RA), 0, 0)
				append(&e.fixups, Fixup{.Call, at, inst.sym, 0, 0})
			case .Call_Ind:
				word(e, .Jalr, reg_num(RA), need(f, inst.rs1, "call target"), 0, 0)
			case .Mv:
				rd := need(f, inst.rd, "mv destination")
				rs := need(f, inst.rs1, "mv source")
				if reg_class(f, inst.rd) == .Fp {
					word(e, .Fsgnj_D, rd, rs, rs, 0)
				} else {
					word(e, .Addi, rd, rs, 0, 0)
				}
			case .J:
				if !is_fallthrough(&inst, b) {
					word(e, .Jal, 0, 0, 0, branch_offset(f, &inst, here, block_off, 21))
				}
			case .Ret:
				word(e, .Jalr, 0, reg_num(RA), 0, 0)
			}
		}
	}
	emitted := obj.section_size(e.o, e.text) - start
	assert(emitted == size, "emit: layout and encoding disagree on the function size")

	if f.sym != NO_SYM {
		s := &e.o.symbols[f.sym]
		s.section = e.text
		s.value = start
		s.size = size
		s.kind = .Func
	}
}

@(private)
branch_offset :: proc(f: ^MFunction, inst: ^MInst, here: u64, block_off: []u64, bits: uint) -> i64 {
	if inst.block == NO_BLOCK || int(inst.block) >= len(block_off) {
		emit_fatal(f, "branch to an invalid block")
	}
	d := i64(block_off[inst.block]) - i64(here)
	if !fits_signed(d, bits) {
		emit_fatal(f, "branch offset %d out of range (branch relaxation is not implemented yet)", d)
	}
	return d
}

@(private)
emit_real :: proc(e: ^Emitter, f: ^MFunction, inst: ^MInst, here: u64, block_off: []u64) {
	info := INFO[inst.op]
	rm: u8 = inst.rm if info.format == .R_Rm || info.format == .R1_Rm else 0
	switch info.format {
	case .R, .R_Rm:
		word(e, inst.op, need(f, inst.rd, "rd"), need(f, inst.rs1, "rs1"), need(f, inst.rs2, "rs2"), 0, rm)
	case .R1, .R1_Rm:
		word(e, inst.op, need(f, inst.rd, "rd"), need(f, inst.rs1, "rs1"), 0, 0, rm)
	case .I, .Shift64, .Shift32:
		word(e, inst.op, need(f, inst.rd, "rd"), need(f, inst.rs1, "rs1"), 0, inst.imm)
	case .S:
		word(e, inst.op, 0, need(f, inst.rs1, "base"), need(f, inst.rs2, "value"), inst.imm)
	case .B:
		d := branch_offset(f, inst, here, block_off, 13)
		word(e, inst.op, 0, need(f, inst.rs1, "rs1"), need(f, inst.rs2, "rs2"), d)
	case .U:
		word(e, inst.op, need(f, inst.rd, "rd"), 0, 0, inst.imm)
	case .J:
		d := branch_offset(f, inst, here, block_off, 21)
		word(e, inst.op, need(f, inst.rd, "rd"), 0, 0, d)
	case .Fixed:
		word(e, inst.op, 0, 0, 0, 0)
	}
}
