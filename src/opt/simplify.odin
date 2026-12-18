package opt

// Instruction simplification (LLVM's InstSimplify, the part our corpus
// needs): an instruction whose value is already available as one of its
// operands, another existing value, or a constant is replaced by it. Never
// creates an instruction, so it cannot make code larger; rewrites that need
// a new instruction belong to an instcombine-style pass.
//
// Used by early-cse on every instruction before hashing it (as LLVM's
// EarlyCSE calls InstSimplify), so `load (gep %p, 0, 0)` and `load %p` meet
// as the same address, and the bool round trips clang emits
// (`icmp ne (zext i1 %b), 0`, `trunc (zext i1 %b)`) collapse to %b.
//
// Rules:
//   getelementptr with all indices zero        -> the base
//   phi whose incoming values are all v (or the phi itself; undef too
//     when v is not an instruction)            -> v
//   casts of integer constants                 -> the folded constant
//   trunc (zext / sext X) to X's type          -> X
//   bitcast to the same type                   -> X
//   integer binary ops on two constants        -> the folded constant
//     (not: shifts by >= width, division by 0, INT_MIN / -1)
//   identities: x+0 x-0 x|0 x^0 x*1 x/1 x<<0 x>>0 x&-1 -> x;
//     x*0 x&0 -> 0; x|-1 -> -1; x-x x^x -> 0; x&x x|x -> x
//   icmp on two constants, icmp x, x           -> true / false
//   icmp ult x, 0 / uge x, 0                   -> false / true
//   icmp ne (zext/sext i1 b), 0 and eq ..., 1 (zext) / -1 (sext) -> b
//   icmp eq/ne of an alloca or global with null -> false / true
//   and v, mask where v has no bit outside mask (possible_bits) -> v
//   select on a constant, select c, x, x       -> the arm
//   select c, true, false (i1)                 -> c
//
// Operands are read through the replacements made so far (resolve), so a
// chain of simplifications happens in one walk.

import "../ir"

// The integer value of a constant operand (sign-extended from its width;
// null and zeroinitializer are 0), ok false for anything else.
@(private = "file")
int_of :: proc(m: ^ir.Module, v: ir.Value) -> (i64, bool) {
	if ir.value_tag(v) != .Const {
		return 0, false
	}
	c := &m.consts[ir.value_index(v)]
	#partial switch c.kind {
	case .Int:
		return i64(c.val), true
	case .Null, .Zero:
		if ir.is_int(m, c.type) || c.type == ir.T_PTR {
			return 0, true
		}
	}
	return 0, false
}

@(private = "file")
is_undef :: proc(m: ^ir.Module, v: ir.Value) -> bool {
	return ir.value_tag(v) == .Const && m.consts[ir.value_index(v)].kind == .Undef
}

// Known not to be null: the address of an alloca or of a global (the
// subset has no extern_weak).
@(private = "file")
non_null :: proc(f: ^ir.Function, v: ir.Value) -> bool {
	#partial switch ir.value_tag(v) {
	case .Global:
		return true
	case .Inst:
		return f.insts[ir.value_index(v)].op == .Alloca
	}
	return false
}

@(private = "file")
mask_of :: #force_inline proc(width: u32) -> u64 {
	return ~u64(0) if width >= 64 else (u64(1) << width) - 1
}

// The simplified value of inst (index ii), ok false if none applies.
simplify_inst :: proc(m: ^ir.Module, f: ^ir.Function, ii: u32, repl: ^ir.Replacements) -> (ir.Value, bool) {
	inst := &f.insts[ii]
	self := ir.make_value(.Inst, ii)
	op := inst.op
	resolve :: #force_inline proc(repl: ^ir.Replacements, v: ir.Value) -> ir.Value {
		return ir.resolve_replacement(repl, v) if v != ir.NONE else ir.NONE
	}

	#partial switch op {
	case .Gep:
		for k in 1 ..< 3 {
			o := inst.ops[k]
			if o == ir.NONE {
				continue
			}
			if x, ok := int_of(m, resolve(repl, o)); !ok || x != 0 {
				return {}, false
			}
		}
		return resolve(repl, inst.ops[0]), true

	case .Phi:
		n := ir.phi_count(inst)
		if n == 0 {
			return {}, false
		}
		same := ir.NONE
		saw_undef := false
		for k in 0 ..< n {
			v := resolve(repl, ir.phi_value(f, inst, k))
			if v == self {
				continue
			}
			if is_undef(m, v) {
				saw_undef = true
				continue
			}
			if same != ir.NONE && v != same {
				return {}, false
			}
			same = v
		}
		if same == ir.NONE {
			return {}, false // only undef and itself: leave it to mem2reg's rules
		}
		if saw_undef && ir.value_tag(same) == .Inst {
			return {}, false // the instruction need not dominate the phi
		}
		return same, true

	case .Trunc, .ZExt, .SExt:
		x := resolve(repl, inst.ops[0])
		src_t := ir.value_type(m, f, x)
		sw, dw := m.types[src_t].width, m.types[inst.type].width
		if k, ok := int_of(m, x); ok && ir.is_int(m, src_t) {
			raw := u64(k) & mask_of(sw)
			#partial switch op {
			case .Trunc: return ir.const_int(m, inst.type, raw & mask_of(dw)), true
			case .ZExt:  return ir.const_int(m, inst.type, raw), true
			case .SExt:  return ir.const_int(m, inst.type, ir.sign_extend(sw, raw)), true
			}
		}
		if op == .Trunc && ir.value_tag(x) == .Inst {
			inner := &f.insts[ir.value_index(x)]
			if (inner.op == .ZExt || inner.op == .SExt) && ir.value_type(m, f, resolve(repl, inner.ops[0])) == inst.type {
				return resolve(repl, inner.ops[0]), true
			}
		}
		return {}, false

	case .BitCast:
		x := resolve(repl, inst.ops[0])
		if ir.value_type(m, f, x) == inst.type {
			return x, true
		}
		return {}, false

	case .Add, .Sub, .Mul, .UDiv, .SDiv, .URem, .SRem, .Shl, .LShr, .AShr, .And, .Or, .Xor:
		if !ir.is_int(m, inst.type) {
			return {}, false
		}
		a, b := resolve(repl, inst.ops[0]), resolve(repl, inst.ops[1])
		if v, ok := simplify_int_binary(m, inst, a, b); ok {
			return v, true
		}
		if op == .And {
			// a mask that clears no bit the other operand can have
			w := m.types[inst.type].width
			if k, ok := int_of(m, b); ok && possible_bits(m, f, repl, a, w, 0) & ~u64(k) & mask_of(w) == 0 {
				return a, true
			}
			if k, ok := int_of(m, a); ok && possible_bits(m, f, repl, b, w, 0) & ~u64(k) & mask_of(w) == 0 {
				return b, true
			}
		}
		return {}, false

	case .ICmp:
		return simplify_icmp(m, f, inst, resolve(repl, inst.ops[0]), resolve(repl, inst.ops[1]), repl)

	case .Select:
		c := resolve(repl, inst.ops[0])
		t := resolve(repl, inst.ops[1])
		e := resolve(repl, inst.ops[2])
		if k, ok := int_of(m, c); ok {
			return t if k & 1 != 0 else e, true
		}
		if t == e {
			return t, true
		}
		if inst.type == ir.T_I1 {
			kt, okt := int_of(m, t)
			ke, oke := int_of(m, e)
			if okt && oke && kt & 1 == 1 && ke & 1 == 0 {
				return c, true
			}
		}
		return {}, false
	}
	return {}, false
}

@(private = "file")
simplify_int_binary :: proc(m: ^ir.Module, inst: ^ir.Inst, a, b: ir.Value) -> (ir.Value, bool) {
	a, b := a, b
	t := inst.type
	w := m.types[t].width
	mask := mask_of(w)
	ka, oka := int_of(m, a)
	kb, okb := int_of(m, b)
	if oka && okb {
		ua, ub := u64(ka) & mask, u64(kb) & mask
		sa, sb := ka, kb // sign-extended from w already
		r: u64
		#partial switch inst.op {
		case .Add: r = ua + ub
		case .Sub: r = ua - ub
		case .Mul: r = ua * ub
		case .And: r = ua & ub
		case .Or:  r = ua | ub
		case .Xor: r = ua ~ ub
		case .Shl:
			if ub >= u64(w) { return {}, false }
			r = ua << ub
		case .LShr:
			if ub >= u64(w) { return {}, false }
			r = ua >> ub
		case .AShr:
			if ub >= u64(w) { return {}, false }
			r = u64(sa >> ub)
		case .UDiv:
			if ub == 0 { return {}, false }
			r = ua / ub
		case .URem:
			if ub == 0 { return {}, false }
			r = ua % ub
		case .SDiv, .SRem:
			min := i64(ir.sign_extend(w, u64(1) << (w - 1)))
			if sb == 0 || (sa == min && sb == -1) { return {}, false }
			r = u64(sa / sb) if inst.op == .SDiv else u64(sa % sb)
		case:
			return {}, false
		}
		return ir.const_int(m, t, r & mask), true
	}
	all_ones := i64(ir.sign_extend(w, mask))
	// constant on the right for the commutative ones
	if oka && !okb {
		#partial switch inst.op {
		case .Add, .Mul, .And, .Or, .Xor:
			a, b = b, a
			ka, kb = kb, ka
			oka, okb = okb, oka
		}
	}
	if okb {
		#partial switch inst.op {
		case .Add, .Sub, .Or, .Xor, .Shl, .LShr, .AShr:
			if kb == 0 { return a, true }
		case .Mul:
			if kb == 1 { return a, true }
			if kb == 0 { return b, true }
		case .UDiv, .SDiv:
			if kb == 1 { return a, true }
		case .And:
			if kb == all_ones { return a, true }
			if kb == 0 { return b, true }
		}
		if inst.op == .Or && kb == all_ones {
			return b, true
		}
	}
	if a == b {
		#partial switch inst.op {
		case .Sub, .Xor: return ir.const_int(m, t, 0), true
		case .And, .Or:  return a, true
		}
	}
	return {}, false
}

@(private = "file")
simplify_icmp :: proc(m: ^ir.Module, f: ^ir.Function, inst: ^ir.Inst, a, b: ir.Value, repl: ^ir.Replacements) -> (ir.Value, bool) {
	a, b := a, b
	p := ir.ICmp_Pred(inst.sub)
	t := ir.value_type(m, f, a)
	w := m.types[t].width if ir.is_int(m, t) else 64
	mask := mask_of(w)
	yes, no := ir.const_int(m, ir.T_I1, 1), ir.const_int(m, ir.T_I1, 0)
	ka, oka := int_of(m, a)
	kb, okb := int_of(m, b)
	if oka && okb {
		ua, ub := u64(ka) & mask, u64(kb) & mask
		r: bool
		switch p {
		case .Eq:  r = ua == ub
		case .Ne:  r = ua != ub
		case .Ugt: r = ua > ub
		case .Uge: r = ua >= ub
		case .Ult: r = ua < ub
		case .Ule: r = ua <= ub
		case .Sgt: r = ka > kb
		case .Sge: r = ka >= kb
		case .Slt: r = ka < kb
		case .Sle: r = ka <= kb
		}
		return yes if r else no, true
	}
	if a == b {
		#partial switch p {
		case .Eq, .Uge, .Ule, .Sge, .Sle: return yes, true
		case:                             return no, true
		}
	}
	// constant on the right
	if oka && !okb {
		a, b = b, a
		ka, kb = kb, ka
		oka, okb = okb, oka
		p = ir.SWAPPED_ICMP[p]
	}
	if !okb {
		return {}, false
	}
	if kb == 0 {
		#partial switch p {
		case .Ult: return no, true
		case .Uge: return yes, true
		}
		if (p == .Eq || p == .Ne) && non_null(f, a) {
			return no if p == .Eq else yes, true
		}
	}
	// a bool widened and tested: icmp ne (zext i1 b), 0 -> b
	if ir.value_tag(a) == .Inst && (p == .Eq || p == .Ne) {
		ext := &f.insts[ir.value_index(a)]
		if ext.op == .ZExt || ext.op == .SExt {
			x := ir.resolve_replacement(repl, ext.ops[0])
			if ir.value_type(m, f, x) == ir.T_I1 {
				true_k := i64(1) if ext.op == .ZExt else -1
				if (p == .Ne && kb == 0) || (p == .Eq && kb == true_k) {
					return x, true
				}
			}
		}
	}
	return {}, false
}

// The bits of an integer value (width w) that may be 1; the others are
// known 0. A small known-bits analysis: constants, zero extensions,
// logical right shifts by a constant, and / or / xor, and narrow zero-
// extending loads are not modelled. Depth-limited.
@(private = "file")
possible_bits :: proc(m: ^ir.Module, f: ^ir.Function, repl: ^ir.Replacements, v: ir.Value, w: u32, depth: int) -> u64 {
	all := mask_of(w)
	if k, ok := int_of(m, v); ok {
		return u64(k) & all
	}
	if ir.value_tag(v) != .Inst || depth >= 4 {
		return all
	}
	inst := &f.insts[ir.value_index(v)]
	operand :: proc(m: ^ir.Module, f: ^ir.Function, repl: ^ir.Replacements, inst: ^ir.Inst, k: int, w: u32, depth: int) -> u64 {
		return possible_bits(m, f, repl, ir.resolve_replacement(repl, inst.ops[k]), w, depth + 1)
	}
	#partial switch inst.op {
	case .ZExt:
		x := ir.resolve_replacement(repl, inst.ops[0])
		sw := m.types[ir.value_type(m, f, x)].width
		return possible_bits(m, f, repl, x, sw, depth + 1) & mask_of(sw)
	case .LShr:
		if c, ok := int_of(m, ir.resolve_replacement(repl, inst.ops[1])); ok && c >= 0 && u64(c) < u64(w) {
			return (operand(m, f, repl, inst, 0, w, depth) >> u64(c)) & all
		}
	case .And:
		return operand(m, f, repl, inst, 0, w, depth) & operand(m, f, repl, inst, 1, w, depth)
	case .Or, .Xor:
		return operand(m, f, repl, inst, 0, w, depth) | operand(m, f, repl, inst, 1, w, depth)
	}
	return all
}
