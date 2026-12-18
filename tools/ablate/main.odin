package main

// Pass study: what each LLVM middle-end pass is worth on our benchmarks when
// llrv's backend compiles the result. Decides the order in which llrv's own
// passes are written (docs/decisions.md, 2026-12-18).
//
// For every pipeline below, each census .ll goes through
// `opt -passes=<pipeline>`, then two backends: LLVM's (clang -O1 without IR
// passes), always, so every pipeline is comparable; and llrv with -passes=
// (no llrv passes: the question is what the LLVM pass adds) when llrv
// accepts the output. Gains are computed within one backend. When llrv
// rejects a file (a construct outside its IR subset) the reason is
// recorded: a list of what llrv would need to support to use the pass's
// output directly. Lua and speedtest1 are linked and run under qemu with the
// instruction-count plugin, outputs checked against clang -O1's.
//
// Pipelines: each pass added to `mem2reg` alone, and each added to a cleanup
// base (`mem2reg,instcombine,simplifycfg`, since many passes only pay after
// that cleanup), then LLVM's full -O1 and -O2 pipelines. Reported: speed
// relative to clang -O1 per benchmark and geomean, the gain over the base
// pipeline, and the IR size after the pipeline (instructions in the .ll).
// Instruction counts are a proxy (docs/measurements.md); board runs for the
// leading candidates come later.
//
// With ABLATE_BASE=llrv the starting point is llrv's own output instead of
// the census .ll: `llrv -passes=default --emit-ll`, then each pass on top
// (no mem2reg prefix, no cleanup group). That answers which pass would
// still add something to llrv's pipeline as it is.
//
// Usage: ablate [pipeline-name...]   (default: all; `make ablate`)
// Env:   LLRV (default build/llrv), OPT (default opt), CLANG, ABLATE_BASE,
//        ABLATE_LLRV_PASSES (llrv passes run on opt's output, default none)

import "core:fmt"
import "core:math"
import "core:os"
import "core:slice"
import "core:strings"

import "../common"

Pipeline :: struct {
	name:  string, // shown in the table
	group: string, // "single" (on mem2reg), "on cleanup", "full"
	opt:   string, // opt -passes= argument
	aa:    string, // opt -aa-pipeline= argument, "" for opt's default (with TBAA)
}

IC :: "instcombine<no-verify-fixpoint>"
CLEANUP :: "mem2reg," + IC + ",simplifycfg"

// Passes tried singly, as written in a pipeline. Module-level ones (marked
// in MODULE_LEVEL) need the function passes before them wrapped in
// function(...), or opt reads the whole string as a function pipeline.
CANDIDATES := [][2]string{
	{"instcombine", IC},
	{"simplifycfg", "simplifycfg"},
	{"sroa", "sroa<modify-cfg>"},
	{"early-cse", "early-cse"},
	{"early-cse<memssa>", "early-cse<memssa>"},
	{"gvn", "gvn"},
	{"newgvn", "newgvn"},
	{"sccp", "sccp"},
	{"ipsccp", "ipsccp"},
	{"adce", "adce"},
	{"dse", "dse"},
	{"memcpyopt", "memcpyopt"},
	{"reassociate", "reassociate"},
	{"correlated-propagation", "correlated-propagation"},
	{"jump-threading", "jump-threading"},
	{"tailcallelim", "tailcallelim"},
	{"loop-rotate", "loop-simplify,lcssa,loop(loop-rotate)"},
	{"licm", "loop-simplify,lcssa,loop-mssa(licm)"},
	{"indvars", "loop-simplify,lcssa,loop(indvars)"},
	{"loop-unroll", "loop-simplify,lcssa,loop-unroll"},
	{"inline", "cgscc(inline)"},
	{"function-attrs", "cgscc(function-attrs)"},
	{"globalopt", "globalopt"},
	{"deadargelim", "deadargelim"},
}

MODULE_LEVEL := []string{"ipsccp", "inline", "function-attrs", "globalopt", "deadargelim"}

// base followed by pass: plain when pass is a function pass, else with the
// base wrapped in function(...).
then :: proc(base, name, pass: string) -> string {
	for m in MODULE_LEVEL {
		if m == name {
			return common.cat("function(", base, "),", pass)
		}
	}
	return common.cat(base, ",", pass)
}

pipelines :: proc() -> []Pipeline {
	out: [dynamic]Pipeline
	if common.env("ABLATE_BASE", "") == "llrv" {
		// llrv's default pipeline output, then each pass; "verify" is the base
		append(&out, Pipeline{"llrv default", "base", "verify", ""})
		for c in CANDIDATES {
			append(&out, Pipeline{common.cat("llrv default +", c[0]), "on llrv", c[1], ""})
		}
		append(&out, Pipeline{"llrv default +gvn +jump-threading", "on llrv", "gvn,jump-threading", ""})
		// what GVN's gain is made of: without any PRE, without load PRE
		append(&out, Pipeline{"llrv default +gvn<no-pre>", "on llrv", "gvn<no-pre>", ""})
		append(&out, Pipeline{"llrv default +gvn<no-load-pre>", "on llrv", "gvn<no-load-pre>", ""})
		append(&out, Pipeline{"llrv default +default<O2>", "full", "default<O2>", ""})
		return out[:]
	}
	append(&out, Pipeline{"mem2reg", "base", "mem2reg", ""})
	for c in CANDIDATES {
		append(&out, Pipeline{common.cat("+", c[0]), "single", then("mem2reg", c[0], c[1]), ""})
	}
	// what type-based alias analysis is worth to the passes that use it
	append(&out, Pipeline{"+gvn (no TBAA)", "single", "mem2reg,gvn", "basic-aa"})
	append(&out, Pipeline{"+early-cse<memssa> (no TBAA)", "single", "mem2reg,early-cse<memssa>", "basic-aa"})
	append(&out, Pipeline{"cleanup", "base", CLEANUP, ""})
	for c in CANDIDATES[2:] { // instcombine and simplifycfg are the base
		append(&out, Pipeline{common.cat("cleanup +", c[0]), "on cleanup", then(CLEANUP, c[0], c[1]), ""})
	}
	append(&out, Pipeline{"cleanup +gvn (no TBAA)", "on cleanup", common.cat(CLEANUP, ",gvn"), "basic-aa"})
	// inlined code needs cleaning afterwards
	append(&out, Pipeline{"cleanup +inline +cleanup", "on cleanup", common.cat("function(", CLEANUP, "),cgscc(inline),function(", IC, ",simplifycfg)"), ""})
	append(&out, Pipeline{"default<O1>", "full", "default<O1>", ""})
	append(&out, Pipeline{"default<O2>", "full", "default<O2>", ""})
	return out[:]
}

Bench :: struct {
	name: string,
	exe:  int, // 0 = lua, 1 = speedtest1
	args: []string,
}

Measured :: struct {
	ok:       bool,   // LLVM backend measured, outputs right
	llrv_ok:  bool,   // llrv accepted every file, outputs right
	reject:   string, // why llrv rejected a file, if it did
	ir_insts: i64,
	be:       []i64,  // executed instructions per benchmark, LLVM backend
	llrv:     []i64,  // the same with llrv (when llrv_ok)
}

// Instructions in a textual .ll: lines inside function bodies that are not
// labels, comments or braces.
ir_size :: proc(p: string) -> i64 {
	n: i64
	in_fn := false
	for l in strings.split_lines(common.read_text(p)) {
		if strings.has_prefix(l, "define ") {
			in_fn = true
			continue
		}
		if l == "}" {
			in_fn = false
			continue
		}
		if in_fn && len(l) > 2 && l[0] == ' ' && l[1] == ' ' && l[2] != ';' {
			n += 1
		}
	}
	return n
}

main :: proc() {
	llrv := common.env("LLRV", common.repo("build", "llrv"))
	opt := common.env("OPT", "opt")
	corpus := common.repo("census", "work", "out")
	lua_ll := common.find_files(common.path(corpus, "lua", "ll"), ".ll")
	sq_ll := []string{common.path(corpus, "sqlite", "ll", "sqlite3.ll"), common.path(corpus, "sqlite", "ll", "speedtest1.ll")}
	base := common.repo("build", "ablate")
	common.mkdir(base)
	// the clang -O1 reference always compiles the census input (built before
	// the inputs may become llrv's own output below)
	census_lua, census_sq := lua_ll, sq_ll
	if common.env("ABLATE_BASE", "") == "llrv" {
		// the inputs become llrv's own output after its default pipeline
		dir := common.path(base, "llrv_base")
		common.mkdir(dir)
		conv :: proc(llrv, dir: string, files: []string) -> []string {
			out := make([]string, len(files))
			for ll, i in files {
				out[i] = common.path(dir, common.cat(common.stem_of(ll), ".ll"))
				common.must(llrv, ll, "-passes=default", "--emit-ll", "-o", out[i])
			}
			return out
		}
		lua_ll = conv(llrv, dir, lua_ll)
		sq_ll = conv(llrv, dir, sq_ll)
	}

	benches: [dynamic]Bench
	for script in common.find_files(common.repo("tests", "lua"), ".lua") {
		if common.stem_of(script) != "smoke" {
			append(&benches, Bench{common.cat("lua ", common.stem_of(script)), 0, slice.clone([]string{script})})
		}
	}
	append(&benches, Bench{"speedtest1", 1, slice.clone([]string{"--size", "1", "--memdb", "--testset", "main"})})

	all := pipelines()
	only := os.args[1:]
	chosen: [dynamic]Pipeline
	for p in all {
		if len(only) == 0 || slice.contains(only, p.name) {
			append(&chosen, p)
		}
	}

	// the reference: clang -O1 on the census .ll
	ref_dir := common.path(base, "clang_O1")
	common.mkdir(ref_dir)
	ref_exes := build_clang(ref_dir, census_lua, census_sq, "-O1", false)
	ref_counts := make([]i64, len(benches))
	ref_out := make([]string, len(benches))
	for b, i in benches {
		r, n := common.qemu_count(ref_exes[b.exe], b.args)
		ref_counts[i], ref_out[i] = n, strip_times(r.stdout)
	}

	res := common.results_begin("ablate")
	for b, i in benches {
		common.result_i(&res, "insns", b.name, "clang -O1", ref_counts[i])
	}
	measured := make([]Measured, len(chosen))
	for p, pi in chosen {
		m := &measured[pi]
		m.be = make([]i64, len(benches))
		m.llrv = make([]i64, len(benches))
		dir := common.path(base, sanitize(p.name))
		common.mkdir(dir)
		// opt every file
		ok := true
		opt_ll: [2][dynamic]string
		for lls, k in ([2][]string{lua_ll, sq_ll}) {
			for ll in lls {
				out := common.path(dir, common.cat(common.stem_of(ll), ".ll"))
				cmd: [dynamic]string
				append(&cmd, opt, common.cat("-passes=", p.opt))
				if p.aa != "" {
					append(&cmd, common.cat("-aa-pipeline=", p.aa))
				}
				append(&cmd, "-S", ll, "-o", out)
				r := common.run(cmd[:])
				if !r.ok {
					fmt.eprintfln("ablate: %s: opt failed on %s: %s", p.name, ll, common.head(r.stderr, 2))
					ok = false
					break
				}
				m.ir_insts += ir_size(out)
				append(&opt_ll[k], out)
			}
		}
		if !ok {
			continue
		}
		run_all :: proc(exes: [2]string, benches: []Bench, ref_out: []string, counts: []i64, what, name: string) -> bool {
			good := true
			for b, i in benches {
				r, n := common.qemu_count(exes[b.exe], b.args)
				if strip_times(r.stdout) != ref_out[i] || n <= 0 {
					fmt.eprintfln("ablate: %s (%s): %s output differs from clang -O1", name, what, b.name)
					good = false
				}
				counts[i] = n
			}
			return good
		}
		// LLVM's backend, always
		m.ok = run_all(build_clang(dir, opt_ll[0][:], opt_ll[1][:], "-O1", true), benches[:], ref_out, m.be, "LLVM backend", p.name)
		// llrv, if it accepts every file
		m.llrv_ok = true
		objs: [2][dynamic]string
		outer: for k in 0 ..< 2 {
			for ll in opt_ll[k] {
				o := common.cat(ll[:len(ll) - 3], ".o")
				r := common.run({llrv, ll, common.cat("-passes=", common.env("ABLATE_LLRV_PASSES", "")), "-o", o})
				if !r.ok {
					m.reject = strings.trim_space(common.head(r.stderr, 1))
					m.llrv_ok = false
					break outer
				}
				append(&objs[k], o)
			}
		}
		if m.llrv_ok {
			exes: [2]string
			exes[0] = common.path(dir, "lua")
			common.link(exes[0], objs[0][:])
			exes[1] = common.path(dir, "speedtest1")
			common.link(exes[1], objs[1][:])
			m.llrv_ok = run_all(exes, benches[:], ref_out, m.llrv, "llrv", p.name)
		}
		for b, i in benches {
			common.result_i(&res, "insns", b.name, common.cat(p.name, " | LLVM backend"), m.be[i])
			if m.llrv_ok {
				common.result_i(&res, "insns", b.name, common.cat(p.name, " | llrv"), m.llrv[i])
			}
		}
		common.result(&res, "pipeline", p.name, "opt", p.opt)
		common.result(&res, "pipeline", p.name, "aa", p.aa)
		common.result(&res, "pipeline", p.name, "group", p.group)
		common.result(&res, "pipeline", p.name, "reject", m.reject)
		common.result_i(&res, "ir_insts", p.name, "", m.ir_insts)
		if !m.ok {
			common.result(&res, "fail", p.name, "", "outputs differ")
		}
		fmt.eprintfln("ablate: %s done%s", p.name, "" if m.llrv_ok else " (llrv: LLVM backend only)")
	}
	common.results_write(&res)

	// table: speed relative to clang -O1, gain over the group's base, per backend
	geo :: proc(counts, ref: []i64) -> f64 {
		s: f64
		for c, i in counts {
			s += math.ln(f64(ref[i]) / f64(c))
		}
		return math.exp(s / f64(len(counts)))
	}
	pc :: proc(r: f64) -> string { return fmt.tprintf("%.1f%%", 100 * r) }
	// the base pipelines' geomeans, by name, per backend (a short list: no map)
	Base :: struct { name: string, be, llrv: f64, llrv_ok: bool }
	bases: [dynamic]Base
	for p, pi in chosen {
		m := measured[pi]
		if m.ok && p.group == "base" {
			append(&bases, Base{p.name, geo(m.be, ref_counts), geo(m.llrv, ref_counts) if m.llrv_ok else 0, m.llrv_ok})
		}
	}
	fmt.println("pass study: executed instructions under qemu (a proxy); speed relative to clang -O1 = insns(-O1) / insns(x)")
	fmt.println("gain = points of the geomean over mem2reg for \"+pass\", over cleanup for \"cleanup +pass\", within the same backend")
	fmt.printf("%-28s %10s %8s %10s %8s %10s", "pipeline", "LLVM be", "gain", "llrv", "gain", "IR insts")
	for b in benches {
		fmt.printf(" %12s", b.name)
	}
	fmt.println("   (per benchmark: LLVM backend)")
	for p, pi in chosen {
		m := measured[pi]
		if !m.ok {
			fmt.printfln("%-28s FAILED (see messages above)", p.name)
			continue
		}
		ref_name := "mem2reg" if p.group == "single" else "cleanup" if p.group == "on cleanup" else "llrv default" if p.group == "on llrv" else ""
		g_be := geo(m.be, ref_counts)
		g_l := geo(m.llrv, ref_counts) if m.llrv_ok else 0
		gain_be, gain_l := "", ""
		for b in bases {
			if b.name == ref_name {
				gain_be = fmt.tprintf("%+.1f", 100 * (g_be - b.be))
				if m.llrv_ok && b.llrv_ok {
					gain_l = fmt.tprintf("%+.1f", 100 * (g_l - b.llrv))
				}
			}
		}
		fmt.printf("%-28s %10s %8s %10s %8s %10s", p.name, pc(g_be), gain_be, pc(g_l) if m.llrv_ok else "-", gain_l, fmt.tprint(m.ir_insts))
		for c, i in m.be {
			fmt.printf(" %12s", pc(f64(ref_counts[i]) / f64(c)))
		}
		fmt.println()
	}
	rejected: [dynamic]string
	for p, pi in chosen {
		if measured[pi].reject != "" {
			append(&rejected, fmt.tprintf("  %s: %s", p.name, measured[pi].reject[strings.last_index(measured[pi].reject, "error: ") + 7:] if strings.contains(measured[pi].reject, "error: ") else measured[pi].reject))
		}
	}
	if len(rejected) > 0 {
		fmt.println("\nllrv rejected the output of (first problem per pipeline):")
		for r in rejected {
			fmt.println(r)
		}
	}
}

// Lua and speedtest1 built by clang from .ll files; with no_ir_passes, the
// LLVM backend only (-O1 -Xclang -disable-llvm-passes).
build_clang :: proc(dir: string, lua_ll, sq_ll: []string, level: string, no_ir_passes: bool) -> [2]string {
	exes: [2]string
	for lls, k in ([2][]string{lua_ll, sq_ll}) {
		objs: [dynamic]string
		for ll in lls {
			o := common.path(dir, common.cat(common.stem_of(ll), "_clang.o"))
			cmd: [dynamic]string
			append(&cmd, common.clang())
			append(&cmd, ..common.CORPUS_FLAGS)
			append(&cmd, level)
			if no_ir_passes {
				append(&cmd, "-Xclang", "-disable-llvm-passes")
			}
			append(&cmd, "-c", ll, "-o", o)
			common.must(..cmd[:])
			append(&objs, o)
		}
		exes[k] = common.path(dir, "lua_clang" if k == 0 else "speedtest1_clang")
		common.link(exes[k], objs[:])
	}
	return exes
}

sanitize :: proc(name: string) -> string {
	sb := strings.builder_make()
	for c in transmute([]u8)name {
		ok := (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '-'
		strings.write_byte(&sb, c if ok else '_')
	}
	return strings.to_string(sb)
}

// speedtest1 prints timings; compare without them.
strip_times :: proc(s: string) -> string {
	sb := strings.builder_make()
	for line in strings.split_lines(s) {
		l := strings.trim_right_space(line)
		if strings.has_suffix(l, "s") {
			if i := strings.last_index_byte(l, ' '); i >= 0 {
				l = strings.trim_right_space(l[:i])
			}
		}
		strings.write_string(&sb, l)
		strings.write_byte(&sb, '\n')
	}
	return strings.to_string(sb)
}
