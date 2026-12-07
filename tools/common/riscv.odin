package common

// The riscv64 toolchain steps shared by several tools: the qemu Docker
// image, linking a static musl executable, running it under qemu user mode,
// and a normalized, order-independent dump of an object file.

import "core:fmt"
import "core:os"
import "core:slice"
import "core:strconv"
import "core:strings"

// Flags for every clang compile of corpus-like code (CLAUDE.md section 3).
CORPUS_FLAGS := []string{
	"--target=riscv64-unknown-linux-musl", "-march=rv64imd", "-mabi=lp64d",
	"-fno-pic", "-mcmodel=medany", "-ffp-contract=off", "-fno-stack-protector",
	"-fno-asynchronous-unwind-tables", "-fno-unwind-tables", "-mno-relax",
}

IMAGE :: "llrv-qemu"

clang :: proc() -> string { return env("CLANG", "clang") }
lld :: proc() -> string { return env("LLD", "ld.lld") }
llvm_ar :: proc() -> string { return env("LLVM_AR", "llvm-ar") }
llvm_mc :: proc() -> string { return env("LLVM_MC", "llvm-mc") }
llvm_objdump :: proc() -> string { return env("LLVM_OBJDUMP", "llvm-objdump") }
llvm_readelf :: proc() -> string { return env("LLVM_READELF", "llvm-readelf") }

// The musl sysroot built by the census.
sysroot :: proc() -> string {
	return env("SYSROOT", repo("census", "work", "sysroot"))
}

// Builds the llrv-qemu Docker image (tests/qemu/Dockerfile) if it is missing
// or the Dockerfile changed since the last build (build/qemu/image.stamp).
ensure_image :: proc() {
	@(static) checked: bool
	if checked {
		return
	}
	checked = true
	dockerfile := repo("tests", "qemu", "Dockerfile")
	stamp := repo("build", "qemu", "image.stamp")
	if run({"docker", "image", "inspect", IMAGE}).ok && !older(stamp, dockerfile) {
		return
	}
	fmt.eprintln("building Docker image", IMAGE, "(this can take several minutes)...")
	r := run({"docker", "build", "-q", "-t", IMAGE, repo("tests", "qemu")})
	if !r.ok {
		fmt.eprintln("docker build failed (is the Docker daemon running?)")
		show(r.stderr, 20)
		die("")
	}
	mkdir(repo("build", "qemu"))
	write_text(stamp, "built\n")
}

// libgcc.a for riscv64 (binary128 helpers for musl's printf), copied once
// out of the Docker image into build/qemu/.
libgcc :: proc() -> string {
	p := repo("build", "qemu", "libgcc.a")
	if older(p, repo("tests", "qemu", "Dockerfile")) {
		ensure_image()
		mkdir(repo("build", "qemu"))
		data := must("docker", "run", "--rm", IMAGE, "cat", "/libgcc.a")
		write_text(p, data)
	}
	return p
}

// __atomic_load/store_N for the clang -O1 baseline, built from
// tests/qemu/atomic_shim.c into an archive (only pulled in when
// referenced). See docs/decisions.md, 2026-11-16.
atomic_shim :: proc() -> string {
	src := repo("tests", "qemu", "atomic_shim.c")
	lib := repo("build", "qemu", "libatomic_shim.a")
	if older(lib, src) {
		mkdir(repo("build", "qemu"))
		o := cat(lib, ".o")
		cmd: [dynamic]string
		append(&cmd, clang())
		append(&cmd, ..CORPUS_FLAGS)
		append(&cmd, "-ffreestanding", "-O1", "-c", src, "-o", o)
		must(..cmd[:])
		os.remove(lib)
		must(llvm_ar(), "rcs", lib, o)
		os.remove(o)
	}
	return lib
}

// Links riscv64 objects into a static musl executable with the host lld.
// Same link line as the census, plus libm, --no-relax and the atomic shim.
link :: proc(out: string, objs: []string) {
	sr := sysroot()
	if !exists_file(path(sr, "lib", "libc.a")) {
		die("no musl sysroot at %s (run the census or set SYSROOT)", sr)
	}
	cmd: [dynamic]string
	append(&cmd, lld(), "-static", "--no-relax", "-o", out)
	append(&cmd, path(sr, "lib", "crt1.o"), path(sr, "lib", "crti.o"))
	append(&cmd, ..objs)
	append(&cmd, path(sr, "lib", "libm.a"), path(sr, "lib", "libc.a"), libgcc(), atomic_shim())
	append(&cmd, path(sr, "lib", "crtn.o"))
	r := run(cmd[:])
	if !r.ok {
		fmt.eprintfln("link failed: %s", out)
		show(r.stderr, 30)
		die("")
	}
}

// docker command that runs a static riscv64 executable under qemu user mode.
// The repository and the executable's directory are mounted at their host
// paths and the working directory is kept when it is inside one of them, so
// paths in arguments keep working.
qemu_command :: proc(exe: string, args: []string, interactive: bool, emulator: []string = {"qemu-riscv64"}) -> []string {
	ensure_image()
	exe_abs := absolute(exe)
	exe_dir := dir_of(exe_abs)
	r := root()
	cmd: [dynamic]string
	append(&cmd, "docker", "run", "--rm")
	if interactive {
		append(&cmd, "-i")
	}
	append(&cmd, "-v", fmt.aprintf("%s:%s", r, r))
	if !strings.has_prefix(exe_abs, cat(r, "/")) {
		append(&cmd, "-v", fmt.aprintf("%s:%s", exe_dir, exe_dir))
	}
	cwd := absolute(".")
	wd := r
	if cwd == r || strings.has_prefix(cwd, cat(r, "/")) || strings.has_prefix(cwd, exe_dir) {
		wd = cwd
	}
	append(&cmd, "-w", wd, IMAGE)
	append(&cmd, ..emulator)
	append(&cmd, exe_abs)
	append(&cmd, ..args)
	return cmd[:]
}

// Runs under qemu and captures stdout, stderr and the exit code.
qemu_run :: proc(exe: string, args: []string = nil) -> Result {
	return run(qemu_command(exe, args, false))
}

// Runs under qemu with this process's stdin/stdout/stderr; returns the exit code.
qemu_run_inherit :: proc(exe: string, args: []string) -> int {
	return run_inherit(qemu_command(exe, args, true))
}

// Runs under the plugin-enabled qemu with the instruction-count plugin and
// returns the result plus the number of guest instructions executed
// (-1 if the plugin reported none). The plugin writes to qemu's log, which
// needs -d plugin; its "cpu 0 insns: N" / "total insns: N" lines are
// removed from stderr.
qemu_count :: proc(exe: string, args: []string = nil) -> (Result, i64) {
	r := run(qemu_command(exe, args, false, {"qemu-riscv64-plugins", "-d", "plugin", "-plugin", "/usr/local/lib/libinsn.so"}))
	n: i64 = -1
	kept := strings.builder_make()
	for line in strings.split_lines(r.stderr) {
		if strings.has_prefix(line, "total insns: ") {
			v, ok := strconv.parse_i64(strings.trim_space(line[len("total insns: "):]))
			if ok {
				n = v
			}
			continue
		}
		if strings.contains(line, " insns: ") {
			continue // per-cpu line
		}
		if line != "" {
			strings.write_string(&kept, line)
			strings.write_byte(&kept, '\n')
		}
	}
	r.stderr = strings.to_string(kept)
	return r, n
}

dir_of :: proc(p: string) -> string {
	i := strings.last_index_byte(p, '/')
	return p[:i] if i > 0 else "/"
}

exists_file :: proc(p: string) -> bool {
	return os.is_file(p)
}

// An order-independent text view of an object: disassembly with
// relocations, all relocation records, the contents of every .text*,
// .data* and .rodata* section, and the sorted symbol table. Mapping
// symbols ($x, $d) are dropped and section symbols are shown as plain local
// symbols, so llvm-mc's, clang's and our objects compare equal when their
// meaning is. With abi, also the e_flags line, the headers of all
// allocated sections plus .riscv.attributes and .note.GNU-stack (type,
// size, entry size, flags, alignment) and the RISC-V attributes.
object_view :: proc(obj: string, abi := false) -> string {
	sb := strings.builder_make()
	drop_header :: proc(s: string) -> string {
		// llvm-objdump starts with a blank line and "<file>: file format ...".
		lines := strings.split_lines(s)
		out := strings.builder_make()
		for line in lines {
			if strings.contains(line, "file format") {
				continue
			}
			strings.write_string(&out, line)
			strings.write_byte(&out, '\n')
		}
		return strings.trim_left(strings.to_string(out), "\n")
	}
	strings.write_string(&sb, drop_header(must(llvm_objdump(), "-dr", obj)))
	strings.write_string(&sb, drop_header(must(llvm_objdump(), "-r", obj)))

	headers := must(llvm_readelf(), "-S", "-W", obj)
	names: [dynamic]string
	for line in strings.split_lines(headers) {
		name, _ := section_header_fields(line)
		for prefix in ([]string{".text", ".data", ".rodata"}) {
			if strings.has_prefix(name, prefix) {
				append(&names, name)
			}
		}
	}
	slice.sort(names[:])
	for name in names {
		strings.write_string(&sb, drop_header(must(llvm_objdump(), "-s", "-j", name, obj)))
	}

	syms: [dynamic]string
	for line in strings.split_lines(must(llvm_objdump(), "-t", obj)) {
		if len(line) < 17 || !is_hex(line[:16]) {
			continue
		}
		if strings.contains(line, " $x") || strings.contains(line, " $d") {
			continue
		}
		// Section symbols carry a 'd' flag ("l    d  .text"); show them as
		// plain locals.
		l := line
		if len(l) > 25 && l[17:25] == "l    d  " {
			l = strings.concatenate({l[:17], "l       ", l[25:]})
		}
		append(&syms, l)
	}
	slice.sort(syms[:])
	for s in syms {
		strings.write_string(&sb, s)
		strings.write_byte(&sb, '\n')
	}

	if abi {
		for line in strings.split_lines(must(llvm_readelf(), "-h", obj)) {
			if strings.contains(line, "Flags:") {
				strings.write_string(&sb, strings.trim_space(line))
				strings.write_byte(&sb, '\n')
			}
		}
		// Section headers of allocated sections, .riscv.attributes and
		// .note.GNU-stack: name, type, size, entry size, flags, alignment
		// (no file offsets or section indices, which depend on order).
		special: [dynamic]string
		for line in strings.split_lines(headers) {
			name, fields := section_header_fields(line)
			// name type address off size es [flg] lk inf al
			if len(fields) < 9 {
				continue
			}
			flags := fields[6] if len(fields) == 10 else ""
			if strings.contains(flags, "A") || name == ".riscv.attributes" || name == ".note.GNU-stack" {
				append(&special, fmt.aprintf("%s %s size=%s es=%s flags=%s align=%s",
					name, fields[1], fields[4], fields[5], flags, fields[len(fields) - 1]))
			}
		}
		slice.sort(special[:])
		for s in special {
			strings.write_string(&sb, s)
			strings.write_byte(&sb, '\n')
		}
		for line in strings.split_lines(must(llvm_readelf(), "--arch-specific", obj)) {
			if strings.contains(line, "Tag") || strings.contains(line, "Value") {
				strings.write_string(&sb, strings.trim_space(line))
				strings.write_byte(&sb, '\n')
			}
		}
	}
	return strings.to_string(sb)
}

// "  [ 3] .text  PROGBITS ..." -> name ".text" and all fields (name first).
section_header_fields :: proc(line: string) -> (name: string, fields: []string) {
	close := strings.index(line, "] ")
	if !strings.has_prefix(strings.trim_left_space(line), "[") || close < 0 {
		return "", nil
	}
	fields = strings.fields(line[close + 2:])
	if len(fields) == 0 {
		return "", nil
	}
	return fields[0], fields
}

is_hex :: proc(s: string) -> bool {
	for c in transmute([]u8)s {
		if !((c >= '0' && c <= '9') || (c >= 'a' && c <= 'f')) {
			return false
		}
	}
	return true
}

// Writes the views of two objects to <out>/<name_a>.view / <name_b>.view and
// returns their unified diff ("" when equal).
compare_objects :: proc(a, b, out_dir: string, abi := false) -> string {
	va := path(out_dir, fmt.aprintf("%s.view", stem_of(a)))
	vb := path(out_dir, fmt.aprintf("%s.view", stem_of(b)))
	if va == vb {
		vb = cat(vb, ".2")
	}
	write_text(va, object_view(a, abi))
	write_text(vb, object_view(b, abi))
	return diff_files(va, vb)
}

stem_of :: proc(p: string) -> string {
	b := p[strings.last_index_byte(p, '/') + 1:]
	if i := strings.last_index_byte(b, '.'); i > 0 {
		return b[:i]
	}
	return b
}

// Runs under qemu with the block-profile plugin (tests/qemu/tbprof.c); the
// profile ("<pc hex> <insns> <count>" per block) is written to `out`, which
// must be inside the repository (mounted in the container).
qemu_profile :: proc(exe: string, args: []string, out: string) -> Result {
	plugin := fmt.aprintf("/usr/local/lib/libtbprof.so,out=%s", out) // out: an absolute path
	return run(qemu_command(exe, args, false, {"qemu-riscv64-plugins", "-plugin", plugin}))
}
