package main

// Lua acceptance test (M2 exit gate). Builds the Lua interpreter twice from
// the census corpus .ll files, once with llrv and once with clang -O1 (the
// reference), runs every tests/lua/*.lua under qemu with both, and
// compares stdout and exit status.
//
// The wall times printed are qemu times: useful to see how slow the -O0
// quality code is relative to -O1, not performance numbers (CLAUDE.md,
// section 6).
//
// Usage: luatest [script...]   (default: all; run through `make test-lua`)
// Env:   LLRV (default build/llrv-debug), LLRV_FLAGS (extra flags, e.g. -passes=...), CLANG

import "core:fmt"
import "core:os"
import "core:slice"
import "core:strings"
import "core:time"

import "../common"

main :: proc() {
	llrv := common.env("LLRV", common.repo("build", "llrv-debug"))
	corpus := common.repo("census", "work", "out", "lua", "ll")
	if !os.is_dir(corpus) {
		common.die("luatest: no Lua corpus at %s (run the census)", corpus)
	}
	out := common.repo("build", "lua")
	common.mkdir(common.path(out, "llrv"))
	common.mkdir(common.path(out, "clang"))

	ours_objs, ref_objs: [dynamic]string
	t := time.tick_now()
	for ll in common.find_files(corpus, ".ll") {
		name := common.stem_of(ll)
		o := common.path(out, "llrv", common.cat(name, ".o"))
		r := common.run(common.llrv_cmd(llrv, ll, o))
		if !r.ok {
			common.die("luatest: llrv failed on %s:\n%s", ll, common.head(r.stderr, 5))
		}
		append(&ours_objs, o)
	}
	llrv_ms := time.duration_milliseconds(time.tick_since(t))
	for ll in common.find_files(corpus, ".ll") {
		o := common.path(out, "clang", common.cat(common.stem_of(ll), ".o"))
		cmd: [dynamic]string
		append(&cmd, common.clang())
		append(&cmd, ..common.CORPUS_FLAGS)
		append(&cmd, "-O1", "-c", ll, "-o", o)
		common.must(..cmd[:])
		append(&ref_objs, o)
	}
	ours := common.path(out, "lua_llrv")
	ref := common.path(out, "lua_clang")
	common.link(ours, ours_objs[:])
	common.link(ref, ref_objs[:])
	fmt.printfln("built lua with llrv (%d files, %.0f ms incl. process start-up) and clang -O1", len(ours_objs), llrv_ms)

	only := os.args[1:]
	fail, ran := 0, 0
	fmt.printfln("%-14s %-6s %12s %12s", "script", "", "llrv qemu ms", "clang qemu ms")
	for script in common.find_files(common.repo("tests", "lua"), ".lua") {
		name := common.stem_of(script)
		if len(only) > 0 && !slice.contains(only, name) {
			continue
		}
		ran += 1
		t0 := time.tick_now()
		got := common.qemu_run(ours, {script})
		t1 := time.tick_now()
		want := common.qemu_run(ref, {script})
		t2 := time.tick_now()
		// error messages start with the interpreter's path, which differs
		got_err, _ := strings.replace_all(got.stderr, ours, "lua")
		want_err, _ := strings.replace_all(want.stderr, ref, "lua")
		ok := got.stdout == want.stdout && got.code == want.code && got_err == want_err
		fmt.printfln("%-14s %-6s %12s %12s", name, "ok" if ok else "FAIL",
			fmt.tprint(int(time.duration_milliseconds(time.tick_diff(t0, t1)))),
			fmt.tprint(int(time.duration_milliseconds(time.tick_diff(t1, t2)))))
		if !ok {
			fail += 1
			fmt.printfln("  llrv  (exit %d): %q", got.code, common.head(got.stdout, 3))
			common.show(got.stderr, 5)
			fmt.printfln("  clang (exit %d): %q", want.code, common.head(want.stdout, 3))
		}
	}
	fmt.printfln("luatest: %d passed, %d failed", ran - fail, fail)
	os.exit(1 if fail > 0 else 0)
}
