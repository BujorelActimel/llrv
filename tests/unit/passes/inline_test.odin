package passes_test

import "core:strings"
import "core:testing"

@(test)
inline_small_callee :: proc(t: ^testing.T) {
	context.allocator = arena()
	out, res := run_pipeline_src(t, "inline,globaldce", `define internal i32 @sq(i32 %x) {
  %r = mul i32 %x, %x
  ret i32 %r
}

define i32 @f(i32 %a, i32 %b) {
  %u = call i32 @sq(i32 %a)
  %v = call i32 @sq(i32 %b)
  %s = add i32 %u, %v
  ret i32 %s
}
`)
	// both calls replaced by the multiply; @sq is internal and now unused
	expect_not(t, out, "call i32 @sq")
	expect_not(t, out, "define internal i32 @sq")
	testing.expect_value(t, strings.count(out, "mul i32"), 2)
	testing.expect_value(t, counter(res.stats[0], "calls inlined"), 2)
	testing.expect_value(t, counter(res.stats[1], "functions removed"), 1)
}

@(test)
inline_multiple_returns :: proc(t: ^testing.T) {
	context.allocator = arena()
	out, _ := run_pipeline_src(t, "inline", `define internal i32 @abs(i32 %x) {
entry:
  %neg = icmp slt i32 %x, 0
  br i1 %neg, label %n, label %p
n:
  %m = sub i32 0, %x
  ret i32 %m
p:
  ret i32 %x
}

define i32 @f(i32 %a) {
  %r = call i32 @abs(i32 %a)
  %s = add i32 %r, 1
  ret i32 %s
}
`)
	// the two returns meet in a phi in the block after the call
	expect_has(t, out, "phi i32 [ ")
	expect_not(t, out, "call i32 @abs")
}

@(test)
inline_not_recursive_not_setjmp :: proc(t: ^testing.T) {
	context.allocator = arena()
	out, _ := run_pipeline_src(t, "inline", `declare i32 @setjmp(ptr) #0

define internal i32 @rec(i32 %x) {
entry:
  %z = icmp eq i32 %x, 0
  br i1 %z, label %done, label %more
more:
  %y = sub i32 %x, 1
  %r = call i32 @rec(i32 %y)
  ret i32 %r
done:
  ret i32 0
}

define internal i32 @jumps(ptr %buf) {
  %r = call i32 @setjmp(ptr %buf) #0
  ret i32 %r
}

define i32 @f(i32 %a, ptr %b) {
  %u = call i32 @rec(i32 %a)
  %v = call i32 @jumps(ptr %b)
  %s = add i32 %u, %v
  ret i32 %s
}

attributes #0 = { returns_twice }
`)
	// @rec calls itself: the call inside stays; inlining it into @f once is
	// allowed (it is a single-site internal function: its recursive call
	// keeps it alive). @jumps calls setjmp: never inlined.
	expect_has(t, out, "call i32 @rec(")
	expect_has(t, out, "call i32 @jumps(")
}

@(test)
globaldce_keeps_address_taken :: proc(t: ^testing.T) {
	context.allocator = arena()
	out, _ := run_pipeline_src(t, "globaldce", `define internal void @used() {
  ret void
}

define internal void @unused() {
  ret void
}

@table = internal constant [1 x ptr] [ptr @used]

define ptr @f() {
  ret ptr @table
}
`)
	expect_has(t, out, "define internal void @used()")
	expect_not(t, out, "@unused")
}
