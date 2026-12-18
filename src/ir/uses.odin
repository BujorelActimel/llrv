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

// Number of uses of every instruction result, indexed by instruction id.
// Counts each operand slot, so `add %x, %x` uses %x twice; a phi that uses
// itself counts as a use. Only instructions in the layout are scanned:
// removed instructions use nothing. One linear scan; recompute after edits.
use_counts :: proc(f: ^Function, allocator := context.allocator) -> []u32 {
	counts := make([]u32, len(f.insts), allocator)
	for bi := f.first_block; bi != NO_INDEX; bi = f.blocks[bi].next {
		for ii := f.blocks[bi].first; ii != NO_INDEX; ii = f.nodes[ii].next {
			a, b := inst_operands(f, &f.insts[ii])
			for v in a {
				if value_tag(v) == .Inst { counts[value_index(v)] += 1 }
			}
			for v in b {
				if value_tag(v) == .Inst { counts[value_index(v)] += 1 }
			}
		}
	}
	return counts
}

// Replaces every use of old with new in f and returns the number of operand
// slots changed. One linear scan over the function: fine for a few
// replacements, quadratic for many. A pass that replaces values in bulk
// records them in a Replacements table and calls apply_replacements once.
replace_all_uses :: proc(f: ^Function, old, new: Value) -> int {
	n := 0
	for bi := f.first_block; bi != NO_INDEX; bi = f.blocks[bi].next {
		for ii := f.blocks[bi].first; ii != NO_INDEX; ii = f.nodes[ii].next {
			a, b := inst_operands(f, &f.insts[ii])
			for &v in a {
				if v == old { v = new; n += 1 }
			}
			for &v in b {
				if v == old { v = new; n += 1 }
			}
		}
	}
	return n
}

// Deferred replacement of instruction results: table[i] is the value that
// replaces instruction i, or NONE. Entries may chain (a -> b -> c); uses of
// a end up as c. Used by passes that replace many values (mem2reg's
// trivial-phi removal, CSE), so all uses are rewritten in one scan.
Replacements :: struct {
	table: []Value,
}

make_replacements :: proc(f: ^Function, allocator := context.allocator) -> Replacements {
	table := make([]Value, len(f.insts), allocator)
	for &v in table { v = NONE }
	return Replacements{table}
}

// Makes room for instruction ids below n, for instructions created after
// make_replacements (mem2reg replaces phis it created itself).
grow_replacements :: proc(r: ^Replacements, n: int, allocator := context.allocator) {
	if n <= len(r.table) {
		return
	}
	size := max(n, 2 * len(r.table))
	table := make([]Value, size, allocator)
	copy(table, r.table)
	for &v in table[len(r.table):] {
		v = NONE
	}
	r.table = table
}

// Records that every use of instruction i becomes v. v may itself be
// replaced later; a chain that leads back to i is a bug in the caller.
// Removing i from the layout stays the caller's job.
set_replacement :: proc(r: ^Replacements, i: u32, v: Value) {
	assert(v != make_value(.Inst, i), "instruction replaced by itself")
	r.table[i] = v
}

// The value v stands for after all recorded replacements. Shortens the
// chain it walks, so repeated lookups stay cheap.
resolve_replacement :: proc(r: ^Replacements, v: Value) -> Value {
	x := v
	steps := 0
	for value_tag(x) == .Inst && int(value_index(x)) < len(r.table) && r.table[value_index(x)] != NONE {
		x = r.table[value_index(x)]
		steps += 1
		assert(steps <= len(r.table), "cycle in replacements")
	}
	// point every entry on the walked chain straight at the end
	y := v
	for value_tag(y) == .Inst && int(value_index(y)) < len(r.table) && r.table[value_index(y)] != NONE {
		next := r.table[value_index(y)]
		r.table[value_index(y)] = x
		y = next
	}
	return x
}

// Rewrites every operand in f through r, in one scan. Returns the number of
// operand slots changed. Instructions created after make_replacements have
// ids past the table and are never replaced, but their operands are
// rewritten like any other.
apply_replacements :: proc(f: ^Function, r: ^Replacements) -> int {
	n := 0
	for bi := f.first_block; bi != NO_INDEX; bi = f.blocks[bi].next {
		for ii := f.blocks[bi].first; ii != NO_INDEX; ii = f.nodes[ii].next {
			a, b := inst_operands(f, &f.insts[ii])
			for &v in a {
				w := resolve_replacement(r, v)
				if w != v { v = w; n += 1 }
			}
			for &v in b {
				w := resolve_replacement(r, v)
				if w != v { v = w; n += 1 }
			}
		}
	}
	return n
}
