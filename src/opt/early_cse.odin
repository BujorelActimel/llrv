package opt

// early-cse: removes instructions that recompute a value already available,
// walking the dominator tree (LLVM's EarlyCSE, with the memory part that
// needs no alias analysis only):
//   - simplification first (simplify.odin): an instruction whose value is
//     an operand, another value or a constant is replaced by it;
//   - pure expressions (arithmetic, compares, casts, select, getelementptr):
//     a second instruction with the same opcode, type, predicate and
//     operands, in a block the first one dominates, is replaced by the first.
//     Commutative operands are put in a fixed order first. The instruction
//     kept loses the flags the two do not share (nsw, nuw, exact, inbounds,
//     disjoint, nneg), so it is never more poison-prone than either was;
//   - loads: a load of the same address and type as an earlier load (or the
//     value of an earlier store to it) is replaced, if no instruction that
//     may write memory came in between. That is tracked by a generation
//     number, bumped by stores, calls that may write, volatile and atomic
//     accesses, and on entering a block with several predecessors (another
//     path may have written). Volatile and atomic loads are never replaced.
//     No alias analysis: any write ends every available load (the pass
//     study found TBAA worth about 0.1 point, docs/measurements.md).
//
// Data: one flat open-addressing hash table for expressions and loads, with
// an undo log; leaving a dominator-tree node pops what it added. Removals
// happen in reverse insertion order, which keeps linear probing valid.
// Replacements go through an ir.Replacements table and are applied in one
// scan; replaced instructions are then removed.

import "../ir"

@(init)
register_early_cse :: proc "contextless" () {
	register_function_pass("early-cse", "remove recomputed expressions and redundant loads along the dominator tree", early_cse)
}

// A hashed key: what an instruction computes. For loads, op is .Load and
// ops[0] the address; the entry's generation must match too.
@(private = "file")
Cse_Key :: struct {
	op:   ir.Opcode,
	sub:  u8,
	type: ir.Type_Id,
	ops:  [3]ir.Value,
}

@(private = "file")
Cse_Entry :: struct {
	key:   Cse_Key,
	value: ir.Value, // the instruction (or stored value) that provides it
	gen:   u32,      // loads: the memory generation it is valid in
	used:  bool,
}

@(private = "file")
Undo :: struct {
	slot: u32,
	old:  Cse_Entry, // what the slot held before (used = false if empty)
}

@(private = "file")
Cse_Table :: struct {
	slots: []Cse_Entry,
	mask:  u32,
	undo:  [dynamic]Undo,
}

@(private = "file")
hash_key :: proc(k: ^Cse_Key) -> u32 {
	h := u64(k.op) | u64(k.sub) << 8 | u64(k.type) << 16
	h = h * 0x9E37_79B9_7F4A_7C15
	for o in k.ops {
		h = (h ~ u64(o)) * 0x9E37_79B9_7F4A_7C15
	}
	return u32(h >> 32)
}

@(private = "file")
key_eq :: #force_inline proc(a, b: ^Cse_Key) -> bool {
	return a.op == b.op && a.sub == b.sub && a.type == b.type && a.ops == b.ops
}

// The slot holding k, or the empty slot where it would go.
@(private = "file")
find_slot :: proc(t: ^Cse_Table, k: ^Cse_Key) -> u32 {
	i := hash_key(k) & t.mask
	for t.slots[i].used && !key_eq(&t.slots[i].key, k) {
		i = (i + 1) & t.mask
	}
	return i
}

// Sets k's entry, remembering what the slot held for the scope pop.
@(private = "file")
table_set :: proc(t: ^Cse_Table, k: ^Cse_Key, value: ir.Value, gen: u32) {
	i := find_slot(t, k)
	append(&t.undo, Undo{i, t.slots[i]})
	t.slots[i] = Cse_Entry{k^, value, gen, true}
}

@(private = "file")
table_pop_to :: proc(t: ^Cse_Table, n: int) {
	for len(t.undo) > n {
		u := pop(&t.undo)
		t.slots[u.slot] = u.old
	}
}

@(private = "file")
COMMUTATIVE :: bit_set[ir.Opcode]{.Add, .Mul, .And, .Or, .Xor, .FAdd, .FMul}

// The key of a pure instruction (operands resolved through the replacements
// made so far), ok false if the instruction is not one this pass merges.
@(private = "file")
pure_key :: proc(inst: ^ir.Inst, repl: ^ir.Replacements) -> (k: Cse_Key, ok: bool) {
	#partial switch inst.op {
	case .Add ..= .FRem, .FNeg, .ICmp, .FCmp, .Trunc ..= .BitCast, .Select, .Gep:
	case:
		return {}, false
	}
	k.op, k.sub, k.type = inst.op, inst.sub, inst.type
	for o, i in inst.ops {
		k.ops[i] = ir.resolve_replacement(repl, o) if o != ir.NONE else ir.NONE
	}
	if inst.op in COMMUTATIVE && u32(k.ops[1]) < u32(k.ops[0]) {
		k.ops[0], k.ops[1] = k.ops[1], k.ops[0]
	}
	if inst.op == .ICmp {
		p := ir.ICmp_Pred(inst.sub)
		if (p == .Eq || p == .Ne) && u32(k.ops[1]) < u32(k.ops[0]) {
			k.ops[0], k.ops[1] = k.ops[1], k.ops[0]
		}
	}
	return k, true
}

// Does the instruction possibly write memory (or order it, for atomics)?
@(private = "file")
writes_memory :: proc(m: ^ir.Module, f: ^ir.Function, inst: ^ir.Inst) -> bool {
	#partial switch inst.op {
	case .Store:
		return true
	case .Load:
		return .Volatile in inst.flags || inst.sub != u8(ir.Ordering.Not_Atomic)
	case .Call:
		if .Returns_Twice in inst.flags {
			return true
		}
		callee := ir.call_callee(f, inst)
		if ir.value_tag(callee) == .Global {
			attrs := m.globals[ir.value_index(callee)].fn_attrs
			return !(.Mem_None in attrs || .Mem_Read in attrs)
		}
		return true
	}
	return false
}

// Simplify each instruction before hashing it (simplify.odin); off with
// -no-cse-simplify, to measure what the simplification adds.
early_cse_simplify := true

POISON_FLAGS :: ir.Inst_Flags{.Nuw, .Nsw, .Exact, .Inbounds, .Nneg, .Disjoint}

early_cse :: proc(ctx: ^Pass_Context, m: ^ir.Module, f: ^ir.Function) -> (changed: bool) {
	if f.first_block == ir.NO_INDEX {
		return false
	}
	cfg := ir.build_cfg(f, context.temp_allocator)
	dt := ir.build_dom_tree(f, &cfg, context.temp_allocator)
	repl := ir.make_replacements(f, context.temp_allocator)

	n := len(f.insts)
	size := u32(64)
	for size < u32(2 * n) {
		size <<= 1
	}
	t := Cse_Table{slots = make([]Cse_Entry, size, context.temp_allocator), mask = size - 1}
	t.undo = make([dynamic]Undo, 0, 256, context.temp_allocator)

	dead := make([dynamic]u32, context.temp_allocator)
	exprs, loads, simplified: i64

	// iterative preorder walk of the dominator tree; each frame remembers
	// the undo-log size to pop back to and the generation to restore
	Frame :: struct {
		b:       u32,
		next:    u32, // next child to visit
		undo:    int,
		gen:     u32,
	}
	stack := make([dynamic]Frame, 0, 64, context.temp_allocator)
	gen: u32 = 1
	next_gen: u32 = 2

	visit :: proc(m: ^ir.Module, f: ^ir.Function, b: u32, t: ^Cse_Table, repl: ^ir.Replacements, dead: ^[dynamic]u32,
	              gen: ^u32, next_gen: ^u32, exprs, loads, simplified: ^i64) {
		for ii := f.blocks[b].first; ii != ir.NO_INDEX; ii = f.nodes[ii].next {
			inst := &f.insts[ii]
			if early_cse_simplify {
				if v, ok := simplify_inst(m, f, ii, repl); ok {
					ir.set_replacement(repl, ii, v)
					append(dead, ii)
					simplified^ += 1
					continue
				}
			}
			if k, ok := pure_key(inst, repl); ok {
				i := find_slot(t, &k)
				if t.slots[i].used {
					first := t.slots[i].value
					ir.set_replacement(repl, ii, first)
					f.insts[ir.value_index(first)].flags &~= POISON_FLAGS - (inst.flags & POISON_FLAGS)
					append(dead, ii)
					exprs^ += 1
				} else {
					table_set(t, &k, ir.make_value(.Inst, ii), 0)
				}
				continue
			}
			if inst.op == .Load && .Volatile not_in inst.flags && inst.sub == u8(ir.Ordering.Not_Atomic) {
				k := Cse_Key{op = .Load, type = inst.type, ops = {ir.resolve_replacement(repl, inst.ops[0]), ir.NONE, ir.NONE}}
				i := find_slot(t, &k)
				if t.slots[i].used && t.slots[i].gen == gen^ {
					ir.set_replacement(repl, ii, t.slots[i].value)
					append(dead, ii)
					loads^ += 1
				} else {
					table_set(t, &k, ir.make_value(.Inst, ii), gen^)
				}
				continue
			}
			if writes_memory(m, f, inst) {
				gen^ = next_gen^
				next_gen^ += 1
				// a plain store makes its value available at the new generation
				if inst.op == .Store && .Volatile not_in inst.flags && inst.sub == u8(ir.Ordering.Not_Atomic) {
					val := ir.resolve_replacement(repl, inst.ops[0])
					k := Cse_Key{op = .Load, type = ir.value_type(m, f, val), ops = {ir.resolve_replacement(repl, inst.ops[1]), ir.NONE, ir.NONE}}
					table_set(t, &k, val, gen^)
				}
			}
		}
	}

	entry := cfg.rpo[0]
	visit(m, f, entry, &t, &repl, &dead, &gen, &next_gen, &exprs, &loads, &simplified)
	append(&stack, Frame{entry, 0, len(t.undo), gen})
	for len(stack) > 0 {
		top := &stack[len(stack) - 1]
		kids := ir.dom_children(&dt, top.b)
		if top.next >= u32(len(kids)) {
			pop(&stack)
			if len(stack) > 0 {
				parent := &stack[len(stack) - 1]
				table_pop_to(&t, parent.undo)
				gen = parent.gen
			}
			continue
		}
		c := kids[top.next]
		top.next += 1
		// back at the parent's state (a sibling may have changed it)
		table_pop_to(&t, top.undo)
		gen = top.gen
		if len(ir.predecessors(&cfg, c)) != 1 {
			gen = next_gen // another path may have written memory
			next_gen += 1
		}
		visit(m, f, c, &t, &repl, &dead, &gen, &next_gen, &exprs, &loads, &simplified)
		append(&stack, Frame{c, 0, len(t.undo), gen})
	}

	if len(dead) == 0 {
		return false
	}
	ir.apply_replacements(f, &repl)
	for ii in dead {
		ir.remove_inst(f, ii)
	}
	count(ctx, "expressions removed", exprs)
	count(ctx, "loads removed", loads)
	count(ctx, "instructions simplified", simplified)
	return true
}
