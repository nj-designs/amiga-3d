# Build the game with vasm and run it in FS-UAE.

VASM      := vasm/vasmm68k_mot
VASMFLAGS := -Fhunkexe -kick1hunks -nosym

SRC := src/main.s
# startup-sequence runs "iso" from the emulated hard drive (amiga/)
EXE := amiga/iso

FSUAE     := fs-uae
FSUAE_CFG := iso.fs-uae

.PHONY: all run clean

all: $(EXE)

$(EXE): $(SRC)
	$(VASM) $(VASMFLAGS) -o $@ $<

run: $(EXE)
	$(FSUAE) $(FSUAE_CFG)

clean:
	rm -f $(EXE)
