package ir_test

import "core:strings"
import "core:testing"

import "../../../src/ir"

EDIT :: `target datalayout = "e-m:e-p:64:64-i64:64-i128:128-n32:64-S128"
target triple = "riscv64-unknown-linux-musl"

define i32 @f(i32 %x, i1 %c) {
entry:
  %a = add i32 %x, 1
  br i1 %c, label %left, label %join

left:
  br label %join

join:
  ret i32 %a
}
`

// Block ids in layout order.
block_ids :: proc(f: ^ir.Function) -> [dynamic]u32 {
	ids: [dynamic]u32
	for bi := f.first_block; bi != ir.NO_INDEX; bi = f.blocks[bi].next {
		append(&ids, bi)
	}
	return ids
}

binop :: proc(op: ir.Opcode, a, b: ir.Value) -> ir.Inst {
	inst := ir.make_inst(op, ir.T_I32)
	inst.ops[0], inst.ops[1] = a, b
	return inst
}

@(test)
insert_anywhere :: proc(t: ^testing.T) {
	context.allocator = arena()
	m := parse(EDIT)
	f := &m.funcs[0]
	x := ir.make_value(.Arg, 0)
	a := inst_ids(f)[0]
	blocks := block_ids(f)
	left := blocks[1]
	one, two, three := ir.const_int(m, ir.T_I32, 1), ir.const_int(m, ir.T_I32, 2), ir.const_int(m, ir.T_I32, 3)

	ir.insert_before(f, a, binop(.Mul, x, two))    // before the first instruction
	ir.insert_after(f, a, binop(.Sub, x, three))   // in the middle
	ir.insert_at_start(f, left, binop(.Xor, x, one)) // before the only instruction (br)

	testing.expect(t, len(ir.verify_module(m)) == 0)
	out := ir.print_module(m)
	want := `define i32 @f(i32 %0, i1 %1) {
2:
  %3 = mul i32 %0, 2
  %4 = add i32 %0, 1
  %5 = sub i32 %0, 3
  br i1 %1, label %6, label %8
6:
  %7 = xor i32 %0, 1
  br label %8
8:
  ret i32 %4
}`
	testing.expect(t, strings.contains(out, want), out)
	round_trips(t, out)
}

@(test)
insert_into_empty_block :: proc(t: ^testing.T) {
	context.allocator = arena()
	m := parse(EDIT)
	f := &m.funcs[0]
	b := ir.append_block(f)
	ret := ir.make_inst(.Ret, ir.T_VOID)
	i := ir.insert_at_start(f, b, ret)
	testing.expect_value(t, f.blocks[b].first, i)
	testing.expect_value(t, f.blocks[b].last, i)
	// and after the last instruction of a block
	j := ir.insert_after(f, i, ir.make_inst(.Unreachable, ir.T_VOID))
	testing.expect_value(t, f.blocks[b].last, j)
	testing.expect_value(t, f.nodes[j].prev, i)
}

@(test)
phi_at_block_start :: proc(t: ^testing.T) {
	context.allocator = arena()
	m := parse(EDIT)
	f := &m.funcs[0]
	x := ir.make_value(.Arg, 0)
	a := inst_ids(f)[0]
	blocks := block_ids(f)
	entry, left, join := blocks[0], blocks[1], blocks[2]

	p := ir.new_phi(f, join, ir.T_I32, 2)
	testing.expect_value(t, f.blocks[join].first, p)
	// unfilled slots are invalid IR
	testing.expect(t, len(ir.verify_module(m)) > 0)

	ir.set_phi_incoming(f, p, 0, ir.make_value(.Inst, a), entry)
	ir.set_phi_incoming(f, p, 1, x, left)
	// a second phi goes above the first; phis stay at the top
	q := ir.new_phi(f, join, ir.T_I32, 2)
	ir.set_phi_incoming(f, q, 0, x, entry)
	ir.set_phi_incoming(f, q, 1, ir.make_value(.Inst, a), left)
	ret := f.blocks[join].last
	f.insts[ret].ops[0] = ir.make_value(.Inst, q)

	errs := ir.verify_module(m)
	testing.expectf(t, len(errs) == 0, "%v", errs)
	out := ir.print_module(m)
	testing.expect(t, strings.contains(out, `5:
  %6 = phi i32 [ %0, %2 ], [ %3, %4 ]
  %7 = phi i32 [ %3, %2 ], [ %0, %4 ]
  ret i32 %6`), out)
	round_trips(t, out)
}

// Printed IR parses back and prints the same.
round_trips :: proc(t: ^testing.T, out: string) {
	again := ir.print_module(parse(out))
	testing.expect_value(t, again, out)
}

@(test)
split_block_moves_tail_and_fixes_phis :: proc(t: ^testing.T) {
	context.allocator = arena()
	m := parse(`define i32 @f(i32 %x, i1 %c) {
entry:
  %a = add i32 %x, 1
  %b = add i32 %a, 2
  br i1 %c, label %join, label %join
join:
  %p = phi i32 [ %b, %entry ], [ %b, %entry ]
  ret i32 %p
}
`)
	f := &m.funcs[0]
	ids := inst_ids(f)
	entry := f.first_block
	nb := ir.split_block(f, ids[1]) // before %b
	testing.expect_value(t, f.blocks[entry].next, nb)
	testing.expect_value(t, f.blocks[entry].last, ids[0])
	testing.expect_value(t, f.blocks[nb].first, ids[1])
	br := ir.make_inst(.Br, ir.T_VOID)
	br.ops[0] = ir.make_value(.Block, nb)
	ir.append_inst(f, entry, br)
	errs := ir.verify_module(m)
	testing.expectf(t, len(errs) == 0, "%v", errs)
	out := ir.print_module(m)
	testing.expect(t, strings.contains(out, "phi i32 [ %5, %4 ], [ %5, %4 ]"), out) // both edges now from the new block
	round_trips(t, out)
}
