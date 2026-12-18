package opt

// jump-threading: an edge P -> B whose branch outcome in B is already known
// on that edge goes straight to the successor B would take. Two ways the
// outcome is known:
//   - B branches on a phi of B (or an icmp of such a phi and a constant)
//     whose value from P is a constant: clang's `a && b` and `a || b` give
//     `phi i1 [false, %x], [%c, %y]`, then a branch on it;
//   - B switches on a phi of B whose value from P is a constant: clang's
//     cleanup blocks (`switch i32 %cleanup.dest`, a phi of constants after
//     mem2reg), the pattern behind most of LLVM's gain on SQLite;
//   - B branches on a value C that P's own terminator already branches on,
//     and P reaches B only through C's true (or only its false) edge; or,
//     walking back from P through blocks with a single predecessor (at most
//     CHAIN_MAX), a block that branches on C was left through one side only:
//     every path to P took that side (`while (p && p->x != k)` tests
//     p != null again after the loop).
// Two ways to send P past B:
//   - bypass: B holds nothing but phis, at most the compare feeding the
//     branch, and the branch, and its values are used only inside B or by
//     its successors' phis: P jumps to the target directly, no code copied;
//   - copy: otherwise, if B has at most DUP_MAX other instructions (LLVM's
//     threshold is 6 too), P gets its own copy of B ending in a jump to the
//     target. Values of B used elsewhere now have two definitions; SSA is
//     repaired by giving each a stack slot (B and every copy store into it,
//     uses outside load from it) and running mem2reg once per round, which
//     places the phis where the definitions meet.
// The target's phis get an entry for P (or the copy), translated through
// B's phis. Loop headers are never threaded (as in LLVM: threading into or
// past a header can make the loop irreducible). Repeated until nothing
// changes; blocks left without predecessors are removed. The pass study
// (docs/measurements.md) found LLVM's jump threading worth +3.0 points on
// top of llrv's pipeline.

import "../ir"

@(init)
register_jump_thread :: proc "contextless" () {
	register_function_pass("jump-threading", "send edges whose branch outcome is known past the branch block", jump_thread)
}

@(private = "file")
CHAIN_MAX :: 8

// Instructions (besides phis and the branch) a block may have to be copied.
@(private = "file")
DUP_MAX :: 6

// A value of a copied block that is used elsewhere: its stack slot.
@(private = "file")
Demoted :: struct {
	value: u32, // the instruction in the original block
	slot:  u32, // the alloca
}

@(private = "file")
JT :: struct {
	m:       ^ir.Module,
	f:       ^ir.Function,
	cfg:     ^ir.Cfg,
	dirty:   []bool, // blocks changed this round: the CFG snapshot is stale for them
	escapes: []bool, // value used outside its block other than by a successor's phi on that edge
}

// The value of phi i for incoming block p (first entry), NONE if none.
@(private = "file")
incoming :: proc(f: ^ir.Function, i, p: u32) -> ir.Value {
	inst := &f.insts[i]
	pv := ir.make_value(.Block, p)
	for k in 0 ..< ir.phi_count(inst) {
		if ir.phi_block(f, inst, k) == pv {
			return ir.phi_value(f, inst, k)
		}
	}
	return ir.NONE
}

@(private = "file")
int_const :: proc(m: ^ir.Module, v: ir.Value) -> (i64, bool) {
	if ir.value_tag(v) != .Const || m.consts[ir.value_index(v)].kind != .Int {
		return 0, false
	}
	return i64(m.consts[ir.value_index(v)].val), true
}

@(private = "file")
eval_icmp :: proc(p: ir.ICmp_Pred, a, b: i64) -> bool {
	switch p {
	case .Eq:  return a == b
	case .Ne:  return a != b
	case .Slt: return a < b
	case .Sle: return a <= b
	case .Sgt: return a > b
	case .Sge: return a >= b
	case .Ult: return u64(a) < u64(b)
	case .Ule: return u64(a) <= u64(b)
	case .Ugt: return u64(a) > u64(b)
	case .Uge: return u64(a) >= u64(b)
	}
	return false
}

// Is the branch condition c of block b known on the edge from p? Returns
// the outcome.
@(private = "file")
known_on_edge :: proc(s: ^JT, b, p: u32, c: ir.Value) -> (outcome, known: bool) {
	f, m := s.f, s.m
	if ir.value_tag(c) == .Inst && f.nodes[ir.value_index(c)].block == b {
		ci := ir.value_index(c)
		inst := &f.insts[ci]
		if inst.op == .Phi {
			if k, ok := int_const(m, incoming(f, ci, p)); ok {
				return k & 1 != 0, true
			}
			return false, false
		}
		if inst.op == .ICmp {
			// icmp of a phi of b and a constant
			x, y := inst.ops[0], inst.ops[1]
			resolve :: proc(f: ^ir.Function, b, p: u32, v: ir.Value) -> ir.Value {
				if ir.value_tag(v) == .Inst && f.nodes[ir.value_index(v)].block == b && f.insts[ir.value_index(v)].op == .Phi {
					return incoming(f, ir.value_index(v), p)
				}
				return v
			}
			kx, okx := int_const(m, resolve(f, b, p, x))
			ky, oky := int_const(m, resolve(f, b, p, y))
			if okx && oky {
				return eval_icmp(ir.ICmp_Pred(inst.sub), kx, ky), true
			}
		}
		return false, false
	}
	// p, or a block on the single-predecessor chain above it, branches on
	// the same condition and was left through one side only
	cur, next := p, b
	for _ in 0 ..< CHAIN_MAX {
		if s.dirty[cur] {
			return false, false // its edges changed this round: the snapshot is stale
		}
		t := &f.insts[f.blocks[cur].last]
		if t.op == .Cond_Br && t.ops[0] == c {
			then_b, else_b := ir.value_index(t.ops[1]), ir.value_index(t.ops[2])
			if then_b == next && else_b != next {
				return true, true
			}
			if else_b == next && then_b != next {
				return false, true
			}
			return false, false
		}
		preds := ir.predecessors(s.cfg, cur)
		if len(preds) != 1 || preds[0] == cur {
			return false, false
		}
		cur, next = preds[0], cur
	}
	return false, false
}

// Can block b be bypassed: only phis, at most the compare c, and the
// conditional branch, with no value escaping?
@(private = "file")
bypassable :: proc(s: ^JT, b: u32) -> bool {
	f := s.f
	t := f.blocks[b].last
	c: ir.Value
	#partial switch f.insts[t].op {
	case .Cond_Br: c = f.insts[t].ops[0]
	case .Switch:  c = ir.NONE // only phis may come before a switch
	case:          return false
	}
	for ii := f.blocks[b].first; ii != t; ii = f.nodes[ii].next {
		op := f.insts[ii].op
		if op != .Phi && !(op == .ICmp && ir.make_value(.Inst, ii) == c) {
			return false
		}
		if s.escapes[ii] {
			return false
		}
	}
	return true
}

// Marks every value used outside its own block, except by a phi of a
// successor on the edge from that block.
@(private = "file")
compute_escapes :: proc(s: ^JT) {
	f := s.f
	s.escapes = make([]bool, len(f.insts), context.temp_allocator)
	for bi := f.first_block; bi != ir.NO_INDEX; bi = f.blocks[bi].next {
		for ii := f.blocks[bi].first; ii != ir.NO_INDEX; ii = f.nodes[ii].next {
			inst := &f.insts[ii]
			if inst.op == .Phi {
				for k in 0 ..< ir.phi_count(inst) {
					v := ir.phi_value(f, inst, k)
					if ir.value_tag(v) == .Inst && f.nodes[ir.value_index(v)].block != ir.value_index(ir.phi_block(f, inst, k)) {
						s.escapes[ir.value_index(v)] = true
					}
				}
				continue
			}
			a, e := ir.inst_operands(f, inst)
			for v in a {
				if ir.value_tag(v) == .Inst && f.nodes[ir.value_index(v)].block != bi {
					s.escapes[ir.value_index(v)] = true
				}
			}
			for v in e {
				if ir.value_tag(v) == .Inst && f.nodes[ir.value_index(v)].block != bi {
					s.escapes[ir.value_index(v)] = true
				}
			}
		}
	}
}

// The value a phi of b's successor gets on the new edge from p: the value
// it had from b, translated through b's phis (and the known condition).
@(private = "file")
translate :: proc(s: ^JT, b, p: u32, v: ir.Value, c: ir.Value, outcome: bool) -> ir.Value {
	f := s.f
	if ir.value_tag(v) != .Inst || f.nodes[ir.value_index(v)].block != b {
		return v
	}
	if v == c {
		return ir.const_int(s.m, ir.T_I1, 1 if outcome else 0)
	}
	if f.insts[ir.value_index(v)].op == .Phi {
		return incoming(f, ir.value_index(v), p)
	}
	return ir.NONE // the compare used as a value: not translated (bypassable rules it out unless it is c)
}

jump_thread :: proc(ctx: ^Pass_Context, m: ^ir.Module, f: ^ir.Function) -> (changed: bool) {
	if f.first_block == ir.NO_INDEX {
		return false
	}
	s := JT{m = m, f = f}
	threaded, copied, removed: i64
	for round := 0; round < 8; round += 1 {
		progress := false
		cfg := ir.build_cfg(f, context.temp_allocator)
		s.cfg = &cfg
		dt := ir.build_dom_tree(f, &cfg, context.temp_allocator)
		compute_escapes(&s)
		dirty := make([]bool, len(f.blocks), context.temp_allocator)
		s.dirty = dirty
		loop_header := make([]bool, len(f.blocks), context.temp_allocator)
		for b := f.first_block; b != ir.NO_INDEX; b = f.blocks[b].next {
			for p in ir.predecessors(&cfg, b) {
				if ir.dominates(&dt, b, p) && ir.reachable(&cfg, p) {
					loop_header[b] = true
				}
			}
		}
		demoted := make([dynamic]Demoted, context.temp_allocator)
		home := make([dynamic]u32, context.temp_allocator) // block of each demoted value
		slot_of := make(map[u32]u32, 16, context.temp_allocator) // demoted value -> its slot

		for b := f.blocks[f.first_block].next; b != ir.NO_INDEX; b = f.blocks[b].next {
			term_op := f.insts[f.blocks[b].last].op
			if dirty[b] || !ir.reachable(&cfg, b) || loop_header[b] || (term_op != .Cond_Br && term_op != .Switch) {
				continue
			}
			simple := bypassable(&s, b)
			// switches only by bypass (their cleanup-dest blocks are phis and
			// the switch); copying a switch block with other instructions
			// broke SSA in one SQLite function (resolveExprStep), not yet
			// understood: left out until it is
			if !simple && (term_op == .Switch || !copyable(f, b)) {
				continue
			}
			t := f.blocks[b].last
			c := f.insts[t].ops[0] if term_op == .Cond_Br else ir.NONE
			then_b, else_b: u32
			if term_op == .Cond_Br {
				then_b, else_b = ir.value_index(f.insts[t].ops[1]), ir.value_index(f.insts[t].ops[2])
			}
			preds := ir.predecessors(&cfg, b)
			any := false
			for p, pi in preds {
				dup := false
				for q in preds[:pi] { dup ||= q == p }
				if dup || dirty[p] || p == b {
					continue
				}
				outcome, known: bool
				target: u32
				if term_op == .Cond_Br {
					outcome, known = known_on_edge(&s, b, p, c)
					target = then_b if outcome else else_b
				} else {
					target, known = switch_target_on_edge(&s, b, p)
				}
				if !known {
					continue
				}
				if target == b || dirty[target] || loop_header[target] {
					continue
				}
				if simple {
					if !bypass(&s, b, p, target, c, outcome) {
						continue
					}
				} else {
					copy_for(&s, b, p, target, c, outcome, &demoted, &home, &slot_of)
					copied += 1
				}
				dirty[p], dirty[target] = true, true
				threaded += 1
				any = true
			}
			if any {
				dirty[b] = true
				progress = true
			}
		}
		if !progress {
			break
		}
		changed = true
		if len(demoted) > 0 {
			repair_uses(&s, demoted[:], home[:], &slot_of)
		}
		// blocks the threading left without predecessors
		cfg = ir.build_cfg(f, context.temp_allocator)
		for b := f.first_block; b != ir.NO_INDEX; {
			next := f.blocks[b].next
			if !ir.reachable(&cfg, b) {
				for sb in ir.successors(&cfg, b) {
					for ii := f.blocks[sb].first; ii != ir.NO_INDEX && f.insts[ii].op == .Phi; ii = f.nodes[ii].next {
						ir.phi_remove_incoming(f, ii, b)
					}
				}
				ir.remove_block(f, b)
				removed += 1
			}
			b = next
		}
		if len(demoted) > 0 {
			// the stack slots back to SSA values (phis where B and its copies meet)
			scratch_stats := Pass_Stats{}
			scratch := Pass_Context{stats = &scratch_stats}
			mem2reg(&scratch, m, f)
		}
	}
	count(ctx, "edges threaded", threaded)
	count(ctx, "blocks copied", copied)
	count(ctx, "blocks removed", removed)
	return changed
}

// Bypasses b for its predecessor p (b holds only phis, the compare and the
// branch, nothing escaping). False if p already reaches target with a
// different phi value.
@(private = "file")
bypass :: proc(s: ^JT, b, p, target: u32, c: ir.Value, outcome: bool) -> bool {
	f := s.f
	for ii := f.blocks[target].first; ii != ir.NO_INDEX && f.insts[ii].op == .Phi; ii = f.nodes[ii].next {
		nv := translate(s, b, p, incoming(f, ii, b), c, outcome)
		old := incoming(f, ii, p)
		if nv == ir.NONE || (old != ir.NONE && old != nv) {
			return false
		}
	}
	edges := 0
	{
		a, e := ir.inst_operands(f, &f.insts[f.blocks[p].last])
		bv := ir.make_value(.Block, b)
		for &v in a { if v == bv { v = ir.make_value(.Block, target); edges += 1 } }
		for &v in e { if v == bv { v = ir.make_value(.Block, target); edges += 1 } }
	}
	for ii := f.blocks[target].first; ii != ir.NO_INDEX && f.insts[ii].op == .Phi; ii = f.nodes[ii].next {
		nv := translate(s, b, p, incoming(f, ii, b), c, outcome)
		for _ in 0 ..< edges {
			ir.phi_add_incoming(f, ii, nv, p)
		}
	}
	for ii := f.blocks[b].first; ii != ir.NO_INDEX && f.insts[ii].op == .Phi; ii = f.nodes[ii].next {
		ir.phi_remove_incoming(f, ii, p)
	}
	return true
}

// Can b be copied: at most DUP_MAX instructions besides phis and the
// branch, none an alloca (allocas belong in the entry block).
@(private = "file")
copyable :: proc(f: ^ir.Function, b: u32) -> bool {
	n := 0
	t := f.blocks[b].last
	for ii := f.blocks[b].first; ii != t; ii = f.nodes[ii].next {
		op := f.insts[ii].op
		if op == .Phi {
			continue
		}
		if op == .Alloca {
			return false
		}
		n += 1
	}
	return n <= DUP_MAX
}

// Values in Function.extra that belong to an instruction.
@(private = "file")
extra_slots :: proc(inst: ^ir.Inst) -> u32 {
	#partial switch inst.op {
	case .Phi:    return 2 * ir.phi_count(inst)
	case .Switch: return 2 + 2 * ir.switch_cases(inst)
	case .Call:   return 2 + 2 * ir.call_nargs(inst)
	}
	return 0
}

// Gives p its own copy of b, ending in a jump to target. Values of b used
// outside b get a stack slot; b stores into it after each such value, the
// copy before its jump (repair_uses rewrites the uses later).
@(private = "file")
copy_for :: proc(s: ^JT, b, p, target: u32, c: ir.Value, outcome: bool, demoted: ^[dynamic]Demoted, home: ^[dynamic]u32, slot_of: ^map[u32]u32) {
	f, m := s.f, s.m
	nb := ir.insert_block_after(f, p)
	// b's values on this path: phis -> their value from p, others -> copies
	Pair :: struct { from: u32, to: ir.Value }
	vmap := make([dynamic]Pair, 0, 16, context.temp_allocator)
	lookup :: proc(vmap: []Pair, f: ^ir.Function, b, p: u32, v: ir.Value) -> ir.Value {
		if ir.value_tag(v) != .Inst || f.nodes[ir.value_index(v)].block != b {
			return v
		}
		for x in vmap {
			if x.from == ir.value_index(v) {
				return x.to
			}
		}
		return v
	}
	t := f.blocks[b].last
	// the compare feeding the branch is dead in the copy (it ends in a jump)
	// unless something else uses it
	skip := ir.NO_INDEX
	if ir.value_tag(c) == .Inst && f.nodes[ir.value_index(c)].block == b && !s.escapes[ir.value_index(c)] {
		skip = ir.value_index(c)
		for ii := f.blocks[b].first; ii != t; ii = f.nodes[ii].next {
			a, e := ir.inst_operands(f, &f.insts[ii])
			for v in a { if v == c { skip = ir.NO_INDEX } }
			for v in e { if v == c { skip = ir.NO_INDEX } }
		}
	}
	for ii := f.blocks[b].first; ii != t; ii = f.nodes[ii].next {
		if f.insts[ii].op == .Phi {
			append(&vmap, Pair{ii, incoming(f, ii, p)})
			continue
		}
		if ii == skip {
			continue
		}
		inst := f.insts[ii]
		if n := extra_slots(&inst); n > 0 {
			st := u32(inst.ops[0])
			inst.ops[0] = ir.Value(u32(len(f.extra)))
			resize(&f.extra, len(f.extra) + int(n))
			copy(f.extra[len(f.extra) - int(n):], f.extra[st:st + n])
		}
		id := ir.append_inst(f, nb, inst)
		a, e := ir.inst_operands(f, &f.insts[id])
		for &v in a { v = lookup(vmap[:], f, b, p, v) }
		for &v in e { v = lookup(vmap[:], f, b, p, v) }
		append(&vmap, Pair{ii, ir.make_value(.Inst, id)})
	}
	// values of b used elsewhere: a slot each (created on first copy), the
	// copy stores its version
	for ii := f.blocks[b].first; ii != t; ii = f.nodes[ii].next {
		if int(ii) >= len(s.escapes) || !s.escapes[ii] {
			continue // instructions added this round (stores into slots) never escape
		}
		slot, has := slot_of[ii]
		if !has {
			alloca := ir.make_inst(.Alloca, ir.result_type(&f.insts[ii]))
			slot = ir.insert_at_start(f, f.first_block, alloca)
			slot_of[ii] = slot
			append(demoted, Demoted{ii, slot})
			append(home, b)
			// b stores after the value (after the last phi for a phi)
			st := ir.make_inst(.Store, ir.T_VOID)
			st.ops[0], st.ops[1] = ir.make_value(.Inst, ii), ir.make_value(.Inst, slot)
			at := ii
			for f.insts[f.nodes[at].next].op == .Phi {
				at = f.nodes[at].next
			}
			ir.insert_after(f, at, st)
		}
		st := ir.make_inst(.Store, ir.T_VOID)
		st.ops[0], st.ops[1] = lookup(vmap[:], f, b, p, ir.make_value(.Inst, ii)), ir.make_value(.Inst, slot)
		ir.append_inst(f, nb, st)
	}
	br := ir.make_inst(.Br, ir.T_VOID)
	br.ops[0] = ir.make_value(.Block, target)
	ir.append_inst(f, nb, br)
	// p now goes to the copy; b loses p's phi entries; target gains nb's
	{
		a, e := ir.inst_operands(f, &f.insts[f.blocks[p].last])
		bv, nv := ir.make_value(.Block, b), ir.make_value(.Block, nb)
		for &v in a { if v == bv { v = nv } }
		for &v in e { if v == bv { v = nv } }
	}
	for ii := f.blocks[target].first; ii != ir.NO_INDEX && f.insts[ii].op == .Phi; ii = f.nodes[ii].next {
		v := incoming(f, ii, b)
		ir.phi_add_incoming(f, ii, lookup(vmap[:], f, b, p, v) if v != c else ir.const_int(m, ir.T_I1, 1 if outcome else 0), nb)
	}
	for ii := f.blocks[b].first; ii != ir.NO_INDEX && f.insts[ii].op == .Phi; ii = f.nodes[ii].next {
		ir.phi_remove_incoming(f, ii, p)
	}
}

// Rewrites the uses of demoted values outside their home block into loads
// from their slots (before the user; for a phi entry, at the end of its
// incoming block), so mem2reg can rebuild SSA. Stores into the slots and
// uses inside the home block stay.
@(private = "file")
repair_uses :: proc(s: ^JT, demoted: []Demoted, home: []u32, slot_of: ^map[u32]u32) {
	f := s.f
	is_slot := make(map[u32]bool, len(demoted), context.temp_allocator)
	home_of := make(map[u32]u32, len(demoted), context.temp_allocator)
	for d, i in demoted {
		is_slot[d.slot] = true
		home_of[d.value] = home[i]
	}
	load_of :: proc(f: ^ir.Function, slot: u32, v: u32, before: u32) -> ir.Value {
		ld := ir.make_inst(.Load, ir.result_type(&f.insts[v]))
		ld.ops[0] = ir.make_value(.Inst, slot)
		return ir.make_value(.Inst, ir.insert_before(f, before, ld))
	}
	for bi := f.first_block; bi != ir.NO_INDEX; bi = f.blocks[bi].next {
		for ii := f.blocks[bi].first; ii != ir.NO_INDEX; ii = f.nodes[ii].next {
			inst := &f.insts[ii]
			if inst.op == .Store && ir.value_tag(inst.ops[1]) == .Inst && is_slot[ir.value_index(inst.ops[1])] {
				continue // a store into a slot
			}
			if inst.op == .Phi {
				for k in 0 ..< ir.phi_count(inst) {
					v := ir.phi_value(f, &f.insts[ii], k)
					if ir.value_tag(v) != .Inst {
						continue
					}
					h, ok := home_of[ir.value_index(v)]
					from := ir.value_index(ir.phi_block(f, &f.insts[ii], k))
					if !ok || from == h {
						continue
					}
					ld := load_of(f, slot_of[ir.value_index(v)], ir.value_index(v), f.blocks[from].last)
					f.extra[u32(f.insts[ii].ops[0]) + 2 * k] = ld
				}
				continue
			}
			n := 0
			{
				a, e := ir.inst_operands(f, &f.insts[ii])
				n = len(a) + len(e)
			}
			for k in 0 ..< n {
				a, e := ir.inst_operands(f, &f.insts[ii])
				slot_v := &a[k] if k < len(a) else &e[k - len(a)]
				v := slot_v^
				if ir.value_tag(v) != .Inst {
					continue
				}
				h, ok := home_of[ir.value_index(v)]
				if !ok || bi == h {
					continue
				}
				ld := load_of(f, slot_of[ir.value_index(v)], ir.value_index(v), ii)
				a2, e2 := ir.inst_operands(f, &f.insts[ii]) // the load may have moved f.insts
				if k < len(a2) { a2[k] = ld } else { e2[k - len(a2)] = ld }
			}
		}
	}
}


// The successor a switch in b takes on the edge from p, when the switch is
// on a phi of b whose value from p is a constant.
@(private = "file")
switch_target_on_edge :: proc(s: ^JT, b, p: u32) -> (u32, bool) {
	f, m := s.f, s.m
	sw := &f.insts[f.blocks[b].last]
	cond := ir.switch_cond(f, sw)
	if ir.value_tag(cond) != .Inst || f.nodes[ir.value_index(cond)].block != b || f.insts[ir.value_index(cond)].op != .Phi {
		return 0, false
	}
	k, ok := int_const(m, incoming(f, ir.value_index(cond), p))
	if !ok {
		return 0, false
	}
	for i in 0 ..< ir.switch_cases(sw) {
		if ck, _ := int_const(m, ir.switch_case_value(f, sw, i)); ck == k {
			return ir.value_index(ir.switch_case_block(f, sw, i)), true
		}
	}
	return ir.value_index(ir.switch_default(f, sw)), true
}
