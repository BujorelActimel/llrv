package main

// Round-trips every .ll file under a directory through llrv and checks the
// result with LLVM. Each file must first pass the verifier in the default
// mode (hints dropped). Then, with hints kept: llvm-as must accept the
// output, llvm-diff must find no difference in the functions, and the
// globals and named types must be identical after both files are
// canonicalized by llvm-as + llvm-dis (llvm-diff does not compare global
// initializers).
//
// Usage: roundtrip [corpus-dir]   (default: census/work/out)
// Env:   LLRV (default: build/llrv-debug), LLVM_AS, LLVM_DIS, LLVM_DIFF

import "core:fmt"
import "core:os"
import "core:slice"
import "core:strings"

import "../common"

main :: proc() {
	llrv := common.env("LLRV", common.repo("build", "llrv-debug"))
	llvm_as := common.env("LLVM_AS", "llvm-as")
	llvm_dis := common.env("LLVM_DIS", "llvm-dis")
	llvm_diff := common.env("LLVM_DIFF", "llvm-diff")
	corpus := os.args[1] if len(os.args) > 1 else common.repo("census", "work", "out")
	tmp := common.fresh_dir(common.repo("build", "roundtrip"))

	pass, fail := 0, 0
	failed :: proc(what, file: string, output: string, lines: int, fail: ^int) {
		fmt.printfln("FAIL %-9s %s", what, file)
		common.show(output, lines)
		fail^ += 1
	}
	for f in common.find_files(corpus, ".ll") {
		o := common.path(tmp, common.cat(common.stem_of(f), ".ll"))
		bc := common.path(tmp, "ours.bc")

		// default mode drops hints, which rebinds values; it must still verify
		if r := common.run({llrv, f, "--verify"}); !r.ok {
			failed("verify", f, r.stderr, 5, &fail)
			continue
		}
		// -passes=: the parse and print alone (llrv runs its default preset otherwise)
		if r := common.run({llrv, f, "-passes=", "--keep-hints", "--verify", "--emit-ll", "-o", o}); !r.ok {
			failed("llrv", f, r.stderr, 5, &fail)
			continue
		}
		if r := common.run({llvm_as, o, "-o", bc}); !r.ok {
			failed("llvm-as", f, r.stderr, 5, &fail)
			continue
		}
		if r := common.run({llvm_diff, f, o}); !r.ok {
			failed("llvm-diff", f, common.cat(r.stdout, r.stderr), 20, &fail)
			continue
		}
		ref_bc := common.path(tmp, "ref.bc")
		common.must(llvm_as, f, "-o", ref_bc)
		ref_glob := common.path(tmp, "ref.glob")
		ours_glob := common.path(tmp, "ours.glob")
		common.write_text(ref_glob, globals(common.must(llvm_dis, ref_bc, "-o", "-")))
		common.write_text(ours_glob, globals(common.must(llvm_dis, bc, "-o", "-")))
		if d := common.diff_files(ref_glob, ours_glob); d != "" {
			failed("globals", f, d, 8, &fail)
			continue
		}
		pass += 1
	}
	fmt.printfln("roundtrip: %d passed, %d failed", pass, fail)
	os.exit(1 if fail > 0 else 0)
}

// Global variable and named type definitions, sorted.
globals :: proc(ll: string) -> string {
	lines: [dynamic]string
	for line in strings.split_lines(ll) {
		if strings.has_prefix(line, "@") || (strings.has_prefix(line, "%") && strings.contains(line, " = type")) {
			append(&lines, line)
		}
	}
	slice.sort(lines[:])
	return strings.concatenate({strings.join(lines[:], "\n"), "\n"})
}
