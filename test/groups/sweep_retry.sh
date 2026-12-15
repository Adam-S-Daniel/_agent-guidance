# shellcheck shell=bash
# The sweep_retry group's tests, sourced by test/run-tests.sh, which owns the
# fixtures, helpers and globals they use. Split out of run-tests.sh by
# scripts/split-run-tests.py (#757 H9); the group's run order is its
# GROUP_sweep_retry array in run-tests.sh.

# ── Test 8i3: the merge is pinned to the commit that was checked ──────────
#
# The gate in pr_merge_verdict() judges a SNAPSHOT, and the merge goes out
# afterwards. Everything the gate refuses — a second file in the diff, a red
# check, a stranger's authorship — arrives on the branch by a push, and a push
# can land in that gap. --match-head-commit is what makes the two one
# decision. Both halves are tested, because a flag that is silently absent
# leaves a green suite that proves nothing.
test_bump_sweep_head_match() {
    echo ""
    echo "=== Test: bump-consumer-locks.sh (the merge is pinned to the checked commit) ==="

    local before_sha log prlog before_lines

    # ── The head moved between the check and the merge: nothing lands.
    setup_sweep_repos
    before_sha=$(sweep_main_sha repo-zz-ready)
    BUMP_HEAD_MOVES_FOR_RUN="bumporg_repo-zz-ready" \
        run_sweep "$TEST_DIR/sweep-moved.txt"
    unset BUMP_HEAD_MOVES_FOR_RUN
    log="$TEST_DIR/sweep-moved.txt"

    assert_contains "$log" "bumporg/repo-zz-ready#111: merge was refused" "head match: a head that moved after the check is refused, not merged"
    assert_contains "$log" "Head branch was modified" "head match: the refusal says the head moved"
    if [[ "$(sweep_main_sha repo-zz-ready)" == "$before_sha" ]]; then
        pass "head match: the default branch did not move"
    else
        fail "head match: the default branch did not move — an unchecked diff landed"
    fi
    # The rest of the sweep is unaffected: one repo's refusal is one repo's.
    assert_contains "$log" "bumporg/repo-nochecks#106: MERGED with a merge commit" "head match: other repos still merge"

    # ── An oid that is not a sha: refuse. "Cannot pin it" is not permission
    # to merge it unpinned — the same rule the verdict itself follows.
    setup_sweep_repos
    before_sha=$(sweep_main_sha repo-zz-ready)
    BUMP_HEAD_GARBLED_FOR_RUN="bumporg_repo-zz-ready" \
        run_sweep "$TEST_DIR/sweep-garbled.txt"
    unset BUMP_HEAD_GARBLED_FOR_RUN
    log="$TEST_DIR/sweep-garbled.txt"
    # Refused by the removal gate (#488) now, one step before the merge's own
    # pin would refuse it: with no readable head there is no lock to compare.
    assert_contains "$log" "bumporg/repo-zz-ready#111: could not tell which skill keys it drops — its head commit did not read back as a sha" "head match: an unreadable head commit is refused, with the reason"
    assert_not_contains "$log" "bumporg/repo-zz-ready#111: MERGED" "head match: an unreadable head commit is not merged unpinned"
    if [[ "$(sweep_main_sha repo-zz-ready)" == "$before_sha" ]]; then
        pass "head match: the default branch did not move on an unreadable head"
    else
        fail "head match: the default branch did not move on an unreadable head"
    fi

    # ── A gh too old to have the flag: degrade, say so, still merge.
    setup_sweep_repos
    before_lines=$(wc -l < "$BUMP_PR_LOG")
    BUMP_NO_MATCH_FLAG_FOR_RUN=1 run_sweep "$TEST_DIR/sweep-noflag.txt"
    unset BUMP_NO_MATCH_FLAG_FOR_RUN
    log="$TEST_DIR/sweep-noflag.txt"
    prlog="$TEST_DIR/sweep-noflag-prlog.txt"
    tail -n +$((before_lines + 1)) "$BUMP_PR_LOG" > "$prlog"

    assert_contains "$log" "this gh has no 'gh pr merge --match-head-commit'" "head match: an older gh is reported, not assumed"
    assert_contains "$log" "bumporg/repo-zz-ready#111: MERGED with a merge commit" "head match: an older gh still merges — the guard is hardening, not a dependency"
    assert_not_contains "$prlog" "--match-head-commit" "head match: the flag is not passed to a gh that would reject it"

    # ── An older gh AND a head oid that does not parse. This used to merge
    # unpinned and then refuse the cleanup; since #488 the removal gate must
    # read the lock AT the head before any merge, so it refuses first: no
    # merge, a counted failure, and the branch left alone.
    setup_sweep_repos
    local zz_tip
    zz_tip=$(sweep_bump_branch_sha repo-zz-ready)
    BUMP_NO_MATCH_FLAG_FOR_RUN=1 BUMP_HEAD_GARBLED_FOR_RUN="bumporg_repo-zz-ready" \
        run_sweep "$TEST_DIR/sweep-noflag-garbled.txt"
    unset BUMP_NO_MATCH_FLAG_FOR_RUN BUMP_HEAD_GARBLED_FOR_RUN
    log="$TEST_DIR/sweep-noflag-garbled.txt"
    assert_contains "$log" "ERROR: bumporg/repo-zz-ready#111: could not tell which skill keys it drops — its head commit did not read back as a sha" \
        "head match: with no pin and no readable head, the sweep refuses and counts"
    assert_not_contains "$log" "bumporg/repo-zz-ready#111: MERGED" \
        "head match: with no pin and no readable head, nothing is merged"
    if [[ -n "$zz_tip" && "$(sweep_bump_branch_sha repo-zz-ready)" == "$zz_tip" ]]; then
        pass "head match: and the branch is not deleted by name"
    else
        fail "head match: and the branch is not deleted by name"
    fi
}

test_bump_sweep_unknown_retry() {
    echo ""
    echo "=== Test: bump-consumer-locks.sh (sweep retries mergeable=UNKNOWN) ==="

    setup_unknown_retry_repos
    local view_count_dir="$TEST_DIR/unknown-view-counts"
    rm -rf "$view_count_dir"

    local once_tip conflict_before
    once_tip=$(sweep_bump_branch_sha repo-unknown-once)
    conflict_before=$(sweep_main_sha repo-unknown-conflict)

    BUMP_UNKNOWN_ONCE_FOR_RUN="bumporg_repo-unknown-once" \
    BUMP_UNKNOWN_ALWAYS_FOR_RUN="bumporg_repo-unknown-always" \
    BUMP_VIEW_COUNT_DIR_FOR_RUN="$view_count_dir" \
    BUMP_UNKNOWN_RETRIES_FOR_RUN=3 \
    BUMP_UNKNOWN_RETRY_DELAY_FOR_RUN=0 \
        run_sweep "$TEST_DIR/sweep-unknown.txt"
    unset BUMP_UNKNOWN_ONCE_FOR_RUN BUMP_UNKNOWN_ALWAYS_FOR_RUN \
          BUMP_VIEW_COUNT_DIR_FOR_RUN BUMP_UNKNOWN_RETRIES_FOR_RUN \
          BUMP_UNKNOWN_RETRY_DELAY_FOR_RUN
    local log="$TEST_DIR/sweep-unknown.txt"

    # ── 1. UNKNOWN once, then MERGEABLE/CLEAN → merged.
    assert_contains "$log" "bumporg/repo-unknown-once#201: MERGED with a merge commit" \
        "unknown retry: a PR that clears UNKNOWN on the second read is merged"
    if [[ "$(sweep_main_sha repo-unknown-once)" == "$once_tip" ]]; then
        pass "unknown retry: the merged repo now carries the re-pinned lock"
    else
        fail "unknown retry: the merged repo now carries the re-pinned lock"
    fi
    if [[ "$(cat "$view_count_dir/bumporg_repo-unknown-once-201.count" 2>/dev/null)" == "2" ]]; then
        pass "unknown retry: exactly two reads were made before it resolved"
    else
        fail "unknown retry: exactly two reads were made before it resolved — got $(cat "$view_count_dir/bumporg_repo-unknown-once-201.count" 2>/dev/null || echo none)"
    fi

    # ── 2. Never resolves → skipped, reason names the attempt count, and
    # exactly the configured number of reads happened.
    assert_contains "$log" "bumporg/repo-unknown-always#202: not merged — GitHub reports mergeable=UNKNOWN after 3 read(s)" \
        "unknown retry: a PR still UNKNOWN after every attempt is skipped, naming the attempt count"
    if [[ "$(cat "$view_count_dir/bumporg_repo-unknown-always-202.count" 2>/dev/null)" == "3" ]]; then
        pass "unknown retry: exactly the configured number of reads (3) happened"
    else
        fail "unknown retry: exactly the configured number of reads (3) happened — got $(cat "$view_count_dir/bumporg_repo-unknown-always-202.count" 2>/dev/null || echo none)"
    fi

    # ── 3. CONFLICTING on the first read → skipped with no re-read at all.
    assert_contains "$log" "bumporg/repo-unknown-conflict#203: not merged — GitHub reports mergeable=CONFLICTING" \
        "unknown retry: a real conflict is still an immediate skip"
    assert_not_contains "$log" "GitHub reports mergeable=CONFLICTING after" \
        "unknown retry: a real conflict's reason never grows an attempt count"
    if [[ "$(cat "$view_count_dir/bumporg_repo-unknown-conflict-203.count" 2>/dev/null)" == "1" ]]; then
        pass "unknown retry: a non-UNKNOWN skip reads the PR exactly once"
    else
        fail "unknown retry: a non-UNKNOWN skip reads the PR exactly once — got $(cat "$view_count_dir/bumporg_repo-unknown-conflict-203.count" 2>/dev/null || echo none)"
    fi
    if [[ "$(sweep_main_sha repo-unknown-conflict)" == "$conflict_before" ]]; then
        pass "unknown retry: the conflicted repo's default branch is untouched"
    else
        fail "unknown retry: the conflicted repo's default branch is untouched"
    fi

    rm -rf "$SWEEP_BARE" "$SWEEP_PR_DIR" "$view_count_dir"
}

# ── Test 8i4: an unreadable pull request reports WHY ─────────────────────
#
# `gh pr view` fails in two shapes, and only one of them is self-evident from
# the sweep's own log. "No such PR" can be inferred from the number; a refused
# --json field set cannot be inferred from anything, and the sweep's message
# used to be a bare "could not read the pull request." with the reason sent to
# /dev/null. A scheduled run that goes red with no diagnosable cause is the
# failure this asserts against: the reason gh printed has to reach the log,
# and the run still has to fail.
test_bump_sweep_view_failure_reports_why() {
    echo ""
    echo "=== Test: bump-consumer-locks.sh (an unreadable pull request says why) ==="

    setup_sweep_repos
    local before_sha log
    before_sha=$(sweep_main_sha repo-zz-ready)

    BUMP_VIEW_FAILS_FOR_RUN="bumporg_repo-zz-ready" \
        run_sweep "$TEST_DIR/sweep-view-fails.txt"
    unset BUMP_VIEW_FAILS_FOR_RUN
    log="$TEST_DIR/sweep-view-fails.txt"

    assert_contains "$log" "bumporg/repo-zz-ready#111: could not read the pull request" "view failure: the unreadable pull request is named"
    # The point of the whole change: the reason gh printed, not just that it
    # failed. Asserting the gh text rather than the script's own prefix is what
    # makes this test fail if the stderr capture is dropped again.
    assert_contains "$log" 'unknown JSON field: "statusCheckRollup"' "view failure: gh's own reason reaches the log"
    assert_not_contains "$log" "bumporg/repo-zz-ready#111: MERGED" "view failure: an unreadable pull request is not merged"
    if [[ "$(sweep_main_sha repo-zz-ready)" == "$before_sha" ]]; then
        pass "view failure: the default branch did not move"
    else
        fail "view failure: the default branch did not move"
    fi
    if [[ $BUMP_EXIT -ne 0 ]]; then
        pass "view failure: the run exits non-zero, so a scheduled run goes red"
    else
        fail "view failure: the run exits non-zero, so a scheduled run goes red (got 0)"
    fi
    # One repo's unreadable PR is one repo's: the sweep goes on.
    assert_contains "$log" "bumporg/repo-nochecks#106: MERGED with a merge commit" "view failure: other repos still merge"
}
