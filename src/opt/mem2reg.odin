package opt

// mem2reg: promotes allocas that are only loaded and stored to SSA values.
//
// Algorithm: Braun, Buchwald, Hack, Leissa, Mallon, Zwinkau, "Simple and
// Efficient Construction of Static Single Assignment Form" (CC 2013); the
// choice and its condition are in docs/decisions.md (2026-12-15). LLVM's
// mem2reg (PromoteMemoryToRegister.cpp) places phis with iterated dominance
// frontiers instead; the promotability rules and the use of undef below
// follow it.
//
// Promotable (as LLVM's isAllocaPromotable): every use of the alloca is a
// non-volatile load from it or a non-volatile store into it (not a store of
// its address), all with the same scalar type. Atomic accesses are allowed:
// a local alloca is not shared.
//
// Construction, one pass over the reachable blocks in reverse postorder:
//   - in a block, a store sets the variable's current value; a load is
//     replaced by it (readVariable);
//   - readVariable(v, b) with no definition in b: a sealed block with one
//     predecessor asks that predecessor; a sealed block with several gets a
//     phi whose operands are read from the predecessors; a block that is not
//     sealed yet (a loop header whose back edges are not filled) gets an
//     incomplete phi, completed when the block is sealed; the entry gives
//     undef (a read before any store);
//   - a block is sealed when all its reachable predecessors are filled;
//   - a phi whose operands are all one value (or itself) is trivial: it is
//     replaced by that value, and the phis using it are checked again.
// Replacements are recorded in an ir.Replacements table (chains allowed)
// and applied in one scan at the end, so nothing is rewritten twice.
//
// Phis have one entry per predecessor edge (a duplicate edge gets a duplicate
// entry). Entries for unreachable predecessors are undef. Loads in
// unreachable blocks become undef and their stores are removed, as LLVM
// does with poison (llrv has no poison).

import "core:mem"

import "../ir"

@(init)
register_mem2reg :: proc "contextless" () {
	register_function_pass("mem2reg", "promote allocas that are only loaded and stored to SSA values (Braun et al.)", mem2reg)
}

@(private = "file")
NO_VAR :: u32(0xFFFF_FFFF)

@(private = "file")
M2r :: struct {
	m:          ^ir.Module,
	f:          ^ir.Function,
	cfg:        ir.Cfg,
	dt:         ir.Dom_Tree, // built on first need (phi(%x, undef), see try_remove_trivial_phi)
	dt_built:   bool,
	var_of:     []u32,        // alloca instruction -> variable, NO_VAR if not promoted
	var_type:   [dynamic]ir.Type_Id,
	// current value of a variable at the end of (or so far in) a block:
	// dense (block * nvars + var, NONE if unknown) when that fits in
	// DENSE_DEFS_MAX entries, else a map keyed by block << 32 | var
	defs_dense: []ir.Value,
	defs_map:   map[u64]ir.Value,
	nvars:      u32,
	sealed:     []bool,
	filled:     []u32,        // reachable predecessor edges filled, per block
	live_preds: []u32,        // reachable predecessor edges, per block
	incomplete: [][dynamic][2]u32, // per block: (var, phi) waiting for the block to be sealed
	repl:       ir.Replacements,
	phi_users:  map[u32][dynamic]u32, // phi created here -> phis created here that use it
	phi_var:    [dynamic]u32,         // per instruction: the variable of a phi created here, else NO_VAR
	phis:       [dynamic]u32,         // the phis created here
	phis_added: i64,
	phis_trivial: i64,
	phis_dead:  i64,
}

// Dense defs up to 4M entries (16 MB); the largest corpus functions fit.
@(private = "file")
DENSE_DEFS_MAX :: 4 << 20

@(private = "file")
write_var :: #force_inline proc(s: ^M2r, v, b: u32, val: ir.Value) {
	if s.defs_dense != nil {
		s.defs_dense[b * s.nvars + v] = val
	} else {
		s.defs_map[u64(b) << 32 | u64(v)] = val
	}
}

// The recorded value of v in b, NONE if there is none.
@(private = "file")
get_def :: #force_inline proc(s: ^M2r, v, b: u32) -> ir.Value {
	if s.defs_dense != nil {
		return s.defs_dense[b * s.nvars + v]
	}
	return s.defs_map[u64(b) << 32 | u64(v)] or_else ir.NONE
}

@(private = "file")
is_our_phi :: #force_inline proc(s: ^M2r, val: ir.Value) -> bool {
	return ir.value_tag(val) == .Inst && int(ir.value_index(val)) < len(s.phi_var) && s.phi_var[ir.value_index(val)] != NO_VAR
}

// Marks a sealed join block whose predecessors are being read: a lookup that
// comes back to it (a loop) creates its phi then.
@(private = "file")
PENDING :: ir.Value(0xFFFF_FFFE)

@(private = "file")
read_var :: proc(s: ^M2r, v, b: u32) -> ir.Value {
	if val := get_def(s, v, b); val != ir.NONE {
		if val == PENDING {
			// back at a join block whose predecessors are being read: the
			// value depends on itself, so it needs a phi (filled by the caller
			// below, once the predecessors are read)
			phi := new_phi(s, v, b)
			val = ir.make_value(.Inst, phi)
			write_var(s, v, b, val)
			return val
		}
		return ir.resolve_replacement(&s.repl, val)
	}
	val: ir.Value
	preds := ir.predecessors(&s.cfg, b)
	if !s.sealed[b] {
		phi := new_phi(s, v, b)
		append(&s.incomplete[b], [2]u32{v, phi})
		val = ir.make_value(.Inst, phi)
	} else if s.live_preds[b] == 0 {
		val = ir.const_undef(s.m, s.var_type[v]) // the entry: read before any store
	} else if single, ok := single_live_pred(s, preds); ok {
		val = read_var(s, v, single)
	} else {
		// Read the predecessors first and create a phi only when they
		// disagree or a lookup came back here: most join blocks would get a
		// phi that is trivial at once (Braun et al. create it first and
		// remove it; same result, much less work).
		write_var(s, v, b, PENDING)
		vals := read_operands(s, v, b)
		cur := get_def(s, v, b)
		if cur != PENDING {
			val = fill_phi(s, v, ir.value_index(cur), b, vals) // a loop came back here
		} else {
			same := vals[0]
			for x in vals[1:] {
				if x != same {
					same = ir.NONE
					break
				}
			}
			if same != ir.NONE {
				val = same
			} else {
				val = fill_phi(s, v, new_phi(s, v, b), b, vals)
			}
		}
	}
	write_var(s, v, b, val)
	return val
}

// The one reachable predecessor block, if all reachable edges come from it.
@(private = "file")
single_live_pred :: proc(s: ^M2r, preds: []u32) -> (u32, bool) {
	one := ir.NO_INDEX
	for p in preds {
		if !ir.reachable(&s.cfg, p) {
			continue
		}
		if one != ir.NO_INDEX && p != one {
			return 0, false
		}
		one = p
	}
	return one, one != ir.NO_INDEX
}

@(private = "file")
new_phi :: proc(s: ^M2r, v, b: u32) -> u32 {
	n := u32(len(ir.predecessors(&s.cfg, b)))
	phi := ir.new_phi(s.f, b, s.var_type[v], n)
	ir.grow_replacements(&s.repl, int(phi) + 1)
	for len(s.phi_var) <= int(phi) {
		append(&s.phi_var, NO_VAR)
	}
	s.phi_var[phi] = v
	append(&s.phis, phi)
	s.phis_added += 1
	return phi
}

// The value of v at the end of each predecessor of b (undef for unreachable
// ones), resolved, one per predecessor edge.
@(private = "file")
read_operands :: proc(s: ^M2r, v, b: u32) -> []ir.Value {
	preds := ir.predecessors(&s.cfg, b)
	vals := make([]ir.Value, len(preds), context.temp_allocator)
	for p, k in preds {
		if ir.reachable(&s.cfg, p) {
			vals[k] = read_var(s, v, p)
		} else {
			vals[k] = ir.const_undef(s.m, s.var_type[v])
		}
	}
	for &x in vals {
		x = ir.resolve_replacement(&s.repl, x)
	}
	return vals
}

// Completes an incomplete phi when its block is sealed.
@(private = "file")
add_phi_operands :: proc(s: ^M2r, v, phi, b: u32) -> ir.Value {
	return fill_phi(s, v, phi, b, read_operands(s, v, b))
}

// Sets the phi's operands, then registers it as a user of the phis among
// them. Users are registered only once every operand is set: a read can
// remove a trivial phi elsewhere and recheck its users, and a half-filled
// phi must not be among them (its empty slots would make it look trivial).
@(private = "file")
fill_phi :: proc(s: ^M2r, v, phi, b: u32, vals: []ir.Value) -> ir.Value {
	for p, k in ir.predecessors(&s.cfg, b) {
		val := ir.resolve_replacement(&s.repl, vals[k])
		ir.set_phi_incoming(s.f, phi, u32(k), val, p)
		if is_our_phi(s, val) && ir.value_index(val) != phi {
			users := s.phi_users[ir.value_index(val)] // empty if absent
			append(&users, phi)
			s.phi_users[ir.value_index(val)] = users
		}
	}
	return try_remove_trivial_phi(s, phi)
}

// A phi whose operands are all the same value (or the phi itself) is that
// value; undef if it has only itself. Undef operands may be taken as that
// value too (undef can be any value), as LLVM's simplifyPHINode does, when
// the value is available at the phi: a constant, argument or global, or an
// instruction whose block strictly dominates the phi's block. Only that
// last check needs the dominator tree, built the first time it comes up.
@(private = "file")
try_remove_trivial_phi :: proc(s: ^M2r, phi: u32) -> ir.Value {
	self := ir.make_value(.Inst, phi)
	inst := &s.f.insts[phi]
	same := ir.NONE
	saw_undef := false
	for k in 0 ..< ir.phi_count(inst) {
		op := ir.resolve_replacement(&s.repl, ir.phi_value(s.f, inst, k))
		if op == same || op == self {
			continue
		}
		if ir.value_tag(op) == .Const && s.m.consts[ir.value_index(op)].kind == .Undef {
			saw_undef = true
			continue
		}
		if same != ir.NONE {
			return self // two different values: not trivial
		}
		same = op
	}
	if same == ir.NONE {
		same = ir.const_undef(s.m, s.var_type[s.phi_var[phi]])
	} else if saw_undef && ir.value_tag(same) == .Inst {
		if !s.dt_built {
			s.dt = ir.build_dom_tree(s.f, &s.cfg, context.temp_allocator)
			s.dt_built = true
		}
		def_block := s.f.nodes[ir.value_index(same)].block
		if !ir.strictly_dominates(&s.dt, def_block, s.f.nodes[phi].block) {
			return self // phi(%x, undef) where %x is not available at the phi: keep
		}
	}
	ir.set_replacement(&s.repl, phi, same)
	s.phis_trivial += 1
	users := s.phi_users[phi]
	// the users now use `same`: if it is a phi of ours, they are its users
	// (so they are rechecked when it turns out trivial too)
	if is_our_phi(s, same) {
		moved := s.phi_users[ir.value_index(same)]
		for u in users {
			if u != ir.value_index(same) {
				append(&moved, u)
			}
		}
		s.phi_users[ir.value_index(same)] = moved
	}
	// phis using this one may have become trivial
	for u in users {
		if s.repl.table[u] == ir.NONE {
			try_remove_trivial_phi(s, u)
		}
	}
	return same
}

// Removes the phis created here that no instruction other than such phis
// uses, directly or through other phis (a cycle of phis feeding only each
// other; LLVM never creates one because it places phis only where the
// variable is live). Kept: phis used by any other instruction, and the phis
// those use. Returns how many were removed.
@(private = "file")
remove_dead_phis :: proc(s: ^M2r) -> i64 {
	f := s.f
	live := make([]bool, len(s.phi_var), context.temp_allocator)
	work := make([dynamic]u32, context.temp_allocator)
	mark :: proc(s: ^M2r, live: []bool, work: ^[dynamic]u32, v: ir.Value) {
		if !is_our_phi(s, v) {
			return
		}
		i := ir.value_index(v)
		if !live[i] {
			live[i] = true
			append(work, i)
		}
	}
	for bi := f.first_block; bi != ir.NO_INDEX; bi = f.blocks[bi].next {
		for ii := f.blocks[bi].first; ii != ir.NO_INDEX; ii = f.nodes[ii].next {
			if is_our_phi(s, ir.make_value(.Inst, ii)) {
				continue // a phi of ours makes nothing live by itself
			}
			a, b := ir.inst_operands(f, &f.insts[ii])
			for o in a { mark(s, live, &work, o) }
			for o in b { mark(s, live, &work, o) }
		}
	}
	for len(work) > 0 {
		p := pop(&work)
		inst := &f.insts[p]
		for k in 0 ..< ir.phi_count(inst) {
			mark(s, live, &work, ir.phi_value(f, inst, k))
		}
	}
	removed: i64
	for phi in s.phis {
		if s.repl.table[phi] == ir.NONE && !live[phi] {
			ir.remove_inst(f, phi)
			removed += 1
		}
	}
	return removed
}

@(private = "file")
seal_block :: proc(s: ^M2r, b: u32) {
	s.sealed[b] = true
	for vp in s.incomplete[b] {
		add_phi_operands(s, vp[0], vp[1], b)
	}
	clear(&s.incomplete[b])
}

// Is alloca ai promotable? Fills in its value type (from the first access).
@(private = "file")
promotable :: proc(m: ^ir.Module, f: ^ir.Function, ai: u32, uses: []Alloca_Use, ty: ^ir.Type_Id) -> bool {
	self := ir.make_value(.Inst, ai)
	ty^ = ir.T_VOID
	for u in uses {
		inst := &f.insts[u.user]
		t: ir.Type_Id
		#partial switch inst.op {
		case .Load:
			if .Volatile in inst.flags || u.slot != 0 {
				return false
			}
			t = inst.type
		case .Store:
			// into the alloca (slot 1), never its address as the value (slot 0)
			if .Volatile in inst.flags || u.slot != 1 || inst.ops[0] == self {
				return false
			}
			t = ir.value_type(m, f, inst.ops[0])
		case:
			return false
		}
		if !(ir.is_int(m, t) || ir.is_fp(m, t) || t == ir.T_PTR) {
			return false
		}
		if ty^ == ir.T_VOID {
			ty^ = t
		} else if ty^ != t {
			return false
		}
	}
	return true
}

@(private = "file")
Alloca_Use :: struct {
	user: u32,
	slot: u32, // operand position in the user's inline ops (loads, stores)
}

mem2reg :: proc(ctx: ^Pass_Context, m: ^ir.Module, f: ^ir.Function) -> (changed: bool) {
	n := len(f.insts)
	// uses of every alloca, by operand slot; anything outside the inline
	// operands (phi, call, switch) makes the alloca escape
	is_alloca := make([]bool, n, context.temp_allocator)
	any := false
	for bi := f.first_block; bi != ir.NO_INDEX; bi = f.blocks[bi].next {
		for ii := f.blocks[bi].first; ii != ir.NO_INDEX; ii = f.nodes[ii].next {
			if f.insts[ii].op == .Alloca {
				is_alloca[ii] = true
				any = true
			}
		}
	}
	if !any {
		return false
	}
	uses := make([][dynamic]Alloca_Use, n, context.temp_allocator)
	escapes := make([]bool, n, context.temp_allocator)
	for bi := f.first_block; bi != ir.NO_INDEX; bi = f.blocks[bi].next {
		for ii := f.blocks[bi].first; ii != ir.NO_INDEX; ii = f.nodes[ii].next {
			a, b := ir.inst_operands(f, &f.insts[ii])
			for o, k in a {
				if ir.value_tag(o) == .Inst && is_alloca[ir.value_index(o)] {
					if uses[ir.value_index(o)] == nil {
						uses[ir.value_index(o)] = make([dynamic]Alloca_Use, context.temp_allocator)
					}
					append(&uses[ir.value_index(o)], Alloca_Use{ii, u32(k)})
				}
			}
			for o in b {
				if ir.value_tag(o) == .Inst && is_alloca[ir.value_index(o)] {
					escapes[ir.value_index(o)] = true
				}
			}
		}
	}

	s := M2r{m = m, f = f}
	s.var_of = make([]u32, n, context.temp_allocator)
	s.var_type = make([dynamic]ir.Type_Id, context.temp_allocator)
	promoted: [dynamic]u32
	promoted.allocator = context.temp_allocator
	for i in 0 ..< n {
		s.var_of[i] = NO_VAR
		if !is_alloca[i] || escapes[i] {
			continue
		}
		ty: ir.Type_Id
		if promotable(m, f, u32(i), uses[i][:], &ty) {
			s.var_of[i] = u32(len(s.var_type))
			append(&s.var_type, ty)
			append(&promoted, u32(i))
		}
	}
	if len(promoted) == 0 {
		return false
	}

	nb := len(f.blocks)
	s.cfg = ir.build_cfg(f, context.temp_allocator)
	s.nvars = u32(len(s.var_type))
	if nb * len(s.var_type) <= DENSE_DEFS_MAX {
		s.defs_dense = make([]ir.Value, nb * len(s.var_type), context.temp_allocator)
		mem.set(raw_data(s.defs_dense), 0xFF, len(s.defs_dense) * size_of(ir.Value)) // all NONE
	} else {
		s.defs_map = make(map[u64]ir.Value, 1024, context.temp_allocator)
	}
	s.sealed = make([]bool, nb, context.temp_allocator)
	s.filled = make([]u32, nb, context.temp_allocator)
	s.live_preds = make([]u32, nb, context.temp_allocator)
	s.incomplete = make([][dynamic][2]u32, nb, context.temp_allocator)
	s.repl = ir.make_replacements(f, context.temp_allocator)
	s.phi_users = make(map[u32][dynamic]u32, 16, context.temp_allocator)
	s.phi_var = make([dynamic]u32, n, 2 * n, context.temp_allocator)
	for &x in s.phi_var {
		x = NO_VAR
	}
	s.phis = make([dynamic]u32, context.temp_allocator)
	for b in 0 ..< u32(nb) {
		for p in ir.predecessors(&s.cfg, b) {
			if ir.reachable(&s.cfg, p) {
				s.live_preds[b] += 1
			}
		}
		s.incomplete[b] = make([dynamic][2]u32, context.temp_allocator)
	}

	// loads and stores of promoted allocas, to remove at the end
	dead: [dynamic]u32
	dead.allocator = context.temp_allocator
	loads_removed, stores_removed: i64

	// variable accessed by a load or store, or NO_VAR
	var_of_access :: proc(s: ^M2r, inst: ^ir.Inst) -> u32 {
		ptr: ir.Value
		#partial switch inst.op {
		case .Load:  ptr = inst.ops[0]
		case .Store: ptr = inst.ops[1]
		case:        return NO_VAR
		}
		if ir.value_tag(ptr) != .Inst {
			return NO_VAR
		}
		return s.var_of[ir.value_index(ptr)]
	}

	for b in s.cfg.rpo {
		if s.filled[b] == s.live_preds[b] {
			s.sealed[b] = true // all predecessors done (the entry has none)
		}
		for ii := f.blocks[b].first; ii != ir.NO_INDEX; ii = f.nodes[ii].next {
			inst := &f.insts[ii]
			v := var_of_access(&s, inst)
			if v == NO_VAR {
				continue
			}
			if inst.op == .Store {
				write_var(&s, v, b, ir.resolve_replacement(&s.repl, inst.ops[0]))
				stores_removed += 1
			} else {
				ir.set_replacement(&s.repl, ii, read_var(&s, v, b))
				loads_removed += 1
			}
			append(&dead, ii)
		}
		// b is filled: count its edges, seal successors that are complete
		for t in ir.successors(&s.cfg, b) {
			s.filled[t] += 1
			if s.filled[t] == s.live_preds[t] && !s.sealed[t] && s.cfg.rpo_index[t] <= s.cfg.rpo_index[b] {
				seal_block(&s, t) // a loop header whose last back edge this was (or b itself)
			}
		}
	}

	// unreachable blocks: loads read undef, stores go away
	for bi := f.first_block; bi != ir.NO_INDEX; bi = f.blocks[bi].next {
		if ir.reachable(&s.cfg, bi) {
			continue
		}
		for ii := f.blocks[bi].first; ii != ir.NO_INDEX; ii = f.nodes[ii].next {
			inst := &f.insts[ii]
			v := var_of_access(&s, inst)
			if v == NO_VAR {
				continue
			}
			if inst.op == .Load {
				ir.set_replacement(&s.repl, ii, ir.const_undef(m, s.var_type[v]))
			}
			append(&dead, ii)
		}
	}

	ir.apply_replacements(f, &s.repl)
	for ii in dead {
		ir.remove_inst(f, ii)
	}
	for phi in s.phis {
		if s.repl.table[phi] != ir.NONE {
			ir.remove_inst(f, phi)
		}
	}
	s.phis_dead = remove_dead_phis(&s)
	for ai in promoted {
		ir.remove_inst(f, ai)
	}

	count(ctx, "allocas promoted", i64(len(promoted)))
	count(ctx, "loads removed", loads_removed)
	count(ctx, "stores removed", stores_removed)
	count(ctx, "phis inserted", s.phis_added - s.phis_trivial - s.phis_dead)
	count(ctx, "trivial phis removed", s.phis_trivial)
	count(ctx, "dead phis removed", s.phis_dead)
	return true
}
