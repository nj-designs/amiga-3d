# Build the game with vasm, put it on a bootable floppy image and run it
# in FS-UAE.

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
# disk1/s/startup-sequence runs "iso" from the root of the boot disk
EXE     := $(OUT)/iso
ADF     := $(OUT)/disk1.adf
DBG_EXE := $(DBG)/iso
DBG_ADF := $(DBG)/disk1.adf

# Everything in amiga/disk1 is copied to the root of the disk
DISK1_DIR   := amiga/disk1
DISK1_TOP   := $(wildcard $(DISK1_DIR)/*)
DISK1_FILES := $(shell find $(DISK1_DIR) -type f)

FSUAE     := fs-uae
FSUAE_CFG := iso.fs-uae

.PHONY: all debug run list sections disasm clean tools

all: $(ADF)

# Debug disk for uae-dap / nvim-dap
debug: $(DBG_ADF)

$(OUT) $(DBG):
	mkdir -p $@

$(EXE): $(SRC) $(INC) | $(OUT)
	$(VASM) $(VASMFLAGS) -o $@ $<

$(DBG_EXE): $(SRC) $(INC) | $(DBG)
	$(VASM) $(VASMFLAGS_DEBUG) -o $@ $<

# out/disk1.adf from out/iso, out/debug/disk1.adf from out/debug/iso
%/disk1.adf: %/iso $(DISK1_FILES) | $(XDFTOOL)
	rm -f $@
	$(XDFTOOL) $@ format disk1 + boot install \
		$(foreach f,$(DISK1_TOP),+ write $(f)) \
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

clean:
	rm -rf $(OUT)
