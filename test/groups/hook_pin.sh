# shellcheck shell=bash
# The hook_pin group's tests, sourced by test/run-tests.sh, which owns the
# fixtures, helpers and globals they use. Split out of run-tests.sh by
# scripts/split-run-tests.py (#757 H9); the group's run order is its
# GROUP_hook_pin array in run-tests.sh.

test_hook_pin_unchanged() {
    echo ""
    echo "=== Test: bump-hook-pin.sh (registry advanced, hook unchanged) ==="

    rm -rf "$HOOK_PIN_DIR"
    mkdir -p "$HOOK_PIN_DIR/registry/.claude/hooks" "$HOOK_PIN_DIR/bare"
    git init --initial-branch=main "$HOOK_PIN_DIR/registry" >/dev/null 2>&1
    git -C "$HOOK_PIN_DIR/registry" config commit.gpgsign false
    hook_pin_commit_hook "v1" "add the hook"

    local pinned_ref pinned_sha
    pinned_ref=$(hook_pin_registry_head)
    pinned_sha=$(hook_pin_hook_text "v1" | sha256sum | cut -d' ' -f1)

    # The registry moves on, for something that is not the hook.
    hook_pin_advance_registry "an unrelated skill edit"
    hook_pin_advance_registry "an ADR"

    hook_pin_seed_target "$pinned_ref" "$pinned_sha" "v1"

    local out="$TEST_DIR/hook-pin-unchanged.txt"
    run_hook_pin "$out"

    if [[ $HOOK_PIN_EXIT -eq 0 ]]; then
        pass "hook pin: a run with nothing to do exits 0"
    else
        fail "hook pin: a run with nothing to do exits 0 — got $HOOK_PIN_EXIT: $(cat "$out")"
    fi
    assert_contains "$out" "byte-identical to the pinned one" \
        "hook pin: it says the hook is unchanged"
    assert_no_hook_pin_branch "hook pin: two commits past the pin, it still proposes nothing"
    if [[ ! -s "$HOOK_PIN_PR_LOG" ]]; then
        pass "hook pin: no pull request is opened for a registry that only moved"
    else
        fail "hook pin: it opened a pull request for a hook that did not change"
    fi
}

# ── Test 9a2: read_repos_yml's stream separation, in the three copies the
#    sync leg cannot reach ──────────────────────────────────────────────────
#
# `read_repos_yml` is duplicated verbatim in sync.sh, drift-report.sh,
# bump-consumer-locks.sh and bump-hook-pin.sh, and one process loads exactly
# one of those copies. test_sync_agents_sync_yml_unreadable's noisy-yq leg
# covers sync.sh's; this covers the other three, because nothing did — measured
# 2026-08-29, reverting any single copy to the old `out=$(yq ... 2>&1)`
# spelling left the suite at 959 passed / 0 failed.
#
# What `2>&1` corrupts is the SINGLE-VALUE reads specifically, and that is why
# each leg below is keyed on one. A list expression (`.exclude // [] | .[]`)
# merely gains a bogus FIRST ELEMENT that matches no repo name, so the
# exclusion list is not an observable at all; a scalar comes back as TWO LINES
# with the real answer second, and every consumer of it then reasons about the
# warning. Each needle here was checked both ways against these same fixtures:
#
#   drift-report.sh         `default_sections` decides the Sections cell of a
#                           repo with no `.agents-sync.yml`. Healthy: `rust`.
#                           Reverted: a cell reading `Flag --tojson has been
#                           deprecated, please use -o=json instead rust`,
#                           PUBLISHED into the report.
#   bump-consumer-locks.sh  `.skills_bootstrap.registry` decides which checkout
#                           is the registry. Healthy: `Bumping consumer locks
#                           onto bumporg/agentskills`, exit 0. Reverted:
#                           `ERROR: no checkout configured for Flag --tojson …`
#                           and exit 2, before any repo is looked at.
#   bump-hook-pin.sh        all four pins at once. Healthy: `current pin:
#                           pinorg/agentskills@… digest <sha12>` and an
#                           unchanged verdict. Reverted: `BUMP_CHECKOUTS names
#                           no path for Flag --tojson …` and exit 1.
#
# Sited here because this is the first point in the run where all three
# fixtures exist together: bumporg's registry checkout from setup_bump_repos,
# and $HOOK_PIN_DIR from test_hook_pin_unchanged immediately above — whose
# "nothing to do" state the dry run below re-reads and does not disturb.
test_repos_yml_scalars_under_noisy_yq() {
    echo ""
    echo "=== Test: read_repos_yml keeps yq's streams apart (drift, bumper, hook pin) ==="

    setup_noisy_yq_dir
    local noisy_bin="$TEST_DIR/bin-yq-noisy"
    local out rpt exit_code

    # ── drift-report.sh ──────────────────────────────────────────────────
    out="$TEST_DIR/noisy-yq-drift.txt"
    rpt="$TEST_DIR/noisy-yq-drift.md"
    exit_code=0
    GITHUB_REPOSITORY_OWNER=testorg \
    MOCK_BARE_DIR="$TEST_DIR/bare" \
    REPOS_YML="$TEST_DIR/repos.yml" \
    DRIFT_REPORT_OUTPUT="$rpt" \
    PATH="$noisy_bin:$TEST_DIR/bin:$PATH" \
    "$REPO_ROOT/scripts/drift-report.sh" > "$out" 2>&1 || exit_code=$?

    # A WHOLE-CELL match, for the reason the sync-yml leg gives: the corrupted
    # cell still ENDS in `rust`, so a substring needle would pass against
    # exactly the output this leg exists to forbid.
    assert_row_contains "$rpt" "repo-no-sync" "rust" \
        "noisy yq (drift): default_sections is the section list and nothing else"
    assert_not_contains "$rpt" "Flag --tojson" \
        "noisy yq (drift): nothing yq wrote to stderr is published in the report"
    if [[ $exit_code -eq 0 ]]; then
        pass "noisy yq (drift): the run exits 0"
    else
        fail "noisy yq (drift): the run exits 0 — got $exit_code"
    fi

    # ── bump-consumer-locks.sh ───────────────────────────────────────────
    #
    # Invoked directly rather than through run_bump, and BUMP_REGISTRY is
    # deliberately left unset: the script reads the pin only when that variable
    # is empty (`BUMP_REGISTRY="${BUMP_REGISTRY:-}"`), and run_bump hardcodes
    # it — so riding that helper would short-circuit the one read this leg is
    # about. The repos.yml is derived from the shared fixture with that single
    # key repointed at the registry bumporg actually has a checkout for.
    local bump_yml="$TEST_DIR/repos-noisy-yq-bump.yml"
    sed 's|^  registry: bootorg/agentskills$|  registry: bumporg/agentskills|' \
        "$TEST_DIR/repos.yml" > "$bump_yml"
    # Asserted rather than assumed: a sed that matched nothing leaves the pin
    # naming a registry with no checkout, which fails the leg below for a
    # reason that has nothing to do with yq's stderr.
    if grep -qF "registry: bumporg/agentskills" "$bump_yml"; then
        pass "noisy yq (bumper): the derived repos.yml pins the registry bumporg holds"
    else
        fail "noisy yq (bumper): the derived repos.yml does not pin bumporg/agentskills, so the run below would fail for the wrong reason"
    fi

    out="$TEST_DIR/noisy-yq-bump.txt"
    GITHUB_REPOSITORY_OWNER=bumporg \
    MOCK_BARE_DIR="$TEST_DIR/bare" \
    MOCK_PR_LOG="$BUMP_PR_LOG" \
    MOCK_PR_BODY_DIR="$BUMP_PR_BODY_DIR" \
    REPOS_YML="$bump_yml" \
    BUMP_CHECKOUTS="$BUMP_CHECKOUTS_ARG" \
    PATH="$noisy_bin:$TEST_DIR/bin:$PATH" \
    "$REPO_ROOT/scripts/bump-consumer-locks.sh" --dry-run > "$out" 2>&1 || true

    # No exit-code assertion here, and that is deliberate rather than an
    # omission: bumporg carries `repo-error`, whose lock pins a ref that cannot
    # resolve, so a walk of that whole owner counts one failure and exits 1
    # whatever yq does. The discriminating fact is upstream of the walk — the
    # corrupted read never reaches a repo at all, because the two-line registry
    # matches no BUMP_CHECKOUTS entry and the script refuses at that point.
    assert_contains "$out" "Bumping consumer locks onto bumporg/agentskills" \
        "noisy yq (bumper): the registry pin is the bare OWNER/REPO"
    assert_not_contains "$out" "no checkout configured for" \
        "noisy yq (bumper): the registry it resolved is one the run has a checkout for"
    assert_not_contains "$out" "Flag --tojson" \
        "noisy yq (bumper): nothing yq wrote to stderr reached a value it acts on"

    # ── bump-hook-pin.sh ─────────────────────────────────────────────────
    #
    # The one of the four that reads all four pins, so the digest below is the
    # sharpest needle available: `${PIN_SHA256:0:12}` is a warning's first
    # twelve characters the moment the streams are folded together.
    local pinned_sha
    pinned_sha=$(hook_pin_hook_text "v1" | sha256sum | cut -d' ' -f1)
    out="$TEST_DIR/noisy-yq-hook-pin.txt"
    HOOK_PIN_PATH_PREFIX_FOR_RUN="$noisy_bin" run_hook_pin "$out" --dry-run
    unset HOOK_PIN_PATH_PREFIX_FOR_RUN

    assert_contains "$out" "current pin: pinorg/agentskills@" \
        "noisy yq (hook pin): the registry pin is the bare OWNER/REPO"
    assert_contains "$out" "digest ${pinned_sha:0:12}" \
        "noisy yq (hook pin): the sha256 pin is the bare digest"
    assert_contains "$out" "byte-identical to the pinned one" \
        "noisy yq (hook pin): the pins it read still describe the hook on disk"
    assert_not_contains "$out" "Flag --tojson" \
        "noisy yq (hook pin): nothing yq wrote to stderr reached a pin"
    if [[ $HOOK_PIN_EXIT -eq 0 ]]; then
        pass "noisy yq (hook pin): the run exits 0"
    else
        fail "noisy yq (hook pin): the run exits 0 — got $HOOK_PIN_EXIT"
    fi
}

test_hook_pin_dry_run() {
    echo ""
    echo "=== Test: bump-hook-pin.sh --dry-run ==="

    hook_pin_commit_hook "v2" "change the hook"

    local out="$TEST_DIR/hook-pin-dry.txt"
    run_hook_pin "$out" --dry-run

    assert_contains "$out" "The hook has CHANGED" "hook pin: the dry run notices the change"
    assert_contains "$out" "DRY RUN — would re-pin" "hook pin: the dry run says what it would do"
    assert_no_hook_pin_branch "hook pin: --dry-run pushes nothing"
    if [[ ! -s "$HOOK_PIN_PR_LOG" ]]; then
        pass "hook pin: --dry-run opens no pull request"
    else
        fail "hook pin: --dry-run opened a pull request"
    fi

    # FAILING CLOSED on the write side. `--dry-runn` must stop the run, not
    # leave DRY_RUN=false and go on to clone, commit and push under a token
    # that can do all three.
    out="$TEST_DIR/hook-pin-typo.txt"
    run_hook_pin "$out" --dry-runn
    if [[ $HOOK_PIN_EXIT -eq 2 ]]; then
        pass "hook pin: a mistyped --dry-run is refused, not treated as a live run"
    else
        fail "hook pin: a mistyped --dry-run exited $HOOK_PIN_EXIT, not 2 — $(cat "$out")"
    fi
    assert_no_hook_pin_branch "hook pin: the mistyped flag pushed nothing"

    # ── the listing that SUCCEEDS and still writes to stderr ─────────────
    #
    # This script's open-PR query is the sharpest instance of the whole class,
    # because it decides on the SHAPE of the answer rather than on the status:
    # `--jq '.[0].number // empty'` prints nothing and exits 0 when no pull
    # request is open, so EMPTY is the entire signal for "there is work to do".
    # gh writes to stderr while exiting 0 in ordinary conditions, and a merged
    # capture turns that emptiness into a PR number — after which the script
    # reports the bump as already proposed, prints its own success banner and
    # exits 0 having written nothing. Nothing goes red, scheduled-run-health
    # sees a success, and the pin never advances: the exact failure this script
    # exists to close, wearing the log of a healthy night.
    #
    # `--dry-run` because the decision under test happens before any write, and
    # this leg should not be the one that publishes a branch the next test
    # measures.
    out="$TEST_DIR/hook-pin-prlist-notice.txt"
    HOOK_PIN_PR_LIST_NOTICE_FOR_RUN="pinorg_guidance" \
        run_hook_pin "$out" --dry-run
    unset HOOK_PIN_PR_LIST_NOTICE_FOR_RUN

    assert_contains "$out" "DRY RUN — would re-pin" \
        "hook pin notice: a notice on gh's stderr does not become a PR number"
    assert_not_contains "$out" "already proposes a hook pin bump" \
        "hook pin notice: no phantom pull request is reported"
    assert_not_contains "$out" "already proposed" \
        "hook pin notice: the run does not exit through the no-op banner"
    if [[ $HOOK_PIN_EXIT -eq 0 ]]; then
        pass "hook pin notice: the run exits 0"
    else
        fail "hook pin notice: the run exits 0 — got $HOOK_PIN_EXIT: $(cat "$out")"
    fi
    assert_no_hook_pin_branch "hook pin notice: --dry-run still pushes nothing"
}

test_hook_pin_proposes() {
    echo ""
    echo "=== Test: bump-hook-pin.sh (the hook changed) ==="

    local target_ref target_sha comments_before
    target_ref=$(hook_pin_registry_head)
    target_sha=$(hook_pin_hook_text "v2" | sha256sum | cut -d' ' -f1)
    comments_before=$(grep -c '^[[:space:]]*#' "$HOOK_PIN_DIR/work/repos.yml")

    local out="$TEST_DIR/hook-pin-propose.txt"
    run_hook_pin "$out"

    if [[ $HOOK_PIN_EXIT -eq 0 ]]; then
        pass "hook pin: the bump run exits 0"
    else
        fail "hook pin: the bump run exits 0 — got $HOOK_PIN_EXIT: $(cat "$out")"
    fi

    local branch_sha; branch_sha=$(hook_pin_branch_sha)
    if [[ -n "$branch_sha" ]]; then
        pass "hook pin: the bump branch was pushed"
    else
        fail "hook pin: the bump branch was pushed — $(cat "$out")"
        return
    fi

    local pushed_yml="$TEST_DIR/hook-pin-pushed.yml"
    hook_pin_file_at "$branch_sha" "repos.yml" > "$pushed_yml"

    assert_contains "$pushed_yml" "ref: $target_ref" "hook pin: ref moved to the registry's head"
    assert_contains "$pushed_yml" "sha256: $target_sha" "hook pin: sha256 is the digest of the bytes at that commit"

    # THE PIN AND THE SELF-HOSTED COPY IN ONE COMMIT. Compared as a digest
    # rather than by marker: the digest is the thing test 7b checks, so this
    # asserts the property that test actually enforces.
    local pushed_hook_sha
    pushed_hook_sha=$(hook_pin_file_at "$branch_sha" ".claude/hooks/skills-bootstrap.sh" | sha256sum | cut -d' ' -f1)
    if [[ "$pushed_hook_sha" == "$target_sha" ]]; then
        pass "hook pin: the self-hosted hook moved in the same commit, to the digest the pin now names"
    else
        fail "hook pin: the self-hosted hook hashes to ${pushed_hook_sha:0:12}… but the new pin says ${target_sha:0:12}… — test 7b would fail on this bump's own PR"
    fi

    # THE WRITE IS SURGICAL. Every comment line survives, and the old values
    # are gone rather than merely joined by the new ones.
    local comments_after; comments_after=$(grep -c '^[[:space:]]*#' "$pushed_yml")
    if [[ "$comments_after" == "$comments_before" ]]; then
        pass "hook pin: all $comments_before comment lines survived the write"
    else
        fail "hook pin: repos.yml went from $comments_before comment lines to $comments_after — the write re-serialised the document instead of patching two lines"
    fi
    assert_contains "$pushed_yml" "A long explanatory comment that must survive the write untouched." \
        "hook pin: the block's own explanatory comment is intact"
    assert_contains "$pushed_yml" "# A trailing block, after the one that moves." \
        "hook pin: the block after the edited one is intact"

    # Exactly two lines differ from the seed, and they are the two scalars.
    local changed
    changed=$(diff <(git -C "$HOOK_PIN_DIR/bare/pinorg_guidance" show main:repos.yml) "$pushed_yml" \
        | grep -c '^[<>]' || true)
    if [[ "$changed" == "4" ]]; then
        pass "hook pin: exactly two lines of repos.yml changed"
    else
        fail "hook pin: $((changed / 2)) lines of repos.yml changed, expected 2"
    fi

    if grep -q "pr-created" "$HOOK_PIN_PR_LOG"; then
        pass "hook pin: a pull request was opened"
    else
        fail "hook pin: no pull request was opened"
    fi

    # The body has to disclose the thing a reviewer cannot see in the diff:
    # that merging fans a hook into the whole allowlist.
    local body="$HOOK_PIN_BODY_DIR/target.body"
    if [[ -f "$body" ]]; then
        assert_contains "$body" "What merging this does" "hook pin: the body states what merging does"
        assert_contains "$body" "$target_ref" "hook pin: the body names the commit being pinned"
    else
        fail "hook pin: no PR body was captured at $body"
    fi
}

# ── Test 9c2: a failing `gh pr list` stops the run ───────────────────────
#
# `gh pr list ... 2>/dev/null || true` made "there is no open pull request" and
# "I could not ask" the same empty string — gh prints an HTTP error body to
# stdout and never runs the --jq filter. The refusal further down then stated
# the first as a FACT and printed a remedy for it: "Delete that branch (its PR
# is not open)". Deleting the head branch of an open pull request closes it on
# GitHub and discards whatever review was pending, so the wrong answer here is
# not merely wrong, it is an instruction to destroy the thing it misread.
test_hook_pin_pr_list_failure() {
    echo ""
    echo "=== Test: bump-hook-pin.sh (the open-PR query cannot be answered) ==="

    local out="$TEST_DIR/hook-pin-listfail.txt"
    local prs_before
    prs_before=$(wc -l < "$HOOK_PIN_PR_LOG")

    # ── The occupied branch the forbidden remedy is ABOUT, seeded for the
    # length of this test and removed again at the end.
    #
    # Without it the scenario cannot reach the refusal at all: nothing in this
    # lane has pushed a bump branch yet at this point, so the old spelling's
    # empty answer pushed cleanly, opened a pull request, and printed no remedy
    # — measured, and the needle below then matched nothing whatever the script
    # did, which is the shape of a guard that cannot fail. `occupied` means BOTH
    # halves of that arm's condition: a commit `main` does not contain, so the
    # push is a non-fast-forward, carrying a repos.yml that is NOT this run's
    # pin, so the adoption check above the refusal does not claim the branch
    # first.
    #
    # Torn down again because the next test in the lane pushes this same branch
    # name for real, and a stranger's commit parked on it would refuse that push
    # for a reason that test is not about.
    local bare="$HOOK_PIN_DIR/bare/pinorg_guidance"
    local occupied="$TEST_DIR/hook-pin-occupied" occupied_sha
    rm -rf "$occupied"
    git clone -q "$bare" "$occupied"
    git -C "$occupied" config commit.gpgsign false
    echo "somebody else's work, on the name this bumper wants" > "$occupied/NOTES.md"
    git -C "$occupied" add -A
    git -C "$occupied" -c user.name="A Human" -c user.email="human@example.com" \
        commit -q -m "a commit this bumper did not write"
    git -C "$occupied" push -q origin "HEAD:refs/heads/hook-pin-bump/update"
    occupied_sha=$(hook_pin_branch_sha)
    if [[ -z "$occupied_sha" ]]; then
        fail "pr-list failure: the occupied branch was not seeded, so the remedy below is unreachable"
        rm -rf "$occupied"
        return
    fi

    HOOK_PIN_PR_LIST_FAILS_FOR_RUN="pinorg_guidance" run_hook_pin "$out"

    assert_contains "$out" "could not list open pull requests" \
        "pr-list failure: the run says the question went unanswered"
    if [[ $HOOK_PIN_EXIT -ne 0 ]]; then
        pass "pr-list failure: the run exits non-zero"
    else
        fail "pr-list failure: the run exits non-zero (got 0): $(cat "$out")"
    fi
    # The two things the old spelling let it do on an unanswered question.
    # The remedy is read out of the script (see hook_pin_occupied_branch_remedy)
    # rather than re-typed, because the re-typed version of this needle had
    # already stopped matching anything the script prints.
    local occupied_remedy
    occupied_remedy=$(hook_pin_occupied_branch_remedy)
    if [[ -n "$occupied_remedy" ]]; then
        assert_not_contains "$out" "$occupied_remedy" \
            "pr-list failure: it does NOT advise deleting a branch whose PR it could not check"
    else
        fail "pr-list failure: could not read the occupied-branch remedy out of bump-hook-pin.sh, so this assertion has no needle"
    fi
    # Not assert_no_hook_pin_branch: a branch legitimately exists now, and the
    # claim is that this run left it exactly as it found it.
    if [[ "$(hook_pin_branch_sha)" == "$occupied_sha" ]]; then
        pass "pr-list failure: the occupied branch was left exactly as it was"
    else
        fail "pr-list failure: the occupied branch was written to — $occupied_sha -> $(hook_pin_branch_sha)"
    fi
    if [[ "$(wc -l < "$HOOK_PIN_PR_LOG")" == "$prs_before" ]]; then
        pass "pr-list failure: no pull request opened"
    else
        fail "pr-list failure: no pull request opened — $(cat "$HOOK_PIN_PR_LOG")"
    fi

    git -C "$bare" update-ref -d "refs/heads/hook-pin-bump/update"
    rm -rf "$occupied"
}

# ── Test 9c3: a branch that outlived its pull request is ADOPTED ──────────
#
# The permanent-and-invisible state, and the one combination this script may
# not produce. One night the branch pushes and `gh pr create` dies — a
# transient 5xx, a rate limit, an App holding Contents:write but not Pull
# requests:write — so the branch exists and the pull request does not. The same
# dead end is reached with no failure at all if somebody CLOSES the bump PR
# without deleting its branch.
#
# From there the default branch still carries the OLD pin, so every later run
# gets past anti-churn, finds no open pull request, rebuilds the same commit on
# the same parent with only a later committer timestamp, and pushes a
# non-fast-forward onto its own already-correct branch. The old arm logged a
# WARN and exited 0 — green every night, so scheduled-run-health never fires,
# while all ten allowlisted repos keep delivering the pre-change hook. Nothing
# else reaps this branch: sync.sh's stale-branch cleanup is scoped to
# `agents-md-sync/update`.
#
# This test needs no fixture of its own — it is exactly the state
# test_hook_pin_proposes leaves behind, read with no MOCK_PR_DIR, which is what
# makes it the state a real run lands in.
test_hook_pin_orphaned_branch() {
    echo ""
    echo "=== Test: bump-hook-pin.sh (a branch whose PR never opened) ==="

    local out="$TEST_DIR/hook-pin-orphan.txt"
    local before prs_before
    before=$(hook_pin_branch_sha)
    prs_before=$(grep -c "pr-created" "$HOOK_PIN_PR_LOG" || true)

    if [[ -z "$before" ]]; then
        fail "orphaned branch: no bump branch exists, so this test asserts nothing"
        return
    fi

    # THE REBUILT COMMIT GETS A FIXED DATE, and that is what makes four of the
    # five assertions below able to fail at all.
    #
    # bump-hook-pin.sh rebuilds the same tree on the same parent with the same
    # message under a fixed bot identity, so the ONLY thing separating this
    # run's commit from the one test_hook_pin_proposes pushed is the timestamp
    # — and two runs landing in the same wall-clock second produce the SAME
    # SHA. When they do, the push reports "Everything up-to-date" and succeeds,
    # `gh pr create` runs, and the branch sha is unchanged: the run exits 0, a
    # pull request appears, the branch was not rewritten, and nothing was
    # mistaken for a stranger's branch — every assertion here except the
    # "adopting that branch" one passes over a script with the adoption arm
    # REVERTED. Pinned to a date in the past, the rebuilt commit can never
    # collide with one written at today's clock, so a reverted script really
    # does attempt the non-fast-forward push this test exists to watch it not
    # need.
    local pinned_date="2020-01-01T00:00:00+0000"
    GIT_AUTHOR_DATE="$pinned_date" GIT_COMMITTER_DATE="$pinned_date" \
        run_hook_pin "$out"

    # And the precondition stated rather than assumed: the tip this run had to
    # recognise was written at a different date, so "the branch was reused, not
    # re-pushed" below cannot be satisfied by two commits that hash the same.
    local tip_date
    tip_date=$(git -C "$HOOK_PIN_DIR/bare/pinorg_guidance" \
        log -1 --format=%cI "refs/heads/hook-pin-bump/update" 2>/dev/null || true)
    if [[ -n "$tip_date" && "$tip_date" != "2020-01-01T00:00:00+00:00" ]]; then
        pass "orphaned branch: the rebuilt commit cannot collide with the branch tip"
    else
        fail "orphaned branch: branch tip is dated '$tip_date' — a sha collision would satisfy the assertions below"
    fi

    if [[ $HOOK_PIN_EXIT -eq 0 ]]; then
        pass "orphaned branch: the run exits 0"
    else
        fail "orphaned branch: the run exits 0 — got $HOOK_PIN_EXIT: $(cat "$out")"
    fi
    assert_contains "$out" "adopting that branch rather than pushing again" \
        "orphaned branch: it recognises the branch as its own proposal"

    # THE POINT: the run must REACH `gh pr create`. Without that it is merely a
    # politer version of the same stall.
    local prs_after
    prs_after=$(grep -c "pr-created" "$HOOK_PIN_PR_LOG" || true)
    if [[ "$prs_after" -gt "$prs_before" ]]; then
        pass "orphaned branch: the missing pull request was finally opened"
    else
        fail "orphaned branch: still no pull request — $prs_before before, $prs_after after"
    fi

    # And it adopted rather than rewrote: the branch this run reused is the one
    # the previous run pushed, byte for byte.
    if [[ "$(hook_pin_branch_sha)" == "$before" ]]; then
        pass "orphaned branch: the existing branch was reused, not re-pushed"
    else
        fail "orphaned branch: the branch was rewritten — $before -> $(hook_pin_branch_sha)"
    fi
    assert_not_contains "$out" "refusing to force-push over it" \
        "orphaned branch: it is NOT mistaken for a stranger's branch"
}

test_hook_pin_already_proposed() {
    echo ""
    echo "=== Test: bump-hook-pin.sh (a bump PR is already open) ==="

    local before; before=$(hook_pin_branch_sha)
    mkdir -p "$TEST_DIR/hook-pin-prs"
    cat > "$TEST_DIR/hook-pin-prs/pinorg_guidance.json" <<'JSON'
[{"number": 77, "headRefName": "hook-pin-bump/update"}]
JSON

    local out="$TEST_DIR/hook-pin-open.txt"
    HOOK_PIN_PR_DIR_FOR_RUN="$TEST_DIR/hook-pin-prs" run_hook_pin "$out"

    if [[ $HOOK_PIN_EXIT -eq 0 ]]; then
        pass "hook pin: a run with a PR already open exits 0"
    else
        fail "hook pin: a run with a PR already open exits 0 — got $HOOK_PIN_EXIT: $(cat "$out")"
    fi
    assert_contains "$out" "PR #77 already proposes a hook pin bump" \
        "hook pin: it names the open PR rather than pushing again"
    if [[ "$(hook_pin_branch_sha)" == "$before" ]]; then
        pass "hook pin: the existing bump branch was left exactly as it was"
    else
        fail "hook pin: the bump branch was rewritten while a PR was open on it"
    fi
}

test_hook_pin_refuses_broken_hook() {
    echo ""
    echo "=== Test: bump-hook-pin.sh (the hook at HEAD does not parse) ==="

    local before; before=$(hook_pin_branch_sha)
    # Valid UTF-8, obviously a shell script, and unparseable: an unterminated
    # `if`. `bash -n` is the only thing between this and every allowlisted
    # repo running it at session start.
    printf '#!/usr/bin/env bash\nif [ -z "$x" ]; then\n  echo broken\n' \
        > "$HOOK_PIN_DIR/registry/.claude/hooks/skills-bootstrap.sh"
    git -C "$HOOK_PIN_DIR/registry" add -A
    git -C "$HOOK_PIN_DIR/registry" commit -q -m "a hook that does not parse"

    local out="$TEST_DIR/hook-pin-broken.txt"
    run_hook_pin "$out"

    if [[ $HOOK_PIN_EXIT -ne 0 ]]; then
        pass "hook pin: a hook that does not parse fails the run"
    else
        fail "hook pin: a hook that does not parse was accepted — $(cat "$out")"
    fi
    assert_contains "$out" "does not parse as bash" "hook pin: it says why it refused"
    if [[ "$(hook_pin_branch_sha)" == "$before" ]]; then
        pass "hook pin: nothing was pushed for the unparseable hook"
    else
        fail "hook pin: it pushed a branch for a hook that does not parse"
    fi

    # An empty hook is the other shape a digest is equally happy to record.
    : > "$HOOK_PIN_DIR/registry/.claude/hooks/skills-bootstrap.sh"
    git -C "$HOOK_PIN_DIR/registry" add -A
    git -C "$HOOK_PIN_DIR/registry" commit -q -m "an empty hook"
    out="$TEST_DIR/hook-pin-empty.txt"
    run_hook_pin "$out"
    if [[ $HOOK_PIN_EXIT -ne 0 ]]; then
        pass "hook pin: an empty hook fails the run"
    else
        fail "hook pin: an empty hook was accepted — $(cat "$out")"
    fi
    assert_contains "$out" "is empty at" "hook pin: it says the hook was empty"
}

test_hook_pin_workflow_wiring() {
    echo ""
    echo "=== Test: skills-lock-bump.yml runs the hook-pin bumper ==="

    local wf="$REPO_ROOT/.github/workflows/skills-lock-bump.yml"
    if [[ ! -f "$wf" ]]; then
        fail "hook pin wiring: $wf is missing"
        return
    fi
    # PARSED, NOT GREPPED, and the reason is recorded on workflow_step_by_run:
    # the first version of this test grepped for `if: success() || failure()`
    # and passed with that key deleted, matching the comment that quotes it.
    # S5: scoped to the "bump" job by name (this workflow's only job today) —
    # the same job-scoping workflow_steps already requires, so an unscoped
    # search here can't later be fooled by a same-needle decoy step in a job
    # added ahead of "bump".
    local facts="$TEST_DIR/hook-pin-wiring.txt" err="$TEST_DIR/hook-pin-wiring.err"
    if ! workflow_step_by_run "$wf" "scripts/bump-hook-pin.sh" bump > "$facts" 2> "$err"; then
        fail "hook pin wiring: could not parse $wf — $(head -1 "$err")"
        return
    fi
    if grep -qxF "found" "$facts"; then
        pass "hook pin wiring: the nightly workflow has a step that runs the script"
    else
        fail "hook pin wiring: no step in $wf runs scripts/bump-hook-pin.sh — the script exists and nothing calls it, which is the failure ADR 0010 exists to close"
        return
    fi

    # The step must survive a failure in the lock pass: the two lanes share a
    # checkout and a token and nothing else, so an owner whose consumer bump
    # failed is no reason to leave the hook pin stale another day. `always()`
    # is NOT acceptable — it would also run after a cancellation, which is the
    # one case where someone has deliberately stopped the run mid-flight.
    local step_if; step_if=$(awk '$1 == "if" { $1 = ""; sub(/^ /, ""); print }' "$facts")
    if [[ "$step_if" == "success() || failure()" ]]; then
        pass "hook pin wiring: the step's if: is success() || failure()"
    else
        fail "hook pin wiring: the step's if: is '${step_if:-nothing}', not 'success() || failure()' — a failed lock pass would freeze the hook pin indefinitely, and always() would push after a cancellation"
    fi

    # `${{ inputs.* }}` reaches the script through the environment, never
    # interpolated into the `run:` body — Actions echoes the rendered command
    # to a log this account treats as public (AGENTS.md, "Data exposure in CI
    # and public repos").
    if grep -qxF "env DRY_RUN" "$facts"; then
        pass "hook pin wiring: the dry-run input is passed through the environment"
    else
        fail "hook pin wiring: the step declares no DRY_RUN env key — the input is reaching the script some other way"
    fi
    if grep -qxF "interpolates" "$facts"; then
        fail "hook pin wiring: the run: body interpolates a \${{ }} expression — it is rendered into the shell line Actions echoes to the log"
    else
        pass "hook pin wiring: the run: body interpolates nothing"
    fi
}
