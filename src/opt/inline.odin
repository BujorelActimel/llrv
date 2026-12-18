package opt

// inline: replaces direct calls by a copy of the callee's body.
//
// Order: bottom-up over the call graph. Strongly connected components
// (Tarjan, iterative) come out callees first, so a function is inlined into
// its callers after its own calls were inlined; calls inside one component
// (recursion) are never inlined.
//
// Cost model (instructions of the callee as it is at that point):
//   - never: noinline, a variadic callee, a callee that calls a
//     returns_twice function (setjmp: the caller would have to keep its
//     values in memory), recursion, a call with the wrong argument count;
//   - always: alwaysinline, and an internal function with exactly one call
//     site whose address is not taken (the copy replaces the original,
//     which globaldce then removes);
//   - otherwise when the callee has at most `threshold` instructions
//     (-inline-threshold, default INLINE_THRESHOLD);
//   - but never when the caller would grow past INLINE_CALLER_MAX
//     instructions (-inline-caller-max). Measured (docs/measurements.md,
//     2026-12-18): growing the interpreter loops (luaV_execute, about 4400
//     instructions; sqlite3VdbeExec, about 9200) costs more than it saves:
//     their register pressure rises and hot values spill (mandel 112 ->
//     103% of -O1 with a cap of 20000, back to 112% with 4000).
//
// The copy: the caller's block is split after the call; the callee's
// blocks are cloned between the two halves (instructions appended to the
// caller's arrays, operands remapped through dense tables: callee
// instruction -> new instruction, callee block -> new block, argument ->
// call operand); returns become branches to the second half, which gets a
// phi when there are several; allocas go to the caller's entry block. The
// call's result is replaced through an ir.Replacements table, applied once
// per caller.

import "core:strconv"

import "../ir"

@(init)
register_inline :: proc "contextless" () {
	register_module_pass("inline", "inline direct calls bottom-up over the call graph (size threshold, single-call-site internal functions)", inline_pass)
}

INLINE_THRESHOLD :: 40
INLINE_CALLER_MAX :: 4000

// Set by the driver from -inline-threshold and -inline-caller-max; 0 means
// the defaults above.
inline_threshold: int
inline_caller_max: int

set_inline_caller_max :: proc(v: string) -> bool {
	n, ok := strconv.parse_int(v)
	if ok && n > 0 {
		inline_caller_max = n
	}
	return ok
}

set_inline_threshold :: proc(v: string) -> bool {
	n, ok := strconv.parse_int(v)
	if ok && n >= 0 {
		inline_threshold = n
	}
	return ok
}

@(private = "file")
fn_size :: proc(f: ^ir.Function) -> int {
	n := 0
	for bi := f.first_block; bi != ir.NO_INDEX; bi = f.blocks[bi].next {
		for ii := f.blocks[bi].first; ii != ir.NO_INDEX; ii = f.nodes[ii].next {
			n += 1
		}
	}
	return n
}

// The function index of a direct call's callee, or -1.
@(private = "file")
direct_callee :: proc(m: ^ir.Module, f: ^ir.Function, inst: ^ir.Inst) -> int {
	c := ir.call_callee(f, inst)
	if ir.value_tag(c) != .Global {
		return -1
	}
	g := &m.globals[ir.value_index(c)]
	if g.kind != .Func || g.body == ir.NO_INDEX {
		return -1
	}
	return int(g.body)
}

// Strongly connected components of the call graph, callees first (Tarjan's
// algorithm with an explicit stack). Returns the component of each function
// and the functions in callee-first order.
@(private = "file")
call_graph_sccs :: proc(nf: int, succ_start, succs: []u32) -> (scc: []u32, order: []u32) {
	NONE :: max(u32)
	index := make([]u32, nf, context.temp_allocator)
	low := make([]u32, nf, context.temp_allocator)
	on := make([]bool, nf, context.temp_allocator)
	scc = make([]u32, nf, context.temp_allocator)
	out := make([dynamic]u32, 0, nf, context.temp_allocator)
	for i in 0 ..< nf {
		index[i] = NONE
	}
	stack := make([dynamic]u32, context.temp_allocator)
	Frame :: struct { v, next: u32 }
	calls := make([dynamic]Frame, context.temp_allocator)
	counter, comps: u32
	for root in 0 ..< u32(nf) {
		if index[root] != NONE {
			continue
		}
		append(&calls, Frame{root, succ_start[root]})
		index[root], low[root] = counter, counter
		counter += 1
		append(&stack, root)
		on[root] = true
		for len(calls) > 0 {
			top := &calls[len(calls) - 1]
			v := top.v
			if top.next < succ_start[v + 1] {
				w := succs[top.next]
				top.next += 1
				if index[w] == NONE {
					index[w], low[w] = counter, counter
					counter += 1
					append(&stack, w)
					on[w] = true
					append(&calls, Frame{w, succ_start[w]})
				} else if on[w] {
					low[v] = min(low[v], index[w])
				}
				continue
			}
			pop(&calls)
			if len(calls) > 0 {
				p := calls[len(calls) - 1].v
				low[p] = min(low[p], low[v])
			}
			if low[v] == index[v] {
				for {
					w := pop(&stack)
					on[w] = false
					scc[w] = comps
					append(&out, w)
					if w == v {
						break
					}
				}
				comps += 1
			}
		}
	}
	return scc, out[:]
}

// Values in Function.extra that belong to an instruction (raw numbers
// included), for copying.
@(private = "file")
extra_len :: proc(inst: ^ir.Inst) -> u32 {
	#partial switch inst.op {
	case .Phi:    return 2 * ir.phi_count(inst)
	case .Switch: return 2 + 2 * ir.switch_cases(inst)
	case .Call:   return 2 + 2 * ir.call_nargs(inst) // callee, args, arg attrs, ret attrs
	}
	return 0
}

// Can callee g be inlined at all (independent of the call site)?
@(private = "file")
inlinable :: proc(m: ^ir.Module, g: ^ir.Function) -> bool {
	gl := &m.globals[g.global]
	if .Noinline in gl.fn_attrs || .Returns_Twice in gl.fn_attrs || m.types[gl.type].vararg {
		return false
	}
	for bi := g.first_block; bi != ir.NO_INDEX; bi = g.blocks[bi].next {
		for ii := g.blocks[bi].first; ii != ir.NO_INDEX; ii = g.nodes[ii].next {
			inst := &g.insts[ii]
			if inst.op == .Call && .Returns_Twice in inst.flags {
				return false // calls setjmp
			}
		}
	}
	return true
}

// Clones callee g into caller f at call instruction c. Returns the value
// that replaces the call's result (NONE for void).
@(private = "file")
inline_call :: proc(m: ^ir.Module, f: ^ir.Function, c: u32, g: ^ir.Function, repl: ^ir.Replacements) -> ir.Value {
	call := f.insts[c]
	b := f.nodes[c].block
	cont := ir.split_block(f, f.nodes[c].next) // the call is never a terminator
	args := make([]ir.Value, ir.call_nargs(&call), context.temp_allocator)
	for a, i in ir.call_args(f, &call) {
		args[i] = ir.resolve_replacement(repl, a)
	}

	// blocks first, in the callee's layout order, between b and cont
	bmap := make([]u32, len(g.blocks), context.temp_allocator)
	last := b
	for gb := g.first_block; gb != ir.NO_INDEX; gb = g.blocks[gb].next {
		bmap[gb] = ir.insert_block_after(f, last)
		last = bmap[gb]
	}
	// instructions, operands still the callee's; returns become branches
	vmap := make([]ir.Value, len(g.insts), context.temp_allocator)
	cloned := make([dynamic]u32, 0, len(g.insts), context.temp_allocator)
	Ret :: struct { val: ir.Value, block: u32 }
	rets := make([dynamic]Ret, context.temp_allocator)
	for gb := g.first_block; gb != ir.NO_INDEX; gb = g.blocks[gb].next {
		for gi := g.blocks[gb].first; gi != ir.NO_INDEX; gi = g.nodes[gi].next {
			inst := g.insts[gi]
			if inst.op == .Ret {
				append(&rets, Ret{inst.ops[0], bmap[gb]})
				br := ir.make_inst(.Br, ir.T_VOID)
				br.ops[0] = ir.make_value(.Block, cont)
				ir.append_inst(f, bmap[gb], br)
				continue
			}
			if n := extra_len(&inst); n > 0 {
				s := u32(inst.ops[0])
				inst.ops[0] = ir.Value(u32(len(f.extra)))
				append(&f.extra, ..g.extra[s:s + n])
			}
			id: u32
			if inst.op == .Alloca {
				id = ir.insert_at_start(f, f.first_block, inst)
			} else {
				id = ir.append_inst(f, bmap[gb], inst)
			}
			vmap[gi] = ir.make_value(.Inst, id)
			append(&cloned, id)
		}
	}
	remap :: proc(v: ir.Value, vmap: []ir.Value, args: []ir.Value, bmap: []u32) -> ir.Value {
		#partial switch ir.value_tag(v) {
		case .Inst:  return vmap[ir.value_index(v)]
		case .Arg:   return args[ir.value_index(v)]
		case .Block: return ir.make_value(.Block, bmap[ir.value_index(v)])
		}
		return v
	}
	for id in cloned {
		a, e := ir.inst_operands(f, &f.insts[id])
		for &v in a { v = remap(v, vmap, args, bmap) }
		for &v in e { v = remap(v, vmap, args, bmap) }
	}
	// enter the copy
	br := ir.make_inst(.Br, ir.T_VOID)
	br.ops[0] = ir.make_value(.Block, bmap[g.first_block])
	ir.append_inst(f, b, br)

	if call.type == ir.T_VOID {
		return ir.NONE
	}
	switch len(rets) {
	case 0:
		return ir.const_undef(m, call.type) // the callee never returns
	case 1:
		return remap(rets[0].val, vmap, args, bmap)
	}
	phi := ir.new_phi(f, cont, call.type, u32(len(rets)))
	for r, k in rets {
		ir.set_phi_incoming(f, phi, u32(k), remap(r.val, vmap, args, bmap), r.block)
	}
	return ir.make_value(.Inst, phi)
}

inline_pass :: proc(ctx: ^Pass_Context, m: ^ir.Module) -> (changed: bool) {
	threshold := inline_threshold if inline_threshold > 0 else INLINE_THRESHOLD
	caller_max := inline_caller_max if inline_caller_max > 0 else INLINE_CALLER_MAX
	nf := len(m.funcs)
	if nf == 0 {
		return false
	}
	// call graph as flat arrays, call-site counts, and address-taken flags
	succ_start := make([]u32, nf + 1, context.temp_allocator)
	succs := make([dynamic]u32, context.temp_allocator)
	sites := make([]int, nf, context.temp_allocator)
	addr_taken := make([]bool, len(m.globals), context.temp_allocator)
	for &f, fi in m.funcs {
		succ_start[fi] = u32(len(succs))
		for bi := f.first_block; bi != ir.NO_INDEX; bi = f.blocks[bi].next {
			for ii := f.blocks[bi].first; ii != ir.NO_INDEX; ii = f.nodes[ii].next {
				inst := &f.insts[ii]
				a, e := ir.inst_operands(&f, inst)
				for v, k in e {
					if ir.value_tag(v) == .Global && !(inst.op == .Call && k == 0) {
						addr_taken[ir.value_index(v)] = true
					}
				}
				for v in a {
					if ir.value_tag(v) == .Global {
						addr_taken[ir.value_index(v)] = true
					}
				}
				if inst.op == .Call {
					if g := direct_callee(m, &f, inst); g >= 0 {
						append(&succs, u32(g))
						sites[g] += 1
					}
				}
			}
		}
	}
	succ_start[nf] = u32(len(succs))
	for &c in m.consts {
		for v in ir.const_refs(m, &c) {
			if ir.value_tag(v) == .Global {
				addr_taken[ir.value_index(v)] = true
			}
		}
	}
	scc, order := call_graph_sccs(nf, succ_start, succs[:])
	size := make([]int, nf, context.temp_allocator)
	ok := make([]bool, nf, context.temp_allocator)
	for &f, fi in m.funcs {
		size[fi] = fn_size(&f)
		ok[fi] = inlinable(m, &f)
	}

	inlined, single: i64
	for fi in order {
		f := &m.funcs[fi]
		// the call sites present before inlining into f; copies are not
		// revisited (their callees were inlined into the callee already)
		sites_here := make([dynamic]u32, context.temp_allocator)
		for bi := f.first_block; bi != ir.NO_INDEX; bi = f.blocks[bi].next {
			for ii := f.blocks[bi].first; ii != ir.NO_INDEX; ii = f.nodes[ii].next {
				if f.insts[ii].op == .Call && direct_callee(m, f, &f.insts[ii]) >= 0 {
					append(&sites_here, ii)
				}
			}
		}
		if len(sites_here) == 0 {
			continue
		}
		repl := ir.make_replacements(f, context.temp_allocator)
		any := false
		for c in sites_here {
			call := &f.insts[c]
			gi := direct_callee(m, f, call)
			g := &m.funcs[gi]
			gl := &m.globals[g.global]
			if !ok[gi] || scc[gi] == scc[fi] || int(ir.call_nargs(call)) != len(ir.type_members(m, gl.type)) {
				continue
			}
			only_site := gl.linkage != .External && sites[gi] == 1 && !addr_taken[g.global]
			if !(.Alwaysinline in gl.fn_attrs || only_site || size[gi] <= threshold) {
				continue
			}
			if size[fi] + size[gi] > caller_max {
				continue
			}
			v := inline_call(m, f, c, g, &repl)
			if v != ir.NONE {
				ir.grow_replacements(&repl, int(c) + 1)
				ir.set_replacement(&repl, c, v)
			}
			ir.remove_inst(f, c)
			size[fi] += size[gi]
			inlined += 1
			if only_site {
				single += 1
			}
			any = true
		}
		if any {
			ir.apply_replacements(f, &repl)
			changed = true
		}
	}
	count(ctx, "calls inlined", inlined)
	count(ctx, "single-site functions inlined", single)
	return changed
}
