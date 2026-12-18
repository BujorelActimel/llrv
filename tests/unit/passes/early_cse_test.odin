package passes_test

import "core:strings"
import "core:testing"

import "../../../src/ir"
import "../../../src/opt"

run_pipeline_src :: proc(t: ^testing.T, pipeline, body: string, loc := #caller_location) -> (string, opt.Result) {
	src := strings.concatenate({M2R_HEAD, body})
	m := ir.parse_module("test.ll", transmute([]u8)src)
	out := strings.builder_make() // not temp: the pass manager resets it after each pass
	res := opt.run_pipeline(m, options(pipeline, &out))
	testing.expectf(t, res.error == "", "pipeline error: %s", res.error, loc = loc)
	return ir.print_module(m), res
}

@(test)
cse_pure_expressions :: proc(t: ^testing.T) {
	context.allocator = arena()
	out, res := run_pipeline_src(t, "early-cse", `define i32 @f(i32 %a, i32 %b, i1 %c) {
entry:
  %x = add nsw i32 %a, %b
  %y = add i32 %b, %a
  br i1 %c, label %then, label %join
then:
  %z = add nsw i32 %a, %b
  br label %join
join:
  %p = phi i32 [ %y, %entry ], [ %z, %then ]
  %s = add i32 %p, %x
  ret i32 %s
}
`)
	// %y (commuted) and %z (dominated by %x) both become %x; %x keeps only
	// the flags all three had: none
	expect_has(t, out, "%4 = add i32 %0, %1")
	// the phi then has %x on both edges and simplifies to it
	expect_not(t, out, "phi")
	expect_has(t, out, "%7 = add i32 %4, %4")
	testing.expect_value(t, counter(res.stats[0], "expressions removed"), 2)
	testing.expect_value(t, counter(res.stats[0], "instructions simplified"), 1)
}

@(test)
cse_not_across_siblings :: proc(t: ^testing.T) {
	context.allocator = arena()
	out, _ := run_pipeline_src(t, "early-cse", `define i32 @f(i32 %a, i1 %c) {
entry:
  br i1 %c, label %l, label %r
l:
  %x = mul i32 %a, 3
  br label %join
r:
  %y = mul i32 %a, 3
  br label %join
join:
  %p = phi i32 [ %x, %l ], [ %y, %r ]
  ret i32 %p
}
`)
	// neither block dominates the other: both stay
	testing.expect_value(t, strings.count(out, "mul i32 %0, 3"), 2)
}

@(test)
cse_loads :: proc(t: ^testing.T) {
	context.allocator = arena()
	out, res := run_pipeline_src(t, "early-cse", `@g = global i32 0

define i32 @f(ptr %p, ptr %q, i32 %v) {
  %a = load i32, ptr %p, align 4
  %b = load i32, ptr %p, align 4
  store i32 %v, ptr %q, align 4
  %c = load i32, ptr %p, align 4
  %d = load i32, ptr %q, align 4
  call void @take(i32 %d)
  %e = load i32, ptr %q, align 4
  %vol = load volatile i32, ptr %q, align 4
  %s1 = add i32 %a, %b
  %s2 = add i32 %s1, %c
  %s3 = add i32 %s2, %e
  %s4 = add i32 %s3, %vol
  ret i32 %s4
}
`)
	// %b = %a; the store may alias %p, so %c is a new load; %d is the stored
	// %v; the call may write, so %e is a new load; volatile loads stay
	expect_has(t, out, "add i32 %4, %4")
	expect_has(t, out, "call void @take(i32 %2)")
	testing.expect_value(t, strings.count(out, "load i32, ptr %0"), 2)
	testing.expect_value(t, strings.count(out, "load volatile"), 1)
	testing.expect_value(t, counter(res.stats[0], "loads removed"), 2)
}

@(test)
cse_loads_at_join :: proc(t: ^testing.T) {
	context.allocator = arena()
	out, _ := run_pipeline_src(t, "early-cse", `define i32 @f(ptr %p, i1 %c, i32 %v) {
entry:
  %a = load i32, ptr %p, align 4
  br i1 %c, label %w, label %join
w:
  store i32 %v, ptr %p, align 4
  br label %join
join:
  %b = load i32, ptr %p, align 4
  %s = add i32 %a, %b
  ret i32 %s
}
`)
	// the join has two predecessors and one of them writes: %b stays
	testing.expect_value(t, strings.count(out, "load i32, ptr %0"), 2)
}
