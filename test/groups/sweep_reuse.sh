# shellcheck shell=bash
# The sweep_reuse group's tests, sourced by test/run-tests.sh, which owns the
# fixtures, helpers and globals they use. Split out of run-tests.sh by
# scripts/split-run-tests.py (#757 H9); the group's run order is its
# GROUP_sweep_reuse array in run-tests.sh.

test_bump_branch_reuse_race() {
    echo ""
    echo "=== Test: bump-consumer-locks.sh (a freed bump branch name is not reused in the same run, #227) ==="

    setup_race_repos
    setup_no_pr_repos
    local moved_tip extra_tip log next near dry
    local -A near_tip
    moved_tip=$(sweep_bump_branch_sha repo-stranded-moved)
    extra_tip=$(sweep_bump_branch_sha repo-stranded-extra)
    for near in $NEAR_REPOS repo-orphan-human repo-orphan-extra repo-orphan-amended \
                repo-orphan-history-human repo-stranded-current repo-orphan \
                repo-orphan-long-history repo-orphan-full-listing \
                repo-orphan-moved-early repo-orphan-moved-late \
                repo-squashed-off-main repo-squashed-human-pr \
                repo-orphan-garbled repo-orphan-garbled-late; do
        near_tip[$near]=$(sweep_bump_branch_sha "$near")
    done
    : > "$BUMP_PR_LOG"
    rm -rf "$BUMP_PR_BODY_DIR"

    # ── 0. A dry run names the branches it would free and frees none.
    BUMP_BARE_DIR_FOR_RUN="$SWEEP_BARE" \
    BUMP_PR_DIR_FOR_RUN="$SWEEP_PR_DIR" \
        run_bump "$TEST_DIR/race-dry.txt" --dry-run
    unset BUMP_BARE_DIR_FOR_RUN BUMP_PR_DIR_FOR_RUN
    dry="$TEST_DIR/race-dry.txt"
    assert_contains "$dry" "[DRY RUN] Would delete bumporg/repo-stranded-current's skills-lock-bump/update." \
        "no open PR (dry run): names the stranded branch it would delete"
    if [[ "$(sweep_bump_branch_sha repo-stranded-current)" == "${near_tip[repo-stranded-current]}" \
          && "$(sweep_bump_branch_sha repo-orphan)" == "${near_tip[repo-orphan]}" ]]; then
        pass "no open PR (dry run): and deletes nothing"
    else
        fail "no open PR (dry run): and deletes nothing"
    fi
    : > "$BUMP_PR_LOG"
    rm -rf "$BUMP_PR_BODY_DIR"

    GITHUB_SERVER_URL="https://github.example.com" \
    GITHUB_REPOSITORY="bumporg/_agent-guidance" \
    GITHUB_RUN_ID="4242" \
    BUMP_CLOSED_ON_CREATE_FOR_RUN="bumporg_repo-plain-stale" \
    BUMP_DELETE_REF_FAIL_FOR_RUN="bumporg_repo-stranded-undeletable" \
    BUMP_MATCHING_REFS_FAIL_FOR_RUN="bumporg_repo-refs-blind" \
    BUMP_REF_PUSH_ON_FOR_RUN="bumporg_repo-orphan-moved-early:matching-refs bumporg_repo-orphan-moved-late:compare" \
    BUMP_REF_GARBLE_ON_FOR_RUN="bumporg_repo-orphan-garbled:always bumporg_repo-orphan-garbled-late:compare" \
    BUMP_BARE_DIR_FOR_RUN="$SWEEP_BARE" \
    BUMP_PR_DIR_FOR_RUN="$SWEEP_PR_DIR" \
        run_bump "$TEST_DIR/race.txt"
    unset BUMP_CLOSED_ON_CREATE_FOR_RUN BUMP_BARE_DIR_FOR_RUN BUMP_PR_DIR_FOR_RUN \
          BUMP_DELETE_REF_FAIL_FOR_RUN BUMP_MATCHING_REFS_FAIL_FOR_RUN BUMP_REF_PUSH_ON_FOR_RUN \
          BUMP_REF_GARBLE_ON_FOR_RUN
    log="$TEST_DIR/race.txt"

    # ── #263. A bump branch with no open PR is settled by the sweep.
    assert_contains "$log" "bumporg/repo-stranded-current: skills-lock-bump/update was stranded: its pull request #140 was closed unmerged" \
        "no open PR: a stranded branch is freed on a night the consumer needs no re-pin"
    if [[ -z "$(sweep_bump_branch_sha repo-stranded-current)" ]]; then
        pass "no open PR: and it is really deleted"
    else
        fail "no open PR: and it is really deleted"
    fi
    assert_contains "$log" "bumporg/repo-orphan: skills-lock-bump/update was stranded: no pull request was ever opened at its tip" \
        "no open PR: a lock-only bot branch no PR was ever opened on is freed"
    if [[ -z "$(sweep_bump_branch_sha repo-orphan)" ]]; then
        pass "no open PR: and that branch is really deleted"
    else
        fail "no open PR: and that branch is really deleted"
    fi
    if [[ -e "$BUMP_PR_BODY_DIR/bumporg_repo-orphan.body" ]]; then
        fail "no open PR: its name is not reused in the run that deleted it"
    else
        pass "no open PR: its name is not reused in the run that deleted it"
    fi
    assert_contains "$log" "bumporg/repo-orphan-history: skills-lock-bump/update was stranded: no pull request was ever opened at its tip" \
        "no open PR: a lock-only bot branch whose only PRs merged at older heads is freed"
    if [[ -z "$(sweep_bump_branch_sha repo-orphan-history)" ]]; then
        pass "no open PR: and that branch, with merged history, is really deleted"
    else
        fail "no open PR: and that branch, with merged history, is really deleted"
    fi
    for near in repo-orphan-human repo-orphan-extra repo-orphan-amended repo-orphan-history-human; do
        if [[ -n "${near_tip[$near]}" && "$(sweep_bump_branch_sha "$near")" == "${near_tip[$near]}" ]]; then
            pass "no open PR: $near's branch, never proposed but not provably ours, is left untouched"
        else
            fail "no open PR: $near's branch, never proposed but not provably ours, is left untouched"
        fi
    done
    # Every branch the sweep may neither merge nor delete is a counted
    # FAILURE, named, so the run goes red instead of "0 failed".
    for near in repo-orphan-human repo-orphan-extra repo-orphan-amended repo-orphan-history-human \
                repo-stranded-moved repo-stranded-extra \
                repo-near-human-pr repo-near-merged repo-near-human-commit; do
        assert_contains "$log" "ERROR: bumporg/$near: skills-lock-bump/update is at" \
            "no open PR: $near's blocked branch is a counted failure"
    done
    assert_contains "$log" "ERROR: bumporg/repo-stranded-undeletable: skills-lock-bump/update is stranded but could not be deleted" \
        "no open PR: a stranded branch whose delete is refused is a counted failure"
    assert_contains "$log" "ERROR: bumporg/repo-refs-blind: could not read whether skills-lock-bump/update exists" \
        "no open PR: an unreadable branch listing is a counted failure, not 'no branch'"
    # A branch with an OPEN PR the sweep would not merge, and other content
    # than tonight's re-pin: the propose pass's refusal is a failure too.
    assert_contains "$log" "ERROR: bumporg/repo-near-open-pr: skills-lock-bump/update already exists with different content — refusing to force-push" \
        "blocked: a refused force-push is a counted failure"
    # ── Follow-ups to #269's review.
    #
    # A complete listing: the person's PR at the tip, 31 PRs back, is seen.
    if [[ -n "${near_tip[repo-orphan-long-history]}" \
          && "$(sweep_bump_branch_sha repo-orphan-long-history)" == "${near_tip[repo-orphan-long-history]}" ]]; then
        pass "listing: a PR at the tip older than gh's default 30 still refuses the delete"
    else
        fail "listing: a PR at the tip older than gh's default 30 still refuses the delete"
    fi
    assert_contains "$log" "ERROR: bumporg/repo-orphan-long-history: skills-lock-bump/update is at" \
        "listing: and that branch is a counted failure"
    # A listing that fills the limit is not read as complete.
    if [[ -n "${near_tip[repo-orphan-full-listing]}" \
          && "$(sweep_bump_branch_sha repo-orphan-full-listing)" == "${near_tip[repo-orphan-full-listing]}" ]]; then
        pass "listing: a listing as long as the limit is refused, not read as complete"
    else
        fail "listing: a listing as long as the limit is refused, not read as complete"
    fi
    assert_contains "$log" "bumporg/repo-orphan-full-listing: WARN the pull requests on skills-lock-bump/update filled the listing limit (1000)" \
        "listing: the refusal says the listing may be incomplete"
    assert_contains "$log" "ERROR: bumporg/repo-orphan-full-listing: skills-lock-bump/update is at" \
        "listing: and it is a counted failure"
    # A branch that moved after it was read is never deleted on the old
    # judgment, whichever side of the checks the push landed on.
    local moved
    for moved in repo-orphan-moved-early repo-orphan-moved-late; do
        if [[ -n "${near_tip[$moved]}" \
              && "$(git -C "$SWEEP_BARE/bumporg_$moved" rev-parse --verify -q \
                    "refs/heads/skills-lock-bump/update^" 2>/dev/null)" == "${near_tip[$moved]}" ]]; then
            pass "moved: $moved's branch keeps the person's push"
        else
            fail "moved: $moved's branch keeps the person's push"
        fi
        assert_contains "$log" "bumporg/$moved: WARN did not delete skills-lock-bump/update — it moved from ${near_tip[$moved]:0:7} to" \
            "moved: $moved is refused because the ref moved since the commit that was judged"
        assert_contains "$log" "ERROR: bumporg/$moved: skills-lock-bump/update is stranded but could not be deleted" \
            "moved: $moved is a counted failure"
    done
    # A bot PR squash-merged at the tip, its merge commit on main: freed, and
    # not a failure.
    assert_contains "$log" "bumporg/repo-squashed: skills-lock-bump/update was a merged leftover: its pull request #170 was merged at its tip" \
        "squashed: a bot PR merged at the tip, its merge commit on main, is freed"
    assert_not_contains "$log" "ERROR: bumporg/repo-squashed:" \
        "squashed: and freeing it is not a failure"
    if [[ -z "$(sweep_bump_branch_sha repo-squashed)" ]]; then
        pass "squashed: and the branch is really deleted"
    else
        fail "squashed: and the branch is really deleted"
    fi
    local squash_near
    for squash_near in repo-squashed-off-main repo-squashed-human-pr; do
        if [[ -n "${near_tip[$squash_near]}" \
              && "$(sweep_bump_branch_sha "$squash_near")" == "${near_tip[$squash_near]}" ]]; then
            pass "squashed: $squash_near's branch is left untouched"
        else
            fail "squashed: $squash_near's branch is left untouched"
        fi
        assert_contains "$log" "ERROR: bumporg/$squash_near: skills-lock-bump/update is at" \
            "squashed: $squash_near is a counted failure"
    done

    # Present but unparseable: never read as absent, never reported deleted.
    local garbled
    for garbled in repo-orphan-garbled repo-orphan-garbled-late; do
        if [[ -n "${near_tip[$garbled]}" \
              && "$(sweep_bump_branch_sha "$garbled")" == "${near_tip[$garbled]}" ]]; then
            pass "garbled: $garbled's branch is left untouched"
        else
            fail "garbled: $garbled's branch is left untouched"
        fi
        assert_not_contains "$log" "bumporg/$garbled: skills-lock-bump/update was already gone" \
            "garbled: $garbled is not read as already gone"
        assert_not_contains "$log" "bumporg/$garbled: skills-lock-bump/update was stranded" \
            "garbled: $garbled is not reported as freed"
    done
    assert_contains "$log" "ERROR: bumporg/repo-orphan-garbled: skills-lock-bump/update exists, but its tip did not read back as a commit sha" \
        "garbled: a first read that does not parse is a counted failure, not a missing branch"
    assert_contains "$log" "bumporg/repo-orphan-garbled-late: WARN did not delete skills-lock-bump/update — re-read just before the delete, it is still there but its tip did not read back as a commit sha" \
        "garbled: a re-read that does not parse refuses the delete and says why"
    assert_contains "$log" "ERROR: bumporg/repo-orphan-garbled-late: skills-lock-bump/update is stranded but could not be deleted" \
        "garbled: and that refusal is a counted failure"

    # Nine refused branches, one undeletable, one unreadable, one refused
    # force-push, the six follow-up refusals above (two listings, two moved
    # branches, two squashed near misses) and two garbled tips: twenty, each
    # counted once.
    assert_contains "$log" " 20 failed ===" "blocked: each blocked consumer is counted exactly once"
    if [[ $BUMP_EXIT -ne 0 ]]; then
        pass "blocked: the run exits non-zero, so the scheduled run goes red"
    else
        fail "blocked: the run exits non-zero, so the scheduled run goes red"
    fi

    # ── 1. The merged repo: swept, then deferred, never re-proposed.
    assert_contains "$log" "bumporg/repo-merged-stale#130: MERGED with a merge commit" \
        "race: the fixture's bump PR is merged by the sweep"
    assert_contains "$log" "bumporg/repo-merged-stale: deleted skills-lock-bump/update" \
        "race: and its branch is deleted"
    assert_contains "$log" "deferring this re-pin to the next run: this run merged bumporg/repo-merged-stale's bump PR" \
        "race: the propose pass defers the repo whose branch the sweep just deleted"
    if [[ -e "$BUMP_PR_BODY_DIR/bumporg_repo-merged-stale.body" ]]; then
        fail "race: gh pr create was never called on the just-deleted name"
    else
        pass "race: gh pr create was never called on the just-deleted name"
    fi
    if [[ -z "$(sweep_bump_branch_sha repo-merged-stale)" ]]; then
        pass "race: the deleted branch name was not recreated in the same run"
    else
        fail "race: the deleted branch name was not recreated in the same run"
    fi
    # Control: the propose pass did run, and did open a PR elsewhere.
    if [[ -e "$BUMP_PR_BODY_DIR/bumporg_repo-plain-stale.body" ]]; then
        pass "race (control): a repo whose branch was not freed is still proposed in the same run"
    else
        fail "race (control): a repo whose branch was not freed is still proposed in the same run"
    fi

    # ── 2. A PR closed right after it was opened is reopened, with the reason.
    assert_contains "$BUMP_PR_LOG" "pr-reopened 1 bumporg/repo-plain-stale" \
        "race: a PR read back as CLOSED is reopened"
    assert_contains "$BUMP_PR_LOG" "pr-commented 1 bumporg/repo-plain-stale" \
        "race: and a comment is posted on it"
    local comment="$BUMP_PR_BODY_DIR/bumporg_repo-plain-stale.comment"
    assert_contains "$comment" "Closed automatically: GitHub closed this PR when a prior bump PR's branch (skills-lock-bump/update) was deleted after merge. This was not a review decision." \
        "race: the comment says it was not a review decision"
    assert_contains "$comment" "Re-opened by run https://github.example.com/bumporg/_agent-guidance/actions/runs/4242." \
        "race: the comment links the run that reopened it"

    # ── 3. The stranded branch is replaced; the two look-alikes are not.
    assert_contains "$log" "skills-lock-bump/update was stranded: its pull request #131 was closed unmerged" \
        "stranded: a branch whose bot PR closed unmerged at this tip, lock-only, is recognized"
    if [[ -z "$(sweep_bump_branch_sha repo-stranded)" ]]; then
        pass "stranded: the stranded branch is deleted so the re-pin can be proposed"
    else
        fail "stranded: the stranded branch is deleted so the re-pin can be proposed"
    fi
    if [[ -e "$BUMP_PR_BODY_DIR/bumporg_repo-stranded.body" ]]; then
        fail "stranded: and its name is not reused in the run that deleted it"
    else
        pass "stranded: and its name is not reused in the run that deleted it"
    fi
    if [[ "$(sweep_bump_branch_sha repo-stranded-moved)" == "$moved_tip" && -n "$moved_tip" ]]; then
        pass "stranded: a branch pushed to after its PR closed is left alone"
    else
        fail "stranded: a branch pushed to after its PR closed is left alone"
    fi
    if [[ "$(sweep_bump_branch_sha repo-stranded-extra)" == "$extra_tip" && -n "$extra_tip" ]]; then
        pass "stranded: a branch carrying a second file is left alone"
    else
        fail "stranded: a branch carrying a second file is left alone"
    fi
    assert_not_contains "$log" "#132 was closed unmerged" "stranded: the moved branch is not called stranded"
    assert_not_contains "$log" "#133 was closed unmerged" "stranded: the two-file branch is not called stranded"
    # Each near miss keeps its branch tip exactly (so no delete and no force
    # push), is refused by name, and is never called stranded.
    local near_label
    for near in $NEAR_REPOS; do
        case "$near" in
            repo-near-human-pr)     near_label="a closed PR opened by a person" ;;
            repo-near-open-pr)      near_label="a branch with an OPEN PR beside a newer closed bot PR" ;;
            repo-near-merged)       near_label="a branch whose latest PR was MERGED" ;;
            repo-near-human-commit) near_label="a bot PR's branch carrying a person's commit" ;;
        esac
        if [[ -n "${near_tip[$near]}" && "$(sweep_bump_branch_sha "$near")" == "${near_tip[$near]}" ]]; then
            pass "stranded: $near_label is left untouched"
        else
            fail "stranded: $near_label is left untouched"
        fi
    done
    assert_not_contains "$log" "#134 was closed unmerged" "stranded: a person's PR is not called stranded"
    assert_not_contains "$log" "#135 was closed unmerged" "stranded: an open PR's branch is not called stranded"
    assert_not_contains "$log" "#136 was closed unmerged" "stranded: the closed PR beside an open one is not called stranded"
    assert_not_contains "$log" "#137 was closed unmerged" "stranded: a merged PR's branch is not called stranded"
    assert_not_contains "$log" "#138 was closed unmerged" "stranded: a branch with a person's commit is not called stranded"
    assert_not_contains "$BUMP_PR_LOG" "pr-reopened 1 bumporg/repo-merged-stale" \
        "race (control): nothing is reopened where nothing was closed"

    # ── The next run proposes both deferred re-pins on fresh branches.
    # repo-plain-stale's PR from the run above (reopened) is still open; the
    # mock has no memory, so that is supplied here.
    : > "$BUMP_PR_LOG"
    rm -rf "$BUMP_PR_BODY_DIR"
    MOCK_OPEN_PR_REPOS="bumporg_repo-plain-stale" \
    BUMP_BARE_DIR_FOR_RUN="$SWEEP_BARE" \
    BUMP_PR_DIR_FOR_RUN="$SWEEP_PR_DIR" \
        run_bump "$TEST_DIR/race-next.txt"
    unset BUMP_BARE_DIR_FOR_RUN BUMP_PR_DIR_FOR_RUN
    next="$TEST_DIR/race-next.txt"
    if [[ -e "$BUMP_PR_BODY_DIR/bumporg_repo-merged-stale.body" \
          && -n "$(sweep_bump_branch_sha repo-merged-stale)" ]]; then
        pass "race: the next run proposes the deferred re-pin"
    else
        fail "race: the next run proposes the deferred re-pin"
    fi
    if [[ -e "$BUMP_PR_BODY_DIR/bumporg_repo-stranded.body" \
          && -n "$(sweep_bump_branch_sha repo-stranded)" ]]; then
        pass "stranded: the next run proposes the re-pin the stranded branch was holding up"
    else
        fail "stranded: the next run proposes the re-pin the stranded branch was holding up"
    fi
    assert_not_contains "$next" "deferring this re-pin" "race: the next run defers nothing"

    rm -rf "$SWEEP_BARE" "$SWEEP_PR_DIR"
}
