# Decisions

## 2026-10-27: Internal IR is an in-memory subset of LLVM IR

**Decision.** The parser translates textual LLVM IR directly, in one pass, into an in-memory subset of LLVM IR. Middle-end passes and instruction selection run on that IR. The subset uses LLVM's opcodes, types and semantics, with our own data-oriented layout (flat arrays, `u32` indices, arenas). Its contents are defined by the census (`census/work/results/SUMMARY.md`).

**Why.**
- Translation is the only place where unsupported constructs are rejected, so passes and isel never see anything they do not understand.
- Matching LLVM semantics keeps the `.ll` printer trivial, makes our passes comparable one to one with LLVM's, and lets `opt -verify`, `llc` and Alive2 consume our output.
- No translation layer between an LLVM-shaped AST and a different IR, which keeps parse time low.

**Rejected alternatives.**
- Supporting all of LLVM IR: the cost is in lowering, testing and fuzzing each construct (vectors, EH, atomics, wide integers, thousands of intrinsics). The census shows none of these in the corpus, so it would not move any thesis number.
- A separate, lowered IR that is not LLVM-shaped: loses the cheap `.ll` round trip and the pass-level comparison with LLVM.

**Cost.** Adding a construct later touches the IR, printer and verifier, not only isel.

**Open.** How to lower `load atomic` / `store atomic` (38 in the corpus): `__atomic_*` libcalls like `llc`, or plain loads/stores (correct single-threaded). Whether to keep TBAA tags for alias analysis.
Note (2026-10-28): all 38 atomic loads/stores in the corpus use `monotonic` ordering, so lowering them to plain loads/stores is correct on RV64 (naturally aligned accesses are single-copy atomic) even without the single-threaded argument.

## 2026-10-28: IR storage layout

**Decision.**
- Instructions live in one flat array per function and keep their id for life. Order is stored separately (`prev`/`next`/`block` per instruction, `first`/`last`/`prev`/`next` per block), as in Cranelift, so insertion and removal are O(1) and ids stay stable.
- `Inst` is 20 bytes: opcode, flags, a sub byte (predicate or atomic ordering), alignment, type, three inline operands. Phi, switch and call operands go to a per-function side array (`extra`).
- An operand is a `u32` with a 3-bit tag (instruction, argument, constant, global, block) and a 29-bit index.
- Types and constants are interned per module. Local names are not kept; the printer renumbers values in layout order, which gives the same numbering clang uses.
- `src/ll` and `src/ir` are one package (`src/ir`): the parser and printer are the IR's text format and write the IR's arrays directly; a package boundary would only add an exported builder API on the parse hot path.
- Metadata is dropped (including TBAA, for now). `llvm.lifetime.*` and `llvm.expect.*` are dropped at parse time unless `--keep-hints` is given (the round-trip test uses it).

**Rejected.** Contiguous per-block instruction ranges: faster to iterate but every insertion in a pass becomes a copy.

## 2026-10-28: Round-trip test as the parser oracle

`tests/roundtrip.sh` parses and prints every corpus file, then checks the output three ways: `llvm-as` accepts it, `llvm-diff` finds no difference in functions, and the global and type definitions match after canonicalizing both sides with `llvm-as | llvm-dis`. The third check exists because `llvm-diff` ignores global initializers (verified by planting a change in a string constant; `llvm-diff` reported no difference).

## 2026-11-02: qemu runner and link setup

**Decision.** Link on the host with the pinned `ld.lld` (`tests/qemu/link.sh`: `-static --no-relax`, `crt1.o crti.o <objs> libm.a libc.a libgcc.a crtn.o`, census musl sysroot). Run under `qemu-riscv64` user mode in a Docker image (`tests/qemu/run.sh`), because qemu user mode only exists on Linux and the dev machine is a Mac.

**libgcc.** musl's `printf` needs binary128 helpers (`__addtf3`, ...). They come from Debian's `libgcc-14-dev-riscv64-cross`, copied out of the image once into `build/qemu/`. That libgcc is built for rv64gc, so linked binaries contain some compressed (C) instructions from libgcc and carry the RVC ELF flag. Our own code stays RV64IMD. This is fair: binaries built by clang and by us link the same libgcc. The planned board supports C, so it does not block runtime measurements either.

**Cost.** About 0.6 s of Docker overhead per run. Fine for now; if the test count grows, keep one container alive and use `docker exec`.

## 2026-11-13: ELF relocatable writer

**Decision.** `src/obj/elf.odin` writes ELF64 relocatable objects directly from an in-memory `Object` (sections with bytes, symbols, relocations). The writer adds the bookkeeping sections itself: `.rela.<name>` per section with relocations, `.riscv.attributes`, an empty `.note.GNU-stack`, `.symtab`, `.strtab`, `.shstrtab`. `e_flags` is `EF_RISCV_FLOAT_ABI_DOUBLE` (0x4), without `EF_RISCV_RVC`.

- Relocation types are only the ones the ISA census found in LLVM's output: `R_RISCV_64`, `CALL_PLT`, `PCREL_HI20`, `PCREL_LO12_I`, `PCREL_LO12_S`. `PCREL_LO12_*` point at a local label on the matching `auipc`, as clang does. Intra-section branches and `jal` are resolved by us, so there is no `R_RISCV_BRANCH`/`JAL`.
- `.riscv.attributes` has the same content clang emits (`stack_align` 16, arch `rv64i2p1_m2p0_f2p2_d2p2_zicsr2p0_zmmul1p0`), so lld merges it without complaint and objdump picks the right extensions.
- Symbols can be added before they are defined (forward calls) and defined later. Locals are moved in front of globals at write time; caller ids stay stable.
- No mapping symbols (`$x`, `$d`): lld does not need them, and objdump disassembles fine without them.
- Strings in `.strtab` are not deduplicated or tail-merged. Revisit only if object size or write time shows up in a measurement.

**Test.** `tests/obj/run.sh` builds a hand-encoded hello object (all four section kinds, all five relocation types), compares it with `llvm-mc`'s object for the same assembly (`tests/obj/hello.s`) after normalizing section and symbol order, then links it with musl and runs it under qemu (prints a string through a `.data` pointer, exits with a value stored to and loaded from `.bss`).

## 2026-11-16: Atomic libcalls in the baseline link

**Problem.** Without the A extension, llc lowers the corpus's 38 `load atomic` / `store atomic` to `__atomic_{load,store}_{1,2,4,8}` libcalls. musl does not provide them, so the clang -O1 SQLite baseline did not link.

**Decision.** `tests/qemu/atomic_shim.c` implements them as plain (volatile) loads and stores. `tests/qemu/link.sh` builds it with the pinned clang and the corpus flags (`-march=rv64imd`) into `build/qemu/libatomic_shim.a` and passes the archive on every link, after libc and libgcc. As an archive it is only pulled in when referenced: llrv's output never references it, the baseline does.

**Why it is correct.** `SQLITE_THREADSAFE=0` (single-threaded), every atomic in the corpus is `monotonic`, and a naturally aligned 1/2/4/8-byte load or store is single-copy atomic on RV64. This is the same lowering llrv uses inline (2026-10-27/28 entries).

**Rejected.** Debian's `libatomic.a` from the qemu image: built for rv64gc (uses A and C) and for glibc. It would put instructions into the baseline that our target configuration excludes, and may not link against musl.

**Bias, to disclose in the evaluation.** The baseline pays a call and return per atomic access, while llrv does a plain load or store inline. This favours llrv slightly. Most call sites are in configuration and initialization (`sqlite3_config`, `sqlite3_initialize`, soft heap limit), with some on per-statement paths (`sqlite3_step`, `sqlite3RunParser`). To do: once speedtest1 runs in the benchmark harness, count the dynamic shim calls (counting variant of the shim, or the qemu instruction-count plugin) and report them against the total instruction count.

**Note.** Use `speedtest1 --testset main`. The default testset continues into "rtree", which is not compiled in, and exits with status 1.

## 2026-11-28: Tools in Odin, built with make

**Decision.** Every repository script is an Odin program under `tools/`, with shared code in `tools/common` (running commands, the Docker image, linking, qemu, normalized object dumps). A `Makefile` builds the compiler, the tools and the test programs, and is the single entry point (`make`, `make test`, `make roundtrip`, `make bench-elf`, `make gencases`). Odin is now the only language in the repository besides the C atomic shim and the Dockerfile.

| Was | Now |
|---|---|
| `build.sh [release\|debug]` | `make` / `make debug` |
| `tests/qemu/link.sh`, `run.sh`, `image.sh` | `tools/link`, `tools/qemu` (both on `common.link`, `common.qemu_run`, `common.ensure_image`) |
| `tests/qemu/smoke.sh` | `tools/smoke` (`make test-smoke`) |
| `tests/obj/run.sh` | `tools/objtest` (`make test-obj`) |
| `tests/roundtrip.sh` | `tools/roundtrip` (`make roundtrip`) |
| `tests/unit/encoder/gen_cases.py` | `tools/gencases` (`make gencases`) |
| `bench/elf_replay.sh` | `tools/elfbench` (`make bench-elf`) |

Older entries in this file and in `measurements.md` name the scripts that were current at the time; the table maps them.

**Why.** One language for everything the thesis depends on, typed and checked by the same compiler, running the same on the Mac and the Linux PC. The census scripts (`census/`, local only, Linux only) are not part of the repository and stay as they are.

**Consequences.**
- Odin's random generator is not Python's, so the random operands in `tests/unit/encoder/cases.odin` changed once when regenerating (same 2055 cases, same edge cases, every encoding still from llvm-mc; the encoder passes all of them).
- External tools are still called as processes: clang, the LLVM tools, docker, and `diff -u` for readable failure output.
- Checked after the switch: `make test` (unit, ELF writer vs llvm-mc and under qemu, smoke), `make roundtrip` (36 of 36), `make bench-elf` (replayed sqlite3.o identical, replayed Lua runs; timings as before), and a planted one-byte change in an object is reported by the object comparison.

## 2026-11-28: Value representation of narrow integers

**Decision.** In a 64-bit register, `i8`, `i16` and `i32` values are always sign-extended to 64 bits, and `i1` is always 0 or 1. `i64` and `ptr` use all bits.

**Why.** RV64 produces this for free in the common cases: `lb`/`lh`/`lw` sign-extend, the `*w` instructions sign-extend their 32-bit result, `slt`/`sltu`/`seqz`/`snez` give 0 or 1, and the lp64 ABI already requires sign-extended `i32` arguments and returns. Comparisons and `sext` need no extra code. Arithmetic on `i8`/`i16` (and `i32` ops without a `*w` form) needs a re-extension; a later `sext`-elimination pass (CLAUDE.md, tier 5) removes the redundant ones, with a measurement.

**Rejected.** LLVM's choice, "upper bits undefined, extend at the uses that care" (compares, division, right shifts, casts, ABI boundaries): less code at -O0, but every lowering must know which uses care, which is the more error-prone rule while the backend is young.

**Consequences.** Integer constants are materialized sign-extended from their width (`i1` true as 1, not -1). `zeroext` arguments and returns are masked at the ABI boundary regardless of the representation.

## 2026-12-04: Benchmark board

**Decision.** StarFive VisionFive 2 (youyeetoo "Kit6": board revision v1.3B, 4 GB LPDDR4, acrylic case with fan, 20 W USB-C PD supply), ordered 2026-12-04, instead of the Orange Pi RV2 named in CLAUDE.md.

**Why.** JH7110 with four SiFive U74 cores (in-order, dual-issue, up to 1.5 GHz, RV64GC): in-order cores show code-quality differences clearly. Mainline Linux support and working `perf` counters, and a widely used reference board, which helps reproducibility. RV64GC runs our RV64IMD binaries unchanged. 4 GB is enough: nothing is compiled on the board.

**Setup to do.** Wired Ethernet, fixed CPU frequency, the fan running (the SoC throttles above 85 C), benchmarks pinned to one core, binaries copied over SSH. Record the board revision, kernel and image version with every runtime result.

## 2026-12-05: `undef` accepted (scope change)

**Decision.** The parser accepts `undef` constants (`ir.Const_Kind.Undef`, interned per type). The printer writes them back as `undef`; isel and the data layout use zero, which is one valid value of `undef`; for the `.bss` choice an `undef` initializer counts as zero, like LLVM's `isNullOrUndef`. `poison` is still rejected.

**Why.** The census found no `undef` in clang's unoptimized IR, but LLVM's mem2reg introduces it for variables read before they are written (419 uses in 17 of the 36 corpus files; nothing else in its output is outside our subset). Accepting it lets the register allocator be developed and measured on SSA input (`opt -passes=mem2reg`) before llrv's own mem2reg exists, and our own mem2reg will need it for the same reason.

**Checked.** All 36 corpus files after `opt -passes=mem2reg` compile, round-trip exactly (`make roundtrip CORPUS=build/m2r`), and the program tests pass on them: `make test-ll test-lua test-sqlite LLVM_PREPASS=mem2reg` (identical `speedtest1 --verify` hash).

**Consequence.** `LLVM_PREPASS=<opt pipeline>` (Makefile, tools/common `llrv_cmd`) runs the program tests on opt-processed input; the clang reference still compiles the original `.ll`.

## 2026-12-07: switch lowering

- Dense switches (at least 4 cases, case range at most 10x the case count, LLVM's default thresholds) become a jump table: 8-byte absolute block addresses in `.rodata`, one `R_RISCV_64` each against the function symbol, addressed with `auipc`+`addi` (`PCREL_HI20`/`LO12_I`), then `ld` and `jr`. Same form as LLVM for non-PIC medany, and within the census relocation set. Relative 4-byte entries would halve the table but need `ADD32`/`SUB32` relocations across sections.
- Other switches: binary search over the sorted case values (signed compares; values are sign-extended), `beq` chains of at most 3 at the leaves. No clustering of a sparse switch into dense parts yet; add it if a measured switch needs it.

## 2026-12-07: parameter alignment in the IR

- `align N` on call and function parameters is now kept, as one-hot `Param_Attrs` bits capped at 16 (`ir.param_align`), and printed back. Needed to expand `llvm.memcpy`/`memmove`/`memset` inline with the right access width (no fast unaligned access is assumed). Alignments above 16 print as `align 16`, weaker but valid.

## 2026-12-15: mem2reg algorithm: Braun et al. (on-the-fly SSA construction)

**Decision.** mem2reg follows Braun, Buchwald, Hack, Leissa, Mallon, Zwinkau, "Simple and Efficient Construction of Static Single Assignment Form" (CC 2013): per block, a map from promoted alloca to its current value; a read with no local definition looks it up recursively in the predecessors, placing a phi at join points; blocks are sealed once all predecessors are filled; trivial phis (all operands the same value or the phi itself) are removed as they appear.

**Why.**
- Faster in principle: one pass over the blocks, with no dominator tree, no dominance frontiers and no liveness. The classic alternative (Cytron et al., 1991, the basis of LLVM's mem2reg, which adds pruning by liveness and its own fast phi placement) needs all three. The paper reports construction time on par with LLVM's tuned mem2reg (check the exact figure before citing it in the thesis). In a release build with only mem2reg enabled, nothing else needs the dominator tree; in fuller pipelines the tree is built anyway for later passes, so the saving shrinks.
- Same code quality expected: the result is pruned (phis only where a value is read) and, with trivial-phi removal, minimal on reducible CFGs. On irreducible CFGs it may keep redundant phis (the paper's SCC-based removal fixes that); C from clang without `goto` into loops gives reducible CFGs.

**Rejected.** Cytron et al. with dominance frontiers: the textbook algorithm and closest to LLVM's, but it needs the extra analyses for no expected gain in output.

**Check (condition of the decision).** Once it exists, compare against `LLVM_PREPASS=mem2reg`: phi count per function, and `make bench-insns` / `make bench-cycles`. If the proxy drops by more than about 1 point of -O1, revisit. Also time it on sqlite3.ll against `opt -passes=mem2reg`.

**Consequence.** Dominance frontiers are not implemented. The dominator tree is still built, for the verifier's dominance check and for later passes (CSE, LICM).

## 2026-12-18: pinned clang/LLVM is 23.1.7

**Decision.** The reference toolchain is Homebrew clang/LLVM 23.1.7 (was 23.1.4). Baselines, `opt` for `LLVM_PREPASS`, test inputs and llvm-mca all use it.

**Why.** Homebrew upgraded LLVM on 2026-12-15, and the 23.1.4 install no longer runs (its libLLVM needs a z3 library version that is gone). Every measurement from 2026-12-17 on already used 23.1.7. A patch release: clang -O1 executes exactly the same number of instructions on every benchmark as 23.1.4 did (`docs/measurements.md`, 2026-12-08 against 2026-12-17).

**Not redone.** The census corpus (`census/work/out`, the input llrv compiles) stays as generated by 23.1.4: textual IR from the frontend with LLVM passes disabled, which a patch release is not expected to change. Regenerate it with 23.1.7 if a difference ever shows up.

**Consequence.** Keep Homebrew from upgrading LLVM again before the thesis measurements are done (`brew pin llvm`), or record the next change here.

## 2026-12-18: `llvm.expect` becomes a branch hint (IR change)

**Decision.** The parser no longer just drops `llvm.expect`: a conditional branch on `icmp eq/ne %e, K`, where `%e` is the result of `llvm.expect(V, C)`, gets a hint (`Branch_Hint` in the `sub` byte of `Cond_Br`: none, then likely, else likely), and the call is dropped as before. Matched by the call's result name before locals are resolved, so the same value expected differently in two places gives two correct hints.

**Why.** Block layout (backend) needs to know which successor is likely; without profile data, `__builtin_expect` is the best information available, and LLVM uses it the same way (branch weights). It costs no IR space (the byte was unused) and no measurable parse time (sqlite3.ll 48.1 vs 49.2 ms, noise).

**Coverage.** All 186 `llvm.expect` calls in the corpus become hints; most are Lua's `l_likely`/`l_unlikely` (SQLite's `likely()` is a no-op in this configuration).

**Limits.** Only the direct `icmp eq/ne` shape; other uses of an expected value give no hint. The printer does not print hints (no `!prof` metadata), so `--emit-ll` output and the `opt`/`llc` round trip lose them; `--keep-hints` keeps the calls instead and records no hints. Passes that rewrite or copy a conditional branch must keep the hint (swap it when they swap the targets).

## 2026-12-18: copy propagation stays on until measured on the U74

**Decision.** `copyprop.odin` stays enabled by default although the Megrez (P550, out-of-order) shows no benefit (`docs/measurements.md`, 2026-12-18: geomean median 91.5% with it, 91.9% without, overlapping ranges). It removes 0.2 points of executed instructions, which should matter more on the in-order U74 of the VisionFive 2.

**Revisit** with the first placement-sampled U74 run (`BOARD_SEEDS`, `LLRV_FLAGS=-no-copyprop` for the comparison): if it shows no benefit there either, turn it off by default (CLAUDE.md, 4.3: no pass in a preset without a measured benefit) and report it as a negative result.

## 2026-12-18: working target is clang -O2; middle-end passes are planned, not stretch

**Decision.** With both commitments met early (`docs/measurements.md`, 2026-12-18 report: 17.7x faster than clang -O1 on sqlite3.ll, 91.7% of -O1 on the P550 with llrv's own passes), the working target becomes approaching clang -O2 (101.9% of -O1 on the P550). The thesis commitments stay as stated (80% of -O1, 5x compile time). Inlining, attribute inference and the scalar and loop passes move from stretch to plan.

**How.** The order of passes comes from a measurement, not the catalog order: `tools/ablate` measures what each LLVM pass adds to LLVM's mem2reg output on our benchmarks (compiled by llrv), and `tools/irgap` shows per function where llrv's IR stays larger than LLVM's. The compile-time budget is unchanged: the default preset must stay at least 5x faster than clang -O1; costlier passes go into `aggressive`.

**Still open.** Keeping TBAA tags in the IR (needed by redundant-load and dead-store elimination): decided after the ablation shows what those passes are worth.

## 2026-12-18: middle-end order from the pass study; no TBAA for now

**Decision.** From the pass study (`docs/measurements.md`, 2026-12-18): first EarlyCSE with memory (dominator-scoped value numbering plus redundant-load removal within a memory generation; llrv backend +1.4 to +1.6, cheap, and the cleanup inlining needs), then inlining with a cost model followed by that cleanup (+4.0 alone with llrv's backend, +6.4 with cleanup on LLVM's), then tail-call elimination and the jump-threading cases the backend does not already handle. LICM waits until llrv's allocator handles the pressure (-1.8 with llrv's backend). instcombine-style rewriting only pattern by pattern, each measured (instcombine as a whole loses 2.5 points on LLVM's backend here).

**TBAA not kept** (G4): it is worth about 0.1 point to gvn and early-cse on our benchmarks; not worth an IR change and parse time now. Revisit if a later pass needs it.

## 2026-12-18: the parser reads `poison`, `freeze` and constant callees

**Decision.** To compile opt's output (the pass study measures LLVM passes with llrv's backend): `poison` is read as `undef`, `%r = freeze %x` binds `%r` to `%x`, and a call may have a constant callee (`inttoptr`, `getelementptr`, `null`), lowered as an indirect call.

**Why it is sound.** Replacing poison by undef is a refinement LLVM itself allows (undef is more defined). freeze only guarantees a concrete value, and llrv's backend gives every value a concrete bit pattern. A constant callee is an indirect call through a known address (opt's gvn propagates sentinels such as SQLite's `(void*)-1` into calls on dead paths).

**Scope.** None of these occur in the census input; llrv's own passes do not produce them. Still rejected: `bitcast` (gvn's coercions between integer and floating-point loads), fast-math flags, `samesign`, `llvm.smax` and friends.

## 2026-12-18: `bitcast` in the IR; min/max intrinsics in the backend

**Decision.** The IR gains `bitcast` between an integer and a floating-point type of the same size (isel: `fmv.d.x` / `fmv.w.x` and back, or a copy), and the backend lowers `llvm.smin/smax/umin/umax` at every width (compare plus a branch-free select; narrow values are sign-extended in registers, which keeps both orders).

**Why.** opt's gvn (load coercion), licm and instcombine produce them; without them llrv could not compile those passes' output, so the pass study could not measure gvn and licm with llrv's backend. None occur in the census input or in llrv's own passes. Test `tests/ll/minmax_bitcast.ll` (edge values at every width, both directions of bitcast, -0.0).

## 2026-12-19: instruction simplification in early-cse; GVN not built

**Decision.** early-cse simplifies every instruction before hashing it (`src/opt/simplify.odin`, LLVM's InstSimplify for the cases the corpus has: zero GEPs, trivial phis, constant folding, identities, bool round trips, a small known-bits rule for redundant masks; never creates instructions; `-no-cse-simplify` turns it off). GVN is not built for now.

**Why.** The pass study split GVN's apparent gain (+0.7 with llrv's backend after the isel fixes of 2026-12-18): LLVM's plain early-cse gave more (+1.0) than gvn, and what it removed was simplification (7,947 all-zero GEPs that hid equal addresses, bool round trips, a redundant `and` on luaV_execute's per-jump path), not memory work. With the simplification in llrv's early-cse, llrv's default pipeline went from 102.4% to 103.3% of clang -O1 (executed instructions), LLVM's early-cse on top adds +0.1, and gvn on top costs -0.2 with llrv's backend (+0.8 with LLVM's: load PRE and cross-block load elimination, which llrv's backend does not turn into a gain). By the rule that a pass must pay, GVN stays unwritten; revisit if the backend changes (board numbers, the U74).
