package ir_test

import "core:strings"
import "core:testing"

import "../../../src/ir"

HEAD :: `target datalayout = "e-m:e-p:64:64-i64:64-i128:128-n32:64-S128"
target triple = "riscv64-unknown-linux-musl"
`

// Parses one function and returns the verifier's messages, joined.
verify_src :: proc(body: string) -> string {
	m := parse(strings.concatenate({HEAD, body}))
	return strings.join(ir.verify_module(m), "\n")
}

expect_valid :: proc(t: ^testing.T, body: string, loc := #caller_location) {
	errs := verify_src(body)
	testing.expectf(t, errs == "", "unexpected errors: %s", errs, loc = loc)
}

expect_error :: proc(t: ^testing.T, body, want: string, loc := #caller_location) {
	errs := verify_src(body)
	testing.expectf(t, strings.contains(errs, want), "want an error containing %q, got %q", want, errs, loc = loc)
}

@(test)
ssa_valid_functions :: proc(t: ^testing.T) {
	context.allocator = arena()
	// a loop: the phi uses a value defined later in the loop, over the back edge
	expect_valid(t, `define i32 @f(i32 %n) {
entry:
  br label %loop
loop:
  %i = phi i32 [ 0, %entry ], [ %next, %loop ]
  %next = add i32 %i, 1
  %c = icmp slt i32 %next, %n
  br i1 %c, label %loop, label %exit
exit:
  ret i32 %next
}
`)
	// duplicate edges: two entries for the same block, same value
	expect_valid(t, `define i32 @f(i1 %c, i32 %x) {
entry:
  br i1 %c, label %join, label %join
join:
  %p = phi i32 [ %x, %entry ], [ %x, %entry ]
  ret i32 %p
}
`)
	// uses in unreachable blocks are not checked; their edges still need phi entries
	expect_valid(t, `define i32 @f(i32 %x) {
entry:
  br label %join
dead:
  %a = add i32 %b, 1
  %b = add i32 %x, 1
  br label %join
join:
  %p = phi i32 [ %x, %entry ], [ %a, %dead ]
  ret i32 %p
}
`)
}

@(test)
ssa_use_not_dominated :: proc(t: ^testing.T) {
	context.allocator = arena()
	// use before definition in the same block
	expect_error(t, `define i32 @f(i32 %x) {
entry:
  %a = add i32 %b, 1
  %b = add i32 %x, 1
  ret i32 %a
}
`, "does not dominate this use")
	// definition in one arm of a diamond, use after the join
	expect_error(t, `define i32 @f(i1 %c, i32 %x) {
entry:
  br i1 %c, label %left, label %join
left:
  %a = add i32 %x, 1
  br label %join
join:
  ret i32 %a
}
`, "does not dominate this use")
	// phi operand must dominate the end of its incoming block
	expect_error(t, `define i32 @f(i1 %c, i32 %x) {
entry:
  br i1 %c, label %left, label %right
left:
  %a = add i32 %x, 1
  br label %join
right:
  br label %join
join:
  %p = phi i32 [ %a, %left ], [ %a, %right ]
  ret i32 %p
}
`, "does not dominate this use")
}

@(test)
ssa_phi_edges :: proc(t: ^testing.T) {
	context.allocator = arena()
	diamond :: `define i32 @f(i1 %c, i32 %x) {
entry:
  br i1 %c, label %left, label %join
left:
  br label %join
join:
  %p = phi i32 %s
  ret i32 %p
}
`
	with :: proc(entries: string) -> string {
		s, _ := strings.replace(diamond, "%s", entries, 1)
		return s
	}
	expect_valid(t, with("[ %x, %entry ], [ 1, %left ]"))
	expect_error(t, with("[ %x, %entry ]"), "do not match the predecessors")                         // missing
	expect_error(t, with("[ %x, %entry ], [ 1, %left ], [ 2, %left ]"), "do not match the predecessors") // extra
	expect_error(t, `define i32 @f(i1 %c, i32 %x) {
entry:
  br i1 %c, label %join, label %join
join:
  %p = phi i32 [ %x, %entry ], [ 1, %entry ]
  ret i32 %p
}
`, "different values for the same predecessor")
}

@(test)
ssa_entry_block_and_removed_def :: proc(t: ^testing.T) {
	context.allocator = arena()
	expect_error(t, `define void @f() {
entry:
  br label %entry
}
`, "entry block has predecessors")

	// a use of an instruction that was removed from the layout
	m := parse(strings.concatenate({HEAD, `define i32 @f(i32 %x) {
entry:
  %a = add i32 %x, 1
  %b = add i32 %a, 1
  ret i32 %b
}
`}))
	ir.remove_inst(&m.funcs[0], inst_ids(&m.funcs[0])[0])
	errs := strings.join(ir.verify_module(m), "\n")
	testing.expect(t, strings.contains(errs, "operand refers to removed instruction"), errs)
}
