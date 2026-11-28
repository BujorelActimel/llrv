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
import "../../obj"

Isel :: struct {
	cg:      ^Codegen,
	m:       ^ir.Module,
	f:       ^ir.Function,
	g:       ^ir.Global,
	mf:      ^MFunction,
	vreg_of: []Reg, // per IR instruction id; NO_REG for instructions without a result
	block:   []u32, // IR block id -> MIR block
	args:    []Reg, // per parameter
	edges:   [dynamic]Edge, // split critical edges, filled after the IR blocks
}

// A MIR block created for the edge pred -> succ (IR block ids) of a
// conditional branch into a block with phis: it holds that edge's phi
// copies and jumps to succ.
Edge :: struct {
	mblock: u32,
	pred:   u32,
	succ:   u32,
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

	first := true
	for bi := f.first_block; bi != ir.NO_INDEX; bi = f.blocks[bi].next {
		begin_block(mf, s.block[bi])
		if first {
			copy_params(&s)
			first = false
		}
		for ii := f.blocks[bi].first; ii != ir.NO_INDEX; ii = f.nodes[ii].next {
			select_inst(&s, ii, bi)
		}
	}
	// Split edges go after all IR blocks; each ends in an explicit jump.
	for i := 0; i < len(s.edges); i += 1 {
		e := s.edges[i]
		begin_block(mf, e.mblock)
		phi_copies(&s, e.pred, e.succ)
		push(mf, mk_j(s.block[e.succ]))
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
		return s.args[idx]
	case .Block, .Local_Num, .Local_Name:
	}
	isel_fail(s, "unsupported operand")
}

@(private)
select_inst :: proc(s: ^Isel, ii: u32, bi: u32) {
	inst := &s.f.insts[ii]
	#partial switch inst.op {
	case .Add, .Sub, .Mul, .SDiv, .UDiv, .SRem, .URem, .Shl, .LShr, .AShr, .And, .Or, .Xor:
		select_int_binary(s, ii, inst)
	case .ICmp:
		select_icmp(s, ii, inst)
	case .Select:
		select_select(s, ii, inst)
	case .Phi:
		// lowered as copies at the end of each predecessor (phi_copies)
	case .Br:
		phi_copies(s, bi, ir.value_index(inst.ops[0]))
		push(s.mf, mk_j(s.block[ir.value_index(inst.ops[0])]))
	case .Cond_Br:
		select_cond_br(s, inst, bi)
	case .Ret:
		select_ret(s, inst)
	case .Alloca:
		select_alloca(s, ii, inst)
	case .Load:
		select_load(s, ii, inst)
	case .Store:
		select_store(s, inst)
	case .Call:
		select_call(s, ii, inst)
	case .Trunc, .ZExt, .SExt:
		select_int_cast(s, ii, inst)
	case .Unreachable:
		push(s.mf, mk_fixed(.Ebreak))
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

// --- calling convention (lp64d, scalars only: the census has no sret,
// byval or aggregates passed by value) ---

Arg_Kind :: enum u8 {
	Int_Reg,
	Fp_Reg,
	Stack,
}

Arg_Loc :: struct {
	kind: Arg_Kind,
	reg:  Reg, // Int_Reg, Fp_Reg
	off:  i64, // Stack: offset in the outgoing / incoming argument area
}

// Where each argument goes. Integers and pointers take a0-a7; float and
// double take fa0-fa7 and, once those are used up, a0-a7 like integers (bit
// pattern). Variadic arguments (index >= n_fixed) always use the integer
// registers. The rest go on the stack in 8-byte slots.
classify_args :: proc(m: ^ir.Module, types: []ir.Type_Id, n_fixed: int) -> (locs: []Arg_Loc, stack_bytes: i64) {
	locs = make([]Arg_Loc, len(types), context.temp_allocator)
	n_int, n_fp := 0, 0
	for t, i in types {
		if ir.is_fp(m, t) && i < n_fixed && n_fp < 8 {
			locs[i] = {kind = .Fp_Reg, reg = ARG_FP[n_fp]}
			n_fp += 1
		} else if n_int < 8 {
			locs[i] = {kind = .Int_Reg, reg = ARG_INT[n_int]}
			n_int += 1
		} else {
			locs[i] = {kind = .Stack, off = stack_bytes}
			stack_bytes += 8
		}
	}
	return
}

// A narrow integer received from outside (incoming argument, call result)
// brought into the value representation. Only signext guarantees it already
// (i32 is also sign-extended by the ABI, but re-extending is one addiw).
normalize :: proc(s: ^Isel, r: Reg, t: ir.Type_Id, attrs: ir.Param_Attrs) -> Reg {
	ty := s.m.types[t]
	if ty.kind != .Int || ty.width >= 64 || .Signext in attrs {
		return r
	}
	return sign_extend(s, r, ty.width)
}

// r (holding at least `width` meaningful low bits) in the representation:
// i1 as 0 or 1, i8/i16/i32 sign-extended.
sign_extend :: proc(s: ^Isel, r: Reg, width: u32) -> Reg {
	d := new_vreg(s.mf, .Int)
	switch width {
	case 1:
		push(s.mf, mk_i(.Andi, d, r, 1))
	case 32:
		push(s.mf, mk_i(.Addiw, d, r, 0))
	case:
		t := new_vreg(s.mf, .Int)
		push(s.mf, mk_i(.Slli, t, r, i64(64 - width)))
		push(s.mf, mk_i(.Srai, d, t, i64(64 - width)))
	}
	return d
}

// Entry: every parameter is copied out of its argument register (or loaded
// from the caller's stack) into a vreg, so later calls cannot clobber it.
@(private)
copy_params :: proc(s: ^Isel) {
	m := s.m
	params := ir.type_members(m, s.g.type)
	s.args = make([]Reg, len(params), context.temp_allocator)
	locs, _ := classify_args(m, params, len(params))
	for t, i in params {
		attrs := m.param_attrs[s.g.param_attrs + u32(i)] if len(m.param_attrs) > int(s.g.param_attrs) + i else ir.Param_Attrs{}
		fp := ir.is_fp(m, t)
		r := new_vreg(s.mf, class_of(m, t))
		switch locs[i].kind {
		case .Fp_Reg:
			push(s.mf, mk_mv(r, locs[i].reg))
		case .Int_Reg:
			if fp {
				push(s.mf, mk_r1(.Fmv_D_X if t == ir.T_DOUBLE else .Fmv_W_X, r, locs[i].reg))
			} else {
				push(s.mf, mk_mv(r, locs[i].reg))
			}
		case .Stack:
			obj := new_incoming_object(s.mf, locs[i].off)
			op := Op.Ld
			if fp {
				op = .Fld if t == ir.T_DOUBLE else .Flw
			}
			push(s.mf, mk_frame(mk_i(op, r, NO_REG, 0), obj))
		}
		s.args[i] = r if fp else normalize(s, r, t, attrs)
	}
}

// libc functions the memory intrinsics become (their trailing i1 isvolatile
// operand is dropped: a libc call is never optimized away here).
@(private)
INTRINSIC_LIBCALLS := [?][2]string{
	{"llvm.memcpy.", "memcpy"},
	{"llvm.memmove.", "memmove"},
	{"llvm.memset.", "memset"},
}

@(private)
select_call :: proc(s: ^Isel, ii: u32, inst: ^ir.Inst) {
	m := s.m
	f := s.f
	callee := ir.call_callee(f, inst)
	fnty := ir.call_func_type(inst)
	args := ir.call_args(f, inst)
	n_fixed := len(ir.type_members(m, fnty))
	sym := NO_SYM

	if ir.value_tag(callee) == .Global {
		g := &m.globals[ir.value_index(callee)]
		sym = s.cg.syms[ir.value_index(callee)]
		if len(g.name) > 5 && g.name[:5] == "llvm." {
			found := false
			for lc in INTRINSIC_LIBCALLS {
				if len(g.name) >= len(lc[0]) && g.name[:len(lc[0])] == lc[0] {
					sym = libcall_symbol(s.cg, lc[1])
					args = args[:3]
					n_fixed = 3
					found = true
				}
			}
			if !found {
				isel_fail(s, "unsupported intrinsic @%s", g.name)
			}
		}
	}

	types := make([]ir.Type_Id, len(args), context.temp_allocator)
	for a, i in args {
		types[i] = ir.value_type(m, f, a)
	}
	locs, stack_bytes := classify_args(m, types, n_fixed)

	// Materialize every argument first, then move them into place, so no
	// argument computation runs between the moves into a0-a7.
	vals := make([]Reg, len(args), context.temp_allocator)
	for a, i in args {
		r := use(s, a)
		t := types[i]
		ty := m.types[t]
		if ty.kind == .Int && ty.width < 64 && .Zeroext in ir.call_arg_attrs(f, inst, u32(i)) {
			r = zero_extend(s, r, ty.width)
		}
		if ir.is_fp(m, t) && locs[i].kind == .Int_Reg {
			x := new_vreg(s.mf, .Int)
			push(s.mf, mk_r1(.Fmv_X_D if t == ir.T_DOUBLE else .Fmv_X_W, x, r))
			r = x
		}
		vals[i] = r
	}
	target := NO_REG
	if sym == NO_SYM {
		target = use(s, callee)
	}
	info := Call_Info{stack_bytes = u32(stack_bytes)}
	for loc, i in locs {
		switch loc.kind {
		case .Int_Reg, .Fp_Reg:
			push(s.mf, mk_mv(loc.reg, vals[i]))
			info.args += {int(loc.reg)}
		case .Stack:
			op := Op.Sd
			if reg_class(s.mf, vals[i]) == .Fp {
				op = .Fsd if types[i] == ir.T_DOUBLE else .Fsw
			}
			push(s.mf, mk_store(op, vals[i], SP, loc.off))
		}
	}

	ret_t := m.types[fnty].elem
	if ret_t != ir.T_VOID {
		info.results = RET_FA0 if ir.is_fp(m, ret_t) else RET_A0
	}
	if sym != NO_SYM {
		push(s.mf, mk_call(s.mf, sym, info))
	} else {
		push(s.mf, mk_call_ind(s.mf, target, info))
	}

	if ret_t != ir.T_VOID {
		dst := s.vreg_of[ii]
		if ir.is_fp(m, ret_t) {
			push(s.mf, mk_mv(dst, FA0))
		} else {
			tmp := new_vreg(s.mf, .Int)
			push(s.mf, mk_mv(tmp, A0))
			push(s.mf, mk_mv(dst, normalize(s, tmp, ret_t, ir.call_ret_attrs(f, inst))))
		}
	}
}

// An undefined global symbol for a libc function the module may not declare.
@(private)
libcall_symbol :: proc(cg: ^Codegen, name: string) -> obj.Symbol_Id {
	if gi, ok := cg.m.global_names[name]; ok {
		return cg.syms[gi]
	}
	if sym, ok := cg.libcalls[name]; ok {
		return sym
	}
	sym := obj.add_symbol(cg.o, name, obj.UNDEF, bind = .Global)
	cg.libcalls[name] = sym
	return sym
}

// trunc, zext, sext between integer types, in the value representation.
@(private)
select_int_cast :: proc(s: ^Isel, ii: u32, inst: ^ir.Inst) {
	m := s.m
	src := ir.value_type(m, s.f, inst.ops[0])
	from := m.types[src].width
	to := m.types[inst.type].width
	if m.types[src].kind != .Int || m.types[inst.type].kind != .Int {
		isel_fail(s, "%s on a non-integer type", ir.OPCODE_NAMES[inst.op])
	}
	r := use(s, inst.ops[0])
	res := r
	#partial switch inst.op {
	case .Trunc:
		if to < 64 {
			res = sign_extend(s, r, to) // keep the low `to` bits, re-extended
		}
	case .SExt:
		if from == 1 {
			res = new_vreg(s.mf, .Int)
			push(s.mf, mk_r(.Sub, res, ZERO, r)) // 0 or 1 -> 0 or -1
		}
	case .ZExt:
		if from > 1 && from < 64 {
			res = zero_extend(s, r, from)
		}
	}
	push(s.mf, mk_mv(s.vreg_of[ii], res))
}

// --- integer arithmetic, compares, select ---

@(private)
OP64 := #partial [ir.Opcode]Op {
	.Add = .Add, .Sub = .Sub, .Mul = .Mul, .SDiv = .Div, .UDiv = .Divu,
	.SRem = .Rem, .URem = .Remu, .Shl = .Sll, .LShr = .Srl, .AShr = .Sra,
	.And = .And, .Or = .Or, .Xor = .Xor,
}

// i32 forms: 32-bit operation, result sign-extended (the representation).
// and/or/xor have none: on sign-extended inputs the 64-bit result is
// already sign-extended.
@(private)
OP32 := #partial [ir.Opcode]Op {
	.Add = .Addw, .Sub = .Subw, .Mul = .Mulw, .SDiv = .Divw, .UDiv = .Divuw,
	.SRem = .Remw, .URem = .Remuw, .Shl = .Sllw, .LShr = .Srlw, .AShr = .Sraw,
	.And = .And, .Or = .Or, .Xor = .Xor,
}

@(private)
select_int_binary :: proc(s: ^Isel, ii: u32, inst: ^ir.Inst) {
	ty := s.m.types[inst.type]
	if ty.kind != .Int {
		isel_fail(s, "'%s' on a non-integer type", ir.OPCODE_NAMES[inst.op])
	}
	a := use(s, inst.ops[0])
	b := use(s, inst.ops[1])
	d := s.vreg_of[ii]
	op := inst.op
	switch ty.width {
	case 64:
		push(s.mf, mk_r(OP64[op], d, a, b))
	case 32:
		push(s.mf, mk_r(OP32[op], d, a, b))
	case 1:
		// arithmetic mod 2: add and sub are xor, mul is and
		#partial switch op {
		case .Add, .Sub, .Xor: push(s.mf, mk_r(.Xor, d, a, b))
		case .Mul, .And:       push(s.mf, mk_r(.And, d, a, b))
		case .Or:              push(s.mf, mk_r(.Or, d, a, b))
		case:
			isel_fail(s, "'%s' on i1 is not supported", ir.OPCODE_NAMES[op])
		}
	case 8, 16:
		// 64-bit operation on the extended values. Unsigned ones need
		// zero-extended inputs; results that can leave the width are
		// re-extended. sdiv/srem/ashr/and/or/xor stay in range.
		#partial switch op {
		case .UDiv, .URem:
			a = zero_extend(s, a, ty.width)
			b = zero_extend(s, b, ty.width)
		case .LShr:
			a = zero_extend(s, a, ty.width)
		}
		t := new_vreg(s.mf, .Int)
		push(s.mf, mk_r(OP64[op], t, a, b))
		#partial switch op {
		case .Add, .Sub, .Mul, .Shl, .UDiv, .URem, .LShr:
			t = sign_extend(s, t, ty.width)
		}
		push(s.mf, mk_mv(d, t))
	case:
		isel_fail(s, "'%s' on i%d is not supported", ir.OPCODE_NAMES[op], ty.width)
	}
}

// icmp to 0 or 1. Sign extension keeps both the signed and the unsigned
// order of values of the same width, so no operand needs extending.
@(private)
select_icmp :: proc(s: ^Isel, ii: u32, inst: ^ir.Inst) {
	a := use(s, inst.ops[0])
	b := use(s, inst.ops[1])
	d := s.vreg_of[ii]
	mf := s.mf
	not :: proc(mf: ^MFunction, d, t: Reg) { push(mf, mk_i(.Xori, d, t, 1)) }
	switch ir.ICmp_Pred(inst.sub) {
	case .Eq, .Ne:
		x := new_vreg(mf, .Int)
		push(mf, mk_r(.Xor, x, a, b))
		if ir.ICmp_Pred(inst.sub) == .Eq {
			push(mf, mk_i(.Sltiu, d, x, 1)) // seqz
		} else {
			push(mf, mk_r(.Sltu, d, ZERO, x)) // snez
		}
	case .Slt: push(mf, mk_r(.Slt, d, a, b))
	case .Sgt: push(mf, mk_r(.Slt, d, b, a))
	case .Ult: push(mf, mk_r(.Sltu, d, a, b))
	case .Ugt: push(mf, mk_r(.Sltu, d, b, a))
	case .Sle, .Sge, .Ule, .Uge:
		// a <= b is !(b < a), a >= b is !(a < b)
		t := new_vreg(mf, .Int)
		#partial switch ir.ICmp_Pred(inst.sub) {
		case .Sle: push(mf, mk_r(.Slt, t, b, a))
		case .Sge: push(mf, mk_r(.Slt, t, a, b))
		case .Ule: push(mf, mk_r(.Sltu, t, b, a))
		case .Uge: push(mf, mk_r(.Sltu, t, a, b))
		}
		not(mf, d, t)
	}
}

// select without branches (RV64IMD has no conditional move):
// f ^ ((t ^ f) & -cond). FP values go through integer registers.
@(private)
select_select :: proc(s: ^Isel, ii: u32, inst: ^ir.Inst) {
	m := s.m
	mf := s.mf
	c := use(s, inst.ops[0])
	t := use(s, inst.ops[1])
	f := use(s, inst.ops[2])
	fp := ir.is_fp(m, inst.type)
	to_int, to_fp := Op.Fmv_X_D, Op.Fmv_D_X
	if inst.type == ir.T_FLOAT {
		to_int, to_fp = .Fmv_X_W, .Fmv_W_X
	}
	if fp {
		ti, fi := new_vreg(mf, .Int), new_vreg(mf, .Int)
		push(mf, mk_r1(to_int, ti, t))
		push(mf, mk_r1(to_int, fi, f))
		t, f = ti, fi
	}
	mask, x, y, r := new_vreg(mf, .Int), new_vreg(mf, .Int), new_vreg(mf, .Int), new_vreg(mf, .Int)
	push(mf, mk_r(.Sub, mask, ZERO, c))
	push(mf, mk_r(.Xor, x, t, f))
	push(mf, mk_r(.And, y, x, mask))
	push(mf, mk_r(.Xor, r, f, y))
	if fp {
		push(mf, mk_r1(to_fp, s.vreg_of[ii], r))
	} else {
		push(mf, mk_mv(s.vreg_of[ii], r))
	}
}

// --- control flow ---

@(private)
has_phis :: proc(s: ^Isel, bi: u32) -> bool {
	first := s.f.blocks[bi].first
	return first != ir.NO_INDEX && s.f.insts[first].op == .Phi
}

// The copies for the phis of `succ` on the edge from `pred`, as a parallel
// copy: every incoming value goes to a temporary first, so a phi that reads
// another phi of the same block sees the old value.
@(private)
phi_copies :: proc(s: ^Isel, pred, succ: u32) {
	f := s.f
	pred_v := ir.make_value(.Block, pred)
	temps: [dynamic]Reg
	temps.allocator = context.temp_allocator
	for ii := f.blocks[succ].first; ii != ir.NO_INDEX && f.insts[ii].op == .Phi; ii = f.nodes[ii].next {
		phi := &f.insts[ii]
		found := false
		for k in 0 ..< ir.phi_count(phi) {
			if ir.phi_block(f, phi, k) == pred_v {
				v := use(s, ir.phi_value(f, phi, k))
				t := new_vreg(s.mf, reg_class(s.mf, v))
				push(s.mf, mk_mv(t, v))
				append(&temps, t)
				found = true
				break
			}
		}
		if !found {
			isel_fail(s, "phi without an entry for one of its predecessors")
		}
	}
	k := 0
	for ii := f.blocks[succ].first; ii != ir.NO_INDEX && f.insts[ii].op == .Phi; ii = f.nodes[ii].next {
		push(s.mf, mk_mv(s.vreg_of[ii], temps[k]))
		k += 1
	}
}

// The MIR target for the edge pred -> succ of a conditional branch: succ
// itself, or a new edge block when succ has phis (critical edge split, so
// its copies only run on this edge).
@(private)
edge_target :: proc(s: ^Isel, pred, succ: u32) -> u32 {
	if !has_phis(s, succ) {
		return s.block[succ]
	}
	e := new_block(s.mf)
	append(&s.edges, Edge{e, pred, succ})
	return e
}

@(private)
select_cond_br :: proc(s: ^Isel, inst: ^ir.Inst, bi: u32) {
	c := use(s, inst.ops[0])
	then_t := edge_target(s, bi, ir.value_index(inst.ops[1]))
	else_t := edge_target(s, bi, ir.value_index(inst.ops[2]))
	next := s.mf.cur_block + 1
	if then_t == next {
		// fall through into `then`
		push(s.mf, mk_branch(.Beq, c, ZERO, else_t))
		push(s.mf, mk_j(then_t))
	} else {
		push(s.mf, mk_branch(.Bne, c, ZERO, then_t))
		push(s.mf, mk_j(else_t))
	}
}
