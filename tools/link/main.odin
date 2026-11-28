package main

// Links riscv64 objects into a static musl executable with the host ld.lld.
//
// Usage: link -o <exe> <file.o>...
// Env:   SYSROOT (default census/work/sysroot), LLD, CLANG, LLVM_AR
//
// libgcc.a comes from the llrv-qemu Docker image and is cached in
// build/qemu/. Same link line as the census, plus libm, --no-relax and the
// atomic shim archive (tests/qemu/atomic_shim.c).

import "core:os"

import "../common"

main :: proc() {
	args := os.args[1:]
	if len(args) < 3 || args[0] != "-o" {
		common.die("usage: link -o <exe> <file.o>...")
	}
	common.link(args[1], args[2:])
}
