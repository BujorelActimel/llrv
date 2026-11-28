package rv64

// Instruction selection: ir.Function -> MFunction on virtual registers
// (docs/codegen-roadmap.md, section 3).
//
// Every IR instruction with a result gets its vreg before any code is
// selected, because a use can appear in a block printed before its
// definition. IR blocks map one to one to MIR blocks, in layout order.
// Anything not handled yet stops compilation with the opcode and function
// name; nothing is skipped.
//
// Value representation (docs/decisions.md, 2026-11-28): i8/i16/i32 values
// are kept sign-extended to 64 bits, i1 is 0 or 1, i64 and ptr use all
// bits.

import "core:fmt"

import "../../ir"

Isel :: struct {
	cg:      ^Codegen,
	m:       ^ir.Module,
	f:       ^ir.Function,
	g:       ^ir.Global,
	mf:      ^MFunction,
	vreg_of: []Reg, // per IR instruction id; NO_REG for instructions without a result
	block:   []u32, // IR block id -> MIR block
}

class_of :: proc(m: ^ir.Module, t: ir.Type_Id) -> Reg_Class {
	return .Fp if ir.is_fp(m, t) else .Int
}

isel_function :: proc(cg: ^Codegen, f: ^ir.Function, id: u32) -> ^MFunction {
	m := cg.m
	g := &m.globals[f.global]
	mf := new(MFunction)
	mf.name = g.name
	mf.sym = cg.syms[f.global]
	mf.id = id
	s := Isel{cg = cg, m = m, f = f, g = g, mf = mf}

	if len(ir.type_members(m, g.type)) > 0 {
		cg_fail("@%s: functions with parameters are not supported yet", g.name)
	}

	s.vreg_of = make([]Reg, len(f.insts), context.temp_allocator)
	for &inst, i in f.insts {
		s.vreg_of[i] = NO_REG
		if f.nodes[i].block == ir.NO_INDEX {
			continue // removed
		}
		if t := ir.result_type(&inst); t != ir.T_VOID {
			s.vreg_of[i] = new_vreg(mf, class_of(m, t))
		}
	}
	s.block = make([]u32, len(f.blocks), context.temp_allocator)
	for bi := f.first_block; bi != ir.NO_INDEX; bi = f.blocks[bi].next {
		s.block[bi] = new_block(mf)
	}

	for bi := f.first_block; bi != ir.NO_INDEX; bi = f.blocks[bi].next {
		begin_block(mf, s.block[bi])
		for ii := f.blocks[bi].first; ii != ir.NO_INDEX; ii = f.nodes[ii].next {
			select_inst(&s, ii)
		}
	}
	return mf
}

@(private)
isel_fail :: proc(s: ^Isel, format: string, args: ..any) -> ! {
	cg_fail("isel: @%s: %s", s.g.name, fmt.tprintf(format, ..args))
}

// An IR value in a register. Constants and global addresses are
// materialized at every use (-O0 quality; no caching).
use :: proc(s: ^Isel, v: ir.Value) -> Reg {
	m := s.m
	idx := ir.value_index(v)
	switch ir.value_tag(v) {
	case .Inst:
		r := s.vreg_of[idx]
		if r == NO_REG {
			isel_fail(s, "use of an instruction without a result")
		}
		return r
	case .Const:
		c := &m.consts[idx]
		#partial switch c.kind {
		case .Int:
			// c.val is sign-extended from the type width, which is the
			// representation, except i1: true is 1, not -1.
			val := i64(c.val)
			if m.types[c.type].width == 1 {
				val &= 1
			}
			r := new_vreg(s.mf, .Int)
			push(s.mf, mk_li(r, val))
			return r
		case .Null, .Zero:
			if ir.is_fp(m, c.type) {
				r := new_vreg(s.mf, .Fp)
				push(s.mf, mk_r1(.Fmv_D_X if c.type == ir.T_DOUBLE else .Fmv_W_X, r, ZERO))
				return r
			}
			r := new_vreg(s.mf, .Int)
			push(s.mf, mk_li(r, 0))
			return r
		case .Float:
			bits := i64(c.val)
			op := Op.Fmv_D_X
			if c.type == ir.T_FLOAT {
				bits = i64(transmute(u32)f32(transmute(f64)c.val))
				op = .Fmv_W_X
			}
			t := new_vreg(s.mf, .Int)
			push(s.mf, mk_li(t, bits))
			r := new_vreg(s.mf, .Fp)
			push(s.mf, mk_r1(op, r, t))
			return r
		}
		isel_fail(s, "unsupported constant operand (%v)", c.kind)
	case .Global:
		r := new_vreg(s.mf, .Int)
		push(s.mf, mk_la(r, s.cg.syms[idx]))
		return r
	case .Arg:
		isel_fail(s, "parameters are not supported yet")
	case .Block, .Local_Num, .Local_Name:
	}
	isel_fail(s, "unsupported operand")
}

@(private)
select_inst :: proc(s: ^Isel, ii: u32) {
	inst := &s.f.insts[ii]
	#partial switch inst.op {
	case .Ret:
		select_ret(s, inst)
	case .Alloca:
		select_alloca(s, ii, inst)
	case .Load:
		select_load(s, ii, inst)
	case .Store:
		select_store(s, inst)
	case:
		isel_fail(s, "unsupported instruction '%s'", ir.OPCODE_NAMES[inst.op])
	}
}

@(private)
select_ret :: proc(s: ^Isel, inst: ^ir.Inst) {
	v := inst.ops[0]
	if v == ir.NONE {
		push(s.mf, mk_ret())
		return
	}
	m := s.m
	t := ir.value_type(m, s.f, v)
	r := use(s, v)
	if ir.is_fp(m, t) {
		push(s.mf, mk_mv(FA0, r))
		push(s.mf, mk_ret(RET_FA0))
		return
	}
	// zeroext return of a narrow integer: the caller relies on the upper
	// bits being zero. (signext is the value representation already.)
	ty := m.types[t]
	if .Zeroext in s.g.ret_attrs && ty.kind == .Int && ty.width < 64 {
		r = zero_extend(s, r, ty.width)
	}
	push(s.mf, mk_mv(A0, r))
	push(s.mf, mk_ret(RET_A0))
}

// The low `width` bits of r, zero-extended to 64.
zero_extend :: proc(s: ^Isel, r: Reg, width: u32) -> Reg {
	d := new_vreg(s.mf, .Int)
	if width <= 11 {
		push(s.mf, mk_i(.Andi, d, r, (i64(1) << width) - 1))
		return d
	}
	t := new_vreg(s.mf, .Int)
	push(s.mf, mk_i(.Slli, t, r, i64(64 - width)))
	push(s.mf, mk_i(.Srli, d, t, i64(64 - width)))
	return d
}

// Alignment in bytes from an IR align field (log2 + 1, 0 = none).
ir_align :: proc(a: u8) -> u32 {
	return 0 if a == 0 else u32(1) << (a - 1)
}

// Every alloca is static (census: no dynamic allocas; the parser rejects
// them), so it is a frame object. Its value is the object's address.
@(private)
select_alloca :: proc(s: ^Isel, ii: u32, inst: ^ir.Inst) {
	ty := s.m.types[inst.type]
	align := max(ty.align, ir_align(inst.align), 1)
	obj := new_frame_object(s.mf, max(ty.size, 1), align)
	push(s.mf, mk_frame(mk_i(.Addi, s.vreg_of[ii], NO_REG, 0), obj))
}

// Load and store opcodes by type. Loads keep the value representation:
// lb/lh/lw sign-extend, i1 (stored as 0 or 1) is loaded with lbu.
@(private)
mem_ops :: proc(s: ^Isel, t: ir.Type_Id) -> (load, store: Op) {
	ty := s.m.types[t]
	#partial switch ty.kind {
	case .Int:
		switch ty.width {
		case 1:  return .Lbu, .Sb
		case 8:  return .Lb, .Sb
		case 16: return .Lh, .Sh
		case 32: return .Lw, .Sw
		case 64: return .Ld, .Sd
		}
	case .Ptr:
		return .Ld, .Sd
	case .Float:
		return .Flw, .Fsw
	case .Double:
		return .Fld, .Fsd
	}
	isel_fail(s, "load or store of unsupported type (kind %v, %d bytes)", ty.kind, ty.size)
}

// Atomic accesses: all are monotonic in the corpus and lower to plain
// loads and stores (docs/decisions.md, 2026-10-27/28). Volatile accesses are
// emitted like any other and never dropped or merged.
@(private)
check_ordering :: proc(s: ^Isel, inst: ^ir.Inst) {
	ord := ir.Ordering(inst.sub)
	if ord != .Not_Atomic && ord != .Unordered && ord != .Monotonic {
		isel_fail(s, "atomic %s with ordering %s is not supported", ir.OPCODE_NAMES[inst.op], ir.ORDERING_NAMES[ord])
	}
}

@(private)
select_load :: proc(s: ^Isel, ii: u32, inst: ^ir.Inst) {
	check_ordering(s, inst)
	op, _ := mem_ops(s, inst.type)
	push(s.mf, mk_i(op, s.vreg_of[ii], use(s, inst.ops[0]), 0))
}

@(private)
select_store :: proc(s: ^Isel, inst: ^ir.Inst) {
	check_ordering(s, inst)
	_, op := mem_ops(s, ir.value_type(s.m, s.f, inst.ops[0]))
	value := use(s, inst.ops[0])
	push(s.mf, mk_store(op, value, use(s, inst.ops[1]), 0))
}
