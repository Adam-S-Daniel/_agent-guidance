# shellcheck shell=bash
# The sweep_merge group's tests, sourced by test/run-tests.sh, which owns the
# fixtures, helpers and globals they use. Split out of run-tests.sh by
# scripts/split-run-tests.py (#757 H9); the group's run order is its
# GROUP_sweep_merge array in run-tests.sh.

test_bump_sweep_dry_run() {
    echo ""
    echo "=== Test: bump-consumer-locks.sh --dry-run (the sweep) ==="

    setup_sweep_repos

    local ready_before nochecks_before prs_before
    ready_before=$(sweep_main_sha repo-zz-ready)
    nochecks_before=$(sweep_main_sha repo-nochecks)
    prs_before=$(wc -l < "$BUMP_PR_LOG")

    run_sweep "$TEST_DIR/sweep-dry.txt" --dry-run
    local log="$TEST_DIR/sweep-dry.txt"

    assert_contains "$log" "[DRY RUN] Would merge bumporg/repo-zz-ready#111" "sweep dry-run: names the merge it would make"
    assert_contains "$log" "[DRY RUN] Would merge bumporg/repo-nochecks#106" "sweep dry-run: names every merge, not just the first"
    assert_contains "$log" "0 merged" "sweep dry-run: merges nothing"
    # The decisions are still made and still reported — a dry run is what a
    # reviewer reads to find out what tonight would do.
    assert_contains "$log" "bumporg/repo-failing#104: not merged" "sweep dry-run: still reports the ones it would refuse"

    if [[ "$(sweep_main_sha repo-zz-ready)" == "$ready_before" \
          && "$(sweep_main_sha repo-nochecks)" == "$nochecks_before" ]]; then
        pass "sweep dry-run: no default branch moved"
    else
        fail "sweep dry-run: no default branch moved"
    fi
    if [[ "$(wc -l < "$BUMP_PR_LOG")" == "$prs_before" ]]; then
        pass "sweep dry-run: gh pr merge was never called"
    else
        fail "sweep dry-run: gh pr merge was never called — $(tail -1 "$BUMP_PR_LOG")"
    fi
    if [[ -f "$SWEEP_PR_DIR/bumporg_repo-zz-ready.json" ]] \
       && grep -q '"number": *111' "$SWEEP_PR_DIR/bumporg_repo-zz-ready.json"; then
        pass "sweep dry-run: the pull request is still open"
    else
        fail "sweep dry-run: the pull request is still open"
    fi

    # ── a listing that SUCCEEDS and still writes to stderr ───────────────
    #
    # Every refusal above turns on what the listing SAID. This one is about
    # what a listing that said the right thing also wrote to stderr on the way
    # — gh's ordinary deprecation and auth-expiry lines, emitted while exiting
    # 0. Merged into the capture they are mapfile'd into $numbers alongside the
    # real ones and become PR NUMBERS THIS SWEEP THEN ACTS ON, so the mechanism
    # runs in the opposite direction to bump-hook-pin.sh's: there a phantom line
    # suppresses the night's work, here it manufactures work that does not
    # exist. Against a real repo it is a merge attempt on a number nobody
    # opened.
    #
    # The signature is `$repo_name#$number` with the warning in the number
    # position, which nothing a healthy run prints can produce; the surviving
    # real merge below is the control that keeps the absence assertion from
    # passing over a sweep that simply did nothing.
    BUMP_PR_LIST_NOTICE_FOR_RUN="bumporg_repo-zz-ready" \
        run_sweep "$TEST_DIR/sweep-dry-notice.txt" --dry-run
    unset BUMP_PR_LIST_NOTICE_FOR_RUN
    local nlog="$TEST_DIR/sweep-dry-notice.txt"

    assert_not_contains "$nlog" "#gh: warning" \
        "sweep notice: a notice on gh's stderr does not become a PR number"
    assert_contains "$nlog" "[DRY RUN] Would merge bumporg/repo-zz-ready#111" \
        "sweep notice (control): the real pull request on that repo is still swept"

    # ── the merge GATE's own answer, under a noisy python3 ───────────────
    #
    # The listing above is one of two captures in this sweep whose value is
    # data; the other is the verdict `pr_merge_verdict` prints, which is split
    # into a verdict word and a detail on the very next line. Its producer is a
    # local `python3 -c`, and python writes to stderr while exiting 0 whenever
    # the inherited environment asks it to (see setup_noisy_python_dir).
    #
    # It fails SAFE — noise is not the word "READY", so no merge happens — and
    # that is exactly what makes it worth a test rather than not: the sweep
    # then stalls on every repo it should have merged, logging "not merged —"
    # followed by a diagnostic that names no cause a reader can act on, and
    # nothing about the run looks broken. The assertion is therefore that the
    # merge the quiet run would make is still identified.
    setup_noisy_python_dir
    BUMP_PATH_PREFIX_FOR_RUN="$TEST_DIR/bin-py-noisy" \
        run_sweep "$TEST_DIR/sweep-dry-noisy-py.txt" --dry-run
    unset BUMP_PATH_PREFIX_FOR_RUN
    local pylog="$TEST_DIR/sweep-dry-noisy-py.txt"

    assert_contains "$pylog" "[DRY RUN] Would merge bumporg/repo-zz-ready#111" \
        "sweep noisy python: the merge gate's verdict is the verdict, not a diagnostic"
    # The stall's exact signature, measured against the merged spelling:
    # `bumporg/repo-zz-ready#111: not merged — DeprecationWarning: an
    # inherited-environment diagnostic`. Anchored on the two halves together so
    # the needle cannot match a line where the diagnostic merely appears.
    assert_not_contains "$pylog" "not merged — DeprecationWarning" \
        "sweep noisy python: no repo is stalled by a reason naming no cause"
}

test_bump_sweep() {
    echo ""
    echo "=== Test: bump-consumer-locks.sh (sweep, then propose) ==="

    local ready_branch_tip untouched
    ready_branch_tip=$(git -C "$SWEEP_BARE/bumporg_repo-zz-ready" rev-parse \
        --verify -q refs/heads/skills-lock-bump/update)
    : > "$TEST_DIR/sweep-mains-before.txt"
    for untouched in agentskills repo-conflict repo-failing repo-legacy-red \
                     repo-otherfile repo-pending repo-wrongauthor repo-wrongbranch; do
        echo "$untouched $(sweep_main_sha "$untouched")" >> "$TEST_DIR/sweep-mains-before.txt"
    done

    run_sweep "$TEST_DIR/sweep.txt"
    local log="$TEST_DIR/sweep.txt"

    # ── The ready PR lands, with a merge commit and nothing else.
    assert_contains "$log" "bumporg/repo-zz-ready#111: MERGED with a merge commit" "sweep: a ready bump PR from a previous run is merged"
    assert_contains "$log" "all 2 check(s) concluded green" "sweep: says what the checks said"
    assert_contains "$BUMP_PR_LOG" "pr-merged 111 --repo bumporg/repo-zz-ready --merge" "sweep: merged with --merge, and with the PR and repo named"
    assert_not_contains "$BUMP_PR_LOG" " --squash" "sweep: never asks for a squash — it is disabled fleet-wide and strands a pinned commit"
    # Pinned to the very commit the gate read. Without this the verdict and
    # the merge are two decisions with a gap between them, and what lands is
    # whatever the branch happens to hold by the time the merge goes out.
    assert_contains "$BUMP_PR_LOG" "pr-merged 111 --repo bumporg/repo-zz-ready --merge --match-head-commit $ready_branch_tip" "sweep: the merge is pinned to the head commit the safety check read"
    if [[ "$(sweep_main_sha repo-zz-ready)" == "$ready_branch_tip" ]]; then
        pass "sweep: the default branch now carries the re-pinned lock"
    else
        fail "sweep: the default branch now carries the re-pinned lock"
    fi

    # ── No CI at all is not a red CI. Most consumers are this one.
    assert_contains "$log" "bumporg/repo-nochecks#106: MERGED with a merge commit" "sweep: a PR with no checks at all is merged"
    assert_contains "$log" "no checks ran on it" "sweep: 'no checks ran' is its own sentence, not an indistinguishable OK"

    # ── Every reason not to merge.
    assert_contains "$log" "bumporg/repo-failing#104: not merged — 1 check(s) are not green (ci: FAILURE)" "sweep: a failing check-run conclusion blocks the merge"
    assert_contains "$log" "bumporg/repo-legacy-red#105: not merged — 1 check(s) are not green (legacy/build: FAILURE)" "sweep: a legacy commit status .state failure blocks it too"
    assert_contains "$log" "bumporg/repo-pending#108: not merged — 1 check(s) have not concluded" "sweep: a pending check blocks the merge"
    assert_contains "$log" "bumporg/repo-wrongauthor#109: not merged — it was opened by" "sweep: a PR opened by someone else is not merged"
    assert_contains "$log" "bumporg/repo-wrongbranch#110: not merged — its head branch is" "sweep: a PR on another branch is not merged"
    assert_contains "$log" "bumporg/repo-otherfile#107: not merged — its diff is not skills.lock alone" "sweep: a diff carrying a second file is not merged"
    assert_contains "$log" "NOTES.md" "sweep: names the file that is not the lock"
    assert_contains "$log" "bumporg/repo-conflict#102: not merged — GitHub reports mergeable=CONFLICTING" "sweep: a conflicted PR is not merged"
    # The registry owns its own re-pin (ADR 0005), so it is not swept either —
    # and its PR is not merely refused by the gate, it is never judged.
    assert_contains "$log" "bumporg/agentskills — the registry itself; nothing here opens a pull request on it" "sweep: the registry is carved out, with the reason"
    assert_not_contains "$log" "bumporg/agentskills#100" "sweep: the registry's pull request is not even considered"

    # Not merged is a claim about the repo, not about the log: every one of
    # these still has to be sitting on the commit it started the run on.
    local r sha
    while read -r r sha; do
        if [[ "$(sweep_main_sha "$r")" == "$sha" ]]; then
            pass "sweep: bumporg/$r default branch is untouched"
        else
            fail "sweep: bumporg/$r default branch is untouched — something merged into it"
        fi
    done < "$TEST_DIR/sweep-mains-before.txt"

    # ── One repo's merge failure is counted, and the sweep goes on. Both
    # repos that DO merge sort after it.
    assert_contains "$log" "bumporg/repo-fail-merge#103: merge was refused" "sweep: a refused merge is reported"
    # Anchored on the summary line's closing marker: a bare "1 failed" also
    # matches "11 failed".
    assert_contains "$log" "1 failed ===" "sweep: the refused merge is counted, and is the only failure"
    assert_line_before "$log" "bumporg/repo-fail-merge#103: merge was refused" \
        "bumporg/repo-zz-ready#111: MERGED" "sweep: a later repo still merges after one repo's failure"
    if [[ $BUMP_EXIT -ne 0 ]]; then
        pass "sweep: the run exits non-zero, so a scheduled run goes red"
    else
        fail "sweep: the run exits non-zero, so a scheduled run goes red (got 0)"
    fi

    # ── THE ordering. repo-zz-ready sorts LAST and repo-aa-stale FIRST, so a
    # sweep folded into the per-repo loop would put the proposal first. Merging
    # a PR seconds after opening it merges it before any check has started.
    assert_line_before "$log" "bumporg/repo-zz-ready#111: MERGED" \
        "=== bumporg/repo-aa-stale ===" "sweep: the whole sweep runs BEFORE anything is proposed"
    assert_line_before "$log" "Sweeping bump pull requests left open by a previous run" \
        "Proposing re-pins for consumers whose bundle has moved" "sweep: the log says which pass is which, in that order"
    assert_contains "$log" "PR created" "sweep: the propose pass still runs after it"
    assert_not_contains "$log" "bumporg/repo-aa-stale#" "sweep: the PR this run opened is not also merged by this run"

    # ── The summary carries the merges alongside the existing counts.
    assert_contains "$log" "2 merged, 1 proposed" "sweep: merges are counted in the summary line"

    # ── Regression guard for #141: the propose pass makes no merge call of
    # any kind for the PR it just opened. gh merges an already-mergeable PR
    # on the spot rather than arming when nothing is required, which on this
    # fleet means before any check runs — measured on nine bump PRs opened
    # this way. Only the sweep above may merge anything, and every merge it
    # makes is pinned to the commit its gate read.
    assert_not_contains "$BUMP_PR_LOG" "pr-merged --auto" "auto-merge: the propose pass makes no merge call for the PR it just opened (#141)"
    # Counted, never `grep -q` in a pipe: under `pipefail` an early-exiting
    # reader, or a first grep that matches nothing, makes the condition false
    # and the else branch PASS on a run that merged nothing at all.
    local merged_total merged_pinned
    merged_total=$(grep -cF -- "pr-merged" "$BUMP_PR_LOG" || true)
    merged_pinned=$(grep -F -- "pr-merged" "$BUMP_PR_LOG" | grep -cF -- "--match-head-commit" || true)
    if [[ "${merged_total:-0}" -gt 0 && "$merged_total" == "$merged_pinned" ]]; then
        pass "sweep: every merge in this run is pinned with --match-head-commit — only the sweep merged anything (#141)"
    else
        fail "sweep: every merge in this run is pinned with --match-head-commit — only the sweep merged anything (#141) — ${merged_pinned:-0} of ${merged_total:-0} pr-merged lines pinned"
    fi

    rm -rf "$SWEEP_BARE" "$SWEEP_PR_DIR"
}
