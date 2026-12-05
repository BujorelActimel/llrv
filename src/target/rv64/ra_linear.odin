package rv64

// Linear-scan register allocation (Poletto and Sarkar, "Linear Scan
// Register Allocation", TOPLAS 1999), first version:
//
//   1. liveness: live-in / live-out sets of virtual registers per block
//      (backward dataflow over the CFG of the MIR);
//   2. one live interval per virtual register, from its first to its last
//      live position (no holes, no splitting yet);
//   3. linear scan over the intervals in start order; when no register is
//      free, the interval that ends furthest away is spilled to a stack slot;
//   4. rewrite: virtual operands become their registers; spilled ones are
//      reloaded into / stored from scratch registers around each instruction,
//      as in the naive allocator. Moves that became `mv r, r` disappear.
//
// Registers:
//   - intervals that cross a call get only callee-saved registers (s0-s11,
//     fs0-fs11), which are saved in the prologue and restored before each
//     return;
//   - other intervals prefer the caller-saved t3-t5 / ft3-ft11 first;
//   - not allocated: a0-a7 / fa0-fa7 (isel uses them in short fixed
//     sequences around calls, returns and entry; excluding them avoids
//     conflicts by construction), t0-t2 / ft0-ft2 (spill scratch), t6
//     (frame and branch scratch), ra, sp, gp, tp, zero.
//
// Functions that call a returns_twice function (setjmp) keep the naive
// allocator: after a longjmp, values in registers would be stale.
//
// In debug builds, check_allocation verifies the result independently of
// the intervals: a forward dataflow over the CFG tracks which virtual
// register each physical register holds and checks every use.

import "core:fmt"
import "core:slice"
import "core:strings"

@(private)
ALLOC_INT_CALLER := [?]Reg{T3, T4, T5}
@(private)
ALLOC_INT_CALLEE := [?]Reg{S1, S2, S2 + 1, S2 + 2, S2 + 3, S2 + 4, S2 + 5, S2 + 6, S2 + 7, S2 + 8, S11, S0}
// ft3-ft7, ft8-ft11
@(private)
ALLOC_FP_CALLER := [?]Reg{FT0 + 3, FT0 + 4, FT0 + 5, FT0 + 6, FT0 + 7, FT8, FT8 + 1, FT8 + 2, FT11}
// fs0-fs1, fs2-fs11
@(private)
ALLOC_FP_CALLEE := [?]Reg{FS0, FS0 + 1, FS2, FS2 + 1, FS2 + 2, FS2 + 3, FS2 + 4, FS2 + 5, FS2 + 6, FS2 + 7, FS2 + 8, FS2 + 9}

@(private)
CALLEE_SAVED :: Reg_Set{8, 9, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 40, 41, 50, 51, 52, 53, 54, 55, 56, 57, 58, 59}

@(private)
Interval :: struct {
	vreg:  Reg,
	start: i32,
	end:   i32,
	cross: bool, // a call lies strictly inside
}

// Live sets: one bit per virtual register, `words` u64 per block.
@(private)
Bitsets :: struct {
	words: int,
	bits:  []u64,
}

@(private)
bitset_row :: #force_inline proc(b: ^Bitsets, block: int) -> []u64 {
	return b.bits[block * b.words:][:b.words]
}

Regalloc_Stats :: struct {
	intervals: int,
	spilled:   int,
	moves_removed: int,
}

regalloc_linear :: proc(f: ^MFunction, check: bool) -> Regalloc_Stats {
	stats: Regalloc_Stats
	nv := len(f.vreg_class)
	nb := len(f.blocks)
	if nv == 0 {
		check_physical(f)
		return stats
	}

	// --- CFG ---
	succ_list := make([dynamic][dynamic]u32, nb, context.temp_allocator)
	for b in 0 ..< nb {
		succ_list[b] = make([dynamic]u32, context.temp_allocator)
		insts := block_insts(f, u32(b))
		falls := true
		for &inst in insts {
			if has_block_target(&inst) {
				append(&succ_list[b], inst.block)
			}
		}
		if len(insts) > 0 {
			last := &insts[len(insts) - 1]
			// no fallthrough after an unconditional jump, a return, or the
			// ebreak of an IR `unreachable` (it traps)
			if last.pseudo == .J || last.pseudo == .Ret || (last.pseudo == .None && (last.op == .Ebreak || (last.op == .Jal && last.rd == ZERO))) {
				falls = false
			}
		}
		if falls && b + 1 < nb {
			append(&succ_list[b], u32(b + 1))
		}
	}

	// --- liveness ---
	words := (nv + 63) / 64
	mk :: proc(nb, words: int) -> Bitsets {
		return Bitsets{words, make([]u64, nb * words, context.temp_allocator)}
	}
	gen, kill, live_in, live_out := mk(nb, words), mk(nb, words), mk(nb, words), mk(nb, words)
	vidx :: #force_inline proc(r: Reg) -> int { return int(r - VREG_BASE) }
	for b in 0 ..< nb {
		g, k := bitset_row(&gen, b), bitset_row(&kill, b)
		for &inst in block_insts(f, u32(b)) {
			ops := operands(&inst)
			for u in ops.uses {
				if is_virtual(u) {
					i := vidx(u)
					if k[i / 64] & (1 << uint(i % 64)) == 0 {
						g[i / 64] |= 1 << uint(i % 64)
					}
				}
			}
			if is_virtual(ops.def) {
				i := vidx(ops.def)
				k[i / 64] |= 1 << uint(i % 64)
			}
		}
	}
	for changed := true; changed; {
		changed = false
		for b := nb - 1; b >= 0; b -= 1 {
			out := bitset_row(&live_out, b)
			for s in succ_list[b] {
				sin := bitset_row(&live_in, int(s))
				for w in 0 ..< words {
					out[w] |= sin[w]
				}
			}
			in_ := bitset_row(&live_in, b)
			g, k := bitset_row(&gen, b), bitset_row(&kill, b)
			for w in 0 ..< words {
				n := g[w] | (out[w] & ~k[w])
				if n != in_[w] {
					in_[w] = n
					changed = true
				}
			}
		}
	}

	// --- intervals ---
	// Position of instruction i: uses at 2i, its def at 2i+1.
	start := make([]i32, nv, context.temp_allocator)
	end := make([]i32, nv, context.temp_allocator)
	for v in 0 ..< nv {
		start[v], end[v] = max(i32), -1
	}
	widen :: #force_inline proc(start, end: []i32, v: int, p: i32) {
		start[v] = min(start[v], p)
		end[v] = max(end[v], p)
	}
	calls: [dynamic]i32
	calls.allocator = context.temp_allocator
	for b in 0 ..< nb {
		blk := f.blocks[b]
		bs := i32(2 * blk.first)
		be := i32(2 * (blk.first + blk.n)) - 1
		if blk.n == 0 {
			be = bs
		}
		in_, out := bitset_row(&live_in, b), bitset_row(&live_out, b)
		for w in 0 ..< words {
			for x := in_[w]; x != 0; x &= x - 1 {
				widen(start, end, w * 64 + int(ctz(x)), bs)
			}
			for x := out[w]; x != 0; x &= x - 1 {
				widen(start, end, w * 64 + int(ctz(x)), be)
			}
		}
		for i in blk.first ..< blk.first + blk.n {
			inst := &f.insts[i]
			ops := operands(inst)
			for u in ops.uses {
				if is_virtual(u) {
					widen(start, end, vidx(u), i32(2 * i))
				}
			}
			if is_virtual(ops.def) {
				widen(start, end, vidx(ops.def), i32(2 * i + 1))
			}
			if is_call(inst) {
				append(&calls, i32(2 * i))
			}
		}
	}
	intervals := make([dynamic]Interval, 0, nv, context.temp_allocator)
	for v in 0 ..< nv {
		if end[v] < 0 {
			continue
		}
		iv := Interval{vreg = VREG_BASE + Reg(v), start = start[v], end = end[v]}
		// first call position after start
		k, _ := slice.binary_search_by(calls[:], iv.start, proc(a, b: i32) -> slice.Ordering {
			return slice.cmp(a, b)
		})
		for k < len(calls) && calls[k] <= iv.start {
			k += 1
		}
		iv.cross = k < len(calls) && calls[k] < iv.end
		append(&intervals, iv)
	}
	slice.sort_by(intervals[:], proc(a, b: Interval) -> bool { return a.start < b.start })
	stats.intervals = len(intervals)

	// --- linear scan ---
	assign := make([]Reg, nv, context.temp_allocator)
	for &a in assign {
		a = NO_REG
	}
	free: Reg_Set
	for r in ALLOC_INT_CALLER { free += {int(r)} }
	for r in ALLOC_INT_CALLEE { free += {int(r)} }
	for r in ALLOC_FP_CALLER { free += {int(r)} }
	for r in ALLOC_FP_CALLEE { free += {int(r)} }
	active: [dynamic]Interval // sorted by end
	active.allocator = context.temp_allocator

	for it in intervals {
		// expire intervals that ended before this one starts
		n := 0
		for a in active {
			if a.end < it.start {
				free += {int(assign[vidx(a.vreg)])}
			} else {
				active[n] = a
				n += 1
			}
		}
		resize(&active, n)

		fp := f.vreg_class[vidx(it.vreg)] == .Fp
		caller := ALLOC_FP_CALLER[:] if fp else ALLOC_INT_CALLER[:]
		callee := ALLOC_FP_CALLEE[:] if fp else ALLOC_INT_CALLEE[:]
		reg := NO_REG
		if !it.cross {
			for r in caller {
				if int(r) in free {
					reg = r
					break
				}
			}
		}
		if reg == NO_REG {
			for r in callee {
				if int(r) in free {
					reg = r
					break
				}
			}
		}
		if reg == NO_REG {
			// spill whichever ends last: an active interval of the same class
			// whose register this one may use, or this one
			victim := -1
			for a, k in active {
				if f.vreg_class[vidx(a.vreg)] != f.vreg_class[vidx(it.vreg)] {
					continue
				}
				if it.cross && int(assign[vidx(a.vreg)]) not_in CALLEE_SAVED {
					continue
				}
				if victim < 0 || a.end > active[victim].end {
					victim = k
				}
			}
			stats.spilled += 1
			if victim >= 0 && active[victim].end > it.end {
				reg = assign[vidx(active[victim].vreg)]
				assign[vidx(active[victim].vreg)] = NO_REG
				ordered_remove(&active, victim)
			} else {
				continue // this interval lives in its stack slot
			}
		} else {
			free -= {int(reg)}
		}
		assign[vidx(it.vreg)] = reg
		// insert keeping `active` sorted by end
		pos := len(active)
		for pos > 0 && active[pos - 1].end > it.end {
			pos -= 1
		}
		inject_at(&active, pos, it)
	}

	if check {
		check_allocation(f, assign, succ_list[:])
	}

	// --- rewrite ---
	used_callee: Reg_Set
	for a in assign {
		if a != NO_REG && int(a) in CALLEE_SAVED {
			used_callee += {int(a)}
		}
	}
	save_slot: [64]u32
	for r in used_callee {
		save_slot[r] = new_frame_object(f, 8, 8)
	}
	slot := make([]u32, nv, context.temp_allocator)
	for &s in slot {
		s = max(u32)
	}
	slot_of :: proc(f: ^MFunction, slot: []u32, r: Reg) -> u32 {
		i := r - VREG_BASE
		if slot[i] == max(u32) {
			slot[i] = new_frame_object(f, 8, 8)
		}
		return slot[i]
	}
	scratch :: proc(f: ^MFunction, r: Reg, pos: int) -> Reg {
		return SCRATCH_FP[pos] if reg_class(f, r) == .Fp else SCRATCH_INT[pos]
	}
	save_restore :: proc(out: ^[dynamic]MInst, r: int, obj: u32, store: bool) {
		fp := r >= 32
		if store {
			append(out, mk_frame(mk_store(.Fsd if fp else .Sd, Reg(r), NO_REG, 0), obj))
		} else {
			append(out, mk_frame(mk_i(.Fld if fp else .Ld, Reg(r), NO_REG, 0), obj))
		}
	}

	out := make([dynamic]MInst, 0, len(f.insts) + 16)
	blocks := make([dynamic]MBlock, 0, nb)
	for b in 0 ..< nb {
		first := u32(len(out))
		if b == 0 {
			for r in used_callee {
				save_restore(&out, r, save_slot[r], true)
			}
		}
		for inst in block_insts(f, u32(b)) {
			n := inst
			if n.pseudo == .Ret {
				for r in used_callee {
					save_restore(&out, r, save_slot[r], false)
				}
			}
			if .Frame not_in n.flags && is_virtual(n.rs1) {
				if a := assign[vidx(n.rs1)]; a != NO_REG {
					n.rs1 = a
				} else {
					s := scratch(f, n.rs1, 0)
					op := Op.Fld if reg_class(f, n.rs1) == .Fp else Op.Ld
					append(&out, mk_frame(mk_i(op, s, NO_REG, 0), slot_of(f, slot, n.rs1)))
					n.rs1 = s
				}
			}
			if is_virtual(n.rs2) {
				if a := assign[vidx(n.rs2)]; a != NO_REG {
					n.rs2 = a
				} else {
					s := scratch(f, n.rs2, 1)
					op := Op.Fld if reg_class(f, n.rs2) == .Fp else Op.Ld
					append(&out, mk_frame(mk_i(op, s, NO_REG, 0), slot_of(f, slot, n.rs2)))
					n.rs2 = s
				}
			}
			spilled_def := NO_REG
			if is_virtual(n.rd) {
				if a := assign[vidx(n.rd)]; a != NO_REG {
					n.rd = a
				} else {
					spilled_def = n.rd
					n.rd = scratch(f, spilled_def, 2)
				}
			}
			if n.pseudo == .Mv && n.rd == n.rs1 {
				stats.moves_removed += 1
			} else {
				append(&out, n)
			}
			if spilled_def != NO_REG {
				op := Op.Fsd if reg_class(f, spilled_def) == .Fp else Op.Sd
				append(&out, mk_frame(mk_store(op, n.rd, NO_REG, 0), slot_of(f, slot, spilled_def)))
			}
		}
		append(&blocks, MBlock{first, u32(len(out)) - first})
	}
	f.insts = out
	f.blocks = blocks
	check_physical(f)
	return stats
}

// Independent check of an allocation (CLAUDE.md, section 5.7): a forward
// dataflow over the CFG of which virtual register each physical register
// holds, checking that every use of an allocated virtual register reads a
// register that holds exactly it. Calls clobber the caller-saved registers.
// Spilled virtual registers are always stored after their definition and
// reloaded before each use, so they need no tracking.
@(private)
check_allocation :: proc(f: ^MFunction, assign: []Reg, succs: [][dynamic]u32) {
	nb := len(f.blocks)
	TOP :: Reg(0xFFFF_FFFE) // block not reached yet
	UNKNOWN :: NO_REG
	State :: [64]Reg
	entry := make([]State, nb, context.temp_allocator)
	for &s in entry {
		for &r in s {
			r = TOP
		}
	}
	for &r in entry[0] {
		r = UNKNOWN
	}
	transfer :: proc(f: ^MFunction, b: int, st: ^State, assign: []Reg, report: bool) {
		blk := f.blocks[b]
		for i in blk.first ..< blk.first + blk.n {
			inst := &f.insts[i]
			ops := operands(inst)
			for u in ops.uses {
				if !is_virtual(u) {
					continue
				}
				a := assign[u - VREG_BASE]
				if a != NO_REG && st[a] != u && report {
					dump_allocation(f, assign)
					cg_fail("regalloc check: @%s: instruction %d reads v%d from %s, which holds %s",
						f.name, i, u32(u - VREG_BASE), reg_name(a), held(st[a]))
				}
			}
			for r in implicit_defs(f, inst) {
				st[r] = UNKNOWN
			}
			if ops.def != NO_REG {
				if is_virtual(ops.def) {
					if a := assign[ops.def - VREG_BASE]; a != NO_REG {
						st[a] = ops.def
					}
				} else {
					st[ops.def] = UNKNOWN
				}
			}
		}
	}
	for changed := true; changed; {
		changed = false
		for b in 0 ..< nb {
			if entry[b][0] == TOP {
				continue
			}
			st := entry[b]
			transfer(f, b, &st, assign, false)
			for s in succs[b] {
				dst := &entry[s]
				for r in 0 ..< 64 {
					merged := st[r] if dst[r] == TOP || dst[r] == st[r] else UNKNOWN
					if merged != dst[r] {
						dst[r] = merged
						changed = true
					}
				}
			}
		}
	}
	for b in 0 ..< nb {
		if entry[b][0] == TOP {
			continue // unreachable block
		}
		st := entry[b]
		transfer(f, b, &st, assign, true)
	}
}

@(private)
reg_name :: proc(r: Reg) -> string {
	return X_NAMES[r] if r < 32 else F_NAMES[r - 32]
}

@(private)
held :: proc(r: Reg) -> string {
	if r == NO_REG {
		return "an unknown value"
	}
	return fmt.tprintf("v%d", u32(r - VREG_BASE))
}

// On a checker failure: the MIR before rewriting, with instruction indices
// and the register of every allocated virtual register, to stderr.
@(private)
dump_allocation :: proc(f: ^MFunction, assign: []Reg) {
	sb := strings.builder_make(context.temp_allocator)
	for b in 0 ..< u32(len(f.blocks)) {
		fmt.sbprintf(&sb, "block %d:\n", b)
		blk := f.blocks[b]
		for i in blk.first ..< blk.first + blk.n {
			fmt.sbprintf(&sb, "  %4d  ", i)
			write_inst(&sb, f, &f.insts[i], nil)
			strings.write_byte(&sb, '\n')
		}
	}
	strings.write_string(&sb, "assignment:")
	for a, v in assign {
		if a != NO_REG {
			fmt.sbprintf(&sb, " v%d=%s", v, reg_name(a))
		}
	}
	fmt.eprintln(strings.to_string(sb))
}
