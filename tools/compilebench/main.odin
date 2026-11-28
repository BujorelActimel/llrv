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
//   3. llrv's phase breakdown (-time) and peak memory on sqlite3.ll;
//   4. -O0 on functions: a generated module made only of what llrv can
//      compile so far (functions returning constants of every kind, plus
//      globals), at two sizes: llrv vs llc -O0 vs clang -O0, time and .text
//      size. Synthetic; says nothing yet about real programs.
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

	// 4. -O0 on functions (synthetic)
	fmt.println("\n== -O0, generated modules of functions llrv supports (synthetic)")
	fmt.printfln("%-34s %8s %11s %11s %11s", "", "start", "wall", "net", ".text KB")
	for n in ([]int{5000, 50000}) {
		ll := common.path(out, fmt.aprintf("synth_%d.ll", n))
		common.write_text(ll, synth_module(n))
		fmt.printfln("-- %d functions, %d KB of IR", n, len(common.read_text(ll)) / 1024)
		Cmd :: struct {
			name:  string,
			start: []string,
			run:   []string,
			obj:   string,
		}
		o1 := common.path(out, fmt.aprintf("synth_%d_llrv.o", n))
		o2 := common.path(out, fmt.aprintf("synth_%d_llc.o", n))
		o3 := common.path(out, fmt.aprintf("synth_%d_clang.o", n))
		clang_cmd: [dynamic]string
		append(&clang_cmd, common.clang())
		append(&clang_cmd, ..CLANG_FLAGS)
		append(&clang_cmd, "-O0", "-c", ll, "-o", o3)
		cmds := []Cmd{
			{"llrv .ll -> .o", args(LLRV, "--help"), args(LLRV, ll, "-o", o1), o1},
			{"llc -O0 .ll -> .o", args(llc, "--version"), args(llc, "-O0", "-filetype=obj", "-mtriple=riscv64-unknown-linux-musl",
				"-mattr=+m,+d,-relax", "-relocation-model=static", "-code-model=medium", ll, "-o", o2), o2},
			{"clang -O0 -c", args(common.clang(), "--version"), clang_cmd[:], o3},
		}
		for c in cmds {
			st := start_ms(c.start)
			wall := min_ms(c.run, runs)
			fmt.printfln("%-34s %s %s %s %s", c.name, num(st, 8), num(wall, 11), num(wall - st, 11), num(text_kb(c.obj), 11))
		}
		fmt.println("llrv phases (-time, one run):")
		fmt.print(common.run({LLRV, ll, "-o", o1, "-time"}).stderr)
	}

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

// A module of n functions returning constants (i32, i64, double, float,
// zeroext i8, ptr to a global, void), with a global per 16 functions.
synth_module :: proc(n: int) -> string {
	sb := strings.builder_make()
	strings.write_string(&sb, "target datalayout = \"e-m:e-p:64:64-i64:64-i128:128-n32:64-S128\"\n")
	strings.write_string(&sb, "target triple = \"riscv64-unknown-linux-musl\"\n\n")
	for i in 0 ..< n {
		if i % 16 == 0 {
			fmt.sbprintf(&sb, "@g%d = internal global i64 %d, align 8\n", i / 16, i)
		}
		switch i % 7 {
		case 0: fmt.sbprintf(&sb, "define dso_local signext i32 @f%d() {{\n  ret i32 %d\n}}\n", i, i * 7919)
		case 1: fmt.sbprintf(&sb, "define dso_local i64 @f%d() {{\n  ret i64 %d\n}}\n", i, i64(i) * 0x123456789)
		case 2: fmt.sbprintf(&sb, "define dso_local double @f%d() {{\n  ret double %d.5\n}}\n", i, i)
		case 3: fmt.sbprintf(&sb, "define dso_local float @f%d() {{\n  ret float 2.500000e-01\n}}\n", i)
		case 4: fmt.sbprintf(&sb, "define dso_local zeroext i8 @f%d() {{\n  ret i8 %d\n}}\n", i, i % 256 - 128)
		case 5: fmt.sbprintf(&sb, "define dso_local ptr @f%d() {{\n  ret ptr @g%d\n}}\n", i, i / 16)
		case 6: fmt.sbprintf(&sb, "define dso_local void @f%d() {{\n  ret void\n}}\n", i)
		}
	}
	return strings.to_string(sb)
}

// Size of .text in KB (llvm-readelf -S).
text_kb :: proc(obj: string) -> f64 {
	for line in strings.split_lines(common.must(common.llvm_readelf(), "-S", "-W", obj)) {
		name, fields := common.section_header_fields(line)
		if name == ".text" && len(fields) >= 5 {
			v, _ := strconv.parse_u64(fields[4], 16)
			return f64(v) / 1024
		}
	}
	return -1
}
