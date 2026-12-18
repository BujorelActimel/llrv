package passes_test

import "core:strings"
import "core:testing"

@(test)
jt_and_short_circuit :: proc(t: ^testing.T) {
	context.allocator = arena()
	// while (p && *p != k) p = next(p) shape: the edge from `head` with
	// p == null carries `false` into the phi and goes straight to `out`
	out, res := run_pipeline_src(t, "jump-threading", `define i32 @f(ptr %p, i32 %k) {
entry:
  br label %head
head:
  %q = phi ptr [ %p, %entry ], [ %q, %more ]
  %nn = icmp ne ptr %q, null
  br i1 %nn, label %test, label %cond
test:
  %v = load i32, ptr %q, align 4
  %ne = icmp ne i32 %v, %k
  br label %cond
cond:
  %c = phi i1 [ false, %head ], [ %ne, %test ]
  br i1 %c, label %more, label %after
more:
  br label %head
after:
  br i1 %nn, label %found, label %none
found:
  ret i32 1
none:
  ret i32 0
}
`)
	testing.expect(t, counter(res.stats[0], "edges threaded") >= 2)
	// head's false edge reaches `none` directly (p == null on that path);
	// the loop exit, where p != null is known from the chain above, goes
	// straight to `found`: the re-test in `after` is gone
	expect_has(t, out, "br i1 %5, label %6, label %13")
	expect_has(t, out, "br i1 %10, label %11, label %12")
	expect_not(t, out, "br i1 %5, label %12")
	testing.expect_value(t, strings.count(out, "phi i1"), 1)
}

@(test)
jt_copies_block_with_escaping_values :: proc(t: ^testing.T) {
	context.allocator = arena()
	out, res := run_pipeline_src(t, "jump-threading", `define i32 @f(i1 %a, i32 %x) {
entry:
  br i1 %a, label %l, label %mid
l:
  br label %mid
mid:
  %c = phi i1 [ true, %l ], [ false, %entry ]
  %y = phi i32 [ 1, %l ], [ %x, %entry ]
  br i1 %c, label %t, label %e
t:
  ret i32 %y
e:
  %z = add i32 %y, 2
  ret i32 %z
}
`)
	// %y escapes mid (used by `ret` and `add`), so each edge gets its own
	// copy of mid; the slot-and-mem2reg repair gives each path its value
	// (the verifier runs after the pass and checks SSA)
	testing.expect_value(t, counter(res.stats[0], "edges threaded"), 2)
	expect_has(t, out, "ret i32 1")
	expect_has(t, out, "add i32 %1, 2")
	expect_not(t, out, "phi")
}
