package opt

// The pass manager (CLAUDE.md, section 4.3): passes are registered by name
// and run from a pipeline string; every pass is switchable, timed, and
// reports counters; the IR verifier can run after each pass; and a bisect
// limit finds the one pass application that breaks a program.
//
// Writing a pass: see docs/passes.md. In short, one file in src/opt with
//
//   @(init)
//   register_mypass :: proc "contextless" () {
//       register_function_pass("mypass", "what it does", mypass)
//   }
//
//   mypass :: proc(ctx: ^Pass_Context, m: ^ir.Module, f: ^ir.Function) -> (changed: bool) {
//       ...
//       count(ctx, "instructions removed", n)
//       return n > 0
//   }

import "base:runtime"
import "core:fmt"
import "core:strings"
import "core:time"

import "../ir"

Pass_Kind :: enum u8 {
	Function, // runs once per function definition
	Module,   // runs once on the whole module
}

Function_Pass_Proc :: #type proc(ctx: ^Pass_Context, m: ^ir.Module, f: ^ir.Function) -> (changed: bool)
Module_Pass_Proc :: #type proc(ctx: ^Pass_Context, m: ^ir.Module) -> (changed: bool)

Pass :: struct {
	name:        string,
	description: string,
	kind:        Pass_Kind,
	run_func:    Function_Pass_Proc,
	run_module:  Module_Pass_Proc,
}

// What a running pass sees besides the IR: where it is, and how to report.
Pass_Context :: struct {
	pass:     ^Pass,
	stats:    ^Pass_Stats,
	function: string, // name of the function being processed ("" for module passes)
	error:    string, // set by fail(); stops the pipeline
	print_to: ^strings.Builder, // where print-style passes write (nil: stderr)
}

Counter :: struct {
	name:  string,
	value: i64,
}

Pass_Stats :: struct {
	name:     string,
	disabled: bool,
	runs:     int, // functions processed (function pass) or 1 (module pass)
	changed:  int, // runs that reported a change
	skipped:  int, // runs not done because of the bisect limit or -pass-funcs
	ms:       f64, // time inside the pass (verifier and printing excluded)
	counters: [dynamic]Counter,
}

Options :: struct {
	pipeline:        string,   // comma-separated pass and preset names
	disabled:        []string, // passes to leave out (ablation)
	verify_each:     bool,     // run the IR verifier after every pass
	print_after:     []string, // print the module after these passes
	print_after_all: bool,
	only_funcs:      []string, // function passes only run on these functions (empty: all)
	bisect_limit:    int,      // run only the first N pass applications; < 0: no limit
	print_to:        ^strings.Builder, // IR dumps and bisect lines (nil: stderr)
}

DEFAULT_OPTIONS :: Options{bisect_limit = -1}

Result :: struct {
	stats: []Pass_Stats, // one per pipeline entry, in order
	error: string,       // "" on success
}

// --- registry ---

@(private)
registry: [dynamic]Pass

// Called from @(init) procs, before main runs.
register_function_pass :: proc "contextless" (name, description: string, run: Function_Pass_Proc) {
	context = runtime.default_context()
	append(&registry, Pass{name = name, description = description, kind = .Function, run_func = run})
}

register_module_pass :: proc "contextless" (name, description: string, run: Module_Pass_Proc) {
	context = runtime.default_context()
	append(&registry, Pass{name = name, description = description, kind = .Module, run_module = run})
}

find_pass :: proc(name: string) -> ^Pass {
	for &p in registry {
		if p.name == name {
			return &p
		}
	}
	return nil
}

registered_passes :: proc() -> []Pass {
	return registry[:]
}

// --- reporting from inside a pass ---

// Adds n to the named counter of the running pass ("loads removed", ...).
count :: proc(ctx: ^Pass_Context, counter: string, n: i64 = 1) {
	for &c in ctx.stats.counters {
		if c.name == counter {
			c.value += n
			return
		}
	}
	append(&ctx.stats.counters, Counter{counter, n})
}

// Stops the pipeline with an error (for passes that check something).
fail :: proc(ctx: ^Pass_Context, format: string, args: ..any) {
	ctx.error = fmt.aprintf(format, ..args)
}

// --- pipelines ---

// Expands a pipeline string into passes: names separated by commas,
// presets expanded (recursively).
parse_pipeline :: proc(spec: string) -> (passes: []^Pass, err: string) {
	list: [dynamic]^Pass
	expand :: proc(spec: string, list: ^[dynamic]^Pass, depth: int) -> string {
		if depth > 8 {
			return "presets nest too deeply"
		}
		for raw in strings.split(spec, ",", context.temp_allocator) {
			name := strings.trim_space(raw)
			if name == "" {
				continue
			}
			if preset, ok := find_preset(name); ok {
				if e := expand(preset, list, depth + 1); e != "" {
					return e
				}
				continue
			}
			p := find_pass(name)
			if p == nil {
				return fmt.aprintf("unknown pass '%s' (llrv -list-passes shows the registered ones)", name)
			}
			append(list, p)
		}
		return ""
	}
	if e := expand(spec, &list, 0); e != "" {
		return nil, e
	}
	return list[:], ""
}

@(private)
contains :: proc(list: []string, s: string) -> bool {
	for x in list {
		if x == s {
			return true
		}
	}
	return false
}

// Runs the pipeline on m. Stops at the first pass that fails or after
// which the verifier finds a problem; the error names that pass.
run_pipeline :: proc(m: ^ir.Module, opts: Options) -> Result {
	res: Result
	passes, err := parse_pipeline(opts.pipeline)
	if err != "" {
		res.error = err
		return res
	}
	stats := make([]Pass_Stats, len(passes))
	res.stats = stats
	applications := 0 // for the bisect limit

	for p, pi in passes {
		st := &stats[pi]
		st.name = p.name
		if contains(opts.disabled, p.name) {
			st.disabled = true
			continue
		}
		ctx := Pass_Context{pass = p, stats = st, print_to = opts.print_to}

		// One unit of work: returns false when the pass failed.
		apply :: proc(ctx: ^Pass_Context, m: ^ir.Module, f: ^ir.Function, applications: ^int, opts: Options) -> bool {
			p := ctx.pass
			applications^ += 1
			if opts.bisect_limit >= 0 {
				where_ := ctx.function if ctx.function != "" else "module"
				if applications^ > opts.bisect_limit {
					emit(opts.print_to, fmt.tprintf("BISECT: NOT running pass (%d) %s on %s\n", applications^, p.name, where_))
					ctx.stats.skipped += 1
					return true
				}
				emit(opts.print_to, fmt.tprintf("BISECT: running pass (%d) %s on %s\n", applications^, p.name, where_))
			}
			t := time.tick_now()
			changed: bool
			{
				// a pass's scratch (CFGs, dominator trees, tables) lives in the
				// temporary allocator: reset it after every application, or it
				// grows with the module (results live in the module's arrays)
				runtime.DEFAULT_TEMP_ALLOCATOR_TEMP_GUARD()
				changed = p.run_func(ctx, m, f) if p.kind == .Function else p.run_module(ctx, m)
			}
			ctx.stats.ms += time.duration_milliseconds(time.tick_since(t))
			ctx.stats.runs += 1
			if changed {
				ctx.stats.changed += 1
			}
			return ctx.error == ""
		}

		ok := true
		switch p.kind {
		case .Function:
			for &f in m.funcs {
				if ir.is_removed(m, &f) {
					continue
				}
				ctx.function = m.globals[f.global].name
				if len(opts.only_funcs) > 0 && !contains(opts.only_funcs, ctx.function) {
					st.skipped += 1
					continue
				}
				if ok = apply(&ctx, m, &f, &applications, opts); !ok {
					break
				}
			}
		case .Module:
			ok = apply(&ctx, m, nil, &applications, opts)
		}
		if !ok {
			where_ := fmt.tprintf(" on @%s", ctx.function) if ctx.function != "" else ""
			res.error = fmt.aprintf("pass '%s' failed%s: %s", p.name, where_, ctx.error)
			return res
		}

		if opts.verify_each {
			if errs := ir.verify_module(m); len(errs) > 0 {
				sb := strings.builder_make()
				fmt.sbprintf(&sb, "the IR is invalid after pass '%s' (%d problems):", p.name, len(errs))
				for e in errs[:min(len(errs), 10)] {
					fmt.sbprintf(&sb, "\n  %s", e)
				}
				res.error = strings.to_string(sb)
				return res
			}
		}
		if opts.print_after_all || contains(opts.print_after, p.name) {
			emit(opts.print_to, fmt.tprintf("; *** IR after pass '%s' ***\n", p.name))
			emit(opts.print_to, ir.print_module(m))
		}
	}
	return res
}

// Writes to the builder, or to stderr when there is none.
emit :: proc(to: ^strings.Builder, s: string) {
	if to != nil {
		strings.write_string(to, s)
	} else {
		fmt.eprint(s)
	}
}

// The -pass-stats table.
format_stats :: proc(stats: []Pass_Stats) -> string {
	sb := strings.builder_make()
	fmt.sbprintf(&sb, "%-24s %8s %8s %8s %10s  counters\n", "pass", "runs", "changed", "skipped", "ms")
	for st in stats {
		if st.disabled {
			fmt.sbprintf(&sb, "%-24s (disabled)\n", st.name)
			continue
		}
		fmt.sbprintf(&sb, "%-24s %8s %8s %8s %10s ", st.name, fmt.tprint(st.runs), fmt.tprint(st.changed),
			fmt.tprint(st.skipped), fmt.tprintf("%.3f", st.ms))
		for c, i in st.counters {
			fmt.sbprintf(&sb, "%s%s=%d", " " if i == 0 else ", ", c.name, c.value)
		}
		strings.write_byte(&sb, '\n')
	}
	return strings.to_string(sb)
}
