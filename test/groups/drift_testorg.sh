# shellcheck shell=bash
# The drift_testorg group's tests, sourced by test/run-tests.sh, which owns the
# fixtures, helpers and globals they use. Split out of run-tests.sh by
# scripts/split-run-tests.py (#757 H9); the group's run order is its
# GROUP_drift_testorg array in run-tests.sh.

# ── Test: drift-report.sh refuses to report on a partial read (#81) ────────
#
# The bug: six repos were reported as missing their AGENTS.md marker, and then
# as drift-detected, because fetch_file_content returned fewer bytes than the
# file actually has. A short read and a genuine absence are indistinguishable
# downstream -- both are just a string without the marker in it -- so every
# column in those rows was wrong and the report published them with no hint.
#
# The fix verifies the decode against the API's own `size`. This drives that
# path with MOCK_TRUNCATE_CONTENTS, which serves a short body while still
# declaring the honest size.
#
# NOTE the negative control. A test that only asserts the truncated case fails
# would ALSO pass if fetch_file_content were broken outright and returned
# nothing for anyone, so the same fixture runs untruncated first and must
# produce a normal report. Without that, this cannot tell "the guard works"
# from "the fetch is dead".
test_drift_report_partial_read() {
    echo ""
    echo "=== Test: drift-report.sh (refuses to report on a partial read, #81) ==="

    local rpt="$TEST_DIR/drift-partial-read.md"

    local control
    control=$(
        GITHUB_REPOSITORY_OWNER=testorg \
        MOCK_BARE_DIR="$TEST_DIR/bare" \
        REPOS_YML="$TEST_DIR/repos.yml" \
        DRIFT_REPORT_OUTPUT="$rpt" \
        PATH="$TEST_DIR/bin:$PATH" \
        "$REPO_ROOT/scripts/drift-report.sh" 2>&1
    ) || true

    # Scope to TABLE ROWS. The legend also names every status, so an
    # unscoped `grep -q fetch-failed` matches this document unconditionally --
    # an assertion that cannot fail, which is the exact defect this test exists
    # to catch. Rows start '| [`owner/repo`](...'; legend entries do not.
    local ctl_ok
    ctl_ok=$(grep -cE '^\| \[`[^`]+`\].*\*\*up-to-date\*\*' "$rpt" || true)
    if [[ "$ctl_ok" -gt 0 ]] &&
       ! grep -qE '^\| \[`[^`]+`\].*fetch-failed' "$rpt"; then
        pass "partial read (control): untruncated run produces up-to-date rows and flags nothing"
    else
        fail "partial read (control): expected up-to-date rows and no fetch-failed row (got $ctl_ok up-to-date)"
    fi

    if ! echo "$control" | grep -q '::error::.*partial read'; then
        pass "partial read (control): no spurious ::error:: on a complete fetch"
    else
        fail "partial read (control): complete fetch wrongly flagged as partial"
    fi

    # Same fixtures, truncated. 200 base64 chars decodes to ~150 bytes: far
    # short of any AGENTS.md, and short of the marker.
    local out
    out=$(
        MOCK_TRUNCATE_CONTENTS=200 \
        GITHUB_REPOSITORY_OWNER=testorg \
        MOCK_BARE_DIR="$TEST_DIR/bare" \
        REPOS_YML="$TEST_DIR/repos.yml" \
        DRIFT_REPORT_OUTPUT="$rpt" \
        PATH="$TEST_DIR/bin:$PATH" \
        "$REPO_ROOT/scripts/drift-report.sh" 2>&1
    ) || true

    if grep -qE '^\| \[`[^`]+`\].*fetch-failed' "$rpt"; then
        pass "partial read: the row reports fetch-failed instead of a guessed status"
    else
        fail "partial read: expected a fetch-failed row, got none"
    fi

    # The invariant, rather than a named fixture: a partial read must never
    # produce a CONFIDENT verdict. Naming a repo is brittle here -- which
    # fixtures carry an AGENTS.md depends on which sync tests have run, and a
    # fixture small enough that a 200-char truncation is a no-op fetches whole
    # and may legitimately drift. What must hold regardless is that no row
    # claims to have compared a file it did not receive.
    #
    # This has teeth because the control run above produces up-to-date rows for
    # every fixture: if the guard stopped working, they would reappear here.
    local up_to_date
    # `\*\*up-to-date\*\*`, not `up-to-date`: the status cell is bolded and the
    # repo NAME is not -- and one fixture is called `repo-up-to-date-no-claude`,
    # so a bare substring match reads a status off the repo's name.
    up_to_date=$(grep -cE '^\| \[`[^`]+`\].*\*\*up-to-date\*\*' "$rpt" || true)
    if [[ "$up_to_date" -eq 0 ]]; then
        pass "partial read: no row claims up-to-date off a short read"
    else
        fail "partial read: $up_to_date row(s) claimed up-to-date from a partial fetch -- the #81 cascade is back; rows: $(grep -E '^\| \[`[^`]+`\].*\*\*up-to-date\*\*' "$rpt" | sed 's/](http[^)]*)//' | tr '\n' ' ')"
    fi

    if echo "$out" | grep -q '::error::.*refusing to report on a partial read'; then
        pass "partial read: emits a loud ::error:: naming both byte counts"
    else
        fail "partial read: the short read was silent -- no ::error:: annotation"
    fi

    # Restore a clean report for any test that runs after this one. Its output
    # goes under $TEST_DIR: the default is the repo root, where the report and
    # its sidecars would be left for `git add -A` to commit (#547).
    (
        GITHUB_REPOSITORY_OWNER=testorg \
        DRIFT_REPORT_OUTPUT="$TEST_DIR/drift-restore.md" \
        MOCK_BARE_DIR="$TEST_DIR/bare" \
        REPOS_YML="$TEST_DIR/repos.yml" \
        PATH="$TEST_DIR/bin:$PATH" \
        "$REPO_ROOT/scripts/drift-report.sh" >/dev/null 2>&1
    ) || true
}

# The skills half of the same contract, and the reason the offline gate
# (scripts/check-registry.js) is not enough on its own: that one can only
# assert the two keys do not CONTRADICT each other. Whether they together still
# COVER the account is a discovery question, and discovery happens here.
test_drift_report_skills_classification() {
    echo ""
    echo "=== Test: drift-report.sh (skills-bootstrap classification) ==="

    # Drop one repo from the complement — the state a newly created repo is in,
    # and the state this whole mechanism exists to make visible. Anchored on
    # the flow-mapping spelling so the edit cannot reach cron_coverage, which
    # names the same repo.
    sed '/{repo: repo-with-sync, reason: test fixture}/d' "$TEST_DIR/repos.yml" \
        > "$TEST_DIR/repos-unskilled.yml"

    # A no-op sed would make every assertion below pass against an unmodified
    # file, which is the shape of a test that proves nothing.
    if diff -q "$TEST_DIR/repos.yml" "$TEST_DIR/repos-unskilled.yml" >/dev/null; then
        fail "drift report: the unclassified-skills fixture did not change repos.yml"
        return
    fi

    local rpt="$TEST_DIR/drift-unskilled.md"
    local side="$TEST_DIR/drift-unskilled-skills-unclassified.txt"
    local output
    output=$(
        GITHUB_REPOSITORY_OWNER=testorg \
        MOCK_BARE_DIR="$TEST_DIR/bare" \
        REPOS_YML="$TEST_DIR/repos-unskilled.yml" \
        DRIFT_REPORT_OUTPUT="$rpt" \
        PATH="$TEST_DIR/bin:$PATH" \
        "$REPO_ROOT/scripts/drift-report.sh" 2>&1
    ) || true
    echo "$output" > "$TEST_DIR/drift-unskilled-output.txt"

    assert_contains "$rpt" "Unclassified for skills-bootstrap (1)" \
        "drift skills: an unclassified repo is counted"
    assert_contains "$rpt" "testorg/repo-with-sync" \
        "drift skills: the unclassified repo is named"
    assert_contains "$rpt" "skills_bootstrap.out_of_scope" \
        "drift skills: the finding says which keys resolve it"
    assert_contains "$TEST_DIR/drift-unskilled-output.txt" "1 repo(s) unclassified for skills-bootstrap" \
        "drift skills: the run log surfaces the count too"

    # A repo classified under EITHER key must not be swept in with it — one
    # control per key, because a predicate that had stopped reading one of them
    # would still satisfy the other.
    if grep -q '^> - `testorg/repo-no-sync`' "$rpt"; then
        fail "drift skills: an out_of_scope repo was reported unclassified"
    else
        pass "drift skills (control): an out_of_scope repo is not flagged"
    fi
    if grep -q '^> - `testorg/repo-adopted`' "$rpt"; then
        fail "drift skills: an allowlisted repo was reported unclassified"
    else
        pass "drift skills (control): an allowlisted repo is not flagged"
    fi

    # THE SIDECAR, which is what a workflow reads. A report a human has to open
    # is not a notification, and a scheduled run notifies nobody.
    if [[ -f "$side" ]] && grep -qxF -- "testorg/repo-with-sync" "$side"; then
        pass "drift skills: the sidecar names the repo for a reader that is not a person"
    else
        fail "drift skills: the sidecar names the repo for a reader that is not a person — $(cat "$side" 2>/dev/null | tr '\n' ' ')"
    fi

    # ── CONTROL: the same run against the UNMODIFIED registry writes the
    # sidecar and leaves it EMPTY. Without this, a script that never wrote the
    # file at all would pass every assertion above, and "absent" would come to
    # mean "nothing found" — the exact conflation the file is written
    # unconditionally to prevent.
    local crpt="$TEST_DIR/drift-skilled.md"
    local cside="$TEST_DIR/drift-skilled-skills-unclassified.txt"
    GITHUB_REPOSITORY_OWNER=testorg \
    MOCK_BARE_DIR="$TEST_DIR/bare" \
    REPOS_YML="$TEST_DIR/repos.yml" \
    DRIFT_REPORT_OUTPUT="$crpt" \
    PATH="$TEST_DIR/bin:$PATH" \
    "$REPO_ROOT/scripts/drift-report.sh" >/dev/null 2>&1 || true

    if [[ -f "$cside" ]]; then
        pass "drift skills (control): the sidecar is written even with nothing to report"
    else
        fail "drift skills (control): the sidecar is written even with nothing to report — it is absent, so absence cannot mean 'clean'"
    fi
    if [[ -f "$cside" && ! -s "$cside" ]]; then
        pass "drift skills (control): and it is empty when every repo is classified"
    else
        fail "drift skills (control): and it is empty when every repo is classified — got: $(cat "$cside" 2>/dev/null | tr '\n' ' ')"
    fi
    assert_not_contains "$crpt" "Unclassified for skills-bootstrap" \
        "drift skills (control): a fully classified fleet says nothing at all"
}

# ── Test 4b2: registry names discovery did not return (the orphan direction)
#
# #94 flags a DISCOVERED repo the registry classifies under neither key. This
# is the reverse: a name repos.yml still CLAIMS that discovery no longer
# returns. Three civic-* repos were deleted from GitHub and sat in this fleet's
# configuration for weeks; nothing enumerated in that direction, so nothing
# said so, and a propagation verifier seeded from that configuration counted
# them as live consumers and reported them as missing text they could not
# possibly have had. `scripts/check-registry.js` cannot catch it: it is offline
# by design, and this needs the network.
#
# The union is taken from the RAW discovery output — before $SELF_REPO is
# dropped and before the `exclude:` filter runs — which is what the
# `_agent-guidance` and `repo-excluded` controls below measure. Both are
# registry names the per-repo loop never visits, and both are really there.
test_drift_report_registry_orphan() {
    echo ""
    echo "=== Test: drift-report.sh (registry names discovery did not return) ==="

    write_orphan_registry "$TEST_DIR/repos-orphan.yml" yes

    local rpt="$TEST_DIR/drift-orphan.md"
    local side="$TEST_DIR/drift-orphan-skills-orphans.txt"
    local output
    output=$(
        GITHUB_REPOSITORY_OWNER=testorg \
        MOCK_BARE_DIR="$TEST_DIR/bare" \
        REPOS_YML="$TEST_DIR/repos-orphan.yml" \
        DRIFT_REPORT_OUTPUT="$rpt" \
        PATH="$TEST_DIR/bin:$PATH" \
        "$REPO_ROOT/scripts/drift-report.sh" 2>&1
    ) || true
    echo "$output" > "$TEST_DIR/drift-orphan-output.txt"

    assert_contains "$rpt" "Registry names discovery did not return (2)" \
        "drift orphan: both halves of the registry are read — the count says two"
    # Scoped to the FINDING LINE, not the document: an unscoped needle here
    # would also be satisfied by a table row or a legend entry naming it.
    assert_contains "$rpt" '> - `repo-vanished`' \
        "drift orphan: an out_of_scope name nothing returned is named"
    assert_contains "$rpt" '> - `repo-allowlisted-gone`' \
        "drift orphan: an allowlisted name nothing returned is named"
    assert_contains "$TEST_DIR/drift-orphan-output.txt" \
        "2 registry name(s) discovery did not return" \
        "drift orphan: the run log surfaces the count too"

    # THE FINDING IS "A NAME TO LOOK AT", NEVER "DELETED". A private repo this
    # run's credential cannot see is indistinguishable from a removed one — the
    # 404-means-not-authorised ambiguity — so the innocent reading has to travel
    # in the line itself, where whoever reads the nudge will see it.
    local orphan_lines
    orphan_lines=$(grep -F -e 'repo-vanished' -e 'repo-allowlisted-gone' "$rpt" || true)
    if grep -qF -- "private, renamed, transferred, or unreadable" <<<"$orphan_lines"; then
        pass "drift orphan: the finding states the innocent explanation in the line itself"
    else
        fail "drift orphan: the finding states the innocent explanation in the line itself — got: $orphan_lines"
    fi
    if grep -qi -- "delet" <<<"$orphan_lines"; then
        fail "drift orphan: the finding concluded 'deleted', which this run cannot establish"
    else
        pass "drift orphan: the finding never concludes 'deleted'"
    fi

    # THE SIDECAR, which is what the workflow reads. Its own file, not the
    # unclassified one: the two findings resolve differently and close
    # independently.
    if [[ -f "$side" ]] && grep -qxF -- "repo-vanished" "$side" \
       && grep -qxF -- "repo-allowlisted-gone" "$side"; then
        pass "drift orphan: the sidecar names both, for a reader that is not a person"
    else
        fail "drift orphan: the sidecar names both — got: $(cat "$side" 2>/dev/null | tr '\n' ' ')"
    fi

    # CONTROLS, one per way a registry name can be present in the account and
    # still absent from the FILTERED list the per-repo loop walks. Taking the
    # union from that list instead of from raw discovery reports both of these
    # as orphans, and both are sitting right there in the mock owner.
    if grep -qxF -- "_agent-guidance" "$side"; then
        fail "drift orphan: the self repo was reported as an orphan — the union was taken after \$SELF_REPO was dropped"
    else
        pass "drift orphan (control): the self repo, discovered but never looped over, is not an orphan"
    fi
    if grep -qxF -- "repo-excluded" "$side"; then
        fail "drift orphan: a repos.yml-excluded repo was reported as an orphan — the union was taken after the exclude filter"
    else
        pass "drift orphan (control): an excluded repo, discovered but never looped over, is not an orphan"
    fi
    if grep -qxF -- "repo-with-sync" "$side"; then
        fail "drift orphan: an ordinary discovered repo was reported as an orphan"
    else
        pass "drift orphan (control): an ordinary discovered repo is not an orphan"
    fi
    if grep -qxF -- "placeholder-never-discovered" "$side"; then
        fail "drift orphan: a cron_coverage name was swept in — that key lists forks and a third owner discovery can never reach"
    else
        pass "drift orphan (control): a name only cron_coverage claims is not an orphan"
    fi

    # ── CONTROL: a registry every name of which was discovered writes the
    # sidecar and leaves it EMPTY, so "absent" cannot come to mean "clean".
    write_orphan_registry "$TEST_DIR/repos-orphan-clean.yml" no

    local crpt="$TEST_DIR/drift-orphan-clean.md"
    local cside="$TEST_DIR/drift-orphan-clean-skills-orphans.txt"
    GITHUB_REPOSITORY_OWNER=testorg \
    MOCK_BARE_DIR="$TEST_DIR/bare" \
    REPOS_YML="$TEST_DIR/repos-orphan-clean.yml" \
    DRIFT_REPORT_OUTPUT="$crpt" \
    PATH="$TEST_DIR/bin:$PATH" \
    "$REPO_ROOT/scripts/drift-report.sh" >/dev/null 2>&1 || true

    if [[ -f "$cside" && ! -s "$cside" ]]; then
        pass "drift orphan (control): the sidecar is written and empty when the registry claims nothing extra"
    else
        fail "drift orphan (control): the sidecar is written and empty when the registry claims nothing extra — $([[ -f "$cside" ]] && echo "got: $(cat "$cside" | tr '\n' ' ')" || echo "it is absent")"
    fi
    assert_not_contains "$crpt" "Registry names discovery did not return" \
        "drift orphan (control): a registry with no orphans says nothing at all"
}

# ── Test 4b3: the union spans the owners, and is not rebuilt per owner ─────
#
# `drift-report.sh` loops per SYNC_OWNERS entry and `repo_list_raw` is
# per-owner, so the obvious placement — inside that loop — reads every repo
# belonging to the OTHER owner as an orphan. Measured against these fixtures
# before the fix: a single-org run reported 5 spurious orphans.
#
# Both directions are asserted, because only the pair is a measurement. The
# single-owner run is the positive control: `repo-owner2-only` really was not
# discovered there, so it IS a finding, and the two-owner run's silence about
# it is therefore the union working rather than the check being asleep.
test_drift_report_registry_orphan_multi_owner() {
    echo ""
    echo "=== Test: drift-report.sh (the orphan union spans owners) ==="

    write_orphan_registry "$TEST_DIR/repos-orphan-multi.yml" yes repo-owner2-only

    local one_side="$TEST_DIR/drift-orphan-one-owner-skills-orphans.txt"
    GITHUB_REPOSITORY_OWNER=testorg \
    MOCK_BARE_DIR="$TEST_DIR/bare" \
    REPOS_YML="$TEST_DIR/repos-orphan-multi.yml" \
    DRIFT_REPORT_OUTPUT="$TEST_DIR/drift-orphan-one-owner.md" \
    PATH="$TEST_DIR/bin:$PATH" \
    "$REPO_ROOT/scripts/drift-report.sh" >/dev/null 2>&1 || true

    if grep -qxF -- "repo-owner2-only" "$one_side" 2>/dev/null; then
        pass "drift orphan (control): scanning only testorg, testorg2's repo IS a finding"
    else
        fail "drift orphan (control): scanning only testorg, testorg2's repo IS a finding — so the two-owner assertion below would prove nothing"
    fi

    local both_side="$TEST_DIR/drift-orphan-both-owners-skills-orphans.txt"
    local both_rpt="$TEST_DIR/drift-orphan-both-owners.md"
    SYNC_OWNERS="testorg testorg2" \
    MOCK_BARE_DIR="$TEST_DIR/bare" \
    REPOS_YML="$TEST_DIR/repos-orphan-multi.yml" \
    DRIFT_REPORT_OUTPUT="$both_rpt" \
    PATH="$TEST_DIR/bin:$PATH" \
    "$REPO_ROOT/scripts/drift-report.sh" >/dev/null 2>&1 || true

    if grep -qxF -- "repo-owner2-only" "$both_side" 2>/dev/null; then
        fail "drift orphan: a repo held by the SECOND owner was reported as an orphan — the union is being rebuilt per owner"
    else
        pass "drift orphan: a repo held by the second owner is not an orphan once both owners are scanned"
    fi

    # And the alarm is still armed in the same run: a name neither owner holds
    # is still reported, so the silence above is about that name only.
    if grep -qxF -- "repo-vanished" "$both_side" 2>/dev/null; then
        pass "drift orphan: a name neither owner returned is still reported in the same run"
    else
        fail "drift orphan: a name neither owner returned is still reported in the same run — got: $(cat "$both_side" 2>/dev/null | tr '\n' ' ')"
    fi
    assert_contains "$both_rpt" "Registry names discovery did not return (2)" \
        "drift orphan: the two-owner run counts only what neither owner returned"
}

# ── Test 4b4: a partial enumeration concludes nothing ──────────────────────
#
# The expensive form of the 404-means-not-authorised ambiguity. An owner whose
# listing failed contributes NO names to the union, so every repo it holds
# looks orphaned — an alarm that would name an entire owner's fleet as
# suspect on the one night its App installation was missing.
#
# So the check does not run at all when any owner went unread, and its sidecar
# is WITHHELD rather than written empty: an empty sidecar is this script saying
# it looked and found nothing, which the nudge step reads as "close the issue".
# Absent is the only spelling of "concluded nothing" the workflow already
# handles correctly.
test_drift_report_registry_orphan_owner_failure() {
    echo ""
    echo "=== Test: drift-report.sh (a failed owner listing concludes no orphans) ==="

    write_orphan_registry "$TEST_DIR/repos-orphan-fail.yml" yes

    # CONTROL FIRST, on the same fixture: without the failing owner these names
    # are reported. Otherwise a check that never fires at all passes this test.
    local ok_side="$TEST_DIR/drift-orphan-fail-control-skills-orphans.txt"
    GITHUB_REPOSITORY_OWNER=testorg \
    MOCK_BARE_DIR="$TEST_DIR/bare" \
    REPOS_YML="$TEST_DIR/repos-orphan-fail.yml" \
    DRIFT_REPORT_OUTPUT="$TEST_DIR/drift-orphan-fail-control.md" \
    PATH="$TEST_DIR/bin:$PATH" \
    "$REPO_ROOT/scripts/drift-report.sh" >/dev/null 2>&1 || true

    if [[ -s "$ok_side" ]]; then
        pass "drift orphan (control): the same fixture DOES report orphans when every owner was read"
    else
        fail "drift orphan (control): the same fixture DOES report orphans when every owner was read — so the assertions below would prove nothing"
    fi

    local rpt="$TEST_DIR/drift-orphan-fail.md"
    local side="$TEST_DIR/drift-orphan-fail-skills-orphans.txt"
    local out="$TEST_DIR/drift-orphan-fail-output.txt"
    local exit_code=0

    SYNC_OWNERS="failorg testorg" \
    MOCK_BARE_DIR="$TEST_DIR/bare" \
    REPOS_YML="$TEST_DIR/repos-orphan-fail.yml" \
    DRIFT_REPORT_OUTPUT="$rpt" \
    PATH="$TEST_DIR/bin:$PATH" \
    "$REPO_ROOT/scripts/drift-report.sh" > "$out" 2>&1 || exit_code=$?

    assert_not_contains "$rpt" "Registry names discovery did not return" \
        "drift orphan: an owner nobody could list means no orphan finding is published"
    if [[ -f "$side" ]]; then
        fail "drift orphan: the sidecar was written on a partial enumeration — an empty one reads as 'looked, found nothing' and closes the nudge"
    else
        pass "drift orphan: the sidecar is withheld on a partial enumeration, so nothing is concluded"
    fi
    assert_contains "$out" "registry-orphan check skipped" \
        "drift orphan: the run log says why the check did not run"
    # The cron-coverage sidecar has the same exposure: the unread owner's
    # repos were never classified, so an empty file would close its nudge.
    if [[ -f "$TEST_DIR/drift-orphan-fail-cron-unclassified.txt" ]]; then
        fail "drift orphan: the cron sidecar was written on a partial enumeration"
    else
        pass "drift orphan: the cron sidecar is withheld on a partial enumeration too"
    fi
    if [[ -f "$TEST_DIR/drift-orphan-fail-control-cron-unclassified.txt" ]]; then
        pass "drift orphan (control): the cron sidecar IS written when every owner was read"
    else
        fail "drift orphan (control): the cron sidecar IS written when every owner was read — so the withholding assertion proves nothing"
    fi

    # Unchanged from the owner-failure test this borrows its fixture shape
    # from: the report still publishes, so failing here would suppress it.
    if [[ $exit_code -eq 0 ]]; then
        pass "drift orphan: exits 0 so the report still publishes"
    else
        fail "drift orphan: exits 0 so the report still publishes — got $exit_code"
    fi
}

# The drift_testorg group must leave the working tree as it found it (#547): a test that
# ran scripts/drift-report.sh without DRIFT_REPORT_OUTPUT wrote the report and
# its sidecars into the repo root, and a worker PR committed one. These two
# bracket the group. `--ignored` is part of the snapshot because a gitignored
# leftover is as wrong as an untracked one; it just does not show in a plain
# `git status --porcelain`.
test_drift_tree_baseline() {
    DRIFT_TREE_BASELINE="$(git -C "$REPO_ROOT" status --porcelain --ignored 2>/dev/null | LC_ALL=C sort)"
}

test_drift_tree_clean() {
    echo ""
    echo "TEST: the drift_testorg group leaves the working tree unchanged"
    local after
    after="$(git -C "$REPO_ROOT" status --porcelain --ignored 2>/dev/null | LC_ALL=C sort)"
    if [[ "$after" == "$DRIFT_TREE_BASELINE" ]]; then
        pass "drift_testorg group: git status --porcelain --ignored is unchanged"
    else
        fail "drift_testorg group: left files in the working tree: $(diff <(printf '%s\n' "$DRIFT_TREE_BASELINE") <(printf '%s\n' "$after") | grep '^>' | tr '\n' ' ')"
    fi
}
