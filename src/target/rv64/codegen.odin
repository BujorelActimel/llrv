package rv64

// Module-level code generation: ir.Module -> obj.Object. Creates one symbol
// per global first (so any reference, forward or not, has a Symbol_Id),
// then lays out global variables into data sections (data.odin) and, from
// checkpoint 4 on, compiles functions.

import "core:fmt"
import "core:os"

import "../../ir"
import "../../obj"

Codegen :: struct {
	m:    ^ir.Module,
	o:    ^obj.Object,
	e:    Emitter,
	syms: []obj.Symbol_Id, // per ir global
}

// Reports unsupported input and stops. Code generation never skips
// something it does not understand.
cg_fail :: proc(format: string, args: ..any) -> ! {
	fmt.eprintfln("llrv: codegen: %s", fmt.tprintf(format, ..args))
	os.exit(1)
}

compile_module :: proc(m: ^ir.Module) -> obj.Object {
	o: obj.Object
	o.file_name = base_name(m.source_filename if m.source_filename != "" else m.path)
	cg := Codegen{m = m, o = &o}
	cg.e = Emitter{o = &o, text = obj.add_section(&o, ".text", .Text, 4)}

	cg.syms = make([]obj.Symbol_Id, len(m.globals))
	for g, i in m.globals {
		cg.syms[i] = global_symbol(&cg, g)
	}
	for gi in m.var_order {
		g := &m.globals[gi]
		if g.init != ir.NONE {
			emit_global_var(&cg, g, cg.syms[gi])
		}
	}
	for g in m.globals {
		if g.kind == .Func && g.body != ir.NO_INDEX {
			cg_fail("@%s: compiling functions is not implemented yet", g.name)
		}
	}
	emit_finish(&cg.e)
	return o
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
