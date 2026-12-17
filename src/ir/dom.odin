package ir

// Dominator tree of a function's reachable blocks.
//
// Built with Cooper, Harvey and Kennedy, "A Simple, Fast Dominance
// Algorithm" (2001): iterate idom(b) = intersection of the processed
// predecessors' dominator chains, over the blocks in reverse postorder,
// until nothing changes. Near-linear on reducible CFGs (one or two passes),
// and simpler than Lengauer-Tarjan, which only wins on very large graphs.
//
// dominates() is O(1) from pre/post numbers of a walk over the tree.
// Unreachable blocks follow LLVM's convention: every block dominates an
// unreachable block, and an unreachable block dominates nothing else.
Dom_Tree :: struct {
	idom:        []u32, // immediate dominator; NO_INDEX for the entry and unreachable blocks
	child_start: []u32, // children of b: children[child_start[b]:child_start[b+1]]
	children:    []u32,
	pre, post:   []u32, // tree walk numbers; NO_INDEX if unreachable
}

dom_children :: #force_inline proc(dt: ^Dom_Tree, b: u32) -> []u32 {
	return dt.children[dt.child_start[b]:dt.child_start[b + 1]]
}

// True if every path from the entry to b goes through a (a dominates itself).
dominates :: #force_inline proc(dt: ^Dom_Tree, a, b: u32) -> bool {
	if dt.pre[b] == NO_INDEX { return true }
	if dt.pre[a] == NO_INDEX { return false }
	return dt.pre[a] <= dt.pre[b] && dt.post[b] <= dt.post[a]
}

strictly_dominates :: #force_inline proc(dt: ^Dom_Tree, a, b: u32) -> bool {
	return a != b && dominates(dt, a, b)
}

build_dom_tree :: proc(f: ^Function, cfg: ^Cfg, allocator := context.allocator) -> Dom_Tree {
	nb := len(f.blocks)
	nr := len(cfg.rpo)
	dt: Dom_Tree
	dt.idom = make([]u32, nb, allocator)
	dt.child_start = make([]u32, nb + 1, allocator)
	dt.pre = make([]u32, nb, allocator)
	dt.post = make([]u32, nb, allocator)
	for b in 0 ..< nb {
		dt.idom[b], dt.pre[b], dt.post[b] = NO_INDEX, NO_INDEX, NO_INDEX
	}
	if nr == 0 {
		dt.children = make([]u32, 0, allocator)
		return dt
	}

	// The iteration works on RPO positions: doms[i] is the RPO position of
	// the immediate dominator of rpo[i], NO_INDEX while unknown. The entry
	// (position 0) is its own dominator during the iteration.
	doms := make([]u32, nr, context.temp_allocator)
	for &d in doms { d = NO_INDEX }
	doms[0] = 0
	for changed := true; changed; {
		changed = false
		for i in 1 ..< nr {
			new_idom := NO_INDEX
			for p in predecessors(cfg, cfg.rpo[i]) {
				pi := cfg.rpo_index[p]
				if pi == NO_INDEX || doms[pi] == NO_INDEX {
					continue // unreachable, or not processed yet
				}
				if new_idom == NO_INDEX {
					new_idom = pi
					continue
				}
				// intersect: walk the deeper finger (larger RPO position) up
				a, b := pi, new_idom
				for a != b {
					for a > b { a = doms[a] }
					for b > a { b = doms[b] }
				}
				new_idom = a
			}
			if doms[i] != new_idom {
				doms[i] = new_idom
				changed = true
			}
		}
	}
	for i in 1 ..< nr {
		dt.idom[cfg.rpo[i]] = cfg.rpo[doms[i]]
	}

	// Children by counting, like the CFG's predecessor lists.
	for i in 1 ..< nr {
		dt.child_start[dt.idom[cfg.rpo[i]] + 1] += 1
	}
	for b in 0 ..< nb {
		dt.child_start[b + 1] += dt.child_start[b]
	}
	dt.children = make([]u32, nr - 1, allocator)
	fill := make([]u32, nb, context.temp_allocator)
	copy(fill, dt.child_start[:nb])
	for i in 1 ..< nr { // RPO order, so children are listed in RPO order
		b := cfg.rpo[i]
		d := dt.idom[b]
		dt.children[fill[d]] = b
		fill[d] += 1
	}

	// Pre/post numbers by an iterative walk of the tree.
	Frame :: struct { b, next: u32 }
	stack := make([dynamic]Frame, 0, 64, context.temp_allocator)
	counter: u32
	entry := cfg.rpo[0]
	dt.pre[entry] = counter; counter += 1
	append(&stack, Frame{entry, 0})
	for len(stack) > 0 {
		top := &stack[len(stack) - 1]
		kids := dom_children(&dt, top.b)
		if top.next < u32(len(kids)) {
			c := kids[top.next]
			top.next += 1
			dt.pre[c] = counter; counter += 1
			append(&stack, Frame{c, 0})
		} else {
			dt.post[top.b] = counter; counter += 1
			pop(&stack)
		}
	}
	return dt
}
