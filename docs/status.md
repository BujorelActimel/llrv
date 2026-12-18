# Status and next steps

Last updated: 2026-12-19. Numbers come from `make report` (the latest full report is the last "benchmark report" entry in `measurements.md`, commit 6de3432); design choices are in `decisions.md`, the guide for passes in `passes.md`.

## Where the project stands

| Milestone (CLAUDE.md, section 7) | Planned | Status |
|---|---|---|
| M0 research and census | Oct 21 - Nov 4 | done |
| M1 hello world | Nov 5 - Nov 25 | done Nov 29 |
| M2 language coverage, Lua runs | Nov 26 - Dec 31 | done Nov 29 |
| M3 register allocation, SQLite speedtest1 | Jan - mid Feb | done (linear scan Dec 5, speedtest1 hash identical) |
| M4 middle-end core, backend cleanup | mid Feb - Mar 15 | largely done: mem2reg, early-cse with simplification, inlining, globaldce, jump threading, simplifycfg in the default preset; backend cleanup passes |
| M5 (was stretch) inlining, deeper tuning | | inlining done; tuning ongoing, driven by the pass study |

About two months ahead of schedule. Both thesis commitments are met by a wide margin; the working target is to approach clang -O2 (`decisions.md`, 2026-12-18). On the board, llrv is now between clang -O1 and -O2.

## Numbers (report of 2026-12-19, commit 6de3432, llrv with only its own passes)

| | llrv | goal |
|---|---|---|
| compile time, sqlite3.ll | 9.9x faster than clang -O1 (10.8x net of start-up; this Mac was slower than usual during the run, earlier reports gave 11-12x) | 5x, stretch 10x |
| compile time, SQLite (3 files) | 8.5x | 5x |
| code quality, Megrez (SiFive P550, out-of-order) | **100.6% of -O1** (median over 5 placements, 100.3% to 101.0%; clang -O2: 102.0%) | 80%, stretch 90%; target: -O2 |
| code quality, executed instructions (qemu, proxy) | 103.4% of -O1 (clang -O2: 105.2%) | |
| code quality, VisionFive 2 (SiFive U74, in-order) | not measured yet | |

- Per benchmark on the board (median over placements): mandel 115.7%, fib 109.0%, sieve 99.9%, bintree 99.3%, strings 93.5%, speedtest1 88.2%. speedtest1 and strings are where the gap to -O1 and -O2 is.
- llrv's backend against LLVM's on the same input (LLVM's mem2reg only): 110.4% on the board.
- Code size: +7.8% (Lua) and +4.2% (SQLite) over clang -O1. Peak memory on sqlite3.ll: 108 MB (clang -O1: 356 MB).
- Compile time on sqlite3.ll (462 ms in the process): passes 199 ms, of which jump threading 65 ms and simplifycfg 53 ms; codegen 211 ms, of which register allocation 116 ms; parse 49 ms.

Board number over the last days (Megrez, median over placements): 91.7% (mem2reg only) -> 92.1% (early-cse) -> 97.4% (inlining) -> 98.3% (inlining cap) -> 99.9% (jump threading with switch copies, simplifycfg) -> 100.6% (isel fixes, simplification in early-cse).

## What was done, Dec 17-19, and why

Measurement first:
- **Megrez board runs** (SiFive P550 at Cloud-V) with **code placement samples** (`-pad-seed`, `BOARD_SEEDS`): the same code at 5 addresses, medians quoted. Why: single-run differences of a few percent on one benchmark turned out to be placement, not code quality.
- **Benchmark report** (`make report`, `make report-log`): tests, compile time with phases and peak memory, qemu instruction counts, board wall time, code size, in one Markdown document built from raw results files. Why: every thesis number must come from one command. Cycle estimates were removed from it once the board was available.
- **Pass study** (`make ablate`): every LLVM pass, alone and on cleanup bases, through both backends; with `ABLATE_BASE=llrv` it starts from llrv's own output and answers "what would this LLVM pass still add to llrv". **IR gap report** (`make irgap`). Why: they decide which passes to write, and in which order, by measured value instead of guesswork.
- Clang pinned at 23.1.7.

Middle-end (each switchable, timed, verifier-clean, with snapshot tests):
- **mem2reg** (Braun et al.; 30 ms on sqlite3.ll against 47-51 ms for LLVM's, same allocas promoted). Why: the largest single gain on unoptimized clang IR.
- **early-cse** (dominator-tree scoped hash table, memory generations, no alias analysis), now with **instruction simplification** (`simplify.odin`: zero GEPs, trivial phis, constant folding, identities, bool round trips, redundant masks). Why simplification: the study showed LLVM's EarlyCSE gaining more than GVN on top of llrv, and what it removed was simplification llrv lacked (7,947 zero GEPs hid equal addresses from load CSE).
- **inline** (bottom-up over SCCs, threshold 40, callers capped at 4000 instructions) and **globaldce**. Why: the ceiling experiment and the study both put inlining first; the cap stops luaV_execute and sqlite3VdbeExec from growing until register pressure eats the gain.
- **jump threading** (bypass, copies of small blocks with SSA repair through stack slots and mem2reg, switches on constant phis, switch block copies) and **simplifycfg**. Why: next in the study's ranking; the switch copies brought the board from 98.2% to 99.9%.
- **sink-cmp** (in the catalog, not in a preset): for the study, where opt's output has compares far from their branches.
- **GVN not built**: once early-cse simplifies, LLVM's GVN on top costs 0.2 points with llrv's backend (`decisions.md`, 2026-12-19). LLVM's LICM on top costs 0.9 points (register pressure).

Backend:
- **Copy propagation** with spill reload forwarding, **block layout** with `__builtin_expect` hints, **return duplication**, **boolean folding** into branches and compares.
- **Allocator**: intervals crossing calls may take caller-saved registers, saved and restored around each call when that is cheaper than spilling.
- **isel**: dead pure instructions are not emitted; a phi copy of a constant reuses the register an edge's `icmp eq/ne` proves equal (no `li` plus jump on the hot edge); GEP constant offsets fold into load and store immediates, and constant GEPs are recomputed where they are used (LLVM's CodeGenPrepare does the same). Why: LLVM's GVN and LICM lost points with llrv's backend; per-block profiles traced the losses to these three patterns, not to spills (live-range splitting was planned and dropped on that evidence).
- IR: `bitcast`, and `llvm.smin/smax/umin/umax` in the backend; `poison`, `freeze` and constant callees are read. Why: so llrv can compile opt's output and the study can measure every pass with llrv's backend.
- Memory: the temporary allocator is reset after every pass application (peak on sqlite3.ll 345 -> 110 MB).

## What exists

- Front end: parser straight into the IR subset, verifier (types, SSA dominance, phi edges), printer (valid `.ll`, branch hints as `!prof`, round trip checked by `make roundtrip`).
- IR helpers for passes: operand walker, use counts, replacement table, insertion, block splitting and removal, phi editing, CFG, dominator tree (`passes.md`).
- Middle-end: pass manager with presets (`fast` = mem2reg, early-cse; `default` = fast, inline, globaldce, early-cse, jump-threading, simplifycfg; run unless `-passes=`), per-pass stats, opt-bisect, per-function switches.
- Backend: isel with patterns, linear-scan allocator with coalescing, call-crossing saves and a checker, constant hoisting, extension elimination, copy propagation, block layout, return duplication, frame lowering with shrink-wrapping, branch cleanup, list scheduling, encoder, ELF writer. Each pass has a `-no-*` switch.
- Measurement: `make report` / `report-log`, `make ablate`, `make irgap`, `insnprof` (per-function and per-block dynamic profiles of two builds), `-pad-seed`.

## Next steps

1. **VisionFive 2** (arrived; waiting for case and cooler): Linux, fixed clock, then `make report BOARD=<host> BOARD_SEEDS="1 2 3 4"`. Gives the in-order numbers and decides copy propagation (kept on until then) and whether GVN pays there.
2. **speedtest1 and strings** (88% and 94% on the board): profile with `insnprof` against clang -O1 and -O2, as was done for luaV_execute.
3. **instcombine-style rewrites**: LLVM's instcombine gains +1.2 with its own backend on top of llrv; llrv rejects its output (fast-math flags), so its value with llrv's backend is unmeasured. Accept the flags in the parser, measure, then write the rewrites that pay.
4. **Compile time**: jump threading (65 ms) and simplifycfg (53 ms) now cost more than mem2reg and early-cse together; register allocation takes 116 ms. Worth a look before the thesis numbers, which come from the Linux PC (`make report` there).
5. **Small backend leftovers**: unreachable `j`-only blocks left between hot blocks after layout (code size only); pressure from values kept live through the interpreter loop.
6. **Writing**: background and related work (December, January); design pages for mem2reg, the allocator, the pass study method and placement noise.

## Risks and open items

- Feature freeze March 15; exams in January and February.
- The Megrez environment ends Dec 23 (extendable). perf counters are not available there (read-only `/proc/sys` in the container).
- Executed instructions are a proxy; every gain in the study entries is a qemu number until a board report confirms it (the report of 2026-12-19 did for the isel and simplification work: 99.9% -> 100.6%).
- Compile-time numbers on this Mac vary by 10-20% between days; thesis numbers come from the Linux PC.
- Cycle estimates (`make bench-cycles`) are a development aid only; remove the tool once the VisionFive 2 runs.
