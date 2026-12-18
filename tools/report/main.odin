package main

// The benchmark report: one Markdown document with every thesis number of a
// build, assembled from the results files the benchmark tools write
// (build/results/*.tsv, see tools/common/results.odin):
//   insncount.tsv      executed instructions under qemu (a proxy), .text size
//   compile.tsv        compile time, llrv phases, peak memory
//   cycles_<cpu>.tsv   llvm-mca cycle estimates (sifive-u74, sifive-p550)
//   board.tsv          wall time on a RISC-V board, placement samples
// A results file is used when it was measured at the current commit, or at
// another clean commit with no change under src/ since (so a report-tool or
// docs commit does not invalidate an hour of measurements); otherwise the
// report says it was left out. Every ratio is computed here
// from the raw numbers, relative to clang -O1 (100% = as fast as -O1).
//
// Output: build/report/report.md (printed too). With REPORT_LOG=1 the
// report is also appended to docs/measurements.md as a dated entry.
//
// Usage: report   (run through `make report`, which runs the benchmarks
//        first, or `make report-log`)

import "core:fmt"
import "core:math"
import "core:os"
import "core:slice"
import "core:strings"

import "../common"

Row :: common.Result_Row

BUILDS :: []string{"clang -O0", "clang -O1", "clang -O2", "LLVM backend", "llrv"}
O1 :: "clang -O1"

// What each build is, for the configuration section.
BUILD_NOTES :: [][2]string{
	{"clang -O0", "`clang -O0 -c` on the census .ll"},
	{"clang -O1", "`clang -O1 -c` on the census .ll: the baseline (100%)"},
	{"clang -O2", "`clang -O2 -c` on the census .ll"},
	{"LLVM backend", "`opt -passes=mem2reg`, then `clang -O1 -Xclang -disable-llvm-passes -c`: LLVM's code generator on the input llrv's backend gets"},
	{"llrv", "`llrv x.ll -o x.o` (default preset)"},
}

Source :: struct {
	name:  string,
	title: string,
	rows:   []Row, // nil when missing or stale
	note:   string,
	failed: bool, // some benchmark's outputs differed between builds
	checks: bool, // the tool compares the programs' outputs
}

sb: strings.Builder

w :: proc(format: string, args: ..any) {
	fmt.sbprintf(&sb, format, ..args)
}

line :: proc(format: string, args: ..any) {
	fmt.sbprintf(&sb, format, ..args)
	strings.write_byte(&sb, '\n')
}

pct :: proc(r: f64) -> string {
	return fmt.tprintf("%.1f%%", 100 * r)
}

// Items of a section in file order, each once.
items :: proc(rows: []Row, section: string) -> []string {
	out: [dynamic]string
	for r in rows {
		if r.section == section && !slice.contains(out[:], r.item) {
			append(&out, r.item)
		}
	}
	return out[:]
}

// Builds that have a value in a section, in BUILDS order, then the others.
builds_in :: proc(rows: []Row, section: string) -> []string {
	out: [dynamic]string
	for b in BUILDS {
		for r in rows {
			if r.section == section && r.build == b {
				append(&out, b)
				break
			}
		}
	}
	for r in rows {
		if r.section == section && r.build != "" && !slice.contains(out[:], r.build) {
			append(&out, r.build)
		}
	}
	return out[:]
}

num :: proc(rows: []Row, section, item, build: string) -> f64 {
	v, ok := common.result_num(rows, section, item, build)
	return v if ok else math.nan_f64()
}

// Geometric mean of ratio(item) over the items; NaN if any is missing.
geomean :: proc(vals: []f64) -> f64 {
	if len(vals) == 0 {
		return math.nan_f64()
	}
	s: f64
	for v in vals {
		s += math.ln(v)
	}
	return math.exp(s / f64(len(vals)))
}

// Speed of `build` relative to clang -O1 for a "lower is better" quantity:
// value(-O1) / value(build), per item, and the geomean.
speed :: proc(rows: []Row, section, build: string, its: []string) -> (per: []f64, geo: f64) {
	per = make([]f64, len(its))
	for it, i in its {
		per[i] = num(rows, section, it, O1) / num(rows, section, it, build)
	}
	return per, geomean(per)
}

load :: proc(name, title, commit: string) -> Source {
	s := Source{name = name, title = title}
	rows := common.results_read(name)
	if rows == nil {
		s.note = "not run"
		return s
	}
	c := common.result_text(rows, "meta", "commit", "")
	if c != commit {
		clean := !strings.has_suffix(c, "+") && !strings.has_suffix(commit, "+")
		same_src := clean && common.run({"git", "-C", common.root(), "diff", "--quiet", c, "HEAD", "--", "src"}).ok
		if !same_src {
			s.note = fmt.aprintf("left out: measured at %s, and the compiler changed since (now %s)", c, commit)
			return s
		}
		s.note = fmt.aprintf("measured at %s (no change under src/ since)", c)
	}
	if common.result_text(rows, "fail", "outputs", "") != "" || len(items(rows, "fail")) > 0 {
		s.failed = true
	}
	s.rows = rows
	return s
}

md_table :: proc(header: []string, body: [][]string) {
	w("|")
	for h in header { w(" %s |", h) }
	w("\n|")
	for _ in header { w("---|") }
	w("\n")
	for r in body {
		w("|")
		for c in r { w(" %s |", c) }
		w("\n")
	}
	w("\n")
}

main :: proc() {
	commit := common.git_commit()
	date := strings.trim_space(common.run({"date", "-u", "+%Y-%m-%d %H:%M UTC"}).stdout)
	insn := load("insncount", "executed instructions (qemu)", commit)
	insn.checks = true
	comp := load("compile", "compile time", commit)
	u74 := load("cycles_sifive-u74", "cycle estimate, SiFive U74 (VisionFive 2, in-order)", commit)
	p550 := load("cycles_sifive-p550", "cycle estimate, SiFive P550 (Megrez, out-of-order)", commit)
	board := load("board", "wall time on a board", commit)
	board.checks = true
	sources := []^Source{&comp, &insn, &u74, &p550, &board}

	line("# llrv benchmark report, %s, commit %s", date, commit)
	line("")
	line("Generated by `make report` (tools/report). Speed relative to clang -O1 = value(clang -O1) / value(x) for times, instructions and cycles: 100%% means as fast as -O1, higher is faster. Geomeans over the benchmarks.")
	line("")

	// --- configuration ---
	line("## Configuration")
	line("")
	host := strings.trim_space(common.run({"uname", "-srm"}).stdout)
	cpu: string
	when ODIN_OS == .Darwin {
		cpu = strings.trim_space(common.run({"sysctl", "-n", "machdep.cpu.brand_string"}).stdout)
	} else {
		for l in strings.split_lines(common.read_text("/proc/cpuinfo")) {
			if strings.has_prefix(l, "model name") {
				cpu = strings.trim_space(l[strings.index_byte(l, ':') + 1:])
				break
			}
		}
	}
	llrv := common.env("LLRV", common.repo("build", "llrv"))
	presets := common.run({llrv, "-list-passes"}).stdout
	pipeline: [dynamic]string
	for l in strings.split_lines(presets) {
		f := strings.fields(l)
		if len(f) >= 3 && f[1] == "preset" && (f[0] == "default" || f[0] == "fast") {
			append(&pipeline, fmt.tprintf("%s = %s", f[0], strings.join(f[2:], " ")))
		}
	}
	line("- host: %s, %s", host, cpu)
	line("- compiler: %s", strings.trim_space(common.head(common.must(common.clang(), "--version"), 1)))
	line("- llrv: %s, presets: %s", commit, strings.join(pipeline[:], "; "))
	line("- corpus: census `.ll` (clang -O1 -Xclang -disable-llvm-passes), flags as CLAUDE.md, section 3; musl static, ld.lld")
	line("- builds:")
	for n in BUILD_NOTES {
		line("  - %s: %s", n[0], n[1])
	}
	line("- results:")
	for s in sources {
		if s.rows != nil {
			line("  - %s (`%s.tsv`): %s%s", s.title, s.name, common.result_text(s.rows, "meta", "date", ""), fmt.tprintf(", %s", s.note) if s.note != "" else "")
		} else {
			line("  - %s (`%s.tsv`): %s", s.title, s.name, s.note)
		}
	}
	line("")

	// --- summary ---
	line("## Summary against the goals")
	line("")
	sum: [dynamic][]string
	if comp.rows != nil {
		o1 := num(comp.rows, "compile_ms", "sqlite3.ll", O1)
		l := num(comp.rows, "compile_ms", "sqlite3.ll", "llrv")
		lua_r := num(comp.rows, "compile_ms", "lua", O1) / num(comp.rows, "compile_ms", "lua", "llrv")
		sq_r := num(comp.rows, "compile_ms", "sqlite", O1) / num(comp.rows, "compile_ms", "sqlite", "llrv")
		net :: proc(rows: []Row, it, b: string, files: f64) -> f64 {
			return num(rows, "compile_ms", it, b) - files * num(rows, "startup_ms", "", b)
		}
		nlua := num(comp.rows, "files", "lua", "")
		lua_net := net(comp.rows, "lua", O1, nlua) / net(comp.rows, "lua", "llrv", nlua)
		big_net := net(comp.rows, "sqlite3.ll", O1, 1) / net(comp.rows, "sqlite3.ll", "llrv", 1)
		append(&sum, row("compile time, sqlite3.ll", fmt.tprintf("%.1fx faster than clang -O1 (%.1fx net of start-up)", o1 / l, big_net), "at least 5x (stretch 10x)", "measured (wall, min of runs)"))
		append(&sum, row("compile time, SQLite (3 files) total", fmt.tprintf("%.1fx", sq_r), "at least 5x", "measured"))
		append(&sum, row(fmt.tprintf("compile time, Lua (%.0f small files) total", nlua), fmt.tprintf("%.1fx wall, %.1fx net of start-up", lua_r, lua_net), "at least 5x", "measured; wall dominated by process start-up"))
	}
	if insn.rows != nil {
		_, g := speed(insn.rows, "insns", "llrv", items(insn.rows, "insns"))
		append(&sum, row("code quality, executed instructions", pct(g), "80% of -O1 (stretch 90%)", "proxy (qemu)"))
	}
	cyc_sources := [2]^Source{&u74, &p550}
	for ci in 0 ..< len(cyc_sources) {
		c := cyc_sources[ci]
		if c.rows != nil {
			_, g := speed(c.rows, "cycles_overlapped", "llrv", items(c.rows, "cycles_overlapped"))
			append(&sum, row(fmt.aprintf("code quality, %s", common.result_text(c.rows, "config", "cpu", "")), pct(g), "80%", "estimate (llvm-mca)"))
		}
	}
	if board.rows != nil {
		bits := items(board.rows, "ms_min")
		_, g := speed(board.rows, "ms_min", "llrv", bits)
		val := pct(g)
		geos: [dynamic]f64
		append(&geos, g)
		for b in builds_in(board.rows, "ms_min") {
			if strings.has_prefix(b, "llrv pad") {
				_, gp := speed(board.rows, "ms_min", b, bits)
				append(&geos, gp)
			}
		}
		if len(geos) > 1 {
			slice.sort(geos[:])
			val = fmt.aprintf("%s median over %d placements (%s to %s)", pct(geos[len(geos) / 2]), len(geos), pct(geos[0]), pct(geos[len(geos) - 1]))
		}
		append(&sum, row(fmt.aprintf("code quality, board (%s)", common.result_text(board.rows, "config", "board", "")), val, "80%", "measured (wall, min of runs)"))
	}
	md_table({"quantity", "llrv", "goal", "kind"}, sum[:])

	// --- compile time ---
	if comp.rows != nil {
		line("## Compile time")
		line("")
		line("Wall time in ms, minimum of %s runs per file, summed per program. \"x faster\" = time(clang -O1) / time(build). Net = minus each binary's start-up time per file.", common.result_text(comp.rows, "config", "runs", ""))
		line("")
		body: [dynamic][]string
		nlua := num(comp.rows, "files", "lua", "")
		for b in builds_in(comp.rows, "compile_ms") {
			r: [dynamic]string
			append(&r, b)
			for it in ([]string{"lua", "sqlite", "sqlite3.ll"}) {
				v := num(comp.rows, "compile_ms", it, b)
				append(&r, fmt.tprintf("%.0f", v), fmt.tprintf("%.1fx", num(comp.rows, "compile_ms", it, O1) / v))
			}
			st := num(comp.rows, "startup_ms", "", b)
			o1n := num(comp.rows, "compile_ms", "sqlite3.ll", O1) - num(comp.rows, "startup_ms", "", O1)
			net := num(comp.rows, "compile_ms", "sqlite3.ll", b) - st
			append(&r, fmt.tprintf("%.0f", net), fmt.tprintf("%.1fx", o1n / net), fmt.tprintf("%.1f", st), fmt.tprintf("%.0f", num(comp.rows, "peak_mb", "sqlite3.ll", b)))
			append(&body, r[:])
		}
		md_table({"build", fmt.tprintf("Lua (%.0f files)", nlua), "x faster", "SQLite (3 files)", "x faster", "sqlite3.ll", "x faster", "sqlite3.ll net", "x faster", "start-up", "peak MB"}, body[:])

		line("llrv phases on sqlite3.ll (`-time`, best run; ms):")
		line("")
		pb: [dynamic][]string
		cfgs := builds_in(comp.rows, "phase_ms")
		for ph in items(comp.rows, "phase_ms") {
			r: [dynamic]string
			append(&r, ph)
			for c in cfgs {
				v := num(comp.rows, "phase_ms", ph, c)
				append(&r, "" if math.is_nan(v) else fmt.tprintf("%.1f", v))
			}
			append(&pb, r[:])
		}
		hdr: [dynamic]string
		append(&hdr, "phase")
		append(&hdr, ..cfgs)
		md_table(hdr[:], pb[:])
	}

	// --- instructions ---
	if insn.rows != nil {
		line("## Executed instructions (qemu, a proxy)")
		line("")
		line("Speed relative to clang -O1 = instructions(-O1) / instructions(build). Counts ignore latencies, caches and branch prediction.")
		line("")
		its := items(insn.rows, "insns")
		bs := builds_in(insn.rows, "insns")
		ratio_table(insn.rows, "insns", its, bs, "llrv / LLVM backend")
	}

	// --- cycles ---
	for c in ([]^Source{&u74, &p550}) {
		if c.rows == nil {
			continue
		}
		line("## Cycle estimate, %s (llvm-mca, an estimate)", common.result_text(c.rows, "config", "cpu", ""))
		line("")
		line("Every executed block (qemu block counts) timed by llvm-mca; call latency %s cycles. Overlapped = steady state of the block repeated; isolated = from an empty pipeline. No caches, branch prediction or memory-level parallelism.", common.result_text(c.rows, "config", "call_latency", ""))
		line("")
		its := items(c.rows, "cycles_overlapped")
		bs := builds_in(c.rows, "cycles_overlapped")
		ratio_table(c.rows, "cycles_overlapped", its, bs, "llrv / LLVM backend")
		iso: [dynamic]string
		for b in bs {
			_, g := speed(c.rows, "cycles_isolated", b, its)
			append(&iso, fmt.tprintf("%s %s", b, pct(g)))
		}
		line("Isolated blocks, geomean: %s.", strings.join(iso[:], ", "))
		line("")
	}

	// --- board ---
	if board.rows != nil {
		line("## Wall time on a board (measured)")
		line("")
		info := common.result_text(board.rows, "config", "info", "")
		line("Board: %s%s. %s interleaved runs per build, pinned to one core; speed from the minima.", common.result_text(board.rows, "config", "board", ""),
			fmt.tprintf(" (%s)", info) if info != "" else "", common.result_text(board.rows, "config", "runs", ""))
		line("")
		its := items(board.rows, "ms_min")
		main_builds: [dynamic]string
		for b in builds_in(board.rows, "ms_min") {
			if !strings.has_prefix(b, "llrv pad") {
				append(&main_builds, b)
			}
		}
		ratio_table(board.rows, "ms_min", its, main_builds[:], "llrv / LLVM backend")
		seeds := common.result_text(board.rows, "config", "seeds", "")
		if seeds != "" {
			line("llrv over code placements (`-pad-seed` %s, plus the unpadded build): speed relative to clang -O1, min / median / max. Differences inside these ranges are placement noise.", seeds)
			line("")
			placed: [dynamic]string
			append(&placed, "llrv")
			for b in builds_in(board.rows, "ms_min") {
				if strings.has_prefix(b, "llrv pad") {
					append(&placed, b)
				}
			}
			body: [dynamic][]string
			geos := make([]f64, len(placed))
			for b, j in placed {
				_, geos[j] = speed(board.rows, "ms_min", b, its)
			}
			for it in its {
				vals := make([]f64, len(placed))
				for b, j in placed {
					vals[j] = num(board.rows, "ms_min", it, O1) / num(board.rows, "ms_min", it, b)
				}
				append(&body, spread_row(it, vals))
			}
			append(&body, spread_row("geomean", geos))
			md_table({"benchmark", "min", "median", "max", "spread (points)"}, body[:])
		}
		lb: [dynamic]string
		for it in its {
			append(&lb, fmt.tprintf("%s %s", it, common.result_text(board.rows, "load", it, "")))
		}
		line("Load average around each benchmark (other users of a shared board show up here): %s.", strings.join(lb[:], "; "))
		line("")
	}

	// --- code size ---
	if insn.rows != nil {
		line("## Code size (.text of the program's own objects, bytes)")
		line("")
		body: [dynamic][]string
		for b in builds_in(insn.rows, "text_bytes") {
			r: [dynamic]string
			append(&r, b)
			for it in ([]string{"lua", "sqlite"}) {
				v := num(insn.rows, "text_bytes", it, b)
				append(&r, fmt.tprintf("%.0f", v), pct(v / num(insn.rows, "text_bytes", it, O1)))
			}
			append(&body, r[:])
		}
		md_table({"build", "Lua", "of -O1", "SQLite", "of -O1"}, body[:])
	}

	// --- correctness and caveats ---
	line("## Correctness")
	line("")
	line("`make report` runs `make test` first (unit tests, encoder and ELF checks, the program tests against clang -O1 with and without passes, SQLite `speedtest1 --verify`). The benchmarks that run the programs compare every build's output with clang -O1's before counting it (the cycle estimates use the instruction-count runs):")
	for s in sources {
		if s.rows != nil && s.checks {
			line("- %s: %s", s.title, "FAILED: outputs differ between builds (see the tool's output)" if s.failed else "all builds printed the same output")
		}
	}
	line("")
	line("## Caveats")
	line("")
	when ODIN_OS == .Darwin {
		line("- Compile times come from macOS on %s: process start-up is slow and noisy here; thesis compile-time numbers come from the Linux PC.", cpu)
	}
	line("- Executed instructions are a proxy: a load counts like an add.")
	line("- Cycle estimates are llvm-mca models: no caches, branch prediction or memory-level parallelism; they rank builds, absolute IPC is not a prediction.")
	if board.rows != nil {
		line("- The board numbers are from one board; a shared or virtualized board gives reference numbers only. Without placement samples, single-benchmark differences of a few percent can be code placement alone (docs/measurements.md, 2026-12-18).")
	}
	line("")

	text := strings.to_string(sb)
	dir := common.repo("build", "report")
	common.mkdir(dir)
	common.write_text(common.path(dir, "report.md"), text)
	fmt.print(text)
	fmt.eprintfln("report: %s", common.path(dir, "report.md"))
	if common.env("REPORT_LOG", "") == "1" {
		log := common.repo("docs", "measurements.md")
		entry := strings.concatenate({"\n## ", date[:10], ": benchmark report (`make report`), commit ", commit, "\n", text[strings.index_byte(text, '\n') + 1:]})
		entry, _ = strings.replace_all(entry, "\n## ", "\n### ")
		entry = strings.concatenate({"\n## ", entry[len("\n### "):]})
		common.write_text(log, strings.concatenate({common.read_text(log), entry}))
		fmt.eprintfln("report: appended to %s", log)
	}
	os.exit(0)
}

// A table of speed relative to clang -O1 per item and build, the geomean,
// and llrv against LLVM's backend.
ratio_table :: proc(rows: []Row, section: string, its, bs: []string, extra: string) {
	hdr: [dynamic]string
	append(&hdr, "benchmark")
	append(&hdr, ..bs)
	has_be := slice.contains(bs, "LLVM backend") && slice.contains(bs, "llrv")
	if has_be {
		append(&hdr, extra)
	}
	body: [dynamic][]string
	for it in its {
		r: [dynamic]string
		append(&r, it)
		for b in bs {
			append(&r, pct(num(rows, section, it, O1) / num(rows, section, it, b)))
		}
		if has_be {
			append(&r, pct(num(rows, section, it, "LLVM backend") / num(rows, section, it, "llrv")))
		}
		append(&body, r[:])
	}
	g: [dynamic]string
	append(&g, "**geomean**")
	for b in bs {
		_, geo := speed(rows, section, b, its)
		append(&g, fmt.tprintf("**%s**", pct(geo)))
	}
	if has_be {
		per := make([]f64, len(its))
		for it, i in its {
			per[i] = num(rows, section, it, "LLVM backend") / num(rows, section, it, "llrv")
		}
		append(&g, fmt.tprintf("**%s**", pct(geomean(per))))
	}
	append(&body, g[:])
	md_table(hdr[:], body[:])
}

// A table row on the heap: a []string{...} literal points into the stack
// frame, so rows appended in a loop would all show the last iteration.
row :: proc(cells: ..string) -> []string {
	return slice.clone(cells)
}

spread_row :: proc(name: string, vals: []f64) -> []string {
	slice.sort(vals)
	lo, med, hi := vals[0], vals[len(vals) / 2], vals[len(vals) - 1]
	return slice.clone([]string{name, pct(lo), pct(med), pct(hi), fmt.tprintf("%.1f", 100 * (hi - lo))})
}
