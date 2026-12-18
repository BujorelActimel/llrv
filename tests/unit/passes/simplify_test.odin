package passes_test

import "core:strings"
import "core:testing"

// Instruction simplification inside early-cse (src/opt/simplify.odin).

@(test)
simplify_zero_gep_meets_base :: proc(t: ^testing.T) {
	context.allocator = arena()
	out, res := run_pipeline_src(t, "early-cse", `%struct.S = type { i32, i32 }
define i32 @f(ptr %p) {
entry:
  %a = load i32, ptr %p
  %g = getelementptr inbounds %struct.S, ptr %p, i32 0, i32 0
  %b = load i32, ptr %g
  %s = add i32 %a, %b
  ret i32 %s
}
`)
	// the GEP is %p, so the second load is the first
	expect_not(t, out, "getelementptr")
	testing.expect_value(t, strings.count(out, "load i32"), 1)
	testing.expect_value(t, counter(res.stats[0], "loads removed"), 1)
}

@(test)
simplify_bool_round_trip :: proc(t: ^testing.T) {
	context.allocator = arena()
	out, _ := run_pipeline_src(t, "early-cse", `declare void @takeb(i1)
define void @f(i32 %x) {
entry:
  %c = icmp slt i32 %x, 5
  %z = zext i1 %c to i8
  %t = trunc i8 %z to i1
  call void @takeb(i1 %t)
  %w = zext i1 %c to i32
  %n = icmp ne i32 %w, 0
  call void @takeb(i1 %n)
  %s = sext i1 %c to i32
  %e = icmp eq i32 %s, -1
  call void @takeb(i1 %e)
  %e1 = icmp eq i32 %s, 1
  call void @takeb(i1 %e1)
  ret void
}
`)
	testing.expect_value(t, strings.count(out, "call void @takeb(i1 %2)"), 3)
	// sext i1 true is -1, never 1: that compare is not %c, left alone
	expect_has(t, out, "icmp eq i32")
}

@(test)
simplify_constants_and_identities :: proc(t: ^testing.T) {
	context.allocator = arena()
	out, _ := run_pipeline_src(t, "early-cse", `declare void @take1(i1)
define void @f(i32 %x, ptr %p) {
entry:
  %a = add i32 %x, 0
  call void @take(i32 %a)
  %b = mul i32 7, 6
  call void @take(i32 %b)
  %c = and i32 %x, -1
  call void @take(i32 %c)
  %d = sub i32 %x, %x
  call void @take(i32 %d)
  %e = shl i32 %x, 40
  call void @take(i32 %e)
  %f = sdiv i32 -2147483648, -1
  call void @take(i32 %f)
  %g = trunc i64 4294967297 to i32
  call void @take(i32 %g)
  %h = sext i8 -3 to i32
  call void @take(i32 %h)
  %i = icmp ult i32 %x, 0
  call void @take1(i1 %i)
  %j = icmp sgt i32 -1, 3
  call void @take1(i1 %j)
  %k = udiv i32 %x, 0
  call void @take(i32 %k)
  ret void
}
`)
	testing.expect_value(t, strings.count(out, "call void @take(i32 %0)"), 2)
	expect_has(t, out, "call void @take(i32 42)")
	expect_has(t, out, "call void @take(i32 0)")
	expect_has(t, out, "call void @take(i32 1)")
	expect_has(t, out, "call void @take(i32 -3)")
	testing.expect_value(t, strings.count(out, "call void @take1(i1 false)"), 2)
	// poison or undefined: left alone
	expect_has(t, out, "shl i32 %0, 40")
	expect_has(t, out, "sdiv i32 -2147483648, -1")
	expect_has(t, out, "udiv i32 %0, 0")
}

@(test)
simplify_phi_and_select :: proc(t: ^testing.T) {
	context.allocator = arena()
	out, _ := run_pipeline_src(t, "early-cse", `define i32 @f(i32 %x, i32 %y, i1 %c) {
entry:
  br i1 %c, label %l, label %join
l:
  %v = add i32 %y, 1
  br label %join
join:
  %p = phi i32 [ %x, %entry ], [ %x, %l ]
  %q = phi i32 [ undef, %entry ], [ %v, %l ]
  %s = select i1 %c, i32 %p, i32 %x
  %t = select i1 true, i32 %s, i32 %y
  call void @take(i32 %q)
  ret i32 %t
}
`)
	// %p is %x, both selects are %x; %q keeps its phi (%v does not dominate)
	expect_has(t, out, "ret i32 %0")
	testing.expect_value(t, strings.count(out, "phi i32"), 1)
	expect_not(t, out, "select")
}

@(test)
simplify_alloca_not_null :: proc(t: ^testing.T) {
	context.allocator = arena()
	out, _ := run_pipeline_src(t, "early-cse", `@g = global i32 0
declare void @take1(i1)
define void @f() {
entry:
  %a = alloca i32
  %c = icmp eq ptr %a, null
  call void @take1(i1 %c)
  %d = icmp ne ptr null, @g
  call void @take1(i1 %d)
  ret void
}
`)
	expect_has(t, out, "call void @take1(i1 false)")
	expect_has(t, out, "call void @take1(i1 true)")
}

@(test)
simplify_redundant_mask :: proc(t: ^testing.T) {
	context.allocator = arena()
	out, _ := run_pipeline_src(t, "early-cse", `define i32 @f(i32 %x, i8 %b) {
entry:
  %s = lshr i32 %x, 7
  %m = and i32 %s, 33554431
  %z = zext i8 %b to i32
  %n = and i32 255, %z
  %k = and i32 %s, 16777215
  %r = add i32 %m, %n
  %r2 = add i32 %r, %k
  ret i32 %r2
}
`)
	// 25 bits survive the shift: the full mask goes, the 24-bit one stays
	testing.expect_value(t, strings.count(out, "and i32"), 1)
	expect_has(t, out, "and i32 %3, 16777215")
}
