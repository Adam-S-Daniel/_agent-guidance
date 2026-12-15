# shellcheck shell=bash
# The bump group's tests, sourced by test/run-tests.sh, which owns the
# fixtures, helpers and globals they use. Split out of run-tests.sh by
# scripts/split-run-tests.py (#757 H9); the group's run order is its
# GROUP_bump array in run-tests.sh.

test_bump_dry_run() {
    echo ""
    echo "=== Test: bump-consumer-locks.sh --dry-run ==="

    run_bump "$TEST_DIR/bump-dry.txt" --dry-run

    assert_contains "$TEST_DIR/bump-dry.txt" "[DRY RUN] Would re-pin skills.lock" "dry-run: names the re-pin it would make"
    assert_contains "$TEST_DIR/bump-dry.txt" "bundle content unchanged since ${BUMP_REF_CONTENT:0:7}" "dry-run: still reports the repo that needs nothing"
    assert_contains "$TEST_DIR/bump-dry.txt" "0 proposed" "dry-run: proposes nothing"

    # A repo that cannot be ASSESSED is a failure in a dry run too: the
    # decision is what a dry run exercises, and this one could not be made.
    if [[ $BUMP_EXIT -ne 0 ]]; then
        pass "dry-run: exits non-zero for the repo it could not assess"
    else
        fail "dry-run: exits non-zero for the repo it could not assess (got 0)"
    fi

    local r
    for r in repo-stale repo-federated repo-current repo-error agentskills \
             repo-fed-current repo-fed-stale repo-inverted; do
        assert_no_bump_branch "$r" "dry-run: nothing pushed to bumporg/$r"
    done
    if [[ ! -s "$BUMP_PR_LOG" ]]; then
        pass "dry-run: no pull request opened"
    else
        fail "dry-run: no pull request opened — $(cat "$BUMP_PR_LOG")"
    fi

    # ── the same run, under a python3 that writes to stderr ──────────────
    #
    # gh is not this script's only noisy producer: the lock-plan reader is a
    # local `python3 -c`, and python writes to stderr while exiting 0 whenever
    # the inherited environment asks it to (see setup_noisy_python_dir).
    #
    # WHAT THIS DOES AND DOES NOT PROVE, because the difference matters. It
    # pins the ANCHORING — the `^registry `/`^ref `/`^source ` prefixes the
    # three `sed -n` extractions match — and nothing more. It does NOT
    # discriminate `lock_plan`'s split capture from the merged one: measured,
    # reverting that capture to `2>&1` left every line below passing, because
    # with the anchors in place one unanchored extra line changes no parsed
    # value. The separation there is defence in depth, and this leg is a
    # passenger with respect to it, which is said out loud rather than left for
    # the next reader to discover. The capture where the same noise DOES change
    # the answer is the shrink check, and it has its own test.
    setup_noisy_python_dir
    BUMP_PATH_PREFIX_FOR_RUN="$TEST_DIR/bin-py-noisy" \
        run_bump "$TEST_DIR/bump-dry-noisy-py.txt" --dry-run
    unset BUMP_PATH_PREFIX_FOR_RUN
    local npy="$TEST_DIR/bump-dry-noisy-py.txt"

    assert_contains "$npy" "[DRY RUN] Would re-pin skills.lock" \
        "noisy python: the re-pin the quiet run would make is still made"
    assert_not_contains "$npy" "skills.lock is unusable" \
        "noisy python: a diagnostic on stderr is not read as a broken lock"
    assert_not_contains "$npy" "DeprecationWarning" \
        "noisy python: the diagnostic reaches no operator-facing line"
}

# ── Test 8a1b: the shrink check under a python3 that writes to stderr ─────
#
# The one capture in this script whose value is TESTED FOR EMPTINESS, which is
# what makes a noisy success change the answer here and nowhere else in the
# same family. `skills_shrink_reason` prints a reason when the re-pinned lock
# would delete skills and prints NOTHING when it would not, so empty is the
# permission to proceed. Merge its streams and any line the producer writes on
# a run that exited 0 becomes a reason: the script refuses a healthy re-pin,
# counts the repo FAILED, and prints that line as the cause. Measured in a
# standalone `set -euo pipefail` probe of the exact shape — separated,
# "re-pin proceeds"; merged, "REFUSED re-pin: sys:1: DeprecationWarning: ...".
#
# A REAL propose run, not a dry one, because the shrink check sits after the
# dry-run gate and a dry run never reaches it — which is also why
# test_bump_dry_run's noisy-python leg above must not be read as covering it.
# Its own MOCK_BARE_DIR, on the model of test_bump_push_rejected, so a run that
# does push leaves the shared fleet untouched.
test_bump_shrink_check_noisy_python() {
    echo ""
    echo "=== Test: bump-consumer-locks.sh (the shrink check under a noisy python3) ==="

    local bare="$TEST_DIR/bare-noisypy/bumporg_repo-noisypy"
    local work="$TEST_DIR/work/bumporg-repo-noisypy"
    rm -rf "$TEST_DIR/bare-noisypy" "$work"
    mkdir -p "$bare" "$work"
    git init --bare --initial-branch=main "$bare" >/dev/null 2>&1
    git init --initial-branch=main "$work" >/dev/null 2>&1
    cd "$work"
    git config commit.gpgsign false
    git remote add origin "$bare"
    echo "# repo-noisypy" > README.md
    # A lock pinned at the OLD ref: genuinely stale, so a re-pin is due, and
    # its skill set is unchanged by that re-pin, so the honest shrink answer is
    # the empty one.
    seed_bump_lock skills.lock "bumporg/agentskills" "$BUMP_REF_OLD"
    git add -A
    git commit -m "init" >/dev/null 2>&1
    git push origin HEAD:main >/dev/null 2>&1
    cd "$REPO_ROOT"

    setup_noisy_python_dir
    BUMP_BARE_DIR_FOR_RUN="$TEST_DIR/bare-noisypy" \
    BUMP_PATH_PREFIX_FOR_RUN="$TEST_DIR/bin-py-noisy" \
        run_bump "$TEST_DIR/bump-noisypy.txt"
    unset BUMP_BARE_DIR_FOR_RUN BUMP_PATH_PREFIX_FOR_RUN
    local out="$TEST_DIR/bump-noisypy.txt"

    assert_not_contains "$out" "refusing to propose this re-pin" \
        "noisy python shrink: a diagnostic on stderr is not read as a vanished bundle"
    assert_contains "$out" "1 proposed" \
        "noisy python shrink: the re-pin this consumer is due is actually proposed"
    assert_contains "$out" "0 failed" \
        "noisy python shrink: a noisy but correct producer counts no failure"
    if [[ -n "$(git -C "$bare" rev-parse --verify -q refs/heads/skills-lock-bump/update 2>/dev/null || true)" ]]; then
        pass "noisy python shrink: the bump branch was pushed"
    else
        fail "noisy python shrink: no bump branch was pushed — $(cat "$out")"
    fi

    rm -rf "$TEST_DIR/bare-noisypy" "$work"
}

# ── Test 8a2: a federated source with no checkout is skipped, not halved ──
#
# --repin advances the primary ref only, but --check-current and every digest
# are read from git, so a source whose clone is absent leaves the question
# unanswerable for that consumer. The dangerous answer is the plausible one:
# re-pin the half we CAN read and write the other half from whatever is in the
# file. That is ADR 0001's de-federation damage arriving by omission rather
# than by a flag. Run as a dry run so the assertion holds wherever this sits
# in the lane's fixed order.
test_bump_missing_source_checkout() {
    echo ""
    echo "=== Test: bump-consumer-locks.sh (a federated source with no checkout) ==="

    BUMP_CHECKOUTS_FOR_RUN="bumporg/agentskills=$TEST_DIR/registry" \
        run_bump "$TEST_DIR/bump-nosource.txt" --dry-run
    unset BUMP_CHECKOUTS_FOR_RUN

    assert_contains "$TEST_DIR/bump-nosource.txt" "no checkout configured for bumporg/cms-platform" "missing source: names the registry it cannot read"
    assert_contains "$TEST_DIR/bump-nosource.txt" "skipping bumporg/repo-federated rather than re-pinning part of its lock" "missing source: the federated consumer is skipped whole"
    # The skip is that consumer's, not the run's: a single-source consumer in
    # the same run is unaffected.
    assert_contains "$TEST_DIR/bump-nosource.txt" "[DRY RUN] Would re-pin" "missing source: the single-source consumer is still assessed"
    assert_no_bump_branch repo-federated "missing source: nothing pushed to the federated consumer"
}

test_bump_consumer_locks() {
    echo ""
    echo "=== Test: bump-consumer-locks.sh (re-pin the stale, leave the rest) ==="

    local diverged_before
    diverged_before=$(bump_branch_sha repo-diverged)

    run_bump "$TEST_DIR/bump.txt"
    local log="$TEST_DIR/bump.txt"

    # ── The registry itself owns its own re-pin.
    assert_contains "$log" "the registry itself" "registry: excluded with a stated reason"
    assert_no_bump_branch agentskills "registry: never bumped, even carrying a stale lock of its own"

    # ── The anti-churn case: an old ref, an unmoved bundle, no PR.
    assert_contains "$log" "bundle content unchanged since ${BUMP_REF_CONTENT:0:7}" "unchanged: reported as needing no re-pin"
    assert_no_bump_branch repo-current "unchanged: no branch pushed"
    local current_now="$TEST_DIR/bump-current-now.lock"
    bump_lock_at repo-current main > "$current_now"
    if cmp -s "$current_now" "$TEST_DIR/repo-current.lock.orig"; then
        pass "unchanged: skills.lock byte-identical on main"
    else
        fail "unchanged: skills.lock byte-identical on main"
    fi

    # ── The repo that could not be assessed: a failure, never a re-pin.
    assert_contains "$log" "could not decide whether skills.lock is current" "unassessable: reported as a failure, not as drift"
    assert_no_bump_branch repo-error "unassessable: no branch pushed on the strength of an error"

    # ── Isolation: repo-error sorts THIRD of seven. The run's other failure
    # is repo-diverged's blocked bump branch, asserted below.
    assert_contains "$log" "=== bumporg/repo-no-lock ===" "isolation: the run survives a per-repo failure"
    assert_contains "$log" "=== bumporg/repo-stale ===" "isolation: the last repo is still reached"
    assert_contains "$log" "2 failed" "isolation: the failure is counted, not swallowed"
    if [[ $BUMP_EXIT -ne 0 ]]; then
        pass "isolation: the run exits non-zero"
    else
        fail "isolation: the run exits non-zero (got 0)"
    fi

    # ── The two skips that are not faults.
    assert_contains "$log" "no skills.lock — nothing to re-pin" "no lock: skipped"
    assert_no_bump_branch repo-no-lock "no lock: nothing created"
    assert_contains "$log" "never names bumporg/agentskills — skipping" "other registry: skipped"
    assert_no_bump_branch repo-other-registry "other registry: nothing pushed"

    # ── ONE SCOPED QUESTION PER HALF, and the answers drive different pins.
    # repo-fed-current is the mirror of the negative control below: its PRIMARY
    # is content-current and its SOURCE has moved, so the re-pin must hold the
    # primary's pin and advance the source's. Gate on a COMBINED verdict and
    # this pair is indistinguishable from the negative control's, which is the
    # whole reason the question is asked per source.
    assert_contains "$log" "bundle content unchanged since ${BUMP_REF_CONTENT:0:7}" "federated-current: the primary is judged on its own content"
    assert_contains "$log" "a federated source has moved — re-pin needed" "federated-current: the moved federated half is what forces the re-pin"
    assert_contains "$log" "federated sources whose pins this re-pin advances: bumporg/cms-platform" "federated-current: the source whose pin advances is named"
    local fedcur="$TEST_DIR/bump-fedcur-new.lock"
    bump_lock_at repo-fed-current "refs/heads/skills-lock-bump/update" > "$fedcur"
    if [[ "$(lock_field_of "$fedcur" ref)" == "$BUMP_REF_CONTENT" ]]; then
        pass "federated-current: the PRIMARY pin is held — advancing a source is not a content advance"
    else
        fail "federated-current: the PRIMARY pin is held — expected ${BUMP_REF_CONTENT:0:7}, got $(lock_field_of "$fedcur" ref)"
    fi
    if [[ "$(lock_source_ref_of "$fedcur" bumporg/cms-platform)" == "$BUMP_SRC_HEAD" ]]; then
        pass "federated-current: the federated pin advanced to its own registry's HEAD"
    else
        fail "federated-current: the federated pin advanced — expected ${BUMP_SRC_HEAD:0:7}, got $(lock_source_ref_of "$fedcur" bumporg/cms-platform)"
    fi
    local fedcur_body="$BUMP_PR_BODY_DIR/bumporg_repo-fed-current.body"
    assert_prose_contains "$fedcur_body" "Federated sources advance one at a time, and only when asked." "federated-current: the PR body says a source advanced, not that the pins are kept"
    assert_prose_contains "$fedcur_body" "bumporg/cms-platform@${BUMP_SRC_REF:0:7}\` → \`bumporg/cms-platform@${BUMP_SRC_HEAD:0:7}" "federated-current: the PR body shows the source pin old → new"
    assert_not_contains "$fedcur_body" "$TEST_DIR" "federated-current: no path from the machine that ran the bump"
    assert_contains "$fedcur_body" "cms-platform/deploy-site" "federated-current: the body quotes the SOURCE difference that caused this PR"
    assert_prose_omits "$fedcur_body" "**What moved:** \`bumporg/agentskills\`" "federated-current: the body does not announce a primary move"

    # ── BOTH halves moved: one PR, both pins advanced.
    local fedstale="$TEST_DIR/bump-fedstale-new.lock"
    bump_lock_at repo-fed-stale "refs/heads/skills-lock-bump/update" > "$fedstale"
    if [[ "$(lock_field_of "$fedstale" ref)" == "$BUMP_REF_HEAD" \
          && "$(lock_source_ref_of "$fedstale" bumporg/cms-platform)" == "$BUMP_SRC_HEAD" ]]; then
        pass "both moved: one re-pin advances the primary AND the federated pin"
    else
        fail "both moved: one re-pin advances the primary AND the federated pin — ref $(lock_field_of "$fedstale" ref), source $(lock_source_ref_of "$fedstale" bumporg/cms-platform)"
    fi
    # ── ...and every artifact says BOTH pins moved. The lock assertions above
    # shipped green while this body announced the primary alone, claimed every
    # digest in it was published at the primary's new ref — untrue of the
    # cms-platform digests, which come from a different repository at a
    # different ref — and marked the source **advanced** without quoting the
    # scoped verdict that decided it.
    local fedstale_body="$BUMP_PR_BODY_DIR/bumporg_repo-fed-stale.body"
    local fedstale_title="$BUMP_PR_BODY_DIR/bumporg_repo-fed-stale.title"
    assert_prose_contains "$fedstale_title" "and advance its federated pin for bumporg/cms-platform" \
        "both moved: the title names both pins"
    assert_prose_contains "$fedstale_body" "and the federated pins listed below." \
        "both moved: the header names both halves"
    assert_prose_omits "$fedstale_body" "**Every digest here is re-derived from the newly pinned commit**" \
        "both moved: nothing claims one commit for digests from two repositories"
    assert_prose_contains "$fedstale_body" "and each from the pin of the half it belongs to" \
        "both moved: the body says each half's digests came from its own pin"
    assert_contains "$fedstale_body" "**advanced**" \
        "both moved: the source is listed as advanced"
    assert_contains "$fedstale_body" "cms-platform/deploy-site" \
        "both moved: and the scoped verdict behind that label is quoted"
    assert_not_contains "$fedstale_body" "$TEST_DIR" \
        "both moved: no path from the machine that ran the bump"
    local fedstale_msg="$TEST_DIR/fedstale-commit-msg.txt"
    git -C "$TEST_DIR/bare/bumporg_repo-fed-stale" log -1 --format=%B \
        refs/heads/skills-lock-bump/update > "$fedstale_msg" 2>/dev/null || : > "$fedstale_msg"
    assert_prose_contains "$fedstale_msg" "A FEDERATED source moved too: bumporg/cms-platform." \
        "both moved: the commit message says the source pin moved as well"
    assert_prose_omits "$fedstale_msg" "and re-resolves only the primary ref." \
        "both moved: and does not claim the primary ref was the only one re-resolved"

    # ── The federation inverted: everything downstream targets the PRIMARY,
    # so a lock that only federates this registry must be left alone rather
    # than have some other registry's pin advanced under this one's name.
    assert_contains "$log" "federates bumporg/agentskills but pins bumporg/cms-platform as its primary" "inverted: skipped, with the reason"
    assert_no_bump_branch repo-inverted "inverted: no other registry's pin was advanced"

    # ── A bump branch that already carries someone else's commit.
    assert_contains "$log" "refusing to force-push" "diverged: an open bump branch with other content is refused"
    # ...and the refusal is a FAILURE, counted once, so the run goes red
    # (#263): the sweep finds no PR open on it and a commit that is not this
    # bumper's, so it may neither merge nor delete it.
    assert_contains "$log" "ERROR: bumporg/repo-diverged: skills-lock-bump/update is at" \
        "diverged: the sweep counts a branch it may not delete as a failure"
    assert_contains "$log" "the sweep above already counted this repo's blocked branch as a failure" \
        "diverged: and the propose pass does not count it a second time"

    # ── The SELF-HEAL, and why it is not the same case as the one above.
    # Both branches carry content this run would not push. The difference is
    # whether anything would be lost: repo-diverged holds a commit that exists
    # nowhere else, repo-leftover holds only what main already has. The first
    # must be refused forever; the second must be cleaned up, or the repo
    # never receives another lock update and NOTHING goes red to say so — the
    # bumper exits 0 and the consumer's own verdict reads OK while it serves a
    # stale bundle. Five repos sat in exactly that state for four days.
    assert_contains "$log" "was a merged leftover and carried nothing the default branch lacks" \
        "leftover: a fully-merged bump branch is deleted rather than refused"
    # ...and NOT recreated in the same run. GitHub closes PRs whose head a
    # deleted ref named asynchronously, so a PR opened on the same name
    # seconds later can be closed by it (issue #227, jodidaniel.com#301).
    assert_no_bump_branch repo-leftover \
        "leftover: the freed branch name is not reused in the run that deleted it (#227)"
    assert_contains "$log" "the re-pin is proposed on the next run" \
        "leftover: the log says the re-pin waits for the next run"
    # The next run is what proposes it. The four PRs this run opened are
    # supplied as open, so this run touches repo-leftover alone.
    MOCK_OPEN_PR_REPOS="bumporg_repo-stale bumporg_repo-federated bumporg_repo-fed-current bumporg_repo-fed-stale" \
        run_bump "$TEST_DIR/bump-leftover-next.txt"
    assert_contains "$TEST_DIR/bump-leftover-next.txt" "1 proposed" \
        "leftover: the next run proposes the re-pin the delete deferred"
    if [[ -n "$(bump_branch_sha repo-leftover)" ]]; then
        pass "leftover: the re-pin was proposed after the branch was freed"
    else
        fail "leftover: expected a fresh bump branch on the run after the leftover was deleted, found none"
    fi
    local leftover_lock="$TEST_DIR/leftover-branch.lock"
    git -C "$TEST_DIR/bare/bumporg_repo-leftover" show \
        "refs/heads/skills-lock-bump/update:skills.lock" > "$leftover_lock" 2>/dev/null || : > "$leftover_lock"
    if [[ "$(lock_field_of "$leftover_lock" ref)" == "$BUMP_REF_HEAD" ]]; then
        pass "leftover: the freshly pushed branch carries the new ref, not the leftover content"
    else
        fail "leftover: expected ref $BUMP_REF_HEAD on the new bump branch, got $(lock_field_of "$leftover_lock" ref)"
    fi
    if [[ -n "$diverged_before" && "$(bump_branch_sha repo-diverged)" == "$diverged_before" ]]; then
        pass "diverged: the reviewer's commit is still the branch tip"
    else
        fail "diverged: the reviewer's commit is still the branch tip — was '$diverged_before', now '$(bump_branch_sha repo-diverged)'"
    fi

    # ── The stale consumer: ref advanced, digests re-derived.
    # Four, not five: repo-leftover also needs a re-pin, but its bump branch
    # is a merged leftover, so this run frees the name and its re-pin waits
    # for the next run (asserted above).
    assert_contains "$log" "4 proposed" "bump: exactly the four consumers needing a re-pin on a branch this run did not delete were proposed"
    local stale_new="$TEST_DIR/bump-stale-new.lock"
    bump_lock_at repo-stale "refs/heads/skills-lock-bump/update" > "$stale_new"
    if [[ -s "$stale_new" ]]; then
        pass "bump: repo-stale has a bump branch carrying a lock"
    else
        fail "bump: repo-stale has a bump branch carrying a lock"
        return
    fi
    if [[ "$(lock_field_of "$stale_new" ref)" == "$BUMP_REF_HEAD" ]]; then
        pass "bump: ref advanced to the registry's current commit"
    else
        fail "bump: ref advanced to the registry's current commit — got $(lock_field_of "$stale_new" ref)"
    fi
    local stale_old="$TEST_DIR/bump-stale-old.lock"
    bump_lock_at repo-stale main > "$stale_old"
    if [[ "$(lock_skill_digest "$stale_new" adam/finding-unknowns)" \
          != "$(lock_skill_digest "$stale_old" adam/finding-unknowns)" ]]; then
        pass "bump: the changed skill's digest was re-derived"
    else
        fail "bump: the changed skill's digest was re-derived (it is unchanged)"
    fi
    if [[ "$(lock_skill_digest "$stale_new" adam/writing-adrs)" \
          == "$(lock_skill_digest "$stale_old" adam/writing-adrs)" ]]; then
        pass "bump: the untouched skill's digest is unchanged"
    else
        fail "bump: the untouched skill's digest is unchanged"
    fi
    if cmp -s "$stale_old" "$TEST_DIR/repo-stale.lock.orig"; then
        pass "bump: the default branch is untouched — the change arrives as a PR"
    else
        fail "bump: the default branch is untouched — the change arrives as a PR"
    fi

    # ── THE non-negotiable: a federated lock keeps its other registry.
    # Compared against the array the FIXTURE composed, not against the seeded
    # lock: `seed_bump_lock` fills a fixture lock by running the generator's
    # own --repin, so comparing one generator output with another is a
    # tautology — a generator that drops `sources` drops it from both sides
    # and this assertion still reports PASS.
    local fed_new="$TEST_DIR/bump-fed-new.lock"
    bump_lock_at repo-federated "refs/heads/skills-lock-bump/update" > "$fed_new"
    if [[ "$(lock_sources_json "$fed_new")" == "$(cat "$TEST_DIR/repo-federated.sources.expected")" ]]; then
        pass "federated: the sources array survives a bump byte-for-byte"
    else
        fail "federated: the sources array survives a bump byte-for-byte — got $(lock_sources_json "$fed_new")"
    fi
    assert_contains "$fed_new" "bumporg/cms-platform" "federated: the second registry is still named"
    # ── THE NEGATIVE CONTROL, and the single assertion this whole change
    # turns on. This repo's PRIMARY is stale, so the full-lock --check-current
    # answers FAILED for it — and a gate that read that combined verdict as
    # "the federated half moved" would pass --repin-source for this source and
    # write $BUMP_SRC_HEAD here. Its source is content-CURRENT but pinned
    # BEHIND its own HEAD, so "did not advance" and "advanced to HEAD" are
    # different bytes and the wrong answer cannot hide.
    assert_contains "$fed_new" "$BUMP_SRC_CONTENT" "negative control: a primary-only drift leaves the federated pin exactly where it was"
    assert_not_contains "$fed_new" "$BUMP_SRC_HEAD" "negative control: a primary-only drift does NOT advance the federated pin to its source's HEAD"
    if [[ "$(lock_field_of "$fed_new" ref)" == "$BUMP_REF_HEAD" ]]; then
        pass "federated: the primary ref still advanced"
    else
        fail "federated: the primary ref still advanced"
    fi

    # ── What the PR discloses.
    local body="$BUMP_PR_BODY_DIR/bumporg_repo-stale.body"
    # The header of a CONTENT re-pin, which is the paired control for the
    # format gate's assertion that a FORMAT re-pin carries no such line: drop
    # the header entirely and that one still passes, so only this one notices.
    assert_contains "$body" "**What moved:**" \
        "PR body: a content re-pin is headed by what moved"
    # The PAIRED CONTROLS for the format gate's two "this PR does not announce
    # a move" assertions. Each of those is satisfiable by deleting the
    # announcement from BOTH branches, so the content side has to insist the
    # announcement is still there — in the title a PR list shows, and in the
    # commit message that outlives the PR.
    local stale_title="$BUMP_PR_BODY_DIR/bumporg_repo-stale.title"
    local moved_onto="re-pin skills.lock onto bumporg/agentskills@${BUMP_REF_HEAD:0:7}"
    assert_contains "$stale_title" "$moved_onto" \
        "PR title: a content re-pin still announces the commit it moved onto"
    local stale_msg="$TEST_DIR/stale-commit-msg.txt"
    git -C "$TEST_DIR/bare/bumporg_repo-stale" log -1 --format=%B \
        refs/heads/skills-lock-bump/update > "$stale_msg" 2>/dev/null || : > "$stale_msg"
    assert_contains "$stale_msg" "has moved since ${BUMP_REF_OLD:0:7}" \
        "commit message: a content re-pin still says the bundle moved, and since when"
    assert_contains "$body" "${BUMP_REF_OLD:0:7}" "PR body: names the ref it moved from"
    assert_contains "$body" "${BUMP_REF_HEAD:0:7}" "PR body: names the ref it moved to"
    assert_contains "$body" "re-derived from the newly pinned commit" "PR body: says where the digests come from"
    assert_contains "$body" "re-resolves only \`ref\`" \
        "PR body: a content re-pin still says the ref was re-resolved"
    assert_contains "$body" "Generated, never hand-edited" "PR body: says the change is generator output"
    assert_contains "$body" "This lock has no federated sources." "PR body: says so when there is no federated half"
    assert_contains "$body" "This pull request merges itself" "PR body: discloses that no reviewer has to click merge"
    # Regression guard for #141: the propose pass must not itself merge the PR
    # it just opened. gh merges an already-mergeable PR on the spot rather
    # than arming when nothing is required, which on this fleet means before
    # any check runs — measured on nine bump PRs opened this way.
    assert_not_contains "$BUMP_PR_LOG" "pr-merged --auto" "auto-merge: the propose pass makes no merge call for the PR it just opened (#141)"
    assert_not_contains "$log" "native auto-merge" "auto-merge: no native auto-merge attempt is logged for a PR this run opened (#141)"
    assert_contains "$body" "which skills.lock still pins" "PR body: quotes the consumer's own lock path, not this run's temp copy"
    assert_not_contains "$body" "$TEST_DIR" "PR body: no path from the machine that ran the bump"
    local fed_body="$BUMP_PR_BODY_DIR/bumporg_repo-federated.body"
    assert_contains "$fed_body" "Federated sources keep their pins" "PR body: discloses that the federated half is untouched"
    assert_contains "$fed_body" "bumporg/cms-platform@${BUMP_SRC_CONTENT:0:7}" "PR body: names the federated pin that did not move"
    assert_not_contains "$fed_body" "**advanced**" "PR body: nothing claims a federated advance on a primary-only drift"
    # The quoted verdict is the primary-scoped one, so every difference line in
    # it belongs to the ref this PR advances. A combined verdict would blame a
    # cms-platform skill for an agentskills re-pin.
    assert_contains "$fed_body" "adam/finding-unknowns" "PR body: quotes the primary difference that caused this PR"
    assert_not_contains "$fed_body" "cms-platform/deploy-site" "PR body: does not blame a federated skill for a primary re-pin"
    # A lock with a federated source holds digests published in TWO
    # repositories, so "every digest here is re-derived from the newly pinned
    # commit ... published at <the primary's ref>" was false of this PR too —
    # not only of the ones where a source advanced. repo-stale, which has no
    # sources, is the paired control that keeps the unqualified sentence alive
    # where it IS true.
    assert_prose_omits "$fed_body" "**Every digest here is re-derived from the newly pinned commit**" \
        "PR body: a federated lock does not claim one commit for every digest"
    assert_prose_contains "$fed_body" "and each from the pin of the half it belongs to" \
        "PR body: it names the pin each half's digests came from instead"
}

test_bump_idempotent() {
    echo ""
    echo "=== Test: bump-consumer-locks.sh (re-run) ==="

    local stale_before fed_before fedcur_before fedstale_before prs_before
    stale_before=$(bump_branch_sha repo-stale)
    fed_before=$(bump_branch_sha repo-federated)
    fedcur_before=$(bump_branch_sha repo-fed-current)
    fedstale_before=$(bump_branch_sha repo-fed-stale)
    prs_before=$(wc -l < "$BUMP_PR_LOG")

    # The steady state after a bump: branch pushed, PR open, and main still
    # carrying the stale lock until someone merges it. The mock has no memory,
    # so the open PRs are supplied here — EVERY repo the previous run proposed
    # for, or the re-run opens a second PR on the one that was left out.
    MOCK_OPEN_PR_REPOS="bumporg_repo-stale bumporg_repo-federated bumporg_repo-fed-current bumporg_repo-fed-stale bumporg_repo-leftover" \
        run_bump "$TEST_DIR/bump-rerun.txt"

    assert_contains "$TEST_DIR/bump-rerun.txt" "0 proposed" "re-run: nothing proposed"
    assert_contains "$TEST_DIR/bump-rerun.txt" "is already open for this branch" "re-run: the open PR is left alone"
    if [[ "$(bump_branch_sha repo-stale)" == "$stale_before" \
          && "$(bump_branch_sha repo-federated)" == "$fed_before" \
          && "$(bump_branch_sha repo-fed-current)" == "$fedcur_before" \
          && "$(bump_branch_sha repo-fed-stale)" == "$fedstale_before" ]]; then
        pass "re-run: no second commit — every bump branch is untouched"
    else
        fail "re-run: no second commit — every bump branch is untouched"
    fi
    if [[ "$(wc -l < "$BUMP_PR_LOG")" == "$prs_before" ]]; then
        pass "re-run: no second pull request"
    else
        fail "re-run: no second pull request — $(cat "$BUMP_PR_LOG")"
    fi

    # An interrupted run leaves a correct branch and no PR (the workflow can
    # be cancelled between the push and `gh pr create`). Left alone it would
    # block the repo for good the moment the bundle moves again, so the sweep
    # frees a branch no PR was ever opened on, under the same guards as a
    # stranded one (this bumper's commits, the lock alone), and the re-pin is
    # proposed on the next run — never by force-pushing, and never on the name
    # deleted seconds earlier (#227, #263).
    run_bump "$TEST_DIR/bump-strand.txt"
    assert_contains "$TEST_DIR/bump-strand.txt" \
        "bumporg/repo-stale: skills-lock-bump/update was stranded: no pull request was ever opened at its tip" \
        "never proposed: the sweep recognizes a bump branch no PR was ever opened on"
    if [[ -z "$(bump_branch_sha repo-stale)" && -z "$(bump_branch_sha repo-federated)" \
          && -z "$(bump_branch_sha repo-fed-current)" && -z "$(bump_branch_sha repo-fed-stale)" ]]; then
        pass "never proposed: each such branch is deleted, not force-pushed over"
    else
        fail "never proposed: each such branch is deleted, not force-pushed over"
    fi
    assert_contains "$TEST_DIR/bump-strand.txt" "0 proposed" \
        "never proposed: and no PR is opened on a name deleted in the same run"
    # The same two failures as every run here (repo-error's unresolvable ref,
    # and repo-diverged's branch carrying a commit that is not this bumper's),
    # and none for the four branches freed.
    assert_contains "$TEST_DIR/bump-strand.txt" "2 failed" \
        "never proposed: freeing a provably disposable branch is not a failure"
    assert_contains "$TEST_DIR/bump-strand.txt" "ERROR: bumporg/repo-diverged: skills-lock-bump/update is at" \
        "never proposed: the branch that is not this bumper's is still refused and counted"
    run_bump "$TEST_DIR/bump-strand-next.txt"
    if [[ -n "$(bump_branch_sha repo-stale)" && -n "$(bump_branch_sha repo-federated)" ]] \
       && grep -qF -- "PR created" "$TEST_DIR/bump-strand-next.txt"; then
        pass "never proposed: the next run proposes the re-pin on a fresh branch"
    else
        fail "never proposed: the next run proposes the re-pin on a fresh branch"
    fi
}

test_bump_shallow_registry() {
    echo ""
    echo "=== Test: bump-consumer-locks.sh (shallow registry checkout) ==="

    rm -rf "$TEST_DIR/registry-shallow"
    git clone --depth 1 "file://$TEST_DIR/registry" "$TEST_DIR/registry-shallow" >/dev/null 2>&1

    BUMP_CHECKOUTS_FOR_RUN="bumporg/agentskills=$TEST_DIR/registry-shallow bumporg/cms-platform=$TEST_DIR/cms-platform" \
        run_bump "$TEST_DIR/bump-shallow.txt"
    unset BUMP_CHECKOUTS_FOR_RUN

    # Every consumer would otherwise fail with "this checkout is not that
    # registry" — the --repin probe looks for the commit the lock already
    # pins, which a shallow clone does not have — and send a reader hunting a
    # wrong registry rather than a missing `fetch-depth: 0`.
    assert_contains "$TEST_DIR/bump-shallow.txt" "SHALLOW clone" "shallow: says the checkout is shallow"
    assert_contains "$TEST_DIR/bump-shallow.txt" "fetch-depth: 0" "shallow: names the remedy"
    if [[ $BUMP_EXIT -eq 2 ]]; then
        pass "shallow: refuses the run outright rather than skipping every repo"
    else
        fail "shallow: refuses the run outright rather than skipping every repo (exit $BUMP_EXIT)"
    fi
}

# ── Test 8e: an unrecognised argument stops the run ───────────────────────
#
# `--dry-run` is the flag that means "write nothing", and it used to be
# sniffed rather than parsed: anything that was not exactly `--dry-run` in
# exactly first position left DRY_RUN=false and the run cloned, committed,
# pushed and opened pull requests. In CI this script holds installation tokens
# with write scope across two owners, so a one-character typo is the wrong
# place for a default. Runs first in the lane, while no bump branch exists
# anywhere, so "nothing was pushed" is a statement about this run.
test_bump_unknown_argument() {
    echo ""
    echo "=== Test: bump-consumer-locks.sh (an unrecognised argument) ==="

    local prs_before
    prs_before=$(wc -l < "$BUMP_PR_LOG")
    run_bump "$TEST_DIR/bump-badarg.txt" --dry-runn

    assert_contains "$TEST_DIR/bump-badarg.txt" "unknown argument '--dry-runn'" "bad argument: named rather than ignored"
    if [[ $BUMP_EXIT -eq 2 ]]; then
        pass "bad argument: refuses the run (exit 2)"
    else
        fail "bad argument: refuses the run (exit 2) — got $BUMP_EXIT"
    fi
    local r
    for r in repo-stale repo-federated; do
        assert_no_bump_branch "$r" "bad argument: nothing pushed to bumporg/$r"
    done
    if [[ "$(wc -l < "$BUMP_PR_LOG")" == "$prs_before" ]]; then
        pass "bad argument: no pull request opened"
    else
        fail "bad argument: no pull request opened — $(cat "$BUMP_PR_LOG")"
    fi
}

# ── Test 8f: a generator without --repin is named once, up front ──────────
#
# BUMP_GENERATOR defaults to the copy inside the registry checkout, and that
# checkout is of the registry's DEFAULT BRANCH — so a run can meet a generator
# that predates the flag this script cannot reimplement. Unprobed, the
# shortfall surfaces only once some consumer is genuinely stale, as one
# argparse exit 2 per stale repo and a red scheduled run every night: a
# version skew that reads as a fleet-wide breakage.
test_bump_generator_without_repin() {
    echo ""
    echo "=== Test: bump-consumer-locks.sh (a generator with no re-pin flag) ==="

    local gen="$TEST_DIR/generator-no-repin.py"
    cat > "$gen" <<'NOREPIN'
#!/usr/bin/env python3
"""A generator from before the advance flag existed: verify modes only."""
import argparse
import sys

parser = argparse.ArgumentParser()
parser.add_argument("--check-current", action="store_true")
parser.add_argument("--repo")
parser.add_argument("--source-repo", action="append", default=[])
parser.add_argument("-o", "--output", required=True)
parser.parse_args()
sys.exit(0)
NOREPIN

    BUMP_GENERATOR_FOR_RUN="$gen" run_bump "$TEST_DIR/bump-norepin.txt"
    unset BUMP_GENERATOR_FOR_RUN

    assert_contains "$TEST_DIR/bump-norepin.txt" "does not support --repin" "no re-pin flag: said once, before any repo is touched"
    if [[ $BUMP_EXIT -eq 2 ]]; then
        pass "no re-pin flag: refuses the run outright"
    else
        fail "no re-pin flag: refuses the run outright (exit $BUMP_EXIT)"
    fi
    assert_not_contains "$TEST_DIR/bump-norepin.txt" "=== bumporg/repo-stale ===" "no re-pin flag: no consumer is processed at all"
    # AND NOT ONE `::warning::`, which is what makes the stub inventory's
    # sentence about this stand-in checkable. It carries neither scoped flag,
    # so a reader would expect the two SOFT probes to degrade and annotate —
    # but the HARD --repin probe exits 2 above them and neither ever runs. The
    # inventory said "The four hand-rolled ones ... emit a `::warning::`
    # apiece" over a set including this one; measured here, this lane emits
    # zero.
    if [[ "$(grep -c '::warning::' "$TEST_DIR/bump-norepin.txt" || true)" == "0" ]]; then
        pass "no re-pin flag: the soft probes below it never run, so nothing is annotated"
    else
        fail "no re-pin flag: the soft probes below it never run, so nothing is annotated — got $(grep -c '::warning::' "$TEST_DIR/bump-norepin.txt" || true)"
    fi
    assert_scoped_probe_warnings "$TEST_DIR/bump-norepin.txt" 0 \
        "no re-pin flag: neither soft federated probe annotated anything"
}

# ── Test 8f2: one owner's listing failure is that owner's failure ─────────
#
# `gh repo list` runs under `set -euo pipefail`, and a non-zero gh used to end
# the script mid-loop. The workflow passes only GH_TOKEN_<OWNER>, so an owner
# with no installation has GH_TOKEN unset for it and gh fails "authentication
# required" — and with SYNC_OWNERS ordered "Adam-S-Daniel jodidaniel", losing
# the FIRST installation stopped the entire fleet, printing a raw gh error and
# no summary. Both the workflow's comment and its own warning say the opposite
# ("its repos will be skipped this run"). The failing owner goes first here
# because that is the ordering the workflow ships.
test_bump_owner_list_failure() {
    echo ""
    echo "=== Test: bump-consumer-locks.sh (one owner cannot be listed) ==="

    local prs_before
    prs_before=$(wc -l < "$BUMP_PR_LOG")
    mkdir -p "$TEST_DIR/bare-owner"

    BUMP_OWNERS_FOR_RUN="failorg bumporg" \
    BUMP_BARE_DIR_FOR_RUN="$TEST_DIR/bare-owner" \
        run_bump "$TEST_DIR/bump-owner.txt"
    unset BUMP_OWNERS_FOR_RUN BUMP_BARE_DIR_FOR_RUN

    assert_contains "$TEST_DIR/bump-owner.txt" "failorg: could not list repos" "owner listing: the owner that failed is named"
    assert_contains "$TEST_DIR/bump-owner.txt" "Scanning repos for: bumporg" "owner listing: the SECOND owner is still scanned"
    assert_contains "$TEST_DIR/bump-owner.txt" "Lock bump complete" "owner listing: the run still prints its summary"
    assert_contains "$TEST_DIR/bump-owner.txt" "1 failed" "owner listing: counted as a per-owner failure"
    if [[ $BUMP_EXIT -ne 0 ]]; then
        pass "owner listing: the run exits non-zero"
    else
        fail "owner listing: the run exits non-zero (got 0)"
    fi
    if [[ "$(wc -l < "$BUMP_PR_LOG")" == "$prs_before" ]]; then
        pass "owner listing: no pull request opened"
    else
        fail "owner listing: no pull request opened — $(cat "$BUMP_PR_LOG")"
    fi

    rm -rf "$TEST_DIR/bare-owner"
}

# ── Test 8f3: a lock that cannot be read is not a lock that is absent ─────
#
# `gh api .../contents/skills.lock --jq .content 2>/dev/null || encoded=""`
# threw away the ONE thing separating "this repo declares no bundles" from "the
# credential can no longer read file contents". Contents permission is granted
# App-wide, so a credential that can still enumerate both owners but no longer
# read a file makes EVERY consumer answer "no skills.lock": the whole re-pin
# pass becomes a no-op and — since eight of the ten allowlist entries in the
# real repos.yml genuinely are `lock: pending` — the summary prints "0 merged,
# 0 proposed, N skipped, 0 failed", which is exactly what a healthy night
# prints. Nothing goes red, scheduled-run-health sees a success, and every
# consumer serves a frozen bundle until somebody notices by hand.
#
# BOTH halves are asserted in one run, and they have to be: the fix is only
# correct if a genuine 404 still reads as the benign skip it has always been.
# `--dry-run` because what is under test is the reading, and a run that writes
# nothing can sit anywhere in this ordered lane.
test_bump_contents_unreadable() {
    echo ""
    echo "=== Test: bump-consumer-locks.sh (the lock could not be read) ==="

    local out="$TEST_DIR/bump-contents-fail.txt"
    local ctl="$TEST_DIR/bump-contents-control.txt"
    local prs_before
    prs_before=$(wc -l < "$BUMP_PR_LOG")

    # The CONTROL run, and here it does double duty. It is the usual "prove the
    # fetch is not simply dead" check, and it is also what makes the count below
    # attributable: this lane already carries `repo-error`, a deliberate
    # cannot-be-assessed fixture, so the summary is never at zero failures and a
    # hardcoded "1 failed" would be asserting somebody else's failure.
    run_bump "$ctl" --dry-run

    # The injected run also carries a gh notice AHEAD of the status line on the
    # same stream (MOCK_CONTENTS_STDERR_PRENOTICE). Without it gh's stderr is
    # one line long here, and the scoped assertion below cannot distinguish a
    # script that prefers the status line from one that takes whatever came
    # first — which is the whole of the rule it is meant to hold.
    BUMP_CONTENTS_FAIL_FOR_RUN="bumporg_repo-stale" \
    BUMP_CONTENTS_PRENOTICE_FOR_RUN="bumporg_repo-stale" \
        run_bump "$out" --dry-run
    unset BUMP_CONTENTS_FAIL_FOR_RUN BUMP_CONTENTS_PRENOTICE_FOR_RUN

    # The 403 half: named, counted, and red.
    assert_contains "$out" "repo-stale: could not read skills.lock" \
        "unreadable lock: the repo and the file are both named"
    # Scoped to the script's own failure line, for the reason above
    # assert_scoped_line.
    assert_scoped_line "$out" "could not read skills.lock" "HTTP 403" \
        "unreadable lock: the diagnostic quotes gh's own status line"
    # A claim about WHICH line, which the pair above cannot make on its own.
    # Behaviour-shaped on purpose: it says the operator's line names the status
    # and not the notice, and says nothing about how that line gets chosen, so
    # it survives the selection moving into a shared helper.
    assert_scoped_line_lacks "$out" "could not read skills.lock" "token expires" \
        "unreadable lock: the diagnostic is the status line, not the notice ahead of it"

    local ctl_failed inj_failed
    ctl_failed=$(sed -n 's/.*, \([0-9][0-9]*\) failed ===.*/\1/p' "$ctl" | tail -1)
    inj_failed=$(sed -n 's/.*, \([0-9][0-9]*\) failed ===.*/\1/p' "$out" | tail -1)
    if [[ -n "$ctl_failed" && -n "$inj_failed" && "$inj_failed" -eq $((ctl_failed + 1)) ]]; then
        pass "unreadable lock: counted as exactly one more failure than the same run without it"
    else
        fail "unreadable lock: failure count went from '${ctl_failed:-unparsed}' to '${inj_failed:-unparsed}', expected +1"
    fi
    assert_not_contains "$ctl" "could not read skills.lock" \
        "unreadable lock (control): the same run without the injection reads every lock fine"
    # There is deliberately NO "the run exits non-zero" assertion here. This
    # lane already carries `repo-error`, a fixture that cannot be assessed by
    # design, so BUMP_EXIT is non-zero on the control run too — the assertion
    # held identically with the injection and without it, which makes it a
    # statement about somebody else's fixture rather than about this one. The
    # control-vs-injected failure COUNT above is the attributable form of the
    # same claim, and it is the one that discriminates.
    # The sentence the old code printed for this repo, which asserted something
    # the run had not established.
    #
    # Read out of repo-stale's OWN section. The spelling this replaces greped
    # the log for `no skills.lock` lines and then greped those hits for the repo
    # name — but that log line carries no repo name (`log() { echo "  $*"; }`);
    # the name is on the `=== bumporg/repo-stale ===` header the first grep has
    # already thrown away. So the inner grep matched nothing no matter what the
    # script did, and this assertion passed unconditionally — including in the
    # exact scenario it exists to forbid.
    local stale_section
    stale_section=$(repo_section "$out" "=== bumporg/repo-stale ===")
    if [[ -z "$stale_section" ]]; then
        fail "unreadable lock: the run printed no section for bumporg/repo-stale, so this assertion has nothing to read"
    elif grep -qF 'no skills.lock' <<< "$stale_section"; then
        fail "unreadable lock: repo-stale was still reported as having no lock"
    else
        pass "unreadable lock: repo-stale is NOT reported as declaring no bundles"
    fi

    # The 404 half, in the SAME run: bumporg/repo-no-lock really has no
    # skills.lock, the repo itself answers, and that must still be the quiet
    # skip it has always been rather than collateral from the stricter branch.
    assert_contains "$out" "no skills.lock — nothing to re-pin" \
        "unreadable lock: a genuine 404 on a repo that answers is still a benign skip"
    assert_not_contains "$out" "repo-no-lock: could not read" \
        "unreadable lock: the benign skip was not promoted to a failure"

    if [[ "$(wc -l < "$BUMP_PR_LOG")" == "$prs_before" ]]; then
        pass "unreadable lock: no pull request opened"
    else
        fail "unreadable lock: no pull request opened — $(cat "$BUMP_PR_LOG")"
    fi

    # ── the THIRD way this read goes wrong: it succeeds, noisily ─────────
    #
    # Both halves above turn on the exit STATUS. This one is about a call that
    # exits 0 with the right payload on stdout and a notice on stderr — gh's
    # ordinary deprecation and auth-expiry lines — which a merged `2>&1`
    # capture folds into the base64 this loop decodes some sixty lines later.
    # base64 then refuses it, and a consumer that is perfectly healthy is
    # counted FAILED by a message that changed nothing.
    #
    # Attributed the same way the 403 half is, against the same control run:
    # the claim is that the failure count does NOT move, which is a claim the
    # bare number could not make on a lane that already carries `repo-error`.
    local nout="$TEST_DIR/bump-contents-notice.txt" notice_failed
    BUMP_CONTENTS_NOTICE_FOR_RUN="bumporg_repo-stale" \
        run_bump "$nout" --dry-run
    unset BUMP_CONTENTS_NOTICE_FOR_RUN

    assert_not_contains "$nout" "could not decode skills.lock" \
        "noisy lock read: a notice on gh's stderr does not reach the payload"
    assert_not_contains "$nout" "repo-stale: could not read skills.lock" \
        "noisy lock read: the healthy repo is not reported as unreadable"
    notice_failed=$(sed -n 's/.*, \([0-9][0-9]*\) failed ===.*/\1/p' "$nout" | tail -1)
    if [[ -n "$ctl_failed" && -n "$notice_failed" && "$notice_failed" -eq "$ctl_failed" ]]; then
        pass "noisy lock read: the failure count is unchanged from the same run without the notice"
    else
        fail "noisy lock read: failure count went from '${ctl_failed:-unparsed}' to '${notice_failed:-unparsed}', expected no change"
    fi

    # ── and the 404 that arrives on STDERR ONLY ──────────────────────────
    #
    # The 404 half above is served the way the mock has always served it: an
    # error BODY on stdout carrying `"status":"404"`, and nothing on stderr. The
    # script matches TWO surfaces for that status and says in a comment that
    # "only one of them may reach us" — but until MOCK_CONTENTS_404_STDERR_ONLY
    # existed only the stdout one was ever produced, so the stderr needle was
    # dead text. GitHub's REST errors do not all carry a `status` field, while
    # gh writes its own `gh: Not Found (HTTP 404)` line for every one of them,
    # so the stderr-only shape is the realistic half, not the contrived one.
    #
    # The verdict must be identical to the stdout-only 404's: a benign skip,
    # not a counted failure.
    local sout="$TEST_DIR/bump-contents-404-stderr.txt" stderr404_failed
    BUMP_CONTENTS_404_STDERR_FOR_RUN="bumporg_repo-no-lock" \
        run_bump "$sout" --dry-run
    unset BUMP_CONTENTS_404_STDERR_FOR_RUN

    assert_contains "$sout" "no skills.lock — nothing to re-pin" \
        "404 on stderr: a status gh reports only on stderr is still read as absent"
    assert_not_contains "$sout" "repo-no-lock: could not read" \
        "404 on stderr: the benign skip was not promoted to a failure"
    stderr404_failed=$(sed -n 's/.*, \([0-9][0-9]*\) failed ===.*/\1/p' "$sout" | tail -1)
    if [[ -n "$ctl_failed" && -n "$stderr404_failed" && "$stderr404_failed" -eq "$ctl_failed" ]]; then
        pass "404 on stderr: the failure count is unchanged from the same run without it"
    else
        fail "404 on stderr: failure count went from '${ctl_failed:-unparsed}' to '${stderr404_failed:-unparsed}', expected no change"
    fi
}

# ── Test 8g: a push a ruleset refuses is a failure, not a stale branch ─────
#
# Git prints `! [remote rejected]` for ANY server-side refusal, so classifying
# on the word "rejected" reports a restricted ref creation (GH013 — the error
# this repo's own AGENTS.md documents) as a stale bump branch. Three things go
# wrong at once: the remedy printed is "merge or close its PR", about a branch
# that does not exist; a genuinely stale consumer is never bumped; and the run
# stays green, so the scheduled-run-health issue never fires. Stands its
# fixture up in a MOCK_BARE_DIR of its own so the shared fleet is untouched.
test_bump_push_rejected() {
    echo ""
    echo "=== Test: bump-consumer-locks.sh (the push is refused by a ruleset) ==="

    local bare="$TEST_DIR/bare-blocked/bumporg_repo-blocked"
    local work="$TEST_DIR/work/bumporg-repo-blocked"
    rm -rf "$TEST_DIR/bare-blocked" "$work"
    mkdir -p "$bare" "$work"
    git init --bare --initial-branch=main "$bare" >/dev/null 2>&1
    git init --initial-branch=main "$work" >/dev/null 2>&1
    cd "$work"
    git config commit.gpgsign false
    git remote add origin "$bare"
    echo "# repo-blocked" > README.md
    seed_bump_lock skills.lock "bumporg/agentskills" "$BUMP_REF_OLD"
    git add -A
    git commit -m "init" >/dev/null 2>&1
    git push origin HEAD:main >/dev/null 2>&1
    cd "$REPO_ROOT"
    install_reject_bump_branch_hook "$bare"

    BUMP_BARE_DIR_FOR_RUN="$TEST_DIR/bare-blocked" \
        run_bump "$TEST_DIR/bump-blocked.txt"
    unset BUMP_BARE_DIR_FOR_RUN

    assert_not_contains "$TEST_DIR/bump-blocked.txt" "non-fast-forward" "push refused: not diagnosed as a stale bump branch"
    assert_contains "$TEST_DIR/bump-blocked.txt" "push failed for bumporg/repo-blocked" "push refused: reported as a push failure"
    assert_contains "$TEST_DIR/bump-blocked.txt" "1 failed" "push refused: counted as a failure, not a skip"
    if [[ $BUMP_EXIT -ne 0 ]]; then
        pass "push refused: the run exits non-zero, so a scheduled run goes red"
    else
        fail "push refused: the run exits non-zero, so a scheduled run goes red (got 0)"
    fi
    if [[ -z "$(git -C "$bare" rev-parse --verify -q refs/heads/skills-lock-bump/update 2>/dev/null || true)" ]]; then
        pass "push refused: no branch exists, so 'merge or close its PR' would name nothing"
    else
        fail "push refused: no branch exists, so 'merge or close its PR' would name nothing"
    fi

    rm -rf "$TEST_DIR/bare-blocked" "$work"
}

# ── Test 8h: a bundle that vanished is refused, not proposed to everyone ───
#
# Rename or delete a bundle directory in the registry and --repin finds no
# skills at the new HEAD, so it writes `"skills": {}` — for every consumer, in
# one run, under a PR body that still says every digest was re-derived from
# the newly pinned commit. Merging one is not a no-op: skills-bootstrap writes
# its claims stream from the routing map precisely so a bundle a lock still
# declares but has emptied REAPS its old skills. Its own registry clone and
# its own MOCK_BARE_DIR, so the shared fixtures never see the rename.
test_bump_bundle_vanished() {
    echo ""
    echo "=== Test: bump-consumer-locks.sh (a bundle vanished from the registry) ==="

    rm -rf "$TEST_DIR/registry-vanished"
    # A full clone: --repin proves the checkout is the registry by finding the
    # commit the lock already pins, which a shallow one would not contain.
    git clone "file://$TEST_DIR/registry" "$TEST_DIR/registry-vanished" >/dev/null 2>&1
    cd "$TEST_DIR/registry-vanished"
    git config commit.gpgsign false
    git mv plugins/adam plugins/adam2 >/dev/null 2>&1
    git commit -m "rename the bundle directory" >/dev/null 2>&1
    cd "$REPO_ROOT"

    local bare="$TEST_DIR/bare-vanish/bumporg_repo-vanish"
    local work="$TEST_DIR/work/bumporg-repo-vanish"
    rm -rf "$TEST_DIR/bare-vanish" "$work"
    mkdir -p "$bare" "$work"
    git init --bare --initial-branch=main "$bare" >/dev/null 2>&1
    git init --initial-branch=main "$work" >/dev/null 2>&1
    cd "$work"
    git config commit.gpgsign false
    git remote add origin "$bare"
    echo "# repo-vanish" > README.md
    seed_bump_lock skills.lock "bumporg/agentskills" "$BUMP_REF_OLD"
    git add -A
    git commit -m "init" >/dev/null 2>&1
    git push origin HEAD:main >/dev/null 2>&1
    cd "$REPO_ROOT"

    BUMP_BARE_DIR_FOR_RUN="$TEST_DIR/bare-vanish" \
    BUMP_CHECKOUTS_FOR_RUN="bumporg/agentskills=$TEST_DIR/registry-vanished bumporg/cms-platform=$TEST_DIR/cms-platform" \
        run_bump "$TEST_DIR/bump-vanish.txt"
    unset BUMP_BARE_DIR_FOR_RUN BUMP_CHECKOUTS_FOR_RUN

    assert_contains "$TEST_DIR/bump-vanish.txt" "refusing to propose this re-pin" "vanished bundle: refused rather than fanned out"
    assert_contains "$TEST_DIR/bump-vanish.txt" "declares no skills at all" "vanished bundle: says what is wrong with the lock it just built"
    assert_contains "$TEST_DIR/bump-vanish.txt" "1 failed" "vanished bundle: counted, so the scheduled run goes red"
    if [[ $BUMP_EXIT -ne 0 ]]; then
        pass "vanished bundle: the run exits non-zero"
    else
        fail "vanished bundle: the run exits non-zero (got 0)"
    fi
    if [[ -z "$(git -C "$bare" rev-parse --verify -q refs/heads/skills-lock-bump/update 2>/dev/null || true)" ]]; then
        pass "vanished bundle: nothing pushed"
    else
        fail "vanished bundle: nothing pushed"
    fi

    rm -rf "$TEST_DIR/bare-vanish" "$work" "$TEST_DIR/registry-vanished"
}
