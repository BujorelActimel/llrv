package rv64

// Global variables: section choice and initializer bytes (checkpoint 3 of
// docs/codegen-roadmap.md).
//
// Section choice follows LLVM's ELF rules for a static (non-PIC) build
// (TargetLoweringObjectFile::getKindForGlobal and the ELF section names),
// so our objects lay out data exactly like llc's:
//   - writable, all-zero initializer             -> .bss
//   - writable otherwise                         -> .data
//   - constant holding an address                -> .rodata (static model:
//     the linker resolves the addresses, nothing is left for run time)
//   - constant without unnamed_addr              -> .rodata (needs a unique
//     address, so it cannot be merged)
//   - unnamed_addr constant, i8/i16/i32 array ending in its only zero
//                                                -> .rodata.str<w>.<align>
//   - unnamed_addr constant of 4/8/16/32 bytes   -> .rodata.cst<size>
//   - other unnamed_addr constants               -> .rodata
// Within a section, globals follow module order, each at its alignment.

import "core:fmt"

import "../../ir"
import "../../obj"

@(private)
Data_Section :: struct {
	name:    string,
	kind:    obj.Section_Kind,
	entsize: u64,
	strings: bool,
}

emit_global_var :: proc(cg: ^Codegen, g: ^ir.Global, sym: obj.Symbol_Id) {
	m := cg.m
	ty := m.types[g.type]
	align := global_align(m, g)
	ds := select_section(cg, g, align)

	sec, found := obj.find_section(cg.o, ds.name)
	if !found {
		sec = obj.add_section(cg.o, ds.name, ds.kind, 1, ds.entsize, ds.strings)
	}
	obj.align_section(cg.o, sec, u64(align))
	off := obj.section_size(cg.o, sec)
	if ds.kind == .Bss {
		obj.reserve_bss(cg.o, sec, ty.size)
	} else {
		write_const(cg, sec, g.init, g.type, g)
		if got := obj.section_size(cg.o, sec) - off; got != ty.size {
			cg_fail("@%s: initializer is %d bytes, type is %d", g.name, got, ty.size)
		}
	}
	s := &cg.o.symbols[sym]
	s.section = sec
	s.value = off
	s.size = ty.size
}

// LLVM's DataLayout::getPreferredAlign for a global: the explicit
// alignment raised to the type's alignment; without an explicit alignment,
// globals larger than 128 bits get at least 16.
@(private)
global_align :: proc(m: ^ir.Module, g: ^ir.Global) -> u32 {
	ty := m.types[g.type]
	if g.align != 0 {
		return max(g.align, ty.align)
	}
	if ty.size * 8 > 128 && ty.align < 16 {
		return 16
	}
	return ty.align
}

@(private)
select_section :: proc(cg: ^Codegen, g: ^ir.Global, align: u32) -> Data_Section {
	if .Constant not_in g.flags {
		if const_is_null(cg.m, g.init) {
			return {name = ".bss", kind = .Bss}
		}
		return {name = ".data", kind = .Data}
	}
	if needs_relocation(cg.m, g.init) || .Unnamed_Addr not_in g.flags {
		return {name = ".rodata", kind = .Rodata}
	}
	if w, ok := null_terminated_string(cg.m, g.init, g.type); ok {
		return {name = fmt.aprintf(".rodata.str%d.%d", w, align), kind = .Rodata, entsize = u64(w), strings = true}
	}
	switch size := cg.m.types[g.type].size; size {
	case 4, 8, 16, 32:
		return {name = fmt.aprintf(".rodata.cst%d", size), kind = .Rodata, entsize = size}
	}
	return {name = ".rodata", kind = .Rodata}
}

@(private)
const_of :: proc(m: ^ir.Module, v: ir.Value) -> ^ir.Const {
	if ir.value_tag(v) != .Const {
		return nil
	}
	return &m.consts[ir.value_index(v)]
}

// All bits zero (not -0.0, not an address), or undef: LLVM's isNullOrUndef,
// which decides whether a writable global goes to .bss.
@(private)
const_is_null :: proc(m: ^ir.Module, v: ir.Value) -> bool {
	c := const_of(m, v)
	if c == nil {
		return false
	}
	switch c.kind {
	case .Int, .Float:
		return c.val == 0
	case .Null, .Zero, .Undef:
		return true
	case .Str:
		for b in ir.const_bytes(m, c) {
			if b != 0 {
				return false
			}
		}
		return true
	case .Array, .Struct:
		for op in ir.const_operands(m, c) {
			if !const_is_null(m, op) {
				return false
			}
		}
		return true
	case .Gep, .Int_To_Ptr, .Ptr_To_Int:
		return false
	}
	return false
}

// True if the value contains an address the linker has to fill in.
@(private)
needs_relocation :: proc(m: ^ir.Module, v: ir.Value) -> bool {
	if ir.value_tag(v) == .Global {
		return true
	}
	c := const_of(m, v)
	if c == nil {
		return false
	}
	switch c.kind {
	case .Gep, .Ptr_To_Int:
		return true
	case .Int_To_Ptr, .Array, .Struct:
		for op in ir.const_operands(m, c) {
			if needs_relocation(m, op) {
				return true
			}
		}
	case .Int, .Float, .Null, .Zero, .Undef, .Str:
	}
	return false
}

// LLVM's IsNullTerminatedString: an array of i8, i16 or i32 whose last
// element is its only zero (or a [1 x iN] zeroinitializer). Returns the
// element width in bytes.
@(private)
null_terminated_string :: proc(m: ^ir.Module, v: ir.Value, t: ir.Type_Id) -> (int, bool) {
	ty := m.types[t]
	if ty.kind != .Array || m.types[ty.elem].kind != .Int {
		return 0, false
	}
	width := m.types[ty.elem].width
	if width != 8 && width != 16 && width != 32 {
		return 0, false
	}
	c := const_of(m, v)
	if c == nil {
		return 0, false
	}
	#partial switch c.kind {
	case .Zero:
		return int(width / 8), ty.count == 1
	case .Str:
		b := ir.const_bytes(m, c)
		if len(b) == 0 || b[len(b) - 1] != 0 {
			return 0, false
		}
		for x in b[:len(b) - 1] {
			if x == 0 {
				return 0, false
			}
		}
		return 1, true
	case .Array:
		ops := ir.const_operands(m, c)
		if len(ops) == 0 {
			return 0, false
		}
		for op, i in ops {
			e := const_of(m, op)
			if e == nil || e.kind != .Int {
				return 0, false
			}
			if (e.val == 0) != (i == len(ops) - 1) {
				return 0, false
			}
		}
		return int(width / 8), true
	}
	return 0, false
}

// Appends the bytes of constant v (of type t) to section sec, recording
// relocations for addresses.
@(private)
write_const :: proc(cg: ^Codegen, sec: obj.Section_Id, v: ir.Value, t: ir.Type_Id, g: ^ir.Global) {
	m := cg.m
	o := cg.o
	ty := m.types[t]
	if ir.value_tag(v) == .Global {
		reloc_here(cg, sec, cg.syms[ir.value_index(v)], 0, t, g)
		return
	}
	c := const_of(m, v)
	if c == nil {
		cg_fail("@%s: unsupported initializer operand", g.name)
	}
	switch c.kind {
	case .Int:
		val := c.val
		if ty.width < 64 {
			val &= (u64(1) << ty.width) - 1 // i1 true is 1, not 0xff
		}
		write_le(o, sec, val, ty.size)
	case .Float:
		if ty.kind == .Float {
			write_le(o, sec, u64(transmute(u32)f32(transmute(f64)c.val)), 4)
		} else {
			write_le(o, sec, c.val, 8)
		}
	case .Null, .Zero, .Undef: // undef: any value; zeros, as llc writes
		write_zeros(o, sec, ty.size)
	case .Str:
		obj.append_bytes(o, sec, ir.const_bytes(m, c))
	case .Array:
		for op in ir.const_operands(m, c) {
			write_const(cg, sec, op, ty.elem, g)
		}
	case .Struct:
		start := obj.section_size(o, sec)
		members := ir.type_members(m, t)
		for op, i in ir.const_operands(m, c) {
			field := start + ir.field_offset(m, t, i)
			write_zeros(o, sec, field - obj.section_size(o, sec))
			write_const(cg, sec, op, members[i], g)
		}
		write_zeros(o, sec, start + ty.size - obj.section_size(o, sec))
	case .Gep:
		sym, addend := const_address(cg, v, g.name)
		reloc_here(cg, sec, sym, addend, t, g)
	case .Ptr_To_Int:
		if ty.size != 8 {
			cg_fail("@%s: ptrtoint to a type narrower than 64 bits in an initializer", g.name)
		}
		sym, addend := const_address(cg, ir.const_operands(m, c)[0], g.name)
		reloc_here(cg, sec, sym, addend, t, g)
	case .Int_To_Ptr:
		op := const_of(m, ir.const_operands(m, c)[0])
		if op == nil || op.kind != .Int {
			cg_fail("@%s: inttoptr of a non-integer in an initializer", g.name)
		}
		write_le(o, sec, op.val, 8)
	}
}

// A global's address plus a constant offset: a global, or a getelementptr
// constant expression on one (possibly nested).
// `ctx` names the global or function for error messages.
const_address :: proc(cg: ^Codegen, v: ir.Value, ctx: string) -> (obj.Symbol_Id, i64) {
	m := cg.m
	if ir.value_tag(v) == .Global {
		return cg.syms[ir.value_index(v)], 0
	}
	c := const_of(m, v)
	if c == nil || c.kind != .Gep {
		cg_fail("@%s: unsupported address expression", ctx)
	}
	ops := ir.const_operands(m, c)
	sym, off := const_address(cg, ops[0], ctx)
	cur := ir.Type_Id(c.val) // source element type
	for idx_v, k in ops[1:] {
		idx_c := const_of(m, idx_v)
		if idx_c == nil || idx_c.kind != .Int {
			cg_fail("@%s: non-constant index in a getelementptr constant", ctx)
		}
		idx := i64(idx_c.val)
		if k == 0 {
			off += idx * i64(m.types[cur].size)
			continue
		}
		cty := m.types[cur]
		#partial switch cty.kind {
		case .Struct:
			off += i64(ir.field_offset(m, cur, int(idx)))
			cur = ir.type_members(m, cur)[idx]
		case .Array:
			off += idx * i64(m.types[cty.elem].size)
			cur = cty.elem
		case:
			cg_fail("@%s: getelementptr into a non-aggregate type", ctx)
		}
	}
	return sym, off
}

// 8 zero bytes and an R_RISCV_64 for sym + addend.
@(private)
reloc_here :: proc(cg: ^Codegen, sec: obj.Section_Id, sym: obj.Symbol_Id, addend: i64, t: ir.Type_Id, g: ^ir.Global) {
	if cg.m.types[t].size != 8 {
		cg_fail("@%s: address stored in a %d-byte field", g.name, cg.m.types[t].size)
	}
	at := obj.append_u64(cg.o, sec, 0)
	obj.add_reloc(cg.o, sec, at, .R_64, sym, addend)
}

@(private)
write_le :: proc(o: ^obj.Object, sec: obj.Section_Id, v: u64, size: u64) {
	buf: [8]u8
	for i in 0 ..< size {
		buf[i] = u8(v >> (8 * i))
	}
	obj.append_bytes(o, sec, buf[:size])
}

@(private)
write_zeros :: proc(o: ^obj.Object, sec: obj.Section_Id, n: u64) {
	@(static) zeros: [256]u8
	left := n
	for left > 0 {
		k := min(left, len(zeros))
		obj.append_bytes(o, sec, zeros[:k])
		left -= k
	}
}
