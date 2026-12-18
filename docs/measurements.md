# Measurement log

Every entry: date, machine, build, input, command, result.

## 2026-10-28: parser speed, first version

- Machine: Apple Silicon Mac (arm64), macOS. Not a quiet-machine run; indicative only.
- Build: `./build.sh release` (`-o:speed`), Odin dev-2026-10.
- Input: `sqlite3.ll` from the census corpus (16.3 MB).
- `build/llrv sqlite3.ll -time`: parse about 58-95 ms over several runs (first run slower, cold cache).
- With `--verify --emit-ll -o /dev/null`: parse 64 ms, verify 5 ms, print 29 ms.
- Reference: `llvm-as sqlite3.ll -o /dev/null` (parse, verify, write bitcode) 0.31-0.40 s; `opt -passes=verify -disable-output` 0.65 s.
- No parser optimization done yet (keyword lookup is string switch and map based).

## 2026-11-02: parser speed after first optimizations

- Machine, build and input as above. Not a quiet-machine run; indicative only.
- Changes: byte-class table in the lexer, opcode and type keywords matched with `switch` instead of a map and a generic integer-type parse, byte loops instead of rune loops, type intern keys temp allocated.
- `build/llrv sqlite3.ll --no-verify -time`: parse 49-52 ms over 5 warm runs (before: 58-60 ms). First run 69 ms (cold).
- Repeated-parse harness (40 parses of `sqlite3.ll` in one process): 2.11 s user before, 1.75 s after, about 17% less.
- With `--verify --emit-ll -o /dev/null`: parse 52 ms, verify 5 ms, print 29 ms.
- Peak RSS 48 MB, unchanged.
- Profile (macOS `sample`): the lexer's `next` is still about 40% of parse time; a jump-table dispatch and `#no_bounds_check` made no measurable difference.

## 2026-11-14: ELF writer (src/obj), replay benchmark

- Machine: Apple M1 Pro, macOS. Not a quiet-machine run; indicative only.
- Build: `-o:speed`, Odin dev-2026-10. Command: `bench/elf_replay.sh 50`.
- Method: the clang -O1 census objects are read once, then each iteration rebuilds an `obj.Object` the way the code generator will (`.text` one `append_u32` per instruction word, data in bulk, one `add_symbol`/`add_reloc` per entry) and calls `obj.write`. Fresh arena per iteration. Instruction encoding is **not** included (words are copied, not encoded).
- `sqlite3.o`: 1,022,556 text bytes (255k words), 8085 symbols, 13,866 relocations, 10 sections. Output 1,754,472 bytes (input 1,750,528).
  - build: min 1.51 ms, median 1.60 ms. write: min 0.30 ms, median 0.33 ms. Total: min 1.81 ms, median 1.94 ms. Three repeated runs agreed within 0.03 ms.
  - Peak RSS of the benchmark process with one iteration (input file plus parsed input plus one object): 9 MB.
- Lua, 33 objects: sum of per-file minimums 0.57-0.67 ms.
- Reference: `llc -O1 -filetype=obj` (Homebrew LLVM 23.1.4) on `sqlite3.ll`: 2.87 s wall, 272 MB peak RSS; its "RISC-V Assembly Printer" pass (MC lowering plus encoding into MC fragments, so more work than our writer alone) is 22 ms wall. ELF serialization itself is not timed separately by `-time-passes`.
- Conclusion: object building and writing is about 0.06% of llc's time on sqlite and well under 1% of a 5x budget. No optimization planned. The build phase is dominated by the per-word `append_u32`; reserving `.text` capacity would be the first thing to try if it ever shows up.
- Correctness, same run: the replayed `sqlite3.o` matches the original in disassembly, relocations, all section contents and symbols (367,670 lines of normalized dump, only difference: clang's 3 section symbols become plain local symbols). Lua linked from 33 replayed objects runs under qemu. Done once by hand, not in the script: `speedtest1 --size 1 --memdb` linked from replayed `sqlite3.o` + `speedtest1.o` gives the same output as the clang-object build (timings stripped), with a test-only shim for `__atomic_load/store_N` (see below).
- Side findings:
  - The clang -O1 SQLite objects do not link with `tests/qemu/link.sh`: llc lowers the 38 atomic loads/stores to `__atomic_{load,store}_{1,2,4,8}` libcalls, and the link line has no libatomic. This affects the **baseline** build, not our compiler (we lower them to plain loads/stores). Resolved 2026-11-16 with `tests/qemu/atomic_shim.c` (see decisions.md); the clang -O1 `speedtest1 --size 1 --memdb --testset main` then links and exits 0 under qemu.
  - Linked from replayed objects, `.rodata` is 488 bytes larger, because the writer does not set `SHF_MERGE`/`SHF_STRINGS`, so lld does not merge duplicate strings across `.rodata.str1.1`. Irrelevant for speed; relevant only if we compare binary sizes.

## 2026-11-28: compile time of what exists (parse, data-only codegen)

- Machine: Apple M1 Pro, macOS, not a quiet machine. Build: `-o:speed`, Odin dev-2026-10; LLVM 23.1.4 (Homebrew). Command: `make bench-compile RUNS=5` (runs `make test-data` first). Wall time per command, minimum of 5 runs, summed over the 36 corpus files.
- **Process start-up dominates small files on this machine**: launching a binary costs 15-40 ms (minimum; medians up to ~85 ms even for an empty C program), different per binary (llrv 21 ms, llvm-as 14 ms, llc 15 ms, clang 34 ms). Most likely security software scanning each exec. The "net" numbers subtract each binary's own start-up (minimum wall of a `--version` / `--help` run) per file. Thesis compile-time numbers should come from the Linux PC, not from this Mac.
- Parsing the full corpus (llrv cannot compile functions yet):

| | corpus net | sqlite3.ll net |
|---|---|---|
| llrv parse | 112 ms | 52 ms |
| llrv parse + verify | 157 ms | 62 ms |
| llvm-as (parse, verify, write bitcode) | 524 ms | 304 ms |
| clang -O0 -c (full compile) | 1664 ms | 913 ms |
| clang -O1 -c (full compile) | 7305 ms | 5003 ms |

- Data-only modules (corpus with function bodies turned into declarations), `.ll` to `.o`, identical output (`make test-data`): llrv 80 ms vs `llc -O0` 170 ms for the corpus (2.1x); sqlite3: 9 ms vs 45 ms (4.9x).
- llrv in-process (`-time`), sqlite3.ll: read 2.5 ms, parse 48.9 ms. Data-only sqlite3: parse 2.5, codegen 0.5, ELF 0.06, write 0.4-1.1 ms.
- Peak RSS, sqlite3.ll: llrv parse 46 MB, llvm-as 102 MB, clang -O1 352 MB; data-only: llrv 5 MB, llc 34 MB.
- Budget view: at the 5x target, compiling sqlite3.ll has about 1000 ms (clang -O1 net 5003 ms / 5); parsing takes 52 ms of that, about 5%. At 10x, about 10%. No parser optimization planned until a profile of the full pipeline says otherwise.

## 2026-11-28: -O0 on functions, synthetic (after checkpoint 4)

- Same machine and caveats as the previous entry (process start-up subtracted per binary; Mac not quiet). Command: `make bench-compile RUNS=5`, section "-O0, generated modules".
- Input: generated modules made only of what llrv compiles so far: n functions returning constants (i32, i64, double, float, zeroext i8, pointer to a global, void), a global per 16 functions. **Synthetic**: every function is a single `ret`, so per-function overhead dominates. Real code will look different; this says nothing about the 5x goal on the corpus.

| | 5,000 functions: net ms | .text KB | 50,000 functions: net ms | .text KB |
|---|---|---|---|---|
| llrv `.ll -> .o` | 21 | 166 | 80 | 1688 |
| `llc -O0` | 108 | 58 | 988 | 561 |
| `clang -O0 -c` | 110 | 58 | 1063 | 561 |

- llrv is about 12x faster than `llc -O0` at 50,000 functions; per function, codegen costs about 0.7 us (isel 7.2, regalloc 6.0, frame 5.1, emit 10.7 ms in total) and parsing 24 ms.
- Code is 3x larger than llc's -O0: llrv's placeholder allocator gives every value a stack slot (store + reload, plus a 16-byte frame), while llc's fast allocator turns `ret i32 N` into `li a0, N; ret`. Expected; this is what M3 replaces.

## 2026-11-29: M1 exit, hello.ll

- `tests/ll/hello.ll` (clang 23.1.4, `-O1 -Xclang -disable-llvm-passes`) compiled by llrv, linked with musl, prints `hello 42` under qemu; `make test-ll` checks it and 12 other programs against clang -O1.
- `build/llrv tests/ll/hello.ll -o hello.o -time` (release, Apple M1 Pro, indicative): read 1.3 ms, parse 0.2 ms, codegen 0.1 ms (isel 0.02, regalloc, frame and emit below 0.01), ELF 0.04 ms, write 1.3 ms. Reading and writing the files dominate at this size.
- Object size: 1200 bytes (llrv) vs 1360 bytes (clang -O1 of the same .ll).

## 2026-11-29: Lua and SQLite built by llrv (M2 gate, M3 gate)

- Correctness: `make test-lua` (6 scripts) and `make test-sqlite` (`speedtest1 --size 2 --memdb --testset main --verify`: verification hash `244592 28e6676a...` identical to the clang -O1 build; shell smoke script identical) pass under qemu. All 36 corpus files compile.
- Code quality, -O0 class (every value in a stack slot, naive allocator), qemu wall time, **not a performance measurement**: Lua scripts 2-4.5x slower than clang -O1, speedtest1 about 4-6x.
- `build/llrv sqlite3.ll -o sqlite3.o -time` (release, Apple M1 Pro, 3 runs, indicative): total 153-163 ms: read 3-6, parse 49-59, codegen 92-96 (data 0.5, isel 14, regalloc 17, frame 16, emit 45-47), ELF 1, write 3-7 ms. For scale (net of process start-up, entry of 2026-11-28): clang -O0 913 ms, clang -O1 5003 ms on the same file.
- Output: `.text` 7.5 MB vs 1.0 MB for clang -O1 (7.3x); object 8.0 MB vs 1.75 MB.
- **Peak RSS 322 MB** (clang -O1: 352 MB). MIR and scratch memory are never freed between functions; to fix (per-function arena) before any memory number goes into the thesis.
- Emit is the largest codegen phase (45 ms): `li_sequence` is computed twice per `li` (layout and encoding) and layout repeats while branch forms grow. Not optimized yet; measure first once M3 changes the code shape.

## 2026-11-29: per-function arena

- Change: everything a function needs during codegen (isel tables, MIR, allocator and frame rewrites, emit scratch) comes from one arena that is reset after the function is emitted; the object, symbols, fixups and the libcall cache use the module allocator.
- `build/llrv sqlite3.ll -o sqlite3.o` (release, Apple M1 Pro, `/usr/bin/time -l`, 3 runs): peak RSS **75 MB** (before: 322 MB; parse alone: 48 MB). Total 143-158 ms (before: 153-163 ms). The object is byte-identical to before.
- Remaining RSS above parsing: the 8 MB object and its growth (dynamic arrays double), symbols and fixups, and the arena block of the largest function (`sqlite3VdbeExec`). Revisit when M3 changes the size of MIR.

## 2026-12-05: dynamic instruction counts (runtime PROXY), baseline before the register allocator

- **Proxy, not performance**: executed guest instructions under qemu-riscv64 10.0.8 built with TCG plugins and qemu's `insn` plugin (Docker image, `tests/qemu/Dockerfile`). Ignores latencies, caches, branch prediction. Command: `make bench-insns` (runs the Lua and SQLite tests first). Lua and speedtest1 built from the same census `.ll` files by llrv (release, naive allocator), clang -O0 and clang -O1 (23.1.4); all three print the same output. "vs O1" = insns(clang -O1) / insns(x).

| benchmark | clang -O1 | clang -O0 | llrv | -O0 vs O1 | llrv vs O1 |
|---|---|---|---|---|---|
| lua bintree | 789,943,181 | 1,255,315,750 | 11,536,272,143 | 62.9% | 6.8% |
| lua fib | 44,100,646 | 83,179,466 | 1,430,830,181 | 53.0% | 3.1% |
| lua mandel | 222,154,781 | 432,873,731 | 7,817,443,796 | 51.3% | 2.8% |
| lua sieve | 109,230,905 | 233,897,515 | 3,763,566,684 | 46.7% | 2.9% |
| lua strings | 143,737,129 | 209,759,732 | 1,166,868,843 | 68.5% | 12.3% |
| speedtest1 (size 1, main) | 147,217,739 | 255,921,543 | 2,296,026,735 | 57.5% | 6.4% |

- Geomean over the six: clang -O0 about 56%, llrv about 5% (the five Lua scripts alone: 55.9% and 4.6%).
- Why llrv is far below clang -O0 (which also keeps values in memory): the naive allocator gives every virtual register its own 8-byte slot, so big functions get huge frames. `luaV_execute` (where the Lua benchmarks spend their time) has a 68 KB frame; almost every stack access is beyond the 12-bit offset range and costs `lui`+`addi`+`add`+`ld/sd` (about 55k of its 84k instructions are that sequence). The linear-scan allocator removes this at the root (values in registers, few small spill slots); this table is its baseline.
- The earlier qemu wall-time ratios (2-6x) understated the gap: short runs are dominated by qemu start-up and translation.

## 2026-12-05: first linear-scan register allocator

- Allocator: `src/target/rv64/ra_linear.odin` (one interval per virtual register, no splitting; spill the interval that ends last; callee-saved registers for intervals that cross calls; a0-a7/fa0-fa7 not allocated; `-regalloc=naive` keeps the old one). Checked by `check_allocation` (debug builds) on all tests, Lua and SQLite, on clang's unoptimized IR and on `opt -passes=mem2reg` output.
- Instruction proxy (`insncount`, same method as the baseline entry; "vs O1" = insns(-O1) / insns(llrv)):

| benchmark | naive | linear, unoptimized IR | linear, LLVM mem2reg input |
|---|---|---|---|
| lua bintree | 6.8% | 28.6% | 11.8% |
| lua fib | 3.1% | 17.3% | 5.2% |
| lua mandel | 2.8% | 18.0% | 4.0% |
| lua sieve | 2.9% | 16.0% | 5.4% |
| lua strings | 12.3% | 38.1% | 26.2% |
| speedtest1 | 6.4% | 25.6% | 29.1% |
| geomean | about 5% | **22.7%** | 10.0% |

  (clang -O0: 56.2% geomean.)
- Why SSA input is worse for Lua: in `luaV_execute`, many values stay live across the VM loop; one interval per value without splitting spills them whole, every use reloads and every definition stores, and the frame grows to 9.9 KB, so about 3,100 accesses need the `lui`+`addi`+`add` sequence for large offsets (33k instructions vs 18k on unoptimized input). Next: spill cost (uses, loop depth) instead of "ends last", live-range splitting, spill slot sharing and hot slots near sp, allocating a0-a7/fa0-fa7.
- Compile time, `build/llrv sqlite3.ll -o x.o -time` (release, Apple M1 Pro, 3 runs): total 157-184 ms (naive: 141 ms); regalloc 72-74 ms (naive: 12 ms), frame 3.5 ms and emit 13 ms (naive: 16 and 45 ms; less code). Liveness uses per-block bitsets over all virtual registers, likely the main cost in `sqlite3VdbeExec`; profile before optimizing.
- Output: sqlite3 `.text` 1.8 MB (naive 7.5 MB; clang -O1 1.0 MB). Peak RSS 71 MB.

## 2026-12-06: register allocator round 2

- Same method as the previous entries (`insncount` proxy; "share of -O1" = insns(-O1) / insns(llrv); clang -O0 = 56.2% geomean). Each step measured on clang's unoptimized IR ("unopt") and on `opt -passes=mem2reg` output ("SSA"). All program tests pass on both inputs after every step, with the allocation checker on.

| step | unopt geomean | SSA geomean | SSA lua fib | SSA speedtest1 |
|---|---|---|---|---|
| first linear scan (Dec 5) | 22.7% | 10.0% | 5.2% | 29.1% |
| + a0-a7 / fa0-fa7 allocatable (fixed lifetimes), copy hints | 23.7% | 11.9% | 6.3% | 30.5% |
| + spill slot sharing, frame ordered by accesses (hot slots near sp) | 26.9% | 14.2% | 7.3% | 32.0% |
| + phi copies direct unless a swap needs a temporary (isel) | 26.9% | 16.3% | 8.5% | 33.1% |
| + spill cost (loop-weighted uses / length) instead of "ends last" | **27.3%** | **16.9%** | 8.8% | 33.9% |

- SSA input stays worse for Lua: in `luaV_execute`, after mem2reg, the dispatch loop's phis (417) are passed between the loop header and the merge block where all opcode handlers rejoin. A header phi and the merge phi it feeds could share a register (the copies would vanish), but with one interval per value both span the whole loop and interfere. Needs lifetime intervals with holes, splitting and copy coalescing (Wimmer and Franz). Spill heuristics alone move little.

## 2026-12-07: isel patterns

- Same method as the previous entries. All program tests pass on both inputs after each group, with the allocation checker on.

| step | unopt geomean | SSA geomean | SSA lua fib | SSA speedtest1 |
|---|---|---|---|---|
| allocator round 2 (Dec 6) | 27.3% | 16.9% | 8.8% | 33.9% |
| + zero register for zero constants, per-block constant/global address reuse, immediate forms (`addi`, `andi`, shifts, `slti[u]`, ...) | 29.5% | 17.7% | 9.0% | 37.1% |
| + stack slots and constant-offset GEPs used only as load/store addresses folded into the access; `icmp` used only by its block's branch fused into a compare-and-branch | **35.9%** | **18.6%** | 9.3% | 39.7% |

- Unoptimized input, per benchmark: bintree 44.5%, fib 26.3%, mandel 28.4%, sieve 25.1%, strings 60.0%, speedtest1 43.1%. Still below clang -O0 (56.2%).
- SSA input barely moves: the Lua benchmarks are dominated by the allocator problem in `luaV_execute` (previous entry), not by isel.
- sqlite3 `.text`: 1.8 MB -> 1.1 MB (clang -O1: 1.0 MB). Compile of `sqlite3.ll` (release, M1 Pro, 3 runs): total 141-156 ms; isel 13 -> 22 ms (use analysis, per-block constant cache), regalloc 72 -> 51 ms (fewer virtual registers).

## 2026-12-07: allocator round 3, switch lowering

- Same method. "LLVM backend" is a new `insncount` column (with `LLVM_PREPASS` set): the same prepass output llrv compiles, through `clang -O1 -Xclang -disable-llvm-passes`, i.e. LLVM's code generator without its IR pipeline. All tests pass on both inputs after each step, with the allocation checker on.

| step | unopt geomean | SSA geomean | SSA lua fib | SSA speedtest1 | SSA, share of LLVM backend |
|---|---|---|---|---|---|
| isel patterns (morning) | 35.9% | 18.6% | 9.3% | 39.7% | |
| + lifetime intervals with holes (active/inactive sets) | 36.1% | 30.9% | 17.9% | 48.8% | |
| + copy coalescing (disjoint ranges, hottest first) | 36.2% | 44.0% | 32.7% | 51.8% | 47.2% |
| + jump tables (>= 4 cases, density >= 10%) and binary-search switches | 52.5% | 71.5% | 68.3% | 70.7% | 76.7% |
| + loop depths from DFS back edges instead of layout order | 52.5% | 71.5% | 68.3% | 71.2% | 76.7% |

- LLVM backend alone on mem2reg input: 93.2% geomean of full clang -O1 (bintree 89.2%, fib 94.6%, mandel 102.0%, sieve 94.3%, strings 91.2%, speedtest1 88.7%). The middle-end is worth about 7 points in this proxy; the rest of llrv's gap is backend.
- Holes: in `luaV_execute` (SSA input) the dispatch loop's 417 phis (227 of them `double`) are each passed through every opcode handler; header and merge phi take turns being live, which only holes can express. Coalescing then removes the copies: the function went from 9,671 to 5,666 lines of assembly and from 2,014 to 234 stack accesses.
- Switches were a linear `li`+`beq` chain: Lua's 83-way opcode dispatch cost about 40 compares per bytecode. Jump table form as LLVM's: 8-byte absolute block addresses in `.rodata` (`R_RISCV_64` against the function symbol), `auipc`+`addi`, `ld`, `jr`.
- Compile time, `sqlite3.ll` (release, M1 Pro, 4 runs): total 156-185 ms unoptimized, 140-147 ms SSA input; regalloc about 64 ms on both. sqlite3 `.text` on SSA input: 928 KB (clang -O1: 1.0 MB, which also inlines).
- The DFS loop depths give no measurable gain; kept because the layout-order estimate counted every split edge and switch-tree block (placed after the IR blocks) as a loop.

## 2026-12-07: compile time, whole corpus (`make bench-compile`)

- Every corpus `.ll` to `.o`, minimum of 5 runs, Apple M1 Pro (not quiet; process start-up 24 ms for llrv, 40 ms for clang, subtracted per file in the net numbers). llrv has no middle-end passes: this is a backend-only compiler against LLVM's full pipeline.

| net of start-up | Lua (33 files) | SQLite (3 files) | sqlite3.ll |
|---|---|---|---|
| llrv | 249 ms | 253 ms | 175 ms |
| llrv, mem2reg input (opt not timed) | 143 ms | 207 ms | 148 ms |
| clang -O0 -c | 528 ms | 1,183 ms | 913 ms |
| clang -O1 -c | 1,372 ms | 6,289 ms | 5,249 ms |
| speedup vs clang -O1 | 5.5x | 24.8x | 30.0x |

- Wall time without subtracting start-up: Lua 1,042 vs 2,761 ms (2.7x); start-up dominates the small Lua files on this machine.
- llrv phases on sqlite3.ll: parse 49, isel 22, regalloc 68, frame 4, emit 8 ms. Peak memory: llrv 65 MB, clang -O1 360 MB.
- Budget left for the middle-end at 5x on sqlite3.ll: about 850 ms.

## 2026-12-07: qemu wall time (not a performance result)

- One ad hoc run, best of 5 inside one container, M1 Pro host: geomean share of clang -O1 speed: LLVM backend on mem2reg input 84.5%, clang -O0 73.6%, llrv unoptimized input 71.7%, llrv mem2reg input 60.0%. The order contradicts the instruction counts (mandel: llrv on mem2reg input executes 29% fewer instructions than on unoptimized input but takes 76% longer under qemu), so qemu weights instruction kinds very differently from a count. Not used for any decision; the board decides.

## 2026-12-07: backend gap, per-function profile

- New: `tools/insnprof` with a qemu block-count plugin (`tests/qemu/tbprof.c`): executed instructions per function for llrv and LLVM's backend on the same mem2reg input, ranked by difference.
- First profile: small constant-size `memcpy` was 39-42% of the gap on the Lua benchmarks (LLVM expands them inline; we called musl), the rest mostly inside `luaV_execute` / `sqlite3VdbeExec`. In the Lua dispatch, 18 instructions per bytecode against LLVM's 14.

| step (SSA input) | geomean | share of LLVM backend | lua fib | mandel | speedtest1 |
|---|---|---|---|---|---|
| allocator round 3 | 71.5% | 76.7% | 68.3% | 73.8% | 71.2% |
| + memcpy/memmove/memset of constant size inline (<= 8 accesses, width from `align`) | 77.9% | 83.6% | 79.8% | 76.3% | 72.3% |
| + branch through `icmp ne (ext i1 x), 0`; identity ops (`x >> 0`) as copies; copies between single-definition registers coalesced even where both are live | **79.8%** | **85.6%** | 83.7% | 79.4% | 72.5% |

- Unoptimized input: 52.5% -> 55.2% -> 55.3% geomean (speedtest1 56.7%).

| step (SSA input, continued) | geomean | share of LLVM backend | lua fib | mandel | speedtest1 |
|---|---|---|---|---|---|
| + `lbu`/`lhu`/`lwu` for loads used only by a zext; `(x >> c) & m` without the and when the shift leaves only bits of m | 83.3% | 89.3% | 86.3% | 84.4% | 76.9% |
| + extension elimination on MIR (`ext_elim.odin`: known zero/sign-extension per single-def register, ABI `signext`/`zeroext` facts, narrow stores read through extensions) | **84.1%** | **90.2%** | 87.3% | 84.4% | 78.8% |

- Unoptimized input after these: speedtest1 61.1% (from 56.7%).
- Extension elimination: static speedtest1 binary 229,428 -> about 226,000 instructions; excess extension instructions against LLVM's backend (andi 255, slli/srai/srli by 32/48/56) about 6,500 -> about 4,000. Cost 6 ms of 150 on sqlite3.ll (new `peephole` phase in `-time`); switch: `-no-ext-elim`.
| + rematerialization of spilled short `li` registers (alone: no change) and constant hoisting into loop preheaders (`hoist.odin`), hoisted constants restricted to registers that add no callee save | **84.6%** | **90.8%** | 86.4% | 88.5% | 78.1% |

- Hoisting is a mixed result: mandel +4.1, sieve +1.7, but bintree -0.3, fib -0.9, strings -0.8, speedtest1 -0.7 points. Two earlier variants were worse: all loop constants at function entry (geomean 83.8%; small looping functions such as `classend` paid callee-saved saves per call), and preheader placement where a constant only took a free register (83.8%; in `luaV_execute` none was free, so nothing changed). Cost on sqlite3.ll (SSA input): peephole 6 -> 14 ms, regalloc 65 -> 72 ms. Switch: `-no-hoist`.
- The allocation checker caught a miscompile during development: in SQLite's `quickscan` (irreducible CFG) the DFS treated an edge into a non-dominating block as a back edge, so a "preheader" did not dominate the loop. Loops whose reverse walk reaches the entry are now rejected. `loop_depths` has the same approximation but only for spill weights.

## 2026-12-08: branch cleanup

| step (SSA input, continued) | geomean | share of LLVM backend | lua fib | mandel | speedtest1 |
|---|---|---|---|---|---|
| + `mul` by a power of two as a shift; `slli (srli (slli x, a), b), c` folded to one `srli` when a >= b >= c (zext then scale) | 84.7% | 90.9% | 86.4% | 88.5% | 78.5% |
| + branch cleanup after frame lowering (`branch.odin`): branches, jumps and jump-table entries threaded through jump-only blocks; `b<cc> next; j far` inverted to `b<!cc> far` | **88.3%** | **94.8%** | 91.3% | 98.8% | 79.3% |

- The jump-only blocks are mostly phi-edge blocks whose moves the allocator coalesced away, so every dispatch in `luaV_execute` paid an extra `j`. mandel: `luaV_execute` is now 96.9% of LLVM's backend (99% of the remaining gap).
- Static speedtest1: `b<cc> next; j` pairs 1,709 -> 700 (LLVM's backend: 424).
- Cost on sqlite3.ll: about 1.4 ms (frame phase 2.4 -> 3.7 ms). Switch: `-no-branch`.
| + constant `br i1` as a jump in isel (mem2reg leaves `br i1 true` in `for (;;)`; we materialized `true`, hoisted it and spilled it); branch inversion and jump dropping past empty and jump-only blocks | 89.0% | 95.5% | 91.3% | 104.0% | 79.7% |
| + loop analysis ignores unreachable predecessors (blocks left behind by threading made the Lua dispatch loop lose its preheader); isel threading of phi-only switches (below) | **89.5%** | **96.0%** | 93.6% | 100.7% | 80.9% |

- Phi switch threading (`jump_after_copies` in isel): an edge into a block holding only phis and a `switch`/`br` on one of them, whose incoming value on the edge is a constant, jumps straight to the selected successor after its phi copies (the `cleanup.dest` pattern mem2reg leaves; LLVM's backend gets it from tail duplication). Ablation with `-no-thread`: 89.2% -> 89.5% geomean; speedtest1 +1.0, fib +2.3, bintree +0.8, strings +0.7, sieve +0.3, but mandel -3.3 (104.0% -> 100.7%), not yet explained. On by default for the net gain and speedtest1.
- mandel above 100%: llrv on the mem2reg input executes fewer instructions than clang -O1 (full IR pipeline). An instruction count, not a speed claim.
| + shrink-wrapping of early exits (`shrink.odin`): the entry block's test runs before the prologue when one successor only returns | **89.6%** | **96.1%** | 93.6% | 100.7% | 81.1% |

- Applies to 101 of 2,490 functions in sqlite3.ll. Small effect: bintree +0.3, speedtest1 +0.2 (strings -0.3 is within the run-to-run variation of that benchmark). Cost about 1 ms on sqlite3.ll. Switch: `-no-shrink`. LLVM's ShrinkWrap is more general (any region that needs no frame); this only covers the entry test.
| + tail duplication in branch cleanup: `j T` replaced by a copy of T when T is at most 2 instructions plus a jump or return (the latch `addi; j header` after every VDBE opcode case, small epilogues) | **90.8%** | **97.4%** | 95.0% | 103.2% | 81.6% |

- Every benchmark gains (bintree +0.5, fib +1.4, mandel +2.5, sieve +2.1, strings +0.8, speedtest1 +0.5). sqlite3 `.text` 908 -> 923 KB (+1.6%); frame phase about 4.2 -> 6.3 ms on sqlite3.ll. Switch: `-no-tail-dup`.
| + shrink-wrapping follows the early-return path through jumps and fallthroughs (up to 4 blocks, e.g. a store block falling into the shared epilogue) | **91.2%** | **97.8%** | 95.0% | 103.2% | 81.9% |

- 118 of 2,490 sqlite3.ll functions now wrapped (was 101). bintree +1.2 (`luaH_finishset`-style helpers), sieve +0.6, speedtest1 +0.3.

## 2026-12-08: where the rest of the speedtest1 gap is

- Executed instructions by mnemonic, llrv vs LLVM's backend (speedtest1, mem2reg input): the 13.7M gap is spread out. Largest items: sp reloads +3.1M (1.9M of it in `sqlite3VdbeExec`), `mv` +2.5M (spread over small B-tree functions), `li` +1.4M, then `slliw`/`addiw`/`mul`/`lw`/`ld` at +0.7 to +1.5M each. Jumps are even (4.3M vs 4.0M). Spill stores are fewer than LLVM's.
- Spill cost experiment (cost = loop-weighted uses / interval length today): / sqrt(length) 90.9%, unnormalized 87.4%, current 91.2%. Kept. The VDBE reloads need live-range splitting, not a different whole-interval choice.

## 2026-12-08: splitting coalesced groups (negative result, reverted)

- Diagnosis (luaV_execute, mandel): the hot spills are coalesced groups. Copy coalescing joins short hot FP temporaries (the operands of arithmetic opcodes, phis of `fld`/`fcvt`) with the long-lived double phis mem2reg makes from the function's local `lua_Number` variables. The merged interval crosses calls, may only take one of 12 callee-saved FP registers, and the other ~17 are spilled whole, hot parts included.
- Tried, all with tests passing (geomean, current 91.2%):
  - no coalescing between a call-crossing and a non-crossing register: 49.7% (every loop-carried phi keeps its copy);
  - splitting a group back into all its members when it would be spilled: 48.6% (members are still spilled, and every copy between them becomes a reload and a store; `lvm.o` +52%);
  - peeling off only dense members that do not cross a call, the rest staying one group: 76.9% (mandel 103% -> 68%). The 5 peeled members in `luaV_execute` sit in depth-4 blocks (weight 79,001); their copies back into the spilled group sit in the dispatch latch (weight 3,000) but run on every bytecode (5.4M times), while the members' own work runs only in the float opcodes;
  - also requiring the member's own work to outweigh its group copies: no change (same static weights).
- Conclusion: inside an interpreter loop every opcode body has the same loop depth, so loop-depth weights cannot separate hot from cold paths, and any splitting decision built on them is a guess. Splitting needs block frequency estimates first (branch probability heuristics in the style of Ball and Larus / LLVM's BranchProbabilityInfo, propagated to block frequencies). Reverted.

## 2026-12-08: dead phi webs (found by reading LLVM's pipeline)

- LLVM's `luaV_execute` (same mem2reg input) uses no callee-saved FP register and no FP stack slot. `llc -print-after-all`: after `detect-dead-lanes`, 149 FP phis are `dead ... = PHI undef ...`. The webs are mem2reg's phis for function-scope `lua_Number` locals: the value goes around the dispatch loop through phis, and its one real use (`fmul` in OP_MUL) is reached from the loop-carried value only over the dead edge of a `br i1 false`. SelectionDAG folds the branch and drops the edge, and the web dies.
- llrv folded the branch too (today) but kept the phi copies on the other edges, which kept each other live in a cycle; coalescing then joined the hot `fld`/`fcvt` temporaries into these webs, and the spills followed (see the splitting attempt above).
- Fix in isel (`analyze_uses`): a phi is live if a non-phi instruction uses it, or a live phi uses it over a taken edge (not the dead side of a constant branch); dead phis get no copies.

| step (SSA input) | geomean | share of LLVM backend | lua fib | mandel | speedtest1 |
|---|---|---|---|---|---|
| + dead phi webs not lowered | **91.8%** | **98.4%** | 95.0% | 107.5% | 81.9% |

- `lvm.o` text 26,350 -> 25,694 bytes. Other benchmarks unchanged. No switch of its own (it only removes copies whose values are never read).

## 2026-12-08: status report, llrv against clang -O0 / -O1 / -O2

Configuration: llrv at `c5a4256` plus the measurement tools of this entry; Homebrew clang/LLVM 23.1.4 for all baselines; corpus flags as in CLAUDE.md, section 3; musl 1.2.5 static, linked with ld.lld; qemu-riscv64 in the project's Docker image; host an Apple M1 Pro (unsuitable for thesis timing, see status.md). llrv runs on the LLVM-mem2reg input (`LLVM_PREPASS=mem2reg`) unless stated otherwise: llrv has no middle-end yet, and mem2reg is the one LLVM pass it borrows. "LLVM backend" is the same mem2reg input through clang -O1 with its IR passes disabled: the same starting point as llrv, LLVM's backend.

Commands: `LLVM_PREPASS=mem2reg make bench-insns` (instruction counts), `make bench-cycles` (cycle estimate), `make bench-compile` (compile time). All builds of every benchmark printed the same output.

### 1. Executed instructions (qemu, a proxy)

Speed relative to clang -O1 = insns(-O1) / insns(x).

| benchmark | clang -O0 | clang -O1 | clang -O2 | llrv | LLVM backend |
|---|---|---|---|---|---|
| lua bintree | 62.9% | 100% | 105.6% | 88.7% | 89.2% |
| lua fib | 53.0% | 100% | 111.4% | 95.0% | 94.6% |
| lua mandel | 51.3% | 100% | 105.8% | 107.5% | 102.0% |
| lua sieve | 46.7% | 100% | 104.4% | 89.8% | 94.3% |
| lua strings | 68.3% | 100% | 101.4% | 89.9% | 91.3% |
| speedtest1 | 57.5% | 100% | 102.9% | 81.9% | 88.6% |
| **geomean** | **56.2%** | 100% | **105.2%** | **91.8%** | **93.2%** |

llrv executes 98.4% as many instructions as LLVM's backend on the same input (geomean of insns(backend) / insns(llrv)).

### 2. Estimated cycles on the board's core (llvm-mca, a model)

New tool `tools/cycles` (`make bench-cycles`): every executed block (qemu block counts) timed by `llvm-mca -mcpu=spacemit-x60`, LLVM's scheduling model of the SpacemiT X60 core in the Orange Pi RV2's K1 SoC; cycles = sum of executions x cycles per block. Two ways per block: overlapped (steady state of the block repeated) and isolated (the block once from an empty pipeline). Not modelled: caches beyond L1 hits, branch prediction and its penalties, stalls across block boundaries, errors of the X60 model itself (built from C908 documentation, scalar only). llvm-mca does not model calls and assumes 100 cycles per call by default, which punished every build that inlines less (first run: llrv 70.9%, LLVM backend 75.2%); the tool sets 3 cycles. Sensitivity of the overlapped geomean to that choice, call latency 1 / 3 / 10: llrv 81.8 / 81.4 / 79.7%, LLVM backend 92.0 / 91.3 / 88.7%, clang -O2 104.5 / 104.4 / 104.1%. The conclusions below hold for all three.

Speed relative to clang -O1 = cycles(-O1) / cycles(x), overlapped blocks, call latency 3:

| benchmark | clang -O0 | clang -O1 | clang -O2 | llrv | LLVM backend |
|---|---|---|---|---|---|
| lua bintree | 43.6% | 100% | 106.0% | 81.4% | 88.8% |
| lua fib | 32.2% | 100% | 110.1% | 79.5% | 95.9% |
| lua mandel | 28.7% | 100% | 103.2% | 90.0% | 94.2% |
| lua sieve | 28.3% | 100% | 102.0% | 82.1% | 91.4% |
| lua strings | 48.3% | 100% | 100.8% | 83.7% | 89.8% |
| speedtest1 | 40.4% | 100% | 104.9% | 72.8% | 88.2% |
| **geomean** | **36.1%** | 100% | **104.4%** | **81.4%** | **91.3%** |

Isolated blocks give the same picture, slightly closer together: geomean -O0 39.9%, -O2 106.2%, llrv 85.5%, LLVM backend 90.6%.

Estimated IPC (overlapped): clang -O1 0.86-0.97, LLVM backend 0.86-0.95, llrv 0.73-0.89 (fib 0.73 against 0.89 for LLVM's backend on almost the same instruction count, 46.4M against 46.6M).

### 3. Compile time (wall, min of 5 runs; this Mac is noisy, indicative only)

| | Lua (33 files) | SQLite (3 files) | sqlite3.ll alone | peak RSS, sqlite3.ll |
|---|---|---|---|---|
| llrv, census input | 1,012 ms | 352 ms | 234 ms | 73 MB |
| llrv, mem2reg input | 901 ms | 297 ms | 196 ms | 65 MB |
| clang -O0 -c | 1,630 ms | 1,269 ms | 942 ms | 137 MB |
| clang -O1 -c | 2,477 ms | 6,363 ms | 5,282 ms | 352 MB |
| clang -O2 -c | 2,555 ms | 7,350 ms | 6,143 ms | 356 MB |

sqlite3.ll: llrv is 22.6x faster than clang -O1 and 26.2x faster than -O2 (wall, census input), 4.0x faster than -O0. Net of process start-up: 24.9x vs -O1. On Lua's small files the wall numbers are dominated by process start-up (about 24-35 ms per file on this Mac). llrv phases on sqlite3.ll (mem2reg input): parse 35, isel 21, peephole 14, regalloc 76, frame 7, emit 8 ms; total 165 ms.

### 4. Code size (.text, bytes)

| | sqlite3.o | Lua objects |
|---|---|---|
| clang -O0 | 1,172,858 | 304,371 |
| clang -O1 | 1,100,379 | 249,829 |
| clang -O2 | 1,074,149 | 246,471 |
| llrv | 924,882 | 250,938 |
| LLVM backend | 790,682 | 221,435 |

llrv and LLVM's backend do not inline, so they are smaller than -O1 on SQLite; llrv is 17% larger than LLVM's backend on SQLite (tail duplication, no machine CSE, more spill code).

### 5. Reading

- Against the goals: compile time, about 23x faster than clang -O1 on sqlite3.ll, is well past the 5x goal and the 10x stretch, with no middle-end yet. Code quality is at 91.8% of -O1 in instructions but an estimated 81% in cycles; the 80% goal holds in both, but the margin in cycles is small, and the board can move it either way.
- The instruction proxy overstates llrv: 91.8% -> 81.4%, while LLVM's backend loses less (93.2% -> 91.3%). llrv is at 98% of LLVM's backend in instructions but about 89% in cycles. The difference is in what the instructions cost, not how many there are:
  - division by constants: `sdiv exact` of a pointer difference by a power of two (`(p - q) / sizeof(T)`) becomes `li; div` in llrv (20 cycles on the X60 model), a shift in LLVM; bintree executes 1.8M `div` that -O1 does not have, fib 0.3M; division by other constants needs the multiply-high form;
  - multiplication by small constants: `li; mul` (6 cycles latency) where LLVM uses shifts and adds; it counted as a win in the instruction proxy;
  - instruction order: llrv does not schedule. On an in-order dual-issue core a load's result is ready 4 cycles later in the model, and LLVM's machine scheduler moves independent work into that gap. This contradicts CLAUDE.md, section 4.4 ("instruction scheduling: probably low value on an in-order board"): the estimate says in-order is where it matters most.
- clang -O2 over -O1: +5.2% in instructions, +4.4% in estimated cycles; so -O1 is a sensible baseline, and the -O2 column bounds what a better middle-end could still give.
- The middle-end (LLVM's full -O1 IR pipeline against its backend alone) is worth about 9 points in cycles (91.3% -> 100%) against 7 in instructions; inlining is part of it (llvm-mca's default 100-cycle calls made that look like 25 points).
- Caveat on all of section 2: a scheduling model of a core LLVM itself describes as approximate, no memory hierarchy, no branch penalties. It ranks the builds the same way under every setting tried, which is what it is used for here; absolute IPC values are not predictions.

## 2026-12-08: board is a VisionFive 2 (U74); U74 estimate; division and multiplication by constants

- Correction: the thesis board is a StarFive VisionFive 2 (JH7110, SiFive U74, in-order dual-issue), arriving Dec 17-23, not an Orange Pi RV2. The X60 estimate above describes a different core; `MCA_CPU=sifive-u74 make bench-cycles` matches the board. A Banana Pi BPI-F3 (SpacemiT K1, X60) is requested at Cloud-V (shared container, reference numbers only).
- The Lua benchmark scripts take an optional size argument now (`tools/board` uses larger sizes); the extra `tonumber(arg ...)` changes every build's counts by about 0.1%.
- Prediction for the U74, recorded before any U74 measurement (llrv at `ae672b9`, call latency 3), speed relative to clang -O1, overlapped / isolated geomean: clang -O0 39.5 / 48.1%, -O2 102.6 / 107.4%, llrv 77.7 / 85.3%, LLVM backend 89.0 / 90.9%. llrv per benchmark (overlapped): bintree 73.6, fib 59.4, mandel 99.6, sieve 82.5, strings 84.3, speedtest1 72.6%.
- New in isel (`select_const_divmul`, switch `-no-const-divmul`): udiv / urem / sdiv / srem by powers of two as shifts (`sdiv exact` as one `srai`; sdiv with the sign bias `srai 63; srli 64-c; add; srai c`), multiplication by (2^a +- 1) * 2^b as `slli; add/sub; slli`, also for GEP scales (struct sizes such as 24 or 40). New micro test `tests/ll/divconst.ll`: edge values at 32 and 64 bits, signed and unsigned.

| (mem2reg input) | insns geomean | X60 cycles | U74 cycles | U74 fib | U74 bintree | U74 speedtest1 |
|---|---|---|---|---|---|---|
| before | 91.8% | 81.4% | 77.7% | 59.4% | 73.6% | 72.6% |
| + division / multiplication by constants | 91.7% | **83.5%** | **85.7%** | 86.5% | 84.5% | 74.3% |

- As expected, the instruction proxy loses slightly (a shift sequence is more instructions than one `div`) while both cycle estimates gain; the U74 model's `div` is slower than the X60's, hence the larger U74 effect. Division by other constants (multiply-high) is not done yet.
| + division by any other constant with multiply-high (Granlund-Montgomery magic numbers: `mulhu` / `mulh`, shift, sign fix; 32-bit values through the 64-bit high multiply on x << 32; the 64-bit unsigned add-and-shift fallback), negative divisors, `sdiv exact` by 2^c * odd as `srai c` plus a multiply by the odd factor's inverse mod 2^64 | 91.7% | 83.5% | **85.9%** | 86.3% | 84.5% | 75.8% |

- Model latencies (dependent chain): U74 `div` 66 cycles, `mulhu` 3; X60 `div` 20, `mulhu` 6. So the multiply-high form helps on the U74 (speedtest1 +1.5: `sqlite3Int64ToText` divides by 10 per digit) and changes nothing measurable on the X60. `tests/ll/divconst.ll` now also covers divisors from 3 to the maximum at both widths, negative divisors and 256 pseudo-random inputs; no `div` or `rem` is left in it.
- Speedtest1, U74 cycles, per function against LLVM's backend (before this step): `sqlite3VdbeExec` 31% of the gap (CPI 1.02 against 0.87), `sqlite3Int64ToText` 6.7% (CPI 7.98 against 0.72), `btreeHeapPull` 4.4%, `patternCompare` 3.8%, `sqlite3FpDecode` 3.1%.
| + list scheduling within blocks after allocation (`sched.odin`, switch `-no-sched`): register and memory dependencies, barriers at calls and branches, longest-latency-path priority, single-issue in-order latencies (load 3, mul 3, divide 34, FP add/mul 5, FP divide 30) | 91.7% | **86.6%** | **88.1%** | 87.9% | 85.3% | 77.6% |

- Instruction counts are unchanged (scheduling only reorders). U74 per benchmark: bintree 85.3, fib 87.9, mandel 104.2, sieve 85.9, strings 89.4, speedtest1 77.6%; LLVM's backend on the same input 89.0% geomean. X60: 86.6% (from 83.5%; fib 90.1, speedtest1 78.2%).
- Caveat: the latency table is close to LLVM's U74 model, the one the estimate uses, so part of the U74 gain may be fitting the model. The X60 model, which the table does not follow, gains as much (+3.1 points), which suggests the effect is not only that. The board decides.
- Cost on sqlite3.ll: about 11 ms (frame phase 6.4 -> 17 ms of about 175 ms total); 115k instructions in 18k regions, the largest 448. Reusing buffers across regions did not change it.

## 2026-12-17: cost of the SSA checks in the verifier

Configuration: llrv release build at the dominance-check commit vs the commit before it, `census/work/out/sqlite/ll/sqlite3.ll`, `llrv x.ll --verify -time`, min of 5 runs, "verify" phase only; Apple M1 Pro (noisy, indicative only).

| | verify phase |
|---|---|
| before (structural and type checks) | 4.8 ms |
| after (plus CFG, dominator tree, dominance of every use, phi edges) | 12.5 ms |
| after, LLVM-mem2reg input (`build/m2r/sqlite3.ll`) | 12.5 ms (3.9 before) |

The verifier is on by default only in debug builds, and off in timing runs. With `-verify-each` it runs after every pass, so a long pipeline in a debug build pays this per pass. All 36 corpus files and their LLVM-mem2reg versions pass the new checks; `make test` and `make test-ll test-lua test-sqlite LLVM_PREPASS=mem2reg` pass.

## 2026-12-17: P550 prediction, recorded before the first Megrez run

Cloud-V assigned a Milk-V Megrez (ESWIN EIC7700X, SiFive P550, out-of-order) instead of the requested Banana Pi BPI-F3; it replaces the planned Milk-V Pioneer as the out-of-order reference (shared and virtualized: reference numbers only). Before running anything on it: `LLVM_PREPASS=mem2reg make bench-insns` (llrv at `fa76f86`, all program tests pass), then `MCA_CPU=sifive-p550 make bench-cycles` (call latency 3). Instruction counts are unchanged from 2026-12-08 (llrv 91.8%, LLVM backend 93.3% of -O1).

Speed relative to clang -O1, estimated cycles on the P550 model, overlapped / isolated geomean: clang -O0 60.0 / 51.4%, clang -O2 101.4 / 107.9%, **llrv 90.8 / 93.0%**, LLVM backend 92.1 / 89.8%. llrv per benchmark (overlapped): bintree 90.4, fib 95.0, mandel 98.3, sieve 83.7, strings 97.1, speedtest1 81.8%.

Reading: the model expects an out-of-order core to hide most of what separates llrv from LLVM's backend on the in-order U74 (88.1% vs 89.0% there); estimated IPC is about 1.8-2.1 for every build. llvm-mca models no caches, branch prediction or memory-level parallelism, which matter more on an out-of-order core.

## 2026-12-17: first hardware numbers, Milk-V Megrez (SiFive P550)

Configuration: the builds of the prediction entry above (llrv on LLVM-mem2reg input), copied to Cloud-V environment cv-1fb8b9c4: Milk-V Megrez, ESWIN EIC7700X (`uarch eswin,eic770x`, `isa rv64imafdch_zba_zbb`), Linux 6.6.77, all cores fixed at 1.4 GHz (`performance` governor), container with a 2-CPU quota on 4 cores, shared with other users. `BOARD=cv-1fb8b9c4 make bench-board`: 5 interleaved runs per build, pinned to core 1, wall time measured on the board, outputs of every build checked against clang -O1's. Board sizes (fib 30, mandel 400, sieve 2,000,000, strings 200,000, bintree 14, speedtest1 --size 10 --memdb --testset main).

Fix needed first: `tools/board` had never run on hardware and failed every benchmark: the last build's output kept the ssh text's final newline, so it never matched clang -O1's. Outputs are now compared without trailing blank lines.

Speed relative to clang -O1 = time(-O1) / time(x), from the minima (ms min / median in the log, `build/board_megrez.log`):

| benchmark | clang -O0 | clang -O1 | clang -O2 | llrv | LLVM backend | llrv, P550 model |
|---|---|---|---|---|---|---|
| lua bintree | 60.8% | 100% (1972 ms) | 103.6% | 87.8% | 88.9% | 90.4% |
| lua fib | 43.2% | 100% (434 ms) | 101.7% | 94.4% | 95.0% | 95.0% |
| lua mandel | 46.1% | 100% (1438 ms) | 106.4% | 106.8% | 102.1% | 98.3% |
| lua sieve | 43.1% | 100% (774 ms) | 100.7% | 97.2% | 98.0% | 83.7% |
| lua strings | 59.1% | 100% (820 ms) | 97.4% | 79.5% | 84.5% | 97.1% |
| speedtest1 | 52.9% | 100% (1146 ms) | 102.3% | 77.3% | 80.2% | 81.8% |
| **geomean** | **50.4%** | 100% | **102.0%** | **89.9%** | **91.2%** | 90.8% |

- Noise: min and median within 0.5% for every build and benchmark, although the load average was 0.6-1.5 (other users on the board's other cores). Reference numbers, not thesis-grade timing, but stable.
- Against the goal: llrv at 89.9% of clang -O1 on an out-of-order core, LLVM's backend on the same input at 91.2%; llrv is at 98.6% of LLVM's backend. This still borrows LLVM's mem2reg.
- The prediction held at the geomean (90.8% predicted, 89.9% measured; LLVM backend 92.1 / 91.2%) but not per benchmark: strings measured 79.5% against 97.1% predicted, sieve 97.2% against 83.7%, mandel 106.8% against 98.3%. llvm-mca sees no caches, branch prediction or allocator behaviour; strings is allocation- and memory-heavy, which fits. Strings and speedtest1 are where llrv now loses most, and both lose against LLVM's backend too (84.5%, 80.2%), so part of that gap is the missing middle-end.
- -O2 is 2% faster than -O1 here, -O0 runs at half the speed.

## 2026-12-18: copy propagation (B1), boolean branch folding (B2), and placement noise on the P550

Configuration as in the Megrez entry above (llrv on LLVM-mem2reg input, Homebrew clang 23.1.7 for the baselines and `opt`, see the note below; `LLVM_PREPASS=mem2reg make bench-insns`, then `BOARD=cv-1fb8b9c4 make bench-board`, 5 interleaved runs, minima).

- B1 `copyprop.odin` (`8d531ae`): deletes `mv d, s` when d already holds s's value (block-local, after allocation). Lua objects: 10318 -> 9816 `mv` (LLVM's backend: 8059).
- B2 (`bd239eb`): branch conditions peel `icmp eq/ne (ext i1), 0` and `xor i1 true` down to the compare; `!(a < b)` as a value is the inverse compare. `snez/li 1/xor` sequences in Lua: 33 -> 2.
- Dropped: zero-extending byte loads. Only 3 of 185 `zext.b` in Lua are fed by a load; the rest extract bitfields, as in LLVM (`zext.b` is how llvm-objdump prints `andi 255`). `lb` against LLVM's `lbu` follows from llrv's sign-extended narrow values and costs the same.

Speed relative to clang -O1:

| | insns geomean | Megrez geomean | fib | mandel | strings | speedtest1 |
|---|---|---|---|---|---|---|
| before (2026-12-17) | 91.8% | 89.9% | 94.4% | 106.8% | 79.5% | 77.3% |
| + B1 copy propagation | 91.9% | 88.7% | 92.8% | 103.0% | 77.5% | 76.8% |
| + B2 boolean folding | 92.4% | 90.2% | 94.5% | 106.6% | 80.7% | 76.7% |

The baselines' times did not move between runs (clang -O1 fib 434 ms each time; min and median within 0.5%). Yet B1, which only deletes instructions, measured 1-4% slower on fib, mandel and strings, and B2 brought fib and mandel back to where they were although B2 does not touch fib's hot path. Most likely code placement: every deletion shifts the code after it, changing the alignment of hot loops and branch targets (Mytkowicz et al., ASPLOS 2009). On this core, placement alone appears to move single benchmarks by up to about 4%, more than either change is worth, so per-change board deltas are not meaningful until the measurement samples several placements. The instruction counts are not affected by placement.

Note on the toolchain: Homebrew upgraded LLVM from the pinned 23.1.4 to 23.1.7 on 2026-12-15; the 23.1.4 install no longer runs (missing z3 library). All baselines from 2026-12-17 on are 23.1.7. clang -O1 executes exactly the same number of instructions as with 23.1.4 on every benchmark (e.g. bintree 788,791,906 on 2026-12-08 and 2026-12-17), so the generated code looks unchanged.

## 2026-12-18: placement samples; block layout; copy propagation re-measured

Method: `LLVM_PREPASS=mem2reg BOARD=cv-1fb8b9c4 BOARD_SEEDS="1 2 3 4" make bench-board` (new, `a31e6c7`): besides the usual builds, llrv's Lua and speedtest1 are rebuilt with `-pad-seed=1..4` (0-15 nops before each function, from a hash of seed and name: the same code at other addresses), and llrv's speed relative to clang -O1 is reported over the 5 placements as min / median / max. 5 interleaved runs per build; clang -O1 times identical across all runs below (fib 433-434 ms, speedtest1 1146-1148 ms). Medians are the numbers to quote; a difference inside the ranges is not a result.

Placement alone, current code before block layout (`cf30e84`): bintree 87.5 / 88.2 / 89.2, fib 92.9 / 93.8 / 94.5, mandel 103.0 / 106.6 / 107.7, sieve 97.3 / 97.5 / 98.0, strings 80.8 / 81.4 / 81.7, speedtest1 75.6 / 76.3 / 76.9, **geomean 89.7 / 90.0 / 90.2%**. Single benchmarks move by up to 4.8 points (mandel), the geomean by 0.5.

Block layout (`6371794`, `layout.odin`): static jumps in Lua 3108 -> 2919 (LLVM's backend 1544; most of the rest are jumps to a shared return block, which LLVM duplicates into its predecessors). Executed instructions 92.4% -> 93.4% of -O1 (llrv now executes 0.1% fewer instructions than LLVM's backend on the same input). Board, median (range) over 5 placements:

| | before | block layout | block layout, without copy propagation |
|---|---|---|---|
| lua bintree | 88.2 (87.5-89.2) | 89.2 (88.7-89.8) | 89.9 (88.8-90.1) |
| lua fib | 93.8 (92.9-94.5) | 95.3 (93.2-95.7) | 95.2 (94.3-95.7) |
| lua mandel | 106.6 (103.0-107.7) | 111.6 (108.7-112.3) | 111.9 (110.9-112.7) |
| lua sieve | 97.5 (97.3-98.0) | 97.3 (97.0-97.7) | 97.3 (96.9-97.5) |
| lua strings | 81.4 (80.8-81.7) | 81.0 (79.6-82.8) | 83.3 (81.2-84.2) |
| speedtest1 | 76.3 (75.6-76.9) | 77.2 (76.4-78.5) | 77.4 (76.9-78.1) |
| **geomean** | **90.0 (89.7-90.2)** | **91.5 (90.2-91.6)** | **91.9 (91.2-92.1)** |

- Block layout: +1.5 points in the geomean median; mandel's ranges do not overlap (+5), bintree, fib and speedtest1 gain about 1 point each, sieve and strings do not change. A measured benefit.
- Copy propagation (B1, `-no-copyprop` for the last column): 0.2 points fewer executed instructions (93.2% without it), but no benefit on the P550; the medians are better without it (geomean +0.4, strings +2.3), inside overlapping ranges. Caveat: padding moves whole functions; deleting instructions also moves loops inside a function, which the samples do not randomize. Open: measure on the in-order U74, where fewer instructions should count more.

## 2026-12-18: return duplication

`retdup.odin` (`58988bd`, switch `-no-retdup`): before frame lowering, a block ending in `j R`, where R is a return block of at most 4 plain instructions, gets a copy of R; frame lowering then gives every copy its own epilogue. Same method as the block-layout entry above (5 placements, medians, clang -O1 times unchanged: fib 434 ms, speedtest1 1148 ms).

- Static, Lua: jumps 2919 -> 2535, `ret` 1271 -> 1640, instructions 54,983 -> 56,335 (+2.5%). sqlite3.o `.text` 921,850 -> 936,678 bytes (+1.6%). Compile time unchanged within noise (sqlite3.ll about 209 ms total).
- Correction of the motivation: LLVM's backend has 1191 `ret` in Lua, fewer than llrv even without this pass; its fewer jumps (1544) do not come from duplicating returns but from elsewhere (branch folding, general tail duplication), still to be found.
- Executed instructions: 93.4% of -O1 before and after (bintree 89.7 -> 89.9, strings 91.1 -> 91.4, speedtest1 81.6 -> 81.7).

| Megrez, median (range) | block layout | + return duplication |
|---|---|---|
| lua bintree | 89.2 (88.7-89.8) | 89.5 (89.5-90.1) |
| lua fib | 95.3 (93.2-95.7) | 95.5 (94.1-95.9) |
| lua mandel | 111.6 (108.7-112.3) | 112.5 (109.4-113.2) |
| lua sieve | 97.3 (97.0-97.7) | 97.5 (97.3-97.6) |
| lua strings | 81.0 (79.6-82.8) | 82.0 (81.9-83.6) |
| speedtest1 | 77.2 (76.4-78.5) | 77.7 (77.5-78.0) |
| **geomean** | **91.5 (90.2-91.6)** | **91.9 (91.0-92.1)** |

Reading: +0.4 points in the geomean median, inside the overlapping ranges, but all six medians move the same way (if the pass changed nothing, that happens by chance with probability 1/64, assuming independent benchmarks). A small benefit, likely real, not large enough to quote on its own; the cost is 1.6-2.5% code size.

## 2026-12-18: llrv's own mem2reg against LLVM's

`src/opt/mem2reg.odin` (`0a37abf`), Braun et al. as decided on 2026-12-15; the decision's check:

- Promotion: the same allocas as LLVM's mem2reg on all 36 corpus files (1555 left in both).
- Phis: 15,465 against LLVM's 15,462. The 4 extra (2 functions) are loop-carried phis LLVM does not need because it turns `llvm.lifetime.start` into a store of undef (`removeIntrinsicUsers`), which kills the value at the top of each iteration; llrv drops lifetime markers at parse. One phi in sqlite3 LLVM keeps is removed (a dead phi cycle).
- Correctness: `make test LLRV_FLAGS=-passes=mem2reg` passes on the raw census input (verifier after the pass, Lua scripts, `speedtest1 --verify` with clang -O1's hash).
- Code quality: `LLRV_FLAGS=-passes=mem2reg make bench-insns` gives the same speed relative to clang -O1 as `LLVM_PREPASS=mem2reg` on every benchmark (geomean 93.4%; bintree 89.9, fib 97.2, mandel 111.5, sieve 91.5, strings 91.4, speedtest1 81.7%). The decision's quality condition (within about 1 point) holds.
- Compile time, sqlite3.ll (release, min of 5, this Mac): the pass takes 69 ms; LLVM's PromotePass 47-51 ms wall (`opt -passes=mem2reg -time-passes`). So far the expected speed advantage does not hold. The pass creates 90,041 phis to keep 9,153 (80,888 removed as trivial): every read through a join block gets a phi first. Next step: create a phi only when the predecessors disagree or the lookup comes back to the block (a marker during the predecessor lookup), which keeps the algorithm and removes most of that work.

Bugs found while comparing with LLVM, all fixed before the commit: user lists of phis were lost (`&map[key]` on a missing key does not insert in Odin), replaced phis did not pass their users on to the replacement (Braun's replaceBy), and `phi(x, undef)` was not folded as LLVM folds it.

## 2026-12-18: mem2reg compile time

Profile of the first version on sqlite3.ll (temporary phase timers): 34 of 57 ms in the construction loop, which made about 830,000 hash-map operations (380k writes, 449k reads of the current value of a variable in a block); 7 ms in dead-phi removal, also map lookups. Creating 80,888 trivial phis was not the main cost: reading the predecessors before creating a phi (a pending marker catches a lookup that comes back to the block) cut them to 12,691 and changed the time by nothing.

Fix (`mem2reg.odin`, after `e13afdb`): the current values in a dense block x variable array (used up to 4M entries, else the map), phi bookkeeping in arrays indexed by instruction. Output byte-identical on all 36 corpus files (15,465 phis); `make test LLRV_FLAGS=-passes=mem2reg` passes.

| sqlite3.ll, release, min of 5, this Mac | mem2reg |
|---|---|
| first version | 69 ms |
| dense table, phis only where needed | **30 ms** |
| LLVM's PromotePass (`opt -passes=mem2reg -time-passes`, wall) | 47-51 ms |

So the speed expectation of the 2026-12-15 decision holds after all, but only once the bookkeeping is arrays: the algorithm alone did not give it. (Different programs and measurement points, both on this noisy Mac: indicative, to be repeated on the Linux PC.)

## 2026-12-18: benchmark report (`make report`), commit a845e98

Generated by `make report` (tools/report). Speed relative to clang -O1 = value(clang -O1) / value(x) for times, instructions and cycles: 100% means as fast as -O1, higher is faster. Geomeans over the benchmarks.

### Configuration

- host: Darwin 25.6.0 arm64, Apple M1 Pro
- compiler: Homebrew clang version 23.1.7
- llrv: a845e98, presets: fast = mem2reg; default = fast
- corpus: census `.ll` (clang -O1 -Xclang -disable-llvm-passes), flags as CLAUDE.md, section 3; musl static, ld.lld
- builds:
  - clang -O0: `clang -O0 -c` on the census .ll
  - clang -O1: `clang -O1 -c` on the census .ll: the baseline (100%)
  - clang -O2: `clang -O2 -c` on the census .ll
  - LLVM backend: `opt -passes=mem2reg`, then `clang -O1 -Xclang -disable-llvm-passes -c`: LLVM's code generator on the input llrv's backend gets
  - llrv: `llrv x.ll -o x.o` (default preset)
- results:
  - compile time (`compile.tsv`): 2026-12-18 10:04 UTC, measured at b7e2b82 (no change under src/ since)
  - executed instructions (qemu) (`insncount.tsv`): 2026-12-18 10:03 UTC, measured at b7e2b82 (no change under src/ since)
  - cycle estimate, SiFive U74 (VisionFive 2, in-order) (`cycles_sifive-u74.tsv`): 2026-12-18 10:08 UTC, measured at b7e2b82 (no change under src/ since)
  - cycle estimate, SiFive P550 (Megrez, out-of-order) (`cycles_sifive-p550.tsv`): 2026-12-18 10:10 UTC, measured at b7e2b82 (no change under src/ since)
  - wall time on a board (`board.tsv`): 2026-12-18 10:12 UTC, measured at b7e2b82 (no change under src/ since)

### Summary against the goals

| quantity | llrv | goal | kind |
|---|---|---|---|
| compile time, sqlite3.ll | 17.7x faster than clang -O1 (19.8x net of start-up) | at least 5x (stretch 10x) | measured (wall, min of runs) |
| compile time, SQLite (3 files) total | 14.0x | at least 5x | measured |
| compile time, Lua (33 small files) total | 1.8x wall, 6.0x net of start-up | at least 5x | measured; wall dominated by process start-up |
| code quality, executed instructions | 93.5% | 80% of -O1 (stretch 90%) | proxy (qemu) |
| code quality, sifive-u74 | 87.4% | 80% | estimate (llvm-mca) |
| code quality, sifive-p550 | 92.0% | 80% | estimate (llvm-mca) |
| code quality, board (cv-1fb8b9c4) | 91.7% median over 5 placements (91.2% to 91.9%) | 80% | measured (wall, min of runs) |

### Compile time

Wall time in ms, minimum of 5 runs per file, summed per program. "x faster" = time(clang -O1) / time(build). Net = minus each binary's start-up time per file.

| build | Lua (33 files) | x faster | SQLite (3 files) | x faster | sqlite3.ll | x faster | sqlite3.ll net | x faster | start-up | peak MB |
|---|---|---|---|---|---|---|---|---|---|---|
| clang -O0 | 1593 | 1.5x | 1281 | 4.9x | 945 | 5.6x | 912 | 5.7x | 33.8 | 138 |
| clang -O1 | 2387 | 1.0x | 6340 | 1.0x | 5260 | 1.0x | 5226 | 1.0x | 33.8 | 354 |
| clang -O2 | 2520 | 0.9x | 7592 | 0.8x | 6395 | 0.8x | 6362 | 0.8x | 33.2 | 352 |
| LLVM backend | 2614 | 0.9x | 3062 | 2.1x | 2301 | 2.3x | 2252 | 2.3x | 49.3 | 261 |
| llrv | 1348 | 1.8x | 454 | 14.0x | 298 | 17.7x | 264 | 19.8x | 34.4 | 117 |
| llrv (no passes) | 1320 | 1.8x | 388 | 16.3x | 250 | 21.1x | 214 | 24.5x | 36.0 | 74 |

llrv phases on sqlite3.ll (`-time`, best run; ms):

| phase | llrv | llrv (no passes) |
|---|---|---|
| read | 2.4 | 2.7 |
| parse | 50.0 | 51.6 |
| passes | 30.7 |  |
| mem2reg | 30.6 |  |
| codegen | 149.0 | 159.3 |
| data | 0.5 | 0.6 |
| isel | 23.4 | 27.5 |
| peephole | 14.4 | 17.6 |
| regalloc | 79.2 | 78.3 |
| frame | 23.2 | 27.1 |
| emit | 7.9 | 7.8 |
| elf | 0.3 | 0.3 |
| write | 2.2 | 2.5 |
| total | 234.7 | 216.5 |

### Executed instructions (qemu, a proxy)

Speed relative to clang -O1 = instructions(-O1) / instructions(build). Counts ignore latencies, caches and branch prediction.

| benchmark | clang -O0 | clang -O1 | clang -O2 | LLVM backend | llrv | llrv / LLVM backend |
|---|---|---|---|---|---|---|
| lua bintree | 63.0% | 100.0% | 105.6% | 89.4% | 89.9% | 100.5% |
| lua fib | 53.0% | 100.0% | 111.4% | 94.6% | 97.2% | 102.8% |
| lua mandel | 51.3% | 100.0% | 105.8% | 102.0% | 111.5% | 109.3% |
| lua sieve | 46.7% | 100.0% | 104.4% | 94.3% | 91.5% | 97.1% |
| lua strings | 68.4% | 100.0% | 101.5% | 91.4% | 91.5% | 100.0% |
| speedtest1 | 57.5% | 100.0% | 102.9% | 88.6% | 81.7% | 92.2% |
| **geomean** | **56.2%** | **100.0%** | **105.2%** | **93.3%** | **93.5%** | **100.2%** |

### Cycle estimate, sifive-u74 (llvm-mca, an estimate)

Every executed block (qemu block counts) timed by llvm-mca; call latency 3 cycles. Overlapped = steady state of the block repeated; isolated = from an empty pipeline. No caches, branch prediction or memory-level parallelism.

| benchmark | clang -O0 | clang -O1 | clang -O2 | LLVM backend | llrv | llrv / LLVM backend |
|---|---|---|---|---|---|---|
| lua bintree | 47.0% | 100.0% | 104.3% | 86.5% | 86.4% | 99.9% |
| lua fib | 34.9% | 100.0% | 106.8% | 87.5% | 89.9% | 102.7% |
| lua mandel | 32.9% | 100.0% | 100.3% | 92.7% | 97.0% | 104.7% |
| lua sieve | 29.8% | 100.0% | 99.8% | 88.3% | 84.1% | 95.2% |
| lua strings | 54.4% | 100.0% | 100.5% | 90.2% | 90.3% | 100.0% |
| speedtest1 | 43.3% | 100.0% | 104.3% | 88.8% | 78.0% | 87.9% |
| **geomean** | **39.5%** | **100.0%** | **102.6%** | **89.0%** | **87.4%** | **98.2%** |

Isolated blocks, geomean: clang -O0 48.1%, clang -O1 100.0%, clang -O2 107.3%, LLVM backend 90.9%, llrv 94.6%.

### Cycle estimate, sifive-p550 (llvm-mca, an estimate)

Every executed block (qemu block counts) timed by llvm-mca; call latency 3 cycles. Overlapped = steady state of the block repeated; isolated = from an empty pipeline. No caches, branch prediction or memory-level parallelism.

| benchmark | clang -O0 | clang -O1 | clang -O2 | LLVM backend | llrv | llrv / LLVM backend |
|---|---|---|---|---|---|---|
| lua bintree | 68.5% | 100.0% | 102.3% | 91.1% | 91.5% | 100.4% |
| lua fib | 59.3% | 100.0% | 103.4% | 94.0% | 96.0% | 102.1% |
| lua mandel | 61.6% | 100.0% | 106.7% | 100.3% | 101.4% | 101.1% |
| lua sieve | 44.8% | 100.0% | 93.2% | 90.3% | 84.3% | 93.4% |
| lua strings | 73.5% | 100.0% | 101.3% | 93.6% | 98.3% | 104.9% |
| speedtest1 | 56.9% | 100.0% | 102.3% | 84.5% | 82.0% | 97.0% |
| **geomean** | **60.1%** | **100.0%** | **101.4%** | **92.2%** | **92.0%** | **99.7%** |

Isolated blocks, geomean: clang -O0 51.5%, clang -O1 100.0%, clang -O2 107.9%, LLVM backend 89.9%, llrv 96.4%.

### Wall time on a board (measured)

Board: cv-1fb8b9c4. 5 interleaved runs per build, pinned to one core; speed from the minima.

| benchmark | clang -O0 | clang -O1 | clang -O2 | LLVM backend | llrv | llrv / LLVM backend |
|---|---|---|---|---|---|---|
| lua bintree | 60.8% | 100.0% | 103.4% | 88.8% | 89.6% | 100.8% |
| lua fib | 43.3% | 100.0% | 101.8% | 95.0% | 94.6% | 99.5% |
| lua mandel | 46.2% | 100.0% | 106.4% | 102.1% | 111.0% | 108.7% |
| lua sieve | 43.2% | 100.0% | 100.6% | 98.0% | 96.7% | 98.7% |
| lua strings | 59.0% | 100.0% | 97.2% | 84.2% | 81.1% | 96.4% |
| speedtest1 | 52.9% | 100.0% | 102.3% | 80.3% | 78.0% | 97.2% |
| **geomean** | **50.4%** | **100.0%** | **101.9%** | **91.1%** | **91.2%** | **100.1%** |

llrv over code placements (`-pad-seed` 1 2 3 4, plus the unpadded build): speed relative to clang -O1, min / median / max. Differences inside these ranges are placement noise.

| benchmark | min | median | max | spread (points) |
|---|---|---|---|---|
| lua bintree | 89.3% | 89.6% | 89.7% | 0.4 |
| lua fib | 94.4% | 95.4% | 95.8% | 1.3 |
| lua mandel | 111.0% | 112.3% | 113.0% | 1.9 |
| lua sieve | 96.7% | 97.5% | 97.6% | 0.9 |
| lua strings | 81.1% | 82.1% | 83.2% | 2.1 |
| speedtest1 | 77.2% | 77.4% | 78.0% | 0.9 |
| geomean | 91.2% | 91.7% | 91.9% | 0.7 |

Load average around each benchmark (other users of a shared board show up here): lua bintree 0.45 -> 1.23; lua fib 1.13 -> 1.61; lua mandel 1.56 -> 1.69; lua sieve 1.55 -> 1.24; lua strings 1.22 -> 1.23; speedtest1 1.13 -> 1.63.

### Code size (.text of the program's own objects, bytes)

| build | Lua | of -O1 | SQLite | of -O1 |
|---|---|---|---|---|
| clang -O0 | 279680 | 125.2% | 1133780 | 108.0% |
| clang -O1 | 223324 | 100.0% | 1049888 | 100.0% |
| clang -O2 | 219808 | 98.4% | 1024208 | 97.6% |
| LLVM backend | 194696 | 87.2% | 741188 | 70.6% |
| llrv | 225344 | 100.9% | 894524 | 85.2% |

### Correctness

`make report` runs `make test` first (unit tests, encoder and ELF checks, the program tests against clang -O1 with and without passes, SQLite `speedtest1 --verify`). The benchmarks that run the programs compare every build's output with clang -O1's before counting it (the cycle estimates use the instruction-count runs):
- executed instructions (qemu): all builds printed the same output
- wall time on a board: all builds printed the same output

### Caveats

- Compile times come from macOS on Apple M1 Pro: process start-up is slow and noisy here; thesis compile-time numbers come from the Linux PC.
- Executed instructions are a proxy: a load counts like an add.
- Cycle estimates are llvm-mca models: no caches, branch prediction or memory-level parallelism; they rank builds, absolute IPC is not a prediction.
- The board numbers are from one board; a shared or virtualized board gives reference numbers only. Without placement samples, single-benchmark differences of a few percent can be code placement alone (docs/measurements.md, 2026-12-18).


## 2026-12-18: pass study (tools/ablate)

Method: `make ablate` (`305012e`, rerun for module-level passes and the TBAA and inlining variants at `cfede6c`): each census .ll through `opt -passes=<pipeline>`, then LLVM's backend (clang -O1 without IR passes; always, so every pipeline is comparable) and llrv (`-passes=`, when it accepts opt's output); Lua and speedtest1 run under qemu, executed instructions (a proxy), outputs checked against clang -O1. "Gain" = points of the geomean speed relative to clang -O1 over the pipeline's base (mem2reg, or the cleanup base `mem2reg,instcombine,simplifycfg`), within one backend. LLVM 23.1.7.

| pass (added to mem2reg) | gain, LLVM backend | gain, llrv | | pass (on the cleanup base) | gain, LLVM backend |
|---|---|---|---|---|---|
| inline | **+4.5** | **+4.0** | | inline, then cleanup again | **+6.4** (99.1% of -O1) |
| gvn | +2.9 | (rejected) | | newgvn | +1.5 |
| early-cse<memssa> | +2.6 | +1.4 | | gvn | +1.3 |
| jump-threading | +2.6 | (rejected) | | early-cse<memssa> | +1.2 |
| early-cse | +2.2 | +1.6 | | jump-threading | +1.1 |
| tailcallelim | +1.0 | +0.0 | | tailcallelim | +1.0 |
| globalopt | +0.9 | (rejected) | | early-cse | +0.8 |
| licm | +0.6 | **-1.8** | | loop-rotate | +0.4 |
| loop-rotate | +0.2 | +0.4 | | sccp | +0.2 |
| simplifycfg | +0.2 | (rejected) | | licm | -0.2 |
| sroa, adce, dse, memcpyopt, reassociate, indvars, loop-unroll, function-attrs, deadargelim | -0.1 to +0.1 | | | the same passes | -0.1 to +0.1 |
| sccp, correlated-propagation, newgvn, ipsccp | -0.6 to -0.7 | sccp +0.5 | | | |
| instcombine | **-2.5** | (rejected) | | | |

- Full pipelines with LLVM's backend: `default<O1>` 100.1%, `default<O2>` 105.3% of clang -O1; mem2reg alone 93.2% (llrv: 93.4%); the cleanup base alone 92.7%.
- TBAA: gvn 96.1% with opt's default alias analysis against 96.0% with `-aa-pipeline=basic-aa`; early-cse<memssa> 95.8 / 95.7%; on the cleanup base 94.0 / 93.9%. Type-based alias analysis is worth about 0.1 point here.
- llrv rejects most opt output (first problem per pipeline: `poison`, `freeze`, fast-math flags such as `nnan`, `samesign`, `readnone` parameters, `fastcc`, `bitcast`, `llvm.smax`); that column is the subset it accepts.
- Readings: inlining is the largest single gain by far (call-heavy speedtest1 88.7 -> 94.4%, bintree 89.3 -> 98.1%), at +70% IR. Redundancy elimination (early-cse with memory, gvn) is next. instcombine alone makes LLVM's backend slower on this input (mandel 102 -> 95%), and LICM makes llrv's code slower (-1.8, likely register pressure in llrv's allocator): neither is a simple win. All numbers are the instruction proxy; each pass llrv implements is confirmed on a board.

## 2026-12-18: early-cse and inlining

- early-cse (`8602809`): executed instructions 93.5 -> 94.3% of clang -O1; Megrez, median over 5 placements, 91.7 -> 92.1% (5 of 6 benchmarks up, strings 82.1 -> 83.2%); 15 ms on sqlite3.ll.
- inline + globaldce (`e571c52`), on top of mem2reg and early-cse, early-cse again after: executed instructions by threshold: 20 -> 94.3%, **40 -> 96.7%**, 80 -> 97.2%. sqlite3.ll: 251 ms without inlining, 407 ms at 40, 500 ms at 80; sqlite3.o .text +31% at 40, +55% at 80. Default threshold 40.
- With inlining in the default preset (`a843e19`, the report below): Megrez **97.4%** of clang -O1 (median over 5 placements, 97.1-97.9%; early-cse alone: 92.1%), bintree 96.9, fib 103.9, mandel 107.6 (112.1 without inlining: a loss to look into), sieve 98.6, strings 92.1, speedtest1 86.9%. sqlite3.ll compiles 10.4x faster than clang -O1 (was 17.7x); register allocation doubles (80 -> 166 ms) on the larger functions.

## 2026-12-18: benchmark report (`make report`), commit a843e19+

This entry was appended from a working tree with an uncommitted docs change, so the report tool treated every result as stale and printed an empty report; the results were overwritten by later runs. The numbers of this run are in the prose entry just above (the tool now only compares src/, `tools/report`).

## 2026-12-18: inlining with a caller cap of 4000 instructions

`a843e19` inlined into callers of any size up to 20000 instructions; the Lua interpreter loop (luaV_execute, about 4400 IR instructions) grew and spilled more (machine code 3684 -> 4399 instructions, stack accesses 131 -> 166), and mandel lost 4.5 points on the Megrez. With callers capped at 4000 instructions (`-inline-caller-max`, the new default; the interpreter loops of Lua and SQLite get nothing inlined): executed instructions 96.7 -> 98.7% of -O1 (mandel 103.3 -> 112.0%, fib 104.7 -> 106.8%, sieve 91.9 -> 93.5%, speedtest1 85.9 -> 86.3%). Megrez in the report below: **98.3%** of clang -O1 (median over 5 placements, 98.1-98.7%; 97.4% without the cap; clang -O2: 101.9%). sqlite3.ll 12.6x faster than clang -O1 to compile; .text +11% (Lua) and +9% (SQLite) over clang -O1.

## 2026-12-18: benchmark report (`make report`), commit 872324c+

This entry was appended from a working tree with an uncommitted docs change, so the report tool treated every result as stale and printed an empty report; the results were overwritten by later runs. The numbers of this run are in the prose entry just above (the tool now only compares src/, `tools/report`).

## 2026-12-18: pass study on llrv's own output; simplifycfg and jump threading

Pass study with `ABLATE_BASE=llrv` (`make ablate`): each LLVM pass on top of `llrv -passes=default --emit-ll`, measured with LLVM's backend (executed instructions, speed relative to clang -O1; llrv's output alone through LLVM's backend: 98.3%). Gains: jump-threading **+3.0** (speedtest1 94.4 -> 98.0%), gvn +2.3, early-cse<memssa> +1.9, early-cse again +1.5 (LLVM's early-cse also simplifies), inline again +1.2, globalopt +0.9, licm +0.7, tailcallelim +0.5; gvn + jump-threading together **+5.4** (103.7%); simplifycfg -0.5, instcombine -2.4, newgvn -1.6, sccp and correlated-propagation -0.6/-0.7; the rest within 0.1.

llrv's own versions, each added to the default pipeline (executed instructions, default 98.7%):
- simplifycfg (`c5f67af`: constant branches, unreachable blocks, bypassing jump-only blocks, merging straight-line blocks), before and after inlining: 98.8%, but sqlite3.ll compiles in 425 ms instead of 367 ms (the pass takes 69 ms; it bypasses 17,749 jump-only blocks and merges 10,689, which the backend's branch cleanup already handled). A negative result: not in a preset.
- jump-threading (`a5a6004`: edges whose outcome is a constant phi value, or the same condition on the single-predecessor chain above, bypassing blocks that hold only phis, the compare and the branch; no block copies): 620 edges in sqlite3.ll, 13 ms; 98.8% (+0.1). LLVM's +3.0 needs what this version leaves out: copying small blocks to thread through them, and value facts beyond a single-predecessor chain. Not in a preset yet.

## 2026-12-18: jump threading with block copies; LLVM's passes through llrv's own backend

- llrv's jump threading now also copies blocks of up to 6 instructions (`35c621d`; SSA repaired through stack slots and mem2reg; no threading across loop headers): sqlite3.ll 837 edges, 225 copies, 30 ms; executed instructions 98.7 -> 98.9% of -O1 (+0.2). Not in a preset.
- With the parser reading `poison`, `freeze` and constant callees (decisions.md), llrv compiles the output of some LLVM passes, so the study can measure them with llrv's own backend (`ABLATE_BASE=llrv`, gain over llrv's default pipeline, executed instructions):

| LLVM pass on top of llrv's pipeline | gain, LLVM's backend | gain, llrv's backend |
|---|---|---|
| jump-threading | +3.0 | **+3.6** |
| tailcallelim | +0.5 | +0.1 |
| loop-rotate | +0.2 | +0.0 |
| inline (again) | +1.2 | **-0.8** |
| early-cse<memssa> | +1.9 | **-1.2** |
| licm | +0.7 | **-2.5** |

- Readings: LLVM's jump threading is worth +3.6 with llrv's backend too, so the gain is real and llrv's version captures +0.2 of it; on sqlite3BtreeTableMoveto (15% fewer executed instructions with LLVM's) it leaves 30 fewer unconditional jumps and 8 fewer compares (blocks merged while threading, compares whose outcome a dominating test implies). The passes that make values live longer or keep more values live at once (more CSE, LICM, more inlining) lose with llrv's backend while they win with LLVM's: llrv's register allocator, not the middle-end, limits those gains now.

## 2026-12-18: spill reload forwarding, switch threading, memory

- Spill reload forwarding (`336be4f`, part of copy propagation): a reload of a spilled value that a register still holds becomes a copy or disappears. Executed instructions 98.7 -> 98.9% of -O1; sqlite3.o .text -7 KB. The pressure tests (LLVM passes on top of llrv's pipeline, llrv's backend): licm -2.5 -> -2.0, early-cse<memssa> -1.2 -> -1.1, inline -0.8 -> -0.9. Most of the loss remains: values that live across the interpreter loop of luaV_execute, and values live across calls, which only get callee-saved registers for their whole lifetime (12 integer registers); next: splitting at calls.
- Jump threading on switches over a phi of constants (`0eeec8e`, clang's cleanup blocks); copying switch blocks that hold other instructions is left out (it broke SSA in resolveExprStep, not yet understood). With simplifycfg after it, both in the default preset (`3457a8d`): executed instructions 98.9 -> 99.5%; sqlite3.ll 378 -> 443 ms; .text -3%. Megrez (report below): median over 5 placements 98.2% (98.3% before; the spread is wider this run: 97.9-99.9%): speedtest1 86.7 -> 87.9% (spread 0.5) and fib 104.5 -> 105.5% gain, mandel 112.3 -> 109.2% loses (its range reaches 113.4%). Neutral to slightly positive on the board; kept for the instruction count, the code size and speedtest1.
- Peak memory: the default preset had grown sqlite3.ll's peak to 345 MB (pass scratch in the temporary allocator, never reset); resetting it after every pass application (`git log`: "Reset the temporary allocator") brings it to 110 MB. Output unchanged.

## 2026-12-18: benchmark report (`make report`), commit 3457a8d

Generated by `make report` (tools/report). Speed relative to clang -O1 = value(clang -O1) / value(x) for times and instructions: 100% means as fast as -O1, higher is faster. Geomeans over the benchmarks.

### Configuration

- host: Darwin 25.6.0 arm64, Apple M1 Pro
- compiler: Homebrew clang version 23.1.7
- llrv: 3457a8d, presets: fast = mem2reg,early-cse; default = fast,inline,globaldce,early-cse,jump-threading,simplifycfg
- corpus: census `.ll` (clang -O1 -Xclang -disable-llvm-passes), flags as CLAUDE.md, section 3; musl static, ld.lld
- builds:
  - clang -O0: `clang -O0 -c` on the census .ll
  - clang -O1: `clang -O1 -c` on the census .ll: the baseline (100%)
  - clang -O2: `clang -O2 -c` on the census .ll
  - LLVM backend: `opt -passes=mem2reg`, then `clang -O1 -Xclang -disable-llvm-passes -c`: LLVM's code generator on the input llrv's backend gets
  - llrv: `llrv x.ll -o x.o` (default preset)
- results:
  - compile time (`compile.tsv`): 2026-12-18 16:44 UTC
  - executed instructions (qemu) (`insncount.tsv`): 2026-12-18 16:43 UTC
  - wall time on a board (`board.tsv`): 2026-12-18 16:50 UTC

### Summary against the goals

| quantity | llrv | goal | kind |
|---|---|---|---|
| compile time, sqlite3.ll | 10.3x faster than clang -O1 (11.1x net of start-up) | at least 5x (stretch 10x) | measured (wall, min of runs) |
| compile time, SQLite (3 files) total | 9.0x | at least 5x | measured |
| compile time, Lua (33 small files) total | 1.5x wall, 4.3x net of start-up | at least 5x | measured; wall dominated by process start-up |
| code quality, executed instructions | 99.5% | 80% of -O1 (stretch 90%) | proxy (qemu) |
| code quality, board (cv-1fb8b9c4) | 98.2% median over 5 placements (97.9% to 99.9%) | 80% | measured (wall, min of runs) |

### Compile time

Wall time in ms, minimum of 5 runs per file, summed per program. "x faster" = time(clang -O1) / time(build). Net = minus each binary's start-up time per file.

| build | Lua (33 files) | x faster | SQLite (3 files) | x faster | sqlite3.ll | x faster | sqlite3.ll net | x faster | start-up | peak MB |
|---|---|---|---|---|---|---|---|---|---|---|
| clang -O0 | 1610 | 1.5x | 1266 | 4.9x | 938 | 5.5x | 904 | 5.7x | 34.3 | 137 |
| clang -O1 | 2396 | 1.0x | 6261 | 1.0x | 5200 | 1.0x | 5166 | 1.0x | 34.2 | 350 |
| clang -O2 | 2480 | 1.0x | 7207 | 0.9x | 6037 | 0.9x | 6003 | 0.9x | 34.0 | 354 |
| LLVM backend | 2652 | 0.9x | 3045 | 2.1x | 2273 | 2.3x | 2223 | 2.3x | 49.7 | 261 |
| llrv | 1558 | 1.5x | 697 | 9.0x | 504 | 10.3x | 465 | 11.1x | 38.3 | 345 |
| llrv (no passes) | 1371 | 1.7x | 409 | 15.3x | 261 | 19.9x | 225 | 23.0x | 36.1 | 75 |

llrv phases on sqlite3.ll (`-time`, best run; ms):

| phase | llrv | llrv (no passes) |
|---|---|---|
| read | 2.3 | 2.3 |
| parse | 47.6 | 47.1 |
| passes | 184.6 |  |
| mem2reg | 30.4 |  |
| early-cse | 15.4 |  |
| inline | 16.4 |  |
| globaldce | 4.3 |  |
| jump-threading | 43.9 |  |
| simplifycfg | 54.3 |  |
| codegen | 200.2 | 157.3 |
| data | 0.5 | 0.6 |
| isel | 27.6 | 26.4 |
| peephole | 19.0 | 17.2 |
| regalloc | 115.0 | 78.5 |
| frame | 27.8 | 26.4 |
| emit | 9.9 | 7.9 |
| elf | 0.4 | 0.3 |
| write | 1.2 | 1.4 |
| total | 436.3 | 208.4 |

### Executed instructions (qemu, a proxy)

Speed relative to clang -O1 = instructions(-O1) / instructions(build). Counts ignore latencies, caches and branch prediction.

| benchmark | clang -O0 | clang -O1 | clang -O2 | LLVM backend | llrv | llrv / LLVM backend |
|---|---|---|---|---|---|---|
| lua bintree | 63.0% | 100.0% | 105.6% | 89.4% | 98.1% | 109.7% |
| lua fib | 53.0% | 100.0% | 111.4% | 94.6% | 108.0% | 114.2% |
| lua mandel | 51.3% | 100.0% | 105.8% | 102.0% | 112.0% | 109.7% |
| lua sieve | 46.7% | 100.0% | 104.4% | 94.3% | 94.2% | 99.9% |
| lua strings | 68.2% | 100.0% | 101.4% | 91.2% | 99.2% | 108.8% |
| speedtest1 | 57.5% | 100.0% | 102.9% | 88.6% | 87.4% | 98.6% |
| **geomean** | **56.2%** | **100.0%** | **105.2%** | **93.3%** | **99.5%** | **106.7%** |

### Wall time on a board (measured)

Board: cv-1fb8b9c4 (Linux 6.6.77-win2030 riscv64 | isa  : rv64imafdch_zicntr_zicsr_zifencei_zihpm_zba_zbb_sscofpmf | uarch  : eswin,eic770x | 4 | 1400000). 5 interleaved runs per build, pinned to one core; speed from the minima.

| benchmark | clang -O0 | clang -O1 | clang -O2 | LLVM backend | llrv | llrv / LLVM backend |
|---|---|---|---|---|---|---|
| lua bintree | 60.9% | 100.0% | 103.6% | 88.9% | 99.2% | 111.6% |
| lua fib | 43.2% | 100.0% | 101.8% | 95.0% | 106.9% | 112.5% |
| lua mandel | 46.2% | 100.0% | 106.5% | 102.2% | 113.4% | 110.9% |
| lua sieve | 43.0% | 100.0% | 100.6% | 98.0% | 98.2% | 100.2% |
| lua strings | 58.9% | 100.0% | 96.8% | 84.0% | 95.7% | 114.0% |
| speedtest1 | 52.9% | 100.0% | 102.1% | 80.2% | 88.1% | 109.8% |
| **geomean** | **50.3%** | **100.0%** | **101.9%** | **91.1%** | **99.9%** | **109.7%** |

llrv over code placements (`-pad-seed` 1 2 3 4, plus the unpadded build): speed relative to clang -O1, min / median / max. Differences inside these ranges are placement noise.

| benchmark | min | median | max | spread (points) |
|---|---|---|---|---|
| lua bintree | 96.7% | 98.1% | 99.2% | 2.6 |
| lua fib | 105.2% | 105.5% | 106.9% | 1.7 |
| lua mandel | 109.0% | 109.2% | 113.4% | 4.3 |
| lua sieve | 97.9% | 98.4% | 98.7% | 0.8 |
| lua strings | 90.3% | 93.0% | 95.7% | 5.4 |
| speedtest1 | 87.6% | 87.9% | 88.1% | 0.5 |
| geomean | 97.9% | 98.2% | 99.9% | 2.1 |

Load average around each benchmark (other users of a shared board show up here): lua bintree 0.62 -> 1.40; lua fib 1.28 -> 1.19; lua mandel 1.09 -> 1.68; lua sieve 1.55 -> 1.32; lua strings 1.21 -> 1.47; speedtest1 1.43 -> 1.49.

### Code size (.text of the program's own objects, bytes)

| build | Lua | of -O1 | SQLite | of -O1 |
|---|---|---|---|---|
| clang -O0 | 279680 | 125.2% | 1133780 | 108.0% |
| clang -O1 | 223324 | 100.0% | 1049888 | 100.0% |
| clang -O2 | 219808 | 98.4% | 1024208 | 97.6% |
| LLVM backend | 194696 | 87.2% | 741188 | 70.6% |
| llrv | 243836 | 109.2% | 1107768 | 105.5% |

### Correctness

`make report` runs `make test` first (unit tests, encoder and ELF checks, the program tests against clang -O1 with and without passes, SQLite `speedtest1 --verify`). The benchmarks that run the programs compare every build's output with clang -O1's before counting it:
- executed instructions (qemu): all builds printed the same output
- wall time on a board: all builds printed the same output

### Caveats

- Compile times come from macOS on Apple M1 Pro: process start-up is slow and noisy here; thesis compile-time numbers come from the Linux PC.
- Executed instructions are a proxy: a load counts like an add.
- The board numbers are from one board; a shared or virtualized board gives reference numbers only. Without placement samples, single-benchmark differences of a few percent can be code placement alone (docs/measurements.md, 2026-12-18).


## 2026-12-18: calls-saving in the allocator, sink-cmp, switch copies in jump threading

- Allocator (`git log --grep "caller-saved registers for intervals crossing"`): an interval crossing calls may take t3-t5 / ft3-ft11 with a store before and a reload after each call it crosses, when that is cheaper (loop-weighted) than spilling it whole; the checker knows. Executed instructions 99.5 -> 99.7% of -O1. The pressure tests (LLVM passes on top of llrv's pipeline, llrv's backend): inline -0.9 -> +0.2 (mandel -7.7 -> -0.2%); early-cse<memssa> -1.1 -> -1.4; licm no longer measurable (its output now holds llvm.smin, which llrv's backend does not lower).
- sink-cmp (`1b28e1c`): each conditional branch gets its own copy of its compare, so isel fuses them (CSE had left luaV_execute's trap test as `snez; beqz`). No change on the default pipeline (99.7%); early-cse<memssa> on llrv's backend -1.4 -> -0.5. Not in a preset: it goes in with the passes that need it.
- Jump threading copies switch blocks too (`c838852`): the earlier SSA failure was the repair skipping stores into slots, whose value can come from another copied block. sqlite3.ll: 3262 edges threaded, 941 copies; 450 ms total (11.6x faster than clang -O1), 113 MB peak. Executed instructions 99.7 -> **102.1%** of -O1 (mandel 118.5, fib 112.5, sieve 97.9, strings 99.9, speedtest1 87.9%). Megrez in the report below: **99.9%** of clang -O1, median over 5 placements (99.7-100.4%; 98.2% before), mandel 115.2, fib 108.6, bintree 98.6, sieve 98.4, strings 93.7, speedtest1 88.3%.

## 2026-12-18: benchmark report (`make report`), commit 4c74fa9+

Generated by `make report` (tools/report). Speed relative to clang -O1 = value(clang -O1) / value(x) for times and instructions: 100% means as fast as -O1, higher is faster. Geomeans over the benchmarks.

### Configuration

- host: Darwin 25.6.0 arm64, Apple M1 Pro
- compiler: Homebrew clang version 23.1.7
- llrv: 4c74fa9+, presets: fast = mem2reg,early-cse; default = fast,inline,globaldce,early-cse,jump-threading,simplifycfg
- corpus: census `.ll` (clang -O1 -Xclang -disable-llvm-passes), flags as CLAUDE.md, section 3; musl static, ld.lld
- builds:
  - clang -O0: `clang -O0 -c` on the census .ll
  - clang -O1: `clang -O1 -c` on the census .ll: the baseline (100%)
  - clang -O2: `clang -O2 -c` on the census .ll
  - LLVM backend: `opt -passes=mem2reg`, then `clang -O1 -Xclang -disable-llvm-passes -c`: LLVM's code generator on the input llrv's backend gets
  - llrv: `llrv x.ll -o x.o` (default preset)
- results:
  - compile time (`compile.tsv`): 2026-12-18 20:38 UTC, measured at c838852 (no change under src/ since)
  - executed instructions (qemu) (`insncount.tsv`): 2026-12-18 20:37 UTC, measured at c838852 (no change under src/ since)
  - wall time on a board (`board.tsv`): 2026-12-18 20:43 UTC, measured at c838852 (no change under src/ since)

### Summary against the goals

| quantity | llrv | goal | kind |
|---|---|---|---|
| compile time, sqlite3.ll | 11.1x faster than clang -O1 (12.9x net of start-up) | at least 5x (stretch 10x) | measured (wall, min of runs) |
| compile time, SQLite (3 files) total | 9.6x | at least 5x | measured |
| compile time, Lua (33 small files) total | 1.6x wall, n/a (start-up measurement too noisy) net of start-up | at least 5x | measured; wall dominated by process start-up |
| code quality, executed instructions | 102.1% | 80% of -O1 (stretch 90%) | proxy (qemu) |
| code quality, board (cv-1fb8b9c4) | 99.9% median over 5 placements (99.7% to 100.4%) | 80% | measured (wall, min of runs) |

### Compile time

Wall time in ms, minimum of 5 runs per file, summed per program. "x faster" = time(clang -O1) / time(build). Net = minus each binary's start-up time per file.

| build | Lua (33 files) | x faster | SQLite (3 files) | x faster | sqlite3.ll | x faster | sqlite3.ll net | x faster | start-up | peak MB |
|---|---|---|---|---|---|---|---|---|---|---|
| clang -O0 | 1652 | 1.5x | 1321 | 5.1x | 976 | 5.7x | 940 | 5.9x | 35.6 | 136 |
| clang -O1 | 2467 | 1.0x | 6708 | 1.0x | 5595 | 1.0x | 5559 | 1.0x | 36.1 | 353 |
| clang -O2 | 2610 | 0.9x | 7396 | 0.9x | 6167 | 0.9x | 6131 | 0.9x | 36.1 | 358 |
| LLVM backend | 2716 | 0.9x | 3121 | 2.1x | 2332 | 2.4x | 2282 | 2.4x | 50.2 | 262 |
| llrv | 1527 | 1.6x | 696 | 9.6x | 504 | 11.1x | 431 | 12.9x | 72.9 | 108 |
| llrv (no passes) | 1391 | 1.8x | 419 | 16.0x | 267 | 20.9x | 231 | 24.0x | 35.9 | 75 |

llrv phases on sqlite3.ll (`-time`, best run; ms):

| phase | llrv | llrv (no passes) |
|---|---|---|
| read | 2.5 | 2.5 |
| parse | 48.2 | 46.6 |
| passes | 193.8 |  |
| mem2reg | 28.6 |  |
| early-cse | 11.5 |  |
| inline | 16.3 |  |
| globaldce | 4.2 |  |
| jump-threading | 64.2 |  |
| simplifycfg | 53.8 |  |
| codegen | 200.7 | 159.0 |
| data | 0.5 | 0.6 |
| isel | 27.4 | 24.9 |
| peephole | 18.7 | 17.3 |
| regalloc | 116.1 | 81.4 |
| frame | 27.8 | 26.6 |
| emit | 9.8 | 7.8 |
| elf | 0.3 | 0.3 |
| write | 1.3 | 1.4 |
| total | 446.7 | 209.8 |

### Executed instructions (qemu, a proxy)

Speed relative to clang -O1 = instructions(-O1) / instructions(build). Counts ignore latencies, caches and branch prediction.

| benchmark | clang -O0 | clang -O1 | clang -O2 | LLVM backend | llrv | llrv / LLVM backend |
|---|---|---|---|---|---|---|
| lua bintree | 63.0% | 100.0% | 105.6% | 89.4% | 98.7% | 110.3% |
| lua fib | 53.0% | 100.0% | 111.4% | 94.6% | 112.5% | 119.0% |
| lua mandel | 51.3% | 100.0% | 105.8% | 102.0% | 118.5% | 116.1% |
| lua sieve | 46.7% | 100.0% | 104.4% | 94.3% | 97.9% | 103.8% |
| lua strings | 68.2% | 100.0% | 101.2% | 91.0% | 99.9% | 109.7% |
| speedtest1 | 57.5% | 100.0% | 102.9% | 88.6% | 87.9% | 99.1% |
| **geomean** | **56.2%** | **100.0%** | **105.2%** | **93.2%** | **102.1%** | **109.5%** |

### Wall time on a board (measured)

Board: cv-1fb8b9c4 (Linux 6.6.77-win2030 riscv64 | isa  : rv64imafdch_zicntr_zicsr_zifencei_zihpm_zba_zbb_sscofpmf | uarch  : eswin,eic770x | 4 | 1400000). 5 interleaved runs per build, pinned to one core; speed from the minima.

| benchmark | clang -O0 | clang -O1 | clang -O2 | LLVM backend | llrv | llrv / LLVM backend |
|---|---|---|---|---|---|---|
| lua bintree | 60.8% | 100.0% | 103.6% | 89.0% | 98.6% | 110.8% |
| lua fib | 43.2% | 100.0% | 101.7% | 95.1% | 107.9% | 113.5% |
| lua mandel | 46.1% | 100.0% | 106.4% | 102.1% | 115.2% | 112.9% |
| lua sieve | 43.2% | 100.0% | 100.7% | 98.1% | 98.7% | 100.7% |
| lua strings | 59.1% | 100.0% | 97.0% | 84.2% | 93.7% | 111.4% |
| speedtest1 | 53.0% | 100.0% | 102.3% | 80.4% | 87.7% | 109.1% |
| **geomean** | **50.4%** | **100.0%** | **101.9%** | **91.1%** | **99.9%** | **109.6%** |

llrv over code placements (`-pad-seed` 1 2 3 4, plus the unpadded build): speed relative to clang -O1, min / median / max. Differences inside these ranges are placement noise.

| benchmark | min | median | max | spread (points) |
|---|---|---|---|---|
| lua bintree | 98.1% | 98.6% | 99.0% | 0.9 |
| lua fib | 107.9% | 108.6% | 108.9% | 1.0 |
| lua mandel | 114.9% | 115.2% | 115.3% | 0.4 |
| lua sieve | 98.2% | 98.4% | 98.7% | 0.5 |
| lua strings | 91.4% | 93.7% | 95.3% | 3.8 |
| speedtest1 | 87.7% | 88.3% | 88.6% | 0.9 |
| geomean | 99.7% | 99.9% | 100.4% | 0.7 |

Load average around each benchmark (other users of a shared board show up here): lua bintree 0.68 -> 1.44; lua fib 1.41 -> 1.53; lua mandel 1.49 -> 1.51; lua sieve 1.39 -> 1.46; lua strings 1.42 -> 1.52; speedtest1 1.56 -> 2.04.

### Code size (.text of the program's own objects, bytes)

| build | Lua | of -O1 | SQLite | of -O1 |
|---|---|---|---|---|
| clang -O0 | 279680 | 125.2% | 1133780 | 108.0% |
| clang -O1 | 223324 | 100.0% | 1049888 | 100.0% |
| clang -O2 | 219808 | 98.4% | 1024208 | 97.6% |
| LLVM backend | 194696 | 87.2% | 741188 | 70.6% |
| llrv | 242780 | 108.7% | 1099620 | 104.7% |

### Correctness

`make report` runs `make test` first (unit tests, encoder and ELF checks, the program tests against clang -O1 with and without passes, SQLite `speedtest1 --verify`). The benchmarks that run the programs compare every build's output with clang -O1's before counting it:
- executed instructions (qemu): all builds printed the same output
- wall time on a board: all builds printed the same output

### Caveats

- Compile times come from macOS on Apple M1 Pro: process start-up is slow and noisy here; thesis compile-time numbers come from the Linux PC.
- Executed instructions are a proxy: a load counts like an add.
- The board numbers are from one board; a shared or virtualized board gives reference numbers only. Without placement samples, single-benchmark differences of a few percent can be code placement alone (docs/measurements.md, 2026-12-18).


## 2026-12-18: branch hints through --emit-ll, bitcast and min/max, GVN measured with llrv's backend

- Correction to the `ABLATE_BASE=llrv` entries above: their clang -O1 reference was clang -O1 run on llrv's output, not on the census input (fixed in `caa5742`), so their absolute percentages were about 5 points low ("llrv default" read 97-98% instead of 102%). The gains within a column were measured against that same reference and stand.
- Branch hints now survive `--emit-ll` (`52766fc`, as `!prof` branch weights), and the IR round trip works again (`make roundtrip` had compared optimized output since the default preset began running mem2reg; it is now part of `make test`). Not the cause of the gap above (that was the reference), but every study through printed IR is now faithful.
- The backend lowers `bitcast` and `llvm.smin/smax/umin/umax` (`57413af`), so the study can measure gvn and licm with llrv's backend. On top of llrv's default pipeline (executed instructions, llrv's own output 102.0% of clang -O1, sink-cmp applied to opt's output):

| LLVM pass | gain, LLVM's backend | gain, llrv's backend | where llrv loses |
|---|---|---|---|
| gvn | +2.5 | **-3.2** | fib -7.4, mandel -5.8, sieve -2.6, bintree -2.3 (speedtest1 -0.1) |
| licm | -0.2 | -2.1 | fib -8.3, speedtest1 -1.7, bintree -2.1 |
| early-cse<memssa> | +2.1 | -0.5 | |
| gvn + jump-threading | +2.9 | -2.8 | |

- Reading: GVN would cost llrv 3.2 points, nearly all in luaV_execute: values kept in registers across the interpreter loop are spilled whole by llrv's allocator (a store at each definition, a load at each use, copies on the back edge), which is worse than the reloads they replaced. GVN is not built; the missing piece is live-range splitting within loops. The remaining loss of extra CSE (-0.5) is of the same kind plus a compare kept as a phi value (the trap flag).

## 2026-12-18: dead code and edge-equal phi copies in isel; GVN turns positive

- Correction to the reading above: the GVN loss was not spills. Static stack traffic in luaV_execute is the same with and without GVN (247 vs 240 stack loads). The per-dispatch path (5.4M executions on fib) cost 15 instructions against 11, from three things: a `snez` for a `zext`/`sext` of the trap-flag compare that GVN left dead (llrv ran no passes after opt, and isel emitted dead instructions), an `li t3, 0` because GVN made the trap flag a loop-carried `phi [0, %no-trap], [%r, %trap]`, and the `j` of that copy's edge block. Live-range splitting would not have helped, so it was not built.
- Two isel changes, each switchable: `mark_dead` skips pure instructions whose result nothing reads (`-no-isel-dce`; LLVM's selection DAG does the same), and `edge_equal` makes a phi copy of a constant C read x on an edge where the branch's `icmp eq/ne x, C` proves x == C (`-no-edge-eq`), so the copy coalesces away and the edge needs no block. Test: `tests/ll/edge_eq.ll`.
- Pass study, `ABLATE_BASE=llrv build/tools/ablate "llrv default" "llrv default +gvn" "llrv default +licm" "llrv default +early-cse<memssa>"` (executed instructions, no llrv passes on opt's output; the previous entry applied sink-cmp, so the base differs slightly):

| pipeline | llrv's backend | gain | before (previous entry) |
|---|---|---|---|
| llrv default | 102.3% | | 102.0% |
| + gvn | 103.0% | **+0.7** | -3.2 |
| + early-cse<memssa> | 102.8% | +0.5 | -0.5 |
| + licm | 99.9% | -2.3 | -2.1 |

- Reading: GVN and MemorySSA EarlyCSE now pay with llrv's backend, so a GVN pass in llrv is worth building. LICM still loses; its cause is not yet known (next investigation).

## 2026-12-19: GEP offsets folded into loads and stores, constant GEPs sunk to their uses

- Where LICM lost (luaV_execute, fib): it hoists `cl->upvals` (`getelementptr %LClosure, %cl, 0, 6`) out of each handler loop, five copies, each kept in a spill slot (five stores per call, a reload in each handler) where the handler used to compute one `addi`. LLVM's own backend undoes this in CodeGenPrepare, which sinks address computations into the memory operations' addressing modes. Two isel changes do the same (`-no-gep-fold` turns both off):
  - a GEP with a variable index whose every use is a load or store address keeps its constant part, and that of the constant GEPs below it, out of the register: `add t, cl, 8*i; ld x, 0x20(t)`, and the hoisted GEP is never materialized;
  - a constant GEP whose every use is in another block (not a phi) is recomputed where it is used, or folded into the address.
- Pass study (same command and base as the previous entry):

| pipeline | llrv's backend | gain | after dce/edge-eq only |
|---|---|---|---|
| llrv default | 102.4% | | 102.3% |
| + gvn | 103.0% | +0.6 | +0.7 |
| + early-cse<memssa> | 102.9% | +0.5 | +0.5 |
| + licm | 101.5% | **-0.9** | -2.3 (folding alone: -1.1) |

- Compile time of sqlite3.ll unchanged within noise (min of 5, 649 vs 650 ms with the three isel switches off; the M1 Pro was slower than usual during this run); the object is 0.16% smaller.
- What remains of LICM's loss: `cl` now lives through the interpreter loop (handlers address through it directly) and loses its callee-saved register on function entry. That is register pressure from hoisting, which an llrv LICM can avoid by not hoisting address computations isel folds anyway.

## 2026-12-19: instruction simplification in early-cse

- What GVN's gain was made of (`ABLATE_BASE=llrv build/tools/ablate`, executed instructions, llrv's backend, before the change): + early-cse (LLVM's plain one) +1.0, + early-cse<memssa> +0.5, + gvn +0.7, + gvn<no-load-pre> +0.6, + newgvn +0.6. LLVM's early-cse removed 16k IR instructions (5.7%): 9.6k GEPs (7,947 with all indices zero), 1.5k phis, 1.2k compares, 2.5k casts, about 300 loads; that is InstSimplify, which LLVM's EarlyCSE runs on every instruction and llrv's did not.
- `src/opt/simplify.odin`, run by early-cse before hashing. Then, on luaV_execute's per-jump path, LLVM still removed `and (lshr x, 7), 0x1ffffff` (25 bits survive the shift): a small known-bits rule was added.
- Same study after the change:

| pipeline | llrv's backend | gain | LLVM's backend | gain | IR insts |
|---|---|---|---|---|---|
| llrv default | **103.3%** | | 102.8% | | 267,796 |
| + early-cse | 103.4% | +0.1 | 102.9% | +0.0 | 263,929 |
| + gvn | 103.1% | -0.2 | 103.6% | +0.8 | 265,786 |

  Before the change llrv default was 102.4% (279,340 IR instructions). Without the mask rule: 102.5%.
- Compile time, sqlite3.ll: early-cse (both runs) 27.8 / 27.1 ms with simplification against 26.6 / 24.6 ms without; whole compile min of 5: 653 / 638 ms against 642 / 623 ms (M1 Pro, noisy today). Peak memory (`/usr/bin/time -l`): 113.2 MB with, 113.4 MB without.
- Reading: GVN's gain with llrv's backend was the simplification. GVN itself (load PRE, non-local loads) adds nothing with llrv's backend, so it is not built (docs/decisions.md).

## 2026-12-18: benchmark report (`make report`), commit 6de3432

Generated by `make report` (tools/report). Speed relative to clang -O1 = value(clang -O1) / value(x) for times and instructions: 100% means as fast as -O1, higher is faster. Geomeans over the benchmarks.

### Configuration

- host: Darwin 25.6.0 arm64, Apple M1 Pro
- compiler: Homebrew clang version 23.1.7
- llrv: 6de3432, presets: fast = mem2reg,early-cse; default = fast,inline,globaldce,early-cse,jump-threading,simplifycfg
- corpus: census `.ll` (clang -O1 -Xclang -disable-llvm-passes), flags as CLAUDE.md, section 3; musl static, ld.lld
- builds:
  - clang -O0: `clang -O0 -c` on the census .ll
  - clang -O1: `clang -O1 -c` on the census .ll: the baseline (100%)
  - clang -O2: `clang -O2 -c` on the census .ll
  - LLVM backend: `opt -passes=mem2reg`, then `clang -O1 -Xclang -disable-llvm-passes -c`: LLVM's code generator on the input llrv's backend gets
  - llrv: `llrv x.ll -o x.o` (default preset)
- results:
  - compile time (`compile.tsv`): 2026-12-18 23:01 UTC
  - executed instructions (qemu) (`insncount.tsv`): 2026-12-18 22:59 UTC
  - wall time on a board (`board.tsv`): 2026-12-18 23:06 UTC

### Summary against the goals

| quantity | llrv | goal | kind |
|---|---|---|---|
| compile time, sqlite3.ll | 9.9x faster than clang -O1 (10.8x net of start-up) | at least 5x (stretch 10x) | measured (wall, min of runs) |
| compile time, SQLite (3 files) total | 8.5x | at least 5x | measured |
| compile time, Lua (33 small files) total | 1.1x wall, 1.9x net of start-up | at least 5x | measured; wall dominated by process start-up |
| code quality, executed instructions | 103.4% | 80% of -O1 (stretch 90%) | proxy (qemu) |
| code quality, board (cv-1fb8b9c4) | 100.6% median over 5 placements (100.3% to 101.0%) | 80% | measured (wall, min of runs) |

### Compile time

Wall time in ms, minimum of 5 runs per file, summed per program. "x faster" = time(clang -O1) / time(build). Net = minus each binary's start-up time per file.

| build | Lua (33 files) | x faster | SQLite (3 files) | x faster | sqlite3.ll | x faster | sqlite3.ll net | x faster | start-up | peak MB |
|---|---|---|---|---|---|---|---|---|---|---|
| clang -O0 | 1626 | 1.5x | 1273 | 5.0x | 940 | 5.6x | 905 | 5.8x | 34.6 | 137 |
| clang -O1 | 2421 | 1.0x | 6375 | 1.0x | 5301 | 1.0x | 5267 | 1.0x | 34.6 | 356 |
| clang -O2 | 2595 | 0.9x | 7285 | 0.9x | 6084 | 0.9x | 6051 | 0.9x | 33.7 | 352 |
| LLVM backend | 2796 | 0.9x | 3072 | 2.1x | 2299 | 2.3x | 2248 | 2.3x | 51.5 | 261 |
| llrv | 2216 | 1.1x | 746 | 8.5x | 533 | 9.9x | 486 | 10.8x | 47.0 | 108 |
| llrv (no passes) | 1431 | 1.7x | 472 | 13.5x | 296 | 17.9x | 257 | 20.5x | 38.8 | 75 |

llrv phases on sqlite3.ll (`-time`, best run; ms):

| phase | llrv | llrv (no passes) |
|---|---|---|
| read | 2.4 | 2.7 |
| parse | 48.8 | 48.9 |
| passes | 198.6 |  |
| mem2reg | 28.9 |  |
| early-cse | 12.5 |  |
| inline | 17.4 |  |
| globaldce | 4.4 |  |
| jump-threading | 65.2 |  |
| simplifycfg | 53.2 |  |
| codegen | 210.9 | 173.1 |
| data | 0.6 | 0.6 |
| isel | 37.0 | 36.3 |
| peephole | 18.5 | 17.7 |
| regalloc | 115.6 | 82.6 |
| frame | 28.6 | 27.3 |
| emit | 10.2 | 8.1 |
| elf | 0.4 | 0.4 |
| write | 1.2 | 2.2 |
| total | 462.3 | 227.3 |

### Executed instructions (qemu, a proxy)

Speed relative to clang -O1 = instructions(-O1) / instructions(build). Counts ignore latencies, caches and branch prediction.

| benchmark | clang -O0 | clang -O1 | clang -O2 | LLVM backend | llrv | llrv / LLVM backend |
|---|---|---|---|---|---|---|
| lua bintree | 63.0% | 100.0% | 105.6% | 89.4% | 99.3% | 111.0% |
| lua fib | 53.0% | 100.0% | 111.4% | 94.6% | 114.0% | 120.6% |
| lua mandel | 51.3% | 100.0% | 105.8% | 102.0% | 119.3% | 116.9% |
| lua sieve | 46.7% | 100.0% | 104.4% | 94.3% | 101.2% | 107.3% |
| lua strings | 68.5% | 100.0% | 101.5% | 91.3% | 100.9% | 110.5% |
| speedtest1 | 57.5% | 100.0% | 102.9% | 88.6% | 88.4% | 99.7% |
| **geomean** | **56.2%** | **100.0%** | **105.2%** | **93.3%** | **103.4%** | **110.8%** |

### Wall time on a board (measured)

Board: cv-1fb8b9c4 (Linux 6.6.77-win2030 riscv64 | isa  : rv64imafdch_zicntr_zicsr_zifencei_zihpm_zba_zbb_sscofpmf | uarch  : eswin,eic770x | 4 | 1400000). 5 interleaved runs per build, pinned to one core; speed from the minima.

| benchmark | clang -O0 | clang -O1 | clang -O2 | LLVM backend | llrv | llrv / LLVM backend |
|---|---|---|---|---|---|---|
| lua bintree | 60.8% | 100.0% | 103.7% | 89.0% | 99.4% | 111.7% |
| lua fib | 43.3% | 100.0% | 101.7% | 95.0% | 109.0% | 114.7% |
| lua mandel | 46.2% | 100.0% | 106.5% | 102.2% | 115.4% | 113.0% |
| lua sieve | 43.0% | 100.0% | 100.6% | 98.0% | 99.9% | 101.9% |
| lua strings | 59.0% | 100.0% | 97.2% | 84.3% | 92.8% | 110.1% |
| speedtest1 | 53.0% | 100.0% | 102.4% | 80.4% | 89.3% | 111.2% |
| **geomean** | **50.4%** | **100.0%** | **102.0%** | **91.2%** | **100.6%** | **110.4%** |

llrv over code placements (`-pad-seed` 1 2 3 4, plus the unpadded build): speed relative to clang -O1, min / median / max. Differences inside these ranges are placement noise.

| benchmark | min | median | max | spread (points) |
|---|---|---|---|---|
| lua bintree | 98.3% | 99.3% | 99.5% | 1.2 |
| lua fib | 108.1% | 109.0% | 109.2% | 1.0 |
| lua mandel | 115.4% | 115.7% | 115.7% | 0.3 |
| lua sieve | 99.4% | 99.9% | 100.4% | 1.0 |
| lua strings | 92.8% | 93.5% | 96.7% | 3.9 |
| speedtest1 | 87.3% | 88.2% | 89.3% | 2.0 |
| geomean | 100.3% | 100.6% | 101.0% | 0.8 |

Load average around each benchmark (other users of a shared board show up here): lua bintree 0.55 -> 1.23; lua fib 1.23 -> 1.19; lua mandel 1.10 -> 1.23; lua sieve 1.29 -> 1.53; lua strings 1.41 -> 1.37; speedtest1 1.26 -> 1.22.

### Code size (.text of the program's own objects, bytes)

| build | Lua | of -O1 | SQLite | of -O1 |
|---|---|---|---|---|
| clang -O0 | 279680 | 125.2% | 1133780 | 108.0% |
| clang -O1 | 223324 | 100.0% | 1049888 | 100.0% |
| clang -O2 | 219808 | 98.4% | 1024208 | 97.6% |
| LLVM backend | 194696 | 87.2% | 741188 | 70.6% |
| llrv | 240840 | 107.8% | 1093656 | 104.2% |

### Correctness

`make report` runs `make test` first (unit tests, encoder and ELF checks, the program tests against clang -O1 with and without passes, SQLite `speedtest1 --verify`). The benchmarks that run the programs compare every build's output with clang -O1's before counting it:
- executed instructions (qemu): all builds printed the same output
- wall time on a board: all builds printed the same output

### Caveats

- Compile times come from macOS on Apple M1 Pro: process start-up is slow and noisy here; thesis compile-time numbers come from the Linux PC.
- Executed instructions are a proxy: a load counts like an add.
- The board numbers are from one board; a shared or virtualized board gives reference numbers only. Without placement samples, single-benchmark differences of a few percent can be code placement alone (docs/measurements.md, 2026-12-18).

