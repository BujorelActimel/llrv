package main

// Compile-time benchmark (CLAUDE.md, section 6): every corpus .ll to a .o,
// llrv against clang -O0 -c and clang -O1 -c on the same files. Wall time
// per command, minimum over N runs; totals per program, the largest file
// (sqlite3.ll) alone, and the same numbers net of process start-up.
//
// Rows:
//   - llrv on the census .ll (clang's unoptimized IR), what the thesis
//     headline compares;
//   - llrv on the same files after `opt -passes=mem2reg` (SSA input, the
//     code-quality configuration of insncount). The opt run is not timed:
//     it stands in for llrv's own mem2reg, which does not exist yet;
//   - clang -O0 -c, -O1 -c and -O2 -c on the census .ll (the baselines).
// Then llrv's phase breakdown (-time) and peak memory on sqlite3.ll.
//
// llrv has no middle-end passes yet, so "llrv vs clang -O1" compares a
// backend-only compiler with LLVM's full pipeline. Report it as that.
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

// Times one command shape over all inputs; mk builds the command.
measure :: proc(name: string, inputs: []Input, runs: int, start: []string, mk: proc(in_: Input) -> []string) -> Row {
	row := Row{name = name, start = min_ms(start, 15)}
	for x in inputs {
		ms := min_ms(mk(x), runs)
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
	// SSA inputs (not timed)
	opt := common.env("OPT", "opt")
	for x in inputs {
		common.must(opt, "-passes=mem2reg", "-S", x.ll, "-o", prepass_path(x.ll))
	}

	fmt.printfln("runs per command: %d (minimum taken); %d files; times in ms", runs, len(inputs))
	fmt.println("net = wall minus the binary's start-up (min wall of a no-op run), per file")
	fmt.printfln("llrv: %s", LLRV)
	fmt.print(common.head(common.must(common.clang(), "--version"), 1))

	rows := []Row{
		measure("llrv", inputs[:], runs, args(LLRV, "--help"), proc(x: Input) -> []string {
			return args(LLRV, x.ll, "-o", o_path(x, "llrv"))
		}),
		measure("llrv, mem2reg input", inputs[:], runs, args(LLRV, "--help"), proc(x: Input) -> []string {
			return args(LLRV, prepass_path(x.ll), "-o", o_path(x, "llrv_ssa"))
		}),
		measure("clang -O0 -c", inputs[:], runs, args(common.clang(), "--version"), proc(x: Input) -> []string {
			return clang_cmd("-O0", x)
		}),
		measure("clang -O1 -c", inputs[:], runs, args(common.clang(), "--version"), proc(x: Input) -> []string {
			return clang_cmd("-O1", x)
		}),
		measure("clang -O2 -c", inputs[:], runs, args(common.clang(), "--version"), proc(x: Input) -> []string {
			return clang_cmd("-O2", x)
		}),
	}
	O0, O1 :: 2, 3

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
	for name, input in ([2]string{"unoptimized input", "mem2reg input"}) {
		ll := sq if input == 0 else prepass_path(sq)
		best, best_out := max(f64), ""
		for _ in 0 ..< runs {
			out := common.run({LLRV, ll, "-o", scratch, "-time"}).stderr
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
	}

	fmt.println("\n== peak memory, sqlite3.ll (MB)")
	fmt.printfln("%-22s %s", "llrv", num(peak_mb({LLRV, sq, "-o", scratch}), 8))
	fmt.printfln("%-22s %s", "llrv, mem2reg input", num(peak_mb({LLRV, prepass_path(sq), "-o", scratch}), 8))
	big_in := Input{sq, .Sqlite}
	fmt.printfln("%-22s %s", "clang -O0 -c", num(peak_mb(clang_cmd("-O0", big_in)), 8))
	fmt.printfln("%-22s %s", "clang -O1 -c", num(peak_mb(clang_cmd("-O1", big_in)), 8))
	fmt.printfln("%-22s %s", "clang -O2 -c", num(peak_mb(clang_cmd("-O2", big_in)), 8))
}
