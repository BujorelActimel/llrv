package ir_test

import "core:strings"
import "core:testing"

import "../../../src/ir"

// %a is used twice by %b, once by the call, once by the phi; %b by the phi.
USES :: `target datalayout = "e-m:e-p:64:64-i64:64-i128:128-n32:64-S128"
target triple = "riscv64-unknown-linux-musl"

declare void @use(i32 signext, i32 signext)

define i32 @f(i32 %x, i1 %c) {
entry:
  %a = add i32 %x, 1
  %b = mul i32 %a, %a
  call void @use(i32 signext %a, i32 signext %x)
  br i1 %c, label %loop, label %exit

loop:
  %p = phi i32 [ %a, %entry ], [ %p, %loop ]
  br i1 %c, label %loop, label %exit

exit:
  %q = phi i32 [ %b, %entry ], [ %p, %loop ]
  ret i32 %q
}
`

// Instruction ids in layout order (ids are not printed names).
inst_ids :: proc(f: ^ir.Function) -> [dynamic]u32 {
	ids: [dynamic]u32
	for bi := f.first_block; bi != ir.NO_INDEX; bi = f.blocks[bi].next {
		for ii := f.blocks[bi].first; ii != ir.NO_INDEX; ii = f.nodes[ii].next {
			append(&ids, ii)
		}
	}
	return ids
}

@(test)
counts_every_slot :: proc(t: ^testing.T) {
	context.allocator = arena()
	m := parse(USES)
	f := &m.funcs[0]
	ids := inst_ids(f) // a, b, call, br, p, br, q, ret
	a, b, p, q := ids[0], ids[1], ids[4], ids[6]
	c := ir.use_counts(f)
	testing.expect_value(t, c[a], 4) // twice in %b, the call, the phi
	testing.expect_value(t, c[b], 1)
	testing.expect_value(t, c[p], 2) // itself and %q
	testing.expect_value(t, c[q], 1)

	// a removed instruction no longer uses anything
	ir.remove_inst(f, b)
	c = ir.use_counts(f)
	testing.expect_value(t, c[a], 2)
}

@(test)
replace_in_phi_and_call :: proc(t: ^testing.T) {
	context.allocator = arena()
	m := parse(USES)
	f := &m.funcs[0]
	a := inst_ids(f)[0]
	n := ir.replace_all_uses(f, ir.make_value(.Inst, a), ir.make_value(.Arg, 0))
	testing.expect_value(t, n, 4)
	out := ir.print_module(m)
	testing.expect(t, strings.contains(out, "mul i32 %0, %0"), out)
	testing.expect(t, strings.contains(out, "call void @use(i32 signext %0, i32 signext %0)"), out)
	testing.expect(t, strings.contains(out, "phi i32 [ %0, %2 ]"), out)
	// the definition itself is untouched
	testing.expect(t, strings.contains(out, "add i32 %0, 1"), out)
}

@(test)
replacements_chain :: proc(t: ^testing.T) {
	context.allocator = arena()
	m := parse(USES)
	f := &m.funcs[0]
	ids := inst_ids(f)
	a, b, p := ids[0], ids[1], ids[4]
	r := ir.make_replacements(f)
	// p -> a -> x: uses of p and a both end up as %x
	ir.set_replacement(&r, p, ir.make_value(.Inst, a))
	ir.set_replacement(&r, a, ir.make_value(.Arg, 0))
	testing.expect_value(t, ir.resolve_replacement(&r, ir.make_value(.Inst, p)), ir.make_value(.Arg, 0))
	testing.expect_value(t, r.table[p], ir.make_value(.Arg, 0)) // chain shortened
	testing.expect_value(t, ir.resolve_replacement(&r, ir.make_value(.Inst, b)), ir.make_value(.Inst, b))

	// a: 2 in mul + call + phi; p: its own slot + %q
	n := ir.apply_replacements(f, &r)
	testing.expect_value(t, n, 6)
	ir.remove_inst(f, p)
	ir.remove_inst(f, a)
	out := ir.print_module(m)
	testing.expect(t, strings.contains(out, "%6 = phi i32 [ %3, %2 ], [ %0, %4 ]"), out) // %q: %p became %x
	testing.expect(t, strings.contains(out, "call void @use(i32 signext %0, i32 signext %0)"), out)
	c := ir.use_counts(f)
	testing.expect_value(t, c[a], 0)
	testing.expect_value(t, c[p], 0)
}

@(test)
replacements_grow :: proc(t: ^testing.T) {
	context.allocator = arena()
	m := parse(USES)
	f := &m.funcs[0]
	r := ir.make_replacements(f)
	n := len(r.table)
	// an instruction created afterwards can be replaced once the table grows
	p := ir.new_phi(f, f.blocks[f.first_block].next, ir.T_I32, 2)
	testing.expect(t, int(p) >= n)
	ir.grow_replacements(&r, int(p) + 1)
	testing.expect(t, len(r.table) > int(p))
	ir.set_replacement(&r, p, ir.make_value(.Arg, 0))
	testing.expect_value(t, ir.resolve_replacement(&r, ir.make_value(.Inst, p)), ir.make_value(.Arg, 0))
	// existing entries survive, new ones start empty
	testing.expect_value(t, r.table[0], ir.NONE)
}
