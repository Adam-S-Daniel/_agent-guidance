# shellcheck shell=bash
# The sweep_cleanup group's tests, sourced by test/run-tests.sh, which owns the
# fixtures, helpers and globals they use. Split out of run-tests.sh by
# scripts/split-run-tests.py (#757 H9); the group's run order is its
# GROUP_sweep_cleanup array in run-tests.sh.

# ── Test 8i5: a failed branch delete is not a deleted branch ──────────────
#
# delete_bump_branch exists to stop the NEXT run refusing to propose here, so
# the case with teeth is the one where the delete did NOT happen and the
# function reports that it did. It used to decide that by grepping the failed
# DELETE's own output for `not found|does not exist`, unanchored — and GitHub
# answers 404 rather than 403 when a credential is not authorized to know a
# repo exists, so a scope gap, a revoked installation and an expired token all
# arrive carrying exactly the "Not Found" an absent ref would. The branch
# survives, the run calls it gone, and that repo is stuck for good with nothing
# anywhere going red: the bumper exits 0 and the consumer's own verdict reads
# OK while it serves a stale bundle. That is the four-day, five-repo stall this
# cleanup was written to end, reintroduced by the cleanup itself.
#
# Three fixtures, because the failure assertion alone would also be green on a
# function that never calls anything gone and never deletes anything:
#
#   * THE REGRESSION — a 404 on the DELETE with the ref still on the bare repo;
#   * a ref that is GENUINELY absent, because the repo has "automatically
#     delete head branches" on and reaped it during the merge — the one shape
#     that may be reported as success;
#   * an ordinary delete that works, which must still say "deleted" and must
#     still leave nothing behind.
test_bump_sweep_branch_cleanup() {
    echo ""
    echo "=== Test: bump-consumer-locks.sh (a failed branch delete is not a deleted branch) ==="

    setup_sweep_repos
    local nochecks_tip log
    nochecks_tip=$(sweep_bump_branch_sha repo-nochecks)
    if [[ -n "$nochecks_tip" ]]; then
        pass "branch cleanup: the fixture starts with a bump branch there is something to delete"
    else
        fail "branch cleanup: the fixture starts with a bump branch there is something to delete — found none"
        return
    fi

    BUMP_DELETE_REF_FAIL_FOR_RUN="bumporg_repo-nochecks" \
        run_sweep "$TEST_DIR/sweep-delete-404.txt"
    unset BUMP_DELETE_REF_FAIL_FOR_RUN
    log="$TEST_DIR/sweep-delete-404.txt"

    assert_contains "$log" "bumporg/repo-nochecks: WARN could not delete skills-lock-bump/update" \
        "branch cleanup: a DELETE that failed with a 404 is reported as a failure"
    # Deliberately unqualified. repo-zz-ready's delete SUCCEEDS in this same
    # run, so nothing legitimate prints this phrase anywhere in this log — and
    # naming the repo would let the misread through under a reworded prefix.
    assert_not_contains "$log" "was already gone" \
        "branch cleanup: a 404 that could be a scope gap is not read as an already-deleted branch"
    # The control for the long-lag case below: a ref still listed whose DELETE
    # said `Not Found`, not `Reference does not exist`, stays a survivor.
    assert_contains "$log" "bumporg/repo-nochecks: WARN could not delete skills-lock-bump/update — it is still on the repo" \
        "branch cleanup: a listed ref whose DELETE said Not Found is still reported as on the repo"
    assert_not_contains "$log" "was already deleted" \
        "branch cleanup: and its 404 body is not read as already deleted"
    if [[ "$(sweep_bump_branch_sha repo-nochecks)" == "$nochecks_tip" ]]; then
        pass "branch cleanup: the branch the delete failed on is still on the repo"
    else
        fail "branch cleanup: the branch the delete failed on is still on the repo — it is gone, so the assertion above proves nothing"
    fi
    # A failed cleanup does not unwind the merge that preceded it. That is why
    # the call site spells this `|| true` instead of folding it into `gh pr
    # merge --delete-branch`, where the deletion's exit code becomes the
    # merge's.
    assert_contains "$log" "bumporg/repo-nochecks#106: MERGED with a merge commit" \
        "branch cleanup: the merge still stands when the cleanup after it fails"
    assert_contains "$log" "2 merged" "branch cleanup: and is still counted in the summary"
    # But the branch it left behind is a counted failure, not just a WARN.
    assert_contains "$log" "ERROR: bumporg/repo-nochecks#106: merged, but skills-lock-bump/update was not deleted" \
        "branch cleanup: a branch the cleanup left behind is a counted failure"

    # ── CONTROL, from the same run: a delete that works.
    assert_contains "$log" "bumporg/repo-zz-ready: deleted skills-lock-bump/update" \
        "branch cleanup (control): a delete that worked says deleted"
    if [[ -z "$(sweep_bump_branch_sha repo-zz-ready)" ]]; then
        pass "branch cleanup (control): and the branch really is gone afterwards"
    else
        fail "branch cleanup (control): and the branch really is gone afterwards — it is still on the bare repo"
    fi

    # ── CONTROL: genuinely absent. The repo reaped the head branch on merge,
    # so the DELETE fails on a ref that truly no longer exists. This is the ONE
    # failure that is success, and without it the run above would also pass
    # against a function that had simply stopped believing anything.
    setup_sweep_repos
    BUMP_MERGE_REAPS_BRANCH_FOR_RUN="bumporg_repo-nochecks" \
        run_sweep "$TEST_DIR/sweep-delete-gone.txt"
    unset BUMP_MERGE_REAPS_BRANCH_FOR_RUN
    log="$TEST_DIR/sweep-delete-gone.txt"

    assert_contains "$log" "bumporg/repo-nochecks: skills-lock-bump/update was already gone." \
        "branch cleanup (control): a ref that is genuinely absent is success, not a WARN"
    assert_not_contains "$log" "WARN could not delete" \
        "branch cleanup (control): and nothing warns about a branch there was nothing left to delete"
    if [[ -z "$(sweep_bump_branch_sha repo-nochecks)" ]]; then
        pass "branch cleanup (control): the reaped branch really is absent"
    else
        fail "branch cleanup (control): the reaped branch really is absent — the mock left it in place"
    fi

    # ── THE SECOND DOOR. The DELETE fails AND the follow-up question fails
    # too: the credential is gone by the time we ask. `gh api --jq` prints the
    # error body to stdout with the filter unapplied, so the output is blanked
    # with the exit code to keep that body from being searched — and blanking
    # it makes the exact-ref test below find nothing, which is
    # indistinguishable from a ref that is genuinely absent. Reading THAT as
    # already-gone is the original defect wearing the follow-up query's
    # clothes, so the exit code has to be read as well as captured.
    #
    # Nothing else in the suite reaches this: both fixtures above answer the
    # follow-up successfully, so a `refs_exit` that is captured and never read
    # is green in every one of them.
    setup_sweep_repos
    nochecks_tip=$(sweep_bump_branch_sha repo-nochecks)
    # `:after-delete`: the re-read BEFORE the delete still answers, so the
    # DELETE is attempted; only the question asked after it goes blind.
    BUMP_DELETE_REF_FAIL_FOR_RUN="bumporg_repo-nochecks" \
    BUMP_MATCHING_REFS_FAIL_FOR_RUN="bumporg_repo-nochecks:after-delete" \
        run_sweep "$TEST_DIR/sweep-delete-blind.txt"
    unset BUMP_DELETE_REF_FAIL_FOR_RUN BUMP_MATCHING_REFS_FAIL_FOR_RUN
    log="$TEST_DIR/sweep-delete-blind.txt"

    # Unqualified for the same reason as above: repo-zz-ready's delete succeeds
    # in this run, so no legitimate line carries this phrase.
    assert_not_contains "$log" "was already gone" \
        "branch cleanup: a follow-up query that FAILED is not an answer that the branch is gone"
    assert_contains "$log" "bumporg/repo-nochecks: WARN could not delete skills-lock-bump/update" \
        "branch cleanup: a delete whose outcome could not be established warns"
    # The two failures may not read the same. Quoting the DELETE's body here
    # would print `Reference does not exist` from the branch that just declined
    # to conclude exactly that.
    assert_contains "$log" "could not establish whether it survived" \
        "branch cleanup: the warning says which question went unanswered, not just that a delete failed"
    # NOT `assert_not_contains "Reference does not exist"`, which is what this
    # started as and what the real 422 body says. It is INERT here: the blind
    # fixture's DELETE answers 404 `Not Found`, so that phrase is absent for a
    # reason having nothing to do with the code, and the assertion passed with
    # the branch under test deleted (measured). This one is wired — collapsing
    # the two warnings makes the blind case claim the ref is still on the repo,
    # which is exactly the conclusion it declined to draw.
    assert_not_contains "$log" "it is still on the repo" \
        "branch cleanup: and does not assert the ref survived, having just refused to conclude that"
    if [[ "$(sweep_bump_branch_sha repo-nochecks)" == "$nochecks_tip" ]]; then
        pass "branch cleanup: and the branch is still there to be warned about"
    else
        fail "branch cleanup: and the branch is still there to be warned about — it is gone, so the assertions above prove nothing"
    fi
    # The control that keeps the run above from passing on a function that has
    # simply stopped answering: the OTHER repo in the same run still gets a
    # clean delete, so the failure is scoped to the repo the mock blinded.
    assert_contains "$log" "bumporg/repo-zz-ready: deleted skills-lock-bump/update" \
        "branch cleanup (control): a repo the credential can still see is deleted in that same run"

    # ── READ-AFTER-DELETE LAG. The merge's delete-on-merge reaped the branch,
    # so our DELETE 404s, but matching-refs still lists the ref for a moment
    # (run 41683254215 went red on exactly this). Listed on the first
    # follow-up query and gone on the next must settle to already-gone, not a
    # WARN. The control keeps a ref that STAYS listed a WARN, so the retry
    # cannot have turned into believing anything.
    setup_sweep_repos
    BUMP_REF_LAGS_FOR_RUN="bumporg_repo-nochecks:1" \
        run_sweep "$TEST_DIR/sweep-delete-lag.txt"
    unset BUMP_REF_LAGS_FOR_RUN
    log="$TEST_DIR/sweep-delete-lag.txt"
    assert_contains "$log" "bumporg/repo-nochecks: skills-lock-bump/update was already gone." \
        "branch cleanup (lag): a ref listed once after a failed DELETE, then gone, is success"
    assert_not_contains "$log" "WARN could not delete" \
        "branch cleanup (lag): and nothing warns about it"
    assert_not_contains "$log" "was not deleted" \
        "branch cleanup (lag): and it is not a counted failure"
    if [[ -z "$(sweep_bump_branch_sha repo-nochecks)" ]]; then
        pass "branch cleanup (lag): the lagging branch really is absent"
    else
        fail "branch cleanup (lag): the lagging branch really is absent"
    fi
    # Lag that outlasts every re-query: the listing still names the ref, but
    # the DELETE said `Reference does not exist` while the listing query was
    # answering, so the branch is already deleted. Not a failure, and not the
    # "it is still on the repo" line, which would be false.
    setup_sweep_repos
    BUMP_REF_LAGS_FOR_RUN="bumporg_repo-nochecks:99" \
        run_sweep "$TEST_DIR/sweep-delete-lag-stays.txt"
    unset BUMP_REF_LAGS_FOR_RUN
    log="$TEST_DIR/sweep-delete-lag-stays.txt"
    assert_contains "$log" "bumporg/repo-nochecks: skills-lock-bump/update was already deleted — the delete answered \"Reference does not exist\"" \
        "branch cleanup (long lag): a DELETE that says the ref does not exist is success while the listing lags"
    assert_not_contains "$log" "it is still on the repo" \
        "branch cleanup (long lag): and does not claim the ref is still on the repo"
    assert_not_contains "$log" "WARN could not delete" \
        "branch cleanup (long lag): and nothing warns about it"
    assert_not_contains "$log" "was not deleted" \
        "branch cleanup (long lag): and it is not a counted failure"

    # ── THE PREFIX. matching-refs matches a STRING PREFIX over the whole ref
    # name, as GitHub's does, so asking for `heads/skills-lock-bump/update`
    # also returns `heads/skills-lock-bump/update-2`. A test for an EMPTY
    # result therefore reads a live SIBLING as proof that OUR branch survived,
    # and warns about a ref that is genuinely gone.
    #
    # This fixture exists because the exact-ref test was UNCOVERED. Measured
    # 2026-08-29: substituting `[[ -z "$refs_out" ]]` for the exact-ref grep
    # left the suite at 996 passed, 0 failed. That is not hypothetical — the
    # substitution went in unnoticed once already, and every gate stayed green
    # over it. The sibling planted below is the only thing that tells the two
    # readings apart, so it is the reason the grep may not be "simplified".
    setup_sweep_repos
    git -C "$SWEEP_BARE/bumporg_repo-nochecks" update-ref \
        refs/heads/skills-lock-bump/update-2 \
        refs/heads/skills-lock-bump/update
    if [[ -n "$(git -C "$SWEEP_BARE/bumporg_repo-nochecks" rev-parse --verify -q \
                refs/heads/skills-lock-bump/update-2 2>/dev/null)" ]]; then
        pass "branch cleanup: the same-prefix sibling really is on the fixture"
    else
        fail "branch cleanup: the same-prefix sibling really is on the fixture — it is absent, so the assertions below prove nothing"
    fi

    # The merge reaps OUR branch, exactly as in the genuinely-absent control
    # above; the only difference is the sibling left standing beside it.
    BUMP_MERGE_REAPS_BRANCH_FOR_RUN="bumporg_repo-nochecks" \
        run_sweep "$TEST_DIR/sweep-delete-sibling.txt"
    unset BUMP_MERGE_REAPS_BRANCH_FOR_RUN
    log="$TEST_DIR/sweep-delete-sibling.txt"

    assert_contains "$log" "bumporg/repo-nochecks: skills-lock-bump/update was already gone." \
        "branch cleanup: a same-prefix sibling is not our branch — the reaped ref still reads as gone"
    assert_not_contains "$log" "WARN could not delete skills-lock-bump/update" \
        "branch cleanup: and nothing warns about a branch that a sibling merely resembles"

    # ── BY SHA, NOT BY NAME. A person pushes to the head branch right after
    # the merge. The delete is pinned to the head that was merged, so the
    # moved branch is refused and counted, and the person's commit survives.
    setup_sweep_repos
    local merged_tip
    merged_tip=$(sweep_bump_branch_sha repo-nochecks)
    BUMP_REF_PUSH_ON_FOR_RUN="bumporg_repo-nochecks:merge" \
        run_sweep "$TEST_DIR/sweep-delete-moved.txt"
    unset BUMP_REF_PUSH_ON_FOR_RUN
    log="$TEST_DIR/sweep-delete-moved.txt"
    assert_contains "$log" "bumporg/repo-nochecks#106: MERGED with a merge commit" \
        "branch cleanup (by sha): the merge itself lands"
    assert_contains "$log" "bumporg/repo-nochecks: WARN did not delete skills-lock-bump/update — it moved from ${merged_tip:0:7} to" \
        "branch cleanup (by sha): a branch that moved after the merge is refused, naming the merged head"
    assert_contains "$log" "ERROR: bumporg/repo-nochecks#106: merged, but skills-lock-bump/update was not deleted" \
        "branch cleanup (by sha): and the refusal is a counted failure"
    if [[ -n "$merged_tip" \
          && "$(git -C "$SWEEP_BARE/bumporg_repo-nochecks" rev-parse --verify -q \
                "refs/heads/skills-lock-bump/update^" 2>/dev/null)" == "$merged_tip" ]]; then
        pass "branch cleanup (by sha): the branch keeps the person's push"
    else
        fail "branch cleanup (by sha): the branch keeps the person's push"
    fi
    # Control from the same run: an unmoved branch is still deleted.
    assert_contains "$log" "bumporg/repo-zz-ready: deleted skills-lock-bump/update" \
        "branch cleanup (by sha, control): an unmoved merged branch is still deleted"

    # ── The re-read before the delete cannot be asked: no DELETE at all.
    setup_sweep_repos
    merged_tip=$(sweep_bump_branch_sha repo-nochecks)
    BUMP_MATCHING_REFS_FAIL_FOR_RUN="bumporg_repo-nochecks" \
        run_sweep "$TEST_DIR/sweep-delete-reread-blind.txt"
    unset BUMP_MATCHING_REFS_FAIL_FOR_RUN
    log="$TEST_DIR/sweep-delete-reread-blind.txt"
    assert_contains "$log" "bumporg/repo-nochecks: WARN did not delete skills-lock-bump/update — re-reading it just before the delete failed" \
        "branch cleanup (by sha): an unreadable re-read refuses the delete"
    assert_contains "$log" "ERROR: bumporg/repo-nochecks#106: merged, but skills-lock-bump/update was not deleted" \
        "branch cleanup (by sha): and is a counted failure"
    if [[ ! -e "$SWEEP_BARE/bumporg_repo-nochecks/mock-delete-attempted" \
          && "$(sweep_bump_branch_sha repo-nochecks)" == "$merged_tip" ]]; then
        pass "branch cleanup (by sha): no DELETE was sent, and the branch is still there"
    else
        fail "branch cleanup (by sha): no DELETE was sent, and the branch is still there"
    fi

    # ── PRESENT BUT UNPARSEABLE. The re-read names our ref, with a sha that
    # is not one. That is not "already gone": refused, counted, never
    # deleted, and never reported as deleted.
    setup_sweep_repos
    merged_tip=$(sweep_bump_branch_sha repo-nochecks)
    BUMP_REF_GARBLE_ON_FOR_RUN="bumporg_repo-nochecks:always" \
        run_sweep "$TEST_DIR/sweep-delete-garbled.txt"
    unset BUMP_REF_GARBLE_ON_FOR_RUN
    log="$TEST_DIR/sweep-delete-garbled.txt"
    assert_not_contains "$log" "bumporg/repo-nochecks: skills-lock-bump/update was already gone" \
        "branch cleanup (garbled): a ref whose sha does not parse is not read as already gone"
    assert_contains "$log" "bumporg/repo-nochecks: WARN did not delete skills-lock-bump/update — re-read just before the delete, it is still there but its tip did not read back as a commit sha" \
        "branch cleanup (garbled): the refusal says the branch is there and unreadable"
    assert_contains "$log" "ERROR: bumporg/repo-nochecks#106: merged, but skills-lock-bump/update was not deleted" \
        "branch cleanup (garbled): and is a counted failure"
    if [[ "$(sweep_bump_branch_sha repo-nochecks)" == "$merged_tip" ]]; then
        pass "branch cleanup (garbled): the branch is still there"
    else
        fail "branch cleanup (garbled): the branch is still there"
    fi

    rm -rf "$SWEEP_BARE" "$SWEEP_PR_DIR"
}
