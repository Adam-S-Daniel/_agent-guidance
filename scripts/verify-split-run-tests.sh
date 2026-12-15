#!/usr/bin/env bash
# verify-split-run-tests.sh <old run-tests.sh> — compare `declare -f` of every
# function the old single-file suite defines with what test/run-tests.sh plus
# test/groups/*.sh define now (#757 H9). Each copy is cut just before its
# first top-level call (check_group_coverage), so nothing runs but the
# definitions and the top-level setup above them. Exit 0 only when every
# function, and the list of functions, is identical.
set -euo pipefail
old=$1
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cut_at() { sed '/^check_group_coverage$/,$d' "$1"; }
dump() {  # <file to source> <out>
    ( cd "$work" && HOME="$work/home" TMPDIR="$work" bash -c '
        set +eu
        . "$1" > /dev/null 2>&1
        for f in $(declare -F | awk "{print \$3}" | sort); do declare -f "$f"; done
      ' _ "$1" ) > "$2"
}
mkdir -p "$work/home"
cut_at "$old" > "$work/old.sh"
# The new copy sits beside the real one, so its SCRIPT_DIR finds groups/.
new_copy="$root/test/.verify-run-tests.sh"
cut_at "$root/test/run-tests.sh" > "$new_copy"
trap 'rm -rf "$work" "$new_copy"' EXIT
dump "$work/old.sh" "$work/old.txt"
dump "$new_copy" "$work/new.txt"
n=$(grep -c '^[A-Za-z_][A-Za-z0-9_]* () *$' "$work/old.txt" || true)
if cmp -s "$work/old.txt" "$work/new.txt"; then
    echo "verify-split: all $n functions identical"
else
    diff "$work/old.txt" "$work/new.txt" | head -40
    echo "verify-split: function definitions differ"
    exit 1
fi
