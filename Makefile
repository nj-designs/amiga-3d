# Build the game with vasm, put it on a bootable floppy image and run it
# in FS-UAE.

# Name of the executable on the disk; s/startup-sequence is generated to run it
EXE_NAME := iso

VASM      := vasm/vasmm68k_mot
VASMFLAGS := -Fhunkexe -kick1hunks -nosym -Isrc
# Debug build: keep symbols and add SAS/C line debug hunks for uae-dap
VASMFLAGS_DEBUG := -Fhunkexe -kick1hunks -linedebug -Isrc

# xdftool (amitools) writes the floppy image and hunktool disassembles
# (with machine68k); they live in a local venv
VENV    := .venv
XDFTOOL := $(VENV)/bin/xdftool

SRC := src/main.s
INC := $(wildcard src/*.i)
OUT := out
DBG := $(OUT)/debug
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

$(OUT) $(DBG) $(dir $(STARTUP)):
	mkdir -p $@

$(EXE): $(SRC) $(INC) | $(OUT)
	$(VASM) $(VASMFLAGS) -o $@ $<

$(DBG_EXE): $(SRC) $(INC) | $(DBG)
	$(VASM) $(VASMFLAGS_DEBUG) -o $@ $<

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
	@$(VENV)/bin/python3 tools/sections.py $(EXE) -- \
		$(VASM) $(VASMFLAGS) -o /dev/null $(SRC)

# Disassemble the code. Uses the debug build, which has the same code as
# out/iso but keeps the labels. Pipe it into less: make -s disasm | less
disasm: $(DBG_EXE) | $(XDFTOOL)
	@$(VENV)/bin/hunktool -A info $(DBG_EXE)

# Print EXE_NAME (used by .nvim.lua for the debugger)
exe-name:
	@echo $(EXE_NAME)

clean:
	rm -rf $(OUT)
