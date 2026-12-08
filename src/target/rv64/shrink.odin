package rv64

// Shrink-wrapping, the early-exit case (LLVM's ShrinkWrap does it more
// generally): when the entry block tests something and one successor only
// returns, the test runs before the prologue and that path returns without
// touching the frame:
//
//   addi sp, sp, -F             beqz a0, R'
//   sd ra / sd s1 ...           N: addi sp, sp, -F
//   mv s1, a0          ->          sd ra / sd s1 ...
//   beqz s1, R                     mv s1, a0
//   O: ...                         O: ...
//   R: <tail>; restores;        R': <tail>; ret
//      addi sp, sp, F; ret
//
// Runs after frame lowering, on physical registers, before branch cleanup.
// Conditions (else the function is left alone):
//   - the entry block is prologue P, then body S, then `b<cc> X` [`j Y`],
//     and no branch or jump table enters block 0;
//   - S and the tail do not call, do not touch sp, ra or t6, and write no
//     callee-saved register, except `mv s, x` copies in S: those are sunk
//     after the prologue, and S, the branch and the tail read x for s
//     (x is not written after the copy);
//   - from one successor, a straight path (jumps and fallthroughs, at most
//     4 blocks) reaches a return: its instructions before the epilogue
//     (callee-saved and ra reloads, sp restore) are the tail, copied into
//     the new return block R'.
// The prologue block N is inserted right after the entry, so the slow path
// pays no extra jump when its successor was the entry's fallthrough.

Shrink_Stats :: struct {
	wrapped: int, // functions with an early exit before the prologue
}

@(private = "file")
SAVED_OR_RA :: CALLEE_SAVED + {int(RA)}

// Does the instruction leave sp, ra, t6 and memory below sp alone, and is
// it not a call or anything unusual?
@(private = "file")
frame_neutral :: proc(inst: ^MInst) -> bool {
	#partial switch inst.pseudo {
	case .Call, .Call_Ind, .Jt, .Ret, .J:
		return false
	case .None:
		if INFO[inst.op].format == .Fixed || has_block_target(inst) {
			return false
		}
	}
	ops := operands(inst)
	for r in ([3]Reg{ops.def, ops.uses[0], ops.uses[1]}) {
		if r == SP || r == RA || r == T6 {
			return false
		}
	}
	return true
}

shrink_wrap :: proc(f: ^MFunction) -> Shrink_Stats {
	stats: Shrink_Stats
	nb := u32(len(f.blocks))
	if f.frame_size == 0 || nb < 2 {
		return stats
	}
	// nothing may jump back to the entry
	for &inst in f.insts {
		if has_block_target(&inst) && inst.block == 0 {
			return stats
		}
	}
	for jt in f.jump_tables {
		for t in jt.targets {
			if t == 0 {
				return stats
			}
		}
	}
	entry := f.blocks[0]
	insts := f.insts[entry.first:][:entry.n]
	// P: sp adjustment and saves
	p := 0
	for p < len(insts) {
		inst := &insts[p]
		ops := operands(inst)
		is_save := inst.pseudo == .None && (inst.op == .Sd || inst.op == .Fsd) &&
			(inst.rs1 == SP || inst.rs1 == T6) && int(inst.rs2) in SAVED_OR_RA
		if !(is_save || ops.def == SP || ops.def == T6) {
			break
		}
		p += 1
	}
	if p == 0 {
		return stats
	}
	// terminator: b<cc> X then j Y, or b<cc> X falling into block 1
	n := len(insts)
	if n - p < 1 {
		return stats
	}
	br_i := n - 1
	other := u32(1) // the successor that is not the branch target
	if insts[n - 1].pseudo == .J {
		br_i = n - 2
		other = insts[n - 1].block
	}
	if br_i < p || !is_branch(&insts[br_i]) {
		return stats
	}
	br := insts[br_i]

	// The instructions from block b to a return, through jumps and
	// fallthroughs (at most 4 blocks), without the epilogue and ending in
	// the ret; ok = false if the path branches or does not return.
	path_tail :: proc(f: ^MFunction, b: u32) -> (tail: [dynamic]MInst, ok: bool) {
		tail = make([dynamic]MInst, 0, 8, context.temp_allocator)
		t := b
		for _ in 0 ..< 4 {
			if t == 0 || int(t) >= len(f.blocks) {
				return
			}
			blk := f.blocks[t]
			insts := f.insts[blk.first:][:blk.n]
			if blk.n > 0 && insts[blk.n - 1].pseudo == .Ret {
				k := int(blk.n) - 1
				for k > 0 {
					inst := &insts[k - 1]
					ops := operands(inst)
					is_restore := inst.pseudo == .None && (inst.op == .Ld || inst.op == .Fld) &&
						(inst.rs1 == SP || inst.rs1 == T6) && int(inst.rd) in SAVED_OR_RA
					if !(is_restore || ops.def == SP || ops.def == T6) {
						break
					}
					k -= 1
				}
				append(&tail, ..insts[:k])
				append(&tail, insts[blk.n - 1])
				return tail, true
			}
			if blk.n > 0 && insts[blk.n - 1].pseudo == .J {
				append(&tail, ..insts[:blk.n - 1])
				t = insts[blk.n - 1].block
				continue
			}
			// falls through (a branch or jump table in it fails later)
			append(&tail, ..insts[:])
			t += 1
		}
		return
	}
	fast, slow := br.block, other
	invert := false
	path, pok := path_tail(f, fast)
	if !pok {
		fast, slow = other, br.block
		invert = true
		path, pok = path_tail(f, fast)
		if !pok {
			return stats
		}
	}
	if fast == 0 {
		return stats
	}

	// S: copies into callee-saved registers become aliases
	alias: [64]Reg
	for &a in alias {
		a = NO_REG
	}
	rewrite :: proc(inst: ^MInst, alias: ^[64]Reg) -> bool {
		ops := operands(inst)
		for u in ops.uses {
			if u == NO_REG || int(u) not_in CALLEE_SAVED {
				continue
			}
			if alias[u] == NO_REG {
				return false // reads a callee-saved value of the caller
			}
		}
		if is_physical(inst.rs1) && int(inst.rs1) in CALLEE_SAVED && (ops.uses[0] == inst.rs1) {
			inst.rs1 = alias[inst.rs1]
		}
		if is_physical(inst.rs2) && int(inst.rs2) in CALLEE_SAVED && (ops.uses[1] == inst.rs2) {
			inst.rs2 = alias[inst.rs2]
		}
		return true
	}
	// a write to x ends every alias that reads x
	clobber :: proc(d: Reg, alias: ^[64]Reg) {
		if d == NO_REG {
			return
		}
		for &a in alias {
			if a == d {
				a = NO_REG
			}
		}
	}
	early := make([dynamic]MInst, 0, n, context.temp_allocator)
	late := make([dynamic]MInst, 0, 4, context.temp_allocator)
	for i in p ..< br_i {
		inst := insts[i]
		if !frame_neutral(&inst) {
			return stats
		}
		d := operands(&inst).def
		// the sunk copies read their sources after S: S must not change them
		for a in alias {
			if a != NO_REG && a == d {
				return stats
			}
		}
		if inst.pseudo == .Mv && int(d) in CALLEE_SAVED && is_physical(inst.rs1) && int(inst.rs1) not_in CALLEE_SAVED {
			clobber(d, &alias)
			append(&late, inst)
			alias[d] = inst.rs1
			continue
		}
		if !rewrite(&inst, &alias) {
			return stats
		}
		if d != NO_REG && int(d) in CALLEE_SAVED {
			return stats
		}
		clobber(d, &alias)
		append(&early, inst)
	}
	if !rewrite(&br, &alias) {
		return stats
	}
	// the fast path's tail, same rules
	tail := make([dynamic]MInst, 0, len(path), context.temp_allocator)
	for i in 0 ..< len(path) - 1 {
		inst := path[i]
		if !frame_neutral(&inst) || !rewrite(&inst, &alias) {
			return stats
		}
		d := operands(&inst).def
		if d != NO_REG && int(d) in CALLEE_SAVED {
			return stats
		}
		clobber(d, &alias)
		append(&tail, inst)
	}
	ret := path[len(path) - 1]
	for r in transmute(Reg_Set)u64(ret.imm) {
		if r in CALLEE_SAVED {
			return stats
		}
	}
	append(&tail, ret)

	// rebuild: entry (S', branch to R'), N (P, sunk copies, j slow), the
	// old blocks 1.., then R'
	shift :: proc(b: u32) -> u32 {
		return b + 1 if b >= 1 && b != NO_BLOCK else b
	}
	rp := nb + 1 // R' index after the insert
	out := make([dynamic]MInst, 0, len(f.insts) + len(early) + len(tail) + 4)
	blocks := make([dynamic]MBlock, 0, nb + 2)
	start := u32(0)
	for inst in early {
		append(&out, inst)
	}
	b := br
	b.block = rp
	if invert {
		b.op = INVERSE_BRANCH[b.op]
	}
	append(&out, b)
	append(&blocks, MBlock{start, u32(len(out)) - start})
	start = u32(len(out))
	for i in 0 ..< p {
		append(&out, insts[i])
	}
	for inst in late {
		append(&out, inst)
	}
	append(&out, mk_j(shift(slow)))
	append(&blocks, MBlock{start, u32(len(out)) - start})
	for ob in 1 ..< nb {
		start = u32(len(out))
		blk := f.blocks[ob]
		for i in blk.first ..< blk.first + blk.n {
			inst := f.insts[i]
			if has_block_target(&inst) {
				inst.block = shift(inst.block)
			}
			append(&out, inst)
		}
		append(&blocks, MBlock{start, u32(len(out)) - start})
	}
	start = u32(len(out))
	for inst in tail {
		append(&out, inst)
	}
	append(&blocks, MBlock{start, u32(len(out)) - start})
	for &jt in f.jump_tables {
		for &t in jt.targets {
			t = shift(t)
		}
	}
	delete(f.insts)
	delete(f.blocks)
	f.insts = out
	f.blocks = blocks
	stats.wrapped = 1
	return stats
}
