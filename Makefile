# Build the game with vasm, put it on a bootable floppy image and run it
# in FS-UAE.

VASM      := vasm/vasmm68k_mot
VASMFLAGS := -Fhunkexe -kick1hunks -nosym

# xdftool (amitools) writes the floppy image; it lives in a local venv
VENV    := .venv
XDFTOOL := $(VENV)/bin/xdftool

SRC := src/main.s
OUT := out
# disk1/s/startup-sequence runs "iso" from the root of the boot disk
EXE := $(OUT)/iso
ADF := $(OUT)/disk1.adf

# Everything in amiga/disk1 is copied to the root of the disk
DISK1_DIR   := amiga/disk1
DISK1_TOP   := $(wildcard $(DISK1_DIR)/*)
DISK1_FILES := $(shell find $(DISK1_DIR) -type f)

FSUAE     := fs-uae
FSUAE_CFG := iso.fs-uae

.PHONY: all run list clean tools

all: $(ADF)

$(OUT):
	mkdir -p $@

$(EXE): $(SRC) | $(OUT)
	$(VASM) $(VASMFLAGS) -o $@ $<

$(ADF): $(EXE) $(DISK1_FILES) | $(XDFTOOL)
	rm -f $@
	$(XDFTOOL) $@ format disk1 + boot install \
		$(foreach f,$(DISK1_TOP),+ write $(f)) \
		+ write $(EXE)

tools: $(XDFTOOL)

$(XDFTOOL):
	python3 -m venv $(VENV)
	$(VENV)/bin/pip install amitools

run: $(ADF)
	$(FSUAE) $(FSUAE_CFG)

# Show what is on the floppy image
list: $(ADF)
	$(XDFTOOL) $(ADF) list

clean:
	rm -rf $(OUT)
