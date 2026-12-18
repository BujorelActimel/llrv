package main

// IR gap report (CLAUDE.md, 4.3, "pass-level comparison against LLVM"):
// llrv's IR after its pipeline against LLVM's after the matching opt
// pipeline, on the same census .ll. For each pass we write, the to-do list:
// where our IR stays larger than LLVM's.
//
// For every file: `llrv x.ll -passes=<IRGAP_LLRV> --emit-ll` and
// `opt -passes=<IRGAP_OPT> -S x.ll`. Both outputs are read as text (opt's
// output can hold constructs llrv's parser rejects), per function: the
// instructions by opcode, blocks, phis, loads, stores, calls. Reported:
// totals per opcode (ours, LLVM's, difference), and the functions with the
// largest gap, with the opcodes that make it. Calls of llvm.lifetime.* and
// llvm.expect.* are not counted (markers that llrv's parser drops). IR size is a proxy (CLAUDE.md:
// confirm every "gap closed" with a runtime measurement).
//
// Usage: irgap [file-stem...]   (default: all corpus files; `make irgap`)
// Env:   IRGAP_LLRV (llrv pipeline, default "default"),
//        IRGAP_OPT (opt pipeline, default "mem2reg"), IRGAP_TOP (default 25),
//        LLRV (default build/llrv), OPT (default opt)

import "core:fmt"
import "core:os"
import "core:slice"
import "core:strconv"
import "core:strings"

import "../common"

// Opcodes counted; anything else is "other". Indexed by position.
OPCODES := []string{
	"load", "store", "getelementptr", "call", "phi", "br", "switch", "ret", "unreachable",
	"icmp", "fcmp", "select", "add", "sub", "mul", "sdiv", "udiv", "srem", "urem",
	"and", "or", "xor", "shl", "lshr", "ashr", "zext", "sext", "trunc",
	"fadd", "fsub", "fmul", "fdiv", "frem", "fneg", "sitofp", "uitofp", "fptosi", "fptoui",
	"fpext", "fptrunc", "ptrtoint", "inttoptr", "alloca", "freeze", "other",
}
OTHER := len(OPCODES) - 1

// Per-function counts: one row of len(OPCODES) + 1 (the last column: blocks).
Side :: struct {
	names:  [dynamic]string,
	counts: [dynamic]i64, // len(names) * WIDTH
}
WIDTH := len(OPCODES) + 1
BLOCKS := len(OPCODES)

opcode_index :: proc(op: string) -> int {
	for o, i in OPCODES {
		if o == op {
			return i
		}
	}
	return OTHER
}

// Reads a textual .ll into per-function counts, appended to side. Function
// names get the file stem as a prefix (internal functions repeat).
read_ll :: proc(side: ^Side, path, stem: string) {
	row := -1
	for l in strings.split_lines(common.read_text(path)) {
		if strings.has_prefix(l, "define ") {
			at := strings.index_byte(l, '@')
			paren := strings.index_byte(l[at:], '(')
			append(&side.names, common.cat(stem, ":", l[at + 1:at + paren]))
			for _ in 0 ..< WIDTH {
				append(&side.counts, 0)
			}
			row = len(side.names) - 1
			continue
		}
		if row < 0 {
			continue
		}
		if l == "}" {
			row = -1
			continue
		}
		t := strings.trim_space(l)
		if t == "" || t[0] == ';' || t[0] == '!' {
			continue
		}
		if l[0] != ' ' {
			// a label ("5:" or "for.body:") starts a block
			if strings.has_suffix(strings.fields(t)[0], ":") {
				side.counts[row * WIDTH + BLOCKS] += 1
			}
			continue
		}
		if side.counts[row * WIDTH + BLOCKS] == 0 {
			side.counts[row * WIDTH + BLOCKS] = 1 // the entry block, label not printed
		}
		op: string
		if t[0] == '%' {
			eq := strings.index(t, " = ")
			if eq < 0 {
				continue
			}
			op = strings.fields(t[eq + 3:])[0]
		} else {
			op = strings.fields(t)[0]
		}
		if op == "tail" || op == "musttail" || op == "notail" {
			rest := strings.fields(t[strings.index(t, op) + len(op):])
			op = rest[0] if len(rest) > 0 else op
		}
		if op == "call" && (strings.contains(t, "@llvm.lifetime.") || strings.contains(t, "@llvm.expect.")) {
			continue // markers, not code (llrv's parser drops them)
		}
		side.counts[row * WIDTH + opcode_index(op)] += 1
	}
}

total_insts :: proc(side: ^Side, row: int) -> i64 {
	n: i64
	for k in 0 ..< len(OPCODES) {
		n += side.counts[row * WIDTH + k]
	}
	return n
}

main :: proc() {
	llrv := common.env("LLRV", common.repo("build", "llrv"))
	opt := common.env("OPT", "opt")
	ours_p := common.env("IRGAP_LLRV", "default")
	theirs_p := common.env("IRGAP_OPT", "mem2reg")
	top, _ := strconv.parse_int(common.env("IRGAP_TOP", "25"))
	corpus := common.repo("census", "work", "out")
	files: [dynamic]string
	for sub in ([]string{"lua", "sqlite"}) {
		for ll in common.find_files(common.path(corpus, sub, "ll"), ".ll") {
			if len(os.args) == 1 || slice.contains(os.args[1:], common.stem_of(ll)) {
				append(&files, ll)
			}
		}
	}
	dir := common.repo("build", "irgap")
	common.mkdir(dir)
	ours, theirs: Side
	for ll in files {
		stem := common.stem_of(ll)
		o := common.path(dir, common.cat(stem, ".llrv.ll"))
		t := common.path(dir, common.cat(stem, ".opt.ll"))
		common.must(llrv, ll, common.cat("-passes=", ours_p), "--emit-ll", "-o", o)
		common.must(opt, common.cat("-passes=", theirs_p), "-S", ll, "-o", t)
		read_ll(&ours, o, stem)
		read_ll(&theirs, t, stem)
	}

	// match functions by name (the same definitions on both sides; a pass
	// such as inlining can remove some on one side)
	idx := make(map[string]int, len(theirs.names))
	for n, i in theirs.names {
		idx[n] = i
	}
	res := common.results_begin("irgap")
	common.result(&res, "config", "llrv", "", ours_p)
	common.result(&res, "config", "opt", "", theirs_p)

	tot_o := make([]i64, WIDTH)
	tot_t := make([]i64, WIDTH)
	for i in 0 ..< len(ours.names) {
		for k in 0 ..< WIDTH {
			tot_o[k] += ours.counts[i * WIDTH + k]
		}
	}
	for i in 0 ..< len(theirs.names) {
		for k in 0 ..< WIDTH {
			tot_t[k] += theirs.counts[i * WIDTH + k]
		}
	}
	sum :: proc(v: []i64) -> i64 {
		n: i64
		for x in v[:len(OPCODES)] { n += x }
		return n
	}
	fmt.printfln("IR gap: llrv -passes=%s against opt -passes=%s, %d files, %d / %d functions", ours_p, theirs_p, len(files), len(ours.names), len(theirs.names))
	fmt.printfln("\n%-16s %10s %10s %10s %8s", "opcode", "llrv", "LLVM", "llrv-LLVM", "ratio")
	print_row :: proc(name: string, a, b: i64) {
		ratio := fmt.tprintf("%.2f", f64(a) / f64(b)) if b > 0 else "-"
		fmt.printfln("%-16s %10s %10s %10s %8s", name, fmt.tprint(a), fmt.tprint(b), fmt.tprintf("%+d", a - b), ratio)
	}
	print_row("instructions", sum(tot_o), sum(tot_t))
	print_row("blocks", tot_o[BLOCKS], tot_t[BLOCKS])
	for k in 0 ..< len(OPCODES) {
		if tot_o[k] != 0 || tot_t[k] != 0 {
			print_row(OPCODES[k], tot_o[k], tot_t[k])
		}
		common.result_i(&res, "total", OPCODES[k], "llrv", tot_o[k])
		common.result_i(&res, "total", OPCODES[k], "LLVM", tot_t[k])
	}
	common.result_i(&res, "total", "blocks", "llrv", tot_o[BLOCKS])
	common.result_i(&res, "total", "blocks", "LLVM", tot_t[BLOCKS])

	// functions by gap
	Gap :: struct { name: string, o, t: int, gap: i64 }
	gaps: [dynamic]Gap
	only_ours := 0
	for n, i in ours.names {
		j, ok := idx[n]
		if !ok {
			only_ours += 1
			continue
		}
		append(&gaps, Gap{n, i, j, total_insts(&ours, i) - total_insts(&theirs, j)})
	}
	slice.sort_by(gaps[:], proc(a, b: Gap) -> bool { return a.gap > b.gap })
	fmt.printfln("\nfunctions by gap (llrv - LLVM instructions), top %d; %d functions only in llrv's output, %d only in LLVM's:", top, only_ours, len(theirs.names) - (len(ours.names) - only_ours))
	fmt.printfln("%-40s %8s %8s %8s  %s", "function", "llrv", "LLVM", "gap", "largest opcode differences")
	for g, n in gaps {
		if n >= top || g.gap <= 0 {
			break
		}
		Diff :: struct { k: int, d: i64 }
		diffs: [dynamic]Diff
		for k in 0 ..< WIDTH {
			d := ours.counts[g.o * WIDTH + k] - theirs.counts[g.t * WIDTH + k]
			if d != 0 {
				append(&diffs, Diff{k, d})
			}
		}
		slice.sort_by(diffs[:], proc(a, b: Diff) -> bool { return abs(a.d) > abs(b.d) })
		parts: [dynamic]string
		for d in diffs[:min(len(diffs), 5)] {
			append(&parts, fmt.tprintf("%s %+d", "blocks" if d.k == BLOCKS else OPCODES[d.k], d.d))
		}
		fmt.printfln("%-40s %8s %8s %8s  %s", g.name, fmt.tprint(total_insts(&ours, g.o)), fmt.tprint(total_insts(&theirs, g.t)), fmt.tprintf("%+d", g.gap), strings.join(parts[:], ", "))
		common.result_i(&res, "gap", g.name, "", g.gap)
	}
	common.results_write(&res)
}
