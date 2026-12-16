package ir_test

// IR helper tests (src/ir). Run with `make test-unit`, or:
//
//   odin test tests/unit/ir -out:build/ir_test

import "base:runtime"
import "core:mem"
import "core:mem/virtual"
import "core:strings"
import "core:testing"

import "../../../src/ir"

// One instance of every opcode, with a call that has argument and return
// attributes (raw numbers in Function.extra that are not operands).
ALL_OPS :: `target datalayout = "e-m:e-p:64:64-i64:64-i128:128-n32:64-S128"
target triple = "riscv64-unknown-linux-musl"

%S = type { i32, [4 x i8] }

@g = global i32 0

declare signext i32 @callee(ptr noundef, i32 signext)

define i32 @all(i32 %x, ptr %p, double %d) {
entry:
  %a = alloca i32, align 4
  %add = add nsw i32 %x, 1
  %fadd = fadd double %d, 1.0
  %fneg = fneg double %fadd
  %cmp = icmp slt i32 %add, 10
  %fcmp = fcmp olt double %fneg, 0.0
  %ext = sext i32 %add to i64
  %sel = select i1 %cmp, i32 %add, i32 %x
  %ld = load i32, ptr %p, align 4
  store i32 %ld, ptr %a, align 4
  %gep1 = getelementptr inbounds i32, ptr %p, i64 %ext
  %gep2 = getelementptr inbounds %S, ptr %p, i64 0, i32 1
  %call = call signext i32 @callee(ptr noundef @g, i32 signext %sel)
  br i1 %fcmp, label %then, label %join

then:
  switch i32 %call, label %join [
    i32 1, label %other
    i32 2, label %join
  ]

other:
  unreachable

join:
  %phi = phi i32 [ %x, %entry ], [ %call, %then ]
  br label %exit

exit:
  ret i32 %phi
}

define void @noret() {
  ret void
}
`

// Tests allocate from an arena that is never freed, like the compiler does
// for a module.
arena :: proc() -> mem.Allocator {
	a := new(virtual.Arena, runtime.heap_allocator())
	_ = virtual.arena_init_growing(a)
	return virtual.arena_allocator(a)
}

parse :: proc(src: string) -> ^ir.Module {
	return ir.parse_module("test.ll", transmute([]u8)src)
}

// Operands of f's instructions in layout order.
Operands :: struct {
	op:   ir.Opcode,
	vals: [dynamic]ir.Value,
}

collect :: proc(t: ^testing.T, f: ^ir.Function) -> [dynamic]Operands {
	out: [dynamic]Operands
	for bi := f.first_block; bi != ir.NO_INDEX; bi = f.blocks[bi].next {
		for ii := f.blocks[bi].first; ii != ir.NO_INDEX; ii = f.nodes[ii].next {
			inst := &f.insts[ii]
			e := Operands{op = inst.op}
			a, b := ir.inst_operands(f, inst)
			testing.expect(t, len(a) == 0 || len(b) == 0) // at most one is used
			append(&e.vals, ..a)
			append(&e.vals, ..b)
			append(&out, e)
		}
	}
	return out
}

@(test)
operands_of_every_opcode :: proc(t: ^testing.T) {
	context.allocator = arena()
	m := parse(ALL_OPS)
	f := &m.funcs[0]
	got := collect(t, f)

	// Expected operand count per instruction, in layout order.
	want := []struct { op: ir.Opcode, n: int } {
		{.Alloca, 0}, {.Add, 2}, {.FAdd, 2}, {.FNeg, 1}, {.ICmp, 2}, {.FCmp, 2},
		{.SExt, 1}, {.Select, 3}, {.Load, 1}, {.Store, 2}, {.Gep, 2}, {.Gep, 3},
		{.Call, 3}, // callee, two arguments; not the fnty, not the 3 attribute slots
		{.Cond_Br, 3},
		{.Switch, 6}, // cond, default, 2 x (case value, block)
		{.Unreachable, 0},
		{.Phi, 4}, // 2 x (value, block)
		{.Br, 1},
		{.Ret, 1},
	}
	if !testing.expect_value(t, len(got), len(want)) {
		return
	}
	for w, i in want {
		testing.expectf(t, got[i].op == w.op && len(got[i].vals) == w.n,
			"instruction %d: got %v with %d operands, want %v with %d",
			i, got[i].op, len(got[i].vals), w.op, w.n)
	}

	// Every slot holds a real value: a known tag and an index in range.
	// Raw numbers (attribute bit sets, counts) would fail this.
	for e in got {
		for v in e.vals {
			idx := ir.value_index(v)
			ok: bool
			#partial switch ir.value_tag(v) {
			case .Inst:   ok = int(idx) < len(f.insts)
			case .Arg:    ok = idx < 3
			case .Const:  ok = int(idx) < len(m.consts)
			case .Global: ok = int(idx) < len(m.globals)
			case .Block:  ok = int(idx) < len(f.blocks)
			}
			testing.expectf(t, ok, "%v: slot %x is not a value", e.op, u32(v))
		}
	}

	// The call's operands are callee, then arguments in order.
	call := got[12].vals
	testing.expect_value(t, ir.value_tag(call[0]), ir.Value_Tag.Global) // @callee
	testing.expect_value(t, ir.value_tag(call[1]), ir.Value_Tag.Global) // @g
	testing.expect_value(t, ir.value_tag(call[2]), ir.Value_Tag.Inst)   // %sel
}

@(test)
ret_void_has_no_operands :: proc(t: ^testing.T) {
	context.allocator = arena()
	m := parse(ALL_OPS)
	got := collect(t, &m.funcs[1])
	testing.expect_value(t, len(got), 1)
	testing.expect_value(t, len(got[0].vals), 0)
}

// Writing through the returned slices changes the instruction, inline and
// in Function.extra alike.
@(test)
operands_are_writable :: proc(t: ^testing.T) {
	context.allocator = arena()
	m := parse(ALL_OPS)
	f := &m.funcs[0]
	x := ir.make_value(.Arg, 0)
	seven := ir.const_int(m, ir.T_I32, 7)
	for bi := f.first_block; bi != ir.NO_INDEX; bi = f.blocks[bi].next {
		for ii := f.blocks[bi].first; ii != ir.NO_INDEX; ii = f.nodes[ii].next {
			a, b := ir.inst_operands(f, &f.insts[ii])
			for &v in a { if v == x { v = seven } }
			for &v in b { if v == x { v = seven } }
		}
	}
	out := ir.print_module(m)
	testing.expect(t, strings.contains(out, "add nsw i32 7, 1"), out)            // inline
	testing.expect(t, strings.contains(out, "select i1 %8, i32 %5, i32 7"), out) // inline, 3rd slot
	testing.expect(t, strings.contains(out, "phi i32 [ 7, %3 ]"), out)           // extra
}
