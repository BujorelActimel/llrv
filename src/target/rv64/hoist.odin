package rv64

// Constant hoisting (a small machine LICM): an `li` in a block inside a
// loop moves to the end of the outermost such loop's preheader (its single
// predecessor outside the loop), one register per distinct constant and
// loop, so the loop does not rematerialize it on every iteration (LLVM's
// MachineLICM does the same).
//
// A hoisted constant is "cheap" for the allocator (MFunction.hoisted): it
// only takes a register that costs nothing extra (caller-saved, or a
// callee-saved one the function already saves), else it is spilled, and
// spilled li-defined registers are rematerialized at each use. So the
// worst case is the code before hoisting plus one li per constant in the
// preheader.
//
// Runs on virtual registers after isel (and ext_elim), before register
// allocation. Only single-definition li registers move. Loops whose header
// has several predecessors outside the loop are left alone.

Hoist_Stats :: struct {
	hoisted:   int, // li instructions removed from loops
	constants: int, // li instructions placed in preheaders
}

hoist_constants :: proc(f: ^MFunction) -> Hoist_Stats {
	stats: Hoist_Stats
	nv := len(f.vreg_class)
	nb := len(f.blocks)
	if nv == 0 || nb < 2 {
		return stats
	}
	succs := mir_successors(f)
	loops := natural_loops(succs)
	if len(loops.headers) == 0 {
		return stats
	}
	ndef := make([]u32, nv, context.temp_allocator)
	for &inst in f.insts {
		if d := operands(&inst).def; is_virtual(d) {
			ndef[d - VREG_BASE] += 1
		}
	}
	rename := make([]Reg, nv, context.temp_allocator)
	moved := make([]bool, len(f.insts), context.temp_allocator)
	Key :: struct {
		loop: u32,
		k:    i64,
	}
	shared := make(map[Key]Reg, context.temp_allocator)
	Placed :: struct {
		block: u32,
		reg:   Reg,
		k:     i64,
	}
	placed: [dynamic]Placed
	placed.allocator = context.temp_allocator
	for b in 0 ..< u32(nb) {
		l := loops.outer[b]
		if l == NO_LOOP || loops.preheader[l] == NO_BLOCK {
			continue
		}
		blk := f.blocks[b]
		for i in blk.first ..< blk.first + blk.n {
			inst := &f.insts[i]
			if inst.pseudo != .Li || !is_virtual(inst.rd) || ndef[inst.rd - VREG_BASE] != 1 {
				continue
			}
			h, ok := shared[{l, inst.imm}]
			if !ok {
				h = new_vreg(f, .Int)
				shared[{l, inst.imm}] = h
				append(&placed, Placed{loops.preheader[l], h, inst.imm})
				append(&f.hoisted, h)
			}
			rename[inst.rd - VREG_BASE] = h
			moved[i] = true
			stats.hoisted += 1
		}
	}
	if stats.hoisted == 0 {
		return stats
	}
	stats.constants = len(placed)
	per_block := make([][dynamic]Placed, nb, context.temp_allocator)
	for p in placed {
		if per_block[p.block] == nil {
			per_block[p.block] = make([dynamic]Placed, context.temp_allocator)
		}
		append(&per_block[p.block], p)
	}
	out := make([dynamic]MInst, 0, len(f.insts) + len(placed))
	for b in 0 ..< nb {
		blk := &f.blocks[b]
		first := u32(len(out))
		insts := f.insts[blk.first:][:blk.n]
		// the preheader's li go before its trailing branches and jumps
		tail := len(insts)
		for tail > 0 && is_terminator(&insts[tail - 1]) {
			tail -= 1
		}
		for &n0, k in insts {
			if k == tail {
				for p in per_block[b] {
					append(&out, mk_li(p.reg, p.k))
				}
			}
			if moved[int(blk.first) + k] {
				continue
			}
			n := n0
			if .Frame not_in n.flags && is_virtual(n.rs1) && rename[n.rs1 - VREG_BASE] != 0 {
				n.rs1 = rename[n.rs1 - VREG_BASE]
			}
			if is_virtual(n.rs2) && rename[n.rs2 - VREG_BASE] != 0 {
				n.rs2 = rename[n.rs2 - VREG_BASE]
			}
			append(&out, n)
		}
		if tail == len(insts) {
			for p in per_block[b] {
				append(&out, mk_li(p.reg, p.k))
			}
		}
		blk.first, blk.n = first, u32(len(out)) - first
	}
	f.insts = out
	return stats
}

// Branches, jumps, jump tables and returns: the end of a block.
@(private)
is_terminator :: proc(inst: ^MInst) -> bool {
	return has_block_target(inst) || inst.pseudo == .Jt || inst.pseudo == .Ret
}

@(private)
NO_LOOP :: max(u32)

Loops :: struct {
	headers:   []u32, // loop index -> header block
	preheader: []u32, // loop index -> the header's only predecessor outside the loop, or NO_BLOCK
	outer:     []u32, // block -> outermost loop containing it, or NO_LOOP
}

// Natural loops from DFS back edges (as loop_depths), one per header.
@(private)
natural_loops :: proc(succs: [][dynamic]u32) -> Loops {
	nb := len(succs)
	res: Loops
	res.outer = make([]u32, nb, context.temp_allocator)
	for &o in res.outer {
		o = NO_LOOP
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
	state := make([]u8, nb, context.temp_allocator)
	Frame :: struct {
		b, k: u32,
	}
	stack: [dynamic]Frame
	stack.allocator = context.temp_allocator
	back_src := make([][dynamic]u32, nb, context.temp_allocator) // header -> back edge sources
	is_header := make([]bool, nb, context.temp_allocator)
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
				if back_src[t] == nil {
					back_src[t] = make([dynamic]u32, context.temp_allocator)
				}
				append(&back_src[t], top.b)
				is_header[t] = true
			}
		} else {
			state[top.b] = 2
			pop(&stack)
		}
	}
	headers: [dynamic]u32
	headers.allocator = context.temp_allocator
	for b in 0 ..< nb {
		if is_header[b] {
			append(&headers, u32(b))
		}
	}
	res.headers = headers[:]
	res.preheader = make([]u32, len(headers), context.temp_allocator)
	size := make([]int, len(headers), context.temp_allocator)
	mark := make([]u32, nb, context.temp_allocator) // loop index + 1
	bodies := make([][dynamic]u32, len(headers), context.temp_allocator)
	work: [dynamic]u32
	work.allocator = context.temp_allocator
	for h, l in headers {
		stamp := u32(l + 1)
		bodies[l] = make([dynamic]u32, context.temp_allocator)
		mark[h] = stamp
		append(&bodies[l], h)
		for src in back_src[h] {
			if mark[src] != stamp {
				mark[src] = stamp
				append(&bodies[l], src)
				append(&work, src)
			}
		}
		for len(work) > 0 {
			x := pop(&work)
			for p in preds[x] {
				if mark[p] != stamp && state[p] == 2 {
					mark[p] = stamp
					append(&bodies[l], p)
					append(&work, p)
				}
			}
		}
		size[l] = len(bodies[l])
		// preheader: the only predecessor of h outside the loop
		pre := NO_BLOCK
		for p in preds[h] {
			if mark[p] == stamp || state[p] == 0 {
				continue // inside, or unreachable from the entry
			}
			if pre != NO_BLOCK && pre != p {
				pre = NO_BLOCK
				break
			}
			pre = p
		}
		// Single-entry (natural) loops only. In an irreducible CFG the DFS
		// can take an edge into a block that does not dominate its source
		// for a back edge; the reverse walk from such a source escapes past
		// the header and reaches the entry, so a body containing the entry
		// (other than as header) is not a loop. Every other body block must
		// be entered from inside, so the preheader dominates the loop.
		if mark[0] == stamp && h != 0 {
			pre = NO_BLOCK
		}
		for x in bodies[l] {
			if x == h {
				continue
			}
			for p in preds[x] {
				if mark[p] != stamp && state[p] != 0 {
					pre = NO_BLOCK
				}
			}
		}
		res.preheader[l] = pre
		// outermost = largest loop with a preheader containing the block
		if pre == NO_BLOCK {
			continue
		}
		for x in bodies[l] {
			if o := res.outer[x]; o == NO_LOOP || size[o] < size[l] {
				res.outer[x] = u32(l)
			}
		}
	}
	return res
}
