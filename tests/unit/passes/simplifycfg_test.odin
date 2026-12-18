package passes_test

import "core:strings"
import "core:testing"

@(test)
cfg_fold_constant_branch :: proc(t: ^testing.T) {
	context.allocator = arena()
	out, res := run_pipeline_src(t, "simplifycfg", `define i32 @f(i32 %x) {
entry:
  br i1 true, label %a, label %b
a:
  br label %join
b:
  br label %join
join:
  %p = phi i32 [ 1, %a ], [ 2, %b ]
  ret i32 %p
}
`)
	// b becomes unreachable and goes; the phi keeps one entry and the blocks
	// merge into the entry: only `ret i32 1` is left
	expect_has(t, out, "ret i32 1")
	expect_not(t, out, "br ")
	testing.expect_value(t, counter(res.stats[0], "branches folded"), 1)
}

@(test)
cfg_bypass_and_conflict :: proc(t: ^testing.T) {
	context.allocator = arena()
	out, _ := run_pipeline_src(t, "simplifycfg", `define i32 @f(i1 %c, i1 %d, i32 %x) {
entry:
  br i1 %c, label %fwd, label %other
other:
  br i1 %d, label %fwd, label %join
fwd:
  br label %join
join:
  %p = phi i32 [ 7, %fwd ], [ %x, %other ]
  call void @take(i32 %p)
  ret i32 %p
}
`)
	// fwd cannot be bypassed: `other` reaches join directly with %x and
	// through fwd with 7
	expect_has(t, out, "phi i32 [ 7, ")
	testing.expect_value(t, strings.count(out, "\n  br label"), 1)
}

@(test)
cfg_bypass_switch_edges :: proc(t: ^testing.T) {
	context.allocator = arena()
	out, res := run_pipeline_src(t, "simplifycfg", `define i32 @f(i32 %s, i32 %x) {
entry:
  switch i32 %s, label %join [
    i32 1, label %fwd
    i32 2, label %fwd
  ]
fwd:
  br label %join
join:
  %p = phi i32 [ %x, %entry ], [ 5, %fwd ]
  ret i32 %p
}
`)
	// entry reaches join directly with %x and through fwd with 5: conflict,
	// so fwd stays; nothing else changes
	testing.expect_value(t, counter(res.stats[0], "jump-only blocks bypassed"), 0)
	expect_has(t, out, "switch i32")
}

@(test)
cfg_merge_straight_line :: proc(t: ^testing.T) {
	context.allocator = arena()
	out, res := run_pipeline_src(t, "simplifycfg", `define i32 @f(i32 %x, i1 %c) {
entry:
  %a = add i32 %x, 1
  br label %next
next:
  %p = phi i32 [ %a, %entry ]
  %b = mul i32 %p, 2
  br i1 %c, label %l, label %r
l:
  ret i32 %b
r:
  ret i32 %a
}
`)
	// next merges into entry; its one-entry phi becomes %a
	expect_has(t, out, "%3 = add i32 %0, 1\n  %4 = mul i32 %3, 2\n  br i1 %1")
	testing.expect_value(t, counter(res.stats[0], "blocks merged"), 1)
}
