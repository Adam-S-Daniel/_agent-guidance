# shellcheck shell=bash
# The codex group's tests, sourced by test/run-tests.sh, which owns the
# fixtures, helpers and globals they use. Split out of run-tests.sh by
# scripts/split-run-tests.py (#757 H9); the group's run order is its
# GROUP_codex array in run-tests.sh.

# ── fleet-memory.sh ────────────────────────────────────────────────────────
#
# The hook that replaced the per-repo managed block with a single user-memory
# copy. What these guard is not "does it write a file" but the three ways a
# delivery like this goes wrong quietly:
#
#   * it CLOBBERS a developer's own ~/.claude/CLAUDE.md (their file, not ours);
#   * it GROWS the file a little on every session until someone notices;
#   * it FAILS SILENTLY, leaving a session with no fleet guidance and nothing
#     on screen to say so — the one outcome the stub-plus-verdict design exists
#     to prevent.
#
# Every failure path is asserted to exit 0 AND to print a DEGRADED line: a hook
# that breaks the session is worse than one that degrades, and a degradation
# nobody can see is worse than either.
test_fleet_memory_hook() {
    echo ""
    echo "TEST: fleet-memory.sh (user-memory delivery)"

    local hook="$REPO_ROOT/.claude/hooks/fleet-memory.sh"
    local d="$TEST_DIR/fleetmem"
    mkdir -p "$d/cfg"
    # This lane is about the CLAUDE destination alone, and pinning CODEX_HOME
    # at a path that does not exist is what keeps it that way on a developer
    # machine that DOES have ~/.codex. Without it every assertion below would
    # be reading a two-destination verdict, and — far worse — the run would
    # write this fixture's payload into that developer's real global Codex
    # instructions. `local -x` exports for the duration of this function only;
    # test_fleet_memory_codex sets its own.
    local -x CODEX_HOME="$d/no-codex-in-this-lane"
    local payload="$d/payload.md"
    printf '# Fleet guidance\n\nThe canary is TEAL-HERON-31.\n' > "$payload"

    # CLAUDE_CONFIG_DIR is the hook's own seam for this; overriding HOME would
    # also move git's config and make the failure modes ambiguous.
    run_hook() { CLAUDE_CONFIG_DIR="$d/cfg" FLEET_GUIDANCE_PAYLOAD="$payload" bash "$hook" 2>&1; }

    local dest="$d/cfg/CLAUDE.md"
    local out

    # 1. Fresh install.
    rm -f "$dest"
    out="$(run_hook)"; local rc=$?
    printf '%s' "$out" > "$d/out1"
    [[ $rc -eq 0 ]] && pass "fleet-memory: fresh run exits 0" || fail "fleet-memory: fresh run exit $rc"
    assert_contains "$d/out1" "fleet-guidance: installed" "fleet-memory: fresh run reports installed"
    assert_contains "$dest" "TEAL-HERON-31" "fleet-memory: payload reaches user memory"

    # The file must not OPEN with a blank line: the first draft did exactly
    # that whenever the destination existed but stripped to nothing, and a
    # cosmetic wart at the top of the user's global memory is the kind of thing
    # that gets "fixed" by deleting the whole file.
    if [[ -s "$dest" ]] && [[ -n "$(head -1 "$dest")" ]]; then
        pass "fleet-memory: no leading blank line"
    else
        fail "fleet-memory: file starts with a blank line"
    fi

    # 2. Idempotence — byte-identical, and SAYS so rather than rewriting.
    local before_sum; before_sum="$(sha256sum "$dest" | cut -d' ' -f1)"
    out="$(run_hook)"; printf '%s' "$out" > "$d/out2"
    assert_contains "$d/out2" "fleet-guidance: current" "fleet-memory: second run reports current"
    local after_sum; after_sum="$(sha256sum "$dest" | cut -d' ' -f1)"
    [[ "$before_sum" == "$after_sum" ]] && pass "fleet-memory: idempotent (bytes unchanged)" \
        || fail "fleet-memory: second run changed the file"

    # 3. A developer's own content survives, and survives REPEATEDLY.
    printf 'MY OWN NOTE — must survive.\n' > "$dest"
    run_hook >/dev/null
    assert_contains "$dest" "MY OWN NOTE" "fleet-memory: foreign content preserved"
    assert_contains "$dest" "TEAL-HERON-31" "fleet-memory: block added alongside foreign content"

    # 4. No unbounded growth, and no duplicate blocks. Five runs, because the
    #    growth bug this guards added ONE line per run — a single re-run would
    #    have looked clean.
    local size_a; size_a="$(wc -c < "$dest")"
    local i; for i in 1 2 3 4 5; do run_hook >/dev/null; done
    local size_b; size_b="$(wc -c < "$dest")"
    [[ "$size_a" -eq "$size_b" ]] && pass "fleet-memory: file does not grow across runs" \
        || fail "fleet-memory: file grew ${size_a} -> ${size_b} over five runs"
    local nbegin nend
    nbegin="$(grep -c 'BEGIN FLEET GUIDANCE' "$dest" || true)"
    nend="$(grep -c 'END FLEET GUIDANCE' "$dest" || true)"
    [[ "$nbegin" -eq 1 && "$nend" -eq 1 ]] && pass "fleet-memory: exactly one managed block" \
        || fail "fleet-memory: found $nbegin BEGIN / $nend END markers"

    # 5. A changed payload REPLACES the old block rather than stacking on it.
    printf '# Fleet guidance\n\nThe canary is AMBER-LYNX-92.\n' > "$payload"
    run_hook >/dev/null
    assert_contains "$dest" "AMBER-LYNX-92" "fleet-memory: new payload installed"
    assert_not_contains "$dest" "TEAL-HERON-31" "fleet-memory: superseded payload removed"
    assert_contains "$dest" "MY OWN NOTE" "fleet-memory: foreign content still preserved after replace"

    # 6. A file whose ONLY content was the block collapses cleanly.
    rm -f "$dest"; run_hook >/dev/null; run_hook >/dev/null
    local only_size; only_size="$(wc -c < "$dest")"
    run_hook >/dev/null
    [[ "$only_size" -eq "$(wc -c < "$dest")" ]] && pass "fleet-memory: block-only file is stable" \
        || fail "fleet-memory: block-only file grows"

    # A realistic pre-existing personal file — the laptop case. On a durable
    # machine ~/.claude/CLAUDE.md is the DEVELOPER'S, and this hook is a guest
    # in it: their content must survive, and must stay ABOVE the appended
    # block so the file still opens with what they wrote.
    rm -f "$dest"
    printf '# My personal global instructions\n\nPrefer pnpm over npm on this machine.\n' > "$dest"
    run_hook >/dev/null
    assert_contains "$dest" "Prefer pnpm over npm" "fleet-memory: personal user memory preserved"
    if [[ "$(head -1 "$dest")" == "# My personal global instructions" ]]; then
        pass "fleet-memory: personal content stays at the top of the file"
    else
        fail "fleet-memory: personal content is no longer first — got '$(head -1 "$dest")'"
    fi
    run_hook >/dev/null
    if [[ "$(grep -c 'Prefer pnpm over npm' "$dest")" -eq 1 ]]; then
        pass "fleet-memory: personal content not duplicated on re-run"
    else
        fail "fleet-memory: personal content duplicated on re-run"
    fi

    # A destination that is not a regular file must be refused outright. The
    # hook replaces this path, so anything it cannot safely replace stops it.
    rm -f "$dest"; mkdir -p "$dest"
    out="$(run_hook)"; rc=$?
    printf '%s' "$out" > "$d/out_dir"
    rmdir "$dest" 2>/dev/null || rm -rf "$dest"
    [[ $rc -eq 0 ]] && pass "fleet-memory: irregular dest still exits 0" || fail "fleet-memory: irregular dest exit $rc"
    assert_contains "$d/out_dir" "not a regular file" "fleet-memory: irregular dest refused by name"

    # 7-9. Every failure path: exit 0, and a DEGRADED line that a human reading
    #      the session start can actually see.
    out="$(CLAUDE_CONFIG_DIR="$d/cfg" FLEET_GUIDANCE_PAYLOAD="$d/nope.md" bash "$hook" 2>&1)"; rc=$?
    printf '%s' "$out" > "$d/out_missing"
    [[ $rc -eq 0 ]] && pass "fleet-memory: missing payload still exits 0" || fail "fleet-memory: missing payload exit $rc"
    assert_contains "$d/out_missing" "DEGRADED" "fleet-memory: missing payload announces DEGRADED"
    assert_contains "$d/out_missing" "stub" "fleet-memory: DEGRADED line points at the repo stub"

    : > "$d/empty.md"
    out="$(CLAUDE_CONFIG_DIR="$d/cfg" FLEET_GUIDANCE_PAYLOAD="$d/empty.md" bash "$hook" 2>&1)"; rc=$?
    printf '%s' "$out" > "$d/out_empty"
    [[ $rc -eq 0 ]] && pass "fleet-memory: empty payload still exits 0" || fail "fleet-memory: empty payload exit $rc"
    assert_contains "$d/out_empty" "DEGRADED" "fleet-memory: empty payload announces DEGRADED"

    # A destination that genuinely cannot be written. Skipped as root, which
    # can write anywhere — and skipping LOUDLY, because a silently-skipped
    # permission test is exactly the kind of coverage people believe they have
    # and do not.
    #
    # TWO scenarios, because the OBVIOUS one does not establish what it looks
    # like it establishes. `chmod 500` on the DIRECTORY plus an existing
    # `CLAUDE.md` inside it does NOT make that file unwritable: directory write
    # permission governs creating and unlinking entries, not writing THROUGH an
    # existing one, so `cp` succeeds and the hook correctly reports `installed`.
    # That version of this test failed in CI while passing (by skipping) as
    # root — the assertion was about a condition the setup never created.
    if [[ "$(id -u)" -ne 0 ]]; then
        # (1) The destination DIRECTORY cannot be created at all. Unambiguous:
        #     no reliance on cp semantics or on what the file already holds.
        mkdir -p "$d/parent"; chmod 500 "$d/parent"
        out="$(CLAUDE_CONFIG_DIR="$d/parent/nested" FLEET_GUIDANCE_PAYLOAD="$payload" bash "$hook" 2>&1)"; rc=$?
        printf '%s' "$out" > "$d/out_nodir"
        chmod 700 "$d/parent"
        [[ $rc -eq 0 ]] && pass "fleet-memory: uncreatable config dir still exits 0" || fail "fleet-memory: uncreatable config dir exit $rc"
        assert_contains "$d/out_nodir" "DEGRADED" "fleet-memory: uncreatable config dir announces DEGRADED"

        # (2) The write itself fails: a read-only FILE whose content DIFFERS
        #     from what would be written. The differing content is load-bearing
        #     — identical content short-circuits on `cmp` and reports `current`
        #     without ever attempting the write, so the failure path would not
        #     be reached and the assertion would be vacuous.
        mkdir -p "$d/ro"
        printf 'STALE CONTENT THAT MUST BE REPLACED\n' > "$d/ro/CLAUDE.md"
        chmod 400 "$d/ro/CLAUDE.md"; chmod 500 "$d/ro"
        out="$(CLAUDE_CONFIG_DIR="$d/ro" FLEET_GUIDANCE_PAYLOAD="$payload" bash "$hook" 2>&1)"; rc=$?
        printf '%s' "$out" > "$d/out_ro"
        chmod 700 "$d/ro"; chmod 600 "$d/ro/CLAUDE.md"
        [[ $rc -eq 0 ]] && pass "fleet-memory: unwritable dest file still exits 0" || fail "fleet-memory: unwritable dest file exit $rc"
        assert_contains "$d/out_ro" "DEGRADED" "fleet-memory: unwritable dest file announces DEGRADED"

        # (3) WRITABLE but NOT READABLE — the data-loss shape. An earlier draft
        #     fell back to an empty strip result here, appended the block to
        #     that emptiness and copied it over the top: a personal CLAUDE.md
        #     destroyed, with `installed` printed. The content surviving is the
        #     assertion that matters; the DEGRADED line is how anyone finds out.
        mkdir -p "$d/nr"
        printf 'PERSONAL CONTENT THAT MUST SURVIVE\n' > "$d/nr/CLAUDE.md"
        chmod 200 "$d/nr/CLAUDE.md"
        out="$(CLAUDE_CONFIG_DIR="$d/nr" FLEET_GUIDANCE_PAYLOAD="$payload" bash "$hook" 2>&1)"; rc=$?
        printf '%s' "$out" > "$d/out_nr"
        chmod 600 "$d/nr/CLAUDE.md"
        [[ $rc -eq 0 ]] && pass "fleet-memory: unreadable dest still exits 0" || fail "fleet-memory: unreadable dest exit $rc"
        assert_contains "$d/out_nr" "DEGRADED" "fleet-memory: unreadable dest announces DEGRADED"
        assert_contains "$d/nr/CLAUDE.md" "PERSONAL CONTENT THAT MUST SURVIVE" "fleet-memory: unreadable dest is NOT overwritten"
    else
        echo "  SKIP: fleet-memory unwritable-dest cases (running as root; root bypasses both)"
    fi

    # FLEET_GUIDANCE_SKIP — the machine owner's opt-out. What makes it real is
    # that it REMOVES a block an earlier session installed, not just that it
    # declines to write one: user memory is global on a durable machine, so a
    # skip that left the block in place would still load the guidance into
    # every unrelated project. An opt-out that does not opt you out is worse
    # than none, because it looks like it worked.
    rm -f "$dest"
    printf '# My personal global instructions\n\nPrefer pnpm on this machine.\n' > "$dest"
    run_hook >/dev/null                      # install first, so there is something to remove
    out="$(CLAUDE_CONFIG_DIR="$d/cfg" FLEET_GUIDANCE_PAYLOAD="$payload" FLEET_GUIDANCE_SKIP=1 bash "$hook" 2>&1)"; rc=$?
    printf '%s' "$out" > "$d/out_skip"
    [[ $rc -eq 0 ]] && pass "fleet-memory: skip exits 0" || fail "fleet-memory: skip exit $rc"
    assert_contains "$d/out_skip" "skipped" "fleet-memory: skip announces itself"
    assert_not_contains "$dest" "BEGIN FLEET GUIDANCE" "fleet-memory: skip REMOVES an installed block"
    assert_contains "$dest" "Prefer pnpm on this machine" "fleet-memory: skip preserves the developer's own content"

    # Idempotent, and says so differently when there was nothing to remove.
    out="$(CLAUDE_CONFIG_DIR="$d/cfg" FLEET_GUIDANCE_PAYLOAD="$payload" FLEET_GUIDANCE_SKIP=1 bash "$hook" 2>&1)"
    printf '%s' "$out" > "$d/out_skip2"
    assert_contains "$d/out_skip2" "no managed block present" "fleet-memory: repeat skip reports nothing to remove"
    assert_contains "$dest" "Prefer pnpm on this machine" "fleet-memory: repeat skip still preserves own content"

    # A flag whose DISABLED spelling enables it is the trap this guards. Each
    # of these must install normally, not skip.
    local off
    for off in 0 false no off; do
        rm -f "$dest"
        out="$(CLAUDE_CONFIG_DIR="$d/cfg" FLEET_GUIDANCE_PAYLOAD="$payload" FLEET_GUIDANCE_SKIP="$off" bash "$hook" 2>&1)"
        printf '%s' "$out" > "$d/out_off"
        assert_not_contains "$d/out_off" "skipped" "fleet-memory: FLEET_GUIDANCE_SKIP=$off does NOT skip"
    done

    # Skipping with no user memory file at all must not create one.
    rm -f "$dest"
    out="$(CLAUDE_CONFIG_DIR="$d/cfg" FLEET_GUIDANCE_PAYLOAD="$payload" FLEET_GUIDANCE_SKIP=1 bash "$hook" 2>&1)"
    printf '%s' "$out" > "$d/out_skip3"
    assert_contains "$d/out_skip3" "skipped" "fleet-memory: skip with no file announces itself"
    if [[ -e "$dest" ]]; then
        fail "fleet-memory: skip does not create a user memory file"
    else
        pass "fleet-memory: skip does not create a user memory file"
    fi

    # A skip must not need the payload — the whole point is not delivering it.
    out="$(CLAUDE_CONFIG_DIR="$d/cfg" FLEET_GUIDANCE_PAYLOAD="$d/nope.md" FLEET_GUIDANCE_SKIP=1 bash "$hook" 2>&1)"; rc=$?
    printf '%s' "$out" > "$d/out_skip_nopayload"
    [[ $rc -eq 0 ]] && pass "fleet-memory: skip without a payload exits 0" || fail "fleet-memory: skip without a payload exit $rc"
    assert_contains "$d/out_skip_nopayload" "skipped" "fleet-memory: skip wins over a missing payload"
    assert_not_contains "$d/out_skip_nopayload" "DEGRADED" "fleet-memory: a deliberate skip is not reported as DEGRADED"

    # 10. The verdict names WHICH guidance landed, so two machines disagreeing
    #     is a comparable observation rather than a hunch.
    rm -f "$dest"
    printf '# Fleet guidance\n\nThe canary is AMBER-LYNX-92.\n' > "$payload"
    out="$(run_hook)"; printf '%s' "$out" > "$d/out_v"
    if grep -qE 'v[0-9a-f]{8}' "$d/out_v"; then pass "fleet-memory: verdict carries a version id"
    else fail "fleet-memory: verdict has no version id"; fi
    assert_contains "$dest" "fleet-guidance-version:" "fleet-memory: installed block records its version"
}

# ── Codex's project-doc budget ─────────────────────────────────────────────
#
# Codex (codex-cli 0.154.0, measured 2026-09-14) reads the AGENTS.md chain from
# the project root down to cwd under a RUNNING byte budget,
# `project_doc_max_bytes`, default 32768, and a file that does not fit is CUT
# at that byte — not skipped, not reported. The only trace is a
# `tracing::warn!("project doc exceeds remaining budget; truncating")` in
# `codex-rs/core/src/agents_md.rs` that no ordinary session surfaces. Measured
# on cms-platform: `codex debug prompt-input` rendered exactly 32,768 bytes of
# a 55,788-byte AGENTS.md, ending mid-heading at
# `## An unapproved gate holds its concu`.
#
# These two hold the MANAGED half clear of that ceiling, which is the thing
# that makes the "warn, never block" posture defensible for a consumer's own
# additions: the sync gets to say "the overflow is yours" only for as long as
# ours provably is not. See docs/decisions/0012.
test_agents_md_size_budget() {
    echo ""
    echo "=== Test: the managed AGENTS.md stays inside Codex's project-doc budget ==="

    # FULL mode with EVERY section — the largest managed block this build can
    # emit, i.e. what a repo that cannot receive the fleet-memory hook is
    # handed. The ceiling here is 29696 (29 KiB) rather than Codex's 32768,
    # so such a repo keeps at least 3 KiB for "## Repo-specific additions"
    # instead of being handed a file that is legal and unextendable.
    local full_bytes
    full_bytes=$(AGENTS_MD_MODE=full "$REPO_ROOT/scripts/build-agents-md.sh" \
        docker dotnet go javascript python rust typescript | wc -c | tr -d ' ')
    if [[ "$full_bytes" -le 29696 ]]; then
        pass "size budget: full build with every section is $full_bytes bytes (<= 29696)"
    else
        fail "size budget: full build with every section is $full_bytes bytes, over 29696 — trim agents-md/base.md; Codex cuts a repo's AGENTS.md at 32768 bytes with nothing on screen to say so"
    fi

    # STUB mode, which is what all 19 repos are on. The stub is loaded once
    # per attached repo on every model call, so a five-repo session pays for
    # it five times (_agent-guidance#473). The floor lives in base.md, the
    # installed user-memory block; the stub keeps only the irreversible rules,
    # the first-reply check and a pointer to the contributor file (ADR 0052).
    # 1536 holds it near the ~1.2 KB that design reached.
    local stub_bytes
    stub_bytes=$("$REPO_ROOT/scripts/build-agents-md.sh" | wc -c | tr -d ' ')
    if [[ "$stub_bytes" -le 1536 ]]; then
        pass "size budget: stub build is $stub_bytes bytes (<= 1536)"
    else
        fail "size budget: stub build is $stub_bytes bytes, over 1536 — agents-md/stub.md is the always-on floor in every repo"
    fi
}

# ── check-agents-md.sh invariant 7 (Codex's budget) ────────────────────────
#
# THE BOUNDARY IS THE TEST, and it is also this invariant's proof that the
# verifier can fail. 32768 is what Codex keeps, so a file of exactly that size
# is legal and one byte more is not; a check written with `-ge` instead of
# `-gt` passes the second fixture and fails the first, and nothing else in the
# suite would notice. The two fixtures differ in ONE byte and in nothing else —
# same markers, same order, padding below the marker where a repo's own
# additions live.
test_check_agents_md_budget() {
    echo ""
    echo "=== Test: check-agents-md.sh (Codex project-doc budget, invariant 7) ==="

    local script="$REPO_ROOT/scripts/check-agents-md.sh"
    local at_budget="$TEST_DIR/check-agents-md-at-budget.md"
    local over_budget="$TEST_DIR/check-agents-md-over-budget.md"
    local out exit_code pad_bytes

    cat > "$at_budget" <<'EOF'
<!-- BEGIN MANAGED SECTION — DO NOT EDIT ABOVE "## Repo-specific additions" -->
> **Managed by [`_agent-guidance`].**
some managed content
<!-- END MANAGED SECTION -->
## Repo-specific additions
EOF
    pad_bytes=$(( 32768 - $(wc -c < "$at_budget") ))
    if [[ "$pad_bytes" -le 0 ]]; then
        fail "check-agents-md budget: the fixture is already >= 32768 bytes before padding — both legs below would be meaningless"
        return
    fi
    # Deterministic filler: no random bytes, no date, no locale. `tr` over
    # /dev/zero gives exactly pad_bytes of 'x'.
    head -c "$pad_bytes" /dev/zero | tr '\0' 'x' >> "$at_budget"
    if [[ "$(wc -c < "$at_budget" | tr -d ' ')" -ne 32768 ]]; then
        fail "check-agents-md budget: could not build a fixture of exactly 32768 bytes (got $(wc -c < "$at_budget"))"
        return
    fi

    cp "$at_budget" "$over_budget"
    printf 'x' >> "$over_budget"

    out="$TEST_DIR/check-agents-md-at-budget.out"
    exit_code=0
    "$script" "$at_budget" > "$out" 2>&1 || exit_code=$?
    if [[ $exit_code -eq 0 ]]; then
        pass "check-agents-md budget: a file of exactly 32768 bytes passes"
    else
        fail "check-agents-md budget: a file of exactly 32768 bytes passes — exit $exit_code: $(cat "$out")"
    fi

    out="$TEST_DIR/check-agents-md-over-budget.out"
    exit_code=0
    "$script" "$over_budget" > "$out" 2>&1 || exit_code=$?
    if [[ $exit_code -eq 1 ]]; then
        pass "check-agents-md budget: 32769 bytes fails"
    else
        fail "check-agents-md budget: 32769 bytes fails — exit $exit_code: $(cat "$out")"
    fi
    assert_contains "$out" "exceeds Codex's project-doc budget" \
        "check-agents-md budget: the failure names the budget it broke"
    assert_contains "$out" "32769 bytes" \
        "check-agents-md budget: the failure names the file's actual size"
}

# ── sync.sh and Codex's budget ─────────────────────────────────────────────
#
# WARN, NEVER BLOCK. The managed half is under budget (test_agents_md_size_budget
# above), so an over-budget consumer file is over budget in its own
# "## Repo-specific additions" — content the sync has no business editing. A run
# that failed or skipped such a repo would withhold the managed guidance as a
# punishment for content we do not own, AND leave a stale managed block sitting
# on top of additions that were too long either way. So the two halves of this
# test are equally load-bearing: the annotation is emitted, and the repo is not
# failed.
#
# bigorg/repo-big-agents-md is the fixture because it already exists for issue
# #81 and is far past 32768 bytes for a reason unrelated to this check — its
# size is the marker-race fixture's whole point — so it cannot be quietly
# shrunk without that test going red first.
test_sync_codex_budget() {
    echo ""
    echo "=== Test: sync.sh (Codex project-doc budget warning) ==="

    local out="$TEST_DIR/sync-codex-budget.txt"
    local before after
    before=$(bare_fleet_fingerprint)

    GITHUB_REPOSITORY_OWNER=bigorg \
    MOCK_BARE_DIR="$TEST_DIR/bare" \
    REPOS_YML="$TEST_DIR/repos.yml" \
    PATH="$TEST_DIR/bin:$PATH" \
    "$REPO_ROOT/scripts/sync.sh" --dry-run > "$out" 2>&1 || true

    assert_contains "$out" "::warning::" \
        "codex budget (sync): an over-budget AGENTS.md gets a GitHub annotation"
    assert_contains "$out" "32768" \
        "codex budget (sync): the annotation names the budget"
    assert_contains "$out" "project_doc_max_bytes" \
        "codex budget (sync): the annotation names Codex's setting"
    assert_contains "$out" "Repo-specific additions" \
        "codex budget (sync): the annotation names the half the repo can trim"
    # The half that matters more: this is not a failure and not a skip.
    assert_contains "$out" "0 failed" \
        "codex budget (sync): over budget is not counted as a failed repo"
    assert_not_contains "$out" "ERROR:" \
        "codex budget (sync): over budget does not error the repo"

    after=$(bare_fleet_fingerprint)
    if [[ "$before" == "$after" ]]; then
        pass "codex budget (sync): --dry-run still wrote nothing"
    else
        fail "codex budget (sync): --dry-run wrote to the fleet"
    fi

    # CONTROL — a fleet that is under budget gets no annotation at all, and
    # the run really did walk repos rather than finding none (which would make
    # the negative vacuous, the failure this suite's helpers keep being fixed
    # for).
    local under="$TEST_DIR/sync-codex-budget-under.txt"
    GITHUB_REPOSITORY_OWNER=testorg \
    MOCK_BARE_DIR="$TEST_DIR/bare" \
    REPOS_YML="$TEST_DIR/repos.yml" \
    PATH="$TEST_DIR/bin:$PATH" \
    "$REPO_ROOT/scripts/sync.sh" --dry-run > "$under" 2>&1 || true

    assert_contains "$under" "=== testorg/repo-with-sync ===" \
        "codex budget (sync, control): the control run really did process repos"
    assert_not_contains "$under" "project-doc budget" \
        "codex budget (sync, control): a fleet under budget gets no budget warning"
}

# ── drift-report.sh and Codex's budget ─────────────────────────────────────
#
# A NOTE, never a status. The file is not drifted and the sync is not going to
# fix it, so `codex-truncated` joins the Notes column beside the lock summary
# rather than replacing a verdict — which is also why the assertion is scoped
# to the Notes CELL: a document-wide needle would match the legend paragraph
# that explains the clause, and could never fail.
test_drift_report_codex_budget() {
    echo ""
    echo "=== Test: drift-report.sh (codex-truncated note) ==="

    local rpt="$TEST_DIR/drift-codex-budget.md"
    GITHUB_REPOSITORY_OWNER=bigorg \
    MOCK_BARE_DIR="$TEST_DIR/bare" \
    REPOS_YML="$TEST_DIR/repos.yml" \
    DRIFT_REPORT_OUTPUT="$rpt" \
    PATH="$TEST_DIR/bin:$PATH" \
    "$REPO_ROOT/scripts/drift-report.sh" >/dev/null 2>&1 || true

    assert_row_note_contains "$rpt" "bigorg/repo-big-agents-md" "codex-truncated" \
        "codex budget (drift): an over-budget AGENTS.md is flagged in Notes"
    assert_row_note_contains "$rpt" "bigorg/repo-big-agents-md" "32768" \
        "codex budget (drift): the note names the budget"
    assert_contains "$rpt" "project_doc_max_bytes" \
        "codex budget (drift): the legend explains the clause"

    # CONTROL — a repo whose AGENTS.md is comfortably under budget carries no
    # such clause, and the row exists, so the negative is about a cell rather
    # than about a missing row.
    local under="$TEST_DIR/drift-codex-budget-under.md"
    GITHUB_REPOSITORY_OWNER=testorg \
    MOCK_BARE_DIR="$TEST_DIR/bare" \
    REPOS_YML="$TEST_DIR/repos.yml" \
    DRIFT_REPORT_OUTPUT="$under" \
    PATH="$TEST_DIR/bin:$PATH" \
    "$REPO_ROOT/scripts/drift-report.sh" >/dev/null 2>&1 || true

    assert_scoped_line_lacks "$under" "testorg/repo-up-to-date-no-claude" "codex-truncated" \
        "codex budget (drift, control): a repo under budget carries no clause"
}

# ── register-codex-hook.sh ─────────────────────────────────────────────────
#
# Same posture as register-bootstrap-hook.sh and tested the same way, because
# the file it edits is the operator's own ~/.codex/hooks.json: append a
# separate group, except for an exact legacy command upgraded in place; refuse
# rather than guess, and never create the Codex home itself.
#
# Every structural assertion here PARSES the JSON with python3. A grep can tell
# that the string "fleet-memory.sh" is somewhere in the file; it cannot tell
# our group being APPENDED from our command being spliced into somebody else's
# group — which is the failure that silently inherits their matcher and
# timeout, and is the only one worth writing this test for.
test_register_codex_hook() {
    echo ""
    echo "=== Test: register-codex-hook.sh (user-level Codex SessionStart hook) ==="

    local script="$REPO_ROOT/scripts/register-codex-hook.sh"
    local d="$TEST_DIR/codexhook"
    rm -rf "$d"
    mkdir -p "$d/home" "$d/nolauncher"
    local target="$d/home/hooks.json"
    local out rc shape

    # 0. The registered command runs the per-user launcher that adam-agentskills'
    #    setup.sh --owner-machine installs (ADR 0043). With none installed there
    #    is nothing for the hook to run, so refuse (exit 6) and write nothing.
    local -x XDG_DATA_HOME="$d/xdg-data"
    rc=0
    out=$(CODEX_HOME="$d/nolauncher" "$script" 2>&1) || rc=$?
    if [[ $rc -eq 6 && "$out" == *refused-no-launcher* && "$out" == *'setup.sh --owner-machine'* \
            && ! -e "$d/nolauncher/hooks.json" ]]; then
        pass "register-codex-hook: an absent launcher is refused with exit 6, naming setup.sh --owner-machine, and nothing is written"
    else
        fail "register-codex-hook: absent launcher exit $rc, file=$(ls "$d/nolauncher"): $out"
    fi
    mkdir -p "$XDG_DATA_HOME/fleet-guidance"
    printf '#!/usr/bin/env bash\necho launcher-ran\n' > "$XDG_DATA_HOME/fleet-guidance/codex-session-start.sh"

    # 1. Absent file → created.
    rc=0
    out=$(CODEX_HOME="$d/home" "$script" 2>&1) || rc=$?
    printf '%s\n' "$out" > "$d/out1"
    if [[ $rc -eq 0 ]]; then
        pass "register-codex-hook: a first run exits 0"
    else
        fail "register-codex-hook: a first run exits 0 — got $rc: $out"
    fi
    assert_contains "$d/out1" "registered" "register-codex-hook: says it registered"
    assert_contains "$d/out1" "/hooks" "register-codex-hook: names the trust step the operator still owes"

    rc=0
    shape=$(python3 - "$target" "$XDG_DATA_HOME" 2>&1 <<'PY'
import json, sys

doc = json.load(open(sys.argv[1], encoding="utf-8"))
groups = doc["hooks"]["SessionStart"]
assert isinstance(groups, list), "SessionStart is not a list"
assert len(groups) == 1, "expected exactly one group, got %d" % len(groups)
g = groups[0]
assert g["matcher"] == "startup|resume", "matcher is %r" % g.get("matcher")
entries = g["hooks"]
assert len(entries) == 1, "expected one handler, got %d" % len(entries)
e = entries[0]
assert e["type"] == "command", "type is %r" % e.get("type")
assert e["timeout"] == 30, "timeout is %r" % e.get("timeout")
assert e["statusMessage"] == "fleet-guidance", "statusMessage is %r" % e.get("statusMessage")
assert "fleet-guidance/codex-session-start.sh" in e["command"], "command does not name the launcher"
assert e["command"].endswith(" _ " + sys.argv[2] + "/fleet-guidance/codex-session-start.sh"), "command does not bake in the absolute launcher path: %r" % e["command"]
assert "XDG_DATA_HOME" not in e["command"], "command still reads XDG_DATA_HOME when Codex runs"
assert "fleet-memory.sh" not in e["command"], "command still runs a repo's fleet-memory.sh"
print("OK")
PY
) || rc=$?
    if [[ $rc -eq 0 && "$shape" == "OK" ]]; then
        pass "register-codex-hook: the written JSON has the documented Codex hook shape"
    else
        fail "register-codex-hook: the written JSON has the documented Codex hook shape — $shape"
    fi

    # 2. Idempotent: says so, and does not rewrite a single byte.
    cp "$target" "$d/after-first.json"
    rc=0
    out=$(CODEX_HOME="$d/home" "$script" 2>&1) || rc=$?
    printf '%s\n' "$out" > "$d/out2"
    if [[ $rc -eq 0 ]]; then
        pass "register-codex-hook: a second run exits 0"
    else
        fail "register-codex-hook: a second run exits 0 — got $rc: $out"
    fi
    assert_contains "$d/out2" "already-registered" "register-codex-hook: a second run says already-registered"
    if cmp -s "$d/after-first.json" "$target"; then
        pass "register-codex-hook: a second run changes nothing"
    else
        fail "register-codex-hook: a second run rewrote the file"
    fi

    # 3. An operator's own SessionStart group survives, ours is APPENDED after
    #    it, and an unrelated top-level key is untouched.
    mkdir -p "$d/existing"
    local existing="$d/existing/hooks.json"
    cat > "$existing" <<'EOF'
{
  "description": "my own workspace hooks",
  "hooks": {
    "SessionStart": [
      {
        "matcher": "startup",
        "hooks": [
          {
            "type": "command",
            "command": "python3 ~/.codex/hooks/my_own_notes.py",
            "timeout": 5,
            "statusMessage": "Loading session notes"
          }
        ]
      }
    ],
    "SessionEnd": [
      {
        "hooks": [{ "type": "command", "command": "true" }]
      }
    ]
  }
}
EOF
    cp "$existing" "$d/existing-before.json"
    rc=0
    out=$(CODEX_HOME="$d/existing" "$script" 2>&1) || rc=$?
    printf '%s\n' "$out" > "$d/out3"
    if [[ $rc -eq 0 ]]; then
        pass "register-codex-hook: appending to an existing file exits 0"
    else
        fail "register-codex-hook: appending to an existing file exits 0 — got $rc: $out"
    fi

    rc=0
    shape=$(python3 - "$d/existing-before.json" "$existing" 2>&1 <<'PY'
import json, sys

before = json.load(open(sys.argv[1], encoding="utf-8"))
after = json.load(open(sys.argv[2], encoding="utf-8"))

b = before["hooks"]["SessionStart"]
a = after["hooks"]["SessionStart"]
assert len(a) == len(b) + 1, "expected one added group, got %d -> %d" % (len(b), len(a))
# Order AND content: the operator's group is still first and is deep-equal.
assert a[0] == b[0], "the pre-existing group changed: %r -> %r" % (b[0], a[0])
assert a[-1]["hooks"][0]["command"].find("codex-session-start.sh") >= 0, "ours was not appended last"
# Nothing else in the document moved.
assert after["description"] == before["description"], "an unrelated top-level key changed"
assert after["hooks"]["SessionEnd"] == before["hooks"]["SessionEnd"], "an unrelated event changed"
print("OK")
PY
) || rc=$?
    if [[ $rc -eq 0 && "$shape" == "OK" ]]; then
        pass "register-codex-hook: an existing SessionStart group survives and ours is appended"
    else
        fail "register-codex-hook: an existing SessionStart group survives and ours is appended — $shape"
    fi

    # 4. Unparseable → exit 3, and NOT ONE BYTE written. A hooks.json we cannot
    #    read is one we cannot safely edit; losing an operator's hook config is
    #    far worse than not registering ours.
    mkdir -p "$d/broken"
    local broken="$d/broken/hooks.json"
    printf '{ "hooks": { "SessionStart": [ oops\n' > "$broken"
    cp "$broken" "$d/broken-before.json"
    rc=0
    out=$(CODEX_HOME="$d/broken" "$script" 2>&1) || rc=$?
    printf '%s\n' "$out" > "$d/out4"
    if [[ $rc -eq 3 ]]; then
        pass "register-codex-hook: an unparseable file exits 3"
    else
        fail "register-codex-hook: an unparseable file exits 3 — got $rc: $out"
    fi
    assert_contains "$d/out4" "refused-unparseable" "register-codex-hook: the refusal says why"
    if cmp -s "$d/broken-before.json" "$broken"; then
        pass "register-codex-hook: an unparseable file is left untouched"
    else
        fail "register-codex-hook: an unparseable file was rewritten"
    fi

    # 5. No Codex home → refuse, and create NOTHING. An empty ~/.codex reads as
    #    "Codex is set up here" to everything that probes for it, this repo's
    #    own hook included, so conjuring one is worse than not registering.
    rc=0
    out=$(CODEX_HOME="$d/no-codex-here" "$script" 2>&1) || rc=$?
    printf '%s\n' "$out" > "$d/out5"
    if [[ $rc -ne 0 ]]; then
        pass "register-codex-hook: a missing Codex home exits non-zero (got $rc)"
    else
        fail "register-codex-hook: a missing Codex home exited 0"
    fi
    assert_contains "$d/out5" "refused-no-codex-home" "register-codex-hook: the refusal names the missing home"
    if [[ -e "$d/no-codex-here" ]]; then
        fail "register-codex-hook: a missing Codex home was created"
    else
        pass "register-codex-hook: a missing Codex home is not created"
    fi
}

# A legacy registration belongs to the operator's existing matcher group. The
# upgrade changes its command in place, while an operator-written variant is
# deliberately left alone. Compare parsed JSON so order and every other field
# stay part of the contract even when serialization changes.
test_register_codex_hook_workspace_upgrade() {
    echo ""
    echo "TEST: register-codex-hook.sh (workspace command and legacy upgrade)"
    local script="$REPO_ROOT/scripts/register-codex-hook.sh"
    local d="$TEST_DIR/codexhook-workspace"
    local target="$d/empty/hooks.json" out rc command rc2 out2
    rm -rf "$d"
    mkdir -p "$d/empty" "$d/legacy" "$d/legacy2" "$d/manual" "$d/xdg-data/fleet-guidance"
    : > "$target"
    local -x XDG_DATA_HOME="$d/xdg-data"
    : > "$XDG_DATA_HOME/fleet-guidance/codex-session-start.sh"
    printf '%s\n' "bash -c '[ -f \"\$1\" ] && exec bash \"\$1\"; exit 0' _ $XDG_DATA_HOME/fleet-guidance/codex-session-start.sh" > "$d/expected-command"
    rc=0
    out=$(CODEX_HOME="$d/empty" "$script" 2>&1) || rc=$?
    if [[ $rc -eq 0 ]]; then
        pass 'register workspace: empty hooks.json registration exits 0'
    else
        fail "register workspace: empty hooks.json registration exit $rc: $out"
    fi
    rc=0
    command=$(python3 - "$target" <<'PY'
import json, sys
doc = json.load(open(sys.argv[1], encoding="utf-8"))
print(doc["hooks"]["SessionStart"][0]["hooks"][0]["command"])
PY
) || rc=$?
    if [[ $rc -eq 0 && "$command" == "$(cat "$d/expected-command")" ]]; then
        pass 'register workspace: empty hooks.json gets the exact launcher command'
    else
        fail 'register workspace: empty hooks.json command differs from the delivery contract'
    fi

    # Put the legacy command in the MIDDLE of a group, with unrelated groups
    # before and after it. A semantic comparison below permits exactly that
    # command field to change, including its position in the original array.
    python3 - "$d/legacy/hooks.json" <<'PY'
import json, sys
legacy = """bash -c 'h="$(git rev-parse --show-toplevel 2>/dev/null)/.claude/hooks/fleet-memory.sh"; [ -f "$h" ] && exec bash "$h"; exit 0'"""
doc = {
    "description": "operator configuration",
    "hooks": {
        "SessionStart": [
            {"matcher": "first", "hooks": [{"type": "command", "command": "true"}]},
            {"matcher": "custom-resume", "timeout": 17, "statusMessage": "Keep mine",
             "hooks": [
                 {"type": "command", "command": "printf before"},
                 {"type": "command", "command": legacy, "timeout": 9,
                  "statusMessage": "Fleet memory", "extra": {"preserve": [1, 2]}},
                 {"type": "command", "command": "printf after"},
             ]},
            {"matcher": "last", "hooks": [{"type": "command", "command": "false"}]},
        ],
        "SessionEnd": [{"hooks": [{"type": "command", "command": "true"}]}],
    },
    "other": {"keep": "all fields"},
}
with open(sys.argv[1], "w", encoding="utf-8") as fh:
    json.dump(doc, fh, indent=2)
    fh.write("\n")
PY
    cp "$d/legacy/hooks.json" "$d/legacy-before.json"
    rc=0
    out=$(CODEX_HOME="$d/legacy" "$script" 2>&1) || rc=$?
    if [[ $rc -eq 0 && "$out" == *'register-codex-hook: updated'* && "$out" == *'/hooks'* ]]; then
        pass 'register workspace: legacy entry reports updated and asks for re-trust'
    else
        fail "register workspace: legacy upgrade exit $rc or wrong verdict: $out"
    fi
    rc=0
    out=$(python3 - "$d/legacy-before.json" "$d/legacy/hooks.json" "$d/expected-command" 2>&1 <<'PY'
import json, sys
before = json.load(open(sys.argv[1], encoding="utf-8"))
after = json.load(open(sys.argv[2], encoding="utf-8"))
with open(sys.argv[3], encoding="utf-8") as fh:
    expected_command = fh.read().rstrip("\n")
entry = before["hooks"]["SessionStart"][1]["hooks"][1]
entry["command"] = expected_command
assert before == after, "upgrade changed more than the one legacy command field"
print("OK")
PY
) || rc=$?
    if [[ $rc -eq 0 && "$out" == OK ]]; then
        pass 'register workspace: upgrade preserves all groups, order, and other fields'
    else
        fail "register workspace: upgrade changed unrelated JSON: $out"
    fi
    cp "$d/legacy/hooks.json" "$d/legacy-after.json"
    rc=0
    out=$(CODEX_HOME="$d/legacy" "$script" 2>&1) || rc=$?
    if [[ $rc -eq 0 && "$out" == *'already-registered'* ]] \
            && cmp -s "$d/legacy-after.json" "$d/legacy/hooks.json"; then
        pass 'register workspace: rerun after upgrade is already-registered and byte-identical'
    else
        fail "register workspace: rerun after upgrade changed hooks.json: $out"
    fi

    # The previous default (the workspace-capable repo command) is upgraded in
    # place too, and nothing but its command field changes.
    python3 - "$d/legacy2/hooks.json" <<'PY'
import json, sys
previous = """bash -c 'r="$(git rev-parse --show-toplevel 2>/dev/null)"; h="$r/.claude/hooks/fleet-memory.sh"; [ -n "$r" ] && [ -f "$h" ] && exec bash "$h"; for h in ./*/.claude/hooks/fleet-memory.sh; do grep -q -e --workspace "$h" 2>/dev/null && exec bash "$h" --workspace "$PWD"; done; exit 0'"""
doc = {"hooks": {"SessionStart": [
    {"matcher": "mine", "hooks": [{"type": "command", "command": "true"}]},
    {"matcher": "startup|resume", "hooks": [
        {"type": "command", "command": previous, "timeout": 30, "statusMessage": "fleet-guidance"}]},
]}, "other": 1}
json.dump(doc, open(sys.argv[1], "w", encoding="utf-8"), indent=2)
PY
    cp "$d/legacy2/hooks.json" "$d/legacy2-before.json"
    rc=0
    out=$(CODEX_HOME="$d/legacy2" "$script" 2>&1) || rc=$?
    rc2=0
    out2=$(python3 - "$d/legacy2-before.json" "$d/legacy2/hooks.json" "$d/expected-command" 2>&1 <<'PY'
import json, sys
before = json.load(open(sys.argv[1], encoding="utf-8"))
after = json.load(open(sys.argv[2], encoding="utf-8"))
before["hooks"]["SessionStart"][1]["hooks"][0]["command"] = open(sys.argv[3], encoding="utf-8").read().rstrip("\n")
assert before == after, "upgrade changed more than the command field"
print("OK")
PY
) || rc2=$?
    if [[ $rc -eq 0 && "$out" == *'register-codex-hook: updated'* && $rc2 -eq 0 && "$out2" == OK ]]; then
        pass 'register workspace: the previous workspace command is upgraded to the launcher command in place'
    else
        fail "register workspace: previous-command upgrade exit $rc: $out / $out2"
    fi

    # The deleted repo launcher, named by a manual CODEX_HOOK_COMMAND recipe,
    # is an old command too: it is upgraded in place, never "already registered".
    mkdir -p "$d/deleted-launcher"
    python3 - "$d/deleted-launcher/hooks.json" <<'PY'
import json, sys
doc = {"hooks": {"SessionStart": [{"matcher": "startup|resume", "hooks": [
    {"type": "command", "command": "bash /home/me/proj/.claude/hooks/codex-session-start.sh",
     "timeout": 30, "statusMessage": "fleet-guidance"}]}]}}
json.dump(doc, open(sys.argv[1], "w", encoding="utf-8"), indent=2)
PY
    rc=0
    out=$(CODEX_HOME="$d/deleted-launcher" "$script" 2>&1) || rc=$?
    command=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["hooks"]["SessionStart"][0]["hooks"][0]["command"])' "$d/deleted-launcher/hooks.json")
    if [[ $rc -eq 0 && "$out" == *'register-codex-hook: updated'* && "$command" == "$(cat "$d/expected-command")" ]]; then
        pass 'register workspace: a command naming the deleted repo launcher is upgraded in place'
    else
        fail "register workspace: deleted-launcher command exit $rc: $out / $command"
    fi

    # An old Windows entry (the previous command with its commandWindows
    # pointing at the deleted file): a Windows run swaps in the new
    # commandWindows, a non-Windows run drops the stale one.
    local old_win='"C:\Program Files\Git\bin\bash.exe" "D:/repos/_agent-guidance/.claude/hooks/codex-session-start.sh"'
    local variant
    for variant in windows plain; do
        mkdir -p "$d/oldwin-$variant"
        python3 - "$d/legacy2/hooks.json" "$d/oldwin-$variant/hooks.json" "$old_win" <<'PY'
import json, sys
doc = json.load(open(sys.argv[1], encoding="utf-8"))
doc["hooks"]["SessionStart"][1]["hooks"][0] = {
    "type": "command",
    "command": "bash -c 'r=\"$(git rev-parse --show-toplevel 2>/dev/null)\"; h=\"$r/.claude/hooks/fleet-memory.sh\"; [ -n \"$r\" ] && [ -f \"$h\" ] && exec bash \"$h\"; for h in ./*/.claude/hooks/fleet-memory.sh; do grep -q -e --workspace \"$h\" 2>/dev/null && exec bash \"$h\" --workspace \"$PWD\"; done; exit 0'",
    "timeout": 30, "statusMessage": "fleet-guidance", "commandWindows": sys.argv[3]}
json.dump(doc, open(sys.argv[2], "w", encoding="utf-8"), indent=2)
PY
    done
    rc=0
    out=$(CODEX_HOME="$d/oldwin-windows" "$script" --windows --launcher 'D:/Users/me/fleet-guidance/codex-session-start.sh' 2>&1) || rc=$?
    rc2=0
    out2=$(python3 - "$d/oldwin-windows/hooks.json" "$d/expected-command" 2>&1 <<'PY'
import json, sys
e = json.load(open(sys.argv[1], encoding="utf-8"))["hooks"]["SessionStart"][1]["hooks"][0]
assert e["command"] == open(sys.argv[2]).read().rstrip("\n"), e["command"]
assert e["commandWindows"] == '"C:\\Program Files\\Git\\bin\\bash.exe" "D:/Users/me/fleet-guidance/codex-session-start.sh"', e["commandWindows"]
print("OK")
PY
) || rc2=$?
    if [[ $rc -eq 0 && "$out" == *'register-codex-hook: updated'* && $rc2 -eq 0 && "$out2" == OK ]]; then
        pass 'register workspace: an old Windows entry gets the new command and commandWindows'
    else
        fail "register workspace: old Windows entry exit $rc: $out / $out2"
    fi
    rc=0
    out=$(CODEX_HOME="$d/oldwin-plain" "$script" 2>&1) || rc=$?
    rc2=0
    out2=$(python3 - "$d/oldwin-plain/hooks.json" 2>&1 <<'PY'
import json, sys
e = json.load(open(sys.argv[1], encoding="utf-8"))["hooks"]["SessionStart"][1]["hooks"][0]
assert "commandWindows" not in e, e
print("OK")
PY
) || rc2=$?
    if [[ $rc -eq 0 && $rc2 -eq 0 && "$out2" == OK ]]; then
        pass 'register workspace: a non-Windows upgrade drops a stale commandWindows naming the deleted file'
    else
        fail "register workspace: stale commandWindows kept, exit $rc: $out / $out2"
    fi

    # A CODEX_HOOK_COMMAND override is not refused for a missing default launcher.
    mkdir -p "$d/override"
    rc=0
    out=$(XDG_DATA_HOME="$d/none" CODEX_HOOK_COMMAND='bash /my/own/codex-session-start.sh' CODEX_HOME="$d/override" "$script" 2>&1) || rc=$?
    if [[ $rc -eq 0 && "$out" == *'registered'* ]]; then
        pass 'register workspace: a CODEX_HOOK_COMMAND override registers without the default launcher'
    else
        fail "register workspace: override refused, exit $rc: $out"
    fi

    # A current registration wins over a leftover legacy entry regardless of
    # position. In particular, a legacy entry encountered first must not be
    # rewritten when the current definition is already present elsewhere.
    local layout
    for layout in legacy-first new-first same-group; do
        mkdir -p "$d/$layout"
        python3 - "$d/$layout/hooks.json" "$d/expected-command" "$layout" <<'PY'
import json, sys
legacy = """bash -c 'h="$(git rev-parse --show-toplevel 2>/dev/null)/.claude/hooks/fleet-memory.sh"; [ -f "$h" ] && exec bash "$h"; exit 0'"""
with open(sys.argv[2], encoding="utf-8") as fh:
    current = fh.read().rstrip("\n")
legacy_entry = {"type": "command", "command": legacy, "timeout": 8}
current_entry = {"type": "command", "command": current, "timeout": 12}
layout = sys.argv[3]
if layout == "same-group":
    groups = [{"matcher": "both", "hooks": [legacy_entry, current_entry]}]
else:
    entries = [legacy_entry, current_entry]
    if layout == "new-first":
        entries.reverse()
    groups = [{"matcher": str(index), "hooks": [entry]}
              for index, entry in enumerate(entries)]
doc = {"hooks": {"SessionStart": groups}, "other": "keep bytes"}
with open(sys.argv[1], "w", encoding="utf-8") as fh:
    json.dump(doc, fh, separators=(",", ":"))
PY
        cp "$d/$layout/hooks.json" "$d/$layout-before.json"
        rc=0
        out=$(CODEX_HOME="$d/$layout" "$script" 2>&1) || rc=$?
        if [[ $rc -eq 0 && "$out" == *'already-registered'* ]] \
                && cmp -s "$d/$layout-before.json" "$d/$layout/hooks.json"; then
            pass "register workspace: current plus legacy ($layout) stays byte-identical"
        else
            fail "register workspace: current plus legacy ($layout) was changed: $out"
        fi
    done

    python3 - "$d/manual/hooks.json" <<'PY'
import json, sys
doc = {"hooks": {"SessionStart": [{"matcher": "mine", "hooks": [
    {"type": "command", "command": "bash my/codex-session-start.sh", "timeout": 4}
]}]}}
with open(sys.argv[1], "w", encoding="utf-8") as fh:
    json.dump(doc, fh, separators=(",", ":"))
PY
    cp "$d/manual/hooks.json" "$d/manual-before.json"
    rc=0
    out=$(CODEX_HOME="$d/manual" "$script" 2>&1) || rc=$?
    if [[ $rc -eq 0 && "$out" == *'already-registered'* ]] \
            && cmp -s "$d/manual-before.json" "$d/manual/hooks.json"; then
        pass 'register workspace: hand-written variant stays byte-identical'
    else
        fail "register workspace: hand-written variant was changed: $out"
    fi
}

# Native Windows Codex runs hooks through cmd.exe, where `bash` is WSL's
# launcher, so on Windows the handler also carries `commandWindows` calling Git
# Bash explicitly. `--windows` forces that path on any machine. All structural
# assertions parse the JSON with python3.
test_register_codex_hook_windows() {
    echo ""
    echo "TEST: register-codex-hook.sh (native Windows commandWindows)"
    local script="$REPO_ROOT/scripts/register-codex-hook.sh"
    local d="$TEST_DIR/codexhook-windows"
    local out rc
    rm -rf "$d"
    mkdir -p "$d/fresh" "$d/upgrade" "$d/plain" "$d/override" "$d/nobash" "$d/stub" \
        "$d/default" "$d/nolauncher" "$d/xdg-data/fleet-guidance"
    local -x XDG_DATA_HOME="$d/xdg-data"
    : > "$XDG_DATA_HOME/fleet-guidance/codex-session-start.sh"
    local expected_bash='C:\Program Files\Git\bin\bash.exe'
    # The launcher is passed explicitly in Windows mixed form, as `cygpath -m`
    # would produce, so the expected string is the same on every machine.
    local launcher='D:/Users/me/.local/share/fleet-guidance/codex-session-start.sh'
    local helper="$d/check.py"
    cat > "$helper" <<'PY'
import json, sys
# argv: file, expected git bash path or "-" for "no commandWindows", launcher
doc = json.load(open(sys.argv[1], encoding="utf-8"))
groups = doc["hooks"]["SessionStart"]
assert len(groups) == 1, "expected one group, got %d" % len(groups)
e = groups[0]["hooks"][0]
cmd = e["command"]
assert cmd.startswith("bash -c '"), "command is not bash -c: %r" % cmd
if sys.argv[2] == "-":
    assert "commandWindows" not in e, "commandWindows written off Windows"
else:
    got = e.get("commandWindows")
    # cmd.exe reads these as its own syntax, and does not treat single quotes
    # as quoting, so none may appear anywhere in the string.
    bad = [c for c in "&|<>^%'" if c in (got or "")]
    assert not bad, "commandWindows contains cmd-unsafe characters %r" % bad
    want = '"%s" "%s"' % (sys.argv[2], sys.argv[3])
    assert got == want, "commandWindows is %r, want %r" % (got, want)
print("OK")
PY

    # 1. --windows writes the exact commandWindows string.
    rc=0
    out=$(CODEX_HOME="$d/fresh" "$script" --windows --launcher "$launcher" 2>&1) || rc=$?
    if [[ $rc -eq 0 && "$out" == *'registered'* ]]; then
        pass "register windows: --windows registration exits 0"
    else
        fail "register windows: --windows registration exit $rc: $out"
    fi
    out=$(python3 "$helper" "$d/fresh/hooks.json" "$expected_bash" "$launcher" 2>&1) || true
    if [[ "$out" == OK ]]; then
        pass "register windows: commandWindows is the quoted Git Bash path plus the quoted launcher, with no cmd metacharacter"
    else
        fail "register windows: commandWindows string wrong — $out"
    fi

    # 2. Idempotent: byte-identical second run.
    cp "$d/fresh/hooks.json" "$d/fresh-before.json"
    rc=0
    out=$(CODEX_HOME="$d/fresh" "$script" --windows --launcher "$launcher" 2>&1) || rc=$?
    if [[ $rc -eq 0 && "$out" == *'already-registered'* ]] \
            && cmp -s "$d/fresh-before.json" "$d/fresh/hooks.json"; then
        pass "register windows: a second --windows run is already-registered and byte-identical"
    else
        fail "register windows: a second --windows run changed the file: $out"
    fi

    # 3. Upgrade: a non-Windows registration gains commandWindows in place,
    #    with its group, position and every other field preserved.
    # The pre-existing registration is built by hand from the command the
    # registrar wrote above, so it is a non-Windows one on every machine.
    python3 - "$d/fresh/hooks.json" "$d/upgrade/hooks.json" <<'PY'
import json, sys
fresh = json.load(open(sys.argv[1], encoding="utf-8"))
ours = fresh["hooks"]["SessionStart"][0]
del ours["hooks"][0]["commandWindows"]
ours["hooks"][0]["extra"] = {"preserve": [1, 2]}
ours["hooks"].insert(0, {"type": "command", "command": "printf before"})
doc = {
    "other": {"keep": "all fields"},
    "hooks": {"SessionStart": [
        {"matcher": "first", "hooks": [{"type": "command", "command": "true"}]},
        ours,
        {"matcher": "last", "hooks": [{"type": "command", "command": "false"}]},
    ]},
}
with open(sys.argv[2], "w", encoding="utf-8") as fh:
    json.dump(doc, fh, indent=2)
PY
    cp "$d/upgrade/hooks.json" "$d/upgrade-before.json"
    rc=0
    out=$(CODEX_HOME="$d/upgrade" "$script" --windows --launcher "$launcher" 2>&1) || rc=$?
    if [[ $rc -eq 0 && "$out" == *'updated'* && "$out" == *'/hooks'* ]]; then
        pass "register windows: upgrading a non-Windows registration reports updated and asks for re-trust"
    else
        fail "register windows: upgrade exit $rc or wrong verdict: $out"
    fi
    out=$(python3 - "$d/upgrade-before.json" "$d/upgrade/hooks.json" "$expected_bash" "$launcher" 2>&1 <<'PY'
import json, sys
before = json.load(open(sys.argv[1], encoding="utf-8"))
after = json.load(open(sys.argv[2], encoding="utf-8"))
entry = before["hooks"]["SessionStart"][1]["hooks"][1]
entry["commandWindows"] = '"%s" "%s"' % (sys.argv[3], sys.argv[4])
assert before == after, "upgrade changed more than adding commandWindows to our entry"
assert len(after["hooks"]["SessionStart"]) == 3, "group count changed"
print("OK")
PY
) || true
    if [[ "$out" == OK ]]; then
        pass "register windows: upgrade adds only commandWindows, preserving groups, order and other fields"
    else
        fail "register windows: upgrade changed unrelated JSON: $out"
    fi
    cp "$d/upgrade/hooks.json" "$d/upgrade-after.json"
    rc=0
    out=$(CODEX_HOME="$d/upgrade" "$script" --windows --launcher "$launcher" 2>&1) || rc=$?
    if [[ $rc -eq 0 && "$out" == *'already-registered'* ]] \
            && cmp -s "$d/upgrade-after.json" "$d/upgrade/hooks.json"; then
        pass "register windows: rerun after the upgrade is already-registered and byte-identical"
    else
        fail "register windows: rerun after the upgrade changed the file: $out"
    fi

    # 4. Off Windows nothing changes: no commandWindows is written. A real
    #    Git Bash run is Windows by definition, so skip there.
    case "$(uname -s)" in
        MINGW* | MSYS* | CYGWIN*)
            pass "register windows: (skipped) the non-Windows run is not meaningful under Git Bash"
            ;;
        *)
            rc=0
            out=$(CODEX_HOME="$d/plain" "$script" 2>&1) || rc=$?
            result=$(python3 "$helper" "$d/plain/hooks.json" - - 2>&1) || true
            if [[ $rc -eq 0 && "$result" == OK ]]; then
                pass "register windows: a non-Windows run writes no commandWindows"
            else
                fail "register windows: non-Windows run exit $rc — $result"
            fi
            cp "$d/plain/hooks.json" "$d/plain-before.json"
            CODEX_HOME="$d/plain" "$script" >/dev/null 2>&1 || true
            if cmp -s "$d/plain-before.json" "$d/plain/hooks.json"; then
                pass "register windows: a non-Windows rerun leaves the file untouched"
            else
                fail "register windows: a non-Windows rerun rewrote the file"
            fi
            ;;
    esac

    # 5. CODEX_HOOK_GIT_BASH is respected.
    rc=0
    out=$(CODEX_HOOK_GIT_BASH='D:\Tools\Git\bin\bash.exe' CODEX_HOME="$d/override" "$script" --windows --launcher "$launcher" 2>&1) || rc=$?
    result=$(python3 "$helper" "$d/override/hooks.json" 'D:\Tools\Git\bin\bash.exe' "$launcher" 2>&1) || true
    if [[ $rc -eq 0 && "$result" == OK ]]; then
        pass "register windows: CODEX_HOOK_GIT_BASH overrides the Git Bash path"
    else
        fail "register windows: override exit $rc — $result $out"
    fi

    # 6. A Git Bash path that cygpath shows is absent is refused (exit 5), and
    #    nothing is written. cygpath is stubbed so this runs on any machine.
    cat > "$d/stub/cygpath" <<'SH'
#!/usr/bin/env bash
echo "/nonexistent/git/bin/bash.exe"
SH
    chmod +x "$d/stub/cygpath"
    rc=0
    out=$(PATH="$d/stub:$PATH" CODEX_HOME="$d/nobash" "$script" --windows --launcher "$launcher" 2>&1) || rc=$?
    if [[ $rc -eq 5 && "$out" == *'refused-no-git-bash'* && ! -e "$d/nobash/hooks.json" ]]; then
        pass "register windows: an absent Git Bash is refused with exit 5 and nothing written"
    else
        fail "register windows: absent Git Bash exit $rc, file=$(ls "$d/nobash"): $out"
    fi

    # 7. A foreign commandWindows is the operator's: left byte-identical.
    mkdir -p "$d/foreign"
    python3 - "$d/fresh/hooks.json" "$d/foreign/hooks.json" <<'PY'
import json, sys
doc = json.load(open(sys.argv[1], encoding="utf-8"))
doc["hooks"]["SessionStart"][0]["hooks"][0]["commandWindows"] = "C:\\mine\\run.cmd"
json.dump(doc, open(sys.argv[2], "w", encoding="utf-8"), indent=2)
PY
    cp "$d/foreign/hooks.json" "$d/foreign-before.json"
    rc=0
    out=$(CODEX_HOME="$d/foreign" "$script" --windows --launcher "$launcher" 2>&1) || rc=$?
    if [[ $rc -eq 0 && "$out" == *'already-registered'* ]] \
            && cmp -s "$d/foreign-before.json" "$d/foreign/hooks.json"; then
        pass "register windows: a commandWindows that differs from ours is left alone"
    else
        fail "register windows: a foreign commandWindows was changed: $out"
    fi

    # 7b. With no --launcher the default is the per-user launcher under
    #     XDG_DATA_HOME (no cygpath here, so it is written as found); with none
    #     installed the registration is refused with exit 6, before Windows
    #     handling, and nothing is written.
    rc=0
    out=$(CODEX_HOME="$d/default" "$script" --windows 2>&1) || rc=$?
    result=$(python3 "$helper" "$d/default/hooks.json" "$expected_bash" "$XDG_DATA_HOME/fleet-guidance/codex-session-start.sh" 2>&1) || true
    if [[ $rc -eq 0 && "$result" == OK ]]; then
        pass "register windows: the default launcher is the per-user one under XDG_DATA_HOME"
    else
        fail "register windows: default launcher exit $rc — $result $out"
    fi
    rc=0
    out=$(XDG_DATA_HOME="$d/none" CODEX_HOME="$d/nolauncher" "$script" --windows 2>&1) || rc=$?
    if [[ $rc -eq 6 && "$out" == *'refused-no-launcher'* && ! -e "$d/nolauncher/hooks.json" ]]; then
        pass "register windows: an uninstalled default launcher is refused with exit 6"
    else
        fail "register windows: uninstalled launcher exit $rc, file=$(ls "$d/nolauncher"): $out"
    fi

    # 8. A launcher path carrying a cmd metacharacter is refused, nothing written.
    mkdir -p "$d/meta"
    rc=0
    out=$(CODEX_HOME="$d/meta" "$script" --windows --launcher 'D:/a&b/codex-session-start.sh' 2>&1) || rc=$?
    if [[ $rc -eq 5 && "$out" == *'refused-no-git-bash'* && ! -e "$d/meta/hooks.json" ]]; then
        pass "register windows: a launcher path with a cmd metacharacter is refused with exit 5"
    else
        fail "register windows: metacharacter path exit $rc, file=$(ls "$d/meta"): $out"
    fi
}

# The registered command must find the launcher where setup.sh --owner-machine
# installs it: under an absolute XDG_DATA_HOME, else $HOME/.local/share (a
# relative XDG_DATA_HOME is ignored, as setup.sh ignores it), pass its stdout
# through untouched, and exit 0 silently when the launcher is gone.
test_register_codex_hook_command_runs_the_launcher() {
    echo ""
    echo "TEST: registered Codex command runs the per-user launcher"
    local script="$REPO_ROOT/scripts/register-codex-hook.sh"
    local d="$TEST_DIR/codexhook-command" cmd out rc
    rm -rf "$d"
    mkdir -p "$d/codex" "$d/xdg dir/fleet-guidance" "$d/home/.local/share/fleet-guidance" "$d/cwd" "$d/codex2"
    printf '#!/usr/bin/env bash\necho "xdg-launcher args=[$*]"\n' > "$d/xdg dir/fleet-guidance/codex-session-start.sh"
    printf '#!/usr/bin/env bash\necho "home-launcher"\n' > "$d/home/.local/share/fleet-guidance/codex-session-start.sh"
    # The absolute path (here with a space in it) is fixed when registering, so
    # the command works from an environment with no XDG_DATA_HOME and another HOME.
    HOME="$d/home" XDG_DATA_HOME="$d/xdg dir" CODEX_HOME="$d/codex" "$script" >/dev/null 2>&1 || true
    cmd=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1], encoding="utf-8"))["hooks"]["SessionStart"][0]["hooks"][0]["command"])' "$d/codex/hooks.json")
    out=$(cd "$d/cwd" && env -i PATH="$PATH" HOME="$d/none" sh -c "$cmd" 2>&1)
    [[ "$out" == "xdg-launcher args=[]" ]] \
        && pass "registered command: the baked-in launcher path runs from any environment, spaces included" \
        || fail "registered command: baked path branch wrong: $out"
    HOME="$d/home" XDG_DATA_HOME="relative/data" CODEX_HOME="$d/codex2" "$script" >/dev/null 2>&1 || true
    cmd=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1], encoding="utf-8"))["hooks"]["SessionStart"][0]["hooks"][0]["command"])' "$d/codex2/hooks.json")
    out=$(cd "$d/cwd" && env -i PATH="$PATH" HOME="$d/none" sh -c "$cmd" 2>&1)
    [[ "$out" == "home-launcher" ]] \
        && pass "registered command: a relative XDG_DATA_HOME is ignored at registration for \$HOME/.local/share" \
        || fail "registered command: relative XDG branch wrong: $out"
    rm -f "$d/home/.local/share/fleet-guidance/codex-session-start.sh"
    rc=0
    out=$(cd "$d/cwd" && env -i PATH="$PATH" HOME="$d/none" sh -c "$cmd" 2>&1) || rc=$?
    [[ $rc -eq 0 && -z "$out" ]] \
        && pass "registered command: with the launcher gone it exits 0 silently" \
        || fail "registered command: expected silence, rc=$rc: $out"
}

# base.md opens with a repo-file header ("# AGENTS.md" plus "Edit only below
# the `## Repo-specific additions` header"), true in a full-mode repo file and
# false in user memory. The hook drops exactly that prefix when it delivers;
# anything else is delivered verbatim. The real payload leg is what keeps the
# hook's copy of the header in step with base.md: if base.md's header changes
# and the hook's does not, that leg fails.
test_fleet_memory_repo_header() {
    echo ""
    echo "TEST: fleet-memory.sh drops the repo-only header from user memory"

    local hook="$REPO_ROOT/.claude/hooks/fleet-memory.sh"
    local d="$TEST_DIR/fleetmem-header"
    mkdir -p "$d/cfg" "$d/codex"
    local -x CODEX_HOME="$d/no-codex-in-this-lane"
    local payload="$d/payload.md"
    printf '%s\n' '# AGENTS.md' '' \
        '> **Managed by [`_agent-guidance`].**' \
        '> Edit only below the `## Repo-specific additions` header.' \
        '> Everything above it will be overwritten on the next sync.' '' \
        'The canary is SLATE-WREN-47.' > "$payload"
    local dest="$d/cfg/CLAUDE.md" line

    CLAUDE_CONFIG_DIR="$d/cfg" FLEET_GUIDANCE_PAYLOAD="$payload" bash "$hook" > "$d/out" 2>&1
    assert_contains "$d/out" "fleet-guidance: installed" "repo header: hook reports installed"
    assert_contains "$dest" "SLATE-WREN-47" "repo header: guidance body delivered"
    assert_not_contains "$dest" "Repo-specific additions" "repo header: 'Edit only below' notice not delivered"
    assert_not_contains "$dest" "Managed by [" "repo header: 'Managed by' notice not delivered"
    line="$(grep -A1 '^<!-- fleet-guidance-delivered: ' "$dest" | tail -1)"
    [[ "$line" == "The canary is SLATE-WREN-47." ]] \
        && pass "repo header: block body starts at the first guidance line" \
        || fail "repo header: block body starts with '$line'"

    # A payload that merely mentions the header later is delivered verbatim.
    printf 'The canary is SLATE-WREN-48.\n# AGENTS.md\n' > "$payload"
    CLAUDE_CONFIG_DIR="$d/cfg" FLEET_GUIDANCE_PAYLOAD="$payload" bash "$hook" >/dev/null 2>&1
    assert_contains "$dest" "# AGENTS.md" "repo header: non-prefix text is delivered verbatim"

    # The real payload: its header must match the hook's copy.
    rm -f "$dest"
    CLAUDE_CONFIG_DIR="$d/cfg" FLEET_GUIDANCE_OWNER=1 FLEET_GUIDANCE_PAYLOAD="$REPO_ROOT/agents-md/base.md" bash "$hook" >/dev/null 2>&1
    assert_contains "$dest" "Only what is **specific to this account" "repo header: real payload body delivered"
    assert_not_contains "$dest" "Edit only below" "repo header: real payload's repo-only notice not delivered"
    # The transcript-count marker sits right after the header, so stripping
    # the header must leave it as the block body's first line: Claude Code's
    # transcript drops HTML comments, so this visible line is what the
    # guidance-load Stop hook counts.
    line="$(grep -A1 '^<!-- fleet-guidance-delivered: ' "$dest" | tail -1)"
    [[ "$line" == "guidance-marker: fleet-full (transcript counts use this line; keep it)" ]] \
        && pass "repo header: real payload's fleet-full marker survives as the first body line" \
        || fail "repo header: real payload's body starts with '$line', not the fleet-full marker"

    # Codex Cloud writes the same block through its own path.
    CODEX_HOME="$d/codex" FLEET_GUIDANCE_RECEIPT=0 FLEET_GUIDANCE_PAYLOAD="$REPO_ROOT/agents-md/base.md" bash "$hook" --codex-cloud > "$d/out-cloud" 2>&1
    assert_contains "$d/out-cloud" "fleet-guidance: installed" "repo header: Codex Cloud reports installed"
    assert_contains "$d/codex/AGENTS.md" "Only what is **specific to this account" "repo header: Codex Cloud body delivered"
    assert_not_contains "$d/codex/AGENTS.md" "Edit only below" "repo header: Codex Cloud drops the repo-only notice"
}

# Run the workspace command that drove fleet-memory.sh --workspace before the
# registration moved to the launcher (ADR 0043), so the mode keeps its tests.
# Fixture repos are fresh git init repositories with no remote and fixed commit
# dates; their payload stamps do not depend on the machine's clock.
test_fleet_memory_workspace() {
    echo ""
    echo "TEST: fleet-memory.sh --workspace command (multi-repo parent)"
    local d="$TEST_DIR/fleet-workspace"
    local parent="$d/parent" empty="$d/empty" registered_command out rc
    local repo hook="$REPO_ROOT/.claude/hooks/fleet-memory.sh"
    mkdir -p "$parent/alpha/.claude/hooks" "$parent/beta/.claude/hooks" \
        "$empty" "$d/register-home"
    # ADR 0043: the registered Codex command no longer runs a repo's hook, but
    # fleet-memory.sh keeps its --workspace mode, so the command that used to
    # drive it is spelled out here.
    registered_command='r="$(git rev-parse --show-toplevel 2>/dev/null)"; h="$r/.claude/hooks/fleet-memory.sh"; [ -n "$r" ] && [ -f "$h" ] && exec bash "$h"; for h in ./*/.claude/hooks/fleet-memory.sh; do grep -q -e --workspace "$h" 2>/dev/null && exec bash "$h" --workspace "$PWD"; done; exit 0'
    for repo in alpha beta; do
        git init -q "$parent/$repo"
        git -C "$parent/$repo" config --local user.name 'Fleet fixture'
        git -C "$parent/$repo" config --local user.email 'fleet@example.com'
        git -C "$parent/$repo" config --local commit.gpgsign false
        cp "$hook" "$parent/$repo/.claude/hooks/fleet-memory.sh"
        printf '# %s repo instructions\n' "$repo" > "$parent/$repo/AGENTS.md"
        printf '%s PAYLOAD\n' "${repo^^}" > "$parent/$repo/.claude/hooks/fleet-guidance.md"
        git -C "$parent/$repo" add AGENTS.md .claude/hooks/fleet-memory.sh \
            .claude/hooks/fleet-guidance.md
        if [[ "$repo" == alpha ]]; then
            GIT_AUTHOR_DATE='@1700000000 +0000' GIT_COMMITTER_DATE='@1700000000 +0000' \
                git -C "$parent/$repo" commit -qm 'alpha fixture'
        else
            GIT_AUTHOR_DATE='@1700000100 +0000' GIT_COMMITTER_DATE='@1700000100 +0000' \
                git -C "$parent/$repo" commit -qm 'beta fixture'
        fi
    done

    workspace_run() {
        local cwd="$1" cfg="$2" codex="$3"
        mkdir -p "$cfg" "$codex"
        (cd "$cwd" && env -u FLEET_GUIDANCE_SKIP -u FLEET_GUIDANCE_PAYLOAD \
            FLEET_GUIDANCE_OWNER=1 CLAUDE_CONFIG_DIR="$cfg" CODEX_HOME="$codex" \
            bash -c "$registered_command")
    }
    rc=0
    out=$(workspace_run "$parent" "$d/normal-cfg" "$d/normal-codex" 2>&1) || rc=$?
    printf '%s\n' "$out" > "$d/normal.out"
    if [[ $rc -eq 0 && "$(wc -l < "$d/normal.out")" -eq 2 \
            && "$(sed -n '2p' "$d/normal.out")" == "fleet-workspace: $parent is a multi-repo parent; this session loaded no repo's own AGENTS.md (Codex reads them only from the launch directory's git root down). Before working in a repo, read its AGENTS.md: alpha, beta" ]]; then
        pass 'fleet workspace 2a: parent reports both repo instructions on exactly its second line'
    else
        fail "fleet workspace 2a: parent output/exit differs: $rc: $out"
    fi
    assert_contains "$d/normal-codex/AGENTS.md" 'BETA PAYLOAD' \
        'fleet workspace 2a: newer child payload reaches Codex'
    assert_not_contains "$d/normal-codex/AGENTS.md" 'ALPHA PAYLOAD' \
        'fleet workspace 2a: older child payload does not replace newer'
    rc=0
    out=$(workspace_run "$parent" "$d/normal-cfg" "$d/normal-codex" 2>&1) || rc=$?
    if [[ $rc -eq 0 && "$out" == fleet-guidance:\ current* \
            && "$(printf '%s\n' "$out" | wc -l)" -eq 2 \
            && "${out#*$'\n'}" == fleet-workspace:* ]]; then
        pass 'fleet workspace: current verdict still lists repo instructions'
    else
        fail "fleet workspace: current output/exit differs: $rc: $out"
    fi

    mkdir -p "$d/degraded-cfg" "$d/degraded-codex/AGENTS.override.md"
    rc=0
    out=$(workspace_run "$parent" "$d/degraded-cfg" "$d/degraded-codex" 2>&1) || rc=$?
    if [[ $rc -eq 0 && "$out" == fleet-guidance:\ DEGRADED* \
            && "$(printf '%s\n' "$out" | wc -l)" -eq 2 \
            && "${out#*$'\n'}" == fleet-workspace:* ]]; then
        pass 'fleet workspace: DEGRADED verdict still lists repo instructions'
    else
        fail "fleet workspace: DEGRADED output/exit differs: $rc: $out"
    fi

    # Make the legacy hook FIRST in sorted path order. The registered command
    # must skip it and run Alpha, whose selector must still inspect the newer
    # payload in the legacy child.
    mv "$parent/beta" "$parent/00-beta"
    printf '#!/usr/bin/env bash\nexit 99\n' > "$parent/00-beta/.claude/hooks/fleet-memory.sh"
    rc=0
    out=$(workspace_run "$parent" "$d/oldhook-cfg" "$d/oldhook-codex" 2>&1) || rc=$?
    printf '%s\n' "$out" > "$d/oldhook.out"
    if [[ $rc -eq 0 && "$(wc -l < "$d/oldhook.out")" -eq 2 ]]; then
        pass 'fleet workspace 2b: capable child runs when newer child has a legacy hook'
    else
        fail "fleet workspace 2b: no capable hook ran: $rc: $out"
    fi
    assert_contains "$d/oldhook-codex/AGENTS.md" 'BETA PAYLOAD' \
        'fleet workspace 2b: capable hook still selects newer legacy child payload'
    mv "$parent/00-beta" "$parent/beta"

    mkdir -p "$parent/alpha/subdir"
    for repo in "$parent/alpha" "$parent/alpha/subdir"; do
        rc=0
        out=$(workspace_run "$repo" "$d/child-${repo##*/}-cfg" \
            "$d/child-${repo##*/}-codex" 2>&1) || rc=$?
        if [[ $rc -eq 0 && "$out" == fleet-guidance:* \
                && "$(printf '%s\n' "$out" | wc -l)" -eq 1 ]]; then
            pass "fleet workspace 2c: $repo uses one-line normal mode"
        else
            fail "fleet workspace 2c: $repo output/exit differs: $rc: $out"
        fi
    done

    rc=0
    out=$(workspace_run "$empty" "$d/empty-cfg" "$d/empty-codex" 2>&1) || rc=$?
    if [[ $rc -eq 0 && -z "$out" ]]; then
        pass 'fleet workspace 2d: directory without fleet children is silent'
    else
        fail "fleet workspace 2d: expected silent exit 0, got $rc: $out"
    fi

    # Use a new, EMPTY Codex home: preexisting global guidance would mask the
    # exact parent-launch gap this regression test needs to detect.
    mkdir -p "$d/virgin-codex"
    rc=0
    out=$(workspace_run "$parent" "$d/virgin-cfg" "$d/virgin-codex" 2>&1) || rc=$?
    if [[ $rc -eq 0 && -f "$d/virgin-codex/AGENTS.md" ]] \
            && grep -qF 'BETA PAYLOAD' "$d/virgin-codex/AGENTS.md"; then
        pass 'fleet workspace 2e: empty Codex home receives guidance from parent launch'
    else
        fail "fleet workspace 2e: empty Codex home has no guidance: $rc: $out"
    fi

    rc=0
    out=$(CLAUDE_CONFIG_DIR="$d/invalid-cfg" CODEX_HOME="$d/invalid-codex" \
        FLEET_GUIDANCE_OWNER=1 bash "$hook" --workspace "$d/missing" 2>&1) || rc=$?
    if [[ $rc -eq 2 && "$out" == 'fleet-guidance: DEGRADED'* ]]; then
        pass 'fleet workspace: nonexistent directory exits 2 with DEGRADED usage line'
    else
        fail "fleet workspace: nonexistent directory exit/output differs: $rc: $out"
    fi

    rc=0
    out=$(cd "$parent" && FLEET_GUIDANCE_SKIP=1 \
        CLAUDE_CONFIG_DIR="$d/normal-cfg" CODEX_HOME="$d/normal-codex" \
        bash -c "$registered_command" 2>&1) || rc=$?
    printf '%s\n' "$out" > "$d/skip.out"
    if [[ $rc -eq 0 && "$out" == fleet-guidance:\ skipped* \
            && "$(wc -l < "$d/skip.out")" -eq 2 \
            && "$(sed -n '2p' "$d/skip.out")" == fleet-workspace:* \
            && "$out" == *'alpha, beta'* \
            && -f "$d/normal-codex/AGENTS.md" ]] \
            && ! grep -qF 'BEGIN FLEET GUIDANCE' "$d/normal-codex/AGENTS.md"; then
        pass 'fleet workspace: FLEET_GUIDANCE_SKIP still lists both repo instructions'
    else
        fail "fleet workspace: skip output/exit differs: $rc: $out"
    fi

    rc=0
    out=$(cd "$parent" && FLEET_GUIDANCE_SKIP=1 \
        CLAUDE_CONFIG_DIR="$d/normal-cfg" CODEX_HOME="$d/normal-codex" \
        bash -c "$registered_command" 2>&1) || rc=$?
    if [[ $rc -eq 0 && "$out" == fleet-guidance:\ skipped* \
            && "$(printf '%s\n' "$out" | wc -l)" -eq 2 \
            && "${out#*$'\n'}" == fleet-workspace:* ]]; then
        pass 'fleet workspace: skip with no block still lists repo instructions'
    else
        fail "fleet workspace: skip with no block output/exit differs: $rc: $out"
    fi

    mkdir -p "$d/skip-broken-cfg" "$d/skip-broken-codex/AGENTS.md"
    rc=0
    out=$(cd "$parent" && FLEET_GUIDANCE_SKIP=1 \
        CLAUDE_CONFIG_DIR="$d/skip-broken-cfg" CODEX_HOME="$d/skip-broken-codex" \
        bash -c "$registered_command" 2>&1) || rc=$?
    if [[ $rc -eq 0 && "$out" == fleet-guidance:\ DEGRADED* \
            && "$(printf '%s\n' "$out" | wc -l)" -eq 2 \
            && "${out#*$'\n'}" == fleet-workspace:* ]]; then
        pass 'fleet workspace: degraded skip still lists repo instructions'
    else
        fail "fleet workspace: degraded skip output/exit differs: $rc: $out"
    fi

    # Equal committed delivery stamps choose the first candidate path. The
    # later commit below intentionally uses an earlier fixed clock value.
    printf 'BETA TIE PAYLOAD\n' > "$parent/beta/.claude/hooks/fleet-guidance.md"
    git -C "$parent/beta" add .claude/hooks/fleet-guidance.md
    GIT_AUTHOR_DATE='@1700000000 +0000' GIT_COMMITTER_DATE='@1700000000 +0000' \
        git -C "$parent/beta" commit -qm 'tie stamp fixture'
    rc=0
    out=$(workspace_run "$parent" "$d/tie-cfg" "$d/tie-codex" 2>&1) || rc=$?
    if [[ $rc -eq 0 && -f "$d/tie-codex/AGENTS.md" ]] \
            && grep -qF 'ALPHA PAYLOAD' "$d/tie-codex/AGENTS.md"; then
        pass 'fleet workspace: tied payload stamps choose first sorted child'
    else
        fail "fleet workspace: tied stamp selected wrong child: $rc: $out"
    fi

    # With no child payload, workspace mode falls back to the hook's PAYLOAD
    # (here FLEET_GUIDANCE_PAYLOAD, the real base.md: ADR 0043 removed the copy
    # that used to sit beside this repo's hook).
    mv "$parent/alpha/.claude/hooks/fleet-guidance.md" "$d/alpha-payload.saved"
    mv "$parent/beta/.claude/hooks/fleet-guidance.md" "$d/beta-payload.saved"
    mkdir -p "$d/fallback-cfg" "$d/fallback-codex"
    rc=0
    out=$(CLAUDE_CONFIG_DIR="$d/fallback-cfg" CODEX_HOME="$d/fallback-codex" \
        FLEET_GUIDANCE_OWNER=1 FLEET_GUIDANCE_PAYLOAD="$REPO_ROOT/agents-md/base.md" bash "$hook" --workspace "$parent" 2>&1) || rc=$?
    local source_version
    source_version=$(sha256sum "$REPO_ROOT/agents-md/base.md")
    source_version=${source_version:0:8}
    if [[ $rc -eq 0 && -f "$d/fallback-codex/AGENTS.md" ]] \
            && grep -qF "fleet-guidance-version: $source_version" "$d/fallback-codex/AGENTS.md" \
            && [[ "$(printf '%s\n' "$out" | wc -l)" -eq 2 ]]; then
        pass 'fleet workspace: no child payload falls back to the hook payload'
    else
        fail "fleet workspace: fallback payload/output differs: $rc: $out"
    fi
    mv "$d/alpha-payload.saved" "$parent/alpha/.claude/hooks/fleet-guidance.md"
    mv "$d/beta-payload.saved" "$parent/beta/.claude/hooks/fleet-guidance.md"

    # A child with a .git FILE (separate git dir) still owns AGENTS.md, even
    # without a candidate payload. It joins the sorted inventory.
    mkdir -p "$parent/gamma"
    git init -q --separate-git-dir="$d/gamma-git" "$parent/gamma"
    printf '# gamma instructions\n' > "$parent/gamma/AGENTS.md"
    rc=0
    out=$(workspace_run "$parent" "$d/gitfile-cfg" "$d/gitfile-codex" 2>&1) || rc=$?
    if [[ $rc -eq 0 && "${out#*$'\n'}" == *'alpha, beta, gamma' ]]; then
        pass 'fleet workspace: .git file child joins sorted AGENTS.md inventory'
    else
        fail "fleet workspace: .git file child omitted: $rc: $out"
    fi
}

# ── fleet-memory.sh: the Codex destination ─────────────────────────────────
#
# The same marked block, to a SECOND surface: ~/.codex/AGENTS.md, Codex's
# GLOBAL user instructions, which are loaded by
# `codex-rs/codex-home/src/instructions/mod.rs` and — unlike a repo's own
# AGENTS.md — are not counted against `project_doc_max_bytes`. That is the
# whole reason the guidance goes there rather than into each repo's file: at
# ~50 kB it would blow a 32768-byte budget in every repo at once and silently
# evict each repo's own additions (docs/decisions/0012).
#
# What these guard is not "does it write a second file" but the three ways a
# second destination goes wrong: it gets created on a machine that does not
# want it, it fails and takes the FIRST destination down with it, or it fails
# silently. The last is why every leg checks the verdict line as well as the
# files.
# shellcheck disable=SC2088  # the tilde needles below are LITERAL: they are
# the verdict's own display text, not paths this test opens.
test_fleet_memory_codex() {
    echo ""
    echo "TEST: fleet-memory.sh (Codex global instructions)"

    local hook="$REPO_ROOT/.claude/hooks/fleet-memory.sh"
    local d="$TEST_DIR/fleetmem-codex"
    rm -rf "$d"
    mkdir -p "$d/cfg" "$d/codex"
    local payload="$d/payload.md"
    printf '# Fleet guidance\n\nThe canary is CODEX-IBIS-77.\n' > "$payload"

    local claude_dest="$d/cfg/CLAUDE.md"
    local codex_dest="$d/codex/AGENTS.md"
    local out rc

    # 1. Both surfaces in play.
    rm -f "$claude_dest" "$codex_dest"
    out="$(CLAUDE_CONFIG_DIR="$d/cfg" CODEX_HOME="$d/codex" \
           FLEET_GUIDANCE_PAYLOAD="$payload" bash "$hook" 2>&1)"; rc=$?
    printf '%s' "$out" > "$d/out_both"
    [[ $rc -eq 0 ]] && pass "fleet-memory (codex): a two-destination run exits 0" \
        || fail "fleet-memory (codex): a two-destination run exit $rc"
    assert_contains "$d/out_both" "fleet-guidance: installed" \
        "fleet-memory (codex): reports installed"
    assert_contains "$d/out_both" "~/.claude/CLAUDE.md, ~/.codex/AGENTS.md" \
        "fleet-memory (codex): the verdict names both destinations"
    assert_contains "$codex_dest" "CODEX-IBIS-77" \
        "fleet-memory (codex): the payload reaches Codex's global instructions"
    assert_contains "$codex_dest" "BEGIN FLEET GUIDANCE" \
        "fleet-memory (codex): the Codex copy is a MARKED block, not a bare dump"
    assert_contains "$claude_dest" "CODEX-IBIS-77" \
        "fleet-memory (codex): the Claude destination still got it too"

    # Byte-identical block on both surfaces — one payload, one version id —
    # but for the layout pointer, which only the Claude block carries (see
    # LAYOUT POINTER in fleet-memory.sh: Codex loads HTML comments as text).
    if cmp -s <(grep -v '^<!-- fleet-guidance-layout: ' "$claude_dest") "$codex_dest"; then
        pass "fleet-memory (codex): both destinations carry the identical block"
    else
        fail "fleet-memory (codex): the two destinations diverged"
    fi

    # A second run is `current` for both, and rewrites neither.
    local sum_before; sum_before="$(sha256sum "$codex_dest" | cut -d' ' -f1)"
    out="$(CLAUDE_CONFIG_DIR="$d/cfg" CODEX_HOME="$d/codex" \
           FLEET_GUIDANCE_PAYLOAD="$payload" bash "$hook" 2>&1)"
    printf '%s' "$out" > "$d/out_both2"
    assert_contains "$d/out_both2" "fleet-guidance: current" \
        "fleet-memory (codex): a second run reports current"
    assert_contains "$d/out_both2" "~/.codex/AGENTS.md" \
        "fleet-memory (codex): the current verdict names Codex too"
    if [[ "$sum_before" == "$(sha256sum "$codex_dest" | cut -d' ' -f1)" ]]; then
        pass "fleet-memory (codex): idempotent at the Codex destination"
    else
        fail "fleet-memory (codex): the second run changed the Codex file"
    fi

    # 2. NO ~/.codex — the machine that has never run Codex. Nothing is
    #    created there, and the verdict is exactly the single-destination line
    #    it was before this hook learned about Codex at all.
    mkdir -p "$d/cfg2"
    out="$(CLAUDE_CONFIG_DIR="$d/cfg2" CODEX_HOME="$d/no-codex-here" \
           FLEET_GUIDANCE_PAYLOAD="$payload" bash "$hook" 2>&1)"; rc=$?
    printf '%s' "$out" > "$d/out_nocodex"
    [[ $rc -eq 0 ]] && pass "fleet-memory (codex): a Codex-less machine exits 0" \
        || fail "fleet-memory (codex): a Codex-less machine exit $rc"
    if [[ -e "$d/no-codex-here" ]]; then
        fail "fleet-memory (codex): ~/.codex was CREATED on a machine that has no Codex"
    else
        pass "fleet-memory (codex): ~/.codex is never created"
    fi
    assert_contains "$d/out_nocodex" "~/.claude/CLAUDE.md" \
        "fleet-memory (codex): the verdict still names the Claude destination"
    assert_not_contains "$d/out_nocodex" "~/.codex/AGENTS.md" \
        "fleet-memory (codex): the verdict lists only destinations that were in play"

    # 3. FLEET_GUIDANCE_SKIP clears BOTH surfaces, and leaves the developer's
    #    own bytes exactly as they were. One flag, because the reason to opt
    #    out — user-level files are global on a durable machine — is the same
    #    reason on each.
    mkdir -p "$d/skipcfg" "$d/skipcodex"
    local skip_claude="$d/skipcfg/CLAUDE.md"
    local skip_codex="$d/skipcodex/AGENTS.md"
    printf '# My personal global instructions\n\nPrefer pnpm on this machine.\n' > "$skip_claude"
    printf '# My own Codex notes\n\nUse the repo formatter, not mine.\n' > "$skip_codex"
    cp "$skip_claude" "$d/skip-claude.orig"
    cp "$skip_codex" "$d/skip-codex.orig"
    CLAUDE_CONFIG_DIR="$d/skipcfg" CODEX_HOME="$d/skipcodex" \
        FLEET_GUIDANCE_PAYLOAD="$payload" bash "$hook" >/dev/null 2>&1
    assert_contains "$skip_codex" "CODEX-IBIS-77" \
        "fleet-memory (codex, skip): the block was installed first, so there is something to remove"
    out="$(CLAUDE_CONFIG_DIR="$d/skipcfg" CODEX_HOME="$d/skipcodex" \
           FLEET_GUIDANCE_PAYLOAD="$payload" FLEET_GUIDANCE_SKIP=1 bash "$hook" 2>&1)"; rc=$?
    printf '%s' "$out" > "$d/out_skip_both"
    [[ $rc -eq 0 ]] && pass "fleet-memory (codex, skip): exits 0" \
        || fail "fleet-memory (codex, skip): exit $rc"
    assert_contains "$d/out_skip_both" "skipped" "fleet-memory (codex, skip): announces itself"
    assert_contains "$d/out_skip_both" "~/.codex/AGENTS.md" \
        "fleet-memory (codex, skip): names the Codex destination it cleared"
    assert_not_contains "$skip_codex" "BEGIN FLEET GUIDANCE" \
        "fleet-memory (codex, skip): the block is gone from the Codex file"
    assert_not_contains "$skip_claude" "BEGIN FLEET GUIDANCE" \
        "fleet-memory (codex, skip): the block is gone from the Claude file"
    if cmp -s "$d/skip-claude.orig" "$skip_claude"; then
        pass "fleet-memory (codex, skip): the Claude file is byte-identical to before"
    else
        fail "fleet-memory (codex, skip): the Claude file changed beyond the block"
    fi
    if cmp -s "$d/skip-codex.orig" "$skip_codex"; then
        pass "fleet-memory (codex, skip): the Codex file is byte-identical to before"
    else
        fail "fleet-memory (codex, skip): the Codex file changed beyond the block"
    fi

    # 4. A broken CODEX destination must not cost the CLAUDE one its delivery,
    #    and must not be silent. Root can read anything, so this is skipped
    #    LOUDLY there rather than passing vacuously.
    if [[ "$(id -u)" -ne 0 ]]; then
        mkdir -p "$d/nrcfg" "$d/nrcodex"
        local nr_claude="$d/nrcfg/CLAUDE.md"
        local nr_codex="$d/nrcodex/AGENTS.md"
        rm -f "$nr_claude"
        printf 'PERSONAL CODEX CONTENT THAT MUST SURVIVE\n' > "$nr_codex"
        chmod 200 "$nr_codex"
        out="$(CLAUDE_CONFIG_DIR="$d/nrcfg" CODEX_HOME="$d/nrcodex" \
               FLEET_GUIDANCE_PAYLOAD="$payload" bash "$hook" 2>&1)"; rc=$?
        printf '%s' "$out" > "$d/out_nr_codex"
        chmod 600 "$nr_codex"
        [[ $rc -eq 0 ]] && pass "fleet-memory (codex, unreadable): still exits 0" \
            || fail "fleet-memory (codex, unreadable): exit $rc"
        if [[ "$(head -1 "$d/out_nr_codex")" == "fleet-guidance: DEGRADED"* ]]; then
            pass "fleet-memory (codex, unreadable): the verdict line starts DEGRADED"
        else
            fail "fleet-memory (codex, unreadable): the verdict is '$(head -1 "$d/out_nr_codex")'"
        fi
        assert_contains "$d/out_nr_codex" "$nr_codex" \
            "fleet-memory (codex, unreadable): the DEGRADED line names the Codex destination"
        assert_contains "$nr_codex" "PERSONAL CODEX CONTENT THAT MUST SURVIVE" \
            "fleet-memory (codex, unreadable): the unreadable file is NOT overwritten"
        # THE HALF THAT MATTERS MOST: the other destination was still written.
        assert_contains "$nr_claude" "CODEX-IBIS-77" \
            "fleet-memory (codex, unreadable): the Claude destination was delivered anyway"
    else
        echo "  SKIP: fleet-memory Codex unreadable-dest case (running as root; root bypasses it)"
    fi
}

# Delivery ordering is per global file. These fixture repos have fixed commit
# times, so stale and dirty checkouts do not depend on the test machine clock.
test_fleet_memory_freshness() {
    echo ""
    echo "TEST: fleet-memory.sh (delivery ordering and atomic targets)"
    local hook="$REPO_ROOT/.claude/hooks/fleet-memory.sh"
    local d="$TEST_DIR/fleetmem-freshness" repo="$TEST_DIR/fleetmem-freshness/repo"
    local old="$TEST_DIR/fleetmem-freshness/old" cfg="$TEST_DIR/fleetmem-freshness/cfg"
    local codex="$TEST_DIR/fleetmem-freshness/codex" out before rc
    mkdir -p "$repo" "$old" "$cfg" "$codex"
    git init -q "$repo"
    git -C "$repo" config user.name 'Fleet test'
    git -C "$repo" config user.email 'fleet@example.com'
    printf 'FIRST PAYLOAD\n' > "$repo/payload.md"
    git -C "$repo" add payload.md
    GIT_AUTHOR_DATE='@1700000000 +0000' GIT_COMMITTER_DATE='@1700000000 +0000' \
        git -C "$repo" commit -qm 'first fixture'
    run_freshness() {
        CLAUDE_CONFIG_DIR="$cfg" CODEX_HOME="$codex" \
            FLEET_GUIDANCE_PAYLOAD="$repo/payload.md" bash "$hook"
    }

    out="$(run_freshness)"; rc=$?
    [[ $rc -eq 0 ]] && pass 'fleet freshness: fresh run exits 0' || fail "fleet freshness: fresh exit $rc"
    printf '%s\n' "$out" > "$d/out"
    assert_contains "$cfg/CLAUDE.md" 'fleet-guidance-delivered: 1700000000' \
        'fleet freshness: committed payload uses commit time'
    assert_contains "$codex/AGENTS.md" 'fleet-guidance-delivered: 1700000000' \
        'fleet freshness: both destinations receive the stamp'
    cp "$codex/AGENTS.md" "$d/first.block"
    ln "$cfg/CLAUDE.md" "$d/first.hardlink"

    printf 'SECOND PAYLOAD\n' > "$repo/payload.md"
    git -C "$repo" add payload.md
    GIT_AUTHOR_DATE='@1700000100 +0000' GIT_COMMITTER_DATE='@1700000100 +0000' \
        git -C "$repo" commit -qm 'second fixture'
    out="$(run_freshness)"
    printf '%s\n' "$out" > "$d/newer.out"
    assert_contains "$d/newer.out" 'fleet-guidance: installed' \
        'fleet freshness: newer payload reports installed'
    assert_contains "$cfg/CLAUDE.md" 'SECOND PAYLOAD' 'fleet freshness: newer payload replaces old'
    assert_not_contains "$cfg/CLAUDE.md" 'FIRST PAYLOAD' 'fleet freshness: old payload removed'
    assert_contains "$cfg/CLAUDE.md" 'fleet-guidance-delivered: 1700000100' \
        'fleet freshness: newer commit time recorded'
    assert_contains "$d/first.hardlink" 'FIRST PAYLOAD' \
        'fleet freshness: replacement leaves old inode intact'

    git init -q "$old"
    git -C "$old" config user.name 'Fleet test'
    git -C "$old" config user.email 'fleet@example.com'
    printf 'FIRST PAYLOAD\n' > "$old/payload.md"
    git -C "$old" add payload.md
    GIT_AUTHOR_DATE='@1700000000 +0000' GIT_COMMITTER_DATE='@1700000000 +0000' \
        git -C "$old" commit -qm 'old fixture'
    cp "$cfg/CLAUDE.md" "$d/newer.before"
    out="$(CLAUDE_CONFIG_DIR="$cfg" CODEX_HOME="$codex" \
        FLEET_GUIDANCE_PAYLOAD="$old/payload.md" bash "$hook")"
    printf '%s\n' "$out" > "$d/stale.out"
    local newer_hash
    newer_hash="$(sha256sum "$repo/payload.md" | cut -c1-8)"
    cmp -s "$d/newer.before" "$cfg/CLAUDE.md" && pass 'fleet freshness: stale payload leaves bytes unchanged' \
        || fail 'fleet freshness: stale payload changed destination'
    [[ "$out" == "fleet-guidance: current ("* ]] \
        && pass 'fleet freshness: stale run has current verdict prefix' \
        || fail 'fleet freshness: stale run lacks current verdict prefix'
    assert_contains "$d/stale.out" "kept newer v$newer_hash at ~/.claude/CLAUDE.md" \
        'fleet freshness: stale run names exact newer version'
    assert_contains "$d/stale.out" '~/.claude/CLAUDE.md, v' \
        'fleet freshness: distinct kept destinations are both named'

    # Identical bytes committed later update only the ordering key, and a
    # return to the earlier checkout must leave the file byte-identical.
    printf 'SECOND PAYLOAD\n' > "$old/payload.md"
    git -C "$old" add payload.md
    GIT_AUTHOR_DATE='@1700000200 +0000' GIT_COMMITTER_DATE='@1700000200 +0000' \
        git -C "$old" commit -qm 'same bytes later'
    printf 'PERSONAL SUFFIX\n' >> "$cfg/CLAUDE.md"
    out="$(CLAUDE_CONFIG_DIR="$cfg" CODEX_HOME="$codex" \
        FLEET_GUIDANCE_PAYLOAD="$old/payload.md" bash "$hook")"
    printf '%s\n' "$out" > "$d/same-newer.out"
    assert_contains "$d/same-newer.out" 'fleet-guidance: current' \
        'fleet freshness: newer stamp on same hash reports current'
    assert_contains "$cfg/CLAUDE.md" 'fleet-guidance-delivered: 1700000200' \
        'fleet freshness: same-hash stamp advances'
    [[ "$(tail -1 "$cfg/CLAUDE.md")" == 'PERSONAL SUFFIX' ]] \
        && pass 'fleet freshness: stamp-only update preserves block position and suffix' \
        || fail 'fleet freshness: stamp-only update moved the personal suffix'
    cp "$cfg/CLAUDE.md" "$d/same.before"
    out="$(run_freshness)"
    cmp -s "$d/same.before" "$cfg/CLAUDE.md" && pass 'fleet freshness: older same hash is byte-identical' \
        || fail 'fleet freshness: older same hash rewrote the file'

    # Missing and malformed legacy stamps sort as zero. A valid decimal stamp
    # remains comparable even when it is too large for shell arithmetic.
    sed -i '/fleet-guidance-delivered:/d' "$cfg/CLAUDE.md"
    printf 'THIRD PAYLOAD\n' > "$repo/payload.md"
    git -C "$repo" add payload.md
    GIT_AUTHOR_DATE='@1700000300 +0000' GIT_COMMITTER_DATE='@1700000300 +0000' \
        git -C "$repo" commit -qm 'third fixture'
    out="$(run_freshness)"
    assert_contains "$cfg/CLAUDE.md" 'THIRD PAYLOAD' 'fleet freshness: legacy unstamped block replaced'
    sed -i 's/fleet-guidance-delivered: [0-9]*/fleet-guidance-delivered: invalid/' "$cfg/CLAUDE.md"
    printf 'FOURTH PAYLOAD\n' > "$repo/payload.md"
    git -C "$repo" add payload.md
    GIT_AUTHOR_DATE='@1700000400 +0000' GIT_COMMITTER_DATE='@1700000400 +0000' \
        git -C "$repo" commit -qm 'fourth fixture'
    out="$(run_freshness)"
    assert_contains "$cfg/CLAUDE.md" 'FOURTH PAYLOAD' 'fleet freshness: malformed stamp sorts as zero'
    sed -i 's/fleet-guidance-delivered: [0-9]*/fleet-guidance-delivered: 999999999999999999999999999999/' "$cfg/CLAUDE.md"
    cp "$cfg/CLAUDE.md" "$d/huge.before"
    out="$(run_freshness)"
    cmp -s "$d/huge.before" "$cfg/CLAUDE.md" && pass 'fleet freshness: huge decimal stamp compares safely' \
        || fail 'fleet freshness: huge decimal stamp was overwritten'

    printf 'OUTSIDE GIT\n' > "$d/outside.md"
    mkdir -p "$d/outside-cfg"
    out="$(CLAUDE_CONFIG_DIR="$d/outside-cfg" CODEX_HOME="$d/no-codex" \
        FLEET_GUIDANCE_PAYLOAD="$d/outside.md" bash "$hook")"
    assert_contains "$d/outside-cfg/CLAUDE.md" 'fleet-guidance-delivered: 0' \
        'fleet freshness: outside-git payload installs with zero stamp'
    cp "$codex/AGENTS.md" "$d/codex.before"
    out="$(CLAUDE_CONFIG_DIR="$cfg" CODEX_HOME="$codex" \
        FLEET_GUIDANCE_PAYLOAD="$d/outside.md" bash "$hook")"
    cmp -s "$d/codex.before" "$codex/AGENTS.md" \
        && pass 'fleet freshness: outside-git payload cannot replace stamped content' \
        || fail 'fleet freshness: outside-git payload replaced stamped content'

    printf 'DIRTY PAYLOAD\n' > "$repo/payload.md"
    touch -d '@1700000500' "$repo/payload.md"
    out="$(run_freshness)"
    assert_contains "$codex/AGENTS.md" 'fleet-guidance-delivered: 1700000500' \
        'fleet freshness: dirty payload uses fixed mtime'
    printf 'UNTRACKED PAYLOAD\n' > "$repo/untracked.md"
    touch -d '@1700000550' "$repo/untracked.md"
    mkdir -p "$d/untracked-cfg"
    out="$(CLAUDE_CONFIG_DIR="$d/untracked-cfg" CODEX_HOME="$d/no-codex" \
        FLEET_GUIDANCE_PAYLOAD="$repo/untracked.md" bash "$hook")"
    assert_contains "$d/untracked-cfg/CLAUDE.md" 'fleet-guidance-delivered: 1700000550' \
        'fleet freshness: untracked payload uses fixed mtime'

    # One stale destination and one writable destination make an installed
    # verdict; two distinct newer versions must both appear in a current one.
    mkdir -p "$d/mixed-cfg" "$d/mixed-codex"
    cp "$cfg/CLAUDE.md" "$d/mixed-cfg/CLAUDE.md"
    cp "$d/first.block" "$d/mixed-codex/AGENTS.md"
    cp "$d/mixed-cfg/CLAUDE.md" "$d/mixed-claude.before"
    local fourth_hash first_hash local_hash local_bytes expected
    fourth_hash="$(git -C "$repo" show HEAD:payload.md | sha256sum | cut -c1-8)"
    local_hash="$(sha256sum "$old/payload.md" | cut -c1-8)"
    local_bytes="$(wc -c < "$old/payload.md" | tr -d ' ')"
    out="$(CLAUDE_CONFIG_DIR="$d/mixed-cfg" CODEX_HOME="$d/mixed-codex" \
        FLEET_GUIDANCE_PAYLOAD="$old/payload.md" bash "$hook")"
    printf '%s\n' "$out" > "$d/mixed.out"
    assert_contains "$d/mixed.out" 'fleet-guidance: installed' \
        'fleet freshness: mixed kept and written reports installed'
    cmp -s "$d/mixed-claude.before" "$d/mixed-cfg/CLAUDE.md" \
        && pass 'fleet freshness: mixed run retains newer Claude bytes' \
        || fail 'fleet freshness: mixed run changed newer Claude bytes'
    assert_contains "$d/mixed-codex/AGENTS.md" 'fleet-guidance-delivered: 1700000200' \
        'fleet freshness: mixed run advances older Codex destination'
    expected="fleet-guidance: installed (v$local_hash, $local_bytes bytes) -> ~/.codex/AGENTS.md; kept newer v$fourth_hash at ~/.claude/CLAUDE.md — this checkout's payload is older, pull it to refresh"
    if [[ "$out" == "$expected" ]]; then
        pass 'fleet freshness: mixed verdict names only local Codex and exact newer Claude'
    else
        fail "fleet freshness: mixed verdict names only local Codex and exact newer Claude — got '$out'"
    fi

    mkdir -p "$d/opposite-cfg" "$d/opposite-codex"
    cp "$d/first.block" "$d/opposite-cfg/CLAUDE.md"
    cp "$d/mixed-claude.before" "$d/opposite-codex/AGENTS.md"
    cp "$d/opposite-codex/AGENTS.md" "$d/opposite-codex.before"
    out="$(CLAUDE_CONFIG_DIR="$d/opposite-cfg" CODEX_HOME="$d/opposite-codex" \
        FLEET_GUIDANCE_PAYLOAD="$old/payload.md" bash "$hook")"
    expected="fleet-guidance: installed (v$local_hash, $local_bytes bytes) -> ~/.claude/CLAUDE.md; kept newer v$fourth_hash at ~/.codex/AGENTS.md — this checkout's payload is older, pull it to refresh"
    if [[ "$out" == "$expected" ]]; then
        pass 'fleet freshness: opposite mixed verdict names only local Claude and newer Codex'
    else
        fail "fleet freshness: opposite mixed verdict names only local Claude and newer Codex — got '$out'"
    fi
    assert_contains "$d/opposite-cfg/CLAUDE.md" 'fleet-guidance-delivered: 1700000200' \
        'fleet freshness: opposite mixed run advances Claude'
    cmp -s "$d/opposite-codex.before" "$d/opposite-codex/AGENTS.md" \
        && pass 'fleet freshness: opposite mixed run keeps Codex bytes' \
        || fail 'fleet freshness: opposite mixed run changed newer Codex bytes'

    mkdir -p "$d/current-cfg" "$d/current-codex"
    cp "$d/first.block" "$d/current-cfg/CLAUDE.md"
    cp "$d/mixed-codex/AGENTS.md" "$d/current-codex/AGENTS.md"
    out="$(CLAUDE_CONFIG_DIR="$d/current-cfg" CODEX_HOME="$d/current-codex" \
        FLEET_GUIDANCE_PAYLOAD="$old/payload.md" bash "$hook")"
    expected="fleet-guidance: installed (v$local_hash, $local_bytes bytes) -> ~/.claude/CLAUDE.md, ~/.codex/AGENTS.md"
    if [[ "$out" == "$expected" ]]; then
        pass 'fleet freshness: installed verdict includes both written and current local labels'
    else
        fail "fleet freshness: installed verdict includes both written and current local labels — got '$out'"
    fi

    cp "$d/first.block" "$d/mixed-codex/AGENTS.md"
    sed -i 's/fleet-guidance-delivered: [0-9]*/fleet-guidance-delivered: 1700000600/' \
        "$d/mixed-codex/AGENTS.md"
    out="$(CLAUDE_CONFIG_DIR="$d/mixed-cfg" CODEX_HOME="$d/mixed-codex" \
        FLEET_GUIDANCE_PAYLOAD="$old/payload.md" bash "$hook")"
    printf '%s\n' "$out" > "$d/two-kept.out"
    # The saved first block carries its payload's version marker.
    first_hash="$(sed -n 's/^<!-- fleet-guidance-version: \([0-9a-f]*\) -->$/\1/p' "$d/first.block")"
    assert_contains "$d/two-kept.out" "v$fourth_hash at ~/.claude/CLAUDE.md" \
        'fleet freshness: first distinct kept hash is named'
    assert_contains "$d/two-kept.out" "v$first_hash at ~/.codex/AGENTS.md" \
        'fleet freshness: second distinct kept hash is named'

    # A nonempty override is Codex's effective file; an empty one falls back.
    mkdir -p "$d/override-cfg" "$d/override-codex"
    printf 'AGENTS PERSONAL\n' > "$d/override-codex/AGENTS.md"
    printf 'OVERRIDE PERSONAL\n' > "$d/override-codex/AGENTS.override.md"
    out="$(CLAUDE_CONFIG_DIR="$d/override-cfg" CODEX_HOME="$d/override-codex" \
        FLEET_GUIDANCE_PAYLOAD="$repo/payload.md" bash "$hook")"
    printf '%s\n' "$out" > "$d/override.out"
    assert_contains "$d/override.out" '~/.codex/AGENTS.override.md' \
        'fleet freshness: nonempty override gets canonical label'
    assert_contains "$d/override-codex/AGENTS.override.md" 'DIRTY PAYLOAD' \
        'fleet freshness: nonempty override receives payload'
    [[ "$(cat "$d/override-codex/AGENTS.md")" == 'AGENTS PERSONAL' ]] \
        && pass 'fleet freshness: inactive AGENTS.md stays untouched' \
        || fail 'fleet freshness: inactive AGENTS.md changed'
    : > "$d/override-codex/AGENTS.override.md"
    out="$(CLAUDE_CONFIG_DIR="$d/override-cfg" CODEX_HOME="$d/override-codex" \
        FLEET_GUIDANCE_PAYLOAD="$repo/payload.md" bash "$hook")"
    assert_contains "$d/override-codex/AGENTS.md" 'DIRTY PAYLOAD' \
        'fleet freshness: empty override falls back to AGENTS.md'
    printf 'OVERRIDE PERSONAL\n' > "$d/override-codex/AGENTS.override.md"
    out="$(CLAUDE_CONFIG_DIR="$d/override-cfg" CODEX_HOME="$d/override-codex" \
        FLEET_GUIDANCE_PAYLOAD="$repo/payload.md" bash "$hook")"
    ln "$d/override-codex/AGENTS.override.md" "$d/override.snapshot"
    out="$(CLAUDE_CONFIG_DIR="$d/override-cfg" CODEX_HOME="$d/override-codex" \
        FLEET_GUIDANCE_SKIP=1 bash "$hook")"
    assert_not_contains "$d/override-codex/AGENTS.override.md" 'BEGIN FLEET GUIDANCE' \
        'fleet freshness: skip clears override'
    assert_not_contains "$d/override-codex/AGENTS.md" 'BEGIN FLEET GUIDANCE' \
        'fleet freshness: skip clears AGENTS.md too'
    assert_contains "$d/override.snapshot" 'DIRTY PAYLOAD' \
        'fleet freshness: skip leaves old inode intact'

    mkdir -p "$d/link-cfg" "$d/link-target"
    printf 'CLAUDE PERSONAL\n' > "$d/link-target/memory.md"
    chmod 600 "$d/link-target/memory.md"
    ln -s "$d/link-target/memory.md" "$d/link-cfg/CLAUDE.md"
    out="$(CLAUDE_CONFIG_DIR="$d/link-cfg" CODEX_HOME="$d/no-codex" \
        FLEET_GUIDANCE_PAYLOAD="$repo/payload.md" bash "$hook")"
    [[ -L "$d/link-cfg/CLAUDE.md" ]] && pass 'fleet freshness: Claude symlink remains a link' \
        || fail 'fleet freshness: Claude symlink was replaced'
    assert_contains "$d/link-target/memory.md" 'CLAUDE PERSONAL' \
        'fleet freshness: symlink target retains personal content'
    assert_contains "$d/link-target/memory.md" 'DIRTY PAYLOAD' \
        'fleet freshness: symlink target receives payload'
    [[ "$(stat -c %a "$d/link-target/memory.md")" == 600 ]] \
        && pass 'fleet freshness: replacement retains mode 600' \
        || fail 'fleet freshness: replacement lost mode 600'

    mkdir -p "$d/link-codex" "$d/link-codex-cfg"
    printf 'LINKED OVERRIDE PERSONAL\n' > "$d/link-target/override.md"
    ln -s "$d/link-target/override.md" "$d/link-codex/AGENTS.override.md"
    out="$(CLAUDE_CONFIG_DIR="$d/link-codex-cfg" CODEX_HOME="$d/link-codex" \
        FLEET_GUIDANCE_PAYLOAD="$repo/payload.md" bash "$hook")"
    [[ -L "$d/link-codex/AGENTS.override.md" ]] \
        && pass 'fleet freshness: override symlink remains a link' \
        || fail 'fleet freshness: override symlink was replaced'
    assert_contains "$d/link-target/override.md" 'DIRTY PAYLOAD' \
        'fleet freshness: override symlink target receives payload'

    mkdir -p "$d/invalid-cfg" "$d/invalid-codex/AGENTS.override.md"
    out="$(CLAUDE_CONFIG_DIR="$d/invalid-cfg" CODEX_HOME="$d/invalid-codex" \
        FLEET_GUIDANCE_PAYLOAD="$repo/payload.md" bash "$hook")"
    printf '%s\n' "$out" > "$d/invalid.out"
    assert_contains "$d/invalid.out" 'DEGRADED' 'fleet freshness: invalid override reports failure'
    assert_contains "$d/invalid-cfg/CLAUDE.md" 'DIRTY PAYLOAD' \
        'fleet freshness: invalid override does not prevent Claude delivery'
    [[ ! -e "$d/invalid-codex/AGENTS.md" ]] \
        && pass 'fleet freshness: invalid override never falls back silently' \
        || fail 'fleet freshness: invalid override fell back to AGENTS.md'
    mkdir -p "$d/broken-cfg" "$d/broken-codex"
    ln -s "$d/broken-codex/missing.md" "$d/broken-codex/AGENTS.override.md"
    out="$(CLAUDE_CONFIG_DIR="$d/broken-cfg" CODEX_HOME="$d/broken-codex" \
        FLEET_GUIDANCE_PAYLOAD="$repo/payload.md" bash "$hook")"
    printf '%s\n' "$out" > "$d/broken.out"
    assert_contains "$d/broken.out" 'DEGRADED' \
        'fleet freshness: broken override link reports failure'
    assert_contains "$d/broken-cfg/CLAUDE.md" 'DIRTY PAYLOAD' \
        'fleet freshness: broken override link does not stop Claude'
    if find "$d" -name '.fleet-guidance.*' -print -quit | grep -q .; then
        fail 'fleet freshness: temporary files remain after hook exit'
    else
        pass 'fleet freshness: all temporary files cleaned after hook exit'
    fi
}

# A caller that holds the payload outside any checkout (a plugin hook that
# fetched base.md from GitHub) passes the file's commit time as
# FLEET_GUIDANCE_PAYLOAD_STAMP. Without it that copy stamps zero and can never
# replace an older checkout's block (docs/decisions/0016).
test_fleet_memory_payload_stamp() {
    echo ""
    echo "TEST: fleet-memory.sh (caller-supplied payload stamp)"
    local hook="$REPO_ROOT/.claude/hooks/fleet-memory.sh"
    local d="$TEST_DIR/fleetmem-payload-stamp" cfg="$TEST_DIR/fleetmem-payload-stamp/cfg"
    local out rc repo bad n
    mkdir -p "$d" "$cfg"
    # Normal mode, Claude destination only (CODEX_HOME does not exist). Extra
    # arguments are NAME=VALUE assignments for the run, so a case can set the
    # stamp to nothing, to junk, or leave it unset.
    run_payload_stamp() {
        local run_cfg="$1" run_payload="$2"
        shift 2
        env -u FLEET_GUIDANCE_SKIP -u FLEET_GUIDANCE_PAYLOAD -u FLEET_GUIDANCE_PAYLOAD_STAMP \
            CLAUDE_CONFIG_DIR="$run_cfg" CODEX_HOME="$d/no-codex" \
            FLEET_GUIDANCE_PAYLOAD="$run_payload" "$@" bash "$hook"
    }

    # (a) A payload outside any work tree takes the caller's stamp.
    printf 'STAMP PAYLOAD ONE\n' > "$d/one.md"
    out="$(run_payload_stamp "$cfg" "$d/one.md" FLEET_GUIDANCE_PAYLOAD_STAMP=1700000300)"; rc=$?
    [[ $rc -eq 0 ]] && pass 'fleet payload stamp: outside-git payload with a stamp exits 0' \
        || fail "fleet payload stamp: outside-git payload with a stamp exited $rc"
    [[ "$out" == "fleet-guidance: installed"* ]] \
        && pass 'fleet payload stamp: outside-git payload with a stamp reports installed' \
        || fail "fleet payload stamp: outside-git payload with a stamp did not report installed — got '$out'"
    assert_contains "$cfg/CLAUDE.md" 'fleet-guidance-delivered: 1700000300' \
        'fleet payload stamp: caller stamp is recorded for an outside-git payload'
    assert_contains "$cfg/CLAUDE.md" 'STAMP PAYLOAD ONE' \
        'fleet payload stamp: outside-git payload text is delivered'

    # (b) A different payload with a lower caller stamp cannot replace it.
    printf 'STAMP PAYLOAD TWO\n' > "$d/two.md"
    cp "$cfg/CLAUDE.md" "$d/b.before"
    out="$(run_payload_stamp "$cfg" "$d/two.md" FLEET_GUIDANCE_PAYLOAD_STAMP=1700000200)"
    cmp -s "$d/b.before" "$cfg/CLAUDE.md" \
        && pass 'fleet payload stamp: lower caller stamp leaves bytes unchanged' \
        || fail 'fleet payload stamp: lower caller stamp changed the destination'
    [[ "$out" == *"kept newer"* ]] \
        && pass 'fleet payload stamp: lower caller stamp reports kept newer' \
        || fail "fleet payload stamp: lower caller stamp did not report kept newer — got '$out'"

    # (c) A different payload with a higher caller stamp replaces it.
    printf 'STAMP PAYLOAD THREE\n' > "$d/three.md"
    out="$(run_payload_stamp "$cfg" "$d/three.md" FLEET_GUIDANCE_PAYLOAD_STAMP=1700000400)"
    assert_contains "$cfg/CLAUDE.md" 'STAMP PAYLOAD THREE' \
        'fleet payload stamp: higher caller stamp installs the new payload'
    assert_not_contains "$cfg/CLAUDE.md" 'STAMP PAYLOAD ONE' \
        'fleet payload stamp: higher caller stamp removes the old payload'
    assert_contains "$cfg/CLAUDE.md" 'fleet-guidance-delivered: 1700000400' \
        'fleet payload stamp: higher caller stamp is recorded'

    # (d) The same payload with a later stamp only advances the ordering key.
    out="$(run_payload_stamp "$cfg" "$d/three.md" FLEET_GUIDANCE_PAYLOAD_STAMP=1700000450)"
    [[ "$out" == "fleet-guidance: current"* ]] \
        && pass 'fleet payload stamp: same payload with a later stamp reports current' \
        || fail "fleet payload stamp: same payload with a later stamp did not report current — got '$out'"
    assert_contains "$cfg/CLAUDE.md" 'fleet-guidance-delivered: 1700000450' \
        'fleet payload stamp: same payload with a later stamp advances the key'
    assert_not_contains "$cfg/CLAUDE.md" 'fleet-guidance-delivered: 1700000400' \
        'fleet payload stamp: the superseded stamp line is gone'
    assert_contains "$cfg/CLAUDE.md" 'STAMP PAYLOAD THREE' \
        'fleet payload stamp: same payload with a later stamp keeps the payload text'

    # (e) A stamp that is not all ASCII digits is ignored: the payload's own
    # commit time is recorded instead.
    repo="$d/e-repo"
    git init -q "$repo"
    git -C "$repo" config user.name 'Fleet test'
    git -C "$repo" config user.email 'fleet@example.com'
    git -C "$repo" config commit.gpgsign false
    printf 'STAMP PAYLOAD COMMITTED\n' > "$repo/payload.md"
    git -C "$repo" add payload.md
    GIT_AUTHOR_DATE='@1700000500 +0000' GIT_COMMITTER_DATE='@1700000500 +0000' \
        git -C "$repo" commit -qm 'committed fixture'
    n=0
    for bad in abc -5 ''; do
        n=$((n + 1))
        mkdir -p "$d/e-cfg-$n"
        out="$(run_payload_stamp "$d/e-cfg-$n" "$repo/payload.md" FLEET_GUIDANCE_PAYLOAD_STAMP="$bad")"
        assert_contains "$d/e-cfg-$n/CLAUDE.md" 'fleet-guidance-delivered: 1700000500' \
            "fleet payload stamp: stamp '$bad' is ignored and the commit time is recorded"
    done

    # (f) A stamp without FLEET_GUIDANCE_PAYLOAD is ignored. The hook copy and
    # its payload sit beside each other in a work tree, as in a checkout.
    repo="$d/f-repo"
    git init -q "$repo"
    git -C "$repo" config user.name 'Fleet test'
    git -C "$repo" config user.email 'fleet@example.com'
    git -C "$repo" config commit.gpgsign false
    cp "$hook" "$repo/fleet-memory.sh"
    printf 'STAMP PAYLOAD BESIDE HOOK\n' > "$repo/fleet-guidance.md"
    git -C "$repo" add fleet-memory.sh fleet-guidance.md
    GIT_AUTHOR_DATE='@1700000600 +0000' GIT_COMMITTER_DATE='@1700000600 +0000' \
        git -C "$repo" commit -qm 'beside-hook fixture'
    mkdir -p "$d/f-cfg"
    out="$(env -u FLEET_GUIDANCE_SKIP -u FLEET_GUIDANCE_PAYLOAD \
        CLAUDE_CONFIG_DIR="$d/f-cfg" CODEX_HOME="$d/no-codex" FLEET_GUIDANCE_OWNER=1 \
        FLEET_GUIDANCE_PAYLOAD_STAMP=1700000999 bash "$repo/fleet-memory.sh")"
    assert_contains "$d/f-cfg/CLAUDE.md" 'STAMP PAYLOAD BESIDE HOOK' \
        'fleet payload stamp: the payload beside the hook is delivered without FLEET_GUIDANCE_PAYLOAD'
    assert_contains "$d/f-cfg/CLAUDE.md" 'fleet-guidance-delivered: 1700000600' \
        'fleet payload stamp: stamp without FLEET_GUIDANCE_PAYLOAD is ignored'
    assert_not_contains "$d/f-cfg/CLAUDE.md" 'fleet-guidance-delivered: 1700000999' \
        'fleet payload stamp: stamp without FLEET_GUIDANCE_PAYLOAD is not recorded'

    # (g) When --workspace replaces the payload, the stamp described the
    # caller's file, not the child's, and is ignored.
    mkdir -p "$d/g-ws/child/.claude/hooks" "$d/g-cfg"
    repo="$d/g-ws/child"
    git init -q "$repo"
    git -C "$repo" config user.name 'Fleet test'
    git -C "$repo" config user.email 'fleet@example.com'
    git -C "$repo" config commit.gpgsign false
    printf 'STAMP PAYLOAD WORKSPACE CHILD\n' > "$repo/.claude/hooks/fleet-guidance.md"
    git -C "$repo" add .claude/hooks/fleet-guidance.md
    GIT_AUTHOR_DATE='@1700000700 +0000' GIT_COMMITTER_DATE='@1700000700 +0000' \
        git -C "$repo" commit -qm 'workspace child fixture'
    printf 'STAMP PAYLOAD CALLER FILE\n' > "$d/g-other.md"
    out="$(env -u FLEET_GUIDANCE_SKIP \
        CLAUDE_CONFIG_DIR="$d/g-cfg" CODEX_HOME="$d/no-codex" \
        FLEET_GUIDANCE_PAYLOAD="$d/g-other.md" FLEET_GUIDANCE_PAYLOAD_STAMP=1700000999 \
        bash "$hook" --workspace "$d/g-ws")"
    assert_contains "$d/g-cfg/CLAUDE.md" 'STAMP PAYLOAD WORKSPACE CHILD' \
        'fleet payload stamp: --workspace delivers the child payload'
    assert_not_contains "$d/g-cfg/CLAUDE.md" 'STAMP PAYLOAD CALLER FILE' \
        'fleet payload stamp: --workspace does not deliver the caller payload'
    assert_contains "$d/g-cfg/CLAUDE.md" 'fleet-guidance-delivered: 1700000700' \
        'fleet payload stamp: --workspace ignores the caller stamp'

    # (h) Leading zeros normalize, so the key never reads as octal or as a
    # longer number than it is.
    mkdir -p "$d/h-cfg"
    out="$(run_payload_stamp "$d/h-cfg" "$d/one.md" FLEET_GUIDANCE_PAYLOAD_STAMP=0001700000800)"
    assert_contains "$d/h-cfg/CLAUDE.md" 'fleet-guidance-delivered: 1700000800' \
        'fleet payload stamp: leading zeros are stripped from the caller stamp'

    # (i) A stamp that is not plausible epoch seconds is ignored, so the
    # payload's own commit time (case (e)'s fixture) is recorded. The installed
    # stamp never decreases: a millisecond epoch (13 digits), a YYYYMMDDhhmmss
    # date (14 digits) or a time far ahead of the clock would otherwise pin the
    # global block and keep every later delivery out. A trailing carriage
    # return and a leading space are not digits and are ignored too.
    n=0
    for bad in 1700000000000 20231114221320 9999999999 $'1700000300\r' ' 1700000300'; do
        n=$((n + 1))
        mkdir -p "$d/i-cfg-$n"
        out="$(run_payload_stamp "$d/i-cfg-$n" "$d/e-repo/payload.md" FLEET_GUIDANCE_PAYLOAD_STAMP="$bad")"
        assert_contains "$d/i-cfg-$n/CLAUDE.md" 'fleet-guidance-delivered: 1700000500' \
            "fleet payload stamp: implausible stamp $(printf '%q' "$bad") is ignored and the commit time is recorded"
    done

    # (j) --workspace over a directory with no child payload leaves the
    # caller's payload in use, so the caller's stamp still applies.
    mkdir -p "$d/j-ws" "$d/j-cfg"
    out="$(env -u FLEET_GUIDANCE_SKIP \
        CLAUDE_CONFIG_DIR="$d/j-cfg" CODEX_HOME="$d/no-codex" \
        FLEET_GUIDANCE_PAYLOAD="$d/one.md" FLEET_GUIDANCE_PAYLOAD_STAMP=1700000300 \
        bash "$hook" --workspace "$d/j-ws")"
    assert_contains "$d/j-cfg/CLAUDE.md" 'STAMP PAYLOAD ONE' \
        'fleet payload stamp: --workspace with no child payload delivers the caller payload'
    assert_contains "$d/j-cfg/CLAUDE.md" 'fleet-guidance-delivered: 1700000300' \
        'fleet payload stamp: --workspace with no child payload keeps the caller stamp'
}

test_fleet_memory_git_hooks() {
    echo ""
    echo "TEST: fleet-memory.sh (git hooks in hosted sessions)"
    local hook="$REPO_ROOT/.claude/hooks/fleet-memory.sh"
    local d="$TEST_DIR/fleetmem-githooks"
    local payload="$d/payload.md" out rc
    mkdir -p "$d/home" "$d/sys"
    printf '# Fleet guidance\n' > "$payload"

    # Expected include text: a copy of what adam-agentskills'
    # scripts/install-agent-hooks.sh writes to ~/.config/git/agent-hooks.inc
    # (ADR 0020 there). That repo is not available in CI, so the text is
    # embedded; change it only when that script's output changes.
    local expected="$d/expected.inc"
    cat > "$expected" <<'INC'
# Written by adam-agentskills scripts/install-agent-hooks.sh (ADR 0020).
# Re-run that script to update; edits here are overwritten.
[hook "agent-checks-pre-commit"]
	event = pre-commit
	command = "f=.githooks/agent-checks; [ -f \"$f\" ] || exit 0; exec bash \"$f\" pre-commit"
[hook "agent-checks-pre-push"]
	event = pre-push
	command = "f=.githooks/agent-checks; [ -f \"$f\" ] || exit 0; exec bash \"$f\" pre-push"
INC

    # One run, hosted unless a case unsets it. HOME and both git config files
    # are fixtures; the real ones are never read or written.
    run_githooks() {
        env -u FLEET_GUIDANCE_SKIP -u FLEET_GUIDANCE_PAYLOAD -u FLEET_GIT_HOOKS \
            -u CLAUDE_CODE_REMOTE -u CLAUDE_CODE_REMOTE_SESSION_ID \
            HOME="$d/home" CLAUDE_CONFIG_DIR="$d/home/.claude" CODEX_HOME="$d/no-codex" \
            FLEET_GUIDANCE_RECEIPT=0 FLEET_GUIDANCE_PAYLOAD="$payload" \
            GIT_CONFIG_SYSTEM="$d/sys/gitconfig" GIT_CONFIG_GLOBAL="$d/home/.gitconfig" \
            "$@" bash "$hook" 2>&1
    }
    local inc="$d/home/.config/git/agent-hooks.inc"
    local glob="$d/home/.gitconfig" sys="$d/sys/gitconfig"
    reset_githooks() { rm -rf "$d/home" "$sys"; mkdir -p "$d/home"; }

    # 1. Not hosted: nothing is written.
    reset_githooks
    out="$(run_githooks)"
    [[ ! -e "$inc" && ! -e "$glob" && ! -e "$sys" ]] \
        && pass "git hooks: a non-hosted session writes nothing" \
        || fail "git hooks: a non-hosted session touched git config"

    # 1b. A session id alone is not enough: CLAUDE_CODE_REMOTE=true is the test.
    reset_githooks
    run_githooks CLAUDE_CODE_REMOTE_SESSION_ID=session_example >/dev/null
    [[ ! -e "$inc" && ! -e "$glob" && ! -e "$sys" ]] \
        && pass "git hooks: a session id alone writes nothing" \
        || fail "git hooks: a session id alone touched git config"

    # 2. Hosted, system config writable: include file and system entries,
    #    silent apart from the verdict line.
    reset_githooks
    out="$(run_githooks CLAUDE_CODE_REMOTE=true)"; rc=$?
    [[ $rc -eq 0 ]] && pass "git hooks: hosted run exits 0" || fail "git hooks: hosted run exit $rc"
    if cmp -s "$inc" "$expected"; then
        pass "git hooks: include text equals install-agent-hooks.sh's"
    else
        fail "git hooks: include text differs from install-agent-hooks.sh's"
    fi
    [[ "$(grep -c '^fleet-guidance:' <<< "$out")" -eq 1 && "$(wc -l <<< "$out")" -eq 1 ]] \
        && pass "git hooks: hosted run stays silent beyond the verdict line" \
        || fail "git hooks: extra output: $out"
    local n
    n="$(git config --file "$sys" --get-regexp '^includeif\..*\.path$' | grep -c 'agent-hooks.inc$' || true)"
    [[ "$n" -eq 9 ]] && pass "git hooks: nine system includeIf entries (3 owners x 3 URL forms)" \
        || fail "git hooks: expected 9 system entries, got $n"
    [[ ! -e "$glob" ]] && pass "git hooks: global config untouched when system is writable" \
        || fail "git hooks: wrote global config although system was writable"
    git config --file "$sys" --get-all 'includeIf.hasconfig:remote.*.url:https://github.com/jodidaniel/**.path' \
        | grep -qxF '~/.config/git/agent-hooks.inc' \
        && pass "git hooks: entry value is the ~ path, not an absolute one" \
        || fail "git hooks: entry value is wrong"

    # 3. Idempotent: a second run, and the session-id trigger, change nothing.
    local sum_sys sum_inc
    sum_sys="$(sha256sum "$sys" | cut -d' ' -f1)"; sum_inc="$(sha256sum "$inc" | cut -d' ' -f1)"
    run_githooks CLAUDE_CODE_REMOTE=true >/dev/null
    [[ "$sum_sys" == "$(sha256sum "$sys" | cut -d' ' -f1)" && "$sum_inc" == "$(sha256sum "$inc" | cut -d' ' -f1)" ]] \
        && pass "git hooks: a second run changes nothing" || fail "git hooks: second run changed files"

    # 4. System config unwritable: entries go to the global config.
    reset_githooks
    out="$(run_githooks CLAUDE_CODE_REMOTE=true GIT_CONFIG_SYSTEM=/proc/no-such-dir/gitconfig)"
    n="$(git config --file "$glob" --get-regexp '^includeif\..*\.path$' | grep -c 'agent-hooks.inc$' || true)"
    [[ "$n" -eq 9 ]] && pass "git hooks: unwritable system config falls back to global" \
        || fail "git hooks: expected 9 global entries, got $n"

    # 5. An existing includeIf for the file (any scope) means leave it alone.
    reset_githooks
    mkdir -p "$(dirname "$inc")"; cp "$expected" "$inc"
    git config --file "$glob" --add 'includeIf.hasconfig:remote.*.url:https://github.com/jodidaniel/**.path' '~/.config/git/agent-hooks.inc'
    run_githooks CLAUDE_CODE_REMOTE=true >/dev/null
    [[ ! -e "$sys" ]] && pass "git hooks: an existing includeIf is left alone" \
        || fail "git hooks: wrote although an includeIf already existed"

    # 5b. Partial install: an includeIf with no include file is repaired, and a
    #     missing entry is added, without duplicating the rest.
    reset_githooks
    git config --file "$glob" --add 'includeIf.hasconfig:remote.*.url:https://github.com/jodidaniel/**.path' '~/.config/git/agent-hooks.inc'
    run_githooks CLAUDE_CODE_REMOTE=true >/dev/null
    if cmp -s "$inc" "$expected"; then pass "git hooks: includeIf present, .inc missing: the file is written"
    else fail "git hooks: partial install left the include file missing"; fi
    # The read has the write's scope (#542), so an entry in the GLOBAL config
    # does not count for the system one: all nine system entries are written
    # and the global entry stays as it was.
    n="$(git config --file "$sys" --get-regexp '^includeif\..*\.path$' | grep -c 'agent-hooks.inc$' || true)"
    [[ "$n" -eq 9 ]] && pass "git hooks: the entries missing from the write scope are added (9 system entries)" \
        || fail "git hooks: expected 9 system entries, got $n"
    n="$(git config --file "$glob" --get-all 'includeIf.hasconfig:remote.*.url:https://github.com/jodidaniel/**.path' | wc -l)"
    [[ "$n" -eq 1 ]] && pass "git hooks: the present global entry is not duplicated" || fail "git hooks: entry duplicated ($n)"

    # 5c. A repo-local includeIf (the session's cwd is a project) must not
    #     suppress the system entry: the read uses the scope the write does.
    reset_githooks
    local proj="$d/proj" owner prefix
    rm -rf "$proj"; mkdir -p "$proj"; git init -q "$proj"
    for owner in Adam-S-Daniel adam-s-daniel jodidaniel; do
        for prefix in https://github.com/ git@github.com: ssh://git@github.com/; do
            git -C "$proj" config --local --add "includeIf.hasconfig:remote.*.url:${prefix}${owner}/**.path" '~/.config/git/agent-hooks.inc'
        done
    done
    ( cd "$proj" && run_githooks CLAUDE_CODE_REMOTE=true >/dev/null )
    n="$(git config --file "$sys" --get-regexp '^includeif\..*\.path$' | grep -c 'agent-hooks.inc$' || true)"
    [[ "$n" -eq 9 ]] && pass "git hooks: repo-local includeIf entries do not suppress the system entries" \
        || fail "git hooks: repo-local includeIf suppressed the install (got $n system entries)"

    # 6. Opt-out.
    reset_githooks
    run_githooks CLAUDE_CODE_REMOTE=true FLEET_GIT_HOOKS=off >/dev/null
    [[ ! -e "$inc" ]] && pass "git hooks: FLEET_GIT_HOOKS=off skips" || fail "git hooks: opt-out ignored"

    # 7. Errors never fail the hook: HOME's .config is a file, so mkdir fails.
    reset_githooks
    : > "$d/home/.config"
    out="$(run_githooks CLAUDE_CODE_REMOTE=true)"; rc=$?
    [[ $rc -eq 0 ]] && grep -q '^fleet-guidance: installed' <<< "$out" \
        && pass "git hooks: an unwritable include dir leaves the verdict and exit code intact" \
        || fail "git hooks: error changed the hook result (rc=$rc): $out"
}

# The OWNER GATE (ADR 0042): on a durable machine fleet-memory.sh is a no-op
# unless the run carries an explicit signal. Every run here is under `env -i`
# with a throwaway HOME and every config/state seam pointed inside it, so no
# inherited variable leaks in and nothing can reach the real home.
test_fleet_memory_owner_gate() {
    echo ""
    echo "TEST: fleet-memory.sh (owner gate)"

    local hook="$REPO_ROOT/.claude/hooks/fleet-memory.sh"
    local d="$TEST_DIR/fleetmem-gate"
    local begin='<!-- BEGIN FLEET GUIDANCE (managed by _agent-guidance) — DO NOT EDIT -->'
    local end='<!-- END FLEET GUIDANCE -->'
    local n=0 h rc cwd
    rm -rf "$d"
    mkdir -p "$d/tmp"

    # The plugin-style bundle: the hook beside its payload, not in a git repo.
    local bundle="$d/bundle"
    mkdir -p "$bundle"
    cp "$hook" "$bundle/fleet-memory.sh"
    printf '# Fleet guidance\n\nThe canary is GATE-PLOVER-58.\n' > "$bundle/fleet-guidance.md"
    local extpayload="$d/external-payload.md"
    printf '# Fleet guidance\n\nThe canary is GATE-STORK-61.\n' > "$extpayload"

    # gate_new: a fresh HOME (path in $h) with the seams inside it, cwd in $cwd.
    gate_new() {
        n=$((n + 1))
        h="$d/case$n/home"; cwd="$d/case$n/cwd"
        mkdir -p "$h" "$cwd"
    }
    # gate_run <script> <ENV=val>... -- <hook args>: stdout, stderr and rc land
    # in $d/out, $d/err and $rc. Receipts are off (the detached writer would
    # race the assertions); FLEET_GIT_HOOKS=off keeps git config out of it.
    gate_run() {
        local script="$1"; shift
        local -a envs=()
        while [[ $# -gt 0 && "$1" != -- ]]; do envs+=("$1"); shift; done
        [[ $# -gt 0 ]] && shift
        rc=0
        ( cd "$cwd" && env -i PATH="$PATH" HOME="$h" TMPDIR="$d/tmp" \
            CLAUDE_CONFIG_DIR="$h/.claude" CODEX_HOME="$h/.codex" \
            XDG_STATE_HOME="$h/.state" FLEET_GUIDANCE_RECEIPT=0 FLEET_GIT_HOOKS=off \
            "${envs[@]}" bash "$script" "$@" ) > "$d/out" 2> "$d/err" || rc=$?
    }
    # gate_manifest <dir>: every path with type, size, mode, mtime and sha256.
    gate_manifest() {
        ( cd "$1" && LC_ALL=C find . -printf '%p\t%y\t%s\t%m\t%T@\n' | LC_ALL=C sort
          LC_ALL=C find . -type f -exec sha256sum {} + | LC_ALL=C sort -k2 )
    }
    # gate_expect_noop <label>: rc 0, silent, and the case's trees unchanged.
    gate_expect_noop() {
        local label="$1"
        [[ $rc -eq 0 ]] && pass "owner gate: $label exits 0" \
            || fail "owner gate: $label exited $rc"
        if [[ ! -s "$d/out" && ! -s "$d/err" ]]; then
            pass "owner gate: $label prints nothing to stdout or stderr"
        else
            fail "owner gate: $label printed: $(cat "$d/out" "$d/err")"
        fi
        if [[ "$(gate_manifest "$h")" == "$before_home" && "$(gate_manifest "$cwd")" == "$before_cwd" ]]; then
            pass "owner gate: $label changes no path under HOME or the working directory"
        else
            fail "owner gate: $label changed something under HOME or the working directory"
        fi
    }
    # gate_expect_install <label>: verdict `installed` and the block present.
    gate_expect_install() {
        local label="$1"
        if [[ $rc -eq 0 && "$(head -1 "$d/out")" == "fleet-guidance: installed"* ]]; then
            pass "owner gate: $label installs (verdict says installed)"
        else
            fail "owner gate: $label did not install: rc=$rc out=$(cat "$d/out" "$d/err")"
        fi
        if [[ -f "$h/.claude/CLAUDE.md" ]] && grep -qxF -- "$begin" "$h/.claude/CLAUDE.md"; then
            pass "owner gate: $label writes the managed block to CLAUDE.md"
        else
            fail "owner gate: $label wrote no managed block to CLAUDE.md"
        fi
    }
    local before_home before_cwd
    snap() { before_home="$(gate_manifest "$h")"; before_cwd="$(gate_manifest "$cwd")"; }

    # a. No signal, empty HOME: nothing at all.
    gate_new; snap
    gate_run "$bundle/fleet-memory.sh" --
    gate_expect_noop "no signal on an empty HOME"
    [[ -z "$(find "$h" -mindepth 1 -print -quit)" ]] && pass "owner gate: an empty HOME stays empty" \
        || fail "owner gate: something was created under an empty HOME"

    # b. No signal, HOME with both user files, each holding own text and a
    #    managed block: the whole tree is byte-identical afterwards.
    gate_new
    mkdir -p "$h/.claude" "$h/.codex"
    local f
    for f in "$h/.claude/CLAUDE.md" "$h/.codex/AGENTS.md"; do
        printf 'MY OWN NOTE.\n%s\n<!-- fleet-guidance-version: 0a1b2c3d -->\nold managed text\n%s\n' \
            "$begin" "$end" > "$f"
        touch -d '2020-01-02 03:04:05' "$f"
    done
    snap
    gate_run "$bundle/fleet-memory.sh" --
    gate_expect_noop "no signal over seeded user files"
    [[ ! -e "$h/.claude/fleet-delivery.jsonl" ]] && pass "owner gate: no delivery receipt is written" \
        || fail "owner gate: a delivery receipt was written"

    # c. The same no-op whatever the arguments: --workspace over a parent that
    #    holds a child repo with a workspace-capable hook, and an invalid one.
    gate_new
    local parent="$d/case$n/parent"
    mkdir -p "$parent/child/.claude/hooks"
    git init -q "$parent/child" 2>/dev/null
    printf '# child\n' > "$parent/child/AGENTS.md"
    printf '# Fleet guidance\n\nThe canary is GATE-CHILD-12.\n' > "$parent/child/.claude/hooks/fleet-guidance.md"
    snap
    local before_parent; before_parent="$(gate_manifest "$parent")"
    gate_run "$bundle/fleet-memory.sh" -- --workspace "$parent"
    gate_expect_noop "no signal with --workspace"
    [[ "$(gate_manifest "$parent")" == "$before_parent" ]] && pass "owner gate: --workspace touches nothing under the parent" \
        || fail "owner gate: --workspace changed the parent tree"
    gate_run "$bundle/fleet-memory.sh" -- --bogus
    gate_expect_noop "no signal with an invalid argument"

    # d. Spellings and shapes that are NOT a signal.
    local spec
    for spec in 'FLEET_GUIDANCE_OWNER=0' 'FLEET_GUIDANCE_OWNER=false' 'FLEET_GUIDANCE_OWNER=OFF' \
                'FLEET_GUIDANCE_OWNER=No' 'FLEET_GUIDANCE_OWNER=' 'CLAUDE_CODE_REMOTE=false' \
                'CLAUDE_CODE_REMOTE_SESSION_ID=' 'FLEET_GUIDANCE_PAYLOAD='; do
        gate_new; snap
        gate_run "$bundle/fleet-memory.sh" "$spec" --
        gate_expect_noop "$spec"
    done
    gate_new
    mkdir -p "$h/.config/fleet-guidance/owner"     # a directory, not a file
    snap
    gate_run "$bundle/fleet-memory.sh" --
    gate_expect_noop "a marker that is a directory"
    gate_new
    mkdir -p "$cwd/rel/cfg/fleet-guidance"; : > "$cwd/rel/cfg/fleet-guidance/owner"
    snap
    gate_run "$bundle/fleet-memory.sh" XDG_CONFIG_HOME=rel/cfg --
    gate_expect_noop "a marker only under a relative XDG_CONFIG_HOME"

    # e. Every signal installs, as before the gate.
    for spec in 'FLEET_GUIDANCE_OWNER=1' 'FLEET_GUIDANCE_OWNER=yes' 'FLEET_GUIDANCE_OWNER=ON' \
                'CLAUDE_CODE_REMOTE=true' 'CLAUDE_CODE_REMOTE_SESSION_ID=session_example'; do
        gate_new
        gate_run "$bundle/fleet-memory.sh" "$spec" --
        gate_expect_install "$spec"
    done
    gate_new
    mkdir -p "$h/.config/fleet-guidance"; : > "$h/.config/fleet-guidance/owner"
    gate_run "$bundle/fleet-memory.sh" --
    gate_expect_install "the marker under HOME/.config with XDG_CONFIG_HOME unset"
    gate_new
    mkdir -p "$h/xdgcfg/fleet-guidance"; : > "$h/xdgcfg/fleet-guidance/owner"
    gate_run "$bundle/fleet-memory.sh" XDG_CONFIG_HOME="$h/xdgcfg" --
    gate_expect_install "the marker under an absolute XDG_CONFIG_HOME"
    gate_new
    mkdir -p "$h/.config/fleet-guidance"; : > "$h/.config/fleet-guidance/owner"
    gate_run "$bundle/fleet-memory.sh" XDG_CONFIG_HOME=rel/cfg --
    gate_expect_install "a relative XDG_CONFIG_HOME falls back to HOME/.config"
    gate_new
    gate_run "$bundle/fleet-memory.sh" FLEET_GUIDANCE_PAYLOAD="$extpayload" --
    gate_expect_install "FLEET_GUIDANCE_PAYLOAD alone"
    assert_contains "$h/.claude/CLAUDE.md" "GATE-STORK-61" "owner gate: a caller-chosen payload is the one delivered"

    # f. --codex-cloud is its own signal and creates CODEX_HOME.
    gate_new
    gate_run "$bundle/fleet-memory.sh" -- --codex-cloud
    if [[ $rc -eq 0 && "$(head -1 "$d/out")" == "fleet-guidance: installed"*"~/.codex/AGENTS.md" ]]; then
        pass "owner gate: --codex-cloud alone installs into ~/.codex/AGENTS.md"
    else
        fail "owner gate: --codex-cloud alone: rc=$rc out=$(cat "$d/out" "$d/err")"
    fi
    if [[ -f "$h/.codex/AGENTS.md" ]] && grep -qxF -- "$begin" "$h/.codex/AGENTS.md"; then
        pass "owner gate: --codex-cloud creates CODEX_HOME and writes the block"
    else
        fail "owner gate: --codex-cloud wrote no block under CODEX_HOME"
    fi

    # g. FLEET_GUIDANCE_SKIP removes the block, with or without the owner var.
    for spec in '' 'FLEET_GUIDANCE_OWNER=1'; do
        gate_new
        mkdir -p "$h/.claude"
        printf 'MY OWN NOTE.\n%s\n<!-- fleet-guidance-version: 0a1b2c3d -->\nold managed text\n%s\n' \
            "$begin" "$end" > "$h/.claude/CLAUDE.md"
        local -a skipenv=(FLEET_GUIDANCE_SKIP=1)
        [[ -n "$spec" ]] && skipenv+=("$spec")
        gate_run "$bundle/fleet-memory.sh" "${skipenv[@]}" --
        if [[ $rc -eq 0 && "$(head -1 "$d/out")" == "fleet-guidance: skipped"* ]]; then
            pass "owner gate: SKIP ${spec:-alone} reports skipped"
        else
            fail "owner gate: SKIP ${spec:-alone}: rc=$rc out=$(cat "$d/out" "$d/err")"
        fi
        if ! grep -qF -- "BEGIN FLEET GUIDANCE" "$h/.claude/CLAUDE.md" && grep -qF "MY OWN NOTE." "$h/.claude/CLAUDE.md"; then
            pass "owner gate: SKIP ${spec:-alone} removes the block and keeps the user's text"
        else
            fail "owner gate: SKIP ${spec:-alone} left the file wrong: $(cat "$h/.claude/CLAUDE.md")"
        fi
    done

    # h. Plugin style: the bundled payload beside the hook, not a git repo.
    gate_new
    gate_run "$bundle/fleet-memory.sh" FLEET_GUIDANCE_OWNER=1 --
    gate_expect_install "plugin style with the owner signal"
    assert_contains "$h/.claude/CLAUDE.md" "GATE-PLOVER-58" "owner gate: plugin style delivers the bundled payload"
    gate_new
    gate_run "$bundle/fleet-memory.sh" FLEET_GUIDANCE_PAYLOAD="$extpayload" FLEET_GUIDANCE_PAYLOAD_STAMP=1700000000 --
    gate_expect_install "plugin style with a payload and stamp, no owner var"
    gate_new; snap
    gate_run "$bundle/fleet-memory.sh" --
    gate_expect_noop "plugin style with neither signal"

    # i. The Codex user-level registration command, which runs the per-user
    #    launcher (ADR 0043). The launcher stands in for adam-agentskills' real
    #    one: it runs the hook and payload of a git repo, as the plugin's hook
    #    does with its own bundled copy, so the gate is what is under test.
    local regdir="$d/reg" cmd
    mkdir -p "$regdir/codex" "$regdir/.local/share/fleet-guidance"
    : > "$regdir/.local/share/fleet-guidance/codex-session-start.sh"
    CODEX_HOME="$regdir/codex" HOME="$regdir" XDG_CONFIG_HOME="$regdir/xdg" XDG_DATA_HOME="" \
        bash "$REPO_ROOT/scripts/register-codex-hook.sh" "$regdir/codex/hooks.json" > /dev/null 2>&1
    cmd="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["hooks"]["SessionStart"][0]["hooks"][0]["command"])' \
        "$regdir/codex/hooks.json")"
    if [[ "$cmd" == "bash -c '"*"fleet-guidance/codex-session-start.sh"* ]]; then
        pass "owner gate: the registered Codex command was read from hooks.json"
    else
        fail "owner gate: no usable registered command: '$cmd'"
    fi
    local repo="$d/reg-repo" via
    mkdir -p "$repo/.claude/hooks"
    git init -q "$repo" 2>/dev/null
    cp "$hook" "$repo/.claude/hooks/fleet-memory.sh"
    cp "$bundle/fleet-guidance.md" "$repo/.claude/hooks/fleet-guidance.md"
    # The stand-in launcher is written before each run.
    gate_launcher() {
        # At the path baked into the registered command, outside the fresh $h.
        printf '#!/usr/bin/env bash\ncd "%s" && exec bash .claude/hooks/fleet-memory.sh\n' "$repo" \
            > "$regdir/.local/share/fleet-guidance/codex-session-start.sh"
    }
    for via in command; do
        local -a runner=(bash -c "$cmd")
        # With the marker: the block reaches $CODEX_HOME/AGENTS.md.
        gate_new
        gate_launcher
        mkdir -p "$h/.codex" "$h/.config/fleet-guidance"; : > "$h/.config/fleet-guidance/owner"
        rc=0
        ( cd "$repo" && env -i PATH="$PATH" HOME="$h" TMPDIR="$d/tmp" CLAUDE_CONFIG_DIR="$h/.claude" \
            CODEX_HOME="$h/.codex" XDG_STATE_HOME="$h/.state" FLEET_GUIDANCE_RECEIPT=0 FLEET_GIT_HOOKS=off \
            "${runner[@]}" ) > "$d/out" 2> "$d/err" || rc=$?
        if [[ $rc -eq 0 && -f "$h/.codex/AGENTS.md" ]] && grep -qxF -- "$begin" "$h/.codex/AGENTS.md"; then
            pass "owner gate: the Codex $via with the marker installs into \$CODEX_HOME/AGENTS.md"
        else
            fail "owner gate: the Codex $via with the marker: rc=$rc out=$(cat "$d/out" "$d/err")"
        fi
        # Without it: silent, and nothing written.
        gate_new
        gate_launcher
        mkdir -p "$h/.codex"
        snap
        rc=0
        ( cd "$repo" && env -i PATH="$PATH" HOME="$h" TMPDIR="$d/tmp" CLAUDE_CONFIG_DIR="$h/.claude" \
            CODEX_HOME="$h/.codex" XDG_STATE_HOME="$h/.state" FLEET_GUIDANCE_RECEIPT=0 FLEET_GIT_HOOKS=off \
            "${runner[@]}" ) > "$d/out" 2> "$d/err" || rc=$?
        if [[ $rc -eq 0 && ! -s "$d/out" && ! -s "$d/err" && "$(gate_manifest "$h")" == "$before_home" ]]; then
            pass "owner gate: the Codex $via without the marker is silent and writes nothing"
        else
            fail "owner gate: the Codex $via without the marker: rc=$rc out=$(cat "$d/out" "$d/err")"
        fi
    done

    # j. The skills-evals harness environment: PATH, HOME, TMPDIR,
    #    CLAUDE_CONFIG_DIR and FLEET_GUIDANCE_PAYLOAD, no owner variable.
    #    FLEET_GUIDANCE_RECEIPT=0 is added only to keep the detached receipt
    #    writer out of the assertions; it is not a gate signal.
    gate_new
    rc=0
    ( cd "$cwd" && env -i PATH="$PATH" HOME="$h" TMPDIR="$d/tmp" CLAUDE_CONFIG_DIR="$h/.claude" \
        FLEET_GUIDANCE_PAYLOAD="$extpayload" FLEET_GUIDANCE_RECEIPT=0 FLEET_GIT_HOOKS=off \
        bash "$bundle/fleet-memory.sh" ) > "$d/out" 2> "$d/err" || rc=$?
    gate_expect_install "the skills-evals harness environment"
}

# The check value (see CHECK VALUE in fleet-memory.sh, docs/decisions/0035): a
# plain-text line that ends every block the hook writes, so a session's report
# of what loaded can be compared with what it loaded. It is the LAST 8 hex of
# the payload's sha256 (the version id the verdict prints is the first 8), it
# exists only in the written block, and it never reaches stdout.
test_fleet_memory_check_value() {
    echo ""
    echo "TEST: fleet-memory.sh (check value line)"
    local hook="$REPO_ROOT/.claude/hooks/fleet-memory.sh"
    local d="$TEST_DIR/fleetmem-check-value"
    local end_mark='<!-- END FLEET GUIDANCE -->'
    local out rc digest check version line cfg n bytes
    mkdir -p "$d"
    # Normal mode with the Claude destination alone unless a case gives Codex a
    # home. Receipts are off: the detached writer would race the fixtures.
    run_check_value() {
        local run_cfg="$1" run_payload="$2"
        shift 2
        env -u FLEET_GUIDANCE_SKIP -u FLEET_GUIDANCE_PAYLOAD -u FLEET_GUIDANCE_PAYLOAD_STAMP \
            CLAUDE_CONFIG_DIR="$run_cfg" CODEX_HOME="$d/no-codex" \
            FLEET_GUIDANCE_PAYLOAD="$run_payload" FLEET_GUIDANCE_RECEIPT=0 "$@" bash "$hook"
    }
    # The line immediately before the END marker, and the marker's own line.
    line_before_end() { grep -B1 -x -F -- "$end_mark" "$1" | head -1; }

    # (a) A fresh block ends with the line, computed here from the payload.
    cfg="$d/a-cfg"; mkdir -p "$cfg"
    printf '# Fleet guidance\n\nThe canary is JADE-OTTER-35.\n' > "$d/a.md"
    digest="$(sha256sum "$d/a.md" | cut -d' ' -f1)"
    version="$(printf '%s' "$digest" | cut -c1-8)"
    bytes="$(wc -c < "$d/a.md" | tr -d ' ')"
    check="$(printf '%s' "$digest" | cut -c57-64)"
    line="fleet-guidance check value: $check"
    out="$(run_check_value "$cfg" "$d/a.md")"; rc=$?
    [[ $rc -eq 0 ]] && pass 'fleet check value: fresh install exits 0' \
        || fail "fleet check value: fresh install exited $rc"
    [[ "$out" == "fleet-guidance: installed (v$version, $bytes bytes) -> ~/.claude/CLAUDE.md" ]] \
        && pass 'fleet check value: the verdict is unchanged and names the first 8 hex' \
        || fail "fleet check value: fresh verdict differs: '$out'"
    [[ "$check" != "$version" && ${#check} -eq 8 ]] \
        && pass 'fleet check value: the value is 8 hex and differs from the version id' \
        || fail "fleet check value: check '$check' vs version '$version'"
    [[ "$(grep -c -x -F -- "$line" "$cfg/CLAUDE.md")" -eq 1 ]] \
        && pass 'fleet check value: the line is present exactly once' \
        || fail 'fleet check value: the line is not present exactly once'
    [[ "$(grep -c -F -- 'fleet-guidance check value:' "$cfg/CLAUDE.md")" -eq 1 ]] \
        && pass 'fleet check value: no other line carries the label' \
        || fail 'fleet check value: the label appears on more than one line'
    [[ "$(line_before_end "$cfg/CLAUDE.md")" == "$line" ]] \
        && pass 'fleet check value: the line sits immediately before the END marker' \
        || fail "fleet check value: line before END is '$(line_before_end "$cfg/CLAUDE.md")'"
    [[ "$(tail -n 1 "$cfg/CLAUDE.md")" == "$end_mark" ]] \
        && pass 'fleet check value: the END marker closes the file' \
        || fail 'fleet check value: the END marker does not close the file'
    [[ "$(sed -n '/^The canary is /{n;p}' "$cfg/CLAUDE.md")" == "$line" ]] \
        && pass 'fleet check value: the line follows the payload with nothing between' \
        || fail 'fleet check value: something sits between the payload and the line'
    [[ "$out" != *"$check"* && "$out" != *"check value"* ]] \
        && pass 'fleet check value: stdout never carries the value' \
        || fail "fleet check value: stdout carries the value: '$out'"

    # (b) A second run is current and leaves the bytes alone.
    cp "$cfg/CLAUDE.md" "$d/a.before"
    out="$(run_check_value "$cfg" "$d/a.md")"
    [[ "$out" == "fleet-guidance: current ("* && "$out" != *"$check"* ]] \
        && pass 'fleet check value: a second run reports current without the value' \
        || fail "fleet check value: second run printed '$out'"
    cmp -s "$d/a.before" "$cfg/CLAUDE.md" \
        && pass 'fleet check value: a second run is byte-identical' \
        || fail 'fleet check value: a second run changed the file'

    # (c) A block of the same version WITHOUT the line (the shape a hook
    # without the line writes) is rewritten, reports installed, and keeps the higher stamp. The
    # payload is outside any work tree, so its own stamp is 0.
    cfg="$d/c-cfg"; mkdir -p "$cfg"
    printf 'MY NOTE ABOVE\n' > "$cfg/CLAUDE.md"
    run_check_value "$cfg" "$d/a.md" >/dev/null
    sed -i -e '/^fleet-guidance check value: /d' \
        -e 's/^<!-- fleet-guidance-delivered: .* -->$/<!-- fleet-guidance-delivered: 1700000900 -->/' \
        "$cfg/CLAUDE.md"
    assert_not_contains "$cfg/CLAUDE.md" 'fleet-guidance check value:' 'fleet check value: fixture block lacks the line'
    assert_contains "$cfg/CLAUDE.md" "fleet-guidance-version: $version" 'fleet check value: fixture block has the same version'
    out="$(run_check_value "$cfg" "$d/a.md")"; rc=$?
    [[ $rc -eq 0 && "$out" == "fleet-guidance: installed (v$version, $bytes bytes) -> ~/.claude/CLAUDE.md" ]] \
        && pass 'fleet check value: a same-version block without the line is rewritten and reports installed' \
        || fail "fleet check value: line-less block run exited $rc with '$out'"
    [[ "$(grep -c -x -F -- "$line" "$cfg/CLAUDE.md")" -eq 1 && "$(line_before_end "$cfg/CLAUDE.md")" == "$line" ]] \
        && pass 'fleet check value: the rewrite adds the line before the END marker' \
        || fail 'fleet check value: the rewrite did not add the line'
    assert_contains "$cfg/CLAUDE.md" 'fleet-guidance-delivered: 1700000900 -->' \
        'fleet check value: the rewrite keeps the higher existing stamp'
    [[ "$(grep -c 'fleet-guidance-delivered:' "$cfg/CLAUDE.md")" -eq 1 ]] \
        && pass 'fleet check value: exactly one stamp line after the rewrite' \
        || fail 'fleet check value: the rewrite left more than one stamp line'
    assert_contains "$cfg/CLAUDE.md" 'MY NOTE ABOVE' 'fleet check value: personal content survives the rewrite'
    [[ "$(grep -c -F 'MY NOTE ABOVE' "$cfg/CLAUDE.md")" -eq 1 && "$(grep -c 'BEGIN FLEET GUIDANCE' "$cfg/CLAUDE.md")" -eq 1 ]] \
        && pass 'fleet check value: the rewrite leaves one note and one block' \
        || fail 'fleet check value: the rewrite duplicated the note or the block'
    cp "$cfg/CLAUDE.md" "$d/c.before"
    out="$(run_check_value "$cfg" "$d/a.md")"
    [[ "$out" == "fleet-guidance: current ("* ]] && cmp -s "$d/c.before" "$cfg/CLAUDE.md" \
        && pass 'fleet check value: after the rewrite the next run is current and byte-identical' \
        || fail "fleet check value: the run after the rewrite printed '$out' or changed the file"

    # (c2) A higher stamp from the caller wins over a lower existing one.
    sed -i -e '/^fleet-guidance check value: /d' \
        -e 's/^<!-- fleet-guidance-delivered: .* -->$/<!-- fleet-guidance-delivered: 1700000500 -->/' \
        "$cfg/CLAUDE.md"
    out="$(run_check_value "$cfg" "$d/a.md" FLEET_GUIDANCE_PAYLOAD_STAMP=1700001000)"
    [[ "$out" == "fleet-guidance: installed ("* ]] \
        && pass 'fleet check value: a line-less block is rewritten under a higher caller stamp' \
        || fail "fleet check value: higher-stamp rewrite printed '$out'"
    assert_contains "$cfg/CLAUDE.md" 'fleet-guidance-delivered: 1700001000 -->' \
        'fleet check value: the rewrite records the higher caller stamp'
    assert_not_contains "$cfg/CLAUDE.md" 'fleet-guidance-delivered: 1700000500' \
        'fleet check value: the lower stamp is gone'

    # (d) A line with another value, or one outside the block, is not the line.
    cfg="$d/d-cfg"; mkdir -p "$cfg"
    run_check_value "$cfg" "$d/a.md" >/dev/null
    sed -i "s/^fleet-guidance check value: .*/fleet-guidance check value: 0badc0de/" "$cfg/CLAUDE.md"
    out="$(run_check_value "$cfg" "$d/a.md")"
    [[ "$out" == "fleet-guidance: installed ("* && "$(line_before_end "$cfg/CLAUDE.md")" == "$line" ]] \
        && pass 'fleet check value: a stale value is replaced by the right one' \
        || fail "fleet check value: stale value run printed '$out'"
    assert_not_contains "$cfg/CLAUDE.md" '0badc0de' 'fleet check value: the stale value is gone'
    cfg="$d/d2-cfg"; mkdir -p "$cfg"
    run_check_value "$cfg" "$d/a.md" >/dev/null
    sed -i '/^fleet-guidance check value: /d' "$cfg/CLAUDE.md"
    { printf '%s\n' "$line"; cat "$cfg/CLAUDE.md"; } > "$d/d2.tmp" && mv "$d/d2.tmp" "$cfg/CLAUDE.md"
    out="$(run_check_value "$cfg" "$d/a.md")"
    [[ "$out" == "fleet-guidance: installed ("* && "$(grep -c -x -F -- "$line" "$cfg/CLAUDE.md")" -eq 2 \
        && "$(line_before_end "$cfg/CLAUDE.md")" == "$line" ]] \
        && pass 'fleet check value: the same line outside the block does not stand in for it' \
        || fail "fleet check value: outside-block run printed '$out'"

    # (e) A payload with no final newline gets the line on its own line.
    cfg="$d/e-cfg"; mkdir -p "$cfg"
    printf 'NO FINAL NEWLINE' > "$d/e.md"
    check="$(sha256sum "$d/e.md" | cut -c57-64)"
    run_check_value "$cfg" "$d/e.md" >/dev/null
    [[ "$(tail -n 3 "$cfg/CLAUDE.md" | head -1)" == 'NO FINAL NEWLINE' \
        && "$(line_before_end "$cfg/CLAUDE.md")" == "fleet-guidance check value: $check" ]] \
        && pass 'fleet check value: a payload with no final newline gets the line on its own line' \
        || fail "fleet check value: no-newline layout is '$(tail -n 3 "$cfg/CLAUDE.md" | tr '\n' '|')'"
    assert_not_contains "$cfg/CLAUDE.md" 'NO FINAL NEWLINEfleet-guidance' \
        'fleet check value: the line is not glued to the last payload line'
    cp "$cfg/CLAUDE.md" "$d/e.before"
    run_check_value "$cfg" "$d/e.md" >/dev/null
    cmp -s "$d/e.before" "$cfg/CLAUDE.md" \
        && pass 'fleet check value: the no-newline block is stable on a second run' \
        || fail 'fleet check value: the no-newline block changed on a second run'

    # (f) The value comes from the payload FILE, repo-only header included,
    # though the header is not delivered.
    cfg="$d/f-cfg"; mkdir -p "$cfg"
    printf '# AGENTS.md\n\n> **Managed by [`_agent-guidance`].**\n> Edit only below the `## Repo-specific additions` header.\n> Everything above it will be overwritten on the next sync.\n\nHEADED BODY\n' > "$d/f.md"
    check="$(sha256sum "$d/f.md" | cut -c57-64)"
    run_check_value "$cfg" "$d/f.md" >/dev/null
    assert_not_contains "$cfg/CLAUDE.md" 'Edit only below' 'fleet check value: the repo-only header is dropped'
    [[ "$(line_before_end "$cfg/CLAUDE.md")" == "fleet-guidance check value: $check" ]] \
        && pass 'fleet check value: the value is taken from the whole payload file' \
        || fail 'fleet check value: the headed payload got another value'

    # (g) Codex: both destinations carry it, and each is judged on its own.
    cfg="$d/g-cfg"; mkdir -p "$cfg" "$d/g-codex"
    run_check_value "$cfg" "$d/a.md" CODEX_HOME="$d/g-codex" >/dev/null
    line="fleet-guidance check value: $(sha256sum "$d/a.md" | cut -c57-64)"
    [[ "$(line_before_end "$d/g-codex/AGENTS.md")" == "$line" && "$(line_before_end "$cfg/CLAUDE.md")" == "$line" ]] \
        && pass 'fleet check value: Claude and Codex blocks both end with the line' \
        || fail 'fleet check value: a destination lacks the line'
    sed -i '/^fleet-guidance check value: /d' "$d/g-codex/AGENTS.md"
    cp "$cfg/CLAUDE.md" "$d/g.claude.before"
    out="$(run_check_value "$cfg" "$d/a.md" CODEX_HOME="$d/g-codex")"
    [[ "$out" == "fleet-guidance: installed (v$version, $bytes bytes) -> ~/.claude/CLAUDE.md, ~/.codex/AGENTS.md" ]] \
        && pass 'fleet check value: a run that rewrote one destination reports installed for both' \
        || fail "fleet check value: mixed run printed '$out'"
    cmp -s "$d/g.claude.before" "$cfg/CLAUDE.md" \
        && pass 'fleet check value: the destination that had the line is untouched' \
        || fail 'fleet check value: the destination that had the line changed'
    [[ "$(line_before_end "$d/g-codex/AGENTS.md")" == "$line" ]] \
        && pass 'fleet check value: the Codex block is rewritten with the line' \
        || fail 'fleet check value: the Codex block lacks the line'

    # (h) Workspace mode: the child's payload is the source, stdout stays clean.
    mkdir -p "$d/h-ws/child/.git" "$d/h-ws/child/.claude/hooks" "$d/h-cfg"
    printf '# child\n' > "$d/h-ws/child/AGENTS.md"
    printf 'WORKSPACE CHILD PAYLOAD\n' > "$d/h-ws/child/.claude/hooks/fleet-guidance.md"
    check="$(sha256sum "$d/h-ws/child/.claude/hooks/fleet-guidance.md" | cut -c57-64)"
    out="$(env -u FLEET_GUIDANCE_SKIP -u FLEET_GUIDANCE_PAYLOAD CLAUDE_CONFIG_DIR="$d/h-cfg" \
        CODEX_HOME="$d/no-codex" FLEET_GUIDANCE_RECEIPT=0 FLEET_GUIDANCE_OWNER=1 bash "$hook" --workspace "$d/h-ws")"
    [[ "$(line_before_end "$d/h-cfg/CLAUDE.md")" == "fleet-guidance check value: $check" ]] \
        && pass 'fleet check value: workspace mode writes the value of the child payload' \
        || fail 'fleet check value: workspace mode wrote another value'
    [[ "$out" == *"fleet-workspace:"* && "$out" != *"$check"* && "$out" != *"check value"* ]] \
        && pass 'fleet check value: workspace stdout never carries the value' \
        || fail "fleet check value: workspace stdout is '$out'"

    # (i) Skip removes the whole block, line included, and leaves the rest.
    cfg="$d/i-cfg"; mkdir -p "$cfg"
    printf 'KEEP ME\n' > "$cfg/CLAUDE.md"
    run_check_value "$cfg" "$d/a.md" >/dev/null
    assert_contains "$cfg/CLAUDE.md" 'check value' 'fleet check value: fixture has the line before skip'
    out="$(run_check_value "$cfg" "$d/a.md" FLEET_GUIDANCE_SKIP=1)"
    [[ "$out" == "fleet-guidance: skipped"* ]] \
        && pass 'fleet check value: skip reports skipped' \
        || fail "fleet check value: skip printed '$out'"
    assert_not_contains "$cfg/CLAUDE.md" 'check value' 'fleet check value: skip removes the line with the block'
    assert_not_contains "$cfg/CLAUDE.md" 'FLEET GUIDANCE' 'fleet check value: skip removes both markers'
    [[ "$(cat "$cfg/CLAUDE.md")" == 'KEEP ME' ]] \
        && pass 'fleet check value: skip leaves only the personal content' \
        || fail 'fleet check value: skip left something besides the personal content'

    # (j) No digest tool: the version is unknown and no line is written.
    mkdir -p "$d/j-bin" "$d/j-cfg"
    for n in cat basename dirname mktemp awk cmp mv rm mkdir readlink tr grep head tail wc stat chmod git; do
        if command -v "$n" >/dev/null 2>&1; then ln -sf "$(command -v "$n")" "$d/j-bin/$n"; fi
    done
    usable_rm_in "$d/j-bin"
    out="$(env -u FLEET_GUIDANCE_SKIP -u FLEET_GUIDANCE_PAYLOAD_STAMP PATH="$d/j-bin" \
        CLAUDE_CONFIG_DIR="$d/j-cfg" CODEX_HOME="$d/no-codex" FLEET_GUIDANCE_RECEIPT=0 \
        FLEET_GUIDANCE_PAYLOAD="$d/a.md" "$(command -v bash)" "$hook" 2>&1)"
    [[ "$out" == "fleet-guidance: installed (vunknown, $bytes bytes)"* ]] \
        && pass 'fleet check value: with no digest tool the version reads unknown' \
        || fail "fleet check value: no-digest run printed '$out'"
    assert_contains "$d/j-cfg/CLAUDE.md" 'The canary is JADE-OTTER-35.' 'fleet check value: no-digest run delivers the payload'
    assert_not_contains "$d/j-cfg/CLAUDE.md" 'check value' 'fleet check value: no digest, no check line'

    # (k) base.md, the payload the owner's routes install, never carries the
    # line: only a block this hook writes does.
    assert_not_contains "$REPO_ROOT/agents-md/base.md" 'fleet-guidance check value:' \
        'fleet check value: base.md carries no check value line'
    cfg="$d/k-cfg"; mkdir -p "$cfg"
    env -u FLEET_GUIDANCE_SKIP -u FLEET_GUIDANCE_PAYLOAD_STAMP FLEET_GUIDANCE_PAYLOAD="$REPO_ROOT/agents-md/base.md" \
        CLAUDE_CONFIG_DIR="$cfg" CODEX_HOME="$d/no-codex" FLEET_GUIDANCE_RECEIPT=0 FLEET_GUIDANCE_OWNER=1 bash "$hook" >/dev/null
    check="$(sha256sum "$REPO_ROOT/agents-md/base.md" | cut -c57-64)"
    [[ "$(line_before_end "$cfg/CLAUDE.md")" == "fleet-guidance check value: $check" \
        && "$(grep -c -F 'fleet-guidance check value:' "$cfg/CLAUDE.md")" -eq 1 ]] \
        && pass 'fleet check value: the shipped payload is delivered with exactly one line' \
        || fail 'fleet check value: the shipped payload block lacks its one line'
}

# The layout pointer (see LAYOUT POINTER in fleet-memory.sh): an HTML comment
# straight after the BEGIN marker of the Claude Code block, giving the block's
# line count and saying the check value is the last line before the END marker.
# A session that read the file with `head -400` missed the check line (~line
# 500) on 2026-12-16; loaded memory strips the comment, so it costs nothing.
test_fleet_memory_layout_pointer() {
    echo ""
    echo "TEST: fleet-memory.sh (layout pointer)"
    local hook="$REPO_ROOT/.claude/hooks/fleet-memory.sh"
    local d="$TEST_DIR/fleetmem-layout"
    local begin_mark='<!-- BEGIN FLEET GUIDANCE (managed by _agent-guidance) — DO NOT EDIT -->'
    local end_mark='<!-- END FLEET GUIDANCE -->'
    local out rc cfg check line n
    mkdir -p "$d"
    run_layout() {
        local run_cfg="$1" run_codex="$2" run_payload="$3"
        shift 3
        env -u FLEET_GUIDANCE_SKIP -u FLEET_GUIDANCE_PAYLOAD -u FLEET_GUIDANCE_PAYLOAD_STAMP \
            CLAUDE_CONFIG_DIR="$run_cfg" CODEX_HOME="$run_codex" FLEET_GIT_HOOKS=off \
            FLEET_GUIDANCE_PAYLOAD="$run_payload" FLEET_GUIDANCE_RECEIPT=0 "$@" bash "$hook"
    }
    # The block's real length, BEGIN to END, both counted.
    block_lines() {
        awk -v b="$begin_mark" -v e="$end_mark" '$0 == b { s = NR } $0 == e && s { print NR - s + 1; exit }' "$1"
    }
    # The line straight after the BEGIN marker.
    after_begin() { grep -A1 -x -F -- "$begin_mark" "$1" | sed -n 2p; }
    # The count the pointer states.
    stated_lines() {
        sed -n 's/^<!-- fleet-guidance-layout: this block is \([0-9][0-9]*\) lines, .*-->$/\1/p' "$1"
    }
    line_before_end() { grep -B1 -x -F -- "$end_mark" "$1" | head -1; }

    # (a) A fresh Claude block opens with the pointer, which states its length.
    cfg="$d/a-cfg"; mkdir -p "$cfg"
    printf 'MY NOTE ABOVE\n' > "$cfg/CLAUDE.md"
    printf '# Fleet guidance\n\nThe canary is AMBER-HERON-12.\nSecond line.\n' > "$d/a.md"
    check="$(sha256sum "$d/a.md" | cut -c57-64)"
    out="$(run_layout "$cfg" "$d/no-codex" "$d/a.md")"; rc=$?
    [[ $rc -eq 0 && "$out" == "fleet-guidance: installed ("* ]] \
        && pass 'fleet layout pointer: fresh install exits 0 and reports installed' \
        || fail "fleet layout pointer: fresh install exited $rc with '$out'"
    line="$(after_begin "$cfg/CLAUDE.md")"
    [[ "$line" == '<!-- fleet-guidance-layout: '*' -->' ]] \
        && pass 'fleet layout pointer: the line after BEGIN is the pointer comment' \
        || fail "fleet layout pointer: the line after BEGIN is '$line'"
    [[ "$(grep -c '^<!-- fleet-guidance-layout: ' "$cfg/CLAUDE.md")" -eq 1 ]] \
        && pass 'fleet layout pointer: exactly one pointer line' \
        || fail 'fleet layout pointer: not exactly one pointer line'
    n="$(block_lines "$cfg/CLAUDE.md")"
    [[ -n "$n" && "$(stated_lines "$cfg/CLAUDE.md")" == "$n" ]] \
        && pass "fleet layout pointer: the stated count matches the block's $n lines" \
        || fail "fleet layout pointer: stated '$(stated_lines "$cfg/CLAUDE.md")' vs real '$n'"
    assert_contains "$cfg/CLAUDE.md" 'check value is its last line before the END marker' \
        'fleet layout pointer: the pointer says where the check value is'
    [[ "$(line_before_end "$cfg/CLAUDE.md")" == "fleet-guidance check value: $check" ]] \
        && pass 'fleet layout pointer: the check value stays the last line before END' \
        || fail "fleet layout pointer: line before END is '$(line_before_end "$cfg/CLAUDE.md")'"
    [[ "$(grep -c -F -- 'fleet-guidance check value:' "$cfg/CLAUDE.md")" -eq 1 ]] \
        && pass 'fleet layout pointer: the pointer does not carry the check label' \
        || fail 'fleet layout pointer: the check label appears on more than one line'
    [[ "$out" != *"layout"* ]] \
        && pass 'fleet layout pointer: stdout does not mention the pointer' \
        || fail "fleet layout pointer: stdout mentions it: '$out'"
    assert_contains "$cfg/CLAUDE.md" 'MY NOTE ABOVE' 'fleet layout pointer: personal content survives'

    # (b) A second run is current and byte-identical.
    cp "$cfg/CLAUDE.md" "$d/a.before"
    out="$(run_layout "$cfg" "$d/no-codex" "$d/a.md")"
    [[ "$out" == "fleet-guidance: current ("* ]] && cmp -s "$d/a.before" "$cfg/CLAUDE.md" \
        && pass 'fleet layout pointer: a second run is current and byte-identical' \
        || fail "fleet layout pointer: second run printed '$out' or changed the file"

    # (c) A payload with no final newline still gets an exact count.
    cfg="$d/c-cfg"; mkdir -p "$cfg"
    printf 'The canary is AMBER-HERON-13.\nNo newline at the end' > "$d/c.md"
    run_layout "$cfg" "$d/no-codex" "$d/c.md" >/dev/null
    n="$(block_lines "$cfg/CLAUDE.md")"
    [[ -n "$n" && "$(stated_lines "$cfg/CLAUDE.md")" == "$n" ]] \
        && pass 'fleet layout pointer: exact count for a payload without a final newline' \
        || fail "fleet layout pointer: no-newline payload stated '$(stated_lines "$cfg/CLAUDE.md")' vs real '$n'"

    # (d) A same-version block WITHOUT the pointer (what the previous hook
    # wrote) is rewritten with it and keeps the higher existing stamp.
    cfg="$d/d-cfg"; mkdir -p "$cfg"
    printf 'MY NOTE ABOVE\n' > "$cfg/CLAUDE.md"
    run_layout "$cfg" "$d/no-codex" "$d/a.md" >/dev/null
    sed -i -e '/^<!-- fleet-guidance-layout: /d' \
        -e 's/^<!-- fleet-guidance-delivered: .* -->$/<!-- fleet-guidance-delivered: 1700000900 -->/' \
        "$cfg/CLAUDE.md"
    assert_not_contains "$cfg/CLAUDE.md" 'fleet-guidance-layout' 'fleet layout pointer: fixture block lacks the pointer'
    out="$(run_layout "$cfg" "$d/no-codex" "$d/a.md")"; rc=$?
    [[ $rc -eq 0 && "$out" == "fleet-guidance: installed ("* ]] \
        && pass 'fleet layout pointer: a same-version block without it is rewritten' \
        || fail "fleet layout pointer: pointer-less block run exited $rc with '$out'"
    n="$(block_lines "$cfg/CLAUDE.md")"
    [[ "$(after_begin "$cfg/CLAUDE.md")" == '<!-- fleet-guidance-layout: '* && "$(stated_lines "$cfg/CLAUDE.md")" == "$n" ]] \
        && pass 'fleet layout pointer: the rewrite adds an accurate pointer after BEGIN' \
        || fail 'fleet layout pointer: the rewrite did not add an accurate pointer'
    assert_contains "$cfg/CLAUDE.md" 'fleet-guidance-delivered: 1700000900 -->' \
        'fleet layout pointer: the rewrite keeps the higher existing stamp'
    [[ "$(grep -c -F 'MY NOTE ABOVE' "$cfg/CLAUDE.md")" -eq 1 && "$(grep -c -F -- "$begin_mark" "$cfg/CLAUDE.md")" -eq 1 ]] \
        && pass 'fleet layout pointer: the rewrite leaves one note and one block' \
        || fail 'fleet layout pointer: the rewrite duplicated the note or the block'

    # (e) A stamp-only refresh keeps the pointer and its count accurate.
    out="$(run_layout "$cfg" "$d/no-codex" "$d/a.md" FLEET_GUIDANCE_PAYLOAD_STAMP=1700001000)"
    assert_contains "$cfg/CLAUDE.md" 'fleet-guidance-delivered: 1700001000 -->' \
        'fleet layout pointer: fixture took the higher caller stamp'
    n="$(block_lines "$cfg/CLAUDE.md")"
    [[ "$(grep -c '^<!-- fleet-guidance-layout: ' "$cfg/CLAUDE.md")" -eq 1 && "$(stated_lines "$cfg/CLAUDE.md")" == "$n" ]] \
        && pass 'fleet layout pointer: a stamp-only refresh keeps one accurate pointer' \
        || fail "fleet layout pointer: after the stamp refresh stated '$(stated_lines "$cfg/CLAUDE.md")' vs real '$n'"

    # (f) Codex loads HTML comments as text, so its block has no pointer, and
    # a second run leaves it alone rather than rewriting it every time.
    cfg="$d/f-cfg"; mkdir -p "$cfg" "$d/f-codex"
    out="$(run_layout "$cfg" "$d/f-codex" "$d/a.md")"
    assert_contains "$cfg/CLAUDE.md" 'fleet-guidance-layout' 'fleet layout pointer: Claude block has it beside Codex'
    assert_not_contains "$d/f-codex/AGENTS.md" 'fleet-guidance-layout' 'fleet layout pointer: Codex block has none'
    [[ "$(line_before_end "$d/f-codex/AGENTS.md")" == "fleet-guidance check value: $check" ]] \
        && pass 'fleet layout pointer: Codex block still ends with the check value' \
        || fail "fleet layout pointer: Codex line before END is '$(line_before_end "$d/f-codex/AGENTS.md")'"
    cp "$d/f-codex/AGENTS.md" "$d/f.before"
    out="$(run_layout "$cfg" "$d/f-codex" "$d/a.md")"
    [[ "$out" == "fleet-guidance: current ("* ]] && cmp -s "$d/f.before" "$d/f-codex/AGENTS.md" \
        && pass 'fleet layout pointer: a second run leaves the Codex block byte-identical' \
        || fail "fleet layout pointer: second Codex run printed '$out' or changed the file"
}
