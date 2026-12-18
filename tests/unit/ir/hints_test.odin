package ir_test

import "core:strings"
import "core:testing"

import "../../../src/ir"

// The shapes clang emits for likely(x) / unlikely(x) with the expect call
// in place; the parser drops the call and records a branch hint.
HINTS :: `target datalayout = "e-m:e-p:64:64-i64:64-i128:128-n32:64-S128"
target triple = "riscv64-unknown-linux-musl"

declare i64 @llvm.expect.i64(i64, i64)

define i32 @f(i32 %x) {
b0:
  %c = icmp ne i32 %x, 0
  %z = zext i1 %c to i64
  %e1 = call i64 @llvm.expect.i64(i64 %z, i64 1)
  %t1 = icmp ne i64 %e1, 0
  br i1 %t1, label %b1, label %b2
b1:
  %e2 = call i64 @llvm.expect.i64(i64 %z, i64 0)
  %t2 = icmp ne i64 %e2, 0
  br i1 %t2, label %b2, label %b3
b2:
  %e3 = call i64 @llvm.expect.i64(i64 %z, i64 0)
  %t3 = icmp eq i64 0, %e3
  br i1 %t3, label %b3, label %b4
b3:
  br i1 %c, label %b4, label %b5
b4:
  ret i32 1
b5:
  ret i32 2
}
`

hints_of :: proc(f: ^ir.Function) -> [dynamic]ir.Branch_Hint {
	out: [dynamic]ir.Branch_Hint
	for bi := f.first_block; bi != ir.NO_INDEX; bi = f.blocks[bi].next {
		br := &f.insts[f.blocks[bi].last]
		if br.op == .Cond_Br {
			append(&out, ir.Branch_Hint(br.sub))
		}
	}
	return out
}

@(test)
expect_becomes_branch_hint :: proc(t: ^testing.T) {
	context.allocator = arena()
	m := parse(HINTS)
	h := hints_of(&m.funcs[0])
	testing.expect_value(t, len(h), 4)
	testing.expect_value(t, h[0], ir.Branch_Hint.Then) // likely(x): then
	testing.expect_value(t, h[1], ir.Branch_Hint.Else) // unlikely(x): else
	testing.expect_value(t, h[2], ir.Branch_Hint.Then) // (0 == unlikely-0 value): then
	testing.expect_value(t, h[3], ir.Branch_Hint.None) // no expect
	testing.expect_value(t, len(ir.verify_module(m)), 0)
	testing.expect_value(t, count_calls(&m.funcs[0]), 0) // the expect calls are gone
}

@(test)
keep_hints_keeps_the_call :: proc(t: ^testing.T) {
	context.allocator = arena()
	m := ir.parse_module("test.ll", transmute([]u8)string(HINTS), {keep_hints = true})
	h := hints_of(&m.funcs[0])
	testing.expect_value(t, h[0], ir.Branch_Hint.None)
	testing.expect_value(t, count_calls(&m.funcs[0]), 3)
}

count_calls :: proc(f: ^ir.Function) -> int {
	n := 0
	for bi := f.first_block; bi != ir.NO_INDEX; bi = f.blocks[bi].next {
		for ii := f.blocks[bi].first; ii != ir.NO_INDEX; ii = f.nodes[ii].next {
			if f.insts[ii].op == .Call { n += 1 }
		}
	}
	return n
}

// Hints survive --emit-ll: printed as branch weights, read back.
@(test)
hints_round_trip :: proc(t: ^testing.T) {
	context.allocator = arena()
	m := parse(HINTS)
	text := ir.print_module(m)
	testing.expect(t, strings.contains(text, "!prof !0"), text)
	testing.expect(t, strings.contains(text, "!0 = !{!\"branch_weights\", i32 2000, i32 1}"), text)
	again := parse(text)
	h := hints_of(&again.funcs[0])
	testing.expect_value(t, h[0], ir.Branch_Hint.Then)
	testing.expect_value(t, h[1], ir.Branch_Hint.Else)
	testing.expect_value(t, h[3], ir.Branch_Hint.None)
}
