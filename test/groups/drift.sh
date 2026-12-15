# shellcheck shell=bash
# The drift group's tests, sourced by test/run-tests.sh, which owns the
# fixtures, helpers and globals they use. Split out of run-tests.sh by
# scripts/split-run-tests.py (#757 H9); the group's run order is its
# GROUP_drift array in run-tests.sh.

test_sync_multi_owner() {
    echo ""
    echo "=== Test: sync.sh (SYNC_OWNERS multi-owner) ==="

    # test_sync_full (run earlier) direct-pushed to the testorg bare repos'
    # main, mutating shared state. Restore the pristine bares so this run
    # re-syncs every repo from the pre-sync baseline and "8 synced" holds.
    reset_bare_repos

    local pr_log="$TEST_DIR/pr-creations-multi.log"
    rm -f "$pr_log"

    local output
    output=$(
        SYNC_OWNERS="testorg testorg2" \
        MOCK_BARE_DIR="$TEST_DIR/bare" \
        MOCK_PR_LOG="$pr_log" \
        REPOS_YML="$TEST_DIR/repos.yml" \
        PATH="$TEST_DIR/bin:$PATH" \
        "$REPO_ROOT/scripts/sync.sh" 2>&1
    ) || true

    echo "$output" > "$TEST_DIR/sync-multi-output.txt"

    assert_contains "$TEST_DIR/sync-multi-output.txt" "Scanning repos for: testorg" "multi-owner: scans testorg"
    assert_contains "$TEST_DIR/sync-multi-output.txt" "Scanning repos for: testorg2" "multi-owner: scans testorg2"
    assert_contains "$TEST_DIR/sync-multi-output.txt" "=== testorg2/repo-owner2-only ===" "multi-owner: processes testorg2's repo"
    assert_not_contains "$TEST_DIR/sync-multi-output.txt" "=== testorg2/_agent-guidance ===" "multi-owner: excludes self repo for testorg2"
    assert_contains "$TEST_DIR/sync-multi-output.txt" "repo-with-sync" "multi-owner: still processes testorg's repos"

    # Every repo is unprotected, so the sync direct-pushes to main — no PRs.
    assert_not_contains "$pr_log" "pr-created" "multi-owner: all repos direct-pushed (no PRs created)"

    assert_contains "$TEST_DIR/sync-multi-output.txt" "8 synced" "multi-owner: sync reports 8 synced"
    assert_contains "$TEST_DIR/sync-multi-output.txt" "0 failed" "multi-owner: sync reports 0 failed"
}

test_sync_per_owner_token() {
    echo ""
    echo "=== Test: sync.sh (per-owner token resolution & restoration) ==="

    # Reset branches from prior tests so each sync.sh invocation below can
    # push a clean branch again (see test_sync_multi_owner for why this is
    # needed).
    for bare in "$TEST_DIR"/bare/testorg_* "$TEST_DIR"/bare/testorg2_*; do
        git -C "$bare" branch -D agents-md-sync/update >/dev/null 2>&1 || true
    done

    # Case 1: a per-owner token set for the SECOND owner (testorg2) only,
    # plus a base GH_TOKEN. testorg (no per-owner token of its own) must
    # fall back to the base token silently — it must not log per-owner
    # usage. Exact-line match (grep -x), not the shared assert_contains
    # substring helper: "testorg" is a literal prefix of "testorg2", so a
    # substring search for testorg's log line would spuriously match
    # testorg2's "Using per-owner token for testorg2" line too.
    local out1="$TEST_DIR/sync-token-case1.txt"
    local output1
    output1=$(
        SYNC_OWNERS="testorg testorg2" \
        GH_TOKEN="base-token" \
        GH_TOKEN_TESTORG2="testorg2-token" \
        MOCK_BARE_DIR="$TEST_DIR/bare" \
        REPOS_YML="$TEST_DIR/repos.yml" \
        PATH="$TEST_DIR/bin:$PATH" \
        "$REPO_ROOT/scripts/sync.sh" 2>&1
    ) || true
    echo "$output1" > "$out1"

    if grep -qxF "  Using per-owner token for testorg2" "$out1"; then
        pass "per-owner token: testorg2 uses its own token"
    else
        fail "per-owner token: testorg2 uses its own token"
    fi
    if grep -qxF "  Using per-owner token for testorg" "$out1"; then
        fail "per-owner token: testorg (no per-owner token) does not claim one"
    else
        pass "per-owner token: testorg (no per-owner token) does not claim one"
    fi

    # Reset branches again for the second invocation below.
    for bare in "$TEST_DIR"/bare/testorg_* "$TEST_DIR"/bare/testorg2_*; do
        git -C "$bare" branch -D agents-md-sync/update >/dev/null 2>&1 || true
    done

    # Case 2 (restoration): a per-owner token set for the FIRST owner
    # (testorg) only. testorg2's iteration must not reuse testorg's
    # token — testorg2 has none of its own, so it must fall back to the
    # base token instead of leaking testorg's token across iterations.
    local out2="$TEST_DIR/sync-token-case2.txt"
    local output2
    output2=$(
        SYNC_OWNERS="testorg testorg2" \
        GH_TOKEN="base-token" \
        GH_TOKEN_TESTORG="testorg-token" \
        MOCK_BARE_DIR="$TEST_DIR/bare" \
        REPOS_YML="$TEST_DIR/repos.yml" \
        PATH="$TEST_DIR/bin:$PATH" \
        "$REPO_ROOT/scripts/sync.sh" 2>&1
    ) || true
    echo "$output2" > "$out2"

    if grep -qxF "  Using per-owner token for testorg" "$out2"; then
        pass "per-owner token restoration: first owner (testorg) uses its own token"
    else
        fail "per-owner token restoration: first owner (testorg) uses its own token"
    fi
    if grep -qxF "  Using per-owner token for testorg2" "$out2"; then
        fail "per-owner token restoration: second owner (testorg2) does not reuse testorg's token"
    else
        pass "per-owner token restoration: second owner (testorg2) does not reuse testorg's token"
    fi
}

test_drift_report() {
    echo ""
    echo "=== Test: drift-report.sh ==="

    local rpt="$TEST_DIR/drift-report-full.md"

    local output
    output=$(
        GITHUB_REPOSITORY_OWNER=testorg \
        MOCK_BARE_DIR="$TEST_DIR/bare" \
        REPOS_YML="$TEST_DIR/repos.yml" \
        DRIFT_REPORT_OUTPUT="$rpt" \
        PATH="$TEST_DIR/bin:$PATH" \
        "$REPO_ROOT/scripts/drift-report.sh" 2>&1
    ) || true

    echo "$output" > "$TEST_DIR/drift-output.txt"

    assert_contains "$rpt" "# AGENTS.md Drift Report" "drift report has title"
    assert_contains "$rpt" "repo-with-sync" "drift report includes repo-with-sync"
    assert_contains "$rpt" "repo-no-sync" "drift report includes repo-no-sync"
    assert_contains "$rpt" "repo-with-existing" "drift report includes repo-with-existing"
    assert_contains "$rpt" "Status legend" "drift report has legend"
    assert_contains "$rpt" "Organization:" "drift report shows org"
    assert_contains "$rpt" "7 repo(s) scanned" "drift report shows repo count"
    assert_not_contains "$rpt" "_agent-guidance" "drift report excludes self"
    assert_not_contains "$rpt" "repo-excluded" "drift report excludes repos.yml-excluded repo"

    # ── The Status column, which until 2026-08-28 nothing asserted ────────
    #
    # That absence is how an unanchored `sed` address survived: it matched the
    # managed block's BEGIN header (which quotes the marker verbatim) on line 1
    # and deleted to EOF, so `current_managed` was always EMPTY, so EVERY repo
    # compared unequal and reported drift-detected. The report was structurally
    # incapable of printing up-to-date, and all 18 rows of the 2026-08-27 run
    # said drift-detected. The suite ran green throughout, because it only ever
    # asserted that repo NAMES and headings appeared.
    #
    # A fixture that IS in sync must therefore say so. This is the assertion
    # that can fail; the name checks above cannot.
    assert_row_contains "$rpt" "repo-up-to-date-no-claude" "**up-to-date**" \
        "drift report: an in-sync repo reports up-to-date, not drift"

    # And an empty open-PR list must render as "none". `.[0].number` over `[]`
    # produces the literal string "null", which is non-empty — so every repo
    # showed `#null` in the Open PR column AND had its real status overwritten
    # by **pr-open**, hiding genuine drift behind a phantom pull request.
    if ! grep -qF -- '#null' "$rpt"; then
        pass "drift report: an empty PR list renders as none, not #null"
    else
        fail "drift report: an empty PR list rendered as #null; rows: $(grep -F -- '#null' "$rpt" | sed 's/](http[^)]*)//' | tr '\n' ' ')"
    fi

    # CLAUDE.md bridge column
    assert_contains "$rpt" "CLAUDE.md bridge" "drift report has CLAUDE.md bridge column"
    assert_row_contains "$rpt" "repo-with-existing" "bridge-ok" "drift report: repo-with-existing is bridge-ok"
    assert_row_contains "$rpt" "repo-with-claude-md" "**no-import**" "drift report: repo-with-claude-md is no-import"
    assert_row_contains "$rpt" "repo-fix-claude" "**no-import**" "drift report: repo-fix-claude is no-import"
    assert_row_contains "$rpt" "repo-no-sync" "missing" "drift report: repo-no-sync bridge is missing"
    assert_contains "$rpt" "CLAUDE.md bridge legend" "drift report has CLAUDE.md bridge legend"

    # Cron-coverage classification: the fixture repos.yml classifies every mock
    # repo, so the report must say NOTHING. Asserted here rather than only in
    # the flagging test because a check that fires on a fully-classified fleet
    # is noise nobody would read twice.
    assert_not_contains "$rpt" "Unclassified for cron coverage" \
        "drift report: a fully classified fleet raises nothing"
}

# ── Test 4h: a read that FAILED is not a file that is ABSENT ──────────────
#
# `gh api ... || return 0` said it was, and that is one return statement
# standing between a credential fault and the whole #81 cascade: for a 401, a
# 403, a rate limit, a 5xx, a DNS or TLS failure, `fetch_file_content` handed
# back an empty string and exit 0, so every caller's `rc != 0` branch was blind
# to the entire class and the row published `missing`, `no-lock`, **no-entry**
# and **blocked** as confident verdicts about files nobody had seen.
#
# MOCK_CONTENTS_HTTP_FAIL answers EVERY contents path for this repo with a 403,
# which is exactly the shape of an App that lost Contents permission mid-run —
# so this leg is also the general check on the function's contract: a non-404
# must return 2, at every call site, not 0 with an empty stdout.
test_drift_report_contents_unreadable() {
    echo ""
    echo "=== Test: drift-report.sh (every contents read fails, not 404) ==="

    local out="$TEST_DIR/drift-contents-403.txt"
    local rpt="$TEST_DIR/drift-contents-403.md"

    # See the sync leg's note on MOCK_CONTENTS_STDERR_PRENOTICE: it is what
    # makes gh's stderr more than one line long, and so what gives the scoped
    # assertion below something to be wrong about.
    GITHUB_REPOSITORY_OWNER=sfailorg \
    MOCK_BARE_DIR="$TEST_DIR/bare" \
    MOCK_CONTENTS_HTTP_FAIL="sfailorg_repo-sync-yml" \
    MOCK_CONTENTS_STDERR_PRENOTICE="sfailorg_repo-sync-yml" \
    REPOS_YML="$TEST_DIR/repos.yml" \
    DRIFT_REPORT_OUTPUT="$rpt" \
    PATH="$TEST_DIR/bin:$PATH" \
    "$REPO_ROOT/scripts/drift-report.sh" > "$out" 2>&1 || true

    assert_contains "$out" "refusing to report it as one" \
        "drift 403: the run refuses to call an unreadable file an absent one"
    assert_scoped_line "$out" "the contents read failed" "HTTP 403" \
        "drift 403: the ::error:: quotes gh's own status line"
    assert_scoped_line_lacks "$out" "the contents read failed" "token expires" \
        "drift 403: the ::error:: names the status, not the notice ahead of it"
    assert_row_contains "$rpt" "repo-sync-yml" "**fetch-failed**" \
        "drift 403: the row's Status is fetch-failed"
    # The confident verdicts a 0-with-empty-stdout return used to publish, for
    # the call sites THIS fixture actually reaches.
    assert_row_lacks_cell "$rpt" "repo-sync-yml" "**no-agents-md**" \
        "drift 403: it does NOT report the repo as having no AGENTS.md"
    assert_row_lacks_cell "$rpt" "repo-sync-yml" "missing" \
        "drift 403: it does NOT report the CLAUDE.md bridge as missing"
    # No `no-lock` assertion, for the same reason the skills.lock leg of
    # test_drift_report_partial_read_per_file carries none, one column over:
    # that verdict is assigned only inside `elif bootstrap_allowlisted`, and
    # this repo is not on the fixture repos.yml's `skills_bootstrap.repos`, so
    # the branch is unreachable for it whatever fetch_file_content returns.
    # Measured by restoring the pre-#81 `return 0` in fetch_file_content: every
    # other assertion in this test fails and a `no-lock` guard sails through.
    # The lock call site's #81 contract is asserted where it IS reachable — the
    # **degraded** case in the per-file test.
    assert_row_contains "$rpt" "repo-sync-yml" "?" \
        "drift 403: the columns those files feed are withheld"

    # The CONTROL: the same repo with nothing injected must produce a confident
    # row, or the assertions above would hold for a report that fetch-fails
    # everything.
    local ctl="$TEST_DIR/drift-contents-control.md"
    GITHUB_REPOSITORY_OWNER=sfailorg \
    MOCK_BARE_DIR="$TEST_DIR/bare" \
    REPOS_YML="$TEST_DIR/repos.yml" \
    DRIFT_REPORT_OUTPUT="$ctl" \
    PATH="$TEST_DIR/bin:$PATH" \
    "$REPO_ROOT/scripts/drift-report.sh" > "$TEST_DIR/drift-contents-control.txt" 2>&1 || true
    assert_row_lacks_cell "$ctl" "repo-sync-yml" "**fetch-failed**" \
        "drift 403 (control): the uninjured run publishes a confident row"
}

# ── Test 4i: a `.agents-sync.yml` that arrives whole and will not parse ────
#
# The other door onto the same wrong answer, and the nastier one, because the
# bytes really did all arrive — the byte-count guard above has nothing to say.
# `yq ... 2>/dev/null || true` inside a process substitution threw away BOTH
# halves of the status (the one process substitution swallows by design, and
# the one `|| true` discards on top), so an unparseable file collapsed to an
# empty section list. `expected` was then built from zero sections, diffed
# against an AGENTS.md that is in fact correct, and the row published
# **drift-detected**.
test_drift_report_sync_yml_unparseable() {
    echo ""
    echo "=== Test: drift-report.sh (.agents-sync.yml will not parse) ==="

    local out="$TEST_DIR/drift-syncyml-parse.txt"
    local rpt="$TEST_DIR/drift-syncyml-parse.md"

    sync_yaml_fixture_write 'sections: [python
'
    GITHUB_REPOSITORY_OWNER=sfailorg \
    MOCK_BARE_DIR="$TEST_DIR/bare" \
    REPOS_YML="$TEST_DIR/repos.yml" \
    DRIFT_REPORT_OUTPUT="$rpt" \
    PATH="$TEST_DIR/bin:$PATH" \
    "$REPO_ROOT/scripts/drift-report.sh" > "$out" 2>&1 || true

    assert_contains "$out" "yq could not parse it" \
        "drift yml parse: the run says the file would not parse"
    assert_row_contains "$rpt" "repo-sync-yml" "**fetch-failed**" \
        "drift yml parse: the row's Status is fetch-failed"
    assert_row_lacks_cell "$rpt" "repo-sync-yml" "**drift-detected**" \
        "drift yml parse: no drift is declared against a section list that never parsed"
    # This one guards the OTHER mis-fix of the same door, not the historical
    # one, and it is worth saying so because the historical one cannot reach it:
    # the empty-section collapse leaves Sections reading `none`, and `rust`
    # arrives only if somebody decides an unparseable file should fall back to
    # `default_sections`. Measured — replacing the parse-failure arm with
    # `sections=("${DEFAULT_SECTIONS[@]}")` publishes `rust` in the Sections
    # cell and fails exactly this line. The needle is not `none`, which would be
    # the collapse's own wrong answer: `none` is also what the Open PR column
    # holds on every row with no open PR, and assert_row_lacks_cell matches any
    # cell, so it would fail against a correct run.
    assert_row_lacks_cell "$rpt" "repo-sync-yml" "rust" \
        "drift yml parse: Sections does NOT fall back to default_sections"
    assert_row_note_contains "$rpt" "repo-sync-yml" '`.agents-sync.yml`' \
        "drift yml parse: Notes name the file"

    # Put the fixture back for anything that reads it after this.
    sync_yaml_fixture_write 'sections:
  - python
'

    # ── the same file, a yq that PARSES it, and a line on stderr ─────────
    #
    # The third door onto **drift-detected**, and the only one that opens on a
    # run where nothing failed. The two legs above are about a section list the
    # script could not establish; this is about one it established correctly
    # and then had a diagnostic appended to. yq writes to stderr while exiting
    # 0 — the build this repo pins does it for `-j` (see setup_noisy_yq_dir) —
    # so `2>&1` on this capture puts that line in $sections, `expected` is
    # built from a phantom section, and the row this report PUBLISHES is
    # **drift-detected** against an AGENTS.md that is in fact correct.
    #
    # The Sections assertion is the load-bearing one and it is spelled as a
    # WHOLE-CELL match on purpose: the corrupted cell still ends in `python`, so
    # a substring needle would pass against exactly the output this leg exists
    # to forbid.
    setup_noisy_yq_dir
    local nrpt="$TEST_DIR/drift-syncyml-noisy-yq.md"
    GITHUB_REPOSITORY_OWNER=sfailorg \
    MOCK_BARE_DIR="$TEST_DIR/bare" \
    REPOS_YML="$TEST_DIR/repos.yml" \
    DRIFT_REPORT_OUTPUT="$nrpt" \
    PATH="$TEST_DIR/bin-yq-noisy:$TEST_DIR/bin:$PATH" \
    "$REPO_ROOT/scripts/drift-report.sh" > "$TEST_DIR/drift-syncyml-noisy-yq.txt" 2>&1 || true

    assert_row_contains "$nrpt" "repo-sync-yml" "python" \
        "drift noisy yq: the Sections cell is the section list and nothing else"
    assert_row_lacks_cell "$nrpt" "repo-sync-yml" "**drift-detected**" \
        "drift noisy yq: a correct AGENTS.md is not published as drifted"
    assert_row_lacks_cell "$nrpt" "repo-sync-yml" "**fetch-failed**" \
        "drift noisy yq: a noisy but successful parse is not a failed read"
}

# ── Test 4j: the marker is read from a here-string, not through a pipe ─────
#
# Issue #81's actual root cause, and the reason this test runs the same report
# many times instead of once. `echo "$current_agents" | grep -q "$MARKER"` is a
# RACE: grep exits at the first match, and when the payload is larger than the
# kernel's 64 KiB pipe buffer the `echo` on the writing end still has bytes to
# push, takes SIGPIPE and dies 141 — which `set -o pipefail` promotes to the
# pipeline's status even though grep itself exited 0. Inside an `if` that 141
# does not end the run; it routes to the else, so a marker that IS present
# publishes as `Has marker: no`, the file is diffed whole against the expected
# managed block, and the repo goes out as **drift-detected**.
#
# Being a race is what made #81's own single-shot probe look like a refutation:
# the writer only loses when grep gets there first, so ONE green run clears
# nothing. Measured on a 95 kB file with the marker 42% in, wrong answers per
# 20 trials were 0 at 48/56/64 kB, 4 at 72 kB, and 20 at 95 kB — and 0 out of
# 20 at every size once it is a here-string. TRIALS below is set to 20 so a
# defect as rare as the 72 kB rate (2 in 10) would show with ~88% probability,
# and the fixture is sized past 72 kB where the measured rate was total.
test_drift_report_marker_not_through_a_pipe() {
    echo ""
    echo "=== Test: drift-report.sh (the marker read does not race a pipe) ==="

    local rpt="$TEST_DIR/drift-bigmarker.md"
    local agents_md="$TEST_DIR/work/repo-big-agents-md/AGENTS.md"
    local marker_line="## Repo-specific additions"
    local trials=20 i size wrong=0 row marker_at after

    # Asserted FIRST, because the byte arithmetic below is derived from it.
    if grep -qxF -- "$marker_line" "$agents_md"; then
        pass "big marker: the fixture really does carry the marker as a whole line"
    else
        fail "big marker: the fixture has no marker line, so 'yes' below would mean nothing"
        return
    fi

    # THE QUANTITY IS THE BYTES AFTER THE MARKER, not the size of the file, and
    # the arithmetic is written out because the whole-file guard this replaces
    # could stay green over a fixture that had stopped discriminating.
    #
    # `echo "$current_agents" | grep -q` loses only while the WRITER still has
    # bytes outstanding at the moment grep exits. grep exits at the first match,
    # having consumed the file up to the end of the marker line; by then the
    # writer has been able to push at most that much, plus the 64 KiB the
    # kernel's pipe buffer holds on its behalf. So the writer is still blocked —
    # and can still take SIGPIPE — exactly when
    #
    #     total bytes − (byte offset of the END of the marker line) > 64 KiB
    #
    # The file's SIZE says nothing about that on its own, and the collapse is
    # measured rather than argued. Moving this fixture's marker to sit AFTER its
    # filler leaves 10,001 bytes behind it in a file that is BIGGER than before
    # (124,906 bytes) — and the trials below then caught the piped spelling in
    # 1 of 20 runs, three times over, against 20 of 20 on the fixture as built.
    # The `size > 72 kB` guard this replaces read PASS on that degraded fixture.
    # So the failure this shape forecloses is not a fixture that shrinks — it is
    # a marker that migrates late, which leaves the size assertion green, the
    # TRIALS=20 detection budget below sized for a rate it no longer has, and
    # the whole test one scheduling accident away from a tautology.
    size=$(wc -c < "$agents_md")
    marker_at=$(grep -m1 -bxF -- "$marker_line" "$agents_md" | cut -d: -f1)
    after=$(( size - marker_at - ${#marker_line} - 1 ))   # -1 for the newline
    if [[ "$after" -gt 65536 ]]; then
        pass "big marker: $after bytes follow the marker line, clear of the 64 KiB pipe buffer (file $size bytes, marker at byte $marker_at)"
    else
        fail "big marker: only $after bytes follow the marker line (file $size bytes, marker at byte $marker_at) — that fits inside the 64 KiB pipe buffer, so the writer never blocks and the old spelling would answer correctly however large the file is"
    fi

    for (( i = 1; i <= trials; i++ )); do
        GITHUB_REPOSITORY_OWNER=bigorg \
        MOCK_BARE_DIR="$TEST_DIR/bare" \
        REPOS_YML="$TEST_DIR/repos.yml" \
        DRIFT_REPORT_OUTPUT="$rpt" \
        PATH="$TEST_DIR/bin:$PATH" \
        "$REPO_ROOT/scripts/drift-report.sh" >/dev/null 2>&1 || true
        row=$(grep -F 'bigorg/repo-big-agents-md' "$rpt" || true)
        if [[ -z "$row" ]]; then
            fail "big marker: run $i published no row for the fixture"
            return
        fi
        _row_cell_equals "$row" "yes" || wrong=$((wrong + 1))
    done

    if [[ "$wrong" -eq 0 ]]; then
        pass "big marker: 'Has marker' read yes in all $trials runs of a $size-byte file"
    else
        fail "big marker: 'Has marker' read no in $wrong of $trials runs — the marker read is racing a pipe again (issue #81)"
    fi
}

test_drift_report_multi_owner() {
    echo ""
    echo "=== Test: drift-report.sh (SYNC_OWNERS multi-owner) ==="

    local rpt="$TEST_DIR/drift-multi-owner.md"
    local output
    output=$(
        SYNC_OWNERS="testorg testorg2" \
        MOCK_BARE_DIR="$TEST_DIR/bare" \
        REPOS_YML="$TEST_DIR/repos.yml" \
        DRIFT_REPORT_OUTPUT="$rpt" \
        PATH="$TEST_DIR/bin:$PATH" \
        "$REPO_ROOT/scripts/drift-report.sh" 2>&1
    ) || true

    echo "$output" > "$TEST_DIR/drift-multi-output.txt"

    assert_contains "$rpt" "## testorg" "multi-owner drift report has testorg heading"
    assert_contains "$rpt" "## testorg2" "multi-owner drift report has testorg2 heading"
    assert_contains "$rpt" "repo-owner2-only" "multi-owner drift report includes testorg2's repo"
    assert_contains "$rpt" "repo-with-sync" "multi-owner drift report still includes testorg's repos"

    local count
    count=$(grep -c "Status legend" "$rpt" || true)
    if [[ "$count" -eq 1 ]]; then
        pass "multi-owner drift report has Status legend exactly once"
    else
        fail "multi-owner drift report has Status legend exactly once — got count $count"
    fi
}

# ── Test 4f: one owner's listing failure does not end the scan ────────────
#
# The same per-owner conflation sync.sh and bump-consumer-locks.sh both have a
# test for, and it costs MORE here, because this script's entire output is a
# published dashboard. Under `set -e` a non-zero `gh repo list` ended the run
# mid-loop: with SYNC_OWNERS ordered "Adam-S-Daniel jodidaniel", one owner
# missing its App installation meant the OTHER owner was never scanned, the run
# died with no report to publish, and nothing anywhere named the owner that had
# gone unread.
#
# The report itself has to say so, not just the log: a section that is absent
# and a section with no drift in it render as the same silence to whoever opens
# drift-report.md, and only one of them means "nobody looked".
test_drift_report_owner_list_failure() {
    echo ""
    echo "=== Test: drift-report.sh (one owner cannot be listed) ==="

    local out="$TEST_DIR/drift-owner-fail.txt" exit_code=0
    # ITS OWN FILE, via DRIFT_REPORT_OUTPUT, and that is an assertion about the
    # assertions below rather than housekeeping. Every drift-report.sh run in
    # this suite used to write one global `$REPO_ROOT/drift-report.md`, so a
    # test read whichever run finished last — not necessarily the run it just
    # made. Nothing caught it because the lane happens to be ordered, which is
    # exactly the kind of guarantee that holds until someone reorders one line;
    # and this test in particular then had to end by RE-RUNNING the script to
    # put the shared file back for whoever came next, which is a coupling, not
    # a cleanup. Named under $TEST_DIR, an assertion here can only be reading
    # the output of the run above it.
    local rpt="$TEST_DIR/drift-owner-fail.md"

    SYNC_OWNERS="failorg testorg" \
    MOCK_BARE_DIR="$TEST_DIR/bare" \
    REPOS_YML="$TEST_DIR/repos.yml" \
    DRIFT_REPORT_OUTPUT="$rpt" \
    PATH="$TEST_DIR/bin:$PATH" \
    "$REPO_ROOT/scripts/drift-report.sh" > "$out" 2>&1 || exit_code=$?

    assert_contains "$out" "::error::failorg: could not list repos" \
        "drift owner listing: the failing owner is announced loudly"
    assert_contains "$out" "Scanning repos for: testorg" \
        "drift owner listing: the SECOND owner is still scanned"
    assert_contains "$out" "1 owner(s) could not be listed" \
        "drift owner listing: the run summarises what went unread"

    # In the PUBLISHED report, not only the log.
    assert_contains "$rpt" "## failorg" \
        "drift owner listing: the report carries a section for the unread owner"
    assert_contains "$rpt" "not scanned this run" \
        "drift owner listing: that section says nobody looked"
    assert_row_contains "$rpt" "(owner not readable)" "**fetch-failed**" \
        "drift owner listing: its placeholder row reads fetch-failed"
    # And the other owner really did produce rows, so this is not a report that
    # merely failed politely.
    assert_row_contains "$rpt" "testorg/repo-with-existing" "bridge-ok" \
        "drift owner listing: the readable owner's rows are still published"

    # Deliberately NOT an exit code: drift-report.yml's publish step carries no
    # `if: always()`, so failing here would suppress the very report that now
    # holds the unreadable owner's section.
    if [[ $exit_code -eq 0 ]]; then
        pass "drift owner listing: exits 0 so the report still publishes"
    else
        fail "drift owner listing: exits 0 so the report still publishes — got $exit_code"
    fi

    # No restoring run at the end any more. It existed only to put the shared
    # `$REPO_ROOT/drift-report.md` back for whatever ran next; with the report
    # written under $TEST_DIR this run never touched that file, so there is
    # nothing to undo.
}

# ── Test 4g: an owner that holds nothing is not one nameless repo ─────────
#
# sync.sh's twin of this is test_sync_empty_owner; the same blank line reached
# the same `mapfile` here and put a row in the PUBLISHED report for a repo
# whose name is the empty string, complete with a broken github.com link.
test_drift_report_empty_owner() {
    echo ""
    echo "=== Test: drift-report.sh (an owner with no repos) ==="

    local out="$TEST_DIR/drift-empty-owner.txt"
    # Its own file, for the reason written out in test_drift_report_owner_list_failure.
    local rpt="$TEST_DIR/drift-empty-owner.md"

    (
        GITHUB_REPOSITORY_OWNER=emptyorg \
        MOCK_BARE_DIR="$TEST_DIR/bare" \
        REPOS_YML="$TEST_DIR/repos.yml" \
        DRIFT_REPORT_OUTPUT="$rpt" \
        PATH="$TEST_DIR/bin:$PATH" \
        "$REPO_ROOT/scripts/drift-report.sh" > "$out" 2>&1
    ) || true

    assert_contains "$rpt" "0 repo(s) scanned" \
        "drift empty owner: the report says zero, not one"
    assert_contains "$rpt" "(no repos found)" \
        "drift empty owner: it renders the explicit empty-fleet row"
    assert_not_contains "$rpt" "1 repo(s) scanned" \
        "drift empty owner: no phantom repo was counted"
    # The phantom's signature in the published table: a row whose repo cell is
    # an empty-named link. Scoped to a ROW so the legend cannot satisfy it.
    if grep -qE '^\| \[`\`\]|^\| \[``\]' "$rpt"; then
        fail "drift empty owner: the report carries an empty-named repo row"
    else
        pass "drift empty owner: no empty-named repo row was written"
    fi
}

# ── the harness's own regression test, for the helper directly above ──────
#
# `published_bump_branches` is called in a BARE assignment
# (`before=$(published_bump_branches ...)`), so under this file's own
# `set -euo pipefail` a non-zero return from it does not fail a test — it ends
# the RUN, mid-suite, with no Results line and every test after it unexecuted.
# That is the same class of harness-isolation failure the empty `$BUMP_PR_LOG`
# above is pre-created to prevent.
#
# The path that returns non-zero is a directory under the bare dir that is not
# a git repository: `git for-each-ref` exits 128, `pipefail` carries that
# through the inner `| sed`, the `for` compound's status becomes 128, and
# `pipefail` carries it through the outer `| sort`. Its sibling
# `bare_fleet_fingerprint` is immune by accident of shape — its git call sits
# inside `$( ... )` as a printf argument, so the status is absorbed.
#
# ORDER-DEPENDENT, which is why it was latent rather than loud: only the LAST
# iteration's status survives to become the compound's. Measured in a
# standalone `set -euo pipefail` probe over two directories — the non-repo
# sorting FIRST returned `SURVIVED, before=[]` and exit 0, the same non-repo
# sorting LAST killed the probe at exit 128 before its next line ran. Today
# every entry under $TEST_DIR/bare is a bare repo and the last alphabetically
# is `testorg_repo-with-sync`, so nothing triggers it; one fixture directory
# named past that and the suite stops reporting.
#
# Asserted on the helper's RETURN STATUS rather than by planting the directory
# in the shared fleet: the status is the root cause, planting it live would
# make every unrelated fingerprint comparison depend on this fixture, and — if
# the guard were ever removed — a live plant would take the whole suite down
# instead of failing one line.
test_harness_published_bump_branches() {
    echo ""
    echo "=== Test: the harness's own bump-branch listing survives a non-repo ==="

    local scratch="$TEST_DIR/pbb-probe" rc=0 out
    rm -rf "$scratch"
    mkdir -p "$scratch"
    git init --bare --initial-branch=main "$scratch/aaa_repo" >/dev/null 2>&1
    # Sorts after `aaa_repo`, so its status is the one the loop ends on.
    mkdir -p "$scratch/zzz_not_a_repo"

    out=$(published_bump_branches "$scratch") || rc=$?
    if [[ $rc -eq 0 ]]; then
        pass "harness: a non-repo directory sorting last does not abort the run"
    else
        fail "harness: published_bump_branches returned $rc — under set -e that ends the suite, not this test"
    fi
    if [[ -z "$out" ]]; then
        pass "harness: and it reports no bump branches for a fleet that has none"
    else
        fail "harness: it reported bump branches where there are none — [$out]"
    fi

    # The other half of the claim: the guard must not have turned the helper
    # into one that reports nothing at all. A real bump branch still shows up.
    local work="$TEST_DIR/pbb-probe-work"
    rm -rf "$work"
    git init --initial-branch=main "$work" >/dev/null 2>&1
    git -C "$work" config commit.gpgsign false
    echo probe > "$work/f"
    git -C "$work" add f >/dev/null 2>&1
    git -C "$work" -c user.name="A Human" -c user.email="human@example.com" \
        commit -q -m "probe" >/dev/null 2>&1
    git -C "$work" push -q "$scratch/aaa_repo" \
        HEAD:refs/heads/skills-lock-bump/update >/dev/null 2>&1

    rc=0
    out=$(published_bump_branches "$scratch") || rc=$?
    if [[ $rc -eq 0 && "$out" == *"aaa_repo refs/heads/skills-lock-bump/update"* ]]; then
        pass "harness: a real bump branch is still listed, with its repo name"
    else
        fail "harness: the bump branch was not listed (rc=$rc) — [$out]"
    fi

    rm -rf "$scratch" "$work"
}

# ── Test 3h2: a repo listing that SUCCEEDS noisily is still an empty one ──
#
# The twin of test_sync_empty_owner one layer down. There the phantom repo came
# from a blank line the script produced itself; here it comes from gh, which
# writes to stderr while exiting 0 in ordinary conditions — deprecation
# notices, auth-expiry warnings — so a `gh repo list ... 2>&1` capture folds
# those lines into the fleet. `sed '/^$/d'` is no defence: the injected line is
# not blank, and every one of the three scripts below then treats it as a
# REPOSITORY NAME.
#
# `emptyorg` is the fixture because it makes the injected line the ONLY entry,
# so a merged capture cannot hide behind real repos: "0 repos" and "1 repo
# called `gh: warning: ...`" are as far apart as two answers get. It also
# writes nothing whichever way the scripts behave, so this test is safe to run
# anywhere in the order.
#
# One knob, three scripts, because all three share the capture verbatim — and
# they are asserted separately because their wrong answers differ in kind:
# sync.sh CLONES the phantom, drift-report.sh PUBLISHES it as a table row with
# a broken github.com link, and bump-consumer-locks.sh asks GitHub about it.
test_repo_list_stderr_notice() {
    echo ""
    echo '=== Test: a `gh repo list` that succeeds noisily is still empty ==='

    local out rpt exit_code before after
    before=$(bare_fleet_fingerprint)

    # ── sync.sh ──────────────────────────────────────────────────────────
    out="$TEST_DIR/repolist-notice-sync.txt"; exit_code=0
    GITHUB_REPOSITORY_OWNER=emptyorg \
    MOCK_BARE_DIR="$TEST_DIR/bare" \
    MOCK_REPO_LIST_STDERR_NOTICE="emptyorg" \
    REPOS_YML="$TEST_DIR/repos.yml" \
    PATH="$TEST_DIR/bin:$PATH" \
    "$REPO_ROOT/scripts/sync.sh" > "$out" 2>&1 || exit_code=$?

    assert_contains "$out" "No repos found in emptyorg" \
        "repo list notice (sync): the owner still holds nothing"
    assert_not_contains "$out" "Found 1 repo(s)" \
        "repo list notice (sync): gh's warning did not become a repo"
    assert_not_contains "$out" "=== gh: warning" \
        "repo list notice (sync): no per-repo header for the warning"
    if [[ $exit_code -eq 0 ]]; then
        pass "repo list notice (sync): a noisy empty owner is not a failure"
    else
        fail "repo list notice (sync): a noisy empty owner is not a failure — got $exit_code"
    fi

    # ── drift-report.sh ──────────────────────────────────────────────────
    out="$TEST_DIR/repolist-notice-drift.txt"
    rpt="$TEST_DIR/repolist-notice-drift.md"
    (
        GITHUB_REPOSITORY_OWNER=emptyorg \
        MOCK_BARE_DIR="$TEST_DIR/bare" \
        MOCK_REPO_LIST_STDERR_NOTICE="emptyorg" \
        REPOS_YML="$TEST_DIR/repos.yml" \
        DRIFT_REPORT_OUTPUT="$rpt" \
        PATH="$TEST_DIR/bin:$PATH" \
        "$REPO_ROOT/scripts/drift-report.sh" > "$out" 2>&1
    ) || true

    assert_contains "$rpt" "0 repo(s) scanned" \
        "repo list notice (drift): the report still says zero"
    assert_not_contains "$rpt" "1 repo(s) scanned" \
        "repo list notice (drift): the warning was not counted as a repo"
    # The consequence this report can produce and the other two cannot: the
    # phantom is PUBLISHED, under its own name and its own broken link.
    assert_not_contains "$rpt" "gh: warning" \
        "repo list notice (drift): the warning is not published as a table row"

    # ── bump-consumer-locks.sh ───────────────────────────────────────────
    out="$TEST_DIR/repolist-notice-bump.txt"
    BUMP_OWNERS_FOR_RUN="emptyorg" \
    BUMP_REPO_LIST_NOTICE_FOR_RUN="emptyorg" \
        run_bump "$out" --dry-run
    unset BUMP_OWNERS_FOR_RUN BUMP_REPO_LIST_NOTICE_FOR_RUN

    assert_contains "$out" "No repos found in emptyorg" \
        "repo list notice (bumper): the owner still holds nothing"
    assert_not_contains "$out" "Found 1 repo(s)" \
        "repo list notice (bumper): gh's warning did not become a repo"
    assert_not_contains "$out" "=== gh: warning" \
        "repo list notice (bumper): no per-repo header for the warning"

    # A DELIBERATE BROAD SAFETY NET, and a passenger with respect to the defect
    # this test is named for — said out loud rather than left for the next
    # reader to discover, the way the noisy-python leg's is.
    #
    # It cannot discriminate here, and the reason is structural rather than
    # accidental: the scenario is an owner that holds NOTHING, so no per-repo
    # loop body runs whatever the listing said, and the phantom the merged
    # capture invents is the string `gh: warning ...`, which names no bare repo
    # the mock can clone — so every write path against it fails before it
    # writes. Measured 2026-08-29: with sync.sh's and drift-report.sh's repo-list
    # captures reverted to `2>&1`, seven assertions above went red (the sync run
    # reported `Found 1 repo(s)` and opened a `=== gh: warning` section, and the
    # drift report published a row for it) while this fingerprint stayed green.
    #
    # Moving the legs to an owner that DOES hold repos would not repair it — it
    # would break it the other way. sync.sh writes to healthy repos by design,
    # so the fingerprint would then differ on every run, correct or not, and the
    # assertion would have to be deleted rather than strengthened. What it is
    # kept for is the case it CAN see: these three runs each reach real git
    # machinery, and if a later edit gives this test a non-empty owner, or lets
    # a failed listing fall through to a write, this is already standing there.
    after=$(bare_fleet_fingerprint)
    if [[ "$before" == "$after" ]]; then
        pass "repo list notice: none of the three wrote to the fleet"
    else
        fail "repo list notice: the fleet was written to"
    fi
}

# ── Test 6b: check-registry.js ────────────────────────────────────────────
#
# The sibling of test 6, over the OTHER two-key scope block. Same shape and
# same reason: every negative case below is paired with a positive one, because
# a gate that always refused would satisfy each negative assertion on its own
# and prove nothing.
#
# The case that carries the most weight is the vacuous-pass guard. With a
# populated allowlist and no complement key, every finding this script can make
# is a RELATION between the two keys or a defect in an out-of-scope RECORD --
# so with no second key there is nothing to contradict and nothing to be
# malformed, and the check prints a clean line forever. That is not a passing
# gate, it is an unwired one, and from the outside they are identical.
test_check_registry() {
    echo ""
    echo "=== Test: check-registry.js (the allowlist must classify, not just list) ==="

    local script="$REPO_ROOT/scripts/check-registry.js"
    local dir="$TEST_DIR/registry"
    mkdir -p "$dir"

    # Same non-silent-skip rule as the cron gate: a check that quietly does not
    # run is the failure this suite exists to catch.
    if [[ ! -d "$REPO_ROOT/node_modules/yaml" ]]; then
        fail "registry: node_modules/yaml is missing — run \`npm ci\` first"
        return
    fi

    # <name> <expected-exit> <needle> <label> -- fixture body on stdin.
    assert_reg() {
        local name="$1" want="$2" needle="$3" label="$4" out rc=0
        cat > "$dir/$name.yml"
        out=$(node "$script" --repos-yml "$dir/$name.yml" 2>&1) || rc=$?
        if [[ "$rc" == "$want" ]] && grep -qF -- "$needle" <<<"$out"; then
            pass "$label"
        else
            fail "$label — expected exit $want containing '$needle'; got exit $rc: $(head -2 <<<"$out" | tr '\n' ' ')"
        fi
    }

    # ── The positive. Everything below is only meaningful against this.
    assert_reg valid 0 "all well-formed, all reasoned" \
        "registry: a partition of two well-formed keys passes" <<'YML'
skills_bootstrap:
  repos:
    - alpha
    - beta
  out_of_scope:
    - repo: gamma
      reason: dormant since 2026-03
YML

    # ── REFUSALS (exit 2): the question could not be asked.
    assert_reg noblock 2 "has no skills_bootstrap: block" \
        "registry: a file with no skills_bootstrap block is a refusal, not a pass" <<'YML'
exclude: []
YML

    assert_reg nocomplement 2 "refusing to certify it" \
        "registry: an allowlist with no complement key REFUSES rather than reporting clean" <<'YML'
skills_bootstrap:
  repos:
    - alpha
YML

    assert_reg emptycomplement 2 "refusing to certify it" \
        "registry: an empty complement key is the same refusal as a missing one" <<'YML'
skills_bootstrap:
  repos:
    - alpha
  out_of_scope: []
YML

    assert_reg bothempty 2 "names no repos under either key" \
        "registry: two empty keys is zero things examined, not a clean bill" <<'YML'
skills_bootstrap:
  repos: []
  out_of_scope: []
YML

    assert_reg notalist 2 "is not a list" \
        "registry: a key written against a different schema is a refusal, not a finding" <<'YML'
skills_bootstrap:
  repos: alpha
  out_of_scope:
    - repo: gamma
      reason: dormant
YML

    printf 'skills_bootstrap:\n  repos:\n   - [unclosed\n' > "$dir/unparseable.yml"
    local out rc=0
    out=$(node "$script" --repos-yml "$dir/unparseable.yml" 2>&1) || rc=$?
    if [[ "$rc" == 2 ]] && grep -qF -- "cannot read the registry" <<<"$out"; then
        pass "registry: unparseable YAML is a refusal with a sentence, not a stack trace"
    else
        fail "registry: unparseable YAML is a refusal with a sentence, not a stack trace — got exit $rc: $(head -2 <<<"$out" | tr '\n' ' ')"
    fi
    if ! grep -qF -- "at Object.<anonymous>" <<<"$out"; then
        pass "registry: and the refusal is not a stack trace dressed as a finding"
    else
        fail "registry: and the refusal is not a stack trace dressed as a finding"
    fi

    # ── FINDINGS (exit 1): read fine, breaks a rule.
    assert_reg bothkeys 1 "listed under BOTH" \
        "registry: a name under both keys is a contradiction, not a default" <<'YML'
skills_bootstrap:
  repos:
    - alpha
  out_of_scope:
    - repo: alpha
      reason: dormant
YML

    assert_reg dupdeliver 1 "listed more than once under skills_bootstrap.repos" \
        "registry: a duplicate in the allowlist is a finding" <<'YML'
skills_bootstrap:
  repos:
    - alpha
    - alpha
  out_of_scope:
    - repo: gamma
      reason: dormant
YML

    assert_reg dupexclude 1 "listed more than once under skills_bootstrap.out_of_scope" \
        "registry: two reasons for one absence is a finding — nothing says which holds" <<'YML'
skills_bootstrap:
  repos:
    - alpha
  out_of_scope:
    - repo: gamma
      reason: dormant
    - repo: gamma
      reason: contaminates the instrument
YML

    assert_reg noreason 1 "has no reason:" \
        "registry: an exclusion with no reason records a decision nobody can review" <<'YML'
skills_bootstrap:
  repos:
    - alpha
  out_of_scope:
    - repo: gamma
      reason: "   "
YML

    assert_reg barestring 1 "not a mapping with repo: and reason:" \
        "registry: a bare string cannot carry a reason, which is the whole point of the key" <<'YML'
skills_bootstrap:
  repos:
    - alpha
  out_of_scope:
    - gamma
YML

    # BOTH separators, not just the POSIX one. These names are joined onto a
    # checkout root by the tools that consume them, so a name carrying a
    # separator addresses a different directory instead of failing.
    assert_reg slash 1 "contains a path separator" \
        "registry: an owner/repo in the allowlist is rejected — these are SHORT names" <<'YML'
skills_bootstrap:
  repos:
    - Adam-S-Daniel/alpha
  out_of_scope:
    - repo: gamma
      reason: dormant
YML

    assert_reg backslash 1 "contains a path separator" \
        "registry: and a backslash is rejected too, not only the POSIX one" <<'YML'
skills_bootstrap:
  repos:
    - alpha
  out_of_scope:
    - repo: "sub\\gamma"
      reason: dormant
YML

    # ── The one that is about THIS repo rather than about the script, and the
    # reason the gate is in CI at all.
    rc=0
    out=$(node "$script" 2>&1) || rc=$?
    if [[ "$rc" == 0 ]]; then
        pass "registry: this repo's own repos.yml declares a usable partition"
    else
        fail "registry: this repo's own repos.yml declares a usable partition — exit $rc: $(head -3 <<<"$out" | tr '\n' ' ')"
    fi

    # ── And that CI actually runs it. A gate nothing invokes is a file.
    # PARSED, never grepped: a line scan matches its needle in a comment just
    # as happily, and this whole file is comments.
    local wired
    wired=$(node -e '
      const YAML = require("yaml"), fs = require("fs");
      const d = YAML.parse(fs.readFileSync(process.argv[1], "utf8"));
      const runs = [];
      for (const job of Object.values(d.jobs || {}))
        for (const step of job.steps || []) if (step.run) runs.push(step.run);
      process.stdout.write(runs.some(r => /check-registry\.js/.test(r)) ? "yes" : "no");
    ' "$REPO_ROOT/.github/workflows/ci.yml" 2>/dev/null)
    if [[ "$wired" == "yes" ]]; then
        pass "registry: ci.yml actually runs the gate"
    else
        fail "registry: ci.yml actually runs the gate — no run: step invokes check-registry.js"
    fi

    unset -f assert_reg
}

test_check_cron_coverage() {
    echo ""
    echo "=== Test: check-cron-coverage.js ==="

    local script="$REPO_ROOT/scripts/check-cron-coverage.js"
    local real_caller="$REPO_ROOT/.github/workflows/scheduled-run-health.yml"
    local root="$TEST_DIR/cron"
    # The real caller carries no on.schedule: the fleet's workflow scheduler
    # dispatches it from .github/scheduler.yml. Most cases below test a
    # GitHub-cron caller, so they use a copy with the cron put back right
    # under `on:` (where case 5's sed expects it); the 8s cases test the
    # scheduler.yml path with the real file.
    local caller="$TEST_DIR/cron-caller.yml"
    mkdir -p "$TEST_DIR"
    if grep -q '^  schedule:$' "$real_caller"; then
        cp "$real_caller" "$caller"
    else
        awk '{print} /^on:$/ {print "  schedule:"; print "    - cron: '"'"'47 8 * * *'"'"'"}' \
            "$real_caller" > "$caller"
    fi

    # No silent skip when the parser is missing. A gate that quietly does not
    # run is precisely the failure this suite exists to catch, so say what is
    # wrong and fail rather than pass vacuously. CI installs it with `npm ci`.
    if [[ ! -d "$REPO_ROOT/node_modules/yaml" ]]; then
        fail "cron coverage: node_modules/yaml is missing — run \`npm ci\` first"
        return
    fi

    # Every fixture is a REPOSITORY BUILT BY GIT — `git init` plus an empty
    # commit, which is the step that materializes `.git/index`. Two earlier
    # revisions of this helper hand-built the git dir instead, and each encoded
    # a contract WEAKER than what git writes, so the suite taught the wrong
    # invariant and would have waved through the wrong fix: revision one wrote
    # an empty FILE named `.git` (itself the evasion cases 7e/7f now pin), and
    # revision two wrote objects/ + refs/ + HEAD but no INDEX — and the index is
    # precisely what separates "this repo has no workflows" from "this checkout
    # omitted them" (cases 7j-7m). Fixtures no longer DESCRIBE git's output,
    # they ARE it. The empty commit tracks nothing, so the workflow files each
    # fixture writes afterwards are untracked — which the audit allows on
    # purpose: reading more than git tracks can only make a verdict louder.
    cron_repo() {
        git init -q --initial-branch=main "$root/$1"
        git -C "$root/$1" -c user.name=t -c user.email=t@example.com \
            commit -q --allow-empty -m seed
    }

    # Commits what the fixture has written so far, so its INDEX really lists the
    # workflow paths the checkout cases below then hide from the working tree.
    cron_commit() {
        git -C "$root/$1" add -A
        git -C "$root/$1" -c user.name=t -c user.email=t@example.com commit -q -m wf
    }

    # A scheduled workload, so every fixture below has something to watch.
    cron_workload() {
        cron_repo "$1"
        mkdir -p "$root/$1/.github/workflows"
        cat > "$root/$1/.github/workflows/nightly.yml" <<'EOF'
name: Nightly
on:
  schedule:
    - cron: '0 6 * * *'
jobs:
  run:
    runs-on: ubuntu-latest
    steps:
      - run: echo hi
EOF
    }

    # <fixture> <expected-exit> <expected-substring> <label>
    assert_cron() {
        local out rc=0
        out=$(node "$script" --repos-root "$root" --require "$1" 2>&1) || rc=$?
        if [[ "$rc" == "$2" ]] && grep -qF -- "$3" <<<"$out"; then
            pass "$4"
        else
            fail "$4 — expected exit $2 containing '$3'; got exit $rc: $(echo "$out" | head -2 | tr '\n' ' ')"
        fi
    }

    # Same contract driven through the ARGUMENT-LESS cwd form instead. Every
    # assertion above passes --repos-root/--require, so on its own the suite
    # leaves the cwd default — the only form a CI runner can use, and the one
    # ci.yml actually wires — completely unexercised. The `cd` is confined to
    # the subshell, so the caller's cwd is untouched.
    assert_cron_cwd() {
        local out rc=0
        out=$(cd "$root/$1" && node "$script" 2>&1) || rc=$?
        if [[ "$rc" == "$2" ]] && grep -qF -- "$3" <<<"$out"; then
            pass "$4"
        else
            fail "$4 — expected exit $2 containing '$3'; got exit $rc: $(echo "$out" | head -2 | tr '\n' ' ')"
        fi
    }

    rm -rf "$root"; mkdir -p "$root"

    # 1. The caller with a GitHub cron: the pass path must be reachable.
    cron_workload covered
    cp "$caller" "$root/covered/.github/workflows/scheduled-run-health.yml"
    assert_cron covered 0 "OK    covered:" "cron coverage: a correct caller passes"

    # 2. Crons, no caller at all — the state every adopting repo starts in.
    cron_workload uncovered
    assert_cron uncovered 1 "no scheduled-run-health caller" \
        "cron coverage: crons with no caller fail"

    # 3. Caller file present, job-level `uses:` deleted. The detector must key
    #    on the `uses:` VALUE, never on a filename it could be fooled by.
    cron_workload nouses
    sed '/^    uses: /d' "$caller" \
        > "$root/nouses/.github/workflows/scheduled-run-health.yml"
    assert_cron nouses 1 "no scheduled-run-health caller" \
        "cron coverage: a caller file with no uses: fails"

    # 4. Caller present but `issues: write` removed. Reusable permissions are
    #    CAPPED by the caller's grant, so this audit 403s every night.
    cron_workload noperm
    sed '/^  issues: write$/d' "$caller" \
        > "$root/noperm/.github/workflows/scheduled-run-health.yml"
    assert_cron noperm 1 "lacks permissions issues: write" \
        "cron coverage: a caller without issues: write fails"

    # 4b. Caller present and `issues:` GRANTED — but only at `read`. Pins the
    #     LEVEL of the grant, not merely its presence: without this, the
    #     scope check could be loosened to "the key exists" and case 4 above
    #     would still pass, while a read-only grant still 403s on every issue
    #     write the audit makes.
    cron_workload issread
    sed 's/^  issues: write$/  issues: read/' "$caller" \
        > "$root/issread/.github/workflows/scheduled-run-health.yml"
    assert_cron issread 1 "lacks permissions issues: write" \
        "cron coverage: a caller granting issues: read (not write) fails"

    # 5. Caller present but its own `schedule:` trigger removed — it can never
    #    fire, so it watches nothing while looking installed.
    cron_workload nosched
    sed '/^  schedule:$/,/^  workflow_dispatch:$/{/^  workflow_dispatch:$/!d;}' "$caller" \
        > "$root/nosched/.github/workflows/scheduled-run-health.yml"
    assert_cron nosched 1 "has no on.schedule:" \
        "cron coverage: a caller with no schedule: trigger fails"

    # 6. Workflows, but none scheduled: nothing to watch, so not a failure.
    cron_repo nocron
    mkdir -p "$root/nocron/.github/workflows"
    printf 'name: CI\non:\n  pull_request:\njobs:\n  t:\n    runs-on: ubuntu-latest\n    steps:\n      - run: echo hi\n' \
        > "$root/nocron/.github/workflows/ci.yml"
    assert_cron nocron 0 "SKIP  nocron:" "cron coverage: a repo with no crons skips"

    # 7. No .github/workflows at all. The first draft FAILed here and so
    #    reddened rss-inator, a repo with nothing to audit. Measured
    #    2026-08-17: 3 of the 14 repos on this disk are in that state, which is
    #    why cases 7c/7d below identify a repo by .git and NOT by the presence
    #    of a workflows dir — that marker would redden all three.
    cron_repo noworkflows
    assert_cron noworkflows 0 "no .github/workflows" \
        "cron coverage: a repo with no workflows skips, not fails"

    # 7b. The repo DIRECTORY itself is absent — a typo'd or mislocated path.
    #     Distinct from case 7: there the repo is real and has nothing to
    #     audit; here nothing was audited at all. Collapsing the two makes the
    #     gate certify paths it never looked at (`--repos-root D:\repos` from
    #     a POSIX shell printed "All audited repos covered", exit 0). No
    #     mkdir here — the absence IS the fixture.
    assert_cron doesnotexist 1 "no such directory" \
        "cron coverage: a repo directory that does not exist is an error, not a skip"

    # 7c. The target EXISTS but is a regular FILE. `fs.existsSync` is true for a
    #     file, so four empty files named after the four adopting repos audited
    #     as clean: four "SKIP … no .github/workflows", "All audited repos
    #     covered", exit 0. Case 7b does not catch this — the path does exist.
    : > "$root/isafile"
    assert_cron isafile 1 "is not a directory" \
        "cron coverage: a target that is a file, not a directory, is an error"

    # 7d. The target exists, IS a directory, but is not a repo — `--repos-root`
    #     off by one level. Same operator-error class as 7b, and invited by this
    #     fleet's own documented layout: AGENTS.md specifies a TWO-segment
    #     `D:\repos\<owner>\<repo>`, so aiming at the owner level is the natural
    #     mistake, and an owner level is a perfectly real directory.
    #     Measured on the shipped code: `--repos-root /home --require user` →
    #     "SKIP user: no .github/workflows", exit 0. No .git here — that
    #     absence IS the fixture, so do not route this through cron_repo.
    mkdir -p "$root/notarepo"
    assert_cron notarepo 1 "not a repository" \
        "cron coverage: an existing non-repo directory is an error, not a skip"

    # 7e/7f. The NAME `.git` is not a repository either. Testing the marker by
    #     existence was the third revision of this predicate, and it certified a
    #     directory holding one zero-byte file called `.git`: measured on that
    #     code, four such directories named after the four adopting repos scored
    #     "SKIP … no .github/workflows" ×4, "All audited repos covered", exit 0.
    #     An empty DIRECTORY called `.git` did the same. Both are the same
    #     "the path resolved" error as 7b-7d, one level further down, which is
    #     why the fix stopped blacklisting shapes and started reading content.
    mkdir -p "$root/gitnamefile"; : > "$root/gitnamefile/.git"
    assert_cron gitnamefile 1 "not a repository" \
        "cron coverage: an empty file named .git is not a repository"
    mkdir -p "$root/gitnamedir/.git"
    assert_cron gitnamedir 1 "not a repository" \
        "cron coverage: an empty directory named .git is not a repository"

    # 7g. And one level below THAT: a git dir with the right entry NAMES but a
    #     zero-byte HEAD. Pins that HEAD is read and validated as a ref rather
    #     than merely existing — otherwise the predicate stops one directory
    #     short and the same defect class survives. Measured 2026-08-17: `git
    #     rev-parse --git-dir` in this fixture says "not a git repository", so
    #     accepting it would put the gate at odds with git itself.
    mkdir -p "$root/emptyhead/.git/objects" "$root/emptyhead/.git/refs"
    : > "$root/emptyhead/.git/HEAD"
    assert_cron emptyhead 1 "not a repository" \
        "cron coverage: a git dir whose HEAD is empty is not a repository"

    # 7h. The positive half, and the case existence-testing was chosen to
    #     protect: in a LINKED WORKTREE git writes `.git` as a FILE holding
    #     `gitdir: <path>`, and that git dir has no objects/ or refs/ of its own
    #     — it borrows both from the parent through `commondir`. Built by `git
    #     worktree add` rather than by hand: the hand-built version omitted the
    #     two things git actually writes there, the `gitdir` BACK-POINTER that
    #     7i turns on and the worktree's own `index` that 7j-7m turn on, so it
    #     encoded a shape strictly weaker than reality and would have passed a
    #     fix that reads neither. Without this assertion, closing 7e/7f by
    #     demanding a `.git` DIRECTORY would look correct and would break the
    #     argument-less cwd form ci.yml runs in every worktree.
    cron_repo wtparent
    git -C "$root/wtparent" worktree add -q --detach "$root/wtshape"
    assert_cron wtshape 0 "no .github/workflows" \
        "cron coverage: a real linked worktree is a repository"

    # 7i. A gitlink is a POINTER, and following one proves a repository exists
    #     SOMEWHERE — never that THIS directory is it. Measured 2026-08-17 on
    #     the shipped code: four directories, each holding the single line
    #     `gitdir: /home/user/_agent-guidance/.git` and audited under a
    #     DIFFERENT --require name, all scored "SKIP … nothing to watch" and
    #     "All audited repos covered", exit 0 — one real repo's git dir
    #     vouching for four fakes, which is case 7c's four-empty-files evasion
    #     reconstituted at content level, and a direct YES to "can this audit
    #     ever report a different repo than --require named". Every content
    #     test 7e-7g makes still passes here, because they interrogate the repo
    #     at the far end of the pointer rather than this directory.
    cron_repo lender
    mkdir -p "$root/borrowed"
    printf 'gitdir: %s/lender/.git\n' "$root" > "$root/borrowed/.git"
    assert_cron borrowed 1 "is not this repository" \
        "cron coverage: a gitlink borrowed from another repo is not this repo"

    # 7j. The same class of gap with NOTHING hand-written: an ordinary clone of
    #     a repo that really does have crons, sparse-checked-out so the tree
    #     lacks them. Measured on the shipped code against two clones of THIS
    #     repo at the SAME commit — sparse said "SKIP … nothing to watch",
    #     exit 0; full said FAIL, exit 1. `git rev-parse --git-dir` blesses
    #     both, so no amount of git-repo-ness closes it: the verdict flipped
    #     red -> green purely on which files were materialized. The index does
    #     close it, because it still lists the paths the checkout skipped.
    cron_workload realsrc
    mkdir -p "$root/realsrc/scripts"; echo keep > "$root/realsrc/scripts/keep.sh"
    cron_commit realsrc
    git clone -q --no-checkout "$root/realsrc" "$root/sparsetree"
    git -C "$root/sparsetree" sparse-checkout init --cone >/dev/null
    git -C "$root/sparsetree" sparse-checkout set scripts >/dev/null
    git -C "$root/sparsetree" checkout -q
    assert_cron sparsetree 1 "did not materialize" \
        "cron coverage: a checkout that omitted .github/workflows is not audited"

    # 7k. With no files materialized AT ALL: `git worktree add --no-checkout`
    #     yields a directory whose only entry is a 61-byte `.git`. Measured on
    #     the shipped code through the ARGUMENT-LESS cwd form ci.yml actually
    #     runs: "no .github/workflows — nothing to watch", exit 0. That git dir
    #     has no `index`, so nothing on disk says the checkout ever happened —
    #     which has to be a loud refusal, never a silent skip.
    cron_repo nocosrc
    git -C "$root/nocosrc" worktree add -q --no-checkout --detach "$root/nocheckout"
    assert_cron nocheckout 1 "no readable git index" \
        "cron coverage: a worktree with no checkout at all is not audited"

    # 7l. One level below 7j: the DIRECTORY is materialized but a file inside it
    #     is not. Measured on the shipped code — a --no-cone sparse checkout
    #     that took .github/workflows/ci.yml and left nightly.yml behind scored
    #     "SKIP … no scheduled workflows", exit 0, because the repo's only cron
    #     simply was not on disk. Pins that the index is compared FILE BY FILE,
    #     not merely asked whether the directory ought to exist.
    cron_workload partialsrc
    cat > "$root/partialsrc/.github/workflows/ci.yml" <<'EOF'
name: CI
on:
  pull_request:
jobs:
  t:
    runs-on: ubuntu-latest
    steps:
      - run: echo hi
EOF
    cron_commit partialsrc
    git clone -q --no-checkout "$root/partialsrc" "$root/partialtree"
    git -C "$root/partialtree" sparse-checkout init --no-cone >/dev/null
    printf '/.github/workflows/ci.yml\n' > "$root/partialtree/.git/info/sparse-checkout"
    git -C "$root/partialtree" checkout -q
    assert_cron partialtree 1 "did not materialize" \
        "cron coverage: a checkout missing one tracked workflow file is not audited"

    # 7m. The same omission carried by an index of VERSION 4, which prefix-
    #     compresses every path against the previous one. The obvious way to
    #     implement 7j — scanning the raw index file for the substring
    #     ".github/workflows/" — reads FALSE here even though the path is
    #     tracked (measured 2026-08-17 with `git update-index --index-version
    #     4`), so that shortcut fails OPEN and waves this straight through.
    #     Pins that the index is PARSED, which is also why v2/v3/v4 are handled
    #     and any other version is refused rather than guessed at.
    #     `.gitattributes` is LOAD-BEARING, not scenery: v4 compresses a path
    #     only against the previous SORTED entry, so with the workflow first in
    #     the index it is stored whole and the substring is present after all.
    #     Measured 2026-08-17 — without this sibling the fixture reads
    #     SUBSTRING_PRESENT=true and a substring implementation passes it,
    #     which is exactly what the mutation proof caught on the first draft.
    cron_workload v4src
    mkdir -p "$root/v4src/scripts"; echo keep > "$root/v4src/scripts/keep.sh"
    echo "* text=auto" > "$root/v4src/.gitattributes"
    cron_commit v4src
    git clone -q --no-checkout "$root/v4src" "$root/v4tree"
    git -C "$root/v4tree" sparse-checkout init --cone >/dev/null
    git -C "$root/v4tree" sparse-checkout set scripts >/dev/null
    git -C "$root/v4tree" checkout -q
    git -C "$root/v4tree" update-index --index-version 4
    assert_cron v4tree 1 "did not materialize" \
        "cron coverage: a version-4 (prefix-compressed) index is parsed, not scanned"

    # 7n. The OTHER return leg git writes, and the second positive case. A
    #     SUBMODULE's `.git` is a gitlink too — the very shape 7i rejects — but
    #     its git dir claims this directory back through `core.worktree` in its
    #     config rather than through a `gitdir` file (measured on a real one:
    #     `worktree = ../../../sub`, relative to the git dir). Without this
    #     assertion the identity check would look correct while rejecting every
    #     submodule, the same way demanding a `.git` DIRECTORY would look
    #     correct while breaking every worktree.
    cron_repo subparent
    cron_repo subchild
    git -C "$root/subparent" -c protocol.file.allow=always \
        -c user.name=t -c user.email=t@example.com submodule add -q "$root/subchild" sub
    assert_cron subparent/sub 0 "no .github/workflows" \
        "cron coverage: a submodule identifies itself through core.worktree"

    # 8. Malformed YAML must be its OWN labelled outcome. Left uncaught it
    #    exits 1 with a parser stack trace that reads exactly like an
    #    uncovered repo, making a broken workflow and a missing audit
    #    indistinguishable.
    cron_workload badyaml
    printf 'name: Broken\non:\n  push:\njobs:\n  a:\n   - [unclosed\n' \
        > "$root/badyaml/.github/workflows/broken.yml"
    assert_cron badyaml 1 "unparseable YAML" \
        "cron coverage: malformed YAML reports as a parse error, not a coverage verdict"

    # 9. The no-args cwd form, both directions. This is the path ci.yml runs
    #    and the only one available to a runner (a runner has exactly ONE repo
    #    checked out), yet cases 1-8 all drive --repos-root/--require — so a
    #    broken cwd default would ship green behind a fully green suite.
    #    Reuses the fixtures built above rather than making new ones.
    assert_cron_cwd covered 0 "OK    covered:" \
        "cron coverage: no-args cwd mode passes on a covered repo"
    assert_cron_cwd uncovered 1 "no scheduled-run-health caller" \
        "cron coverage: no-args cwd mode fails on an uncovered repo"

    # 10. TWO callers in one repo: the verdict must be a property of the SET,
    #     not of which filename sorts last. A single overwritten `caller`
    #     variable made the last file win — measured 2026-08-17, one good caller
    #     plus one dispatch-only manual caller scored FAIL as `zzz-manual.yml`
    #     and OK as `aaa-manual.yml`: same repo, same coverage, opposite exit.
    #     Both halves are pinned, because order-independence must not be bought
    #     by dropping a detection:
    #       - a dispatch-only MANUAL caller is legitimate (it fires only when a
    #         human runs it, so it is not a silent failure) → OK either way;
    #       - a SCHEDULED caller missing `issues: write` 403s nightly, which is
    #         the exact failure this gate exists to prevent → FAIL either way,
    #         including when a working caller sorts after it (where the old
    #         last-wins rule scored the repo OK and missed it).
    cron_two_callers() {   # <fixture> <good-file> <second-file> manual|broken
        cron_workload "$1"
        cp "$caller" "$root/$1/.github/workflows/$2"
        if [[ "$4" == manual ]]; then
            sed '/^  schedule:$/,/^  workflow_dispatch:$/{/^  workflow_dispatch:$/!d;}' \
                "$caller" > "$root/$1/.github/workflows/$3"
        else
            sed '/^  issues: write$/d' "$caller" > "$root/$1/.github/workflows/$3"
        fi
    }

    cron_two_callers manuallast aaa-health.yml zzz-manual.yml manual
    cron_two_callers manualfirst zzz-health.yml aaa-manual.yml manual
    assert_cron manuallast 0 "watched by aaa-health.yml" \
        "cron coverage: a manual-only caller sorting LAST does not unseat a good one"
    assert_cron manualfirst 0 "watched by zzz-health.yml" \
        "cron coverage: a manual-only caller sorting FIRST does not unseat a good one"

    cron_two_callers brokenlast aaa-health.yml zzz-broken.yml broken
    cron_two_callers brokenfirst zzz-health.yml aaa-broken.yml broken
    assert_cron brokenlast 1 "zzz-broken.yml job 'audit' lacks permissions" \
        "cron coverage: a scheduled 403ing caller fails the repo, sorting LAST"
    assert_cron brokenfirst 1 "aaa-broken.yml job 'audit' lacks permissions" \
        "cron coverage: a scheduled 403ing caller fails the repo, sorting FIRST"

    # ── 8s. Schedules the fleet's workflow scheduler dispatches ───────────
    #
    # A workflow listed under .github/scheduler.yml is dispatched on time and
    # carries no on.schedule: of its own, so it counts as scheduled (if it has
    # workflow_dispatch) both as workload and as the watching caller.
    cron_sched_repo() {
        cron_repo "$1"
        mkdir -p "$root/$1/.github/workflows"
        printf 'name: Nightly\non:\n  workflow_dispatch:\njobs:\n  run:\n    runs-on: ubuntu-latest\n    steps:\n      - run: echo hi\n' \
            > "$root/$1/.github/workflows/nightly.yml"
        cp "$real_caller" "$root/$1/.github/workflows/scheduled-run-health.yml"
    }

    cron_sched_repo schedok
    printf 'nightly.yml:\n  schedules:\n    - cron: "2 6 * * *"\nscheduled-run-health.yml:\n  schedules:\n    - cron: "47 8 * * *"\n' \
        > "$root/schedok/.github/scheduler.yml"
    assert_cron schedok 0 "2 scheduled workflow(s) watched by scheduled-run-health.yml" \
        "cron coverage: scheduler.yml schedules count, workload and caller alike"

    cron_sched_repo schednocaller
    printf 'nightly.yml:\n  schedules:\n    - cron: "2 6 * * *"\n' > "$root/schednocaller/.github/scheduler.yml"
    assert_cron schednocaller 1 "has no on.schedule: and no .github/scheduler.yml schedule" \
        "cron coverage: a caller scheduler.yml does not schedule can never fire"

    cron_sched_repo schednone
    assert_cron schednone 0 "SKIP  schednone:" \
        "cron coverage: with no scheduler.yml, workflow_dispatch alone is not a schedule"

    cron_sched_repo schedoff
    printf 'scheduler: off\nnightly.yml:\n  schedules:\n    - cron: "2 6 * * *"\nscheduled-run-health.yml:\n  schedules:\n    - cron: "47 8 * * *"\n' \
        > "$root/schedoff/.github/scheduler.yml"
    assert_cron schedoff 0 "SKIP  schedoff:" \
        "cron coverage: a top-level scheduler: off schedules nothing"

    cron_sched_repo schedwfoff
    printf 'nightly.yml:\n  schedules:\n    - cron: "2 6 * * *"\nscheduled-run-health.yml:\n  scheduler: off\n  schedules:\n    - cron: "47 8 * * *"\n' \
        > "$root/schedwfoff/.github/scheduler.yml"
    assert_cron schedwfoff 1 "has no on.schedule: and no .github/scheduler.yml schedule" \
        "cron coverage: a per-workflow scheduler: off does not watch"

    cron_sched_repo schednodispatch
    printf 'name: Nightly\non:\n  push:\njobs:\n  run:\n    runs-on: ubuntu-latest\n    steps:\n      - run: echo hi\n' \
        > "$root/schednodispatch/.github/workflows/nightly.yml"
    printf 'nightly.yml:\n  schedules:\n    - cron: "2 6 * * *"\n' > "$root/schednodispatch/.github/scheduler.yml"
    assert_cron schednodispatch 0 "SKIP  schednodispatch:" \
        "cron coverage: a scheduler.yml entry without workflow_dispatch cannot be dispatched"

    cron_sched_repo schedfrag
    mkdir -p "$root/schedfrag/.github/scheduler.d"
    printf 'nightly.yml:\n  schedules:\n    - cron: "2 6 * * *"\n' > "$root/schedfrag/.github/scheduler.d/nightly.yml"
    printf 'scheduled-run-health.yml:\n  schedules:\n    - cron: "47 8 * * *"\n' > "$root/schedfrag/.github/scheduler.yml"
    assert_cron schedfrag 0 "2 scheduled workflow(s) watched by scheduled-run-health.yml" \
        "cron coverage: a .github/scheduler.d/ file schedules a workflow too"

    cron_sched_repo schedfragbad
    mkdir -p "$root/schedfragbad/.github/scheduler.d"
    printf 'nightly.yml: [\n' > "$root/schedfragbad/.github/scheduler.d/nightly.yml"
    assert_cron schedfragbad 1 ".github/scheduler.d/nightly.yml is unparseable YAML" \
        "cron coverage: an unparseable scheduler.d file is an error"

    cron_sched_repo schedbad
    printf 'nightly.yml: [\n' > "$root/schedbad/.github/scheduler.yml"
    assert_cron schedbad 1 "scheduler.yml is unparseable YAML" \
        "cron coverage: an unparseable scheduler.yml is an error, not no schedules"

    # ── 9. WHICH repos the audit is answering about ───────────────────────
    #
    # Everything above asks whether a named directory is covered. These ask
    # which directories had to be named, which is the half issue #37 found
    # missing: with --require supplying the only list, a disk holding 14 of 25
    # repos audited 14 and printed nothing at all about the other 11 — its
    # clean line and a complete one are the same bytes. The fleet now comes
    # from repos.yml, and a name that does not resolve is an ERROR by the same
    # rule the rest of this file enforces: absence is never a pass.

    # <repos-yml> <root> <expected-exit> <expected-substring> <label>
    assert_fleet() {
        local out rc=0
        out=$(node "$script" --repos-root "$2" --repos-yml "$1" 2>&1) || rc=$?
        if [[ "$rc" == "$3" ]] && grep -qF -- "$4" <<<"$out"; then
            pass "$5"
        else
            fail "$5 — expected exit $3 containing '$4'; got exit $rc: $(echo "$out" | head -2 | tr '\n' ' ')"
        fi
    }

    # Writes a repos.yml whose cron_coverage body is the remaining args, ONE
    # PER LINE; $1 names the file. `printf '%s\n' "$@"` rather than "$*": the
    # latter joins with a space, which folded a two-key fixture onto one line
    # and turned an overlap assertion into a YAML parse error that still
    # exited 2 — the right code for the wrong reason.
    fleet_yml() {
        local file="$root/$1"; shift
        { echo 'exclude: []'; echo 'cron_coverage:'; printf '%s\n' "$@"; } > "$file"
    }

    # 9a. The declared fleet is what gets audited — both fixtures, no --require.
    fleet_yml fleet-ok.yml "  fleet: [covered, uncovered]"
    assert_fleet "$root/fleet-ok.yml" "$root" 1 "OK    covered:" \
        "cron coverage: the declared fleet is audited without --require"
    assert_fleet "$root/fleet-ok.yml" "$root" 1 "FAIL  uncovered:" \
        "cron coverage: every declared repo is audited, not just the first"

    # 9b. THE #37 FIX. A repo the list names and the disk lacks is a FINDING.
    # Before this, the same run simply had one fewer line and still said
    # "All audited repos covered".
    fleet_yml fleet-absent.yml "  fleet: [covered, never-cloned]"
    assert_fleet "$root/fleet-absent.yml" "$root" 1 "no such directory" \
        "cron coverage: a fleet repo missing from the disk is an error, not a silence"

    # 9c-9f. A registry that cannot decide the question is a loud STOP (exit 2),
    # never a green run over whatever it managed to read. An empty fleet is the
    # vacuous-pass shape specifically: zero audited, zero failures, exit 0.
    assert_fleet "$root/no-such-repos.yml" "$root" 2 "cannot read the fleet list" \
        "cron coverage: an unreadable repos.yml stops the run"
    printf 'exclude: []\n' > "$root/fleet-none.yml"
    assert_fleet "$root/fleet-none.yml" "$root" 2 "no cron_coverage: block" \
        "cron coverage: a repos.yml with no cron_coverage block stops the run"
    fleet_yml fleet-empty.yml "  fleet: []"
    assert_fleet "$root/fleet-empty.yml" "$root" 2 "lists no cron_coverage.fleet repos" \
        "cron coverage: an empty fleet stops the run rather than passing vacuously"
    fleet_yml fleet-both.yml "  fleet: [covered]" "  out_of_scope: [covered]"
    assert_fleet "$root/fleet-both.yml" "$root" 2 "as both cron_coverage.fleet and out_of_scope" \
        "cron coverage: a repo in both keys is a contradiction, not a default"

    # 9g. Names, not paths: the entries are joined onto --repos-root, so a
    # traversal component would silently audit somewhere else entirely.
    fleet_yml fleet-path.yml "  fleet: ['../elsewhere']"
    assert_fleet "$root/fleet-path.yml" "$root" 2 "is not a repo name" \
        "cron coverage: a fleet entry containing a path separator is rejected"

    # 9h. --require alone has no root to resolve against; it used to be half of
    # a pair, and the pairing is what this preserves now that the other half
    # has a default.
    local out rc=0
    out=$(node "$script" --require covered 2>&1) || rc=$?
    if [[ "$rc" == 2 ]] && grep -qF "needs --repos-root" <<<"$out"; then
        pass "cron coverage: --require without --repos-root is rejected"
    else
        fail "cron coverage: --require without --repos-root is rejected — got exit $rc"
    fi

    # 9i. The REAL repos.yml, not a fixture. Nothing else exercises it: ci.yml
    # runs the cwd form, which never reads the file at all, so a fleet key
    # deleted, emptied or double-listed would ship green. Pointed at an empty
    # directory, a well-formed registry must get as far as looking for its
    # first repo (exit 1, "no such directory"); any registry-level defect stops
    # at exit 2 before that.
    mkdir -p "$root/empty-disk"
    assert_fleet "$REPO_ROOT/repos.yml" "$root/empty-disk" 1 "no such directory" \
        "cron coverage: this repo's own repos.yml declares a usable fleet"
}
