package main

// Differential test of whole programs (docs/codegen-roadmap.md, checkpoint
// 4 on). For every tests/ll/*.ll: build it once with llrv and once with
// clang -O1 from the same .ll, link both with musl, run both under qemu,
// and compare stdout and exit status. clang's result is the expectation, so
// a test file needs no expected output.
//
// Usage: lltest [name...]   (default: all; run through `make test-ll`)
// Env:   LLRV (default build/llrv-debug), LLRV_FLAGS (extra flags, e.g. -passes=...), CLANG

import "core:fmt"
import "core:os"
import "core:slice"

import "../common"

main :: proc() {
	llrv := common.env("LLRV", common.repo("build", "llrv-debug"))
	out := common.repo("build", "ll")
	common.mkdir(out)
	only := os.args[1:]
	fail, ran := 0, 0
	for ll in common.find_files(common.repo("tests", "ll"), ".ll") {
		name := common.stem_of(ll)
		if len(only) > 0 && !slice.contains(only, name) {
			continue
		}
		ran += 1
		ours_o := common.path(out, common.cat(name, ".o"))
		ref_o := common.path(out, common.cat(name, "_clang.o"))
		ours := common.path(out, name)
		ref := common.path(out, common.cat(name, "_clang"))

		r := common.run(common.llrv_cmd(llrv, ll, ours_o))
		if !r.ok {
			fmt.printfln("FAIL %-20s llrv: %s", name, common.head(r.stderr, 1))
			fail += 1
			continue
		}
		cmd: [dynamic]string
		append(&cmd, common.clang())
		append(&cmd, ..common.CORPUS_FLAGS)
		append(&cmd, "-O1", "-c", ll, "-o", ref_o)
		common.must(..cmd[:])
		common.link(ours, {ours_o})
		common.link(ref, {ref_o})

		got := common.qemu_run(ours)
		want := common.qemu_run(ref)
		if got.stdout == want.stdout && got.code == want.code {
			fmt.printfln("ok   %-20s exit %d, %d bytes of output", name, got.code, len(got.stdout))
		} else {
			fmt.printfln("FAIL %-20s llrv: exit %d %q; clang -O1: exit %d %q", name, got.code, common.head(got.stdout, 3), want.code, common.head(want.stdout, 3))
			common.show(got.stderr, 5)
			fail += 1
		}
	}
	if ran == 0 {
		common.die("lltest: no tests matched")
	}
	fmt.printfln("lltest: %d passed, %d failed", ran - fail, fail)
	os.exit(1 if fail > 0 else 0)
}
