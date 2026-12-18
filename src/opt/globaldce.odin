package opt

// globaldce: deletes internal and private functions nothing can reach any
// more (after inlining, mostly). Mark and sweep: the roots are the
// externally visible globals and all variables (which are kept); a reachable function makes reachable every
// global its instructions name, a reachable variable every global its
// initializer names (constants are followed through arrays, structs and
// constant expressions: Lua's luaL_Reg tables hold function addresses).
// Unreached functions get the Removed flag (ir.Global_Flag), which codegen,
// the printer and the verifier skip. Variables are left alone.

import "../ir"

@(init)
register_globaldce :: proc "contextless" () {
	register_module_pass("globaldce", "delete internal functions that nothing reaches", globaldce)
}

globaldce :: proc(ctx: ^Pass_Context, m: ^ir.Module) -> (changed: bool) {
	ng := len(m.globals)
	live := make([]bool, ng, context.temp_allocator)
	work := make([dynamic]u32, context.temp_allocator)
	const_seen := make([]bool, len(m.consts), context.temp_allocator)
	cwork := make([dynamic]u32, context.temp_allocator)

	mark :: proc(v: ir.Value, live: []bool, work, cwork: ^[dynamic]u32, const_seen: []bool) {
		#partial switch ir.value_tag(v) {
		case .Global:
			i := ir.value_index(v)
			if !live[i] {
				live[i] = true
				append(work, i)
			}
		case .Const:
			i := ir.value_index(v)
			if !const_seen[i] {
				const_seen[i] = true
				append(cwork, i)
			}
		}
	}
	// roots: externally visible globals, and every variable (variables are
	// kept, so what their initializers name must stay)
	for &g, i in m.globals {
		if (g.linkage == .External || g.kind == .Var) && .Removed not_in g.flags {
			live[i] = true
			append(&work, u32(i))
		}
	}
	for len(work) > 0 || len(cwork) > 0 {
		for len(cwork) > 0 {
			ci := pop(&cwork)
			for v in ir.const_refs(m, &m.consts[ci]) {
				mark(v, live, &work, &cwork, const_seen)
			}
		}
		if len(work) == 0 {
			break
		}
		gi := pop(&work)
		g := &m.globals[gi]
		if g.kind == .Var && g.init != ir.NONE {
			mark(g.init, live, &work, &cwork, const_seen)
		} else if g.kind == .Func && g.body != ir.NO_INDEX {
			f := &m.funcs[g.body]
			for bi := f.first_block; bi != ir.NO_INDEX; bi = f.blocks[bi].next {
				for ii := f.blocks[bi].first; ii != ir.NO_INDEX; ii = f.nodes[ii].next {
					a, e := ir.inst_operands(f, &f.insts[ii])
					for v in a { mark(v, live, &work, &cwork, const_seen) }
					for v in e { mark(v, live, &work, &cwork, const_seen) }
				}
			}
		}
	}
	removed: i64
	for &g, i in m.globals {
		if g.kind == .Func && g.body != ir.NO_INDEX && !live[i] && .Removed not_in g.flags {
			g.flags += {.Removed}
			removed += 1
		}
	}
	count(ctx, "functions removed", removed)
	return removed > 0
}
