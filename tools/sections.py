"""Show the sections of an Amiga executable: name, hunk type, memory and size.

Usage: sections.py EXE MAP

Section names, and how much of each section every source file supplies,
come from the map vlink writes when linking (vlink -M). Hunk types and
chip/any memory come from the built executable, read with amitools' hunktool.
"""

import os
import re
import subprocess
import sys

if len(sys.argv) != 3:
    sys.exit(__doc__)
exe, mapfile = sys.argv[1:]

# vlink map, "Section mapping" part:
#   00000000 code  (size 570)
#            00000000 - 00000570 main.s(code)
sections = []
with open(mapfile) as f:
    text = f.read()
mapping = text.split("Section mapping", 1)[-1]
for line in mapping.splitlines():
    if m := re.match(r"\s+[0-9a-f]+ (\S+)\s+\(size ([0-9a-f]+)", line):
        sections.append({"name": m[1], "size": int(m[2], 16), "files": []})
    elif m := re.match(r"\s+([0-9a-f]+) - ([0-9a-f]+) (.+)\((\S+)\)$", line):
        size = int(m[2], 16) - int(m[1], 16)
        sections[-1]["files"].append((m[3], size))

# hunktool: "#002  DATA   size 0000097c  alloc size (chip) 0000097c ..."
hunktool = os.path.join(os.path.dirname(sys.executable), "hunktool")
info = subprocess.run([hunktool, "-b", "info", exe], capture_output=True, text=True, check=True).stdout
hunks = re.findall(r"#(\d+)\s+(\w+)\s+size ([0-9a-f]+)\s+alloc size (\(\w+\) )?", info)

if len(sections) != len(hunks):
    sys.exit(f"{mapfile} lists {len(sections)} sections but {exe} has {len(hunks)} hunks")

print(f"{'#':>2}  {'section':<12}{'type':<6}{'memory':<8}{'bytes':>8}  from")
totals = {}
for section, (num, kind, hsize, mem) in zip(sections, hunks):
    memory = mem.strip(" ()") or "any"
    hunk_bytes = int(hsize, 16)
    totals[memory] = totals.get(memory, 0) + hunk_bytes
    files = ", ".join(f"{name} {size}" for name, size in section["files"])
    print(f"{int(num):>2}  {section['name']:<12}{kind:<6}{memory:<8}{hunk_bytes:>8}  {files}")

print()
for memory, total in sorted(totals.items()):
    print(f"{memory} memory needed: {total} bytes ({total / 1024:.1f} KiB)")
print(f"file size: {os.path.getsize(exe)} bytes")
