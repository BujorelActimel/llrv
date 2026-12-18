package main

import "core:fmt"
import "core:strconv"
import "core:strings"
import "core:mem/virtual"
import "core:os"
import "core:time"

import "ir"
import "obj"
import "opt"
import rv64 "target/rv64"

USAGE :: `usage: llrv <input.ll> [options]

options:
  -o <file>       output file: the object file, or with --emit-ll the IR
                  (default for --emit-ll: stdout; without -o or --emit-ll
                  the input is only parsed and verified)
  --emit-ll       print the IR as textual LLVM IR instead of compiling
  --emit-asm      print the generated code as assembly (debugging aid; no
                  data sections) instead of writing an object
  --keep-hints    keep llvm.lifetime.* and llvm.expect.* calls
  --verify        run the IR verifier (default in debug builds)
  --no-verify     do not run the IR verifier
  -time           print phase timings to stderr (with one line per pass)
  -regalloc=<k>   register allocator: linear (default) or naive
  -naive-funcs=<list>  functions that keep the naive allocator (bisecting)
  -inline-threshold=<n> inline callees of at most n instructions (default 40)
  -inline-caller-max=<n> do not grow a caller past n instructions (default 4000)
  -pad-seed=<n>        put 0-15 nops before each function, chosen from n and
                       the function name (code placement samples; 0 = off)
  -check-regalloc run the allocation checker (default in debug builds)
  -no-ext-elim    skip machine extension elimination
  -no-hoist       skip hoisting constants out of loops
  -no-branch      skip branch threading and inversion after frame lowering
  -no-shrink      skip shrink-wrapping (early exits before the prologue)
  -no-tail-dup    branch cleanup without duplicating small blocks into jumps
  -no-sched       skip instruction scheduling within blocks
  -no-copyprop    skip copy propagation after register allocation
  -no-layout      keep blocks in source order (no block layout)
  -no-retdup      skip return duplication before frame lowering
  -no-thread      isel: no jumps past switches on phis that are constant on the edge
  -no-const-divmul  isel: keep div / rem / mul by constants (no shifts and adds)
  -no-isel-dce    isel: emit pure instructions whose result nothing uses
  -no-edge-eq     isel: phi copies of a constant that the edge's eq/ne compare
                  proves equal to a register stay li (no register reuse)
  -no-gep-fold    isel: GEPs with a variable index add their constant offset
                  in a register, not in the loads and stores that use them,
                  and constant GEPs used only in other blocks stay in a
                  register, not recomputed where they are used

middle-end (docs/passes.md):
  -passes=<list>        run these passes / presets, comma-separated
                        (default: the "default" preset; -passes= runs none)
  -list-passes          list the registered passes and presets
  -disable-pass=<list>  leave these passes out of the pipeline
  -verify-each          run the IR verifier after every pass (default in
                        debug builds; also implied by --verify)
  -print-after=<list>   print the IR to stderr after these passes
  -print-after-all      print the IR to stderr after every pass
  -pass-funcs=<list>    run function passes only on these functions
  -opt-bisect-limit=N   run only the first N pass applications, listing each
  -pass-stats           print runs, changes, time and counters per pass
  -no-cse-simplify      early-cse without instruction simplification
`

Phase :: struct {
	name: string,
	ms:   f64,
	sub:  bool, // part of the previous phase, not counted in the total
}

die :: proc(format: string, args: ..any) -> ! {
	fmt.eprintfln(format, ..args)
	os.exit(1)
}

// "-name=value" -> ("-name", "value", true)
split_flag :: proc(a: string) -> (key, value: string, ok: bool) {
	if len(a) < 2 || a[0] != '-' {
		return
	}
	i := strings.index_byte(a, '=')
	if i < 0 {
		return
	}
	return a[:i], a[i + 1:], true
}

main :: proc() {
	arena: virtual.Arena
	if err := virtual.arena_init_growing(&arena); err != nil {
		die("llrv: cannot create arena: %v", err)
	}
	context.allocator = virtual.arena_allocator(&arena)

	input, output: string
	emit_ll, emit_asm, timing := false, false, false
	popts := opt.DEFAULT_OPTIONS
	popts.pipeline = "default"
	popts.verify_each = ODIN_DEBUG
	pass_stats := false
	cg_opts := rv64.Codegen_Options{check = ODIN_DEBUG}
	list := proc(v: string) -> []string {
		out: [dynamic]string
		for x in strings.split(v, ",") {
			if t := strings.trim_space(x); t != "" {
				append(&out, t)
			}
		}
		return out[:]
	}
	verify := ODIN_DEBUG
	opts: ir.Parse_Options

	args := os.args[1:]
	for i := 0; i < len(args); i += 1 {
		a := args[i]
		switch a {
		case "-o":
			i += 1
			if i >= len(args) {
				die("llrv: -o needs an argument")
			}
			output = args[i]
		case "--emit-ll":    emit_ll = true
		case "--emit-asm":   emit_asm = true
		case "--keep-hints": opts.keep_hints = true
		case "--verify":     verify = true
		case "--no-verify":  verify = false
		case "-time":        timing = true
		case "-list-passes":
			for p in opt.registered_passes() {
				fmt.printfln("%-20s %-8v %s", p.name, p.kind, p.description)
			}
			for p in opt.PRESETS {
				fmt.printfln("%-20s %-8s %s", p.name, "preset", p.pipeline if p.pipeline != "" else "(empty)")
			}
			return
		case "-verify-each":     popts.verify_each = true
		case "-print-after-all": popts.print_after_all = true
		case "-pass-stats":      pass_stats = true
		case "-check-regalloc":  cg_opts.check = true
		case "-no-ext-elim":     cg_opts.no_ext_elim = true
		case "-no-hoist":        cg_opts.no_hoist = true
		case "-no-branch":       cg_opts.no_branch = true
		case "-no-shrink":       cg_opts.no_shrink = true
		case "-no-tail-dup":     cg_opts.no_tail_dup = true
		case "-no-sched":        cg_opts.no_sched = true
		case "-no-copyprop":     cg_opts.no_copyprop = true
		case "-no-layout":       cg_opts.no_layout = true
		case "-no-retdup":       cg_opts.no_retdup = true
		case "-no-thread":       cg_opts.no_thread = true
		case "-no-const-divmul": cg_opts.no_const_divmul = true
		case "-no-cse-simplify": opt.early_cse_simplify = false
		case "-no-isel-dce":     cg_opts.no_isel_dce = true
		case "-no-edge-eq":      cg_opts.no_edge_eq = true
		case "-no-gep-fold":     cg_opts.no_gep_fold = true
		case "-h", "--help":
			fmt.print(USAGE)
			return
		case:
			if k, v, ok := split_flag(a); ok {
				switch k {
				case "-passes":       popts.pipeline = v
				case "-disable-pass": popts.disabled = list(v)
				case "-print-after":  popts.print_after = list(v)
				case "-pass-funcs":   popts.only_funcs = list(v)
				case "-naive-funcs":  cg_opts.naive_funcs = list(v)
				case "-regalloc":
					switch v {
					case "linear": cg_opts.regalloc = .Linear
					case "naive":  cg_opts.regalloc = .Naive
					case: die("llrv: -regalloc must be linear or naive")
					}
				case "-inline-threshold":
					if !opt.set_inline_threshold(v) {
						die("llrv: -inline-threshold needs a number")
					}
				case "-inline-caller-max":
					if !opt.set_inline_caller_max(v) {
						die("llrv: -inline-caller-max needs a number")
					}
				case "-pad-seed":
					n, nok := strconv.parse_u64(v)
					if !nok {
						die("llrv: -pad-seed needs a number")
					}
					cg_opts.pad_seed = n
				case "-opt-bisect-limit":
					n, nok := strconv.parse_int(v)
					if !nok {
						die("llrv: -opt-bisect-limit needs a number")
					}
					popts.bisect_limit = n
				case:
					die("llrv: unknown option '%s'\n%s", a, USAGE)
				}
				continue
			}
			if len(a) > 0 && a[0] == '-' {
				die("llrv: unknown option '%s'\n%s", a, USAGE)
			}
			if input != "" {
				die("llrv: more than one input file")
			}
			input = a
		}
	}
	if input == "" {
		die(USAGE)
	}

	phases := make([dynamic]Phase)
	t := time.tick_now()
	lap :: proc(phases: ^[dynamic]Phase, name: string, t: ^time.Tick) {
		append(phases, Phase{name = name, ms = time.duration_milliseconds(time.tick_since(t^))})
		t^ = time.tick_now()
	}

	src, err := os.read_entire_file(input, context.allocator)
	if err != nil {
		die("llrv: cannot read '%s': %v", input, err)
	}
	lap(&phases, "read", &t)

	m := ir.parse_module(input, src, opts)
	lap(&phases, "parse", &t)

	if verify {
		errs := ir.verify_module(m)
		if len(errs) > 0 {
			for e in errs {
				fmt.eprintfln("%s: verifier: %s", input, e)
			}
			os.exit(1)
		}
		lap(&phases, "verify", &t)
	}

	if popts.pipeline != "" {
		popts.verify_each ||= verify
		res := opt.run_pipeline(m, popts)
		lap(&phases, "passes", &t)
		for st in res.stats {
			// breakdown of "passes", not added to the total
			append(&phases, Phase{name = fmt.aprintf("  %s", st.name), ms = st.ms, sub = true})
		}
		if pass_stats {
			fmt.eprint(opt.format_stats(res.stats))
		}
		if res.error != "" {
			die("llrv: %s: %s", input, res.error)
		}
	}

	if emit_ll {
		text := ir.print_module(m)
		lap(&phases, "print", &t)
		if output == "" {
			fmt.print(text)
		} else if werr := os.write_entire_file(output, text); werr != nil {
			die("llrv: cannot write '%s': %v", output, werr)
		}
		lap(&phases, "write", &t)
	}

	if emit_asm || (!emit_ll && output != "") {
		cg_opts.emit_asm = emit_asm
		res := rv64.compile_module(m, cg_opts)
		lap(&phases, "codegen", &t)
		for ms, p in res.ms {
			// breakdown of "codegen", not added to the total
			append(&phases, Phase{name = strings.to_lower(fmt.aprintf("  %v", p)), ms = ms, sub = true})
		}
		data: []u8
		if emit_asm {
			data = transmute([]u8)res.asm_text
		} else {
			data = obj.write(&res.object)
			lap(&phases, "elf", &t)
		}
		if output == "" {
			fmt.print(res.asm_text)
		} else if werr := os.write_entire_file(output, data); werr != nil {
			die("llrv: cannot write '%s': %v", output, werr)
		}
		lap(&phases, "write", &t)
	}

	if timing {
		total: f64
		for p in phases {
			fmt.eprintfln("%-10s %.2f ms", p.name, p.ms)
			if !p.sub {
				total += p.ms
			}
		}
		fmt.eprintfln("%-10s %.2f ms", "total", total)
	}
}
