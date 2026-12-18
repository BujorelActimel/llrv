package main

// Estimated cycles on the board's core: the executed blocks of every build
// (block counts from qemu, tests/qemu/tbprof.c) timed by llvm-mca with
// LLVM's scheduling model of the board's core (default the SiFive U74 of the
// VisionFive 2).
//
//   cycles(build) = sum over executed blocks of executions * cycles(block)
//
// cycles(block) comes from llvm-mca in two ways, which bracket the truth:
//   - overlapped: the block repeated 100 times, cycles per repetition
//     (steady state: the next block's work overlaps this block's latency);
//   - isolated: the block once from an empty pipeline (no overlap at all).
// What the model ignores: caches and memory latency beyond L1 hits, branch
// prediction and its penalties (a taken branch costs nothing), stalls
// carried across block boundaries, and anything the X60 model gets wrong
// (it is built from the C908 documentation, scalar only). Calls are not
// modelled by llvm-mca at all; it assumes a latency of 100 cycles unless
// told otherwise, which would punish every build that inlines less. Here a
// call costs MCA_CALL_LATENCY cycles (default 3: a jump with a return
// address stack on an in-order core). An ESTIMATE, not a measurement; the
// board decides.
//
// Raw numbers go to build/results/cycles_<MCA_CPU>.tsv for tools/report.
//
// Input: the builds left by `make bench-insns` in
// build/insncount/ (clang -O0/-O1/-O2, llrv, LLVM's backend alone).
//
// Usage: cycles [benchmark...]   (default: all; run through `make bench-cycles`)
// Env:   MCA_CPU (default sifive-u74, the VisionFive 2; spacemit-x60 for the BPI-F3), MCA_CALL_LATENCY (default 3),
//        LLVM_MCA (default llvm-mca)

import "core:fmt"
import "core:math"
import "core:os"
import "core:slice"
import "core:strconv"
import "core:strings"

import "../common"

Build :: struct {
	name: string,
	dir:  string,
}

Bench :: struct {
	name: string,
	exe:  string, // file name in the build directory
	args: []string,
}

Block :: struct {
	pc, insns, count: u64,
}

Key :: struct {
	pc, insns: u64,
}

Timing :: struct {
	overlapped, isolated: f64, // cycles per execution
}

Result :: struct {
	insns:      u64,
	overlapped: f64,
	isolated:   f64,
}

main :: proc() {
	cpu := common.env("MCA_CPU", "sifive-u74")
	base := common.repo("build", "insncount")
	all_builds := []Build{
		{"clang -O0", common.path(base, "Clang_O0")},
		{"clang -O1", common.path(base, "Clang_O1")},
		{"clang -O2", common.path(base, "Clang_O2")},
		{"llrv", common.path(base, "Llrv")},
		{"LLVM backend", common.path(base, "Llvm_Backend")},
	}
	builds: [dynamic]Build
	for b in all_builds {
		if common.exists_file(common.path(b.dir, "lua")) && common.exists_file(common.path(b.dir, "speedtest1")) {
			append(&builds, b)
		}
	}
	if len(builds) < 2 || builds[1].name != "clang -O1" {
		common.die("cycles: no builds in %s (run `make bench-insns` first)", base)
	}
	benches: [dynamic]Bench
	for s in ([]string{"bintree", "fib", "mandel", "sieve", "strings"}) {
		append(&benches, Bench{common.cat("lua ", s), "lua", slice.clone([]string{common.repo("tests", "lua", common.cat(s, ".lua"))})})
	}
	append(&benches, Bench{"speedtest1", "speedtest1", slice.clone([]string{"--size", "1", "--memdb", "--testset", "main"})})
	only := os.args[1:]
	if len(only) > 0 {
		k := 0
		for b in benches {
			if slice.contains(only, b.name) || slice.contains(only, strings.trim_prefix(b.name, "lua ")) {
				benches[k] = b
				k += 1
			}
		}
		resize(&benches, k)
	}
	out := common.repo("build", "cycles")
	common.mkdir(out)

	results := make([][]Result, len(benches))
	for &r in results {
		r = make([]Result, len(builds))
	}
	for b, bi in builds {
		// profiles of every benchmark of this build
		profiles := make([][]Block, len(benches))
		index_of := make(map[Key]int)
		keys: [dynamic]Key
		for bench, k in benches {
			exe := common.path(b.dir, bench.exe)
			file := common.path(out, fmt.aprintf("%s_%d.txt", strings.trim_prefix(bench.name, "lua "), bi))
			r := common.qemu_profile(exe, bench.args, file)
			if !r.ok {
				common.die("cycles: %s %s failed:\n%s", b.name, bench.name, common.head(r.stderr, 5))
			}
			profiles[k] = load_profile(file)
			for blk in profiles[k] {
				key := Key{blk.pc, blk.insns}
				if key not_in index_of {
					index_of[key] = len(keys)
					append(&keys, key)
				}
			}
		}
		// every executed block as one llvm-mca code region, both ways
		code := disassemble(common.path(b.dir, "lua"))
		code_sq := disassemble(common.path(b.dir, "speedtest1"))
		times := make([]Timing, len(keys))
		for exe_code, which in ([2]Code{code, code_sq}) {
			// regions of the benchmarks that run this executable
			sel: [dynamic]int
			seen := make([]bool, len(keys))
			for bench, k in benches {
				if (bench.exe == "lua") != (which == 0) {
					continue
				}
				for blk in profiles[k] {
					i := index_of[Key{blk.pc, blk.insns}]
					if !seen[i] {
						seen[i] = true
						append(&sel, i)
					}
				}
			}
			if len(sel) == 0 {
				continue
			}
			src := mca_source(exe_code, keys[:], sel[:])
			file := common.path(out, fmt.aprintf("%d_%d.s", bi, which))
			common.write_text(file, src)
			over := run_mca(file, cpu, 100, len(sel))
			iso := run_mca(file, cpu, 1, len(sel))
			for i, j in sel {
				times[i] = Timing{over[j], iso[j]}
			}
		}
		for bench, k in benches {
			res := &results[k][bi]
			for blk in profiles[k] {
				t := times[index_of[Key{blk.pc, blk.insns}]]
				res.insns += blk.insns * blk.count
				res.overlapped += f64(blk.count) * t.overlapped
				res.isolated += f64(blk.count) * t.isolated
			}
			_ = bench
		}
		fmt.eprintfln("cycles: %s done (%d distinct blocks)", b.name, len(keys))
	}

	fmt.printfln("estimated cycles on %s (llvm-mca model x qemu block counts, call latency %s): an ESTIMATE, not a measurement",
		cpu, common.env("MCA_CALL_LATENCY", "3"))
	for view in 0 ..< 2 {
		fmt.printfln("\n%s: speed relative to clang -O1 = cycles(-O1) / cycles(x)", "overlapped blocks (steady state)" if view == 0 else "isolated blocks (no overlap)")
		fmt.printf("%-16s", "benchmark")
		for b in builds {
			fmt.printf(" %15s", b.name)
		}
		fmt.println()
		logs := make([]f64, len(builds))
		for bench, k in benches {
			fmt.printf("%-16s", bench.name)
			o1 := cyc(results[k][1], view)
			for _, bi in builds {
				r := o1 / cyc(results[k][bi], view)
				logs[bi] += math.ln(r)
				fmt.printf(" %15s", fmt.tprintf("%.1f%%", 100 * r))
			}
			fmt.println()
		}
		fmt.printf("%-16s", "geomean")
		for _, bi in builds {
			fmt.printf(" %15s", fmt.tprintf("%.1f%%", 100 * math.exp(logs[bi] / f64(len(benches)))))
		}
		fmt.println()
	}
	rout := common.results_begin(common.cat("cycles_", cpu))
	common.result(&rout, "config", "cpu", "", cpu)
	common.result(&rout, "config", "call_latency", "", common.env("MCA_CALL_LATENCY", "3"))
	for bench, k in benches {
		for b, bi in builds {
			r := results[k][bi]
			common.result_f(&rout, "cycles_overlapped", bench.name, b.name, r.overlapped)
			common.result_f(&rout, "cycles_isolated", bench.name, b.name, r.isolated)
			common.result_i(&rout, "insns", bench.name, b.name, i64(r.insns))
		}
	}
	common.results_write(&rout)
	fmt.println("\nabsolute numbers (millions): instructions / overlapped cycles / isolated cycles, and IPC (overlapped)")
	for bench, k in benches {
		fmt.printf("%-16s", bench.name)
		for _, bi in builds {
			r := results[k][bi]
			fmt.printf("  %s: %.1f / %.1f / %.1f ipc %.2f", builds[bi].name, f64(r.insns) / 1e6, r.overlapped / 1e6, r.isolated / 1e6, f64(r.insns) / r.overlapped)
		}
		fmt.println()
	}
}

cyc :: proc(r: Result, view: int) -> f64 {
	return r.overlapped if view == 0 else r.isolated
}

load_profile :: proc(file: string) -> []Block {
	blocks: [dynamic]Block
	for line in strings.split_lines(common.read_text(file)) {
		f := strings.fields(line)
		if len(f) != 3 {
			continue
		}
		pc, _ := strconv.parse_u64(f[0], 16)
		n, _ := strconv.parse_u64(f[1])
		c, _ := strconv.parse_u64(f[2])
		append(&blocks, Block{pc, n, c})
	}
	return blocks[:]
}

// The executable's instructions in address order, as text that llvm-mc
// parses: symbol comments dropped, branch and jump targets replaced by 0
// (llvm-mca does not follow them). The libc objects are RV64GC, so
// instructions are 2 or 4 bytes; compressed ones print as their full form.
Code :: struct {
	text:  [dynamic]string,
	index: map[u64]int, // address -> position in text
}

disassemble :: proc(exe: string) -> Code {
	code: Code
	code.index = make(map[u64]int)
	text := common.must(common.llvm_objdump(), "-d", "--no-show-raw-insn", exe)
	for line in strings.split_lines(text) {
		colon := strings.index_byte(line, ':')
		if colon < 0 {
			continue
		}
		addr, ok := strconv.parse_u64(strings.trim_space(line[:colon]), 16)
		if !ok {
			continue
		}
		inst := strings.trim_space(line[colon + 1:])
		if lt := strings.index_byte(inst, '<'); lt >= 0 {
			inst = strings.trim_space(inst[:lt])
		}
		if inst == "" {
			continue
		}
		f := strings.fields(inst)
		op := f[0]
		if op == "j" || op == "jal" || (op[0] == 'b' && op != "bset" && op != "bclr") {
			// the target is the last operand
			if c := strings.last_index_byte(inst, ','); c >= 0 {
				inst = common.cat(inst[:c], ", 0")
			} else {
				inst = common.cat(op, " 0")
			}
		}
		code.index[addr] = len(code.text)
		append(&code.text, strings.clone(inst))
	}
	return code
}

// One code region per selected block: its `insns` instructions from pc.
mca_source :: proc(code: Code, keys: []Key, sel: []int) -> string {
	sb := strings.builder_make()
	for i, j in sel {
		k := keys[i]
		fmt.sbprintf(&sb, "# LLVM-MCA-BEGIN r%d\n", j)
		first, ok := code.index[k.pc]
		if !ok || first + int(k.insns) > len(code.text) {
			common.die("cycles: no instructions for block %x (%d instructions)", k.pc, k.insns)
		}
		for inst in code.text[first:][:k.insns] {
			strings.write_string(&sb, inst)
			strings.write_byte(&sb, '\n')
		}
		strings.write_string(&sb, "# LLVM-MCA-END\n")
	}
	return strings.to_string(sb)
}

// Cycles per iteration of every region, in order.
run_mca :: proc(file, cpu: string, iterations: int, n: int) -> []f64 {
	mca := common.env("LLVM_MCA", "llvm-mca")
	text := common.must(mca, "-mtriple=riscv64", fmt.tprintf("-mcpu=%s", cpu), fmt.tprintf("-iterations=%d", iterations),
		fmt.tprintf("-call-latency=%s", common.env("MCA_CALL_LATENCY", "3")),
		"-skip-unsupported-instructions=any", "--instruction-info=false", "--resource-pressure=false", file)
	res := make([dynamic]f64, 0, n)
	for line in strings.split_lines(text) {
		if strings.has_prefix(line, "Total Cycles:") {
			v, _ := strconv.parse_f64(strings.trim_space(line[len("Total Cycles:"):]))
			append(&res, v / f64(iterations))
		}
	}
	if len(res) != n {
		common.die("cycles: llvm-mca reported %d regions for %d blocks (%s)", len(res), n, file)
	}
	return res[:]
}
