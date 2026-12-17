package rv64

import "core:slice"

// Block layout (CLAUDE.md, 4.4 step 5): orders the blocks so that likely
// successors follow their predecessor, turning jumps into fallthroughs.
// Runs after register allocation (physical registers, the allocator's
// liveness no longer matters) and before frame lowering; branch cleanup
// later inverts `b<cc> next; j far` and emit drops jumps to the next block.
//
// Without profile data, edges get static weights:
//   - a __builtin_expect hint (block_likely): the likely edge 1000, the
//     other edges of the block 1;
//   - an unconditional jump or fallthrough: 100;
//   - a conditional block without a hint: its jump / fallthrough target 60
//     (isel's order, which follows the source), its branch targets 40;
//   - jump table targets 10; any edge into a block ending in ebreak (IR
//     `unreachable`, a trap) 0, so cold traps are never pulled into a chain.
// Chains are built greedily (Pettis and Hansen, PLDI 1990): edges by weight,
// heaviest first; an edge a -> b joins a's chain to b's when a ends its
// chain, b starts its own, they are different chains and b is not the
// entry. The entry's chain comes first, the others follow in the order of
// their first block, which keeps the source order between chains (an
// unlikely error path stays after the code it belongs to).
//
// Implicit fallthroughs are made explicit when a block no longer precedes
// its old successor. Block indices change: branch, jump and jump table
// targets are renumbered.

Layout_Stats :: struct {
	moved: int, // blocks at a new position
}

@(private = "file")
Layout_Edge :: struct {
	from, to: u32,
	weight:   u32,
}

// Does block b continue into b + 1 when its last instruction is done?
@(private = "file")
falls_through :: proc(f: ^MFunction, b: u32) -> bool {
	insts := block_insts(f, b)
	if len(insts) == 0 {
		return true
	}
	last := &insts[len(insts) - 1]
	if last.pseudo == .J || last.pseudo == .Ret || last.pseudo == .Jt {
		return false
	}
	if last.pseudo == .None && (last.op == .Ebreak || (last.op == .Jal && last.rd == ZERO)) {
		return false
	}
	return true
}

@(private = "file")
ends_in_trap :: proc(f: ^MFunction, b: u32) -> bool {
	insts := block_insts(f, b)
	return len(insts) > 0 && insts[len(insts) - 1].pseudo == .None && insts[len(insts) - 1].op == .Ebreak
}

block_layout :: proc(f: ^MFunction) -> Layout_Stats {
	stats: Layout_Stats
	nb := u32(len(f.blocks))
	if nb < 3 {
		return stats
	}
	assert(len(f.block_likely) == len(f.blocks), "block layout runs before blocks are added")

	// edges with static weights
	edges := make([dynamic]Layout_Edge, 0, 2 * nb, context.temp_allocator)
	falls := make([]bool, nb, context.temp_allocator)
	for b in 0 ..< nb {
		insts := block_insts(f, b)
		falls[b] = falls_through(f, b)
		likely := f.block_likely[b]
		conditional := false
		for &inst in insts {
			if is_branch(&inst) {
				conditional = true
			}
		}
		add :: proc(f: ^MFunction, edges: ^[dynamic]Layout_Edge, from, to, w, likely: u32) {
			weight := w
			if likely != NO_BLOCK {
				weight = 1000 if to == likely else 1
			}
			if ends_in_trap(f, to) {
				weight = 0
			}
			append(edges, Layout_Edge{from, to, weight})
		}
		for &inst in insts {
			if is_branch(&inst) {
				add(f, &edges, b, inst.block, 40, likely)
			} else if inst.pseudo == .J || (inst.pseudo == .None && inst.op == .Jal && inst.rd == ZERO) {
				add(f, &edges, b, inst.block, 60 if conditional else 100, likely)
			} else if inst.pseudo == .Jt {
				for t in f.jump_tables[inst.imm].targets {
					add(f, &edges, b, t, 10, NO_BLOCK)
				}
			}
		}
		if falls[b] && b + 1 < nb {
			add(f, &edges, b, b + 1, 60 if conditional else 100, likely)
		}
	}
	slice.stable_sort_by(edges[:], proc(a, b: Layout_Edge) -> bool { return a.weight > b.weight })

	// chains as linked lists: next/prev within a chain, head of each chain
	next := make([]u32, nb, context.temp_allocator)
	prev := make([]u32, nb, context.temp_allocator)
	head := make([]u32, nb, context.temp_allocator)
	for b in 0 ..< nb {
		next[b], prev[b], head[b] = NO_BLOCK, NO_BLOCK, b
	}
	find :: proc(head: []u32, b: u32) -> u32 {
		h := b
		for head[h] != h {
			h = head[h]
		}
		head[b] = h // shorten
		return h
	}
	for e in edges {
		a, b := e.from, e.to
		if e.weight == 0 || a == b || b == 0 || next[a] != NO_BLOCK || prev[b] != NO_BLOCK {
			continue
		}
		ha, hb := find(head, a), find(head, b)
		if ha == hb {
			continue
		}
		next[a], prev[b] = b, a
		head[hb] = ha
	}

	// order: the entry's chain, then the other chains by their first block
	order := make([dynamic]u32, 0, nb, context.temp_allocator)
	for start in 0 ..< nb {
		if prev[start] != NO_BLOCK {
			continue // not the first block of a chain
		}
		for b := start; b != NO_BLOCK; b = next[b] {
			append(&order, b)
		}
	}
	assert(u32(len(order)) == nb && order[0] == 0)
	pos := make([]u32, nb, context.temp_allocator) // old index -> new index
	for b, i in order {
		pos[b] = u32(i)
		if u32(i) != b {
			stats.moved += 1
		}
	}
	if stats.moved == 0 {
		return stats
	}

	// rebuild in the new order, with explicit jumps for broken fallthroughs
	out := make([dynamic]MInst, 0, len(f.insts) + int(nb), context.allocator)
	blocks := make([dynamic]MBlock, 0, nb, context.allocator)
	likely := make([dynamic]u32, 0, nb, context.allocator)
	for b, i in order {
		first := u32(len(out))
		for inst in block_insts(f, b) {
			append(&out, inst)
		}
		if falls[b] && b + 1 < nb && (i + 1 >= len(order) || order[i + 1] != b + 1) {
			append(&out, mk_j(b + 1)) // old index, renumbered below
		}
		append(&blocks, MBlock{first, u32(len(out)) - first})
		append(&likely, f.block_likely[b])
	}
	for &inst in out {
		if has_block_target(&inst) {
			inst.block = pos[inst.block]
		}
	}
	for &jt in f.jump_tables {
		for &t in jt.targets {
			t = pos[t]
		}
	}
	for &l in likely {
		if l != NO_BLOCK {
			l = pos[l]
		}
	}
	f.insts, f.blocks, f.block_likely = out, blocks, likely
	return stats
}
