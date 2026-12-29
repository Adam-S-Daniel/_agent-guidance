# shellcheck shell=bash
# The bootstrap group's tests, sourced by test/run-tests.sh, which owns the
# fixtures, helpers and globals they use. Split out of run-tests.sh by
# scripts/split-run-tests.py (#757 H9); the group's run order is its
# GROUP_bootstrap array in run-tests.sh.

# ── Test: the marker is matched as a WHOLE LINE, not a substring ──────────
#
# The managed block's own BEGIN header quotes the marker verbatim:
#   <!-- BEGIN MANAGED SECTION — DO NOT EDIT ABOVE "## Repo-specific additions" -->
# so a substring match calls the marker present in a file that only mentions it.
# Both of drift-report.sh's marker operations were substring matches; the `sed`
# one deleted the entire file and made every repo report drift-detected.
#
# This asserts the two expressions directly, because the failure they produce
# downstream (an empty managed block) looks identical to a legitimately empty
# one, and a row-level test cannot tell those apart.
test_drift_report_marker_is_whole_line() {
    echo ""
    echo "=== Test: drift-report.sh (marker matched as a whole line) ==="

    local marker='## Repo-specific additions'
    local header='<!-- BEGIN MANAGED SECTION — DO NOT EDIT ABOVE "## Repo-specific additions" -->'

    # A file that only MENTIONS the marker does not have it.
    if ! printf '%s\nbody\n' "$header" | grep -qxF "$marker"; then
        pass "marker: a file that only quotes the marker is not credited with it"
    else
        fail "marker: the header comment was mistaken for the marker"
    fi

    # A file that really has it, does.
    if printf '%s\n%s\ntail\n' "$header" "$marker" | grep -qxF "$marker"; then
        pass "marker: a real marker line is found"
    else
        fail "marker: a real marker line was missed"
    fi

    # The slice must keep the managed half, not annihilate the file. Unanchored
    # this returns 0 lines; that is the bug, and this is its regression test.
    local doc kept
    doc=$(printf '%s\nmanaged-1\nmanaged-2\n%s\nrepo-specific\n' "$header" "$marker")
    kept=$(printf '%s\n' "$doc" | sed "/^${marker}\$/,\$d" | wc -l)
    if [[ "$kept" -eq 3 ]]; then
        pass "marker: the anchored slice keeps the managed block (3 lines)"
    else
        fail "marker: anchored slice kept $kept lines, expected 3"
    fi

    kept=$(printf '%s\n' "$doc" | sed "/${marker}/,\$d" | wc -l)
    if [[ "$kept" -eq 0 ]]; then
        pass "marker: (control) the UNanchored slice really does delete everything"
    else
        fail "marker: control failed — unanchored slice kept $kept lines, so this test proves nothing"
    fi
}

test_drift_report_partial_read_per_file() {
    echo ""
    echo "=== Test: drift-report.sh (a partial read of ONE file, per call site, #81) ==="

    local rpt="$TEST_DIR/drift-perfile.md"

    # ── CONTROL, and it carries more weight here than the usual one. Every
    # assertion below is "this cell stopped saying X", which a fetch that had
    # died outright would also satisfy. The control pins the four cells to the
    # confident values they legitimately hold when every byte arrives.
    drift_report_bootorg "$TEST_DIR/drift-perfile-control.txt"
    assert_row_contains "$rpt" "repo-adopted" "ok" \
        "per-file (control): with every file whole, skills-bootstrap reads ok"
    assert_row_contains "$rpt" "repo-adopted" "bridge-ok" \
        "per-file (control): with every file whole, the CLAUDE.md bridge reads bridge-ok"
    assert_row_contains "$rpt" "repo-adopted" "python" \
        "per-file (control): with every file whole, Sections comes from .agents-sync.yml"
    if ! grep -qE '^\| \[`[^`]+`\].*fetch-failed' "$rpt"; then
        pass "per-file (control): a complete run flags no row fetch-failed"
    else
        fail "per-file (control): a complete run already has a fetch-failed row, so the cases below prove nothing"
    fi

    # ── CLAUDE.md. Wrong answer: `missing`, whose legend reads "sync adds the
    # bridge in its next PR" — a to-do manufactured out of a CLAUDE.md that is
    # already bridging correctly.
    drift_report_bootorg "$TEST_DIR/drift-perfile-claude.txt" "CLAUDE.md"
    assert_row_contains "$rpt" "repo-adopted" "**fetch-failed**" \
        "per-file CLAUDE.md: the row's Status is fetch-failed"
    assert_row_contains "$rpt" "repo-adopted" "?" \
        "per-file CLAUDE.md: the bridge column is withheld"
    assert_row_lacks_cell "$rpt" "repo-adopted" "missing" \
        "per-file CLAUDE.md: the row does NOT claim the bridge is missing"
    assert_row_note_contains "$rpt" "repo-adopted" '`CLAUDE.md`' \
        "per-file CLAUDE.md: Notes name the file that could not be read"

    # ── .agents-sync.yml. Wrong answer is the nastiest of the four because it
    # is plausible: the section list falls back to DEFAULT_SECTIONS (`rust` in
    # this fixture), `expected` is built from sections the repo never asked for,
    # and the row publishes **drift-detected** against an AGENTS.md that is in
    # fact correct.
    drift_report_bootorg "$TEST_DIR/drift-perfile-sections.txt" ".agents-sync.yml"
    assert_row_contains "$rpt" "repo-adopted" "**fetch-failed**" \
        "per-file .agents-sync.yml: the row's Status is fetch-failed"
    assert_row_lacks_cell "$rpt" "repo-adopted" "rust" \
        "per-file .agents-sync.yml: Sections does NOT fall back to default_sections"
    assert_row_lacks_cell "$rpt" "repo-adopted" "**drift-detected**" \
        "per-file .agents-sync.yml: no drift is declared against a section list that never arrived"
    assert_row_note_contains "$rpt" "repo-adopted" '`.agents-sync.yml`' \
        "per-file .agents-sync.yml: Notes name the file that could not be read"

    # ── skills.lock. Wrong answer: the lock reads absent, and with a hook
    # sitting beside it that is **degraded** — a standing "remove the hook by
    # hand" addressed to a human about a repo that is fine.
    drift_report_bootorg "$TEST_DIR/drift-perfile-lock.txt" "skills.lock"
    assert_row_contains "$rpt" "repo-adopted" "**fetch-failed**" \
        "per-file skills.lock: the row's Status is fetch-failed"
    assert_row_contains "$rpt" "repo-adopted" "?" \
        "per-file skills.lock: the skills-bootstrap column is withheld"
    # No `no-lock` assertion here. Both `no-lock` and **degraded** hang off the
    # lock reading ABSENT, and drift-report.sh picks between them on whether a
    # hook is sitting beside it — bootorg/repo-adopted has one, so the pre-fix
    # wrong answer for THIS fixture is **degraded** and `no-lock` is
    # unreachable. A guard over an unreachable branch is a guard that cannot
    # fail; the assertion below covers the wrong answer this fixture can
    # actually produce.
    assert_row_lacks_cell "$rpt" "repo-adopted" "**degraded**" \
        "per-file skills.lock: the row does NOT declare a degraded hook off a short read"
    assert_row_note_contains "$rpt" "repo-adopted" '`skills.lock`' \
        "per-file skills.lock: Notes name the file that could not be read"

    # ── .claude/settings.json. Wrong answer: **no-entry**, the loudest verdict
    # this column has ("nothing runs it — Silently dead"), invented out of a
    # settings.json whose SessionStart entry is present and correct.
    drift_report_bootorg "$TEST_DIR/drift-perfile-settings.txt" ".claude/settings.json"
    assert_row_contains "$rpt" "repo-adopted" "**fetch-failed**" \
        "per-file settings.json: the row's Status is fetch-failed"
    assert_row_contains "$rpt" "repo-adopted" "?" \
        "per-file settings.json: the skills-bootstrap column is withheld"
    assert_row_lacks_cell "$rpt" "repo-adopted" "**no-entry**" \
        "per-file settings.json: the row does NOT claim the hook is registered nowhere"
    assert_row_note_contains "$rpt" "repo-adopted" '`.claude/settings.json`' \
        "per-file settings.json: Notes name the file that could not be read"

    # Every case must have gone through the guard rather than through some other
    # path that happens to print `?`; the ::error:: is what says the byte counts
    # disagreed.
    if grep -q '::error::.*refusing to report on a partial read' "$TEST_DIR/drift-perfile-settings.txt"; then
        pass "per-file: the short read is announced loudly, not just rendered as ?"
    else
        fail "per-file: no ::error:: naming the partial read"
    fi

    # Restore the untruncated bootorg report for anything that runs after this.
    drift_report_bootorg "$TEST_DIR/drift-perfile-restore.txt"
}

test_drift_report_plugin_copies() {
    echo ""
    echo "=== Test: drift-report.sh (plugin copies of the fleet guidance) ==="

    local bare="$TEST_DIR/bare/fleetorg_plugin-registry"
    local work="$TEST_DIR/work/plugin-registry"
    local dir="plugins/adam-anything-anywhere/hooks/fleet-guidance"
    local rpt="$TEST_DIR/drift-plugin-copy.md"
    local rc expected_sha found_sha
    local side="$TEST_DIR/drift-plugin-copy-plugin-copy-drift.txt"
    rm -rf "$bare" "$work" "$side"
    local marker="plugins/adam-anything-anywhere/hooks/github-write-marker/github-write-marker.sh"
    local recorder="plugins/adam-private-anything-anywhere/hooks/guidance-load-record/guidance-load-record.sh"
    mkdir -p "$bare" "$work/$dir" "$work/${marker%/*}" "$work/${recorder%/*}"
    git init --bare --initial-branch=main "$bare" >/dev/null 2>&1
    git init --initial-branch=main "$work" >/dev/null 2>&1
    git -C "$work" config commit.gpgsign false
    git -C "$work" remote add origin "$bare"
    push_plugin_fixture() {
        git -C "$work" add -A
        git -C "$work" commit -m "fixture state" >/dev/null 2>&1
        git -C "$work" push origin HEAD:main >/dev/null 2>&1
    }
    cp "$REPO_ROOT/agents-md/base.md" "$work/$dir/fleet-guidance.md"
    cp "$REPO_ROOT/.claude/hooks/fleet-memory.sh" "$work/$dir/fleet-memory.sh"
    cp "$REPO_ROOT/.claude/hooks/github-write-marker.sh" "$work/$marker"
    cp "$REPO_ROOT/.claude/hooks/guidance-load-record.sh" "$work/$recorder"
    push_plugin_fixture

    rc=0; run_plugin_copy_report fleetorg/plugin-registry || rc=$?
    assert_contains "$rpt" "## Plugin copies of the fleet guidance" \
        "plugin copies: the report has the section when the copy's owner is scanned"
    assert_row_contains "$rpt" "$dir/fleet-guidance.md" "ok" \
        "plugin copies: a current fleet-guidance.md reads ok"
    assert_row_contains "$rpt" "$dir/fleet-memory.sh" "ok" \
        "plugin copies: a current fleet-memory.sh reads ok"
    assert_contains "$TEST_DIR/drift-plugin-copy-output.txt" "0 plugin fleet-guidance copy(ies) not matching" \
        "plugin copies: the run log counts zero when both match"
    if [[ -f "$side" && ! -s "$side" ]]; then
        pass "plugin copies: the sidecar is written and empty when both copies match"
    else
        fail "plugin copies: the sidecar is written and empty when both copies match"
    fi
    if [[ "$rc" -eq 0 ]]; then
        pass "plugin copies: the report exits 0"
    else
        fail "plugin copies: the report exits 0 — got $rc"
    fi

    # A stale fallback, the state adam-agentskills#113 found: one line short.
    head -n -1 "$REPO_ROOT/agents-md/base.md" >"$work/$dir/fleet-guidance.md"
    push_plugin_fixture
    run_plugin_copy_report fleetorg/plugin-registry || true
    expected_sha=$(sha256sum "$REPO_ROOT/agents-md/base.md")
    found_sha=$(sha256sum "$work/$dir/fleet-guidance.md")
    assert_row_contains "$rpt" "$dir/fleet-guidance.md" "**drifted**" \
        "plugin copies: a stale fleet-guidance.md is reported drifted"
    assert_row_contains "$rpt" "$dir/fleet-guidance.md" "\`${expected_sha:0:8}\` / \`${found_sha:0:8}\`" \
        "plugin copies: the drifted row shows the expected and found hashes"
    assert_row_contains "$rpt" "$dir/fleet-memory.sh" "ok" \
        "plugin copies (control): the untouched copy still reads ok"
    assert_contains "$TEST_DIR/drift-plugin-copy-output.txt" "1 plugin fleet-guidance copy(ies) not matching" \
        "plugin copies: the run log counts the drifted copy"
    assert_contains "$side" "$dir/fleet-guidance.md (drifted)" \
        "plugin copies: the sidecar names the drifted copy for the nudge step"
    assert_not_contains "$side" "fleet-memory.sh" \
        "plugin copies (control): the sidecar leaves out the copy that matches"

    # The two other bundled hooks, each stale: the sidecar names repo and path.
    echo "# old" >>"$work/$marker"
    echo "# old" >>"$work/$recorder"
    push_plugin_fixture
    run_plugin_copy_report fleetorg/plugin-registry || true
    assert_row_contains "$rpt" "$marker" "**drifted**" \
        "plugin copies: a stale github-write-marker.sh is reported drifted"
    assert_row_contains "$rpt" "$recorder" "**drifted**" \
        "plugin copies: a stale guidance-load-record.sh is reported drifted"
    assert_contains "$side" "fleetorg/plugin-registry/$recorder (drifted)" \
        "plugin copies: the sidecar names the repo and path of the stale recorder"

    # A private plugin repo under another owner is skipped, and the log says so.
    run_plugin_copy_report fleetorg/plugin-registry otherorg/private-registry || true
    assert_not_contains "$rpt" "$recorder" \
        "plugin copies: a copy whose repo has another owner is not read"
    assert_contains "$TEST_DIR/drift-plugin-copy-output.txt" "not checked: otherorg/private-registry has another owner" \
        "plugin copies: the log names the copy's repo that was not checked"

    # A copy that is gone is as stale as one that changed.
    git -C "$work" rm -q "$dir/fleet-memory.sh"
    push_plugin_fixture
    run_plugin_copy_report fleetorg/plugin-registry || true
    assert_row_contains "$rpt" "$dir/fleet-memory.sh" "**missing**" \
        "plugin copies: an absent fleet-memory.sh is reported missing"
    assert_contains "$side" "$dir/fleet-memory.sh (missing)" \
        "plugin copies: the sidecar names the missing copy"

    # An owner this run does not scan is not asked at all: no section, and the
    # log says why. This is what keeps fixture runs off the real repo.
    run_plugin_copy_report otherorg/plugin-registry || true
    assert_not_contains "$rpt" "## Plugin copies of the fleet guidance" \
        "plugin copies: no section when the copy's owner is not scanned"
    assert_contains "$TEST_DIR/drift-plugin-copy-output.txt" "not checked: otherorg is not an owner this run scans" \
        "plugin copies: the log says the copies were not checked, and why"
    if [[ ! -e "$side" ]]; then
        pass "plugin copies: no sidecar when the owner is not scanned (absent concludes nothing)"
    else
        fail "plugin copies: no sidecar when the owner is not scanned (absent concludes nothing)"
    fi

    # And the workflow reads it. PARSED, never grepped.
    local wired
    wired=$(node -e '
      const YAML = require("yaml"), fs = require("fs");
      const d = YAML.parse(fs.readFileSync(process.argv[1], "utf8"));
      const job = Object.values(d.jobs || {})[0];
      const nudge = (job.steps || []).find(s => (s.env || {}).SIDECAR === "drift-report-plugin-copy-drift.txt");
      const ok = nudge
        && /Finding-ID: _agent-guidance\/plugin-fleet-guidance-copy-drift/.test(nudge.run)
        && /gh issue close/.test(nudge.run) && /gh issue create/.test(nudge.run)
        && /--label half-built-or-broken --label agent-ready/.test(nudge.run);
      process.stdout.write(ok ? "yes" : "no");
    ' "$REPO_ROOT/.github/workflows/drift-report.yml" 2>/dev/null)
    if [[ "$wired" == "yes" ]]; then
        pass "plugin copies: drift-report.yml opens, updates and closes one labeled issue from the sidecar"
    else
        fail "plugin copies: drift-report.yml opens, updates and closes one labeled issue from the sidecar"
    fi
    unset -f push_plugin_fixture
}

test_drift_report_fleet_payload() {
    echo ""
    echo "=== Test: drift-report.sh (retired owner-only files, contributor rules) ==="

    local bare="$TEST_DIR/bare/fleetorg_repo-payload"
    local work="$TEST_DIR/work/fleet-payload"
    local rpt="$TEST_DIR/drift-fleet-payload.md"
    mkdir -p "$bare" "$work/.claude/hooks"
    git init --bare --initial-branch=main "$bare" >/dev/null 2>&1
    git init --initial-branch=main "$work" >/dev/null 2>&1
    git -C "$work" config commit.gpgsign false
    git -C "$work" remote add origin "$bare"
    cat >"$work/.agents-sync.yml" <<'YAML'
sections: []
YAML
    "$REPO_ROOT/scripts/build-agents-md.sh" >"$work/AGENTS.md"
    mkdir -p "$work/.github"
    cp "$REPO_ROOT/.github/fleet-contributor-rules.md" "$work/.github/fleet-contributor-rules.md"
    push_fleet_payload_fixture

    # ADR 0043: a consumer with only the stub and the contributor rules is
    # current, and the two retired-file columns read "—" (gone, as expected).
    run_fleet_payload_report
    assert_row_contains "$rpt" "fleetorg/repo-payload" "**up-to-date**" \
        "fleet payload: stub plus contributor rules leaves the row up-to-date"
    assert_row_col_equals "$rpt" "fleetorg/repo-payload" "fleet-memory" "—" \
        "fleet payload: an absent fleet-memory.sh is the expected state"
    assert_row_col_equals "$rpt" "fleetorg/repo-payload" "fleet-guidance" "—" \
        "fleet payload: an absent fleet-guidance.md is the expected state"
    assert_row_col_equals "$rpt" "fleetorg/repo-payload" "contributor-rules" "ok" \
        "fleet payload: current contributor rules read ok"

    rm "$work/.github/fleet-contributor-rules.md"
    push_fleet_payload_fixture
    run_fleet_payload_report
    assert_row_col_equals "$rpt" "fleetorg/repo-payload" "contributor-rules" "**missing**" \
        "fleet payload: absent contributor rules read missing"
    printf 'stale\n' >"$work/.github/fleet-contributor-rules.md"
    push_fleet_payload_fixture
    run_fleet_payload_report
    assert_row_col_equals "$rpt" "fleetorg/repo-payload" "contributor-rules" "**drifted**" \
        "fleet payload: stale contributor rules read drifted"
    cp "$REPO_ROOT/.github/fleet-contributor-rules.md" "$work/.github/fleet-contributor-rules.md"
    push_fleet_payload_fixture

    # A leftover payload is drift whatever its bytes: the current base.md, a
    # stale body, and a zero-byte file all read **leftover**.
    cp "$REPO_ROOT/agents-md/base.md" "$work/.claude/hooks/fleet-guidance.md"
    push_fleet_payload_fixture
    run_fleet_payload_report
    assert_row_contains "$rpt" "fleetorg/repo-payload" "**drift-detected**" \
        "fleet payload: a leftover payload drifts the row"
    assert_row_col_equals "$rpt" "fleetorg/repo-payload" "fleet-guidance" "**leftover**" \
        "fleet payload: a leftover payload is named leftover"
    printf 'stale payload\n' >"$work/.claude/hooks/fleet-guidance.md"
    push_fleet_payload_fixture
    run_fleet_payload_report
    assert_row_col_equals "$rpt" "fleetorg/repo-payload" "fleet-guidance" "**leftover**" \
        "fleet payload: a stale leftover payload is still leftover"
    : >"$work/.claude/hooks/fleet-guidance.md"
    push_fleet_payload_fixture
    run_fleet_payload_report
    assert_row_col_equals "$rpt" "fleetorg/repo-payload" "fleet-guidance" "**leftover**" \
        "fleet payload: a zero-byte leftover payload is still leftover"
    rm "$work/.claude/hooks/fleet-guidance.md"
    push_fleet_payload_fixture

    cp "$REPO_ROOT/.claude/hooks/fleet-memory.sh" "$work/.claude/hooks/fleet-memory.sh"
    push_fleet_payload_fixture
    run_fleet_payload_report
    assert_row_contains "$rpt" "fleetorg/repo-payload" "**drift-detected**" \
        "fleet payload: a leftover hook drifts the row"
    assert_row_col_equals "$rpt" "fleetorg/repo-payload" "fleet-memory" "**leftover**" \
        "fleet payload: a leftover hook is named leftover"
    assert_row_col_equals "$rpt" "fleetorg/repo-payload" "fleet-guidance" "—" \
        "fleet payload: a leftover hook does not taint the payload column"

    # A leftover stays visible beside a missing AGENTS.md and a failed build,
    # and neither hides the other's primary status.
    rm "$work/AGENTS.md"
    push_fleet_payload_fixture
    run_fleet_payload_report
    assert_row_contains "$rpt" "fleetorg/repo-payload" "**no-agents-md**" \
        "fleet payload: a leftover does not hide a missing AGENTS.md"
    assert_row_contains "$rpt" "fleetorg/repo-payload" "**leftover**" \
        "fleet payload: the leftover is still visible without AGENTS.md"
    assert_row_lacks_cell "$rpt" "fleetorg/repo-payload" "**drift-detected**" \
        "fleet payload: missing AGENTS.md keeps its primary status"
    "$REPO_ROOT/scripts/build-agents-md.sh" >"$work/AGENTS.md"
    push_fleet_payload_fixture

    # Fail only the expected-content build. The wrapper forwards every other
    # bash invocation to the real binary, so the report and fake gh still run.
    local failbin="$TEST_DIR/fleet-build-failure-bin" real_bash
    real_bash=$(command -v bash)
    mkdir -p "$failbin"
    cat >"$failbin/bash" <<'SH'
#!/bin/sh
if [ "$1" = "$FLEET_TEST_BUILD_PATH" ]; then
    exit 1
fi
exec "$FLEET_TEST_REAL_BASH" "$@"
SH
    chmod +x "$failbin/bash"
    FLEET_TEST_BUILD_PATH="$REPO_ROOT/scripts/build-agents-md.sh" \
    FLEET_TEST_REAL_BASH="$real_bash" \
    PATH="$failbin:$PATH" run_fleet_payload_report
    assert_row_contains "$rpt" "fleetorg/repo-payload" "**update-failed**" \
        "fleet payload: a failed AGENTS.md build keeps update-failed status"
    assert_row_contains "$rpt" "fleetorg/repo-payload" "**leftover**" \
        "fleet payload: the leftover remains visible after a failed build"
    assert_row_lacks_cell "$rpt" "fleetorg/repo-payload" "**drift-detected**" \
        "fleet payload: a leftover does not hide a failed build"
    assert_row_note_contains "$rpt" "fleetorg/repo-payload" 'Could not build expected content' \
        "fleet payload: Notes retain the build failure"

    # Full mode (a repo whose .claude/ cannot be edited) is current without
    # any retired file, and its absent files are not called missing.
    rm "$work/.claude/hooks/fleet-memory.sh"
    AGENTS_MD_MODE=full "$REPO_ROOT/scripts/build-agents-md.sh" >"$work/AGENTS.md"
    push_fleet_payload_fixture
    run_fleet_payload_report
    assert_row_contains "$rpt" "fleetorg/repo-payload" "**up-to-date**" \
        "fleet payload: full-mode managed content matches its full source"
    assert_row_lacks_cell "$rpt" "fleetorg/repo-payload" "**missing**" \
        "fleet payload: full-mode absence is not called missing"

    # A read that failed or came back partial withholds the cell, never
    # guesses it, and names the path.
    "$REPO_ROOT/scripts/build-agents-md.sh" >"$work/AGENTS.md"
    cp "$REPO_ROOT/.claude/hooks/fleet-memory.sh" "$work/.claude/hooks/fleet-memory.sh"
    cp "$REPO_ROOT/agents-md/base.md" "$work/.claude/hooks/fleet-guidance.md"
    push_fleet_payload_fixture
    run_fleet_payload_report ".claude/hooks/fleet-guidance.md"
    assert_row_contains "$rpt" "fleetorg/repo-payload" "**fetch-failed**" \
        "fleet payload: payload read error withholds the row"
    assert_row_col_equals "$rpt" "fleetorg/repo-payload" "fleet-guidance" "?" \
        "fleet payload: payload read error is unknown"
    assert_row_lacks_cell "$rpt" "fleetorg/repo-payload" "**missing**" \
        "fleet payload: failed read is not missing"
    assert_row_note_contains "$rpt" "fleetorg/repo-payload" '`.claude/hooks/fleet-guidance.md`' \
        "fleet payload: failed path is named in Notes"

    run_fleet_payload_report ".claude/hooks/fleet-memory.sh"
    assert_row_contains "$rpt" "fleetorg/repo-payload" "**fetch-failed**" \
        "fleet payload: hook read error withholds the row"
    assert_row_col_equals "$rpt" "fleetorg/repo-payload" "fleet-memory" "?" \
        "fleet payload: hook read error is unknown"
    assert_row_note_contains "$rpt" "fleetorg/repo-payload" '`.claude/hooks/fleet-memory.sh`' \
        "fleet payload: failed hook path is named in Notes"

    run_fleet_payload_report "" ".claude/hooks/fleet-guidance.md"
    assert_row_contains "$rpt" "fleetorg/repo-payload" "**fetch-failed**" \
        "fleet payload: partial payload read withholds the row"
    assert_row_note_contains "$rpt" "fleetorg/repo-payload" '`.claude/hooks/fleet-guidance.md`' \
        "fleet payload: partial payload path is named in Notes"

    run_fleet_payload_report "" ".claude/hooks/fleet-memory.sh"
    assert_row_contains "$rpt" "fleetorg/repo-payload" "**fetch-failed**" \
        "fleet payload: partial hook read withholds the row"
    assert_row_col_equals "$rpt" "fleetorg/repo-payload" "fleet-memory" "?" \
        "fleet payload: partial hook read is unknown"
}

test_drift_report_bootstrap() {
    echo ""
    echo "=== Test: drift-report.sh (skills-bootstrap column) ==="

    # Observe the fully-delivered state produced by test_sync_bootstrap.
    local rpt="$TEST_DIR/drift-bootstrap.md"
    local output
    output=$(
        GITHUB_REPOSITORY_OWNER=bootorg \
        MOCK_BARE_DIR="$TEST_DIR/bare" \
        REPOS_YML="$TEST_DIR/repos.yml" \
        DRIFT_REPORT_OUTPUT="$rpt" \
        PATH="$TEST_DIR/bin:$PATH" \
        "$REPO_ROOT/scripts/drift-report.sh" 2>&1
    ) || true
    echo "$output" > "$TEST_DIR/drift-bootstrap-output.txt"

    assert_contains "$rpt" "skills-bootstrap" "drift report has a skills-bootstrap column"
    assert_contains "$rpt" "skills-bootstrap legend" "drift report has a skills-bootstrap legend"

    assert_row_contains "$rpt" "repo-adopted" "ok" "drift report: repo-adopted is ok"
    # The cheapest answer to invisible lock staleness: print what each lock
    # pins, per federated source.
    assert_row_note_contains "$rpt" "repo-adopted" "lock: agentskills@1111111 + cms-platform@2222222" "drift report: repo-adopted's federated lock pins are shown"
    assert_row_contains "$rpt" "repo-no-lock" "no-lock" "drift report: repo-no-lock shows the withheld state"

    # ── The three states that never self-heal must not hide inside
    #    `**missing**`, whose whole meaning is "the next sync delivers it".
    assert_row_contains "$rpt" "repo-ignored" "**blocked**" "drift report: a gitignored .claude/ is blocked, not missing"
    assert_row_note_contains "$rpt" "repo-ignored" '`.claude/` gitignored' "drift report: repo-ignored's Notes name the reason"
    assert_row_contains "$rpt" "repo-unparseable" "**refused**" "drift report: an unparseable settings.json is refused, not missing"
    assert_row_note_contains "$rpt" "repo-unparseable" '`settings.json` unparseable' "drift report: repo-unparseable's Notes name the reason"
    assert_row_contains "$rpt" "repo-hook-no-lock" "**degraded**" "drift report: a hook with no lock is degraded, not no-lock and not ok"

    # A `.gitignore` that says nothing about `.claude/` must not blocked-flag
    # a healthy repo: the probe keys on a rule that MATCHES the artifact.
    assert_row_contains "$rpt" "repo-adopted" "ok" "drift report: an unrelated .gitignore leaves the happy path ok"

    # The legend no longer delegates the distinction to a log the reader has
    # to go find.
    assert_not_contains "$rpt" "check the sync log for a gitignored" "drift report: the missing legend no longer punts to the sync log"
    assert_contains "$rpt" "| **blocked** |" "drift report: legend documents blocked"
    assert_contains "$rpt" "| **refused** |" "drift report: legend documents refused"

    # repo-not-allowed carries a lock but no hook and is not allowlisted, so
    # the bootstrap column must stay blank rather than inventing a to-do.
    if grep -F "repo-not-allowed" "$rpt" | grep -qF "no-lock"; then
        fail "drift report: non-allowlisted repo has no bootstrap state"
    else
        pass "drift report: non-allowlisted repo has no bootstrap state"
    fi
}

test_drift_report_cron_classification() {
    echo ""
    echo "=== Test: drift-report.sh (cron-coverage classification) ==="

    # Drop one repo from both keys — the state a newly created repo is in.
    # `repo-not-allowed` is chosen because nothing else asserts on its row, and
    # the deletion is anchored to the flow-sequence spelling so it cannot reach
    # into skills_bootstrap.repos.
    sed 's/, repo-not-allowed,/,/' "$TEST_DIR/repos.yml" > "$TEST_DIR/repos-uncron.yml"

    # Prove the fixture actually changed: a no-op sed would make every
    # assertion below pass against an unmodified file.
    if diff -q "$TEST_DIR/repos.yml" "$TEST_DIR/repos-uncron.yml" >/dev/null; then
        fail "drift report: the unclassified-repo fixture did not change repos.yml"
        return
    fi

    local rpt="$TEST_DIR/drift-cron.md"
    local output
    output=$(
        GITHUB_REPOSITORY_OWNER=bootorg \
        MOCK_BARE_DIR="$TEST_DIR/bare" \
        REPOS_YML="$TEST_DIR/repos-uncron.yml" \
        DRIFT_REPORT_OUTPUT="$rpt" \
        PATH="$TEST_DIR/bin:$PATH" \
        "$REPO_ROOT/scripts/drift-report.sh" 2>&1
    ) || true
    echo "$output" > "$TEST_DIR/drift-uncron-output.txt"

    assert_contains "$rpt" "Unclassified for cron coverage (1)" \
        "drift report: an unclassified repo is counted"
    assert_contains "$rpt" "bootorg/repo-not-allowed" \
        "drift report: the unclassified repo is named"
    assert_contains "$rpt" "cron_coverage.out_of_scope" \
        "drift report: the finding says which keys resolve it"
    assert_contains "$TEST_DIR/drift-uncron-output.txt" "1 repo(s) unclassified for cron coverage" \
        "drift report: the run log surfaces the count too"

    # Classified repos must NOT be swept in with it.
    if grep -q '^> - `bootorg/repo-adopted`' "$rpt"; then
        fail "drift report: a classified repo was reported unclassified"
    else
        pass "drift report: classified repos are not flagged"
    fi

    # THE SIDECAR drift-report.yml turns into the "Unclassified for cron
    # coverage" issue (#423), exactly one name, so a classified repo leaking
    # into it is visible too.
    local side="$TEST_DIR/drift-cron-cron-unclassified.txt"
    if [[ -f "$side" && "$(cat "$side")" == "bootorg/repo-not-allowed" ]]; then
        pass "drift report: the cron sidecar names exactly the unclassified repo"
    else
        fail "drift report: the cron sidecar names exactly the unclassified repo — got: $(tr '\n' ' ' <"$side" 2>/dev/null)"
    fi

    # CONTROL: the unmodified registry writes the sidecar EMPTY, so absent can
    # keep meaning "did not run" and empty "looked, found nothing".
    local cside="$TEST_DIR/drift-cron-control-cron-unclassified.txt"
    GITHUB_REPOSITORY_OWNER=bootorg \
    MOCK_BARE_DIR="$TEST_DIR/bare" \
    REPOS_YML="$TEST_DIR/repos.yml" \
    DRIFT_REPORT_OUTPUT="$TEST_DIR/drift-cron-control.md" \
    PATH="$TEST_DIR/bin:$PATH" \
    "$REPO_ROOT/scripts/drift-report.sh" >/dev/null 2>&1 || true
    if [[ -f "$cside" && ! -s "$cside" ]]; then
        pass "drift report (control): the cron sidecar is written and empty when every repo is classified"
    else
        fail "drift report (control): the cron sidecar is written and empty when every repo is classified — present: $([[ -f "$cside" ]] && echo yes || echo no), got: $(tr '\n' ' ' <"$cside" 2>/dev/null)"
    fi

    # And the workflow actually reads it. PARSED, never grepped: a needle in a
    # comment would satisfy a line scan.
    local wired
    wired=$(node -e '
      const YAML = require("yaml"), fs = require("fs");
      const d = YAML.parse(fs.readFileSync(process.argv[1], "utf8"));
      const steps = Object.values(d.jobs || {}).flatMap(j => j.steps || []);
      const nudge = steps.find(s => (s.env || {}).SIDECAR === "drift-report-cron-unclassified.txt");
      const publish = steps.find(s => /git add -f drift-report-cron-unclassified\.txt/.test(s.run || ""));
      const ok = nudge && nudge.env.ISSUE_TITLE === "Unclassified for cron coverage"
        && /gh issue close/.test(nudge.run) && /gh issue create/.test(nudge.run)
        && publish && steps.indexOf(publish) < steps.indexOf(nudge);
      process.stdout.write(ok ? "yes" : "no");
    ' "$REPO_ROOT/.github/workflows/drift-report.yml" 2>/dev/null)
    if [[ "$wired" == "yes" ]]; then
        pass "drift report: drift-report.yml publishes the cron sidecar, then opens and closes its own issue from it"
    else
        fail "drift report: drift-report.yml publishes the cron sidecar, then opens and closes its own issue from it"
    fi
}

test_drift_report_bootstrap_unmanaged() {
    echo ""
    echo "=== Test: drift-report.sh (unmanaged hook detection) ==="

    # The sync has no delete semantics: dropping a repo from the allowlist
    # leaves its hook in place, still running. `unmanaged` is the only thing
    # in the fleet that would ever say so.
    sed '/- repo-adopted/d' "$TEST_DIR/repos.yml" > "$TEST_DIR/repos-dropped.yml"

    local rpt="$TEST_DIR/drift-unmanaged.md"
    local output
    output=$(
        GITHUB_REPOSITORY_OWNER=bootorg \
        MOCK_BARE_DIR="$TEST_DIR/bare" \
        REPOS_YML="$TEST_DIR/repos-dropped.yml" \
        DRIFT_REPORT_OUTPUT="$rpt" \
        PATH="$TEST_DIR/bin:$PATH" \
        "$REPO_ROOT/scripts/drift-report.sh" 2>&1
    ) || true
    echo "$output" > "$TEST_DIR/drift-unmanaged-output.txt"

    assert_row_contains "$rpt" "repo-adopted" "**unmanaged**" "drift report: a hook left behind by a de-allowlisted repo is flagged unmanaged"
}

test_drift_report_bootstrap_registry() {
    echo ""
    echo "=== Test: drift-report.sh (the registry is not an unmanaged hook) ==="

    # The registry AUTHORS the hook and is deliberately off the allowlist, so
    # a naive "not allowlisted + has a hook" rule points `unmanaged`'s "remove
    # it by hand" advice straight at the source of truth. Scan it as a target
    # once and prove it does not.
    local rpt="$TEST_DIR/drift-registry.md"
    local output
    output=$(
        GITHUB_REPOSITORY_OWNER=bootorg \
        MOCK_INCLUDE_REGISTRY=1 \
        MOCK_BARE_DIR="$TEST_DIR/bare" \
        REPOS_YML="$TEST_DIR/repos.yml" \
        DRIFT_REPORT_OUTPUT="$rpt" \
        PATH="$TEST_DIR/bin:$PATH" \
        "$REPO_ROOT/scripts/drift-report.sh" 2>&1
    ) || true
    echo "$output" > "$TEST_DIR/drift-registry-output.txt"

    if grep -F "bootorg/agentskills" "$rpt" | grep -qF "**unmanaged**"; then
        fail "drift report: the registry that authors the hook is not flagged unmanaged"
    else
        pass "drift report: the registry that authors the hook is not flagged unmanaged"
    fi
}

test_drift_report_probe_cleanup() {
    echo ""
    echo "=== Test: drift-report.sh (ignore probe is cleaned up) ==="

    # `bootstrap_blocked` creates one `mktemp -d` probe per RUN — it is reused
    # across repos, which is what `IGNORE_PROBE_DIR` memoizes — and nothing ever
    # removed it, so every run left one behind; this suite alone leaked three.
    # Point TMPDIR at an empty directory of our own so whatever the run leaves
    # behind is unambiguously the probe and nothing else.
    local probe_tmp="$TEST_DIR/probe-tmpdir"
    rm -rf "$probe_tmp"
    mkdir -p "$probe_tmp"

    # Every drift test used to write the report to the same fixed path, so the
    # preceding one could leave the very same `repo-ignored | **blocked**` row
    # there from its own bootorg fixtures, and the guard below could read that
    # stale row and pass even when the script under test never ran at all --
    # it used to require an `rm -f "$REPO_ROOT/drift-report.md"` right here,
    # immediately before the run, so the row could only have come from THIS
    # invocation. Named under $TEST_DIR via DRIFT_REPORT_OUTPUT below, this
    # run's report cannot collide with any other test's, so there is nothing
    # left to delete.
    local rpt="$TEST_DIR/drift-cleanup.md"

    local output
    output=$(
        GITHUB_REPOSITORY_OWNER=bootorg \
        MOCK_BARE_DIR="$TEST_DIR/bare" \
        REPOS_YML="$TEST_DIR/repos.yml" \
        DRIFT_REPORT_OUTPUT="$rpt" \
        PATH="$TEST_DIR/bin:$PATH" \
        TMPDIR="$probe_tmp" \
        "$REPO_ROOT/scripts/drift-report.sh" 2>&1
    ) || true
    echo "$output" > "$TEST_DIR/drift-cleanup-output.txt"

    # Guard against a vacuous pass. If no repo reaches the probe, no directory
    # is ever created and the leak check below would pass without testing
    # anything. `repo-ignored` reaches `**blocked**` only THROUGH the probe, so
    # this assertion is what proves the run exercised the path.
    assert_row_contains "$rpt" "repo-ignored" "**blocked**" \
        "drift report cleanup: the run actually exercised the ignore probe"

    local leftover
    leftover=$(find "$probe_tmp" -mindepth 1 -maxdepth 1)
    if [[ -z "$leftover" ]]; then
        pass "drift report: the ignore probe directory is removed on exit"
    else
        fail "drift report: the ignore probe directory is removed on exit — left behind: $(echo "$leftover" | tr '\n' ' ')"
    fi
}

test_sync_bootstrap() {
    echo ""
    echo "=== Test: sync.sh (skills-bootstrap delivery) ==="

    local output
    output=$(
        GITHUB_REPOSITORY_OWNER=bootorg \
        MOCK_BARE_DIR="$TEST_DIR/bare" \
        REPOS_YML="$TEST_DIR/repos.yml" \
        PATH="$TEST_DIR/bin:$PATH" \
        "$REPO_ROOT/scripts/sync.sh" 2>&1
    ) || true
    echo "$output" > "$TEST_DIR/sync-bootstrap.txt"

    assert_contains "$TEST_DIR/sync-bootstrap.txt" "pinned hook fetched" "bootstrap: pinned hook fetched and digest verified"

    # ── The gitignore fleet-killer. `git add` on an ignored path exits 1 and
    #    would abort the whole run under set -euo pipefail. repo-ignored sorts
    #    THIRD, so the three repos after it prove the run survived.
    assert_contains "$TEST_DIR/sync-bootstrap.txt" ".claude/ is gitignored in bootorg/repo-ignored" "bootstrap: gitignored .claude/ is detected and warned, not force-added"
    assert_contains "$TEST_DIR/sync-bootstrap.txt" "=== bootorg/repo-no-lock ===" "bootstrap: the run SURVIVES a gitignored .claude/ (later repos still processed)"
    assert_contains "$TEST_DIR/sync-bootstrap.txt" "=== bootorg/repo-unparseable ===" "bootstrap: the run reaches the last repo after the gitignored one"
    assert_contains "$TEST_DIR/sync-bootstrap.txt" "6 synced" "bootstrap: all six bootorg repos synced"
    assert_contains "$TEST_DIR/sync-bootstrap.txt" "0 failed" "bootstrap: no repo failures"

    # ── repo-adopted: hook delivered, registration APPENDED, lock untouched.
    local adopted="$TEST_DIR/verify-bootstrap-adopted"
    git clone "$TEST_DIR/bare/bootorg_repo-adopted" "$adopted" 2>/dev/null || {
        fail "repo-adopted: could not clone"
        return
    }
    if [[ -f "$adopted/.claude/hooks/skills-bootstrap.sh" ]]; then
        pass "repo-adopted: hook file delivered"
    else
        fail "repo-adopted: hook file delivered"
    fi
    if cmp -s "$adopted/.claude/hooks/skills-bootstrap.sh" "$TEST_DIR/pinned-hook.sh"; then
        pass "repo-adopted: delivered hook is byte-identical to the pinned copy"
    else
        fail "repo-adopted: delivered hook is byte-identical to the pinned copy"
    fi
    assert_contains "$adopted/.claude/settings.json" "setup-hooks.sh" "repo-adopted: pre-existing SessionStart entry preserved"
    assert_contains "$adopted/.claude/settings.json" "skills-bootstrap.sh" "repo-adopted: bootstrap entry appended"

    # THE non-negotiable: the federated lock must survive byte-for-byte.
    if cmp -s "$adopted/skills.lock" "$TEST_DIR/repo-adopted.skills.lock.orig"; then
        pass "repo-adopted: federated skills.lock byte-identical — the sync never writes it"
    else
        fail "repo-adopted: federated skills.lock byte-identical — the sync never writes it"
    fi
    assert_contains "$adopted/skills.lock" "bootorg/cms-platform" "repo-adopted: the lock's second federated source survives"

    # ── repo-no-lock: allowlisted but undeclared → withhold, and say why.
    assert_contains "$TEST_DIR/sync-bootstrap.txt" "no skills.lock in the repo yet" "repo-no-lock: withheld with a stated reason"
    local nolock="$TEST_DIR/verify-bootstrap-nolock"
    git clone "$TEST_DIR/bare/bootorg_repo-no-lock" "$nolock" 2>/dev/null || {
        fail "repo-no-lock: could not clone"
        return
    }
    # `.claude/` DOES exist here now — fleet-memory is delivered to every
    # synced repo, unconditionally, because every synced repo's AGENTS.md is
    # simultaneously reduced to the stub that depends on it. What must still be
    # withheld is the BOOTSTRAP hook specifically, so the assertion names that
    # file instead of the directory it happens to share.
    if [[ -e "$nolock/$HOOK_REL_PATH_T" ]]; then
        fail "repo-no-lock: skills-bootstrap withheld"
    else
        pass "repo-no-lock: skills-bootstrap withheld"
    fi
    if [[ ! -e "$nolock/$FLEET_HOOK_REL_PATH_T" && ! -e "$nolock/$FLEET_PAYLOAD_REL_PATH_T" ]]; then
        pass "repo-no-lock: neither fleet-memory.sh nor fleet-guidance.md is delivered (ADR 0043)"
    else
        fail "repo-no-lock: neither fleet-memory.sh nor fleet-guidance.md is delivered (ADR 0043)"
    fi
    # ADR 0043: the contributor rules go to every synced repo, byte for byte.
    if cmp -s "$nolock/.github/fleet-contributor-rules.md" "$REPO_ROOT/.github/fleet-contributor-rules.md"; then
        pass "repo-no-lock: contributor rules delivered byte for byte"
    else
        fail "repo-no-lock: contributor rules delivered byte for byte"
    fi
    if [[ ! -e "$nolock/$GREC_REL_PATH_T" ]] && ! grep -qF "guidance-load-record" "$nolock/.claude/settings.json" 2>/dev/null; then
        pass "repo-no-lock: guidance-load-record is neither delivered nor registered on Stop (ADR 0043)"
    else
        fail "repo-no-lock: guidance-load-record is neither delivered nor registered on Stop (ADR 0043)"
    fi
    if ! grep -qF "fleet-memory" "$nolock/.claude/settings.json" 2>/dev/null; then
        pass "repo-no-lock: fleet-memory is not registered on SessionStart (ADR 0043)"
    else
        fail "repo-no-lock: fleet-memory is not registered on SessionStart (ADR 0043)"
    fi
    if [[ -e "$nolock/skills.lock" ]]; then
        fail "repo-no-lock: the sync did NOT create a skills.lock"
    else
        pass "repo-no-lock: the sync did NOT create a skills.lock"
    fi

    # ── repo-not-allowed: has a lock, but the fleet never allowlisted it.
    local notallowed="$TEST_DIR/verify-bootstrap-notallowed"
    git clone "$TEST_DIR/bare/bootorg_repo-not-allowed" "$notallowed" 2>/dev/null || {
        fail "repo-not-allowed: could not clone"
        return
    }
    if [[ -e "$notallowed/$HOOK_REL_PATH_T" ]]; then
        fail "repo-not-allowed: a lock alone does NOT trigger bootstrap delivery"
    else
        pass "repo-not-allowed: a lock alone does NOT trigger bootstrap delivery"
    fi
    if [[ ! -e "$notallowed/$FLEET_HOOK_REL_PATH_T" ]]; then
        pass "repo-not-allowed: fleet-memory is not delivered, allowlisted or not (ADR 0043)"
    else
        fail "repo-not-allowed: fleet-memory is not delivered, allowlisted or not (ADR 0043)"
    fi

    # ── repo-ignored: warned above; nothing may have landed.
    local ignored="$TEST_DIR/verify-bootstrap-ignored"
    git clone "$TEST_DIR/bare/bootorg_repo-ignored" "$ignored" 2>/dev/null || {
        fail "repo-ignored: could not clone"
        return
    }
    if [[ -f "$ignored/.claude/hooks/skills-bootstrap.sh" ]]; then
        fail "repo-ignored: no hook committed into a repo that gitignores .claude/"
    else
        pass "repo-ignored: no hook committed into a repo that gitignores .claude/"
    fi

    # THE FAIL-SAFE, asserted end-to-end rather than trusted. A repo that
    # gitignores .claude/ can never receive fleet-memory, so it must keep the
    # FULL guidance inlined. Shipping it the stub instead would delete its
    # guidance and leave a note pointing at a delivery that cannot happen —
    # and it would do so silently, since the stub is a perfectly well-formed
    # AGENTS.md. Sentinels are derived, not hardcoded, so reorganising either
    # file is a rename here and not a failure.
    local full_sentinel stub_sentinel
    full_sentinel=$(grep -m1 '^## ' "$REPO_ROOT/agents-md/base.md")
    stub_sentinel=$(grep -m1 '^## ' "$REPO_ROOT/agents-md/stub.md")
    if [[ -z "$full_sentinel" || -z "$stub_sentinel" ]]; then
        fail "repo-ignored: could not derive full/stub sentinels — the assertions below would be vacuous"
    else
        if [[ -f "$ignored/.claude/hooks/fleet-memory.sh" ]]; then
            fail "repo-ignored: fleet-memory also withheld from a repo that gitignores .claude/"
        else
            pass "repo-ignored: fleet-memory also withheld from a repo that gitignores .claude/"
        fi
        if [[ -e "$ignored/$GREC_REL_PATH_T" ]]; then
            fail "repo-ignored: guidance-load-record withheld with fleet-memory"
        else
            pass "repo-ignored: guidance-load-record withheld with fleet-memory"
        fi
        assert_contains "$ignored/AGENTS.md" "$full_sentinel" "repo-ignored: keeps the FULL guidance inline (undeliverable repo)"
        assert_contains "$ignored/AGENTS.md" "$stub_sentinel" "repo-ignored: gets the stub (full mode is stub plus contributor rules)"
        assert_contains "$ignored/AGENTS.md" "Managed by _agent-guidance: built by scripts/build-contributor-rules.js" "repo-ignored: gets the contributor rules inline too"
        assert_contains "$ignored/AGENTS.md" "Mode: full" "repo-ignored: AGENTS.md records full mode"
        if cmp -s "$ignored/.github/fleet-contributor-rules.md" "$REPO_ROOT/.github/fleet-contributor-rules.md"; then
            pass "repo-ignored: contributor rules delivered even in full mode"
        else
            fail "repo-ignored: contributor rules delivered even in full mode"
        fi
    fi

    # ── repo-unparseable: refuse to edit, deliver nothing, leave it alone.
    assert_contains "$TEST_DIR/sync-bootstrap.txt" "is not parseable JSON — refusing to edit it" "repo-unparseable: refusal is logged"
    local unparse="$TEST_DIR/verify-bootstrap-unparseable"
    git clone "$TEST_DIR/bare/bootorg_repo-unparseable" "$unparse" 2>/dev/null || {
        fail "repo-unparseable: could not clone"
        return
    }
    # Same fail-safe on the other undeliverable shape: a settings.json we will
    # not rewrite means the hook can never be registered there.
    assert_contains "$unparse/AGENTS.md" "$full_sentinel" "repo-unparseable: keeps the FULL guidance inline (undeliverable repo)"
    assert_contains "$unparse/AGENTS.md" "Mode: full" "repo-unparseable: AGENTS.md records full mode"
    if cmp -s "$unparse/.claude/settings.json" "$TEST_DIR/repo-unparseable.settings.orig"; then
        pass "repo-unparseable: settings.json byte-identical (never rewritten)"
    else
        fail "repo-unparseable: settings.json byte-identical (never rewritten)"
    fi
    if [[ -f "$unparse/.claude/hooks/skills-bootstrap.sh" ]]; then
        fail "repo-unparseable: hook withheld too (a hook nothing runs is silently dead)"
    else
        pass "repo-unparseable: hook withheld too (a hook nothing runs is silently dead)"
    fi

    # ── A build that fails for ONE repo must count that repo as failed and
    #    let the run go on, never abort the fleet under set -e. A copied tree
    #    whose build script fails only inside repo-ignored's clone (third of
    #    six); --dry-run keeps the leg from writing to the fleet.
    local btree="$TEST_DIR/build-fail-tree" bout="$TEST_DIR/sync-build-fail.txt" brc=0
    rm -rf "$btree"; mkdir -p "$btree/.github"
    cp -r "$REPO_ROOT/scripts" "$REPO_ROOT/agents-md" "$REPO_ROOT/templates" "$btree/"
    cp "$REPO_ROOT/.github/fleet-contributor-rules.md" "$btree/.github/"
    mv "$btree/scripts/build-agents-md.sh" "$btree/scripts/build-agents-md.real.sh"
    printf '#!/usr/bin/env bash\ncase "$PWD" in *_repo-ignored) echo "stub build failure" >&2; exit 3 ;; esac\nexec %q "$@"\n' \
        "$btree/scripts/build-agents-md.real.sh" > "$btree/scripts/build-agents-md.sh"
    chmod +x "$btree/scripts/build-agents-md.sh"
    GITHUB_REPOSITORY_OWNER=bootorg \
    MOCK_BARE_DIR="$TEST_DIR/bare" \
    REPOS_YML="$TEST_DIR/repos.yml" \
    PATH="$TEST_DIR/bin:$PATH" \
    "$btree/scripts/sync.sh" --dry-run > "$bout" 2>&1 || brc=$?
    assert_contains "$bout" "stub build failure" "build failure: the stub build ran and failed"
    assert_contains "$bout" "bootorg/repo-ignored: could not build AGENTS.md" "build failure: the failing repo is named"
    assert_contains "$bout" "=== bootorg/repo-unparseable ===" "build failure: the run reaches the last repo"
    assert_contains "$bout" "1 failed ===" "build failure: counted as one failed repo"
    [[ "$brc" -ne 0 ]] && pass "build failure: the run exits nonzero (rc=$brc)" \
        || fail "build failure: the run exits nonzero"
}

test_sync_bootstrap_idempotent() {
    echo ""
    echo "=== Test: sync.sh (skills-bootstrap idempotence on re-run) ==="

    local output
    output=$(
        GITHUB_REPOSITORY_OWNER=bootorg \
        MOCK_BARE_DIR="$TEST_DIR/bare" \
        REPOS_YML="$TEST_DIR/repos.yml" \
        PATH="$TEST_DIR/bin:$PATH" \
        "$REPO_ROOT/scripts/sync.sh" 2>&1
    ) || true
    echo "$output" > "$TEST_DIR/sync-bootstrap-2.txt"

    assert_contains "$TEST_DIR/sync-bootstrap-2.txt" "6 skipped" "re-run: every bootorg repo is now up to date"
    assert_contains "$TEST_DIR/sync-bootstrap-2.txt" "0 synced" "re-run: nothing re-committed"

    local adopted="$TEST_DIR/verify-bootstrap-adopted-2"
    git clone "$TEST_DIR/bare/bootorg_repo-adopted" "$adopted" 2>/dev/null || {
        fail "repo-adopted (re-run): could not clone"
        return
    }
    local groups
    groups=$(python3 -c "import json;print(len(json.load(open('$adopted/.claude/settings.json'))['hooks']['SessionStart']))")
    # Two groups: the repo's own and skills-bootstrap. A second run must not
    # append a duplicate of the hook, and (ADR 0043) the sync registers no
    # fleet-memory or Stop entry at all.
    if [[ "$groups" -eq 2 ]]; then
        pass "re-run: still exactly 2 SessionStart groups (registration not duplicated)"
    else
        fail "re-run: still exactly 2 SessionStart groups — got $groups"
    fi
    groups=$(python3 -c "import json;print(len(json.load(open('$adopted/.claude/settings.json'))['hooks'].get('Stop', [])))")
    if [[ "$groups" -eq 0 ]]; then
        pass "re-run: no Stop group (guidance-load-record is no longer registered)"
    else
        fail "re-run: no Stop group — got $groups"
    fi
    if cmp -s "$adopted/skills.lock" "$TEST_DIR/repo-adopted.skills.lock.orig"; then
        pass "re-run: skills.lock STILL byte-identical"
    else
        fail "re-run: skills.lock STILL byte-identical"
    fi
}

test_sync_bootstrap_drift() {
    echo ""
    echo "=== Test: sync.sh (drifted hook is re-pinned) ==="

    # Hand-edit the delivered hook on main, exactly as a well-meaning local
    # patch (or a stale older pin) would leave it.
    local w="$TEST_DIR/work/drift-adopted"
    rm -rf "$w"
    git clone "$TEST_DIR/bare/bootorg_repo-adopted" "$w" >/dev/null 2>&1
    git -C "$w" config commit.gpgsign false
    printf '# hand-edited, drifted\n' >> "$w/.claude/hooks/skills-bootstrap.sh"
    git -C "$w" add -A >/dev/null 2>&1
    git -C "$w" commit -m "drift the hook" >/dev/null 2>&1
    git -C "$w" push origin HEAD:main >/dev/null 2>&1

    local output
    output=$(
        GITHUB_REPOSITORY_OWNER=bootorg \
        MOCK_BARE_DIR="$TEST_DIR/bare" \
        REPOS_YML="$TEST_DIR/repos.yml" \
        PATH="$TEST_DIR/bin:$PATH" \
        "$REPO_ROOT/scripts/sync.sh" 2>&1
    ) || true
    echo "$output" > "$TEST_DIR/sync-bootstrap-drift.txt"

    assert_contains "$TEST_DIR/sync-bootstrap-drift.txt" "hook differed from the pin — overwritten" "drift: the divergent hook is overwritten, not preserved"

    local v="$TEST_DIR/verify-bootstrap-drift"
    git clone "$TEST_DIR/bare/bootorg_repo-adopted" "$v" 2>/dev/null || {
        fail "drift: could not clone"
        return
    }
    if cmp -s "$v/.claude/hooks/skills-bootstrap.sh" "$TEST_DIR/pinned-hook.sh"; then
        pass "drift: hook restored byte-identical to the pinned copy"
    else
        fail "drift: hook restored byte-identical to the pinned copy"
    fi
    assert_not_contains "$v/.claude/hooks/skills-bootstrap.sh" "hand-edited, drifted" "drift: the local edit is gone"
    if cmp -s "$v/skills.lock" "$TEST_DIR/repo-adopted.skills.lock.orig"; then
        pass "drift: skills.lock STILL byte-identical through the overwrite"
    else
        fail "drift: skills.lock STILL byte-identical through the overwrite"
    fi
}

# ── Test 5d2: an already-wired repo with the pre-fork matcher is migrated ──
#
# #173: since Claude Code 2.1.214 a forked session reports SessionStart source
# `fork`, so a consumer the sync wired with `startup|resume` skips both fleet
# hooks on every fork. The next sync must widen exactly those two matchers in
# place: no duplicate group, the repo's own startup|resume group untouched,
# and a run after that is a no-op. Leaves repo-adopted fully delivered, the
# state the drift-report tests that follow expect.
test_sync_bootstrap_fork_migration() {
    echo ""
    echo "=== Test: sync.sh (legacy startup|resume matcher is widened to fork) ==="

    local w="$TEST_DIR/work/fork-migration-adopted"
    rm -rf "$w"
    git clone "$TEST_DIR/bare/bootorg_repo-adopted" "$w" >/dev/null 2>&1
    git -C "$w" config commit.gpgsign false
    python3 - "$w/.claude/settings.json" <<'PY'
import json, sys
p = sys.argv[1]
doc = json.load(open(p, encoding="utf-8"))
for g in doc["hooks"]["SessionStart"]:
    if g.get("matcher") == "startup|resume|fork":
        g["matcher"] = "startup|resume"
open(p, "w", encoding="utf-8").write(json.dumps(doc, indent=2) + "\n")
PY
    cp "$w/.claude/settings.json" "$TEST_DIR/fork-migration.before.json"
    git -C "$w" add -A >/dev/null 2>&1
    git -C "$w" commit -m "wire with the pre-fork matcher" >/dev/null 2>&1
    git -C "$w" push origin HEAD:main >/dev/null 2>&1

    local rpt="$TEST_DIR/drift-fork-migration.md"
    GITHUB_REPOSITORY_OWNER=bootorg \
    MOCK_BARE_DIR="$TEST_DIR/bare" \
    REPOS_YML="$TEST_DIR/repos.yml" \
    DRIFT_REPORT_OUTPUT="$rpt" \
    PATH="$TEST_DIR/bin:$PATH" \
    "$REPO_ROOT/scripts/drift-report.sh" >/dev/null 2>&1 || true
    assert_row_contains "$rpt" "repo-adopted" "**stale-matcher**" "fork migration: the drift report flags the legacy matcher"
    assert_contains "$rpt" "| **stale-matcher** |" "fork migration: legend documents stale-matcher"

    local output
    output=$(
        GITHUB_REPOSITORY_OWNER=bootorg \
        MOCK_BARE_DIR="$TEST_DIR/bare" \
        REPOS_YML="$TEST_DIR/repos.yml" \
        PATH="$TEST_DIR/bin:$PATH" \
        "$REPO_ROOT/scripts/sync.sh" 2>&1
    ) || true
    echo "$output" > "$TEST_DIR/sync-fork-migration.txt"
    assert_contains "$TEST_DIR/sync-fork-migration.txt" "skills-bootstrap: settings.json — migrated." "fork migration: skills-bootstrap's matcher migrated"
    assert_not_contains "$TEST_DIR/sync-fork-migration.txt" "fleet-memory: settings.json" "fork migration: the sync no longer touches a fleet-memory registration (ADR 0043)"

    local v="$TEST_DIR/verify-fork-migration"
    rm -rf "$v"
    git clone "$TEST_DIR/bare/bootorg_repo-adopted" "$v" 2>/dev/null || {
        fail "fork migration: could not clone"
        return
    }
    local rc=0 shape
    shape=$(python3 - "$TEST_DIR/fork-migration.before.json" "$v/.claude/settings.json" 2>&1 <<'PY'
import json, sys
before = json.load(open(sys.argv[1], encoding="utf-8"))
after = json.load(open(sys.argv[2], encoding="utf-8"))
groups = after["hooks"]["SessionStart"]
assert len(groups) == 2, "expected 2 SessionStart groups, got %d" % len(groups)
by_hook = {}
for g in groups:
    cmd = g["hooks"][0]["command"]
    for name in ("setup-hooks.sh", "skills-bootstrap.sh"):
        if name in cmd:
            by_hook[name] = g["matcher"]
assert by_hook == {
    "setup-hooks.sh": "startup|resume",
    "skills-bootstrap.sh": "startup|resume|fork",
}, by_hook
for g in groups:
    if g["matcher"] == "startup|resume|fork":
        g["matcher"] = "startup|resume"
assert after == before, "something besides the two matchers changed"
print("OK")
PY
) || rc=$?
    if [[ $rc -eq 0 && "$shape" == "OK" ]]; then
        pass "fork migration: the bootstrap matcher widened, the repo's own group untouched, nothing added"
    else
        fail "fork migration: the bootstrap matcher widened, the repo's own group untouched, nothing added — $shape"
    fi
    assert_contains "$v/.claude/settings.json" '"startup|resume|fork"' "fork migration: the committed file carries the new matcher"
    if git -C "$v" log -1 --format=%B | grep -qF "startup|resume|fork"; then
        pass "fork migration: the commit message explains the widened matcher"
    else
        fail "fork migration: the commit message explains the widened matcher"
    fi

    output=$(
        GITHUB_REPOSITORY_OWNER=bootorg \
        MOCK_BARE_DIR="$TEST_DIR/bare" \
        REPOS_YML="$TEST_DIR/repos.yml" \
        PATH="$TEST_DIR/bin:$PATH" \
        "$REPO_ROOT/scripts/sync.sh" 2>&1
    ) || true
    echo "$output" > "$TEST_DIR/sync-fork-migration-2.txt"
    assert_contains "$TEST_DIR/sync-fork-migration-2.txt" "6 skipped" "fork migration: a run after migrating leaves every repo up to date"

    # The migration alone must still be staged and committed when nothing else
    # in the repo changed. (Until ADR 0043 a second hook, fleet-memory, was
    # migrated here too, one at a time.)
    local hook state
    for hook in skills-bootstrap.sh; do
        git -C "$w" fetch -q origin main >/dev/null 2>&1 && git -C "$w" reset -q --hard FETCH_HEAD
        python3 - "$w/.claude/settings.json" "$hook" <<'PY'
import json, sys
p, hook = sys.argv[1], sys.argv[2]
doc = json.load(open(p, encoding="utf-8"))
for g in doc["hooks"]["SessionStart"]:
    if hook in g["hooks"][0]["command"]:
        g["matcher"] = "startup|resume"
open(p, "w", encoding="utf-8").write(json.dumps(doc, indent=2) + "\n")
PY
        git -C "$w" commit -qam "re-wire $hook with the pre-fork matcher" >/dev/null 2>&1
        git -C "$w" push origin HEAD:main >/dev/null 2>&1
        state=$(BOOTSTRAP_HOOK_BASENAME="$hook" "$REPO_ROOT/scripts/bootstrap-status.sh" "$w/.claude/settings.json")
        [[ "$state" == "stale-matcher" ]] || fail "fork migration ($hook only): the fixture is not stale ('$state') — the check below would be vacuous"
        GITHUB_REPOSITORY_OWNER=bootorg \
        MOCK_BARE_DIR="$TEST_DIR/bare" \
        REPOS_YML="$TEST_DIR/repos.yml" \
        PATH="$TEST_DIR/bin:$PATH" \
        "$REPO_ROOT/scripts/sync.sh" >/dev/null 2>&1 || true
        rm -rf "$v"
        git clone "$TEST_DIR/bare/bootorg_repo-adopted" "$v" 2>/dev/null || {
            fail "fork migration ($hook only): could not clone"
            return
        }
        state=$(BOOTSTRAP_HOOK_BASENAME="$hook" "$REPO_ROOT/scripts/bootstrap-status.sh" "$v/.claude/settings.json")
        [[ "$state" == "registered" ]] && pass "fork migration: a $hook-only migration is committed" || fail "fork migration: a $hook-only migration is committed (main reads '$state')"
    done
}

test_sync_bootstrap_bad_digest() {
    echo ""
    echo "=== Test: sync.sh (pinned-hook digest mismatch) ==="

    reset_bare_repos

    local exit_code=0
    GITHUB_REPOSITORY_OWNER=bootorg \
    MOCK_BARE_DIR="$TEST_DIR/bare" \
    REPOS_YML="$TEST_DIR/repos-baddigest.yml" \
    PATH="$TEST_DIR/bin:$PATH" \
    "$REPO_ROOT/scripts/sync.sh" > "$TEST_DIR/sync-bootstrap-baddigest.txt" 2>&1 || exit_code=$?

    assert_contains "$TEST_DIR/sync-bootstrap-baddigest.txt" "digest mismatch" "bad digest: mismatch reported"
    assert_contains "$TEST_DIR/sync-bootstrap-baddigest.txt" "Delivery disabled for this run" "bad digest: delivery disabled for the run"
    if [[ $exit_code -ne 0 ]]; then
        pass "bad digest: run exits non-zero"
    else
        fail "bad digest: run exits non-zero (got 0)"
    fi

    # AGENTS.md still syncs — a bad pin must not take the guidance layer down.
    local v="$TEST_DIR/verify-baddigest"
    rm -rf "$v"
    git clone "$TEST_DIR/bare/bootorg_repo-adopted" "$v" 2>/dev/null || {
        fail "bad digest: could not clone"
        return
    }
    assert_contains "$v/AGENTS.md" "BEGIN MANAGED SECTION" "bad digest: AGENTS.md still synced (fail-soft, not fail-stop)"
    if [[ -f "$v/.claude/hooks/skills-bootstrap.sh" ]]; then
        fail "bad digest: no hook delivered"
    else
        pass "bad digest: no hook delivered"
    fi
}

test_sync_bootstrap_dry_run() {
    echo ""
    echo "=== Test: sync.sh --dry-run (skills-bootstrap visibility) ==="

    reset_bare_repos

    local output
    output=$(
        GITHUB_REPOSITORY_OWNER=bootorg \
        MOCK_BARE_DIR="$TEST_DIR/bare" \
        REPOS_YML="$TEST_DIR/repos.yml" \
        PATH="$TEST_DIR/bin:$PATH" \
        "$REPO_ROOT/scripts/sync.sh" --dry-run 2>&1
    ) || true
    echo "$output" > "$TEST_DIR/sync-bootstrap-dry.txt"

    assert_contains "$TEST_DIR/sync-bootstrap-dry.txt" "[DRY RUN] Would add .claude/hooks/skills-bootstrap.sh" "dry-run: names the hook it would add"
    assert_contains "$TEST_DIR/sync-bootstrap-dry.txt" "[DRY RUN] Would append a SessionStart entry" "dry-run: names the settings.json append"
    assert_contains "$TEST_DIR/sync-bootstrap-dry.txt" "existing entries preserved" "dry-run: states that existing entries are preserved"
    assert_contains "$TEST_DIR/sync-bootstrap-dry.txt" "[DRY RUN] Would add .github/fleet-contributor-rules.md" "dry-run: names the contributor rules it would add"
    assert_contains "$TEST_DIR/sync-bootstrap-dry.txt" "[DRY RUN] Would NOT touch skills.lock" "dry-run: states that skills.lock is never touched"
    assert_contains "$TEST_DIR/sync-bootstrap-dry.txt" "no skills.lock in the repo yet" "dry-run: explains the withheld repo"
    assert_not_contains "$TEST_DIR/sync-bootstrap-dry.txt" "guidance-load-record" "dry-run: no guidance-load-record work is planned (ADR 0043)"
    assert_not_contains "$TEST_DIR/sync-bootstrap-dry.txt" "fleet-memory.sh" "dry-run: no fleet-memory work is planned (ADR 0043)"

    # A dry run must change nothing at all.
    local v="$TEST_DIR/verify-dry"
    rm -rf "$v"
    git clone "$TEST_DIR/bare/bootorg_repo-adopted" "$v" 2>/dev/null || {
        fail "dry-run: could not clone"
        return
    }
    if [[ -f "$v/.claude/hooks/skills-bootstrap.sh" ]]; then
        fail "dry-run: nothing was actually written"
    else
        pass "dry-run: nothing was actually written"
    fi
}

test_sync_bootstrap_pr_body() {
    echo ""
    echo "=== Test: sync.sh (bootstrap disclosure in the fallback PR body) ==="

    reset_bare_repos
    install_reject_main_hook "$TEST_DIR/bare/bootorg_repo-adopted"

    local pr_body_dir="$TEST_DIR/pr-bodies-bootstrap"
    rm -rf "$pr_body_dir"

    local output
    output=$(
        GITHUB_REPOSITORY_OWNER=bootorg \
        MOCK_BARE_DIR="$TEST_DIR/bare" \
        MOCK_PR_LOG="$TEST_DIR/pr-bootstrap.log" \
        MOCK_PR_BODY_DIR="$pr_body_dir" \
        REPOS_YML="$TEST_DIR/repos.yml" \
        PATH="$TEST_DIR/bin:$PATH" \
        "$REPO_ROOT/scripts/sync.sh" 2>&1
    ) || true
    echo "$output" > "$TEST_DIR/sync-bootstrap-prbody.txt"

    local body="$pr_body_dir/bootorg_repo-adopted.body"
    assert_contains "$body" "This PR also delivers" "PR body: the hook is called out explicitly"
    assert_contains "$body" "SessionStart" "PR body: names the event it runs on"
    assert_contains "$body" "ephemeral" "PR body: states that it only acts on ephemeral surfaces"
    assert_contains "$body" "always-on context" "PR body: discloses the standing context cost"
    assert_contains "$body" "existing entries are preserved" "PR body: states that existing SessionStart entries survive"
    assert_contains "$body" "sha256 verified before writing" "PR body: states the delivered bytes were digest-verified"
    assert_not_contains "$body" "guidance-load-record" "PR body: no guidance-load-record hook is delivered (ADR 0043)"

    rm -f "$TEST_DIR/bare/bootorg_repo-adopted/hooks/pre-receive"
}

# ── drift-report.sh saves the overlap inputs only when asked ───────────────
#
# drift-report.yml sets DRIFT_GUIDANCE_DIR and then runs
# scripts/guidance-overlap.js over what the report saved there: each repo's
# AGENTS.md, its requested sections, and GitHub's languages map. Unset, the
# report must write nothing and ask for no languages.
test_drift_report_guidance_dir() {
    echo ""
    echo "=== Test: drift-report.sh (DRIFT_GUIDANCE_DIR overlap inputs) ==="

    # Borrows the fleet-payload fixture (the mock lists only that repo for
    # fleetorg) and puts it back exactly as it was before returning.
    local work="$TEST_DIR/work/fleet-payload"
    local gdir="$TEST_DIR/guidance-dir"
    local rpt="$TEST_DIR/drift-guidance-dir.md"
    local saved="$TEST_DIR/guidance-dir-saved"
    local rc=0
    mkdir -p "$saved"
    cp "$work/.agents-sync.yml" "$work/AGENTS.md" "$saved/"
    printf 'sections:\n  - python\n' >"$work/.agents-sync.yml"
    { "$REPO_ROOT/scripts/build-agents-md.sh" python; printf '\nOverlap fixture line.\n'; } >"$work/AGENTS.md"
    push_fleet_payload_fixture
    printf '{"JavaScript": 100}\n' >"$TEST_DIR/bare/fleetorg_repo-payload.languages.json"
    printf '{"truncated":false,"tree":[{"path":"a.js","type":"blob","size":100,"sha":"x"}]}\n' >"$TEST_DIR/bare/fleetorg_repo-payload.tree.json"
    : >"$TEST_DIR/bare/fleetorg_repo-payload.private"
    mkdir -p "$work/.github"
    printf 'version: 2\n' >"$work/.github/dependabot.yml"
    printf '* text=auto\n' >"$work/.gitattributes"
    push_fleet_payload_fixture

    # Unset: nothing is written.
    rm -rf "$gdir"; mkdir -p "$gdir"
    GITHUB_REPOSITORY_OWNER=fleetorg MOCK_BARE_DIR="$TEST_DIR/bare" \
    REPOS_YML="$TEST_DIR/repos.yml" DRIFT_REPORT_OUTPUT="$rpt" \
    PATH="$TEST_DIR/bin:$PATH" \
    "$REPO_ROOT/scripts/drift-report.sh" >"$TEST_DIR/drift-guidance-dir.txt" 2>&1 || rc=$?
    if [[ "$rc" -eq 0 && -z "$(ls -A "$gdir")" ]]; then
        pass "guidance dir: unset DRIFT_GUIDANCE_DIR writes nothing"
    else
        fail "guidance dir: unset run exited $rc or wrote: $(ls -A "$gdir" | tr '\n' ' ')"
    fi

    # Set: AGENTS.md, sections and languages land under <owner>__<repo>.
    rc=0
    DRIFT_GUIDANCE_DIR="$gdir" \
    GITHUB_REPOSITORY_OWNER=fleetorg MOCK_BARE_DIR="$TEST_DIR/bare" \
    REPOS_YML="$TEST_DIR/repos.yml" DRIFT_REPORT_OUTPUT="$rpt" \
    PATH="$TEST_DIR/bin:$PATH" \
    "$REPO_ROOT/scripts/drift-report.sh" >"$TEST_DIR/drift-guidance-dir.txt" 2>&1 || rc=$?
    local stem="$gdir/fleetorg__repo-payload"
    if [[ "$rc" -eq 0 ]] && grep -qxF 'Overlap fixture line.' "$stem.agents.md" 2>/dev/null; then
        pass "guidance dir: the repo's AGENTS.md is saved"
    else
        fail "guidance dir: run exited $rc; $stem.agents.md missing or wrong"
    fi
    if [[ "$(cat "$stem.sections" 2>/dev/null)" == "python" ]]; then
        pass "guidance dir: the requested sections are saved"
    else
        fail "guidance dir: sections file holds '$(cat "$stem.sections" 2>/dev/null)'"
    fi
    if grep -qF '"JavaScript"' "$stem.languages.json" 2>/dev/null; then
        pass "guidance dir: the languages map is saved"
    else
        fail "guidance dir: languages file missing"
    fi
    if [[ "$(jq -c . "$stem.tree.json" 2>/dev/null)" == '{"truncated":false,"tree":[{"path":"a.js","type":"blob","size":100}]}' ]]; then
        pass "guidance dir: the tree is saved, trimmed to truncated and path/type/size"
    else
        fail "guidance dir: tree file holds '$(head -c 300 "$stem.tree.json" 2>/dev/null)'"
    fi
    if grep -qxF 'version: 2' "$stem.dependabot.yml" 2>/dev/null && grep -qxF '* text=auto' "$stem.gitattributes" 2>/dev/null; then
        pass "guidance dir: dependabot.yml and .gitattributes are saved"
    else
        fail "guidance dir: dependabot.yml or gitattributes missing from $gdir"
    fi
    if [[ -e "$stem.private" && ! -s "$stem.private" ]]; then
        pass "guidance dir: a private repo gets an empty .private marker"
    else
        fail "guidance dir: the private marker is missing or not empty"
    fi

    # End to end: language-fit.js reads the saved files and flags the python
    # section on a repo GitHub reports no Python for. The repo is private, so
    # the count shows and the file name does not.
    local out="$TEST_DIR/language-fit-e2e.md"
    rc=0
    node "$REPO_ROOT/scripts/language-fit.js" "$gdir" > "$out" 2>&1 || rc=$?
    if [[ "$rc" -eq 0 ]] && grep -qF '`fleetorg/repo-payload`: remove 1 section' "$out" && ! grep -qF 'a.js' "$out"; then
        pass "guidance dir: language-fit.js flags the section misfit from the saved files, redacted"
    else
        fail "guidance dir: language-fit.js exited $rc: $(tr '\n' ' ' < "$out" | head -c 400)"
    fi

    # A confirmed read leaves no .unread marker.
    if ! ls "$gdir"/*.unread >/dev/null 2>&1; then
        pass "guidance dir: no .unread marker when every read succeeded"
    else
        fail "guidance dir: unexpected .unread markers: $(ls "$gdir"/*.unread | tr '\n' ' ')"
    fi

    # A failed read is a marker, never an absent file: no tree fixture gives a
    # 404 on the tree call, and MOCK_CONTENTS_HTTP_FAIL fails every contents
    # call with an HTTP 403 that is not a confirmed absence.
    rm -f "$TEST_DIR/bare/fleetorg_repo-payload.tree.json"
    rm -rf "$gdir"; mkdir -p "$gdir"
    rc=0
    DRIFT_GUIDANCE_DIR="$gdir" MOCK_CONTENTS_HTTP_FAIL="fleetorg_repo-payload" \
    GITHUB_REPOSITORY_OWNER=fleetorg MOCK_BARE_DIR="$TEST_DIR/bare" \
    REPOS_YML="$TEST_DIR/repos.yml" DRIFT_REPORT_OUTPUT="$rpt" \
    PATH="$TEST_DIR/bin:$PATH" \
    "$REPO_ROOT/scripts/drift-report.sh" >"$TEST_DIR/drift-guidance-dir.txt" 2>&1 || rc=$?
    if [[ -e "$stem.tree.json.unread" && ! -e "$stem.tree.json" \
          && -e "$stem.dependabot.yml.unread" && ! -e "$stem.dependabot.yml" \
          && -e "$stem.gitattributes.unread" && ! -e "$stem.gitattributes" \
          && ! -e "$stem.languages.json.unread" ]]; then
        pass "guidance dir: failed reads write .unread markers and no data file"
    else
        fail "guidance dir: rc=$rc; saw $(ls "$gdir" | tr '\n' ' ')"
    fi

    # Every repo gets the language-fit files, even with no AGENTS.md read.
    cp "$saved/.agents-sync.yml" "$saved/AGENTS.md" "$work/"
    rm -rf "$work/.github" "$work/.gitattributes"
    rm -f "$TEST_DIR/bare/fleetorg_repo-payload.languages.json" "$TEST_DIR/bare/fleetorg_repo-payload.tree.json" \
        "$TEST_DIR/bare/fleetorg_repo-payload.private"
    push_fleet_payload_fixture
}
