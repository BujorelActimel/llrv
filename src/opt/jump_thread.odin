package opt

// jump-threading: an edge P -> B whose branch outcome in B is already known
// on that edge goes straight to the successor B would take. Two ways the
// outcome is known:
//   - B branches on a phi of B (or an icmp of such a phi and a constant)
//     whose value from P is a constant: clang's `a && b` and `a || b` give
//     `phi i1 [false, %x], [%c, %y]`, then a branch on it;
//   - B branches on a value C that P's own terminator already branches on,
//     and P reaches B only through C's true (or only its false) edge; or,
//     walking back from P through blocks with a single predecessor (at most
//     CHAIN_MAX), a block that branches on C was left through one side only:
//     every path to P took that side (`while (p && p->x != k)` tests
//     p != null again after the loop).
// Only blocks that hold nothing but phis, at most the compare feeding the
// branch, and the branch are bypassed, and only when their values are used
// inside the block or by phis of its successors: then no code is copied and
// SSA stays intact (LLVM duplicates blocks and repairs SSA; this is the
// cheap part, measured first). The successor's phis get an entry for P,
// translated through B's phis. Repeated until nothing changes; a block left
// without predecessors is removed. The pass study (docs/measurements.md)
// found LLVM's jump threading worth +3.0 points on top of llrv's pipeline.

import "../ir"

@(init)
register_jump_thread :: proc "contextless" () {
	register_function_pass("jump-threading", "send edges whose branch outcome is known past the branch block", jump_thread)
}

@(private = "file")
CHAIN_MAX :: 8

@(private = "file")
JT :: struct {
	m:       ^ir.Module,
	f:       ^ir.Function,
	cfg:     ^ir.Cfg,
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
	if f.insts[t].op != .Cond_Br {
		return false
	}
	c := f.insts[t].ops[0]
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
	threaded, removed: i64
	for round := 0; round < 8; round += 1 {
		progress := false
		cfg := ir.build_cfg(f, context.temp_allocator)
		s.cfg = &cfg
		compute_escapes(&s)
		dirty := make([]bool, len(f.blocks), context.temp_allocator)
		for b := f.blocks[f.first_block].next; b != ir.NO_INDEX; b = f.blocks[b].next {
			if dirty[b] || !ir.reachable(&cfg, b) || !bypassable(&s, b) {
				continue
			}
			t := f.blocks[b].last
			c := f.insts[t].ops[0]
			then_b, else_b := ir.value_index(f.insts[t].ops[1]), ir.value_index(f.insts[t].ops[2])
			preds := ir.predecessors(&cfg, b)
			for p, pi in preds {
				dup := false
				for q in preds[:pi] { dup ||= q == p }
				if dup || dirty[p] || p == b {
					continue
				}
				outcome, known := known_on_edge(&s, b, p, c)
				if !known {
					continue
				}
				target := then_b if outcome else else_b
				if target == b || dirty[target] {
					continue
				}
				// the target's phis: an entry for p, translated; refuse when p
				// already reaches target with a different value
				ok := true
				for ii := f.blocks[target].first; ii != ir.NO_INDEX && f.insts[ii].op == .Phi; ii = f.nodes[ii].next {
					nv := translate(&s, b, p, incoming(f, ii, b), c, outcome)
					old := incoming(f, ii, p)
					if nv == ir.NONE || (old != ir.NONE && old != nv) {
						ok = false
						break
					}
				}
				if !ok {
					continue
				}
				edges := 0
				{
					a, e := ir.inst_operands(f, &f.insts[f.blocks[p].last])
					bv := ir.make_value(.Block, b)
					for &v in a { if v == bv { v = ir.make_value(.Block, target); edges += 1 } }
					for &v in e { if v == bv { v = ir.make_value(.Block, target); edges += 1 } }
				}
				for ii := f.blocks[target].first; ii != ir.NO_INDEX && f.insts[ii].op == .Phi; ii = f.nodes[ii].next {
					nv := translate(&s, b, p, incoming(f, ii, b), c, outcome)
					for _ in 0 ..< edges {
						ir.phi_add_incoming(f, ii, nv, p)
					}
				}
				for ii := f.blocks[b].first; ii != ir.NO_INDEX && f.insts[ii].op == .Phi; ii = f.nodes[ii].next {
					ir.phi_remove_incoming(f, ii, p)
				}
				dirty[p], dirty[target] = true, true
				threaded += 1
				progress = true
			}
			if progress {
				dirty[b] = true
			}
		}
		// blocks the threading left without predecessors
		if progress {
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
			changed = true
		} else {
			break
		}
	}
	count(ctx, "edges threaded", threaded)
	count(ctx, "blocks removed", removed)
	return changed
}
