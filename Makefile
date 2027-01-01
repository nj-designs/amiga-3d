# Build the game with vasm, put it on a bootable floppy image and run it
# in FS-UAE.

# The game to build: its sources are in src/$(GAME_NAME)/ and its output in
# out/$(GAME_NAME)/. Also the name of the executable on the disk;
# s/startup-sequence is generated to run it. Build another game with
# make GAME_NAME=name
GAME_NAME := jetman
GAME_SRC_DIR := src/$(GAME_NAME)

# Includes: -Isrc/inc for shared ones, named with their library
# (include "common/inc/amiga-hw.i"), and the game's own folder for its .i files
INCFLAGS := -Isrc/inc -I$(GAME_SRC_DIR)

# Each $(GAME_SRC_DIR)/*.s is assembled to an object, then vlink links the objects into
# the executable. Share symbols between files with xdef (export) and xref
# (import); -x makes any other undefined symbol an error at assembly time.
# -kick1hunks and -kick1 keep the output loadable by Kickstart 1.3.
VASM      := vasm/vasmm68k_mot
VASMFLAGS := -Fhunk -kick1hunks -x -nosym $(INCFLAGS)
# Debug build: keep symbols and add SAS/C line debug hunks for uae-dap
VASMFLAGS_DEBUG := -Fhunk -kick1hunks -x -linedebug $(INCFLAGS)

VLINK      := vasm/vlink
VLINKFLAGS := -bamigahunk -kick1 -s
VLINKFLAGS_DEBUG := -bamigahunk -kick1

# xdftool (amitools) writes the floppy image and hunktool disassembles
# (with machine68k); they live in a local venv
VENV    := .venv
XDFTOOL := $(VENV)/bin/xdftool

# main.s comes first: the program starts at the first code section linked
MAIN := $(GAME_SRC_DIR)/main.s
SRC  := $(MAIN) $(filter-out $(MAIN),$(wildcard $(GAME_SRC_DIR)/*.s))
INC  := $(wildcard $(GAME_SRC_DIR)/*.i) $(shell find src/inc -name '*.i' 2>/dev/null)
OUT := out/$(GAME_NAME)
DBG := $(OUT)/debug
OBJ     := $(SRC:$(GAME_SRC_DIR)/%.s=$(OUT)/obj/%.o)
DBG_OBJ := $(SRC:$(GAME_SRC_DIR)/%.s=$(DBG)/obj/%.o)
EXE     := $(OUT)/$(GAME_NAME)
ADF     := $(OUT)/disk1.adf
DBG_EXE := $(DBG)/$(GAME_NAME)
DBG_ADF := $(DBG)/disk1.adf
# Generated, and written to the disk as s/startup-sequence
STARTUP := $(OUT)/disk1/s/startup-sequence

# Everything in amiga/disk1 (if it exists) is copied to the root of the disk
DISK1_DIR   := amiga/disk1
DISK1_TOP   := $(wildcard $(DISK1_DIR)/*)
DISK1_FILES := $(shell find $(DISK1_DIR) -type f 2>/dev/null)

FSUAE     := fs-uae
FSUAE_CFG := iso.fs-uae

.PHONY: all debug run list sections disasm clean clean-all tools exe-name assets FORCE

all: $(ADF)

# Debug disk for uae-dap / nvim-dap
debug: $(DBG_ADF)

$(OUT) $(DBG) $(OUT)/obj $(DBG)/obj $(dir $(STARTUP)):
	mkdir -p $@

# Every object depends on every include file: simple, and assembly is quick
$(OUT)/obj/%.o: $(GAME_SRC_DIR)/%.s $(INC) | $(OUT)/obj
	$(VASM) $(VASMFLAGS) -quiet -o $@ $<

$(DBG)/obj/%.o: $(GAME_SRC_DIR)/%.s $(INC) | $(DBG)/obj
	$(VASM) $(VASMFLAGS_DEBUG) -quiet -o $@ $<

# Linking also writes a map of the sections, which make sections reads
$(EXE): $(OBJ)
	$(VLINK) $(VLINKFLAGS) -M$@.map -o $@ $^

$(DBG_EXE): $(DBG_OBJ)
	$(VLINK) $(VLINKFLAGS_DEBUG) -M$@.map -o $@ $^

# The startup-sequence runs the executable from the root of the disk. It is
# rewritten only when GAME_NAME changes, so the disks are not rebuilt for nothing
$(STARTUP): FORCE | $(dir $(STARTUP))
	@echo '$(GAME_NAME)' | cmp -s - $@ || echo '$(GAME_NAME)' > $@

FORCE:

# out/<game>/disk1.adf from out/<game>/<game>, and the same under
# out/<game>/debug/. makedir s only if amiga/disk1 has no s/ of its own
%/disk1.adf: %/$(GAME_NAME) $(STARTUP) $(DISK1_FILES) | $(XDFTOOL)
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

# The game's floppy overrides the one in $(FSUAE_CFG)
run: $(ADF)
	$(FSUAE) $(FSUAE_CFG) --floppy_drive_0=$(ADF)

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

# Regenerate jetman's bobs.bin and bobs.i from assets/png/ (needs Pillow and
# numpy). Not part of the build: run it after editing a PNG, then commit both.
assets:
	python3 assets/convert.py src/jetman

# Print GAME_NAME (used by .nvim.lua for the debugger)
exe-name:
	@echo $(GAME_NAME)

# Deletes this game's output; make clean-all deletes out/ for every game
clean:
	rm -rf $(OUT)

clean-all:
	rm -rf out
