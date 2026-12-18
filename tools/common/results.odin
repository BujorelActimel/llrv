package common

// Benchmark results as flat rows, one per raw number, in
// build/results/<name>.tsv (tab-separated): section, item, build, value.
// Values are kept as text; tools/report computes every ratio from the raw
// numbers, so all tables use the same definitions. Each file starts with
// meta rows (commit, whether the tree had changes, date), so the report can
// tell results of different builds apart.

import "core:fmt"
import "core:strconv"
import "core:strings"

Result_Row :: struct {
	section, item, build, value: string,
}

Results :: struct {
	name: string,
	rows: [dynamic]Result_Row,
}

// The commit, "+" appended when tracked files have changes.
git_commit :: proc() -> string {
	r := run({"git", "-C", root(), "rev-parse", "--short", "HEAD"})
	c := strings.trim_space(r.stdout) if r.ok else "unknown"
	st := run({"git", "-C", root(), "status", "--porcelain", "--untracked-files=no"})
	if st.ok && strings.trim_space(st.stdout) != "" {
		return cat(c, "+")
	}
	return c
}

results_begin :: proc(name: string) -> Results {
	r := Results{name = name}
	date := run({"date", "-u", "+%Y-%m-%d %H:%M UTC"})
	result(&r, "meta", "commit", "", git_commit())
	result(&r, "meta", "date", "", strings.trim_space(date.stdout))
	return r
}

// Tabs and newlines in a value would break the row; they become spaces.
result :: proc(r: ^Results, section, item, build, value: string) {
	v, _ := strings.replace_all(value, "\t", " ")
	v, _ = strings.replace_all(v, "\n", " ")
	append(&r.rows, Result_Row{section, item, build, v})
}

result_f :: proc(r: ^Results, section, item, build: string, value: f64) {
	result(r, section, item, build, fmt.aprintf("%.6g", value))
}

result_i :: proc(r: ^Results, section, item, build: string, value: i64) {
	result(r, section, item, build, fmt.aprint(value))
}

results_path :: proc(name: string) -> string {
	return repo("build", "results", cat(name, ".tsv"))
}

results_write :: proc(r: ^Results) {
	mkdir(repo("build", "results"))
	sb := strings.builder_make()
	for row in r.rows {
		fmt.sbprintf(&sb, "%s\t%s\t%s\t%s\n", row.section, row.item, row.build, row.value)
	}
	write_text(results_path(r.name), strings.to_string(sb))
}

// The rows of build/results/<name>.tsv, nil if there is no such file.
results_read :: proc(name: string) -> []Result_Row {
	p := results_path(name)
	if !exists_file(p) {
		return nil
	}
	rows: [dynamic]Result_Row
	for line in strings.split_lines(read_text(p)) {
		f := strings.split(line, "\t")
		if len(f) == 4 {
			append(&rows, Result_Row{f[0], f[1], f[2], f[3]})
		}
	}
	return rows[:]
}

// The value of (section, item, build) as a number; ok false if absent.
result_num :: proc(rows: []Result_Row, section, item, build: string) -> (f64, bool) {
	for row in rows {
		if row.section == section && row.item == item && row.build == build {
			return strconv.parse_f64(row.value)
		}
	}
	return 0, false
}

result_text :: proc(rows: []Result_Row, section, item, build: string) -> string {
	for row in rows {
		if row.section == section && row.item == item && row.build == build {
			return row.value
		}
	}
	return ""
}

// Bytes of executable code (sections with SHF_EXECINSTR) in an ELF64
// relocatable or executable; 0 if the file is not ELF64.
elf_text_bytes :: proc(p: string) -> i64 {
	data := transmute([]u8)read_text(p)
	if len(data) < 0x40 || string(data[:4]) != "\x7fELF" || data[4] != 2 {
		return 0
	}
	u16le :: proc(b: []u8, o: int) -> u64 { return u64(b[o]) | u64(b[o + 1]) << 8 }
	u64le :: proc(b: []u8, o: int) -> u64 {
		v: u64
		for i in 0 ..< 8 { v |= u64(b[o + i]) << (8 * u64(i)) }
		return v
	}
	shoff := int(u64le(data, 0x28))
	shentsize := int(u16le(data, 0x3A))
	shnum := int(u16le(data, 0x3C))
	total: i64
	for i in 0 ..< shnum {
		h := shoff + i * shentsize
		if h + 0x28 > len(data) {
			break
		}
		SHF_EXECINSTR :: 0x4
		if u64le(data, h + 0x08) & SHF_EXECINSTR != 0 {
			total += i64(u64le(data, h + 0x20))
		}
	}
	return total
}
