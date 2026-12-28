# shellcheck shell=bash
# The sync group's tests, sourced by test/run-tests.sh, which owns the
# fixtures, helpers and globals they use. Split out of run-tests.sh by
# scripts/split-run-tests.py (#757 H9); the group's run order is its
# GROUP_sync array in run-tests.sh.

test_build_script() {
    echo ""
    echo "=== Test: build-agents-md.sh ==="

    local output
    output=$("$REPO_ROOT/scripts/build-agents-md.sh" python docker)

    echo "$output" > "$TEST_DIR/build-output.md"

    assert_contains "$TEST_DIR/build-output.md" "BEGIN MANAGED SECTION" "has managed section start marker"
    assert_contains "$TEST_DIR/build-output.md" "END MANAGED SECTION" "has managed section end marker"
    assert_contains "$TEST_DIR/build-output.md" "Sections: python docker" "lists sections in header"
    # Derive the sentinel from base.md's first heading rather than hardcoding
    # one. This assertion only means "the base content got included"; pinning
    # it to a specific heading made it fail whenever base.md was reorganised,
    # which is a rename, not a regression.
    base_heading=$(grep -m1 '^## ' "$REPO_ROOT/agents-md/base.md")
    # An empty needle would make both assertions below vacuous (grep -F ""
    # matches anything), so a headingless base.md must fail loudly instead.
    if [ -z "$base_heading" ]; then
        fail "agents-md/base.md has no '## ' heading to use as a base-content sentinel"
    fi
    # The default mode ships the STUB, not base.md. base.md now reaches a
    # session once, through user memory, instead of once per attached repo —
    # so its headings being ABSENT here is the change working, and their
    # presence would mean a repo had silently gone back to carrying its own
    # ~52 kB copy.
    stub_heading=$(grep -m1 '^## ' "$REPO_ROOT/agents-md/stub.md")
    if [ -z "$stub_heading" ]; then
        fail "agents-md/stub.md has no '## ' heading to use as a stub sentinel"
    fi
    assert_contains "$TEST_DIR/build-output.md" "$stub_heading" "includes stub content"
    assert_not_contains "$TEST_DIR/build-output.md" "$base_heading" "stub mode does not inline base content"
    assert_contains "$TEST_DIR/build-output.md" "Mode: stub" "reports stub mode"
    assert_contains "$TEST_DIR/build-output.md" "## Python" "includes python section"
    assert_contains "$TEST_DIR/build-output.md" "## Docker" "includes docker section"
    assert_not_contains "$TEST_DIR/build-output.md" "## Go" "does not include unrequested section"

    # Test with no sections
    output=$("$REPO_ROOT/scripts/build-agents-md.sh")
    echo "$output" > "$TEST_DIR/build-no-sections.md"
    assert_contains "$TEST_DIR/build-no-sections.md" "Sections: none" "reports none when no sections"
    assert_contains "$TEST_DIR/build-no-sections.md" "$stub_heading" "still includes the stub"

    # full mode — the fail-safe for a repo the fleet-memory hook cannot reach
    # (.claude/ gitignored, or an unparseable settings.json). Such a repo must
    # keep the WHOLE guidance inline; a stub there would point at a delivery
    # that is never going to happen.
    output=$(AGENTS_MD_MODE=full "$REPO_ROOT/scripts/build-agents-md.sh")
    echo "$output" > "$TEST_DIR/build-full.md"
    assert_contains "$TEST_DIR/build-full.md" "$base_heading" "full mode inlines base content"
    assert_contains "$TEST_DIR/build-full.md" "Mode: full" "full mode reports itself"
    # ADR 0043: full inlines the contributor file, never base.md, so no
    # owner-only section may reach a repo that cannot receive the hook.
    assert_contains "$TEST_DIR/build-full.md" "Managed by _agent-guidance: built by scripts/build-contributor-rules.js" "full mode inlines the contributor rules header"
    assert_contains "$TEST_DIR/build-full.md" "$stub_heading" "full mode keeps the stub (irreversible rules, first-reply check, pointer)"
    assert_contains "$TEST_DIR/build-full.md" "fleet-guidance check:" "full mode keeps the first-reply check rule"
    # Owner headings come from the manifest, parsed (not regexed): every row
    # with audience: owner in agents-md/base.md must be absent from full mode.
    local owner_headings owner_n=0 owner_h
    owner_headings=$(cd "$REPO_ROOT" && node -e '
        const yaml = require("yaml");
        const rows = yaml.parse(require("fs").readFileSync("agents-md/eval-coverage.yml", "utf8"));
        const list = Array.isArray(rows) ? rows : (rows.sections || rows.rows || []);
        for (const r of list) if (r.audience === "owner" && r.file === "agents-md/base.md") console.log(r.heading);
    ' 2>/dev/null) || owner_headings=""
    while IFS= read -r owner_h; do
        [[ -n "$owner_h" ]] || continue
        owner_n=$((owner_n + 1))
        assert_not_contains "$TEST_DIR/build-full.md" "## $owner_h" "full mode carries no owner-only heading: $owner_h"
    done <<<"$owner_headings"
    if [[ "$owner_n" -lt 1 ]]; then
        fail "full mode owner-heading check is vacuous: no audience: owner rows read from eval-coverage.yml"
    fi

    # An unrecognised mode must stop, not silently pick one. Captured without a
    # pipe so the exit code is the script's own.
    if AGENTS_MD_MODE=bogus "$REPO_ROOT/scripts/build-agents-md.sh" >/dev/null 2>&1; then
        fail "build: an unknown AGENTS_MD_MODE is rejected"
    else
        pass "build: an unknown AGENTS_MD_MODE is rejected"
    fi

    # Test with unknown section
    output=$("$REPO_ROOT/scripts/build-agents-md.sh" python bogus)
    echo "$output" > "$TEST_DIR/build-unknown.md"
    assert_contains "$TEST_DIR/build-unknown.md" "WARNING: unknown section 'bogus'" "warns on unknown section"
    assert_contains "$TEST_DIR/build-unknown.md" "## Python" "still includes valid section"

    # Section names come from a consumer repo's .agents-sync.yml, so they are
    # untrusted: a path must not reach outside agents-md/sections/ (`../base`
    # would inline the owner-only base.md, ADR 0043), and a name must not
    # close the HTML comment it is echoed into and inject Markdown.
    output=$("$REPO_ROOT/scripts/build-agents-md.sh" python ../base 'x --> # Injected' 2>/dev/null)
    echo "$output" > "$TEST_DIR/build-hostile.md"
    local base_h
    base_h=$(grep -m1 '^## ' "$REPO_ROOT/agents-md/base.md")
    assert_not_contains "$TEST_DIR/build-hostile.md" "$base_h" "a ../ section name does not inline base.md"
    assert_not_contains "$TEST_DIR/build-hostile.md" "# Injected" "a section name cannot inject Markdown"
    assert_contains "$TEST_DIR/build-hostile.md" "WARNING: 2 invalid section name(s) ignored" "warns on invalid section names"
    assert_contains "$TEST_DIR/build-hostile.md" "## Python" "still includes valid section beside invalid names"
}

test_bridge_status() {
    echo ""
    echo "=== Test: bridge-status.sh ==="

    local bridge_script="$REPO_ROOT/scripts/bridge-status.sh"
    local bs_dir="$TEST_DIR/bridge-status"
    mkdir -p "$bs_dir"
    local result

    # Standard two-line bridge
    cat > "$bs_dir/standard.md" <<'MD'
<!-- Managed by _agent-guidance: bridges Claude Code (which reads CLAUDE.md) to AGENTS.md. -->
@AGENTS.md
MD
    result=$("$bridge_script" "$bs_dir/standard.md")
    [[ "$result" == "bridge-ok" ]] && pass "standard two-line bridge -> bridge-ok" || fail "standard two-line bridge -> bridge-ok (got '$result')"

    # Markdown-link pointer (the adamdaniel.ai#2545 failure shape)
    cat > "$bs_dir/pointer.md" <<'MD'
See [AGENTS.md](./AGENTS.md) for the agent guidance.
MD
    result=$("$bridge_script" "$bs_dir/pointer.md")
    [[ "$result" == "no-import" ]] && pass "markdown-link pointer -> no-import" || fail "markdown-link pointer -> no-import (got '$result')"

    # Fenced example only
    cat > "$bs_dir/fenced-only.md" <<'MD'
Example:

```
@AGENTS.md
```
MD
    result=$("$bridge_script" "$bs_dir/fenced-only.md")
    [[ "$result" == "no-import" ]] && pass "fenced example only -> no-import" || fail "fenced example only -> no-import (got '$result')"

    # Fenced example AND a real line-start import after it
    cat > "$bs_dir/fenced-plus-real.md" <<'MD'
Example:

```
@AGENTS.md
```

@AGENTS.md
MD
    result=$("$bridge_script" "$bs_dir/fenced-plus-real.md")
    [[ "$result" == "bridge-ok" ]] && pass "fenced example plus real import after it -> bridge-ok" || fail "fenced example plus real import after it -> bridge-ok (got '$result')"

    # @AGENTS.md with trailing whitespace
    printf '@AGENTS.md   \n' > "$bs_dir/trailing-ws.md"
    result=$("$bridge_script" "$bs_dir/trailing-ws.md")
    [[ "$result" == "bridge-ok" ]] && pass "@AGENTS.md with trailing whitespace -> bridge-ok" || fail "@AGENTS.md with trailing whitespace -> bridge-ok (got '$result')"

    # Nonexistent path
    result=$("$bridge_script" "$bs_dir/does-not-exist.md")
    [[ "$result" == "missing" ]] && pass "nonexistent path -> missing" || fail "nonexistent path -> missing (got '$result')"

    # Empty file
    : > "$bs_dir/empty.md"
    result=$("$bridge_script" "$bs_dir/empty.md")
    [[ "$result" == "missing" ]] && pass "empty file -> missing" || fail "empty file -> missing (got '$result')"

    # Stdin mode
    result=$(printf '@AGENTS.md\n' | "$bridge_script" -)
    [[ "$result" == "bridge-ok" ]] && pass "stdin mode: bridge-ok" || fail "stdin mode: bridge-ok (got '$result')"

    result=$(printf 'no import here\n' | "$bridge_script" -)
    [[ "$result" == "no-import" ]] && pass "stdin mode: no-import" || fail "stdin mode: no-import (got '$result')"

    result=$(printf '' | "$bridge_script" -)
    [[ "$result" == "missing" ]] && pass "stdin mode: empty stdin -> missing" || fail "stdin mode: empty stdin -> missing (got '$result')"
}

test_sync_dry_run() {
    echo ""
    echo "=== Test: sync.sh --dry-run ==="

    local output
    output=$(
        GITHUB_REPOSITORY_OWNER=testorg \
        MOCK_BARE_DIR="$TEST_DIR/bare" \
        REPOS_YML="$TEST_DIR/repos.yml" \
        PATH="$TEST_DIR/bin:$PATH" \
        "$REPO_ROOT/scripts/sync.sh" --dry-run 2>&1
    ) || true

    echo "$output" > "$TEST_DIR/sync-output.txt"

    assert_contains "$TEST_DIR/sync-output.txt" "Scanning repos for: testorg" "scans correct org"
    assert_contains "$TEST_DIR/sync-output.txt" "repo-with-sync" "finds repo-with-sync"
    assert_contains "$TEST_DIR/sync-output.txt" "repo-no-sync" "finds repo-no-sync"
    assert_contains "$TEST_DIR/sync-output.txt" "repo-with-existing" "finds repo-with-existing"
    assert_not_contains "$TEST_DIR/sync-output.txt" "=== testorg/_agent-guidance ===" "excludes self repo"
    assert_contains "$TEST_DIR/sync-output.txt" "[DRY RUN]" "respects dry-run flag"
    assert_not_contains "$TEST_DIR/sync-output.txt" "=== testorg/repo-excluded ===" "excludes repo listed in repos.yml"
    assert_contains "$TEST_DIR/sync-output.txt" "excluded by repos.yml" "logs exclusion reason"

    # ── the 404 that arrives on STDERR ONLY ──────────────────────────────
    #
    # sync.sh tells "this repo ships no .agents-sync.yml" from "the credential
    # could not read it" by matching TWO surfaces of the status — `(HTTP 404)`
    # in gh's own stderr line and `"status":"404"` in the body gh leaves on
    # stdout — and its comment says outright that "only one of them may reach
    # us". Until MOCK_CONTENTS_404_STDERR_ONLY the mock produced only the stdout
    # one, so the stderr needle was never executed against anything: measured,
    # replacing it with "(HTTP 404 NEVERMATCH)" left the suite at 907 passed /
    # 0 failed, while breaking the stdout regex moved 7 assertions.
    #
    # `repo-no-sync` is the fixture because its `.agents-sync.yml` really is
    # absent, so the correct verdict is the one this run already asserts
    # elsewhere: fall back to `default_sections` (rust) and count no failure.
    # `--dry-run` keeps the leg free of writes, so it can sit here in the
    # ordered lane before the first run that touches the fleet.
    local before404 after404 out404="$TEST_DIR/sync-404-stderr.txt" exit404=0
    before404=$(bare_fleet_fingerprint)
    GITHUB_REPOSITORY_OWNER=testorg \
    MOCK_BARE_DIR="$TEST_DIR/bare" \
    MOCK_CONTENTS_404_STDERR_ONLY="testorg_repo-no-sync" \
    REPOS_YML="$TEST_DIR/repos.yml" \
    PATH="$TEST_DIR/bin:$PATH" \
    "$REPO_ROOT/scripts/sync.sh" --dry-run > "$out404" 2>&1 || exit404=$?

    assert_contains "$out404" "Sections: rust" \
        "404 on stderr (sync): a status gh reports only on stderr is still read as absent"
    assert_not_contains "$out404" "could not read .agents-sync.yml" \
        "404 on stderr (sync): the absent file was not promoted to a failed read"
    assert_contains "$out404" "0 failed" \
        "404 on stderr (sync): counted as no failure"
    if [[ $exit404 -eq 0 ]]; then
        pass "404 on stderr (sync): the run exits 0"
    else
        fail "404 on stderr (sync): the run exits 0 — got $exit404"
    fi
    after404=$(bare_fleet_fingerprint)
    if [[ "$before404" == "$after404" ]]; then
        pass "404 on stderr (sync): --dry-run still wrote nothing"
    else
        fail "404 on stderr (sync): --dry-run wrote to the fleet"
    fi
}

test_sync_full() {
    echo ""
    echo "=== Test: sync.sh (full run) ==="

    local pr_log="$TEST_DIR/pr-creations.log"
    rm -f "$pr_log"

    local output
    output=$(
        GITHUB_REPOSITORY_OWNER=testorg \
        MOCK_BARE_DIR="$TEST_DIR/bare" \
        MOCK_PR_LOG="$pr_log" \
        REPOS_YML="$TEST_DIR/repos.yml" \
        PATH="$TEST_DIR/bin:$PATH" \
        "$REPO_ROOT/scripts/sync.sh" 2>&1
    ) || true

    echo "$output" > "$TEST_DIR/sync-full-output.txt"

    # Check repo-with-sync got python + docker sections
    assert_contains "$TEST_DIR/sync-full-output.txt" "Sections: python docker" "repo-with-sync gets python docker"

    # Check repo-with-existing got go sections
    assert_contains "$TEST_DIR/sync-full-output.txt" "Sections: go" "repo-with-existing gets go"

    # Check repo-no-sync falls back to default_sections (rust) from repos.yml
    assert_contains "$TEST_DIR/sync-full-output.txt" "Sections: rust" "repo-no-sync gets default_sections (rust)"

    # Verify repo-with-existing preserved repo-specific content
    local existing_bare="$TEST_DIR/bare/testorg_repo-with-existing"
    local verify_dir="$TEST_DIR/verify-existing"
    git clone "$existing_bare" "$verify_dir" 2>/dev/null || {
        fail "repo-with-existing: sync branch not created"
        return
    }

    assert_contains "$verify_dir/AGENTS.md" "## Repo-specific additions" "repo-with-existing: marker header present"
    assert_contains "$verify_dir/AGENTS.md" "Keep this custom content!" "repo-with-existing: repo-specific content preserved"
    assert_contains "$verify_dir/AGENTS.md" "Do not delete me." "repo-with-existing: multi-line repo content preserved"
    assert_contains "$verify_dir/AGENTS.md" "## Go" "repo-with-existing: go section injected"
    assert_not_contains "$verify_dir/AGENTS.md" "old managed stuff" "repo-with-existing: old managed content replaced"

    # Verify repo-with-sync has correct AGENTS.md
    local sync_bare="$TEST_DIR/bare/testorg_repo-with-sync"
    local verify_sync="$TEST_DIR/verify-sync"
    git clone "$sync_bare" "$verify_sync" 2>/dev/null || {
        fail "repo-with-sync: sync branch not created"
        return
    }

    assert_contains "$verify_sync/AGENTS.md" "## Python" "repo-with-sync: python section present"
    assert_contains "$verify_sync/AGENTS.md" "## Docker" "repo-with-sync: docker section present"
    assert_contains "$verify_sync/AGENTS.md" "## Repo-specific additions" "repo-with-sync: marker header added"
    assert_contains "$verify_sync/CLAUDE.md" "@AGENTS.md" "repo-with-sync: CLAUDE.md bridge created"
    assert_contains "$verify_sync/CLAUDE.md" "Managed by _agent-guidance" "repo-with-sync: CLAUDE.md bridge comment present"

    # Verify repo-no-sync got the default_sections (rust) content
    local nosync_bare="$TEST_DIR/bare/testorg_repo-no-sync"
    local verify_nosync="$TEST_DIR/verify-no-sync"
    git clone "$nosync_bare" "$verify_nosync" 2>/dev/null || {
        fail "repo-no-sync: sync branch not created"
        return
    }
    assert_contains "$verify_nosync/AGENTS.md" "## Rust" "repo-no-sync: default_sections rust section present"

    # Verify repo-existing-no-marker preserved existing content under the marker
    local nomarker_bare="$TEST_DIR/bare/testorg_repo-existing-no-marker"
    local verify_nomarker="$TEST_DIR/verify-nomarker"
    git clone "$nomarker_bare" "$verify_nomarker" 2>/dev/null || {
        fail "repo-existing-no-marker: sync branch not created"
        return
    }

    assert_contains "$verify_nomarker/AGENTS.md" "## Repo-specific additions" "repo-existing-no-marker: marker header added"
    assert_contains "$verify_nomarker/AGENTS.md" "# Our Custom Agent Guide" "repo-existing-no-marker: original heading preserved"
    assert_contains "$verify_nomarker/AGENTS.md" "Always run linting before commits" "repo-existing-no-marker: original content preserved"
    assert_contains "$verify_nomarker/AGENTS.md" "Use conventional commit messages" "repo-existing-no-marker: all original lines preserved"
    assert_contains "$verify_nomarker/AGENTS.md" "## Python" "repo-existing-no-marker: managed python section present"
    assert_contains "$verify_nomarker/AGENTS.md" "BEGIN MANAGED SECTION" "repo-existing-no-marker: managed section marker present"

    # Verify content ordering for no-marker repo: managed content BEFORE marker,
    # existing (preserved) content AFTER — this is the parse invariant: content
    # above "$MARKER" is managed/overwritten, content at-and-below it survives.
    # The marker grep must be anchored: line 1 of the built output (the
    # BEGIN MANAGED SECTION comment) contains the marker TEXT, so an
    # unanchored grep locates line 1 instead of the real marker line —
    # the production parse in sync.sh is anchored (`sed -n "/^MARKER/..."`).
    local marker_line managed_line existing_line
    marker_line=$(grep -n "^## Repo-specific additions" "$verify_nomarker/AGENTS.md" | head -1 | cut -d: -f1)
    existing_line=$(grep -n "# Our Custom Agent Guide" "$verify_nomarker/AGENTS.md" | head -1 | cut -d: -f1)
    managed_line=$(grep -n "BEGIN MANAGED SECTION" "$verify_nomarker/AGENTS.md" | head -1 | cut -d: -f1)
    if [[ -n "$managed_line" && -n "$marker_line" && "$managed_line" -lt "$marker_line" ]]; then
        pass "repo-existing-no-marker: managed content appears before marker"
    else
        fail "repo-existing-no-marker: managed content appears before marker — managed at line $managed_line, marker at line $marker_line"
    fi
    if [[ -n "$existing_line" && -n "$marker_line" && "$existing_line" -gt "$marker_line" ]]; then
        pass "repo-existing-no-marker: existing content appears after marker"
    else
        fail "repo-existing-no-marker: existing content appears after marker — existing at line $existing_line, marker at line $marker_line"
    fi

    # Verify repo-with-claude-md: existing CLAUDE.md left untouched, WARN emitted
    local claudemd_bare="$TEST_DIR/bare/testorg_repo-with-claude-md"
    local verify_claudemd="$TEST_DIR/verify-claude-md"
    git clone "$claudemd_bare" "$verify_claudemd" 2>/dev/null || {
        fail "repo-with-claude-md: sync branch not created"
        return
    }
    assert_contains "$verify_claudemd/CLAUDE.md" "Some pre-existing instructions" "repo-with-claude-md: existing CLAUDE.md content unchanged"
    # Byte-identical check instead of assert_not_contains "@AGENTS.md": the
    # fenced example in the fixture now legitimately contains that substring,
    # so only an exact comparison against the pristine pre-sync copy proves
    # the file was never touched.
    if cmp -s "$verify_claudemd/CLAUDE.md" "$TEST_DIR/repo-with-claude-md.CLAUDE.md.orig"; then
        pass "repo-with-claude-md: existing CLAUDE.md byte-identical — never modified without opt-in"
    else
        fail "repo-with-claude-md: existing CLAUDE.md byte-identical — never modified without opt-in"
    fi
    assert_contains "$TEST_DIR/sync-full-output.txt" "WARN: CLAUDE.md exists but does not import @AGENTS.md" "repo-with-claude-md: WARN emitted for non-bridging CLAUDE.md"

    # Verify repo-up-to-date-no-claude: AGENTS.md untouched, only CLAUDE.md added
    local uptodate_bare="$TEST_DIR/bare/testorg_repo-up-to-date-no-claude"
    local verify_uptodate="$TEST_DIR/verify-up-to-date-no-claude"
    git clone "$uptodate_bare" "$verify_uptodate" 2>/dev/null || {
        fail "repo-up-to-date-no-claude: sync branch not created"
        return
    }
    local expected_managed_repo7 expected_marker_block_repo7 expected_agents_repo7
    expected_managed_repo7=$("$REPO_ROOT/scripts/build-agents-md.sh" python)
    expected_marker_block_repo7="$(printf '%s\n\n%s\n' \
        "## Repo-specific additions" \
        "<!-- Add your repo-specific agent guidance below this line -->")"
    expected_agents_repo7="$(printf '%s\n%s\n' "$expected_managed_repo7" "$expected_marker_block_repo7")"
    if diff -q <(echo "$expected_agents_repo7") "$verify_uptodate/AGENTS.md" &>/dev/null; then
        pass "repo-up-to-date-no-claude: AGENTS.md byte-identical to already up-to-date fixture"
    else
        fail "repo-up-to-date-no-claude: AGENTS.md byte-identical to already up-to-date fixture"
    fi
    assert_contains "$verify_uptodate/CLAUDE.md" "@AGENTS.md" "repo-up-to-date-no-claude: CLAUDE.md bridge added"

    # Verify repo-fix-claude: fix_claude_md: true opt-in rewrites the
    # pointer-only CLAUDE.md to the standard bridge; AGENTS.md (already
    # up to date) is untouched.
    local fixclaude_bare="$TEST_DIR/bare/testorg_repo-fix-claude"
    local verify_fixclaude="$TEST_DIR/verify-fix-claude"
    git clone "$fixclaude_bare" "$verify_fixclaude" 2>/dev/null || {
        fail "repo-fix-claude: sync branch not created"
        return
    }

    if grep -q '^@AGENTS.md' "$verify_fixclaude/CLAUDE.md"; then
        pass "repo-fix-claude: CLAUDE.md rewritten with line-start @AGENTS.md import"
    else
        fail "repo-fix-claude: CLAUDE.md rewritten with line-start @AGENTS.md import"
    fi
    assert_contains "$verify_fixclaude/CLAUDE.md" "Managed by _agent-guidance" "repo-fix-claude: CLAUDE.md rewritten with standard bridge comment"
    assert_not_contains "$verify_fixclaude/CLAUDE.md" "See [AGENTS.md]" "repo-fix-claude: old pointer-only content replaced"

    local expected_managed_repo9 expected_marker_block_repo9 expected_agents_repo9
    expected_managed_repo9=$("$REPO_ROOT/scripts/build-agents-md.sh" python)
    expected_marker_block_repo9="$(printf '%s\n\n%s\n' \
        "## Repo-specific additions" \
        "<!-- Add your repo-specific agent guidance below this line -->")"
    expected_agents_repo9="$(printf '%s\n%s\n' "$expected_managed_repo9" "$expected_marker_block_repo9")"
    if diff -q <(echo "$expected_agents_repo9") "$verify_fixclaude/AGENTS.md" &>/dev/null; then
        pass "repo-fix-claude: AGENTS.md byte-identical to already up-to-date fixture"
    else
        fail "repo-fix-claude: AGENTS.md byte-identical to already up-to-date fixture"
    fi

    assert_contains "$TEST_DIR/sync-full-output.txt" "Rewriting CLAUDE.md" "repo-fix-claude: sync log reports the rewrite"

    # Verify repo-excluded never got processed
    assert_not_contains "$TEST_DIR/sync-full-output.txt" "=== testorg/repo-excluded ===" "repo-excluded: never processed by sync"

    # Unprotected repos now take the DIRECT-push path — no PRs are created.
    assert_not_contains "$pr_log" "pr-created" "sync used direct push (no PRs) for unprotected repos"
    assert_contains "$TEST_DIR/sync-full-output.txt" "Pushed directly to main (App ruleset bypass)" "sync output shows a direct push to main and why it is allowed"

    # Verify summary line
    assert_contains "$TEST_DIR/sync-full-output.txt" "Sync complete:" "sync shows summary line"
    assert_contains "$TEST_DIR/sync-full-output.txt" "7 synced" "sync reports 7 synced"
    assert_contains "$TEST_DIR/sync-full-output.txt" "0 failed" "sync reports 0 failed"
}

test_sync_failure_exit_code() {
    echo ""
    echo "=== Test: sync.sh (failure exit code) ==="

    # Create a mock gh that lists repos but clone always fails
    local gh_fail_mock="$TEST_DIR/bin-fail/gh"
    mkdir -p "$TEST_DIR/bin-fail"
    cat > "$gh_fail_mock" <<'GHSCRIPT'
#!/usr/bin/env bash
case "$1" in
    repo)
        case "$2" in
            list)
                jq_filter=""
                for arg in "$@"; do
                    if [[ "$prev" == "--jq" ]]; then jq_filter="$arg"; fi
                    prev="$arg"
                done
                json='[{"nameWithOwner":"testorg/some-repo"}]'
                if [[ -n "$jq_filter" ]]; then
                    echo "$json" | jq -r "$jq_filter"
                else
                    echo "$json"
                fi
                ;;
            clone)
                echo "ERROR: permission denied" >&2
                exit 1
                ;;
        esac
        ;;
esac
GHSCRIPT
    chmod +x "$gh_fail_mock"

    local exit_code=0
    GITHUB_REPOSITORY_OWNER=testorg \
    MOCK_BARE_DIR="$TEST_DIR/bare" \
    REPOS_YML="$TEST_DIR/repos.yml" \
    PATH="$TEST_DIR/bin-fail:$PATH" \
    "$REPO_ROOT/scripts/sync.sh" > "$TEST_DIR/sync-fail-output.txt" 2>&1 || exit_code=$?

    if [[ $exit_code -ne 0 ]]; then
        pass "sync exits non-zero when repos fail"
    else
        fail "sync should exit non-zero when repos fail (got exit code 0)"
    fi

    assert_contains "$TEST_DIR/sync-fail-output.txt" "1 failed" "sync reports failure count"
}

test_sync_round_trip_no_marker() {
    echo ""
    echo "=== Test: no-marker assemble + marker-case parse round-trip ==="

    local rt_dir="$TEST_DIR/round-trip"
    mkdir -p "$rt_dir"

    local MARKER="## Repo-specific additions"
    local preserve_block assemble_block
    preserve_block=$(extract_sync_block "Preserve repo-specific content" "Assemble")
    # Terminated at "Codex project-doc budget", the section that now follows
    # the assemble block, rather than at "Diff check" further down. The budget
    # warning is not part of assembling the file — it measures the result and
    # calls `log`/`$repo_name`, neither of which exists here — so extracting
    # through it would drag a whole unrelated section into this eval and abort
    # the run on an unbound variable. Anything inserted between assembly and
    # the diff check has to be its own `# ── ` section for exactly this reason.
    assemble_block=$(extract_sync_block "Assemble" "Codex project-doc budget")

    # Seed a hand-written AGENTS.md with NO marker — the scenario that used
    # to get inverted.
    cat > "$rt_dir/AGENTS.md" <<'MD'
# Our Custom Agent Guide

Follow these repo-specific rules when working in this codebase.

- Always run linting before commits
- Use conventional commit messages
MD

    # --- Three consecutive syncs. Cycle 1 exercises the no-marker branch
    #     (adopts the existing file as repo-specific content below a
    #     newly-added marker); cycles 2 and 3 exercise the marker-case parse
    #     against the previous cycle's output. Cycle 3 is what catches the
    #     glued-marker bug: gluing happens on cycle 2, data loss on cycle 3. ---
    local managed_content new_agents_md repo_specific existing_prefix
    local cycle marker_count
    for cycle in 1 2 3; do
        managed_content=$("$REPO_ROOT/scripts/build-agents-md.sh" python)
        (
            cd "$rt_dir"
            eval "$preserve_block"
            eval "$assemble_block"
            echo "$new_agents_md" > AGENTS.md
        )
        cp "$rt_dir/AGENTS.md" "$rt_dir/AGENTS.md.cycle$cycle"

        assert_contains "$rt_dir/AGENTS.md" "# Our Custom Agent Guide" "round-trip cycle $cycle: original heading survives"
        assert_contains "$rt_dir/AGENTS.md" "Follow these repo-specific rules when working in this codebase." "round-trip cycle $cycle: original body survives"
        assert_contains "$rt_dir/AGENTS.md" "Always run linting before commits" "round-trip cycle $cycle: original bullet 1 survives"
        assert_contains "$rt_dir/AGENTS.md" "Use conventional commit messages" "round-trip cycle $cycle: original bullet 2 survives"
        assert_contains "$rt_dir/AGENTS.md" "## Python" "round-trip cycle $cycle: managed python section present"

        # The marker must start its own line — a marker glued onto the end of
        # the managed content still passes grep -qF but breaks the anchored
        # sed parse on the following sync.
        marker_count=$(grep -c "^## Repo-specific additions" "$rt_dir/AGENTS.md" || true)
        if [[ "$marker_count" -eq 1 ]]; then
            pass "round-trip cycle $cycle: marker at start of its own line (exactly once)"
        else
            fail "round-trip cycle $cycle: marker at start of its own line (exactly once) — anchored count $marker_count"
        fi
    done

    # Idempotency: re-syncing an already-correct file must be byte-identical,
    # otherwise sync.sh's diff check never reports "Up to date" and every
    # repo gets a churn PR on every run.
    if cmp -s "$rt_dir/AGENTS.md.cycle1" "$rt_dir/AGENTS.md.cycle2"; then
        pass "round-trip idempotency: cycle 1 and cycle 2 outputs byte-identical"
    else
        fail "round-trip idempotency: cycle 1 and cycle 2 outputs byte-identical"
    fi
    if cmp -s "$rt_dir/AGENTS.md.cycle2" "$rt_dir/AGENTS.md.cycle3"; then
        pass "round-trip idempotency: cycle 2 and cycle 3 outputs byte-identical"
    else
        fail "round-trip idempotency: cycle 2 and cycle 3 outputs byte-identical"
    fi
}

test_sync_protected_fallback() {
    echo ""
    echo "=== Test: sync.sh (protected default branch → PR fallback) ==="

    local pr_log="$TEST_DIR/pr-protected.log"
    local pr_body_dir="$TEST_DIR/pr-bodies-protected"
    rm -f "$pr_log"
    rm -rf "$pr_body_dir"

    local output
    output=$(
        GITHUB_REPOSITORY_OWNER=protorg \
        MOCK_BARE_DIR="$TEST_DIR/bare" \
        MOCK_PR_LOG="$pr_log" \
        MOCK_PR_BODY_DIR="$pr_body_dir" \
        REPOS_YML="$TEST_DIR/repos.yml" \
        PATH="$TEST_DIR/bin:$PATH" \
        "$REPO_ROOT/scripts/sync.sh" 2>&1
    ) || true

    echo "$output" > "$TEST_DIR/sync-protected-output.txt"

    assert_contains "$TEST_DIR/sync-protected-output.txt" "direct push to main rejected — falling back to PR" "protected: logs the rejected direct push + fallback"
    assert_contains "$TEST_DIR/sync-protected-output.txt" "Direct push rejected — opened PR " "protected: the real run names the PR it opened after the rejection"

    # main must be UNCHANGED — the pre-receive hook rejected the direct push,
    # so no managed AGENTS.md landed there (repo-protected had none to start).
    local prot_bare="$TEST_DIR/bare/protorg_repo-protected"
    local verify_main="$TEST_DIR/verify-protected-main"
    git clone "$prot_bare" "$verify_main" 2>/dev/null || {
        fail "repo-protected: could not clone main"
        return
    }
    assert_not_contains "$verify_main/AGENTS.md" "BEGIN MANAGED SECTION" "repo-protected: main left unchanged (no managed AGENTS.md)"

    # The managed content must have landed on the fallback branch instead.
    local verify_branch="$TEST_DIR/verify-protected-branch"
    git clone "$prot_bare" "$verify_branch" -b agents-md-sync/update 2>/dev/null || {
        fail "repo-protected: fallback branch not pushed"
        return
    }
    assert_contains "$verify_branch/AGENTS.md" "## Python" "repo-protected: fallback branch has managed python section"
    assert_contains "$verify_branch/AGENTS.md" "BEGIN MANAGED SECTION" "repo-protected: fallback branch has managed section"
    # The fixture seeds a diverged stale agents-md-sync/update branch; the
    # fallback must force-push over it (non-fast-forward) rather than fail.
    assert_not_contains "$verify_branch/AGENTS.md" "stale old sync content" "repo-protected: force-push replaced the diverged stale branch"

    # A PR was created and auto-merge was enabled on it (the "--auto" flag).
    assert_contains "$pr_log" "pr-created" "protected: PR created on fallback"
    assert_contains "$pr_log" "pr-merged 1 --auto" "protected: auto-merge enabled on the fallback PR"
    # ...as a MERGE COMMIT, and on the first attempt. The fleet default is
    # merge-only, so leading with --squash spent a guaranteed failed call per
    # repo; the mock succeeds on whatever it is given, so the first logged line
    # is the method the sync actually prefers.
    assert_contains "$pr_log" "pr-merged 1 --auto --merge" "protected: auto-merge uses a merge commit"
    if head -n 1 "$pr_log" >/dev/null 2>&1 && grep -q -- "--squash" "$pr_log"; then
        fail "protected: sync fell back to --squash when --merge was available"
    else
        pass "protected: no wasted --squash attempt"
    fi

    # PR bodies are captured only on the fallback path — the no-import warning
    # and the fix_claude_md opt-in note now surface here.
    assert_contains "$pr_body_dir/protorg_repo-protected.body" "does not import" "protected: PR body warns about the non-bridging CLAUDE.md"
    assert_contains "$pr_body_dir/protorg_repo-protected-fix.body" "fix_claude_md" "protected: PR body notes the fix_claude_md opt-in"
    assert_prose_contains "$pr_body_dir/protorg_repo-protected.body" "Claude Code 2.1.277+ can read AGENTS.md when CLAUDE.md is absent" "protected: PR body explains native AGENTS.md fallback"
    assert_prose_contains "$pr_body_dir/protorg_repo-protected.body" "bridge for older CLIs" "protected: PR body explains older CLI compatibility"
    assert_prose_contains "$pr_body_dir/protorg_repo-protected.body" "https://github.com/Adam-S-Daniel/_agent-guidance/issues/172" "protected: PR body links the owner bridge decision"
    assert_prose_omits "$pr_body_dir/protorg_repo-protected.body" "Claude Code reads CLAUDE.md, not AGENTS.md" "protected: PR body omits the obsolete loading claim"

    assert_contains "$TEST_DIR/sync-protected-output.txt" "2 synced" "protected: both repos synced via fallback"
    assert_contains "$TEST_DIR/sync-protected-output.txt" "0 failed" "protected: no repo failures on the fallback path"
}

test_sync_unknown_argument() {
    echo ""
    echo "=== Test: sync.sh (an unrecognised argument) ==="

    local before after out exit_code arg
    before=$(bare_fleet_fingerprint)

    # Three spellings, and the third is the one with teeth: `--dry-run` in
    # second position is not a typo at all, it is the flag the operator meant,
    # in a position the old check could not see.
    for arg in "-n" "--dry-runn" "--verbose --dry-run"; do
        out="$TEST_DIR/sync-badarg.txt"
        exit_code=0
        # shellcheck disable=SC2086  # deliberate word-splitting: $arg is an
        # argument LIST, and the two-argument case is the whole point of it.
        GITHUB_REPOSITORY_OWNER=testorg \
        MOCK_BARE_DIR="$TEST_DIR/bare" \
        REPOS_YML="$TEST_DIR/repos.yml" \
        PATH="$TEST_DIR/bin:$PATH" \
        "$REPO_ROOT/scripts/sync.sh" $arg > "$out" 2>&1 || exit_code=$?

        if [[ $exit_code -eq 2 ]]; then
            pass "sync bad argument '$arg': refuses the run (exit 2)"
        else
            fail "sync bad argument '$arg': refuses the run (exit 2) — got $exit_code: $(head -3 "$out")"
        fi
        assert_contains "$out" "unknown argument" "sync bad argument '$arg': named rather than ignored"
        # The proof that it stopped BEFORE doing anything, not merely that it
        # complained: discovery is the first thing a real run prints.
        assert_not_contains "$out" "Scanning repos for" \
            "sync bad argument '$arg': never reached discovery"
    done

    after=$(bare_fleet_fingerprint)
    if [[ "$before" == "$after" ]]; then
        pass "sync bad argument: not one ref of one bare repo moved"
    else
        fail "sync bad argument: the fleet was written to — $(diff <(echo "$before") <(echo "$after") | tr '\n' ' ')"
    fi
}

# ── Test 3f2: an absent repos.yml stops both fleet walkers ────────────────
#
# The yq preflight and read_repos_yml between them taught these scripts to keep
# three answers apart once yq is RUNNING — key absent, file unparseable, yq
# missing — and then the file simply not being there walked past all of it:
# `if [[ -f "$REPOS_YML" ]]` skipped every read and left EXCLUDED_REPOS empty
# with nothing in the log. An empty exclusion list is not a smaller run. It is a
# run against the wrong set: the filter matches nothing, and sync.sh — the one
# of the four that writes — clones a repo repos.yml excludes and pushes the
# managed AGENTS.md to its default branch. A renamed file, a mis-set REPOS_YML
# and a checkout that never landed all arrive here.
#
# Bracketed by bare_fleet_fingerprint for the reason written out above it: the
# claim is "wrote nothing", and the only honest way to check that is every ref
# of every bare repo, not just the ones this org would have touched.
#
# drift-report.sh carries the identical guard from the same round and is
# checked in the same test — it publishes rather than writes, so its blast
# radius is a dashboard naming repos repos.yml excludes, which is the same
# contamination one surface over.
test_missing_repos_yml() {
    echo ""
    echo "=== Test: sync.sh + drift-report.sh (repos.yml is not there) ==="

    local before after out exit_code missing="$TEST_DIR/repos-that-is-not-there.yml"
    before=$(bare_fleet_fingerprint)

    # Named rather than deleted: the real fault is a path that points at
    # nothing, and removing the shared fixture would break every test after
    # this one.
    rm -f "$missing"

    out="$TEST_DIR/sync-missing-repos-yml.txt"; exit_code=0
    GITHUB_REPOSITORY_OWNER=testorg \
    MOCK_BARE_DIR="$TEST_DIR/bare" \
    REPOS_YML="$missing" \
    PATH="$TEST_DIR/bin:$PATH" \
    "$REPO_ROOT/scripts/sync.sh" > "$out" 2>&1 || exit_code=$?

    if [[ $exit_code -eq 2 ]]; then
        pass "missing repos.yml (sync): refuses the run (exit 2)"
    else
        fail "missing repos.yml (sync): refuses the run (exit 2) — got $exit_code: $(head -3 "$out")"
    fi
    assert_contains "$out" "no repos.yml at $missing" \
        "missing repos.yml (sync): the path it could not find is named"
    # It stopped BEFORE discovery, not merely complained on the way through.
    assert_not_contains "$out" "Scanning repos for" \
        "missing repos.yml (sync): never reached discovery"
    # The specific contamination: the excluded repo must never be opened.
    assert_not_contains "$out" "=== testorg/repo-excluded ===" \
        "missing repos.yml (sync): the repo repos.yml excludes was never touched"

    out="$TEST_DIR/drift-missing-repos-yml.txt"; exit_code=0
    GITHUB_REPOSITORY_OWNER=testorg \
    MOCK_BARE_DIR="$TEST_DIR/bare" \
    REPOS_YML="$missing" \
    DRIFT_REPORT_OUTPUT="$TEST_DIR/drift-missing-repos-yml.md" \
    PATH="$TEST_DIR/bin:$PATH" \
    "$REPO_ROOT/scripts/drift-report.sh" > "$out" 2>&1 || exit_code=$?

    if [[ $exit_code -eq 2 ]]; then
        pass "missing repos.yml (drift): refuses the run (exit 2)"
    else
        fail "missing repos.yml (drift): refuses the run (exit 2) — got $exit_code: $(head -3 "$out")"
    fi
    assert_contains "$out" "no repos.yml at $missing" \
        "missing repos.yml (drift): the path it could not find is named"
    assert_not_contains "$out" "Checking testorg/repo-excluded" \
        "missing repos.yml (drift): the excluded repo was never checked"
    if [[ ! -e "$TEST_DIR/drift-missing-repos-yml.md" ]]; then
        pass "missing repos.yml (drift): no report was published"
    else
        fail "missing repos.yml (drift): a report was published anyway"
    fi

    after=$(bare_fleet_fingerprint)
    if [[ "$before" == "$after" ]]; then
        pass "missing repos.yml: not one ref of one bare repo moved"
    else
        fail "missing repos.yml: the fleet was written to — $(diff <(echo "$before") <(echo "$after") | tr '\n' ' ')"
    fi
}

# ── Test 3g: an owner that cannot be listed is that owner's failure ───────
#
# The same shape bump-consumer-locks.sh already has a test for, in the script
# that writes to every repo in the fleet. sync.yml mints one App token per
# owner with continue-on-error and exports no base GH_TOKEN, so a failed mint
# leaves GH_TOKEN unset and `gh repo list` exits non-zero — under `set -e`,
# mid-loop. With SYNC_OWNERS ordered "Adam-S-Daniel jodidaniel", losing the
# FIRST installation ended the whole run: the second owner was never scanned,
# and no "=== Sync complete ===" line was printed, so the log's last word was a
# raw gh error. The workflow's own warning says the opposite — "its repos will
# be skipped this run".
#
# Driven with --dry-run so the assertions are about control flow and this test
# leaves no state behind; the failing branch runs before any dry-run gate.
test_sync_owner_list_failure() {
    echo ""
    echo "=== Test: sync.sh (one owner cannot be listed) ==="

    local out="$TEST_DIR/sync-owner-fail.txt" exit_code=0 before after
    before=$(bare_fleet_fingerprint)

    SYNC_OWNERS="failorg testorg" \
    MOCK_BARE_DIR="$TEST_DIR/bare" \
    REPOS_YML="$TEST_DIR/repos.yml" \
    PATH="$TEST_DIR/bin:$PATH" \
    "$REPO_ROOT/scripts/sync.sh" --dry-run > "$out" 2>&1 || exit_code=$?

    assert_contains "$out" "failorg: could not list repos" \
        "sync owner listing: the owner that failed is named"
    assert_contains "$out" "Scanning repos for: testorg" \
        "sync owner listing: the SECOND owner is still scanned"
    assert_contains "$out" "=== Sync complete" \
        "sync owner listing: the run still prints its summary"
    assert_contains "$out" "1 failed" \
        "sync owner listing: counted as a per-owner failure"
    if [[ $exit_code -ne 0 ]]; then
        pass "sync owner listing: the run exits non-zero"
    else
        fail "sync owner listing: the run exits non-zero (got 0)"
    fi

    after=$(bare_fleet_fingerprint)
    if [[ "$before" == "$after" ]]; then
        pass "sync owner listing: --dry-run still wrote nothing"
    else
        fail "sync owner listing: --dry-run wrote to the fleet"
    fi
}

# ── Test 3h: an owner that holds nothing is not one nameless repo ─────────
#
# `gh repo list --jq '.[].nameWithOwner'` over `[]` prints NOTHING, so
# `repo_list_raw` is the empty string — and `echo "$repo_list_raw"` is one
# blank line, which `grep -v` passes through and `mapfile` turns into a
# one-element array holding "". Both scripts then reported "Found 1 repo(s)"
# and went on to `gh repo clone <owner>/` — a phantom with no name, produced by
# an owner that answered honestly. It is the mirror of the failing owner above
# and must not render as it: "holds nothing" and "could not be asked" are
# different facts, and only one of them is a failure.
test_sync_empty_owner() {
    echo ""
    echo "=== Test: sync.sh (an owner with no repos) ==="

    local out="$TEST_DIR/sync-empty-owner.txt" exit_code=0

    GITHUB_REPOSITORY_OWNER=emptyorg \
    MOCK_BARE_DIR="$TEST_DIR/bare" \
    REPOS_YML="$TEST_DIR/repos.yml" \
    PATH="$TEST_DIR/bin:$PATH" \
    "$REPO_ROOT/scripts/sync.sh" > "$out" 2>&1 || exit_code=$?

    assert_contains "$out" "No repos found in emptyorg" \
        "sync empty owner: says the owner holds nothing"
    assert_not_contains "$out" "Found 1 repo(s)" \
        "sync empty owner: does not invent a repo out of a blank line"
    # The consequence, not just the count. The per-repo header is
    # `echo "=== $repo_name ==="`, so a phantom prints `===  ===` — an empty
    # name between two spaces, a string nothing else in this log produces.
    #
    # It is spelled this way because the obvious alternative does not work:
    # `MOCK_BARE_DIR/` with an empty repo slug is a real DIRECTORY, so the mock
    # clones it happily and never says "mock repo not found". Measured against
    # the reverted script — it printed `===  ===`, cloned the bare root, and
    # died at exit 128, while an assertion on the mock's error message passed.
    assert_not_contains "$out" "===  ===" \
        "sync empty owner: no per-repo header for a nameless repo"
    if [[ $exit_code -eq 0 ]]; then
        pass "sync empty owner: an empty owner is not a failure"
    else
        fail "sync empty owner: an empty owner is not a failure — got exit $exit_code"
    fi
}

# ── Test 3i: a refused `git commit` is a failure, not a benign skip ───────
#
# `git commit ... || { log "Nothing to commit."; ((SKIP_COUNT++)); continue; }`
# reads every non-zero commit as "there was nothing to commit", and the fleet's
# own tooling makes one non-zero commit the common one: cms-platform's
# dev-hooks-sync installs a global core.hooksPath whose secrets-scan pre-commit
# guard FAILS CLOSED when gitleaks is missing from PATH. That is correct for a
# security gate and fatal here, because it refuses EVERY per-repo commit —
# which printed "0 synced, 20 skipped, 0 failed", exited 0, and left the whole
# fleet unsynced behind a green run.
#
# BOTH WRITING SCRIPTS, in one loop, and the loop is the point rather than a
# tidying. This shape was sync.sh's, and bump-consumer-locks.sh carried a copy
# of it — same idiom, same hook, same silence, and one script's regression test
# said nothing whatever about the other. Measured against the bumper with such
# a hook installed: five consumers that needed a re-pin each printed "Nothing to
# commit.", the run printed "0 merged, 0 proposed, 11 skipped, 0 failed" — the
# shape of a healthy night — and exited 0 having written nothing. A per-script
# body here means the next script that grows a commit is one row away from
# being covered, instead of one test away from being forgotten.
#
# The hook is installed via GIT_CONFIG_GLOBAL rather than by touching the
# machine's real gitconfig, and each run gets a throwaway copy of the pristine
# bares so there is genuinely something to commit no matter where in the file
# this test is ordered.
test_commit_refused() {
    echo ""
    echo "=== Test: a pre-commit hook refuses the commit (both writers) ==="

    local hookdir="$TEST_DIR/refusing-hooks"
    mkdir -p "$hookdir"
    cat > "$hookdir/pre-commit" <<'HOOK'
#!/bin/sh
echo "secrets-scan: gitleaks not found on PATH - refusing to commit" >&2
exit 1
HOOK
    chmod +x "$hookdir/pre-commit"

    local gcfg="$TEST_DIR/refusing-gitconfig"
    cat > "$gcfg" <<CFG
[user]
	name = test-runner
	email = test@localhost
[core]
	hooksPath = $hookdir
CFG

    # Per script: a repo it MUST name in a refusal, and whether this lane's
    # exit code is attributable to that refusal at all. sync.sh's whole fleet is
    # refused, so its "0 failed" and its exit code say something about this
    # injection; the bumper's lane permanently carries `repo-error`, a fixture
    # that cannot be assessed by design, so both are non-zero either way and
    # asserting them there would be asserting somebody else's failure — the
    # trap that left test_bump_contents_unreadable with an assertion that could
    # not fail. The NAMED repo is the attributable form, and it is asserted for
    # both.
    local script out exit_code before after gained label refused_repo exit_attributable
    for script in sync.sh bump-consumer-locks.sh; do
        label="commit refused ($script)"
        if [[ "$script" == "sync.sh" ]]; then
            refused_repo="testorg/repo-with-sync"
            exit_attributable=true
        else
            refused_repo="bumporg/repo-stale"
            exit_attributable=false
        fi

        # A fresh throwaway fleet per script, so each one is measured against
        # pristine bares rather than against what the previous script left.
        rm -rf "$TEST_DIR/bare-commit-refused"
        cp -a "$TEST_DIR/bare-pristine" "$TEST_DIR/bare-commit-refused"
        # The widest claim each script can honestly make — see
        # published_bump_branches for why the bumper's is the narrower one.
        if [[ "$script" == "sync.sh" ]]; then
            before=$(bare_fleet_fingerprint "$TEST_DIR/bare-commit-refused")
        else
            before=$(published_bump_branches "$TEST_DIR/bare-commit-refused")
        fi

        out="$TEST_DIR/commit-refused-$script.txt"
        exit_code=0
        if [[ "$script" == "sync.sh" ]]; then
            GITHUB_REPOSITORY_OWNER=testorg \
            MOCK_BARE_DIR="$TEST_DIR/bare-commit-refused" \
            REPOS_YML="$TEST_DIR/repos.yml" \
            GIT_CONFIG_GLOBAL="$gcfg" \
            GIT_CONFIG_NOSYSTEM=1 \
            PATH="$TEST_DIR/bin:$PATH" \
            "$REPO_ROOT/scripts/sync.sh" > "$out" 2>&1 || exit_code=$?
        else
            GITHUB_REPOSITORY_OWNER=bumporg \
            MOCK_BARE_DIR="$TEST_DIR/bare-commit-refused" \
            MOCK_PR_LOG="$TEST_DIR/commit-refused-bump-pr.log" \
            MOCK_PR_BODY_DIR="$BUMP_PR_BODY_DIR" \
            REPOS_YML="$TEST_DIR/repos.yml" \
            BUMP_REGISTRY="bumporg/agentskills" \
            BUMP_CHECKOUTS="$BUMP_CHECKOUTS_ARG" \
            GIT_CONFIG_GLOBAL="$gcfg" \
            GIT_CONFIG_NOSYSTEM=1 \
            PATH="$TEST_DIR/bin:$PATH" \
            "$REPO_ROOT/scripts/bump-consumer-locks.sh" > "$out" 2>&1 || exit_code=$?
        fi

        assert_contains "$out" "commit refused" \
            "$label: the run says the commit was refused"
        # Scoped to the script's own refusal line, so this asserts that the
        # reason was QUOTED there rather than that the words appear in a `2>&1`
        # log at all.
        assert_scoped_line "$out" "commit refused" "secrets-scan" \
            "$label: it quotes the hook's own reason"
        # Attributable: a repo that genuinely needed the write is named on the
        # refusal, so this counts THIS injection rather than the lane's weather.
        assert_scoped_line "$out" "commit refused" "$refused_repo" \
            "$label: the refusal names a repo that needed the write"
        assert_not_contains "$out" "Nothing to commit." \
            "$label: a refusal is NOT reported as an empty diff"
        if $exit_attributable; then
            assert_not_contains "$out" "0 failed" \
                "$label: not counted as a clean run"
            if [[ $exit_code -ne 0 ]]; then
                pass "$label: the run exits non-zero"
            else
                fail "$label: the run exits non-zero (got 0)"
            fi
        fi

        # Nothing may have reached the throwaway fleet either: a refused commit
        # leaves HEAD where it was, and the push that follows would otherwise
        # publish the base commit and look like a successful run.
        if [[ "$script" == "sync.sh" ]]; then
            # Over every ref of every bare, because "wrote nothing" is the claim.
            after=$(bare_fleet_fingerprint "$TEST_DIR/bare-commit-refused")
            label="$label: not one ref of one bare repo moved"
            if [[ "$before" == "$after" ]]; then
                pass "$label"
            else
                fail "$label — $(diff <(echo "$before") <(echo "$after") | tr '\n' ' ')"
            fi
        else
            # GAINED, not changed: the sweep legitimately reaps
            # bumporg/repo-leftover's branch in this same run, so equality here
            # would fail for a correct reason. What the refusal must never do is
            # ADD a branch — that is the base commit reaching a remote.
            after=$(published_bump_branches "$TEST_DIR/bare-commit-refused")
            label="$label: no bump branch was published"
            gained=$(comm -13 <(printf '%s\n' "$before") <(printf '%s\n' "$after"))
            if [[ -z "$gained" ]]; then
                pass "$label"
            else
                fail "$label — $(echo "$gained" | tr '\n' ' ')"
            fi
        fi
    done

    rm -rf "$TEST_DIR/bare-commit-refused"
}

# ── Test 3j: a foreign commit on the sync branch blocks the force-push ────
#
# The counterpart to test_sync_protected_fallback, which asserts the force-push
# still LANDS over this sync's own stale branch. Here the branch carries a
# commit somebody else wrote, and the whole justification the force-push used
# to carry — "the branch is bot-owned, this sync is its only writer" — is false
# on exactly the repos the fallback runs on: it opens a PR and arms auto-merge,
# so a maintainer can push a conflict resolution onto that branch, and the next
# nightly run overwrote it while logging "branch updated".
test_sync_foreign_branch_commit() {
    echo ""
    echo "=== Test: sync.sh (a foreign commit on agents-md-sync/update) ==="

    local bare="$TEST_DIR/bare/fgnorg_repo-foreign-branch"
    local before after out exit_code=0
    before=$(git -C "$bare" rev-parse "refs/heads/agents-md-sync/update")

    out="$TEST_DIR/sync-foreign.txt"
    GITHUB_REPOSITORY_OWNER=fgnorg \
    MOCK_BARE_DIR="$TEST_DIR/bare" \
    MOCK_PR_LOG="$TEST_DIR/pr-foreign.log" \
    REPOS_YML="$TEST_DIR/repos.yml" \
    PATH="$TEST_DIR/bin:$PATH" \
    "$REPO_ROOT/scripts/sync.sh" > "$out" 2>&1 || exit_code=$?

    assert_contains "$out" "carries a commit this sync did not write" \
        "foreign branch: the refusal says whose branch it is"
    assert_contains "$out" "reviewer@users.noreply.github.com" \
        "foreign branch: it names the committer it found"
    assert_contains "$out" "1 failed" \
        "foreign branch: counted as a repo failure, not a skip"
    if [[ $exit_code -ne 0 ]]; then
        pass "foreign branch: the run exits non-zero"
    else
        fail "foreign branch: the run exits non-zero (got 0)"
    fi

    after=$(git -C "$bare" rev-parse "refs/heads/agents-md-sync/update")
    if [[ "$before" == "$after" ]]; then
        pass "foreign branch: the reviewer's commit is still the branch tip"
    else
        fail "foreign branch: the branch was force-pushed over — $before -> $after"
    fi
    # And the bytes, not only the sha: the assertion above would also hold if
    # the branch had been deleted and recreated at the same object.
    local tip_file
    tip_file=$(git -C "$bare" show "refs/heads/agents-md-sync/update:AGENTS.md" 2>/dev/null || true)
    if [[ "$tip_file" == "a reviewer fixed the conflict by hand" ]]; then
        pass "foreign branch: the reviewer's content survived intact"
    else
        fail "foreign branch: the reviewer's AGENTS.md is gone — branch tip now reads '$tip_file'"
    fi
}

# ── Test 3k: a stale bot branch forked from an ANCESTOR still force-pushes ─
#
# The third leg of the force-push guard, and the only one of the three that can
# tell a working guard from a broken one.
#
# test_sync_protected_fallback asserts the force-push LANDS over the bot's own
# branch; test_sync_foreign_branch_commit asserts it is REFUSED over a
# stranger's. Both fixtures fork agents-md-sync/update off the current tip of
# main, so the range the guard walks is one commit either way and a guard that
# cannot see past a shallow graft answers both of them correctly. This one
# forks off an ancestor, with human commits on main after it — the ordinary
# shape of a branch that has gone stale — where a graft-blind range yields
# main's own mainline commits and the guard refuses the bot's own work.
#
# The failure it guards is not "a wrong log line". A refusal here is counted as
# a repo FAILURE, so the repo never receives another update and the run goes
# red every night — for a branch this sync wrote itself. See setup_ancestor_
# branch_repo for the measured ranges, and the `--unshallow` block in sync.sh
# for why the clone is deepened before the question is asked.
test_sync_ancestor_branch_force_push() {
    echo ""
    echo "=== Test: sync.sh (a stale bot branch forked from an ancestor of main) ==="

    local bare="$TEST_DIR/bare/ancorg_repo-stale-ancestor"
    local out="$TEST_DIR/sync-ancestor.txt" exit_code=0
    local before after

    before=$(git -C "$bare" rev-parse "refs/heads/agents-md-sync/update")

    GITHUB_REPOSITORY_OWNER=ancorg \
    MOCK_BARE_DIR="$TEST_DIR/bare" \
    MOCK_PR_LOG="$TEST_DIR/pr-ancestor.log" \
    REPOS_YML="$TEST_DIR/repos.yml" \
    PATH="$TEST_DIR/bin:$PATH" \
    "$REPO_ROOT/scripts/sync.sh" > "$out" 2>&1 || exit_code=$?

    # It really did take the PR fallback, so the force-push was on the path at
    # all. Without this the assertions below would also hold for a run that
    # pushed straight to main and never reached the guard.
    assert_contains "$out" "falling back to PR" \
        "ancestor branch: the protected default branch routed it to the PR path"

    assert_not_contains "$out" "carries a commit this sync did not write" \
        "ancestor branch: the bot's own stale branch is not read as a stranger's"
    # The specific wrong answer, named: the fork point is a HUMAN commit that is
    # already on main, and a graft-blind range pulls it in and quotes it.
    assert_not_contains "$out" "human@example.com" \
        "ancestor branch: no commit already on main is blamed on the branch"
    assert_contains "$out" "0 failed" \
        "ancestor branch: the repo is not counted as a failure"
    if [[ $exit_code -eq 0 ]]; then
        pass "ancestor branch: the run exits 0"
    else
        fail "ancestor branch: the run exits 0 — got $exit_code: $(cat "$out")"
    fi

    after=$(git -C "$bare" rev-parse "refs/heads/agents-md-sync/update")
    if [[ "$before" != "$after" ]]; then
        pass "ancestor branch: the force-push landed"
    else
        fail "ancestor branch: the branch tip never moved from $before"
    fi
    # And the bytes, not only the sha: what is on the branch now is this run's
    # managed AGENTS.md, not the stale content it replaced.
    local tip_file
    tip_file=$(git -C "$bare" show "refs/heads/agents-md-sync/update:AGENTS.md" 2>/dev/null || true)
    if grep -qF "## Repo-specific additions" <<< "$tip_file" \
       && ! grep -qF "stale old sync content" <<< "$tip_file"; then
        pass "ancestor branch: the branch now carries the freshly built AGENTS.md"
    else
        fail "ancestor branch: the branch tip is not the managed file — $(head -1 <<< "$tip_file")"
    fi
}

# ── Test 3l: a `.agents-sync.yml` sync.sh could not READ, or could not PARSE ─
#
# Two doors onto one wrong answer, and sync.sh is the script where that answer
# is written to somebody else's default branch.
#
# The section list decides what the managed AGENTS.md contains. `gh api ...
# --jq .content 2>/dev/null` on failure, and `< <(... | yq ... 2>/dev/null ||
# true)` on a file that will not parse, both produced ZERO SECTIONS and exit 0
# — indistinguishable from a repo that genuinely ships no `.agents-sync.yml`.
# The run then rebuilds that repo's AGENTS.md from DEFAULT_SECTIONS, sees the
# content change, commits and PUSHES it: the guidance the repo opted into is
# stripped, on a green run that counts no failure.
#
# The control leg is what makes the other two mean anything — the same fixture,
# uninjured, must still read `Sections: python` and sync — and each injured leg
# also asserts that NOTHING reached the remote, because "it said the right
# thing" and "it did the right thing" are different claims.
test_sync_agents_sync_yml_unreadable() {
    echo ""
    echo "=== Test: sync.sh (.agents-sync.yml unreadable, then unparseable) ==="

    local bare="$TEST_DIR/bare/sfailorg_repo-sync-yml"
    local out exit_code before after

    # ── the read that FAILS, for a reason that is not a 404 ──────────────
    before=$(git -C "$bare" show-ref | sort | sha256sum)
    # MOCK_CONTENTS_STDERR_PRENOTICE puts an ordinary gh notice on stderr AHEAD
    # of the status line, which is the only way this leg can say anything about
    # WHICH line the operator is handed. Without it gh's stderr is one line
    # long, every selection rule picks it, and the `HTTP 403` assertion below
    # holds against a script that simply takes the first thing it finds.
    out="$TEST_DIR/sync-syncyml-403.txt"; exit_code=0
    GITHUB_REPOSITORY_OWNER=sfailorg \
    MOCK_BARE_DIR="$TEST_DIR/bare" \
    MOCK_CONTENTS_HTTP_FAIL="sfailorg_repo-sync-yml" \
    MOCK_CONTENTS_STDERR_PRENOTICE="sfailorg_repo-sync-yml" \
    REPOS_YML="$TEST_DIR/repos.yml" \
    PATH="$TEST_DIR/bin:$PATH" \
    "$REPO_ROOT/scripts/sync.sh" > "$out" 2>&1 || exit_code=$?

    assert_contains "$out" "could not read .agents-sync.yml" \
        "sync yml 403: the repo and the file are both named"
    assert_scoped_line "$out" "could not read .agents-sync.yml" "HTTP 403" \
        "sync yml 403: the failure quotes gh's own status line"
    # The behaviour, not the implementation: the operator's line names the
    # status, and the notice that arrived first is not what it names. Spelled
    # against the message rather than against whatever selects it, because that
    # selection is being factored into a shared helper and applied at ten call
    # sites — an assertion shaped like the mechanism would break on the move.
    assert_scoped_line_lacks "$out" "could not read .agents-sync.yml" "token expires" \
        "sync yml 403: the operator gets the status line, not the notice ahead of it"
    assert_contains "$out" "1 failed" \
        "sync yml 403: counted as a repo failure"
    # The wrong answer, named: an unreadable file must not fall through to the
    # default section list.
    assert_not_contains "$out" "Sections: rust" \
        "sync yml 403: it did NOT fall back to default_sections"
    if [[ $exit_code -ne 0 ]]; then
        pass "sync yml 403: the run exits non-zero"
    else
        fail "sync yml 403: the run exits non-zero (got 0)"
    fi
    after=$(git -C "$bare" show-ref | sort | sha256sum)
    if [[ "$before" == "$after" ]]; then
        pass "sync yml 403: nothing was pushed to the repo"
    else
        fail "sync yml 403: the repo was written to"
    fi

    # ── the file that ARRIVES WHOLE and does not parse ───────────────────
    # An unterminated flow sequence: a real editor slip, and one that still
    # LOOKS like it declares sections, which is what makes silently reading it
    # as zero sections so plausible.
    sync_yaml_fixture_write 'sections: [python
'
    before=$(git -C "$bare" show-ref | sort | sha256sum)
    out="$TEST_DIR/sync-syncyml-parse.txt"; exit_code=0
    GITHUB_REPOSITORY_OWNER=sfailorg \
    MOCK_BARE_DIR="$TEST_DIR/bare" \
    REPOS_YML="$TEST_DIR/repos.yml" \
    PATH="$TEST_DIR/bin:$PATH" \
    "$REPO_ROOT/scripts/sync.sh" > "$out" 2>&1 || exit_code=$?

    assert_contains "$out" "could not read the sections from .agents-sync.yml" \
        "sync yml parse: a file that will not parse is its own named failure"
    assert_contains "$out" "1 failed" \
        "sync yml parse: counted as a repo failure"
    assert_not_contains "$out" "Sections: none" \
        "sync yml parse: an unparseable file is NOT read as zero sections"
    if [[ $exit_code -ne 0 ]]; then
        pass "sync yml parse: the run exits non-zero"
    else
        fail "sync yml parse: the run exits non-zero (got 0)"
    fi
    after=$(git -C "$bare" show-ref | sort | sha256sum)
    if [[ "$before" == "$after" ]]; then
        pass "sync yml parse: nothing was pushed to the repo"
    else
        fail "sync yml parse: the repo was written to"
    fi

    # ── a transient read failure is retried, not counted ─────────────────
    # The first two reads answer 502 and the third succeeds; the repo must sync.
    # A fourth failure would still count (the 403 leg above fails every read).
    sync_yaml_fixture_write 'sections: [python]
'
    rm -f "$TEST_DIR"/bare/.contents-fail-count-*
    out="$TEST_DIR/sync-syncyml-transient.txt"; exit_code=0
    GITHUB_REPOSITORY_OWNER=sfailorg \
    MOCK_BARE_DIR="$TEST_DIR/bare" \
    MOCK_CONTENTS_FAIL_FIRST="sfailorg_repo-sync-yml 2" \
    REPOS_YML="$TEST_DIR/repos.yml" \
    PATH="$TEST_DIR/bin:$PATH" \
    "$REPO_ROOT/scripts/sync.sh" > "$out" 2>&1 || exit_code=$?
    assert_contains "$out" "Sections: python" \
        "sync yml transient: two 502s then success reads the section list"
    assert_contains "$out" "0 failed" \
        "sync yml transient: a retried read is not a repo failure"
    if [[ $exit_code -eq 0 ]]; then
        pass "sync yml transient: the run exits 0"
    else
        fail "sync yml transient: the run exits 0 - got $exit_code"
    fi
    rm -f "$TEST_DIR"/bare/.contents-fail-count-*
    out="$TEST_DIR/sync-syncyml-transient4.txt"; exit_code=0
    GITHUB_REPOSITORY_OWNER=sfailorg \
    MOCK_BARE_DIR="$TEST_DIR/bare" \
    MOCK_CONTENTS_FAIL_FIRST="sfailorg_repo-sync-yml 9" \
    REPOS_YML="$TEST_DIR/repos.yml" \
    PATH="$TEST_DIR/bin:$PATH" \
    "$REPO_ROOT/scripts/sync.sh" > "$out" 2>&1 || exit_code=$?
    assert_contains "$out" "1 failed" \
        "sync yml transient: a read that keeps failing past the retries still counts"
    rm -f "$TEST_DIR"/bare/.contents-fail-count-*

    # ── the CONTROL, and it is what stops the two legs above passing over a
    # sync that simply refuses this repo whatever it reads.
    sync_yaml_fixture_write 'sections:
  - python
'
    out="$TEST_DIR/sync-syncyml-control.txt"; exit_code=0
    GITHUB_REPOSITORY_OWNER=sfailorg \
    MOCK_BARE_DIR="$TEST_DIR/bare" \
    REPOS_YML="$TEST_DIR/repos.yml" \
    PATH="$TEST_DIR/bin:$PATH" \
    "$REPO_ROOT/scripts/sync.sh" > "$out" 2>&1 || exit_code=$?

    assert_contains "$out" "Sections: python" \
        "sync yml control: the same repo, unharmed, reads its own section list"
    assert_contains "$out" "0 failed" \
        "sync yml control: and syncs without a failure"
    if [[ $exit_code -eq 0 ]]; then
        pass "sync yml control: the run exits 0"
    else
        fail "sync yml control: the run exits 0 — got $exit_code"
    fi

    # ── the read that SUCCEEDS and still writes to stderr ────────────────
    #
    # The control above and the 403 leg above that are both about a call whose
    # STATUS answers the question. This one is about a call that answers it
    # correctly and writes a line to stderr on the way — gh's ordinary
    # deprecation and auth-expiry notices — which is the condition under which
    # capturing `2>&1` corrupts the SUCCESS path in order to make the failure
    # path's message convenient. The captured value here is not a diagnostic
    # anybody quotes: it is a base64 payload, decoded and parsed a few lines
    # later, so a notice folded into it makes base64 refuse a repo that is
    # perfectly healthy — a counted failure, a red scheduled run, and a
    # consumer left unsynced by a message that changed nothing.
    #
    # Nothing in this suite could produce that shape until
    # MOCK_CONTENTS_STDERR_NOTICE existed: the only stderr the contents mock
    # wrote came with `exit 1`. Measured — with the knob off and sync.sh's
    # split capture reverted to `2>&1`, the suite stayed at 907 passed / 0
    # failed; with the knob on it moves.
    out="$TEST_DIR/sync-syncyml-notice.txt"; exit_code=0
    GITHUB_REPOSITORY_OWNER=sfailorg \
    MOCK_BARE_DIR="$TEST_DIR/bare" \
    MOCK_CONTENTS_STDERR_NOTICE="sfailorg_repo-sync-yml" \
    REPOS_YML="$TEST_DIR/repos.yml" \
    PATH="$TEST_DIR/bin:$PATH" \
    "$REPO_ROOT/scripts/sync.sh" > "$out" 2>&1 || exit_code=$?

    assert_contains "$out" "Sections: python" \
        "sync yml notice: a notice on gh's stderr does not reach the payload"
    assert_not_contains "$out" "could not read the sections from .agents-sync.yml" \
        "sync yml notice: the healthy repo is not reported as unreadable"
    assert_contains "$out" "0 failed" \
        "sync yml notice: a notice that changed nothing counts no failure"
    if [[ $exit_code -eq 0 ]]; then
        pass "sync yml notice: the run exits 0"
    else
        fail "sync yml notice: the run exits 0 — got $exit_code"
    fi

    # ── the same question, asked of yq instead of gh ─────────────────────
    #
    # The section list is read by a PIPELINE — `base64 -d | yq` — and sync.sh
    # captures both stages' stderr through one brace group. yq is the noisier
    # of the two: the build this repo pins answers `-j` correctly and still
    # prints a deprecation line (see setup_noisy_yq_dir). Folded in, that line
    # becomes a SECTION NAME: the log says so, and `build-agents-md.sh` accepts
    # it, emits a header naming it and an "unknown section" warning, and sync.sh
    # is the one script of the four that COMMITS what it built.
    #
    # The noisy yq is on PATH for the whole run, so sync.sh's SEVEN repos.yml
    # reads pass through it too, before the per-repo loop starts. That is a
    # second defect in the same shape and it gets its own assertions below,
    # because exercising a path is not asserting anything about it: with this
    # leg's assertions as they stood, reverting read_repos_yml here to the old
    # `2>&1` left the whole suite green while this very run logged "WARN: could
    # not fetch Flag --tojson has been deprecated, please use -o=json instead /
    # bootorg/agentskills/Flag ... — skills-bootstrap not delivered this run."
    # (measured 2026-08-29). sync.sh's copy is the ONLY one a sync run loads;
    # test_repos_yml_scalars_under_noisy_yq covers the other three.
    setup_noisy_yq_dir
    out="$TEST_DIR/sync-syncyml-noisy-yq.txt"; exit_code=0
    GITHUB_REPOSITORY_OWNER=sfailorg \
    MOCK_BARE_DIR="$TEST_DIR/bare" \
    REPOS_YML="$TEST_DIR/repos.yml" \
    PATH="$TEST_DIR/bin-yq-noisy:$TEST_DIR/bin:$PATH" \
    "$REPO_ROOT/scripts/sync.sh" > "$out" 2>&1 || exit_code=$?

    assert_contains "$out" "Sections: python" \
        "sync yml noisy yq: a deprecation line does not become a section name"
    assert_not_contains "$out" "Sections: Flag" \
        "sync yml noisy yq: the section list starts at the first real section"
    assert_contains "$out" "0 failed" \
        "sync yml noisy yq: a noisy but correct yq counts no failure"
    # read_repos_yml's own separation, in sync.sh's copy. The registry and the
    # ref are read as SCALARS, so a folded-in warning does not decorate them —
    # it becomes their first line, and the fetch is then made against a
    # repository whose name starts with a deprecation notice.
    assert_contains "$out" "pinned hook fetched from bootorg/agentskills@3333333" \
        "sync yml noisy yq: the skills_bootstrap registry and ref are the bare pins"
    assert_not_contains "$out" "skills-bootstrap not delivered" \
        "sync yml noisy yq: a noisy repos.yml read does not withhold the hook"
    assert_not_contains "$out" "Flag --tojson" \
        "sync yml noisy yq: nothing yq wrote to stderr reached a parsed value"
    if [[ $exit_code -eq 0 ]]; then
        pass "sync yml noisy yq: the run exits 0"
    else
        fail "sync yml noisy yq: the run exits 0 — got $exit_code"
    fi
}

test_sync_stale_cleanup() {
    echo ""
    echo "=== Test: sync.sh (stale PR/branch cleanup after direct push) ==="

    local pr_log="$TEST_DIR/pr-stale.log"
    rm -f "$pr_log"

    local output
    output=$(
        GITHUB_REPOSITORY_OWNER=stalorg \
        MOCK_BARE_DIR="$TEST_DIR/bare" \
        MOCK_PR_LOG="$pr_log" \
        MOCK_OPEN_PR_REPOS="stalorg_repo-stale" \
        REPOS_YML="$TEST_DIR/repos.yml" \
        PATH="$TEST_DIR/bin:$PATH" \
        "$REPO_ROOT/scripts/sync.sh" 2>&1
    ) || true

    echo "$output" > "$TEST_DIR/sync-stale-output.txt"

    assert_contains "$TEST_DIR/sync-stale-output.txt" "Pushed directly to main (App ruleset bypass)" "stale: direct push to main succeeded"

    # Managed content updated on main.
    local stale_bare="$TEST_DIR/bare/stalorg_repo-stale"
    local verify_main="$TEST_DIR/verify-stale-main"
    git clone "$stale_bare" "$verify_main" 2>/dev/null || {
        fail "repo-stale: could not clone main"
        return
    }
    assert_contains "$verify_main/AGENTS.md" "## Python" "stale: managed content pushed to main"

    # The pre-existing open PR #42 was closed.
    assert_contains "$pr_log" "pr-closed 42" "stale: superseded PR #42 closed"

    # The stale sync branch was deleted from the remote.
    if git ls-remote --heads "$stale_bare" agents-md-sync/update | grep -q agents-md-sync/update; then
        fail "stale: agents-md-sync/update branch still present on remote"
    else
        pass "stale: agents-md-sync/update branch deleted from remote"
    fi
}

test_bootstrap_status() {
    echo ""
    echo "=== Test: bootstrap-status.sh ==="

    local s="$REPO_ROOT/scripts/bootstrap-status.sh"
    local d="$TEST_DIR/bootstrap-status"
    mkdir -p "$d"
    local result rc

    cp "$TEST_DIR/existing-settings.json" "$d/other-hook.json"
    result=$("$s" "$d/other-hook.json")
    [[ "$result" == "no-entry" ]] && pass "unrelated SessionStart entry -> no-entry" || fail "unrelated SessionStart entry -> no-entry (got '$result')"

    cat > "$d/registered.json" <<'JSON'
{
  "hooks": {
    "SessionStart": [
      {"hooks": [{"type": "command", "command": "bash \"$CLAUDE_PROJECT_DIR/scripts/setup-hooks.sh\""}]},
      {"matcher": "startup|resume|fork", "hooks": [{"type": "command", "command": "bash \"$CLAUDE_PROJECT_DIR/.claude/hooks/skills-bootstrap.sh\"", "timeout": 90}]}
    ]
  }
}
JSON
    result=$("$s" "$d/registered.json")
    [[ "$result" == "registered" ]] && pass "hook named in a SessionStart command -> registered" || fail "hook named in a SessionStart command -> registered (got '$result')"

    # agentskills' own entry: no matcher, no timeout. Matching the whole
    # command verbatim would call this unregistered and re-add it every run.
    cat > "$d/bare-entry.json" <<'JSON'
{"hooks": {"SessionStart": [{"hooks": [{"type": "command", "command": "bash \"$CLAUDE_PROJECT_DIR/.claude/hooks/skills-bootstrap.sh\""}]}]}}
JSON
    result=$("$s" "$d/bare-entry.json")
    [[ "$result" == "registered" ]] && pass "matcher-less hand-written entry -> registered" || fail "matcher-less hand-written entry -> registered (got '$result')"

    # The hook named under a DIFFERENT event never runs at session start. A
    # grep over the file would call this registered; a parse must not.
    cat > "$d/wrong-event.json" <<'JSON'
{"hooks": {"PreToolUse": [{"hooks": [{"type": "command", "command": "bash .claude/hooks/skills-bootstrap.sh"}]}]}}
JSON
    result=$("$s" "$d/wrong-event.json")
    if [[ "$result" == "no-entry" ]]; then
        pass "hook under a non-SessionStart event -> no-entry (not fooled by a substring)"
    else
        fail "hook under a non-SessionStart event -> no-entry (got '$result')"
    fi

    printf '{ not json\n' > "$d/broken.json"
    result=$("$s" "$d/broken.json")
    [[ "$result" == "unparseable" ]] && pass "malformed JSON -> unparseable" || fail "malformed JSON -> unparseable (got '$result')"

    printf '[]\n' > "$d/array.json"
    result=$("$s" "$d/array.json")
    [[ "$result" == "unparseable" ]] && pass "non-object top level -> unparseable" || fail "non-object top level -> unparseable (got '$result')"

    result=$("$s" "$d/absent.json")
    [[ "$result" == "missing" ]] && pass "absent file -> missing" || fail "absent file -> missing (got '$result')"

    # A repo root passed instead of its settings.json is the obvious hand-run
    # slip. Directories have nonzero size, so the `-s` test alone lets one
    # through into `classify < "$1"` and python3 dies on a directory stdin.
    # It is a caller error (exit 2), and must NOT come back as one of the four
    # classifications: `missing` would read as "no hook registered here".
    rc=0
    result=$("$s" "$d" 2>/dev/null) || rc=$?
    if [[ "$rc" -eq 2 && ! "$result" =~ (registered|no-entry|unparseable|missing) ]]; then
        pass "directory argument -> exit 2 caller error (never a classification)"
    else
        fail "directory argument -> exit 2 caller error (never a classification) (got rc=$rc, stdout '$result')"
    fi

    result=$(printf '' | "$s" -)
    [[ "$result" == "missing" ]] && pass "stdin mode: empty -> missing" || fail "stdin mode: empty -> missing (got '$result')"

    result=$(cat "$d/registered.json" | "$s" -)
    [[ "$result" == "registered" ]] && pass "stdin mode: registered" || fail "stdin mode: registered (got '$result')"

    # ── The pre-fork matcher (#173). Since Claude Code 2.1.214 a forked
    #    session reports source "fork", so a group the fleet wrote with
    #    "startup|resume" skips forks. Only that exact shape is stale.
    cat > "$d/legacy.json" <<'JSON'
{"hooks": {"SessionStart": [
  {"matcher": "startup|resume", "hooks": [{"type": "command", "command": "bash \"$CLAUDE_PROJECT_DIR/scripts/setup-hooks.sh\"", "timeout": 30}]},
  {"matcher": "startup|resume", "hooks": [{"type": "command", "command": "bash \"$CLAUDE_PROJECT_DIR/.claude/hooks/skills-bootstrap.sh\"", "timeout": 90}]}
]}}
JSON
    result=$("$s" "$d/legacy.json")
    [[ "$result" == "stale-matcher" ]] && pass "legacy startup|resume group of our own -> stale-matcher" || fail "legacy startup|resume group of our own -> stale-matcher (got '$result')"
    result=$(BOOTSTRAP_HOOK_BASENAME="fleet-memory.sh" "$s" "$d/legacy.json")
    [[ "$result" == "no-entry" ]] && pass "a legacy matcher on another hook is not reported as ours" || fail "a legacy matcher on another hook is not reported as ours (got '$result')"

    # Shared with another command: widening it would widen theirs too.
    cat > "$d/legacy-shared.json" <<'JSON'
{"hooks": {"SessionStart": [{"matcher": "startup|resume", "hooks": [
  {"type": "command", "command": "bash scripts/setup-hooks.sh"},
  {"type": "command", "command": "bash .claude/hooks/skills-bootstrap.sh"}
]}]}}
JSON
    result=$("$s" "$d/legacy-shared.json")
    [[ "$result" == "registered" ]] && pass "legacy matcher in a SHARED group -> registered (the operator's group)" || fail "legacy matcher in a SHARED group -> registered (got '$result')"

    # A hand-tuned matcher is the operator's choice.
    cat > "$d/custom.json" <<'JSON'
{"hooks": {"SessionStart": [{"matcher": "startup", "hooks": [{"type": "command", "command": "bash .claude/hooks/skills-bootstrap.sh"}]}]}}
JSON
    result=$("$s" "$d/custom.json")
    [[ "$result" == "registered" ]] && pass "hand-tuned matcher -> registered" || fail "hand-tuned matcher -> registered (got '$result')"

    # Our hook in a legacy group AND another one: not all ours to migrate.
    cat > "$d/legacy-plus-current.json" <<'JSON'
{"hooks": {"SessionStart": [
  {"matcher": "startup|resume", "hooks": [{"type": "command", "command": "bash .claude/hooks/skills-bootstrap.sh"}]},
  {"matcher": "fork", "hooks": [{"type": "command", "command": "bash .claude/hooks/skills-bootstrap.sh"}]}
]}}
JSON
    result=$("$s" "$d/legacy-plus-current.json")
    [[ "$result" == "registered" ]] && pass "legacy group beside a non-legacy one -> registered" || fail "legacy group beside a non-legacy one -> registered (got '$result')"
}

test_set_skill_shell_setting() {
    echo ""
    echo "=== Test: set-skill-shell-setting.sh (one key, never overwrite) ==="

    local s="$REPO_ROOT/scripts/set-skill-shell-setting.sh"
    local d="$TEST_DIR/skill-shell"
    mkdir -p "$d"
    local out rc

    out=$("$s" ensure "$d/absent.json")
    [[ "$out" == "set" ]] && pass "skill-shell: an absent file -> set" || fail "skill-shell: an absent file -> set (got '$out')"
    out=$(python3 -c "import json;print(json.load(open('$d/absent.json')))")
    [[ "$out" == "{'disableSkillShellExecution': True}" ]] \
        && pass "skill-shell: the created file holds only the key" || fail "skill-shell: the created file holds only the key (got '$out')"

    cp "$TEST_DIR/existing-settings.json" "$d/consumer.json"
    out=$("$s" status "$d/consumer.json")
    [[ "$out" == "unset" ]] && pass "skill-shell: status on a file without the key -> unset" || fail "skill-shell: status -> unset (got '$out')"
    out=$("$s" ensure "$d/consumer.json")
    [[ "$out" == "set" ]] && pass "skill-shell: an existing file -> set" || fail "skill-shell: an existing file -> set (got '$out')"
    local shape
    shape=$(python3 - "$TEST_DIR/existing-settings.json" "$d/consumer.json" 2>&1 <<'PY'
import json, sys
old = json.load(open(sys.argv[1]))
new = json.load(open(sys.argv[2]))
assert new.pop("disableSkillShellExecution") is True
assert new == old, "another key changed"
assert list(new) == list(old), "key order changed"
print("ok")
PY
    ) || true
    [[ "$shape" == "ok" ]] && pass "skill-shell: every other key and its order is preserved" || fail "skill-shell: every other key and its order is preserved — $shape"

    cp "$d/consumer.json" "$d/consumer.after1.json"
    out=$("$s" ensure "$d/consumer.json")
    [[ "$out" == "already-set" ]] && pass "skill-shell: a second run -> already-set" || fail "skill-shell: a second run -> already-set (got '$out')"
    cmp -s "$d/consumer.after1.json" "$d/consumer.json" \
        && pass "skill-shell: a second run leaves the file byte-identical" || fail "skill-shell: a second run rewrote the file"

    printf '{"disableSkillShellExecution": false, "model": "example"}\n' > "$d/false.json"
    out=$("$s" ensure "$d/false.json")
    [[ "$out" == "set" ]] && pass "skill-shell: a false value -> set" || fail "skill-shell: a false value -> set (got '$out')"
    out=$(python3 -c "import json;d=json.load(open('$d/false.json'));print(d['disableSkillShellExecution'], d['model'])")
    [[ "$out" == "True example" ]] && pass "skill-shell: false becomes true and the other key survives" || fail "skill-shell: false becomes true (got '$out')"

    printf '{ this is not json\n' > "$d/bad.json"
    cp "$d/bad.json" "$d/bad.orig"
    if out=$("$s" ensure "$d/bad.json"); then rc=0; else rc=$?; fi
    [[ "$rc" -eq 3 && "$out" == "refused-unparseable" ]] \
        && pass "skill-shell: an unparseable file -> refused-unparseable, exit 3" || fail "skill-shell: unparseable -> refused-unparseable, exit 3 (got rc=$rc '$out')"
    cmp -s "$d/bad.orig" "$d/bad.json" \
        && pass "skill-shell: an unparseable file is left byte-identical" || fail "skill-shell: an unparseable file was rewritten"

    printf '[1, 2]\n' > "$d/array.json"
    if out=$("$s" status "$d/array.json"); then rc=0; else rc=$?; fi
    [[ "$rc" -eq 3 && "$out" == "refused-unparseable" ]] \
        && pass "skill-shell: a JSON array is not an object -> refused" || fail "skill-shell: a JSON array -> refused (got rc=$rc '$out')"

    if "$s" bogus "$d/x.json" >/dev/null 2>&1; then rc=0; else rc=$?; fi
    [[ "$rc" -eq 2 ]] && pass "skill-shell: an unknown mode exits 2" || fail "skill-shell: an unknown mode exits 2 (got $rc)"

    # This repo's own settings carry the key (the sync excludes its own repo).
    out=$("$s" status "$REPO_ROOT/.claude/settings.json")
    [[ "$out" == "already-set" ]] && pass "skill-shell: this repo's .claude/settings.json carries the key" || fail "skill-shell: this repo's .claude/settings.json is '$out'"

    # The sync wires the helper in.
    assert_contains "$REPO_ROOT/scripts/sync.sh" 'SKILL_SHELL_SCRIPT" ensure' "skill-shell: sync.sh calls the helper"
}

test_register_bootstrap_hook() {
    echo ""
    echo "=== Test: register-bootstrap-hook.sh (append, never overwrite) ==="

    local r="$REPO_ROOT/scripts/register-bootstrap-hook.sh"
    local d="$TEST_DIR/register-hook"
    mkdir -p "$d"
    local out rc

    # ── The regression both live consumers depend on: an existing
    #    setup-hooks.sh SessionStart entry must survive verbatim.
    cp "$TEST_DIR/existing-settings.json" "$d/consumer.json"
    out=$("$r" "$d/consumer.json")
    [[ "$out" == "registered" ]] && pass "existing settings.json -> registered" || fail "existing settings.json -> registered (got '$out')"

    assert_contains "$d/consumer.json" "setup-hooks.sh" "append: pre-existing hook command survives"
    assert_contains "$d/consumer.json" "skills-bootstrap.sh" "append: bootstrap hook command added"
    assert_contains "$d/consumer.json" "symlinkDirectories" "append: unrelated top-level keys survive"

    # Structure, not substrings: two SEPARATE groups, ours last, and the
    # pre-existing group's matcher/timeout/command untouched.
    python3 - "$d/consumer.json" <<'PY' > "$d/shape.txt"
import json, sys
doc = json.load(open(sys.argv[1]))
g = doc["hooks"]["SessionStart"]
print("groups=%d" % len(g))
print("first_cmd=%s" % g[0]["hooks"][0]["command"])
print("first_timeout=%s" % g[0]["hooks"][0].get("timeout"))
print("first_matcher=%s" % g[0].get("matcher"))
print("last_cmd=%s" % g[-1]["hooks"][0]["command"])
print("last_timeout=%s" % g[-1]["hooks"][0].get("timeout"))
print("last_matcher=%s" % g[-1].get("matcher"))
PY
    assert_contains "$d/shape.txt" "groups=2" "append: a SEPARATE group was added (not merged into the existing one)"
    assert_contains "$d/shape.txt" "first_cmd=bash \"\$CLAUDE_PROJECT_DIR/scripts/setup-hooks.sh\"" "append: existing group's command unchanged"
    assert_contains "$d/shape.txt" "first_timeout=30" "append: existing group's timeout unchanged"
    assert_contains "$d/shape.txt" "first_matcher=startup|resume" "append: existing group's matcher unchanged"
    assert_contains "$d/shape.txt" "last_cmd=bash \"\$CLAUDE_PROJECT_DIR/.claude/hooks/skills-bootstrap.sh\"" "append: new group's command matches the live reference"
    assert_contains "$d/shape.txt" "last_timeout=90" "append: new group's timeout is 90"
    assert_contains "$d/shape.txt" "last_matcher=startup|resume|fork" "append: new group's matcher includes fork (#173)"

    # ── Idempotence: a second application must be a byte-for-byte no-op.
    cp "$d/consumer.json" "$d/consumer.after1.json"
    out=$("$r" "$d/consumer.json")
    [[ "$out" == "already-registered" ]] && pass "second application -> already-registered" || fail "second application -> already-registered (got '$out')"
    if cmp -s "$d/consumer.after1.json" "$d/consumer.json"; then
        pass "idempotent: file byte-identical after a second application"
    else
        fail "idempotent: file byte-identical after a second application"
    fi

    # ── Absent file: created with just our group.
    out=$("$r" "$d/fresh.json")
    [[ "$out" == "registered" ]] && pass "absent settings.json -> created" || fail "absent settings.json -> created (got '$out')"
    assert_contains "$d/fresh.json" "skills-bootstrap.sh" "absent settings.json: hook registered in the new file"
    out=$("$r" "$d/fresh.json")
    [[ "$out" == "already-registered" ]] && pass "created file is idempotent too" || fail "created file is idempotent too (got '$out')"

    # ── Migration (#173): a consumer the sync wired before `fork` existed.
    #    Our own groups' matchers are widened in place; the operator's
    #    startup|resume group is NOT; no group is added; a second run is a
    #    byte-for-byte no-op.
    cat > "$d/legacy.json" <<'JSON'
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
      },
      {
        "matcher": "startup|resume",
        "hooks": [
          {
            "type": "command",
            "command": "bash \"$CLAUDE_PROJECT_DIR/.claude/hooks/fleet-memory.sh\"",
            "timeout": 30
          }
        ]
      },
      {
        "matcher": "startup|resume",
        "hooks": [
          {
            "type": "command",
            "command": "bash \"$CLAUDE_PROJECT_DIR/.claude/hooks/skills-bootstrap.sh\"",
            "timeout": 90
          }
        ]
      }
    ]
  },
  "permissions": {
    "allow": [
      "Bash(npm test)"
    ]
  }
}
JSON
    cp "$d/legacy.json" "$d/legacy.orig"
    out=$("$r" "$d/legacy.json")
    [[ "$out" == "migrated" ]] && pass "migration: legacy skills-bootstrap group -> migrated" || fail "migration: legacy skills-bootstrap group -> migrated (got '$out')"
    out=$(BOOTSTRAP_HOOK_BASENAME="fleet-memory.sh" "$r" "$d/legacy.json")
    [[ "$out" == "migrated" ]] && pass "migration: legacy fleet-memory group -> migrated" || fail "migration: legacy fleet-memory group -> migrated (got '$out')"
    rc=0
    out=$(python3 - "$d/legacy.orig" "$d/legacy.json" 2>&1 <<'PY'
import json, sys
before = json.load(open(sys.argv[1]))
after = json.load(open(sys.argv[2]))
g = after["hooks"]["SessionStart"]
assert len(g) == 3, "group count changed: %d" % len(g)
got = [x["matcher"] for x in g]
assert got == ["startup|resume", "startup|resume|fork", "startup|resume|fork"], got
# Everything except our two matcher strings is untouched.
for i in (1, 2):
    g[i]["matcher"] = "startup|resume"
assert after == before, "something besides the two matchers changed"
print("OK")
PY
) || rc=$?
    if [[ $rc -eq 0 && "$out" == "OK" ]]; then
        pass "migration: only our two matchers widened; the operator's group, order and other keys untouched"
    else
        fail "migration: only our two matchers widened — $out"
    fi
    cp "$d/legacy.json" "$d/legacy.after1"
    out=$("$r" "$d/legacy.json")
    [[ "$out" == "already-registered" ]] && pass "migration: second run -> already-registered" || fail "migration: second run -> already-registered (got '$out')"
    out=$(BOOTSTRAP_HOOK_BASENAME="fleet-memory.sh" "$r" "$d/legacy.json")
    [[ "$out" == "already-registered" ]] && pass "migration: second fleet-memory run -> already-registered" || fail "migration: second fleet-memory run -> already-registered (got '$out')"
    if cmp -s "$d/legacy.after1" "$d/legacy.json"; then
        pass "migration: idempotent, file byte-identical after a second run"
    else
        fail "migration: idempotent, file byte-identical after a second run"
    fi
    out=$("$REPO_ROOT/scripts/bootstrap-status.sh" "$d/legacy.json")
    [[ "$out" == "registered" ]] && pass "migration: classifier reads registered afterwards, so the sync stops revisiting" || fail "migration: classifier reads registered afterwards (got '$out')"

    # Shapes the operator owns are never edited: a shared group and a
    # hand-tuned matcher both stay byte-identical.
    printf '%s\n' '{"hooks": {"SessionStart": [{"matcher": "startup|resume", "hooks": [{"type": "command", "command": "bash scripts/setup-hooks.sh"}, {"type": "command", "command": "bash .claude/hooks/skills-bootstrap.sh"}]}]}}' > "$d/shared.json"
    printf '%s\n' '{"hooks": {"SessionStart": [{"matcher": "startup", "hooks": [{"type": "command", "command": "bash .claude/hooks/skills-bootstrap.sh"}]}]}}' > "$d/custom.json"
    local f
    for f in shared custom; do
        cp "$d/$f.json" "$d/$f.orig"
        out=$("$r" "$d/$f.json")
        if [[ "$out" == "already-registered" ]] && cmp -s "$d/$f.json" "$d/$f.orig"; then
            pass "migration: $f group left byte-identical"
        else
            fail "migration: $f group left byte-identical (got '$out')"
        fi
    done

    # ── Unparseable: refuse, exit 3, write NOTHING.
    printf '{ not json\n' > "$d/broken.json"
    cp "$d/broken.json" "$d/broken.orig"
    rc=0
    out=$("$r" "$d/broken.json") || rc=$?
    [[ "$rc" -eq 3 ]] && pass "unparseable settings.json -> exit 3" || fail "unparseable settings.json -> exit 3 (got $rc)"
    if cmp -s "$d/broken.json" "$d/broken.orig"; then
        pass "unparseable settings.json left byte-identical (never rewritten)"
    else
        fail "unparseable settings.json left byte-identical (never rewritten)"
    fi

    # ── A `hooks` key of the wrong TYPE is configuration we do not
    #    understand; coercing it would destroy it.
    printf '{"hooks": "nope"}\n' > "$d/weird.json"
    cp "$d/weird.json" "$d/weird.orig"
    rc=0
    out=$("$r" "$d/weird.json") || rc=$?
    [[ "$rc" -eq 3 ]] && pass "wrong-typed hooks key -> exit 3" || fail "wrong-typed hooks key -> exit 3 (got $rc)"
    if cmp -s "$d/weird.json" "$d/weird.orig"; then
        pass "wrong-typed hooks key left byte-identical"
    else
        fail "wrong-typed hooks key left byte-identical"
    fi
}

# ── Test: unregister-hook.sh removes only the sync's own entries (ADR 0043) ─
test_unregister_hook() {
    echo ""
    echo "=== Test: unregister-hook.sh ==="
    local u="$REPO_ROOT/scripts/unregister-hook.sh" d="$TEST_DIR/unreg" out rc
    local fm='bash "$CLAUDE_PROJECT_DIR/.claude/hooks/fleet-memory.sh"'
    rm -rf "$d"; mkdir -p "$d"

    cat > "$d/mixed.json" <<'JSON'
{
  "hooks": {
    "SessionStart": [
      {"matcher": "startup", "hooks": [{"type": "command", "command": "bash scripts/own.sh"}]},
      {"matcher": "startup|resume|fork", "hooks": [{"type": "command", "command": "bash \"$CLAUDE_PROJECT_DIR/.claude/hooks/fleet-memory.sh\"", "timeout": 30}]},
      {"matcher": "startup", "hooks": [{"type": "command", "command": "bash scripts/a.sh"}, {"type": "command", "command": "bash \"$CLAUDE_PROJECT_DIR/.claude/hooks/fleet-memory.sh\""}]},
      {"matcher": "startup", "hooks": [{"type": "command", "command": "bash .claude/hooks/fleet-memory.sh"}]}
    ],
    "Stop": [{"hooks": [{"type": "command", "command": "bash \"$CLAUDE_PROJECT_DIR/.claude/hooks/fleet-memory.sh\""}]}]
  },
  "permissions": {"allow": ["Bash(ls)"]}
}
JSON
    out=$(BOOTSTRAP_HOOK_COMMAND="$fm" "$u" status "$d/mixed.json")
    [[ "$out" == "present" ]] && pass "unregister: status reports a present entry" || fail "unregister: status reports a present entry (got '$out')"
    cp "$d/mixed.json" "$d/mixed.before"
    out=$(BOOTSTRAP_HOOK_COMMAND="$fm" "$u" status "$d/mixed.json")
    cmp -s "$d/mixed.json" "$d/mixed.before" && pass "unregister: status never writes" || fail "unregister: status never writes"

    out=$(BOOTSTRAP_HOOK_COMMAND="$fm" "$u" remove "$d/mixed.json")
    [[ "$out" == "removed" ]] && pass "unregister: remove reports removed" || fail "unregister: remove reports removed (got '$out')"
    local shape
    shape=$(python3 - "$d/mixed.before" "$d/mixed.json" <<'PY'
import json, sys
before = json.load(open(sys.argv[1])); after = json.load(open(sys.argv[2]))
ss = after["hooks"]["SessionStart"]
cmds = [[h["command"] for h in g["hooks"]] for g in ss]
assert cmds == [["bash scripts/own.sh"], ["bash scripts/a.sh"], ["bash .claude/hooks/fleet-memory.sh"]], cmds
assert after["hooks"]["Stop"] == before["hooks"]["Stop"], "a same-string entry under another event was touched"
assert after["permissions"] == before["permissions"]
assert ss[0] == before["hooks"]["SessionStart"][0]
print("OK")
PY
) || shape="$shape"
    [[ "$shape" == "OK" ]] && pass "unregister: only the exact SessionStart entries went; foreign, hand-spelled and other-event entries stayed" \
        || fail "unregister: only the exact SessionStart entries went — $shape"
    out=$(BOOTSTRAP_HOOK_COMMAND="$fm" "$u" remove "$d/mixed.json")
    [[ "$out" == "none" ]] && pass "unregister: a second remove finds nothing" || fail "unregister: a second remove finds nothing (got '$out')"

    # Emptied structure goes; everything else stays.
    printf '%s\n' '{"hooks": {"SessionStart": [{"hooks": [{"type": "command", "command": "bash \"$CLAUDE_PROJECT_DIR/.claude/hooks/fleet-memory.sh\""}]}]}, "disableSkillShellExecution": true}' > "$d/only.json"
    out=$(BOOTSTRAP_HOOK_COMMAND="$fm" "$u" remove "$d/only.json")
    if [[ "$out" == "removed" && "$(python3 -c 'import json;print(json.load(open("'"$d"'/only.json")))')" == "{'disableSkillShellExecution': True}" ]]; then
        pass "unregister: an emptied group, event and hooks object are dropped, other keys kept"
    else
        fail "unregister: an emptied group, event and hooks object are dropped (got '$out')"
    fi

    # Refusals write nothing.
    printf '{ not json\n' > "$d/broken.json"; cp "$d/broken.json" "$d/broken.orig"
    out=$(BOOTSTRAP_HOOK_COMMAND="$fm" "$u" remove "$d/broken.json")
    if [[ "$out" == "unparseable" ]] && cmp -s "$d/broken.json" "$d/broken.orig"; then
        pass "unregister: an unparseable file is reported and left byte-identical"
    else
        fail "unregister: an unparseable file is reported and left byte-identical (got '$out')"
    fi
    printf '[1, 2]\n' > "$d/array.json"; cp "$d/array.json" "$d/array.orig"
    out=$(BOOTSTRAP_HOOK_COMMAND="$fm" "$u" remove "$d/array.json")
    if [[ "$out" == "unparseable" ]] && cmp -s "$d/array.json" "$d/array.orig"; then
        pass "unregister: a non-object document is left byte-identical"
    else
        fail "unregister: a non-object document is left byte-identical (got '$out')"
    fi
    printf '{"hooks": {"SessionStart": "nope"}}\n' > "$d/weird.json"; cp "$d/weird.json" "$d/weird.orig"
    out=$(BOOTSTRAP_HOOK_COMMAND="$fm" "$u" remove "$d/weird.json")
    if [[ "$out" == "none" ]] && cmp -s "$d/weird.json" "$d/weird.orig"; then
        pass "unregister: a wrong-typed event is not coerced or rewritten"
    else
        fail "unregister: a wrong-typed event is not coerced or rewritten (got '$out')"
    fi
    out=$(BOOTSTRAP_HOOK_COMMAND="$fm" "$u" remove "$d/absent.json")
    [[ "$out" == "missing" && ! -e "$d/absent.json" ]] && pass "unregister: an absent file stays absent" || fail "unregister: an absent file stays absent (got '$out')"
    rc=0; "$u" status "$d/mixed.json" >/dev/null 2>&1 || rc=$?
    [[ "$rc" -eq 2 ]] && pass "unregister: no command string is a usage error" || fail "unregister: no command string is a usage error (rc=$rc)"
}

# ── Test: sync.sh retires the owner-only guidance files (ADR 0043) ──────────
test_sync_retire_owner_guidance() {
    echo ""
    echo "=== Test: sync.sh removes the owner-only guidance and exactly its own registrations ==="
    local repos_yml="$TEST_DIR/repos-retire.yml" dry="$TEST_DIR/sync-retire-dry.txt" out="$TEST_DIR/sync-retire.txt" rc=0
    printf 'exclude: []\n' > "$repos_yml"

    # A dry run reports every removal and writes nothing.
    local heads_before heads_after
    heads_before=$(for n in repo-retire repo-only repo-unparse repo-clean; do git -C "$TEST_DIR/bare/retireorg_$n" rev-parse main; done)
    GITHUB_REPOSITORY_OWNER=retireorg MOCK_BARE_DIR="$TEST_DIR/bare" REPOS_YML="$repos_yml" \
        PATH="$TEST_DIR/bin:$PATH" "$REPO_ROOT/scripts/sync.sh" --dry-run > "$dry" 2>&1 || rc=$?
    heads_after=$(for n in repo-retire repo-only repo-unparse repo-clean; do git -C "$TEST_DIR/bare/retireorg_$n" rev-parse main; done)
    [[ "$heads_before" == "$heads_after" ]] && pass "retire: a dry run moves no ref" || fail "retire: a dry run moves no ref"
    assert_contains "$dry" "[DRY RUN] Would remove .claude/hooks/fleet-guidance.md" "retire dry-run: names the payload removal"
    assert_contains "$dry" "[DRY RUN] Would remove .claude/hooks/fleet-memory.sh" "retire dry-run: names the hook removal"
    assert_contains "$dry" "[DRY RUN] Would remove .claude/hooks/guidance-load-record.sh" "retire dry-run: names the Stop hook removal"
    assert_contains "$dry" "[DRY RUN] Would remove the SessionStart entry the sync registered for" "retire dry-run: names the SessionStart registration removal"
    assert_contains "$dry" "[DRY RUN] Would remove the Stop entry the sync registered for" "retire dry-run: names the Stop registration removal"
    assert_not_contains "$dry" "Would add .claude/hooks/fleet-memory.sh" "retire dry-run: nothing is delivered any more"

    rc=0
    GITHUB_REPOSITORY_OWNER=retireorg MOCK_BARE_DIR="$TEST_DIR/bare" REPOS_YML="$repos_yml" \
        PATH="$TEST_DIR/bin:$PATH" "$REPO_ROOT/scripts/sync.sh" > "$out" 2>&1 || rc=$?
    [[ "$rc" -eq 0 ]] && pass "retire: the run succeeds" || fail "retire: the run succeeds (rc=$rc)"
    assert_contains "$out" "0 failed" "retire: no repo failures"

    local v="$TEST_DIR/verify-retire" n
    rm -rf "$v"; mkdir -p "$v"
    for n in repo-retire repo-only repo-unparse repo-clean; do
        git clone "$TEST_DIR/bare/retireorg_$n" "$v/$n" >/dev/null 2>&1 || fail "retire: could not clone $n"
    done

    # The three files are gone, in every repo whose settings.json it could read.
    local f
    for n in repo-retire repo-only; do
        for f in fleet-guidance.md fleet-memory.sh guidance-load-record.sh; do
            if [[ -e "$v/$n/.claude/hooks/$f" ]]; then
                fail "retire: $n: .claude/hooks/$f is removed"
            else
                pass "retire: $n: .claude/hooks/$f is removed"
            fi
        done
        if cmp -s "$v/$n/.github/fleet-contributor-rules.md" "$REPO_ROOT/.github/fleet-contributor-rules.md"; then
            pass "retire: $n: the contributor rules are delivered in the same run"
        else
            fail "retire: $n: the contributor rules are delivered in the same run"
        fi
        assert_not_contains "$v/$n/AGENTS.md" "$(grep -m1 '^## ' "$REPO_ROOT/agents-md/base.md")" "retire: $n: AGENTS.md carries the stub, not the guidance"
    done
    if git -C "$v/repo-retire" log -1 --format=%B | grep -qF "owner-only guidance"; then
        pass "retire: the commit message says what was removed and why"
    else
        fail "retire: the commit message says what was removed and why"
    fi

    # Only the sync's own registrations went; a foreign entry in the same
    # event, a shared group's other hook, a hand-spelled entry, a same-string
    # entry under another event, and every other key all survive.
    local shape
    shape=$(python3 - "$v/repo-retire/.claude/settings.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
fm = 'bash "$CLAUDE_PROJECT_DIR/.claude/hooks/fleet-memory.sh"'
ss = [[h["command"] for h in g["hooks"]] for g in d["hooks"]["SessionStart"]]
assert ss == [["bash scripts/own-start.sh"], ["bash scripts/shared-a.sh"], ["bash .claude/hooks/fleet-memory.sh"]], ss
st = [[h["command"] for h in g["hooks"]] for g in d["hooks"]["Stop"]]
assert st == [["bash scripts/own-stop.sh"]], st
assert d["hooks"]["PreToolUse"] == [{"matcher": "Bash", "hooks": [{"type": "command", "command": fm}]}], d["hooks"]["PreToolUse"]
assert d["permissions"] == {"allow": ["Bash(ls)"]}
assert d["disableSkillShellExecution"] is True
assert d["hooks"]["SessionStart"][0]["hooks"][0]["timeout"] == 10
print("OK")
PY
) || true
    [[ "$shape" == "OK" ]] && pass "retire: only the sync's own entries were removed; foreign and look-alike entries survive" \
        || fail "retire: only the sync's own entries were removed — $shape"

    # When nothing foreign is left, the emptied structure goes with it.
    shape=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])))' "$v/repo-only/.claude/settings.json")
    [[ "$shape" == "{'disableSkillShellExecution': True}" ]] && pass "retire: an emptied hooks object is dropped, other keys kept" \
        || fail "retire: an emptied hooks object is dropped, other keys kept — got $shape"

    # An unparseable settings.json is never touched, and nothing is removed
    # beside it (a registered hook with its file gone would fail every session).
    if [[ "$(cat "$v/repo-unparse/.claude/settings.json")" == '{ "hooks": { not json' ]]; then
        pass "retire: an unparseable settings.json is byte-identical"
    else
        fail "retire: an unparseable settings.json is byte-identical"
    fi
    for f in fleet-guidance.md fleet-memory.sh guidance-load-record.sh; do
        [[ -f "$v/repo-unparse/.claude/hooks/$f" ]] && pass "retire: repo-unparse keeps .claude/hooks/$f untouched" \
            || fail "retire: repo-unparse keeps .claude/hooks/$f untouched"
    done
    assert_contains "$out" "retireorg/repo-unparse" "retire: the unparseable repo was processed"
    assert_contains "$out" "is not parseable JSON — refusing to edit it" "retire: the refusal is logged"

    # A repo that never had the files is unchanged: its ref did not move.
    if [[ "$(git -C "$v/repo-clean" rev-parse HEAD)" == "$(sed -n 4p <<<"$heads_before")" ]]; then
        pass "retire: a consumer without the files is unchanged (no commit)"
    else
        fail "retire: a consumer without the files is unchanged (no commit)"
    fi
    assert_contains "$out" "=== retireorg/repo-clean ===" "retire: the clean repo was visited"

    # Idempotent: a second run has nothing left to do anywhere.
    out="$TEST_DIR/sync-retire-2.txt"; rc=0
    GITHUB_REPOSITORY_OWNER=retireorg MOCK_BARE_DIR="$TEST_DIR/bare" REPOS_YML="$repos_yml" \
        PATH="$TEST_DIR/bin:$PATH" "$REPO_ROOT/scripts/sync.sh" > "$out" 2>&1 || rc=$?
    assert_contains "$out" "0 synced, 4 skipped, 0 failed" "retire: a second run is a no-op in every repo"
}

# ── Test: sync.sh guards the contributor-rules destination (ADR 0043) ──────
test_sync_contributor_guards() {
    echo ""
    echo "=== Test: sync.sh contributor rules (drift refresh, symlink and foreign-file refusal, missing source) ==="
    local out="$TEST_DIR/sync-cguard.txt" rc=0
    printf 'exclude: []\n' > "$TEST_DIR/repos-cguard.yml"
    GITHUB_REPOSITORY_OWNER=cguardorg \
    MOCK_BARE_DIR="$TEST_DIR/bare" \
    REPOS_YML="$TEST_DIR/repos-cguard.yml" \
    PATH="$TEST_DIR/bin:$PATH" \
    "$REPO_ROOT/scripts/sync.sh" > "$out" 2>&1 || rc=$?

    local v="$TEST_DIR/verify-cguard"
    rm -rf "$v"; mkdir -p "$v"
    local name
    for name in repo-drifted repo-foreign repo-symlink; do
        git clone "$TEST_DIR/bare/cguardorg_$name" "$v/$name" >/dev/null 2>&1 || fail "cguard: could not clone $name"
    done

    if cmp -s "$v/repo-drifted/.github/fleet-contributor-rules.md" "$REPO_ROOT/.github/fleet-contributor-rules.md"; then
        pass "cguard: a drifted managed file is refreshed byte for byte"
    else
        fail "cguard: a drifted managed file is refreshed byte for byte"
    fi
    if git -C "$v/repo-drifted" log -1 --format=%B | grep -qF "contributor rules"; then
        pass "cguard: the refresh commit message mentions the contributor rules"
    else
        fail "cguard: the refresh commit message mentions the contributor rules"
    fi

    if [[ "$(cat "$v/repo-foreign/.github/fleet-contributor-rules.md")" == "my own contributor notes" ]]; then
        pass "cguard: a file without the managed header is left alone"
    else
        fail "cguard: a file without the managed header is left alone"
    fi
    assert_contains "$out" "cguardorg/repo-foreign: .github/fleet-contributor-rules.md exists but does not carry the managed header" "cguard: the foreign-file refusal names the repo"

    if [[ -L "$v/repo-symlink/.github/fleet-contributor-rules.md" && "$(cat "$v/repo-symlink/README.md")" == "# repo-symlink" ]]; then
        pass "cguard: a symlink at the destination is not written through"
    else
        fail "cguard: a symlink at the destination is not written through"
    fi
    assert_contains "$out" "cguardorg/repo-symlink: .github/fleet-contributor-rules.md (or .github) is a symlink" "cguard: the symlink refusal names the repo"
    assert_contains "$out" "synced, 0 skipped, 2 failed ===" "cguard: both refusals count as failed repos, the drifted one still synced"
    [[ "$rc" -ne 0 ]] && pass "cguard: a run with refused repos exits nonzero" || fail "cguard: a run with refused repos exits nonzero (got $rc)"

    # A missing or empty source stops the run before any repo is touched.
    local tree="$TEST_DIR/cguard-tree" src_rc=0
    rm -rf "$tree"; mkdir -p "$tree/.github"
    cp -r "$REPO_ROOT/scripts" "$tree/scripts"
    : > "$tree/.github/fleet-contributor-rules.md"
    GITHUB_REPOSITORY_OWNER=cguardorg \
    MOCK_BARE_DIR="$TEST_DIR/bare" \
    REPOS_YML="$TEST_DIR/repos-cguard.yml" \
    PATH="$TEST_DIR/bin:$PATH" \
    "$tree/scripts/sync.sh" > "$TEST_DIR/sync-cguard-nosrc.txt" 2>&1 || src_rc=$?
    if [[ "$src_rc" -ne 0 ]]; then
        pass "cguard: an empty contributor-rules source fails the run (rc=$src_rc)"
    else
        fail "cguard: an empty contributor-rules source fails the run"
    fi
    assert_contains "$TEST_DIR/sync-cguard-nosrc.txt" "is missing or empty" "cguard: the missing-source failure says why"
    assert_not_contains "$TEST_DIR/sync-cguard-nosrc.txt" "=== cguardorg/" "cguard: no repo was processed after the source check failed"
}
