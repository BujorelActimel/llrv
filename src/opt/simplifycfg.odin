package opt

// simplifycfg: the basic CFG cleanups, repeated until nothing changes:
//   1. a conditional branch or switch on a constant becomes a jump; the
//      successors it no longer reaches lose their phi entries;
//   2. blocks unreachable from the entry are removed;
//   3. a block holding only `br S` is bypassed: its predecessors jump to S
//      directly (S's phis get the block's value once per new edge); skipped
//      when a predecessor already reaches S with a different phi value;
//   4. a block whose only predecessor ends in a jump to it is merged into
//      that predecessor (its phis, one entry each, become their value).
// clang's unoptimized IR has many jump-only blocks (23,287 of about 58,000
// in sqlite3.ll after the default pipeline); the backend threads through
// them after allocation, so this pass mostly saves compile time and gives
// early-cse longer blocks.
//
// Within one round, a block whose predecessors changed (the target of a
// bypass or a merge) is not touched again: the CFG snapshot no longer
// describes it. The next round rebuilds the CFG.

import "../ir"

@(init)
register_simplifycfg :: proc "contextless" () {
	register_function_pass("simplifycfg", "fold constant branches, remove unreachable blocks, bypass jump-only blocks, merge straight-line blocks", simplifycfg)
}

@(private = "file")
const_int :: proc(m: ^ir.Module, v: ir.Value) -> (i64, bool) {
	if ir.value_tag(v) != .Const || m.consts[ir.value_index(v)].kind != .Int {
		return 0, false
	}
	return i64(m.consts[ir.value_index(v)].val), true
}

// Rewrites the targets of terminator t from block `from` to `to`; returns
// how many slots it changed.
@(private = "file")
retarget :: proc(f: ^ir.Function, t: u32, from, to: u32) -> int {
	a, e := ir.inst_operands(f, &f.insts[t])
	fv, tv := ir.make_value(.Block, from), ir.make_value(.Block, to)
	n := 0
	for &v in a { if v == fv { v = tv; n += 1 } }
	for &v in e { if v == fv { v = tv; n += 1 } }
	return n
}

// The phi value of `phi` for incoming block b (the first entry).
@(private = "file")
phi_value_for :: proc(f: ^ir.Function, phi: u32, b: u32) -> ir.Value {
	inst := &f.insts[phi]
	bv := ir.make_value(.Block, b)
	for k in 0 ..< ir.phi_count(inst) {
		if ir.phi_block(f, inst, k) == bv {
			return ir.phi_value(f, inst, k)
		}
	}
	return ir.NONE
}

// Makes the terminator of b a jump to `to`, fixing the phis of the blocks
// it no longer reaches and leaving exactly one entry from b in `to`.
@(private = "file")
fold_to_jump :: proc(f: ^ir.Function, b, term, to: u32, targets: []u32) {
	for t, i in targets {
		dup := false
		for u in targets[:i] { dup ||= u == t }
		if dup {
			continue
		}
		for ii := f.blocks[t].first; ii != ir.NO_INDEX && f.insts[ii].op == .Phi; ii = f.nodes[ii].next {
			v := phi_value_for(f, ii, b)
			ir.phi_remove_incoming(f, ii, b)
			if t == to && v != ir.NONE {
				ir.phi_add_incoming(f, ii, v, b)
			}
		}
	}
	br := ir.make_inst(.Br, ir.T_VOID)
	br.ops[0] = ir.make_value(.Block, to)
	ir.remove_inst(f, term)
	ir.append_inst(f, b, br)
}

@(private = "file")
term_targets :: proc(f: ^ir.Function, t: ^ir.Inst, out: ^[dynamic]u32) {
	clear(out)
	#partial switch t.op {
	case .Br:
		append(out, ir.value_index(t.ops[0]))
	case .Cond_Br:
		append(out, ir.value_index(t.ops[1]), ir.value_index(t.ops[2]))
	case .Switch:
		append(out, ir.value_index(ir.switch_default(f, t)))
		for k in 0 ..< ir.switch_cases(t) {
			append(out, ir.value_index(ir.switch_case_block(f, t, k)))
		}
	}
}

simplifycfg :: proc(ctx: ^Pass_Context, m: ^ir.Module, f: ^ir.Function) -> (changed: bool) {
	if f.first_block == ir.NO_INDEX {
		return false
	}
	folded, unreachable, bypassed, merged: i64
	targets := make([dynamic]u32, context.temp_allocator)
	for round := 0; round < 16; round += 1 {
		progress := false

		// 1. constant branches and switches
		for bi := f.first_block; bi != ir.NO_INDEX; bi = f.blocks[bi].next {
			t := f.blocks[bi].last
			inst := &f.insts[t]
			to := ir.NO_INDEX
			if inst.op == .Cond_Br {
				if k, ok := const_int(m, inst.ops[0]); ok {
					to = ir.value_index(inst.ops[1] if k & 1 != 0 else inst.ops[2])
				} else if inst.ops[1] == inst.ops[2] {
					to = ir.value_index(inst.ops[1]) // both ways to the same block
				}
			} else if inst.op == .Switch {
				if k, ok := const_int(m, ir.switch_cond(f, inst)); ok {
					to = ir.value_index(ir.switch_default(f, inst))
					for c in 0 ..< ir.switch_cases(inst) {
						if ck, _ := const_int(m, ir.switch_case_value(f, inst, c)); ck == k {
							to = ir.value_index(ir.switch_case_block(f, inst, c))
							break
						}
					}
				}
			}
			if to != ir.NO_INDEX {
				term_targets(f, inst, &targets)
				fold_to_jump(f, bi, t, to, targets[:])
				folded += 1
				progress = true
			}
		}

		// 2. unreachable blocks
		cfg := ir.build_cfg(f, context.temp_allocator)
		for bi := f.first_block; bi != ir.NO_INDEX; {
			next := f.blocks[bi].next
			if !ir.reachable(&cfg, bi) {
				for s in ir.successors(&cfg, bi) {
					if ir.reachable(&cfg, s) {
						for ii := f.blocks[s].first; ii != ir.NO_INDEX && f.insts[ii].op == .Phi; ii = f.nodes[ii].next {
							ir.phi_remove_incoming(f, ii, bi)
						}
					}
				}
				ir.remove_block(f, bi)
				unreachable += 1
				progress = true
			}
			bi = next
		}
		cfg = ir.build_cfg(f, context.temp_allocator)
		dirty := make([]bool, len(f.blocks), context.temp_allocator)

		// 3. bypass jump-only blocks
		for bi := f.blocks[f.first_block].next; bi != ir.NO_INDEX; {
			next := f.blocks[bi].next
			blk := f.blocks[bi]
			if dirty[bi] || blk.first != blk.last || f.insts[blk.first].op != .Br {
				bi = next
				continue
			}
			s := ir.value_index(f.insts[blk.first].ops[0])
			preds := ir.predecessors(&cfg, bi)
			ok := s != bi && !dirty[s] && len(preds) > 0
			for p in preds {
				ok = ok && !dirty[p] && p != bi
			}
			// a predecessor already reaching s must agree on every phi value
			if ok {
				outer: for ii := f.blocks[s].first; ii != ir.NO_INDEX && f.insts[ii].op == .Phi; ii = f.nodes[ii].next {
					vb := phi_value_for(f, ii, bi)
					for p in preds {
						if vp := phi_value_for(f, ii, p); vp != ir.NONE && vp != vb {
							ok = false
							break outer
						}
					}
				}
			}
			if !ok {
				bi = next
				continue
			}
			// s's phis: the entry from bi becomes one entry per new edge
			for ii := f.blocks[s].first; ii != ir.NO_INDEX && f.insts[ii].op == .Phi; ii = f.nodes[ii].next {
				vb := phi_value_for(f, ii, bi)
				ir.phi_remove_incoming(f, ii, bi)
				for p, pi in preds {
					dup := false
					for q in preds[:pi] { dup ||= q == p }
					if !dup {
						for _ in 0 ..< count_edges(f, p, bi) {
							ir.phi_add_incoming(f, ii, vb, p)
						}
					}
				}
			}
			for p, pi in preds {
				dup := false
				for q in preds[:pi] { dup ||= q == p }
				if !dup {
					retarget(f, f.blocks[p].last, bi, s)
					dirty[p] = true
				}
			}
			ir.remove_block(f, bi)
			dirty[s] = true
			bypassed += 1
			progress = true
			bi = next
		}

		// 4. merge a block into its only predecessor ending in a jump to it
		repl := ir.make_replacements(f, context.temp_allocator)
		for bi := f.blocks[f.first_block].next; bi != ir.NO_INDEX; {
			next := f.blocks[bi].next
			preds := ir.predecessors(&cfg, bi)
			if dirty[bi] || len(preds) != 1 || preds[0] == bi || dirty[preds[0]] {
				bi = next
				continue
			}
			p := preds[0]
			pt := f.blocks[p].last
			if f.insts[pt].op != .Br {
				bi = next
				continue
			}
			// phis with their one entry become that value
			for ii := f.blocks[bi].first; ii != ir.NO_INDEX && f.insts[ii].op == .Phi; {
				nx := f.nodes[ii].next
				ir.set_replacement(&repl, ii, ir.phi_value(f, &f.insts[ii], 0))
				ir.remove_inst(f, ii)
				ii = nx
			}
			ir.remove_inst(f, pt)
			splice_after(f, p, bi) // the instructions keep their ids
			// successors' phis now come from p
			term_targets(f, &f.insts[f.blocks[p].last], &targets)
			for s in targets {
				for ii := f.blocks[s].first; ii != ir.NO_INDEX && f.insts[ii].op == .Phi; ii = f.nodes[ii].next {
					phi := &f.insts[ii]
					st := u32(phi.ops[0])
					for k in 0 ..< ir.phi_count(phi) {
						if f.extra[st + 2 * k + 1] == ir.make_value(.Block, bi) {
							f.extra[st + 2 * k + 1] = ir.make_value(.Block, p)
						}
					}
				}
				dirty[s] = true
			}
			ir.remove_block(f, bi)
			dirty[p] = true
			merged += 1
			progress = true
			bi = next
		}
		ir.apply_replacements(f, &repl)
		if !progress {
			break
		}
		changed = true
	}
	count(ctx, "branches folded", folded)
	count(ctx, "unreachable blocks removed", unreachable)
	count(ctx, "jump-only blocks bypassed", bypassed)
	count(ctx, "blocks merged", merged)
	return changed
}

// Edges from p to b (a switch can reach a block more than once).
@(private = "file")
count_edges :: proc(f: ^ir.Function, p, b: u32) -> int {
	a, e := ir.inst_operands(f, &f.insts[f.blocks[p].last])
	bv := ir.make_value(.Block, b)
	n := 0
	for v in a { if v == bv { n += 1 } }
	for v in e { if v == bv { n += 1 } }
	return n
}

// Moves all instructions of block b to the end of block p (relinking, so
// they keep their ids); b is left empty.
@(private = "file")
splice_after :: proc(f: ^ir.Function, p, b: u32) {
	first, last := f.blocks[b].first, f.blocks[b].last
	if first == ir.NO_INDEX {
		return
	}
	for ii := first; ii != ir.NO_INDEX; ii = f.nodes[ii].next {
		f.nodes[ii].block = p
	}
	pl := f.blocks[p].last
	if pl == ir.NO_INDEX {
		f.blocks[p].first = first
	} else {
		f.nodes[pl].next = first
		f.nodes[first].prev = pl
	}
	f.blocks[p].last = last
	f.blocks[b].first = ir.NO_INDEX
	f.blocks[b].last = ir.NO_INDEX
}
