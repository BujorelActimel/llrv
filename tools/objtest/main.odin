package main

// ELF writer test. Runs the hand-encoded hello object generator
// (tests/obj/hello/main.odin, built by make as build/obj/hello_gen), then:
//   1. compares its object with llvm-mc's object for the same program
//      (tests/obj/hello.s): disassembly, relocations, section contents,
//      symbols, e_flags and RISC-V attributes, normalized so section and
//      symbol order do not matter;
//   2. links it with musl and runs it under qemu.
//
// Usage: objtest     (run through `make test-obj`)
// Env:   LLVM_MC, LLVM_OBJDUMP, LLVM_READELF

import "core:fmt"
import "core:os"

import "../common"

main :: proc() {
	out := common.repo("build", "obj")
	common.mkdir(out)
	gen := common.path(out, "hello_gen")
	if !common.exists_file(gen) {
		common.die("objtest: %s missing (build it with `make test-obj`)", gen)
	}
	fail := false

	ours := common.path(out, "hello.o")
	mc := common.path(out, "hello_mc.o")
	common.must(gen, ours)
	common.must(common.llvm_mc(), "-triple=riscv64", "-mattr=+m,+d,-relax", "-filetype=obj",
		common.repo("tests", "obj", "hello.s"), "-o", mc)

	if d := common.compare_objects(mc, ours, out, abi = true); d == "" {
		fmt.println("ok   hello.o matches llvm-mc")
	} else {
		fmt.print(d)
		fmt.println("FAIL hello.o differs from llvm-mc (diff above: - llvm-mc, + ours)")
		fail = true
	}

	exe := common.path(out, "hello")
	common.link(exe, {ours})
	r := common.qemu_run(exe)
	if r.stdout == "hello from llrv\n" && r.code == 42 {
		fmt.println("ok   hello runs under qemu")
	} else {
		fmt.printfln("FAIL hello: got %q (exit %d), want \"hello from llrv\" (exit 42)", r.stdout, r.code)
		common.show(r.stderr, 10)
		fail = true
	}
	os.exit(1 if fail else 0)
}
