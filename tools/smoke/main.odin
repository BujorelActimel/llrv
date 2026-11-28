package main

// Toolchain smoke test: builds two small C programs with the pinned clang,
// links them, runs them under qemu and checks output and exit code. hellof
// exercises printf with a double (needs libgcc's binary128 helpers).
//
// Usage: smoke
// Env:   CLANG, SYSROOT

import "core:fmt"
import "core:os"

import "../common"

Case :: struct {
	name:    string,
	source:  string,
	args:    []string,
	want:    string,
	want_rc: int,
}

CASES := []Case{
	{
		name = "hello",
		source = "#include <stdio.h>\nint main(void) { puts(\"hello from riscv64\"); return 0; }\n",
		want = "hello from riscv64\n",
	},
	{
		name = "hellof",
		source = "#include <stdio.h>\nint main(int argc, char **argv) { (void)argv; printf(\"%d %.3f\\n\", argc, argc * 1.5); return 3; }\n",
		args = {"a", "b", "c"},
		want = "4 6.000\n",
		want_rc = 3,
	},
}

main :: proc() {
	out := common.repo("build", "qemu", "smoke")
	common.mkdir(out)
	sr := common.sysroot()
	fail := false
	for c in CASES {
		src := common.path(out, common.cat(c.name, ".c"))
		obj := common.path(out, common.cat(c.name, ".o"))
		exe := common.path(out, c.name)
		common.write_text(src, c.source)

		cmd: [dynamic]string
		append(&cmd, common.clang())
		append(&cmd, ..common.CORPUS_FLAGS)
		append(&cmd, common.cat("--sysroot=", sr), "-isystem", common.path(sr, "include"), "-O1", "-c", src, "-o", obj)
		common.must(..cmd[:])
		common.link(exe, {obj})

		r := common.qemu_run(exe, c.args)
		if r.stdout == c.want && r.code == c.want_rc {
			fmt.printfln("ok   %s", c.name)
		} else {
			fmt.printfln("FAIL %s: got %q (exit %d), want %q (exit %d)", c.name, r.stdout, r.code, c.want, c.want_rc)
			common.show(r.stderr, 10)
			fail = true
		}
	}
	os.exit(1 if fail else 0)
}
