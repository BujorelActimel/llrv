package opt

// sink-cmp: gives every conditional branch its own copy of the compare it
// tests, right before it (LLVM's CodeGenPrepare does the same, "sinking"
// compares). isel fuses a compare into its branch (`blt a, b, L`) only when
// the compare sits in the branch's block and has no other use; CSE merges
// equal compares across blocks and keeps them live as values, so each branch
// on them costs a materialized `slt`/`snez` plus a `bnez`. Found through the
// pass study: early-cse<memssa> made luaV_execute's per-instruction trap
// test `snez; beqz` instead of `beqz` (docs/measurements.md).
//
// A compare used by a branch in another block, or used by anything besides
// that one branch, gets a copy before each branch that tests it; the
// original goes when nothing else uses it. The copy's operands dominate the
// original, which dominates the branch, so SSA holds.

import "../ir"

@(init)
register_sink_cmp :: proc "contextless" () {
	register_function_pass("sink-cmp", "copy compares next to the branches that test them, so isel fuses them", sink_cmp)
}

sink_cmp :: proc(ctx: ^Pass_Context, m: ^ir.Module, f: ^ir.Function) -> (changed: bool) {
	uses := ir.use_counts(f, context.temp_allocator)
	copies: i64
	for bi := f.first_block; bi != ir.NO_INDEX; bi = f.blocks[bi].next {
		t := f.blocks[bi].last
		br := &f.insts[t]
		if br.op != .Cond_Br || ir.value_tag(br.ops[0]) != .Inst {
			continue
		}
		ci := ir.value_index(br.ops[0])
		cmp := f.insts[ci]
		if cmp.op != .ICmp {
			continue
		}
		if f.nodes[ci].block == bi && uses[ci] == 1 {
			continue // already fused by isel
		}
		id := ir.insert_before(f, t, cmp)
		f.insts[t].ops[0] = ir.make_value(.Inst, id)
		uses[ci] -= 1
		copies += 1
	}
	if copies == 0 {
		return false
	}
	// originals nothing uses any more
	removed: i64
	for bi := f.first_block; bi != ir.NO_INDEX; bi = f.blocks[bi].next {
		for ii := f.blocks[bi].first; ii != ir.NO_INDEX; {
			next := f.nodes[ii].next
			if int(ii) < len(uses) && f.insts[ii].op == .ICmp && uses[ii] == 0 {
				ir.remove_inst(f, ii)
				removed += 1
			}
			ii = next
		}
	}
	count(ctx, "compares copied", copies)
	count(ctx, "compares removed", removed)
	return true
}
