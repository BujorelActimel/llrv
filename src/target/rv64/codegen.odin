package rv64

// Module-level code generation: ir.Module -> obj.Object. Creates one symbol
// per global first (so any reference, forward or not, has a Symbol_Id),
// lays out global variables into data sections (data.odin), then compiles
// each function in definition order:
//
//   isel (isel.odin) -> regalloc (ra_naive.odin) -> frame (frame.odin) -> emit
//
// Memory: everything a function needs while it is compiled (MIR, isel
// tables, scratch) comes from a per-function arena that is reset after the
// function is emitted. What outlives the function (the object, symbols,
// fixups, the libcall cache) uses the module allocator, cg.alloc; these
// containers are created up front so they never pick up the arena.

import "core:fmt"
import "core:mem"
import "core:mem/virtual"
import "core:os"
import "core:strings"
import "core:time"

import "../../ir"
import "../../obj"

Codegen :: struct {
	m:    ^ir.Module,
	o:    ^obj.Object,
	e:    Emitter,
	syms: []obj.Symbol_Id, // per ir global
	libcalls: map[string]obj.Symbol_Id, // runtime functions not declared by the module
	alloc: mem.Allocator, // module lifetime (the object and everything in it)
	no_thread: bool, // isel: no jumps past constant phi switches (jump_after_copies)
	no_const_divmul: bool, // isel: div / rem / mul by constants stay div / rem / mul
	no_isel_dce: bool, // isel: emit instructions whose result nothing uses
	no_edge_eq: bool, // isel: phi copies keep constants an edge's compare proves equal
	no_gep_fold: bool, // isel: no GEP offsets folded into loads / stores, no GEPs sunk to their uses
}

Codegen_Phase :: enum {
	Data,
	Isel,
	Peephole,
	Regalloc,
	Frame,
	Emit,
}

Regalloc_Kind :: enum u8 {
	Linear, // ra_linear.odin
	Naive,  // ra_naive.odin: every value in a stack slot
}

Codegen_Options :: struct {
	regalloc:    Regalloc_Kind,
	naive_funcs: []string, // functions that keep the naive allocator (bisecting)
	check:       bool,     // run the allocation checker (debug builds)
	// Collect the final MIR of every function (physical registers, frame
	// resolved) as assembly text, for --emit-asm. Debugging aid: data is
	// not included.
	emit_asm: bool,
	no_ext_elim: bool, // skip extension elimination (ext_elim.odin)
	no_hoist:    bool, // skip constant hoisting out of loops (hoist.odin)
	no_branch:   bool, // skip branch cleanup after frame lowering (branch.odin)
	no_shrink:   bool, // skip shrink-wrapping of early exits (shrink.odin)
	no_tail_dup: bool, // branch cleanup without tail duplication
	no_sched:    bool, // skip instruction scheduling (sched.odin)
	no_copyprop: bool, // skip copy propagation after allocation (copyprop.odin)
	no_layout:   bool, // keep blocks in isel's order (layout.odin)
	no_retdup:   bool, // skip return duplication (retdup.odin)
	// Nonzero: 0-15 nops before each function, from a hash of the seed and
	// the function name. Moves code without changing it, to measure how
	// much a benchmark depends on placement (docs/measurements.md).
	pad_seed:    u64,
	no_thread:   bool, // isel: no jumps past switches on constant phis
	no_const_divmul: bool, // isel: keep div / rem / mul by constants
	no_isel_dce:     bool, // isel: emit dead pure instructions
	no_edge_eq:      bool, // isel: no register reuse for constants proven on an edge
	no_gep_fold:     bool, // isel: no GEP offset folding or sinking
}

Codegen_Result :: struct {
	object: obj.Object,
	asm_text: string,
	ms:     [Codegen_Phase]f64,
	ra:     Regalloc_Stats, // totals over all functions (linear allocator)
	ext:    Ext_Elim_Stats,
	hoist:  Hoist_Stats,
	branch: Branch_Stats,
	shrink: Shrink_Stats,
	sched:  Sched_Stats,
	copyprop: Copyprop_Stats,
	layout:   Layout_Stats,
	retdup:   Retdup_Stats,
}

// Reports unsupported input and stops. Code generation never skips
// something it does not understand.
cg_fail :: proc(format: string, args: ..any) -> ! {
	fmt.eprintfln("llrv: codegen: %s", fmt.tprintf(format, ..args))
	os.exit(1)
}

compile_module :: proc(m: ^ir.Module, opts: Codegen_Options = {}) -> Codegen_Result {
	res: Codegen_Result
	o := &res.object
	o.file_name = base_name(m.source_filename if m.source_filename != "" else m.path)
	o.sections = make([dynamic]obj.Section, context.allocator)
	o.symbols = make([dynamic]obj.Symbol, context.allocator)
	cg := Codegen{m = m, o = o, alloc = context.allocator, no_thread = opts.no_thread, no_const_divmul = opts.no_const_divmul, no_isel_dce = opts.no_isel_dce, no_edge_eq = opts.no_edge_eq, no_gep_fold = opts.no_gep_fold}
	cg.e = Emitter{o = o, text = obj.add_section(o, ".text", .Text, 4), alloc = context.allocator}
	cg.e.fixups = make([dynamic]Fixup, cg.alloc)
	cg.libcalls = make(map[string]obj.Symbol_Id, cg.alloc)
	t := time.tick_now()
	lap :: proc(res: ^Codegen_Result, p: Codegen_Phase, t: ^time.Tick) {
		res.ms[p] += time.duration_milliseconds(time.tick_since(t^))
		t^ = time.tick_now()
	}

	cg.syms = make([]obj.Symbol_Id, len(m.globals))
	for g, i in m.globals {
		if .Removed in g.flags {
			cg.syms[i] = obj.Symbol_Id(0xFFFF_FFFF) // nothing refers to it
			continue
		}
		cg.syms[i] = global_symbol(&cg, g)
	}
	for gi in m.var_order {
		g := &m.globals[gi]
		if g.init != ir.NONE {
			emit_global_var(&cg, g, cg.syms[gi])
		}
	}
	lap(&res, .Data, &t)

	sb: strings.Builder
	if opts.emit_asm {
		sb = strings.builder_make()
		strings.write_string(&sb, "\t.text\n")
	}
	fn_arena: virtual.Arena
	if err := virtual.arena_init_growing(&fn_arena); err != nil {
		cg_fail("cannot create the per-function arena: %v", err)
	}
	defer virtual.arena_destroy(&fn_arena)
	for &f, i in m.funcs {
		if ir.is_removed(m, &f) {
			continue
		}
		context.allocator = virtual.arena_allocator(&fn_arena)
		context.temp_allocator = context.allocator
		mf := isel_function(&cg, &f, u32(i))
		lap(&res, .Isel, &t)
		if !opts.no_ext_elim {
			st := ext_elim(mf)
			res.ext.rewritten += st.rewritten
			res.ext.deleted += st.deleted
		}
		if !opts.no_hoist {
			st := hoist_constants(mf)
			res.hoist.hoisted += st.hoisted
			res.hoist.constants += st.constants
		}
		lap(&res, .Peephole, &t)
		naive := opts.regalloc == .Naive || mf.returns_twice
		for n in opts.naive_funcs {
			naive ||= n == mf.name
		}
		if naive {
			regalloc_naive(mf)
		} else {
			st := regalloc_linear(mf, opts.check)
			res.ra.intervals += st.intervals
			res.ra.spilled += st.spilled
			res.ra.moves_removed += st.moves_removed
		}
		if !opts.no_copyprop {
			res.copyprop.removed += copy_propagate(mf).removed
		}
		lap(&res, .Regalloc, &t)
		if !opts.no_layout {
			res.layout.moved += block_layout(mf).moved
		}
		if !opts.no_retdup {
			res.retdup.duplicated += duplicate_returns(mf).duplicated
		}
		lower_frame(mf)
		if !opts.no_shrink {
			res.shrink.wrapped += shrink_wrap(mf).wrapped
		}
		if !opts.no_branch {
			st := branch_cleanup(mf, !opts.no_tail_dup)
			res.branch.threaded += st.threaded
			res.branch.inverted += st.inverted
		}
		if !opts.no_sched {
			res.sched.moved += schedule(mf).moved
		}
		lap(&res, .Frame, &t)
		if opts.pad_seed != 0 {
			for _ in 0 ..< pad_nops(opts.pad_seed, mf.name) {
				obj.append_u32(cg.o, cg.e.text, NOP)
			}
		}
		emit_function(&cg.e, mf)
		lap(&res, .Emit, &t)
		if opts.emit_asm {
			if cg.o.symbols[mf.sym].bind == .Global {
				fmt.sbprintf(&sb, "\t.globl\t%s\n", mf.name)
			}
			fmt.sbprintf(&sb, "\t.p2align\t2\n\t.type\t%s,@function\n", mf.name)
			write_function(&sb, mf, cg.o)
			fmt.sbprintf(&sb, "\t.size\t%s, .-%s\n\n", mf.name, mf.name)
		}
		virtual.arena_free_all(&fn_arena)
		context.allocator = cg.alloc
	}
	emit_finish(&cg.e)
	lap(&res, .Emit, &t)
	if opts.emit_asm {
		res.asm_text = strings.to_string(sb)
	}
	return res
}

// The object symbol for a global, defined later if it has a body or an
// initializer. Like LLVM: private globals become assembler-local .L names
// that only appear when a relocation uses them, undefined symbols only when
// referenced, internal ones are local.
@(private)
global_symbol :: proc(cg: ^Codegen, g: ir.Global) -> obj.Symbol_Id {
	name := g.name
	bind := obj.Bind.Global
	only_if_used := false
	switch g.linkage {
	case .External:
	case .Internal:
		bind = .Local
	case .Private:
		bind = .Local
		name = fmt.aprintf(".L%s", g.name)
		only_if_used = true
	}
	defined := (g.kind == .Var && g.init != ir.NONE) || (g.kind == .Func && g.body != ir.NO_INDEX)
	kind := obj.Sym_Kind.Notype
	if defined {
		kind = .Object if g.kind == .Var else .Func
	} else if bind == .Local {
		cg_fail("@%s: local declaration without a definition", g.name)
	}
	vis := obj.Visibility.Hidden if .Hidden in g.flags else .Default
	return obj.add_symbol(cg.o, name, obj.UNDEF, bind = bind, kind = kind, visibility = vis, only_if_used = only_if_used)
}

@(private)
base_name :: proc(path: string) -> string {
	for i := len(path) - 1; i >= 0; i -= 1 {
		if path[i] == '/' {
			return path[i + 1:]
		}
	}
	return path
}

// addi x0, x0, 0
NOP :: u32(0x0000_0013)

// Number of nops before a function for -pad-seed: FNV-1a of the name, mixed
// with the seed (splitmix64 finalizer), modulo 16. Depends only on the seed
// and the name, so a function moves the same way whatever else changes.
pad_nops :: proc(seed: u64, name: string) -> int {
	h := u64(0xcbf2_9ce4_8422_2325)
	for c in transmute([]u8)name {
		h = (h ~ u64(c)) * 0x0000_0100_0000_01b3
	}
	z := h ~ seed
	z = (z ~ (z >> 30)) * 0xbf58_476d_1ce4_e5b9
	z = (z ~ (z >> 27)) * 0x94d0_49bb_1331_11eb
	z ~= z >> 31
	return int(z % 16)
}
