package rv64

// Instruction scheduling (CLAUDE.md, 4.4 step 7): a list scheduler within
// basic blocks on the final machine code (physical registers, after frame
// lowering, shrink-wrapping and branch cleanup), for in-order cores. The
// cycle estimate (tools/cycles, docs/measurements.md) showed llrv using a
// loaded value in the very next instruction where LLVM's scheduler puts
// independent work in between.
//
// Regions: the instructions between barriers. Barriers stay in place:
// calls, branches, jumps, jump tables, returns, ebreak.
// Dependencies inside a region:
//   - registers: read after write (with the producer's latency), write
//     after read and write after write (order only);
//   - memory: loads and stores keep their relative order (MIR does not
//     record volatility, so even loads are not swapped with each other).
// Order: list scheduling, one instruction per cycle, by the longest
// latency path to the end of the region among the instructions whose
// operands are ready; ties keep the original order. Latencies are a small
// in-order table close to LLVM's SiFive U74 model (load 3, mul 3, divide
// 34, FP add/mul 5, FP divide 30).
//
// Register allocation is unchanged, so its reuse of registers limits the
// freedom (false dependencies); that is the price of scheduling after it.

Sched_Stats :: struct {
	moved: int, // instructions not at their original position
}

@(private = "file")
latency :: proc(inst: ^MInst) -> i32 {
	if inst.pseudo != .None {
		return 1
	}
	#partial switch inst.op {
	case .Lb, .Lh, .Lw, .Ld, .Lbu, .Lhu, .Lwu:
		return 3
	case .Fld, .Flw:
		return 2
	case .Mul, .Mulh, .Mulhsu, .Mulhu, .Mulw:
		return 3
	case .Div, .Divu, .Rem, .Remu, .Divw, .Divuw, .Remw, .Remuw:
		return 34
	case .Fadd_D, .Fsub_D, .Fmul_D, .Fadd_S, .Fsub_S, .Fmul_S:
		return 5
	case .Fdiv_D, .Fsqrt_D, .Fdiv_S, .Fsqrt_S:
		return 30
	case .Fcvt_S_D, .Fcvt_D_S, .Fcvt_W_D, .Fcvt_Wu_D, .Fcvt_L_D, .Fcvt_Lu_D, .Fcvt_D_W, .Fcvt_D_Wu, .Fcvt_D_L, .Fcvt_D_Lu,
	     .Fcvt_W_S, .Fcvt_Wu_S, .Fcvt_L_S, .Fcvt_Lu_S, .Fcvt_S_W, .Fcvt_S_Wu, .Fcvt_S_L, .Fcvt_S_Lu,
	     .Feq_D, .Flt_D, .Fle_D, .Feq_S, .Flt_S, .Fle_S, .Fmv_X_D, .Fmv_D_X, .Fmv_X_W, .Fmv_W_X:
		return 3
	}
	return 1
}

@(private = "file")
is_barrier :: proc(inst: ^MInst) -> bool {
	if has_block_target(inst) || is_call(inst) || inst.pseudo == .Jt || inst.pseudo == .Ret {
		return true
	}
	return inst.pseudo == .None && INFO[inst.op].format == .Fixed
}

@(private = "file")
is_mem :: proc(inst: ^MInst) -> bool {
	if inst.pseudo != .None {
		return false
	}
	#partial switch inst.op {
	case .Lb, .Lh, .Lw, .Ld, .Lbu, .Lhu, .Lwu, .Fld, .Flw, .Sb, .Sh, .Sw, .Sd, .Fsd, .Fsw:
		return true
	}
	return false
}

// Buffers reused by every region of a function (regions are small and
// many: allocating per region cost more than the scheduling itself).
@(private = "file")
Scratch :: struct {
	edges:    [dynamic]Edge,
	first:    [dynamic]u32,
	to:       [dynamic]u32,
	lat:      [dynamic]i32,
	fill:     [dynamic]u32,
	npred:    [dynamic]u32,
	height:   [dynamic]i32,
	earliest: [dynamic]i32,
	ready:    [dynamic]u32,
	order:    [dynamic]u32,
	region:   [dynamic]MInst,
	// readers of a register since its last write: linked lists in a pool
	head:     [64]i32,
	pool:     [dynamic]Reader,
}

@(private = "file")
Edge :: struct {
	from, to: u32,
	lat:      i32,
}

@(private = "file")
Reader :: struct {
	inst, next: i32,
}

schedule :: proc(f: ^MFunction) -> Sched_Stats {
	stats: Sched_Stats
	sc: Scratch
	a := context.temp_allocator
	sc.edges.allocator, sc.first.allocator, sc.to.allocator, sc.lat.allocator = a, a, a, a
	sc.fill.allocator, sc.npred.allocator, sc.height.allocator, sc.earliest.allocator = a, a, a, a
	sc.ready.allocator, sc.order.allocator, sc.region.allocator, sc.pool.allocator = a, a, a, a
	for b in 0 ..< len(f.blocks) {
		blk := f.blocks[b]
		lo := int(blk.first)
		end := int(blk.first + blk.n)
		for lo < end {
			hi := lo
			for hi < end && !is_barrier(&f.insts[hi]) {
				hi += 1
			}
			if hi - lo > 2 {
				stats.moved += schedule_region(f.insts[lo:hi], &sc)
			}
			lo = hi + 1 // past the barrier
		}
	}
	return stats
}

@(private = "file")
reset :: proc(a: ^[dynamic]$T, n: int) {
	resize(a, n)
	for &x in a {
		x = {}
	}
}

@(private = "file")
schedule_region :: proc(insts: []MInst, sc: ^Scratch) -> int {
	n := len(insts)
	// dependence edges, built forward with the last writer and the readers
	// since then per register, and the previous memory access
	clear(&sc.edges)
	clear(&sc.pool)
	last_def: [64]i32
	for r in 0 ..< 64 {
		last_def[r] = -1
		sc.head[r] = -1
	}
	last_mem: i32 = -1
	for i in 0 ..< n {
		inst := &insts[i]
		ops := operands(inst)
		for u in ops.uses {
			if u == NO_REG || u == ZERO {
				continue
			}
			if d := last_def[u]; d >= 0 {
				append(&sc.edges, Edge{u32(d), u32(i), latency(&insts[d])})
			}
			append(&sc.pool, Reader{i32(i), sc.head[u]})
			sc.head[u] = i32(len(sc.pool) - 1)
		}
		if is_mem(inst) {
			if last_mem >= 0 {
				append(&sc.edges, Edge{u32(last_mem), u32(i), 0})
			}
			last_mem = i32(i)
		}
		if d := ops.def; d != NO_REG && d != ZERO {
			for k := sc.head[d]; k >= 0; k = sc.pool[k].next {
				if int(sc.pool[k].inst) != i {
					append(&sc.edges, Edge{u32(sc.pool[k].inst), u32(i), 0})
				}
			}
			sc.head[d] = -1
			if last_def[d] >= 0 {
				append(&sc.edges, Edge{u32(last_def[d]), u32(i), 0})
			}
			last_def[d] = i32(i)
		}
	}
	// adjacency (successors), predecessor counts, heights
	reset(&sc.first, n + 1)
	for e in sc.edges {
		sc.first[e.from + 1] += 1
	}
	for i in 0 ..< n {
		sc.first[i + 1] += sc.first[i]
	}
	resize(&sc.to, len(sc.edges))
	resize(&sc.lat, len(sc.edges))
	reset(&sc.fill, n)
	reset(&sc.npred, n)
	for e in sc.edges {
		k := sc.first[e.from] + sc.fill[e.from]
		sc.to[k], sc.lat[k] = e.to, e.lat
		sc.fill[e.from] += 1
		sc.npred[e.to] += 1
	}
	reset(&sc.height, n)
	for i := n - 1; i >= 0; i -= 1 {
		h := latency(&insts[i])
		for k in sc.first[i] ..< sc.first[i + 1] {
			h = max(h, sc.lat[k] + sc.height[sc.to[k]])
		}
		sc.height[i] = h
	}
	// list scheduling
	reset(&sc.earliest, n)
	clear(&sc.ready)
	for i in 0 ..< n {
		if sc.npred[i] == 0 {
			append(&sc.ready, u32(i))
		}
	}
	resize(&sc.order, n)
	height, earliest := sc.height[:], sc.earliest[:]
	better :: proc(height: []i32, r, cur: u32) -> bool {
		return height[r] > height[cur] || (height[r] == height[cur] && r < cur)
	}
	cycle: i32 = 0
	for step in 0 ..< n {
		best := -1
		soonest := max(i32)
		for r, k in sc.ready {
			soonest = min(soonest, earliest[r])
			if earliest[r] <= cycle && (best < 0 || better(height, r, sc.ready[best])) {
				best = k
			}
		}
		if best < 0 {
			cycle = soonest // nothing can issue yet: wait for the first
			for r, k in sc.ready {
				if earliest[r] <= cycle && (best < 0 || better(height, r, sc.ready[best])) {
					best = k
				}
			}
		}
		x := sc.ready[best]
		unordered_remove(&sc.ready, best)
		sc.order[step] = x
		for k in sc.first[x] ..< sc.first[x + 1] {
			t := sc.to[k]
			earliest[t] = max(earliest[t], cycle + sc.lat[k])
			sc.npred[t] -= 1
			if sc.npred[t] == 0 {
				append(&sc.ready, t)
			}
		}
		cycle += 1
	}
	clear(&sc.region)
	moved := 0
	for x, i in sc.order {
		append(&sc.region, insts[x])
		if int(x) != i {
			moved += 1
		}
	}
	copy(insts, sc.region[:])
	return moved
}
