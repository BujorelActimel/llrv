package common

// Shared helpers for the repository's tools (tools/*): locating the
// repository, running external commands, files, and the riscv64 toolchain
// steps several tools need (Docker image, linking, running under qemu,
// normalized object dumps).
//
// Tools are short-lived programs: they allocate freely from the default
// allocator and never free. Errors end the program with die().

import "core:fmt"
import "core:os"
import "core:slice"
import "core:strings"

die :: proc(format: string, args: ..any) -> ! {
	fmt.eprintfln(format, ..args)
	os.exit(1)
}

// The repository root: the closest directory above the executable, or
// failing that above the working directory, that holds src/main.odin.
root :: proc() -> string {
	@(static) cached: string
	if cached != "" {
		return cached
	}
	find :: proc(start: string) -> (string, bool) {
		dir := start
		for _ in 0 ..< 32 {
			if os.exists(path(dir, "src", "main.odin")) {
				return dir, true
			}
			parent := os.dir(dir)
			if parent == dir || parent == "" {
				break
			}
			dir = parent
		}
		return "", false
	}
	if exe_dir, err := os.get_executable_directory(context.allocator); err == nil {
		if r, ok := find(exe_dir); ok {
			cached = r
			return r
		}
	}
	if cwd, err := os.get_working_directory(context.allocator); err == nil {
		if r, ok := find(cwd); ok {
			cached = r
			return r
		}
	}
	die("cannot find the repository root (a directory with src/main.odin)")
}

// Concatenates strings.
cat :: proc(parts: ..string) -> string {
	return strings.concatenate(parts)
}

// Joins path elements with '/'.
path :: proc(elems: ..string) -> string {
	p, err := os.join_path(elems, context.allocator)
	if err != nil {
		die("join_path: %v", err)
	}
	return p
}

// Path relative to the repository root.
repo :: proc(elems: ..string) -> string {
	all := make([]string, len(elems) + 1)
	all[0] = root()
	copy(all[1:], elems)
	return path(..all)
}

absolute :: proc(p: string) -> string {
	a, err := os.get_absolute_path(p, context.allocator)
	if err != nil {
		die("cannot resolve '%s': %v", p, err)
	}
	return a
}

// Environment variable, or def when unset or empty.
env :: proc(key, def: string) -> string {
	v, ok := os.lookup_env(key, context.allocator)
	return v if ok && v != "" else def
}

read_text :: proc(p: string) -> string {
	data, err := os.read_entire_file(p, context.allocator)
	if err != nil {
		die("cannot read '%s': %v", p, err)
	}
	return string(data)
}

write_file :: proc(p: string, data: []u8) {
	if err := os.write_entire_file(p, data); err != nil {
		die("cannot write '%s': %v", p, err)
	}
}

write_text :: proc(p: string, s: string) {
	write_file(p, transmute([]u8)s)
}

mkdir :: proc(p: string) {
	if err := os.make_directory_all(p); err != nil && err != .Exist {
		die("cannot create '%s': %v", p, err)
	}
}

// Removes and recreates a directory.
fresh_dir :: proc(p: string) -> string {
	os.remove_all(p)
	mkdir(p)
	return p
}

// True if a is missing or older than b.
older :: proc(a, b: string) -> bool {
	ia, ea := os.stat(a, context.allocator)
	if ea != nil {
		return true
	}
	ib, eb := os.stat(b, context.allocator)
	if eb != nil {
		die("cannot stat '%s': %v", b, eb)
	}
	return ia.modification_time._nsec < ib.modification_time._nsec
}

// Files under dir (recursively) whose name ends in suffix, sorted.
find_files :: proc(dir, suffix: string) -> []string {
	out: [dynamic]string
	walk :: proc(dir, suffix: string, out: ^[dynamic]string) {
		infos, err := os.read_all_directory_by_path(dir, context.allocator)
		if err != nil {
			die("cannot list '%s': %v", dir, err)
		}
		for fi in infos {
			p := path(dir, fi.name)
			if fi.type == .Directory {
				walk(p, suffix, out)
			} else if strings.has_suffix(fi.name, suffix) {
				append(out, p)
			}
		}
	}
	walk(dir, suffix, &out)
	slice.sort(out[:])
	return out[:]
}

// First n lines of s (all if fewer).
head :: proc(s: string, n: int) -> string {
	end := 0
	for _ in 0 ..< n {
		i := strings.index_byte(s[end:], '\n')
		if i < 0 {
			return s
		}
		end += i + 1
	}
	return s[:end]
}

// Prints the first n lines of s to stderr, indented.
show :: proc(s: string, n: int) {
	for line in strings.split_lines(strings.trim_right(head(s, n), "\n")) {
		fmt.eprintfln("    %s", line)
	}
}
