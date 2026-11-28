package main

// Emit test (checkpoint 2 of docs/codegen-roadmap.md). Runs the MIR test
// program (tests/emit, built by make as build/emit/emit_gen), then for each
// object it wrote:
//   1. assembles the printed MIR (.s) with llvm-mc and compares the result
//      with our emitted object (normalized object view). Equal objects mean
//      emit's li expansion, branch offsets, relocations and labels match
//      the assembler's;
//   2. links run.o with far.o (branches beyond 1 MiB, which llvm-mc cannot
//      assemble) and runs it under qemu: it must print "emit ok" and exit
//      with 115.
//
// Usage: emittest     (run through `make test-emit`)
// Env:   LLVM_MC, LLVM_OBJDUMP, LLVM_READELF

import "core:fmt"
import "core:os"

import "../common"

main :: proc() {
	dir := common.repo("build", "emit")
	gen := common.path(dir, "emit_gen")
	if !common.exists_file(gen) {
		common.die("emittest: %s missing (build it with `make test-emit`)", gen)
	}
	common.must(gen, dir)
	fail := false

	for name in ([]string{"emit", "run"}) {
		ours := common.path(dir, common.cat(name, ".o"))
		mc := common.path(dir, common.cat(name, "_mc.o"))
		src := common.path(dir, common.cat(name, ".s"))
		r := common.run({common.llvm_mc(), "-triple=riscv64", "-mattr=+m,+d,-relax", "-filetype=obj", src, "-o", mc})
		if !r.ok {
			fmt.printfln("FAIL llvm-mc rejected %s", src)
			common.show(r.stderr, 20)
			fail = true
			continue
		}
		if d := common.compare_objects(mc, ours, dir); d == "" {
			fmt.printfln("ok   %s.o matches llvm-mc", name)
		} else {
			fmt.print(common.head(d, 60))
			fmt.printfln("FAIL %s.o differs from llvm-mc (diff above: - llvm-mc, + ours)", name)
			fail = true
		}
	}

	exe := common.path(dir, "run")
	common.link(exe, {common.path(dir, "run.o"), common.path(dir, "far.o")})
	r := common.qemu_run(exe)
	if r.stdout == "emit ok\n" && r.code == 115 {
		fmt.println("ok   run executes under qemu")
	} else {
		fmt.printfln("FAIL run: got %q (exit %d), want \"emit ok\" (exit 115)", r.stdout, r.code)
		common.show(r.stderr, 10)
		fail = true
	}
	os.exit(1 if fail else 0)
}
