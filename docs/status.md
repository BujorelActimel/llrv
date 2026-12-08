# Status and next steps

Last updated: 2026-12-07 (evening). Details of every number are in `measurements.md`, design choices in `decisions.md`, the code generation plan in `codegen-roadmap.md`, the guide for writing passes in `passes.md`.

## Where the project stands

| Milestone (CLAUDE.md, section 7) | Planned | Status |
|---|---|---|
| M0 research and census | Oct 21 - Nov 4 | done |
| M1 hello world | Nov 5 - Nov 25 | done Nov 29 (`hello.ll` runs under qemu) |
| M2 language coverage, Lua runs | Nov 26 - Dec 31 | done Nov 29 (whole corpus compiles; Lua matches clang -O1 on 6 scripts) |
| M3 register allocation, SQLite speedtest1 | Jan - mid Feb | gate met (identical `speedtest1 --verify` hash); first linear-scan allocator done Dec 5; mem2reg not started |
| M4 middle-end core, backend cleanup | mid Feb - Mar 15 | pass manager ready, no passes yet |

About a month ahead of schedule. Correctness is in place for the whole corpus; what remains is code quality.

What exists: parser, IR (now with `undef`), verifier, printer; RV64IMD encoder; ELF writer; machine IR; isel for the whole census subset; two register allocators (linear scan, the default, with a checker in debug builds; the naive one as a fallback); frame lowering (large frames, variadic save area, incoming stack arguments, callee-saved registers); emission with `li` sequences identical to llvm-mc and branch relaxation; global data laid out exactly like llc; a pass manager without passes. All tools are Odin programs under `tools/`, run through `make`. The board (VisionFive 2) is ordered.

## Findings so far

**Correctness evidence**
- Byte-for-byte oracles: emission against llvm-mc, global data against llc on every corpus file's data, the ELF writer by replaying clang's own objects.
- Differential execution against clang -O1 under qemu: 19 programs, 6 Lua scripts, SQLite `speedtest1 --verify` and a shell SQL script; `make test` (about 75 s). The same suite also runs on `opt -passes=mem2reg` output (`LLVM_PREPASS=mem2reg`), which exercises the allocator on real SSA code.
- The allocation checker (independent dataflow check of which value each register holds) caught a real CFG bug on its first SQLite run: `ebreak` (IR `unreachable`) was treated as falling through.
- No miscompile so far reached a test run; the bugs found were in tests (undefined behaviour in a C test, a Lua script bug), the CFG above, and memory lifetimes (per-function arena).

**Compile time** (indicative, Apple M1 Pro, not a quiet machine)
- Whole `sqlite3.ll` in about 160 ms in-process with the linear allocator: parse 50, isel 13, regalloc 72, frame 3.5, emit 13 ms. clang on the same file: -O0 about 913 ms, -O1 about 5000 ms. The 5x budget for sqlite3.ll is about 1000 ms.
- Regalloc is now the largest phase (per-block liveness bitsets over all virtual registers, likely dominated by `sqlite3VdbeExec`). Profile before optimizing.
- **This Mac is unsuitable for thesis timing** (process start-up 15-40 ms and noisy, probably security software). Thesis compile-time numbers come from the Linux PC.

**Code quality** (dynamic instruction counts under qemu, `make bench-insns`; a PROXY, not performance; "share of -O1" = insns(-O1) / insns(x))

| | geomean | range |
|---|---|---|
| clang -O0 | 56% | 47-69% |
| llrv, naive allocator | about 5% | 3-12% |
| llrv, linear scan (today's input) | 52.5% | 40-67% |
| llrv on LLVM-mem2reg input (Dec 8) | **89.5%** | 81-101% |
| LLVM backend only (clang -O1 without IR passes) on the same mem2reg input | 93.2% | 89-102% |

- sqlite3 `.text`: 1.1 MB (naive 7.5 MB, clang -O1 1.0 MB). Peak RSS 71 MB (clang -O1: 352 MB).
- **The gap is in the backend, not the middle-end** (Dec 7): LLVM's backend alone, on IR that only went through mem2reg, reaches 93% of full clang -O1. So the middle-end passes are worth at most about 7 points in this proxy, and llrv at 76.7% of LLVM's backend has most of its gap there. This reverses the earlier assumption that mem2reg plus core passes would give the big jumps; mem2reg is still required (it produces the SSA input), but code quality after it is a backend question.
- SSA input used to be worse than unoptimized input for Lua (one interval per value, phi copies spilled). Fixed on Dec 7 by lifetime holes and copy coalescing; the remaining big Lua item was the switch lowering (a linear compare chain for the 83-way opcode dispatch), now jump tables.
- The proxy counts instructions, not time. Our extra instructions are mostly loads and stores, which cost more than ALU operations on the in-order U74, so the real gap on the board may be somewhat larger until values live in registers.

## How we get to the target (80% of -O1)

Estimates, in proxy terms; each step is measured with `make bench-insns` before the next. The ceiling experiment (CLAUDE.md, 4.3) found that three cheap passes plus a good backend reach about 82%.

| Step | Who | Expected effect |
|---|---|---|
| Allocator: spill cost (uses, loop depth), live-range splitting, spill-slot sharing and hot slots near sp, allocating a0-a7 / fa0-fa7 | Claude | SSA input no longer worse; prerequisite for mem2reg's gain |
| isel patterns: frame/global address folding into loads and stores, compare-and-branch fusion, immediate forms, constant reuse within a block | Claude | about clang -O0 on today's input (50-55%) |
| **mem2reg** (on top of the improved allocator) | Mihai | **largest single jump**: values in registers, most loads and stores gone; roughly 60-70% |
| Core passes: instruction simplification and constant folding, DCE, CSE, simplifycfg, redundant load elimination | Mihai | 70-80% |
| Copy coalescing (phi and argument moves), machine peepholes | Claude | a few % |
| Inlining (stretch) | Mihai | toward 85-90% |

Biggest uncertainty: how close simple passes get to LLVM -O1's instcombine, SROA and GVN-style cleanups. The IR gap report (our IR vs `opt` after each pass) will show it early.

## Next steps, in order

1. ~~Per-function memory~~ (Nov 29: peak RSS 322 -> 75 MB).
2. ~~Pass manager~~ (Nov 29; `src/opt`, `docs/passes.md`).
3. ~~`undef` support~~ (Dec 5; `LLVM_PREPASS=mem2reg` test mode).
4. ~~Runtime proxy~~ (Dec 5; `make bench-insns`).
5. ~~First linear-scan allocator~~ (Dec 5; `-regalloc=naive|linear`, `-naive-funcs=`, checker in debug builds).
6. **Allocator, round 2.** Done 2026-12-06: a0-a7 / fa0-fa7 allocatable, copy hints, spill slot sharing, frame ordered by accesses, direct phi copies, spill cost. Proxy geomean 22.7% -> 27.3% (unoptimized IR), 10.0% -> 16.9% (SSA input). Still open: lifetime intervals with holes, splitting, copy coalescing (what SSA input needs; `measurements.md`), and profiling regalloc time.
7. ~~isel patterns~~ (Dec 7): zero register, constant reuse, immediate forms, address folding into loads/stores, compare-and-branch fusion. Proxy 27.3% -> 35.9% (unopt), 16.9% -> 18.6% (SSA). Possible follow-ups: `%pcrel_lo` folding of global addresses into the access, jump tables.
7b. ~~Allocator round 3~~ (Dec 7): lifetime holes, copy coalescing, jump tables and binary-search switches, real loop depths. SSA input 18.6% -> 71.5%. Still open: live-range splitting, rematerialization of constants instead of spilling, spill reload forwarding.
7c. **Find the remaining backend gap** (Dec 7-8, with `tools/insnprof`): inline small memory intrinsics, extension elimination, constant hoisting, branch cleanup, constant branch folding and phi switch threading. llrv 76.7% -> 96.0% of LLVM's backend on the same input (`measurements.md`). Still open: `sqlite3VdbeExec` (about 30% of speedtest1's gap), shrink-wrapping (early returns before the prologue), the mandel loss from threading, global address sharing (one `auipc` per global access).
8. **mem2reg** (Mihai): dominator tree, phi placement (Cytron et al., or Braun et al.), renaming; compared against `LLVM_PREPASS=mem2reg`.
9. **Gap-report tooling**: our IR vs `opt` per pass and per function (instruction, load, store, phi counts), so the passes have a to-do list.
10. **Core passes** (Mihai, M4), presets and the ablation script.
11. **Board setup** when it arrives: Linux image, wired SSH, fixed frequency, fan, `perf`; a script that copies binaries and runs the benchmarks. First real runtime numbers.
12. **Thesis writing as we go**: a design-chapter page each for M1, M2 and the allocator; background and related work in December and January.

## Open items and risks

- Board: VisionFive 2 ordered Dec 4 (`decisions.md`). Still to buy: a 32 GB microSD card and an Ethernet cable; optionally a 3.3 V USB-serial adapter.
- Thesis compile-time numbers need a quiet Linux machine.
- Allocator bugs are the hardest to bisect: keep the checker on in debug builds, `-naive-funcs=` and `-regalloc=naive` as fallbacks, and run the suite on both inputs (`LLVM_PREPASS=mem2reg`).
- Feature freeze March 15 applies to passes too; the passes need roughly February to mid-March.
- Not implemented and not needed by the corpus yet: `[2 x i64]` in phis, returning FP pairs, `poison`. They fail loudly if they appear.
