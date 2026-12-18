package main

// Runtime proxy: dynamic instruction counts under qemu (CLAUDE.md, section
// 7: "dynamic instruction counts can serve as a provisional, clearly
// labelled proxy, never as a performance result").
//
// Builds Lua (the census corpus) and SQLite speedtest1 five times from the
// same .ll files: with llrv (its default preset, so its own mem2reg),
// clang -O0, -O1 and -O2, and "LLVM backend": the files through
// `opt -passes=mem2reg`, then clang -O1 with its IR passes disabled, i.e.
// LLVM's code generator on the same starting point llrv's backend gets.
// Runs each benchmark under qemu with the instruction-count plugin, checks
// that all builds print the same output, and reports executed instructions
// and "speed relative to -O1" = insns(-O1) / insns(x), with the geomean.
// Raw counts and the .text size of each build go to
// build/results/insncount.tsv for tools/report.
//
// What the proxy ignores: instruction latencies, cache and memory effects,
// branch prediction. A load counts like an add, so code that keeps every
// value in memory looks better here than it will on the board.
//
// LLVM_PREPASS (an opt pipeline) still changes llrv's input, for tests of
// the backend on other input; the LLVM backend build always uses mem2reg.
//
// Usage: insncount [benchmark...]   (default: all; run through `make bench-insns`)
// Env:   LLRV (default build/llrv), LLRV_FLAGS, LLVM_PREPASS, CLANG

import "core:fmt"
import "core:math"
import "core:os"
import "core:slice"
import "core:strings"

import "../common"

Variant :: enum {
	Llrv,
	Clang_O0,
	Clang_O1,
	Clang_O2,
	Llvm_Backend, // opt -passes=mem2reg, then clang -O1 without IR passes
}

VARIANT_NAMES := [Variant]string{.Llrv = "llrv", .Clang_O0 = "clang -O0", .Clang_O1 = "clang -O1", .Clang_O2 = "clang -O2", .Llvm_Backend = "LLVM backend"}

Bench :: struct {
	name: string,
	exe:  int, // 0 = lua, 1 = speedtest1
	args: []string,
}

main :: proc() {
	llrv := common.env("LLRV", common.repo("build", "llrv"))
	corpus := common.repo("census", "work", "out")
	if !os.is_dir(corpus) {
		common.die("insncount: no census corpus at %s", corpus)
	}
	out := common.repo("build", "insncount")
	exes: [Variant][2]string
	variants := []Variant{.Llrv, .Clang_O0, .Clang_O1, .Clang_O2, .Llvm_Backend}
	be_input := common.repo("build", "insncount", "be_input")
	common.mkdir(be_input)
	res := common.results_begin("insncount")

	for v in variants {
		dir := common.path(out, fmt.aprintf("%v", v))
		common.mkdir(dir)
		compile :: proc(v: Variant, llrv, ll, o, be_input: string) {
			if v == .Llrv {
				r := common.run(common.llrv_cmd(llrv, ll, o))
				if !r.ok {
					common.die("insncount: llrv failed on %s:\n%s", ll, common.head(r.stderr, 5))
				}
				return
			}
			cmd: [dynamic]string
			append(&cmd, common.clang())
			append(&cmd, ..common.CORPUS_FLAGS)
			if v == .Llvm_Backend {
				pre := common.path(be_input, common.cat(common.stem_of(ll), ".ll"))
				common.must(common.env("OPT", "opt"), "-passes=mem2reg", "-S", ll, "-o", pre)
				append(&cmd, "-O1", "-Xclang", "-disable-llvm-passes", "-c", pre, "-o", o)
			} else {
				opt := "-O0" if v == .Clang_O0 else "-O2" if v == .Clang_O2 else "-O1"
				append(&cmd, opt, "-c", ll, "-o", o)
			}
			common.must(..cmd[:])
		}
		lua_objs: [dynamic]string
		for ll in common.find_files(common.path(corpus, "lua", "ll"), ".ll") {
			o := common.path(dir, common.cat(common.stem_of(ll), ".o"))
			compile(v, llrv, ll, o, be_input)
			append(&lua_objs, o)
		}
		text: i64
		for o in lua_objs {
			text += common.elf_text_bytes(o)
		}
		common.result_i(&res, "text_bytes", "lua", VARIANT_NAMES[v], text)
		exes[v][0] = common.path(dir, "lua")
		common.link(exes[v][0], lua_objs[:])
		sq: [2]string
		for name, k in ([]string{"sqlite3", "speedtest1"}) {
			sq[k] = common.path(dir, common.cat(name, ".o"))
			compile(v, llrv, common.path(corpus, "sqlite", "ll", common.cat(name, ".ll")), sq[k], be_input)
		}
		common.result_i(&res, "text_bytes", "sqlite", VARIANT_NAMES[v], common.elf_text_bytes(sq[0]) + common.elf_text_bytes(sq[1]))
		exes[v][1] = common.path(dir, "speedtest1")
		common.link(exes[v][1], sq[:])
	}

	benches: [dynamic]Bench
	for script in common.find_files(common.repo("tests", "lua"), ".lua") {
		if common.stem_of(script) == "smoke" {
			continue // a correctness test, not a benchmark
		}
		append(&benches, Bench{common.cat("lua ", common.stem_of(script)), 0, slice.clone([]string{script})})
	}
	append(&benches, Bench{"speedtest1", 1, {"--size", "1", "--memdb", "--testset", "main"}})

	only := os.args[1:]
	fmt.println("dynamic instruction counts under qemu: a PROXY, not a performance measurement")
	fmt.printfln("%-16s %15s %15s %15s %15s %10s %10s %10s %15s %10s %10s", "benchmark", "clang -O1", "clang -O0", "clang -O2", "llrv", "-O0 vs O1", "-O2 vs O1", "llrv vs O1",
		"LLVM backend", "be vs O1", "llrv vs be")
	log_o0, log_o2, log_llrv, log_be, log_lb: f64
	n := 0
	fail := false
	for b in benches {
		if len(only) > 0 && !slice.contains(only, b.name) && !slice.contains(only, strings.trim_prefix(b.name, "lua ")) {
			continue
		}
		counts: [Variant]i64
		outs: [Variant]common.Result
		for v in variants {
			outs[v], counts[v] = common.qemu_count(exes[v][b.exe], b.args)
		}
		same := true
		for v in variants {
			if strip_times(outs[v].stdout) != strip_times(outs[.Clang_O1].stdout) || outs[v].code != outs[.Clang_O1].code || counts[v] <= 0 {
				same = false
			}
		}
		if !same {
			fmt.printfln("%-16s FAIL: outputs differ between builds or no count (%v)", b.name, counts)
			common.result(&res, "fail", b.name, "", "outputs differ")
			fail = true
			continue
		}
		for v in variants {
			common.result_i(&res, "insns", b.name, VARIANT_NAMES[v], counts[v])
		}
		r0 := f64(counts[.Clang_O1]) / f64(counts[.Clang_O0])
		r2 := f64(counts[.Clang_O1]) / f64(counts[.Clang_O2])
		rl := f64(counts[.Clang_O1]) / f64(counts[.Llrv])
		fmt.printf("%-16s %15s %15s %15s %15s %10s %10s %10s", b.name, group(counts[.Clang_O1]), group(counts[.Clang_O0]), group(counts[.Clang_O2]),
			group(counts[.Llrv]), pct(r0), pct(r2), pct(rl))
		log_o0 += math.ln(r0)
		log_o2 += math.ln(r2)
		log_llrv += math.ln(rl)
		rb := f64(counts[.Clang_O1]) / f64(counts[.Llvm_Backend])
		rlb := f64(counts[.Llvm_Backend]) / f64(counts[.Llrv])
		fmt.printfln(" %15s %10s %10s", group(counts[.Llvm_Backend]), pct(rb), pct(rlb))
		log_be += math.ln(rb)
		log_lb += math.ln(rlb)
		n += 1
	}
	if n > 0 {
		fmt.printfln("%-16s %15s %15s %15s %15s %10s %10s %10s %15s %10s %10s", "geomean", "", "", "", "", pct(math.exp(log_o0 / f64(n))), pct(math.exp(log_o2 / f64(n))), pct(math.exp(log_llrv / f64(n))),
			"", pct(math.exp(log_be / f64(n))), pct(math.exp(log_lb / f64(n))))
	}
	fmt.println("(\"vs O1\" = insns(clang -O1) / insns(x): 100% means as few instructions as -O1)")
	fmt.println("(\"LLVM backend\" = opt -passes=mem2reg, then clang -O1 without IR passes; \"llrv vs be\" = insns(LLVM backend) / insns(llrv))")
	common.results_write(&res)
	os.exit(1 if fail else 0)
}

// 1234567 -> "1,234,567"
group :: proc(v: i64) -> string {
	s := fmt.tprint(v)
	sb := strings.builder_make(context.temp_allocator)
	for c, i in transmute([]u8)s {
		if i > 0 && (len(s) - i) % 3 == 0 {
			strings.write_byte(&sb, ',')
		}
		strings.write_byte(&sb, c)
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
				l = strings.trim_right_space(l[:i]) // the padding depends on the timing's width
			}
		}
		strings.write_string(&sb, l)
		strings.write_byte(&sb, '\n')
	}
	return strings.to_string(sb)
}

pct :: proc(r: f64) -> string {
	return fmt.tprintf("%.1f%%", 100 * r)
}
