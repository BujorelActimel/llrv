package main

// Runs a static riscv64 executable under qemu user mode in Docker. stdin,
// stdout, stderr and the exit code pass through.
//
// Usage: qemu <exe> [args...]
//
// The repository and the executable's directory are mounted at their host
// paths and the working directory is kept, so paths in arguments work as
// long as they point inside one of the two.

import "core:os"

import "../common"

main :: proc() {
	if len(os.args) < 2 {
		common.die("usage: qemu <exe> [args...]")
	}
	os.exit(common.qemu_run_inherit(os.args[1], os.args[2:]))
}
