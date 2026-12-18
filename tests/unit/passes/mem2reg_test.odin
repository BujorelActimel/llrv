package passes_test

// mem2reg before/after tests: each runs the pass with the verifier on
// (SSA dominance and phi edges are checked) and looks at the printed
// function.

import "core:strings"
import "core:testing"

import "../../../src/ir"
import "../../../src/opt"

M2R_HEAD :: `target datalayout = "e-m:e-p:64:64-i64:64-i128:128-n32:64-S128"
target triple = "riscv64-unknown-linux-musl"

declare void @use(ptr)
declare void @take(i32)
`

// Runs mem2reg on one function and returns the printed module.
run_m2r :: proc(t: ^testing.T, body: string, loc := #caller_location) -> (string, opt.Result) {
	src := strings.concatenate({M2R_HEAD, body})
	m := ir.parse_module("test.ll", transmute([]u8)src)
	out := strings.builder_make() // not temp: the pass manager resets it after each pass
	res := opt.run_pipeline(m, options("mem2reg", &out))
	testing.expectf(t, res.error == "", "pipeline error: %s", res.error, loc = loc)
	return ir.print_module(m), res
}

expect_has :: proc(t: ^testing.T, text, want: string, loc := #caller_location) {
	testing.expectf(t, strings.contains(text, want), "missing %q in\n%s", want, text, loc = loc)
}

expect_not :: proc(t: ^testing.T, text, unwanted: string, loc := #caller_location) {
	testing.expectf(t, !strings.contains(text, unwanted), "unexpected %q in\n%s", unwanted, text, loc = loc)
}

@(test)
m2r_straight_line :: proc(t: ^testing.T) {
	context.allocator = arena()
	out, res := run_m2r(t, `define i32 @f(i32 %x) {
  %a = alloca i32, align 4
  store i32 %x, ptr %a, align 4
  %v = load i32, ptr %a, align 4
  %w = add i32 %v, 1
  store i32 %w, ptr %a, align 4
  %r = load i32, ptr %a, align 4
  ret i32 %r
}
`)
	expect_has(t, out, "%2 = add i32 %0, 1\n  ret i32 %2")
	expect_not(t, out, "alloca")
	expect_not(t, out, "load")
	testing.expect_value(t, counter(res.stats[0], "allocas promoted"), 1)
	testing.expect_value(t, counter(res.stats[0], "loads removed"), 2)
	testing.expect_value(t, counter(res.stats[0], "stores removed"), 2)
}

@(test)
m2r_diamond :: proc(t: ^testing.T) {
	context.allocator = arena()
	out, _ := run_m2r(t, `define i32 @f(i1 %c) {
entry:
  %a = alloca i32, align 4
  br i1 %c, label %then, label %else
then:
  store i32 1, ptr %a, align 4
  br label %join
else:
  store i32 2, ptr %a, align 4
  br label %join
join:
  %v = load i32, ptr %a, align 4
  ret i32 %v
}
`)
	expect_has(t, out, "%5 = phi i32 [ 1, %2 ], [ 2, %3 ]\n  ret i32 %5")
}

@(test)
m2r_loop :: proc(t: ^testing.T) {
	context.allocator = arena()
	// i = 0; while (i < n) i++; return i; plus a variable the loop only reads
	out, res := run_m2r(t, `define i32 @f(i32 %n, i32 %k) {
entry:
  %i = alloca i32, align 4
  %c = alloca i32, align 4
  store i32 0, ptr %i, align 4
  store i32 %k, ptr %c, align 4
  br label %head
head:
  %v = load i32, ptr %i, align 4
  %lt = icmp slt i32 %v, %n
  br i1 %lt, label %body, label %exit
body:
  %step = load i32, ptr %c, align 4
  %v2 = load i32, ptr %i, align 4
  %inc = add i32 %v2, %step
  store i32 %inc, ptr %i, align 4
  br label %head
exit:
  %r = load i32, ptr %i, align 4
  ret i32 %r
}
`)
	// one phi for i at the header; c is loop-invariant: no phi, %k used directly
	expect_has(t, out, "%4 = phi i32 [ 0, %2 ], [ %7, %6 ]")
	expect_has(t, out, "%7 = add i32 %4, %1")
	expect_has(t, out, "ret i32 %4")
	testing.expect_value(t, counter(res.stats[0], "phis inserted"), 1)
}

@(test)
m2r_self_loop :: proc(t: ^testing.T) {
	context.allocator = arena()
	out, _ := run_m2r(t, `define i32 @f(i1 %c) {
entry:
  %a = alloca i32, align 4
  store i32 0, ptr %a, align 4
  br label %spin
spin:
  %v = load i32, ptr %a, align 4
  %w = add i32 %v, 1
  store i32 %w, ptr %a, align 4
  br i1 %c, label %spin, label %done
done:
  %r = load i32, ptr %a, align 4
  ret i32 %r
}
`)
	expect_has(t, out, "%3 = phi i32 [ 0, %1 ], [ %4, %2 ]")
	expect_has(t, out, "ret i32 %4")
}

@(test)
m2r_read_before_store :: proc(t: ^testing.T) {
	context.allocator = arena()
	out, _ := run_m2r(t, `define i32 @f(i1 %c) {
entry:
  %a = alloca i32, align 4
  br i1 %c, label %set, label %join
set:
  store i32 7, ptr %a, align 4
  br label %join
join:
  %v = load i32, ptr %a, align 4
  ret i32 %v
}
`)
	// undef on the path without a store may be taken as 7 (as LLVM does)
	expect_has(t, out, "ret i32 7")
	out2, _ := run_m2r(t, `define i32 @g() {
  %a = alloca i32, align 4
  %v = load i32, ptr %a, align 4
  ret i32 %v
}
`)
	expect_has(t, out2, "ret i32 undef")
}

@(test)
m2r_not_promotable :: proc(t: ^testing.T) {
	context.allocator = arena()
	out, res := run_m2r(t, `define i32 @f(i32 %x, i64 %y) {
  %esc = alloca i32, align 4
  %vol = alloca i32, align 4
  %mix = alloca i64, align 8
  %self = alloca ptr, align 8
  store i32 %x, ptr %esc, align 4
  call void @use(ptr %esc)
  store volatile i32 %x, ptr %vol, align 4
  store i64 %y, ptr %mix, align 8
  %lo = load i32, ptr %mix, align 4
  store ptr %self, ptr %self, align 8
  %e = load i32, ptr %esc, align 4
  ret i32 %e
}
`)
	// escaping (call argument), volatile, mixed types, storing its own address
	testing.expect_value(t, strings.count(out, "alloca"), 4)
	testing.expect_value(t, counter(res.stats[0], "allocas promoted"), -1) // never counted: nothing promoted
}

@(test)
m2r_duplicate_edges :: proc(t: ^testing.T) {
	context.allocator = arena()
	out, _ := run_m2r(t, `define i32 @f(i32 %s, i32 %x) {
entry:
  %a = alloca i32, align 4
  store i32 %x, ptr %a, align 4
  switch i32 %s, label %other [
    i32 1, label %join
    i32 2, label %join
  ]
other:
  store i32 5, ptr %a, align 4
  br label %join
join:
  %v = load i32, ptr %a, align 4
  ret i32 %v
}
`)
	// one entry per edge: two from the switch block, same value
	expect_has(t, out, "phi i32 [ %1, %2 ], [ %1, %2 ], [ 5, %3 ]")
}

@(test)
m2r_unreachable_block :: proc(t: ^testing.T) {
	context.allocator = arena()
	out, _ := run_m2r(t, `define i32 @f(i32 %x) {
entry:
  %a = alloca i32, align 4
  store i32 %x, ptr %a, align 4
  br label %join
dead:
  store i32 9, ptr %a, align 4
  %d = load i32, ptr %a, align 4
  call void @take(i32 %d)
  br label %join
join:
  %v = load i32, ptr %a, align 4
  ret i32 %v
}
`)
	// the edge from the unreachable block gets undef, which folds into %x;
	// the dead block's load becomes undef, its store goes away
	expect_has(t, out, "ret i32 %0")
	expect_has(t, out, "call void @take(i32 undef)")
	expect_not(t, out, "store")
}
