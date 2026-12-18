# llrv: build and test entry points. All helper programs are Odin packages
# under tools/ (shared code in tools/common); make builds them on demand.
#
#   make              release build -> build/llrv
#   make debug        debug build   -> build/llrv-debug
#   make test         unit, ELF writer, emit, data, program, Lua and SQLite tests, smoke test
#   make test-lua     Lua built by llrv vs clang -O1 on tests/lua (M2 gate)
#   make test-sqlite  SQLite built by llrv vs clang -O1: speedtest1 --verify, shell (M3 gate)
#   make roundtrip    parse + print the census corpus, checked with LLVM
#   make bench-elf    ELF writer replay benchmark (ITERS=50)
#   make bench-compile  compile time vs LLVM on the corpus (RUNS=5)
#   make bench-insns  dynamic instruction counts vs clang -O0/-O1 (runtime PROXY)
#   make gencases     regenerate the encoder test cases from llvm-mc
#   make tools        build every tool (link, qemu, ...) into build/tools/
#   make clean
#
# Tools usable by hand after `make tools`:
#   build/tools/link -o <exe> <file.o>...   link a static musl executable
#   build/tools/qemu <exe> [args...]        run it under qemu (Docker)

ODIN    ?= odin
FLAGS   := -vet -strict-style
B       := build
CORPUS  ?= census/work/out
ITERS   ?= 50
RUNS    ?= 5
LLRV_FLAGS ?=
export LLRV_FLAGS
# opt pipeline run on the inputs of test-ll/lua/sqlite first (e.g. mem2reg)
LLVM_PREPASS ?=
export LLVM_PREPASS

SRC     := $(shell find src -name '*.odin')
OBJ_SRC := $(wildcard src/obj/*.odin)
RV_SRC  := $(wildcard src/target/rv64/*.odin)
COMMON  := $(wildcard tools/common/*.odin)
TOOLS   := link qemu smoke objtest emittest datatest lltest luatest sqlitetest roundtrip gencases elfbench compilebench insncount insnprof cycles board report ablate irgap

.PHONY: all release debug tools test test-unit test-obj test-emit test-data test-ll test-lua test-sqlite test-backend test-smoke roundtrip bench-elf bench-compile bench-insns bench-cycles bench-board report report-log ablate irgap gencases clean
.SECONDEXPANSION:

all: release
release: $(B)/llrv
debug: $(B)/llrv-debug
tools: $(addprefix $(B)/tools/,$(TOOLS))

$(B)/llrv: $(SRC)
	@mkdir -p $(@D)
	$(ODIN) build src -out:$@ -o:speed $(FLAGS)

$(B)/llrv-debug: $(SRC)
	@mkdir -p $(@D)
	$(ODIN) build src -out:$@ -debug $(FLAGS)

$(B)/tools/%: $$(wildcard tools/$$*/*.odin) $(COMMON)
	@mkdir -p $(@D)
	$(ODIN) build tools/$* -out:$@ $(FLAGS)

# Test and benchmark programs.
$(B)/obj/hello_gen: $(wildcard tests/obj/hello/*.odin) $(OBJ_SRC) $(RV_SRC)
	@mkdir -p $(@D)
	$(ODIN) build tests/obj/hello -out:$@ -debug $(FLAGS)

$(B)/emit/emit_gen: $(wildcard tests/emit/*.odin) $(OBJ_SRC) $(RV_SRC)
	@mkdir -p $(@D)
	$(ODIN) build tests/emit -out:$@ -debug $(FLAGS)

$(B)/elf_replay_bench: $(wildcard bench/elf_replay/*.odin) $(OBJ_SRC)
	@mkdir -p $(@D)
	$(ODIN) build bench/elf_replay -out:$@ -o:speed $(FLAGS)

test: test-unit test-obj test-emit test-data test-ll test-lua test-sqlite test-backend test-smoke roundtrip

test-unit:
	@mkdir -p $(B)
	$(ODIN) test tests/unit/encoder -out:$(B)/encoder_test $(FLAGS)
	$(ODIN) test tests/unit/mir -out:$(B)/mir_test $(FLAGS)
	$(ODIN) test tests/unit/passes -out:$(B)/passes_test $(FLAGS)
	$(ODIN) test tests/unit/ir -out:$(B)/ir_test $(FLAGS)

test-obj: $(B)/tools/objtest $(B)/obj/hello_gen
	$(B)/tools/objtest

test-emit: $(B)/tools/emittest $(B)/emit/emit_gen
	$(B)/tools/emittest

test-data: $(B)/tools/datatest $(B)/llrv-debug
	LLRV=$(B)/llrv-debug $(B)/tools/datatest

test-ll: $(B)/tools/lltest $(B)/llrv-debug
	LLRV=$(B)/llrv-debug $(B)/tools/lltest

test-lua: $(B)/tools/luatest $(B)/llrv-debug
	LLRV=$(B)/llrv-debug $(B)/tools/luatest

test-sqlite: $(B)/tools/sqlitetest $(B)/llrv-debug
	LLRV=$(B)/llrv-debug $(B)/tools/sqlitetest

# The program tests again with no middle-end passes (-passes=): llrv runs the
# default preset otherwise, and the backend must stay correct on the
# unoptimized IR too.
test-backend: $(B)/tools/lltest $(B)/tools/luatest $(B)/tools/sqlitetest $(B)/llrv-debug
	LLRV=$(B)/llrv-debug LLRV_FLAGS="-passes= $(LLRV_FLAGS)" $(B)/tools/lltest
	LLRV=$(B)/llrv-debug LLRV_FLAGS="-passes= $(LLRV_FLAGS)" $(B)/tools/luatest
	LLRV=$(B)/llrv-debug LLRV_FLAGS="-passes= $(LLRV_FLAGS)" $(B)/tools/sqlitetest

test-smoke: $(B)/tools/smoke
	$(B)/tools/smoke

roundtrip: $(B)/tools/roundtrip $(B)/llrv-debug
	LLRV=$(B)/llrv-debug $(B)/tools/roundtrip $(CORPUS)

bench-elf: $(B)/tools/elfbench $(B)/elf_replay_bench
	$(B)/tools/elfbench $(ITERS)

# Runs the program tests first: no benchmark numbers from a build that fails them.
bench-compile: test-lua test-sqlite $(B)/tools/compilebench $(B)/llrv
	LLRV=$(B)/llrv $(B)/tools/compilebench $(RUNS)

# Runs the program tests first: no numbers from a build that fails them.
bench-insns: test-lua test-sqlite $(B)/tools/insncount $(B)/llrv
	LLRV=$(B)/llrv $(B)/tools/insncount

# Estimated cycles (llvm-mca, MCA_CPU, default sifive-u74) of the bench-insns builds.
# A development aid only, not in the report (the boards measure); to be removed
# once the VisionFive 2 (U74) runs.
bench-cycles: $(B)/tools/cycles
	$(B)/tools/cycles

# Wall time on a RISC-V board over ssh (BOARD=user@host) of the bench-insns builds.
bench-board: $(B)/tools/board
	$(B)/tools/board

# The full benchmark report (tools/report): the tests, then every benchmark,
# then one Markdown document in build/report/report.md. The board run needs
# BOARD=host (and BOARD_SEEDS="1 2 3 4" for placement samples). report-log
# also appends the report to docs/measurements.md.
REPORT_TOOLS := $(addprefix $(B)/tools/,report insncount compilebench board)
report: test $(REPORT_TOOLS) $(B)/llrv
	LLRV=$(B)/llrv $(B)/tools/insncount
	LLRV=$(B)/llrv $(B)/tools/compilebench $(RUNS)
	$(if $(BOARD),LLRV=$(B)/llrv $(B)/tools/board,@echo "report: BOARD not set, no board run (BOARD=host BOARD_SEEDS=\"1 2 3 4\")")
	LLRV=$(B)/llrv $(B)/tools/report > /dev/null

report-log: report
	LLRV=$(B)/llrv REPORT_LOG=1 $(B)/tools/report > /dev/null

# Pass study (tools/ablate): what each LLVM pass adds to mem2reg output,
# compiled by llrv; executed instructions under qemu.
ablate: test-lua test-sqlite $(B)/tools/ablate $(B)/llrv
	LLRV=$(B)/llrv $(B)/tools/ablate $(PIPELINES)

# IR gap report (tools/irgap): llrv's IR after IRGAP_LLRV (default: the
# default preset) against opt's after IRGAP_OPT (default: mem2reg), per function.
irgap: $(B)/tools/irgap $(B)/llrv
	LLRV=$(B)/llrv $(B)/tools/irgap $(FILES)

gencases: $(B)/tools/gencases
	$(B)/tools/gencases
	$(ODIN) test tests/unit/encoder -out:$(B)/encoder_test $(FLAGS)

clean:
	rm -rf $(B)
