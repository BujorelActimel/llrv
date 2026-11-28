package main

// Global data test (checkpoint 3 of docs/codegen-roadmap.md). For every
// tests/data/*.ll, compiles it with `llc -O0 -filetype=obj` and with llrv,
// and compares the objects (normalized view, with section headers, e_flags
// and attributes): same sections and flags, same bytes at the same
// offsets, same symbols and relocations.
//
// With the census corpus present (census/work/out), every corpus .ll is
// also checked as a data-only module: function definitions are rewritten to
// declarations (internal/private linkage dropped, since a declaration
// cannot have it), so both compilers see exactly the corpus's globals.
//
// Usage: datatest     (run through `make test-data`)
// Env:   LLRV (default build/llrv-debug), LLC, LLVM_OBJDUMP, LLVM_READELF

import "core:fmt"
import "core:os"
import "core:strings"

import "../common"

main :: proc() {
	llrv := common.env("LLRV", common.repo("build", "llrv-debug"))
	llc := common.env("LLC", "llc")
	out := common.repo("build", "data")
	common.mkdir(out)
	fail := false
	inputs: [dynamic]string
	append(&inputs, ..common.find_files(common.repo("tests", "data"), ".ll"))
	corpus := common.repo("census", "work", "out")
	if os.is_dir(corpus) {
		dir := common.path(out, "corpus")
		common.mkdir(dir)
		for ll in common.find_files(corpus, ".ll") {
			dst := common.path(dir, common.cat(common.stem_of(ll), ".ll"))
			common.write_text(dst, data_only(common.read_text(ll)))
			append(&inputs, dst)
		}
	} else {
		fmt.println("note: no census corpus, checking tests/data only")
	}
	for ll in inputs {
		name := common.stem_of(ll)
		ref := common.path(out, common.cat(name, "_llc.o"))
		ours := common.path(out, common.cat(name, ".o"))
		r := common.run({llc, "-O0", "-filetype=obj", "-mtriple=riscv64-unknown-linux-musl",
			"-mattr=+m,+d,-relax", "-relocation-model=static", "-code-model=medium", ll, "-o", ref})
		if !r.ok {
			fmt.printfln("FAIL llc %s", ll)
			common.show(r.stderr, 10)
			fail = true
			continue
		}
		r = common.run({llrv, ll, "-o", ours})
		if !r.ok {
			fmt.printfln("FAIL llrv %s", ll)
			common.show(r.stderr, 10)
			fail = true
			continue
		}
		if d := common.compare_objects(ref, ours, out, abi = true); d == "" {
			fmt.printfln("ok   %s matches llc", name)
		} else {
			fmt.print(common.head(d, 60))
			fmt.printfln("FAIL %s differs from llc (diff above: - llc, + ours)", name)
			fail = true
		}
	}
	os.exit(1 if fail else 0)
}

// The module with every function definition turned into a declaration.
data_only :: proc(src: string) -> string {
	sb := strings.builder_make()
	in_body := false
	for line in strings.split_lines(src) {
		if in_body {
			if line == "}" {
				in_body = false
			}
			continue
		}
		if strings.has_prefix(line, "define ") {
			h := strings.trim_suffix(strings.trim_right_space(line), "{")
			h = strings.trim_right_space(h)
			h = strings.concatenate({"declare ", h[len("define "):]})
			for linkage in ([]string{"internal ", "private "}) {
				h, _ = strings.replace(h, linkage, "", 1)
			}
			// drop parameter names (" %0", " %x"): llrv's parser does not
			// accept them in declarations
			for {
				i := strings.index(h, " %")
				if i < 0 {
					break
				}
				j := i + 2
				for j < len(h) && h[j] != ',' && h[j] != ')' {
					j += 1
				}
				h = strings.concatenate({h[:i], h[j:]})
			}
			strings.write_string(&sb, h)
			strings.write_byte(&sb, '\n')
			in_body = true
			continue
		}
		strings.write_string(&sb, line)
		strings.write_byte(&sb, '\n')
	}
	return strings.to_string(sb)
}
