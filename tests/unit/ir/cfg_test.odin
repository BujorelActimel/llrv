package ir_test

import "core:testing"

import "../../../src/ir"

// Block ids in layout order are 0, 1, 2, ... for parsed functions, so the
// tests name blocks by layout position.
CFG_SRC :: `target datalayout = "e-m:e-p:64:64-i64:64-i128:128-n32:64-S128"
target triple = "riscv64-unknown-linux-musl"

define void @diamond(i1 %c) {
b0:
  br i1 %c, label %b1, label %b2
b1:
  br label %b3
b2:
  br label %b3
b3:
  ret void
}

define void @loop(i1 %c) {
b0:
  br label %b1
b1:
  br i1 %c, label %b2, label %b3
b2:
  br label %b1
b3:
  ret void
}

define void @switch(i32 %x) {
b0:
  switch i32 %x, label %b1 [
    i32 1, label %b2
    i32 2, label %b2
    i32 3, label %b1
  ]
b1:
  ret void
b2:
  br i1 true, label %b1, label %b1
}

define void @unreachable(i1 %c) {
b0:
  br label %b2
b1:
  br label %b2
b2:
  br i1 %c, label %b3, label %b4
b3:
  unreachable
b4:
  ret void
}
`

expect_list :: proc(t: ^testing.T, got: []u32, want: []u32, what: string, loc := #caller_location) {
	ok := len(got) == len(want)
	if ok {
		for x, i in want {
			if got[i] != x { ok = false }
		}
	}
	testing.expectf(t, ok, "%s: got %v, want %v", what, got, want, loc = loc)
}

@(test)
cfg_diamond :: proc(t: ^testing.T) {
	context.allocator = arena()
	m := parse(CFG_SRC)
	cfg := ir.build_cfg(&m.funcs[0])
	expect_list(t, ir.successors(&cfg, 0), {1, 2}, "succ b0")
	expect_list(t, ir.successors(&cfg, 3), {}, "succ b3")
	expect_list(t, ir.predecessors(&cfg, 3), {1, 2}, "pred b3")
	expect_list(t, ir.predecessors(&cfg, 0), {}, "pred b0")
	expect_list(t, cfg.rpo, {0, 2, 1, 3}, "rpo") // DFS takes b1 first, so b1 finishes first
}

@(test)
cfg_loop :: proc(t: ^testing.T) {
	context.allocator = arena()
	m := parse(CFG_SRC)
	cfg := ir.build_cfg(&m.funcs[1])
	expect_list(t, ir.predecessors(&cfg, 1), {0, 2}, "pred header")
	expect_list(t, cfg.rpo, {0, 1, 3, 2}, "rpo")
	// in RPO every edge goes forward except the back edge b2 -> b1
	for b in cfg.rpo {
		for s in ir.successors(&cfg, b) {
			forward := cfg.rpo_index[s] > cfg.rpo_index[b]
			testing.expect(t, forward || (b == 2 && s == 1))
		}
	}
}

@(test)
cfg_switch_duplicates :: proc(t: ^testing.T) {
	context.allocator = arena()
	m := parse(CFG_SRC)
	cfg := ir.build_cfg(&m.funcs[2])
	expect_list(t, ir.successors(&cfg, 0), {1, 2, 2, 1}, "succ switch") // default first
	expect_list(t, ir.successors(&cfg, 2), {1, 1}, "succ br to same block twice")
	expect_list(t, ir.predecessors(&cfg, 1), {0, 0, 2, 2}, "pred b1, one per edge")
	expect_list(t, ir.predecessors(&cfg, 2), {0, 0}, "pred b2")
	testing.expect_value(t, len(cfg.rpo), 3) // each block once
}

@(test)
cfg_unreachable :: proc(t: ^testing.T) {
	context.allocator = arena()
	m := parse(CFG_SRC)
	cfg := ir.build_cfg(&m.funcs[3])
	testing.expect(t, !ir.reachable(&cfg, 1))
	testing.expect(t, ir.reachable(&cfg, 3))
	expect_list(t, ir.predecessors(&cfg, 2), {0, 1}, "pred b2 keeps the unreachable edge")
	expect_list(t, cfg.rpo, {0, 2, 4, 3}, "rpo has no unreachable block")
	testing.expect_value(t, cfg.rpo_index[1], ir.NO_INDEX)
}
