# Build the game with vasm, put it on a bootable floppy image and run it
# in FS-UAE.

# Name of the executable on the disk; s/startup-sequence is generated to run it
EXE_NAME := iso

# Each src/*.s is assembled to an object, then vlink links the objects into
# the executable. Share symbols between files with xdef (export) and xref
# (import); -x makes any other undefined symbol an error at assembly time.
# -kick1hunks and -kick1 keep the output loadable by Kickstart 1.3.
VASM      := vasm/vasmm68k_mot
VASMFLAGS := -Fhunk -kick1hunks -x -nosym -Isrc
# Debug build: keep symbols and add SAS/C line debug hunks for uae-dap
VASMFLAGS_DEBUG := -Fhunk -kick1hunks -x -linedebug -Isrc

VLINK      := vasm/vlink
VLINKFLAGS := -bamigahunk -kick1 -s
VLINKFLAGS_DEBUG := -bamigahunk -kick1

# xdftool (amitools) writes the floppy image and hunktool disassembles
# (with machine68k); they live in a local venv
VENV    := .venv
XDFTOOL := $(VENV)/bin/xdftool

# main.s comes first: the program starts at the first code section linked
MAIN := src/main.s
SRC  := $(MAIN) $(filter-out $(MAIN),$(wildcard src/*.s))
INC  := $(wildcard src/*.i)
OUT := out
DBG := $(OUT)/debug
OBJ     := $(SRC:src/%.s=$(OUT)/obj/%.o)
DBG_OBJ := $(SRC:src/%.s=$(DBG)/obj/%.o)
EXE     := $(OUT)/$(EXE_NAME)
ADF     := $(OUT)/disk1.adf
DBG_EXE := $(DBG)/$(EXE_NAME)
DBG_ADF := $(DBG)/disk1.adf
# Generated, and written to the disk as s/startup-sequence
STARTUP := $(OUT)/disk1/s/startup-sequence

# Everything in amiga/disk1 (if it exists) is copied to the root of the disk
DISK1_DIR   := amiga/disk1
DISK1_TOP   := $(wildcard $(DISK1_DIR)/*)
DISK1_FILES := $(shell find $(DISK1_DIR) -type f 2>/dev/null)

FSUAE     := fs-uae
FSUAE_CFG := iso.fs-uae

.PHONY: all debug run list sections disasm clean tools exe-name FORCE

all: $(ADF)

# Debug disk for uae-dap / nvim-dap
debug: $(DBG_ADF)

$(OUT) $(DBG) $(OUT)/obj $(DBG)/obj $(dir $(STARTUP)):
	mkdir -p $@

# Every object depends on every include file: simple, and assembly is quick
$(OUT)/obj/%.o: src/%.s $(INC) | $(OUT)/obj
	$(VASM) $(VASMFLAGS) -quiet -o $@ $<

$(DBG)/obj/%.o: src/%.s $(INC) | $(DBG)/obj
	$(VASM) $(VASMFLAGS_DEBUG) -quiet -o $@ $<

# Linking also writes a map of the sections, which make sections reads
$(EXE): $(OBJ)
	$(VLINK) $(VLINKFLAGS) -M$@.map -o $@ $^

$(DBG_EXE): $(DBG_OBJ)
	$(VLINK) $(VLINKFLAGS_DEBUG) -M$@.map -o $@ $^

# The startup-sequence runs the executable from the root of the disk. It is
# rewritten only when EXE_NAME changes, so the disks are not rebuilt for nothing
$(STARTUP): FORCE | $(dir $(STARTUP))
	@echo '$(EXE_NAME)' | cmp -s - $@ || echo '$(EXE_NAME)' > $@

FORCE:

# out/disk1.adf from out/$(EXE_NAME), out/debug/disk1.adf from
# out/debug/$(EXE_NAME). makedir s only if amiga/disk1 has no s/ of its own
%/disk1.adf: %/$(EXE_NAME) $(STARTUP) $(DISK1_FILES) | $(XDFTOOL)
	rm -f $@
	$(XDFTOOL) $@ format disk1 + boot install \
		$(foreach f,$(DISK1_TOP),+ write $(f)) \
		$(if $(wildcard $(DISK1_DIR)/s),,+ makedir s) \
		+ write $(STARTUP) s/startup-sequence \
		+ write $<

tools: $(XDFTOOL)

$(XDFTOOL):
	python3 -m venv $(VENV)
	$(VENV)/bin/pip install amitools machine68k

run: $(ADF)
	$(FSUAE) $(FSUAE_CFG)

# Show what is on the floppy image
list: $(ADF)
	$(XDFTOOL) $(ADF) list

# Show the executable's sections, their memory type and sizes
sections: $(EXE) | $(XDFTOOL)
	@$(VENV)/bin/python3 tools/sections.py $(EXE) $(EXE).map

# Disassemble the code. Uses the debug build, which has the same code as
# out/iso but keeps the labels. Pipe it into less: make -s disasm | less
disasm: $(DBG_EXE) | $(XDFTOOL)
	@$(VENV)/bin/hunktool -A info $(DBG_EXE)

# Print EXE_NAME (used by .nvim.lua for the debugger)
exe-name:
	@echo $(EXE_NAME)

clean:
	rm -rf $(OUT)
