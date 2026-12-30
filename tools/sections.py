"""Show the sections of an Amiga executable: name, hunk type, memory and size.

Usage: sections.py EXE -- VASM_COMMAND...

Section names and exact sizes come from vasm's summary (VASM_COMMAND is run
with its output sent to /dev/null). Hunk types and chip/any memory come from
the built executable, read with amitools' hunktool. Hunk sizes are padded to
whole longwords, so they can be a little larger than vasm's.
"""

import os
import re
import subprocess
import sys

exe, sep, vasm = sys.argv[1], sys.argv[2], sys.argv[3:]
if sep != "--" or not vasm:
    sys.exit(__doc__)

# vasm: "code(acrx2):          1390 bytes"
summary = subprocess.run(vasm, capture_output=True, text=True, check=True).stdout
sections = re.findall(r"^(\S+)\((\w+)\):\s+(\d+) bytes", summary, re.M)

# hunktool: "#002  DATA   size 0000097c  alloc size (chip) 0000097c ..."
hunktool = os.path.join(os.path.dirname(sys.executable), "hunktool")
info = subprocess.run([hunktool, "-b", "info", exe], capture_output=True, text=True, check=True).stdout
hunks = re.findall(r"#(\d+)\s+(\w+)\s+size ([0-9a-f]+)\s+alloc size (\(\w+\) )?", info)

if len(sections) != len(hunks):
    sys.exit(f"vasm lists {len(sections)} sections but {exe} has {len(hunks)} hunks")

print(f"{'#':>2}  {'section':<12}{'type':<6}{'memory':<8}{'bytes':>8}  {'hunk size':>9}")
totals = {}
for (name, _attrs, size), (num, kind, hsize, mem) in zip(sections, hunks):
    memory = mem.strip(" ()") or "any"
    hunk_bytes = int(hsize, 16)
    totals[memory] = totals.get(memory, 0) + hunk_bytes
    print(f"{int(num):>2}  {name:<12}{kind:<6}{memory:<8}{int(size):>8}  {hunk_bytes:>9}")

print()
for memory, total in sorted(totals.items()):
    print(f"{memory} memory needed: {total} bytes ({total / 1024:.1f} KiB)")
print(f"file size: {os.path.getsize(exe)} bytes")
