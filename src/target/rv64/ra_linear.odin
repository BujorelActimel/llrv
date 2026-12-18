package rv64

// Linear-scan register allocation (Poletto and Sarkar, "Linear Scan
// Register Allocation", TOPLAS 1999, with the lifetime holes of Wimmer and
// Franz, "Linear Scan Register Allocation on SSA Form", CGO 2010):
//
//   1. liveness: live-out sets of virtual registers per block (backward
//      dataflow over the CFG of the MIR);
//   2. lifetime intervals: per virtual register a sorted list of ranges,
//      with holes where the value is dead;
//   3. copy coalescing: the two sides of a `mv` whose ranges do not
//      intersect become one register (hottest copies first), so most phi
//      copies disappear, in registers and in spill slots alike;
//   4. linear scan over the intervals in start order, with active and
//      inactive (in a hole) sets; when no register is free for the whole
//      interval, the register whose conflicting intervals cost least is
//      taken if they cost less than this one, else this one is spilled.
//      Intervals are spilled whole, with one exception: an interval that
//      crosses calls may take a caller-saved register when saving it before
//      and reloading it after each call it crosses costs less (loop-weighted)
//      than spilling it whole ("saved at calls", a split at the calls);
//   5. rewrite: virtual operands become their registers; spilled ones are
//      reloaded into / stored from scratch registers around each instruction,
//      as in the naive allocator. Moves that became `mv r, r` disappear.
//
// Registers:
//   - intervals that cross a call get callee-saved registers (s0-s11,
//     fs0-fs11), which are saved in the prologue and restored before each
//     return; when none is free, a caller-saved register saved and restored
//     around each call it crosses, if that is cheaper than spilling;
//   - other intervals also get the caller-saved t3-t5 / ft3-ft11 and the
//     argument registers a0-a7 / fa0-fa7. Isel uses argument registers
//     only in short fixed sequences (incoming arguments at entry, argument
//     moves before a call, the result after it, the value before `ret`);
//     those fixed lifetimes are computed first, and an interval may take an
//     argument register only where it overlaps none of them;
//   - copy hints: an interval first tries the register of the other side of
//     a `mv` it takes part in, so argument and phi moves often disappear;
//   - not allocated: t0-t2 / ft0-ft2 (spill scratch), t6 (frame and branch
//     scratch), ra, sp, gp, tp, zero.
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

// Argument registers, high ones first (a0/fa0 are the most used by calls
// and returns, so they are tried last).
@(private)
ALLOC_INT_ARG := [?]Reg{A7, A6, A5, A4, A3, A2, A1, A0}
@(private)
ALLOC_FP_ARG := [?]Reg{FA7, FA7 - 1, FA7 - 2, FA7 - 3, FA7 - 4, FA7 - 5, FA7 - 6, FA0}

@(private)
CALLEE_SAVED :: Reg_Set{8, 9, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 40, 41, 50, 51, 52, 53, 54, 55, 56, 57, 58, 59}

@(private)
Interval :: struct {
	vreg:  Reg,
	start: i32, // first position of the first range
	end:   i32, // last position of the last range
	first: u32, // ranges[first:][:n]
	n:     u32,
	cross: bool, // a call lies strictly inside
	cost:  f32,  // spill cost per position: loop-weighted uses and defs / length
	weight:    f32, // loop-weighted uses and defs: what spilling it whole costs
	call_cost: f32, // loop-weighted save + reload around each call it crosses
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
	coalesced: int,
	saved_at_calls: int, // intervals in caller-saved registers, saved around their calls
}

regalloc_linear :: proc(f: ^MFunction, check: bool, coalesce := true) -> Regalloc_Stats {
	stats: Regalloc_Stats
	nv := len(f.vreg_class)
	nb := len(f.blocks)
	if nv == 0 {
		check_physical(f)
		return stats
	}

	// --- CFG ---
	succ_list := mir_successors(f)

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

	// --- loop depth (for spill costs) ---
	// Back edges from a depth-first search (an edge to a block on the DFS
	// stack); the natural loop of a header is the header plus every block
	// that reaches one of its back edges' sources without passing the
	// header. Depth of a block = number of loops containing it. Block
	// index order is not used: isel appends split edges and switch trees
	// after the IR blocks.
	depth := loop_depths(succ_list)
	weight := make([]f32, nv, context.temp_allocator)
	@(static, rodata) POW10 := [5]f32{1, 10, 100, 1000, 10000}

	// --- intervals ---
	// Position of instruction i: uses at 2i, its def at 2i+1. An interval is
	// a sorted list of disjoint ranges with holes where the value is dead
	// (Wimmer and Franz), built backward per block from the live-out sets.
	Raw :: struct {
		v: u32,
		r: Range,
	}
	raw := make([dynamic]Raw, 0, nv * 2, context.temp_allocator)
	open_end := make([]i32, nv, context.temp_allocator)
	for &e in open_end {
		e = -1
	}
	opened: [dynamic]int
	opened.allocator = context.temp_allocator
	calls: [dynamic]i32
	calls.allocator = context.temp_allocator
	call_w: [dynamic]f32 // loop weight of each call, parallel to calls
	call_w.allocator = context.temp_allocator
	for b := nb - 1; b >= 0; b -= 1 {
		blk := f.blocks[b]
		bs := i32(2 * blk.first)
		be := i32(2 * (blk.first + blk.n)) - 1
		if blk.n == 0 {
			be = bs
		}
		out := bitset_row(&live_out, b)
		for w in 0 ..< words {
			for x := out[w]; x != 0; x &= x - 1 {
				v := w * 64 + int(ctz(x))
				open_end[v] = be
				append(&opened, v)
			}
		}
		w := POW10[min(depth[b], 4)]
		for i := int(blk.first + blk.n) - 1; i >= int(blk.first); i -= 1 {
			inst := &f.insts[i]
			ops := operands(inst)
			if is_virtual(ops.def) {
				d := vidx(ops.def)
				weight[d] += w
				if open_end[d] >= 0 {
					append(&raw, Raw{u32(d), {i32(2 * i + 1), open_end[d]}})
					open_end[d] = -1
				} else {
					append(&raw, Raw{u32(d), {i32(2 * i + 1), i32(2 * i + 1)}}) // dead def
				}
			}
			for u in ops.uses {
				if is_virtual(u) {
					x := vidx(u)
					weight[x] += w
					if open_end[x] < 0 {
						open_end[x] = i32(2 * i)
						append(&opened, x)
					}
				}
			}
			if is_call(inst) {
				append(&calls, i32(2 * i))
				append(&call_w, w)
			}
		}
		for v in opened {
			if open_end[v] >= 0 {
				append(&raw, Raw{u32(v), {bs, open_end[v]}})
				open_end[v] = -1
			}
		}
		clear(&opened)
	}
	slice.reverse(calls[:])
	slice.reverse(call_w[:])
	// group by register; ranges arrive in decreasing position order when
	// block order matches instruction order (else sorted below)
	first_of := make([]u32, nv + 1, context.temp_allocator)
	for r in raw {
		first_of[r.v + 1] += 1
	}
	for v in 0 ..< nv {
		first_of[v + 1] += first_of[v]
	}
	ranges := make([]Range, len(raw), context.temp_allocator)
	fill := make([]u32, nv, context.temp_allocator)
	for r in raw {
		ranges[first_of[r.v + 1] - 1 - fill[r.v]] = r.r // reversed: increasing
		fill[r.v] += 1
	}
	// per-register range lists, merging ranges that touch (consecutive blocks)
	vr := make([][]Range, nv, context.temp_allocator)
	for v in 0 ..< nv {
		lo, hi := first_of[v], first_of[v + 1]
		if lo == hi {
			continue
		}
		rs := ranges[lo:hi]
		if !slice.is_sorted_by(rs, range_less) {
			slice.sort_by(rs, range_less) // blocks added late by isel (switch trees)
		}
		n := lo
		for k in lo + 1 ..< hi {
			if ranges[k][0] <= ranges[n][1] + 1 {
				ranges[n][1] = max(ranges[n][1], ranges[k][1])
			} else {
				n += 1
				ranges[n] = ranges[k]
			}
		}
		vr[v] = ranges[lo:n + 1]
	}

	// --- copy coalescing ---
	// A `mv d, s` between virtual registers of one class whose live ranges
	// do not intersect: d and s become one register (union-find, hottest
	// copies first) and the move disappears. Removes the phi copies between
	// a loop header and the blocks that feed it, also when spilled.
	rep := make([]Reg, nv, context.temp_allocator)
	for v in 0 ..< nv {
		rep[v] = VREG_BASE + Reg(v)
	}
	find :: proc(rep: []Reg, r: Reg) -> Reg {
		x := r
		for rep[x - VREG_BASE] != x {
			x = rep[x - VREG_BASE]
		}
		for y := r; rep[y - VREG_BASE] != x; { // path compression
			n := rep[y - VREG_BASE]
			rep[y - VREG_BASE] = x
			y = n
		}
		return x
	}
	if coalesce {
		Copy :: struct {
			d, s: Reg,
			w:    f32,
		}
		copies: [dynamic]Copy
		copies.allocator = context.temp_allocator
		for b in 0 ..< nb {
			for &inst in block_insts(f, u32(b)) {
				if inst.pseudo == .Mv && is_virtual(inst.rd) && is_virtual(inst.rs1) && inst.rd != inst.rs1 &&
				   f.vreg_class[vidx(inst.rd)] == f.vreg_class[vidx(inst.rs1)] {
					append(&copies, Copy{inst.rd, inst.rs1, POW10[min(depth[b], 4)]})
				}
			}
		}
		slice.stable_sort_by(copies[:], proc(a, b: Copy) -> bool { return a.w > b.w })
		// definitions per register: a copy between two registers defined
		// once each holds the same value as its source for as long as both
		// live, so they may share a register even where both are live
		// (phi registers, defined on every incoming edge, may not)
		defs := make([]u32, nv, context.temp_allocator)
		for &inst in f.insts {
			if d := operands(&inst).def; is_virtual(d) {
				defs[vidx(d)] += 1
			}
		}
		for c in copies {
			x, y := vidx(find(rep, c.d)), vidx(find(rep, c.s))
			if x == y || len(vr[x]) == 0 || len(vr[y]) == 0 {
				continue
			}
			same_value := defs[x] == 1 && defs[y] == 1
			if !same_value && intersect_lists(vr[x], vr[y]) {
				continue
			}
			vr[x] = union_lists(vr[x], vr[y])
			vr[y] = nil
			weight[x] += weight[y]
			defs[x] = defs[x] + defs[y] - 1 // the copy becomes `mv r, r`
			rep[y] = VREG_BASE + Reg(x)
			stats.coalesced += 1
		}
		if stats.coalesced > 0 {
			for &inst in f.insts {
				if is_virtual(inst.rd) { inst.rd = find(rep, inst.rd) }
				if .Frame not_in inst.flags && is_virtual(inst.rs1) { inst.rs1 = find(rep, inst.rs1) }
				if is_virtual(inst.rs2) { inst.rs2 = find(rep, inst.rs2) }
			}
		}
	}

	// --- rematerialization ---
	// A register defined once, by a short li (at most 2 instructions), is
	// never stored when spilled: each use gets the li again. Spilling it is
	// cheap, so its spill cost is halved.
	remat := make([]bool, nv, context.temp_allocator)
	remat_val := make([]i64, nv, context.temp_allocator)
	{
		ndef := make([]u32, nv, context.temp_allocator)
		for &inst in f.insts {
			if d := operands(&inst).def; is_virtual(d) {
				ndef[vidx(d)] += 1
				if inst.pseudo == .Li && li_sequence(inst.imm).n <= 2 {
					remat[vidx(d)], remat_val[vidx(d)] = true, inst.imm
				}
			}
		}
		for v in 0 ..< nv {
			remat[v] &&= ndef[v] == 1
		}
	}
	cheap := make([]bool, nv, context.temp_allocator)
	for h in f.hoisted {
		if v := vidx(find(rep, h)); remat[v] {
			cheap[v] = true
		}
	}

	all := make([dynamic]Range, 0, len(raw), context.temp_allocator)
	intervals := make([dynamic]Interval, 0, nv, context.temp_allocator)
	for v in 0 ..< nv {
		if len(vr[v]) == 0 {
			continue
		}
		iv := Interval{vreg = VREG_BASE + Reg(v), first = u32(len(all)), n = u32(len(vr[v]))}
		append(&all, ..vr[v])
		rs := vr[v]
		iv.start, iv.end = rs[0][0], rs[len(rs) - 1][1]
		length: i32
		for r in rs {
			length += r[1] - r[0] + 1
			// the value must survive a call at c if s <= c < e (a range can
			// start at a call that begins its block)
			k, _ := slice.binary_search(calls[:], r[0])
			for ; k < len(calls) && calls[k] < r[1]; k += 1 {
				iv.cross = true
				iv.call_cost += 2 * call_w[k]
			}
		}
		iv.weight = weight[v]
		iv.cost = weight[v] / f32(length)
		if remat[v] {
			iv.cost *= 0.5
		}
		append(&intervals, iv)
	}
	ranges = all[:]
	slice.sort_by(intervals[:], proc(a, b: Interval) -> bool { return a.start < b.start })
	stats.intervals = len(intervals)

	// --- fixed lifetimes of argument registers ---
	// Ranges [start, end] in positions, per register, in order. A range opens
	// at a physical def (or at entry for incoming arguments) and extends to
	// the last use before the next def; isel never carries one across a
	// block boundary.
	fixed: [64][dynamic]Range
	for &l in fixed {
		l.allocator = context.temp_allocator
	}
	arg_regs := reg_set_of(..ALLOC_INT_ARG[:]) + reg_set_of(..ALLOC_FP_ARG[:])
	{
		NONE :: max(i32)
		open_s, open_e: [64]i32
		for r in 0 ..< 64 {
			open_s[r] = NONE
		}
		close :: proc(fixed: ^[64][dynamic]Range, open_s, open_e: ^[64]i32, r: int) {
			if open_s[r] != NONE && open_e[r] >= open_s[r] {
				append(&fixed[r], Range{open_s[r], open_e[r]})
			}
			open_s[r] = NONE
		}
		for b in 0 ..< nb {
			if b == 0 {
				for r in arg_regs {
					open_s[r], open_e[r] = -1, -2 // incoming argument, unused so far
				}
			}
			blk := f.blocks[b]
			for i in blk.first ..< blk.first + blk.n {
				inst := &f.insts[i]
				ops := operands(inst)
				use_at :: proc(f: ^MFunction, open_s, open_e: ^[64]i32, r: int, p: i32) {
					if open_s[r] == max(i32) {
						cg_fail("regalloc: @%s: %s is read at position %d without a definition in its block", f.name, reg_name(Reg(r)), p)
					}
					open_e[r] = p
				}
				for u in ops.uses {
					if is_physical(u) && int(u) in arg_regs {
						use_at(f, &open_s, &open_e, int(u), i32(2 * i))
					}
				}
				for r in implicit_uses(f, inst) {
					if r in arg_regs {
						use_at(f, &open_s, &open_e, r, i32(2 * i))
					}
				}
				defs := implicit_defs(f, inst)
				if is_physical(ops.def) && ops.def != ZERO {
					defs += {int(ops.def)}
				}
				for r in defs {
					if r in arg_regs {
						close(&fixed, &open_s, &open_e, r)
						open_s[r], open_e[r] = i32(2 * i + 1), i32(2 * i + 1)
					}
				}
			}
			for r in arg_regs {
				close(&fixed, &open_s, &open_e, r)
			}
		}
	}

	// --- copy hints ---
	hint_phys := make([]Reg, nv, context.temp_allocator)
	hint_copy := make([]Reg, nv, context.temp_allocator)
	for v in 0 ..< nv {
		hint_phys[v], hint_copy[v] = NO_REG, NO_REG
	}
	for &inst in f.insts {
		if inst.pseudo != .Mv {
			continue
		}
		pair := [2][2]Reg{{inst.rd, inst.rs1}, {inst.rs1, inst.rd}}
		for p in pair {
			if !is_virtual(p[0]) {
				continue
			}
			v := vidx(p[0])
			if is_physical(p[1]) && hint_phys[v] == NO_REG {
				hint_phys[v] = p[1]
			} else if is_virtual(p[1]) && hint_copy[v] == NO_REG {
				hint_copy[v] = p[1]
			}
		}
	}

	// --- linear scan (with lifetime holes) ---
	// active: intervals covering the current position; inactive: started,
	// not ended, in a hole at the current position. Intervals are still
	// spilled whole (no splitting).
	assign := make([]Reg, nv, context.temp_allocator)
	for &a in assign {
		a = NO_REG
	}
	allocatable: Reg_Set
	for r in ALLOC_INT_CALLER { allocatable += {int(r)} }
	for r in ALLOC_INT_CALLEE { allocatable += {int(r)} }
	for r in ALLOC_FP_CALLER { allocatable += {int(r)} }
	for r in ALLOC_FP_CALLEE { allocatable += {int(r)} }
	allocatable += arg_regs
	active, inactive, next: [dynamic]u32 // indices into intervals
	active.allocator = context.temp_allocator
	inactive.allocator = context.temp_allocator
	next.allocator = context.temp_allocator
	spilled: [dynamic]Interval
	spilled.allocator = context.temp_allocator
	cursor := make([]u32, len(intervals), context.temp_allocator) // first range with end >= position

	// Does interval k cover position p? Advances its cursor (p only grows).
	covers :: proc(iv: ^Interval, cur: ^u32, ranges: []Range, p: i32) -> bool {
		rs := ranges[iv.first:][:iv.n]
		for cur^ < iv.n && rs[cur^][1] < p {
			cur^ += 1
		}
		return cur^ < iv.n && rs[cur^][0] <= p
	}
	intersects :: intersect_lists
	// May `it` ever take r? Right class, callee-saved if it crosses a call,
	// and no overlap with r's fixed lifetimes.
	usable :: proc(r: Reg, it: ^Interval, rs: []Range, allocatable: Reg_Set, fixed: ^[64][dynamic]Range, fp: bool) -> bool {
		if r == NO_REG || int(r) not_in allocatable || (r >= 32) != fp {
			return false
		}
		if it.cross && int(r) not_in CALLEE_SAVED {
			return false
		}
		if len(fixed[r]) > 0 {
			for x in rs {
				if overlaps(fixed[r][:], x[0], x[1]) {
					return false
				}
			}
		}
		return true
	}

	saved: Reg_Set // callee-saved registers taken so far (the prologue saves them)
	callsave := make([]bool, nv, context.temp_allocator) // saved and restored around each crossed call
	for ci in 0 ..< u32(len(intervals)) {
		it := &intervals[ci]
		p := it.start
		rs := ranges[it.first:][:it.n]
		// active -> ended / inactive; inactive -> ended / active
		clear(&next)
		k := 0
		for a in active {
			iv := &intervals[a]
			if iv.end < p {
				continue
			}
			if covers(iv, &cursor[a], ranges, p) {
				active[k] = a
				k += 1
			} else {
				append(&next, a)
			}
		}
		resize(&active, k)
		k = 0
		for a in inactive {
			iv := &intervals[a]
			if iv.end < p {
				continue
			}
			if covers(iv, &cursor[a], ranges, p) {
				append(&active, a)
			} else {
				inactive[k] = a
				k += 1
			}
		}
		resize(&inactive, k)
		append(&inactive, ..next[:])

		fp := f.vreg_class[vidx(it.vreg)] == .Fp
		// registers held, somewhere in `it`'s lifetime, by another interval
		blocked: Reg_Set
		for a in active {
			blocked += {int(assign[vidx(intervals[a].vreg)])}
		}
		for a in inactive {
			r := assign[vidx(intervals[a].vreg)]
			if int(r) in blocked || (r >= 32) != fp {
				continue
			}
			iv := &intervals[a]
			if intersects(ranges[iv.first + cursor[a]:iv.first + iv.n], rs) {
				blocked += {int(r)}
			}
		}

		caller := ALLOC_FP_CALLER[:] if fp else ALLOC_INT_CALLER[:]
		args := ALLOC_FP_ARG[:] if fp else ALLOC_INT_ARG[:]
		callee := ALLOC_FP_CALLEE[:] if fp else ALLOC_INT_CALLEE[:]
		// a hoisted constant: only registers that add no callee save
		deny: Reg_Set
		if cheap[vidx(it.vreg)] {
			deny = CALLEE_SAVED - saved
		}
		reg := NO_REG
		hints := [2]Reg{hint_phys[vidx(it.vreg)], NO_REG}
		if c := hint_copy[vidx(it.vreg)]; c != NO_REG {
			hints[1] = assign[vidx(c)]
		}
		for h in hints {
			if h != NO_REG && int(h) not_in blocked && usable(h, it, rs, allocatable - deny, &fixed, fp) {
				reg = h
				break
			}
		}
		for list in ([3][]Reg{caller, args, callee}) {
			if reg != NO_REG {
				break
			}
			for r in list {
				if int(r) not_in blocked && usable(r, it, rs, allocatable - deny, &fixed, fp) {
					reg = r
					break
				}
			}
		}
		// A crossing interval with no callee-saved register free: a caller-
		// saved one, saved and restored around each call it crosses, when
		// that costs less than spilling it whole.
		if reg == NO_REG && it.cross && it.call_cost < it.weight && !cheap[vidx(it.vreg)] {
			for r in caller {
				if int(r) not_in blocked && int(r) in allocatable && (len(fixed[r]) == 0 || !overlaps_any(fixed[r][:], rs)) {
					reg = r
					callsave[vidx(it.vreg)] = true
					stats.saved_at_calls += 1
					break
				}
			}
		}
		if reg == NO_REG {
			// Spill: the register whose conflicting intervals cost least in
			// total, if that is less than this interval's cost; else this one.
			cost: [64]f32
			for a in active {
				cost[assign[vidx(intervals[a].vreg)]] += intervals[a].cost
			}
			for a in inactive {
				iv := &intervals[a]
				r := assign[vidx(iv.vreg)]
				if (r >= 32) == fp && intersects(ranges[iv.first + cursor[a]:iv.first + iv.n], rs) {
					cost[r] += iv.cost
				}
			}
			best := NO_REG
			for list in ([3][]Reg{caller, args, callee}) {
				for r in list {
					if usable(r, it, rs, allocatable - deny, &fixed, fp) && (best == NO_REG || cost[r] < cost[best]) {
						best = r
					}
				}
			}
			stats.spilled += 1
			if best == NO_REG || cost[best] >= it.cost {
				append(&spilled, it^)
				continue // this interval lives in its stack slot
			}
			reg = best
			evict :: proc(list: ^[dynamic]u32, intervals: []Interval, assign: []Reg, spilled: ^[dynamic]Interval,
				reg: Reg, rs: []Range, ranges: []Range, cursor: []u32, check_overlap: bool) {
				k := 0
				for a in list {
					iv := &intervals[a]
					v := iv.vreg - VREG_BASE
					if assign[v] == reg && (!check_overlap || intersects(ranges[iv.first + cursor[a]:iv.first + iv.n], rs)) {
						assign[v] = NO_REG
						append(spilled, iv^)
					} else {
						list[k] = a
						k += 1
					}
				}
				resize(list, k)
			}
			evict(&active, intervals[:], assign, &spilled, reg, rs, ranges, cursor, false)
			evict(&inactive, intervals[:], assign, &spilled, reg, rs, ranges, cursor, true)
		}
		assign[vidx(it.vreg)] = reg
		if int(reg) in CALLEE_SAVED {
			saved += {int(reg)}
		}
		append(&active, ci)
	}

	// an evicted interval loses its call saving
	for v in 0 ..< nv {
		if assign[v] == NO_REG {
			callsave[v] = false
		}
	}
	if check {
		check_allocation(f, assign, succ_list, callsave)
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
	// Spill slots, shared between spilled intervals that do not overlap: a
	// linear scan over the spilled intervals in start order, reusing a slot
	// once its last interval has ended.
	slot := make([]u32, nv, context.temp_allocator)
	for &s in slot {
		s = max(u32)
	}
	{
		slice.sort_by(spilled[:], proc(a, b: Interval) -> bool { return a.start < b.start })
		Slot_Use :: struct {
			obj: u32,
			end: i32,
		}
		in_use: [dynamic]Slot_Use
		in_use.allocator = context.temp_allocator
		free_slots: [dynamic]u32
		free_slots.allocator = context.temp_allocator
		for iv in spilled {
			if remat[vidx(iv.vreg)] {
				continue // no slot: rematerialized at each use
			}
			k := 0
			for u in in_use {
				if u.end < iv.start {
					append(&free_slots, u.obj)
				} else {
					in_use[k] = u
					k += 1
				}
			}
			resize(&in_use, k)
			obj: u32
			if len(free_slots) > 0 {
				obj = pop(&free_slots)
			} else {
				obj = new_frame_object(f, 8, 8)
				f.frame[obj].spill = true
			}
			slot[vidx(iv.vreg)] = obj
			append(&in_use, Slot_Use{obj, iv.end})
		}
	}
	slot_of :: proc(f: ^MFunction, slot: []u32, r: Reg) -> u32 {
		s := slot[r - VREG_BASE]
		assert(s != max(u32), "regalloc: spilled register without a slot")
		return s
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

	// saved-at-calls intervals: per call instruction, the registers to store
	// before it and reload after it (flat lists indexed by instruction), and
	// a spill slot each
	save_start := make([]u32, len(f.insts) + 1, context.temp_allocator)
	save_regs: [dynamic][2]u32 // (register, slot) per entry
	save_regs.allocator = context.temp_allocator
	{
		Save :: struct { inst: u32, reg: u32, slot: u32 }
		list: [dynamic]Save
		list.allocator = context.temp_allocator
		for &iv in intervals {
			v := vidx(iv.vreg)
			if !callsave[v] {
				continue
			}
			obj := new_frame_object(f, 8, 8)
			f.frame[obj].spill = true
			for r in ranges[iv.first:][:iv.n] {
				k, _ := slice.binary_search(calls[:], r[0])
				for ; k < len(calls) && calls[k] < r[1]; k += 1 {
					append(&list, Save{u32(calls[k] / 2), u32(assign[v]), obj})
				}
			}
		}
		for x in list {
			save_start[x.inst + 1] += 1
		}
		for i in 0 ..< len(f.insts) {
			save_start[i + 1] += save_start[i]
		}
		resize(&save_regs, len(list))
		fillp := make([]u32, len(f.insts), context.temp_allocator)
		for x in list {
			save_regs[save_start[x.inst] + fillp[x.inst]] = {x.reg, x.slot}
			fillp[x.inst] += 1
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
		bk := f.blocks[b]
		for ii in bk.first ..< bk.first + bk.n {
			n := f.insts[ii]
			if n.pseudo == .Mv && is_virtual(n.rd) && n.rd == n.rs1 {
				stats.moves_removed += 1 // coalesced copy
				continue
			}
			if n.pseudo == .Ret {
				for r in used_callee {
					save_restore(&out, r, save_slot[r], false)
				}
			}
			if is_virtual(n.rd) && assign[vidx(n.rd)] == NO_REG && remat[vidx(n.rd)] {
				continue // spilled constant: rematerialized at its uses
			}
			reload :: proc(out: ^[dynamic]MInst, f: ^MFunction, r: Reg, s: Reg, slot: []u32, remat: []bool, remat_val: []i64) {
				if remat[r - VREG_BASE] {
					append(out, mk_li(s, remat_val[r - VREG_BASE]))
					return
				}
				op := Op.Fld if reg_class(f, r) == .Fp else Op.Ld
				append(out, mk_frame(mk_i(op, s, NO_REG, 0), slot_of(f, slot, r)))
			}
			if .Frame not_in n.flags && is_virtual(n.rs1) {
				if a := assign[vidx(n.rs1)]; a != NO_REG {
					n.rs1 = a
				} else {
					s := scratch(f, n.rs1, 0)
					reload(&out, f, n.rs1, s, slot, remat, remat_val)
					n.rs1 = s
				}
			}
			if is_virtual(n.rs2) {
				if a := assign[vidx(n.rs2)]; a != NO_REG {
					n.rs2 = a
				} else {
					s := scratch(f, n.rs2, 1)
					reload(&out, f, n.rs2, s, slot, remat, remat_val)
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
			saves := save_regs[save_start[ii]:save_start[ii + 1]]
			for x in saves {
				save_restore(&out, int(x[0]), x[1], true) // before the call
			}
			if n.pseudo == .Mv && n.rd == n.rs1 {
				stats.moves_removed += 1
			} else {
				append(&out, n)
			}
			for x in saves {
				save_restore(&out, int(x[0]), x[1], false) // after it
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
check_allocation :: proc(f: ^MFunction, assign: []Reg, succs: [][dynamic]u32, callsave: []bool) {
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
	transfer :: proc(f: ^MFunction, b: int, st: ^State, assign: []Reg, callsave: []bool, report: bool) {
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
				if is_virtual(st[r]) && callsave[st[r] - VREG_BASE] {
					continue // saved before the call, reloaded after it
				}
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
			transfer(f, b, &st, assign, callsave, false)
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
		transfer(f, b, &st, assign, callsave, true)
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

@(private)
Range :: [2]i32

// True if any range in `ranges` (sorted, disjoint) overlaps [s, e].
@(private)
// Does any range of rs overlap the sorted ranges?
overlaps_any :: proc(ranges: []Range, rs: []Range) -> bool {
	for x in rs {
		if overlaps(ranges, x[0], x[1]) {
			return true
		}
	}
	return false
}

overlaps :: proc(ranges: []Range, s, e: i32) -> bool {
	lo, hi := 0, len(ranges)
	for lo < hi { // first range whose end >= s
		mid := (lo + hi) / 2
		if ranges[mid][1] < s {
			lo = mid + 1
		} else {
			hi = mid
		}
	}
	return lo < len(ranges) && ranges[lo][0] <= e
}

// Do two sorted, disjoint range lists intersect?
@(private)
intersect_lists :: proc(a, b: []Range) -> bool {
	i, j := 0, 0
	for i < len(a) && j < len(b) {
		if a[i][1] < b[j][0] {
			i += 1
		} else if b[j][1] < a[i][0] {
			j += 1
		} else {
			return true
		}
	}
	return false
}

// The union of two sorted range lists, merging ranges that overlap or
// touch.
@(private)
union_lists :: proc(a, b: []Range) -> []Range {
	out := make([dynamic]Range, 0, len(a) + len(b), context.temp_allocator)
	i, j := 0, 0
	for i < len(a) || j < len(b) {
		r: Range
		if j >= len(b) || (i < len(a) && a[i][0] < b[j][0]) {
			r = a[i]
			i += 1
		} else {
			r = b[j]
			j += 1
		}
		if n := len(out); n > 0 && r[0] <= out[n - 1][1] + 1 {
			out[n - 1][1] = max(out[n - 1][1], r[1])
		} else {
			append(&out, r)
		}
	}
	return out[:]
}

@(private)
range_less :: proc(a, b: Range) -> bool {
	return a[0] < b[0]
}

@(private)
loop_depths :: proc(succs: [][dynamic]u32) -> []i32 {
	nb := len(succs)
	depth := make([]i32, nb, context.temp_allocator)
	if nb == 0 {
		return depth
	}
	preds := make([][dynamic]u32, nb, context.temp_allocator)
	for b in 0 ..< nb {
		for t in succs[b] {
			if preds[t] == nil {
				preds[t] = make([dynamic]u32, context.temp_allocator)
			}
			append(&preds[t], u32(b))
		}
	}
	// iterative DFS: state 0 unvisited, 1 on stack, 2 done
	state := make([]u8, nb, context.temp_allocator)
	Frame :: struct {
		b: u32,
		k: u32, // next successor to visit
	}
	stack: [dynamic]Frame
	stack.allocator = context.temp_allocator
	Back :: struct {
		src, header: u32,
	}
	backs: [dynamic]Back
	backs.allocator = context.temp_allocator
	append(&stack, Frame{0, 0})
	state[0] = 1
	for len(stack) > 0 {
		top := &stack[len(stack) - 1]
		if int(top.k) < len(succs[top.b]) {
			t := succs[top.b][top.k]
			top.k += 1
			switch state[t] {
			case 0:
				state[t] = 1
				append(&stack, Frame{t, 0})
			case 1:
				append(&backs, Back{top.b, t})
			}
		} else {
			state[top.b] = 2
			pop(&stack)
		}
	}
	if len(backs) == 0 {
		return depth
	}
	// one natural loop per header: union of the bodies of its back edges
	slice.sort_by(backs[:], proc(a, b: Back) -> bool { return a.header < b.header })
	mark := make([]u32, nb, context.temp_allocator) // stamp = loop number + 1
	work: [dynamic]u32
	work.allocator = context.temp_allocator
	stamp: u32
	for i := 0; i < len(backs); {
		h := backs[i].header
		stamp += 1
		mark[h] = stamp
		depth[h] += 1
		for ; i < len(backs) && backs[i].header == h; i += 1 {
			src := backs[i].src
			if mark[src] != stamp {
				mark[src] = stamp
				depth[src] += 1
				append(&work, src)
			}
		}
		for len(work) > 0 {
			x := pop(&work)
			for p in preds[x] {
				if mark[p] != stamp && state[p] == 2 { // reachable blocks only
					mark[p] = stamp
					depth[p] += 1
					append(&work, p)
				}
			}
		}
	}
	return depth
}

// Successor blocks of every MIR block: branch, jump and jump table targets,
// plus the next block when the last instruction can fall through.
mir_successors :: proc(f: ^MFunction) -> [][dynamic]u32 {
	nb := len(f.blocks)
	succ_list := make([][dynamic]u32, nb, context.temp_allocator)
	for b in 0 ..< nb {
		succ_list[b] = make([dynamic]u32, context.temp_allocator)
		insts := block_insts(f, u32(b))
		falls := true
		for &inst in insts {
			if has_block_target(&inst) {
				append(&succ_list[b], inst.block)
			} else if inst.pseudo == .Jt {
				append(&succ_list[b], ..f.jump_tables[inst.imm].targets)
			}
		}
		if len(insts) > 0 {
			last := &insts[len(insts) - 1]
			// no fallthrough after an unconditional jump, a return, a jump
			// table, or the ebreak of an IR `unreachable` (it traps)
			if last.pseudo == .J || last.pseudo == .Ret || last.pseudo == .Jt ||
			   (last.pseudo == .None && (last.op == .Ebreak || (last.op == .Jal && last.rd == ZERO))) {
				falls = false
			}
		}
		if falls && b + 1 < nb {
			append(&succ_list[b], u32(b + 1))
		}
	}
	return succ_list
}
