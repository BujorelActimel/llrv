package main

// Where the executed instructions go: a per-function dynamic profile of two
// builds of the same benchmark, ranked by the difference. Default builds:
// llrv and LLVM's backend alone, both on the prepass input, as left by
// `LLVM_PREPASS=mem2reg make bench-insns` in build/insncount/. Functions are
// comparable one to one: neither build inlines.
//
// The profile comes from qemu's block counts (tests/qemu/tbprof.c), mapped
// to the enclosing function symbol. Like insncount, a proxy: instructions,
// not time.
//
// Usage: insnprof [-n N] [-f function] benchmark
//          benchmark: fib, sieve, mandel, bintree, strings, speedtest1
//          -n N: show the top N functions (default 25)
//          -f function: instead, the hottest blocks of that function in
//             both builds (start address, instructions, executions)
// Env:   PROF_A, PROF_B: build directories (default build/insncount/Llrv
//        and build/insncount/Llvm_Backend)

import "core:fmt"
import "core:os"
import "core:slice"
import "core:strconv"
import "core:strings"

import "../common"

Sym :: struct {
	addr: u64,
	name: string,
}

Block :: struct {
	pc:     u64,
	insns:  u64,
	count:  u64,
}

Profile :: struct {
	blocks: []Block,
	syms:   []Sym,
	total:  u64,
}

main :: proc() {
	top := 25
	func := ""
	bench := ""
	argv := os.args[1:]
	for i := 0; i < len(argv); i += 1 {
		switch argv[i] {
		case "-n":
			i += 1
			if i >= len(argv) {
				usage()
			}
			n, ok := strconv.parse_int(argv[i])
			if !ok {
				usage()
			}
			top = n
		case "-f":
			i += 1
			if i >= len(argv) {
				usage()
			}
			func = argv[i]
		case:
			bench = argv[i]
		}
	}
	if bench == "" {
		usage()
	}
	dirs := [2]string{
		common.env("PROF_A", common.repo("build", "insncount", "Llrv")),
		common.env("PROF_B", common.repo("build", "insncount", "Llvm_Backend")),
	}
	out := common.repo("build", "insnprof")
	common.mkdir(out)
	profs: [2]Profile
	for d, k in dirs {
		exe, args := command(d, bench)
		if !common.exists_file(exe) {
			common.die("insnprof: no %s (run `LLVM_PREPASS=mem2reg make bench-insns` first)", exe)
		}
		file := common.path(out, fmt.aprintf("%s_%d.txt", bench, k))
		r := common.qemu_profile(exe, args, file)
		if !r.ok {
			common.die("insnprof: %s failed:\n%s", exe, common.head(r.stderr, 5))
		}
		profs[k] = load(exe, file)
	}
	fmt.printfln("A = %s\nB = %s", dirs[0], dirs[1])
	fmt.printfln("total executed instructions: A %s, B %s (B/A %.1f%%)", group(profs[0].total), group(profs[1].total),
		100 * f64(profs[1].total) / f64(profs[0].total))
	if func != "" {
		for p, k in profs {
			show_function(p, func, "A" if k == 0 else "B", top)
		}
		return
	}

	per := make(map[string][2]u64)
	for p, k in profs {
		for b in p.blocks {
			name := symbol_of(p.syms, b.pc)
			v := per[name]
			v[k] += b.insns * b.count
			per[name] = v
		}
	}
	Row :: struct {
		name: string,
		a, b: u64,
	}
	rows: [dynamic]Row
	for name, v in per {
		append(&rows, Row{name, v[0], v[1]})
	}
	slice.sort_by(rows[:], proc(x, y: Row) -> bool { return i64(x.a) - i64(x.b) > i64(y.a) - i64(y.b) })
	fmt.printfln("\n%-32s %15s %15s %15s %8s %8s", "function", "A", "B", "A - B", "B/A", "of gap")
	gap := f64(i64(profs[0].total) - i64(profs[1].total))
	for r in rows[:min(top, len(rows))] {
		d := i64(r.a) - i64(r.b)
		ratio := "-" if r.a == 0 else fmt.tprintf("%.1f%%", 100 * f64(r.b) / f64(r.a))
		fmt.printfln("%-32s %15s %15s %15s %8s %8s", r.name, group(r.a), group(r.b), group_i(d), ratio, fmt.tprintf("%.1f%%", 100 * f64(d) / gap))
	}
}

usage :: proc() -> ! {
	common.die("usage: insnprof [-n N] [-f function] fib|sieve|mandel|bintree|strings|speedtest1")
}

command :: proc(dir, bench: string) -> (string, []string) {
	if bench == "speedtest1" {
		return common.path(dir, "speedtest1"), slice.clone([]string{"--size", "1", "--memdb", "--testset", "main"})
	}
	return common.path(dir, "lua"), slice.clone([]string{common.repo("tests", "lua", common.cat(bench, ".lua"))})
}

load :: proc(exe, file: string) -> Profile {
	p: Profile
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
		p.total += n * c
	}
	p.blocks = blocks[:]
	syms: [dynamic]Sym
	nm := common.env("LLVM_NM", "llvm-nm")
	for line in strings.split_lines(common.must(nm, "-n", "--defined-only", exe)) {
		f := strings.fields(line)
		if len(f) != 3 || (f[1] != "T" && f[1] != "t") || strings.has_prefix(f[2], ".L") {
			continue
		}
		a, _ := strconv.parse_u64(f[0], 16)
		append(&syms, Sym{a, f[2]})
	}
	p.syms = syms[:]
	return p
}

// The function symbol at or below pc.
symbol_of :: proc(syms: []Sym, pc: u64) -> string {
	lo, hi := 0, len(syms)
	for lo < hi {
		mid := (lo + hi) / 2
		if syms[mid].addr <= pc {
			lo = mid + 1
		} else {
			hi = mid
		}
	}
	return syms[lo - 1].name if lo > 0 else "?"
}

show_function :: proc(p: Profile, func: string, tag: string, top: int) {
	bs: [dynamic]Block
	total: u64
	base: u64
	for s in p.syms {
		if s.name == func {
			base = s.addr
		}
	}
	for b in p.blocks {
		if symbol_of(p.syms, b.pc) == func {
			append(&bs, b)
			total += b.insns * b.count
		}
	}
	slice.sort_by(bs[:], proc(x, y: Block) -> bool { return x.insns * x.count > y.insns * y.count })
	fmt.printfln("\n%s: %s, %s instructions; hottest blocks (offset in the function)", tag, func, group(total))
	fmt.printfln("%10s %8s %14s %15s %7s", "offset", "insns", "executions", "instructions", "share")
	for b in bs[:min(top, len(bs))] {
		fmt.printfln("%10x %8d %14s %15s %7s", b.pc - base, b.insns, group(b.count), group(b.insns * b.count),
			fmt.tprintf("%.1f%%", 100 * f64(b.insns * b.count) / f64(total)))
	}
}

group :: proc(v: u64) -> string {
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

group_i :: proc(v: i64) -> string {
	return group(u64(v)) if v >= 0 else common.cat("-", group(u64(-v)))
}
