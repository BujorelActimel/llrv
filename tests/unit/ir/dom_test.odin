package ir_test

import "core:fmt"
import "core:math/rand"
import "core:strings"
import "core:testing"

import "../../../src/ir"

dom_of :: proc(m: ^ir.Module, fi: int) -> (ir.Cfg, ir.Dom_Tree) {
	f := &m.funcs[fi]
	cfg := ir.build_cfg(f)
	return cfg, ir.build_dom_tree(f, &cfg)
}

@(test)
dom_fixed_examples :: proc(t: ^testing.T) {
	context.allocator = arena()
	m := parse(CFG_SRC)

	_, d := dom_of(m, 0) // diamond
	expect_list(t, d.idom, {ir.NO_INDEX, 0, 0, 0}, "diamond idom")
	testing.expect(t, ir.dominates(&d, 0, 3) && !ir.dominates(&d, 1, 3) && !ir.dominates(&d, 2, 3))
	testing.expect(t, ir.dominates(&d, 1, 1) && !ir.strictly_dominates(&d, 1, 1))

	_, l := dom_of(m, 1) // loop: b0 -> b1 <-> b2, b1 -> b3
	expect_list(t, l.idom, {ir.NO_INDEX, 0, 1, 1}, "loop idom")
	expect_list(t, ir.dom_children(&l, 1), {3, 2}, "children of the header, in RPO")
	testing.expect(t, !ir.dominates(&l, 2, 1)) // the latch does not dominate the header

	_, u := dom_of(m, 3) // b1 unreachable
	expect_list(t, u.idom, {ir.NO_INDEX, ir.NO_INDEX, 0, 2, 2}, "idom with an unreachable block")
	testing.expect(t, ir.dominates(&u, 4, 1))  // anything dominates an unreachable block
	testing.expect(t, !ir.dominates(&u, 1, 2)) // which dominates nothing reachable
}

// A random function of n blocks whose terminators jump to random blocks
// other than the entry (LLVM forbids edges into the entry). Gives loops,
// irreducible regions, unreachable blocks and duplicate edges.
random_cfg :: proc(n: int) -> string {
	b := strings.builder_make()
	fmt.sbprintf(&b, "define void @r(i1 %%c, i32 %%x) {{\n")
	target :: proc(n: int) -> int { return 1 + rand.int_max(n - 1) }
	for i in 0 ..< n {
		fmt.sbprintf(&b, "b%d:\n", i)
		k := rand.int_max(10)
		switch {
		case k < 1 || n == 1:
			fmt.sbprintf(&b, "  ret void\n")
		case k < 4:
			fmt.sbprintf(&b, "  br label %%b%d\n", target(n))
		case k < 8:
			fmt.sbprintf(&b, "  br i1 %%c, label %%b%d, label %%b%d\n", target(n), target(n))
		case:
			fmt.sbprintf(&b, "  switch i32 %%x, label %%b%d [ i32 1, label %%b%d\n i32 2, label %%b%d ]\n",
				target(n), target(n), target(n))
		}
	}
	fmt.sbprintf(&b, "}}\n")
	return strings.to_string(b)
}

// Dominance from its definition, by dataflow over block sets:
// Dom(entry) = {entry}, Dom(b) = {b} + intersection of Dom(p) over reachable
// predecessors p, iterated to a fixed point. dom[a][b]: a dominates b.
naive_dominators :: proc(cfg: ^ir.Cfg, n: int) -> [][]bool {
	dom := make([][]bool, n)
	for a in 0 ..< n {
		dom[a] = make([]bool, n)
	}
	for b in 0 ..< n {
		for a in 0 ..< n {
			dom[a][b] = b != 0 // everything, except for the entry
		}
	}
	dom[0][0] = true
	for changed := true; changed; {
		changed = false
		for b in 1 ..< n {
			if !ir.reachable(cfg, u32(b)) { continue }
			for a in 0 ..< n {
				v := a == b
				if !v {
					v = true
					for p in ir.predecessors(cfg, u32(b)) {
						if ir.reachable(cfg, p) && !dom[a][p] { v = false }
					}
				}
				if v != dom[a][b] {
					dom[a][b] = v
					changed = true
				}
			}
		}
	}
	return dom
}

@(test)
dom_matches_definition_on_random_cfgs :: proc(t: ^testing.T) {
	context.allocator = arena()
	rand.reset(t.seed)
	for iter in 0 ..< 500 {
		n := 1 + rand.int_max(24)
		src := random_cfg(n)
		m := parse(src)
		cfg, d := dom_of(m, 0)
		want := naive_dominators(&cfg, n)
		for b in 0 ..< n {
			if !ir.reachable(&cfg, u32(b)) { continue }
			for a in 0 ..< n {
				if !ir.reachable(&cfg, u32(a)) { continue }
				if ir.dominates(&d, u32(a), u32(b)) != want[a][b] {
					testing.expectf(t, false, "iteration %d: dominates(b%d, b%d) wrong in\n%s", iter, a, b, src)
					return
				}
			}
			// idom: a strict dominator that every other strict dominator dominates
			if b == 0 { continue }
			i := d.idom[b]
			testing.expectf(t, i != ir.NO_INDEX && want[i][b] && int(i) != b, "iteration %d: idom(b%d)", iter, b)
			for a in 0 ..< n {
				if a != b && ir.reachable(&cfg, u32(a)) && want[a][b] && !want[a][i] {
					testing.expectf(t, false, "iteration %d: idom(b%d) = b%d is not the closest", iter, b, i)
					return
				}
			}
		}
	}
}
