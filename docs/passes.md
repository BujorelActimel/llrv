# Writing a middle-end pass

The pass manager is in `src/opt/pass_manager.odin`; this file is the guide for adding passes to it. The rules come from CLAUDE.md, section 4.3: every pass is switchable, timed and measured, and goes into a preset only with a measured benefit.

## A pass is one file

Create `src/opt/<name>.odin` in package `opt`. It registers itself when the program starts, so nothing else needs editing:

```odin
package opt

import "../ir"

@(init)
register_mypass :: proc "contextless" () {
	register_function_pass("mypass", "one line saying what it does", mypass)
}

// Returns true if it changed the function.
mypass :: proc(ctx: ^Pass_Context, m: ^ir.Module, f: ^ir.Function) -> (changed: bool) {
	removed: i64
	for bi := f.first_block; bi != ir.NO_INDEX; bi = f.blocks[bi].next {
		for ii := f.blocks[bi].first; ii != ir.NO_INDEX; {
			next := f.nodes[ii].next // read before removing ii
			inst := &f.insts[ii]
			// ... look at inst.op, inst.ops, inst.type ...
			ii = next
		}
	}
	count(ctx, "instructions removed", removed)
	return removed > 0
}
```

A pass that needs the whole module (inlining, dead function elimination, global constant propagation) uses `register_module_pass` with `proc(ctx: ^Pass_Context, m: ^ir.Module) -> bool` instead.

What a pass gets from `Pass_Context`:

| | |
|---|---|
| `count(ctx, "name", n)` | add to a named counter, shown by `-pass-stats` (loads removed, phis inserted, ...) |
| `fail(ctx, "...", args)` | stop the pipeline with an error (for checking passes) |
| `ctx.function` | name of the function being processed |

Memory: allocate from `context.allocator` for anything that outlives the pass (IR changes, counters); the whole module lives in one arena and is freed at exit. Use `context.temp_allocator` for scratch (CFGs, dominator trees, tables): the pass manager resets it after every pass application (per function for function passes), which keeps peak memory flat (sqlite3.ll: 345 -> 110 MB). So nothing that outlives the application may live there, including buffers handed in from outside; never `free_all` it yourself.

## The IR you work on

`src/ir/ir.odin` has the layout and its comment block lists the operand layout per opcode. The short version:

- Instructions live in `f.insts` and keep their index (their id) for life. Order is separate: `f.nodes[i]` has `prev`, `next` and `block`; blocks have `first`, `last`, `prev`, `next`. Iterate in order through `f.first_block` and the `next` links, never over `f.insts` directly (it also holds removed instructions, whose `block` is `NO_INDEX`).
- An operand is an `ir.Value`: a 3-bit tag (`.Inst`, `.Arg`, `.Const`, `.Global`, `.Block`) and an index. `ir.value_tag`, `ir.value_index`, `ir.make_value`, `ir.value_type(m, f, v)`.
- Phi, switch and call operands live in `f.extra`; use `ir.phi_count/phi_value/phi_block`, `ir.switch_*`, `ir.call_*`.
- Constants are interned per module: `ir.const_int(m, type, value)`, `const_float`, `const_null`, `const_zero`. Two equal constants are the same `Value`, so comparing values compares constants.
- Editing: `ir.append_inst(f, block, inst)`, `ir.append_block(f)`, `ir.remove_inst(f, i)`.

Helpers for passes (all in `src/ir`, unit tests in `tests/unit/ir`):

| | |
|---|---|
| `ir.make_inst(op, type)` | a new instruction with unused operand slots set to `NONE`; never build an `Inst{}` by hand (slot 0 would mean "instruction 0") |
| `ir.insert_before/insert_after(f, at, inst)`, `ir.insert_at_start(f, b, inst)` | insert anywhere; returns the new id |
| `ir.new_phi(f, b, type, n)`, `ir.set_phi_incoming(f, phi, k, value, block)` | a phi with `n` empty slots at the top of `b`, filled later |
| `ir.inst_operands(f, &inst)` | the operand slots of any instruction (two slices, writable), including phi/switch/call operands in `f.extra`; block references included (tag `.Block`) |
| `ir.use_counts(f)` | uses per instruction id, one scan |
| `ir.replace_all_uses(f, old, new)` | one scan per call; for many replacements use `ir.make_replacements`, `ir.set_replacement`, `ir.apply_replacements` (chains allowed, one scan in total) |
| `ir.build_cfg(f)` | successors and predecessors (one per edge, as LLVM), reverse postorder, `ir.reachable` |
| `ir.build_dom_tree(f, &cfg)` | idom, tree children, O(1) `ir.dominates` (LLVM's convention for unreachable blocks) |

The CFG and dominator tree are snapshots: rebuild them after changing blocks or terminators. The verifier checks SSA dominance and that each phi has one entry per predecessor edge, so a pass that breaks either is caught by `-verify-each`.

A conditional branch may carry a hint from `__builtin_expect` (`ir.Branch_Hint` in `inst.sub`): a pass that rewrites a `Cond_Br` keeps it, and swaps it when it swaps the targets.

Not there yet: removing a block, and removing or redirecting a CFG edge (simplifycfg will need both).

## Running and checking a pass

```bash
build/llrv-debug x.ll -passes=mypass --emit-ll -o out.ll
```

- `-passes=a,b,c` runs passes and presets in order; `-list-passes` shows what is registered. Without `-passes`, llrv runs the `default` preset (`src/opt/presets.odin`); `-passes=` runs none. `make test` runs the program tests both ways (`test-backend` is the run without passes).
- The IR verifier runs after every pass in debug builds (`-verify-each` or `--verify` in release). A pass that breaks the IR stops the pipeline with its name.
- `-print-after=mypass` / `-print-after-all` print the IR to stderr; the built-in `print` and `verify` passes do the same inside a pipeline (`-passes=a,print,b`).
- `-pass-funcs=f1,f2` runs function passes only on those functions.
- `-opt-bisect-limit=N` runs only the first N pass applications (a pass on one function is one application) and lists each. To find the application that breaks a program: bisect on N until the program goes from correct to wrong; the last line printed names the pass and the function.
- After `-passes=...`, `-o x.o` compiles the optimized IR. The differential suite takes extra llrv flags from `LLRV_FLAGS`, so a pass is checked on every test program, Lua and SQLite with:

  ```bash
  make test-ll test-lua test-sqlite LLRV_FLAGS="-passes=mypass"
  ```

- `LLVM_PREPASS=<opt pipeline>` runs LLVM's `opt` on the inputs first, e.g. `LLVM_PREPASS=mem2reg` to compare your later passes against LLVM's mem2reg output, or to test the backend on SSA input.

## Measuring a pass

- `-pass-stats`: runs, changes, skips, time and counters per pass.
- `-time`: the `passes` phase with one line per pass, next to parse, isel, regalloc, frame, emit.
- `-disable-pass=mypass`: the same pipeline without it; this is how the ablation table is produced.

Comparing with LLVM's counterpart on the same input (CLAUDE.md, 4.3):

```bash
opt -passes=mem2reg -S x.ll -o llvm.ll
build/llrv-debug x.ll -passes=mem2reg --emit-ll -o ours.ll
```

Compare counts (instructions, loads, stores, phis per function) rather than text; the IR comparison script is still to be written. Feed `ours.ll` to `opt -passes=verify` and `llc` as a free validity check.

## When a pass goes into a preset

Presets are in `src/opt/presets.odin` (`fast`, `default`, `aggressive`; all empty for now). A pass goes into one only with a measured benefit against its compile-time cost; otherwise it stays registered, off by default, and is reported as a negative result. Every pass must pass the differential suite run alone and inside the presets, and gets before/after IR snapshot tests (see `tests/unit/passes/pm_test.odin` for how a test parses a module and runs a pipeline on it).
