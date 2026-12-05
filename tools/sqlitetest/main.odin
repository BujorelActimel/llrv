package main

// SQLite acceptance test (the M3 gate, reached during M2). Builds SQLite
// (the amalgamation, speedtest1 and the shell) from the census corpus .ll
// files with llrv and with clang -O1, then under qemu compares:
//   - speedtest1 --verify (main testset): the verification hash over all
//     query results, and the whole output with timings stripped,
//   - the shell on every tests/sqlite/*.sql.
//
// Usage: sqlitetest [--size N]   (default 2; run through `make test-sqlite`)
// Env:   LLRV (default build/llrv-debug), LLRV_FLAGS (extra flags, e.g. -passes=...), CLANG

import "core:fmt"
import "core:os"
import "core:strings"
import "core:time"

import "../common"

main :: proc() {
	size := "2"
	if len(os.args) == 3 && os.args[1] == "--size" {
		size = os.args[2]
	}
	llrv := common.env("LLRV", common.repo("build", "llrv-debug"))
	corpus := common.repo("census", "work", "out", "sqlite", "ll")
	if !os.is_dir(corpus) {
		common.die("sqlitetest: no SQLite corpus at %s (run the census)", corpus)
	}
	out := common.repo("build", "sqlite")
	common.mkdir(out)

	objs: map[string][2]string // name -> {llrv, clang}
	t := time.tick_now()
	for name in ([]string{"sqlite3", "speedtest1", "shell"}) {
		ll := common.path(corpus, common.cat(name, ".ll"))
		ours := common.path(out, common.cat(name, "_llrv.o"))
		ref := common.path(out, common.cat(name, "_clang.o"))
		r := common.run(common.llrv_cmd(llrv, ll, ours))
		if !r.ok {
			common.die("sqlitetest: llrv failed on %s:\n%s", ll, common.head(r.stderr, 5))
		}
		cmd: [dynamic]string
		append(&cmd, common.clang())
		append(&cmd, ..common.CORPUS_FLAGS)
		append(&cmd, "-O1", "-c", ll, "-o", ref)
		common.must(..cmd[:])
		objs[name] = {ours, ref}
	}
	fmt.printfln("built SQLite with llrv and clang -O1 (%.0f ms)", time.duration_milliseconds(time.tick_since(t)))

	exes: [2][2]string // [speedtest1, shell][llrv, clang]
	tags := [2]string{"llrv", "clang"}
	for k in 0 ..< 2 {
		exes[0][k] = common.path(out, fmt.aprintf("speedtest1_%s", tags[k]))
		exes[1][k] = common.path(out, fmt.aprintf("sqlite3_%s", tags[k]))
		common.link(exes[0][k], {objs["sqlite3"][k], objs["speedtest1"][k]})
		common.link(exes[1][k], {objs["sqlite3"][k], objs["shell"][k]})
	}
	fail := 0

	// speedtest1 --verify
	res: [2]common.Result
	ms: [2]f64
	for k in 0 ..< 2 {
		t0 := time.tick_now()
		res[k] = common.qemu_run(exes[0][k], {"--size", size, "--memdb", "--testset", "main", "--verify"})
		ms[k] = time.duration_milliseconds(time.tick_since(t0))
	}
	hash := [2]string{verification_hash(res[0].stdout), verification_hash(res[1].stdout)}
	same := hash[0] != "" && hash[0] == hash[1] && res[0].code == res[1].code &&
		strip_times(res[0].stdout) == strip_times(res[1].stdout)
	fmt.printfln("%-4s speedtest1 --size %s --verify: %s (exit %d / %d; qemu %.0f ms vs %.0f ms)",
		"ok" if same else "FAIL", size, hash[0] if same else fmt.tprintf("%q vs %q", hash[0], hash[1]),
		res[0].code, res[1].code, ms[0], ms[1])
	if !same {
		fail += 1
	}

	// shell scripts
	for sql in common.find_files(common.repo("tests", "sqlite"), ".sql") {
		r: [2]common.Result
		for k in 0 ..< 2 {
			r[k] = common.qemu_run(exes[1][k], {":memory:", common.cat(".read ", sql)})
		}
		ok := r[0].stdout == r[1].stdout && r[0].stderr == r[1].stderr && r[0].code == r[1].code
		fmt.printfln("%-4s shell %s (%d lines)", "ok" if ok else "FAIL", common.stem_of(sql), strings.count(r[0].stdout, "\n"))
		if !ok {
			fail += 1
			fmt.print(common.head(r[0].stdout, 5))
			common.show(r[0].stderr, 5)
		}
	}
	fmt.printfln("sqlitetest: %d failed", fail)
	os.exit(1 if fail > 0 else 0)
}

verification_hash :: proc(s: string) -> string {
	for line in strings.split_lines(s) {
		if strings.has_prefix(line, "Verification Hash:") {
			return strings.trim_space(line[len("Verification Hash:"):])
		}
	}
	return ""
}

// speedtest1 output without the per-test timings ("....  0.123s").
strip_times :: proc(s: string) -> string {
	sb := strings.builder_make()
	for line in strings.split_lines(s) {
		l := strings.trim_right_space(line)
		if strings.has_suffix(l, "s") {
			if i := strings.last_index_byte(l, ' '); i >= 0 {
				l = strings.trim_right_space(l[:i]) // the padding depends on the timing's width
			}
		}
		strings.write_string(&sb, l)
		strings.write_byte(&sb, '\n')
	}
	return strings.to_string(sb)
}
