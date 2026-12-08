package rv64

import "core:slice"

// Branch cleanup on the final machine code (after frame lowering, before
// emit), in one sweep over the blocks:
//   - jump threading: a branch, jump or jump-table entry whose target is a
//     block holding only `j U` (or nothing, falling through) goes to the
//     final destination directly. Such blocks appear once the allocator has
//     removed the moves of a phi edge;
//   - branch inversion: a block ending in `b<cc> next; j far` becomes
//     `b<!cc> far`, the jump to the next block being dropped by emit;
//   - tail duplication: `j T`, where T is at most TAIL_DUP_MAX plain
//     instructions ending in a jump or return, becomes a copy of T (LLVM
//     does the same for blocks of two instructions). The common case is a
//     loop latch `addi; j header` reached from every case of a dispatch
//     switch.
// Blocks that become unreachable stay in place; they cost space, not
// executed instructions.

Branch_Stats :: struct {
	threaded: int, // targets moved past a jump-only block
	inverted: int, // branch-over-jump pairs turned into one branch
	duplicated: int, // jumps replaced by a copy of their target block
}

// Plain instructions (besides the final jump or return) a block may have
// to be copied into the blocks that jump to it.
TAIL_DUP_MAX :: 2

branch_cleanup :: proc(f: ^MFunction, tail_dup_on := true) -> Branch_Stats {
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
	if tail_dup_on {
		stats.duplicated = tail_dup(f)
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

// Can block t be copied in place of a jump to it?
@(private = "file")
dup_candidate :: proc(f: ^MFunction, t: u32) -> bool {
	blk := f.blocks[t]
	if blk.n < 2 || blk.n > TAIL_DUP_MAX + 1 {
		return false // a jump-only block is threaded instead
	}
	last := &f.insts[blk.first + blk.n - 1]
	if last.pseudo != .J && last.pseudo != .Ret {
		return false
	}
	for i in blk.first ..< blk.first + blk.n - 1 {
		inst := &f.insts[i]
		if has_block_target(inst) || is_call(inst) || inst.pseudo == .Jt || inst.pseudo == .Ret {
			return false
		}
	}
	return true
}

@(private = "file")
tail_dup :: proc(f: ^MFunction) -> int {
	nb := u32(len(f.blocks))
	// decided on the old layout: the copies read the original blocks
	dup := make([]bool, nb, context.temp_allocator)
	count := 0
	for b in 0 ..< nb {
		blk := f.blocks[b]
		if blk.n == 0 {
			continue
		}
		last := &f.insts[blk.first + blk.n - 1]
		if last.pseudo == .J && last.block != b + 1 && last.block != b && dup_candidate(f, last.block) {
			dup[b] = true
			count += 1
		}
	}
	if count == 0 {
		return 0
	}
	old := slice.clone(f.blocks[:], context.temp_allocator)
	out := make([dynamic]MInst, 0, len(f.insts) + count * TAIL_DUP_MAX)
	for b in 0 ..< nb {
		blk := old[b]
		first := u32(len(out))
		n := blk.n
		if dup[b] {
			n -= 1
		}
		for i in blk.first ..< blk.first + n {
			append(&out, f.insts[i])
		}
		if dup[b] {
			t := old[f.insts[blk.first + blk.n - 1].block]
			for k in t.first ..< t.first + t.n {
				append(&out, f.insts[k])
			}
		}
		f.blocks[b] = MBlock{first, u32(len(out)) - first}
	}
	delete(f.insts)
	f.insts = out
	return count
}
