package rv64

// Branch cleanup on the final machine code (after frame lowering, before
// emit), in one sweep over the blocks:
//   - jump threading: a branch, jump or jump-table entry whose target is a
//     block holding only `j U` (or nothing, falling through) goes to the
//     final destination directly. Such blocks appear once the allocator has
//     removed the moves of a phi edge;
//   - branch inversion: a block ending in `b<cc> next; j far` becomes
//     `b<!cc> far`, the jump to the next block being dropped by emit.
// Blocks that become unreachable stay in place; they cost space, not
// executed instructions.

Branch_Stats :: struct {
	threaded: int, // targets moved past a jump-only block
	inverted: int, // branch-over-jump pairs turned into one branch
}

branch_cleanup :: proc(f: ^MFunction) -> Branch_Stats {
	stats: Branch_Stats
	nb := u32(len(f.blocks))
	if nb < 2 {
		return stats
	}
	// final destination of a jump into each block (memoized, cycles of
	// empty blocks stay where they are)
	dest := make([]u32, nb, context.temp_allocator)
	for &d in dest {
		d = NO_BLOCK
	}
	resolve :: proc(f: ^MFunction, dest: []u32, b: u32) -> u32 {
		if dest[b] != NO_BLOCK {
			return dest[b]
		}
		nb := u32(len(f.blocks))
		t := b
		for _ in 0 ..< nb {
			blk := f.blocks[t]
			next := t
			if blk.n == 0 && t + 1 < nb {
				next = t + 1
			} else if blk.n == 1 && f.insts[blk.first].pseudo == .J {
				next = f.insts[blk.first].block
			}
			if next == t {
				break
			}
			t = next
		}
		dest[b] = t
		return t
	}
	for b in 0 ..< nb {
		blk := f.blocks[b]
		for i in blk.first ..< blk.first + blk.n {
			inst := &f.insts[i]
			if has_block_target(inst) && inst.block != NO_BLOCK {
				if t := resolve(f, dest, inst.block); t != inst.block {
					inst.block = t
					stats.threaded += 1
				}
			}
		}
		if blk.n == 0 {
			continue
		}
		// the block execution falls into: the next one, past empty blocks
		// (threading already moved targets past them)
		next := b + 1
		for next + 1 < nb && f.blocks[next].n == 0 {
			next += 1
		}
		if last := &f.insts[blk.first + blk.n - 1]; last.pseudo == .J && last.block == next {
			last.block = b + 1 // falls through the empty blocks: no jump
		}
		if blk.n < 2 {
			continue
		}
		br := &f.insts[blk.first + blk.n - 2]
		j := &f.insts[blk.first + blk.n - 1]
		if is_branch(br) && j.pseudo == .J && (br.block == b + 1 || br.block == next) && j.block != b + 1 && j.block != next {
			br.op = INVERSE_BRANCH[br.op]
			br.block, j.block = j.block, b + 1
			stats.inverted += 1
		}
	}
	// A jump to the block execution reaches anyway, past blocks that emit
	// no bytes (empty, or only a jump to their next block), becomes a jump
	// to the next block, which emit drops. Backwards, so the blocks after b
	// are already settled.
	for b := int(nb) - 1; b >= 0; b -= 1 {
		blk := f.blocks[b]
		if blk.n == 0 {
			continue
		}
		last := &f.insts[blk.first + blk.n - 1]
		if last.pseudo != .J || last.block <= u32(b) + 1 {
			continue
		}
		k := u32(b) + 1
		for k < last.block {
			kb := f.blocks[k]
			if !(kb.n == 0 || (kb.n == 1 && f.insts[kb.first].pseudo == .J && f.insts[kb.first].block == k + 1)) {
				break
			}
			k += 1
		}
		if k == last.block {
			last.block = u32(b) + 1
		}
	}
	for &jt in f.jump_tables {
		for &t in jt.targets {
			if d := resolve(f, dest, t); d != t {
				t = d
				stats.threaded += 1
			}
		}
	}
	return stats
}
