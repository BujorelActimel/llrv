package rv64

// Extension elimination (CLAUDE.md, 4.4 step 4: "drop redundant extensions"),
// on virtual registers between isel and register allocation.
//
// Isel keeps i8/i16/i32 values sign-extended to 64 bits and re-extends
// after every operation that can leave the width; ABI boundaries and
// `zext` add zero-extensions on top. Many of these are redundant: the value
// is already extended that way. This pass knows, per virtual register with
// a single definition, from how many low bits it is zero-extended (`ze`:
// the value is below 2^ze) and sign-extended (`se`: the value is the sign
// extension of its low se bits), and rewrites:
//
//   andi d, x, 2^n-1             x.ze <= n                 -> mv d, x
//   andi d, (srai (slli y, c), c), m   m within the low 64-c bits -> andi d, y, m
//   lb/lh/lw x; andi d, x, 0xff/0xffff (x used once)        -> lbu/lhu x; mv d, x
//   slli t, x, c; srai d, t, c   x.se <= 64-c              -> mv d, x
//   slli t, x, c; srli d, t, c   x.ze <= 64-c              -> mv d, x
//       (or x a lw/lh/lb used once, c = 32/48/56           -> lwu/lhu/lbu x; mv d, x)
//   addiw d, x, 0                x.se <= 32                -> mv d, x
//   slli d, (srli (slli x, a), b), c   a >= b >= c         -> srli d, (slli x, a), b-c
//   sb/sh/sw of an extension that keeps the stored low bits -> store its input
//
// then deletes pure instructions whose result became unused. The copies
// left behind are coalesced away by the register allocator. Loads are never
// deleted: MIR does not record volatility.

Ext :: struct {
	ze: u8, // value < 2^ze (unsigned); 64 = unknown
	se: u8, // value == sign extension of its low se bits; 64 = unknown
}

@(private)
EXT_UNKNOWN :: Ext{64, 64}

@(private)
NO_DEF :: max(u32)

@(private)
Ext_State :: struct {
	f:     ^MFunction,
	def:   []u32, // the single defining instruction of a vreg, else NO_DEF
	facts: []Ext,
	state: []u8, // 0 = not computed, 1 = computing, 2 = done
}

Ext_Elim_Stats :: struct {
	rewritten: int,
	deleted:   int,
}

ext_elim :: proc(f: ^MFunction) -> Ext_Elim_Stats {
	stats: Ext_Elim_Stats
	nv := len(f.vreg_class)
	if nv == 0 {
		return stats
	}
	st := Ext_State{
		f     = f,
		def   = make([]u32, nv, context.temp_allocator),
		facts = make([]Ext, nv, context.temp_allocator),
		state = make([]u8, nv, context.temp_allocator),
	}
	ndefs := make([]u32, nv, context.temp_allocator)
	uses := make([]u32, nv, context.temp_allocator)
	for &inst, i in f.insts {
		ops := operands(&inst)
		if is_virtual(ops.def) {
			v := ops.def - VREG_BASE
			ndefs[v] += 1
			st.def[v] = u32(i)
		}
		for u in ops.uses {
			if is_virtual(u) {
				uses[u - VREG_BASE] += 1
			}
		}
	}
	for v in 0 ..< nv {
		if ndefs[v] != 1 {
			st.def[v] = NO_DEF
		}
	}
	for k in f.known_ext {
		if v := k.reg - VREG_BASE; st.def[v] != NO_DEF {
			st.facts[v], st.state[v] = k.ext, 2
		}
	}
	// the single-def instruction of r, if it is a real instruction `op`
	def_of :: proc(st: ^Ext_State, r: Reg, op: Op) -> (^MInst, bool) {
		if !is_virtual(r) {
			return nil, false
		}
		d := st.def[r - VREG_BASE]
		if d == NO_DEF {
			return nil, false
		}
		inst := &st.f.insts[d]
		return inst, inst.pseudo == .None && inst.op == op
	}
	to_mv :: proc(inst: ^MInst, src: Reg) {
		rd := inst.rd
		inst^ = mk_mv(rd, src)
	}
	// load x (signed) used once -> unsigned; its facts change
	unsign :: proc(st: ^Ext_State, ld: ^MInst, op: Op, e: Ext) {
		ld.op = op
		v := ld.rd - VREG_BASE
		st.facts[v], st.state[v] = e, 2
	}

	for &inst in f.insts {
		if inst.pseudo == .None && (inst.op == .Sb || inst.op == .Sh || inst.op == .Sw) && is_virtual(inst.rs2) {
			w := i64(8 if inst.op == .Sb else 16 if inst.op == .Sh else 32)
			v := low_bits_source(&st, inst.rs2, w)
			if v != inst.rs2 {
				inst.rs2 = v
				stats.rewritten += 1
			}
			continue
		}
		if inst.pseudo != .None || !is_virtual(inst.rd) || st.def[inst.rd - VREG_BASE] == NO_DEF {
			continue
		}
		#partial switch inst.op {
		case .Andi:
			m := inst.imm
			if m <= 0 || m & (m + 1) != 0 {
				continue
			}
			n := u8(bits_of(u64(m)))
			x := inst.rs1
			if ext_facts(&st, x).ze <= n {
				to_mv(&inst, x)
				stats.rewritten += 1
				continue
			}
			if sra, ok := def_of(&st, x, .Srai); ok {
				if sll, ok2 := def_of(&st, sra.rs1, .Slli); ok2 && sll.imm == sra.imm && i64(n) <= 64 - sra.imm {
					inst.rs1 = sll.rs1 // the sign-extension does not reach the mask
					stats.rewritten += 1
					x = inst.rs1
					if ext_facts(&st, x).ze <= n {
						to_mv(&inst, x)
						continue
					}
				}
			}
			if is_virtual(x) && uses[x - VREG_BASE] == 1 {
				for p in ([3][3]Op{{.Lb, .Lbu, Op(8)}, {.Lh, .Lhu, Op(16)}, {.Lw, .Lwu, Op(32)}}) {
					if ld, ok := def_of(&st, x, p[0]); ok && n == u8(p[2]) {
						unsign(&st, ld, p[1], Ext{n, n + 1})
						to_mv(&inst, x)
						stats.rewritten += 1
						break
					}
				}
			}
		case .Srai, .Srli:
			c := inst.imm
			sll, ok := def_of(&st, inst.rs1, .Slli)
			if !ok || sll.imm != c || c <= 0 || c >= 64 {
				continue
			}
			x := sll.rs1
			e := ext_facts(&st, x)
			if (inst.op == .Srai && i64(e.se) <= 64 - c) || (inst.op == .Srli && i64(e.ze) <= 64 - c) {
				to_mv(&inst, x)
				stats.rewritten += 1
				continue
			}
			if inst.op == .Srli && is_virtual(x) && uses[x - VREG_BASE] == 1 {
				for p in ([3][3]Op{{.Lb, .Lbu, Op(56)}, {.Lh, .Lhu, Op(48)}, {.Lw, .Lwu, Op(32)}}) {
					if ld, lok := def_of(&st, x, p[0]); lok && c == i64(p[2]) {
						unsign(&st, ld, p[1], Ext{u8(64 - c), u8(65 - c)})
						to_mv(&inst, x)
						stats.rewritten += 1
						break
					}
				}
			}
		case .Slli:
			// slli (srli (slli x, a), b), c with a >= b >= c: the low b bits
			// of the inner value are zero, so the outer pair is one srli by
			// b - c (a zero-extension then a scale: slli 32; srli 32 - c)
			c := inst.imm
			srl, ok := def_of(&st, inst.rs1, .Srli)
			if !ok || c <= 0 || srl.imm < c {
				continue
			}
			sll, ok2 := def_of(&st, srl.rs1, .Slli)
			if !ok2 || sll.imm < srl.imm {
				continue
			}
			if srl.imm == c {
				to_mv(&inst, srl.rs1)
			} else {
				inst.op, inst.rs1, inst.imm = .Srli, srl.rs1, srl.imm - c
			}
			stats.rewritten += 1
		case .Addiw:
			if inst.imm == 0 && ext_facts(&st, inst.rs1).se <= 32 {
				to_mv(&inst, inst.rs1)
				stats.rewritten += 1
			}
		}
	}
	if stats.rewritten == 0 {
		return stats
	}

	// delete pure instructions whose virtual result is unused (worklist)
	for &u in uses {
		u = 0
	}
	for &inst in f.insts {
		for u in operands(&inst).uses {
			if is_virtual(u) {
				uses[u - VREG_BASE] += 1
			}
		}
	}
	dead := make([]bool, len(f.insts), context.temp_allocator)
	work: [dynamic]u32
	work.allocator = context.temp_allocator
	for &inst, i in f.insts {
		if is_pure_def(&inst) && uses[inst.rd - VREG_BASE] == 0 {
			append(&work, u32(i))
		}
	}
	for len(work) > 0 {
		i := pop(&work)
		if dead[i] {
			continue
		}
		dead[i] = true
		stats.deleted += 1
		for u in operands(&f.insts[i]).uses {
			if !is_virtual(u) {
				continue
			}
			v := u - VREG_BASE
			uses[v] -= 1
			if uses[v] == 0 && st.def[v] != NO_DEF && is_pure_def(&f.insts[st.def[v]]) {
				append(&work, st.def[v])
			}
		}
	}
	if stats.deleted > 0 {
		out := make([dynamic]MInst, 0, len(f.insts) - stats.deleted)
		for &b in f.blocks {
			first := u32(len(out))
			for k in b.first ..< b.first + b.n {
				if !dead[k] {
					append(&out, f.insts[k])
				}
			}
			b.first, b.n = first, u32(len(out)) - first
		}
		f.insts = out
	}
	return stats
}

// An instruction whose only effect is writing a virtual register: ALU
// operations, li, la, mv. Not loads (volatile is not recorded in MIR),
// stores, branches, calls.
@(private)
is_pure_def :: proc(inst: ^MInst) -> bool {
	if !is_virtual(inst.rd) {
		return false
	}
	#partial switch inst.pseudo {
	case .Li, .La, .Mv:
		return true
	case .None:
		#partial switch INFO[inst.op].format {
		case .R, .I, .Shift64, .Shift32, .U:
			return !is_load_op(inst.op) && inst.op != .Jalr && .Frame not_in inst.flags
		}
	}
	return false
}

@(private)
is_load_op :: proc(op: Op) -> bool {
	#partial switch op {
	case .Lb, .Lh, .Lw, .Ld, .Lbu, .Lhu, .Lwu, .Fld, .Flw:
		return true
	}
	return false
}

// Number of bits needed for v as an unsigned value.
@(private)
bits_of :: proc(v: u64) -> uint {
	return 64 - clz(v)
}

// Smallest n such that v is the sign extension of its low n bits.
@(private)
sbits_of :: proc(v: i64) -> u8 {
	for n in uint(1) ..= 63 {
		if sext(v, n) == v {
			return u8(n)
		}
	}
	return 64
}

@(private)
ext_facts :: proc(st: ^Ext_State, r: Reg) -> Ext {
	if r == ZERO {
		return {0, 1}
	}
	if !is_virtual(r) {
		return EXT_UNKNOWN
	}
	v := r - VREG_BASE
	switch st.state[v] {
	case 2:
		return st.facts[v]
	case 1:
		return EXT_UNKNOWN // a cycle through copies (not expected for single-def registers)
	}
	if st.def[v] == NO_DEF || st.f.vreg_class[v] != .Int {
		st.facts[v], st.state[v] = EXT_UNKNOWN, 2
		return EXT_UNKNOWN
	}
	st.state[v] = 1
	e := inst_facts(st, &st.f.insts[st.def[v]])
	if e.ze < 64 {
		e.se = min(e.se, e.ze + 1)
	}
	st.facts[v], st.state[v] = e, 2
	return e
}

@(private)
inst_facts :: proc(st: ^Ext_State, inst: ^MInst) -> Ext {
	#partial switch inst.pseudo {
	case .Li:
		return const_facts(inst.imm)
	case .Mv:
		return ext_facts(st, inst.rs1)
	case .None:
	case:
		return EXT_UNKNOWN
	}
	clamp :: proc(v: i64) -> u8 {
		return u8(min(max(v, 0), 64))
	}
	k := inst.imm
	#partial switch inst.op {
	case .Lbu: return {8, 9}
	case .Lhu: return {16, 17}
	case .Lwu: return {32, 33}
	case .Lb:  return {64, 8}
	case .Lh:  return {64, 16}
	case .Lw:  return {64, 32}
	case .Slt, .Sltu, .Slti, .Sltiu, .Feq_D, .Flt_D, .Fle_D, .Feq_S, .Flt_S, .Fle_S:
		return {1, 2}
	case .Andi:
		a := ext_facts(st, inst.rs1)
		if k >= 0 {
			z := min(u8(bits_of(u64(k))), a.ze)
			return {z, 64}
		}
		return {a.ze, max(a.se, sbits_of(k))}
	case .And:
		a, b := ext_facts(st, inst.rs1), ext_facts(st, inst.rs2)
		return {min(a.ze, b.ze), max(a.se, b.se)}
	case .Or, .Xor:
		a, b := ext_facts(st, inst.rs1), ext_facts(st, inst.rs2)
		return {max(a.ze, b.ze), max(a.se, b.se)}
	case .Ori, .Xori:
		a, b := ext_facts(st, inst.rs1), const_facts(k)
		return {max(a.ze, b.ze), max(a.se, b.se)}
	case .Srli:
		a := ext_facts(st, inst.rs1)
		if k == 0 {
			return a
		}
		return {min(clamp(64 - k), clamp(i64(a.ze) - k)), 64}
	case .Srai:
		a := ext_facts(st, inst.rs1)
		z := u8(64)
		if a.ze < 64 {
			z = clamp(i64(a.ze) - k)
		}
		return {z, max(clamp(i64(a.se) - k), 1)}
	case .Slli:
		a := ext_facts(st, inst.rs1)
		return {clamp(i64(a.ze) + k), clamp(i64(a.se) + k)}
	case .Srliw:
		if k == 0 {
			return {64, 32}
		}
		return {clamp(32 - k), clamp(33 - k)}
	case .Sraiw:
		return {64, clamp(32 - k)}
	case .Addiw, .Slliw, .Addw, .Subw, .Sllw, .Srlw, .Sraw, .Mulw, .Divw, .Divuw, .Remw, .Remuw,
	     .Fcvt_W_D, .Fcvt_Wu_D, .Fcvt_W_S, .Fcvt_Wu_S, .Fmv_X_W:
		return {64, 32}
	}
	return EXT_UNKNOWN
}

@(private)
const_facts :: proc(k: i64) -> Ext {
	z := u8(64)
	if k >= 0 {
		z = u8(bits_of(u64(k)))
	}
	return {z, sbits_of(k)}
}

// A register with the same low w bits as v, looking through extensions and
// masks that keep them (for narrow stores, which read only those bits).
@(private)
low_bits_source :: proc(st: ^Ext_State, v: Reg, w: i64) -> Reg {
	r := v
	for _ in 0 ..< 8 {
		if !is_virtual(r) || st.def[r - VREG_BASE] == NO_DEF {
			return r
		}
		d := &st.f.insts[st.def[r - VREG_BASE]]
		next := NO_REG
		if d.pseudo == .Mv && is_virtual(d.rs1) {
			next = d.rs1
		} else if d.pseudo == .None {
			#partial switch d.op {
			case .Srai, .Srli:
				c := d.imm
				if is_virtual(d.rs1) && st.def[d.rs1 - VREG_BASE] != NO_DEF {
					sll := &st.f.insts[st.def[d.rs1 - VREG_BASE]]
					if sll.pseudo == .None && sll.op == .Slli && sll.imm == c && w <= 64 - c {
						next = sll.rs1
					}
				}
			case .Andi:
				low := i64(1) << u64(w) - 1
				if d.imm & low == low {
					next = d.rs1
				}
			case .Addiw:
				if d.imm == 0 && w <= 32 {
					next = d.rs1
				}
			}
		}
		if next == NO_REG || st.f.vreg_class[next - VREG_BASE] != .Int {
			return r
		}
		r = next
	}
	return r
}
