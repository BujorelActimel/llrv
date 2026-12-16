package ir

// Operands of an instruction, for passes that read or rewrite them without
// decoding the per-opcode layout (ir.odin, comment above Inst).
//
// Phi, switch and call keep their operands in Function.extra, next to raw
// numbers that are not values: the start and count stored in ops[], the
// function type of a call, and the argument and return attributes after a
// call's arguments. This is the one place that knows which slots hold values.
//
// Returns two slices, one into inst.ops and one into f.extra (at most one is
// non-empty). They alias the instruction: writing through them changes its
// operands. Block references (branch targets, phi incoming blocks, switch
// destinations) are included; they have tag .Block, so a pass that only wants
// data operands skips them. Both slices become invalid when f.insts or
// f.extra grows (appending an instruction or a phi, switch or call).
inst_operands :: proc(f: ^Function, inst: ^Inst) -> (inline: []Value, extra: []Value) {
	switch inst.op {
	case .Invalid, .Alloca, .Unreachable:
		return nil, nil
	case .Add ..= .FRem, .ICmp, .FCmp, .Store:
		return inst.ops[:2], nil
	case .FNeg, .Trunc ..= .IntToPtr, .Load, .Br:
		return inst.ops[:1], nil
	case .Select, .Cond_Br:
		return inst.ops[:], nil
	case .Gep:
		// one or two indices; the parser rejects zero and more than two
		return inst.ops[:3 if inst.ops[2] != NONE else 2], nil
	case .Ret:
		return inst.ops[:0 if inst.ops[0] == NONE else 1], nil
	case .Phi:
		s := u32(inst.ops[0])
		return nil, f.extra[s:s + 2 * phi_count(inst)]
	case .Switch:
		s := u32(inst.ops[0])
		return nil, f.extra[s:s + 2 + 2 * switch_cases(inst)]
	case .Call:
		s := u32(inst.ops[0])
		return nil, f.extra[s:s + 1 + call_nargs(inst)] // callee, arguments
	}
	return nil, nil
}
