#!/usr/bin/env bash
set -euo pipefail
#
# run-tests.sh — Integration tests for the sync and drift-report scripts.
#
# Creates mock git repos and a fake `gh` CLI to validate the full pipeline
# without needing GitHub access.
#
# Runs as independent groups in parallel (see "Groups" at the bottom):
#   TEST_JOBS=N       run at most N groups at once (default: one per CPU;
#                     TEST_JOBS=1 runs them one after another)
#   TEST_GROUP=<name> run just that one group, in this process
#   TEST_GROUPS_ONLY="<name> <name> ..."
#                     run only these groups (space-separated), through the
#                     same parallel parent; unset or empty runs every group.
#                     CI's `suite` matrix shards the suite this way.
#   --list-groups     print the groups this invocation would run, one per
#                     line, and exit: every group, or the TEST_GROUPS_ONLY
#                     selection when that is set. scripts/check-ci-shards.js
#                     reads the canonical list this way rather than parsing
#                     this file.
#   BASH32=<path>     use this Bash 3.2 executable for the receipt compatibility
#                     matrix; otherwise look for bash3.2 on PATH. The matrix
#                     explicitly skips when neither executable is available.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
TEST_DIR=$(mktemp -d)
PASS=0
FAIL=0

trap 'rm -rf "$TEST_DIR"' EXIT

# These tests must never reach the network. sync.sh rewrites each clone's
# `origin` to https://github.com/<repo> whenever GH_TOKEN is set, so an
# ambient token in a developer's shell silently redirects every push away from
# the mock bare repos and out to real GitHub — the suite then fails with
# "access denied"/403 noise that looks like a code regression and is not. CI
# never exports a plain GH_TOKEN (only GH_TOKEN_<OWNER>), so this only ever
# bit local runs; unsetting both here makes the run deterministic everywhere.
unset GH_TOKEN GITHUB_TOKEN

# sync.sh retries a failed per-repo read after 2, 4 and 8 seconds; a test never
# sleeps, so the delays are zero here.
export SYNC_READ_RETRY_DELAYS="0 0 0"

# A runner started by a test must not append to the owner's agent-checks run
# log; the run-log tests point AGENT_CHECKS_LOG at a temp file themselves.
export AGENT_CHECKS_LOG=off

# Nor may its local-identity check depend on the machine the suite runs on:
# generic names are never checked, so only a test that sets both to a
# fictional identity of its own sees a refusal.
export AGENT_CHECKS_LOCAL_USER=root AGENT_CHECKS_LOCAL_HOST=localhost

# Nor may the privacy check read a denylist from the machine the suite runs on:
# point it at a file that does not exist (the privacy tests set their own).
export PRIVACY_DENYLIST_FILE="$TEST_DIR/no-privacy-denylist"
unset PRIVACY_DENYLIST

# fleet-memory.sh's hosted-session git-hooks step (ADR 0021 addendum) edits the
# system or global git config when CLAUDE_CODE_REMOTE is set, as it is in a
# cloud container that runs this suite. No test but test_fleet_memory_git_hooks
# may do that, and it clears this itself.
export FLEET_GIT_HOOKS=off

# Nor may it install markdown-it from npm for its dated-phrasing warning pass:
# point the pass at a directory with no markdown-it, so it prints its one
# "could not be loaded" warning. The dated-phrasing tests point it at the
# copy CI's `npm ci` puts in this repo's node_modules themselves.
export AGENT_CHECKS_DATED_PHRASING_MODULES="$TEST_DIR/no-markdown-it"

# Nor may its lint pass run a linter the suite's machine happens to have, or
# download one: it is off here, and test_agent_checks_lint turns it on with stub
# tools on an isolated PATH.
export AGENT_CHECKS_LINT=off

# Nor may it install zizmor from PyPI for gha-template-injection: point it at
# a path with no zizmor, so a run over a workflow file warns (or, under
# GITHUB_ACTIONS, refuses) without the network. test_agent_checks_gha_injection
# points it at a stub of its own.
export AGENT_CHECKS_ZIZMOR="$TEST_DIR/no-zizmor"

# A slim cloud environment sets this to opt out of the full guidance, which
# would make every hook run under test skip the install it is asserting. The
# tests of the opt-out set it themselves.
unset FLEET_GUIDANCE_SKIP

# A stamp exported in the developer's shell would otherwise skew the older
# fleet-memory tests that never set it.
unset FLEET_GUIDANCE_PAYLOAD_STAMP

# Mirrors of sync.sh's delivery paths, so an assertion names the artifact it
# means rather than the directory several artifacts share.
HOOK_REL_PATH_T=".claude/hooks/skills-bootstrap.sh"
FLEET_HOOK_REL_PATH_T=".claude/hooks/fleet-memory.sh"
FLEET_PAYLOAD_REL_PATH_T=".claude/hooks/fleet-guidance.md"
GREC_REL_PATH_T=".claude/hooks/guidance-load-record.sh"

# ── Helpers ────────────────────────────────────────────────────────────────

pass() { PASS=$((PASS + 1)); echo "  PASS: $1"; }
fail() { FAIL=$((FAIL + 1)); echo "  FAIL: $1"; }
# `--` before the pattern, in both. Without it grep parses a needle that starts
# with a dash as an OPTION: it then exits 2, and 2>/dev/null turns that into
# "no match" — which fails an assert_contains loudly but passes every
# assert_not_contains SILENTLY, making the assertion vacuous. Caught by a
# negative assertion on "--match-head-commit"; the older " --squash" one reads
# as deliberate but only avoids the bug by starting with a space.
assert_contains() {
    if grep -qF -- "$2" "$1" 2>/dev/null; then pass "$3"; else fail "$3 — expected '$2' in $1"; fi
}
assert_not_contains() {
    if grep -qF -- "$2" "$1" 2>/dev/null; then fail "$3 — did not expect '$2' in $1"; else pass "$3"; fi
}
# THE NEEDLE THAT CANNOT MATCH THE TEXT IT GUARDS, closed structurally. The
# two above are `grep -F` over a file, so a needle only ever matches inside ONE
# line — and everything they guard here is hard-wrapped: a PR body, a commit
# message, a block comment. A sentence that spans a wrap therefore matches
# nothing in either version of the file, which fails an `assert_contains`
# loudly and passes every `assert_not_contains` SILENTLY.
#
# Measured, on the assertion named after the sentence it forbids:
# `assert_not_contains "$msg" "so the pin does not move and"` guards a commit
# body reading "...so the primary's pin does not\nmove and every digest...".
# The realistic one-word regression — `sed "s/so the primary.s pin does not/so
# the pin does not/"` on the claims library — reproduces EXACTLY the forbidden
# sentence, and test_bump_format_and_federated came back 19 passed / 0 failed,
# EXIT 0. Only a two-part edit that also unwrapped the line reddened it.
#
# So these two flatten BOTH sides first: every run of whitespace becomes one
# space, and a comment marker opening a line is dropped, because neither is
# part of the sentence a reader would quote. A wrap can then no longer hide a
# claim, and a needle no longer has to be typed to the width of the file it
# greps. Use them for prose — a body, a title, a commit message, a comment —
# and keep `assert_contains` for anything where the line structure IS the
# thing under test (a bullet, a log line, a fenced command).
_flatten_prose() {   # <file> — writes that file back as one flat line
    sed -e 's/^[[:space:]]*#[[:space:]]\{0,1\}//' < "$1" | tr -s '[:space:]' ' '
}
assert_prose_contains() {
    local hay needle
    hay=$(_flatten_prose "$1")
    needle=$(printf '%s' "$2" | tr -s '[:space:]' ' ')
    if [[ "$hay" == *"$needle"* ]]; then pass "$3"; else fail "$3 — expected '$2' in $1, unwrapped"; fi
}
assert_prose_omits() {
    local hay needle
    hay=$(_flatten_prose "$1")
    needle=$(printf '%s' "$2" | tr -s '[:space:]' ' ')
    if [[ "$hay" == *"$needle"* ]]; then fail "$3 — did not expect '$2' in $1, unwrapped"; else pass "$3"; fi
}
# scoped_flag_pair — the library's own SCOPED_FLAG_PAIR, read out of the file
# rather than re-typed here. Every needle that guards a sentence about the two
# scoped flags is built from this, so a reworded pair moves the claim and its
# guard together instead of leaving a guard matching a string nothing prints —
# which is the failure this branch has been closing one instance at a time.
scoped_flag_pair() {
    bash -c 'source "$1"; printf "%s" "$SCOPED_FLAG_PAIR"' _ "$REPO_ROOT/scripts/lib/bump-pr-claims.sh"
}
# degraded_fed_remedy_text <listed-source-count> <primary registry> — the same,
# for the two arms of the degraded per-repo annotation's remedy. Derived for
# the direction that matters: the self-federating lane FORBIDS the actionable
# arm, and a re-typed negative needle goes green the moment the sentence is
# reworded — which, with a gate slipping at the same time, is the two-part
# edit this branch keeps meeting.
degraded_fed_remedy_text() {
    bash -c 'source "$1"; degraded_fed_remedy "$2" "$3"' _ \
        "$REPO_ROOT/scripts/lib/bump-pr-claims.sh" "$1" "$2"
}
# self_named_log_line_text <scoped true|false> <lock path> <registry> — and the
# same for the self-named log line, whose two branches a lane has to tell
# apart. log() output is the one artifact the cross product's CLOSURE check
# cannot account for claim by claim, so a hand-copied needle here has nothing
# behind it: reword the scoped branch and the assertion forbidding it in the
# DEGRADED lane passes over a run printing it.
self_named_log_line_text() {
    bash -c 'source "$1"; self_named_log_line "$2" "$3" "$4"' _ \
        "$REPO_ROOT/scripts/lib/bump-pr-claims.sh" "$1" "$2" "$3"
}
# assert_scoped_line <file> <anchor> <needle> <label> — <needle> must appear on
# a LINE THAT ALSO CARRIES <anchor>, never merely somewhere in the file.
#
# What it is guarding against is a "quotes the reason" assertion drifting into a
# "the reason appears in the log somewhere" assertion. These runs capture the
# script under test with `2>&1`, and the diagnostic being asserted about
# ORIGINATES in a subprocess — a stub `gh`, a pre-commit hook — so the moment
# anything lets that subprocess's stderr reach the log on its own, the needle is
# satisfied by the thing that printed it rather than by the script that was
# supposed to quote it.
#
# MEASURED, and worth writing down because it is the reassuring half: at each of
# the three call sites today the script captures the subprocess with `2>&1`
# INSIDE a command substitution (`commit_out=$(git commit ... 2>&1)`,
# `pr_list=$(gh pr list ... 2>&1)`, `encoded=$(gh api ... 2>&1)`), so nothing
# leaks and the unscoped needles were in fact still discriminating — each one
# was verified to fail against a script mutated to stop quoting its reason. The
# scoping is therefore a strengthening rather than a repair: it makes the
# assertion say what its label says, and it does not depend on that capture
# staying exactly where it is.
#
# An absent anchor FAILS rather than passing quietly: "no line said that" and
# "the line said it without the needle" are both this assertion being unable to
# establish its claim, and neither is the claim holding.
assert_scoped_line() {
    local file="$1" anchor="$2" needle="$3" label="$4" hits
    hits=$(grep -F -- "$anchor" "$file" 2>/dev/null) || hits=""
    if [[ -n "$hits" ]] && grep -qF -- "$needle" <<< "$hits"; then
        pass "$label"
    else
        fail "$label — no line of $file carries both '$anchor' and '$needle'"
    fi
}
# The exact negation, and it needs to be a helper for the same reason
# assert_row_lacks_cell does: the needle these legs forbid is a line the run
# legitimately PRINTS somewhere — a gh notice reaches the log on its own
# whenever the script under test is captured with `2>&1` — so an unscoped
# `assert_not_contains` could only ever fail. What is being asserted is not
# "the notice is absent" but "the notice is not the line the operator was
# handed", which is a claim about ONE line and has to be checked on that line.
#
# An absent anchor FAILS, exactly as above: "no line said that" is this
# assertion being unable to establish its claim, not the claim holding. That is
# the vacuity this whole family of helpers keeps being fixed for.
assert_scoped_line_lacks() {
    local file="$1" anchor="$2" needle="$3" label="$4" hits
    hits=$(grep -F -- "$anchor" "$file" 2>/dev/null) || hits=""
    if [[ -z "$hits" ]]; then
        fail "$label — no line of $file carries '$anchor', so this asserts nothing"
    elif grep -qF -- "$needle" <<< "$hits"; then
        fail "$label — a line of $file carrying '$anchor' also carries '$needle'"
    else
        pass "$label"
    fi
}
# repo_section <file> <header line> — the block a fleet walker prints for ONE
# repo: everything between its `=== <owner>/<repo> ===` header and the next
# `=== ` line (the following repo, or the run summary).
#
# It exists because `log() { echo "  $*"; }` puts NO repo name on a per-repo
# line — the name appears once, on the header — so any assertion that greps the
# whole log for a log line and then greps those hits for a repo name is
# matching nothing, whatever the script did. Narrow to the section first and
# the per-repo claim becomes observable.
repo_section() {
    awk -v hdr="$2" '
        $0 == hdr { inside = 1; next }
        inside && /^=== / { exit }
        inside { print }
    ' "$1"
}
# assert_scoped_probe_warnings <log> <count> <label> — how many of the two SOFT
# federated probes annotated this run. There are exactly two of them in
# bump-consumer-locks.sh, a `--only` probe and a `--repin-source` one, and each
# emits one `::warning::` when the generator does not refuse its flag the way
# the real one does. A stand-in carrying NEITHER flag therefore gets two, not
# one — which is what makes this a count rather than a presence check. The
# stub inventory states that number in prose; this is what stops it drifting.
assert_scoped_probe_warnings() {
    local n
    n=$(grep -cE "::warning::.*has no '--(check-current --only|repin --repin-source)" "$1" 2>/dev/null || true)
    if [[ "$n" == "$2" ]]; then pass "$3"; else fail "$3 — expected $2, got ${n:-0} in $1"; fi
}
# THE NEEDLE THAT MATCHES THE WRONG CELL, and it is the same defect as the two
# above one column over. `grep -F "$repo" | grep -qF "$needle"` narrows to the
# ROW and then stops narrowing, so the needle is free to match any cell in it —
# including the repo NAME, which every row carries twice (label and URL).
#
# Measured, on the three assertions that had nothing behind them:
#   * `repo-adopted` / `ok` — every row also carries `bridge-ok` in the
#     CLAUDE.md column, and `ok` is a substring of it. Substituting the
#     skills-bootstrap cell `| ok |` -> `| **drifted** |` and re-running the old
#     pipeline still matched. Those were the ONLY positive assertions in the
#     whole suite that this column ever produces `ok`, so nothing anywhere
#     asserted the happy path.
#   * `repo-no-lock` / `no-lock` — the row names `bootorg/repo-no-lock` twice,
#     so the needle matched the repo before it ever reached the cell.
#   * `repo-up-to-date-no-claude` / `up-to-date` — same shape a third time, and
#     worse: the fixture is NAMED after the status it is asserting. The test
#     one screen down already knew about this trap and spelled its own grep
#     `\*\*up-to-date\*\*` for exactly this reason; this helper did not.
#
# So it splits the matched row on `|`, trims each cell, and requires a cell to
# EQUAL the needle. A verdict cell is a whole cell — `ok`, `no-lock`,
# `**blocked**`, `?` — so exactness costs the callers nothing and is what makes
# `ok` stop matching `bridge-ok`. Note the needle must now carry the bolding
# the report writes (`**up-to-date**`, not `up-to-date`): the asterisks are in
# the cell, and a needle without them is asserting a cell that does not exist.
#
# Prose that ACCUMULATES belongs in assert_row_note_contains below, not here.
assert_row_contains() {
    local file="$1" key="$2" needle="$3" label="$4"
    local rows status=0 row
    rows=$(grep -F -- "$key" "$file") || status=$?
    # Three answers, not two: grep exits 2 when it could not read the file at
    # all, and folding that into "no such row" would report a missing report as
    # a wrong verdict — the same conflation the scripts under test are being
    # fixed for.
    if [[ $status -gt 1 ]]; then
        fail "$label — grep could not read $file (exit $status)"
        return
    fi
    if [[ $status -eq 1 ]]; then
        fail "$label — no row containing '$key' in $file"
        return
    fi
    while IFS= read -r row; do
        if _row_cell_equals "$row" "$needle"; then pass "$label"; return; fi
    done <<< "$rows"
    fail "$label — no cell of the row(s) matching '$key' in $file is exactly '$needle'"
}
_row_cell_equals() {   # <row> <needle> — some `|`-delimited cell equals <needle>
    local row="$1" needle="$2" cell
    local -a cells
    IFS='|' read -r -a cells <<< "$row"
    for cell in "${cells[@]}"; do
        cell="${cell#"${cell%%[![:space:]]*}"}"   # ltrim
        cell="${cell%"${cell##*[![:space:]]}"}"   # rtrim
        [[ "$cell" == "$needle" ]] && return 0
    done
    return 1
}
# assert_row_col_equals <file> <row-key> <column-name> <needle> <label> — the
# cell UNDER the named header column equals <needle>. assert_row_contains accepts
# any cell, so a `**missing**` in another column would satisfy it.
assert_row_col_equals() {
    local file="$1" key="$2" col="$3" needle="$4" label="$5"
    local header row i idx=-1 cell
    local -a hcells rcells
    header=$(grep -m1 '^| Repository |' "$file") || { fail "$label — no table header in $file"; return; }
    row=$(grep -F -- "$key" "$file" | grep -m1 '^|') || { fail "$label — no row containing '$key' in $file"; return; }
    IFS='|' read -r -a hcells <<< "$header"
    IFS='|' read -r -a rcells <<< "$row"
    for i in "${!hcells[@]}"; do
        cell="${hcells[$i]}"; cell="${cell#"${cell%%[![:space:]]*}"}"; cell="${cell%"${cell##*[![:space:]]}"}"
        [[ "$cell" == "$col" ]] && idx=$i
    done
    if [[ $idx -lt 0 ]]; then fail "$label — no column '$col' in $file"; return; fi
    cell="${rcells[$idx]:-}"; cell="${cell#"${cell%%[![:space:]]*}"}"; cell="${cell%"${cell##*[![:space:]]}"}"
    if [[ "$cell" == "$needle" ]]; then pass "$label"; else fail "$label — column '$col' is '$cell', expected '$needle'"; fi
}
# assert_row_note_contains <file> <row-key> <needle> <label> — a substring of
# the row's LAST cell, which is Notes.
#
# Notes is the one column exactness would be wrong for: drift-report.sh builds
# it by appending (`notes="${notes:+$notes; }..."`), so a row can legitimately
# carry a lock summary AND a gitignore reason AND a fetch-failed list at once,
# and a whole-cell needle would have to be re-typed every time an unrelated
# clause joined it. Scoping to the Notes cell is what keeps the assertion real
# anyway: a needle here can no longer match the repo name, a verdict cell, or
# the legend rows further down the document.
assert_row_note_contains() {
    local file="$1" key="$2" needle="$3" label="$4"
    local rows status=0 row notes trimmed
    rows=$(grep -F -- "$key" "$file") || status=$?
    if [[ $status -gt 1 ]]; then
        fail "$label — grep could not read $file (exit $status)"
        return
    fi
    if [[ $status -eq 1 ]]; then
        fail "$label — no row containing '$key' in $file"
        return
    fi
    while IFS= read -r row; do
        trimmed="${row%"${row##*[![:space:]]}"}"   # rtrim, so the closing `|` is last
        trimmed="${trimmed%|}"
        notes="${trimmed##*|}"
        if [[ "$notes" == *"$needle"* ]]; then pass "$label"; return; fi
    done <<< "$rows"
    fail "$label — the Notes cell of the row(s) matching '$key' in $file does not contain '$needle'"
}
# The exact negation of assert_row_contains, and it needs to be a helper rather
# than an `assert_not_contains` over the whole document: every verdict this
# suite forbids in a cell — `missing`, `no-lock`, `**no-entry**` — is also a
# LEGEND row further down the same file, so a document-wide negative needle
# matches unconditionally and the assertion can only ever fail. That is the same
# vacuity assert_row_contains was just fixed for, inverted.
assert_row_lacks_cell() {
    local file="$1" key="$2" needle="$3" label="$4"
    local rows status=0 row
    rows=$(grep -F -- "$key" "$file") || status=$?
    if [[ $status -gt 1 ]]; then
        fail "$label — grep could not read $file (exit $status)"
        return
    fi
    if [[ $status -eq 1 ]]; then
        fail "$label — no row containing '$key' in $file, so this asserts nothing"
        return
    fi
    while IFS= read -r row; do
        if _row_cell_equals "$row" "$needle"; then
            fail "$label — a cell of the row matching '$key' in $file is exactly '$needle'"
            return
        fi
    done <<< "$rows"
    pass "$label"
}
# Ordering between two things a run printed. Both greps are captured with an
# explicit failure branch: a needle that is absent exits 1, and under the
# suite's `set -euo pipefail` an unguarded command substitution would end the
# whole run instead of failing one assertion.
assert_line_before() {   # <file> <needle A> <needle B> <label>
    local a b
    a=$(grep -nF "$2" "$1" | head -1 | cut -d: -f1) || a=""
    b=$(grep -nF "$3" "$1" | head -1 | cut -d: -f1) || b=""
    if [[ -n "$a" && -n "$b" && "$a" -lt "$b" ]]; then
        pass "$4"
    else
        fail "$4 — '$2' at line ${a:-none}, '$3' at line ${b:-none}"
    fi
}

# The sync now pushes directly to main, mutating shared bare-repo state that
# the old branch-only model left untouched. Snapshot the pristine bares after
# setup so tests that must observe the pre-sync state (the drift report; the
# re-run "N synced" counts) can restore it.
snapshot_bare_repos() {
    rm -rf "$TEST_DIR/bare-pristine"
    cp -a "$TEST_DIR/bare" "$TEST_DIR/bare-pristine"
}
reset_bare_repos() {
    rm -rf "$TEST_DIR/bare"
    cp -a "$TEST_DIR/bare-pristine" "$TEST_DIR/bare"
}

# Install a pre-receive hook on a bare repo that rejects any update to
# refs/heads/main (GH013-like) while allowing every other ref — simulating a
# branch-protected default branch the sync's direct push cannot reach, so it
# must fall back to a PR.
install_reject_main_hook() {
    local bare="$1"
    cat > "$bare/hooks/pre-receive" <<'HOOK'
#!/bin/sh
while read -r _old _new ref; do
    if [ "$ref" = "refs/heads/main" ]; then
        echo "remote: error: GH013: Repository rule violations found for refs/heads/main." 1>&2
        exit 1
    fi
done
exit 0
HOOK
    chmod +x "$bare/hooks/pre-receive"
}

# The other ref a GitHub ruleset can restrict: creating the bot's bump branch.
# GitHub prints `! [remote rejected]` for this exactly as it does for a
# non-fast-forward, which is why the bumper must not classify by that word.
install_reject_bump_branch_hook() {
    local bare="$1"
    cat > "$bare/hooks/pre-receive" <<'HOOK'
#!/bin/sh
while read -r _old _new ref; do
    case "$ref" in
        refs/heads/skills-lock-bump/*)
            echo "remote: error: GH013: Repository rule violations found for $ref." 1>&2
            echo "remote: Cannot create ref due to creations being restricted." 1>&2
            exit 1
            ;;
    esac
done
exit 0
HOOK
    chmod +x "$bare/hooks/pre-receive"
}

# ── Set up mock repos as bare git repos ────────────────────────────────────

setup_mock_repos() {
    echo "Setting up mock repos..."

    # Disable commit signing for test repos (CI environment may enforce signing)
    GIT_NOSIGN=(-c commit.gpgsign=false -c tag.gpgsign=false)

    # Mock repo 1: has .agents-sync.yml requesting python + docker
    local repo1_bare="$TEST_DIR/bare/testorg_repo-with-sync"
    local repo1_work="$TEST_DIR/work/repo-with-sync"
    mkdir -p "$repo1_bare" "$repo1_work"
    git init --bare --initial-branch=main "$repo1_bare" >/dev/null 2>&1
    git init --initial-branch=main "$repo1_work" >/dev/null 2>&1
    cd "$repo1_work"
    git config commit.gpgsign false
    git remote add origin "$repo1_bare"
    cat > .agents-sync.yml <<'YAML'
sections:
  - python
  - docker
YAML
    git add .agents-sync.yml
    git commit -m "init" >/dev/null 2>&1
    git push origin HEAD:main >/dev/null 2>&1

    # Mock repo 2: no .agents-sync.yml, no AGENTS.md
    local repo2_bare="$TEST_DIR/bare/testorg_repo-no-sync"
    local repo2_work="$TEST_DIR/work/repo-no-sync"
    mkdir -p "$repo2_bare" "$repo2_work"
    git init --bare --initial-branch=main "$repo2_bare" >/dev/null 2>&1
    git init --initial-branch=main "$repo2_work" >/dev/null 2>&1
    cd "$repo2_work"
    git config commit.gpgsign false
    git remote add origin "$repo2_bare"
    echo "# hello" > README.md
    git add README.md
    git commit -m "init" >/dev/null 2>&1
    git push origin HEAD:main >/dev/null 2>&1

    # Mock repo 3: has existing AGENTS.md with repo-specific content
    local repo3_bare="$TEST_DIR/bare/testorg_repo-with-existing"
    local repo3_work="$TEST_DIR/work/repo-with-existing"
    mkdir -p "$repo3_bare" "$repo3_work"
    git init --bare --initial-branch=main "$repo3_bare" >/dev/null 2>&1
    git init --initial-branch=main "$repo3_work" >/dev/null 2>&1
    cd "$repo3_work"
    git config commit.gpgsign false
    git remote add origin "$repo3_bare"
    cat > .agents-sync.yml <<'YAML'
sections:
  - go
YAML
    cat > AGENTS.md <<'MD'
# old managed stuff
This will be overwritten.

## Repo-specific additions

Keep this custom content!
Do not delete me.
MD
    # Standard two-line bridge (byte-identical to what sync.sh writes) —
    # makes this repo the bridge-ok drift case; sync must not warn for it.
    cat > CLAUDE.md <<'MD'
<!-- Managed by _agent-guidance: bridges Claude Code (which reads CLAUDE.md) to AGENTS.md. -->
@AGENTS.md
MD
    git add .agents-sync.yml AGENTS.md CLAUDE.md
    git commit -m "init" >/dev/null 2>&1
    git push origin HEAD:main >/dev/null 2>&1

    # Mock repo 4: has existing AGENTS.md WITHOUT the repo-specific marker
    local repo4_bare="$TEST_DIR/bare/testorg_repo-existing-no-marker"
    local repo4_work="$TEST_DIR/work/repo-existing-no-marker"
    mkdir -p "$repo4_bare" "$repo4_work"
    git init --bare --initial-branch=main "$repo4_bare" >/dev/null 2>&1
    git init --initial-branch=main "$repo4_work" >/dev/null 2>&1
    cd "$repo4_work"
    git config commit.gpgsign false
    git remote add origin "$repo4_bare"
    cat > .agents-sync.yml <<'YAML'
sections:
  - python
YAML
    cat > AGENTS.md <<'MD'
# Our Custom Agent Guide

Follow these repo-specific rules when working in this codebase.

- Always run linting before commits
- Use conventional commit messages
MD
    git add .agents-sync.yml AGENTS.md
    git commit -m "init" >/dev/null 2>&1
    git push origin HEAD:main >/dev/null 2>&1

    # Central repos.yml fixture is written by setup_bootstrap_repos (it needs
    # the stub hook's digest), which runs right after this function.

    # Mock repo 5: has .agents-sync.yml (typescript) and a pre-existing
    # CLAUDE.md that does NOT import @AGENTS.md, no AGENTS.md.
    local repo5_bare="$TEST_DIR/bare/testorg_repo-with-claude-md"
    local repo5_work="$TEST_DIR/work/repo-with-claude-md"
    mkdir -p "$repo5_bare" "$repo5_work"
    git init --bare --initial-branch=main "$repo5_bare" >/dev/null 2>&1
    git init --initial-branch=main "$repo5_work" >/dev/null 2>&1
    cd "$repo5_work"
    git config commit.gpgsign false
    git remote add origin "$repo5_bare"
    cat > .agents-sync.yml <<'YAML'
sections:
  - typescript
YAML
    # Content mirrors the real adamdaniel.ai#2545 failure shape (a
    # markdown LINK to AGENTS.md, not an import) plus a fenced example of
    # the real bridge syntax — proving the classifier is fence-aware: the
    # old unanchored `grep -qF '@AGENTS.md'` check would have been fooled
    # by the fenced line into silently treating this as bridged.
    cat > CLAUDE.md <<'MD'
# My hand-written Claude notes

Some pre-existing instructions that do not reference AGENTS.md.

See [AGENTS.md](./AGENTS.md) for the agent guidance.

Example bridge syntax (illustration only — fenced, so it is not a real
import):

```
@AGENTS.md
```
MD
    cp CLAUDE.md "$TEST_DIR/repo-with-claude-md.CLAUDE.md.orig"
    git add .agents-sync.yml CLAUDE.md
    git commit -m "init" >/dev/null 2>&1
    git push origin HEAD:main >/dev/null 2>&1

    # Mock repo 6: repo-excluded — deliberately NOT set up as a bare repo.
    # It must only appear in the fake `gh repo list` JSON output, so that if
    # the exclusion filter is ever broken, `gh repo clone` fails loudly
    # ("mock repo ... not found") instead of the test silently passing.

    # Mock repo 7: AGENTS.md already up to date (built via the real build
    # script so it can't drift from the actual implementation), no CLAUDE.md.
    local repo7_bare="$TEST_DIR/bare/testorg_repo-up-to-date-no-claude"
    local repo7_work="$TEST_DIR/work/repo-up-to-date-no-claude"
    mkdir -p "$repo7_bare" "$repo7_work"
    git init --bare --initial-branch=main "$repo7_bare" >/dev/null 2>&1
    git init --initial-branch=main "$repo7_work" >/dev/null 2>&1
    cd "$repo7_work"
    git config commit.gpgsign false
    git remote add origin "$repo7_bare"
    cat > .agents-sync.yml <<'YAML'
sections:
  - python
YAML
    local managed_for_repo7 marker_block
    managed_for_repo7=$("$REPO_ROOT/scripts/build-agents-md.sh" python)
    marker_block="$(printf '%s\n\n%s\n' \
        "## Repo-specific additions" \
        "<!-- Add your repo-specific agent guidance below this line -->")"
    printf '%s\n%s\n' "$managed_for_repo7" "$marker_block" > AGENTS.md
    # ADR 0043: a current consumer carries the stub and the contributor rules
    # only; the owner-only files are gone.
    mkdir -p .github
    cp "$REPO_ROOT/.github/fleet-contributor-rules.md" .github/fleet-contributor-rules.md
    git add .agents-sync.yml AGENTS.md .github/fleet-contributor-rules.md
    git commit -m "init" >/dev/null 2>&1
    git push origin HEAD:main >/dev/null 2>&1

    # Mock repo 9: testorg/repo-fix-claude — opts into fix_claude_md: true.
    # AGENTS.md already up to date (built the same way as repo 7); CLAUDE.md
    # is present but pointer-only (no-import). Exercises both the extended
    # skip condition (agents_up_to_date && claude_md_present is no longer
    # enough to skip when a fix is pending) and the opted-in rewrite path.
    local repo9_bare="$TEST_DIR/bare/testorg_repo-fix-claude"
    local repo9_work="$TEST_DIR/work/repo-fix-claude"
    mkdir -p "$repo9_bare" "$repo9_work"
    git init --bare --initial-branch=main "$repo9_bare" >/dev/null 2>&1
    git init --initial-branch=main "$repo9_work" >/dev/null 2>&1
    cd "$repo9_work"
    git config commit.gpgsign false
    git remote add origin "$repo9_bare"
    cat > .agents-sync.yml <<'YAML'
sections:
  - python
fix_claude_md: true
YAML
    local managed_for_repo9 marker_block_repo9
    managed_for_repo9=$("$REPO_ROOT/scripts/build-agents-md.sh" python)
    marker_block_repo9="$(printf '%s\n\n%s\n' \
        "## Repo-specific additions" \
        "<!-- Add your repo-specific agent guidance below this line -->")"
    printf '%s\n%s\n' "$managed_for_repo9" "$marker_block_repo9" > AGENTS.md
    cat > CLAUDE.md <<'MD'
See [AGENTS.md](./AGENTS.md) for the agent guidance.
MD
    git add .agents-sync.yml AGENTS.md CLAUDE.md
    git commit -m "init" >/dev/null 2>&1
    git push origin HEAD:main >/dev/null 2>&1

    # Mock repo 8: testorg2/repo-owner2-only — no .agents-sync.yml, no
    # AGENTS.md; verifies SYNC_OWNERS scans a second owner and falls back to
    # default_sections (rust) like repo-no-sync does.
    local repo8_bare="$TEST_DIR/bare/testorg2_repo-owner2-only"
    local repo8_work="$TEST_DIR/work/repo-owner2-only"
    mkdir -p "$repo8_bare" "$repo8_work"
    git init --bare --initial-branch=main "$repo8_bare" >/dev/null 2>&1
    git init --initial-branch=main "$repo8_work" >/dev/null 2>&1
    cd "$repo8_work"
    git config commit.gpgsign false
    git remote add origin "$repo8_bare"
    echo "# hello" > README.md
    git add README.md
    git commit -m "init" >/dev/null 2>&1
    git push origin HEAD:main >/dev/null 2>&1

    # Mock repo: testorg2/_agent-guidance — deliberately NOT set up as a bare
    # repo. It must only appear in the fake `gh repo list` JSON output for
    # testorg2, so that if the self-repo exclusion filter is ever broken for
    # a second owner, `gh repo clone` fails loudly instead of the test
    # silently passing.

    # Mock repo 10: protorg/repo-protected — its bare repo rejects any update
    # to refs/heads/main (pre-receive hook), simulating a branch-protected
    # default branch. The direct push must fail and the sync must fall back to
    # a PR + auto-merge. Pre-existing no-import CLAUDE.md so the fallback PR
    # body carries the "does not import" warning.
    local repo10_bare="$TEST_DIR/bare/protorg_repo-protected"
    local repo10_work="$TEST_DIR/work/repo-protected"
    mkdir -p "$repo10_bare" "$repo10_work"
    git init --bare --initial-branch=main "$repo10_bare" >/dev/null 2>&1
    git init --initial-branch=main "$repo10_work" >/dev/null 2>&1
    cd "$repo10_work"
    git config commit.gpgsign false
    git remote add origin "$repo10_bare"
    cat > .agents-sync.yml <<'YAML'
sections:
  - python
YAML
    cat > CLAUDE.md <<'MD'
See [AGENTS.md](./AGENTS.md) for the agent guidance.
MD
    git add .agents-sync.yml CLAUDE.md
    git commit -m "init" >/dev/null 2>&1
    git push origin HEAD:main >/dev/null 2>&1
    # A pre-existing, DIVERGED stale agents-md-sync/update branch from the old
    # PR-era: built on a sibling commit (not an ancestor of the sync's fresh
    # HEAD), so the fallback's branch push is non-fast-forward and must force.
    #
    # COMMITTED UNDER THE SYNC BOT'S OWN IDENTITY, and that is the whole point
    # of the fixture rather than a detail of it. sync.sh now force-pushes only
    # over commits it can see are its own — every commit the remote branch adds
    # to the default branch has to carry $SYNC_BOT_EMAIL — so the identity on
    # this commit is what decides which of two opposite behaviours this repo
    # exercises. The prose above already says what this branch IS ("from the
    # old PR-era", i.e. written by an earlier run of this same sync), and until
    # the guard shipped nothing made the fixture say it: the commit inherited
    # the suite's global `test-runner <test@localhost>`, which is a stranger.
    # Left that way it drove the REFUSAL path, and the four assertions below
    # about the force-push landing failed against a guard that was working
    # exactly as designed. The stranger's branch is a real case and gets its
    # own repo, in its own org, in setup_foreign_branch_repo.
    git checkout -b agents-md-sync/update >/dev/null 2>&1
    printf 'stale old sync content\n' > AGENTS.md
    git add AGENTS.md
    git -c user.name="agents-md-sync[bot]" \
        -c user.email="agents-md-sync[bot]@users.noreply.github.com" \
        commit -m "stale sync" >/dev/null 2>&1
    git push origin HEAD:agents-md-sync/update >/dev/null 2>&1
    git checkout main >/dev/null 2>&1
    # Hook installed AFTER the setup pushes so seeding succeeds; only the
    # sync's later direct push to main is rejected.
    install_reject_main_hook "$repo10_bare"

    # Mock repo 11: protorg/repo-protected-fix — protected (same hook) and
    # opted into fix_claude_md: true with an already-up-to-date AGENTS.md and a
    # pointer-only CLAUDE.md, so the fallback PR body carries the fix_claude_md
    # opt-in note.
    local repo11_bare="$TEST_DIR/bare/protorg_repo-protected-fix"
    local repo11_work="$TEST_DIR/work/repo-protected-fix"
    mkdir -p "$repo11_bare" "$repo11_work"
    git init --bare --initial-branch=main "$repo11_bare" >/dev/null 2>&1
    git init --initial-branch=main "$repo11_work" >/dev/null 2>&1
    cd "$repo11_work"
    git config commit.gpgsign false
    git remote add origin "$repo11_bare"
    cat > .agents-sync.yml <<'YAML'
sections:
  - python
fix_claude_md: true
YAML
    local managed_for_repo11 marker_block_repo11
    managed_for_repo11=$("$REPO_ROOT/scripts/build-agents-md.sh" python)
    marker_block_repo11="$(printf '%s\n\n%s\n' \
        "## Repo-specific additions" \
        "<!-- Add your repo-specific agent guidance below this line -->")"
    printf '%s\n%s\n' "$managed_for_repo11" "$marker_block_repo11" > AGENTS.md
    cat > CLAUDE.md <<'MD'
See [AGENTS.md](./AGENTS.md) for the agent guidance.
MD
    git add .agents-sync.yml AGENTS.md CLAUDE.md
    git commit -m "init" >/dev/null 2>&1
    git push origin HEAD:main >/dev/null 2>&1
    install_reject_main_hook "$repo11_bare"

    # Mock repo 12: stalorg/repo-stale — unprotected, but carries a
    # pre-existing agents-md-sync/update branch (and a still-"open" PR #42 via
    # MOCK_OPEN_PR_REPOS in the stale-cleanup test). After a successful direct
    # push the sync must close PR #42 and delete the stale branch.
    local repo12_bare="$TEST_DIR/bare/stalorg_repo-stale"
    local repo12_work="$TEST_DIR/work/repo-stale"
    mkdir -p "$repo12_bare" "$repo12_work"
    git init --bare --initial-branch=main "$repo12_bare" >/dev/null 2>&1
    git init --initial-branch=main "$repo12_work" >/dev/null 2>&1
    cd "$repo12_work"
    git config commit.gpgsign false
    git remote add origin "$repo12_bare"
    cat > .agents-sync.yml <<'YAML'
sections:
  - python
YAML
    git add .agents-sync.yml
    git commit -m "init" >/dev/null 2>&1
    git push origin HEAD:main >/dev/null 2>&1
    # Pre-existing stale sync branch left behind by the old branch + PR model.
    git push origin HEAD:agents-md-sync/update >/dev/null 2>&1

    # Mock repo 13: fgnorg/repo-foreign-branch — the mirror image of repo 10,
    # and the reason repo 10's stale commit had to grow an explicit identity.
    #
    # Same shape: protected default branch, so the sync falls back to the PR
    # path, and a diverged agents-md-sync/update already sitting on the remote
    # so the fallback's push is non-fast-forward. The ONE difference is who
    # wrote the commit on that branch — here a human, at a `@users.noreply`
    # address that is not $SYNC_BOT_EMAIL.
    #
    # That difference is the whole invariant. The force-push used to be
    # justified as "the branch is bot-owned, this sync is its only writer",
    # which is not true on the cms-platform-managed repos: the fallback opens a
    # PR and arms auto-merge, so a maintainer can push a conflict resolution or
    # a reviewer-requested fix onto that branch, and the next nightly run
    # overwrote it and logged only "PR #N already exists — branch updated". Its
    # own org's guidance forbids exactly that ("it could discard reviewer
    # commits on an open PR"). A separate org rather than a third protorg repo
    # because this repo must FAIL, and protorg's test asserts "2 synced, 0
    # failed" — adding a failing repo there would move a count that is
    # asserting something else.
    local repo13_bare="$TEST_DIR/bare/fgnorg_repo-foreign-branch"
    local repo13_work="$TEST_DIR/work/repo-foreign-branch"
    mkdir -p "$repo13_bare" "$repo13_work"
    git init --bare --initial-branch=main "$repo13_bare" >/dev/null 2>&1
    git init --initial-branch=main "$repo13_work" >/dev/null 2>&1
    cd "$repo13_work"
    git config commit.gpgsign false
    git remote add origin "$repo13_bare"
    cat > .agents-sync.yml <<'YAML'
sections:
  - python
YAML
    git add .agents-sync.yml
    git commit -m "init" >/dev/null 2>&1
    git push origin HEAD:main >/dev/null 2>&1
    git checkout -b agents-md-sync/update >/dev/null 2>&1
    printf 'a reviewer fixed the conflict by hand\n' > AGENTS.md
    git add AGENTS.md
    git -c user.name="A Reviewer" \
        -c user.email="reviewer@users.noreply.github.com" \
        commit -m "address review feedback on the sync PR" >/dev/null 2>&1
    git push origin HEAD:agents-md-sync/update >/dev/null 2>&1
    git checkout main >/dev/null 2>&1
    install_reject_main_hook "$repo13_bare"

    setup_ancestor_branch_repo
    setup_sync_yaml_failure_repo
    setup_big_agents_md_repo
    setup_contributor_guard_repos
    setup_retire_repos

    cd "$REPO_ROOT"
}

# ── Mock repo 14: ancorg/repo-stale-ancestor ──────────────────────────────
#
# THE CONTROL THE OTHER TWO LACK, and the fixture the `file://` clone in the
# mock exists to serve.
#
# protorg/repo-protected and fgnorg/repo-foreign-branch are a matched pair on
# WHO wrote the stale branch's commit — the bot (force-push lands) against a
# reviewer (force-push refused) — but they are identical on the axis that
# actually decides whether the guard can read the answer: both build
# agents-md-sync/update with `git checkout -b` off the CURRENT tip of main, so
# `origin/main..FETCH_HEAD` is one commit no matter how much history the clone
# has. Under those two, a guard that cannot see past a graft looks perfectly
# healthy.
#
# Here the branch forks from an ANCESTOR — main moves on afterwards, under
# human identities — which is the ordinary shape of a stale branch: it is
# stale precisely because main went somewhere. Measured on git 2.43 against
# this exact layout, cloned `--depth 1` over `file://`:
#
#   shallow    origin/main..FETCH_HEAD = [bot "stale sync", human "H0 init"]
#   deepened   origin/main..FETCH_HEAD = [bot "stale sync"]
#
# In the shallow clone `origin/main` is grafted and has no parents, so the
# EXCLUDED side of the range collapses to one commit and the fork point — a
# commit that is in fact already on main, written by a human — falls into the
# range. The guard then reads its committer as foreign, refuses, and counts the
# repo failed, which is the one case the force-push exists for. That is why
# sync.sh deepens before it asks, and this is the fixture that makes the
# deepening observable.
#
# Its own org, for the reason fgnorg has one: protorg's test asserts
# "2 synced, 0 failed" and a third repo there would move a count that is
# asserting something else.
setup_ancestor_branch_repo() {
    local bare="$TEST_DIR/bare/ancorg_repo-stale-ancestor"
    local work="$TEST_DIR/work/repo-stale-ancestor"
    mkdir -p "$bare" "$work"
    git init --bare --initial-branch=main "$bare" >/dev/null 2>&1
    git init --initial-branch=main "$work" >/dev/null 2>&1
    cd "$work"
    git config commit.gpgsign false
    git remote add origin "$bare"
    cat > .agents-sync.yml <<'YAML'
sections:
  - python
YAML
    git add .agents-sync.yml
    # The fork point, committed under an explicit HUMAN identity rather than
    # left to the suite's global `test-runner <test@localhost>`. This commit is
    # the one a shallow range wrongly pulls in, so whose it is decides what the
    # refusal would name — `example.com` per the fixture-address rule.
    git -c user.name="A Human" -c user.email="human@example.com" \
        commit -m "H0 init" >/dev/null 2>&1
    git push origin HEAD:main >/dev/null 2>&1

    # The bot's stale branch, forked HERE — at what will become main~2.
    git checkout -b agents-md-sync/update >/dev/null 2>&1
    printf 'stale old sync content\n' > AGENTS.md
    git add AGENTS.md
    git -c user.name="agents-md-sync[bot]" \
        -c user.email="agents-md-sync[bot]@users.noreply.github.com" \
        commit -m "stale sync" >/dev/null 2>&1
    git push origin HEAD:agents-md-sync/update >/dev/null 2>&1

    # ... and main moves on without it. Two commits, so the fork point is an
    # ancestor rather than the parent, and human-authored so the wrong answer
    # is legible when it happens.
    git checkout main >/dev/null 2>&1
    printf 'human work 1\n' > docs.md
    git add docs.md
    git -c user.name="A Human" -c user.email="human@example.com" \
        commit -m "human commit 1" >/dev/null 2>&1
    printf 'human work 2\n' >> docs.md
    git add docs.md
    git -c user.name="A Human" -c user.email="human@example.com" \
        commit -m "human commit 2" >/dev/null 2>&1
    git push origin HEAD:main >/dev/null 2>&1

    # Protected LAST, so the seeding pushes above land and only the sync's own
    # push to main is refused — which is what routes it to the PR fallback,
    # where the force-push lives.
    install_reject_main_hook "$bare"
    cd "$REPO_ROOT"
}

# ── Mock repo 15: sfailorg/repo-sync-yml ──────────────────────────────────
#
# One ordinary repo, used by four regression legs across two scripts: a
# `.agents-sync.yml` read that FAILS (403) and one that arrives whole and does
# not PARSE, in sync.sh and in drift-report.sh.
#
# It is a repo of its own, in an org of its own, because both legs turn on the
# section list being wrong in a way that is silent, and every other org's tests
# assert counts that a repo failing on purpose would move. Its `.agents-sync.yml`
# starts VALID: the parse leg breaks it on the remote inside the test, so the
# same fixture supplies the control ("this repo reads fine") and the injury,
# and no mock has to pretend a file is unparseable.
#
# IT CARRIES AN AGENTS.md, and that is not decoration. The wrong answer the
# drift leg forbids is **drift-detected**, and drift-report.sh only ever reaches
# the comparison that can produce it through the `else` of `[[ -z
# "$current_agents" ]]`. With no AGENTS.md the row is **no-agents-md** before
# any section list is consulted, so the guard held whatever the script did —
# measured against the pre-fix parse spelling, which published exactly the row
# that guard forbids everywhere else and still left it passing here. The file is
# built from the real build script for this repo's own `sections: [python]`, so
# it is the shape the bug needed: an AGENTS.md that is in fact CORRECT, which a
# section list collapsed to zero then reports as drifted.
setup_sync_yaml_failure_repo() {
    local bare="$TEST_DIR/bare/sfailorg_repo-sync-yml"
    local work="$TEST_DIR/work/repo-sync-yml"
    mkdir -p "$bare" "$work"
    git init --bare --initial-branch=main "$bare" >/dev/null 2>&1
    git init --initial-branch=main "$work" >/dev/null 2>&1
    cd "$work"
    git config commit.gpgsign false
    git remote add origin "$bare"
    cat > .agents-sync.yml <<'YAML'
sections:
  - python
YAML
    # Built the way testorg/repo-up-to-date-no-claude's is, through the real
    # build script, so it cannot drift from what drift-report.sh will compare
    # it against.
    local managed marker_block
    managed=$("$REPO_ROOT/scripts/build-agents-md.sh" python)
    marker_block="$(printf '%s\n\n%s\n' \
        "## Repo-specific additions" \
        "<!-- Add your repo-specific agent guidance below this line -->")"
    printf '%s\n%s\n' "$managed" "$marker_block" > AGENTS.md
    # ADR 0043: a current consumer carries the stub and the contributor rules
    # only; the owner-only files are gone.
    mkdir -p .github
    cp "$REPO_ROOT/.github/fleet-contributor-rules.md" .github/fleet-contributor-rules.md
    git add .agents-sync.yml AGENTS.md .github/fleet-contributor-rules.md
    git commit -m "init" >/dev/null 2>&1
    git push origin HEAD:main >/dev/null 2>&1
    cd "$REPO_ROOT"
}

# sync_yaml_fixture_write <yaml body> — rewrite that repo's `.agents-sync.yml`
# on its default branch, so the file really is what the test says it is rather
# than something a mock claims. Used to break it and to put it back.
sync_yaml_fixture_write() {
    local body="$1" bare="$TEST_DIR/bare/sfailorg_repo-sync-yml"
    local edit="$TEST_DIR/work/repo-sync-yml-edit"
    rm -rf "$edit"
    git clone "$bare" "$edit" >/dev/null 2>&1
    printf '%s' "$body" > "$edit/.agents-sync.yml"
    git -C "$edit" config commit.gpgsign false
    git -C "$edit" add .agents-sync.yml
    git -C "$edit" -c user.name="A Human" -c user.email="human@example.com" \
        commit -m "edit .agents-sync.yml" >/dev/null 2>&1
    git -C "$edit" push origin HEAD:main >/dev/null 2>&1
}

# ── Mock repo 16: bigorg/repo-big-agents-md ───────────────────────────────
#
# The fixture for issue #81's actual root cause, and its SIZE is the whole
# fixture: `echo "$current_agents" | grep -q` loses the race only when the
# payload outgrows the kernel's 64 KiB pipe buffer, so a small AGENTS.md
# cannot catch it however many times it is run. grep exits at the first match,
# the `echo` still has bytes to push, takes SIGPIPE and dies 141, and
# `set -o pipefail` promotes that to the pipeline's status — so a marker that
# IS present reports as absent.
#
# Shaped like `cms-platform/AGENTS.md`, the file that actually did this on the
# live dashboard: comfortably past 72 kB with the marker well inside the first
# 64 KiB, so grep really does finish early. Wrong answers per 20 trials on the
# old spelling were measured at 48/56/64 kB: 0, at 72 kB: 4, at 95 kB: 20.
#
# Its own org, so the repeated runs the race needs cost one repo each rather
# than a whole fleet.
setup_big_agents_md_repo() {
    local bare="$TEST_DIR/bare/bigorg_repo-big-agents-md"
    local work="$TEST_DIR/work/repo-big-agents-md"
    mkdir -p "$bare" "$work"
    git init --bare --initial-branch=main "$bare" >/dev/null 2>&1
    git init --initial-branch=main "$work" >/dev/null 2>&1
    cd "$work"
    git config commit.gpgsign false
    git remote add origin "$bare"
    cat > .agents-sync.yml <<'YAML'
sections:
  - python
YAML
    # Managed block first (so the marker sits where a real file's does), then
    # enough repo-specific prose after it to put the total well past 72 kB.
    {
        "$REPO_ROOT/scripts/build-agents-md.sh" python
        printf '%s\n\n' "## Repo-specific additions"
        local i
        for i in $(seq 1 700); do
            printf 'Repo-specific paragraph %s. %s\n\n' "$i" \
                "Filler prose that exists only to push this file past the pipe buffer."
        done
    } > AGENTS.md
    git add .agents-sync.yml AGENTS.md
    git commit -m "init" >/dev/null 2>&1
    git push origin HEAD:main >/dev/null 2>&1
    cd "$REPO_ROOT"
}

# ── Contributor-rules guard fixtures (ADR 0043) ────────────────────────────
#   cguardorg/repo-drifted   managed header, stale body: refreshed
#   cguardorg/repo-foreign   a file of the repo's own at the path: refused
#   cguardorg/repo-symlink   a symlink at the path: refused, target untouched
setup_contributor_guard_repos() {
    local name bare work
    for name in repo-drifted repo-foreign repo-symlink; do
        bare="$TEST_DIR/bare/cguardorg_$name"
        work="$TEST_DIR/work/cguardorg-$name"
        mkdir -p "$bare" "$work/.github"
        git init --bare --initial-branch=main "$bare" >/dev/null 2>&1
        git init --initial-branch=main "$work" >/dev/null 2>&1
        (
            cd "$work"
            git config commit.gpgsign false
            git remote add origin "$bare"
            printf 'sections: []\n' > .agents-sync.yml
            echo "# $name" > README.md
            case "$name" in
                repo-drifted)
                    printf '<!-- Managed by _agent-guidance: stale copy -->\nold rules\n' > .github/fleet-contributor-rules.md ;;
                repo-foreign)
                    printf 'my own contributor notes\n' > .github/fleet-contributor-rules.md ;;
                repo-symlink)
                    ln -s ../README.md .github/fleet-contributor-rules.md ;;
            esac
            git add -A
            git commit -m init >/dev/null 2>&1
            git push origin HEAD:main >/dev/null 2>&1
        )
    done
}

# ── Owner-guidance retirement fixtures (ADR 0043) ──────────────────────────
#   retireorg/repo-retire    the three files and registrations the sync wrote,
#                            mixed with foreign entries in the same events
#   retireorg/repo-only      only sync-written registrations (the hooks object
#                            empties out), no foreign hook
#   retireorg/repo-unparse   the three files but a settings.json that is not
#                            JSON: nothing is removed or rewritten
#   retireorg/repo-clean     already current: stub, contributor rules, no
#                            owner-only files (a second sync must skip it)
setup_retire_repos() {
    local name bare work
    local fm='bash "$CLAUDE_PROJECT_DIR/.claude/hooks/fleet-memory.sh"'
    local gr='bash "$CLAUDE_PROJECT_DIR/.claude/hooks/guidance-load-record.sh"'
    for name in repo-retire repo-only repo-unparse repo-clean; do
        bare="$TEST_DIR/bare/retireorg_$name"
        work="$TEST_DIR/work/retireorg-$name"
        mkdir -p "$bare" "$work/.github" "$work/.claude/hooks"
        git init --bare --initial-branch=main "$bare" >/dev/null 2>&1
        git init --initial-branch=main "$work" >/dev/null 2>&1
        (
            cd "$work"
            git config commit.gpgsign false
            git remote add origin "$bare"
            printf 'sections: []\n' > .agents-sync.yml
            echo "# $name" > README.md
            if [[ "$name" != "repo-clean" ]]; then
                cp "$REPO_ROOT/.claude/hooks/fleet-memory.sh" .claude/hooks/fleet-memory.sh
                cp "$REPO_ROOT/agents-md/base.md" .claude/hooks/fleet-guidance.md
                cp "$REPO_ROOT/.claude/hooks/guidance-load-record.sh" .claude/hooks/guidance-load-record.sh
            fi
            case "$name" in
                repo-retire)
                    FM="$fm" GR="$gr" python3 - <<'PY'
import json, os
fm, gr = os.environ["FM"], os.environ["GR"]
doc = {
    "hooks": {
        "SessionStart": [
            {"matcher": "startup", "hooks": [{"type": "command", "command": "bash scripts/own-start.sh", "timeout": 10}]},
            {"matcher": "startup|resume|fork", "hooks": [{"type": "command", "command": fm, "timeout": 30}]},
            {"matcher": "startup", "hooks": [{"type": "command", "command": "bash scripts/shared-a.sh"},
                                             {"type": "command", "command": fm, "timeout": 30}]},
            {"matcher": "startup", "hooks": [{"type": "command", "command": "bash .claude/hooks/fleet-memory.sh"}]},
        ],
        "Stop": [
            {"hooks": [{"type": "command", "command": "bash scripts/own-stop.sh"}]},
            {"matcher": "*", "hooks": [{"type": "command", "command": gr, "timeout": 20}]},
        ],
        "PreToolUse": [
            {"matcher": "Bash", "hooks": [{"type": "command", "command": fm}]},
        ],
    },
    "disableSkillShellExecution": True,
    "permissions": {"allow": ["Bash(ls)"]},
}
open(".claude/settings.json", "w").write(json.dumps(doc, indent=2) + "\n")
PY
                    ;;
                repo-only)
                    FM="$fm" GR="$gr" python3 - <<'PY'
import json, os
fm, gr = os.environ["FM"], os.environ["GR"]
doc = {
    "hooks": {
        "SessionStart": [{"matcher": "startup|resume|fork", "hooks": [{"type": "command", "command": fm, "timeout": 30}]}],
        "Stop": [{"matcher": "*", "hooks": [{"type": "command", "command": gr, "timeout": 20}]}],
    },
    "disableSkillShellExecution": True,
}
open(".claude/settings.json", "w").write(json.dumps(doc, indent=2) + "\n")
PY
                    ;;
                repo-unparse)
                    printf '{ "hooks": { not json\n' > .claude/settings.json ;;
                repo-clean)
                    printf '{\n  "disableSkillShellExecution": true\n}\n' > .claude/settings.json
                    printf '%s\n%s\n' "$("$REPO_ROOT/scripts/build-agents-md.sh")" \
                        "$(printf '%s\n\n%s\n' "## Repo-specific additions" "<!-- Add your repo-specific agent guidance below this line -->")" > AGENTS.md
                    printf '@AGENTS.md\n' > CLAUDE.md
                    cp "$REPO_ROOT/.github/fleet-contributor-rules.md" .github/fleet-contributor-rules.md
                    ;;
            esac
            "$REPO_ROOT/scripts/hook-eol-gitattributes.sh" ensure .gitattributes >/dev/null
            for l in ".githooks/** linguist-vendored" ".claude/hooks/** linguist-vendored"; do
                HOOK_EOL_LINE="$l" "$REPO_ROOT/scripts/hook-eol-gitattributes.sh" ensure .gitattributes >/dev/null
            done
            git add -A
            git commit -m init >/dev/null 2>&1
            git push origin HEAD:main >/dev/null 2>&1
        )
    done
}

# ── Set up the skills-bootstrap fixtures ───────────────────────────────────
#
# Delivery is opt-in and DOUBLE-KEYED (repos.yml allowlist AND the target repo
# already carrying its own skills.lock), so the fixtures below exist to pin
# each key, plus the two ways delivery must degrade instead of damaging
# something:
#
#   bootorg/agentskills        the registry the pinned hook is fetched FROM
#                              (absent from `gh repo list` by default so it is
#                              never itself a sync target here; MOCK_INCLUDE_
#                              REGISTRY=1 puts it back for the one drift-report
#                              sub-test that needs the registry as a TARGET)
#   bootorg/repo-adopted       allowlisted + federated skills.lock + an
#                              EXISTING SessionStart entry → the happy path,
#                              and the append-don't-overwrite regression. Also
#                              carries an UNRELATED `.gitignore`, so `blocked`
#                              has to key on a rule that matches the artifact
#                              rather than on the file merely existing
#   bootorg/repo-hook-no-lock  allowlisted + hook already committed, but NO
#                              lock → the state no sync ever revisits: the
#                              hook prints `skills: DEGRADED` into every
#                              session forever
#   bootorg/repo-ignored       allowlisted + lock, but `.claude/` is
#                              gitignored → `git add` on an ignored path exits
#                              1, which under `set -euo pipefail` would abort
#                              the WHOLE FLEET RUN. It sorts third, so if the
#                              guard regresses, every repo after it silently
#                              stops syncing
#   bootorg/repo-no-lock       allowlisted, no lock → withhold (the hook with
#                              no lock is a permanent DEGRADED verdict, not a
#                              no-op)
#   bootorg/repo-not-allowed   has a lock but is NOT allowlisted → nothing
#   bootorg/repo-unparseable   allowlisted + lock, but settings.json is not
#                              valid JSON → refuse to touch it, deliver nothing
setup_bootstrap_repos() {
    echo "Setting up skills-bootstrap fixtures..."

    # The stub stands in for the real 46 KB hook: the sync only ever copies
    # bytes and compares digests, so its CONTENT is irrelevant to these tests
    # and a 4-line file keeps the fixtures readable.
    local hook_src="$TEST_DIR/pinned-hook.sh"
    cat > "$hook_src" <<'HOOK'
#!/usr/bin/env bash
# stub skills-bootstrap hook (test fixture)
echo '{"hookSpecificOutput":{"hookEventName":"SessionStart"}}'
HOOK
    BOOTSTRAP_HOOK_SHA=$(sha256sum "$hook_src" | cut -d' ' -f1)

    # A federated lock, mirroring adamdaniel.ai's live shape: two sources. If
    # the sync ever writes a lock, this is what it would flatten.
    cat > "$TEST_DIR/federated.lock" <<'LOCK'
{
  "registry": "bootorg/agentskills",
  "ref": "1111111111111111111111111111111111111111",
  "bundles": ["adam"],
  "sources": [
    {
      "registry": "bootorg/cms-platform",
      "ref": "2222222222222222222222222222222222222222",
      "bundles": ["cms-platform"],
      "layout": "skills"
    }
  ],
  "skills": {"adam/finding-unknowns": "deadbeef"}
}
LOCK

    # An existing SessionStart entry, byte-identical in shape to the one both
    # live consumers carry. It must survive registration untouched.
    cat > "$TEST_DIR/existing-settings.json" <<'JSON'
{
  "hooks": {
    "SessionStart": [
      {
        "matcher": "startup|resume",
        "hooks": [
          {
            "type": "command",
            "command": "bash \"$CLAUDE_PROJECT_DIR/scripts/setup-hooks.sh\"",
            "timeout": 30
          }
        ]
      }
    ]
  },
  "worktree": {
    "symlinkDirectories": ["vendor", "node_modules", ".bundle"]
  }
}
JSON

    local name bare work
    for name in agentskills repo-adopted repo-hook-no-lock repo-ignored \
                repo-no-lock repo-not-allowed repo-unparseable; do
        bare="$TEST_DIR/bare/bootorg_$name"
        work="$TEST_DIR/work/bootorg-$name"
        mkdir -p "$bare" "$work"
        git init --bare --initial-branch=main "$bare" >/dev/null 2>&1
        git init --initial-branch=main "$work" >/dev/null 2>&1
        cd "$work"
        git config commit.gpgsign false
        git remote add origin "$bare"

        case "$name" in
            agentskills)
                mkdir -p .claude/hooks
                cp "$hook_src" .claude/hooks/skills-bootstrap.sh
                ;;
            repo-adopted)
                cp "$TEST_DIR/federated.lock" skills.lock
                mkdir -p .claude
                cp "$TEST_DIR/existing-settings.json" .claude/settings.json
                # An ignore file that has NOTHING to say about `.claude/`.
                # The blocked probe must replay git's matcher and come back
                # "not ignored" — a check that keyed on "the repo has a
                # .gitignore" would flip this happy-path repo to blocked.
                printf 'node_modules/\n' > .gitignore
                ;;
            repo-hook-no-lock)
                # The hook is already here; the lock never arrived. Nothing in
                # the sync revisits this — it is not a to-do, it is a standing
                # DEGRADED verdict in every session the repo opens.
                mkdir -p .claude/hooks
                cp "$hook_src" .claude/hooks/skills-bootstrap.sh
                ;;
            repo-ignored)
                cp "$TEST_DIR/federated.lock" skills.lock
                printf '.claude/\n' > .gitignore
                ;;
            repo-no-lock)
                echo "# no lock here" > README.md
                ;;
            repo-not-allowed)
                cp "$TEST_DIR/federated.lock" skills.lock
                ;;
            repo-unparseable)
                cp "$TEST_DIR/federated.lock" skills.lock
                mkdir -p .claude
                printf '{ this is not json\n' > .claude/settings.json
                ;;
        esac

        cat > .agents-sync.yml <<'YAML'
sections:
  - python
YAML
        git add -A
        git commit -m "init" >/dev/null 2>&1
        git push origin HEAD:main >/dev/null 2>&1
    done

    # Byte-exact pre-sync copies of every file the sync must NOT change.
    cp "$TEST_DIR/work/bootorg-repo-adopted/skills.lock" "$TEST_DIR/repo-adopted.skills.lock.orig"
    cp "$TEST_DIR/work/bootorg-repo-unparseable/.claude/settings.json" "$TEST_DIR/repo-unparseable.settings.orig"

    # Central repos.yml fixture for this test run (NOT the real repo-root
    # repos.yml — tests must not depend on the real exclusion list or the real
    # allowlist).
    cat > "$TEST_DIR/repos.yml" <<YAML
exclude:
  - repo-excluded
default_sections:
  - rust
skills_bootstrap:
  registry: bootorg/agentskills
  path: .claude/hooks/skills-bootstrap.sh
  ref: 3333333333333333333333333333333333333333
  sha256: $BOOTSTRAP_HOOK_SHA
  repos:
    - repo-adopted
    - repo-hook-no-lock
    - repo-ignored
    - repo-no-lock
    - repo-unparseable
  # The complement, so that SILENCE is this key's pass condition here exactly
  # as it is for cron_coverage below: every other repo the mock \`gh repo list\`
  # can return is classified, and test_drift_report asserts nothing is flagged.
  # The flagging path gets its own fixture in
  # test_drift_report_skills_classification, which deletes one name from here.
  # FLOW-sequence \`repo:\` values on their own lines, so the sed that derives
  # that variant can anchor on one name without reaching into any other key.
  out_of_scope:
    - {repo: repo-with-sync, reason: test fixture}
    - {repo: repo-no-sync, reason: test fixture}
    - {repo: repo-with-existing, reason: test fixture}
    - {repo: repo-existing-no-marker, reason: test fixture}
    - {repo: repo-with-claude-md, reason: test fixture}
    - {repo: repo-up-to-date-no-claude, reason: test fixture}
    - {repo: repo-fix-claude, reason: test fixture}
    - {repo: repo-owner2-only, reason: test fixture}
    - {repo: repo-protected, reason: test fixture}
    - {repo: repo-protected-fix, reason: test fixture}
    - {repo: repo-stale, reason: test fixture}
    - {repo: repo-foreign-branch, reason: test fixture}
    - {repo: repo-not-allowed, reason: test fixture}
    - {repo: agentskills, reason: test fixture}
    - {repo: _agent-guidance, reason: test fixture}
    - {repo: repo-excluded, reason: test fixture}
# Every repo the mock \`gh repo list\` can return, across all six mock orgs that
# hold any, so
# the drift report's cron-coverage classification check finds nothing to flag.
# Silence is this block's pass condition, and test_drift_report asserts it; the
# flagging path gets its own fixture in test_drift_report_cron_classification.
#
# FLOW SEQUENCES, not block ones, on purpose: two tests derive variants of this
# file with \`sed '/- <name>/d'\`, and a block list here would have those edits
# silently reach into this key as well.
cron_coverage:
  fleet: [repo-with-sync, repo-no-sync, repo-with-existing, repo-existing-no-marker,
          repo-with-claude-md, repo-up-to-date-no-claude, repo-fix-claude,
          _agent-guidance, repo-owner2-only, repo-protected, repo-protected-fix,
          repo-stale, repo-foreign-branch, agentskills, repo-adopted,
          repo-hook-no-lock, repo-ignored, repo-no-lock, repo-not-allowed,
          repo-unparseable]
  out_of_scope: [repo-excluded]
YAML

    # Same registry and allowlist, but a WRONG digest — used by the
    # digest-mismatch test.
    sed 's/^  sha256: .*/  sha256: 00000000000000000000000000000000000000000000000000000000deadbeef/' \
        "$TEST_DIR/repos.yml" > "$TEST_DIR/repos-baddigest.yml"

    cd "$REPO_ROOT"
}

# write_stub_generator <path> — the stand-in for agentskills'
# generate_skills_lock.py.
#
# WHY A STAND-IN AND NOT THE REAL FILE. The real generator lives in the
# registry, is tested there, and is not on this runner: ci.yml checks out this
# repo and nothing else. Vendoring a copy would be a second implementation to
# keep in step with the first, which is the thing that repo's own docstring
# warns against. What this file reproduces instead is the CONTRACT
# bump-consumer-locks.sh depends on — the flags it passes, the exit codes it
# branches on, and the FAILED:/ERROR: distinction it refuses to conflate —
# faithfully enough that the fixture CONTENT decides each outcome rather than a
# switch. It computes real digests over real directories, so "the digests
# changed" is an observation and not a stub returning a canned answer.
#
# What it therefore does NOT prove: that the real generator agrees with it
# about a digest. Nothing in this repo consumes those bytes; the registry's
# own suite owns that, and this one owns the orchestration around it.
write_stub_generator() {
    cat > "$1" <<'STUBEOF'
#!/usr/bin/env python3
"""Stand-in for agentskills' generate_skills_lock.py (test fixture only).

  --check-current  exit 0 when the bundle content at the ref the lock pins
                   still matches the checkout's working tree; exit 1 with a
                   FAILED: verdict when it has moved; exit 1 with an ERROR:
                   line when it cannot tell (an unresolvable pinned ref).
                   Every source is read, primary first, and each drifted
                   source gets its OWN FAILED: headline and its own
                   remediation line — the bumper slices `/^FAILED:/,$p` and
                   `head -20` into a PR body, so a headline separated from its
                   fix is the one truncation that must not be representable.
  --only REGISTRY  scope --check-current to ONE registry the lock plans, so a
                   caller learns which half moved from the exit code of the
                   question it asked. Refuses a registry the lock does not
                   plan, one that is both primary and source, and any use
                   outside --check-current. Presence is tested with
                   `is not None`, never truthiness: `--only ''` is a value the
                   caller passed and is refused, not silently ignored.
  --repin-source '<OWNER/REPO>@[<REF>]'
                   with --repin, advance the pin of ONE federated source the
                   lock already names; an empty REF means that source's HEAD.
                   Merges by registry KEY into the inherited array — never
                   adds, drops or reorders. Every reason it declines lives in
                   `repin_source_blocker`, which --check-current consults
                   BEFORE it recommends the flag, so this stand-in cannot
                   print a command it would then reject. Without --repin it is
                   an argparse error.
  --check-format   exit 0 when every digest STORED in the lock is
                   `sha256:<64 lowercase hex>`; exit 1 with a FAILED: verdict
                   naming the offenders when any is not. Reads the file alone
                   — no checkout, no git — because that is the real flag's
                   calling convention and the bumper leans on it. An empty
                   `skills` map does not pass vacuously either: this flag
                   gates a REPAIR, where "nothing to fix" and "nothing there"
                   are different answers. It exits 1 with an ERROR: line
                   rather than a FAILED: one, as does a missing or non-map
                   `skills` — the same split a missing FILE takes. The split
                   is reproduced faithfully because the bumper BRANCHES on it:
                   only FAILED: means "these digests are malformed", and only
                   that licenses rewriting a consumer's lock.
  --repin          inherit registry / bundles / sources from the lock at -o,
                   re-resolve only `ref` (to HEAD of --repo, or --ref), and
                   rewrite the file. --registry / --bundles / --source are
                   refused alongside it, exactly as the real one refuses them,
                   so a caller that starts passing them is caught here instead
                   of de-federating a real lock in production.

Digests follow the real generator's shape — a per-file manifest of
"<relpath>\\0<sha256>\\n", then sha256 of the concatenation — read from
`git archive` for the pinned side and from the working tree for the current
side.
"""
import argparse
import hashlib
import io
import json
import re
import subprocess
import sys
import tarfile
import tempfile
from pathlib import Path

DEFAULT_LAYOUT = "plugins/{bundle}/skills"


def git(repo, *args):
    return subprocess.run(["git", "-C", str(repo), *args], capture_output=True)


# The real generator labels at the DOCUMENT boundary (`_label_digests`), not
# inside collection, so every comparison between builder outputs keeps working
# on bare hex — which is exactly why --check-current is blind to a lock's
# stored shape and why --check-format had to exist. Reproduced here at the same
# boundary: a stub that wrote bare hex would make every fixture lock malformed,
# and the anti-churn tests would then be asserting the behaviour of a defect.
LOCK_DIGEST_PREFIX = "sha256:"


def label(skills):
    return {name: LOCK_DIGEST_PREFIX + digest for name, digest in skills.items()}


def digest_dir(directory):
    entries = []
    for path in sorted(p for p in Path(directory).rglob("*") if p.is_file()):
        rel = path.relative_to(directory).as_posix()
        entries.append("%s\0%s\n" % (rel, hashlib.sha256(path.read_bytes()).hexdigest()))
    return hashlib.sha256("".join(sorted(entries)).encode("utf-8")).hexdigest()


def collect(root, bundles, layout):
    skills = {}
    for bundle in bundles:
        base = Path(root) / layout.format(bundle=bundle)
        if not base.is_dir():
            continue
        for skill in sorted(p for p in base.iterdir() if p.is_dir()):
            skills["%s/%s" % (bundle, skill.name)] = digest_dir(skill)
    return skills


def at_ref(repo, ref, bundles, layout):
    if git(repo, "cat-file", "-e", "%s^{commit}" % ref).returncode != 0:
        sys.exit("ERROR: cannot resolve ref '%s' in %s" % (ref, repo))
    proc = git(repo, "archive", "--format=tar", ref)
    if proc.returncode != 0:
        sys.exit("ERROR: git archive %s failed in %s" % (ref, repo))
    with tempfile.TemporaryDirectory() as scratch:
        with tarfile.open(fileobj=io.BytesIO(proc.stdout)) as archive:
            try:
                archive.extractall(scratch, filter="data")
            except TypeError:  # Python < 3.11.4 has no extraction filters
                archive.extractall(scratch)
        return collect(scratch, bundles, layout)


_SHA_RE = re.compile(r"[0-9a-f]{40}")


def repin_source_blocker(extras, registry, primary_registry):
    """Why `--repin-source <registry>@` cannot advance that source — or None.

    ONE predicate, read by the flag that REFUSES (apply_repin_sources) and by
    the report that RECOMMENDS (--check-current), which is the real
    generator's shape and the reason it has that shape: two sites answering
    separately is how a tool prints a command it then rejects at exit 1,
    leaving a drifted lock with no route the tool itself will accept. The
    fleet bumper builds `--repin-source` from its own list of drifted
    registries, so it walks into that exit 1 as surely as a human would.
    """
    matched = [s for s in extras if s["registry"] == registry]
    if registry == primary_registry:
        if matched:
            return ("this lock names that registry as BOTH its primary registry and a "
                    "federated source, so under one name there is no spec that reaches "
                    "the federated entry alone")
        return ("that is this lock's PRIMARY registry, not a federated source; the "
                "primary's pin is what --ref (or bare --repin) advances")
    if not matched:
        known = ", ".join(dict.fromkeys(s["registry"] for s in extras)) or "none"
        return ("that is not a source this lock federates (%s); ADDING a source changes "
                "what the lock means and is a plain generate, not a re-pin" % known)
    if len(matched) > 1:
        # Representable and --check green: uniqueness is keyed on BUNDLE, so
        # two entries may share a registry with different bundles and
        # independent pins. Merging by registry key would advance BOTH from one
        # spec — a pin nobody named, with digests nobody reviewed, at exit 0.
        claimed = "; ".join(", ".join(s["bundles"]) or "no bundles" for s in matched)
        return ("this lock federates that registry twice, under [%s], each with its own "
                "pin — so one spec names two sources and advancing 'it' has two answers"
                % claimed)
    if not _SHA_RE.fullmatch(matched[0]["ref"]):
        # A branch name resolves in ANY clone, so it proves nothing about which
        # repository the checkout is; the pin is the whole proof.
        return ("this lock pins that source at %r, which is not a commit sha — and the "
                "commit the lock pins is the ONLY thing that proves the checkout this "
                "would re-pin from is that registry at all" % matched[0]["ref"])
    return None


def repin_primary_blocker(lock, output):
    """Why a --repin cannot advance this lock's PRIMARY pin — or None.

    Consulted by the report as well as by --repin, because EVERY command
    --check-current prints is a `--repin`, the federated one included, so a
    primary-side refusal rejects a source's remediation too.
    """
    pinned = lock.get("ref")
    if not isinstance(pinned, str) or not pinned:
        return ("%s: 'ref' is missing or unusable (%r); --repin advances an existing "
                "pin and this lock has none to advance" % (output, pinned))
    if not _SHA_RE.fullmatch(pinned):
        return ("%s pins '%s' at %r, which is not a commit sha — and the commit the lock "
                "pins is the ONLY thing that proves the clone --repin reads is that "
                "registry" % (output, lock.get("registry"), pinned))
    return None


def select_sources(lock, only):
    """The real generator's --only, filtering EXTRAS before anything is located.

    Filtering up front rather than filtering plan()'s output is what keeps an
    unrelated source's missing checkout from deciding this source's answer:
    plan() exits on the first source it has no override for.

    Returns (extras subset, include_primary).
    """
    extras = list(lock.get("sources") or [])
    if only is None:
        return extras, True
    matched = [source for source in extras if source["registry"] == only]
    if only == lock["registry"]:
        if matched:
            sys.exit("ERROR: --only %s: this lock names it as BOTH its primary registry "
                     "and a federated source, so scoping to it has two answers" % only)
        return [], True
    if not matched:
        planned = ", ".join(dict.fromkeys(
            [lock["registry"]] + [source["registry"] for source in extras]))
        sys.exit("ERROR: --only %s: not a registry this lock plans. It plans %s — name "
                 "one of those exactly as the lock spells it." % (only, planned))
    return matched, False


def apply_repin_sources(lock, specs, overrides):
    """Merge --repin-source pins into the INHERITED array. Never adds, never drops.

    An untouched source comes back BY REFERENCE, so it re-serializes byte for
    byte; a named one comes back as a copy with only `ref` replaced, so key
    order survives too. That is the merge-by-key property `--source` does not
    have, and it is what the fleet's non-de-federation assertion rests on.
    """
    extras = list(lock.get("sources") or [])
    wanted = {}
    for spec in specs:
        registry, sep, ref = spec.rpartition("@")
        if not sep:
            sys.exit("ERROR: --repin-source %r: expected '<OWNER/REPO>@[<ref>]'" % spec)
        if registry in wanted:
            sys.exit("ERROR: --repin-source names %s twice; one pin per source" % registry)
        wanted[registry] = ref
    for registry in wanted:
        # Read, never re-derived: a second copy of any of these conditions is
        # how the refusal and the report drift into disagreeing about the same
        # command.
        blocker = repin_source_blocker(extras, registry, lock["registry"])
        if blocker:
            sys.exit("ERROR: --repin-source %s: %s" % (registry, blocker))
    merged = []
    for source in extras:
        ref = wanted.get(source["registry"])
        if ref is None:
            merged.append(source)            # untouched, byte-identical
            continue
        if source["registry"] not in overrides:
            sys.exit("ERROR: %s: no checkout — pass --source-repo '%s=<path>'"
                     % (source["registry"], source["registry"]))
        path = overrides[source["registry"]]
        # The same identity probe --repin does for the primary, and for the
        # same reason: the lock names a registry, --source-repo names a
        # directory, and nothing else ties the two together. A fork or a
        # same-named repo under another owner sits at that path just as
        # happily, and HEAD resolves in any git repo at all — so without this
        # the wrong clone's HEAD is written under the right registry's name at
        # exit 0. The pin the lock ALREADY carries is the proof, which is only
        # true because repin_source_blocker has refused a non-sha pin above.
        if git(path, "cat-file", "-e", "%s^{commit}" % source["ref"]).returncode != 0:
            sys.exit("ERROR: %s does not contain %s, the commit this lock pins for '%s' "
                     "— so this checkout is not that registry, and re-pinning from it "
                     "would write a commit the registry does not have"
                     % (path, source["ref"], source["registry"]))
        if not ref:
            # Resolved HERE, so a literal `HEAD` can never be written into a lock.
            proc = git(path, "rev-parse", "--verify", "HEAD^{commit}")
            if proc.returncode != 0:
                sys.exit("ERROR: cannot resolve HEAD in %s" % path)
            ref = proc.stdout.decode().strip()
        merged.append({**source, "ref": ref})
    return merged


def plan(lock, repo, overrides, extras):
    sources = [{
        "registry": lock["registry"],
        "ref": lock["ref"],
        "bundles": lock["bundles"],
        "layout": DEFAULT_LAYOUT,
        "path": Path(repo),
    }]
    for source in extras:
        key = source["registry"]
        if key not in overrides:
            sys.exit("ERROR: %s: no checkout — pass --source-repo '%s=<path>'" % (key, key))
        sources.append({
            "registry": key,
            "ref": source["ref"],
            "bundles": source["bundles"],
            "layout": source.get("layout", DEFAULT_LAYOUT),
            "path": Path(overrides[key]),
        })
    return sources


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--check-current", action="store_true")
    parser.add_argument("--only", metavar="REGISTRY", default=None)
    parser.add_argument("--check-format", action="store_true")
    parser.add_argument("--repin", action="store_true")
    parser.add_argument("--repin-source", metavar="'OWNER/REPO@[REF]'",
                        action="append", default=None)
    parser.add_argument("--repo")
    parser.add_argument("--ref")
    parser.add_argument("--registry")
    parser.add_argument("--bundles")
    parser.add_argument("--source", action="append")
    parser.add_argument("--source-repo", action="append", default=[])
    parser.add_argument("-o", "--output", required=True)
    args = parser.parse_args()

    if args.repin and (args.registry or args.bundles or args.source):
        parser.error("--repin inherits the lock's identity; --registry / --bundles / "
                     "--source would override it")
    # --repin-source is deliberately NOT in that list. It merges by registry
    # key and never replaces the array, so folding it in would make the one
    # flag that can fix a federated pin an error alongside the only flag it
    # means anything with.
    # `is not None`, never truthiness, in all three. argparse leaves an
    # unpassed flag as None, so presence is what these guards are about and an
    # EMPTY value is still a value the caller passed — `--only "$REG"` with an
    # unset REG is the ordinary failure mode of a shell caller, which the fleet
    # bumper is. Testing truth let `--only ''` slip both guards and degrade the
    # run into a different command silently.
    if args.repin_source is not None and not args.repin:
        parser.error("--repin-source advances a pin the lock already carries, so it "
                     "only means anything alongside --repin")
    if args.only is not None and not args.check_current:
        parser.error("--only scopes --check-current; pass it alongside that flag.")
    if args.only is not None and args.check_format:
        parser.error("--only scopes --check-current alone; --check-format reads the "
                     "file alone and cannot be narrowed to one registry.")

    overrides = dict(spec.split("=", 1) for spec in args.source_repo)
    output = Path(args.output)
    if not output.is_file():
        sys.exit("ERROR: %s does not exist" % output)
    lock = json.loads(output.read_text(encoding="utf-8"))

    # Answered HERE, above plan(), because reading nothing but the file is this
    # flag's calling convention and not an incidental economy: the bumper runs
    # it per consumer lock and plan() would exit ERROR: for any federated lock
    # whose source checkout this call was not given.
    if args.check_format:
        skills = lock.get("skills")
        # ERROR:, not FAILED:, and that is the whole point of reproducing
        # these two branches at all. `FAILED:` is the bumper's licence to
        # REWRITE a consumer's lock; neither of these is an answer about
        # digest shape, so neither may claim it. The real generator says
        # ERROR: here for exactly that reason — a lock with no skills is
        # "nothing there", which a re-pin does not repair, and reading it as
        # "malformed" is what put an empty map into a nightly re-pin loop with
        # no exit from it.
        if not isinstance(skills, dict):
            print("ERROR: %s has no usable 'skills' map (got %s), so it holds "
                  "no digests whose shape could be wrong"
                  % (output, type(skills).__name__))
            return 1
        if not skills:
            print("ERROR: %s lists no skills at all, so nothing in it has a "
                  "digest to be in the right shape" % output)
            return 1
        # Names only, never the offending VALUE: a bare 64-hex digest beside a
        # keyword-bearing name is precisely what gitleaks' generic-api-key rule
        # fires on, and this report is written for CI logs.
        offenders = [name for name in sorted(skills)
                     if not (isinstance(skills[name], str)
                             and re.fullmatch(r"sha256:[0-9a-f]{64}", skills[name]))]
        if not offenders:
            print("OK: every digest in %s is sha256:<64 hex> (%d skills)."
                  % (output, len(skills)))
            return 0
        print("FAILED: %d of %d digests in %s are not sha256:<64 lowercase hex>."
              % (len(offenders), len(skills), output))
        # The REMEDIATION line, and it carries `--ref` naming this lock's own
        # pin. Reproduced because the bumper quotes this whole verdict verbatim
        # into a PR body and then tells the reviewer it is the command that ran
        # — a claim only checkable if the line is here to check. The real
        # generator charset-guards the value it prints (agentskills #108); what
        # is load-bearing for the bumper is that the ref named is the lock's
        # OWN, so a re-pin that moved the pin would leave the body quoting a
        # command that cannot reproduce the diff beneath it.
        print("  python3 scripts/generate_skills_lock.py --repin --ref %s "
              "--repo <a clone of the registry this lock names> -o <this lock>"
              % lock.get("ref"))
        for name in offenders:
            print("  - %s" % name)
        return 1

    if args.check_current:
        selected, include_primary = select_sources(lock, args.only)
        sources = plan(lock, args.repo, overrides, selected)
        if not include_primary:
            # Dropped AFTER planning: a scoped run should still refuse a lock
            # that cannot be planned at all. It is the READING of the primary
            # that a scoped question has no business doing.
            sources = sources[1:]
        # The ref of the FIRST source this run planned. Unscoped that is the
        # primary, so these bytes are what they always were.
        scoped_ref = lock["ref"] if include_primary else selected[0]["ref"]
        drifted = []
        for index, source in enumerate(sources):
            pinned = at_ref(source["path"], source["ref"], source["bundles"], source["layout"])
            here = collect(source["path"], source["bundles"], source["layout"])
            differences = []
            for name in sorted(set(here) - set(pinned)):
                differences.append("added: '%s' is in the working tree but not at %s"
                                   % (name, source["ref"]))
            for name in sorted(set(pinned) - set(here)):
                differences.append("removed: '%s' is at %s but not in the working tree"
                                   % (name, source["ref"]))
            for name in sorted(set(pinned) & set(here)):
                if pinned[name] != here[name]:
                    differences.append("changed: '%s' differs from its content at %s"
                                       % (name, source["ref"]))
            if differences:
                drifted.append((source, include_primary and index == 0, differences))
        if not drifted:
            print("OK: the working tree still matches %s." % scoped_ref)
            return 0
        # ONE BLOCK PER DRIFTED SOURCE, primary first (plan order gives that),
        # every headline at column 0, and every headline that HAS a remediation
        # line immediately followed by it. bump-consumer-locks.sh branches on
        # `grep -q '^FAILED:'` and slices `sed -n '/^FAILED:/,$p' | head -20`
        # into a PR body, so a truncation may drop a trailing block but must
        # never separate a headline from the command that fixes it.
        #
        # A block whose repair this generator would REFUSE carries no command
        # at all and states the reason inside its own headline. Printing one
        # anyway sends its reader — or the fleet bumper, which builds the same
        # flag from its own list of drifted registries — to an exit 1 with
        # nothing else offered. Asked before the command is printed, never
        # after it is rejected.
        all_extras = list(lock.get("sources") or [])
        primary_blocked = repin_primary_blocker(lock, output)
        primary_drifted = any(is_primary for _, is_primary, _ in drifted)
        for source, is_primary, differences in drifted:
            if is_primary:
                if primary_blocked:
                    print("FAILED: the bundle has moved on since %s, which %s still "
                          "pins. No re-pin command is printed for it because this "
                          "generator would refuse one: %s"
                          % (lock["ref"], output, primary_blocked))
                else:
                    print("FAILED: the bundle has moved on since %s, which %s still pins."
                          % (lock["ref"], output))
                    print("  python3 scripts/generate_skills_lock.py --repin")
            else:
                blocker = primary_blocked or repin_source_blocker(
                    all_extras, source["registry"], lock["registry"])
                if blocker:
                    print("FAILED: %s's bundles have moved on since %s, which %s still "
                          "pins for it. No --repin-source command is printed for it "
                          "because this generator would refuse one: %s"
                          % (source["registry"], source["ref"], output, blocker))
                else:
                    print("FAILED: %s's bundles have moved on since %s, which %s still "
                          "pins for it." % (source["registry"], source["ref"], output))
                    # `--ref` is part of the command, not decoration: --repin
                    # does not inherit `ref`, so a source-only repair printed
                    # without one advances the PRIMARY pin as a side effect.
                    # Dropped when the primary drifted too, because its own
                    # block is already telling the reader to advance it.
                    anchor = "" if primary_drifted else "--ref %s " % lock["ref"]
                    print("  python3 scripts/generate_skills_lock.py --repin "
                          "%s--repin-source '%s@'" % (anchor, source["registry"]))
            for line in differences:
                print("  - %s" % line)
        return 1

    if args.repin:
        # Merged BEFORE planning, so the digests of an advanced source are read
        # at its new ref and the array written below is the merged one.
        extras = (apply_repin_sources(lock, args.repin_source, overrides)
                  if args.repin_source is not None else list(lock.get("sources") or []))
        sources = plan(lock, args.repo, overrides, extras)
        # The real generator's probe: a clone that IS this registry contains
        # the commit the lock already pins — which needs that pin to BE a
        # commit, since `main^{commit}` resolves in every clone with a main
        # branch and would turn the probe into a formality any impostor passes.
        primary_blocker = repin_primary_blocker(lock, output)
        if primary_blocker:
            sys.exit("ERROR: %s" % primary_blocker)
        if git(args.repo, "cat-file", "-e", "%s^{commit}" % lock["ref"]).returncode != 0:
            sys.exit("ERROR: %s does not contain %s, the commit %s pins for '%s'"
                     % (args.repo, lock["ref"], output, lock["registry"]))
        if args.ref:
            new_ref = args.ref
        else:
            proc = git(args.repo, "rev-parse", "--verify", "HEAD^{commit}")
            if proc.returncode != 0:
                sys.exit("ERROR: cannot resolve HEAD in %s" % args.repo)
            new_ref = proc.stdout.decode().strip()
        sources[0]["ref"] = new_ref
        skills = {}
        for source in sources:
            skills.update(at_ref(source["path"], source["ref"],
                                 source["bundles"], source["layout"]))
        document = {
            "registry": lock["registry"],
            "ref": new_ref,
            "bundles": lock["bundles"],
        }
        # Inherited — never rebuilt from flags. A source --repin-source did
        # not name comes through by reference and re-serializes byte for byte;
        # a named one differs in `ref` alone. This is the whole federation
        # property the fleet test asserts.
        if extras:
            document["sources"] = extras
        document["skills"] = label(dict(sorted(skills.items())))
        document["generated_from"] = new_ref
        output.write_text(json.dumps(document, indent=2, ensure_ascii=False) + "\n",
                          encoding="utf-8")
        print("Wrote %s: %d skills at %s." % (output, len(skills), new_ref))
        return 0

    parser.error("nothing to do: pass --check-current, --check-format or --repin")


if __name__ == "__main__":
    sys.exit(main())
STUBEOF
    chmod +x "$1"
}

# write_strip_scoped_flags <path> — a one-purpose editor that removes the two
# federated flags from a copy of the stand-in generator, so a run can meet the
# generator that predates them. Written to a file rather than inlined because
# it has to state, in code, exactly which lines it expects to find: a
# text-surgery strip that silently matches nothing produces a stub with the
# flags still in it, and the degraded-path test would then be exercising the
# ordinary path while reporting PASS.
write_strip_scoped_flags() {
    cat > "$1" <<'STRIPEOF'
#!/usr/bin/env python3
"""Remove --only and/or --repin-source from a copy of the stand-in generator.

    strip-scoped-flags.py <path> [both|only|repin-source]

PARAMETERISED, because the script's own comment makes "BOTH, OR NEITHER" a
load-bearing invariant and stripping both together is the one case that cannot
exercise it: a run where FED_ADVANCE_AVAILABLE were set per flag would degrade
identically. The two one-missing shapes are the ones that would notice.
"""
import io
import sys

path = sys.argv[1]
which = sys.argv[2] if len(sys.argv) > 2 else "both"
if which not in ("both", "only", "repin-source"):
    sys.exit("strip: unknown selection %r" % which)
text = io.open(path, encoding="utf-8").read()

ONLY_CUTS = [
    '    parser.add_argument("--only", metavar="REGISTRY", default=None)\n',
    '    if args.only is not None and not args.check_current:\n'
    '        parser.error("--only scopes --check-current; pass it alongside that flag.")\n'
    '    if args.only is not None and args.check_format:\n'
    '        parser.error("--only scopes --check-current alone; --check-format reads the "\n'
    '                     "file alone and cannot be narrowed to one registry.")\n',
]
ONLY_SWAPS = [
    ("select_sources(lock, args.only)", "select_sources(lock, None)"),
]
SOURCE_CUTS = [
    '    parser.add_argument("--repin-source", metavar="\'OWNER/REPO@[REF]\'",\n'
    '                        action="append", default=None)\n',
    '    if args.repin_source is not None and not args.repin:\n'
    '        parser.error("--repin-source advances a pin the lock already carries, so it "\n'
    '                     "only means anything alongside --repin")\n',
]
SOURCE_SWAPS = [
    ("if args.repin_source is not None else", "if False else"),
    ("apply_repin_sources(lock, args.repin_source, overrides)",
     "apply_repin_sources(lock, [], overrides)"),
]

cuts, swaps, survivors = [], [], []
if which in ("both", "only"):
    cuts += ONLY_CUTS
    swaps += ONLY_SWAPS
    survivors.append("args.only")
if which in ("both", "repin-source"):
    cuts += SOURCE_CUTS
    swaps += SOURCE_SWAPS
    survivors.append("args.repin_source")

for cut in cuts:
    if text.count(cut) != 1:
        sys.exit("strip: expected exactly one of:\n%s" % cut)
    text = text.replace(cut, "")
for old, new in swaps:
    if text.count(old) != 1:
        sys.exit("strip: expected exactly one %r" % old)
    text = text.replace(old, new)
for name in survivors:
    if name in text:
        sys.exit("strip: a reference to the removed %s survived" % name)
# And the converse, which is what makes a PARTIAL strip a real fixture rather
# than a full one under another name: the flag that was NOT selected has to
# still be there.
kept = {"only": "args.repin_source", "repin-source": "args.only"}.get(which)
if kept and kept not in text:
    sys.exit("strip: %s was removed but only %s was asked for" % (kept, which))

io.open(path, "w", encoding="utf-8").write(text)
STRIPEOF
}

# write_only_bundles_stub <path> — a one-purpose editor that gives a copy of
# the stand-in generator NO `--only` and an unrelated flag whose name merely
# BEGINS `--only`. The false-positive fixture for the capability probe, and it
# has to be built by surgery for the same reason the strip above is: an editor
# that quietly matched nothing would leave the real `--only` in place and the
# probe test would pass against the flag it is meant to be missing.
#
# `--only-bundles` is inert here — the point is entirely what ARGPARSE does
# with it. `allow_abbrev` is on by default, so `--only <registry>` is an
# unambiguous prefix of `--only-bundles` and is silently accepted as one.
write_only_bundles_stub() {
    cat > "$1" <<'ONLYBUNDLESEOF'
#!/usr/bin/env python3
"""Replace --only with an unrelated --only-bundles in the stand-in generator."""
import io
import re
import sys

path = sys.argv[1]
text = io.open(path, encoding="utf-8").read()

CUTS = [
    '    if args.only is not None and not args.check_current:\n'
    '        parser.error("--only scopes --check-current; pass it alongside that flag.")\n'
    '    if args.only is not None and args.check_format:\n'
    '        parser.error("--only scopes --check-current alone; --check-format reads the "\n'
    '                     "file alone and cannot be narrowed to one registry.")\n',
]
SWAPS = [
    ('    parser.add_argument("--only", metavar="REGISTRY", default=None)\n',
     '    parser.add_argument("--only-bundles", metavar="LIST", default=None)\n'),
    ("select_sources(lock, args.only)", "select_sources(lock, None)"),
]

for cut in CUTS:
    if text.count(cut) != 1:
        sys.exit("only-bundles: expected exactly one of:\n%s" % cut)
    text = text.replace(cut, "")
for old, new in SWAPS:
    if text.count(old) != 1:
        sys.exit("only-bundles: expected exactly one %r" % old)
    text = text.replace(old, new)
if re.search(r"args\.only(?!_bundles)", text):
    sys.exit("only-bundles: a reference to the removed --only survived")

io.open(path, "w", encoding="utf-8").write(text)
ONLYBUNDLESEOF
}

# ── Set up the skills.lock bump fixtures ───────────────────────────────────
#
# bump-consumer-locks.sh does not compute a lock; it decides WHICH repos need
# one recomputed and calls the registry's generator to do it. So these
# fixtures are built around the two decisions that can go wrong silently:
#
#   * re-pinning a lock whose BUNDLE has not moved — churn, one PR per repo
#     per night, and the fastest way to make the fleet ignore these PRs;
#   * re-pinning a FEDERATED lock in a way that drops its other registry —
#     the trap ADR 0001 named, reachable here at fleet scale.
#
# The registry fixture therefore has three commits and only the middle one
# touches bundle content, so "the ref moved" and "the bundle moved" are
# different facts that different consumers pin. The federated source registry
# has TWO commits for the same reason on its own axis: with one, its pinned
# ref and its HEAD are the same sha, and "its pin did not move" and "its pin
# was re-resolved to HEAD" produce byte-identical fixtures — the single most
# likely de-federation bug, invisible.
#
#   bumporg/agentskills      the registry itself, carrying a stale lock of its
#                            own so the "never bump the registry" assertion is
#                            not vacuous — a regressed carve-out would produce
#                            a real PR here
#   bumporg/repo-current     pinned one commit BEHIND the registry's HEAD, but
#                            at content identical to it → no PR, no push
#   bumporg/repo-diverged    stale primary, but its bump branch already exists
#                            carrying a DIFFERENT lock (a reviewer's own commit
#                            on an open bump PR) → refused, never force-pushed
#   bumporg/repo-error       pins a commit no registry contains → a per-repo
#                            failure, never a re-pin. Sorts THIRD of ten, so
#                            the repos after it prove the run survived it
#   bumporg/repo-fed-current primary content-current, federated source MOVED →
#                            a PR that advances the SOURCE pin and holds the
#                            primary's. Each half is asked its own scoped
#                            question, so which one moved decides which one
#                            moves
#   bumporg/repo-fed-stale   BOTH halves moved → one PR advancing both pins
#   bumporg/repo-federated   THE NEGATIVE CONTROL, and the reason this whole
#                            gate is per-source: stale primary + a federated
#                            source that is content-CURRENT but pinned behind
#                            its own HEAD → the primary ref advances and
#                            sources[0].ref must NOT. A combined verdict says
#                            FAILED here (the primary moved) and would advance
#                            the federated pin too, on every routine bump
#                            night, across the fleet
#   bumporg/repo-inverted    the federation inverted — cms-platform primary,
#                            the bumped registry only a source → skipped, so
#                            no other registry's pin is advanced under this
#                            registry's name
#   bumporg/repo-no-lock     declares no bundles at all → skipped
#   bumporg/repo-other-registry  a lock for some other registry → skipped
#   bumporg/repo-stale       stale primary → PR, ref advanced, digests changed
setup_bump_repos() {
    echo "Setting up skills.lock bump fixtures..."

    # The stand-in generator, written where the real one lives inside its own
    # registry (scripts/generate_skills_lock.py), because that is where
    # bump-consumer-locks.sh looks for it by default.
    mkdir -p "$TEST_DIR/registry/scripts" \
             "$TEST_DIR/registry/plugins/adam/skills/finding-unknowns" \
             "$TEST_DIR/registry/plugins/adam/skills/writing-adrs"
    write_stub_generator "$TEST_DIR/registry/scripts/generate_skills_lock.py"
    write_strip_scoped_flags "$TEST_DIR/strip-scoped-flags.py"
    write_only_bundles_stub "$TEST_DIR/only-bundles-stub.py"

    echo "v1" > "$TEST_DIR/registry/plugins/adam/skills/finding-unknowns/SKILL.md"
    echo "v1" > "$TEST_DIR/registry/plugins/adam/skills/writing-adrs/SKILL.md"
    git init --initial-branch=main "$TEST_DIR/registry" >/dev/null 2>&1
    cd "$TEST_DIR/registry"
    git config commit.gpgsign false
    git add -A && git commit -m "skills v1" >/dev/null 2>&1
    BUMP_REF_OLD=$(git rev-parse HEAD)
    echo "v2" > plugins/adam/skills/finding-unknowns/SKILL.md
    git add -A && git commit -m "edit a skill" >/dev/null 2>&1
    BUMP_REF_CONTENT=$(git rev-parse HEAD)
    # A commit that moves HEAD without touching a bundle. This is what makes
    # repo-current's "no PR" a real assertion rather than a tautology: its ref
    # IS behind HEAD, and it must still not be re-pinned.
    echo "# registry" > README.md
    git add -A && git commit -m "docs only" >/dev/null 2>&1
    BUMP_REF_HEAD=$(git rev-parse HEAD)

    # The federated source, on its own cadence — never advanced by a bump.
    # It carries its bundle twice: under its own `skills` layout, which is how
    # every federated consumer names it, and under the default
    # plugins/{bundle}/skills, which is the only layout a PRIMARY can have
    # (the generator materialises the primary with DEFAULT_LAYOUT and a lock
    # records no layout for it). repo-inverted pins it as a primary, so
    # without the second copy that fixture could never drift and "no other
    # registry's pin was advanced" would hold for the wrong reason.
    mkdir -p "$TEST_DIR/cms-platform/skills/deploy-site" \
             "$TEST_DIR/cms-platform/plugins/cms-platform/skills/publish-site"
    echo "deploy v1" > "$TEST_DIR/cms-platform/skills/deploy-site/SKILL.md"
    echo "publish v1" > "$TEST_DIR/cms-platform/plugins/cms-platform/skills/publish-site/SKILL.md"
    git init --initial-branch=main "$TEST_DIR/cms-platform" >/dev/null 2>&1
    cd "$TEST_DIR/cms-platform"
    git config commit.gpgsign false
    git add -A && git commit -m "deploy-site" >/dev/null 2>&1
    BUMP_SRC_REF=$(git rev-parse HEAD)
    # Captured BEFORE this second commit, so a fixture pinning it is genuinely
    # BEHIND this source's content. Without it a re-pin that re-resolved each
    # sources[].ref to HEAD would leave the lock byte for byte where it was,
    # and the assertions that its pin "did not move" could not fail.
    echo "deploy v2" > "$TEST_DIR/cms-platform/skills/deploy-site/SKILL.md"
    echo "publish v2" > "$TEST_DIR/cms-platform/plugins/cms-platform/skills/publish-site/SKILL.md"
    git add -A && git commit -m "deploy v2" >/dev/null 2>&1
    BUMP_SRC_CONTENT=$(git rev-parse HEAD)
    # The federated twin of the registry's "docs only" commit above, and the
    # reason THE NEGATIVE CONTROL can fail at all. A source pinned at
    # BUMP_SRC_CONTENT is content-CURRENT while its ref sits behind HEAD, so a
    # run that advanced it anyway writes BUMP_SRC_HEAD and is caught. Pin the
    # negative control at HEAD instead and "did not advance" and "advanced to
    # HEAD" are the same bytes — a green light wired to nothing.
    echo "# cms-platform" > README.md
    git add -A && git commit -m "docs only" >/dev/null 2>&1
    BUMP_SRC_HEAD=$(git rev-parse HEAD)

    BUMP_CHECKOUTS_ARG="bumporg/agentskills=$TEST_DIR/registry bumporg/cms-platform=$TEST_DIR/cms-platform"

    local name bare work
    for name in agentskills repo-current repo-diverged repo-error \
                repo-fed-current repo-fed-stale repo-federated repo-inverted \
                repo-leftover repo-no-lock repo-other-registry repo-stale; do
        bare="$TEST_DIR/bare/bumporg_$name"
        work="$TEST_DIR/work/bumporg-$name"
        mkdir -p "$bare" "$work"
        git init --bare --initial-branch=main "$bare" >/dev/null 2>&1
        git init --initial-branch=main "$work" >/dev/null 2>&1
        cd "$work"
        git config commit.gpgsign false
        git remote add origin "$bare"
        echo "# $name" > README.md

        case "$name" in
            agentskills|repo-stale|repo-diverged|repo-leftover)
                seed_bump_lock skills.lock "bumporg/agentskills" "$BUMP_REF_OLD"
                ;;
            repo-current)
                seed_bump_lock skills.lock "bumporg/agentskills" "$BUMP_REF_CONTENT"
                ;;
            repo-federated)
                # THE NEGATIVE CONTROL. Its source is pinned at
                # $BUMP_SRC_CONTENT — content-current, ref behind that source's
                # HEAD — while its PRIMARY is stale. So the primary's question
                # answers FAILED and the source's answers OK, and the only
                # thing that keeps sources[0].ref where it is is that the two
                # were asked separately.
                #
                # The sources baseline is written by the FIXTURE, before the
                # generator ever sees this lock. Comparing generator output
                # against generator output is a tautology: a generator that
                # mangles or drops `sources` mangles the baseline identically
                # and the byte-for-byte assertion still passes.
                seed_bump_lock skills.lock "bumporg/agentskills" "$BUMP_REF_OLD" \
                    "$BUMP_SRC_CONTENT" fill "$TEST_DIR/repo-federated.sources.expected"
                ;;
            repo-fed-current)
                # The mirror of the negative control: the PRIMARY is
                # content-current and the SOURCE has moved. The re-pin this
                # produces must hold the primary's pin and advance the
                # source's — the opposite assignment, from the opposite pair
                # of answers.
                seed_bump_lock skills.lock "bumporg/agentskills" "$BUMP_REF_CONTENT" \
                    "$BUMP_SRC_REF"
                ;;
            repo-fed-stale)
                # Both halves moved. One PR, both pins advanced: a stale
                # primary and a moved source are independent facts, and the
                # re-pin that fixes one is the re-pin that fixes the other.
                seed_bump_lock skills.lock "bumporg/agentskills" "$BUMP_REF_OLD" \
                    "$BUMP_SRC_REF"
                ;;
            repo-inverted)
                seed_inverted_lock skills.lock
                ;;
            repo-error)
                # A 40-hex ref no registry contains: the generator cannot say
                # whether this lock is current, and "cannot say" must never be
                # read as "re-pin it".
                seed_bump_lock skills.lock "bumporg/agentskills" \
                    "9999999999999999999999999999999999999999" "" nofill
                ;;
            repo-other-registry)
                seed_bump_lock skills.lock "bumporg/elsewhere" \
                    "8888888888888888888888888888888888888888" "" nofill
                ;;
            repo-no-lock)
                : # declares no bundles at all
                ;;
        esac

        git add -A
        git commit -m "init" >/dev/null 2>&1
        git push origin HEAD:main >/dev/null 2>&1
    done

    # repo-diverged additionally carries an already-open bump branch whose
    # lock is NOT the one a run would push — the stand-in for a reviewer's own
    # commit on an open bump PR, which is the one thing this repo's AGENTS.md
    # records force-pushing as destroying.
    cd "$TEST_DIR/work/bumporg-repo-diverged"
    git checkout -q -b skills-lock-bump/update
    python3 "$TEST_DIR/registry/scripts/generate_skills_lock.py" --repin \
        --repo "$TEST_DIR/registry" --ref "$BUMP_REF_CONTENT" -o skills.lock >/dev/null
    git add -A
    git commit -m "a reviewer's own edit on the bump branch" >/dev/null 2>&1
    git push origin HEAD:refs/heads/skills-lock-bump/update >/dev/null 2>&1
    git checkout -q main

    # repo-leftover is repo-diverged's opposite, and the distinction is the
    # whole point of the self-heal: its bump branch also carries content the
    # run would not push, but every commit on it is ALREADY on main — the
    # residue of a bump PR that merged and whose branch nobody deleted.
    #
    # Pointed straight at main, so the compare API answers "identical" and the
    # branch is provably carrying nothing. Measured 2026-08-25, this was the
    # real fleet's state in five repos at once, and it silently disabled the
    # re-pinner in every one of them.
    cd "$TEST_DIR/work/bumporg-repo-leftover"
    git push origin main:refs/heads/skills-lock-bump/update >/dev/null 2>&1

    # Byte-exact pre-run copies of the two locks no bump may touch.
    cp "$TEST_DIR/work/bumporg-repo-current/skills.lock" "$TEST_DIR/repo-current.lock.orig"
    cp "$TEST_DIR/work/bumporg-repo-stale/skills.lock" "$TEST_DIR/repo-stale.lock.orig"
    cp "$TEST_DIR/work/bumporg-repo-federated/skills.lock" "$TEST_DIR/repo-federated.lock.orig"

    cd "$REPO_ROOT"
}

# seed_bump_lock <path> <registry> <ref> [<federated source ref>] [nofill]
#                [<sources baseline file>]
#
# Writes a lock and then fills in its digests by running the stand-in
# generator's own --repin at that same ref, so a fixture lock is generator
# OUTPUT rather than hand-written JSON — the same reason the bootstrap
# fixtures register through register-bootstrap-hook.sh instead of pasting a
# settings.json. `nofill` skips that step for the two locks the generator
# cannot read (a ref no registry has, a registry with no checkout).
#
# The optional sources baseline is the ONE thing deliberately captured before
# the generator runs: an assertion that a bumped lock's `sources` survived
# byte for byte is worthless if both sides came out of the generator, because
# a generator that mangles the array mangles the baseline the same way.
seed_bump_lock() {
    local path="$1" registry="$2" ref="$3" source_ref="${4:-}" mode="${5:-fill}"
    local sources_baseline="${6:-}"
    python3 -c '
import json, sys
path, registry, ref, source_ref, baseline = sys.argv[1:6]
doc = {"registry": registry, "ref": ref, "bundles": ["adam"]}
if source_ref:
    doc["sources"] = [{
        "registry": "bumporg/cms-platform",
        "ref": source_ref,
        "bundles": ["cms-platform"],
        "layout": "skills",
    }]
doc["skills"] = {}
doc["generated_from"] = ref
with open(path, "w", encoding="utf-8") as handle:
    handle.write(json.dumps(doc, indent=2, ensure_ascii=False) + "\n")
if baseline:
    with open(baseline, "w", encoding="utf-8") as handle:
        handle.write(json.dumps(doc.get("sources"), indent=2, ensure_ascii=False) + "\n")
' "$path" "$registry" "$ref" "$source_ref" "$sources_baseline"

    [[ "$mode" == "nofill" ]] && return 0

    local source_args=()
    [[ -n "$source_ref" ]] && source_args=(--source-repo "bumporg/cms-platform=$TEST_DIR/cms-platform")
    python3 "$TEST_DIR/registry/scripts/generate_skills_lock.py" --repin \
        --repo "$TEST_DIR/registry" --ref "$ref" \
        ${source_args[@]+"${source_args[@]}"} -o "$path" >/dev/null
}

# strip_digest_labels <path> — rewrite a generated lock's digests back to bare
# hex, reproducing the eight real consumer locks that were written before the
# generator labelled anything. Deliberately a MUTATION of real generator output
# rather than a hand-typed lock: the digests stay the true ones for the ref the
# lock pins, so --check-current still answers OK at exit 0 on it and the only
# thing wrong with the fixture is the one thing under test. A hand-written lock
# would risk failing the currency question too and prove nothing about which
# gate fired.
#
# Fails loudly on a lock it did not change. A silent no-op here — an empty
# `skills` map, a lock already bare, a schema that moved — would seed a fixture
# identical to its own control, and every assertion downstream would pass while
# testing nothing.
strip_digest_labels() {
    python3 -c '
import json, sys
path = sys.argv[1]
with open(path, encoding="utf-8") as handle:
    doc = json.load(handle)
skills = doc.get("skills") or {}
if not skills:
    sys.exit("strip_digest_labels: %s lists no skills to strip" % path)
stripped = 0
for name, digest in list(skills.items()):
    if isinstance(digest, str) and digest.startswith("sha256:"):
        skills[name] = digest[len("sha256:"):]
        stripped += 1
if stripped != len(skills):
    sys.exit("strip_digest_labels: %s had %d of %d digests labelled; expected all"
             % (path, stripped, len(skills)))
with open(path, "w", encoding="utf-8") as handle:
    handle.write(json.dumps(doc, indent=2, ensure_ascii=False) + "\n")
' "$1"
}

# seed_inverted_lock <path> — the same federation with the roles swapped:
# bumporg/cms-platform is the PRIMARY and bumporg/agentskills appears only
# under `sources`. Generator output like every other fixture lock. Nothing in
# the real fleet has this shape yet, and nothing rejected it either — a bump
# of agentskills would have advanced cms-platform's pin instead, under a title
# naming agentskills and a sha agentskills does not contain.
seed_inverted_lock() {
    python3 -c '
import json, sys
path, primary_ref, source_ref = sys.argv[1:4]
doc = {
    "registry": "bumporg/cms-platform",
    "ref": primary_ref,
    "bundles": ["cms-platform"],
    "sources": [{
        "registry": "bumporg/agentskills",
        "ref": source_ref,
        "bundles": ["adam"],
        "layout": "plugins/{bundle}/skills",
    }],
    "skills": {},
    "generated_from": primary_ref,
}
with open(path, "w", encoding="utf-8") as handle:
    handle.write(json.dumps(doc, indent=2, ensure_ascii=False) + "\n")
' "$1" "$BUMP_SRC_REF" "$BUMP_REF_OLD"
    python3 "$TEST_DIR/registry/scripts/generate_skills_lock.py" --repin \
        --repo "$TEST_DIR/cms-platform" --ref "$BUMP_SRC_REF" \
        --source-repo "bumporg/agentskills=$TEST_DIR/registry" -o "$1" >/dev/null
}

# ── Create mock gh CLI ─────────────────────────────────────────────────────

create_mock_gh() {
    local gh_mock="$TEST_DIR/bin/gh"
    mkdir -p "$TEST_DIR/bin"

    cat > "$gh_mock" <<'GHSCRIPT'
#!/usr/bin/env bash
# Mock gh CLI for testing.
# Simulates gh repo list, gh repo clone, gh api, and gh pr.

# Parse all arguments to extract common flags
parse_jq_filter() {
    local args=("$@")
    for ((i=0; i<${#args[@]}; i++)); do
        if [[ "${args[$i]}" == "--jq" ]]; then
            echo "${args[$((i+1))]}"
            return
        fi
    done
}

# Generic flag-value extractor (e.g. parse_flag_value --body "$@"), used to
# capture gh pr create's --body for test verification.
parse_flag_value() {
    local flag="$1"; shift
    local args=("$@")
    for ((i=0; i<${#args[@]}; i++)); do
        if [[ "${args[$i]}" == "$flag" ]]; then
            echo "${args[$((i+1))]}"
            return
        fi
    done
}

# The open bump PR #42 that MOCK_OPEN_PR_REPOS stands for, as the sweep reads
# it: the bumper's own, its check still running, so the sweep leaves it open.
mock_open_pr_42() {
    printf '%s' '{"number":42,"state":"OPEN","headRefName":"skills-lock-bump/update","author":{"login":"agents-md-sync[bot]"},"isDraft":false,"mergeable":"MERGEABLE","mergeStateStatus":"UNSTABLE","reviewDecision":"","statusCheckRollup":[{"name":"ci","status":"IN_PROGRESS","conclusion":null}]}'
}

# mock_push_foreign_commit <bare repo path> <trigger> — the race a judged
# branch can lose: someone pushes to skills-lock-bump/update between the
# bumper reading it and deleting it. MOCK_REF_PUSH_ON names
# "<owner_repo>:<trigger>" pairs, a trigger being the API call after whose
# answer the push lands (`matching-refs`, `compare` or `merge`). Once per repo, marked
# inside the bare repo, so the bumper's later re-read sees the moved ref
# rather than another push. The commit is a
# person's, on top of the tip, changing nothing: what is lost if it is
# deleted is the commit itself.
mock_push_foreign_commit() {
    local bare="$1" trigger="$2" slug tip tree new
    slug=$(basename "$bare")
    [[ " ${MOCK_REF_PUSH_ON:-} " == *" $slug:$trigger "* ]] || return 0
    [[ -e "$bare/mock-foreign-push-done" ]] && return 0
    tip=$(git -C "$bare" rev-parse --verify -q refs/heads/skills-lock-bump/update) || return 0
    tree=$(git -C "$bare" rev-parse "$tip^{tree}")
    new=$(GIT_AUTHOR_NAME="A Human" GIT_AUTHOR_EMAIL="human@example.com" \
          GIT_COMMITTER_NAME="A Human" GIT_COMMITTER_EMAIL="human@example.com" \
          git -C "$bare" commit-tree "$tree" -p "$tip" -m "a person's push") || return 0
    git -C "$bare" update-ref refs/heads/skills-lock-bump/update "$new" "$tip"
    : > "$bare/mock-foreign-push-done"
}

# mock_garble_ref <bare repo path> <trigger> — a matching-refs answer that
# names skills-lock-bump/update but whose `object.sha` is not a sha. The ref
# is never touched: the branch stays exactly where it was, which is the
# point — "present but unreadable" must not be read as "absent".
# MOCK_REF_GARBLE_ON names "<owner_repo>:<trigger>" pairs, `always` garbling
# every answer and `compare` every answer after the first compare call.
mock_garble_ref() {
    local bare="$1" trigger="$2" slug
    slug=$(basename "$bare")
    [[ " ${MOCK_REF_GARBLE_ON:-} " == *" $slug:$trigger "* ]] || return 0
    : > "$bare/mock-ref-garbled"
}

case "$1" in
    repo)
        case "$2" in
            list)
                shift 2  # remove "repo list"
                org="$1"
                # Raw JSON data, keyed by requested org (gh repo list <org> ...
                # puts the org as the first positional arg right after "repo list")
                case "$org" in
                    testorg)
                        json='[
                          {"nameWithOwner":"testorg/repo-with-sync"},
                          {"nameWithOwner":"testorg/repo-no-sync"},
                          {"nameWithOwner":"testorg/repo-with-existing"},
                          {"nameWithOwner":"testorg/repo-existing-no-marker"},
                          {"nameWithOwner":"testorg/repo-with-claude-md"},
                          {"nameWithOwner":"testorg/repo-excluded"},
                          {"nameWithOwner":"testorg/repo-up-to-date-no-claude"},
                          {"nameWithOwner":"testorg/repo-fix-claude"},
                          {"nameWithOwner":"testorg/_agent-guidance"}
                        ]'
                        ;;
                    testorg2)
                        json='[
                          {"nameWithOwner":"testorg2/repo-owner2-only"},
                          {"nameWithOwner":"testorg2/_agent-guidance"}
                        ]'
                        ;;
                    protorg)
                        json='[
                          {"nameWithOwner":"protorg/repo-protected"},
                          {"nameWithOwner":"protorg/repo-protected-fix"}
                        ]'
                        ;;
                    stalorg)
                        json='[
                          {"nameWithOwner":"stalorg/repo-stale"}
                        ]'
                        ;;
                    fgnorg)
                        json='[
                          {"nameWithOwner":"fgnorg/repo-foreign-branch"}
                        ]'
                        ;;
                    ancorg)
                        json='[
                          {"nameWithOwner":"ancorg/repo-stale-ancestor"}
                        ]'
                        ;;
                    sfailorg)
                        json='[
                          {"nameWithOwner":"sfailorg/repo-sync-yml"}
                        ]'
                        ;;
                    bigorg)
                        json='[
                          {"nameWithOwner":"bigorg/repo-big-agents-md"}
                        ]'
                        ;;
                    cguardorg)
                        json='[
                          {"nameWithOwner":"cguardorg/repo-drifted"},
                          {"nameWithOwner":"cguardorg/repo-foreign"},
                          {"nameWithOwner":"cguardorg/repo-symlink"}
                        ]'
                        ;;
                    retireorg)
                        json='[
                          {"nameWithOwner":"retireorg/repo-retire"},
                          {"nameWithOwner":"retireorg/repo-only"},
                          {"nameWithOwner":"retireorg/repo-unparse"},
                          {"nameWithOwner":"retireorg/repo-clean"}
                        ]'
                        ;;
                    emptyorg)
                        # An owner that really does hold nothing. Distinct from
                        # `failorg` below, and the distinction is the point:
                        # this one ANSWERS, with an empty list. `--jq
                        # '.[].nameWithOwner'` over `[]` prints nothing at all,
                        # so `repo_list_raw` is the empty string — and `echo ""`
                        # is one blank LINE, which mapfile turns into a
                        # one-element array holding "". Both scripts then
                        # believed they had found one repo whose name is the
                        # empty string and went on to clone it. The `sed
                        # '/^$/d'` in each is what this fixture exists to hold
                        # in place; a hand-written `[]` here rather than falling
                        # through to the `*)` default so the intent survives
                        # someone editing that default.
                        json='[]'
                        ;;
                    bootorg)
                        # bootorg/agentskills is ABSENT by default: it is the
                        # registry the hook is fetched from, not a sync target.
                        # MOCK_INCLUDE_REGISTRY=1 puts it back, for the one
                        # sub-test that asks what the report says when the
                        # registry IS scanned as a target.
                        registry_row=""
                        [[ -n "${MOCK_INCLUDE_REGISTRY:-}" ]] && \
                            registry_row='{"nameWithOwner":"bootorg/agentskills"},'
                        json="[
                          $registry_row
                          {\"nameWithOwner\":\"bootorg/repo-adopted\"},
                          {\"nameWithOwner\":\"bootorg/repo-hook-no-lock\"},
                          {\"nameWithOwner\":\"bootorg/repo-ignored\"},
                          {\"nameWithOwner\":\"bootorg/repo-no-lock\"},
                          {\"nameWithOwner\":\"bootorg/repo-not-allowed\"},
                          {\"nameWithOwner\":\"bootorg/repo-unparseable\"}
                        ]"
                        ;;
                    fleetorg)
                        json='[{"nameWithOwner":"fleetorg/repo-payload"}]'
                        ;;
                    bumporg)
                        # The lock-bump fixtures, enumerated off disk rather
                        # than listed here: several of them are stood up and
                        # torn down by a single test (a rejected push, a
                        # vanished bundle) in their own MOCK_BARE_DIR, and a
                        # hard-coded roster would have to be edited in two
                        # places to match. bumporg/agentskills IS the registry
                        # and is deliberately among them: the carve-out that
                        # skips it has to be observable, and a registry absent
                        # from discovery would make that assertion vacuous.
                        rows=""
                        for bare_dir in "${MOCK_BARE_DIR}"/bumporg_*; do
                            [[ -d "$bare_dir" ]] || continue
                            name=$(basename "$bare_dir")
                            rows="${rows}${rows:+,}{\"nameWithOwner\":\"bumporg/${name#bumporg_}\"}"
                        done
                        json="[$rows]"
                        ;;
                    gattrorg)
                        # The .gitattributes lane's fixtures, enumerated off
                        # disk for the same reason as bumporg: the lane stands
                        # them up in a MOCK_BARE_DIR of its own.
                        rows=""
                        for bare_dir in "${MOCK_BARE_DIR}"/gattrorg_*; do
                            [[ -d "$bare_dir" ]] || continue
                            name=$(basename "$bare_dir")
                            rows="${rows}${rows:+,}{\"nameWithOwner\":\"gattrorg/${name#gattrorg_}\"}"
                        done
                        json="[$rows]"
                        ;;
                    amorg)
                        # The Dependabot auto-merge lane's fixtures, enumerated
                        # off disk like gattrorg's.
                        rows=""
                        for bare_dir in "${MOCK_BARE_DIR}"/amorg_*; do
                            [[ -d "$bare_dir" ]] || continue
                            name=$(basename "$bare_dir")
                            rows="${rows}${rows:+,}{\"nameWithOwner\":\"amorg/${name#amorg_}\"}"
                        done
                        json="[$rows]"
                        ;;
                    dcorg)
                        # The Dependabot config lane's fixtures, off disk too.
                        # A dc-hidden-* fixture is listed as a private repo
                        # (ADR 0058). The others carry no isPrivate at all,
                        # as every other owner's rows here do: a row without
                        # it must read as public.
                        rows=""
                        for bare_dir in "${MOCK_BARE_DIR}"/dcorg_*; do
                            [[ -d "$bare_dir" ]] || continue
                            name=$(basename "$bare_dir")
                            visibility=""
                            [[ "$name" == dcorg_dc-hidden-* ]] && visibility=',"isPrivate":true'
                            rows="${rows}${rows:+,}{\"nameWithOwner\":\"dcorg/${name#dcorg_}\"${visibility}}"
                        done
                        json="[$rows]"
                        ;;
                    acorg)
                        # The agent-checks lane's fixtures, enumerated off
                        # disk like gattrorg's.
                        rows=""
                        for bare_dir in "${MOCK_BARE_DIR}"/acorg_*; do
                            [[ -d "$bare_dir" ]] || continue
                            name=$(basename "$bare_dir")
                            rows="${rows}${rows:+,}{\"nameWithOwner\":\"acorg/${name#acorg_}\"}"
                        done
                        json="[$rows]"
                        ;;
                    failorg)
                        # An owner the CLI cannot authenticate against — the
                        # shape a missing App installation takes when the
                        # script has unset GH_TOKEN for it. Real gh writes to
                        # stderr and exits non-zero.
                        echo "error connecting to api.github.com: authentication required" >&2
                        exit 4
                        ;;
                    *)
                        json='[]'
                        ;;
                esac
                # A diagnostic written alongside a listing that SUCCEEDS —
                # the shape gh takes in ordinary conditions (deprecation
                # notices, auth-expiry warnings). It matters here more than
                # anywhere else in this mock: every caller of `gh repo list`
                # splits the captured value into REPO NAMES, so a merged
                # `2>&1` does not decorate a log, it invents a repository. The
                # `failorg` arm above is stderr with a FAILURE; this is stderr
                # with exit 0, which nothing in the suite could produce.
                # MOCK_REPO_LIST_STDERR_NOTICE names the orgs that get it.
                if [[ " ${MOCK_REPO_LIST_STDERR_NOTICE:-} " == *" $org "* ]]; then
                    echo "gh: warning: authentication token is nearing expiry" >&2
                fi
                # Find --jq filter in remaining args
                jq_filter=$(parse_jq_filter "$@")
                if [[ -n "$jq_filter" ]]; then
                    echo "$json" | jq -r "$jq_filter"
                else
                    echo "$json"
                fi
                ;;
            clone)
                # Clone from our bare repos — over `file://`, and that scheme is
                # load-bearing rather than tidiness.
                #
                # `git clone /abs/path` takes git's LOCAL optimisation: it
                # hardlinks the object store and ignores `--depth` entirely,
                # silently, with no warning and exit 0. Every script under test
                # clones `-- --depth 1` (sync.sh, bump-consumer-locks.sh,
                # bump-hook-pin.sh), so for as long as this mock cloned by path
                # NO test in this suite ever exercised a shallow clone: the
                # scripts got full history in the tests and a graft in
                # production, and every assertion about behaviour that turns on
                # the graft was vacuous. That is not hypothetical — it is how
                # the force-push guard shipped green while refusing the one case
                # it exists for (see setup_ancestor_branch_repo, and the range
                # comment in sync.sh beside the `--unshallow`).
                #
                # `file://` forces the transport-honest path: upload-pack and
                # receive-pack, so `--depth` is honoured, `--unshallow` works,
                # and a bare repo's pre-receive hook still fires and still
                # relays its `remote:` lines. Measured on git 2.43 against a
                # three-commit bare: cloned by path `--depth 1` gives
                # `is-shallow-repository=false` and 3 commits, cloned by
                # `file://` it gives `true` and 1.
                repo_slug=$(echo "$3" | tr '/' '_')
                dest="${4}"
                shift 4
                # Strip -- separator if present
                [[ "${1:-}" == "--" ]] && shift
                bare_path="${MOCK_BARE_DIR}/${repo_slug}"
                if [[ -d "$bare_path" ]]; then
                    git clone "file://$bare_path" "$dest" "$@" 2>/dev/null
                    git -C "$dest" config commit.gpgsign false 2>/dev/null || true
                else
                    echo "ERROR: mock repo $bare_path not found" >&2
                    exit 1
                fi
                ;;
            view)
                # sync.sh resolves the default branch via
                # `gh repo view <repo> --json defaultBranchRef --jq ...`;
                # the mock repos all use main.
                shift 2  # remove "repo view"
                json='{"defaultBranchRef":{"name":"main"}}'
                jq_filter=$(parse_jq_filter "$@")
                if [[ -n "$jq_filter" ]]; then
                    echo "$json" | jq -r "$jq_filter"
                else
                    echo "$json"
                fi
                ;;
        esac
        ;;
    api)
        shift  # remove 'api'
        # `-X DELETE` puts a flag where the path used to be. Parsed rather
        # than assumed, so a caller that omits it still lands on GET.
        api_method="GET"
        if [[ "$1" == "-X" || "$1" == "--method" ]]; then
            api_method="$2"; shift 2
        fi
        # Valueless flags may sit between the subcommand and the path --
        # `--paginate` is the one in use. Skipped rather than assumed absent:
        # real `gh` accepts them there, so a mock that treats the first token
        # as the path silently routes the call to no handler at all and every
        # caller reads the fallthrough as an answer. (Measured 2026-08-29:
        # adding `--paginate` to one call site turned five assertions red with
        # nothing naming the flag.)
        while [[ "$1" == --* && "$1" != "--jq" ]]; do
            shift
        done
        api_path="$1"
        shift
        jq_filter=$(parse_jq_filter "$@")

        # GET repos/{owner}/{repo}/languages — drift-report.sh asks only when
        # DRIFT_GUIDANCE_DIR is set. A fixture opts in with
        # <bare>/<owner>_<repo>.languages.json; without one it fails like a 404.
        if [[ "$api_path" =~ ^repos/([^/]+)/([^/]+)/languages$ ]]; then
            lang_file="${MOCK_BARE_DIR}/${BASH_REMATCH[1]}_${BASH_REMATCH[2]}.languages.json"
            if [[ -f "$lang_file" ]]; then
                cat "$lang_file"
                exit 0
            fi
            echo "gh: Not Found (HTTP 404)" >&2
            exit 1
        fi

        # GET repos/{owner}/{repo}/git/trees/HEAD?recursive=1 — the language-fit
        # inputs, asked only when DRIFT_GUIDANCE_DIR is set. A fixture opts in
        # with <bare>/<owner>_<repo>.tree.json holding the raw API shape; the
        # caller's --jq is applied as real gh does. Without one: a 404.
        if [[ "$api_path" =~ ^repos/([^/]+)/([^/]+)/git/trees/HEAD ]]; then
            tree_file="${MOCK_BARE_DIR}/${BASH_REMATCH[1]}_${BASH_REMATCH[2]}.tree.json"
            if [[ -f "$tree_file" ]]; then
                if [[ -n "$jq_filter" ]]; then jq -c "$jq_filter" "$tree_file"; else cat "$tree_file"; fi
                exit 0
            fi
            echo "gh: Not Found (HTTP 404)" >&2
            exit 1
        fi

        # DELETE repos/{owner}/{repo}/git/refs/heads/{branch}
        # What delete_bump_branch calls to clean up after a merged bump PR.
        if [[ "$api_method" == "DELETE" \
              && "$api_path" =~ ^repos/([^/]+)/([^/]+)/git/refs/heads/(.+)$ ]]; then
            repo_slug="${BASH_REMATCH[1]}_${BASH_REMATCH[2]}"
            del_branch="${BASH_REMATCH[3]}"
            bare_path="${MOCK_BARE_DIR}/${repo_slug}"
            # The failure that is NOT an absent ref, and the one no fixture
            # could previously produce: an HTTP 404 raised while the branch is
            # STILL THERE. GitHub answers 404 rather than 403 when a credential
            # is not authorized to know a repo exists, so a scope gap, a
            # revoked installation and an expired token all land here wearing
            # the same "Not Found" body a deleted ref would — which is why
            # delete_bump_branch may not classify this by reading the text.
            # The ref is deliberately left in place: the whole assertion is
            # that the branch survives while the caller is told it is gone.
            # MOCK_DELETE_REF_HTTP_FAIL names repos (owner_repo) that get it.
            [[ -d "$bare_path" ]] && : > "$bare_path/mock-delete-attempted"
            if [[ " ${MOCK_DELETE_REF_HTTP_FAIL:-} " == *" $repo_slug "* ]]; then
                echo '{"message":"Not Found","status":"404"}'
                exit 1
            fi
            # MOCK_REF_LAGS_AFTER_DELETE names "<owner_repo>:<n>" pairs: GitHub's
            # read-after-delete lag. The ref was reaped by the merge, so the
            # DELETE answers the real 422, yet the next <n> matching-refs
            # answers still list it before the repo catches up.
            if [[ -d "$bare_path" && " ${MOCK_REF_LAGS_AFTER_DELETE:-} " == *" $repo_slug:"* ]] \
               && git -C "$bare_path" rev-parse --verify -q "refs/heads/$del_branch" >/dev/null; then
                lag_spec=" ${MOCK_REF_LAGS_AFTER_DELETE} "
                lag_spec="${lag_spec##* $repo_slug:}"
                echo "${lag_spec%% *}" > "$bare_path/mock-ref-lag-left"
                # The body GitHub returned in run 41683254215, with gh's own
                # error line run onto it as `2>&1` captures it there.
                printf '%s' '{"message":"Reference does not exist","documentation_url":"https://docs.github.com/rest/git/refs#delete-a-reference","status":"404"}'
                echo 'gh: Reference does not exist (HTTP 404)' >&2
                exit 1
            fi
            if [[ -d "$bare_path" ]] \
               && git -C "$bare_path" rev-parse --verify -q "refs/heads/$del_branch" >/dev/null; then
                git -C "$bare_path" update-ref -d "refs/heads/$del_branch"
                exit 0
            fi
            # Real gh prints the error body to stdout and exits non-zero. The
            # wording no longer decides anything — delete_bump_branch settles
            # already-gone by asking matching-refs below — but it stays the
            # API's real 422 so the mock keeps describing GitHub rather than
            # the script.
            echo '{"message":"Reference does not exist","status":"422"}'
            exit 1
        fi

        # GET repos/{owner}/{repo}/git/matching-refs/heads/{prefix} — what
        # delete_bump_branch asks after a failed DELETE to settle whether the
        # ref is actually gone. Computed from the bare repo, like the compare
        # handler below, so a fixture's real refs decide the answer.
        #
        # The SHAPE is the reason the script asks this endpoint and not
        # git/ref/heads/{branch}: a prefix matching nothing is HTTP 200 with an
        # empty array, so absence is a success response rather than a 404
        # indistinguishable from the scope 404 above. A missing bare repo is
        # still the other handlers' 404 — that is the "cannot see this repo"
        # case, and it must NOT read as "the branch is gone".
        #
        # Matching is a STRING prefix over the whole ref name, as GitHub's is:
        # heads/foo also returns heads/foo-2. `git for-each-ref refs/heads/foo`
        # would not — it globs by path component — so the filter is applied
        # here rather than handed to git, and a mock that handed it to git
        # would quietly make the script's exact-ref test look unnecessary.
        if [[ "$api_method" == "GET" \
              && "$api_path" =~ ^repos/([^/]+)/([^/]+)/git/matching-refs/heads/(.+)$ ]]; then
            repo_slug="${BASH_REMATCH[1]}_${BASH_REMATCH[2]}"
            ref_prefix="refs/heads/${BASH_REMATCH[3]}"
            bare_path="${MOCK_BARE_DIR}/${repo_slug}"
            # The credential is gone by the time the follow-up question is
            # asked -- an installation revoked mid-run, an expired token, a
            # repo that left the App's scope between the two calls. The ref is
            # left in place, exactly as with the DELETE above: the assertion is
            # that a branch which still exists is not reported as deleted just
            # because the question about it could not be asked.
            # MOCK_MATCHING_REFS_HTTP_FAIL names repos (owner_repo) that get it,
            # on every call; `<owner_repo>:after-delete` only once a DELETE has
            # been attempted there, so the question that fails is the one
            # asked AFTER the delete, not the re-read before it.
            if [[ " ${MOCK_MATCHING_REFS_HTTP_FAIL:-} " == *" $repo_slug "* ]] \
               || [[ " ${MOCK_MATCHING_REFS_HTTP_FAIL:-} " == *" $repo_slug:after-delete "* \
                     && -e "$bare_path/mock-delete-attempted" ]]; then
                echo '{"message":"Not Found","status":"404"}'
                exit 1
            fi
            if [[ ! -d "$bare_path" ]]; then
                echo '{"message":"Not Found","status":"404"}'
                exit 1
            fi
            # Read-after-delete lag (see MOCK_REF_LAGS_AFTER_DELETE): answer
            # with the ref listed while the counter is above zero, then let the
            # repo catch up by removing the ref for real.
            if [[ -e "$bare_path/mock-ref-lag-left" ]]; then
                lag_left=$(<"$bare_path/mock-ref-lag-left")
                if [[ "$lag_left" -le 0 ]]; then
                    git -C "$bare_path" update-ref -d refs/heads/skills-lock-bump/update
                    rm -f "$bare_path/mock-ref-lag-left"
                else
                    echo $((lag_left - 1)) > "$bare_path/mock-ref-lag-left"
                fi
            fi
            # Each entry carries `object.sha` as GitHub's does: the sweep reads
            # a bump branch's tip from it.
            json="[]"
            mock_garble_ref "$bare_path" always
            while IFS=' ' read -r one_ref one_sha; do
                [[ -n "$one_ref" && "$one_ref" == "$ref_prefix"* ]] || continue
                [[ -e "$bare_path/mock-ref-garbled" \
                   && "$one_ref" == refs/heads/skills-lock-bump/update ]] && one_sha="not-a-sha"
                json=$(echo "$json" | jq --arg r "$one_ref" --arg s "$one_sha" \
                    '. + [{"ref": $r, "object": {"sha": $s, "type": "commit"}}]')
            done < <(git -C "$bare_path" for-each-ref --format='%(refname) %(objectname)' refs/heads/ 2>/dev/null)
            mock_push_foreign_commit "$bare_path" matching-refs
            if [[ -n "$jq_filter" ]]; then echo "$json" | jq -r "$jq_filter"; else echo "$json"; fi
            exit 0
        fi

        # repos/{owner}/{repo}/compare/{base}...{head} — answers
        # branch_adds_nothing_to_base. Computed from the bare repo rather than
        # hardcoded, so a fixture's real topology decides the verdict.
        if [[ "$api_path" =~ ^repos/([^/]+)/([^/]+)/compare/(.+)\.\.\.(.+)$ ]]; then
            repo_slug="${BASH_REMATCH[1]}_${BASH_REMATCH[2]}"
            cmp_base="${BASH_REMATCH[3]}"
            cmp_head="${BASH_REMATCH[4]}"
            bare_path="${MOCK_BARE_DIR}/${repo_slug}"
            if [[ ! -d "$bare_path" ]]; then
                echo '{"message":"Not Found","status":"404"}'
                exit 1
            fi
            base_sha=$(git -C "$bare_path" rev-parse --verify -q "$cmp_base" 2>/dev/null || true)
            head_sha=$(git -C "$bare_path" rev-parse --verify -q "$cmp_head" 2>/dev/null || true)
            if [[ -z "$base_sha" || -z "$head_sha" ]]; then
                echo '{"message":"Not Found","status":"404"}'
                exit 1
            fi
            if [[ "$base_sha" == "$head_sha" ]]; then
                cmp_status="identical"
            elif git -C "$bare_path" merge-base --is-ancestor "$head_sha" "$base_sha" 2>/dev/null; then
                cmp_status="behind"
            elif git -C "$bare_path" merge-base --is-ancestor "$base_sha" "$head_sha" 2>/dev/null; then
                cmp_status="ahead"
            else
                cmp_status="diverged"
            fi
            # `files` as GitHub computes it: the three-dot diff, base...head.
            cmp_files=$(git -C "$bare_path" diff --name-only "$base_sha...$head_sha" 2>/dev/null \
                | jq -R '{filename: .}' | jq -s -c .)
            # `commits` likewise: the commits base..head adds, with the author
            # and committer emails GitHub reports under .commit.author.email
            # and .commit.committer.email.
            cmp_commits=$(git -C "$bare_path" log --format='%ae %ce' "$base_sha..$head_sha" 2>/dev/null \
                | jq -R 'split(" ") | {commit: {author: {email: .[0]}, committer: {email: .[1]}}}' | jq -s -c .)
            json="{\"status\": \"$cmp_status\", \"files\": ${cmp_files:-[]}, \"commits\": ${cmp_commits:-[]}}"
            mock_push_foreign_commit "$bare_path" compare
            mock_garble_ref "$bare_path" compare
            if [[ -n "$jq_filter" ]]; then echo "$json" | jq -r "$jq_filter"; else echo "$json"; fi
            exit 0
        fi

        # repos/{owner}/{repo} — repo metadata; only default_branch is read.
        if [[ "$api_path" =~ ^repos/([^/]+)/([^/]+)$ ]]; then
            repo_slug="${BASH_REMATCH[1]}_${BASH_REMATCH[2]}"
            if [[ ! -d "${MOCK_BARE_DIR}/${repo_slug}" ]]; then
                echo '{"message":"Not Found","status":"404"}'
                exit 1
            fi
            json='{"default_branch": "main", "private": false}'
            # <bare>/<owner>_<repo>.private makes the repo private (language-fit).
            [[ -f "${MOCK_BARE_DIR}/${repo_slug}.private" ]] && json='{"default_branch": "main", "private": true}'
            if [[ -n "$jq_filter" ]]; then echo "$json" | jq -r "$jq_filter"; else echo "$json"; fi
            exit 0
        fi

        # repos/{owner}/{repo}/commits/{sha}/pulls — what the lock bumper
        # asks to find the registry pull request that removed a skill (#488).
        # Answered from MOCK_COMMIT_PULLS_DIR/<sha>.json; a commit with no file
        # there has no pull request, which is GitHub's `[]`.
        # MOCK_COMMIT_PULLS_FAIL makes every such read a 403.
        if [[ "$api_path" =~ ^repos/([^/]+)/([^/]+)/commits/([0-9a-f]{40})/pulls$ ]]; then
            if [[ -n "${MOCK_COMMIT_PULLS_FAIL:-}" ]]; then
                echo "gh: Resource not accessible by integration (HTTP 403)" >&2
                echo '{"message":"Resource not accessible by integration","status":"403"}'
                exit 1
            fi
            pulls_file="${MOCK_COMMIT_PULLS_DIR:-/nonexistent}/${BASH_REMATCH[3]}.json"
            if [[ -f "$pulls_file" ]]; then cat "$pulls_file"; else echo '[]'; fi
            exit 0
        fi

        # repos/{owner}/{repo}/contents/{path}
        if [[ "$api_path" =~ repos/([^/]+)/([^/]+)/contents/(.+) ]]; then
            owner="${BASH_REMATCH[1]}"
            repo="${BASH_REMATCH[2]}"
            file_path="${BASH_REMATCH[3]}"
            # Strip a ?ref=<sha> query. The mock serves `main`: pinning
            # is exercised by the digest check in sync.sh, not by the mock
            # resolving refs, and a mock that pretended to would be testing
            # itself. The one exception is MOCK_CONTENTS_HONOR_REF: the lock
            # bumper's removal gate (#488) compares the lock a bump PR's HEAD
            # carries with the default branch's, and a mock that answered
            # `main` for both would make every removal look like no removal.
            serve_ref=main
            if [[ -n "${MOCK_CONTENTS_HONOR_REF:-}" && "$file_path" == *\?ref=* ]]; then
                serve_ref="${file_path#*\?ref=}"
                serve_ref="${serve_ref%%&*}"
            fi
            file_path="${file_path%%\?*}"
            repo_slug="${owner}_${repo}"
            bare_path="${MOCK_BARE_DIR}/${repo_slug}"

            # The OTHER way a contents read fails, and the one no fixture could
            # previously produce: an HTTP error that is NOT 404. A credential
            # that lost Contents permission, a rate limit, a 5xx. Real gh writes
            # its own `gh: ... (HTTP 403)` line to stderr AND the API's error
            # body to stdout with the --jq filter unapplied, so both surfaces
            # are emitted here — bump-consumer-locks.sh matches on either, and a
            # mock that produced only one of them would let half that guard rot.
            # MOCK_CONTENTS_HTTP_FAIL names repos (owner_repo) where every
            # contents call answers this way.
            # A notice that arrives BEFORE the error, on the same stream.
            #
            # This is the shape every reader of this endpoint claims to handle
            # and none of them could be asked about: the suite's two stderr
            # paths are mutually exclusive by construction —
            # MOCK_CONTENTS_STDERR_NOTICE writes only where the fetch SUCCEEDS
            # and exits 0, MOCK_CONTENTS_HTTP_FAIL and the 404 knob only where
            # it fails — so no mock anywhere emitted a gh stderr with more than
            # ONE line, and "which line does the operator get shown" had exactly
            # one possible answer whatever the selection rule was.
            #
            # The notice is deliberately `gh: `-prefixed and status-free, which
            # is what makes it discriminating rather than merely present: it
            # defeats a `head -1` AND a plain `grep -m1 '^gh: '`, so only a rule
            # that prefers the line CARRYING THE STATUS reaches the right one.
            # Real gh notices look like this (the auth-expiry and deprecation
            # warnings it writes alongside a perfectly ordinary response), and
            # sync.sh's own comment records the measurement that motivated the
            # rule: two lines in this order reported "could not read
            # .agents-sync.yml — gh: this API endpoint is deprecated" and sent
            # the operator after the wrong fault.
            #
            # It carries no response BODY and never will: the house rule
            # (AGENTS.md, "Sanitize error output") is that a diagnostic quotes a
            # status and a machine error type, so a fixture that tempted a
            # reader to quote a body would be testing for the wrong behaviour.
            if [[ " ${MOCK_CONTENTS_STDERR_PRENOTICE:-} " == *" $repo_slug "* ]]; then
                echo "gh: your authentication token expires in 3 days" >&2
            fi

            # MOCK_CONTENTS_FAIL_FIRST="<owner_repo> <n>" answers the first n
            # reads of that repo's contents with a 502 and then serves it
            # normally: the transient failure sync.sh's retry exists for.
            if [[ -n "${MOCK_CONTENTS_FAIL_FIRST:-}" \
                  && "${MOCK_CONTENTS_FAIL_FIRST%% *}" == "$repo_slug" ]]; then
                fail_ctr="$MOCK_BARE_DIR/.contents-fail-count-$repo_slug"
                fail_seen=$(cat "$fail_ctr" 2>/dev/null || echo 0)
                if (( fail_seen < ${MOCK_CONTENTS_FAIL_FIRST##* } )); then
                    echo $((fail_seen + 1)) > "$fail_ctr"
                    echo "gh: Bad Gateway (HTTP 502)" >&2
                    echo '{"message":"Bad Gateway","status":"502"}'
                    exit 1
                fi
            fi
            if [[ " ${MOCK_CONTENTS_HTTP_FAIL:-} " == *" $repo_slug "* ]]; then
                echo "gh: Resource not accessible by integration (HTTP 403)" >&2
                echo '{"message":"Resource not accessible by integration","status":"403"}'
                exit 1
            fi
            if [[ " ${MOCK_CONTENTS_HTTP_FAIL_PATHS:-} " == *" $file_path "* ]]; then
                echo "gh: Resource not accessible by integration (HTTP 403)" >&2
                echo '{"message":"Resource not accessible by integration","status":"403"}'
                exit 1
            fi

            # A 404 that reaches the caller on STDERR ONLY, which every reader
            # of this endpoint claims to handle and none of them was ever asked
            # to. sync.sh and bump-consumer-locks.sh both disambiguate "the file
            # is absent" from "the credential cannot see it" by matching TWO
            # surfaces — `(HTTP 404)` in gh's own stderr line and
            # `"status":"404"` in the body gh leaves on stdout — and both say in
            # a comment that "only one of them may reach us". The default 404
            # below emits the body and no status line, so until this knob the
            # stderr half of every one of those conditions was dead text:
            # measured, replacing sync.sh's needle with "(HTTP 404 NEVERMATCH)"
            # left the suite at 907 passed / 0 failed while breaking the stdout
            # regex moved 7 assertions.
            #
            # The asymmetry is real, not invented for the test: GitHub's REST
            # errors do not all carry a `status` field (the documented 404 body
            # is `message` + `documentation_url`), while gh's own
            # `gh: Not Found (HTTP 404)` line is written for every one of them.
            # MOCK_CONTENTS_404_STDERR_ONLY names repos (owner_repo) whose
            # missing files answer that way. Left OFF, the default below is
            # unchanged, which is what keeps the stdout half independently
            # detectable.
            if [[ " ${MOCK_CONTENTS_404_STDERR_ONLY:-} " == *" $repo_slug "* ]] \
               && ! git -C "$bare_path" cat-file -e "$serve_ref:$file_path" 2>/dev/null; then
                echo "gh: Not Found (HTTP 404)" >&2
                echo '{"message":"Not Found","documentation_url":"https://docs.github.com/rest/repos/contents#get-repository-content"}'
                exit 1
            fi

            if [[ -d "$bare_path" ]]; then
                if git -C "$bare_path" cat-file -e "$serve_ref:$file_path" 2>/dev/null \
                   && [[ "$(git -C "$bare_path" cat-file -t "$serve_ref:$file_path")" == "blob" ]]; then
                    # `size` is not decoration: the real contents API always
                    # sends it, and fetch_file_content verifies its decode
                    # against it. A mock that omits it cannot exercise the
                    # check, which is exactly how #81 shipped green.
                    # Read the blob directly. A command substitution strips
                    # trailing newlines and then echo invents one, hiding byte
                    # drift in the fleet-guidance payload.
                    size=$(git -C "$bare_path" cat-file -s "$serve_ref:$file_path")
                    encoded=$(git -C "$bare_path" show "$serve_ref:$file_path" | base64 -w 0)
                    # MOCK_TRUNCATE_CONTENTS=<n> serves the first n base64 chars
                    # while still declaring the honest size -- i.e. the exact
                    # shape of #81: a short body that looks like a whole file.
                    #
                    # MOCK_TRUNCATE_PATHS restricts that to a space-separated
                    # list of paths, and it exists because the global switch
                    # alone made the #81 guard UNTESTABLE at every call site but
                    # one. Truncate everything and AGENTS.md truncates too; the
                    # AGENTS.md branch is the first fetch in the row, it records
                    # the failure, and the row is already **fetch-failed** before
                    # CLAUDE.md, `.agents-sync.yml`, `skills.lock` or
                    # `.claude/settings.json` is ever asked for. Every other
                    # site's rc=2 handling was therefore shadowed by the first
                    # one, and a suite that only ever truncated globally would
                    # have gone green with all of them still spelled
                    # `|| VAR=""`.
                    #
                    # Real truncation is SIZE-driven, so in production it is
                    # per-file by nature: one big file in a repo comes back
                    # short while the small ones beside it arrive whole. That is
                    # the shape this reproduces, and it is the shape the #81
                    # fixtures could not — they are all tiny, so nothing in them
                    # ever crossed a size cliff on its own.
                    truncate_this=false
                    if [[ -n "${MOCK_TRUNCATE_CONTENTS:-}" ]]; then
                        if [[ -z "${MOCK_TRUNCATE_PATHS:-}" ]]; then
                            truncate_this=true
                        else
                            for tp in ${MOCK_TRUNCATE_PATHS}; do
                                [[ "$tp" == "$file_path" ]] && truncate_this=true && break
                            done
                        fi
                    fi
                    if $truncate_this; then
                        encoded="${encoded:0:$MOCK_TRUNCATE_CONTENTS}"
                    fi
                    # A diagnostic written alongside a call that SUCCEEDS.
                    # Real gh does this in ordinary conditions — deprecation
                    # notices, auth-expiry warnings — and every reader of this
                    # endpoint captures the payload in a command substitution,
                    # so a merged `2>&1` folds the notice into base64 that is
                    # then decoded and parsed. Nothing in this mock could
                    # produce that shape before: MOCK_CONTENTS_HTTP_FAIL above
                    # exits 1, so the only stderr the suite ever saw came with a
                    # failure, and the separation on the SUCCESS path was
                    # untested — measured, reverting sync.sh's split capture to
                    # the merged spelling left the suite at 907 passed / 0
                    # failed. MOCK_CONTENTS_STDERR_NOTICE names repos
                    # (owner_repo) that get the notice; the content and the
                    # exit-0 status are unchanged, which is the whole point.
                    if [[ " ${MOCK_CONTENTS_STDERR_NOTICE:-} " == *" $repo_slug "* ]]; then
                        echo "gh: this API endpoint is deprecated" >&2
                    fi
                    json="{\"size\": $size, \"content\": \"$encoded\"}"
                    if [[ -n "$jq_filter" ]]; then
                        echo "$json" | jq -r "$jq_filter"
                    else
                        echo "$json"
                    fi
                else
                    # Real gh api prints the raw error JSON body to stdout on
                    # HTTP errors (the --jq filter is NOT applied) — mimic that
                    # so callers that mishandle failure output get caught.
                    echo '{"message":"Not Found","documentation_url":"https://docs.github.com/rest/repos/contents#get-repository-content","status":"404"}'
                    exit 1
                fi
            else
                echo '{"message":"Not Found","documentation_url":"https://docs.github.com/rest/repos/contents#get-repository-content","status":"404"}'
                exit 1
            fi
        fi
        ;;
    pr)
        case "$2" in
            list)
                shift 2
                jq_filter=$(parse_jq_filter "$@")
                repo_arg=$(parse_flag_value --repo "$@")
                if [[ -n "$repo_arg" ]]; then
                    # A --repo query is the bumper's SWEEP asking what is open
                    # on a repo it is not standing in, and it is answered only
                    # from MOCK_PR_DIR: a directory of <owner>_<repo>.json
                    # files, each an array of PR objects. Unset, or no file for
                    # this repo, means no open PRs — which is what every test
                    # that does not exercise the sweep wants.
                    #
                    # DELIBERATELY NOT FILTERED BY --head, though the caller
                    # passes it and real gh honours it. The script re-checks
                    # the head branch itself, and a mock that pre-filtered on
                    # the very field that guard reads would make the guard
                    # untestable — it exists precisely because a listing filter
                    # is a query, not a guarantee.
                    # A listing that cannot be answered at all — a 401, a rate
                    # limit, a network blip. Real gh writes the diagnostic to
                    # stderr and exits non-zero having written nothing usable to
                    # stdout, which is what makes "no open pull request" and "I
                    # could not ask" indistinguishable to a caller that reads
                    # only the string. MOCK_PR_LIST_FAILS names repos
                    # (owner_repo) whose listing does that.
                    if [[ " ${MOCK_PR_LIST_FAILS:-} " == *" ${repo_arg//\//_} "* ]]; then
                        echo "gh: Bad credentials (HTTP 401)" >&2
                        exit 1
                    fi
                    # The same diagnostic written by a listing that SUCCEEDS,
                    # which is the harder case and had no fixture at all. Both
                    # readers of this listing decide on the SHAPE of the value,
                    # not on the exit status: bump-hook-pin.sh asks
                    # `.[0].number // empty` and treats an empty answer as "no
                    # PR is open", so one stderr line folded in makes a quiet
                    # night look like an already-proposed one and the whole
                    # script a silent no-op; the bumper's sweep mapfiles the
                    # answer into PR NUMBERS it then acts on. Neither failure
                    # goes red anywhere. MOCK_PR_LIST_STDERR_NOTICE names repos
                    # (owner_repo) whose listing writes it.
                    if [[ " ${MOCK_PR_LIST_STDERR_NOTICE:-} " == *" ${repo_arg//\//_} "* ]]; then
                        echo "gh: warning: authentication token is nearing expiry" >&2
                    fi
                    json='[]'
                    pr_file="${MOCK_PR_DIR:-/nonexistent}/${repo_arg//\//_}.json"
                    if [[ -f "$pr_file" ]]; then
                        json=$(cat "$pr_file")
                    elif [[ " ${MOCK_OPEN_PR_REPOS:-} " == *" ${repo_arg//\//_} "* ]]; then
                        # The SAME open PR #42 the propose pass's listing below
                        # reports for this repo, so the sweep and the propose
                        # pass agree on whether a bump PR is open. Without it
                        # the sweep saw no PR on a branch the propose pass was
                        # told had one, and freed it as never proposed.
                        json="[$(mock_open_pr_42)]"
                    fi
                    # --state IS honoured, unlike --head: a fixture object with
                    # no `state` is an OPEN pull request, so every fixture
                    # written before states existed answers as it always did,
                    # and a CLOSED one (the stranded-branch fixture) stays out
                    # of the sweep's `--state open` listing exactly as on
                    # GitHub. `closed` matches CLOSED and MERGED, as gh's does.
                    state_arg=$(parse_flag_value --state "$@")
                    case "$state_arg" in
                        open)   json=$(jq -c 'map(select((.state // "OPEN") == "OPEN"))' <<< "$json") ;;
                        closed) json=$(jq -c 'map(select((.state // "OPEN") != "OPEN"))' <<< "$json") ;;
                    esac
                    # --limit IS honored too, with gh's own default of 30:
                    # past it, real gh returns only the NEWEST pull requests
                    # and says nothing about the rest. Kept in fixture order,
                    # so only membership changes. Without it a caller that
                    # forgot --limit read a complete list here and a truncated
                    # one on GitHub.
                    limit_arg=$(parse_flag_value --limit "$@")
                    json=$(jq -c --argjson n "${limit_arg:-30}" '
                        if length > $n
                        then (sort_by(-(.number // 0)) | .[:$n] | map(.number)) as $keep
                             | map(select(.number as $x | $keep | index($x)))
                        else . end' <<< "$json")
                else
                    # No --repo: the propose pass asking about the clone it is
                    # standing in. Unchanged — an "open" PR #42 for repos whose
                    # clone-dir basename (owner_repo) is listed in
                    # MOCK_OPEN_PR_REPOS; every other repo has none.
                    json='[]'
                    current_repo=$(basename "$PWD")
                    for r in ${MOCK_OPEN_PR_REPOS:-}; do
                        if [[ "$r" == "$current_repo" ]]; then
                            json='[{"number":42}]'
                            break
                        fi
                    done
                fi
                if [[ -n "$jq_filter" ]]; then
                    echo "$json" | jq -r "$jq_filter"
                else
                    echo "$json"
                fi
                ;;
            view)
                # gh pr view <number> --repo <owner/repo> --json <fields>
                shift 2
                pr_number="$1"; shift
                repo_arg=$(parse_flag_value --repo "$@")
                jq_filter=$(parse_jq_filter "$@")
                repo_slug="${repo_arg//\//_}"
                # The OTHER way a read fails, and the one the live sweep hit:
                # the PR is listable and perfectly real, but `gh pr view`
                # refuses this particular --json field set. Real gh writes that
                # to stderr and exits 1 having written nothing to stdout, so a
                # caller that discards stderr is left with a failure and no
                # reason at all. MOCK_PR_VIEW_FAILS names repos where every
                # view does that.
                if [[ " ${MOCK_PR_VIEW_FAILS:-} " == *" $repo_slug "* ]]; then
                    echo "unknown JSON field: \"statusCheckRollup\"" >&2
                    exit 1
                fi
                pr_file="${MOCK_PR_DIR:-/nonexistent}/${repo_slug}.json"
                pr_obj=""
                [[ -f "$pr_file" ]] && pr_obj=$(jq -c --argjson n "$pr_number" \
                    '.[] | select(.number == $n)' "$pr_file")
                if [[ -z "$pr_obj" && "$pr_number" == "42" && ! -f "$pr_file" \
                      && " ${MOCK_OPEN_PR_REPOS:-} " == *" $repo_slug "* ]]; then
                    pr_obj=$(mock_open_pr_42)
                fi
                # PR #1 is the one `gh pr create` below always answers with, so
                # the propose pass's read-back of the PR it just opened is
                # answered here: OPEN, or CLOSED for repos named in
                # MOCK_PR_CLOSED_ON_CREATE — GitHub closing a fresh PR on its
                # own, the shape of jodidaniel.com#301 (issue #227).
                if [[ -z "$pr_obj" && "$pr_number" == "1" ]]; then
                    created_state=OPEN
                    if [[ " ${MOCK_PR_CLOSED_ON_CREATE:-} " == *" $repo_slug "* ]]; then
                        created_state=CLOSED
                    fi
                    json="{\"number\":1,\"state\":\"$created_state\"}"
                    if [[ -n "$jq_filter" ]]; then echo "$json" | jq -r "$jq_filter"; else echo "$json"; fi
                    exit 0
                fi
                if [[ -z "$pr_obj" ]]; then
                    echo "could not resolve to a PullRequest with the number of ${pr_number}" >&2
                    exit 1
                fi
                # `files` is COMPUTED from the branch rather than declared in
                # the fixture, so a test that says "someone pushed a second
                # file onto the bump branch" has to actually put it there.
                head_ref=$(jq -r '.headRefName' <<< "$pr_obj")
                files_json=$(git -C "${MOCK_BARE_DIR:-/nonexistent}/${repo_slug}" \
                    diff --name-only "main...refs/heads/${head_ref}" 2>/dev/null \
                    | jq -R . | jq -s 'map({path: .})')
                # Same principle as `files`: COMPUTED from the branch, not
                # declared, so the oid the script pins its merge to is the one
                # the branch actually has. MOCK_PR_HEAD_MOVES names repos where
                # it reports a well-formed oid that is NOT the tip — the exact
                # shape of "someone pushed between the check and the merge".
                head_oid=$(git -C "${MOCK_BARE_DIR:-/nonexistent}/${repo_slug}" \
                    rev-parse --verify -q "refs/heads/${head_ref}" 2>/dev/null || true)
                if [[ " ${MOCK_PR_HEAD_MOVES:-} " == *" $repo_slug "* ]]; then
                    head_oid="0123456789abcdef0123456789abcdef01234567"
                fi
                # ...and one where it is not a sha at all, which is the only
                # other thing the script can be handed and the case where it
                # must refuse rather than merge unpinned.
                if [[ " ${MOCK_PR_HEAD_GARBLED:-} " == *" $repo_slug "* ]]; then
                    head_oid="not-a-sha"
                fi
                # The sweep's UNKNOWN retry (run 36447408427, 2026-09-28) reads
                # the SAME PR more than once, so the mock needs to answer
                # differently across calls. MOCK_PR_VIEW_COUNT_DIR, when set,
                # gets one file per repo+PR counting exactly how many times
                # this branch was asked — what a retry test proves the read
                # bound against, rather than trusting the script's own log
                # line. MOCK_PR_UNKNOWN_ONCE names repos whose FIRST view call
                # answers mergeable=UNKNOWN and mergeStateStatus=UNKNOWN
                # regardless of the fixture, then answers the fixture's own
                # values from the second call on; MOCK_PR_UNKNOWN_ALWAYS names
                # repos that answer UNKNOWN on every call, forcing the bound.
                view_count=0
                if [[ -n "${MOCK_PR_VIEW_COUNT_DIR:-}" ]]; then
                    mkdir -p "$MOCK_PR_VIEW_COUNT_DIR"
                    count_file="$MOCK_PR_VIEW_COUNT_DIR/${repo_slug}-${pr_number}.count"
                    view_count=$(cat "$count_file" 2>/dev/null || echo 0)
                    view_count=$((view_count + 1))
                    echo "$view_count" > "$count_file"
                fi
                mergeable_override="" mergestate_override=""
                if [[ " ${MOCK_PR_UNKNOWN_ALWAYS:-} " == *" $repo_slug "* ]] \
                   || { [[ " ${MOCK_PR_UNKNOWN_ONCE:-} " == *" $repo_slug "* ]] \
                        && [[ "$view_count" -le 1 ]]; }; then
                    mergeable_override="UNKNOWN"
                    mergestate_override="UNKNOWN"
                fi
                json=$(jq --argjson files "${files_json:-[]}" --arg oid "$head_oid" \
                    --arg mo "$mergeable_override" --arg ms "$mergestate_override" \
                    '.files = $files | .headRefOid = $oid
                     | (if $mo != "" then .mergeable = $mo else . end)
                     | (if $ms != "" then .mergeStateStatus = $ms else . end)' <<< "$pr_obj")
                if [[ -n "$jq_filter" ]]; then
                    echo "$json" | jq -r "$jq_filter"
                else
                    echo "$json"
                fi
                ;;
            create)
                # Log PR creation to a file for test verification
                echo "pr-created" >> "${MOCK_PR_LOG:-/dev/null}"
                if [[ -n "${MOCK_PR_BODY_DIR:-}" ]]; then
                    mkdir -p "$MOCK_PR_BODY_DIR"
                    # A held removal (#488) is opened with --draft; recorded
                    # beside the body so a test can tell the two apart.
                    rm -f "$MOCK_PR_BODY_DIR/$(basename "$PWD").draft"
                    for a in "$@"; do
                        [[ "$a" == "--draft" ]] && : > "$MOCK_PR_BODY_DIR/$(basename "$PWD").draft"
                    done
                    pr_body=$(parse_flag_value --body "$@")
                    printf '%s\n' "$pr_body" > "$MOCK_PR_BODY_DIR/$(basename "$PWD").body"
                    # The title too: a PR list shows it and nothing else, so a
                    # title that misdescribes the diff is read by more people
                    # than the body is. It went uncaptured while the body was
                    # asserted line by line.
                    pr_title=$(parse_flag_value --title "$@")
                    printf '%s\n' "$pr_title" > "$MOCK_PR_BODY_DIR/$(basename "$PWD").title"
                fi
                echo "https://github.com/mock/pr/1"
                ;;
            edit)
                # gh pr edit <number> --title ... --body ... — logged, and the
                # new title kept beside the body files.
                echo "pr-edited $3" >> "${MOCK_PR_LOG:-/dev/null}"
                if [[ -n "${MOCK_PR_BODY_DIR:-}" ]]; then
                    mkdir -p "$MOCK_PR_BODY_DIR"
                    parse_flag_value --title "$@" > "$MOCK_PR_BODY_DIR/$(basename "$PWD").edited-title"
                fi
                ;;
            close)
                # gh pr close <number> --comment ... — log the closed number.
                echo "pr-closed $3" >> "${MOCK_PR_LOG:-/dev/null}"
                ;;
            ready)
                # gh pr ready <number> --repo <owner/repo> — the sweep marking
                # a held removal ready once its review is recorded (#488).
                echo "pr-ready $3 $(parse_flag_value --repo "$@")" >> "${MOCK_PR_LOG:-/dev/null}"
                ;;
            reopen)
                # gh pr reopen <number> --repo <owner/repo>
                echo "pr-reopened $3 $(parse_flag_value --repo "$@")" >> "${MOCK_PR_LOG:-/dev/null}"
                ;;
            comment)
                # gh pr comment <number> --repo <owner/repo> --body <text>.
                # The body goes to MOCK_PR_BODY_DIR/<owner_repo>.comment.
                comment_repo=$(parse_flag_value --repo "$@")
                echo "pr-commented $3 $comment_repo" >> "${MOCK_PR_LOG:-/dev/null}"
                if [[ -n "${MOCK_PR_BODY_DIR:-}" ]]; then
                    mkdir -p "$MOCK_PR_BODY_DIR"
                    parse_flag_value --body "$@" > "$MOCK_PR_BODY_DIR/${comment_repo//\//_}.comment"
                fi
                ;;
            merge)
                # gh pr merge <number|url> [--auto] --merge|--squash — every
                # call is logged with its arguments, so a test can assert WHICH
                # method was asked for.
                shift 2
                # The capability probe, answered BEFORE the log line: it is not
                # a merge, and letting it reach the log would make "gh pr merge
                # was never called" untrue in every run. MOCK_GH_NO_MATCH_FLAG
                # plays an older gh that lacks the flag entirely.
                for a in "$@"; do
                    if [[ "$a" == "--help" ]]; then
                        echo "Merge a pull request on GitHub."
                        echo "  --merge      Merge the commits with the base branch"
                        [[ -z "${MOCK_GH_NO_MATCH_FLAG:-}" ]] && \
                            echo "  --match-head-commit string   Commit SHA that the pull request head must match to allow merge"
                        exit 0
                    fi
                done
                echo "pr-merged $*" >> "${MOCK_PR_LOG:-/dev/null}"
                auto=""
                for a in "$@"; do [[ "$a" == "--auto" ]] && auto=1; done
                if [[ -n "$auto" ]]; then
                    # --auto does not only ARM native auto-merge: gh arms it
                    # only when the PR is not already mergeable
                    # (isImmediatelyMergeable, cli/cli
                    # pkg/cmd/pr/merge/merge.go) — otherwise it merges the PR
                    # on the spot, which is how nine bump PRs landed seconds
                    # after opening on a fleet with nothing required (#141).
                    # The one caller left using --auto is sync.sh's
                    # protected-branch fallback, which stands in for a direct
                    # push nothing gates either, so this mock's unconditional
                    # success below is the right stand-in for it. Nothing in
                    # this suite asks the mock to simulate a refusal to arm
                    # any more, since the call that used to exercise that
                    # path (bump-consumer-locks.sh's propose-pass attempt) no
                    # longer exists.
                    exit 0
                fi
                pr_number="$1"
                repo_arg=$(parse_flag_value --repo "$@")
                repo_slug="${repo_arg//\//_}"
                if [[ " ${MOCK_PR_MERGE_FAIL:-} " == *" $repo_slug "* ]]; then
                    echo "failed to merge pull request: Base branch was modified" >&2
                    exit 1
                fi
                # What --match-head-commit buys, enforced the way GitHub
                # enforces it: the merge is refused outright when the head is
                # not the commit the caller pinned.
                match_sha=$(parse_flag_value --match-head-commit "$@")
                if [[ -n "$match_sha" ]]; then
                    want_ref=$(jq -r --argjson n "$1" \
                        '.[] | select(.number == $n) | .headRefName' \
                        "${MOCK_PR_DIR:-/nonexistent}/${repo_slug}.json" 2>/dev/null || true)
                    have=$(git -C "${MOCK_BARE_DIR:-/nonexistent}/${repo_slug}" \
                        rev-parse --verify -q "refs/heads/${want_ref}" 2>/dev/null || true)
                    if [[ "$match_sha" != "$have" ]]; then
                        echo "failed to merge pull request: Head branch was modified. Review and try the merge again." >&2
                        exit 1
                    fi
                fi
                # The state change a real merge makes, in the two places a test
                # can see it: the PR stops being open, and the default branch
                # carries the branch tip. `update-ref` rather than a real merge
                # commit — a bare repo has no worktree to merge in, and what is
                # under test is which method the script ASKED for, not GitHub's
                # merge topology.
                pr_file="${MOCK_PR_DIR:-/nonexistent}/${repo_slug}.json"
                if [[ -f "$pr_file" ]]; then
                    head_ref=$(jq -r --argjson n "$pr_number" \
                        '.[] | select(.number == $n) | .headRefName' "$pr_file")
                    tip=$(git -C "${MOCK_BARE_DIR:-/nonexistent}/${repo_slug}" \
                        rev-parse --verify -q "refs/heads/${head_ref}" 2>/dev/null || true)
                    if [[ -n "$tip" ]]; then
                        git -C "${MOCK_BARE_DIR}/${repo_slug}" update-ref refs/heads/main "$tip"
                    fi
                    # A person's push landing on the head branch right after
                    # the merge: the cleanup must not delete it by name.
                    mock_push_foreign_commit "${MOCK_BARE_DIR}/${repo_slug}" merge
                    # A repo with "automatically delete head branches" enabled,
                    # which is a setting the bot does not control and cannot
                    # see. The head ref is gone before delete_bump_branch ever
                    # asks, so its DELETE fails on a ref that genuinely no
                    # longer exists — the ONE case that may be reported as
                    # already-gone, and the control that keeps the regression
                    # test above from passing merely because nothing is ever
                    # called gone. MOCK_MERGE_DELETES_BRANCH names repos
                    # (owner_repo) whose merge reaps the branch this way.
                    if [[ " ${MOCK_MERGE_DELETES_BRANCH:-} " == *" $repo_slug "* \
                          && -n "$head_ref" ]]; then
                        git -C "${MOCK_BARE_DIR}/${repo_slug}" \
                            update-ref -d "refs/heads/${head_ref}" 2>/dev/null || true
                    fi
                    jq --argjson n "$pr_number" 'map(select(.number != $n))' "$pr_file" \
                        > "${pr_file}.tmp" && mv "${pr_file}.tmp" "$pr_file"
                fi
                exit 0
                ;;
        esac
        ;;
esac
GHSCRIPT

    chmod +x "$gh_mock"
}

# ── Test 1: build-agents-md.sh ────────────────────────────────────────────

# ── Test 1a: bridge-status.sh ─────────────────────────────────────────────

# ── Test 2: sync.sh --dry-run ─────────────────────────────────────────────

# ── Test 3: sync.sh full run ──────────────────────────────────────────────

# ── Test 3a: sync.sh with SYNC_OWNERS (multiple owners) ───────────────────

# ── Test 3a2: sync.sh per-owner token resolution & restoration ────────────

# ── Test 3b: sync.sh exits non-zero on per-repo failure ───────────────

# ── Test 3c: no-marker assemble + marker-case parse round-trip ────────────
#
# Regression test for two data-loss bugs in the "# ── Assemble" section:
#
# 1. Inverted no-marker ordering: the no-marker branch used to put
#    pre-existing hand-written content ABOVE the marker and managed content
#    below it. On the *next* sync, the marker-case parse (content from
#    "$MARKER" down is "repo-specific" and survives; everything above it is
#    managed and gets overwritten) would treat that stale managed copy as
#    repo-specific and discard the hand-written content sitting above it —
#    silent, permanent data loss on the second sync.
#
# 2. Glued marker in the marker case: managed_content carries no trailing
#    newline (command substitution strips it), so the old
#    `printf '%s%s\n'` glued the marker line onto
#    "<!-- END MANAGED SECTION -->". A glued marker still passes the
#    unanchored `grep -qF` presence check but fails the anchored
#    `sed -n "/^MARKER/..."` parse, leaving repo_specific empty — dropping
#    all preserved content one sync later (third sync from a no-marker seed).
#
# Hence the three consecutive cycles below, asserting after each that the
# hand-written content survives and the marker starts its own line, plus
# byte-identical output between cycles (idempotency — anything less would
# also churn PRs forever instead of hitting the "Up to date" diff check).
#
# This exercises the actual "# ── Preserve repo-specific content" and
# "# ── Assemble" blocks from sync.sh — extracted by their section-comment
# anchors, the same style the script itself uses to delimit managed content —
# so the test tracks the real implementation instead of a hand-duplicated
# copy that could silently drift out of sync with it. It needs neither `gh`
# nor `jq`, so it runs even in environments where the full mocked sync.sh
# pipeline (used by the tests above) cannot.

extract_sync_block() {
    # Prints the lines between two "# ── <label>" section-comment anchors in
    # sync.sh, exclusive of the closing anchor line.
    sed -n "/# ── $1/,/# ── $2/p" "$REPO_ROOT/scripts/sync.sh" | sed '$d'
}


# ── Test 4a2: a partial read of ONE file, at each call site (#81) ─────────
#
# The test above drives the guard through exactly ONE of the six places this
# loop reads a file, and could not have driven it through any other. Truncating
# globally truncates AGENTS.md too; AGENTS.md is fetched early, its branch
# records the failure, and the row is **fetch-failed** before CLAUDE.md,
# `.agents-sync.yml`, `skills.lock` or `.claude/settings.json` is asked for at
# all. So the other five sites kept the `|| VAR=""` spelling — a short read
# arriving as an EMPTY STRING — and the suite stayed green over it. That is
# issue #81 itself, still live, one file's name over.
#
# The fixtures made it unreachable rather than merely untested: they are all a
# few hundred bytes, so nothing in them crosses a size cliff on its own, while
# in production truncation is size-driven and therefore per-file by nature.
# MOCK_TRUNCATE_PATHS is what supplies that asymmetry.
#
# Each case below names the CONFIDENT WRONG ANSWER the old spelling produced,
# and asserts it is gone as well as asserting the withheld one is there. Both
# halves are needed: `?` appearing somewhere in the row does not establish that
# `missing` left it.
#
# `bootorg/repo-adopted` is the fixture for all four because it is the only one
# carrying every file at once — a lock, a registered settings.json, a delivered
# hook, a bridging CLAUDE.md and its own `.agents-sync.yml` — so one repo can
# exercise four call sites and each case differs only in which path is short.
drift_report_bootorg() {   # <output file> [space-separated paths to truncate]
    local out="$1" paths="${2:-}"
    # 4 base64 characters decode to 3 bytes, so this is a real truncation of any
    # file over 3 bytes long — every fixture file here is hundreds. `${paths:+4}`
    # leaves MOCK_TRUNCATE_CONTENTS empty when no path was named, which is what
    # makes the same helper serve the control run.
    MOCK_TRUNCATE_CONTENTS="${paths:+4}" \
    MOCK_TRUNCATE_PATHS="$paths" \
    GITHUB_REPOSITORY_OWNER=bootorg \
    MOCK_BARE_DIR="$TEST_DIR/bare" \
    REPOS_YML="$TEST_DIR/repos.yml" \
    DRIFT_REPORT_OUTPUT="$TEST_DIR/drift-perfile.md" \
    PATH="$TEST_DIR/bin:$PATH" \
    "$REPO_ROOT/scripts/drift-report.sh" > "$out" 2>&1 || true
}

# ── Test 4: drift-report.sh ───────────────────────────────────────────────

# ── Test 4b: drift-report.sh fleet-memory artifacts ───────────────────────

run_fleet_payload_report() {
    local rc=0
    MOCK_CONTENTS_HTTP_FAIL_PATHS="${1:-}" \
    MOCK_TRUNCATE_CONTENTS="${2:+4}" \
    MOCK_TRUNCATE_PATHS="${2:-}" \
    GITHUB_REPOSITORY_OWNER=fleetorg \
    MOCK_BARE_DIR="$TEST_DIR/bare" \
    REPOS_YML="$TEST_DIR/repos.yml" \
    DRIFT_REPORT_OUTPUT="$TEST_DIR/drift-fleet-payload.md" \
    PATH="$TEST_DIR/bin:$PATH" \
    "$REPO_ROOT/scripts/drift-report.sh" >"$TEST_DIR/drift-fleet-output.txt" 2>&1 || rc=$?
    if [[ "$rc" -eq 0 ]]; then
        pass "fleet payload: report keeps its successful exit semantics"
    else
        fail "fleet payload: report exited $rc"
    fi
}

push_fleet_payload_fixture() {
    git -C "$TEST_DIR/work/fleet-payload" add -A
    git -C "$TEST_DIR/work/fleet-payload" commit -m "fixture state" >/dev/null 2>&1
    git -C "$TEST_DIR/work/fleet-payload" push origin HEAD:main >/dev/null 2>&1
}

# ── The plugin's bundled copies of the fleet guidance (adam-agentskills#113) ──
#
# adam-agentskills' fleet-guidance hook ships verbatim copies of base.md and
# fleet-memory.sh; it and the private plugin also bundle one more hook each. The mirror check here is offline and covers only this repo's
# own copy, so a stale plugin fallback went unreported. The drift report reads
# the copies and says, per file, whether each still matches its source.
run_plugin_copy_report() {
    FLEET_PLUGIN_REPO="$1" \
    FLEET_PRIVATE_PLUGIN_REPO="${2:-$1}" \
    GITHUB_REPOSITORY_OWNER=fleetorg \
    MOCK_BARE_DIR="$TEST_DIR/bare" \
    REPOS_YML="$TEST_DIR/repos.yml" \
    DRIFT_REPORT_OUTPUT="$TEST_DIR/drift-plugin-copy.md" \
    PATH="$TEST_DIR/bin:$PATH" \
    "$REPO_ROOT/scripts/drift-report.sh" >"$TEST_DIR/drift-plugin-copy-output.txt" 2>&1
}

# ── Test 4c: drift-report.sh skills-bootstrap column ──────────────────────

# ── Test 4b2: a repo classified by neither cron_coverage key is flagged ───
#
# `check-cron-coverage.js` audits a DISK and so cannot notice a repo that is
# not checked out — issue #37, where 14 of 25 repos were audited and the other
# 11 produced no output at all. repos.yml's `cron_coverage.fleet` makes an
# absent one an ERROR there; this report is the only thing that sees what the
# ACCOUNT holds, so it is the only thing that can notice a repo missing from
# the list itself. Without this test the list could rot exactly as silently as
# the crons it exists to cover.

# ── write_orphan_registry <path> <yes|no orphans> [extra classified name]...
#
# A repos.yml whose skills_bootstrap registry classifies exactly what mock
# discovery returns for `testorg`. With `yes` it also claims two names nothing
# returns — one under `repos:`, one under `out_of_scope:` — so a predicate that
# had stopped reading either half is visible. Extra arguments are classified
# too, which is how the multi-owner test adds testorg2's only repo.
#
# `cron_coverage.fleet` deliberately carries a name discovery never returns.
# That key legitimately lists repos discovery cannot reach — the account's two
# forks and the third-owner `superoutrigger` — so a check that swept it in
# would fire on the real fleet every night.
#
# Written out rather than sed-derived from $TEST_DIR/repos.yml: what this needs
# is a registry describing a DIFFERENT owner's fleet, which is a rewrite of
# both keys rather than an edit to one line.
write_orphan_registry() {
    local path="$1" orphans="$2"; shift 2
    local n
    local discovered=(repo-with-sync repo-no-sync repo-with-existing
                      repo-existing-no-marker repo-with-claude-md
                      repo-up-to-date-no-claude repo-fix-claude repo-excluded
                      _agent-guidance "$@")
    {
        cat <<YAML
exclude:
  - repo-excluded
default_sections: []
skills_bootstrap:
  registry: bootorg/agentskills
  path: .claude/hooks/skills-bootstrap.sh
  ref: 3333333333333333333333333333333333333333
  sha256: $BOOTSTRAP_HOOK_SHA
  repos:
YAML
        if [[ "$orphans" == yes ]]; then echo "    - repo-allowlisted-gone"; fi
        echo "  out_of_scope:"
        if [[ "$orphans" == yes ]]; then echo "    - {repo: repo-vanished, reason: test fixture}"; fi
        for n in "${discovered[@]}"; do
            echo "    - {repo: $n, reason: test fixture}"
        done
        echo "cron_coverage:"
        echo "  fleet: [placeholder-never-discovered,"
        for n in "${discovered[@]}"; do
            echo "          $n,"
        done
        echo "          repo-owner2-only]"
        echo "  out_of_scope: []"
    } > "$path"
}

# ── Test 4c: a hook in a repo that is no longer allowlisted ───────────────

# ── Test 4d: the registry itself is never `unmanaged` ─────────────────────

# ── Test 4e: the ignore probe leaves no temp directory behind ─────────────

# ── Test 4a: drift-report.sh with SYNC_OWNERS (multiple owners) ───────────

# ── Test 3d: protected default branch → PR fallback + auto-merge ──────────

# ── Test 3f: an argument sync.sh does not recognise stops it ──────────────
#
# `[[ "${1:-}" == "--dry-run" ]] && DRY_RUN=true` reads exactly one position
# for exactly one spelling and has no else. `-n`, `--dry-runn`, and `--dry-run`
# anywhere but first therefore all left DRY_RUN=false — and this script's
# not-dry-run path clones every repo in the fleet, commits, and pushes STRAIGHT
# to their default branches, which the sync App's ruleset bypass does not stop.
# An operator who typed the flag and got a real run had no signal at all: the
# log looks like an ordinary sync, because it is one.
#
# So the fingerprint below covers every ref of every bare repo, not just the
# ones this org would touch. "Wrote nothing" is the claim; anything less than
# the whole fleet is a smaller claim wearing the same words.
bare_fleet_fingerprint() {   # [bare dir — defaults to the shared fleet]
    local bare dir="${1:-$TEST_DIR/bare}"
    for bare in "$dir"/*; do
        [[ -d "$bare" ]] || continue
        printf '%s %s\n' "$(basename "$bare")" \
            "$(git -C "$bare" show-ref 2>/dev/null | sort | sha256sum | cut -d' ' -f1)"
    done
}

# published_bump_branches [bare dir] — every `skills-lock-bump/*` ref in the
# fleet, one line per branch, sorted.
#
# The narrower claim, for bump-consumer-locks.sh, and it is narrowed along a
# different axis than it used to be. bare_fleet_fingerprint above covers every
# ref because sync.sh's "wrote nothing" really does mean every ref; the
# bumper's does not, because its FIRST pass is the sweep, which reaps a bump
# branch whose PR already merged (bumporg/repo-leftover is the fixture for
# exactly that, and the real fleet had five of them at once) — a deliberate
# write that happens long before the propose pass reaches a `git commit`. So
# this is compared as a SUBSET, not for equality: a reap removes a line and is
# fine, a publish adds one and is the thing under test.
#
# It replaces a fingerprint over `refs/heads/main`, which measured a surface
# this lane cannot touch: the bumper's only push is `HEAD:refs/heads/$BRANCH_NAME`,
# so no refusal it mishandles can move a default branch, and that assertion was
# true before and after any fix. Measured — with the commit refusal's
# `cd "$REPO_ROOT"; continue` removed, so the push publishes the BASE commit
# exactly as AGENTS.md's "a successful `git push` does not mean your commit
# exists" describes, four consumers gained a bump branch and the old assertion
# still read "no repo's default branch moved: PASS".
published_bump_branches() {   # [bare dir — defaults to the shared fleet]
    local bare dir="${1:-$TEST_DIR/bare}"
    for bare in "$dir"/*; do
        [[ -d "$bare" ]] || continue
        # A directory that is not a repository publishes no bump branches, and
        # is skipped BEFORE the pipeline below rather than after it. Not
        # tidiness: `git for-each-ref` exits 128 there, `pipefail` carries that
        # through the inner `| sed` and then through the outer `| sort`, and
        # every caller here assigns this function's output BARE — so under this
        # file's `set -euo pipefail` a stray directory ends the whole run
        # instead of one test. Only the LAST iteration's status survives, which
        # is why it stayed latent; test_harness_published_bump_branches pins it.
        #
        # The probe is `|| continue` rather than a blanket `|| true` on the
        # pipeline on purpose: a for-each-ref that fails inside a REAL
        # repository still propagates, so this cannot quietly start reporting an
        # empty fleet — which, compared before and against after, would pass
        # every caller vacuously.
        git -C "$bare" rev-parse --git-dir >/dev/null 2>&1 || continue
        # `--format` carries no repo name of its own: a bare's basename is
        # prefixed afterwards so a `%` in one could never be read as a format
        # directive.
        git -C "$bare" for-each-ref --format='%(refname) %(objectname)' \
            'refs/heads/skills-lock-bump/*' 2>/dev/null \
            | sed "s|^|$(basename "$bare") |"
    done | sort
}

# ── Test 3e: stale PR/branch cleanup after a direct push ──────────────────

# ── Test 5: bootstrap-status.sh ───────────────────────────────────────────

# ── set-skill-shell-setting.sh (ADR 0029) ──────────────────────────────────
# Same posture as the registrar: one key added, every other key and its order
# preserved, an unparseable file refused and left byte-identical, a repeat a
# no-op, and `status` never writes.

# ── Test 5a: register-bootstrap-hook.sh (append + idempotence) ────────────

# ── Test 5b: sync.sh delivers the bootstrap hook (opt-in, double-keyed) ────

# ── Test 5c: a second sync run is a no-op (no duplicate registration) ─────

# ── Test 5d: a drifted hook is overwritten with the pinned copy ───────────

# ── Test 5e: a digest mismatch disables delivery and fails the run ────────

# ── Test 5f: --dry-run reports the bootstrap work honestly ────────────────

# ── Test 5g: protected repo → the PR body discloses the hook ──────────────

# ── Test 6: check-cron-coverage.js ────────────────────────────────────────
#
# The gate that says a repo running crons actually watches them. It is pinned
# in BOTH directions against fixtures because presence is not coverage, and
# the first draft of this gate only checked presence: a caller missing
# `issues: write` and a caller with no `schedule:` trigger BOTH scored "OK".
# That certifies as covered a repo whose nightly audit 403s, and one whose
# audit can never fire at all — a new silently-failing cron dressed up as the
# fix for silently-failing crons. Those are the `noperm` and `nosched` cases;
# delete either assertion and the defect walks straight back in.
#
# The `covered` case is not decoration either: without a reachable pass path a
# gate that always fails would satisfy every negative assertion here.

# ── Test 7: this repo's own committed configuration ───────────────────────
#
# ── Test 8: bump-consumer-locks.sh ────────────────────────────────────────
#
# The fleet half of the lock re-pinner: which repos need one, and what happens
# to the ones that do not. Three properties carry the lane, and each has its
# own fixture rather than a flag:
#
#   * ANTI-CHURN. `repo-current` pins a commit that is BEHIND the registry's
#     HEAD at content identical to it. A re-pinner keyed on "is the ref the
#     newest commit" opens a PR here every night forever, and a fleet that
#     learns to ignore these PRs is worse than no re-pinner. It must produce
#     nothing at all.
#   * NON-DE-FEDERATION. `repo-federated`'s `sources` array must come through
#     a bump unchanged. That is ADR 0001's named trap, at fleet scale.
#   * ISOLATION. `repo-error` cannot be assessed at all, and sorts third of
#     ten: `set -euo pipefail` plus a loop is how sync.sh nearly died at the
#     first gitignored repo, silently leaving every repo after it unsynced.
#     The repos after it are the assertion.
#   * FAILING CLOSED ON THE WRITE SIDE. Three things this script can do are
#     irreversible or fleet-wide, so each has a fixture that reaches it: a
#     mistyped `--dry-run` must not turn into a live run, an already-open bump
#     branch carrying someone else's commit must not be force-pushed over, and
#     a push a ruleset refuses must be a counted failure rather than a skip
#     with a remedy that cannot be acted on.
#
# Deterministic and offline like the rest of the suite: mock `gh`, local bare
# repos, a stand-in generator, no network, no sleeps, no wall-clock.

BUMP_EXIT=0
BUMP_PR_LOG="$TEST_DIR/bump-pr.log"
BUMP_PR_BODY_DIR="$TEST_DIR/bump-pr-bodies"
# Created empty here so every later `wc -l`/`cat` on it is total. The mock
# only creates it once some run opens a PR, so any regression that stops this
# lane opening one used to make a bare `wc -l < "$BUMP_PR_LOG"` abort the
# WHOLE suite under `set -euo pipefail`: no Results line, and the six tests
# after it — including the only checks on this repo's own workflows — never
# run. That is the isolation failure this lane exists to assert, in the
# harness that asserts it.
: > "$BUMP_PR_LOG"

run_bump() {   # <output file> [script args...]
    local out="$1"; shift
    BUMP_EXIT=0
    GITHUB_REPOSITORY_OWNER=bumporg \
    SYNC_OWNERS="${BUMP_OWNERS_FOR_RUN:-}" \
    MOCK_BARE_DIR="${BUMP_BARE_DIR_FOR_RUN:-$TEST_DIR/bare}" \
    MOCK_PR_LOG="$BUMP_PR_LOG" \
    MOCK_PR_BODY_DIR="$BUMP_PR_BODY_DIR" \
    MOCK_OPEN_PR_REPOS="${MOCK_OPEN_PR_REPOS:-}" \
    MOCK_PR_DIR="${BUMP_PR_DIR_FOR_RUN:-}" \
    MOCK_PR_MERGE_FAIL="${BUMP_MERGE_FAIL_FOR_RUN:-}" \
    MOCK_MERGE_DELETES_BRANCH="${BUMP_MERGE_REAPS_BRANCH_FOR_RUN:-}" \
    MOCK_DELETE_REF_HTTP_FAIL="${BUMP_DELETE_REF_FAIL_FOR_RUN:-}" \
    MOCK_MATCHING_REFS_HTTP_FAIL="${BUMP_MATCHING_REFS_FAIL_FOR_RUN:-}" \
    MOCK_REF_LAGS_AFTER_DELETE="${BUMP_REF_LAGS_FOR_RUN:-}" \
    BUMP_REF_SETTLE_SECONDS="${BUMP_REF_SETTLE_SECONDS_FOR_RUN:-0}" \
    MOCK_REF_PUSH_ON="${BUMP_REF_PUSH_ON_FOR_RUN:-}" \
    MOCK_REF_GARBLE_ON="${BUMP_REF_GARBLE_ON_FOR_RUN:-}" \
    MOCK_PR_HEAD_MOVES="${BUMP_HEAD_MOVES_FOR_RUN:-}" \
    MOCK_PR_HEAD_GARBLED="${BUMP_HEAD_GARBLED_FOR_RUN:-}" \
    MOCK_PR_VIEW_FAILS="${BUMP_VIEW_FAILS_FOR_RUN:-}" \
    MOCK_CONTENTS_HTTP_FAIL="${BUMP_CONTENTS_FAIL_FOR_RUN:-}" \
    MOCK_CONTENTS_STDERR_NOTICE="${BUMP_CONTENTS_NOTICE_FOR_RUN:-}" \
    MOCK_CONTENTS_STDERR_PRENOTICE="${BUMP_CONTENTS_PRENOTICE_FOR_RUN:-}" \
    MOCK_CONTENTS_404_STDERR_ONLY="${BUMP_CONTENTS_404_STDERR_FOR_RUN:-}" \
    MOCK_REPO_LIST_STDERR_NOTICE="${BUMP_REPO_LIST_NOTICE_FOR_RUN:-}" \
    MOCK_PR_LIST_STDERR_NOTICE="${BUMP_PR_LIST_NOTICE_FOR_RUN:-}" \
    MOCK_GH_NO_MATCH_FLAG="${BUMP_NO_MATCH_FLAG_FOR_RUN:-}" \
    MOCK_PR_UNKNOWN_ONCE="${BUMP_UNKNOWN_ONCE_FOR_RUN:-}" \
    MOCK_PR_UNKNOWN_ALWAYS="${BUMP_UNKNOWN_ALWAYS_FOR_RUN:-}" \
    MOCK_PR_VIEW_COUNT_DIR="${BUMP_VIEW_COUNT_DIR_FOR_RUN:-}" \
    MOCK_PR_CLOSED_ON_CREATE="${BUMP_CLOSED_ON_CREATE_FOR_RUN:-}" \
    MOCK_CONTENTS_HONOR_REF="${BUMP_HONOR_REF_FOR_RUN:-}" \
    MOCK_COMMIT_PULLS_DIR="${BUMP_COMMIT_PULLS_DIR_FOR_RUN:-}" \
    MOCK_COMMIT_PULLS_FAIL="${BUMP_COMMIT_PULLS_FAIL_FOR_RUN:-}" \
    BUMP_UNKNOWN_RETRIES="${BUMP_UNKNOWN_RETRIES_FOR_RUN:-}" \
    BUMP_UNKNOWN_RETRY_DELAY="${BUMP_UNKNOWN_RETRY_DELAY_FOR_RUN:-}" \
    REPOS_YML="$TEST_DIR/repos.yml" \
    BUMP_REGISTRY="bumporg/agentskills" \
    BUMP_CHECKOUTS="${BUMP_CHECKOUTS_FOR_RUN:-$BUMP_CHECKOUTS_ARG}" \
    BUMP_GENERATOR="${BUMP_GENERATOR_FOR_RUN:-}" \
    PATH="${BUMP_PATH_PREFIX_FOR_RUN:+$BUMP_PATH_PREFIX_FOR_RUN:}$TEST_DIR/bin:$PATH" \
    "$REPO_ROOT/scripts/bump-consumer-locks.sh" "$@" > "$out" 2>&1 || BUMP_EXIT=$?
}

bump_branch_sha() {   # <short repo name> — the bump branch's sha, or "" if none
    git -C "$TEST_DIR/bare/bumporg_$1" rev-parse --verify -q \
        "refs/heads/skills-lock-bump/update" 2>/dev/null || true
}

bump_lock_at() {   # <short repo name> <ref> — that ref's skills.lock
    git -C "$TEST_DIR/bare/bumporg_$1" show "$2:skills.lock" 2>/dev/null || true
}

lock_field_of() {   # <file> <top-level key>
    python3 -c '
import json, sys
with open(sys.argv[1], encoding="utf-8") as handle:
    print(json.load(handle).get(sys.argv[2], ""))
' "$1" "$2"
}

lock_source_ref_of() {   # <file> <source registry> — that source's pinned ref
    python3 -c '
import json, sys
with open(sys.argv[1], encoding="utf-8") as handle:
    doc = json.load(handle)
for source in doc.get("sources") or []:
    if source.get("registry") == sys.argv[2]:
        print(source.get("ref", ""))
        break
' "$1" "$2"
}

lock_skill_digest() {   # <file> <skill key>
    python3 -c '
import json, sys
with open(sys.argv[1], encoding="utf-8") as handle:
    print((json.load(handle).get("skills") or {}).get(sys.argv[2], ""))
' "$1" "$2"
}

# The `sources` array as the generator would serialize it. json.loads preserves
# key order, so re-serializing both sides with identical settings compares the
# array's BYTES — a reordered key, a changed ref or a dropped source all show
# up — without depending on where the array happens to sit in the file.
lock_sources_json() {   # <file>
    python3 -c '
import json, sys
with open(sys.argv[1], encoding="utf-8") as handle:
    print(json.dumps(json.load(handle).get("sources"), indent=2, ensure_ascii=False))
' "$1"
}

assert_no_bump_branch() {   # <short repo name> <label>
    if [[ -z "$(bump_branch_sha "$1")" ]]; then pass "$2"; else fail "$2 — a bump branch was pushed to bumporg/$1"; fi
}

# ── Test 8a: --dry-run decides everything and writes nothing ──────────────

# ── Test 8b: the bump itself ──────────────────────────────────────────────

# ── Test 8c: a re-run proposes nothing, and repairs an interrupted one ────

# ── Test 8d: a shallow registry checkout is named, not mistaken for drift ─

# ── Test 8r: a re-pin that drops a skill key needs a recorded review ──────
#
# _agent-guidance#488. skills_shrink_reason refuses only a WHOLE bundle
# vanishing, so before this one skill removed upstream dropped its key from
# every consumer within two nights with nobody reading it. The owner's rule
# (2026-11-09) keeps removals autonomous but requires a recorded,
# agent-generated adversarial review: the registry pull request that removed
# the skill carries `Adversarial-review: pass <url>` (skills-evals#917).
#
# The registry here removes adam/writing-adrs in a real --no-ff merge, so the
# bumper has to find that merge on the first-parent history and ask the mock
# for its pull request, exactly as it asks GitHub.

# setup_lost_key_registry — $TEST_DIR/registry-lost, the shared registry plus
# one merged pull request that deletes writing-adrs. Sets LOST_MERGE_SHA.
setup_lost_key_registry() {
    rm -rf "$TEST_DIR/registry-lost"
    git clone -q "file://$TEST_DIR/registry" "$TEST_DIR/registry-lost" >/dev/null 2>&1
    cd "$TEST_DIR/registry-lost"
    git config commit.gpgsign false
    git checkout -q -b retire-skill/writing-adrs
    git rm -rq plugins/adam/skills/writing-adrs
    git commit -q -m "retire writing-adrs" >/dev/null 2>&1
    git checkout -q main
    git merge -q --no-ff -m "Merge pull request #7 from retire-skill/writing-adrs" \
        retire-skill/writing-adrs >/dev/null 2>&1
    LOST_MERGE_SHA=$(git rev-parse HEAD)
    cd "$REPO_ROOT"
}

# write_lost_key_pulls <dir> <body> — the commits/<sha>/pulls answer for the
# removal's merge commit, carrying <body> as the pull request body.
write_lost_key_pulls() {
    rm -rf "$1"; mkdir -p "$1"
    jq -n --arg sha "$LOST_MERGE_SHA" --arg body "$2" \
        '[{number: 7, html_url: "https://example.com/registry/pull/7",
           merge_commit_sha: $sha, merged_at: "2026-11-09T00:00:00Z", body: $body}]' \
        > "$1/$LOST_MERGE_SHA.json"
}

# make_lost_key_consumer <bare dir> <name> — a consumer pinned at
# BUMP_REF_OLD, so it carries both skills and the re-pin drops one.
make_lost_key_consumer() {
    local bare="$1/bumporg_$2" work="$TEST_DIR/work/lost-$2"
    rm -rf "$bare" "$work"
    mkdir -p "$bare" "$work"
    git init -q --bare --initial-branch=main "$bare"
    git init -q --initial-branch=main "$work"
    cd "$work"
    git config commit.gpgsign false
    git remote add origin "$bare"
    echo "# $2" > README.md
    seed_bump_lock skills.lock "bumporg/agentskills" "$BUMP_REF_OLD"
    git add -A
    git commit -q -m "init" >/dev/null 2>&1
    git push -q origin HEAD:main >/dev/null 2>&1
    cd "$REPO_ROOT"
}

run_lost_key_bump() {   # <output file> <pulls dir> [extra env assignments are set by the caller]
    BUMP_BARE_DIR_FOR_RUN="$TEST_DIR/bare-lost" \
    BUMP_CHECKOUTS_FOR_RUN="bumporg/agentskills=$TEST_DIR/registry-lost bumporg/cms-platform=$TEST_DIR/cms-platform" \
    BUMP_COMMIT_PULLS_DIR_FOR_RUN="$2" \
        run_bump "$1"
}

# ── Test 8r2: the sweep asks again before it merges a removal ─────────────
#
# The propose pass's draft is not the only guard: a PR body is editable and a
# draft can be marked ready by hand, so the sweep re-reads both locks and the
# registry pull request itself. That is also what stops "no checks ran" from
# being enough to merge a removal (#488 item 3): every PR here has an empty
# rollup, which pr_merge_verdict alone reads as ready.
make_lost_key_sweep_repo() {   # <name> <number> <isDraft> [createdAt]
    local name="$1" bare="$TEST_DIR/bare-lost/bumporg_$1" work="$TEST_DIR/work/lost-sweep-$1"
    make_lost_key_consumer "$TEST_DIR/bare-lost" "$name"
    rm -rf "$work"
    git clone -q "$bare" "$work" >/dev/null 2>&1
    cd "$work"
    git config commit.gpgsign false
    git checkout -q -b skills-lock-bump/update
    python3 "$TEST_DIR/registry/scripts/generate_skills_lock.py" --repin \
        --repo "$TEST_DIR/registry-lost" -o skills.lock >/dev/null
    git add -A
    git commit -q -m "chore: re-pin skills.lock" >/dev/null 2>&1
    git push -q origin HEAD:refs/heads/skills-lock-bump/update >/dev/null 2>&1
    cd "$REPO_ROOT"
    mkdir -p "$TEST_DIR/lost-pr-dir"
    local created=""
    [[ -n "${4:-}" ]] && created=",\"createdAt\":\"$4\""
    printf '[{"number":%s,"headRefName":"skills-lock-bump/update","baseRefName":"main","author":{"login":"agents-md-sync[bot]"},"isDraft":%s%s,"mergeable":"MERGEABLE","mergeStateStatus":"CLEAN","reviewDecision":"","statusCheckRollup":[]}]\n' \
        "$2" "$3" "$created" > "$TEST_DIR/lost-pr-dir/bumporg_$name.json"
}

# make_lost_key_branch_stale <name> — the bump branch moves to a commit whose
# lock differs from the one tonight's re-pin would write, as when the registry
# has moved on since a held draft was opened.
make_lost_key_branch_stale() {   # <name> [field to change, default ref]
    local work="$TEST_DIR/work/lost-sweep-$1"
    cd "$work"
    python3 - "${2:-ref}" <<'PY'
import json
import sys
with open("skills.lock", encoding="utf-8") as handle:
    lock = json.load(handle)
# A changed `ref` cannot be judged by the sweep; any other field leaves the
# branch judgeable and still different from tonight's re-pin.
lock[sys.argv[1]] = "0" * 40
with open("skills.lock", "w", encoding="utf-8") as handle:
    json.dump(lock, handle, indent=2)
    handle.write("\n")
PY
    git add -A
    git commit -q -m "chore: re-pin skills.lock (older registry state)" >/dev/null 2>&1
    git push -q origin HEAD:refs/heads/skills-lock-bump/update >/dev/null 2>&1
    cd "$REPO_ROOT"
}

run_lost_key_sweep() {   # <output file> <pulls dir>
    BUMP_PR_DIR_FOR_RUN="$TEST_DIR/lost-pr-dir" \
    BUMP_HONOR_REF_FOR_RUN=1 \
        run_lost_key_bump "$1" "$2"
    unset BUMP_PR_DIR_FOR_RUN BUMP_HONOR_REF_FOR_RUN
}

# assert_stub_refusal <captured output> <needle> <label> — the command must
# have FAILED (the caller prefixes EXIT0: when it did not) and said why.
assert_stub_refusal() {
    if grep -q '^EXIT0' <<< "$1"; then
        fail "$3 — the generator exited 0"
    elif grep -qF -- "$2" <<< "$1"; then
        pass "$3"
    else
        fail "$3 — expected '$2' in: $(head -3 <<< "$1")"
    fi
}

# ── Test 8i: the sweep merges the bump PRs a previous run left open ───────
#
# The half that makes these pull requests land without anyone clicking merge,
# and the half where a mistake is unreviewed by construction. So every fixture
# here is a way for the sweep to merge something it must not:
#
#   * a PR whose checks are RED, or have not finished — and the two shapes a
#     rollup entry can take, because a check RUN carries `.conclusion` and a
#     legacy commit status carries `.state`, and reading one leaves the
#     other's failures looking clean (AGENTS.md, "The watch finished is not
#     CI passed");
#   * a PR that is not OURS — the right branch under someone else's name, or
#     someone else's branch;
#   * a PR whose diff has grown a second file, which is a human's work sitting
#     on the bot's branch;
#   * a PR that cannot be merged at all.
#
# An ABSENCE of checks is deliberately NOT one of them: most consumers in this
# fleet have no CI, and a sweep that waited for a green check on those would
# never merge anything. `repo-nochecks` is that case, and it must merge.
#
# The fleet is stood up in a MOCK_BARE_DIR and a MOCK_PR_DIR of its own, like
# the two tests above it, so none of this becomes standing state for the
# shared bumporg fixtures.

SWEEP_BARE="$TEST_DIR/bare-sweep"
SWEEP_PR_DIR="$TEST_DIR/sweep-prs"

# make_sweep_repo <name> <lock ref on main> <head branch|none> <extra file on
#                 that branch|none> <PR object|none>
#
# The bump branch is built the way a previous night's run would have built it:
# the same lock, re-pinned onto the registry's current commit by the same
# generator, and nothing else in the commit. The `files` array the sweep reads
# is computed by the mock from THIS branch, so "someone pushed a second file"
# has to actually push one.
make_sweep_repo() {
    local name="$1" main_ref="$2" head="$3" extra="$4" pr="$5"
    local bare="$SWEEP_BARE/bumporg_$name"
    local work="$TEST_DIR/work/sweep-$name"

    rm -rf "$bare" "$work"
    mkdir -p "$bare" "$work"
    git init --bare --initial-branch=main "$bare" >/dev/null 2>&1
    git init --initial-branch=main "$work" >/dev/null 2>&1
    cd "$work"
    git config commit.gpgsign false
    git remote add origin "$bare"
    echo "# $name" > README.md
    seed_bump_lock skills.lock "bumporg/agentskills" "$main_ref"
    git add -A
    git commit -m "init" >/dev/null 2>&1
    git push origin HEAD:main >/dev/null 2>&1

    if [[ "$head" != "none" ]]; then
        git checkout -q -b "$head"
        python3 "$TEST_DIR/registry/scripts/generate_skills_lock.py" --repin \
            --repo "$TEST_DIR/registry" -o skills.lock >/dev/null
        if [[ "$extra" != "none" ]]; then
            echo "a reviewer's own work, pushed onto the bot's branch" > "$extra"
        fi
        git add -A
        git commit -m "chore: re-pin skills.lock" >/dev/null 2>&1
        git push origin "HEAD:refs/heads/$head" >/dev/null 2>&1
        git checkout -q main
    fi

    if [[ "$pr" != "none" ]]; then
        mkdir -p "$SWEEP_PR_DIR"
        printf '[%s]\n' "$pr" > "$SWEEP_PR_DIR/bumporg_$name.json"
    fi

    cd "$REPO_ROOT"
}

sweep_main_sha() {   # <short repo name>
    git -C "$SWEEP_BARE/bumporg_$1" rev-parse --verify -q refs/heads/main 2>/dev/null || true
}

sweep_bump_branch_sha() {   # <short repo name> — its bump branch, or "" if none
    git -C "$SWEEP_BARE/bumporg_$1" rev-parse --verify -q \
        refs/heads/skills-lock-bump/update 2>/dev/null || true
}

setup_sweep_repos() {
    local branch="skills-lock-bump/update"
    local bot='"author":{"login":"agents-md-sync[bot]"}'
    local clean='"isDraft":false,"mergeable":"MERGEABLE","mergeStateStatus":"CLEAN","reviewDecision":""'

    rm -rf "$SWEEP_BARE" "$SWEEP_PR_DIR"
    mkdir -p "$SWEEP_BARE" "$SWEEP_PR_DIR"

    # The registry itself, carrying a bump pull request that is ready in every
    # other respect. It must NOT be merged: nothing in this bumper opens a PR
    # on the registry, so anything sitting on that branch name there belongs to
    # somebody else. Without this fixture the carve-out assertion would be
    # vacuous, exactly as the shared bumporg fleet's stale registry lock keeps
    # the propose-side carve-out from being vacuous.
    make_sweep_repo agentskills "$BUMP_REF_CONTENT" "$branch" none \
        "{\"number\":100,\"headRefName\":\"$branch\",$bot,$clean,\"statusCheckRollup\":[]}"

    # Sorts FIRST, has no bump PR, and its lock is genuinely stale — so the
    # run proposes here. That is the anchor for the ordering assertion: the
    # sweep merges repo-zz-ready, which sorts LAST, and if the sweep were a
    # per-repo step rather than a pass of its own, this repo's proposal would
    # come first.
    make_sweep_repo repo-aa-stale "$BUMP_REF_OLD" none none none

    make_sweep_repo repo-conflict "$BUMP_REF_CONTENT" "$branch" none \
        "{\"number\":102,\"headRefName\":\"$branch\",$bot,\"isDraft\":false,\"mergeable\":\"CONFLICTING\",\"mergeStateStatus\":\"DIRTY\",\"reviewDecision\":\"\",\"statusCheckRollup\":[]}"

    # The merge itself is refused by the API (a base that moved under it).
    # Sorts before both repos that DO merge, so those two are the assertion
    # that one repo's failure did not end the sweep.
    make_sweep_repo repo-fail-merge "$BUMP_REF_CONTENT" "$branch" none \
        "{\"number\":103,\"headRefName\":\"$branch\",$bot,$clean,\"statusCheckRollup\":[]}"

    make_sweep_repo repo-failing "$BUMP_REF_CONTENT" "$branch" none \
        "{\"number\":104,\"headRefName\":\"$branch\",$bot,\"isDraft\":false,\"mergeable\":\"MERGEABLE\",\"mergeStateStatus\":\"UNSTABLE\",\"reviewDecision\":\"\",\"statusCheckRollup\":[{\"name\":\"ci\",\"status\":\"COMPLETED\",\"conclusion\":\"FAILURE\"}]}"

    # The OTHER rollup shape: a legacy commit status, which carries `.state`
    # and no `.conclusion` at all. A gate that reads only `.conclusion` sees
    # null here and has to decide what null means — and "not concluded yet" is
    # the reading that merges this PR.
    make_sweep_repo repo-legacy-red "$BUMP_REF_CONTENT" "$branch" none \
        "{\"number\":105,\"headRefName\":\"$branch\",$bot,\"isDraft\":false,\"mergeable\":\"MERGEABLE\",\"mergeStateStatus\":\"UNSTABLE\",\"reviewDecision\":\"\",\"statusCheckRollup\":[{\"context\":\"legacy/build\",\"state\":\"FAILURE\"}]}"

    make_sweep_repo repo-nochecks "$BUMP_REF_CONTENT" "$branch" none \
        "{\"number\":106,\"headRefName\":\"$branch\",$bot,$clean,\"statusCheckRollup\":[]}"

    make_sweep_repo repo-otherfile "$BUMP_REF_CONTENT" "$branch" NOTES.md \
        "{\"number\":107,\"headRefName\":\"$branch\",$bot,$clean,\"statusCheckRollup\":[]}"

    make_sweep_repo repo-pending "$BUMP_REF_CONTENT" "$branch" none \
        "{\"number\":108,\"headRefName\":\"$branch\",$bot,\"isDraft\":false,\"mergeable\":\"MERGEABLE\",\"mergeStateStatus\":\"UNSTABLE\",\"reviewDecision\":\"\",\"statusCheckRollup\":[{\"name\":\"ci\",\"status\":\"IN_PROGRESS\",\"conclusion\":null}]}"

    make_sweep_repo repo-wrongauthor "$BUMP_REF_CONTENT" "$branch" none \
        "{\"number\":109,\"headRefName\":\"$branch\",\"author\":{\"login\":\"a-human\"},$clean,\"statusCheckRollup\":[]}"

    # Someone else's branch, listed as if the head filter had not been applied
    # — which is exactly the assumption the script must not make (see the mock
    # `pr list`).
    make_sweep_repo repo-wrongbranch "$BUMP_REF_CONTENT" "human/experiment" none \
        "{\"number\":110,\"headRefName\":\"human/experiment\",$bot,$clean,\"statusCheckRollup\":[]}"

    # Sorts LAST, and is the one PR that is ready in every respect.
    make_sweep_repo repo-zz-ready "$BUMP_REF_CONTENT" "$branch" none \
        "{\"number\":111,\"headRefName\":\"$branch\",$bot,$clean,\"statusCheckRollup\":[{\"name\":\"ci\",\"status\":\"COMPLETED\",\"conclusion\":\"SUCCESS\"},{\"name\":\"lint\",\"status\":\"COMPLETED\",\"conclusion\":\"SKIPPED\"}]}"
}

# A prefix assignment in front of a FUNCTION call stays set after the call
# returns (unlike one in front of an external command), which is why every
# caller in this lane unsets afterwards. Done once here.
run_sweep() {   # <output file> [script args...]
    BUMP_BARE_DIR_FOR_RUN="$SWEEP_BARE" \
    BUMP_PR_DIR_FOR_RUN="$SWEEP_PR_DIR" \
    BUMP_MERGE_FAIL_FOR_RUN="bumporg_repo-fail-merge" \
        run_bump "$@"
    unset BUMP_BARE_DIR_FOR_RUN BUMP_PR_DIR_FOR_RUN \
          BUMP_MERGE_FAIL_FOR_RUN
}

# ── Test 8i1: --dry-run reports every merge it would make and makes none ──

# ── Test 8i2: the sweep itself ────────────────────────────────────────────

# ── Test 8i3b: mergeable=UNKNOWN is retried, bounded, before the sweep skips
#
# GitHub computes `mergeable` (and `mergeStateStatus`) lazily and answers
# UNKNOWN on the first read after a while — run 36447408427 (2026-09-28)
# skipped all nine bump PRs that night with "GitHub reports mergeable=UNKNOWN",
# though every one was green, lock-only and merged cleanly by hand minutes
# later. Three fixtures, three properties:
#   * a PR that clears UNKNOWN on its second read is merged;
#   * a PR that never clears it is skipped once the bound is spent, and the
#     reason names how many reads were tried;
#   * a REAL refusal (CONFLICTING) on the first read is not retried at all —
#     the retry is keyed on the two literal UNKNOWN strings, nothing else.
# The view-call counter (MOCK_PR_VIEW_COUNT_DIR) proves the read COUNT
# directly rather than trusting the log line alone.
setup_unknown_retry_repos() {
    local branch="skills-lock-bump/update"
    local bot='"author":{"login":"agents-md-sync[bot]"}'
    local clean='"isDraft":false,"mergeable":"MERGEABLE","mergeStateStatus":"CLEAN","reviewDecision":""'

    rm -rf "$SWEEP_BARE" "$SWEEP_PR_DIR"
    mkdir -p "$SWEEP_BARE" "$SWEEP_PR_DIR"

    # Resolves on the second read: the mock answers UNKNOWN once, then this
    # fixture's own (clean, all-green) values.
    make_sweep_repo repo-unknown-once "$BUMP_REF_CONTENT" "$branch" none \
        "{\"number\":201,\"headRefName\":\"$branch\",$bot,$clean,\"statusCheckRollup\":[]}"

    # Never resolves — every read comes back UNKNOWN, forcing the bound.
    make_sweep_repo repo-unknown-always "$BUMP_REF_CONTENT" "$branch" none \
        "{\"number\":202,\"headRefName\":\"$branch\",$bot,$clean,\"statusCheckRollup\":[]}"

    # Negative control: a real conflict on the FIRST read must not be retried.
    make_sweep_repo repo-unknown-conflict "$BUMP_REF_CONTENT" "$branch" none \
        "{\"number\":203,\"headRefName\":\"$branch\",$bot,\"isDraft\":false,\"mergeable\":\"CONFLICTING\",\"mergeStateStatus\":\"DIRTY\",\"reviewDecision\":\"\",\"statusCheckRollup\":[]}"
}

# ── Test 8i6: a bump branch name is never reused in the run that freed it ─
#
# Issue #227. Run 37017699823 (2026-10-02) merged jodidaniel.com#295, deleted
# skills-lock-bump/update, recreated the SAME name 17 seconds later and opened
# #301 on it; GitHub's delayed processing of the delete closed #301 unmerged a
# minute later, and the re-pin was left on a branch with no PR. Three
# properties, each with a fixture that reaches it:
#
#   * a repo whose bump PR the sweep merges, and which still needs a re-pin
#     afterwards, gets NO `gh pr create` and no recreated branch in that run —
#     and gets its proposal on the next run;
#   * a PR found CLOSED when the propose pass reads it back is reopened, with
#     a comment saying it was not a review decision and naming the run;
#   * a branch stranded the way #301's was — its bot PR closed unmerged, the
#     tip still that PR's head, the diff the lock alone — is replaced rather
#     than refused forever, while a stranded-looking branch someone pushed to
#     after the close, or that carries a second file, is still refused;
#   * (#263) the SWEEP settles every bump branch with no open PR, whether or
#     not the consumer needs a re-pin that night, frees one no PR was ever
#     opened on under the same guards, and counts every branch it may not
#     delete — and every refused force-push — as a failure, once.

# make_race_repo <name> <main lock mode: fill|nofill> <main ref> <branch lock
#                ref|none> <extra file on the branch|none> [branch commit
#                author: bot (default)|human|amended — the bot as author,
#                a person as committer]
make_race_repo() {
    local name="$1" main_mode="$2" main_ref="$3" branch_ref="$4" extra="$5"
    local author="${6:-bot}" author_name author_email
    local committer_name committer_email
    if [[ "$author" == "human" ]]; then
        author_name="A Human"; author_email="human@example.com"
    else
        author_name="agents-md-sync[bot]"
        author_email="agents-md-sync[bot]@users.noreply.github.com"
    fi
    committer_name="$author_name"; committer_email="$author_email"
    if [[ "$author" == "amended" ]]; then
        committer_name="A Human"; committer_email="human@example.com"
    fi
    local bare="$SWEEP_BARE/bumporg_$name"
    local work="$TEST_DIR/work/race-$name"

    rm -rf "$bare" "$work"
    mkdir -p "$bare" "$work"
    git init --bare --initial-branch=main "$bare" >/dev/null 2>&1
    git init --initial-branch=main "$work" >/dev/null 2>&1
    cd "$work"
    git config commit.gpgsign false
    git remote add origin "$bare"
    echo "# $name" > README.md
    seed_bump_lock skills.lock "bumporg/agentskills" "$main_ref" "" "$main_mode"
    git add -A
    git commit -m "init" >/dev/null 2>&1
    git push origin HEAD:main >/dev/null 2>&1

    if [[ "$branch_ref" != "none" ]]; then
        git checkout -q -b skills-lock-bump/update
        seed_bump_lock skills.lock "bumporg/agentskills" "$branch_ref"
        [[ "$extra" != "none" ]] && echo "someone else's work" > "$extra"
        git add -A
        GIT_AUTHOR_NAME="$author_name" GIT_AUTHOR_EMAIL="$author_email" \
        GIT_COMMITTER_NAME="$committer_name" GIT_COMMITTER_EMAIL="$committer_email" \
            git commit -m "chore: re-pin skills.lock" >/dev/null 2>&1
        git push origin "HEAD:refs/heads/skills-lock-bump/update" >/dev/null 2>&1
        git checkout -q main
    fi
    cd "$REPO_ROOT"
}

setup_race_repos() {
    local branch="skills-lock-bump/update"
    local bot='"author":{"login":"agents-md-sync[bot]"}'
    local clean='"isDraft":false,"mergeable":"MERGEABLE","mergeStateStatus":"CLEAN","reviewDecision":"","statusCheckRollup":[]'
    local tip

    rm -rf "$SWEEP_BARE" "$SWEEP_PR_DIR"
    mkdir -p "$SWEEP_BARE" "$SWEEP_PR_DIR"

    # The registry, which every lock names; nothing is swept or proposed on it.
    make_race_repo agentskills fill "$BUMP_REF_CONTENT" none none

    # The #295 shape: a ready bump PR whose merge leaves the lock still stale
    # (its branch pins the OLD ref), so the propose pass wants a re-pin on the
    # very name the sweep just deleted.
    make_race_repo repo-merged-stale nofill "$BUMP_REF_OLD" "$BUMP_REF_OLD" none
    printf '[{"number":130,"headRefName":"%s",%s,%s}]\n' "$branch" "$bot" "$clean" \
        > "$SWEEP_PR_DIR/bumporg_repo-merged-stale.json"

    # An ordinary stale consumer with no branch: the propose pass opens a PR.
    make_race_repo repo-plain-stale fill "$BUMP_REF_OLD" none none

    # The #301 shape: the bot's PR closed unmerged, the branch left at its head.
    make_race_repo repo-stranded fill "$BUMP_REF_OLD" "$BUMP_REF_CONTENT" none
    tip=$(git -C "$SWEEP_BARE/bumporg_repo-stranded" rev-parse "refs/heads/$branch")
    printf '[{"number":131,"state":"CLOSED","headRefName":"%s","headRefOid":"%s",%s}]\n' \
        "$branch" "$tip" "$bot" > "$SWEEP_PR_DIR/bumporg_repo-stranded.json"

    # Same, but someone pushed after the close: the PR's head is not the tip.
    make_race_repo repo-stranded-moved fill "$BUMP_REF_OLD" "$BUMP_REF_CONTENT" none
    printf '[{"number":132,"state":"CLOSED","headRefName":"%s","headRefOid":"0123456789abcdef0123456789abcdef01234567",%s}]\n' \
        "$branch" "$bot" > "$SWEEP_PR_DIR/bumporg_repo-stranded-moved.json"

    # Same, but the branch carries a second file.
    make_race_repo repo-stranded-extra fill "$BUMP_REF_OLD" "$BUMP_REF_CONTENT" NOTES.md
    tip=$(git -C "$SWEEP_BARE/bumporg_repo-stranded-extra" rev-parse "refs/heads/$branch")
    printf '[{"number":133,"state":"CLOSED","headRefName":"%s","headRefOid":"%s",%s}]\n' \
        "$branch" "$tip" "$bot" > "$SWEEP_PR_DIR/bumporg_repo-stranded-extra.json"

    # Near misses for the delete-safety guards. Each is lock-only with a head
    # equal to the tip, so it differs from the stranded fixture in exactly ONE
    # respect and only that guard can refuse it.
    #
    # The PR was opened by a person, not by this bumper.
    make_race_repo repo-near-human-pr fill "$BUMP_REF_OLD" "$BUMP_REF_CONTENT" none
    tip=$(git -C "$SWEEP_BARE/bumporg_repo-near-human-pr" rev-parse "refs/heads/$branch")
    printf '[{"number":134,"state":"CLOSED","headRefName":"%s","headRefOid":"%s","author":{"login":"a-human"}}]\n' \
        "$branch" "$tip" > "$SWEEP_PR_DIR/bumporg_repo-near-human-pr.json"

    # A newer CLOSED bot PR, but an OLDER one is still OPEN (failing, so the
    # sweep leaves it): the branch is somebody's live work.
    make_race_repo repo-near-open-pr fill "$BUMP_REF_OLD" "$BUMP_REF_CONTENT" none
    tip=$(git -C "$SWEEP_BARE/bumporg_repo-near-open-pr" rev-parse "refs/heads/$branch")
    printf '[{"number":135,"state":"OPEN","headRefName":"%s","headRefOid":"%s",%s,"isDraft":false,"mergeable":"MERGEABLE","mergeStateStatus":"UNSTABLE","reviewDecision":"","statusCheckRollup":[{"name":"ci","status":"COMPLETED","conclusion":"FAILURE"}]},{"number":136,"state":"CLOSED","headRefName":"%s","headRefOid":"%s",%s}]\n' \
        "$branch" "$tip" "$bot" "$branch" "$tip" "$bot" > "$SWEEP_PR_DIR/bumporg_repo-near-open-pr.json"

    # The latest PR was MERGED at the tip, but no merge commit reads back to
    # show the merge on the default branch: whatever the branch still holds
    # is not provably landed (repo-squashed, below, is the case that is).
    make_race_repo repo-near-merged fill "$BUMP_REF_OLD" "$BUMP_REF_CONTENT" none
    tip=$(git -C "$SWEEP_BARE/bumporg_repo-near-merged" rev-parse "refs/heads/$branch")
    printf '[{"number":137,"state":"MERGED","headRefName":"%s","headRefOid":"%s",%s}]\n' \
        "$branch" "$tip" "$bot" > "$SWEEP_PR_DIR/bumporg_repo-near-merged.json"

    # Everything else matches the stranded shape, but the branch's commit was
    # authored by a person (pushed to the bot's PR before it closed).
    make_race_repo repo-near-human-commit fill "$BUMP_REF_OLD" "$BUMP_REF_CONTENT" none human
    tip=$(git -C "$SWEEP_BARE/bumporg_repo-near-human-commit" rev-parse "refs/heads/$branch")
    printf '[{"number":138,"state":"CLOSED","headRefName":"%s","headRefOid":"%s",%s}]\n' \
        "$branch" "$tip" "$bot" > "$SWEEP_PR_DIR/bumporg_repo-near-human-commit.json"
}

# The #263 fixtures: a bump branch with NO open pull request is settled by the
# sweep, every night, whether or not the bundle has moved — freed when it is
# provably this bumper's own lock-only re-pin, otherwise refused AND counted.
setup_no_pr_repos() {
    local branch="skills-lock-bump/update"
    local bot='"author":{"login":"agents-md-sync[bot]"}'
    local tip

    # Stranded like #301, but the consumer needs NO re-pin tonight: the
    # propose pass never reaches it, so only the sweep can free it.
    make_race_repo repo-stranded-current fill "$BUMP_REF_CONTENT" "$BUMP_REF_OLD" none
    tip=$(git -C "$SWEEP_BARE/bumporg_repo-stranded-current" rev-parse "refs/heads/$branch")
    printf '[{"number":140,"state":"CLOSED","headRefName":"%s","headRefOid":"%s",%s}]\n' \
        "$branch" "$tip" "$bot" > "$SWEEP_PR_DIR/bumporg_repo-stranded-current.json"

    # Stranded, and the DELETE is refused while the branch survives.
    make_race_repo repo-stranded-undeletable fill "$BUMP_REF_CONTENT" "$BUMP_REF_OLD" none
    tip=$(git -C "$SWEEP_BARE/bumporg_repo-stranded-undeletable" rev-parse "refs/heads/$branch")
    printf '[{"number":141,"state":"CLOSED","headRefName":"%s","headRefOid":"%s",%s}]\n' \
        "$branch" "$tip" "$bot" > "$SWEEP_PR_DIR/bumporg_repo-stranded-undeletable.json"

    # No pull request was ever opened on these (no MOCK_PR_DIR file at all).
    # The bumper's own lock-only commit: freed.
    make_race_repo repo-orphan fill "$BUMP_REF_CONTENT" "$BUMP_REF_OLD" none
    # A person's commit: refused, counted.
    make_race_repo repo-orphan-human fill "$BUMP_REF_CONTENT" "$BUMP_REF_OLD" none human
    # The bumper's commit, but a second file: refused, counted.
    make_race_repo repo-orphan-extra fill "$BUMP_REF_CONTENT" "$BUMP_REF_OLD" NOTES.md
    # The bot as author, a person as committer (an amended or rebased bot
    # commit): refused, counted.
    make_race_repo repo-orphan-amended fill "$BUMP_REF_CONTENT" "$BUMP_REF_OLD" none amended

    # The real fleet's shape: the name is reused, so the branch carries a
    # history of MERGED bump PRs at older heads, and none at this tip. The
    # bumper's own lock-only commit: freed.
    make_race_repo repo-orphan-history fill "$BUMP_REF_CONTENT" "$BUMP_REF_OLD" none
    printf '[{"number":150,"state":"MERGED","headRefName":"%s","headRefOid":"1111111111111111111111111111111111111111",%s},{"number":151,"state":"MERGED","headRefName":"%s","headRefOid":"2222222222222222222222222222222222222222",%s}]\n' \
        "$branch" "$bot" "$branch" "$bot" > "$SWEEP_PR_DIR/bumporg_repo-orphan-history.json"
    # Same history, but a person's commit: refused, counted.
    make_race_repo repo-orphan-history-human fill "$BUMP_REF_CONTENT" "$BUMP_REF_OLD" none human
    printf '[{"number":152,"state":"MERGED","headRefName":"%s","headRefOid":"3333333333333333333333333333333333333333",%s}]\n' \
        "$branch" "$bot" > "$SWEEP_PR_DIR/bumporg_repo-orphan-history-human.json"

    # No branch, but the question cannot be asked: counted, never read as "no
    # branch".
    make_race_repo repo-refs-blind fill "$BUMP_REF_CONTENT" none none

    # ── Follow-ups to #269's review.
    #
    # The listing must be COMPLETE. gh returns the newest 30 by default, and
    # what it drops is the oldest: here a person's PR, closed unmerged AT the
    # tip, sits behind 31 merged bump PRs at older heads. Read whole, a PR was
    # opened at this tip and it was not the bumper's: refused. Truncated, the
    # branch reads as never proposed and is deleted.
    make_race_repo repo-orphan-long-history fill "$BUMP_REF_CONTENT" "$BUMP_REF_OLD" none
    tip=$(git -C "$SWEEP_BARE/bumporg_repo-orphan-long-history" rev-parse "refs/heads/$branch")
    jq -n -c --arg b "$branch" --arg t "$tip" '
        [{number: 160, state: "CLOSED", headRefName: $b, headRefOid: $t, author: {login: "a-human"}}]
        + [range(161; 192) | {number: ., state: "MERGED", headRefName: $b,
              headRefOid: ("1" * 40), author: {login: "agents-md-sync[bot]"}}]' \
        > "$SWEEP_PR_DIR/bumporg_repo-orphan-long-history.json"
    # A listing as long as the bumper's own limit may be cut short and is
    # refused, though every PR in it is a merged bot PR at an older head.
    make_race_repo repo-orphan-full-listing fill "$BUMP_REF_CONTENT" "$BUMP_REF_OLD" none
    jq -n -c --arg b "$branch" '
        [range(1; 1001) | {number: ., state: "MERGED", headRefName: $b,
              headRefOid: ("2" * 40), author: {login: "agents-md-sync[bot]"}}]' \
        > "$SWEEP_PR_DIR/bumporg_repo-orphan-full-listing.json"

    # The branch moves after it is read: a person pushes between the tip read
    # and the shape check (matching-refs), or between the checks and the
    # delete (compare). Both are otherwise freed orphans; both must survive,
    # refused and counted.
    make_race_repo repo-orphan-moved-early fill "$BUMP_REF_CONTENT" "$BUMP_REF_OLD" none
    make_race_repo repo-orphan-moved-late fill "$BUMP_REF_CONTENT" "$BUMP_REF_OLD" none

    # A bot PR MERGED at the tip on a squash-merge repo: the default branch
    # got a new commit carrying the branch's lock, not the branch's commit, so
    # branch_adds_nothing_to_base says no. Its merge commit is on main: freed,
    # not a failure.
    make_squashed_repo repo-squashed on-main bot 170
    # Same, but the PR's merge commit is not on the default branch: refused.
    make_squashed_repo repo-squashed-off-main off-main bot 171
    # Same, but a person opened the merged PR: refused.
    make_squashed_repo repo-squashed-human-pr on-main human 172

    # The branch is there, but matching-refs names it with a sha that does
    # not parse: on the first read (garbled), or only on the re-read right
    # before the delete (garbled-late, after the compare). Both are otherwise
    # freed orphans; read as absent, the late one logged "Deleted it" over a
    # branch nothing deleted. Both must be refused and counted.
    make_race_repo repo-orphan-garbled fill "$BUMP_REF_CONTENT" "$BUMP_REF_OLD" none
    make_race_repo repo-orphan-garbled-late fill "$BUMP_REF_CONTENT" "$BUMP_REF_OLD" none
}

# make_squashed_repo <name> <merge commit: on-main|off-main> <PR author:
#                    bot|human> <PR number> — a bump branch whose PR was
# squash-merged at its tip and never deleted. The squash commit (the
# branch's lock, committed afresh) lands on main for `on-main`, or on an
# unrelated branch for `off-main`, and the PR fixture names it as the merge
# commit.
make_squashed_repo() {
    local name="$1" where="$2" who="$3" number="$4"
    local branch="skills-lock-bump/update" bare tip squash work login
    make_race_repo "$name" fill "$BUMP_REF_OLD" "$BUMP_REF_CONTENT" none
    bare="$SWEEP_BARE/bumporg_$name"
    work="$TEST_DIR/work/race-$name"
    tip=$(git -C "$bare" rev-parse "refs/heads/$branch")
    (
        cd "$work"
        [[ "$where" == "off-main" ]] && git checkout -q -b elsewhere
        git show "$tip:skills.lock" > skills.lock
        git add skills.lock
        git -c user.name="A Maintainer" -c user.email="maintainer@example.com" \
            commit -q -m "chore: re-pin skills.lock (#$number)"
        if [[ "$where" == "off-main" ]]; then
            git push -q origin HEAD:refs/heads/elsewhere
        else
            git push -q origin HEAD:main
        fi
    ) >/dev/null 2>&1
    squash=$(git -C "$work" rev-parse HEAD)
    login="agents-md-sync[bot]"
    [[ "$who" == "human" ]] && login="a-human"
    printf '[{"number":%s,"state":"MERGED","headRefName":"%s","headRefOid":"%s","mergeCommit":{"oid":"%s"},"author":{"login":"%s"}}]\n' \
        "$number" "$branch" "$tip" "$squash" "$login" > "$SWEEP_PR_DIR/bumporg_$name.json"
}

# The near-miss fixtures, named once for the setup and the assertions to share.
NEAR_REPOS="repo-near-human-pr repo-near-open-pr repo-near-merged repo-near-human-commit"

# Everything above drives mock repos through the scripts. These five read the
# REAL files in this checkout, because nothing else does: this repo is dropped
# from both `sync.sh` and `drift-report.sh` (`grep -v "/${SELF_REPO}$"`), so
# neither the delivery that repairs a consumer nor the report that flags one
# can see anything here. Where the fleet has two mechanisms watching it, this
# repo has the suite.

# Reads a YAML document with the same real parser scripts/check-cron-coverage.js
# uses, printing one line per array element. Never a grep: a line scan matches
# its needle wherever the bytes happen to sit — inside a comment, under a
# different key, in a block the file no longer uses — and so reads clean on
# exactly the structure it cannot see. A missing parser FAILS rather than
# skips; these files have no other check. CI installs it with `npm ci`.
yaml_field() {   # <file> <dotted-path>
    if [[ ! -d "$REPO_ROOT/node_modules/yaml" ]]; then
        echo "node_modules/yaml is missing — run \`npm ci\` first" >&2
        return 1
    fi
    node -e '
const fs = require("node:fs");
const YAML = require(process.argv[1] + "/node_modules/yaml");
const file = process.argv[2];
const path = process.argv[3];
let cursor = YAML.parse(fs.readFileSync(file, "utf8"));
for (const key of path.split(".")) {
  const isObj = cursor && typeof cursor === "object";
  // `on:` parses to the string key "on" under YAML 1.2 core (what `yaml`
  // uses) and folds to boolean true under 1.1. Accept both, exactly as
  // check-cron-coverage.js does, so a trigger block can never be missed
  // because of spec version.
  const actual = isObj && !(key in cursor) && key === "on" && "true" in cursor
    ? "true" : key;
  if (!isObj || !(actual in cursor)) {
    console.error(`${file} has no ${path}`);
    process.exit(1);
  }
  cursor = cursor[actual];
}
if (process.argv[4] === "--nonempty-array" && (!Array.isArray(cursor) || cursor.length === 0)) {
  console.error(`${file} ${path} must be a nonempty list`);
  process.exit(1);
}
for (const v of (Array.isArray(cursor) ? cursor : [cursor])) console.log(String(v));
' "$REPO_ROOT" "$1" "$2" "${3:-}"
}


# workflow_steps <file> [job] — one line per job step: "<uses> <repository>
# <fetch-depth>", with "-" for a field the step does not set. The same real
# parser yaml_field uses, for the same reason: `uses:` inside a comment, or
# under a key the file no longer reads, is bytes a grep matches and a parser
# does not.
#
# [job] is OPTIONAL and scopes the output to one job's own steps (plus that
# job's own `uses:`, if it has one) — omit it to walk every job, as the
# multi-job callers that predate this parameter still do. S2: a caller
# asserting something about ONE job (ci.yml's `test` job's first checkout,
# say) MUST pass it — a multi-job file otherwise concatenates every job's
# steps in `jobs:` object-key order, and an `awk '... {print; exit}'` over
# that silently reads whichever job the YAML parser happens to visit first,
# not necessarily the one the assertion is actually about.
workflow_steps() {
    if [[ ! -d "$REPO_ROOT/node_modules/yaml" ]]; then
        echo "node_modules/yaml is missing — run \`npm ci\` first" >&2
        return 1
    fi
    node -e '
const fs = require("node:fs");
const YAML = require(process.argv[1] + "/node_modules/yaml");
const doc = YAML.parse(fs.readFileSync(process.argv[2], "utf8"));
const onlyJob = process.argv[3];
const jobs = onlyJob ? { [onlyJob]: (doc && doc.jobs && doc.jobs[onlyJob]) || null } : ((doc && doc.jobs) || {});
for (const spec of Object.values(jobs)) {
  // A job-level `uses:` is a reusable-workflow call, pinned by the same rule.
  if (spec && typeof spec.uses === "string") console.log([spec.uses, "-", "-"].join(" "));
  for (const step of (spec && spec.steps) || []) {
    const w = step.with || {};
    console.log([step.uses || "-", w.repository || "-",
                 w["fetch-depth"] === undefined ? "-" : String(w["fetch-depth"])].join(" "));
  }
}
' "$REPO_ROOT" "$1" "${2:-}"
}

# lock_entries <workflow path> — the action refs .github/workflows/actions.lock
# lists for that workflow, one per line, as the lockfile spells them (owner and
# repo lowercased). Parsed with the same real parser as workflow_steps.
lock_entries() {
    if [[ ! -d "$REPO_ROOT/node_modules/yaml" ]]; then
        echo "node_modules/yaml is missing — run \`npm ci\` first" >&2
        return 1
    fi
    node -e '
const fs = require("node:fs");
const YAML = require(process.argv[1] + "/node_modules/yaml");
const lock = YAML.parse(fs.readFileSync(process.argv[1] + "/.github/workflows/actions.lock", "utf8"));
const list = lock && lock.workflows && lock.workflows[process.argv[2]];
if (!Array.isArray(list)) process.exit(1);
for (const ref of list) console.log(ref);
' "$REPO_ROOT" "$1"
}

# workflow_step_by_run <file> <needle> [job] — facts about the FIRST job step
# whose `run:` body contains <needle>, one per line:
#
#   found
#   if <expression>        the step's `if:`, or "-" when it sets none
#   env <NAME>             one per key in the step's `env:`
#   interpolates           emitted only if the run body contains a `${{ }}`
#
# Parsed with the same real parser as its siblings, and here the distinction is
# not theoretical: the first version of test_hook_pin_workflow_wiring grepped
# the workflow for `if: success() || failure()` and PASSED with that key
# deleted, because the comment three lines above it quotes the string verbatim.
# A grep cannot tell a key from prose about the key. This can.
#
# [job] is OPTIONAL and scopes the search to one job's own steps — omit it to
# walk every job, as the single-job callers that predate this parameter still
# do. S5 (the S2 defect surviving in its sibling helper): an UNSCOPED search
# concatenates every job's steps in `jobs:` object-key order and returns the
# FIRST match across all of them, so a `prep` job ahead of the job actually
# under test, carrying its own correctly-gated copy of the same `run:` needle,
# reports that decoy step's facts and never reaches the real (possibly
# ungated) step in the job the caller meant to check. A caller asserting
# something about ONE job's step MUST pass it, exactly as workflow_steps'
# own S2 fix requires.
workflow_step_by_run() {
    if [[ ! -d "$REPO_ROOT/node_modules/yaml" ]]; then
        echo "node_modules/yaml is missing — run \`npm ci\` first" >&2
        return 1
    fi
    node -e '
const fs = require("node:fs");
const YAML = require(process.argv[1] + "/node_modules/yaml");
const doc = YAML.parse(fs.readFileSync(process.argv[2], "utf8"));
const needle = process.argv[3];
const onlyJob = process.argv[4];
const jobs = onlyJob ? { [onlyJob]: (doc && doc.jobs && doc.jobs[onlyJob]) || null } : ((doc && doc.jobs) || {});
for (const spec of Object.values(jobs)) {
  for (const step of (spec && spec.steps) || []) {
    if (typeof step.run !== "string" || !step.run.includes(needle)) continue;
    console.log("found");
    console.log("if " + (step.if === undefined ? "-" : String(step.if)));
    for (const key of Object.keys(step.env || {})) console.log("env " + key);
    if (/\$\{\{/.test(step.run)) console.log("interpolates");
    process.exit(0);
  }
}
' "$REPO_ROOT" "$1" "$2" "${3:-}"
}

# workflow_step_names <file> <job> — every step's `name:` in <job>, in
# document order, one per line (an unnamed step emits "-"). Structural (the
# yaml package's own array), so order reflects the real steps array — never a
# text scan of the file, which a comment merely mentioning a step name could
# fool.
workflow_step_names() {
    if [[ ! -d "$REPO_ROOT/node_modules/yaml" ]]; then
        echo "node_modules/yaml is missing — run \`npm ci\` first" >&2
        return 1
    fi
    node -e '
const fs = require("node:fs");
const YAML = require(process.argv[1] + "/node_modules/yaml");
const doc = YAML.parse(fs.readFileSync(process.argv[2], "utf8"));
const job = (doc && doc.jobs && doc.jobs[process.argv[3]]) || {};
for (const step of job.steps || []) {
  console.log(step.name || "-");
}
' "$REPO_ROOT" "$1" "$2"
}

# workflow_shape <file> — a fact per line about a workflow's TRIGGERS, its
# JOBS, and every place a `concurrency:` key appears:
#
#   trigger <name>            one per top-level key under `on:`
#   job <name>                one per key under `jobs:`
#   concurrency workflow      the workflow-level key, if it is there at all
#   concurrency job:<name>    a job-level one, if it is there at all
#
# The same real parser workflow_steps uses, and here the reason is sharper than
# usual: the thing being asserted is an ABSENCE. A line scanner that "finds no
# concurrency" cannot tell a file that has none from a file it mis-read — a
# `concurrency:` under a key the parser folds differently, or one it never
# reached because `jobs:` moved. So the trigger and job lines are emitted
# whether or not anything is wrong, which is what lets a caller distinguish
# "examined this file and found no concurrency" from "examined nothing".
workflow_shape() {
    if [[ ! -d "$REPO_ROOT/node_modules/yaml" ]]; then
        echo "node_modules/yaml is missing — run \`npm ci\` first" >&2
        return 1
    fi
    node -e '
const fs = require("node:fs");
const YAML = require(process.argv[1] + "/node_modules/yaml");
const doc = YAML.parse(fs.readFileSync(process.argv[2], "utf8"));
if (!doc || typeof doc !== "object") {
  console.error(process.argv[2] + " does not parse to a mapping");
  process.exit(1);
}
// `on:` is the string key "on" under YAML 1.2 core (what `yaml` uses) and
// folds to boolean true under 1.1. Accept both, exactly as yaml_field and
// check-cron-coverage.js do, so a trigger block is never missed over a spec
// version. `on: push` and `on: [push, pull_request]` are legal too, and both
// enumerate here rather than reporting nothing.
const on = "on" in doc ? doc.on : doc[true];
if (typeof on === "string") console.log("trigger " + on);
else for (const name of (Array.isArray(on) ? on : Object.keys(on || {}))) {
  console.log("trigger " + String(name));
}
// The branch filter of the push trigger, as a sorted comma list, so a test can
// assert it exactly; "-" when the trigger has no `branches:` key at all.
if (on && typeof on === "object" && !Array.isArray(on) && "push" in on) {
  const push = on.push;
  const b = push && typeof push === "object" ? push.branches : undefined;
  console.log("push_branches " + (Array.isArray(b) ? b.slice().sort().join(",") : "-"));
}
if ("concurrency" in doc) console.log("concurrency workflow");
for (const [name, spec] of Object.entries((doc && doc.jobs) || {})) {
  console.log("job " + name);
  if (spec && typeof spec === "object" && "concurrency" in spec) {
    console.log("concurrency job:" + name);
  }
}
' "$REPO_ROOT" "$1"
}

# ── Test: check-guidance-touch.js (_agent-guidance#120) ────────────────────

# yq_install_facts — one fact per line about how this repo's workflows fetch a
# third-party binary, read with the same real parser the helpers above use.
#
# A line scan cannot do this job, and this very change set is the proof: ci.yml
# now carries the literal string `releases/latest` inside a COMMENT that
# explains the ref it stopped using. A grep flags that comment, and it would
# equally miss a mutable ref reached through a YAML anchor or a folded scalar —
# matching bytes it can see, blind to structure it cannot. Every fact below is
# therefore read off PARSED `run:` bodies and step `env:` mappings, by which
# point comments do not exist.
#
#   workflow <file>              one per workflow parsed          (vacuity guard)
#   fetch    <file> <step>       a run: body fetching the yq release asset
#   mutable  <file> <step>       a run: body naming a MUTABLE release ref
#   unverified <file> <step>     a fetch with no sha256 check in the same body
#   step     <file> <digest>     sha256 over the whole install step, for skew
#   version  <file> <value>      its YQ_VERSION
#   digest   <file> <value>      its YQ_SHA256
yq_install_facts() {
    if [[ ! -d "$REPO_ROOT/node_modules/yaml" ]]; then
        echo "node_modules/yaml is missing — run \`npm ci\` first" >&2
        return 1
    fi
    node -e '
const fs = require("node:fs");
const path = require("node:path");
const crypto = require("node:crypto");
const YAML = require(process.argv[1] + "/node_modules/yaml");
const dir = path.join(process.argv[1], ".github", "workflows");
for (const file of fs.readdirSync(dir).filter((f) => /\.ya?ml$/.test(f)).sort()) {
  const doc = YAML.parse(fs.readFileSync(path.join(dir, file), "utf8"));
  if (!doc || typeof doc !== "object") {
    console.error(file + " does not parse to a mapping");
    process.exit(1);
  }
  console.log("workflow " + file);
  for (const spec of Object.values(doc.jobs || {})) {
    for (const step of (spec && spec.steps) || []) {
      if (!step || typeof step.run !== "string") continue;
      const name = String(step.name || "(unnamed)").replace(/\s+/g, "_");
      const body = step.run;
      // Mutable by construction: whatever the tag points at TODAY.
      if (body.includes("/releases/latest")) console.log("mutable " + file + " " + name);
      // Match the ASSET, not the path shape: a step that regressed to a
      // mutable ref must still COUNT as an install step, or restoring one
      // trips the vacuity guard ("3 steps, expected 4") instead of the
      // mutable assertion, and the failure names a deleted step rather than
      // the ref that came back. Caught by the negative control, not by
      // review.
      if (!body.includes("yq_linux_amd64")) continue;
      console.log("fetch " + file + " " + name);
      if (!body.includes("sha256sum -c")) console.log("unverified " + file + " " + name);
      const env = step.env || {};
      // Hash the whole step, env included: two copies that differ in ANY of
      // name, env or body are a skew this test exists to catch.
      const canonical = JSON.stringify([step.name || null, env, body]);
      console.log("step " + file + " " + crypto.createHash("sha256").update(canonical).digest("hex"));
      console.log("version " + file + " " + String(env.YQ_VERSION));
      console.log("digest " + file + " " + String(env.YQ_SHA256));
    }
  }
}
' "$REPO_ROOT"
}

# ── Test 9: bump-hook-pin.sh ──────────────────────────────────────────────
#
# The other pin. bump-consumer-locks.sh moves every consumer's `skills.lock`;
# this one moves the hook that READS that lock, which until ADR 0010 moved only
# when somebody hand-edited repos.yml. Four properties carry the lane, and each
# has a fixture rather than a flag:
#
#   * ANTI-CHURN, keyed on the hook's DIGEST and not on the registry's HEAD.
#     `hook_pin_advance_registry` moves the registry forward WITHOUT touching
#     the hook — the ordinary case, since the registry moves for skills, docs
#     and ADRs. A re-pinner keyed on "is `ref` the newest commit" opens a pull
#     request here every night forever, which is the failure the lock lane's
#     `repo-current` fixture exists to prevent one lane over.
#   * THE PIN AND THE SELF-HOSTED COPY MOVE TOGETHER. This repo cannot receive
#     the hook it publishes the pin for ($SELF_REPO, ADR 0004 fact 5), so it
#     carries its own copy and test 7b requires that copy to hash to
#     `skills_bootstrap.sha256`. A bump that moved the pin alone would open a
#     pull request that fails its own repo's CI, every time it had anything to
#     say. The assertion is on both files in one commit.
#   * THE WRITE IS SURGICAL. repos.yml is ~90% comment by line count and every
#     comment is prose an ADR points at, so the bump must change two scalar
#     lines and nothing else. Asserted by counting comment lines across the
#     write, not by eyeballing a diff.
#   * IT REFUSES A HOOK IT CANNOT VOUCH FOR. A pin records where the hook is
#     and what it hashes to, and is equally happy recording a file that dies at
#     line 1 — delivery would then hand every allowlisted repo a hook that
#     fails in every session, with a correct digest, so sync.sh's own integrity
#     check passes it straight through.
#
# Deterministic and offline like the rest of the suite: a local registry repo,
# a local bare repo, the shared mock `gh`, no network, no sleeps, no
# wall-clock.

HOOK_PIN_DIR="$TEST_DIR/hookpin"
HOOK_PIN_PR_LOG="$TEST_DIR/hook-pin-pr.log"
HOOK_PIN_BODY_DIR="$TEST_DIR/hook-pin-bodies"
HOOK_PIN_EXIT=0
# Created empty so every later `wc -l`/`grep` on it is total rather than an
# abort under `set -euo pipefail` — the same harness lesson the lock lane's
# BUMP_PR_LOG carries.
: > "$HOOK_PIN_PR_LOG"

# A hook whose bytes vary by marker and which really does parse as bash, so
# `bash -n` passing is a fact about the fixture rather than an accident.
hook_pin_hook_text() {   # <marker>
    printf '#!/usr/bin/env bash\nset -euo pipefail\n# skills-bootstrap fixture: %s\necho "{}"\n' "$1"
}

hook_pin_commit_hook() {   # <marker> <commit subject>
    local reg="$HOOK_PIN_DIR/registry"
    hook_pin_hook_text "$1" > "$reg/.claude/hooks/skills-bootstrap.sh"
    chmod +x "$reg/.claude/hooks/skills-bootstrap.sh"
    git -C "$reg" add -A
    git -C "$reg" commit -q -m "$2"
}

# Move the registry forward WITHOUT touching the hook. This is what the
# registry does most days, and the fixture that makes anti-churn testable.
hook_pin_advance_registry() {   # <subject>
    local reg="$HOOK_PIN_DIR/registry"
    echo "$1" >> "$reg/CHANGELOG.md"
    git -C "$reg" add -A
    git -C "$reg" commit -q -m "$1"
}

hook_pin_registry_head() { git -C "$HOOK_PIN_DIR/registry" rev-parse HEAD; }

# The guidance repo as it stands on its default branch: a heavily commented
# repos.yml pinning the OLD hook, plus the self-hosted copy of that same hook.
hook_pin_seed_target() {   # <pinned ref> <pinned sha256> <hook marker>
    local work="$HOOK_PIN_DIR/work" bare="$HOOK_PIN_DIR/bare/pinorg_guidance"
    rm -rf "$work" "$bare"
    git init --bare --initial-branch=main "$bare" >/dev/null 2>&1
    git init --initial-branch=main "$work" >/dev/null 2>&1
    git -C "$work" config commit.gpgsign false
    git -C "$work" remote add origin "$bare"
    mkdir -p "$work/.claude/hooks"
    hook_pin_hook_text "$3" > "$work/.claude/hooks/skills-bootstrap.sh"
    chmod +x "$work/.claude/hooks/skills-bootstrap.sh"
    # Comment lines on BOTH sides of the two scalars that move, and a block
    # after this one, so a write that re-serialises the document instead of
    # patching two lines cannot pass the comment-count assertion by luck.
    cat > "$work/repos.yml" <<YAML
# ── fixture repos.yml ──────────────────────────────────────────────────────
# A comment above the block.
exclude: []
default_sections: []

# ── skills-bootstrap hook delivery ─────────────────────────────────────────
#
# A long explanatory comment that must survive the write untouched.
skills_bootstrap:
  # a comment between the key and the registry
  registry: pinorg/agentskills
  path: .claude/hooks/skills-bootstrap.sh
  ref: $1
  # a comment between ref and sha256
  sha256: $2
  repos:
    - repo-adopted

# A trailing block, after the one that moves.
cron_coverage:
  fleet: [repo-adopted]
  out_of_scope: []
YAML
    git -C "$work" add -A
    git -C "$work" commit -q -m "seed"
    git -C "$work" push -q origin main
}

run_hook_pin() {   # <output file> [script args...]
    local out="$1"; shift
    HOOK_PIN_EXIT=0
    MOCK_BARE_DIR="$HOOK_PIN_DIR/bare" \
    MOCK_PR_LOG="$HOOK_PIN_PR_LOG" \
    MOCK_PR_BODY_DIR="$HOOK_PIN_BODY_DIR" \
    MOCK_PR_DIR="${HOOK_PIN_PR_DIR_FOR_RUN:-}" \
    MOCK_PR_LIST_FAILS="${HOOK_PIN_PR_LIST_FAILS_FOR_RUN:-}" \
    MOCK_PR_LIST_STDERR_NOTICE="${HOOK_PIN_PR_LIST_NOTICE_FOR_RUN:-}" \
    REPOS_YML="$HOOK_PIN_DIR/work/repos.yml" \
    BUMP_CHECKOUTS="pinorg/agentskills=$HOOK_PIN_DIR/registry" \
    HOOK_PIN_REPO="pinorg/guidance" \
    PATH="${HOOK_PIN_PATH_PREFIX_FOR_RUN:+$HOOK_PIN_PATH_PREFIX_FOR_RUN:}$TEST_DIR/bin:$PATH" \
    "$REPO_ROOT/scripts/bump-hook-pin.sh" "$@" > "$out" 2>&1 || HOOK_PIN_EXIT=$?
}

hook_pin_branch_sha() {
    git -C "$HOOK_PIN_DIR/bare/pinorg_guidance" rev-parse --verify -q \
        "refs/heads/hook-pin-bump/update" 2>/dev/null || true
}

# hook_pin_occupied_branch_remedy — the remedy bump-hook-pin.sh prints when it
# refuses a branch occupied by some other pin, READ OUT OF THE SCRIPT rather
# than re-typed here, the way scoped_flag_pair() and self_named_log_line_text()
# already do for the bump library's sentences.
#
# The needle it replaces was the literal "Delete that branch". That wording was
# reworded to "Free the name (delete that branch, or merge what is on it)", and
# because `grep -qF` is case-sensitive the capital D could no longer match
# anything the script prints — so the assertion below passed unconditionally,
# in the scenario it forbids as much as in the one it permits. A re-typed
# needle guarding a sentence is a guard that survives its own subject; anchored
# on the refusal it belongs to, a rewording moves the claim and the guard
# together, and a reworded ANCHOR yields the empty string, which the caller
# turns into a loud failure rather than a silent pass.
hook_pin_occupied_branch_remedy() {
    local anchor="refusing to force-push over it." line remedy
    line=$(grep -m1 -F -- "$anchor" "$REPO_ROOT/scripts/bump-hook-pin.sh") || return 0
    remedy=${line#*"$anchor"}   # everything the refusal says after the refusal
    remedy=${remedy%\"}         # ... minus the closing quote of the shell word
    remedy=${remedy# }          # ... and the space that joined the two sentences
    printf '%s' "$remedy"
}

hook_pin_file_at() {   # <ref> <path>
    git -C "$HOOK_PIN_DIR/bare/pinorg_guidance" show "$1:$2" 2>/dev/null || true
}

assert_no_hook_pin_branch() {   # <label>
    if [[ -z "$(hook_pin_branch_sha)" ]]; then pass "$1"; else fail "$1 — a hook-pin branch was pushed"; fi
}

# ── Test 9a: the registry moved but the hook did not ─────────────────────

# ── Test 9b: --dry-run decides and writes nothing ────────────────────────

# ── Test 9c: the real bump — both files, and only those two lines ────────

# ── Test 9d: it does not propose the same bump twice ─────────────────────
#
# Without this the script goes red every night a pin PR waits for review: the
# anti-churn test compares against the DEFAULT branch, which an open PR has not
# changed, so a second run rebuilds the same commit with a later timestamp and
# pushes a non-fast-forward onto its own branch.

# ── Test 9e: it refuses a hook it cannot vouch for ───────────────────────

# ── Test 9f: the workflow really runs it ─────────────────────────────────
#
# The script above can be perfect and deliver nothing if no workflow calls it —
# which is precisely the failure ADR 0010 exists to close, one level up. This
# asserts the wiring rather than trusting it.

# usable_rm_in <dir> — give <dir>, a folder a test uses as its whole PATH, an rm
# that works. Claude Code puts its own `rm` first on PATH, a check that then runs
# the next rm on PATH. Linked alone into <dir> it finds no next one and prints
# "rm: command not found". So <dir>/rm calls rm on the PATH this suite started
# with, which keeps that check in force. The rename replaces a link already at
# <dir>/rm instead of writing through it.
usable_rm_in() {
    printf '#!/bin/sh\nPATH=%q\nexport PATH\nexec rm "$@"\n' "$PATH" > "$1/.rm.new"
    chmod +x "$1/.rm.new"
    mv -f "$1/.rm.new" "$1/rm"
}

# ── Test 10: a yq that cannot answer stops every script that reads repos.yml
#
# `yq ... 2>/dev/null || true` collapsed three answers into one: the key is
# legitimately absent, repos.yml will not parse, and yq is not there at all.
# Only the first is normal, and the other two arrived as an EMPTY LIST, exit 0,
# and not one line in the log. An empty exclusion list is not an inert one —
# sync.sh's filter matches nothing, and the run clones a repo repos.yml
# EXCLUDES and pushes the managed AGENTS.md straight to its default branch,
# which is the contamination that exclusion exists to prevent.
#
# Two flavours, because the second is what actually happened. mikefarah's Go yq
# is what this repo's workflows install version-pinned; kislyuk's Python
# jq-wrapper is what Debian ships under the same name, and it forwards
# `-o=json` to jq and dies with "jq: Unknown option -o=json" — a message that
# blames repos.yml for a tool problem, and the message the nightly hook-pin
# bump died with. So the stub below is not a generic "broken command": it is
# that flavour, answering `--version` perfectly happily, which is exactly why a
# version probe would not have caught it.
#
# The ABSENT case gets a symlink farm rather than a shell trick because
# `command -v` searches PATH and there is no way to shadow a name into
# non-existence. The farm holds only the handful of tools each script uses
# BEFORE its preflight, which is all it needs: the run is supposed to stop
# there, and a farm that let it get further would be testing something else.
setup_yq_stub_dirs() {
    # The wrong flavour.
    mkdir -p "$TEST_DIR/bin-yq-python"
    cat > "$TEST_DIR/bin-yq-python/yq" <<'STUB'
#!/bin/sh
# Stands in for kislyuk's python-yq: a real program, correctly installed,
# answering --version without complaint, that does not understand the one flag
# this repo's repos.yml reads depend on.
case "${1:-}" in
    --version) echo "yq 3.4.3"; exit 0 ;;
esac
for arg in "$@"; do
    case "$arg" in
        -o=json)
            echo "jq: Unknown option -o=json" >&2
            echo "Use jq --help for help with command-line options," >&2
            exit 1
            ;;
    esac
done
exit 0
STUB
    chmod +x "$TEST_DIR/bin-yq-python/yq"

    # No yq at all. Only what runs before the preflight, resolved from the live
    # PATH rather than hardcoded to /usr/bin, so this works on any runner.
    mkdir -p "$TEST_DIR/bin-noyq"
    local tool resolved
    for tool in sh bash env basename dirname git mktemp python3 sed date cat \
                grep head cut tr sort wc rm mkdir cp ls sha256sum base64 jq diff; do
        resolved=$(command -v "$tool" 2>/dev/null) || continue
        ln -sf "$resolved" "$TEST_DIR/bin-noyq/$tool"
    done
    usable_rm_in "$TEST_DIR/bin-noyq"
}

# ── A yq that WORKS and still writes to stderr ────────────────────────────
#
# The third flavour, and the one the two above cannot stand in for: both of
# them exist to be REFUSED, and every assertion about them is about a run that
# stopped. This one answers correctly, exits 0, and writes one line to stderr
# while doing it — which is the condition under which folding the two streams
# together corrupts a value nobody ever looks at twice.
#
# It is not a hypothetical. The mikefarah yq this repo pins does exactly this:
# measured on this box with v4.44.3,
# `printf 'sections:\n  - python\n' | yq -j -r '.sections // [] | .[]'`
# writes `python` to stdout, `Flag --tojson has been deprecated, please use
# -o=json instead` to stderr, and exits 0. That line is what the stub prints,
# verbatim — on EVERY call rather than only on the ones that pass `-j`, because
# what is being tested is each capture site's handling of a noisy success and
# not yq's own flag parsing.
#
# It delegates to the real yq rather than faking an answer, and the real yq is
# resolved ONCE here and baked in as an absolute path: resolved from inside the
# stub it would find itself, because this directory goes on the front of PATH.
setup_noisy_yq_dir() {
    local real
    real=$(command -v yq) || return 1
    mkdir -p "$TEST_DIR/bin-yq-noisy"
    cat > "$TEST_DIR/bin-yq-noisy/yq" <<STUB
#!/bin/sh
# A correct yq that is not a silent one. See setup_noisy_yq_dir.
echo "Flag --tojson has been deprecated, please use -o=json instead" >&2
exec "$real" "\$@"
STUB
    chmod +x "$TEST_DIR/bin-yq-noisy/yq"
}

# ── A python3 that WORKS and still writes to stderr ───────────────────────
#
# The same third flavour as setup_noisy_yq_dir, for the other producer the
# bumper captures from. Three of its captures are fed by a LOCAL `python3 -c`
# rather than by gh — the lock-plan reader, the merge-gate verdict and the
# shrink check — and python writes to stderr while exiting 0 whenever the
# INHERITED environment asks it to. Measured on this box, `PYTHONVERBOSE=1
# python3 -c pass` exits 0 having written several hundred lines to stderr;
# `PYTHONWARNINGS=always` is the same shape with fewer lines.
#
# A wrapper is used rather than setting PYTHONVERBOSE for the run because the
# real variable would also flood the stub generator's own captures with
# hundreds of lines and turn a targeted test into a test of everything at once.
# One line, on every call, is the same hazard at a size the log can show.
setup_noisy_python_dir() {
    local real
    real=$(command -v python3) || return 1
    mkdir -p "$TEST_DIR/bin-py-noisy"
    cat > "$TEST_DIR/bin-py-noisy/python3" <<STUB
#!/bin/sh
# A correct python3 that is not a silent one. See setup_noisy_python_dir.
echo "sys:1: DeprecationWarning: an inherited-environment diagnostic" >&2
exec "$real" "\$@"
STUB
    chmod +x "$TEST_DIR/bin-py-noisy/python3"
}

# ── Test 11: the Dependabot sweep's listing failure is not an empty sweep ──
#
# Extracted from the workflow and RUN, rather than asserted about as text. The
# step is 300 lines of ordinary bash with no `${{ }}` in it (checked below, so
# this stays true if someone adds one), which makes executing it the honest
# test: what is under test is control flow — that a failed `gh pr list` reaches
# `exit 1` instead of falling into the branch that prints "No open Dependabot
# PRs — nothing to sweep" and exits 0.
#
# That branch is why this matters more here than the shape usually does. This
# sweep is the only path that lands a Dependabot PR unattended on this repo,
# and the scheduled-run-health audit scans only for failure / startup_failure /
# timed_out — so an exit-0 sweep is invisible to the one alarm watching these
# crons. A listing failing for weeks would stall the whole dependency pipeline
# with no signal at all.
workflow_run_body() {   # <file> <needle> — the first job step's `run:` body
    if [[ ! -d "$REPO_ROOT/node_modules/yaml" ]]; then
        echo "node_modules/yaml is missing — run \`npm ci\` first" >&2
        return 1
    fi
    node -e '
const fs = require("node:fs");
const YAML = require(process.argv[1] + "/node_modules/yaml");
const doc = YAML.parse(fs.readFileSync(process.argv[2], "utf8"));
const needle = process.argv[3];
for (const spec of Object.values((doc && doc.jobs) || {})) {
  for (const step of (spec && spec.steps) || []) {
    if (typeof step.run !== "string" || !step.run.includes(needle)) continue;
    process.stdout.write(step.run);
    process.exit(0);
  }
}
process.exit(1);
' "$REPO_ROOT" "$1" "$2"
}

# ── dependabot-config-health.js ──────────────────────────────────────────────

# ── impact-report.js + impact-report.yml ─────────────────────────────────────


# ── Run all tests ──────────────────────────────────────────────────────────

# ── The hook-script LF line in .gitattributes (docs/decisions/0019) ───────
#
# The sync delivers `.claude/hooks/*.sh` to every consumer, and a Windows
# `core.autocrlf=true` checkout gives them CRLF, which bash in WSL cannot
# parse. sync.sh appends one line to each repo's root .gitattributes to stop
# that; scripts/hook-eol-gitattributes.sh owns the line. These tests cover the
# helper's byte rules, real git honoring the line, the sync's delivery and
# idempotence, the dry run and the drift-report note.

GATTR_LINE_T='.claude/hooks/*.sh text eol=lf'
GATTR_COMMENT_T='# managed by _agent-guidance: hook scripts must stay LF for bash (see ADR 0019)'
# The two linguist-vendored lines (ADR 0048), each with its comment, as a
# printf format to append to an expectation: LF and CRLF spellings.
GATTR_VEND_C='# managed by _agent-guidance: synced tooling is vendored, not this repo'"'"'s code (see ADR 0048)'
GATTR_VEND_T="$GATTR_VEND_C\n.githooks/** linguist-vendored\n$GATTR_VEND_C\n.claude/hooks/** linguist-vendored\n"
GATTR_VEND_CRLF_T="$GATTR_VEND_C\r\n.githooks/** linguist-vendored\r\n$GATTR_VEND_C\r\n.claude/hooks/** linguist-vendored\r\n"

# gattr_git — git with no system config and no signing, so a test's answer
# cannot depend on the machine running it (a system core.autocrlf, say).
gattr_git() {
    GIT_CONFIG_NOSYSTEM=1 git -c commit.gpgsign=false -c tag.gpgsign=false "$@"
}

# gattr_case <dir> <name> <original printf format|ABSENT> <expected result>
#            <expected printf format> — run `ensure` on one file shape and
# compare the result word and the file's full bytes.
gattr_case() {
    local d="$1" name="$2" orig="$3" want_result="$4" want_bytes="$5"
    local f="$d/$name/.gitattributes" got rc=0
    mkdir -p "$d/$name"
    [[ "$orig" == ABSENT ]] || printf "$orig" > "$f"
    got=$("$REPO_ROOT/scripts/hook-eol-gitattributes.sh" ensure "$f") || rc=$?
    if [[ $rc -eq 0 && "$got" == "$want_result" ]]; then
        pass "gitattributes helper ($name): ensure reports $want_result"
    else
        fail "gitattributes helper ($name): ensure reports $want_result — got '$got', exit $rc"
    fi
    printf "$want_bytes" > "$d/$name.expected"
    if cmp -s "$f" "$d/$name.expected"; then
        pass "gitattributes helper ($name): file bytes are exactly as expected"
    else
        fail "gitattributes helper ($name): file bytes differ — got $(od -An -c "$f" | tr -s ' ' | tr '\n' ' ')"
    fi
}

# setup_gattr_repos <bare dir> — the gattrorg fleet, one bare per
# .gitattributes shape the sync has to handle.
setup_gattr_repos() {
    local bare_dir="$1" work="$TEST_DIR/gattr-work" name
    rm -rf "$bare_dir" "$work"
    mkdir -p "$bare_dir" "$work"
    for name in repo-none repo-append repo-present repo-crlf repo-no-newline \
                repo-star-minus-text repo-ignored repo-protected; do
        gattr_git init -q --bare --initial-branch=main "$bare_dir/gattrorg_$name"
        gattr_git init -q --initial-branch=main "$work/$name"
        echo "# $name" > "$work/$name/README.md"
        case "$name" in
            repo-append|repo-protected) printf '*.png binary\n' > "$work/$name/.gitattributes" ;;
            repo-present) printf '*.png binary\n  %s  \n.githooks/** linguist-vendored\n.claude/hooks/** linguist-vendored\n' "$GATTR_LINE_T" > "$work/$name/.gitattributes" ;;
            repo-crlf) printf '*.png binary\r\n*.jpg binary\r\n' > "$work/$name/.gitattributes" ;;
            repo-no-newline) printf '*.png binary' > "$work/$name/.gitattributes" ;;
            repo-star-minus-text) printf '* -text\n' > "$work/$name/.gitattributes" ;;
            repo-ignored) printf '.gitattributes\n' > "$work/$name/.gitignore" ;;
        esac
        [[ -f "$work/$name/.gitattributes" ]] && cp "$work/$name/.gitattributes" "$bare_dir/../gattr-orig-$name"
        gattr_git -C "$work/$name" add -A
        gattr_git -C "$work/$name" commit -q -m init
        gattr_git -C "$work/$name" push -q "$bare_dir/gattrorg_$name" HEAD:main 2>/dev/null
    done
    install_reject_main_hook "$bare_dir/gattrorg_repo-protected"
}

# gattr_section <log> <repo> — the lines sync.sh logged for one repo, so an
# assertion about one repo cannot be satisfied by another's line.
gattr_section() {
    awk -v start="=== gattrorg/$2 ===" '
        $0 == start { on = 1; print; next }
        on && /^=== / { on = 0 }
        on { print }
    ' "$1"
}

# gattr_expect <repo> <expected printf format> <label> — the repo's
# .gitattributes on main (or on <ref>) is exactly these bytes.
gattr_expect() {
    local repo="$1" want="$2" label="$3" ref="${4:-main}"
    local bare="$TEST_DIR/gattr-bare/gattrorg_$repo"
    printf "$want" > "$TEST_DIR/gattr-want"
    if gattr_git -C "$bare" show "$ref:.gitattributes" > "$TEST_DIR/gattr-got" 2>/dev/null \
       && cmp -s "$TEST_DIR/gattr-got" "$TEST_DIR/gattr-want"; then
        pass "$label"
    else
        fail "$label — got $(od -An -c "$TEST_DIR/gattr-got" 2>/dev/null | tr -s ' ' | tr '\n' ' ')"
    fi
}

# ── Groups ─────────────────────────────────────────────────────────────────
#
# The suite runs as independent GROUPS, each in a fresh process of this same
# script with its own TEST_DIR, HOME and GIT_CONFIG_GLOBAL, and with its own
# copy of every fixture above, stood up from scratch. Inside a group the tests
# run in the order written, exactly as the whole suite used to run serially;
# across groups nothing is shared, so groups can run concurrently.
#
# A group boundary is only drawn where the serial run already started from a
# clean slate: a lane in a fixture dir or mock org of its own, a test that
# resets the bares or stands its own fixture up before reading anything, or
# checks over this repo's committed files. Never split a run of tests that
# hands state from one to the next — the ordering comments inside each group
# say which runs those are. The union of the groups must name every test_
# function exactly once; check_group_coverage refuses to run otherwise.
#
# Each entry is a group name; GROUP_<name> lists what it runs, in order.
# group_codex_cloud is the one group that is not a list: it runs the Python
# unittest modules and needs none of the shell fixtures.
# ── Dependabot auto-merge workflow delivery (repos.yml dependabot_auto_merge) ──
# amorg in a MOCK_BARE_DIR of its own. Steps run in order: switch off → dry
# run → real run → re-run (no-op).
# ── actions.lock fixtures, in the shape `gh actions-lock` writes (copied from
# real lockfiles; the refs are public actions) ────────────────────────────────
lk_head() {
    printf '%s\n' "# This file is machine-generated by \`gh actions-lock\`." \
        "# Do not edit by hand; run \`gh actions-lock\` to update." \
        "# Docs: https://gh.io/actions-lockfile" "version: 'v0.0.3'" "workflows:"
}
lk_dep_checkout() {
    printf '%s\n' "    'actions/checkout@v7.0.1':" "        ref: 'v7.0.1'" \
        "        commit: 'sha1-3d3c42e5aac5ba805825da76410c181273ba90b1'" \
        "        owner_id: 44036562" "        repo_id: 197814629"
}
lk_dep_meta() {
    printf '%s\n' "    'dependabot/fetch-metadata@v2.4.0':" "        ref: 'v2.4.0'" \
        "        commit: 'sha1-1111111111111111111111111111111111111111'" \
        "        owner_id: 27347476" "        repo_id: 100412323"
}
lk_wf_old() {   # the old sweep's entry: it pinned checkout and fetch-metadata
    printf '%s\n' "    '.github/workflows/dependabot-auto-merge.yml':" \
        "        - 'actions/checkout@v7.0.1'" "        - 'dependabot/fetch-metadata@v2.4.0'"
}
# lk_lock <variant> — a lockfile for a repo with ci.yml and release.yml.
#   missing     no entry for the sweep, ci.yml uses checkout
#   old         the old sweep's entry; ci.yml uses checkout, so checkout stays
#   old-solo    the old sweep's entry; no other workflow uses an action
#   consistent  what gh actions-lock writes with the new sweep
lk_lock() {
    lk_head
    case "$1" in
        missing)
            printf '%s\n' "    '.github/workflows/ci.yml':" "        - 'actions/checkout@v7.0.1'" \
                "    '.github/workflows/release.yml': []" "dependencies:"
            lk_dep_checkout ;;
        old)
            printf '%s\n' "    '.github/workflows/ci.yml':" "        - 'actions/checkout@v7.0.1'"
            lk_wf_old
            printf '%s\n' "    '.github/workflows/release.yml': []" "dependencies:"
            lk_dep_checkout; lk_dep_meta ;;
        old-solo)
            printf '%s\n' "    '.github/workflows/ci.yml': []"
            lk_wf_old
            printf '%s\n' "    '.github/workflows/release.yml': []" "dependencies:"
            lk_dep_checkout; lk_dep_meta ;;
        consistent)
            printf '%s\n' "    '.github/workflows/ci.yml':" "        - 'actions/checkout@v7.0.1'" \
                "    '.github/workflows/dependabot-auto-merge.yml': []" \
                "    '.github/workflows/release.yml': []" "dependencies:"
            lk_dep_checkout ;;
    esac
}

# lk_verify <lockfile> <workflow path>... — an offline model of what
# `gh actions-lock --no-fix` rejects, written without the helper under test:
# every workflow file has a `workflows:` key, and every `dependencies:` key is
# listed by some workflow, and the sweep (it has no uses: lines) lists none.
# Prints one line per finding; returns 1 on any.
lk_verify() {
    local lock="$1"; shift
    awk -v files="$*" '
        BEGIN { n = split(files, f, " ") }
        /^workflows:/ { sec = "w"; next }
        /^dependencies:/ { sec = "d"; next }
        sec == "w" && /^    \047/ { k = $0; sub(/^    \047/, "", k); sub(/\047:.*/, "", k); haskey[k] = 1; next }
        sec == "w" && /^        - \047/ { r = $0; sub(/^        - \047/, "", r); sub(/\047$/, "", r); listed[r] = 1; if (k ~ /dependabot-auto-merge\.yml$/) stale = 1; next }
        sec == "d" && /^    \047/ { d = $0; sub(/^    \047/, "", d); sub(/\047:$/, "", d); dep[d] = 1 }
        END {
            bad = 0
            if (stale) { print "the sweep (no uses: lines) is listed with actions"; bad = 1 }
            for (i = 1; i <= n; i++) if (!(f[i] in haskey)) { print "workflow without a key: " f[i]; bad = 1 }
            for (d in dep) if (!(d in listed)) { print "dependency no workflow lists: " d; bad = 1 }
            exit bad
        }' "$lock"
}

setup_am_repos() {
    local bare_dir="$1" work="$TEST_DIR/am-work" name
    rm -rf "$bare_dir" "$work"
    mkdir -p "$bare_dir" "$work"
    for name in am-none am-present am-self am-noconfig am-lock am-script am-yaml am-drift am-cmscall cms-platform \
                am-symlink am-dangling am-cmlower \
                am-lk-missing am-lk-old am-lk-solo am-lk-only am-lk-ok am-lk-link am-lk-fail; do
        gattr_git init -q --bare --initial-branch=main "$bare_dir/amorg_$name"
        gattr_git init -q --initial-branch=main "$work/$name"
        echo "# $name" > "$work/$name/README.md"
        mkdir -p "$work/$name/.github/workflows"
        case "$name" in
            am-yaml) echo "version: 2" > "$work/$name/.github/dependabot.yaml"
                     echo "name: yaml spelling" > "$work/$name/.github/workflows/dependabot-auto-merge.yaml" ;;
            am-noconfig) : ;;
            *) echo "version: 2" > "$work/$name/.github/dependabot.yml" ;;
        esac
        case "$name" in
            am-present) echo "name: hand-written" > "$work/$name/.github/workflows/dependabot-auto-merge.yml" ;;
            am-drift) echo "name: OLD-SWEEP-CONTENT" > "$work/$name/.github/workflows/dependabot-auto-merge.yml" ;;
            am-cmscall)
                printf 'name: cms caller\njobs:\n  a:\n    uses:   "Adam-S-Daniel/cms-platform/.github/workflows/dependabot-auto-merge.yml@v1"\n' \
                    > "$work/$name/.github/workflows/dependabot-auto-merge.yml" ;;
            am-self) echo "name: self" > "$work/$name/.github/workflows/self-dependabot-auto-merge.yml" ;;
            # A symlink at the managed path: one aimed at a file outside the
            # repo, one at nothing. Neither may be written through or crash the run.
            am-symlink)
                mkdir -p "$TEST_DIR/am-outside"
                echo "name: VICTIM-OUTSIDE-THE-REPO" > "$TEST_DIR/am-outside/victim.yml"
                ln -s "$TEST_DIR/am-outside/victim.yml" "$work/$name/.github/workflows/dependabot-auto-merge.yml" ;;
            am-dangling) ln -s "$TEST_DIR/am-outside/does-not-exist.yml" "$work/$name/.github/workflows/dependabot-auto-merge.yml" ;;
            # The cms-platform caller in a differently named file, owner in lowercase.
            am-cmlower)
                printf 'name: deps\njobs:\n  a:\n    uses: adam-s-daniel/cms-platform/.github/workflows/dependabot-auto-merge.yml@v1\n' \
                    > "$work/$name/.github/workflows/deps.yml" ;;
            am-lock) echo "version: 'v0.0.3'" > "$work/$name/.github/workflows/actions.lock" ;;
            # Lockfile repos in the shape gh actions-lock writes. Each has
            # ci.yml and release.yml; the lock variant says what the sweep's
            # entry looks like (lk_lock above).
            am-lk-missing) lk_lock missing > "$work/$name/.github/workflows/actions.lock" ;;
            am-lk-old)
                echo "name: OLD-SWEEP-CONTENT" > "$work/$name/.github/workflows/dependabot-auto-merge.yml"
                lk_lock old > "$work/$name/.github/workflows/actions.lock" ;;
            am-lk-solo)
                echo "name: OLD-SWEEP-CONTENT" > "$work/$name/.github/workflows/dependabot-auto-merge.yml"
                lk_lock old-solo > "$work/$name/.github/workflows/actions.lock" ;;
            # Workflow already current, lockfile without its entry: lockfile-only fix.
            am-lk-only)
                cp "$REPO_ROOT/templates/dependabot-auto-merge/dependabot-auto-merge.yml" "$work/$name/.github/workflows/"
                mkdir -p "$work/$name/.github/scheduler.d"
                cp "$REPO_ROOT/templates/dependabot-auto-merge/scheduler.d/dependabot-auto-merge.yml" "$work/$name/.github/scheduler.d/"
                lk_lock missing > "$work/$name/.github/workflows/actions.lock" ;;
            # Everything already consistent: no change, no commit.
            am-lk-ok)
                cp "$REPO_ROOT/templates/dependabot-auto-merge/dependabot-auto-merge.yml" "$work/$name/.github/workflows/"
                mkdir -p "$work/$name/.github/scheduler.d"
                cp "$REPO_ROOT/templates/dependabot-auto-merge/scheduler.d/dependabot-auto-merge.yml" "$work/$name/.github/scheduler.d/"
                lk_lock consistent > "$work/$name/.github/workflows/actions.lock" ;;
            # A recognized, fixable lockfile whose `apply` the test stub makes
            # fail (the marker comment is what the stub keys on).
            am-lk-fail) { echo "# test-stub: apply fails"; lk_lock missing; } > "$work/$name/.github/workflows/actions.lock" ;;
            am-lk-link)
                lk_lock missing > "$work/$name/.github/real-actions.lock"
                ln -s ../real-actions.lock "$work/$name/.github/workflows/actions.lock" ;;
            am-script)
                mkdir -p "$work/$name/.github/scripts"
                echo "# repo's own copy" > "$work/$name/.github/scripts/workflow-overlap.sh"
                ;;
        esac
        echo "name: CI" > "$work/$name/.github/workflows/ci.yml"
        [[ "$name" == am-lk-* ]] && echo "name: release" > "$work/$name/.github/workflows/release.yml"
        gattr_git -C "$work/$name" add -A
        gattr_git -C "$work/$name" commit -q -m init
        gattr_git -C "$work/$name" push -q "$bare_dir/amorg_$name" HEAD:main 2>/dev/null
    done
}

# am_show <repo> <path> — the file's bytes on main, or nothing if absent.
# A file under .github/workflows/ is read from the sync's workflow pull
# request branch when one exists (ADR 0056: the sync proposes workflow files
# there instead of pushing them to main), else from main: what the repo holds
# once that pull request merges.
am_show() {
    local ref=main
    [[ "$2" == .github/workflows/* || "$2" == .github/scheduler.d/* ]] \
        && gattr_git -C "$TEST_DIR/am-bare/amorg_$1" rev-parse -q --verify refs/heads/agents-md-sync/workflows >/dev/null \
        && ref=agents-md-sync/workflows
    gattr_git -C "$TEST_DIR/am-bare/amorg_$1" show "$ref:$2" 2>/dev/null
}

# ── agent-checks delivery (repos.yml agent_checks, ADR 0021) ─────────────────
# acorg in a MOCK_BARE_DIR of its own. Steps run in order: switch off → dry
# run → real run → re-run (no-op).

# ac_trig_wf [<types line>] — an agent-checks.yml as an older sync delivered
# it: a pull_request trigger with a trailing comment, then <types line> (a
# whole line with its newline, or nothing for the bare trigger).
ac_trig_wf() {
    printf 'name: agent-checks\non:\n  pull_request:  # pull request runs\n%s  push:\n    branches: [main, master]\n\njobs:\n  agent-checks:\n    runs-on: ubuntu-latest\n    steps:\n      - run: bash .githooks/agent-checks ci "$BASE" "$HEAD_SHA"\n' "${1:-}"
}

# ac_sec_wf [<env block>] — an agent-checks.yml whose runner step is a
# `- name:` step with its own `run:` key: <env block> (whole lines with their
# newlines, indented to sit under the step) goes right before `run:`.
ac_sec_wf() {
    printf 'name: agent-checks\non:\n  pull_request:\n    types: [opened, edited]\n\njobs:\n  agent-checks:\n    runs-on: ubuntu-latest\n    steps:\n      - name: Run the checks\n%s        run: bash .githooks/agent-checks ci "$BASE" "$HEAD_SHA"\n' "${1:-}"
}

setup_ac_repos() {
    local bare_dir="$1" work="$TEST_DIR/ac-work" name
    rm -rf "$bare_dir" "$work"
    mkdir -p "$bare_dir" "$work"
    for name in ac-none ac-present ac-drift ac-lock ac-platform ac-ignored ac-present-tpl \
                ac-trig-bare ac-trig-types ac-trig-current ac-trig-list \
                ac-sec-bare ac-sec-env ac-sec-current ac-sec-inline ac-sec-caller; do
        gattr_git init -q --bare --initial-branch=main "$bare_dir/acorg_$name"
        gattr_git init -q --initial-branch=main "$work/$name"
        echo "# $name" > "$work/$name/README.md"
        mkdir -p "$work/$name/.github/workflows"
        echo "name: CI" > "$work/$name/.github/workflows/ci.yml"
        case "$name" in
            ac-present)
                printf 'name: CI\njobs:\n  a:\n    steps:\n      - run: bash .githooks/agent-checks ci "$B" "$H"\n' \
                    > "$work/$name/.github/workflows/ci.yml"
                ;;
            ac-drift)
                mkdir -p "$work/$name/.githooks"
                echo "# an older runner" > "$work/$name/.githooks/agent-checks"
                echo "// an older dated-phrasing pass" > "$work/$name/.githooks/dated-phrasing.js"
                ;;
            ac-lock) echo "version: 'v0.0.3'" > "$work/$name/.github/workflows/actions.lock" ;;
            ac-platform) echo "platform_ref: v0.0.1" > "$work/$name/platform.lock" ;;
            ac-present-tpl) mkdir -p "$work/$name/docs"; echo "own template" > "$work/$name/docs/PULL_REQUEST_TEMPLATE.md" ;;
            ac-ignored) echo ".claude/" > "$work/$name/.gitignore" ;;
            ac-trig-bare) ac_trig_wf > "$work/$name/.github/workflows/agent-checks.yml" ;;
            ac-trig-types)
                ac_trig_wf '    types: [opened, synchronize]
' > "$work/$name/.github/workflows/agent-checks.yml" ;;
            ac-trig-current)
                ac_trig_wf '    types: [opened, edited]
' > "$work/$name/.github/workflows/agent-checks.yml" ;;
            ac-sec-bare) ac_sec_wf > "$work/$name/.github/workflows/agent-checks.yml" ;;
            ac-sec-env)
                ac_sec_wf '        env:
          BASE: ${{ github.event.pull_request.base.sha }}  # the base
          HEAD_SHA: ${{ github.sha }}
' > "$work/$name/.github/workflows/agent-checks.yml" ;;
            ac-sec-current)
                ac_sec_wf '        env:
          PRIVACY_DENYLIST: ${{ secrets.PRIVACY_DENYLIST }}
' > "$work/$name/.github/workflows/agent-checks.yml" ;;
            ac-sec-inline)
                ac_sec_wf '        env: { BASE: x }
' > "$work/$name/.github/workflows/agent-checks.yml" ;;
            ac-sec-caller)
                # adamdaniel.ai's shape: a thin caller; the runner is named only in a comment.
                printf 'name: agent-checks\non:\n  pull_request:\n    types: [opened, edited]\n\njobs:\n  agent-checks:\n    # runs .githooks/agent-checks ci inside the reusable workflow\n    uses: acorg/shared/.github/workflows/agent-checks.yml@v1\n' \
                    > "$work/$name/.github/workflows/agent-checks.yml" ;;
            ac-trig-list)
                printf 'name: agent-checks\non: [pull_request, push]\njobs:\n  a:\n    runs-on: ubuntu-latest\n    steps:\n      - run: bash .githooks/agent-checks ci "$B" "$H"\n' \
                    > "$work/$name/.github/workflows/agent-checks.yml" ;;
        esac
        gattr_git -C "$work/$name" add -A
        gattr_git -C "$work/$name" commit -q -m init
        gattr_git -C "$work/$name" push -q "$bare_dir/acorg_$name" HEAD:main 2>/dev/null
    done
}

# ac_show <repo> <path> — the file's bytes on main, or nothing if absent.
# A file under .github/workflows/ is read from the sync's workflow pull
# request branch when one exists (ADR 0056: the sync proposes workflow files
# there instead of pushing them to main), else from main: what the repo holds
# once that pull request merges.
ac_show() {
    local ref=main
    [[ "$2" == .github/workflows/* ]] \
        && gattr_git -C "$TEST_DIR/ac-bare/acorg_$1" rev-parse -q --verify refs/heads/agents-md-sync/workflows >/dev/null \
        && ref=agents-md-sync/workflows
    gattr_git -C "$TEST_DIR/ac-bare/acorg_$1" show "$ref:$2" 2>/dev/null
}

# agents-md-size: a change that leaves the root AGENTS.md over 32,768 bytes
# (Codex's project_doc_max_bytes, where it silently truncates) is refused in
# every event, measured in bytes; a change that does not touch it passes even
# when it is already oversized, and a nested AGENTS.md is not measured.
ac_size_run() {   # <repo> <out prefix> <runner args...> — runs the runner, prints its exit code
    local repo=$1 out=$2 rc=0
    shift 2
    (cd "$repo" && env -u GITHUB_ACTIONS GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 AGENT_CHECKS_LOG=off \
        AGENT_CHECKS_DATED_PHRASING_MODULES="$TEST_DIR/ac-size-no-modules" \
        bash "$REPO_ROOT/templates/agent-checks/agent-checks" "$@") \
        > "$out.out" 2> "$out.err" < /dev/null || rc=$?
    echo "$rc"
}

ac_size_file() {   # <path> <bytes> — a file of exactly that many ASCII bytes
    head -c "$2" /dev/zero | tr '\0' 'a' > "$1"
}

# The dated-phrasing warning pass (templates/agent-checks/dated-phrasing.js):
# it warns on dated history and migration-relative phrasing in the prose of
# the Markdown agents load, never in code, quotes, HTML, URLs, link text or an
# AGENTS.md's managed half, and it never changes the runner's exit status.
# markdown-it comes from this repo's node_modules (CI's `npm ci`), never npm.
dated_lines() {   # <stderr file> — the "path:line" of each warning, sorted
    sed -n 's/^agent-checks (warning): \([^:]*:[0-9]*\): dated phrasing: .*/\1/p' "$1" | sort | tr '\n' ' '
}

# workflow-rules (issue 754, decision 7): six rules on the workflow files a
# pull request adds or edits. Hermetic: required checks come from a fixture
# (AGENT_CHECKS_WORKFLOW_RULES_API) or a committed ruleset, yaml from this
# repo's node_modules.
# wr_run <repo> <base> <head> [event json] [env...] — sets wr_got to the
# workflow-rules lines and wr_rc to the runner's exit status.
wr_run() {
    local repo=$1 base=$2 head=$3 ev=${4:-'{"repository":{"default_branch":"main"},"pull_request":{"body":"## TLDR\nA change.","user":{"login":"someone"}}}'}
    shift 3; [[ $# -gt 0 ]] && shift
    printf '%s' "$ev" > "$TEST_DIR/wr-event.json"
    wr_rc=0
    (cd "$repo" && env -u GITHUB_ACTIONS -u RUNNER_TEMP -u GH_TOKEN -u GITHUB_TOKEN GIT_CONFIG_GLOBAL=/dev/null \
        GITHUB_EVENT_NAME=pull_request GITHUB_EVENT_PATH="$TEST_DIR/wr-event.json" GITHUB_REPOSITORY=example-org/wr \
        AGENT_CHECKS_DATED_PHRASING_MODULES="$REPO_ROOT/node_modules" \
        AGENT_CHECKS_RELEASE_AGE_API="$TEST_DIR/wr-empty.json" \
        AGENT_CHECKS_WORKFLOW_RULES_API="$TEST_DIR/wr-api.json" "$@" \
        bash "$REPO_ROOT/templates/agent-checks/agent-checks" ci "$base" "$head") > "$TEST_DIR/wr.out" 2> "$TEST_DIR/wr.err" || wr_rc=$?
    wr_got=$(grep -F 'workflow-rules' "$TEST_DIR/wr.err" || true)
}

# wr_case <label> <want: pass|refuse:<rule>|note:<text>> <workflow file body>
# — a pull request that adds .github/workflows/w.yml with that body.
wr_case() {
    local label=$1 want=$2 body=$3 repo="$TEST_DIR/wr-repo" head
    git -C "$repo" checkout -q -B case "$WR_BASE"
    printf '%s' "$body" > "$repo/.github/workflows/w.yml"
    ra_commit "$repo" "$label"
    head=$(git -C "$repo" rev-parse HEAD)
    wr_run "$repo" "$WR_BASE" "$head"
    case "$want" in
        pass)
            if [[ $wr_rc -eq 0 && "$wr_got" != *"(workflow-rules: "* ]]; then
                pass "workflow-rules: $label passes"
            else
                fail "workflow-rules: $label passes — exit $wr_rc: $(head -2 <<< "$wr_got")"
            fi ;;
        refuse:*)
            if [[ $wr_rc -ne 0 && "$wr_got" == *"(workflow-rules: ${want#refuse:})"* ]]; then
                pass "workflow-rules: $label is refused (${want#refuse:})"
            else
                fail "workflow-rules: $label is refused (${want#refuse:}) — exit $wr_rc: $(head -2 <<< "$wr_got")"
            fi ;;
        note:*)
            if [[ $wr_rc -eq 0 && "$wr_got" == *"${want#note:}"* ]]; then
                pass "workflow-rules: $label is reported, not refused"
            else
                fail "workflow-rules: $label is reported, not refused — exit $wr_rc: $(head -2 <<< "$wr_got")"
            fi ;;
    esac
}

# wr_wf [<variant>] — a workflow that keeps every rule, or that breaks one.
# The SHA pin names the fleet's own owner, which action-release-age exempts.
wr_wf() {
    local v=${1:-} push='  push:
    branches: [main]
' perms='permissions:
  contents: read
' conc='' job='  test:
' jobconc='' timeout='' paths='' pin='actions/checkout@v7.0.1' run='echo "$SHA"'
    case "$v" in
        push-any) push='  push:
' ;;
        push-wild) push="  push:
    branches: [main, 'feature/**']
" ;;
        no-perms) perms='' ;;
        cron) push='  push:
    branches: [main]
  schedule:
    - cron: "17 6 * * *"
' ;;
        tag-unlocked) pin='actions/setup-node@v7.2.0' ;;
        run-expr) run='echo "${{ github.sha }}"' ;;
        job-conc) jobconc='    concurrency: ci-${{ github.ref }}
' ;;
        pr-paths) paths='    paths: [src/**]
' ;;
        lint-conc) job='  lint:
'; jobconc='    concurrency: lint
'; timeout='    timeout-minutes: 5
' ;;
        no-timeout) ;;
        limited) timeout='    timeout-minutes: 5
' ;;
        lint-no-timeout) job='  lint:
' ;;
        call-tag|call-cms|matrix-conc)
            local ref='example-org/shared/.github/workflows/x.yml@v1' extra=''
            [[ "$v" == call-cms ]] && ref='Adam-S-Daniel/cms-platform/.github/workflows/x.yml@v0.1.221'
            [[ "$v" == matrix-conc ]] && extra='concurrency: x
'
            printf 'name: w\non:\n  pull_request:\n%s%s%sjobs:\n' "$push" "$perms" "$extra"
            if [[ "$v" == matrix-conc ]]; then
                printf '  build:\n    runs-on: ubuntu-latest\n    strategy: {matrix: {os: [linux]}}\n    steps:\n      - run: echo hi\n'
            else
                printf '  call:\n    uses: %s\n' "$ref"
            fi
            return ;;
    esac
    printf 'name: w\non:\n  pull_request:\n%s%s%s%sjobs:\n%s%s    runs-on: ubuntu-latest\n%s    steps:\n      - uses: %s\n      - uses: Adam-S-Daniel/act@0123456789abcdef0123456789abcdef01234567\n      - uses: ./local-action\n      - name: Read the sha\n        env:\n          SHA: ${{ github.sha }}\n        run: %s\n' \
        "$paths" "$push" "$perms" "$conc" "$job" "$jobconc" "$timeout" "$pin" "$run"
}

# action-release-age (issue 712): a pull request may not pin a third-party
# action to a release under 7 days old. Hermetic: the API is a fixture file
# (AGENT_CHECKS_RELEASE_AGE_API), the clock is fixed (AGENT_CHECKS_NOW), and
# yaml comes from this repo's node_modules.
# ra_commit <repo> <message> — commit everything as a fixed identity.
ra_commit() {
    git -C "$1" add -A
    GIT_CONFIG_GLOBAL=/dev/null git -C "$1" -c user.name=Example -c user.email=agent@example.com commit -q -m "$2"
}

# ra_run <repo> <base> <head> <event json> [env...] — run the ci event as a
# pull_request; sets ra_got to its action-release-age lines (refusals and
# notes) only, and ra_rc to the runner's exit status.
ra_run() {
    local repo=$1 base=$2 head=$3 ev=$4
    shift 4
    printf '%s' "$ev" > "$TEST_DIR/ra-event.json"
    ra_rc=0
    (cd "$repo" && env -u GITHUB_ACTIONS -u RUNNER_TEMP -u GH_TOKEN -u GITHUB_TOKEN GIT_CONFIG_GLOBAL=/dev/null \
        GITHUB_EVENT_NAME=pull_request GITHUB_EVENT_PATH="$TEST_DIR/ra-event.json" \
        AGENT_CHECKS_DATED_PHRASING_MODULES="$REPO_ROOT/node_modules" \
        AGENT_CHECKS_NOW=2026-12-09T12:00:00Z AGENT_CHECKS_RELEASE_AGE_API="$TEST_DIR/ra-api.json" "$@" \
        bash "$REPO_ROOT/templates/agent-checks/agent-checks" ci "$base" "$head") > "$TEST_DIR/ra.out" 2> "$TEST_DIR/ra.err" || ra_rc=$?
    ra_got=$(grep -E 'action-release-age|release age|third-party action' "$TEST_DIR/ra.err" || true)
}


# Each group's test_* functions live in test/groups/<group>.sh (#757 H9);
# this file keeps the fixtures, helpers and globals they share, and the
# runner. Sourced before the coverage check, which reads `declare -F`.
for __group_file in "$SCRIPT_DIR"/groups/*.sh; do
    # shellcheck source=/dev/null
    . "$__group_file"
done
unset __group_file

TEST_GROUPS=(
    runner
    codex_memory_audit
    codex_cloud
    sync
    bootstrap
    drift_testorg
    drift
    bump
    bump_federated
    sweep_merge
    sweep_retry
    sweep_cleanup
    sweep_reuse
    hook_pin
    self_hosted
    codex
    memory_home
    memory_audit
    article_watch
    github_write_marker
    gitattr
    automerge
    agent_checks
    agent_checks_sync
    agent_checks_tools
    guidance_record
)

GROUP_sync=(
    test_build_script
    test_bridge_status
    test_bootstrap_status
    test_register_bootstrap_hook
    test_unregister_hook
    test_set_skill_shell_setting
    # Before the first sync that writes anything, so "not one ref moved" is
    # measured against pristine bares rather than against whatever the previous
    # test left.
    test_sync_unknown_argument
    test_missing_repos_yml
    test_sync_dry_run
    test_sync_owner_list_failure
    test_sync_empty_owner
    test_sync_full
    test_commit_refused
    test_sync_protected_fallback
    test_sync_foreign_branch_commit
    test_sync_ancestor_branch_force_push
    test_sync_agents_sync_yml_unreadable
    test_sync_stale_cleanup
    test_sync_failure_exit_code
    test_sync_round_trip_no_marker
    test_sync_contributor_guards
    test_sync_retire_owner_guidance
)

# The skills-bootstrap lane mutates the bootorg bares in a fixed order:
# dry-run (writes nothing) → deliver → re-run (no-op) → drift → report →
# unmanaged report → bad digest → PR-body fallback. Each of the three that
# needs a clean slate resets the bares itself — test_sync_bootstrap_dry_run
# first of all, which is why this lane never depended on the sync lane before
# it.
GROUP_bootstrap=(
    test_sync_bootstrap_dry_run
    test_sync_bootstrap
    test_sync_bootstrap_idempotent
    test_sync_bootstrap_drift
    test_sync_bootstrap_fork_migration
    test_drift_report_bootstrap
    test_drift_report_fleet_payload
    test_drift_report_guidance_dir
    test_drift_report_plugin_copies
    # Immediately after the test that establishes bootorg/repo-adopted's
    # confident verdicts, because those are exactly what its control run
    # re-asserts before truncating one file at a time.
    test_drift_report_partial_read_per_file
    test_drift_report_cron_classification
    test_drift_report_marker_is_whole_line
    test_drift_report_bootstrap_unmanaged
    test_drift_report_bootstrap_registry
    test_drift_report_probe_cleanup
    test_sync_bootstrap_bad_digest
    test_sync_bootstrap_pr_body
)

# Drift reports over testorg that used to sit inside the bootstrap lane. They
# read testorg, which that lane never writes, and they ran after its opening
# reset — so they always saw pristine testorg bares, which is what a fresh
# group gives them.
GROUP_drift_testorg=(
    test_drift_tree_baseline
    test_drift_report_skills_classification
    test_drift_report_registry_orphan
    test_drift_report_registry_orphan_multi_owner
    test_drift_report_registry_orphan_owner_failure
    test_drift_report_partial_read
    test_drift_tree_clean
)

# The sync lane direct-pushes to main; this lane observes the pre-sync
# baseline, which a fresh group's bares already are (test_sync_multi_owner
# resets them itself).
GROUP_drift=(
    test_drift_report
    test_sync_multi_owner
    test_sync_per_owner_token
    test_drift_report_multi_owner
    test_drift_report_owner_list_failure
    test_drift_report_empty_owner
    # Sited after the three empty-owner tests it generalises, and it runs all
    # three scripts itself rather than riding any one of them.
    test_repo_list_stderr_notice
    test_harness_published_bump_branches
    test_drift_report_contents_unreadable
    test_drift_report_sync_yml_unparseable
    test_drift_report_marker_not_through_a_pipe
    test_check_cron_coverage
    test_check_registry
)

# The lock-bump lane, in its own mock org (bumporg) so nothing here disturbs
# the bares the sync and drift-report lanes share. Fixed order: the two runs
# that must write nothing at all (a mistyped flag, a generator too old) while
# no bump branch exists anywhere -> dry run -> bump -> re-run -> a deliberately
# misconfigured registry checkout. The last two stand their own fixture up in
# a MOCK_BARE_DIR of their own and tear it down again, so they can be a
# rejected push and a vanished bundle without those becoming standing state.
GROUP_bump=(
    test_bump_unknown_argument
    test_bump_generator_without_repin
    test_bump_owner_list_failure
    test_bump_contents_unreadable
    test_bump_dry_run
    test_bump_missing_source_checkout
    test_bump_consumer_locks
    test_bump_idempotent
    test_bump_shallow_registry
    test_bump_push_rejected
    test_bump_shrink_check_noisy_python
    test_bump_bundle_vanished
)
# Split from bump (#757 H2), the second-longest group (110 s median over
# 21 runs on main). Each group gets its own fresh fixtures; these functions
# read none of the state the earlier ones leave.
GROUP_bump_federated=(
    test_bump_lost_skill_key
    test_bump_sweep_lost_skill_key
    test_bump_format_gate_empty_skills
    test_bump_digest_format_gate
    test_bump_generator_without_check_format
    test_bump_generator_without_scoped_flags
    test_bump_generator_with_one_scoped_flag
    test_bump_scoped_question_unanswerable
    test_bump_pr_body_slice_arithmetic
    test_bump_pr_claims_cross_product
    test_bump_stub_generator_parity
    test_bump_twice_federated_lock
    test_bump_format_and_federated
    test_bump_self_federating_lock
    test_bump_degraded_self_federating_lock
    test_bump_only_prefix_flag
    test_bump_generator_error_line
    test_bump_degraded_federated_body
    test_bump_which_half_could_not_be_read
    test_bump_format_check_unreadable
)

# The sweep lane, in a bare dir and a PR fixture dir of its own: it MERGES,
# which is the one thing in this repo nothing else undoes. Dry run first, so
# "it merged nothing" is a statement about a run that had every chance to —
# and test_bump_sweep then merges the fleet that dry run stood up, so the two
# stay together. Every sweep test after them rebuilds that fleet itself
# (setup_sweep_repos / setup_unknown_retry_repos) before reading it, which is
# what lets the rest of the lane split across groups.
GROUP_sweep_merge=(
    test_bump_sweep_dry_run
    test_bump_sweep
)
GROUP_sweep_retry=(
    test_bump_sweep_head_match
    test_bump_sweep_unknown_retry
    test_bump_sweep_view_failure_reports_why
)
GROUP_sweep_cleanup=(
    test_bump_sweep_branch_cleanup
)
# Split from sweep_cleanup (#757 H2): together they were the second-longest
# group (78 to 136 s); each group gets its own fresh fixtures.
GROUP_sweep_reuse=(
    test_bump_branch_reuse_race
)

# The hook-pin lane, in a fixture dir of its own. Ordered: unchanged (nothing
# to do) → dry run → the real bump → a second run with that PR open → the
# refusals. Each step depends on the registry state the previous one left.
GROUP_hook_pin=(
    test_hook_pin_unchanged
    # Sited here for its fixtures, not its subject: it is the first point in
    # the group where bumporg's registry checkout and $HOOK_PIN_DIR both
    # exist. It reads the hook-pin fixture in dry-run and leaves it in the
    # same "nothing to do" state test_hook_pin_dry_run below expects.
    test_repos_yml_scalars_under_noisy_yq
    test_hook_pin_dry_run
    test_hook_pin_pr_list_failure
    test_hook_pin_proposes
    test_hook_pin_orphaned_branch
    test_hook_pin_already_proposed
    test_hook_pin_refuses_broken_hook
    test_hook_pin_workflow_wiring
)

# This repo's own committed files, not the mock fleet — nothing syncs or
# reports on _agent-guidance, so these are the only checks they get.
GROUP_self_hosted=(
    test_on_hold_label
    test_prompt_audit_sweep
    test_fleet_worker_fire
    test_sync_workflow_trigger
    test_sync_workflow_serialized
    test_self_hosted_hook_pin
    test_self_hosted_fleet_payload
    test_bootstrap_allowlist_disjoint
    test_self_hosted_registration
    test_bump_script_self_consistency
    test_adr_0009_self_consistency
    test_bump_workflow
    test_ci_workflow_shape
    test_yq_install_pinned
    test_check_agents_md
    test_check_guidance_coverage
    test_contributor_rules
    test_check_guidance_touch
    test_yq_preflight
    test_shared_repos_yml_helpers_are_identical
    test_dependabot_sweep_list_failure
    test_dependabot_sweep_repo_context
    test_dependabot_sweep_merge_gating
    test_dependabot_sweep_fire
    test_dependabot_config_health
    test_impact_report
    test_discrepancy_alert
    test_health_reusable_parity
    test_routine_merge_gate
    test_base_md_merge_window
    test_actions_minutes
    test_stale_claims
    test_lockfile_scan
    test_persistent_log
    test_worker_preflight
    test_spec_reading_order
    test_stamped_heads
    test_workflow_timeouts
    test_health_escalation
    test_live_work
    test_guidance_overlap
    test_language_fit
    test_workflow_run_expressions
    test_eval_protected
    test_fleet_guidance_mirror
    test_check_agent_markdown
    test_check_ci_shards
    test_check_agent_check_descriptions
    test_check_section_descriptions
    test_self_hosted_gitattributes
)

# The Codex lane. The three size/gate tests read only this repo's own files;
# the sync and drift legs are --dry-run / read-only over the bigorg fixture,
# so they can sit anywhere after the bares exist. Ordered so the budget
# CEILING (what the managed half may weigh) is asserted before the gates that
# police a consumer's file against it.
GROUP_codex=(
    test_agents_md_size_budget
    test_check_agents_md_budget
    test_sync_codex_budget
    test_drift_report_codex_budget
    test_register_codex_hook
    test_register_codex_hook_workspace_upgrade
    test_register_codex_hook_windows
    test_register_codex_hook_command_runs_the_launcher
    test_fleet_memory_hook
    test_fleet_memory_codex
    test_fleet_memory_freshness
    test_fleet_memory_payload_stamp
    test_fleet_memory_check_value
    test_fleet_memory_layout_pointer
    test_fleet_memory_owner_gate
    test_fleet_memory_git_hooks
    test_fleet_memory_repo_header
    test_fleet_memory_workspace
)

# The Codex auditor owns isolated SQLite and file fixtures.
# Referenced through GROUP_${g}[@], which ShellCheck cannot resolve.
# shellcheck disable=SC2034
GROUP_codex_memory_audit=(
    test_codex_memory_audit
)

# shellcheck disable=SC2034
GROUP_memory_audit=(
    test_memory_audit
)

# shellcheck disable=SC2034
GROUP_article_watch=(
    test_article_watch
)

GROUP_runner=(
    test_runner_zero_counts
    test_runner_group_selection
    test_usable_rm_in
    test_runner_yq_preflight
    test_ci_scope
)

runner_probe_no_assert() { :; }
runner_probe_pass() { pass "runner probe"; }
runner_probe_fail() { fail "runner probe"; }

# The .gitattributes lane (docs/decisions/0019). The helper and real-git tests
# use temp dirs of their own; the sync test stands up gattrorg in a
# MOCK_BARE_DIR of its own, and its steps run in order: dry run → drift report
# → sync → re-run (no-op) → a line removed by hand → drift report.
GROUP_gitattr=(
    test_hook_eol_gitattributes_helper
    test_hook_eol_gitattributes_git_checkout
    test_sync_gitattributes
)

# ── Dependabot config delivery (repos.yml dependabot_config, ADR 0047) ────────
# dcorg in a MOCK_BARE_DIR of its own; a switch-off run first (it also
# delivers AGENTS.md), then the real run.
setup_dc_repos() {
    local bare_dir="$1" work="$TEST_DIR/dc-work" name
    rm -rf "$bare_dir" "$work"
    mkdir -p "$bare_dir" "$work"
    # dc-hidden-* are the ones the gh mock lists as private: none has no file,
    # daily holds the public template (what a private repo held before ADR
    # 0058), current holds the private one. dc-weekly is public and holds the
    # private one, as a repo made public would.
    for name in dc-actions dc-none dc-drift dc-multi dc-nomanifest dc-cmscall dc-current cms-platform \
                dc-hidden-none dc-hidden-daily dc-hidden-current dc-weekly; do
        gattr_git init -q --bare --initial-branch=main "$bare_dir/dcorg_$name"
        gattr_git init -q --initial-branch=main "$work/$name"
        echo "# $name" > "$work/$name/README.md"
        mkdir -p "$work/$name/.github/workflows" "$work/$name/.githooks/dated-phrasing"
        echo "name: CI" > "$work/$name/.github/workflows/ci.yml"
        echo '{}' > "$work/$name/.githooks/dated-phrasing/package.json"
        case "$name" in
            dc-actions|cms-platform|dc-cmscall)
                printf 'version: 2\nupdates:\n  - package-ecosystem: github-actions\n    directory: "/"\n    schedule:\n      interval: daily\n' \
                    > "$work/$name/.github/dependabot.yml" ;;
            dc-drift) printf "# Managed by _agent-guidance's templates/dependabot/\nOLD-CONTENT: true\n" > "$work/$name/.github/dependabot.yml" ;;
            dc-multi) printf 'version: 2\nupdates:\n  - package-ecosystem: github-actions\n    directory: "/"\n    schedule:\n      interval: daily\n  - package-ecosystem: npm\n    directory: "/"\n    schedule:\n      interval: weekly\n' \
                    > "$work/$name/.github/dependabot.yml" ;;
            dc-nomanifest)
                rm -rf "$work/$name/.githooks"
                printf 'version: 2\nupdates:\n  - package-ecosystem: github-actions\n    directory: "/"\n    schedule:\n      interval: daily\n' \
                    > "$work/$name/.github/dependabot.yml" ;;
            dc-current|dc-hidden-daily) cp "$REPO_ROOT/templates/dependabot/dependabot.yml" "$work/$name/.github/dependabot.yml" ;;
            dc-hidden-current|dc-weekly) cp "$REPO_ROOT/templates/dependabot/dependabot.private.yml" "$work/$name/.github/dependabot.yml" ;;
        esac
        [[ "$name" == dc-cmscall ]] && printf 'name: deps\njobs:\n  a:\n    uses: Adam-S-Daniel/cms-platform/.github/workflows/dependabot-auto-merge.yml@v1\n' > "$work/$name/.github/workflows/deps.yml"
        gattr_git -C "$work/$name" add -A
        gattr_git -C "$work/$name" commit -q -m init
        gattr_git -C "$work/$name" push -q "$bare_dir/dcorg_$name" HEAD:main 2>/dev/null
    done
}

# The Dependabot auto-merge delivery lane: amorg in a MOCK_BARE_DIR of its
# own; steps run in order (switch off → dry run → sync → re-run).
GROUP_automerge=(
    test_actions_lock_entry_helper
    test_sync_dependabot_auto_merge
    test_sync_dependabot_config
)

# The agent-checks delivery lane (ADR 0021): acorg in a MOCK_BARE_DIR of its
# own; steps run in order (switch off → dry run → sync → re-run). The
# lesson-check lane's tests (ADR 0027) use only temp repos of their own.
GROUP_agent_checks=(
    test_agent_checks_guard
    test_agent_checks_persistent_delete
    test_agent_checks_privacy
    test_agent_checks_privacy_ci
    test_agent_checks_bump_branch_push
    test_agent_checks_captures_cause
    test_agent_checks_agents_md_size
    test_agent_checks_claude_md_pointer
    test_agent_checks_ci_annotation
    test_self_agent_checks
    test_agent_check_lane_cases
    test_agent_check_lane_module
)
# Split from agent_checks (#757 H2), which was the longest group (94 to 144
# s). The runner and lane tests stay in agent_checks, the group the fleet
# worker's lesson procedure runs on its own; the sync delivery lane and the
# privacy alert workflow, about a third of its time, move here.
GROUP_agent_checks_sync=(
    test_privacy_comment_alert
    test_sync_agent_checks
)

# Split from agent_checks again (#757 H2): it was back to the longest group
# (113 s median over 21 runs on main). The runner's tool-driven passes move
# here: lint, the zizmor and workflow-rules checks, dated phrasing and the
# release-age check. The lane and core runner tests stay in agent_checks,
# the group the fleet worker's lesson procedure runs on its own.
GROUP_agent_checks_tools=(
    test_agent_checks_gha_injection
    test_agent_checks_lint
    test_agent_checks_dated_phrasing
    test_agent_checks_british_spelling
    test_agent_checks_dated_phrasing_lock
    test_agent_checks_release_age
    test_agent_checks_workflow_rules
)

# The guidance-load-record lane: the hook's unit tests use temp HOMEs and a
# fake curl of their own, and the self-hosted check reads only this repo.
GROUP_guidance_record=(
    test_guidance_load_record
    test_self_hosted_guidance_record
)

# The memory-home lane. Both read only their own temp CLAUDE_CONFIG_DIR /
# CLAUDE_PROJECT_DIR / HOME, so they can sit anywhere; kept beside the other
# user-level registrar for the reader.
GROUP_memory_home=(
    test_memory_home_hook
    test_register_memory_home_hook
)

# The github-write-marker lane (docs/decisions/0023). It reads only literal
# hook events and files in its own temp dir, so it can sit anywhere.
GROUP_github_write_marker=(
    test_github_write_marker_hook
)

# Codex Cloud setup/maintenance runs the shared guidance hook directly before
# the agent starts. Keep its focused, standard-library subprocess coverage in
# a separate module so failures propagate through this integration runner:
# under `set -e` a failing module ends this group without a Results line,
# which run_groups reports as a failed group. Record unittest's actual count
# so a module pattern that discovers nothing cannot silently pass.
group_codex_cloud() {
    local count_file="$TEST_DIR/codex-cloud-count"
    python3 - "$SCRIPT_DIR" "$count_file" <<'PY'
import pathlib
import sys
import unittest

suite = unittest.TestLoader().discover(sys.argv[1], pattern="test_codex_cloud*.py")
result = unittest.TextTestRunner(verbosity=2).run(suite)
passed = result.testsRun - len(result.skipped) - len(result.expectedFailures)
pathlib.Path(sys.argv[2]).write_text(str(passed), encoding="ascii")
sys.exit(0 if result.wasSuccessful() else 1)
PY
    PASS=$((PASS + $(< "$count_file")))
}

setup_fixtures() {
    setup_mock_repos
    setup_bootstrap_repos
    setup_bump_repos
    create_mock_gh
    snapshot_bare_repos
}

# check_group_coverage — every test_ function this file defines is listed in
# exactly one group, and every listed name is a defined function. Asked of
# bash itself (`declare -F`, the arrays' own elements), not of this file's
# text, so a comment or a string cannot satisfy it. A test that no group
# names would otherwise simply stop running, green.
check_group_coverage() {
    local defined listed g ref problems=""
    defined=$(declare -F | awk '$3 ~ /^test_/ { print $3 }' | sort)
    listed=$(
        for g in "${TEST_GROUPS[@]}"; do
            [[ "$g" == codex_cloud ]] && continue
            ref="GROUP_${g}[@]"
            printf '%s\n' "${!ref}"
        done | sort
    )
    local dup missing unknown
    dup=$(uniq -d <<< "$listed")
    missing=$(comm -23 <(printf '%s\n' "$defined") <(uniq <<< "$listed"))
    unknown=$(comm -13 <(printf '%s\n' "$defined") <(uniq <<< "$listed"))
    [[ -n "$dup" ]] && problems+="listed in more than one group: $(tr '\n' ' ' <<< "$dup")"$'\n'
    [[ -n "$missing" ]] && problems+="defined but in no group: $(tr '\n' ' ' <<< "$missing")"$'\n'
    [[ -n "$unknown" ]] && problems+="listed but not a test_ function: $(tr '\n' ' ' <<< "$unknown")"$'\n'
    if [[ -n "$problems" ]]; then
        printf 'run-tests.sh: the groups do not cover the suite:\n%s' "$problems" >&2
        return 1
    fi
}

# run_one_group <name> — the body of a child process: fixtures, then the
# group's list in order, then the same Results line the whole suite prints.
run_one_group() {
    local g="$1" t
    # Isolated per group, so a group never reads or writes the invoking user's
    # git config, and two groups never race on one file. The identity is set
    # here, in that file, because CI runners may not have one at all.
    export HOME="$TEST_DIR/home"
    export GIT_CONFIG_GLOBAL="$HOME/.gitconfig"
    mkdir -p "$HOME"
    git config --global user.name "test-runner"
    git config --global user.email "test@localhost"

    echo "========================================="
    echo "  Agent Guidance Integration Tests: $g"
    echo "========================================="
    if [[ "$g" == codex_cloud ]]; then
        group_codex_cloud
    else
        # This group owns its SQLite/filesystem fixtures and does not need mock
        # repos. It also runs unchanged in a Git-free negative-control scratch.
        if [[ "$g" != codex_memory_audit && "$g" != memory_audit && "$g" != runner && "$g" != guidance_record ]]; then setup_fixtures; fi
        local ref="GROUP_${g}[@]"
        for t in "${!ref}"; do
            "$t"
        done
    fi
    echo ""
    echo "========================================="
    if (( PASS + FAIL == 0 )); then
        fail "run-tests.sh: group $g ran zero tests"
    fi
    echo "  Results: $PASS passed, $FAIL failed"
    echo "========================================="
    [[ $FAIL -eq 0 ]] && exit 0 || exit 1
}

# run_groups — the parent: launch every group as a child of this script, at
# most TEST_JOBS at a time (default: one per CPU; TEST_JOBS=1 runs them one
# after another), buffer each child's output in a file of its own, then print
# them all in TEST_GROUPS order so the log reads the same however the groups
# were scheduled. A group fails if its child exits non-zero OR prints no
# Results line (it died before the end), and any failed group fails the run.
# Such a group adds one to FAIL unless its own Results line already counted a
# failure, so the final Results line agrees with the exit code.
run_groups() {
    local jobs="${TEST_JOBS:-$(nproc 2>/dev/null || echo 1)}"
    if ! [[ "$jobs" =~ ^[1-9][0-9]*$ ]]; then
        echo "run-tests.sh: TEST_JOBS must be a positive integer, got '$jobs'" >&2
        exit 2
    fi
    local self="$SCRIPT_DIR/${BASH_SOURCE[0]##*/}"
    local g dir running=0

    # A killed parent takes its children with it; their TEST_DIRs live under
    # this one (TMPDIR below), so the parent's own cleanup removes them too.
    trap 'kill $(jobs -p) 2>/dev/null || true; wait; rm -rf "$TEST_DIR"' EXIT

    for g in "${TEST_GROUPS[@]}"; do
        if (( running >= jobs )); then
            wait -n || true
            running=$((running - 1))
        fi
        dir="$TEST_DIR/groups/$g"
        mkdir -p "$dir/tmp"
        (
            start=$SECONDS
            rc=0
            TEST_GROUP="$g" TMPDIR="$dir/tmp" bash "$self" > "$dir/log" 2>&1 || rc=$?
            echo "$rc $((SECONDS - start))" > "$dir/status"
        ) &
        running=$((running + 1))
    done
    wait

    local rc secs line p f failed_groups="" summary=""
    for g in "${TEST_GROUPS[@]}"; do
        dir="$TEST_DIR/groups/$g"
        cat "$dir/log"
        read -r rc secs < "$dir/status" || { rc=missing; secs="?"; }
        line=$(grep -E '^  Results: [0-9]+ passed, [0-9]+ failed$' "$dir/log" | tail -1) || line=""
        if [[ -n "$line" ]]; then
            p=$(sed -E 's/^  Results: ([0-9]+) passed.*/\1/' <<< "$line")
            f=$(sed -E 's/.* ([0-9]+) failed$/\1/' <<< "$line")
            PASS=$((PASS + p))
            FAIL=$((FAIL + f))
        else
            p="-"; f="-"
        fi
        local note=""
        if [[ "$rc" != 0 || -z "$line" || ( "$p" == 0 && "$f" == 0 ) ]]; then
            failed_groups+=" $g"
            # A group that died, or exited non-zero while claiming 0 failed,
            # still failed: count it, so the Results line below can never
            # read "0 failed" on a run that exits 1.
            if [[ -z "$line" || "$f" == 0 ]]; then
                FAIL=$((FAIL + 1))
                if [[ -n "$line" && "$p" == 0 && "$f" == 0 ]]; then
                    note=" (+1 failed: ran zero tests)"
                else
                    note=" (+1 failed: exited $rc without reporting a failed assertion)"
                fi
            fi
        fi
        summary+=$(printf '  %-14s %5s passed, %3s failed, exit %s, %ss%s' "$g" "$p" "$f" "$rc" "$secs" "$note")$'\n'
    done

    if (( PASS + FAIL == 0 )); then
        fail "run-tests.sh: suite ran zero tests"
        failed_groups+=" (none)"
    fi

    echo ""
    echo "========================================="
    echo "  Groups (TEST_JOBS=$jobs):"
    printf '%s' "$summary"
    if [[ -n "$failed_groups" ]]; then
        echo "  FAILED GROUPS:$failed_groups"
    fi
    echo "  Results: $PASS passed, $FAIL failed"
    echo "========================================="

    [[ $FAIL -eq 0 && -z "$failed_groups" ]] && exit 0 || exit 1
}

# select_groups — narrow TEST_GROUPS to TEST_GROUPS_ONLY's names, kept in
# TEST_GROUPS order so a shard's log reads like the matching slice of a full
# run. Unset or empty leaves every group selected. A name that is not a group
# exits 2, like an unknown TEST_GROUP: a shard list with a typo must stop the
# shard, not quietly run fewer groups than it names. A name given twice exits
# 2 too, since two children of one group would share its output directory.
# Runs AFTER check_group_coverage, which judges the whole suite.
select_groups() {
    [[ -n "${TEST_GROUPS_ONLY:-}" ]] || return 0
    local -a wanted=() picked=()
    local w g seen=" "
    read -r -a wanted <<< "$TEST_GROUPS_ONLY"
    if (( ${#wanted[@]} == 0 )); then
        echo "run-tests.sh: TEST_GROUPS_ONLY names no group (got '$TEST_GROUPS_ONLY'; unset it to run every group)" >&2
        exit 2
    fi
    for w in "${wanted[@]}"; do
        if [[ " ${TEST_GROUPS[*]} " != *" $w "* ]]; then
            echo "run-tests.sh: unknown group '$w' in TEST_GROUPS_ONLY (one of: ${TEST_GROUPS[*]})" >&2
            exit 2
        fi
        if [[ "$seen" == *" $w "* ]]; then
            echo "run-tests.sh: group '$w' is named more than once in TEST_GROUPS_ONLY" >&2
            exit 2
        fi
        seen+="$w "
    done
    for g in "${TEST_GROUPS[@]}"; do
        [[ "$seen" == *" $g "* ]] && picked+=("$g")
    done
    TEST_GROUPS=("${picked[@]}")
}

# require_go_yq — the sync, drift, bump and sweep groups run scripts that need
# mikefarah's Go yq. Cloud images ship a Python program of the same name, and
# with it those groups report hundreds of failures that say nothing about the
# code. A full run stops here with the cause; a narrowed run may not need yq,
# so it only warns. The probe asks the question the scripts ask, because the
# Python yq answers --version happily.
require_go_yq() {
    [[ "$(printf 'a: 1\n' | yq -o=json -I0 '.' 2>/dev/null)" == '{"a":1}' ]] && return 0
    local pin
    pin=$(sed -n 's/^ *YQ_VERSION: *//p' "$REPO_ROOT/.github/workflows/ci.yml" 2>/dev/null | head -1)
    echo "run-tests.sh: the yq on PATH ($(command -v yq || echo none)) is not mikefarah's yq v4, which the sync, drift, bump and sweep groups need. Install it and put its folder first on PATH: go install github.com/mikefarah/yq/v4@${pin:-<the version ci.yml pins>}" >&2
    [[ -n "${TEST_GROUP:-}${TEST_GROUPS_ONLY:-}" ]] || exit 2
}

check_group_coverage

if [[ "${1:-}" == --list-groups ]]; then
    select_groups
    printf '%s\n' "${TEST_GROUPS[@]}"
    exit 0
fi

[[ -n "${TEST_GROUP:-}" ]] || require_go_yq

if [[ -n "${TEST_GROUP:-}" ]]; then
    if [[ " ${TEST_GROUPS[*]} " != *" $TEST_GROUP "* ]]; then
        echo "run-tests.sh: unknown TEST_GROUP '$TEST_GROUP' (one of: ${TEST_GROUPS[*]})" >&2
        exit 2
    fi
    run_one_group "$TEST_GROUP"
fi

select_groups
run_groups
