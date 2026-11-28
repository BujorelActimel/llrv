package main

// Compile-time benchmark of what llrv can do so far, against LLVM on the
// same inputs. Wall time per command, minimum over N runs; peak memory for
// the largest file through /usr/bin/time.
//
//   1. parse: llrv parsing every corpus .ll (no output) vs llvm-as (parse,
//      verify, write bitcode), with clang -O0 / -O1 -c (the thesis
//      baseline) for scale;
//   2. data-only modules (corpus files with function bodies removed, see
//      tools/datatest): llrv vs llc -O0, .ll to .o. Both produce identical
//      objects (make test-data), so this is like for like;
//   3. llrv's phase breakdown (-time) and peak memory on sqlite3.ll.
//
// Usage: compilebench [runs]   (default 5; run through `make bench-compile`)
// Needs the census corpus and `make test-data` (for the data-only files).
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
	total: f64, // ms, sum over files of per-file minimum
	big:   f64, // ms, sqlite3.ll
	files: int,
	start: f64, // ms, the same binary's start-up: min wall of a no-op invocation
}

// On some machines starting a process costs tens of milliseconds (security
// software checking every exec), and the cost differs per binary. It
// dominates small files, so the net columns subtract, per file, the start-up
// of the same binary run with a no-op argument (--version / --help).
start_ms :: proc(cmd: []string) -> f64 {
	return min_ms(cmd, 15)
}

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

// Times one command shape over all files; mk builds the command for a file.
measure :: proc(name: string, files: []string, runs: int, start: []string, mk: proc(f: string) -> []string) -> Row {
	row := Row{name = name, start = start_ms(start)}
	for f in files {
		ms := min_ms(mk(f), runs)
		row.total += ms
		row.files += 1
		if common.stem_of(f) == "sqlite3" {
			row.big = ms
		}
	}
	return row
}

// Peak resident memory of one command in MB, via /usr/bin/time (-l on
// macOS, -v on Linux).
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

LLRV: string

// A heap copy of the arguments, so command builders can return it.
args :: proc(a: ..string) -> []string {
	return slice.clone(a)
}
CLANG_FLAGS: []string

// Right-aligned number with one decimal.
num :: proc(v: f64, width: int, suffix := "") -> string {
	s := fmt.tprintf("%.1f%s", v, suffix)
	return fmt.tprintf("%s%s", strings.repeat(" ", max(0, width - len(s)), context.temp_allocator), s)
}

// Wall time as measured, and net of the binary's start-up (per file).
print_rows :: proc(title: string, rows: []Row, ref: int) {
	fmt.printfln("\n== %s", title)
	fmt.printfln("%-34s %8s %11s %11s %7s %11s %11s %7s", "", "start", "corpus", "net", "net/ref", "sqlite3", "net", "net/ref")
	net :: proc(r: Row) -> (f64, f64) {
		return r.total - r.start * f64(r.files), r.big - r.start
	}
	ref_total, ref_big := net(rows[ref])
	for r, i in rows {
		t, b := net(r)
		mark := "  (ref)" if i == ref else ""
		fmt.printfln("%-34s %s %s %s %s %s %s %s%s", r.name, num(r.start, 8),
			num(r.total, 11), num(t, 11), num(t / ref_total, 6, "x"),
			num(r.big, 11), num(b, 11), num(b / ref_big, 6, "x"), mark)
	}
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
	llc := common.env("LLC", "llc")
	llvm_as := common.env("LLVM_AS", "llvm-as")
	corpus := common.find_files(common.repo("census", "work", "out"), ".ll")
	data_dir := common.repo("build", "data", "corpus")
	data_only := common.find_files(data_dir, ".ll") if os.is_dir(data_dir) else nil
	if len(corpus) == 0 || len(data_only) == 0 {
		common.die("compilebench: needs the census corpus and `make test-data` first")
	}
	out := common.fresh_dir(common.repo("build", "compilebench"))
	o_path :: proc(f: string) -> string {
		return common.path(common.repo("build", "compilebench"), common.cat(common.stem_of(f), ".o"))
	}
	CLANG_FLAGS = common.CORPUS_FLAGS

	fmt.printfln("runs per command: %d (minimum taken); files: %d; times in ms", runs, len(corpus))
	fmt.println("start = the binary's start-up (min wall of a no-op run); net = wall minus start-up per file")
	fmt.printfln("llrv: %s", LLRV)
	fmt.print(common.head(common.must(common.clang(), "--version"), 1))

	// 1. parse
	parse := []Row{
		measure("llrv parse (no verify)", corpus, runs, args(LLRV, "--help"), proc(f: string) -> []string {
			return args(LLRV, f, "--no-verify")
		}),
		measure("llrv parse + verify", corpus, runs, args(LLRV, "--help"), proc(f: string) -> []string {
			return args(LLRV, f, "--verify")
		}),
		measure("llvm-as (parse, verify, bitcode)", corpus, runs, args(llvm_as, "--version"), proc(f: string) -> []string {
			return args(common.env("LLVM_AS", "llvm-as"), f, "-o", "/dev/null")
		}),
		measure("clang -O0 -c (full compile)", corpus, runs, args(common.clang(), "--version"), proc(f: string) -> []string {
			cmd: [dynamic]string
			append(&cmd, common.clang())
			append(&cmd, ..CLANG_FLAGS)
			append(&cmd, "-O0", "-c", f, "-o", o_path(f))
			return cmd[:]
		}),
		measure("clang -O1 -c (full compile)", corpus, runs, args(common.clang(), "--version"), proc(f: string) -> []string {
			cmd: [dynamic]string
			append(&cmd, common.clang())
			append(&cmd, ..CLANG_FLAGS)
			append(&cmd, "-O1", "-c", f, "-o", o_path(f))
			return cmd[:]
		}),
	}
	print_rows("parsing the full corpus (llrv cannot compile functions yet)", parse, 2)

	// 2. data-only modules
	data := []Row{
		measure("llrv .ll -> .o", data_only, runs, args(LLRV, "--help"), proc(f: string) -> []string {
			return args(LLRV, f, "-o", o_path(f))
		}),
		measure("llc -O0 .ll -> .o", data_only, runs, args(llc, "--version"), proc(f: string) -> []string {
			return args(common.env("LLC", "llc"), "-O0", "-filetype=obj", "-mtriple=riscv64-unknown-linux-musl",
				"-mattr=+m,+d,-relax", "-relocation-model=static", "-code-model=medium", f, "-o", o_path(f))
		}),
	}
	print_rows("data-only modules, .ll to .o (identical output)", data, 1)

	// 3. llrv phases and peak memory on sqlite3.ll
	big: string
	for f in corpus {
		if common.stem_of(f) == "sqlite3" {
			big = f
		}
	}
	big_data := common.path(data_dir, "sqlite3.ll")
	fmt.println("\n== llrv phases, sqlite3.ll (parse only, -time, one run)")
	fmt.print(common.run({LLRV, big, "--no-verify", "-time"}).stderr)
	fmt.println("\n== llrv phases, sqlite3.ll data-only (.ll -> .o, -time, one run)")
	fmt.print(common.run({LLRV, big_data, "-o", common.path(out, "sqlite3_data.o"), "-time"}).stderr)

	fmt.println("\n== peak memory, sqlite3.ll (MB)")
	fmt.printfln("%-34s %s", "llrv parse", num(peak_mb({LLRV, big, "--no-verify"}), 8))
	fmt.printfln("%-34s %s", "llvm-as", num(peak_mb({llvm_as, big, "-o", "/dev/null"}), 8))
	clang_o1: [dynamic]string
	append(&clang_o1, common.clang())
	append(&clang_o1, ..CLANG_FLAGS)
	append(&clang_o1, "-O1", "-c", big, "-o", common.path(out, "sqlite3_o1.o"))
	fmt.printfln("%-34s %s", "clang -O1 -c", num(peak_mb(clang_o1[:]), 8))
	fmt.printfln("%-34s %s", "llrv data-only .ll -> .o", num(peak_mb({LLRV, big_data, "-o", common.path(out, "d.o")}), 8))
	fmt.printfln("%-34s %s", "llc -O0 data-only .ll -> .o", num(peak_mb({llc, "-O0", "-filetype=obj", "-mtriple=riscv64-unknown-linux-musl",
		"-mattr=+m,+d,-relax", "-relocation-model=static", "-code-model=medium", big_data, "-o", common.path(out, "d_llc.o")}), 8))
}
