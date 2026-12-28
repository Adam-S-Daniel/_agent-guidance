#!/usr/bin/env bash
# persistent-log.sh: append or replace one run's line in a file on a
# persistent/* branch, push it as a fast-forward, retry, and verify.
#
# This is the one tested form of the procedure that
# docs/routines/prompt-audit-sweep.md (steps 0, 6, 7) and
# docs/reference/agent-changelog-routine.md (steps 0, 6, 7) describe.
#
# Usage:
#   persistent-log.sh --branch persistent/<name> --file <path> --key <text> \
#       --line <text> [--create-if-absent] [--remote origin] [--base main] \
#       [--sync-main none|merge|ff] [--precheck <shell command>] \
#       [--live-hours <h> --abandon <text> [--now <ISO time>]]
#
#   --key   fixed text identifying this run's line. A line containing it is
#           replaced (the first one); with none, --line is appended.
#   --line  the full line text (one line, no newline).
#   --create-if-absent
#           create the branch from <remote>/<base> when it does not exist.
#           Without it an absent branch is a failure.
#   --sync-main
#           what to do when the branch exists and <remote>/<base> is ahead:
#           none (default) leaves the branch as is; merge merges
#           <remote>/<base> into it with a normal merge commit (the
#           prompt-audit sweep, step 0); ff fast-forwards it to
#           <remote>/<base> only when the branch is an ancestor of it (the
#           changelog routine, step 0 item 3). A merge that conflicts is a
#           failure; nothing is rebased or forced. In a shallow clone, merge
#           and ff first fetch the full history.
#   --precheck
#           a shell command run inside the temporary checkout on each try,
#           after the sync and before the line is applied, with
#           PERSISTENT_LOG_FILE set to the file's path there. It reads the
#           branch as fetched and may edit the file (for example, mark a dead
#           run `abandoned`); its edit goes in this try's commit. A non-zero
#           exit stops the script with exit 3 and pushes nothing (for
#           example, "another run is in progress").
#   --live-hours, --abandon
#           the routines' "another run is still going" rule, on each try
#           before the line is applied: any other line that says
#           `in progress` and carries a start time (the first
#           `YYYY-MM-DD HH:MMZ` or `YYYY-MM-DDTHH:MMZ` in it) less than
#           <h> hours before --now (default: the current UTC time) stops the
#           script with exit 3, printing `in progress since <that time>` on
#           stdout. An older one has its last `in progress` replaced with
#           <text>, in this try's commit. The line holding --key is skipped.
#
# The caller's working tree, index and current branch are never touched: all
# work is in a temporary detached worktree, removed on exit. Only <file> is
# committed. The push is a plain `git push <remote> HEAD:<branch>`, never
# forced. A rejected or failed push refetches, reapplies the line and tries
# again, 3 tries in all. After a push, the script fetches and runs
# `git merge-base --is-ancestor <sha> <remote>/<branch>`.
#
# Exit: 0 done (the pushed sha is printed), 1 failed after 3 tries or
# verification failed, 2 usage, 3 --precheck refused. Git's own output is
# never shown: it can carry a remote URL with credentials.

set -euo pipefail

usage() {
    echo "usage: persistent-log.sh --branch persistent/<name> --file <path> --key <text> --line <text> [--create-if-absent] [--remote <name>] [--base <branch>] [--sync-main none|merge|ff] [--precheck <cmd>]" >&2
    exit 2
}

branch="" file="" key="" line="" remote="origin" base="main" sync="none" precheck="" create=0
live_hours="" abandon="" now=""
have_key=0 have_line=0
while [[ $# -gt 0 ]]; do
    case "$1" in
        --branch) [[ $# -ge 2 ]] || usage; branch=$2; shift 2 ;;
        --file) [[ $# -ge 2 ]] || usage; file=$2; shift 2 ;;
        --key) [[ $# -ge 2 ]] || usage; key=$2; have_key=1; shift 2 ;;
        --line) [[ $# -ge 2 ]] || usage; line=$2; have_line=1; shift 2 ;;
        --remote) [[ $# -ge 2 ]] || usage; remote=$2; shift 2 ;;
        --base) [[ $# -ge 2 ]] || usage; base=$2; shift 2 ;;
        --sync-main) [[ $# -ge 2 ]] || usage; sync=$2; shift 2 ;;
        --precheck) [[ $# -ge 2 ]] || usage; precheck=$2; shift 2 ;;
        --live-hours) [[ $# -ge 2 ]] || usage; live_hours=$2; shift 2 ;;
        --abandon) [[ $# -ge 2 ]] || usage; abandon=$2; shift 2 ;;
        --now) [[ $# -ge 2 ]] || usage; now=$2; shift 2 ;;
        --create-if-absent) create=1; shift ;;
        *) usage ;;
    esac
done

[[ -n "$branch" && -n "$file" && $have_key -eq 1 && $have_line -eq 1 && -n "$key" && -n "$line" ]] || usage
if [[ "$branch" != persistent/* || "$branch" == "persistent/" ]]; then
    echo "refused: branch must start with persistent/" >&2
    exit 2
fi
case "$sync" in none | merge | ff) ;; *) usage ;; esac
if [[ "$file" == /* || "$file" == ../* || "$file" == */../* || "$file" == */.. || "$file" == .. ]]; then
    echo "refused: --file must be a path inside the repo" >&2
    exit 2
fi
if [[ "$line" == *$'\n'* || "$key" == *$'\n'* ]]; then
    echo "refused: --key and --line must be one line" >&2
    exit 2
fi
if [[ -n "$live_hours" || -n "$abandon" ]]; then
    [[ "$live_hours" =~ ^[1-9][0-9]?$ && -n "$abandon" && "$abandon" != *$'\n'* ]] || usage
    now_s=$(date -u -d "${now:-now}" +%s 2> /dev/null) || { echo "refused: --now is not a time" >&2; exit 2; }
fi
git rev-parse --git-dir > /dev/null 2>&1 || { echo "not inside a git repository" >&2; exit 2; }

tmp=$(mktemp -d)
wt="$tmp/wt"
cleanup() {
    git worktree remove --force "$wt" > /dev/null 2>&1 || true
    git worktree prune > /dev/null 2>&1 || true
    rm -rf "$tmp"
}
trap cleanup EXIT

git worktree add --no-checkout --detach "$wt" HEAD > /dev/null 2>&1 || { echo "failed: cannot create temporary worktree" >&2; exit 1; }

rbranch="refs/remotes/$remote/$branch"
rbase="refs/remotes/$remote/$base"
sha=""

# fetch_all: refresh the branch (when it exists) and the base. Prints
# present or absent; a fetch or ls-remote failure is "error".
fetch_all() {
    local rc=0
    git ls-remote --exit-code --heads "$remote" "refs/heads/$branch" > /dev/null 2>&1 || rc=$?
    if [[ $rc -eq 0 ]]; then
        git fetch --quiet "$remote" "+refs/heads/$branch:$rbranch" > /dev/null 2>&1 || { echo error; return; }
        echo present
    elif [[ $rc -eq 2 ]]; then
        echo absent
    else
        echo error
    fi
}

# The "another run is still going" rule (--live-hours, --abandon).
check_live() {
    local path="$wt/$file" out="$tmp/live" l t
    [[ -n "$live_hours" && -f "$path" ]] || return 0
    : > "$out"
    while IFS= read -r l || [[ -n "$l" ]]; do
        if [[ "$l" == *"in progress"* && "$l" != *"$key"* \
              && "$l" =~ ([0-9]{4}-[0-9]{2}-[0-9]{2})[\ T]([0-9]{2}:[0-9]{2})Z ]]; then
            t=$(date -u -d "${BASH_REMATCH[1]} ${BASH_REMATCH[2]} UTC" +%s 2> /dev/null) || t=""
            if [[ -n "$t" ]]; then
                if (( now_s - t < live_hours * 3600 )); then
                    echo "in progress since ${BASH_REMATCH[1]} ${BASH_REMATCH[2]}Z"
                    echo "refused: another run is in progress" >&2
                    exit 3
                fi
                l="${l%in progress*}${abandon}${l##*in progress}"
            fi
        fi
        printf '%s\n' "$l" >> "$out"
    done < "$path"
    cat "$out" > "$path"
}

apply_line() {
    local path="$wt/$file" out="$tmp/out"
    mkdir -p "$(dirname "$path")"
    if [[ -f "$path" ]] && KEY="$key" awk 'index($0, ENVIRON["KEY"]) { found = 1; exit } END { exit !found }' "$path"; then
        KEY="$key" LINE="$line" awk '
            !done && index($0, ENVIRON["KEY"]) { print ENVIRON["LINE"]; done = 1; next }
            { print }' "$path" > "$out"
    else
        if [[ -f "$path" ]]; then cp "$path" "$out"; else : > "$out"; fi
        if [[ -s "$out" && "$(tail -c1 "$out" | od -An -c | tr -d ' ')" != '\n' ]]; then
            printf '\n' >> "$out"
        fi
        printf '%s\n' "$line" >> "$out"
    fi
    cat "$out" > "$path"
}

for try in 1 2 3; do
    state=$(fetch_all)
    [[ "$state" != error ]] || { echo "try $try: fetch failed" >&2; continue; }
    git fetch --quiet "$remote" "+refs/heads/$base:$rbase" > /dev/null 2>&1 || { echo "try $try: fetch of $base failed" >&2; continue; }

    # A shallow clone (cloud sessions start with one) hides the history the
    # two branches share, so a clean sync looks like a conflict (2026-12-28).
    if [[ "$state" == present && "$sync" != none && "$(git rev-parse --is-shallow-repository)" == true ]]; then
        git fetch --quiet --unshallow "$remote" "+refs/heads/$branch:$rbranch" "+refs/heads/$base:$rbase" > /dev/null 2>&1 \
            || { echo "try $try: could not fetch the full history" >&2; continue; }
    fi

    if [[ "$state" == present ]]; then
        start=$rbranch
    elif [[ $create -eq 1 ]]; then
        start=$rbase
    else
        echo "failed: $remote/$branch does not exist (use --create-if-absent)" >&2
        exit 1
    fi
    git -C "$wt" reset --hard --quiet "$start" > /dev/null 2>&1 || { echo "try $try: checkout failed" >&2; continue; }

    if [[ "$state" == present && "$sync" != none ]] && ! git -C "$wt" merge-base --is-ancestor "$rbase" HEAD; then
        if [[ "$sync" == merge ]]; then
            if ! git -C "$wt" merge --no-edit --no-ff --quiet "$rbase" > /dev/null 2>&1; then
                git -C "$wt" merge --abort > /dev/null 2>&1 || true
                echo "failed: merging $remote/$base into $branch conflicts" >&2
                exit 1
            fi
        elif git -C "$wt" merge-base --is-ancestor HEAD "$rbase"; then
            git -C "$wt" reset --hard --quiet "$rbase" > /dev/null 2>&1
        fi
    fi

    if [[ -n "$precheck" ]]; then
        pc=0
        (cd "$wt" && PERSISTENT_LOG_FILE="$file" bash -c "$precheck") || pc=$?
        if [[ $pc -ne 0 ]]; then
            echo "refused: --precheck exited $pc" >&2
            exit 3
        fi
    fi

    check_live
    apply_line
    git -C "$wt" add -- "$file" > /dev/null 2>&1
    if ! git -C "$wt" diff --cached --quiet -- "$file"; then
        git -C "$wt" commit --quiet -m "Update $file on $branch" -- "$file" > /dev/null 2>&1 \
            || { echo "failed: commit refused" >&2; exit 1; }
    fi
    sha=$(git -C "$wt" rev-parse HEAD)

    if git -C "$wt" push --quiet "$remote" "HEAD:refs/heads/$branch" > /dev/null 2>&1; then
        fetch_all > /dev/null
        if git merge-base --is-ancestor "$sha" "$rbranch" 2> /dev/null; then
            echo "$sha"
            exit 0
        fi
        echo "failed: $sha is not an ancestor of $remote/$branch after the push" >&2
        exit 1
    fi
    echo "try $try: push rejected or failed" >&2
done

echo "failed: could not update $branch after 3 tries" >&2
exit 1
