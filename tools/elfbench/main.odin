package main

// ELF writer benchmark and large-scale check, driving the replay program
// (bench/elf_replay, built by make as build/elf_replay_bench):
//   1. times rebuilding + writing the clang -O1 sqlite3.o through src/obj,
//   2. times all Lua objects (sum of per-file minimums),
//   3. checks the replayed sqlite3.o against the original (normalized
//      object view: clang's section symbols become plain local symbols in
//      the replay, see bench/elf_replay/main.odin),
//   4. links the replayed Lua objects and runs a Lua one-liner under qemu.
//
// Usage: elfbench [iterations]   (default 50; run through `make bench-elf`)
// Needs the census objects in census/work/out.

import "core:fmt"
import "core:os"
import "core:strconv"
import "core:strings"

import "../common"

main :: proc() {
	iters := os.args[1] if len(os.args) > 1 else "50"
	bench := common.repo("build", "elf_replay_bench")
	if !common.exists_file(bench) {
		common.die("elfbench: %s missing (build it with `make bench-elf`)", bench)
	}
	census := common.repo("census", "work", "out")
	out := common.repo("build", "replay")
	common.mkdir(common.path(out, "lua"))
	fail := false

	fmt.println("== timing (sqlite3.o, clang -O1)")
	orig := common.path(census, "sqlite", "o1", "sqlite3.o")
	replayed := common.path(out, "sqlite3.o")
	fmt.print(common.must(bench, orig, replayed, iters))

	fmt.println("== timing (Lua, all objects, sum of per-file minimums)")
	total: f64
	lua_objs: [dynamic]string
	for f in common.find_files(common.path(census, "lua", "o1"), ".o") {
		dst := common.path(out, "lua", common.cat(common.stem_of(f), ".o"))
		append(&lua_objs, dst)
		total += total_min(common.must(bench, f, dst, iters))
	}
	fmt.printfln("total    %.3f ms (%d files)", total, len(lua_objs))

	fmt.println("== compare replayed sqlite3.o with the original")
	d := common.compare_objects(orig, replayed, out)
	if d == "" {
		fmt.println("ok   identical")
	} else {
		fmt.print(common.head(d, 20))
		fmt.println("FAIL replayed sqlite3.o differs")
		fail = true
	}

	fmt.println("== link and run replayed Lua")
	exe := common.path(out, "lua", "lua")
	common.link(exe, lua_objs[:])
	r := common.qemu_run(exe, {"-e", `local t={} for i=1,10 do t[i]=i*i end print(table.concat(t," "), string.format("%.3f", math.pi))`})
	want := "1 4 9 16 25 36 49 64 81 100\t3.142\n"
	if r.stdout == want && r.ok {
		fmt.println("ok   lua runs")
	} else {
		fmt.printfln("FAIL lua: got %q (exit %d)", r.stdout, r.code)
		common.show(r.stderr, 10)
		fail = true
	}
	os.exit(1 if fail else 0)
}

// The minimum from the replay program's "total    min X ms ..." line.
total_min :: proc(report: string) -> f64 {
	for line in strings.split_lines(report) {
		if !strings.has_prefix(line, "total") {
			continue
		}
		fields := strings.fields(line)
		for f, i in fields {
			if f == "min" && i + 1 < len(fields) {
				v, ok := strconv.parse_f64(fields[i + 1])
				if ok {
					return v
				}
			}
		}
	}
	common.die("elfbench: no total line in replay output:\n%s", report)
}
