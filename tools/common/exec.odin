package common

// Running external programs (clang, LLVM tools, docker, diff).

import "core:fmt"
import "core:os"
import "core:strings"

Result :: struct {
	ok:     bool, // exited normally with code 0
	code:   int,
	stdout: string,
	stderr: string,
}

// Runs a command and captures its output. stdin_path, if set, is fed to the
// command's standard input. Failing to start the command at all (not found)
// is fatal.
run :: proc(cmd: []string, stdin_path := "", dir := "") -> Result {
	desc := os.Process_Desc{command = cmd, working_dir = dir}
	if stdin_path != "" {
		f, err := os.open(stdin_path)
		if err != nil {
			die("cannot open '%s': %v", stdin_path, err)
		}
		desc.stdin = f
	}
	state, out, errb, err := os.process_exec(desc, context.allocator)
	if desc.stdin != nil {
		os.close(desc.stdin)
	}
	if err != nil {
		die("cannot run '%s': %v", strings.join(cmd, " "), err)
	}
	return Result{
		ok = state.exited && state.success && state.exit_code == 0,
		code = state.exit_code,
		stdout = string(out),
		stderr = string(errb),
	}
}

// Runs a command and returns its stdout; any failure is fatal and shows the
// command's stderr.
must :: proc(cmd: ..string) -> string {
	r := run(cmd)
	if !r.ok {
		fmt.eprintfln("command failed (exit %d): %s", r.code, strings.join(cmd, " "))
		show(r.stderr, 20)
		os.exit(1)
	}
	return r.stdout
}

// Runs a command with this process's stdin, stdout and stderr, and returns
// its exit code. Used where output should stream to the terminal.
run_inherit :: proc(cmd: []string, dir := "") -> int {
	desc := os.Process_Desc{
		command     = cmd,
		working_dir = dir,
		stdin       = os.stdin,
		stdout      = os.stdout,
		stderr      = os.stderr,
	}
	p, err := os.process_start(desc)
	if err != nil {
		die("cannot run '%s': %v", strings.join(cmd, " "), err)
	}
	state, werr := os.process_wait(p)
	if werr != nil {
		die("waiting for '%s': %v", strings.join(cmd, " "), werr)
	}
	return state.exit_code if state.exited else 128
}

// Unified diff of two files (`diff -u`); "" when they are equal.
diff_files :: proc(a, b: string) -> string {
	r := run({"diff", "-u", a, b})
	if r.code == 0 {
		return ""
	}
	if r.code != 1 {
		die("diff failed: %s", r.stderr)
	}
	return r.stdout
}

// The llrv command line for compiling `ll` to `o`, with any extra flags from
// LLRV_FLAGS (space-separated, e.g. "-passes=mem2reg -verify-each"), so the
// program tests can run with a pass pipeline.
//
// With LLVM_PREPASS set (an opt pipeline, e.g. "mem2reg"), the input first
// goes through `opt -passes=<LLVM_PREPASS>` and llrv compiles the result:
// this tests the backend on SSA input before llrv's own passes exist. The
// reference build still compiles the original file.
llrv_cmd :: proc(llrv, ll, o: string) -> []string {
	input := ll
	if pre := env("LLVM_PREPASS", ""); pre != "" {
		dir := repo("build", "prepass")
		mkdir(dir)
		input = path(dir, cat(stem_of(ll), ".ll"))
		r := run({env("OPT", "opt"), cat("-passes=", pre), "-S", ll, "-o", input})
		if !r.ok {
			die("opt -passes=%s failed on %s:\n%s", pre, ll, head(r.stderr, 5))
		}
	}
	cmd: [dynamic]string
	append(&cmd, llrv, input, "-o", o)
	for f in strings.fields(env("LLRV_FLAGS", "")) {
		append(&cmd, f)
	}
	return cmd[:]
}
