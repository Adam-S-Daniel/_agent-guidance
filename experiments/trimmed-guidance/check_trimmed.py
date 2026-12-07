#!/usr/bin/env python3
"""Check base-trimmed.md against base.md (stdlib only, deterministic).

Usage: check_trimmed.py [trimmed.md] [base.md]
"""
import os
import sys

FINAL = "## Rules a hook or check enforces"
MARKER = "guidance-marker: fleet-full"

here = os.path.dirname(os.path.abspath(__file__))
trimmed_path = sys.argv[1] if len(sys.argv) > 1 else os.path.join(here, "base-trimmed.md")
base_path = sys.argv[2] if len(sys.argv) > 2 else os.path.join(here, "..", "..", "agents-md", "base.md")

raw = open(trimmed_path, "rb").read()
trimmed = raw.decode("utf-8").split("\n")
base = open(base_path, encoding="utf-8").read().split("\n")
base_lines = set(base)
base_heads = [l for l in base if l.startswith("## ")]

errors = []
if FINAL not in trimmed:
    errors.append("missing final heading: " + FINAL)
    cut = len(trimmed)
else:
    cut = len(trimmed) - 1 - trimmed[::-1].index(FINAL)
above = trimmed[:cut]

for n, l in enumerate(above, 1):
    if l.strip() and l not in base_lines:
        errors.append("line %d not verbatim in base.md: %r" % (n, l[:80]))
if not any(l.startswith(MARKER) for l in above):
    errors.append("guidance-marker line missing")
heads = [l for l in above if l.startswith("## ")]
pos = -1
for h in heads:
    if h not in base_heads:
        errors.append("heading not in base.md: %r" % h)
        continue
    p = base_heads.index(h)
    if p <= pos:
        errors.append("heading out of base.md order: %r" % h)
    pos = p

above_bytes = len("\n".join(above).encode("utf-8")) + 1
print("total bytes: %d" % len(raw))
print("bytes above final heading: %d" % above_bytes)
print("line count: %d" % len(trimmed))
for e in errors:
    print("FAIL:", e)
sys.exit(1 if errors else 0)
