package rv64

// Return duplication: a block ending in `j R`, where R is a short return
// block, gets a copy of R in place of the jump. Runs after block layout and
// before frame lowering, which puts an epilogue in front of every ret, so
// each return path restores the registers and returns by itself instead of
// jumping to one shared epilogue:
//
//     P: ...                       P: ...
//        j R                          mv a0, t3
//     R: mv a0, t3       ->           <epilogue>; ret
//        <epilogue>; ret
//
// LLVM gets the same result by tail-duplicating its return block while it
// is still tiny, before prologue/epilogue insertion.
//
// R qualifies when it holds at most RET_DUP_MAX instructions (counting the
// ret, before the epilogue exists), all plain: no calls, branches or jump
// tables. A conditional branch to R stays a branch. When R is left without
// predecessors it is emptied, so frame lowering gives it no epilogue (an
// empty block is never entered, so its fallthrough does not matter). The
// cost is code size: one epilogue per duplicated return path.

Retdup_Stats :: struct {
	duplicated: int, // jumps replaced by a copy of their return block
}

RET_DUP_MAX :: 4

@(private = "file")
short_return_block :: proc(f: ^MFunction, b: u32) -> bool {
	insts := block_insts(f, b)
	if len(insts) == 0 || len(insts) > RET_DUP_MAX || insts[len(insts) - 1].pseudo != .Ret {
		return false
	}
	for &inst in insts[:len(insts) - 1] {
		if has_block_target(&inst) || is_call(&inst) || inst.pseudo == .Jt || inst.pseudo == .Ret {
			return false
		}
		if inst.pseudo == .None && INFO[inst.op].format == .Fixed {
			return false // ebreak, fence
		}
	}
	return true
}

duplicate_returns :: proc(f: ^MFunction) -> Retdup_Stats {
	stats: Retdup_Stats
	nb := u32(len(f.blocks))
	is_ret := make([]bool, nb, context.temp_allocator)
	any := false
	for b in 0 ..< nb {
		is_ret[b] = short_return_block(f, b)
		any ||= is_ret[b]
	}
	if !any {
		return stats
	}
	// blocks whose final jump goes to a short return block
	dup := make([]u32, nb, context.temp_allocator)
	for b in 0 ..< nb {
		dup[b] = NO_BLOCK
		insts := block_insts(f, b)
		if len(insts) == 0 {
			continue
		}
		last := &insts[len(insts) - 1]
		if last.pseudo == .J && last.block != b && is_ret[last.block] {
			dup[b] = last.block
			stats.duplicated += 1
		}
	}
	if stats.duplicated == 0 {
		return stats
	}

	out := make([dynamic]MInst, 0, len(f.insts) + RET_DUP_MAX * stats.duplicated, context.allocator)
	blocks := make([dynamic]MBlock, 0, nb, context.allocator)
	for b in 0 ..< nb {
		first := u32(len(out))
		insts := block_insts(f, b)
		if r := dup[b]; r != NO_BLOCK {
			append(&out, ..insts[:len(insts) - 1])
			append(&out, ..block_insts(f, r))
		} else {
			append(&out, ..insts)
		}
		append(&blocks, MBlock{first, u32(len(out)) - first})
	}
	f.insts, f.blocks = out, blocks

	// empty the return blocks nothing enters any more
	entered := make([]bool, nb, context.temp_allocator)
	entered[0] = true
	for b in 0 ..< nb {
		for &inst in block_insts(f, b) {
			if has_block_target(&inst) {
				entered[inst.block] = true
			} else if inst.pseudo == .Jt {
				for t in f.jump_tables[inst.imm].targets {
					entered[t] = true
				}
			}
		}
		if b + 1 < nb && falls_through(f, b) {
			entered[b + 1] = true
		}
	}
	for b in 0 ..< nb {
		if is_ret[b] && !entered[b] {
			f.blocks[b].n = 0
		}
	}
	return stats
}
