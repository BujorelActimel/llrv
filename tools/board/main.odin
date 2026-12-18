package main

// Runtime on a real RISC-V board (CLAUDE.md, section 6), over SSH. Never
// compiles there: copies the builds left by `LLVM_PREPASS=mem2reg make
// bench-insns` (build/insncount/: clang -O0/-O1/-O2, llrv, LLVM's backend
// alone) and the Lua scripts, then runs every benchmark RUNS times per
// build, interleaved (run 1 of every build, then run 2, ...) so drift in
// clock speed or temperature hits all builds alike. Wall time per run is
// taken on the board (date +%s%N around the process); reported: the
// minimum and the median, and speed relative to clang -O1 =
// time(-O1) / time(x) from the minima, with the geomean. Outputs are
// checked against clang -O1's (speedtest1's timings stripped).
//
// The binaries are static RV64IMD + musl: they run on any RV64GC Linux.
// Pinned to one core with taskset when the board has it.
//
// Sizes: the benchmark inputs of the qemu tools finish in a fraction of a
// second on real hardware, too short to time; here each runs about 5-20x
// longer (fib(30), mandel 400, sieve 2,000,000, strings 200,000, bintree
// depth 14, speedtest1 --size 10). BOARD_SCALE=1 uses the qemu sizes.
// The load average is printed around every benchmark: on a shared board,
// other users' work shows up there.
//
// Placement samples: with BOARD_SEEDS="1 2 3", llrv's Lua and speedtest1
// are also built once per seed with `-pad-seed=<s>` (0-15 nops before each
// function: the same code at other addresses; same LLRV_FLAGS and
// LLVM_PREPASS as bench-insns), run as extra builds, and summarized as
// llrv's speed relative to clang -O1 over all placements (min / median /
// max). A change smaller than that spread is not visible in one run.
//
// Usage: board [benchmark...]   (default: all; run through `make bench-board`)
// Env:   BOARD (required, ssh destination such as user@host),
//        BOARD_DIR (default llrv-bench, relative to the remote home),
//        RUNS (default 5), BOARD_CORE (default 1), BOARD_PORT (default 22),
//        BOARD_SCALE (default board; 1 = the qemu sizes), SSH (default ssh), SCP (default scp),
//        BOARD_SEEDS (placement samples, e.g. "1 2 3"; default none)

import "core:fmt"
import "core:math"
import "core:os"
import "core:slice"
import "core:strconv"
import "core:strings"

import "../common"

Build :: struct {
	name: string,
	dir:  string, // local directory in build/insncount
	tag:  string, // remote subdirectory
}

Bench :: struct {
	name: string,
	exe:  string,
	args: []string, // remote paths
}

main :: proc() {
	board := common.env("BOARD", "")
	if board == "" {
		common.die("board: set BOARD to the ssh destination, e.g. BOARD=user@host make bench-board")
	}
	rdir := common.env("BOARD_DIR", "llrv-bench")
	runs, ok := strconv.parse_int(common.env("RUNS", "5"))
	if !ok || runs < 1 {
		common.die("board: RUNS must be a positive integer")
	}
	core := common.env("BOARD_CORE", "1")
	ssh := common.env("SSH", "ssh")
	scp := common.env("SCP", "scp")
	port := common.env("BOARD_PORT", "22")
	small := common.env("BOARD_SCALE", "") == "1"

	base := common.repo("build", "insncount")
	builds: [dynamic]Build
	for b in ([]Build{
		{"clang -O0", "Clang_O0", "o0"}, {"clang -O1", "Clang_O1", "o1"}, {"clang -O2", "Clang_O2", "o2"},
		{"llrv", "Llrv", "llrv"}, {"LLVM backend", "Llvm_Backend", "be"},
	}) {
		d := common.path(base, b.dir)
		if common.exists_file(common.path(d, "lua")) && common.exists_file(common.path(d, "speedtest1")) {
			append(&builds, Build{b.name, d, b.tag})
		}
	}
	if len(builds) < 2 || builds[1].name != "clang -O1" {
		common.die("board: no builds in %s (run `LLVM_PREPASS=mem2reg make bench-insns` first)", base)
	}
	seeds := strings.fields(common.env("BOARD_SEEDS", ""))
	for seed in seeds {
		append(&builds, build_padded(base, seed))
	}
	benches: [dynamic]Bench
	scripts: [dynamic]string
	for s in common.find_files(common.repo("tests", "lua"), ".lua") {
		if common.stem_of(s) == "smoke" {
			continue
		}
		append(&scripts, s)
		stem := common.stem_of(s)
		args: [dynamic]string
		append(&args, common.cat("../lua/", stem, ".lua"))
		if !small {
			size := lua_board_size(stem)
			if size != "" {
				append(&args, size)
			}
		}
		append(&benches, Bench{common.cat("lua ", stem), "lua", args[:]})
	}
	append(&benches, Bench{"speedtest1", "speedtest1", slice.clone([]string{"--size", "1" if small else "10", "--memdb", "--testset", "main"})})
	if only := os.args[1:]; len(only) > 0 {
		k := 0
		for b in benches {
			if slice.contains(only, b.name) || slice.contains(only, strings.trim_prefix(b.name, "lua ")) {
				benches[k] = b
				k += 1
			}
		}
		resize(&benches, k)
	}

	// copy
	remote :: proc(ssh, port, board, cmd: string) -> string {
		return common.must(ssh, "-p", port, board, cmd)
	}
	mk := strings.builder_make()
	fmt.sbprintf(&mk, "mkdir -p %s/lua", rdir)
	for b in builds {
		fmt.sbprintf(&mk, " %s/%s", rdir, b.tag)
	}
	remote(ssh, port, board, strings.to_string(mk))
	for b in builds {
		common.must(scp, "-q", "-P", port, common.path(b.dir, "lua"), common.path(b.dir, "speedtest1"), fmt.tprintf("%s:%s/%s/", board, rdir, b.tag))
	}
	cmd: [dynamic]string
	append(&cmd, scp, "-q", "-P", port)
	append(&cmd, ..scripts[:])
	append(&cmd, fmt.tprintf("%s:%s/lua/", board, rdir))
	common.must(..cmd[:])
	info := remote(ssh, port, board, "uname -srm; (grep -m1 -E 'isa|uarch' /proc/cpuinfo; grep -m1 -i 'model name' /proc/cpuinfo; grep -m1 -E 'uarch' /proc/cpuinfo) 2>/dev/null; nproc; cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_cur_freq 2>/dev/null")
	fmt.printfln("board %s:\n%s", board, strings.trim_space(info))
	out := common.results_begin("board")
	common.result(&out, "config", "board", "", board)
	common.result(&out, "config", "info", "", strings.join(strings.split_lines(strings.trim_space(info)), " | "))
	common.result_i(&out, "config", "runs", "", i64(runs))
	common.result(&out, "config", "seeds", "", strings.join(seeds[:], " "))
	fmt.printfln("wall time on the board, %d interleaved runs per build; ms (min / median); speed relative to clang -O1 from the minima\n", runs)

	fmt.printf("%-16s", "benchmark")
	for b in builds {
		fmt.printf(" %20s", b.name)
	}
	fmt.println()
	logs := make([]f64, len(builds))
	rows: [dynamic][]f64 // per benchmark that passed: speed of each build vs clang -O1
	row_names: [dynamic]string
	fail := false
	n := 0
	for bench in benches {
		// one ssh session per benchmark: outputs once, then the timed runs
		sb := strings.builder_make()
		args := strings.join(bench.args, " ")
		fmt.sbprintf(&sb, "cd %s && P=''; command -v taskset >/dev/null && P='taskset -c %s'; echo \"load $(cut -d' ' -f1 /proc/loadavg)\"; ", rdir, core)
		for b in builds {
			fmt.sbprintf(&sb, "(cd %s && $P ./%s %s > ../out_%s.txt 2>&1; echo \"exit %s $?\"); ", b.tag, bench.exe, args, b.tag, b.tag)
		}
		fmt.sbprintf(&sb, "for i in $(seq %d); do ", runs)
		for b in builds {
			fmt.sbprintf(&sb, "cd %s; s=$(date +%%s%%N); $P ./%s %s > /dev/null 2>&1; e=$(date +%%s%%N); cd ..; echo \"t %s $((e - s))\"; ", b.tag, bench.exe, args, b.tag)
		}
		strings.write_string(&sb, "done; echo \"load $(cut -d' ' -f1 /proc/loadavg)\"; ")
		for b in builds {
			fmt.sbprintf(&sb, "echo '=== %s'; cat out_%s.txt; ", b.tag, b.tag)
		}
		text := remote(ssh, port, board, strings.to_string(sb))

		times := make([][dynamic]f64, len(builds))
		codes := make([]string, len(builds))
		outs := make([]strings.Builder, len(builds))
		cur := -1
		loads: [dynamic]string
		tag_index :: proc(builds: []Build, tag: string) -> int {
			for b, i in builds {
				if b.tag == tag {
					return i
				}
			}
			return -1
		}
		for line in strings.split_lines(text) {
			if strings.has_prefix(line, "=== ") {
				cur = tag_index(builds[:], line[4:])
				outs[cur] = strings.builder_make()
				continue
			}
			if cur >= 0 {
				strings.write_string(&outs[cur], line)
				strings.write_byte(&outs[cur], '\n')
				continue
			}
			f := strings.fields(line)
			if len(f) == 2 && f[0] == "load" {
				append(&loads, f[1])
			}
			if len(f) == 3 && f[0] == "t" {
				if i := tag_index(builds[:], f[1]); i >= 0 {
					ns, _ := strconv.parse_f64(f[2])
					append(&times[i], ns / 1e6)
				}
			} else if len(f) == 3 && f[0] == "exit" {
				if i := tag_index(builds[:], f[1]); i >= 0 {
					codes[i] = f[2]
				}
			}
		}
		ref := strip_times(strings.to_string(outs[1]))
		same := true
		for _, i in builds {
			if len(times[i]) != runs || codes[i] != codes[1] || strip_times(strings.to_string(outs[i])) != ref {
				same = false
			}
		}
		if !same {
			fmt.printfln("%-16s FAIL: outputs or exit codes differ between builds, or runs missing", bench.name)
			fail = true
			continue
		}
		fmt.printf("%-16s", bench.name)
		o1 := slice.min(times[1][:])
		row := make([]f64, len(builds))
		for _, i in builds {
			slice.sort(times[i][:])
			lo := times[i][0]
			med := times[i][len(times[i]) / 2]
			r := o1 / lo
			row[i] = r
			logs[i] += math.ln(r)
			fmt.printf(" %20s", fmt.tprintf("%.0f/%.0f %.1f%%", lo, med, 100 * r))
		}
		busy := false
		for l in loads {
			v, _ := strconv.parse_f64(l)
			busy ||= v > 0.5
		}
		fmt.printfln("   load %s%s", strings.join(loads[:], " -> "), " (busy: others are using the board)" if busy else "")
		n += 1
		append(&rows, row)
		append(&row_names, bench.name)
		for b, i in builds {
			common.result_f(&out, "ms_min", bench.name, b.name, times[i][0])
			common.result_f(&out, "ms_median", bench.name, b.name, times[i][len(times[i]) / 2])
		}
		common.result(&out, "load", bench.name, "", strings.join(loads[:], " -> "))
	}
	if n > 0 {
		fmt.printf("%-16s", "geomean")
		for _, i in builds {
			fmt.printf(" %20s", fmt.tprintf("%.1f%%", 100 * math.exp(logs[i] / f64(n))))
		}
		fmt.println()
	}
	// llrv over placements: the unpadded build and every padded one
	placed: [dynamic]int
	for b, i in builds {
		if b.tag == "llrv" || strings.has_prefix(b.tag, "p") {
			append(&placed, i)
		}
	}
	if n > 0 && len(placed) > 1 {
		spread :: proc(vals: []f64) -> string {
			slice.sort(vals)
			return fmt.tprintf("%.1f / %.1f / %.1f%%  (spread %.1f points)",
				100 * vals[0], 100 * vals[len(vals) / 2], 100 * vals[len(vals) - 1], 100 * (vals[len(vals) - 1] - vals[0]))
		}
		fmt.printfln("\nllrv over %d placements, speed relative to clang -O1, min / median / max:", len(placed))
		vals := make([]f64, len(placed))
		for row, k in rows {
			for i, j in placed {
				vals[j] = row[i]
			}
			fmt.printfln("%-16s %s", row_names[k], spread(vals))
		}
		for i, j in placed {
			vals[j] = math.exp(logs[i] / f64(n))
		}
		fmt.printfln("%-16s %s", "geomean", spread(vals))
	}
	if fail {
		common.result(&out, "fail", "outputs", "", "outputs differ or runs missing")
	}
	common.results_write(&out)
	os.exit(1 if fail else 0)
}

// llrv's Lua and speedtest1 with -pad-seed=seed, in base/Llrv_pad<seed>.
build_padded :: proc(base, seed: string) -> Build {
	if _, ok := strconv.parse_u64(seed); !ok || seed == "0" {
		common.die("board: BOARD_SEEDS must be nonzero numbers, got '%s'", seed)
	}
	llrv := common.env("LLRV", common.repo("build", "llrv"))
	corpus := common.repo("census", "work", "out")
	dir := common.path(base, common.cat("Llrv_pad", seed))
	common.mkdir(dir)
	compile :: proc(llrv, ll, o, seed: string) {
		cmd: [dynamic]string
		append(&cmd, ..common.llrv_cmd(llrv, ll, o))
		append(&cmd, common.cat("-pad-seed=", seed))
		r := common.run(cmd[:])
		if !r.ok {
			common.die("board: llrv failed on %s:\n%s", ll, common.head(r.stderr, 5))
		}
	}
	objs: [dynamic]string
	for ll in common.find_files(common.path(corpus, "lua", "ll"), ".ll") {
		o := common.path(dir, common.cat(common.stem_of(ll), ".o"))
		compile(llrv, ll, o, seed)
		append(&objs, o)
	}
	common.link(common.path(dir, "lua"), objs[:])
	sq: [2]string
	for name, k in ([]string{"sqlite3", "speedtest1"}) {
		sq[k] = common.path(dir, common.cat(name, ".o"))
		compile(llrv, common.path(corpus, "sqlite", "ll", common.cat(name, ".ll")), sq[k], seed)
	}
	common.link(common.path(dir, "speedtest1"), sq[:])
	return Build{common.cat("llrv pad ", seed), dir, common.cat("p", seed)}
}

// Lua benchmark sizes for board runs (the scripts' first argument).
lua_board_size :: proc(stem: string) -> string {
	switch stem {
	case "fib":     return "30"
	case "mandel":  return "400"
	case "sieve":   return "2000000"
	case "strings": return "200000"
	case "bintree": return "14"
	}
	return ""
}

// speedtest1 prints timings; compare without them (as insncount does).
// Trailing blank lines are dropped: the last build's output in the ssh text
// ends with the text's final newline, which the others do not have.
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
	return strings.trim_right_space(strings.to_string(sb))
}
