package main

// Compile-time benchmark (CLAUDE.md, section 6): every corpus .ll to a .o,
// llrv against clang -O0 -c and clang -O1 -c on the same files. Wall time
// per command, minimum over N runs; totals per program, the largest file
// (sqlite3.ll) alone, and the same numbers net of process start-up.
//
// Rows (the same names as the builds of insncount):
//   - llrv: the census .ll (clang's unoptimized IR) with llrv's default
//     preset, what the thesis headline compares;
//   - llrv (no passes): -passes=, the backend alone;
//   - LLVM backend: `opt -passes=mem2reg`, then clang -O1 with its IR passes
//     disabled; both timed (the time of each run is the sum);
//   - clang -O0, -O1 and -O2: `-c` on the census .ll (the baselines).
// Then llrv's phase breakdown (-time) and peak memory on sqlite3.ll. All
// raw numbers also go to build/results/compile.tsv for tools/report.
//
// Usage: compilebench [runs]   (default 5; run through `make bench-compile`)
// Indicative unless run on a quiet machine.

import "core:fmt"
import "core:os"
import "core:slice"
import "core:strconv"
import "core:strings"
import "core:time"

import "../common"

Row :: struct {
	name:  string,
	ms:    [Program]f64, // sum over the program's files of per-file minimum
	files: [Program]int,
	big:   f64, // sqlite3.ll
	start: f64, // the binary's start-up: min wall of a no-op invocation
}

Program :: enum {
	Lua,
	Sqlite,
}

PROGRAM_NAMES := [Program]string{.Lua = "Lua (33 files)", .Sqlite = "SQLite (3 files)"}

// Minimum wall time of a command over `runs` runs, in ms.
min_ms :: proc(cmd: []string, runs: int) -> f64 {
	best := max(f64)
	for _ in 0 ..< runs {
		t := time.tick_now()
		r := common.run(cmd)
		ms := time.duration_milliseconds(time.tick_since(t))
		if !r.ok {
			fmt.eprintfln("command failed: %s", strings.join(cmd, " "))
			common.show(r.stderr, 10)
			os.exit(1)
		}
		best = min(best, ms)
	}
	return best
}

Input :: struct {
	ll:   string,
	prog: Program,
}

// Minimum wall time over `runs` runs of a sequence of commands run one after
// the other (the time of a run is the sum), in ms.
min_ms_seq :: proc(cmds: [][]string, runs: int) -> f64 {
	best := max(f64)
	for _ in 0 ..< runs {
		total: f64
		for cmd in cmds {
			total += min_ms(cmd, 1)
		}
		best = min(best, total)
	}
	return best
}

// Times one command shape over all inputs; mk builds the commands (one, or
// a sequence timed together).
measure :: proc(name: string, inputs: []Input, runs: int, start: [][]string, mk: proc(in_: Input) -> [][]string) -> Row {
	row := Row{name = name}
	for c in start {
		row.start += min_ms(c, 15)
	}
	for x in inputs {
		ms := min_ms_seq(mk(x), runs)
		row.ms[x.prog] += ms
		row.files[x.prog] += 1
		if common.stem_of(x.ll) == "sqlite3" {
			row.big = ms
		}
	}
	return row
}

// Peak resident memory of one command in MB, via /usr/bin/time.
peak_mb :: proc(cmd: []string) -> f64 {
	full: [dynamic]string
	when ODIN_OS == .Darwin {
		append(&full, "/usr/bin/time", "-l")
	} else {
		append(&full, "/usr/bin/time", "-v")
	}
	append(&full, ..cmd)
	r := common.run(full[:])
	for line in strings.split_lines(r.stderr) {
		l := strings.trim_space(line)
		when ODIN_OS == .Darwin {
			if strings.has_suffix(l, "maximum resident set size") {
				v, _ := strconv.parse_f64(strings.fields(l)[0])
				return v / (1024 * 1024)
			}
		} else {
			if strings.has_prefix(l, "Maximum resident set size (kbytes):") {
				v, _ := strconv.parse_f64(strings.trim_space(l[len("Maximum resident set size (kbytes):"):]))
				return v / 1024
			}
		}
	}
	return -1
}

// A heap copy of the arguments, so command builders can return it.
args :: proc(a: ..string) -> []string {
	return slice.clone(a)
}

o_path :: proc(in_: Input, tag: string) -> string {
	return common.path(common.repo("build", "compilebench"), fmt.aprintf("%s_%s.o", common.stem_of(in_.ll), tag))
}

prepass_path :: proc(ll: string) -> string {
	return common.path(common.repo("build", "compilebench", "prepass"), common.cat(common.stem_of(ll), ".ll"))
}

clang_cmd :: proc(opt: string, in_: Input) -> []string {
	cmd: [dynamic]string
	append(&cmd, common.clang())
	append(&cmd, ..common.CORPUS_FLAGS)
	append(&cmd, opt, "-c", in_.ll, "-o", o_path(in_, opt))
	return cmd[:]
}

// LLVM's backend on mem2reg output: opt, then clang -O1 without IR passes.
llvm_backend_cmds :: proc(in_: Input) -> [][]string {
	pre := prepass_path(in_.ll)
	cg: [dynamic]string
	append(&cg, common.clang())
	append(&cg, ..common.CORPUS_FLAGS)
	append(&cg, "-O1", "-Xclang", "-disable-llvm-passes", "-c", pre, "-o", o_path(in_, "be"))
	return slice.clone([][]string{args(common.env("OPT", "opt"), "-passes=mem2reg", "-S", in_.ll, "-o", pre), cg[:]})
}

one :: proc(cmd: []string) -> [][]string {
	return slice.clone([][]string{cmd})
}

LLRV: string

num :: proc(v: f64, width: int, suffix := "") -> string {
	s := fmt.tprintf("%.1f%s", v, suffix)
	return fmt.tprintf("%s%s", strings.repeat(" ", max(0, width - len(s)), context.temp_allocator), s)
}

main :: proc() {
	runs := 5
	if len(os.args) > 1 {
		n, ok := strconv.parse_int(os.args[1])
		if !ok || n < 1 {
			common.die("usage: compilebench [runs]")
		}
		runs = n
	}
	LLRV = common.env("LLRV", common.repo("build", "llrv"))
	corpus := common.repo("census", "work", "out")
	if !os.is_dir(corpus) {
		common.die("compilebench: no census corpus at %s", corpus)
	}
	common.fresh_dir(common.repo("build", "compilebench"))
	common.mkdir(common.repo("build", "compilebench", "prepass"))
	inputs: [dynamic]Input
	for ll in common.find_files(common.path(corpus, "lua", "ll"), ".ll") {
		append(&inputs, Input{ll, .Lua})
	}
	for ll in common.find_files(common.path(corpus, "sqlite", "ll"), ".ll") {
		append(&inputs, Input{ll, .Sqlite})
	}
	res := common.results_begin("compile")

	fmt.printfln("runs per command: %d (minimum taken); %d files; times in ms", runs, len(inputs))
	fmt.println("net = wall minus the binary's start-up (min wall of a no-op run), per file")
	fmt.printfln("llrv: %s", LLRV)
	fmt.print(common.head(common.must(common.clang(), "--version"), 1))

	llrv_start := one(args(LLRV, "--help"))
	clang_start := one(args(common.clang(), "--version"))
	rows := []Row{
		measure("llrv", inputs[:], runs, llrv_start, proc(x: Input) -> [][]string {
			return one(args(LLRV, x.ll, "-o", o_path(x, "llrv")))
		}),
		measure("llrv (no passes)", inputs[:], runs, llrv_start, proc(x: Input) -> [][]string {
			return one(args(LLRV, x.ll, "-passes=", "-o", o_path(x, "llrv_np")))
		}),
		measure("LLVM backend", inputs[:], runs, slice.clone([][]string{args(common.env("OPT", "opt"), "--version"), args(common.clang(), "--version")}), llvm_backend_cmds),
		measure("clang -O0", inputs[:], runs, clang_start, proc(x: Input) -> [][]string {
			return one(clang_cmd("-O0", x))
		}),
		measure("clang -O1", inputs[:], runs, clang_start, proc(x: Input) -> [][]string {
			return one(clang_cmd("-O1", x))
		}),
		measure("clang -O2", inputs[:], runs, clang_start, proc(x: Input) -> [][]string {
			return one(clang_cmd("-O2", x))
		}),
	}
	O0, O1 :: 3, 4
	common.result_i(&res, "config", "runs", "", i64(runs))
	for p in Program {
		common.result_i(&res, "files", p == .Lua ? "lua" : "sqlite", "", i64(rows[0].files[p]))
	}
	for r in rows {
		common.result_f(&res, "startup_ms", "", r.name, r.start)
		common.result_f(&res, "compile_ms", "lua", r.name, r.ms[.Lua])
		common.result_f(&res, "compile_ms", "sqlite", r.name, r.ms[.Sqlite])
		common.result_f(&res, "compile_ms", "sqlite3.ll", r.name, r.big)
	}

	for net in ([]bool{false, true}) {
		fmt.printfln("\n== %s", "net of start-up" if net else "wall time")
		fmt.printf("%-22s %8s", "", "start")
		for p in Program {
			fmt.printf(" %16s %8s %8s", PROGRAM_NAMES[p], "O1/x", "O0/x")
		}
		fmt.printfln(" %12s %8s %8s", "sqlite3.ll", "O1/x", "O0/x")
		val :: proc(r: Row, p: Program, net: bool) -> f64 {
			return r.ms[p] - (r.start * f64(r.files[p]) if net else 0)
		}
		big :: proc(r: Row, net: bool) -> f64 {
			return r.big - (r.start if net else 0)
		}
		for r in rows {
			fmt.printf("%-22s %s", r.name, num(r.start, 8))
			for p in Program {
				v := val(r, p, net)
				fmt.printf(" %s %s %s", num(v, 16), num(val(rows[O1], p, net) / v, 7, "x"), num(val(rows[O0], p, net) / v, 7, "x"))
			}
			b := big(r, net)
			fmt.printfln(" %s %s %s", num(b, 12), num(big(rows[O1], net) / b, 7, "x"), num(big(rows[O0], net) / b, 7, "x"))
		}
	}
	fmt.println("(O1/x = time of clang -O1 / time of x: how many times faster than clang -O1)")

	sq: string
	for x in inputs {
		if common.stem_of(x.ll) == "sqlite3" {
			sq = x.ll
		}
	}
	scratch := common.repo("build", "compilebench", "x.o")
	fmt.println("\n== llrv phases, sqlite3.ll (-time, best of the runs by total)")
	for name, cfg in ([2]string{"llrv", "llrv (no passes)"}) {
		best, best_out := max(f64), ""
		for _ in 0 ..< runs {
			cmd := args(LLRV, sq, "-o", scratch, "-time") if cfg == 0 else args(LLRV, sq, "-passes=", "-o", scratch, "-time")
			out := common.run(cmd).stderr
			for line in strings.split_lines(out) {
				if strings.has_prefix(line, "total") {
					v, _ := strconv.parse_f64(strings.fields(line)[1])
					if v < best {
						best, best_out = v, out
					}
				}
			}
		}
		fmt.printfln("-- %s", name)
		fmt.print(best_out)
		for line in strings.split_lines(best_out) {
			f := strings.fields(line)
			if len(f) == 3 && f[2] == "ms" {
				v, _ := strconv.parse_f64(f[1])
				common.result_f(&res, "phase_ms", f[0], name, v) // a pass inside "passes" is indented
			}
		}
	}

	fmt.println("\n== peak memory, sqlite3.ll (MB)")
	big_in := Input{sq, .Sqlite}
	be := llvm_backend_cmds(big_in)
	peaks := []struct{ name: string, mb: f64 } {
		{"llrv", peak_mb({LLRV, sq, "-o", scratch})},
		{"llrv (no passes)", peak_mb({LLRV, sq, "-passes=", "-o", scratch})},
		{"LLVM backend", max(peak_mb(be[0]), peak_mb(be[1]))}, // the larger of opt and codegen
		{"clang -O0", peak_mb(clang_cmd("-O0", big_in))},
		{"clang -O1", peak_mb(clang_cmd("-O1", big_in))},
		{"clang -O2", peak_mb(clang_cmd("-O2", big_in))},
	}
	for p in peaks {
		fmt.printfln("%-22s %s", p.name, num(p.mb, 8))
		common.result_f(&res, "peak_mb", "sqlite3.ll", p.name, p.mb)
	}
	common.results_write(&res)
}
