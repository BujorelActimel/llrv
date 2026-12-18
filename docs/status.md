# Status and next steps

Last updated: 2026-12-18. Numbers come from `make report` (the latest full report is the last "benchmark report" entry in `measurements.md`); design choices are in `decisions.md`, the guide for passes in `passes.md`.

## Where the project stands

| Milestone (CLAUDE.md, section 7) | Planned | Status |
|---|---|---|
| M0 research and census | Oct 21 - Nov 4 | done |
| M1 hello world | Nov 5 - Nov 25 | done Nov 29 |
| M2 language coverage, Lua runs | Nov 26 - Dec 31 | done Nov 29 |
| M3 register allocation, SQLite speedtest1 | Jan - mid Feb | done (linear scan Dec 5, speedtest1 hash identical) |
| M4 middle-end core, backend cleanup | mid Feb - Mar 15 | in progress: mem2reg, early-cse, inlining, globaldce (default preset), backend passes |

About two months ahead of schedule. Both thesis commitments are met; the working target is now to approach clang -O2 (`decisions.md`, 2026-12-18).

## Numbers (report of 2026-12-18, commit b7e2b82, llrv with only its own passes)

| | llrv | goal |
|---|---|---|
| compile time, sqlite3.ll | 17.7x faster than clang -O1 (this Mac) | 5x, stretch 10x |
| code quality, Megrez (SiFive P550, out-of-order) | 91.7% of -O1 (median over 5 placements; -O2: 101.9%) | 80%, stretch 90% |
| code quality, executed instructions (qemu, proxy) | 93.5% of -O1 | |
| code quality, VisionFive 2 (SiFive U74, in-order) | not measured yet | |

- LLVM's backend on the same mem2reg input: 91.1% on the Megrez; llrv matches it.
- Weakest benchmarks: speedtest1 (78%) and Lua strings (82%): call-heavy (inlining) and repeated loads (no load elimination yet).
- Code size: Lua +0.9%, SQLite -15% against clang -O1 (no inlining). Peak memory on sqlite3.ll: 117 MB (clang -O1: 354 MB).

## What exists

- Front end: parser straight into the IR subset, verifier (types, SSA dominance, phi edges), printer; `llvm.expect` kept as branch hints.
- IR helpers for passes: operand walker, use counts, replacement table, insertion, CFG, dominator tree (`passes.md`).
- Middle-end: pass manager, presets (`default` = `fast` = `mem2reg`, run unless `-passes=`), mem2reg (Braun et al.; same allocas and phis as LLVM's, 30 ms on sqlite3.ll against LLVM's 47-51 ms).
- Backend: isel with patterns (constants, addressing, compare-and-branch, division by constants, boolean folding), linear-scan allocator with coalescing and a checker, copy propagation, block layout with hints, return duplication, frame lowering with shrink-wrapping, branch cleanup, list scheduling, encoder, ELF writer.
- Measurement: `make report` (tests, compile time, instruction counts, board with placement samples, code size) into `build/report/report.md`, `make report-log` into `measurements.md`; `-pad-seed` for code placement samples; `make test` runs the program tests with and without passes.

## Next steps

1. **VisionFive 2** (arrived; waiting for case and cooler): Linux, fixed clock, then `make report BOARD=<host> BOARD_SEEDS="1 2 3 4"`. Decides copy propagation (kept on until then) and gives the in-order numbers.
2. **Pass study** (`tools/ablate`): what each LLVM -O1/-O2 pass adds to mem2reg output on our benchmarks, compiled by llrv; ranks the middle-end work.
3. **IR gap report** (`tools/irgap`): per function, where llrv's IR stays larger than LLVM's after the matching pipeline.
4. **Middle-end passes** in the order the study gives, each with tests and a report run; inlining is in the plan now. TBAA in the IR decided after the study.
5. **Compile time on the Linux PC** (`make report` there): the thesis compile-time numbers (this Mac adds about 34 ms of process start-up per file).
6. **Writing**: background and related work (December, January); design pages for mem2reg, the allocator and the measurement method (placement noise).

## Risks and open items

- Feature freeze March 15; exams in January and February.
- The Megrez environment ends Dec 23 (extendable).
- Cycle estimates (`make bench-cycles`) are a development aid only; remove the tool once the VisionFive 2 runs.
- 4 extra phis against LLVM in 2 functions: lifetime markers are dropped at parse (LLVM turns them into undef stores).
