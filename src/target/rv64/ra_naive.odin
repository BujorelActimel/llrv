package rv64

// Placeholder register allocation: every virtual register lives in its own
// 8-byte stack slot (docs/codegen-roadmap.md, section 4). Each use is
// loaded into a scratch register right before the instruction, each def is
// stored right after it:
//
//   add v5, v3, v4   ->   ld t0, slot3; ld t1, slot4; add t2, t0, t1; sd t2, slot5
//
// No liveness, one linear pass. Correct by construction and slow on
// purpose: it is what the M3 linear-scan allocator replaces. Scratch
// registers are t0-t2 / ft0-ft2, never a0-a7, which carry call arguments
// between their setup and the call. Physical operands are left alone.

// Scratch registers by operand position: uses take [0] and [1], the def [2].
@(private)
SCRATCH_INT := [3]Reg{T0, T1, T2}
@(private)
SCRATCH_FP := [3]Reg{FT0, FT1, FT2}

regalloc_naive :: proc(f: ^MFunction) {
	slot := make([]u32, len(f.vreg_class), context.temp_allocator)
	for &s in slot {
		s = max(u32)
	}
	slot_of :: proc(f: ^MFunction, slot: []u32, r: Reg) -> u32 {
		i := r - VREG_BASE
		if slot[i] == max(u32) {
			slot[i] = new_frame_object(f, 8, 8)
		}
		return slot[i]
	}
	scratch :: proc(f: ^MFunction, r: Reg, pos: int) -> Reg {
		return SCRATCH_FP[pos] if reg_class(f, r) == .Fp else SCRATCH_INT[pos]
	}
	reload :: proc(out: ^[dynamic]MInst, f: ^MFunction, slot: []u32, r: Reg, into: Reg) {
		op := Op.Fld if reg_class(f, r) == .Fp else Op.Ld
		append(out, mk_frame(mk_i(op, into, NO_REG, 0), slot_of(f, slot, r)))
	}

	out := make([dynamic]MInst, 0, 2 * len(f.insts))
	blocks := make([dynamic]MBlock, 0, len(f.blocks))
	for b in 0 ..< u32(len(f.blocks)) {
		first := u32(len(out))
		for inst in block_insts(f, b) {
			n := inst
			// Uses: rs1 (unless it is a frame object index) and rs2. In MIR
			// rd is only ever a def.
			if .Frame not_in n.flags && is_virtual(n.rs1) {
				s := scratch(f, n.rs1, 0)
				reload(&out, f, slot, n.rs1, s)
				n.rs1 = s
			}
			if is_virtual(n.rs2) {
				s := scratch(f, n.rs2, 1)
				reload(&out, f, slot, n.rs2, s)
				n.rs2 = s
			}
			def := NO_REG
			if is_virtual(n.rd) {
				def = n.rd
				n.rd = scratch(f, def, 2)
			}
			append(&out, n)
			if def != NO_REG {
				op := Op.Fsd if reg_class(f, def) == .Fp else Op.Sd
				append(&out, mk_frame(mk_store(op, n.rd, NO_REG, 0), slot_of(f, slot, def)))
			}
		}
		append(&blocks, MBlock{first, u32(len(out)) - first})
	}
	delete(f.insts)
	delete(f.blocks)
	f.insts = out
	f.blocks = blocks
	check_physical(f)
}

// Machine check after register allocation: no virtual register is left.
// (Grows into the full checker of CLAUDE.md section 5.7 with M3.)
check_physical :: proc(f: ^MFunction) {
	for &inst in f.insts {
		ops := operands(&inst)
		for r in ([3]Reg{ops.def, ops.uses[0], ops.uses[1]}) {
			if is_virtual(r) {
				cg_fail("regalloc: @%s: virtual register left after allocation", f.name)
			}
		}
	}
}
