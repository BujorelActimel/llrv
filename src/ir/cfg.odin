package ir

// Control-flow graph of a function: successors and predecessors of every
// block, and the reachable blocks in reverse postorder.
//
// Edges follow LLVM: one edge per terminator operand, so a switch with two
// cases to the same block, or `br i1 %c, label %a, label %a`, gives two
// edges, and the target lists that predecessor twice (a phi there has one
// entry per edge). Edges out of unreachable blocks are kept: a phi needs an
// entry for them too.
//
// Arrays are indexed by block id and sized len(f.blocks); blocks that are not
// in the layout have no edges. The Cfg is a snapshot: rebuild it after
// changing terminators or blocks.
Cfg :: struct {
	succ_start: []u32, // block b's successors are succs[succ_start[b]:succ_start[b+1]]
	succs:      []u32,
	pred_start: []u32, // same layout for predecessors
	preds:      []u32,
	rpo:        []u32, // reachable blocks in reverse postorder; rpo[0] is the entry
	rpo_index:  []u32, // position of a block in rpo, NO_INDEX if unreachable
}

successors :: #force_inline proc(cfg: ^Cfg, b: u32) -> []u32 {
	return cfg.succs[cfg.succ_start[b]:cfg.succ_start[b + 1]]
}

predecessors :: #force_inline proc(cfg: ^Cfg, b: u32) -> []u32 {
	return cfg.preds[cfg.pred_start[b]:cfg.pred_start[b + 1]]
}

reachable :: #force_inline proc(cfg: ^Cfg, b: u32) -> bool {
	return cfg.rpo_index[b] != NO_INDEX
}

// Successor blocks named by a terminator, in operand order (duplicates kept).
// Appends them to out; nothing for ret and unreachable.
@(private)
terminator_targets :: proc(f: ^Function, inst: ^Inst, out: ^[dynamic]u32) {
	#partial switch inst.op {
	case .Br:
		append(out, value_index(inst.ops[0]))
	case .Cond_Br:
		append(out, value_index(inst.ops[1]), value_index(inst.ops[2]))
	case .Switch:
		append(out, value_index(switch_default(f, inst)))
		for i in 0 ..< switch_cases(inst) {
			append(out, value_index(switch_case_block(f, inst, i)))
		}
	}
}

build_cfg :: proc(f: ^Function, allocator := context.allocator) -> Cfg {
	nb := len(f.blocks)
	cfg: Cfg
	cfg.succ_start = make([]u32, nb + 1, allocator)
	cfg.pred_start = make([]u32, nb + 1, allocator)
	cfg.rpo_index = make([]u32, nb, allocator)

	// Successors, in block id order so succ_start is a prefix sum.
	in_layout := make([]bool, nb, context.temp_allocator)
	for bi := f.first_block; bi != NO_INDEX; bi = f.blocks[bi].next {
		in_layout[bi] = true
	}
	succs := make([dynamic]u32, 0, nb * 2, allocator)
	for b in 0 ..< nb {
		cfg.succ_start[b] = u32(len(succs))
		last := f.blocks[b].last
		if in_layout[b] && last != NO_INDEX {
			terminator_targets(f, &f.insts[last], &succs)
		}
	}
	cfg.succ_start[nb] = u32(len(succs))
	cfg.succs = succs[:]

	// Predecessors by counting: pred_start[t+1] counts edges into t, then a
	// prefix sum, then a fill pass in block order (so each list is ordered
	// by source block id).
	for t in cfg.succs {
		cfg.pred_start[t + 1] += 1
	}
	for b in 0 ..< nb {
		cfg.pred_start[b + 1] += cfg.pred_start[b]
	}
	cfg.preds = make([]u32, len(cfg.succs), allocator)
	fill := make([]u32, nb, context.temp_allocator)
	copy(fill, cfg.pred_start[:nb])
	for b in 0 ..< nb {
		for t in successors(&cfg, u32(b)) {
			cfg.preds[fill[t]] = u32(b)
			fill[t] += 1
		}
	}

	// Reverse postorder by iterative DFS from the entry. Each stack entry is
	// a block and the index of the next successor to visit.
	for &x in cfg.rpo_index { x = NO_INDEX }
	post := make([dynamic]u32, 0, nb, allocator)
	if f.first_block != NO_INDEX {
		Frame :: struct { b, next: u32 }
		stack := make([dynamic]Frame, 0, 64, context.temp_allocator)
		visited := make([]bool, nb, context.temp_allocator)
		visited[f.first_block] = true
		append(&stack, Frame{f.first_block, 0})
		for len(stack) > 0 {
			top := &stack[len(stack) - 1]
			s := successors(&cfg, top.b)
			if top.next < u32(len(s)) {
				t := s[top.next]
				top.next += 1
				if !visited[t] {
					visited[t] = true
					append(&stack, Frame{t, 0})
				}
			} else {
				append(&post, top.b)
				pop(&stack)
			}
		}
	}
	n := len(post)
	for i in 0 ..< n / 2 {
		post[i], post[n - 1 - i] = post[n - 1 - i], post[i]
	}
	cfg.rpo = post[:]
	for b, i in cfg.rpo {
		cfg.rpo_index[b] = u32(i)
	}
	return cfg
}
