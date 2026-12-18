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
import "core:slice"
import "core:strings"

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
	va_first: u32, // variadic functions: frame object of the first unnamed argument
	// [2 x i64] values (SQLite's Token, passed by value) live in two vregs:
	// the low half in vreg_of / args, the high half here.
	hi_of:   []Reg,
	args_hi: []Reg,
	// Constants and global addresses already materialized in the current
	// block (reset at each block start): a later use in the same block reuses
	// the register, which the earlier definition dominates.
	cache:   map[ir.Value]Reg,
	// From analyze_uses:
	addr_only:  []bool, // alloca / constant GEP used only as a load/store address
	gep_off:    []i64,  // constant offset of a GEP candidate
	// A GEP with a variable index whose every use is a load or store
	// address: its register holds the address minus gep_resid, which the
	// loads and stores add as their immediate (fold_gep_offsets).
	gep_folded: []bool,
	gep_resid:  []i64,
	// A constant GEP whose every use is in another block (and not a phi):
	// recomputed from its base where it is used, not kept in a register
	// (sink_geps).
	gep_sunk:   []bool,
	fused_cmp:  []bool, // icmp used only by its block's conditional branch
	// A fused `icmp eq/ne (zext/sext i1 %x), 0` branches on %x instead:
	// fold_to[icmp] = %x (an icmp itself fused, or a value tested against
	// zero), fold_inv[icmp] = the eq form (branch when %x is false). The
	// extension is then not emitted (skip).
	fold_to:    []ir.Value,
	fold_inv:   []bool,
	skip:       []bool,
	// `xor i1 (icmp P a, b), true` used as a value: not_of[xor] = the icmp,
	// emitted with the inverse predicate in place of the xor (the icmp has
	// one use and is skipped). NO_INDEX otherwise.
	not_of:     []u32,
	zext_load:  []bool, // integer load whose only use is a zext: lbu / lhu / lwu
	phi_dead:   []bool, // phi whose value no real instruction can read (no copies)
	alloca_obj: []u32,  // frame object of each alloca
}

Use_Role :: enum u8 {
	Other,
	Load_Ptr,
	Store_Ptr,
	Gep_Base,
	Cond,
}

// Which instructions can be folded into their users: a stack slot or a
// constant-offset GEP whose every use is a load/store address (directly or
// through further foldable GEPs) needs no register; an icmp whose only use
// is the conditional branch of its block becomes a compare-and-branch.
@(private)
analyze_uses :: proc(s: ^Isel) {
	f, m := s.f, s.m
	n := len(f.insts)
	s.addr_only = make([]bool, n, context.temp_allocator)
	s.gep_off = make([]i64, n, context.temp_allocator)
	s.gep_folded = make([]bool, n, context.temp_allocator)
	s.gep_resid = make([]i64, n, context.temp_allocator)
	s.gep_sunk = make([]bool, n, context.temp_allocator)
	s.fused_cmp = make([]bool, n, context.temp_allocator)
	s.alloca_obj = make([]u32, n, context.temp_allocator)
	s.fold_to = make([]ir.Value, n, context.temp_allocator)
	for &v in s.fold_to {
		v = ir.NONE
	}
	s.fold_inv = make([]bool, n, context.temp_allocator)
	s.skip = make([]bool, n, context.temp_allocator)
	s.not_of = make([]u32, n, context.temp_allocator)
	for &x in s.not_of {
		x = ir.NO_INDEX
	}
	s.zext_load = make([]bool, n, context.temp_allocator)
	Use :: struct {
		def:  u32,
		user: u32,
		role: Use_Role,
	}
	uses: [dynamic]Use
	uses.allocator = context.temp_allocator
	count := make([]u32, n, context.temp_allocator)
	if !s.cg.no_isel_dce {
		mark_dead(s)
	}
	note :: proc(uses: ^[dynamic]Use, count: []u32, v: ir.Value, user: u32, role: Use_Role) {
		if v != ir.NONE && ir.value_tag(v) == .Inst {
			append(uses, Use{ir.value_index(v), user, role})
			count[ir.value_index(v)] += 1
		}
	}
	for bi := f.first_block; bi != ir.NO_INDEX; bi = f.blocks[bi].next {
		for ii := f.blocks[bi].first; ii != ir.NO_INDEX; ii = f.nodes[ii].next {
			inst := &f.insts[ii]
			if s.skip[ii] {
				continue // dead (mark_dead): its uses do not count
			}
			#partial switch inst.op {
			case .Load:
				note(&uses, count, inst.ops[0], ii, .Load_Ptr)
			case .Store:
				note(&uses, count, inst.ops[0], ii, .Other)
				note(&uses, count, inst.ops[1], ii, .Store_Ptr)
			case .Gep:
				note(&uses, count, inst.ops[0], ii, .Gep_Base)
				note(&uses, count, inst.ops[1], ii, .Other)
				note(&uses, count, inst.ops[2], ii, .Other)
			case .Cond_Br:
				note(&uses, count, inst.ops[0], ii, .Cond)
			case .Br:
			case .Phi:
				for k in 0 ..< ir.phi_count(inst) {
					note(&uses, count, ir.phi_value(f, inst, k), ii, .Other)
				}
			case .Switch:
				note(&uses, count, ir.switch_cond(f, inst), ii, .Other)
			case .Call:
				note(&uses, count, ir.call_callee(f, inst), ii, .Other)
				args := ir.call_args(f, inst)
				plan, inline := mem_inline_plan(s, inst)
				for a, k in args {
					role := Use_Role.Other
					if inline && k == 0 {
						role = .Store_Ptr // the destination, accessed like a store address
					} else if inline && k == 1 && plan.kind != .Set {
						role = .Load_Ptr
					}
					note(&uses, count, a, ii, role)
				}
			case:
				for o in inst.ops {
					note(&uses, count, o, ii, .Other)
				}
			}
		}
	}

	// Dead phi webs: a phi is live if a non-phi instruction uses it, or a
	// live phi uses it on an edge that is taken; edges out of `br i1 true`
	// / `br i1 false` to the other side are not (isel turns those branches
	// into jumps). mem2reg leaves such webs for function-scope locals in
	// loops: the value goes around the loop through phis, and its one real
	// use is only reached through a constant branch's dead edge (LLVM folds
	// the branch in isel, and the web dies the same way). Dead phis get no
	// copies, so the web costs neither registers nor moves.
	s.phi_dead = make([]bool, n, context.temp_allocator)
	{
		live := make([]bool, n, context.temp_allocator)
		work: [dynamic]u32
		work.allocator = context.temp_allocator
		for u in uses {
			if f.insts[u.def].op == .Phi && f.insts[u.user].op != .Phi && !live[u.def] {
				live[u.def] = true
				append(&work, u.def)
			}
		}
		// is the edge pred -> succ (IR blocks) taken?
		taken :: proc(s: ^Isel, pred, succ: u32) -> bool {
			f := s.f
			last := f.blocks[pred].last
			if last == ir.NO_INDEX {
				return true
			}
			t := &f.insts[last]
			if t.op != .Cond_Br || ir.value_tag(t.ops[0]) != .Const || s.m.consts[ir.value_index(t.ops[0])].kind != .Int {
				return true
			}
			k, _ := const_imm(s, t.ops[0])
			return ir.value_index(t.ops[1 if k != 0 else 2]) == succ
		}
		for len(work) > 0 {
			p := pop(&work)
			phi := &f.insts[p]
			succ := f.nodes[p].block
			for k in 0 ..< ir.phi_count(phi) {
				v := ir.phi_value(f, phi, k)
				if ir.value_tag(v) != .Inst {
					continue
				}
				x := ir.value_index(v)
				if f.insts[x].op != .Phi || live[x] || !taken(s, ir.value_index(ir.phi_block(f, phi, k)), succ) {
					continue
				}
				live[x] = true
				append(&work, x)
			}
		}
		for bi := f.first_block; bi != ir.NO_INDEX; bi = f.blocks[bi].next {
			for ii := f.blocks[bi].first; ii != ir.NO_INDEX && f.insts[ii].op == .Phi; ii = f.nodes[ii].next {
				s.phi_dead[ii] = !live[ii]
			}
		}
	}

	// candidates: allocas, and GEPs with constant indices
	for bi := f.first_block; bi != ir.NO_INDEX; bi = f.blocks[bi].next {
		for ii := f.blocks[bi].first; ii != ir.NO_INDEX; ii = f.nodes[ii].next {
			inst := &f.insts[ii]
			#partial switch inst.op {
			case .Alloca:
				s.addr_only[ii] = true
			case .Gep:
				if off, ok := gep_const_offset(s, inst); ok {
					s.addr_only[ii] = true
					s.gep_off[ii] = off
				}
			case .ICmp:
				s.fused_cmp[ii] = count[ii] == 1
			}
		}
	}
	for u in uses {
		if s.fused_cmp[u.def] && (u.role != .Cond || f.nodes[u.user].block != f.nodes[u.def].block) {
			s.fused_cmp[u.def] = false
		}
	}
	// a narrow load used only by a zext loads zero-extended
	for u in uses {
		if f.insts[u.user].op == .ZExt && f.insts[u.def].op == .Load && count[u.def] == 1 {
			ty := m.types[f.insts[u.def].type]
			if ty.kind == .Int && (ty.width == 8 || ty.width == 16 || ty.width == 32) {
				s.zext_load[u.def] = true
			}
		}
	}

	// Branch conditions: peel the layers clang wraps around a boolean, so
	// the branch tests the underlying compare (or value) directly:
	//   icmp ne (zext/sext ... i1 %x), 0   ->  %x
	//   icmp eq (zext/sext ... i1 %x), 0   ->  not %x
	//   xor i1 %x, true                    ->  not %x
	// `!p` becomes `xor (icmp ne p, null), true`, and __builtin_expect (whose
	// call the parser drops) wraps the result in more zext/icmp layers.
	// Every peeled instruction has one use, in the branch's block, and is
	// not emitted (skip). fold_to[cond] = the value the branch tests,
	// fold_inv[cond] = branch when it is false. If that value is itself a
	// single-use icmp in the block, it becomes the compare-and-branch.
	same_block_single :: proc(f: ^ir.Function, count: []u32, v: ir.Value, block: u32) -> (u32, bool) {
		if ir.value_tag(v) != .Inst {
			return 0, false
		}
		i := ir.value_index(v)
		return i, count[i] == 1 && f.nodes[i].block == block
	}
	for u in uses {
		if u.role != .Cond {
			continue
		}
		ci, ok := same_block_single(f, count, f.insts[u.user].ops[0], f.nodes[u.user].block)
		if !ok {
			continue
		}
		block := f.nodes[ci].block
		x := ir.make_value(.Inst, ci)
		inv := false
		peeled: [16]u32
		np := 0
		for np < len(peeled) {
			xi, single := same_block_single(f, count, x, block)
			if !single {
				break
			}
			xinst := &f.insts[xi]
			next := ir.NONE
			flip := false
			chain: [4]u32
			depth := 0
			if xinst.op == .Xor && xinst.type == ir.T_I1 {
				if k, kok := const_imm(s, xinst.ops[1]); kok && k & 1 == 1 {
					next, flip = xinst.ops[0], true
				} else if k0, k0ok := const_imm(s, xinst.ops[0]); k0ok && k0 & 1 == 1 {
					next, flip = xinst.ops[1], true
				}
			} else if xinst.op == .ICmp {
				pred := ir.ICmp_Pred(xinst.sub)
				ext_v := ir.NONE
				if k0, ok0 := const_imm(s, xinst.ops[0]); ok0 && k0 == 0 {
					ext_v = xinst.ops[1]
				} else if k1, ok1 := const_imm(s, xinst.ops[1]); ok1 && k1 == 0 {
					ext_v = xinst.ops[0]
				}
				if (pred == .Eq || pred == .Ne) && ext_v != ir.NONE {
					// a chain of single-use extensions in this block, down to an i1
					y := ext_v
					for depth < len(chain) {
						ei, eok := same_block_single(f, count, y, block)
						if !eok || (f.insts[ei].op != .ZExt && f.insts[ei].op != .SExt) {
							break
						}
						chain[depth] = ei
						depth += 1
						y = f.insts[ei].ops[0]
						if ir.value_type(m, f, y) == ir.T_I1 {
							break
						}
					}
					if depth > 0 && ir.value_type(m, f, y) == ir.T_I1 {
						next, flip = y, pred == .Eq
					}
				}
			}
			if next == ir.NONE || np + depth + 1 > len(peeled) {
				break
			}
			peeled[np] = xi
			np += 1
			for ei in chain[:depth] {
				peeled[np] = ei
				np += 1
			}
			x = next
			inv = inv != flip
		}
		if np == 0 {
			continue // the condition is already a plain compare or value
		}
		// the condition itself (peeled[0] == ci) stays the key of the fold;
		// it is fused (not emitted) like a compare-and-branch
		s.fold_to[ci] = x
		s.fold_inv[ci] = inv
		s.fused_cmp[ci] = true
		for pi in peeled[1:np] {
			s.skip[pi] = true
		}
		if f.insts[ci].op != .ICmp {
			s.skip[ci] = true
		}
		if xi, xok := same_block_single(f, count, x, block); xok && f.insts[xi].op == .ICmp {
			s.fused_cmp[xi] = true
		}
	}

	// `!(a < b)` as a value: the inverse compare instead of compare + xor
	for bi := f.first_block; bi != ir.NO_INDEX; bi = f.blocks[bi].next {
		for ii := f.blocks[bi].first; ii != ir.NO_INDEX; ii = f.nodes[ii].next {
			x := &f.insts[ii]
			if x.op != .Xor || x.type != ir.T_I1 || s.skip[ii] {
				continue
			}
			other := ir.NONE
			if k, kok := const_imm(s, x.ops[1]); kok && k & 1 == 1 {
				other = x.ops[0]
			} else if k0, k0ok := const_imm(s, x.ops[0]); k0ok && k0 & 1 == 1 {
				other = x.ops[1]
			}
			if ci, ok := same_block_single(f, count, other, bi); ok && f.insts[ci].op == .ICmp && !s.fused_cmp[ci] && !s.skip[ci] {
				s.not_of[ii] = ci
				s.skip[ci] = true
			}
		}
	}

	// Variable-index GEPs used only as load / store addresses keep their
	// constant part out of the register (fold_gep_offsets).
	if !s.cg.no_gep_fold {
		for bi := f.first_block; bi != ir.NO_INDEX; bi = f.blocks[bi].next {
			for ii := f.blocks[bi].first; ii != ir.NO_INDEX; ii = f.nodes[ii].next {
				if f.insts[ii].op == .Gep && !s.skip[ii] && !s.addr_only[ii] && count[ii] > 0 {
					s.gep_folded[ii] = true
				}
			}
		}
		for u in uses {
			if s.gep_folded[u.def] && u.role != .Load_Ptr && u.role != .Store_Ptr {
				s.gep_folded[u.def] = false
			}
		}
	}

	// addr_only can only become false; iterate until stable. A constant GEP
	// that is the base of a folded GEP stays addr_only: its offset joins
	// the folded GEP's residual offset.
	for changed := true; changed; {
		changed = false
		for u in uses {
			if !s.addr_only[u.def] {
				continue
			}
			ok := u.role == .Load_Ptr || u.role == .Store_Ptr ||
				(u.role == .Gep_Base && f.insts[u.user].op == .Gep &&
					(s.addr_only[u.user] || (s.gep_folded[u.user] && f.insts[u.def].op == .Gep)))
			if !ok {
				s.addr_only[u.def] = false
				changed = true
			}
		}
	}
	// Constant GEPs used only in other blocks (sink_geps): LICM hoists
	// address computations out of loops, and the register that keeps them
	// across the loop costs more than an addi, or nothing in an address.
	if !s.cg.no_gep_fold {
		for bi := f.first_block; bi != ir.NO_INDEX; bi = f.blocks[bi].next {
			for ii := f.blocks[bi].first; ii != ir.NO_INDEX; ii = f.nodes[ii].next {
				if f.insts[ii].op == .Gep && !s.skip[ii] && !s.addr_only[ii] && count[ii] > 0 {
					if _, ok := gep_const_offset(s, &f.insts[ii]); ok {
						s.gep_sunk[ii] = true
					}
				}
			}
		}
		for u in uses {
			if s.gep_sunk[u.def] && (f.insts[u.user].op == .Phi || f.nodes[u.user].block == f.nodes[u.def].block) {
				s.gep_sunk[u.def] = false
			}
		}
		for i in 0 ..< n {
			if s.gep_sunk[i] {
				s.gep_off[i], _ = gep_const_offset(s, &f.insts[i])
			}
		}
	}
	fold_gep_offsets(s)
	_ = m
}

// Residual offsets of folded GEPs: the GEP's own constant part plus the
// offsets of the constant GEPs below it that are addr_only (never
// materialized), so `ld x, 0x20(t)` with t = cl + 8 * i in place of an
// `addi` for cl->upvals kept in a register (or spilled) across the loop
// that LICM hoisted it out of. LLVM's CodeGenPrepare sinks such address
// computations into the memory operations' addressing modes.
@(private)
fold_gep_offsets :: proc(s: ^Isel) {
	f := s.f
	for bi := f.first_block; bi != ir.NO_INDEX; bi = f.blocks[bi].next {
		for ii := f.blocks[bi].first; ii != ir.NO_INDEX; ii = f.nodes[ii].next {
			if !s.gep_folded[ii] {
				continue
			}
			_, off := gep_root(s, f.insts[ii].ops[0])
			s.gep_resid[ii] = off + gep_own_offset(s, &f.insts[ii])
		}
	}
}

// The value below a chain of addr_only constant GEPs and their summed
// offset.
@(private)
gep_root :: proc(s: ^Isel, v: ir.Value) -> (ir.Value, i64) {
	v := v
	off: i64
	for ir.value_tag(v) == .Inst {
		x := ir.value_index(v)
		if !(s.addr_only[x] || s.gep_sunk[x]) || s.f.insts[x].op != .Gep {
			break
		}
		off += s.gep_off[x]
		v = s.f.insts[x].ops[0]
	}
	return v, off
}

// The constant part of a GEP's offset (its constant indices).
@(private)
gep_own_offset :: proc(s: ^Isel, inst: ^ir.Inst) -> i64 {
	m := s.m
	src := inst.type
	off: i64
	if k, ok := const_int_of(s, inst.ops[1]); ok {
		off += k * i64(m.types[src].size)
	}
	if inst.ops[2] != ir.NONE {
		sty := m.types[src]
		k, ok := const_int_of(s, inst.ops[2])
		if ok {
			#partial switch sty.kind {
			case .Struct: off += i64(ir.field_offset(m, src, int(k)))
			case .Array:  off += k * i64(m.types[sty.elem].size)
			}
		}
	}
	return off
}

// Dead code elimination in isel: a pure instruction whose result no
// instruction reads, after removing those that are dead themselves, is not
// emitted (skip). LLVM's selection DAG drops such nodes the same way, so
// IR that a middle-end pass left unswept (GVN leaves the zext / sext of a
// compare it replaced) costs nothing. Pure: arithmetic, compares, casts,
// GEP, select, and loads that are neither volatile nor atomic. Uses by
// phis count (dead phi webs are found later, with phi_dead).
@(private)
mark_dead :: proc(s: ^Isel) {
	f := s.f
	n := len(f.insts)
	pure :: proc(inst: ^ir.Inst) -> bool {
		#partial switch inst.op {
		case .Load:
			return .Volatile not_in inst.flags && ir.Ordering(inst.sub) == .Not_Atomic
		case .ICmp, .FCmp, .FNeg, .Gep, .Select:
			return true
		}
		return ir.is_binary(inst.op) || ir.is_cast(inst.op)
	}
	nuses := make([]u32, n, context.temp_allocator)
	count :: #force_inline proc(nuses: []u32, v: ir.Value) {
		if v != ir.NONE && ir.value_tag(v) == .Inst {
			nuses[ir.value_index(v)] += 1
		}
	}
	for bi := f.first_block; bi != ir.NO_INDEX; bi = f.blocks[bi].next {
		for ii := f.blocks[bi].first; ii != ir.NO_INDEX; ii = f.nodes[ii].next {
			inst := &f.insts[ii]
			#partial switch inst.op {
			case .Phi:
				for k in 0 ..< ir.phi_count(inst) {
					count(nuses, ir.phi_value(f, inst, k))
				}
			case .Call:
				count(nuses, ir.call_callee(f, inst))
				for a in ir.call_args(f, inst) {
					count(nuses, a)
				}
			case .Switch:
				count(nuses, ir.switch_cond(f, inst))
			case .Br:
			case .Cond_Br:
				count(nuses, inst.ops[0])
			case:
				for o in inst.ops {
					count(nuses, o)
				}
			}
		}
	}
	work: [dynamic]u32
	work.allocator = context.temp_allocator
	for bi := f.first_block; bi != ir.NO_INDEX; bi = f.blocks[bi].next {
		for ii := f.blocks[bi].first; ii != ir.NO_INDEX; ii = f.nodes[ii].next {
			if nuses[ii] == 0 && pure(&f.insts[ii]) {
				s.skip[ii] = true
				append(&work, ii)
			}
		}
	}
	for len(work) > 0 {
		inst := &f.insts[pop(&work)]
		for o in inst.ops { // pure instructions keep all operands in ops
			if o == ir.NONE || ir.value_tag(o) != .Inst {
				continue
			}
			x := ir.value_index(o)
			nuses[x] -= 1
			if nuses[x] == 0 && !s.skip[x] && pure(&f.insts[x]) {
				s.skip[x] = true
				append(&work, x)
			}
		}
	}
}

// The constant byte offset of a GEP whose indices are all constants.
@(private)
gep_const_offset :: proc(s: ^Isel, inst: ^ir.Inst) -> (i64, bool) {
	m := s.m
	src := inst.type
	k0, ok0 := const_int_of(s, inst.ops[1])
	if !ok0 {
		return 0, false
	}
	off := k0 * i64(m.types[src].size)
	if inst.ops[2] != ir.NONE {
		k1, ok1 := const_int_of(s, inst.ops[2])
		if !ok1 {
			return 0, false
		}
		sty := m.types[src]
		#partial switch sty.kind {
		case .Struct:
			off += i64(ir.field_offset(m, src, int(k1)))
		case .Array:
			off += k1 * i64(m.types[sty.elem].size)
		case:
			return 0, false
		}
	}
	return off, true
}

// Where a load or store goes: a frame object or a base register, plus a
// constant offset, looking through foldable allocas and GEPs.
@(private)
Addr :: struct {
	frame: bool,
	obj:   u32,
	base:  Reg,
	off:   i64,
}

@(private)
address :: proc(s: ^Isel, v: ir.Value) -> Addr {
	if ir.value_tag(v) == .Inst {
		ii := ir.value_index(v)
		if s.addr_only[ii] {
			inst := &s.f.insts[ii]
			if inst.op == .Alloca {
				return Addr{frame = true, obj = s.alloca_obj[ii]}
			}
			a := address(s, inst.ops[0])
			a.off += s.gep_off[ii]
			return a
		}
		if s.gep_folded[ii] {
			return Addr{base = use(s, v), off = s.gep_resid[ii]}
		}
		if s.gep_sunk[ii] {
			a := address(s, s.f.insts[ii].ops[0])
			a.off += s.gep_off[ii]
			return a
		}
	}
	return Addr{base = use(s, v)}
}

// A load (dst) or store (value) of `op` at a + extra.
@(private)
mem_access :: proc(s: ^Isel, op: Op, reg: Reg, a: Addr, extra: i64, store: bool) {
	off := a.off + extra
	mk :: proc(op: Op, reg, base: Reg, off: i64, store: bool) -> MInst {
		return mk_store(op, reg, base, off) if store else mk_i(op, reg, base, off)
	}
	if a.frame {
		push(s.mf, mk_frame(mk(op, reg, NO_REG, off, store), a.obj)) // frame lowering handles any offset
		return
	}
	base := a.base
	if !fits_signed(off, 12) {
		base = add_const(s, base, off)
		off = 0
	}
	push(s.mf, mk(op, reg, base, off, store))
}

// Starts filling MIR block b and forgets the per-block constant cache.
@(private)
start_block :: proc(s: ^Isel, b: u32) {
	begin_block(s.mf, b)
	clear(&s.cache)
}

// The only first-class aggregate in the census: [2 x i64], a 16-byte struct
// coerced by clang for passing by value.
is_pair :: proc(m: ^ir.Module, t: ir.Type_Id) -> bool {
	ty := m.types[t]
	return ty.kind == .Array && ty.count == 2 && ty.elem == ir.T_I64
}

// Argument types with every [2 x i64] expanded to two i64 (each half is
// classified on its own, which is what the psABI says for a 2*XLEN
// aggregate: two registers, or the last register and a stack slot). Also
// returns how many of the expanded entries belong to the first n_fixed.
expand_pairs :: proc(m: ^ir.Module, types: []ir.Type_Id, n_fixed: int) -> (out: []ir.Type_Id, fixed: int) {
	list := make([dynamic]ir.Type_Id, 0, len(types) + 2, context.temp_allocator)
	for t, i in types {
		if is_pair(m, t) {
			append(&list, ir.T_I64, ir.T_I64)
		} else {
			append(&list, t)
		}
		if i == n_fixed - 1 {
			fixed = len(list)
		}
	}
	return list[:], fixed
}

// A MIR block created for the edge pred -> succ (IR block ids) of a
// conditional branch into a block with phis: it holds that edge's phi
// copies and jumps to succ.
Edge :: struct {
	mblock: u32,
	pred:   u32,
	succ:   u32,
	thread: bool, // may jump past succ (jump_after_copies)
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
	s.cache = make(map[ir.Value]Reg, context.temp_allocator)
	analyze_uses(&s)

	s.vreg_of = make([]Reg, len(f.insts), context.temp_allocator)
	s.hi_of = make([]Reg, len(f.insts), context.temp_allocator)
	for &inst, i in f.insts {
		s.vreg_of[i] = NO_REG
		s.hi_of[i] = NO_REG
		if f.nodes[i].block == ir.NO_INDEX {
			continue // removed
		}
		if t := ir.result_type(&inst); t != ir.T_VOID {
			s.vreg_of[i] = new_vreg(mf, class_of(m, t))
			if is_pair(m, t) {
				s.hi_of[i] = new_vreg(mf, .Int)
			}
		}
	}
	s.block = make([]u32, len(f.blocks), context.temp_allocator)
	for bi := f.first_block; bi != ir.NO_INDEX; bi = f.blocks[bi].next {
		s.block[bi] = new_block(mf)
	}

	first := true
	for bi := f.first_block; bi != ir.NO_INDEX; bi = f.blocks[bi].next {
		start_block(&s, s.block[bi])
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
		start_block(&s, e.mblock)
		phi_copies(&s, e.pred, e.succ)
		push(mf, mk_j(jump_after_copies(&s, e.pred, e.succ, e.thread)))
	}
	return mf
}

@(private)
isel_fail :: proc(s: ^Isel, format: string, args: ..any) -> ! {
	cg_fail("isel: @%s: %s", s.g.name, fmt.tprintf(format, ..args))
}

// An IR value in a register. Integer zero (and null) is the zero register;
// other constants and global addresses are materialized once per block.
use :: proc(s: ^Isel, v: ir.Value) -> Reg {
	tag := ir.value_tag(v)
	if tag == .Inst && s.gep_sunk[ir.value_index(v)] {
		// recomputed in each block that uses it
		if r, ok := s.cache[v]; ok {
			return r
		}
		ii := ir.value_index(v)
		r := add_const(s, use(s, s.f.insts[ii].ops[0]), s.gep_off[ii])
		s.cache[v] = r
		return r
	}
	if tag != .Const && tag != .Global {
		return use_uncached(s, v)
	}
	if k, ok := const_imm(s, v); ok && k == 0 {
		return ZERO
	}
	if r, ok := s.cache[v]; ok {
		return r
	}
	r := use_uncached(s, v)
	s.cache[v] = r
	return r
}

// The value of an integer (or null / zero / undef pointer and integer)
// constant in the value representation.
const_imm :: proc(s: ^Isel, v: ir.Value) -> (i64, bool) {
	if ir.value_tag(v) != .Const {
		return 0, false
	}
	c := &s.m.consts[ir.value_index(v)]
	#partial switch c.kind {
	case .Int:
		val := i64(c.val)
		if s.m.types[c.type].width == 1 {
			val &= 1
		}
		return val, true
	case .Null, .Zero, .Undef:
		if !ir.is_fp(s.m, c.type) && !is_pair(s.m, c.type) {
			return 0, true
		}
	}
	return 0, false
}

@(private)
use_uncached :: proc(s: ^Isel, v: ir.Value) -> Reg {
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
		case .Null, .Zero, .Undef: // undef may be any value: zero is one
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
		case .Gep:
			// address constant expression: la with the offset as addend
			sym, addend := const_address(s.cg, v, s.g.name)
			r := new_vreg(s.mf, .Int)
			push(s.mf, mk_la(r, sym, addend))
			return r
		case .Ptr_To_Int:
			r := use(s, ir.const_operands(m, c)[0])
			w := m.types[c.type].width
			return r if w == 64 else sign_extend(s, r, w)
		case .Int_To_Ptr:
			r := use(s, ir.const_operands(m, c)[0])
			w := m.types[ir.value_type(m, s.f, ir.const_operands(m, c)[0])].width
			return r if w == 64 else zero_extend(s, r, w)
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

// The two halves of a [2 x i64] value.
use_pair :: proc(s: ^Isel, v: ir.Value) -> (lo, hi: Reg) {
	idx := ir.value_index(v)
	#partial switch ir.value_tag(v) {
	case .Inst:
		return s.vreg_of[idx], s.hi_of[idx]
	case .Arg:
		return s.args[idx], s.args_hi[idx]
	case .Const:
		c := &s.m.consts[idx]
		if c.kind == .Zero || c.kind == .Undef {
			lo, hi = new_vreg(s.mf, .Int), new_vreg(s.mf, .Int)
			push(s.mf, mk_li(lo, 0))
			push(s.mf, mk_li(hi, 0))
			return
		}
	}
	isel_fail(s, "unsupported [2 x i64] operand")
}

@(private)
select_inst :: proc(s: ^Isel, ii: u32, bi: u32) {
	if s.skip[ii] {
		return // folded into a branch condition (analyze_uses)
	}
	inst := &s.f.insts[ii]
	#partial switch inst.op {
	case .Add, .Sub, .Mul, .SDiv, .UDiv, .SRem, .URem, .Shl, .LShr, .AShr, .And, .Or, .Xor:
		select_int_binary(s, ii, inst)
	case .ICmp:
		select_icmp(s, ii, inst)
	case .FAdd, .FSub, .FMul, .FDiv:
		select_fp_binary(s, ii, inst)
	case .FRem:
		select_frem(s, ii, inst)
	case .FNeg:
		a := use(s, inst.ops[0])
		push(s.mf, mk_r(.Fsgnjn_D if inst.type == ir.T_DOUBLE else .Fsgnjn_S, s.vreg_of[ii], a, a))
	case .FCmp:
		select_fcmp(s, ii, inst)
	case .FPExt, .FPTrunc, .FPToSI, .FPToUI, .SIToFP, .UIToFP:
		select_fp_cast(s, ii, inst)
	case .Gep:
		select_gep(s, ii, inst)
	case .PtrToInt:
		// keep the low bits of the address, in the representation
		r := use(s, inst.ops[0])
		w := s.m.types[inst.type].width
		push(s.mf, mk_mv(s.vreg_of[ii], r if w == 64 else sign_extend(s, r, w)))
	case .BitCast:
		// the same bits in the other register file: fmv.d.x / fmv.w.x and
		// back (fmv.x.w sign-extends, the i32 representation)
		r := use(s, inst.ops[0])
		src := ir.value_type(s.m, s.f, inst.ops[0])
		d := s.vreg_of[ii]
		switch {
		case ir.is_int(s.m, src) && inst.type == ir.T_DOUBLE: push(s.mf, mk_r1(.Fmv_D_X, d, r))
		case ir.is_int(s.m, src) && inst.type == ir.T_FLOAT:  push(s.mf, mk_r1(.Fmv_W_X, d, r))
		case src == ir.T_DOUBLE && ir.is_int(s.m, inst.type): push(s.mf, mk_r1(.Fmv_X_D, d, r))
		case src == ir.T_FLOAT && ir.is_int(s.m, inst.type):  push(s.mf, mk_r1(.Fmv_X_W, d, r))
		case:                                                  push(s.mf, mk_mv(d, r))
		}
	case .IntToPtr:
		// LLVM zero-extends a narrower integer to pointer width
		r := use(s, inst.ops[0])
		w := s.m.types[ir.value_type(s.m, s.f, inst.ops[0])].width
		push(s.mf, mk_mv(s.vreg_of[ii], r if w == 64 else zero_extend(s, r, w)))
	case .Switch:
		select_switch(s, inst, bi)
	case .Select:
		select_select(s, ii, inst)
	case .Phi:
		// lowered as copies at the end of each predecessor (phi_copies)
	case .Br:
		phi_copies(s, bi, ir.value_index(inst.ops[0]))
		push(s.mf, mk_j(jump_after_copies(s, bi, ir.value_index(inst.ops[0]), true)))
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
	if is_pair(m, t) {
		lo, hi := use_pair(s, v)
		push(s.mf, mk_mv(A0, lo))
		push(s.mf, mk_mv(A1, hi))
		push(s.mf, mk_ret(reg_set_of(A0, A1)))
		return
	}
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
	s.alloca_obj[ii] = obj
	if !s.addr_only[ii] {
		push(s.mf, mk_frame(mk_i(.Addi, s.vreg_of[ii], NO_REG, 0), obj))
	}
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
	a := address(s, inst.ops[0])
	if is_pair(s.m, inst.type) {
		mem_access(s, .Ld, s.vreg_of[ii], a, 0, false)
		mem_access(s, .Ld, s.hi_of[ii], a, 8, false)
		return
	}
	op, _ := mem_ops(s, inst.type)
	if s.zext_load[ii] {
		#partial switch op {
		case .Lb: op = .Lbu
		case .Lh: op = .Lhu
		case .Lw: op = .Lwu
		}
	}
	mem_access(s, op, s.vreg_of[ii], a, 0, false)
}

@(private)
select_store :: proc(s: ^Isel, inst: ^ir.Inst) {
	check_ordering(s, inst)
	if is_pair(s.m, ir.value_type(s.m, s.f, inst.ops[0])) {
		lo, hi := use_pair(s, inst.ops[0])
		a := address(s, inst.ops[1])
		mem_access(s, .Sd, lo, a, 0, true)
		mem_access(s, .Sd, hi, a, 8, true)
		return
	}
	_, op := mem_ops(s, ir.value_type(s.m, s.f, inst.ops[0]))
	value := use(s, inst.ops[0])
	mem_access(s, op, value, address(s, inst.ops[1]), 0, true)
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
	if ty.kind != .Int || ty.width >= 64 {
		return r
	}
	if is_virtual(r) && ty.width > 1 {
		if .Signext in attrs {
			append(&s.mf.known_ext, Known_Ext{r, Ext{64, u8(ty.width)}})
		} else if .Zeroext in attrs && ty.width < 32 {
			append(&s.mf.known_ext, Known_Ext{r, Ext{u8(ty.width), u8(ty.width + 1)}})
		}
	}
	if .Signext in attrs {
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
	s.args_hi = make([]Reg, len(params), context.temp_allocator)
	flat, _ := expand_pairs(m, params, len(params))
	locs, named_stack := classify_args(m, flat, len(flat))
	if m.types[s.g.type].vararg {
		// Save the argument registers not used by named parameters at the
		// top of the frame, directly below the caller's stack arguments, so
		// all variadic arguments are contiguous. va_list is a pointer into
		// that sequence.
		n_int := 0
		for l in locs {
			if l.kind == .Int_Reg {
				n_int += 1
			}
		}
		s.mf.va_save_bytes = i64(8 * (8 - n_int))
		for k in n_int ..< 8 {
			obj := new_incoming_object(s.mf, -i64(8 * (8 - k)))
			push(s.mf, mk_frame(mk_store(.Sd, ARG_INT[k], NO_REG, 0), obj))
			if k == n_int {
				s.va_first = obj
			}
		}
		if n_int == 8 {
			s.va_first = new_incoming_object(s.mf, named_stack)
		}
	}
	k := 0 // index into flat / locs
	for t, i in params {
		attrs := m.param_attrs[s.g.param_attrs + u32(i)] if len(m.param_attrs) > int(s.g.param_attrs) + i else ir.Param_Attrs{}
		if is_pair(m, t) {
			s.args[i] = receive_arg(s, ir.T_I64, locs[k])
			s.args_hi[i] = receive_arg(s, ir.T_I64, locs[k + 1])
			k += 2
			continue
		}
		r := receive_arg(s, t, locs[k])
		k += 1
		s.args[i] = r if ir.is_fp(m, t) else normalize(s, r, t, attrs)
		s.args_hi[i] = NO_REG
	}
}

// One incoming argument of type t from its location into a new vreg.
@(private)
receive_arg :: proc(s: ^Isel, t: ir.Type_Id, loc: Arg_Loc) -> Reg {
	m := s.m
	fp := ir.is_fp(m, t)
	r := new_vreg(s.mf, class_of(m, t))
	switch loc.kind {
	case .Fp_Reg:
		push(s.mf, mk_mv(r, loc.reg))
	case .Int_Reg:
		if fp {
			push(s.mf, mk_r1(.Fmv_D_X if t == ir.T_DOUBLE else .Fmv_W_X, r, loc.reg))
		} else {
			push(s.mf, mk_mv(r, loc.reg))
		}
	case .Stack:
		obj := new_incoming_object(s.mf, loc.off)
		op := Op.Ld
		if fp {
			op = .Fld if t == ir.T_DOUBLE else .Flw
		}
		push(s.mf, mk_frame(mk_i(op, r, NO_REG, 0), obj))
	}
	return r
}

// --- small memcpy / memmove / memset inline ---
//
// A constant size of at most MEM_INLINE_OPS accesses at the widest width
// the `align` attributes allow (LLVM's RISC-V limit is 8 stores for memcpy
// and memset); larger, volatile or unknown sizes stay libc calls. memmove
// loads everything before storing, so overlap is harmless.

@(private)
MEM_INLINE_OPS :: 8

Mem_Kind :: enum u8 {
	Cpy,
	Move,
	Set,
}

Mem_Plan :: struct {
	kind:  Mem_Kind,
	size:  i64,
	width: i64, // widest access, a power of two <= 8
}

@(private)
mem_inline_plan :: proc(s: ^Isel, inst: ^ir.Inst) -> (Mem_Plan, bool) {
	f := s.f
	callee := ir.call_callee(f, inst)
	if ir.value_tag(callee) != .Global {
		return {}, false
	}
	name := s.m.globals[ir.value_index(callee)].name
	plan: Mem_Plan
	switch {
	case has_prefix(name, "llvm.memcpy."):  plan.kind = .Cpy
	case has_prefix(name, "llvm.memmove."): plan.kind = .Move
	case has_prefix(name, "llvm.memset."):  plan.kind = .Set
	case: return {}, false
	}
	args := ir.call_args(f, inst)
	size, ok := const_imm(s, args[2])
	vol, vok := const_imm(s, args[3])
	if !ok || !vok || vol != 0 || size <= 0 {
		return {}, false
	}
	align := ir.param_align(ir.call_arg_attrs(f, inst, 0))
	if plan.kind != .Set {
		align = min(align, ir.param_align(ir.call_arg_attrs(f, inst, 1)))
	}
	plan.size = size
	plan.width = i64(min(align, 8))
	n: i64
	for off: i64 = 0; off < size; off += chunk_width(plan, off) {
		n += 1
	}
	if n > MEM_INLINE_OPS {
		return {}, false
	}
	return plan, true
}

// Width of the access at `off`: the widest power of two <= plan.width that
// fits in what is left.
@(private)
chunk_width :: proc(plan: Mem_Plan, off: i64) -> i64 {
	w := plan.width
	for w > plan.size - off {
		w /= 2
	}
	return w
}

@(private)
MEM_WIDTH_OPS := [9][2]Op{1 = {.Lb, .Sb}, 2 = {.Lh, .Sh}, 4 = {.Lw, .Sw}, 8 = {.Ld, .Sd}}

@(private)
select_mem_inline :: proc(s: ^Isel, inst: ^ir.Inst, plan: Mem_Plan) {
	args := ir.call_args(s.f, inst)
	dst := address(s, args[0])
	switch plan.kind {
	case .Set:
		// the byte replicated over 8 bytes
		val := ZERO
		if k, ok := const_imm(s, args[1]); ok {
			if k & 0xff != 0 {
				val = new_vreg(s.mf, .Int)
				push(s.mf, mk_li(val, i64(u64(k & 0xff) * 0x0101_0101_0101_0101)))
			}
		} else {
			b := new_vreg(s.mf, .Int)
			push(s.mf, mk_i(.Andi, b, use(s, args[1]), 0xff))
			ones := new_vreg(s.mf, .Int)
			push(s.mf, mk_li(ones, 0x0101_0101_0101_0101))
			val = new_vreg(s.mf, .Int)
			push(s.mf, mk_r(.Mul, val, b, ones))
		}
		for off: i64 = 0; off < plan.size; {
			w := chunk_width(plan, off)
			mem_access(s, MEM_WIDTH_OPS[w][1], val, dst, off, true)
			off += w
		}
	case .Cpy, .Move:
		src := address(s, args[1])
		Chunk :: struct {
			off, w: i64,
			r:      Reg,
		}
		chunks: [MEM_INLINE_OPS]Chunk
		n := 0
		for off: i64 = 0; off < plan.size; {
			w := chunk_width(plan, off)
			r := new_vreg(s.mf, .Int)
			mem_access(s, MEM_WIDTH_OPS[w][0], r, src, off, false)
			if plan.kind == .Cpy {
				mem_access(s, MEM_WIDTH_OPS[w][1], r, dst, off, true)
			} else {
				chunks[n] = {off, w, r}
				n += 1
			}
			off += w
		}
		for c in chunks[:n] {
			mem_access(s, MEM_WIDTH_OPS[c.w][1], c.r, dst, c.off, true)
		}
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

// llvm.<name>.f64 intrinsics that are libm functions of the same name
// (the census list; .f32 would map to <name>f).
@(private)
MATH_LIBCALLS := [?]string{
	"floor", "ceil", "pow", "log", "log2", "log10", "exp",
	"sin", "cos", "tan", "asin", "acos", "atan2",
}

@(private)
has_prefix :: proc(s, prefix: string) -> bool {
	return len(s) >= len(prefix) && s[:len(prefix)] == prefix
}

@(private)
select_call :: proc(s: ^Isel, ii: u32, inst: ^ir.Inst) {
	m := s.m
	f := s.f
	callee := ir.call_callee(f, inst)
	fnty := ir.call_func_type(inst)
	if .Returns_Twice in inst.flags {
		s.mf.returns_twice = true
	}
	args := ir.call_args(f, inst)
	n_fixed := len(ir.type_members(m, fnty))
	ret_t := m.types[fnty].elem
	sym := NO_SYM

	if ir.value_tag(callee) == .Global {
		g := &m.globals[ir.value_index(callee)]
		sym = s.cg.syms[ir.value_index(callee)]
		if has_prefix(g.name, "llvm.") {
			if plan, ok := mem_inline_plan(s, inst); ok {
				select_mem_inline(s, inst, plan)
				return
			}
			if select_inline_intrinsic(s, ii, g.name, args) {
				return
			}
			sym = intrinsic_libcall(s, g.name)
			if has_prefix(g.name, "llvm.mem") {
				args = args[:3]
				n_fixed = 3
			}
		}
	}

	types := make([dynamic]ir.Type_Id, 0, len(args) + 2, context.temp_allocator)
	vals := make([dynamic]Reg, 0, len(args) + 2, context.temp_allocator)
	fixed_flat := 0
	for a, i in args {
		t := ir.value_type(m, f, a)
		if is_pair(m, t) {
			lo, hi := use_pair(s, a)
			append(&types, ir.T_I64, ir.T_I64)
			append(&vals, lo, hi)
		} else {
			r := use(s, a)
			ty := m.types[t]
			if ty.kind == .Int && ty.width < 64 && .Zeroext in ir.call_arg_attrs(f, inst, u32(i)) {
				r = zero_extend(s, r, ty.width)
			}
			append(&types, t)
			append(&vals, r)
		}
		if i == n_fixed - 1 {
			fixed_flat = len(vals)
		}
	}
	target := NO_REG
	if sym == NO_SYM {
		target = use(s, callee)
	}
	dst := s.vreg_of[ii] if ret_t != ir.T_VOID else NO_REG
	if is_pair(m, ret_t) {
		// returned in a0 (low half) and a1 (high half)
		emit_call(s, sym, target, vals[:], types[:], fixed_flat, ir.T_VOID, {}, NO_REG, pair_ret = true)
		push(s.mf, mk_mv(s.vreg_of[ii], A0))
		push(s.mf, mk_mv(s.hi_of[ii], A1))
		return
	}
	emit_call(s, sym, target, vals[:], types[:], fixed_flat, ret_t, ir.call_ret_attrs(f, inst), dst)
}

// The call sequence for values already in registers: moves into the
// argument registers (or stores to the outgoing area), the call, and the
// result moved into dst (normalized to the value representation).
emit_call :: proc(s: ^Isel, sym: obj.Symbol_Id, target: Reg, vals: []Reg, types: []ir.Type_Id, n_fixed: int, ret_t: ir.Type_Id, ret_attrs: ir.Param_Attrs, dst: Reg, pair_ret := false) {
	m := s.m
	locs, stack_bytes := classify_args(m, types, n_fixed)
	// FP values headed for integer registers move over first, so nothing
	// runs between the moves into a0-a7.
	regs := make([]Reg, len(vals), context.temp_allocator)
	for v, i in vals {
		regs[i] = v
		if ir.is_fp(m, types[i]) && locs[i].kind == .Int_Reg {
			x := new_vreg(s.mf, .Int)
			push(s.mf, mk_r1(.Fmv_X_D if types[i] == ir.T_DOUBLE else .Fmv_X_W, x, v))
			regs[i] = x
		}
	}
	info := Call_Info{stack_bytes = u32(stack_bytes)}
	for loc, i in locs {
		switch loc.kind {
		case .Int_Reg, .Fp_Reg:
			push(s.mf, mk_mv(loc.reg, regs[i]))
			info.args += {int(loc.reg)}
		case .Stack:
			op := Op.Sd
			if reg_class(s.mf, regs[i]) == .Fp {
				op = .Fsd if types[i] == ir.T_DOUBLE else .Fsw
			}
			push(s.mf, mk_store(op, regs[i], SP, loc.off))
		}
	}
	if ret_t != ir.T_VOID {
		info.results = RET_FA0 if ir.is_fp(m, ret_t) else RET_A0
	}
	if pair_ret {
		info.results = reg_set_of(A0, A1)
	}
	if sym != NO_SYM {
		push(s.mf, mk_call(s.mf, sym, info))
	} else {
		push(s.mf, mk_call_ind(s.mf, target, info))
	}
	if dst == NO_REG {
		return
	}
	if ir.is_fp(m, ret_t) {
		push(s.mf, mk_mv(dst, FA0))
	} else {
		tmp := new_vreg(s.mf, .Int)
		push(s.mf, mk_mv(tmp, A0))
		push(s.mf, mk_mv(dst, normalize(s, tmp, ret_t, ret_attrs)))
	}
}

// The libc / libm function an intrinsic becomes, or a loud failure.
@(private)
intrinsic_libcall :: proc(s: ^Isel, name: string) -> obj.Symbol_Id {
	for lc in INTRINSIC_LIBCALLS {
		if has_prefix(name, lc[0]) {
			return libcall_symbol(s.cg, lc[1])
		}
	}
	for fn in MATH_LIBCALLS {
		if name == fmt.tprintf("llvm.%s.f64", fn) {
			return libcall_symbol(s.cg, fn)
		}
		if name == fmt.tprintf("llvm.%s.f32", fn) {
			return libcall_symbol(s.cg, fmt.aprintf("%sf", fn))
		}
	}
	isel_fail(s, "unsupported intrinsic @%s", name)
}

// Intrinsics that are a few instructions: fabs, sqrt (hardware), abs.
@(private)
select_inline_intrinsic :: proc(s: ^Isel, ii: u32, name: string, args: []ir.Value) -> bool {
	d := s.vreg_of[ii]
	switch name {
	case "llvm.fabs.f64", "llvm.fabs.f32":
		a := use(s, args[0])
		push(s.mf, mk_r(.Fsgnjx_D if name == "llvm.fabs.f64" else .Fsgnjx_S, d, a, a))
	case "llvm.sqrt.f64", "llvm.sqrt.f32":
		push(s.mf, mk_r1(.Fsqrt_D if name == "llvm.sqrt.f64" else .Fsqrt_S, d, use(s, args[0]), RM_DYN))
	case "llvm.abs.i32", "llvm.abs.i64":
		// (x ^ m) - m with m = x >> 63 (all ones if negative); the i32 form
		// subtracts with subw so INT_MIN stays INT_MIN, as LLVM defines it
		// when the poison flag is false.
		x := use(s, args[0])
		sign, t := new_vreg(s.mf, .Int), new_vreg(s.mf, .Int)
		push(s.mf, mk_i(.Srai, sign, x, 63))
		push(s.mf, mk_r(.Xor, t, x, sign))
		push(s.mf, mk_r(.Subw if name == "llvm.abs.i32" else .Sub, d, t, sign))
	case "llvm.smin.i8", "llvm.smin.i16", "llvm.smin.i32", "llvm.smin.i64",
	     "llvm.smax.i8", "llvm.smax.i16", "llvm.smax.i32", "llvm.smax.i64",
	     "llvm.umin.i8", "llvm.umin.i16", "llvm.umin.i32", "llvm.umin.i64",
	     "llvm.umax.i8", "llvm.umax.i16", "llvm.umax.i32", "llvm.umax.i64":
		// t = a < b (signed or unsigned); m = -t; d = a ^ ((a ^ b) & m):
		// b where t (min) or where !t (max). Narrow values are sign-extended
		// in registers, which keeps both orders, so one compare serves every
		// width (opt's licm and instcombine produce these).
		a, b := use(s, args[0]), use(s, args[1])
		unsigned := name[5] == 'u'
		is_max := name[6:9] == "max"
		t, m, x, y := new_vreg(s.mf, .Int), new_vreg(s.mf, .Int), new_vreg(s.mf, .Int), new_vreg(s.mf, .Int)
		push(s.mf, mk_r(.Sltu if unsigned else .Slt, t, a, b))
		if is_max {
			push(s.mf, mk_i(.Addi, m, t, -1)) // all ones where a >= b
		} else {
			push(s.mf, mk_r(.Sub, m, ZERO, t)) // all ones where a < b
		}
		push(s.mf, mk_r(.Xor, x, a, b))
		push(s.mf, mk_r(.And, y, x, m))
		// min: m = -t selects a where a < b: d = b ^ ((a ^ b) & m)
		// max: m = t - 1 selects a where a >= b: d = b ^ ((a ^ b) & m)
		push(s.mf, mk_r(.Xor, d, b, y))
	case "llvm.va_start.p0":
		// *ap = address of the first variadic argument
		if !s.m.types[s.g.type].vararg {
			isel_fail(s, "va_start in a function that is not variadic")
		}
		addr := new_vreg(s.mf, .Int)
		push(s.mf, mk_frame(mk_i(.Addi, addr, NO_REG, 0), s.va_first))
		push(s.mf, mk_store(.Sd, addr, use(s, args[0]), 0))
	case "llvm.va_end.p0":
		// nothing to release
	case:
		return false
	}
	return true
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
	// the name may come from the per-function arena: keep a copy
	kept := strings.clone(name, cg.alloc)
	sym := obj.add_symbol(cg.o, kept, obj.UNDEF, bind = .Global)
	cg.libcalls[kept] = sym
	return sym
}

// trunc, zext, sext between integer types, in the value representation.
@(private)
select_int_cast :: proc(s: ^Isel, ii: u32, inst: ^ir.Inst) {
	if s.skip[ii] {
		return // folded into a branch (analyze_uses)
	}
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
		x := inst.ops[0]
		loaded := ir.value_tag(x) == .Inst && s.zext_load[ir.value_index(x)] // already zero-extended
		if from > 1 && from < 64 && !loaded {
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
	if ci := s.not_of[ii]; ci != ir.NO_INDEX {
		inverse := s.f.insts[ci]
		inverse.sub = u8(INVERSE_ICMP[ir.ICmp_Pred(inverse.sub)])
		select_icmp(s, ii, &inverse) // into the xor's register
		return
	}
	ty := s.m.types[inst.type]
	if ty.kind != .Int {
		isel_fail(s, "'%s' on a non-integer type", ir.OPCODE_NAMES[inst.op])
	}
	if select_int_binary_imm(s, ii, inst, ty.width) {
		return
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

// Immediate forms (addi, andi, slli, ...) when one operand is a constant
// that fits the 12-bit immediate (or the shift range). Returns false when
// no immediate form applies.
@(private)
select_int_binary_imm :: proc(s: ^Isel, ii: u32, inst: ^ir.Inst, width: u32) -> bool {
	op := inst.op
	x, kv := inst.ops[0], inst.ops[1]
	k, ok := const_imm(s, kv)
	if !ok {
		#partial switch op {
		case .Add, .Mul, .And, .Or, .Xor: // commutative: constant on the left
			k, ok = const_imm(s, x)
			x = inst.ops[1]
		}
		if !ok {
			return false
		}
	}
	if op == .Sub {
		k = -k
	}
	if width == 1 || width > 64 {
		return false
	}
	// x * 2^c is x << c (same low bits, so the same wrapped result)
	if op == .Mul && k > 0 && k & (k - 1) == 0 {
		op, k = .Shl, i64(bits_of(u64(k)) - 1)
	}
	if !s.cg.no_const_divmul && select_const_divmul(s, ii, inst, op, x, k, width) {
		return true
	}
	shift := op == .Shl || op == .LShr || op == .AShr
	if shift {
		if k < 0 || k >= i64(width) {
			return false // poison in LLVM; leave it to the register form
		}
	} else if !fits_signed(k, 12) {
		return false
	}
	// (x >> c) & m with every bit the shift can leave inside m: no and
	if op == .And && ir.value_tag(x) == .Inst && width <= 64 {
		sh := &s.f.insts[ir.value_index(x)]
		if c, cok := const_imm(s, sh.ops[1]); sh.op == .LShr && cok && c > 0 && c < i64(width) {
			left := (u64(1) << (u64(width) - u64(c))) - 1
			if u64(k) & left == left {
				k = -1
			}
		}
	}
	// identities: x + 0, x | 0, x ^ 0, x << 0, x >> 0, x & -1
	if (k == 0 && op != .And) || (k == -1 && op == .And) {
		#partial switch op {
		case .Add, .Sub, .Or, .Xor, .Shl, .LShr, .AShr, .And:
			push(s.mf, mk_mv(s.vreg_of[ii], use(s, x)))
			return true
		}
	}
	iop: Op
	switch width {
	case 64:
		#partial switch op {
		case .Add, .Sub: iop = .Addi
		case .And:       iop = .Andi
		case .Or:        iop = .Ori
		case .Xor:       iop = .Xori
		case .Shl:       iop = .Slli
		case .LShr:      iop = .Srli
		case .AShr:      iop = .Srai
		case: return false
		}
	case 32:
		#partial switch op {
		case .Add, .Sub: iop = .Addiw
		case .And:       iop = .Andi // sign-extended inputs and imm: result stays sign-extended
		case .Or:        iop = .Ori
		case .Xor:       iop = .Xori
		case .Shl:       iop = .Slliw
		case .LShr:      iop = .Srliw
		case .AShr:      iop = .Sraiw
		case: return false
		}
	case 8, 16:
		#partial switch op {
		case .Add, .Sub: iop = .Addi
		case .And:       iop = .Andi
		case .Or:        iop = .Ori
		case .Xor:       iop = .Xori
		case .Shl:       iop = .Slli
		case .LShr:      iop = .Srli
		case .AShr:      iop = .Srai
		case: return false
		}
	case:
		return false
	}
	a := use(s, x)
	d := s.vreg_of[ii]
	if width == 8 || width == 16 {
		// same rules as the register form: zero-extend for lshr, re-extend
		// results that can leave the width
		if op == .LShr {
			a = zero_extend(s, a, width)
		}
		t := new_vreg(s.mf, .Int)
		push(s.mf, mk_i(iop, t, a, k))
		#partial switch op {
		case .Add, .Sub, .Shl, .LShr:
			t = sign_extend(s, t, width)
		}
		push(s.mf, mk_mv(d, t))
		return true
	}
	push(s.mf, mk_i(iop, d, a, k))
	return true
}

// Division and remainder by a power of two, multiplication by
// (2^a +- 1) * 2^b: shifts and adds instead of div / rem (about 20 cycles on
// in-order cores such as the U74 or X60, in LLVM's scheduling models) and
// mul (about 6), as LLVM does. All on the 64-bit value representation
// (i8 / i16 / i32 sign-extended), where the arithmetic is exact.
//   udiv x, 2^c   srliw (i32) / srli (i64) / slli + srli (i8, i16)
//   urem x, 2^c   andi, or slli + srli: the low c bits
//   sdiv x, 2^c   (x + bias) >> c, bias = 2^c - 1 if x < 0 else 0
//                 (srai 63, srli 64-c); `exact`: srai alone
//   srem x, 2^c   x - ((x + bias) & -2^c)
//   other divisors: multiply-high (udiv_magic, sdiv_magic); `sdiv exact`
//                 by 2^c * odd: srai c, then mul by odd's inverse mod 2^64
@(private)
select_const_divmul :: proc(s: ^Isel, ii: u32, inst: ^ir.Inst, op: ir.Opcode, xv: ir.Value, k: i64, width: u32) -> bool {
	if width != 8 && width != 16 && width != 32 && width != 64 {
		return false
	}
	mf := s.mf
	d := s.vreg_of[ii]
	sh := u32(64 - width)
	#partial switch op {
	case .Mul:
		if k <= 0 || !mul_decomposes(u64(k)) {
			return false
		}
		r := mul_shift_add(s, use(s, xv), u64(k))
		if width < 64 {
			r = sign_extend(s, r, width)
		}
		push(mf, mk_mv(d, r))
		return true
	case .UDiv, .URem:
		ku := u64(k) if width == 64 else u64(k) & ((u64(1) << width) - 1)
		if ku == 0 {
			return false
		}
		x := use(s, xv)
		if ku & (ku - 1) != 0 {
			// any other divisor: multiply-high (32 and 64 bits)
			if width != 32 && width != 64 {
				return false
			}
			q := udiv_magic(s, x, ku, width)
			if op == .UDiv {
				push(mf, mk_mv(d, q))
			} else {
				// x - q * d; for i32 the low 32 bits, sign-extended (subw)
				push(mf, mk_r(.Subw if width == 32 else .Sub, d, x, mul_const(s, q, ku)))
			}
			return true
		}
		c := u32(bits_of(ku) - 1)
		if op == .URem {
			if c == 0 {
				push(mf, mk_mv(d, ZERO))
			} else if c <= 11 {
				push(mf, mk_i(.Andi, d, x, i64(ku - 1)))
			} else {
				t := new_vreg(mf, .Int)
				push(mf, mk_i(.Slli, t, x, i64(64 - c)))
				push(mf, mk_i(.Srli, d, t, i64(64 - c)))
			}
			return true
		}
		if c == 0 {
			push(mf, mk_mv(d, x))
			return true
		}
		switch width {
		case 64:
			push(mf, mk_i(.Srli, d, x, i64(c)))
		case 32:
			push(mf, mk_i(.Srliw, d, x, i64(c)))
		case:
			t := new_vreg(mf, .Int)
			push(mf, mk_i(.Slli, t, x, i64(sh)))
			push(mf, mk_i(.Srli, d, t, i64(sh + c)))
		}
		return true
	case .SDiv, .SRem:
		ks := i64(u64(k) << sh) >> sh // the constant as a signed width-bit value
		if ks == 0 || ks == min(i64) >> sh {
			return false // division by zero; the minimum has no positive magnitude
		}
		neg := ks < 0
		a := u64(-ks if neg else ks)
		x := use(s, xv)
		// srem by -a is srem by a; sdiv by -a is -(sdiv by a)
		finish :: proc(s: ^Isel, d, q: Reg, neg: bool) {
			if neg {
				push(s.mf, mk_r(.Sub, d, ZERO, q))
			} else {
				push(s.mf, mk_mv(d, q))
			}
		}
		if a & (a - 1) != 0 && op == .SDiv && .Exact in inst.flags {
			// exact: (x >> c) times the inverse of the odd part modulo 2^64
			// (the quotient times odd is x >> c exactly, so the wrapped
			// product is the quotient itself, for any width)
			c := u64(ctz(a))
			odd := a >> c
			inv := odd // Newton: correct bits double each step (3 -> 96)
			for _ in 0 ..< 5 {
				inv *= 2 - odd * inv
			}
			t := x
			if c > 0 {
				t = new_vreg(mf, .Int)
				push(mf, mk_i(.Srai, t, x, i64(c)))
			}
			mr := new_vreg(mf, .Int)
			push(mf, mk_li(mr, i64(inv)))
			q := new_vreg(mf, .Int)
			push(mf, mk_r(.Mul, q, t, mr))
			finish(s, d, q, neg)
			return true
		}
		if a & (a - 1) != 0 {
			if width != 32 && width != 64 {
				return false
			}
			q := sdiv_magic(s, x, a, width)
			if op == .SDiv {
				finish(s, d, q, neg)
			} else {
				push(mf, mk_r(.Sub, d, x, mul_const(s, q, a)))
			}
			return true
		}
		c := u32(bits_of(a) - 1)
		if c == 0 {
			if op == .SDiv {
				finish(s, d, x, neg)
			} else {
				push(mf, mk_mv(d, ZERO))
			}
			return true
		}
		if op == .SDiv && .Exact in inst.flags {
			q := new_vreg(mf, .Int)
			push(mf, mk_i(.Srai, q, x, i64(c)))
			finish(s, d, q, neg)
			return true
		}
		bias := new_vreg(mf, .Int)
		if c == 1 {
			push(mf, mk_i(.Srli, bias, x, 63))
		} else {
			t := new_vreg(mf, .Int)
			push(mf, mk_i(.Srai, t, x, 63))
			push(mf, mk_i(.Srli, bias, t, i64(64 - c)))
		}
		y := new_vreg(mf, .Int)
		push(mf, mk_r(.Add, y, x, bias))
		if op == .SDiv {
			q := new_vreg(mf, .Int)
			push(mf, mk_i(.Srai, q, y, i64(c)))
			finish(s, d, q, neg)
			return true
		}
		m := new_vreg(mf, .Int)
		if c <= 11 {
			push(mf, mk_i(.Andi, m, y, -(i64(1) << c)))
		} else {
			t := new_vreg(mf, .Int)
			push(mf, mk_li(t, -(i64(1) << c)))
			push(mf, mk_r(.And, m, y, t))
		}
		push(mf, mk_r(.Sub, d, x, m))
		return true
	}
	return false
}

// Division by a constant d (not a power of two) with a multiply-high:
// q = floor(x * m / 2^p) for a magic m (Granlund and Montgomery, "Division
// by Invariant Integers using Multiplication", PLDI 1994; Hacker's Delight,
// chapter 10; LLVM does the same). Unsigned, N-bit x: m = ceil(2^p / d)
// with m * d - 2^p <= 2^(p - N). Signed: m = floor(2^p / d) + 1 with
// m * d - 2^p <= 2^(p - N + 1), and 1 added for negative x. 32-bit values
// use the 64-bit high multiply on x << 32, so m may have 33 bits.

// x / d for unsigned x of `width` bits (32: the low half of the register).
@(private)
udiv_magic :: proc(s: ^Isel, x: Reg, d: u64, width: u32) -> Reg {
	mf := s.mf
	n := u32(width)
	base := u32(64) if width == 64 else u32(32) // mulhu yields x * m / 2^base
	last := u32(64) if width == 32 else u32(127)
	for p := n; p <= last; p += 1 {
		pow := u128(1) << p
		m := (pow + u128(d) - 1) / u128(d)
		if m >= u128(1) << 64 {
			break
		}
		if m * u128(d) - pow > u128(1) << (p - n) {
			continue
		}
		src := x
		if width == 32 {
			src = new_vreg(mf, .Int)
			push(mf, mk_i(.Slli, src, x, 32)) // x * 2^32: mulhu gives x * m / 2^32
		}
		mr := new_vreg(mf, .Int)
		push(mf, mk_li(mr, i64(u64(m))))
		h := new_vreg(mf, .Int)
		push(mf, mk_r(.Mulhu, h, src, mr))
		if p == base {
			return h
		}
		q := new_vreg(mf, .Int)
		push(mf, mk_i(.Srli, q, h, i64(p - base)))
		return q
	}
	// 64 bits, no magic below 2^64: m' = floor(2^64 (2^l - d) / d) + 1,
	// q = (t + ((x - t) >> 1)) >> (l - 1), t = mulhu(x, m'), l = ceil(log2 d)
	assert(width == 64)
	l := u32(bits_of(d - 1))
	m := (u128(1) << 64) * ((u128(1) << l) - u128(d)) / u128(d) + 1
	mr := new_vreg(mf, .Int)
	push(mf, mk_li(mr, i64(u64(m))))
	t := new_vreg(mf, .Int)
	push(mf, mk_r(.Mulhu, t, x, mr))
	u := new_vreg(mf, .Int)
	push(mf, mk_r(.Sub, u, x, t))
	v := new_vreg(mf, .Int)
	push(mf, mk_i(.Srli, v, u, 1))
	w := new_vreg(mf, .Int)
	push(mf, mk_r(.Add, w, v, t))
	q := new_vreg(mf, .Int)
	push(mf, mk_i(.Srli, q, w, i64(l - 1)))
	return q
}

// x / a, truncated, for signed x of `width` bits (sign-extended) and a > 0.
@(private)
sdiv_magic :: proc(s: ^Isel, x: Reg, a: u64, width: u32) -> Reg {
	mf := s.mf
	n := u32(width)
	for p := u32(64) if width == 64 else u32(32); p < 128; p += 1 {
		pow := u128(1) << p
		m := pow / u128(a) + 1
		if m >= u128(1) << 64 {
			break
		}
		if m * u128(a) - pow > u128(1) << (p - n + 1) {
			continue
		}
		src := x
		if width == 32 {
			src = new_vreg(mf, .Int)
			push(mf, mk_i(.Slli, src, x, 32))
		}
		mr := new_vreg(mf, .Int)
		push(mf, mk_li(mr, i64(u64(m))))
		h := new_vreg(mf, .Int)
		push(mf, mk_r(.Mulh, h, src, mr))
		if m >= u128(1) << 63 {
			// m read as negative by mulh: floor(src * (m - 2^64) / 2^64) + src
			h2 := new_vreg(mf, .Int)
			push(mf, mk_r(.Add, h2, h, src))
			h = h2
		}
		base := u32(64) if width == 64 else u32(32)
		if p > base {
			h2 := new_vreg(mf, .Int)
			push(mf, mk_i(.Srai, h2, h, i64(p - base)))
			h = h2
		}
		sign := new_vreg(mf, .Int)
		push(mf, mk_i(.Srli, sign, x, 63))
		q := new_vreg(mf, .Int)
		push(mf, mk_r(.Add, q, h, sign))
		return q
	}
	unreachable()
}

// k = (2^a + 1) * 2^b or (2^a - 1) * 2^b, a >= 1 (a >= 2 for the minus form)?
@(private)
mul_decomposes :: proc(k: u64) -> bool {
	if k == 0 {
		return false
	}
	m := k >> u64(ctz(k))
	// m = 2^64 - 1 would need a shift by 64 (m + 1 wraps to 0)
	return m > 1 && ((m - 1) & (m - 2) == 0 || (m != max(u64) && (m + 1) & m == 0))
}

// r * k for a k that mul_decomposes: slli, add / sub, slli (64-bit).
@(private)
mul_shift_add :: proc(s: ^Isel, r: Reg, k: u64) -> Reg {
	b := u64(ctz(k))
	m := k >> b
	plus := (m - 1) & (m - 2) == 0
	a := i64(bits_of(m - 1 if plus else m + 1) - 1)
	t := new_vreg(s.mf, .Int)
	push(s.mf, mk_i(.Slli, t, r, a))
	u := new_vreg(s.mf, .Int)
	push(s.mf, mk_r(.Add if plus else .Sub, u, t, r))
	if b == 0 {
		return u
	}
	d := new_vreg(s.mf, .Int)
	push(s.mf, mk_i(.Slli, d, u, i64(b)))
	return d
}

// icmp against a small constant: slti / sltiu, or xori + seqz / snez.
@(private)
select_icmp_imm :: proc(s: ^Isel, ii: u32, inst: ^ir.Inst) -> bool {
	k, ok := const_imm(s, inst.ops[1])
	if !ok {
		return false
	}
	pred := ir.ICmp_Pred(inst.sub)
	mf := s.mf
	d := s.vreg_of[ii]
	// a <= k is a < k+1, a > k is !(a < k+1); only when k+1 still fits and,
	// for unsigned, does not wrap
	inc_ok := fits_signed(k + 1, 12) && (k >= 0 || (pred != .Ule && pred != .Ugt))
	#partial switch pred {
	case .Eq, .Ne:
		if !fits_signed(k, 12) {
			return false
		}
		a := use(s, inst.ops[0])
		x := a
		if k != 0 {
			x = new_vreg(mf, .Int)
			push(mf, mk_i(.Xori, x, a, k))
		}
		if pred == .Eq {
			push(mf, mk_i(.Sltiu, d, x, 1)) // seqz
		} else {
			push(mf, mk_r(.Sltu, d, ZERO, x)) // snez
		}
	case .Slt, .Ult, .Sge, .Uge:
		if !fits_signed(k, 12) {
			return false
		}
		op := Op.Slti if pred == .Slt || pred == .Sge else Op.Sltiu
		a := use(s, inst.ops[0])
		if pred == .Slt || pred == .Ult {
			push(mf, mk_i(op, d, a, k))
		} else {
			t := new_vreg(mf, .Int)
			push(mf, mk_i(op, t, a, k))
			push(mf, mk_i(.Xori, d, t, 1))
		}
	case .Sle, .Ule, .Sgt, .Ugt:
		if !inc_ok {
			return false
		}
		op := Op.Slti if pred == .Sle || pred == .Sgt else Op.Sltiu
		a := use(s, inst.ops[0])
		if pred == .Sle || pred == .Ule {
			push(mf, mk_i(op, d, a, k + 1))
		} else {
			t := new_vreg(mf, .Int)
			push(mf, mk_i(op, t, a, k + 1))
			push(mf, mk_i(.Xori, d, t, 1))
		}
	case:
		return false
	}
	return true
}

// icmp to 0 or 1. Sign extension keeps both the signed and the unsigned
// order of values of the same width, so no operand needs extending.
@(private)
select_icmp :: proc(s: ^Isel, ii: u32, inst: ^ir.Inst) {
	if s.fused_cmp[ii] {
		return // becomes the compare-and-branch of select_cond_br
	}
	if select_icmp_imm(s, ii, inst) {
		return
	}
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

// The copies for the phis of `succ` on the edge from `pred`, with the
// semantics of a parallel copy. A copy whose source is another phi of the
// same block (a swap or rotation) goes through a temporary, read before any
// phi is written; all other copies are direct, since writing the phis
// cannot change their sources. A phi whose incoming value is itself needs
// no copy.
@(private)
phi_copies :: proc(s: ^Isel, pred, succ: u32) {
	f := s.f
	pred_v := ir.make_value(.Block, pred)
	Copy :: struct {
		dst:    Reg,
		src:    ir.Value,
		hazard: bool,
		temp:   Reg,
	}
	copies: [dynamic]Copy
	copies.allocator = context.temp_allocator
	for ii := f.blocks[succ].first; ii != ir.NO_INDEX && f.insts[ii].op == .Phi; ii = f.nodes[ii].next {
		if s.phi_dead[ii] {
			continue
		}
		phi := &f.insts[ii]
		found := false
		for k in 0 ..< ir.phi_count(phi) {
			if ir.phi_block(f, phi, k) != pred_v {
				continue
			}
			v := ir.phi_value(f, phi, k)
			found = true
			if v == ir.make_value(.Inst, ii) {
				break // the phi's own value: nothing to copy
			}
			if x, ok := edge_equal(s, pred, succ, v); ok {
				v = x
			}
			hazard := ir.value_tag(v) == .Inst && f.insts[ir.value_index(v)].op == .Phi &&
				f.nodes[ir.value_index(v)].block == succ
			append(&copies, Copy{dst = s.vreg_of[ii], src = v, hazard = hazard, temp = NO_REG})
			break
		}
		if !found {
			isel_fail(s, "phi without an entry for one of its predecessors")
		}
	}
	for &c in copies {
		if c.hazard {
			r := use(s, c.src)
			c.temp = new_vreg(s.mf, reg_class(s.mf, r))
			push(s.mf, mk_mv(c.temp, r))
		}
	}
	for c in copies {
		if !c.hazard {
			push(s.mf, mk_mv(c.dst, use(s, c.src)))
		}
	}
	for c in copies {
		if c.hazard {
			push(s.mf, mk_mv(c.dst, c.temp))
		}
	}
}

// A register value equal to the integer constant `v` on the edge
// pred -> succ: pred ends in `br (icmp eq x, C)` and the edge is the taken
// one (or `icmp ne` and the edge is the other), so x == C there. The phi
// copy then reads x, which the allocator usually coalesces, in place of an
// `li`: `if (flag) flag = f(); ... phi [0, %no], [%r, %yes]` costs no
// instruction on the hot edge. Conservative about x: an instruction or
// argument isel keeps in a register, of the phi's type.
@(private)
edge_equal :: proc(s: ^Isel, pred, succ: u32, v: ir.Value) -> (ir.Value, bool) {
	if s.cg.no_edge_eq || ir.value_tag(v) != .Const {
		return v, false
	}
	k, ok := const_imm(s, v)
	if !ok {
		return v, false
	}
	f := s.f
	last := f.blocks[pred].last
	if last == ir.NO_INDEX {
		return v, false
	}
	br := &f.insts[last]
	if br.op != .Cond_Br || br.ops[1] == br.ops[2] || ir.value_tag(br.ops[0]) != .Inst {
		return v, false
	}
	cmp := &f.insts[ir.value_index(br.ops[0])]
	if cmp.op != .ICmp {
		return v, false
	}
	pred_k := ir.ICmp_Pred(cmp.sub)
	taken := ir.value_index(br.ops[1]) == succ
	if !((pred_k == .Eq && taken) || (pred_k == .Ne && !taken)) {
		return v, false
	}
	x := cmp.ops[0]
	if ck, cok := const_imm(s, cmp.ops[1]); !cok || ck != k || ir.value_tag(cmp.ops[1]) != .Const {
		x = cmp.ops[1]
		if ck0, cok0 := const_imm(s, cmp.ops[0]); !cok0 || ck0 != k || ir.value_tag(cmp.ops[0]) != .Const {
			return v, false
		}
	}
	if ir.value_type(s.m, f, x) != ir.value_type(s.m, f, v) {
		return v, false
	}
	#partial switch ir.value_tag(x) {
	case .Arg:
		return x, true
	case .Inst:
		xi := ir.value_index(x)
		if s.skip[xi] || s.addr_only[xi] || s.vreg_of[xi] == NO_REG || is_pair(s.m, f.insts[xi].type) {
			return v, false
		}
		return x, true
	}
	return v, false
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
	append(&s.edges, Edge{e, pred, succ, true})
	return e
}

// Where the edge pred -> succ jumps once its phi copies are done: succ, or,
// when succ holds only phis and a switch or branch on one of them whose
// incoming value from pred is a constant, straight to the successor that
// constant selects (through an edge block for that successor's phis, which
// is not threaded further, so this terminates). Every value succ defines is
// a phi, already assigned by the copies, so skipping it is safe. This is
// the `cleanup.dest` pattern left by mem2reg: `switch (phi [0, %a], ...)`.
@(private)
jump_after_copies :: proc(s: ^Isel, pred, succ: u32, thread: bool) -> u32 {
	if !thread || s.cg.no_thread {
		return s.block[succ]
	}
	f := s.f
	blk := f.blocks[succ]
	term := &f.insts[blk.last]
	cond: ir.Value
	#partial switch term.op {
	case .Switch:  cond = ir.switch_cond(f, term)
	case .Cond_Br: cond = term.ops[0]
	case:          return s.block[succ]
	}
	if ir.value_tag(cond) != .Inst || f.nodes[ir.value_index(cond)].block != succ {
		return s.block[succ]
	}
	// only phis before the terminator
	for ii := blk.first; ii != blk.last; ii = f.nodes[ii].next {
		if f.insts[ii].op != .Phi {
			return s.block[succ]
		}
	}
	phi := &f.insts[ir.value_index(cond)]
	if phi.op != .Phi {
		return s.block[succ]
	}
	pred_v := ir.make_value(.Block, pred)
	v := ir.NONE
	for k in 0 ..< ir.phi_count(phi) {
		if ir.phi_block(f, phi, k) == pred_v {
			v = ir.phi_value(f, phi, k)
			break
		}
	}
	if v == ir.NONE || ir.value_tag(v) != .Const || s.m.consts[ir.value_index(v)].kind != .Int {
		return s.block[succ]
	}
	k, _ := const_imm(s, v)
	to: ir.Value
	if term.op == .Cond_Br {
		to = term.ops[1] if k != 0 else term.ops[2]
	} else {
		to = ir.switch_default(f, term)
		for c in 0 ..< ir.switch_cases(term) {
			if cv, ok := const_imm(s, ir.switch_case_value(f, term, c)); ok && cv == k {
				to = ir.switch_case_block(f, term, c)
				break
			}
		}
	}
	t := ir.value_index(to)
	if !has_phis(s, t) {
		return s.block[t]
	}
	e := new_block(s.mf)
	append(&s.edges, Edge{e, succ, t, false})
	return e
}

@(private)
select_cond_br :: proc(s: ^Isel, inst: ^ir.Inst, bi: u32) {
	// constant condition (`br i1 true` is left by mem2reg in `for (;;)`
	// loops): a jump; the other successor gets no edge from here
	if k, ok := const_imm(s, inst.ops[0]); ok && ir.value_tag(inst.ops[0]) == .Const && s.m.consts[ir.value_index(inst.ops[0])].kind == .Int {
		push(s.mf, mk_j(edge_target(s, bi, ir.value_index(inst.ops[1 if k != 0 else 2]))))
		return
	}
	then_t := edge_target(s, bi, ir.value_index(inst.ops[1]))
	else_t := edge_target(s, bi, ir.value_index(inst.ops[2]))
	switch ir.Branch_Hint(inst.sub) {
	case .Then: s.mf.block_likely[s.mf.cur_block] = then_t
	case .Else: s.mf.block_likely[s.mf.cur_block] = else_t
	case .None:
	}
	next := s.mf.cur_block + 1
	cv := inst.ops[0]
	if ir.value_tag(cv) == .Inst && s.fused_cmp[ir.value_index(cv)] {
		// compare-and-branch: b<cond> a, b, then (or the inverse to else when
		// then is the next block)
		ci := ir.value_index(cv)
		cmp := &s.f.insts[ci]
		pred := ir.ICmp_Pred(cmp.sub)
		a, b: Reg
		if x := s.fold_to[ci]; x != ir.NONE {
			// through the extension of an i1
			if ir.value_tag(x) == .Inst && s.fused_cmp[ir.value_index(x)] {
				inner := &s.f.insts[ir.value_index(x)]
				pred = ir.ICmp_Pred(inner.sub)
				if s.fold_inv[ci] {
					pred = INVERSE_ICMP[pred]
				}
				a, b = use(s, inner.ops[0]), use(s, inner.ops[1])
			} else {
				pred = .Eq if s.fold_inv[ci] else .Ne
				a, b = use(s, x), ZERO
			}
		} else {
			a, b = use(s, cmp.ops[0]), use(s, cmp.ops[1])
		}
		target, other := then_t, else_t
		if then_t == next {
			pred = INVERSE_ICMP[pred]
			target, other = else_t, then_t
		}
		br := BRANCH_OF[pred]
		if br.swap {
			a, b = b, a
		}
		push(s.mf, mk_branch(br.op, a, b, target))
		push(s.mf, mk_j(other))
		return
	}
	c := use(s, cv)
	if then_t == next {
		// fall through into `then`
		push(s.mf, mk_branch(.Beq, c, ZERO, else_t))
		push(s.mf, mk_j(then_t))
	} else {
		push(s.mf, mk_branch(.Bne, c, ZERO, then_t))
		push(s.mf, mk_j(else_t))
	}
}

// --- addresses ---

// a + k for a constant k (addi when it fits).
add_const :: proc(s: ^Isel, a: Reg, k: i64) -> Reg {
	if k == 0 {
		return a
	}
	d := new_vreg(s.mf, .Int)
	if fits_signed(k, 12) {
		push(s.mf, mk_i(.Addi, d, a, k))
	} else {
		t := new_vreg(s.mf, .Int)
		push(s.mf, mk_li(t, k))
		push(s.mf, mk_r(.Add, d, a, t))
	}
	return d
}

// r * k for a constant k > 0 (a shift for powers of two).
mul_const :: proc(s: ^Isel, r: Reg, k: u64) -> Reg {
	if k == 1 {
		return r
	}
	d := new_vreg(s.mf, .Int)
	if k & (k - 1) == 0 {
		sh := 0
		for (u64(1) << uint(sh)) < k {
			sh += 1
		}
		push(s.mf, mk_i(.Slli, d, r, i64(sh)))
	} else if !s.cg.no_const_divmul && mul_decomposes(k) {
		return mul_shift_add(s, r, k)
	} else {
		t := new_vreg(s.mf, .Int)
		push(s.mf, mk_li(t, i64(k)))
		push(s.mf, mk_r(.Mul, d, r, t))
	}
	return d
}

@(private)
const_int_of :: proc(s: ^Isel, v: ir.Value) -> (i64, bool) {
	if ir.value_tag(v) != .Const {
		return 0, false
	}
	c := &s.m.consts[ir.value_index(v)]
	if c.kind != .Int {
		return 0, false
	}
	return i64(c.val), true
}

// getelementptr with at most two indices (census): base + i0 * size(T)
// + (field offset or i1 * size(element)). Constant parts fold into one
// offset; variable indices are already sign-extended (the representation),
// as GEP requires.
@(private)
select_gep :: proc(s: ^Isel, ii: u32, inst: ^ir.Inst) {
	if s.addr_only[ii] || s.gep_sunk[ii] {
		return // folded into the loads and stores that use it, or sunk
	}
	m := s.m
	src := inst.type
	addr: Reg
	if s.gep_folded[ii] {
		// from below the addr_only constant GEPs; the offset is in gep_resid
		root, _ := gep_root(s, inst.ops[0])
		if ir.value_tag(root) == .Inst && s.addr_only[ir.value_index(root)] {
			addr = new_vreg(s.mf, .Int) // an addr_only alloca: its address
			push(s.mf, mk_frame(mk_i(.Addi, addr, NO_REG, 0), s.alloca_obj[ir.value_index(root)]))
		} else {
			addr = use(s, root)
		}
	} else {
		addr = use(s, inst.ops[0])
	}
	off: i64
	steps := [2]struct {
		idx:  ir.Value,
		size: u64,
	}{}
	n := 0
	if k, ok := const_int_of(s, inst.ops[1]); ok {
		off += k * i64(m.types[src].size)
	} else {
		steps[n] = {inst.ops[1], m.types[src].size}
		n += 1
	}
	if inst.ops[2] != ir.NONE {
		sty := m.types[src]
		#partial switch sty.kind {
		case .Struct:
			k, ok := const_int_of(s, inst.ops[2])
			if !ok {
				isel_fail(s, "getelementptr with a non-constant struct index")
			}
			off += i64(ir.field_offset(m, src, int(k)))
		case .Array:
			esize := m.types[sty.elem].size
			if k, ok := const_int_of(s, inst.ops[2]); ok {
				off += k * i64(esize)
			} else {
				steps[n] = {inst.ops[2], esize}
				n += 1
			}
		case:
			isel_fail(s, "getelementptr: second index into a non-aggregate type")
		}
	}
	for st in steps[:n] {
		if st.size == 0 {
			continue
		}
		scaled := mul_const(s, use(s, st.idx), st.size)
		d := new_vreg(s.mf, .Int)
		push(s.mf, mk_r(.Add, d, addr, scaled))
		addr = d
	}
	if s.gep_folded[ii] {
		push(s.mf, mk_mv(s.vreg_of[ii], addr)) // + gep_resid in each use
		return
	}
	push(s.mf, mk_mv(s.vreg_of[ii], add_const(s, addr, off)))
}

// switch as a compare chain: one beq per case, then a jump to the default.
// (A jump table for dense switches is a later, measured optimization.)
@(private)
select_switch :: proc(s: ^Isel, inst: ^ir.Inst, bi: u32) {
	f := s.f
	Case :: Switch_Case
	// one machine target per IR successor (an edge block when it has phis)
	targets := make(map[u32]u32, context.temp_allocator)
	target :: proc(s: ^Isel, targets: ^map[u32]u32, bi, succ: u32) -> u32 {
		if t, ok := targets[succ]; ok {
			return t
		}
		t := edge_target(s, bi, succ)
		targets[succ] = t
		return t
	}
	n := int(ir.switch_cases(inst))
	cases := make([]Case, n, context.temp_allocator)
	for k in 0 ..< n {
		v, ok := const_imm(s, ir.switch_case_value(f, inst, u32(k)))
		if !ok {
			isel_fail(s, "switch case value is not an integer constant")
		}
		cases[k] = {v, target(s, &targets, bi, ir.value_index(ir.switch_case_block(f, inst, u32(k))))}
	}
	default_t := target(s, &targets, bi, ir.value_index(ir.switch_default(f, inst)))
	slice.sort_by(cases, proc(a, b: Case) -> bool { return a.v < b.v })
	c := use(s, ir.switch_cond(f, inst))
	if n == 0 {
		push(s.mf, mk_j(default_t))
		return
	}

	// Dense: a jump table (LLVM's defaults: at least 4 cases, density at
	// least 10%). Values are sign-extended, so c - lo is in [0, range) exactly
	// when lo <= c <= hi; one unsigned compare checks both ends.
	lo, hi := cases[0].v, cases[n - 1].v
	span := u64(hi) - u64(lo) // hi >= lo
	if n >= JT_MIN_CASES && span < u64(10 * n) && span < 1 << 16 && lo != min(i64) {
		count := int(span) + 1
		tbl := make([]u32, count, context.allocator)
		for &t in tbl {
			t = default_t
		}
		for cs in cases {
			tbl[u64(cs.v) - u64(lo)] = cs.t
		}
		sym: obj.Symbol_Id
		{
			context.allocator = s.cg.alloc
			name := fmt.aprintf(".LJTI%d_%d", s.mf.id, len(s.mf.jump_tables))
			sym = obj.add_symbol(s.cg.o, name, 0, 0)
		}
		idx := add_const(s, c, -lo)
		bound := new_vreg(s.mf, .Int)
		push(s.mf, mk_li(bound, i64(count)))
		push(s.mf, mk_branch(.Bgeu, idx, bound, default_t))
		off := new_vreg(s.mf, .Int)
		push(s.mf, mk_i(.Slli, off, idx, 3))
		base := new_vreg(s.mf, .Int)
		push(s.mf, mk_la(base, sym))
		addr := new_vreg(s.mf, .Int)
		push(s.mf, mk_r(.Add, addr, base, off))
		dest := new_vreg(s.mf, .Int)
		push(s.mf, mk_i(.Ld, dest, addr, 0))
		jt := BLANK
		jt.pseudo, jt.rs1, jt.imm = .Jt, dest, i64(len(s.mf.jump_tables))
		append(&s.mf.jump_tables, Jump_Table{sym, tbl})
		push(s.mf, jt)
		return
	}
	switch_tree(s, c, cases, default_t)
}

@(private)
JT_MIN_CASES :: 4

@(private)
Switch_Case :: struct {
	v: i64,
	t: u32, // machine block
}

// Sparse switch: a binary search over the sorted cases (signed compares
// on the sign-extended values), with short beq chains at the leaves. The
// right half of each split goes into a new block after the function's
// blocks; the left half continues in the current one.
@(private)
switch_tree :: proc(s: ^Isel, c: Reg, cases: []Switch_Case, default_t: u32) {
	if len(cases) <= 3 {
		for cs in cases {
			push(s.mf, mk_branch(.Beq, c, use_imm_reg(s, cs.v), cs.t))
		}
		push(s.mf, mk_j(default_t))
		return
	}
	mid := len(cases) / 2
	right := new_block(s.mf)
	push(s.mf, mk_branch(.Bge, c, use_imm_reg(s, cases[mid].v), right))
	switch_tree(s, c, cases[:mid], default_t)
	start_block(s, right)
	switch_tree(s, c, cases[mid:], default_t)
}

// A register holding the constant k (zero, or a new li).
@(private)
use_imm_reg :: proc(s: ^Isel, k: i64) -> Reg {
	if k == 0 {
		return ZERO
	}
	r := new_vreg(s.mf, .Int)
	push(s.mf, mk_li(r, k))
	return r
}

// --- floating point ---

@(private)
select_fp_binary :: proc(s: ^Isel, ii: u32, inst: ^ir.Inst) {
	a := use(s, inst.ops[0])
	b := use(s, inst.ops[1])
	dbl := inst.type == ir.T_DOUBLE
	op: Op
	#partial switch inst.op {
	case .FAdd: op = .Fadd_D if dbl else .Fadd_S
	case .FSub: op = .Fsub_D if dbl else .Fsub_S
	case .FMul: op = .Fmul_D if dbl else .Fmul_S
	case .FDiv: op = .Fdiv_D if dbl else .Fdiv_S
	}
	push(s.mf, mk_r(op, s.vreg_of[ii], a, b, RM_DYN))
}

// frem has no instruction: it is fmod / fmodf.
@(private)
select_frem :: proc(s: ^Isel, ii: u32, inst: ^ir.Inst) {
	a := use(s, inst.ops[0])
	b := use(s, inst.ops[1])
	t := inst.type
	sym := libcall_symbol(s.cg, "fmod" if t == ir.T_DOUBLE else "fmodf")
	emit_call(s, sym, NO_REG, {a, b}, {t, t}, 2, t, {}, s.vreg_of[ii])
}

// fcmp to 0 or 1 from feq/flt/fle, which give 0 when an operand is NaN.
// Ordered predicates are direct; unordered ones are the negation of the
// opposite ordered predicate (ult = !oge, une = !oeq, ...).
@(private)
select_fcmp :: proc(s: ^Isel, ii: u32, inst: ^ir.Inst) {
	mf := s.mf
	d := s.vreg_of[ii]
	pred := ir.FCmp_Pred(inst.sub)
	if pred == .False || pred == .True {
		push(mf, mk_li(d, 1 if pred == .True else 0))
		return
	}
	a := use(s, inst.ops[0])
	b := use(s, inst.ops[1])
	dbl := ir.value_type(s.m, s.f, inst.ops[0]) == ir.T_DOUBLE
	feq, flt, fle := Op.Feq_D, Op.Flt_D, Op.Fle_D
	if !dbl {
		feq, flt, fle = .Feq_S, .Flt_S, .Fle_S
	}
	// ordered predicate into r
	ordered :: proc(s: ^Isel, p: ir.FCmp_Pred, a, b: Reg, feq, flt, fle: Op) -> Reg {
		mf := s.mf
		r := new_vreg(mf, .Int)
		#partial switch p {
		case .Oeq: push(mf, mk_r(feq, r, a, b))
		case .Olt: push(mf, mk_r(flt, r, a, b))
		case .Ole: push(mf, mk_r(fle, r, a, b))
		case .Ogt: push(mf, mk_r(flt, r, b, a))
		case .Oge: push(mf, mk_r(fle, r, b, a))
		case .One:
			x, y := new_vreg(mf, .Int), new_vreg(mf, .Int)
			push(mf, mk_r(flt, x, a, b))
			push(mf, mk_r(flt, y, b, a))
			push(mf, mk_r(.Or, r, x, y))
		case .Ord:
			x, y := new_vreg(mf, .Int), new_vreg(mf, .Int)
			push(mf, mk_r(feq, x, a, a))
			push(mf, mk_r(feq, y, b, b))
			push(mf, mk_r(.And, r, x, y))
		}
		return r
	}
	negated := ir.FCmp_Pred.False
	#partial switch pred {
	case .Oeq, .Olt, .Ole, .Ogt, .Oge, .One, .Ord:
		push(mf, mk_mv(d, ordered(s, pred, a, b, feq, flt, fle)))
		return
	case .Ueq: negated = .One
	case .Une: negated = .Oeq
	case .Ult: negated = .Oge
	case .Ule: negated = .Ogt
	case .Ugt: negated = .Ole
	case .Uge: negated = .Olt
	case .Uno: negated = .Ord
	}
	push(mf, mk_i(.Xori, d, ordered(s, negated, a, b, feq, flt, fle), 1))
}

// Conversions. FP to integer rounds toward zero (rtz), as C and LLVM
// require; integer to FP and double to float use the current rounding mode
// (dyn, round to nearest by default), like LLVM.
@(private)
select_fp_cast :: proc(s: ^Isel, ii: u32, inst: ^ir.Inst) {
	m := s.m
	d := s.vreg_of[ii]
	src := ir.value_type(m, s.f, inst.ops[0])
	dst := inst.type
	r := use(s, inst.ops[0])
	#partial switch inst.op {
	case .FPExt:
		push(s.mf, mk_r1(.Fcvt_D_S, d, r, RM_DYN))
	case .FPTrunc:
		push(s.mf, mk_r1(.Fcvt_S_D, d, r, RM_DYN))
	case .FPToSI, .FPToUI:
		w := m.types[dst].width
		signed := inst.op == .FPToSI
		dbl := src == ir.T_DOUBLE
		op: Op
		if w == 64 {
			op = (.Fcvt_L_D if dbl else .Fcvt_L_S) if signed else (.Fcvt_Lu_D if dbl else .Fcvt_Lu_S)
		} else {
			// 32-bit result, sign-extended by the instruction; narrower
			// targets are re-extended (out-of-range results are poison)
			op = (.Fcvt_W_D if dbl else .Fcvt_W_S) if signed else (.Fcvt_Wu_D if dbl else .Fcvt_Wu_S)
		}
		t := new_vreg(s.mf, .Int)
		push(s.mf, mk_r1(op, t, r, RM_RTZ))
		push(s.mf, mk_mv(d, t if w >= 32 else sign_extend(s, t, w)))
	case .SIToFP, .UIToFP:
		w := m.types[src].width
		signed := inst.op == .SIToFP
		dbl := dst == ir.T_DOUBLE
		x := r
		if w == 1 && signed {
			x = new_vreg(s.mf, .Int) // i1 true is -1 as a signed value
			push(s.mf, mk_r(.Sub, x, ZERO, r))
		} else if w < 32 && !signed {
			x = zero_extend(s, r, w)
		}
		op: Op
		if w == 64 {
			op = (.Fcvt_D_L if dbl else .Fcvt_S_L) if signed else (.Fcvt_D_Lu if dbl else .Fcvt_S_Lu)
		} else {
			op = (.Fcvt_D_W if dbl else .Fcvt_S_W) if signed else (.Fcvt_D_Wu if dbl else .Fcvt_S_Wu)
		}
		push(s.mf, mk_r1(op, d, x, RM_DYN))
	}
}

@(private)
INVERSE_ICMP := [ir.ICmp_Pred]ir.ICmp_Pred {
	.Eq = .Ne, .Ne = .Eq, .Slt = .Sge, .Sge = .Slt, .Sgt = .Sle, .Sle = .Sgt,
	.Ult = .Uge, .Uge = .Ult, .Ugt = .Ule, .Ule = .Ugt,
}

// The branch for an icmp predicate; swap: compare b, a.
@(private)
BRANCH_OF := [ir.ICmp_Pred]struct {
	op:   Op,
	swap: bool,
}{
	.Eq = {.Beq, false}, .Ne = {.Bne, false},
	.Slt = {.Blt, false}, .Sge = {.Bge, false}, .Sgt = {.Blt, true}, .Sle = {.Bge, true},
	.Ult = {.Bltu, false}, .Uge = {.Bgeu, false}, .Ugt = {.Bltu, true}, .Ule = {.Bgeu, true},
}
