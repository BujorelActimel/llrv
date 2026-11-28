# llrv: build and test entry points. All helper programs are Odin packages
# under tools/ (shared code in tools/common); make builds them on demand.
#
#   make              release build -> build/llrv
#   make debug        debug build   -> build/llrv-debug
#   make test         unit tests, ELF writer test, emit test, toolchain smoke test
#   make roundtrip    parse + print the census corpus, checked with LLVM
#   make bench-elf    ELF writer replay benchmark (ITERS=50)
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

SRC     := $(shell find src -name '*.odin')
OBJ_SRC := $(wildcard src/obj/*.odin)
RV_SRC  := $(wildcard src/target/rv64/*.odin)
COMMON  := $(wildcard tools/common/*.odin)
TOOLS   := link qemu smoke objtest emittest roundtrip gencases elfbench

.PHONY: all release debug tools test test-unit test-obj test-emit test-smoke roundtrip bench-elf gencases clean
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

test: test-unit test-obj test-emit test-smoke

test-unit:
	@mkdir -p $(B)
	$(ODIN) test tests/unit/encoder -out:$(B)/encoder_test $(FLAGS)
	$(ODIN) test tests/unit/mir -out:$(B)/mir_test $(FLAGS)

test-obj: $(B)/tools/objtest $(B)/obj/hello_gen
	$(B)/tools/objtest

test-emit: $(B)/tools/emittest $(B)/emit/emit_gen
	$(B)/tools/emittest

test-smoke: $(B)/tools/smoke
	$(B)/tools/smoke

roundtrip: $(B)/tools/roundtrip $(B)/llrv-debug
	LLRV=$(B)/llrv-debug $(B)/tools/roundtrip $(CORPUS)

bench-elf: $(B)/tools/elfbench $(B)/elf_replay_bench
	$(B)/tools/elfbench $(ITERS)

gencases: $(B)/tools/gencases
	$(B)/tools/gencases
	$(ODIN) test tests/unit/encoder -out:$(B)/encoder_test $(FLAGS)

clean:
	rm -rf $(B)
