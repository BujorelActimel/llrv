# Status and next steps

Last updated: 2026-12-04. Details of every number are in `measurements.md`, design choices in `decisions.md`, the code generation plan in `codegen-roadmap.md`.

## Where the project stands

| Milestone (CLAUDE.md, section 7) | Planned | Status |
|---|---|---|
| M0 research and census | Oct 21 - Nov 4 | done |
| M1 hello world | Nov 5 - Nov 25 | done Nov 29 (`hello.ll` runs under qemu) |
| M2 language coverage, Lua runs | Nov 26 - Dec 31 | done Nov 29 (whole corpus compiles; Lua matches clang -O1 on 6 scripts) |
| M3 register allocation, SQLite speedtest1 | Jan - mid Feb | **gate already met at -O0 quality** (identical `speedtest1 --verify` hash); the actual M3 work (real allocator, mem2reg) not started |
| M4 middle-end core, backend cleanup | mid Feb - Mar 15 | not started |

The schedule is about a month ahead. The correctness side of M3 is done early because the naive allocator keeps every value in memory, so SQLite already works; what M3 still has to deliver is code quality.

What exists: parser, IR, verifier and printer; RV64IMD encoder; ELF writer; machine IR; isel for the whole census subset; a placeholder allocator (every value in a stack slot); frame lowering (large frames, variadic save area, incoming stack arguments); emission with `li` sequences identical to llvm-mc and branch relaxation; global data laid out exactly like llc. All tools are Odin programs under `tools/`, run through `make`.

## Findings so far

**Correctness evidence that works well**
- Byte-for-byte oracles: emission against llvm-mc (1288 `li` values, every branch form), global data against llc on every corpus file's data (37 inputs), the ELF writer by replaying clang's own sqlite3.o and Lua objects.
- Differential execution against clang -O1 under qemu: 19 small programs, 6 Lua scripts, SQLite `speedtest1 --verify` and a shell SQL script. `make test` runs all of it in about 75 s.
- Generating tests from C with clang (`tests/ll/c/*.c`) exercises the same IR shapes as the corpus. Two test bugs were mine (undefined behaviour in a C test, a Lua script bug), none were miscompiles; the discipline of comparing against clang caught both quickly.

**Compile time** (indicative, Apple M1 Pro, not a quiet machine)
- Whole `sqlite3.ll` in about 153 ms in-process: parse 50, isel 14, regalloc 17, frame 16, emit 45 ms. clang on the same file: -O0 about 913 ms, -O1 about 5000 ms (net of process start-up). The ratio will shrink once the backend does real work (liveness, linear scan, passes), but the budget is large: at 5x, about 1000 ms for sqlite3.ll.
- Parsing is about 5% of the 5x budget; not worth optimizing now.
- Emit is the largest codegen phase. Known waste: `li` sequences computed twice, layout repeated while branch forms grow. Measure again after M3 changes the code shape.
- **This Mac is unsuitable for thesis timing**: process start-up costs 15-40 ms (minimum), varies per binary and has medians up to 85 ms, probably from security software checking every exec. Thesis compile-time numbers must come from the Linux PC.

**Code quality** (expected for the -O0 class)
- `.text` of sqlite3 is 7.3x larger than clang -O1's; Lua scripts run 2-4.5x and speedtest1 4-6x slower under qemu (qemu time is not a performance number).
- Cause: every value lives in a stack slot (store after each definition, reload before each use), constants and global addresses are rematerialized at every use, no addressing-mode folding, no compare-and-branch fusion.

**Memory**
- Peak RSS 75 MB on sqlite3.ll with a per-function arena (was 322 MB; clang -O1: 352 MB; llrv's parse alone: 48 MB).

## Next steps, in order

1. ~~Per-function memory.~~ Done 2026-11-29: per-function arena, peak RSS 322 -> 75 MB.
2. ~~Pass manager.~~ Done 2026-11-29, without optimization passes (those are being written by hand): `src/opt`, passes register by name, `-passes=`, presets (empty), `-disable-pass`, `-verify-each`, `-print-after`, `-pass-funcs`, `-opt-bisect-limit`, `-pass-stats`, per-pass lines in `-time`; `LLRV_FLAGS` runs the differential suite with a pipeline. Guide: `docs/passes.md`.
2b. ~~`undef` support~~ Done 2026-12-05: llrv compiles `opt -passes=mem2reg` output; the program tests run on it with `LLVM_PREPASS=mem2reg` (`decisions.md`).
2c. ~~Runtime proxy~~ Done 2026-12-05: `make bench-insns` (qemu instruction counts vs clang -O0/-O1). Baseline: clang -O0 about 56% of -O1, llrv about 5% (`measurements.md`).
3. **mem2reg.** Dominator tree, phi placement (Cytron et al., or Braun et al., which fits a single pass over the flat IR), renaming. The largest single win on clang's unoptimized IR. Checked by the verifier, round-tripping through `opt -verify`, and the full differential suite; compared against `opt -passes=mem2reg` with the IR-size metrics.
4. **Linear-scan register allocator** (the M3 core and the main quality lever): liveness and live intervals on MIR, linear scan with splitting and spill placement, coalescing of phi and argument copies, callee-saved registers `s0`-`s11` / `fs0`-`fs11` saved in the frame. The naive allocator stays available as a switch for bisecting. The machine checker (every use defined, no two live values in one register, calling convention respected) comes with it. `returns_twice` (Lua's `setjmp`): values live across the call must be kept in memory once they can live in registers.
5. **isel patterns** with a measured effect: fold frame and global addresses into load/store offsets, compare-and-branch fusion, immediate forms (`addi`, `slti`, shifts), no rematerialization of the same constant within a block.
6. **First real evaluation run**: compile-time benchmark of the whole corpus (now possible) on the Linux PC, and dynamic instruction counts under qemu as a clearly labelled provisional proxy until the board is there.
7. **M4** (from mid-February, or earlier given the head start): simplification and constant folding, DCE, simplifycfg, CSE, machine peepholes, each switchable, timed and measured; presets and the ablation script.

## Open items and risks

- ~~Order the board in December.~~ Ordered 2026-12-04: VisionFive 2, 4 GB, v1.3B, case with fan (`decisions.md`). Still to buy: a 32 GB microSD card and an Ethernet cable; optionally a 3.3 V USB-serial adapter.
- The thesis compile-time numbers need a quiet Linux machine (see the Mac finding above).
- M3 is still the schedule risk, now for quality rather than correctness: the differential suite (Lua, SQLite) must stay green with the new allocator, and allocator bugs are the hardest to bisect. Keep the naive allocator as a per-function fallback switch.
- Not implemented and not needed by the corpus yet: jump tables for dense switches, `[2 x i64]` in phis, returning FP pairs. They fail loudly if they appear.
