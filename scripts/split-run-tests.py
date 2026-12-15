#!/usr/bin/env python3
"""split-run-tests.py: move each test group's test_* functions out of
test/run-tests.sh into test/groups/<group>.sh (#757 H9).

The split is mechanical, so it is a script that can be rerun and reviewed
rather than a hand edit. For every name listed in a GROUP_<group>=( ... )
array, it moves the function's definition, with the comment lines directly
above it, into test/groups/<group>.sh, keeping the order the functions had
in run-tests.sh. Everything else stays where it was:
  - helpers, fixtures and mocks used by several groups;
  - top-level code;
  - the GROUP_ arrays;
  - the runner.
run-tests.sh sources every test/groups/*.sh before it checks group coverage.

A function starts at its one column-0 `name() {` line and ends at the
first bare `}` line whose prefix, sourced alone, gives exactly the
`declare -f` text bash holds for that function from the whole file. So bash's
own parser, not a line scan, decides every boundary, and a heredoc or quoted
string holding a bare `}` cannot cut a function short.
verify-split-run-tests.sh then compares every function before and after.

Usage: scripts/split-run-tests.py [<repo root>]   (default: the current directory)
"""
import os
import re
import subprocess
import sys
import tempfile

root = sys.argv[1] if len(sys.argv) > 1 else "."
path = os.path.join(root, "test", "run-tests.sh")
lines = open(path, encoding="utf-8").read().split("\n")

# Which group runs each function.
group_of = {}
i = 0
while i < len(lines):
    m = re.fullmatch(r"GROUP_([a-z0-9_]+)=\(", lines[i])
    if m:
        j = i + 1
        while lines[j] != ")":
            name = lines[j].strip()
            if name and not name.startswith("#"):
                if name in group_of:
                    sys.exit(f"{name} is in two groups")
                group_of[name] = m.group(1)
            j += 1
        i = j
    i += 1

# The canonical text bash holds for every function, from a copy cut before
# the first top-level call, sourced in a scratch directory.
DUMP = 'for f in $(declare -F | awk \'{print $3}\'); do declare -f "$f"; echo "\x1e$f"; done'


def defined(text, tmp):
    """{name: `declare -f name`} for every function `text` defines."""
    src = os.path.join(tmp, "snippet.sh")
    with open(src, "w", encoding="utf-8") as fh:
        fh.write(text + "\n")
    res = subprocess.run(
        ["bash", "-c", '. "$1" >/dev/null 2>&1; ' + DUMP, "_", src],
        cwd=tmp, env={**os.environ, "HOME": tmp, "TMPDIR": tmp},
        capture_output=True, text=True, check=False,
    )
    names = re.findall(r"\x1e([A-Za-z_][A-Za-z0-9_]*)\n", res.stdout)
    texts = re.split(r"\x1e[A-Za-z_][A-Za-z0-9_]*\n", res.stdout)
    return dict(zip(names, texts))


tmp = tempfile.mkdtemp()  # removed at exit below
canon = defined("\n".join(lines[: lines.index("check_group_coverage")]), tmp)

# Each moved function's extent: its comment block, then name() { ... }, the
# end being the first bare `}` whose prefix bash reads as exactly that function.
moves = []  # (start, end exclusive, name, group)
for name, group in group_of.items():
    heads = [k for k, l in enumerate(lines) if re.match(re.escape(name) + r"\(\) *\{", l)]
    if len(heads) != 1:
        sys.exit(f"{name}: {len(heads)} column-0 definitions")
    i = heads[0]
    end = None
    for k in range(i + 1, len(lines)):
        if lines[k] != "}":
            continue
        if defined("\n".join(lines[i : k + 1]), tmp).get(name) == canon.get(name):
            end = k
            break
    if end is None:
        sys.exit(f"{name}: no end matches bash's own definition")
    start = i
    while start > 0 and lines[start - 1].startswith("#"):
        start -= 1
    moves.append((start, end + 1, name, group))
moves.sort()

found = {name for _, _, name, _ in moves}
missing = sorted(set(group_of) - found)
if missing:
    sys.exit("listed in a group but no definition found: " + " ".join(missing))

# Write each group's file, functions in their run-tests.sh order.
out = {}
for start, end, _name, group in moves:
    out.setdefault(group, []).append("\n".join(lines[start:end]))
gdir = os.path.join(root, "test", "groups")
os.makedirs(gdir, exist_ok=True)
for group, chunks in sorted(out.items()):
    head = (
        "# shellcheck shell=bash\n"
        f"# The {group} group's tests, sourced by test/run-tests.sh, which owns the\n"
        "# fixtures, helpers and globals they use. Split out of run-tests.sh by\n"
        "# scripts/split-run-tests.py (#757 H9); the group's run order is its\n"
        f"# GROUP_{group} array in run-tests.sh.\n"
    )
    with open(os.path.join(gdir, f"{group}.sh"), "w", encoding="utf-8") as fh:
        fh.write(head + "\n" + "\n\n".join(chunks) + "\n")

# Remove the moved blocks, and the blank line each one leaves doubled.
drop = set()
for start, end, _, _ in moves:
    drop.update(range(start, end))
    if end < len(lines) and lines[end] == "" and (start == 0 or lines[start - 1] == ""):
        drop.add(end)
kept = [l for k, l in enumerate(lines) if k not in drop]

# Source the group files just before the group lists.
anchor = kept.index("TEST_GROUPS=(")
while anchor > 0 and kept[anchor - 1].startswith("#"):
    anchor -= 1
source = [
    "# Each group's test_* functions live in test/groups/<group>.sh (#757 H9);",
    "# this file keeps the fixtures, helpers and globals they share, and the",
    "# runner. Sourced before the coverage check, which reads `declare -F`.",
    'for __group_file in "$SCRIPT_DIR"/groups/*.sh; do',
    "    # shellcheck source=/dev/null",
    '    . "$__group_file"',
    "done",
    "unset __group_file",
    "",
]
kept[anchor:anchor] = source
open(path, "w", encoding="utf-8").write("\n".join(kept))
# declare -f cannot see this: BASH_SOURCE and LINENO name the file and line
# a function is defined in, so after a move they mean the group file.
for start, end, name, _group in moves:
    if re.search(r"BASH_SOURCE|LINENO", "\n".join(lines[start:end])):
        print(f"check by hand: {name} reads BASH_SOURCE or LINENO, which now name its group file")
print(f"moved {len(moves)} functions into {len(out)} files; run-tests.sh: {len(lines)} -> {len(kept)} lines")

import shutil
shutil.rmtree(tmp, ignore_errors=True)
