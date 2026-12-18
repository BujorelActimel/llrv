package passes_test

// Pass manager tests, with throwaway passes registered here (the real
// passes live in src/opt). Run with `make test-unit`, or:
//
//   odin test tests/unit/passes -out:build/passes_test

import "base:runtime"
import "core:mem"
import "core:mem/virtual"
import "core:strings"
import "core:testing"

import "../../../src/ir"
import "../../../src/opt"

SRC :: `target datalayout = "e-m:e-p:64:64-i64:64-i128:128-n32:64-S128"
target triple = "riscv64-unknown-linux-musl"

define i32 @one(i32 %x) {
  %a = add i32 %x, 1
  ret i32 %a
}

define i32 @two(i32 %x) {
  %a = mul i32 %x, 2
  %b = add i32 %a, 0
  ret i32 %b
}

define void @three() {
  ret void
}
`

@(init)
register_test_passes :: proc "contextless" () {
	opt.register_function_pass("t-count", "test: count instructions", t_count)
	opt.register_function_pass("t-touch", "test: report a change on functions with an add", t_touch)
	opt.register_function_pass("t-corrupt", "test: break the IR of @two", t_corrupt)
	opt.register_module_pass("t-fail", "test: fail", t_fail)
}

t_count :: proc(ctx: ^opt.Pass_Context, m: ^ir.Module, f: ^ir.Function) -> bool {
	n: i64
	for bi := f.first_block; bi != ir.NO_INDEX; bi = f.blocks[bi].next {
		for ii := f.blocks[bi].first; ii != ir.NO_INDEX; ii = f.nodes[ii].next {
			n += 1
		}
	}
	opt.count(ctx, "instructions", n)
	opt.count(ctx, "functions")
	return false
}

t_touch :: proc(ctx: ^opt.Pass_Context, m: ^ir.Module, f: ^ir.Function) -> bool {
	for &inst in f.insts {
		if inst.op == .Add {
			return true
		}
	}
	return false
}

// Points the add in @two at an instruction that does not exist.
t_corrupt :: proc(ctx: ^opt.Pass_Context, m: ^ir.Module, f: ^ir.Function) -> bool {
	if ctx.function != "two" {
		return false
	}
	for &inst in f.insts {
		if inst.op == .Add {
			inst.ops[0] = ir.make_value(.Inst, 999)
		}
	}
	return true
}

t_fail :: proc(ctx: ^opt.Pass_Context, m: ^ir.Module) -> bool {
	opt.fail(ctx, "on purpose")
	return false
}

// Tests allocate from an arena that is never freed, like the compiler does
// for a module and its pipeline results (neither has a destructor).
arena :: proc() -> mem.Allocator {
	a := new(virtual.Arena, runtime.heap_allocator())
	_ = virtual.arena_init_growing(a)
	return virtual.arena_allocator(a)
}

module :: proc() -> ^ir.Module {
	return ir.parse_module("test.ll", transmute([]u8)string(SRC))
}

options :: proc(pipeline: string, out: ^strings.Builder) -> opt.Options {
	o := opt.DEFAULT_OPTIONS
	o.pipeline = pipeline
	o.verify_each = true
	o.print_to = out
	return o
}

counter :: proc(st: opt.Pass_Stats, name: string) -> i64 {
	for c in st.counters {
		if c.name == name {
			return c.value
		}
	}
	return -1
}

@(test)
counters_and_changes :: proc(t: ^testing.T) {
	context.allocator = arena()
	out := strings.builder_make() // not temp: the pass manager resets it after each pass
	res := opt.run_pipeline(module(), options("t-count, t-touch", &out))
	testing.expect_value(t, res.error, "")
	testing.expect_value(t, len(res.stats), 2)
	testing.expect_value(t, res.stats[0].runs, 3)
	testing.expect_value(t, counter(res.stats[0], "instructions"), 6)
	testing.expect_value(t, counter(res.stats[0], "functions"), 3)
	testing.expect_value(t, res.stats[1].changed, 2) // @one and @two have an add
}

@(test)
pipeline_errors_and_presets :: proc(t: ^testing.T) {
	context.allocator = arena()
	_, err := opt.parse_pipeline("t-count,nope")
	testing.expect(t, strings.contains(err, "unknown pass 'nope'"), err)
	passes, err2 := opt.parse_pipeline(" default , t-count,,")
	testing.expect_value(t, err2, "")
	testing.expect_value(t, len(passes), 8) // default = mem2reg, early-cse, inline, globaldce, early-cse, jump-threading, simplifycfg; then t-count
	empty, err3 := opt.parse_pipeline("")
	testing.expect(t, len(empty) == 0 && err3 == "")
}

@(test)
disable_and_only_funcs :: proc(t: ^testing.T) {
	context.allocator = arena()
	out := strings.builder_make() // not temp: the pass manager resets it after each pass
	o := options("t-count,t-touch", &out)
	o.disabled = {"t-touch"}
	o.only_funcs = {"two"}
	res := opt.run_pipeline(module(), o)
	testing.expect_value(t, res.error, "")
	testing.expect_value(t, res.stats[0].runs, 1)
	testing.expect_value(t, res.stats[0].skipped, 2)
	testing.expect_value(t, counter(res.stats[0], "instructions"), 3)
	testing.expect(t, res.stats[1].disabled)
}

@(test)
bisect_limit :: proc(t: ^testing.T) {
	context.allocator = arena()
	out := strings.builder_make() // not temp: the pass manager resets it after each pass
	o := options("t-count,t-touch", &out)
	o.bisect_limit = 4 // 3 applications of t-count, then one of t-touch
	res := opt.run_pipeline(module(), o)
	testing.expect_value(t, res.error, "")
	testing.expect_value(t, res.stats[0].runs, 3)
	testing.expect_value(t, res.stats[1].runs, 1)
	testing.expect_value(t, res.stats[1].skipped, 2)
	text := strings.to_string(out)
	testing.expect(t, strings.contains(text, "BISECT: running pass (4) t-touch on one"), text)
	testing.expect(t, strings.contains(text, "BISECT: NOT running pass (5) t-touch on two"), text)
}

@(test)
verifier_catches_a_broken_pass :: proc(t: ^testing.T) {
	context.allocator = arena()
	out := strings.builder_make() // not temp: the pass manager resets it after each pass
	res := opt.run_pipeline(module(), options("t-count,t-corrupt,t-touch", &out))
	testing.expect(t, strings.contains(res.error, "invalid after pass 't-corrupt'"), res.error)
	testing.expect_value(t, res.stats[2].runs, 0) // stopped before t-touch
}

@(test)
failing_pass_and_print_after :: proc(t: ^testing.T) {
	context.allocator = arena()
	out := strings.builder_make() // not temp: the pass manager resets it after each pass
	o := options("t-count,print,t-fail", &out)
	o.print_after = {"t-count"}
	res := opt.run_pipeline(module(), o)
	testing.expect(t, strings.contains(res.error, "pass 't-fail' failed: on purpose"), res.error)
	text := strings.to_string(out)
	testing.expect(t, strings.contains(text, "; *** IR after pass 't-count' ***"), text)
	testing.expect_value(t, strings.count(text, "define i32 @two"), 2) // print-after + the print pass
}
