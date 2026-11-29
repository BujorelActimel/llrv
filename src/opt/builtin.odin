package opt

// Tool passes, not optimizations: useful inside a pipeline while debugging
// ("-passes=mypass,verify,print").

import "../ir"

@(init)
register_builtin :: proc "contextless" () {
	register_module_pass("verify", "run the IR verifier; stops the pipeline on the first invalid IR", pass_verify)
	register_module_pass("print", "print the module as textual LLVM IR (stderr)", pass_print)
}

@(private)
pass_verify :: proc(ctx: ^Pass_Context, m: ^ir.Module) -> bool {
	if errs := ir.verify_module(m); len(errs) > 0 {
		fail(ctx, "%d problems, first: %s", len(errs), errs[0])
	}
	return false
}

@(private)
pass_print :: proc(ctx: ^Pass_Context, m: ^ir.Module) -> bool {
	emit(ctx.print_to, ir.print_module(m))
	return false
}

