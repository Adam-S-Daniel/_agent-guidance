# shellcheck shell=bash
# The bump_federated group's tests, sourced by test/run-tests.sh, which owns the
# fixtures, helpers and globals they use. Split out of run-tests.sh by
# scripts/split-run-tests.py (#757 H9); the group's run order is its
# GROUP_bump_federated array in run-tests.sh.

test_bump_lost_skill_key() {
    echo ""
    echo "=== Test: bump-consumer-locks.sh (a re-pin that drops a skill key) ==="

    setup_lost_key_registry
    local bodies="$BUMP_PR_BODY_DIR" pulls="$TEST_DIR/lost-pulls" log body

    # ── Reviewed: proposed like any other re-pin ─────────────────────
    rm -rf "$TEST_DIR/bare-lost"
    make_lost_key_consumer "$TEST_DIR/bare-lost" repo-lost
    write_lost_key_pulls "$pulls" $'## Adversarial review\n\nAdversarial-review: pass https://example.com/runs/1\n'
    rm -f "$bodies/bumporg_repo-lost.body" "$bodies/bumporg_repo-lost.draft"
    log="$TEST_DIR/bump-lost-reviewed.txt"
    run_lost_key_bump "$log" "$pulls"
    body="$bodies/bumporg_repo-lost.body"
    assert_contains "$log" "drops skill key adam/writing-adrs — REVIEWED https://example.com/registry/pull/7 https://example.com/runs/1" \
        "lost key, reviewed: the key and its review are named in the log"
    assert_contains "$log" "PR created: " "lost key, reviewed: proposed as an ordinary pull request"
    assert_not_contains "$log" "HELD" "lost key, reviewed: nothing is held"
    if [[ ! -e "$bodies/bumporg_repo-lost.draft" && -f "$body" ]]; then
        pass "lost key, reviewed: not opened as a draft"
    else
        fail "lost key, reviewed: not opened as a draft"
    fi
    assert_contains "$body" "each removed by a registry pull" "lost key, reviewed: the body says the removal was reviewed"
    assert_contains "$body" "removed in https://example.com/registry/pull/7, review https://example.com/runs/1" \
        "lost key, reviewed: the body links the pull request and its review"
    assert_contains "$body" "This pull request merges itself." "lost key, reviewed: it still merges itself"
    [[ $BUMP_EXIT -eq 0 ]] && pass "lost key, reviewed: the run exits 0" \
        || fail "lost key, reviewed: the run exits 0 (got $BUMP_EXIT)"

    # ── No review line: held as a draft ──────────────────────────────
    rm -rf "$TEST_DIR/bare-lost"
    make_lost_key_consumer "$TEST_DIR/bare-lost" repo-lost
    write_lost_key_pulls "$pulls" $'Retire writing-adrs.\n\nAdversarial-review: pending\n'
    rm -f "$bodies/bumporg_repo-lost.body" "$bodies/bumporg_repo-lost.draft"
    log="$TEST_DIR/bump-lost-held.txt"
    run_lost_key_bump "$log" "$pulls"
    assert_contains "$log" "PR created as a HELD draft" "lost key, no review: opened as a held draft"
    assert_contains "$log" "carries no Adversarial-review: pass line" "lost key, no review: says why it is held"
    assert_contains "$log" "=== Held: 1 bump pull request(s)" "lost key, no review: the run summary counts the hold"
    if [[ -e "$bodies/bumporg_repo-lost.draft" ]]; then
        pass "lost key, no review: gh pr create was asked for --draft"
    else
        fail "lost key, no review: gh pr create was asked for --draft"
    fi
    body="$bodies/bumporg_repo-lost.body"
    assert_contains "$body" "Held as a draft" "lost key, no review: the body says it is held"
    assert_contains "$body" "adam/writing-adrs" "lost key, no review: the body names the lost key"
    assert_not_contains "$body" "This pull request merges itself." "lost key, no review: the body does not promise a self-merge"
    assert_contains "$bodies/bumporg_repo-lost.title" "HELD (drops a skill, no recorded review): " \
        "lost key, no review: the title says it is held"

    # ── A `block` verdict holds it too, whatever else the body says ──
    rm -rf "$TEST_DIR/bare-lost"
    make_lost_key_consumer "$TEST_DIR/bare-lost" repo-lost
    write_lost_key_pulls "$pulls" $'Adversarial-review: pass https://example.com/runs/1\nAdversarial-review: block https://example.com/runs/2\n'
    rm -f "$bodies/bumporg_repo-lost.draft"
    log="$TEST_DIR/bump-lost-block.txt"
    run_lost_key_bump "$log" "$pulls"
    assert_contains "$log" "records Adversarial-review: block" "lost key, blocked: a block line wins over a pass line"
    [[ -e "$bodies/bumporg_repo-lost.draft" ]] && pass "lost key, blocked: opened as a draft" \
        || fail "lost key, blocked: opened as a draft"

    # ── The pull request cannot be read: held, never assumed reviewed ─
    rm -rf "$TEST_DIR/bare-lost"
    make_lost_key_consumer "$TEST_DIR/bare-lost" repo-lost
    write_lost_key_pulls "$pulls" $'Adversarial-review: pass https://example.com/runs/1\n'
    rm -f "$bodies/bumporg_repo-lost.draft"
    log="$TEST_DIR/bump-lost-unreadable.txt"
    BUMP_COMMIT_PULLS_FAIL_FOR_RUN=1 run_lost_key_bump "$log" "$pulls"
    unset BUMP_COMMIT_PULLS_FAIL_FOR_RUN
    assert_contains "$log" "could not read the pull request behind bumporg/agentskills@" \
        "lost key, unreadable: says the review could not be read"
    assert_contains "$log" "HTTP 403" "lost key, unreadable: quotes gh's status line"
    assert_not_contains "$log" "Resource not accessible by integration\",\"status\"" \
        "lost key, unreadable: never quotes the API's error body"
    [[ -e "$bodies/bumporg_repo-lost.draft" ]] && pass "lost key, unreadable: opened as a draft" \
        || fail "lost key, unreadable: opened as a draft"

    # ── No key lost: exactly as before (the control) ─────────────────
    rm -rf "$TEST_DIR/bare-lost"
    make_lost_key_consumer "$TEST_DIR/bare-lost" repo-lost
    rm -f "$bodies/bumporg_repo-lost.draft" "$bodies/bumporg_repo-lost.body"
    log="$TEST_DIR/bump-lost-control.txt"
    BUMP_CHECKOUTS_FOR_RUN="$BUMP_CHECKOUTS_ARG" BUMP_BARE_DIR_FOR_RUN="$TEST_DIR/bare-lost" \
        run_bump "$log"
    unset BUMP_CHECKOUTS_FOR_RUN BUMP_BARE_DIR_FOR_RUN
    assert_contains "$log" "PR created: " "no key lost (control): proposed as before"
    assert_not_contains "$log" "drops skill key" "no key lost (control): no removal is reported"
    if [[ ! -e "$bodies/bumporg_repo-lost.draft" ]] \
       && ! grep -q "skill key" "$bodies/bumporg_repo-lost.body"; then
        pass "no key lost (control): not a draft, and the body says nothing about removals"
    else
        fail "no key lost (control): not a draft, and the body says nothing about removals"
    fi

    rm -rf "$TEST_DIR/bare-lost" "$pulls"
}

test_bump_sweep_lost_skill_key() {
    echo ""
    echo "=== Test: bump-consumer-locks.sh (the sweep re-checks a removal's review) ==="

    setup_lost_key_registry
    local pulls="$TEST_DIR/lost-sweep-pulls" log main_before

    # ── Unreviewed, not a draft, no checks: never merged ─────────────
    rm -rf "$TEST_DIR/bare-lost" "$TEST_DIR/lost-pr-dir"
    make_lost_key_sweep_repo repo-lost-a 301 false
    write_lost_key_pulls "$pulls" $'Retire writing-adrs.\n'
    main_before=$(git -C "$TEST_DIR/bare-lost/bumporg_repo-lost-a" rev-parse main)
    log="$TEST_DIR/sweep-lost-held.txt"
    run_lost_key_sweep "$log" "$pulls"
    assert_contains "$log" "bumporg/repo-lost-a#301: not merged, HELD — it drops 1 skill key(s) without a recorded review" \
        "sweep, lost key without review: held even though no checks ran"
    assert_not_contains "$BUMP_PR_LOG" "pr-merged 301 " "sweep, lost key without review: gh pr merge was never called"
    if [[ "$(git -C "$TEST_DIR/bare-lost/bumporg_repo-lost-a" rev-parse main)" == "$main_before" ]]; then
        pass "sweep, lost key without review: the default branch did not move"
    else
        fail "sweep, lost key without review: the default branch did not move"
    fi

    # ── Reviewed, no checks: merged, and says why ────────────────────
    rm -rf "$TEST_DIR/bare-lost" "$TEST_DIR/lost-pr-dir"
    make_lost_key_sweep_repo repo-lost-b 302 false
    write_lost_key_pulls "$pulls" $'Adversarial-review: pass https://example.com/runs/1\n'
    log="$TEST_DIR/sweep-lost-reviewed.txt"
    run_lost_key_sweep "$log" "$pulls"
    assert_contains "$log" "bumporg/repo-lost-b#302: MERGED with a merge commit — no checks ran on it — this repo reports none; it drops 1 skill key(s), each with a recorded review" \
        "sweep, lost key with review: merged, naming the review"
    assert_contains "$BUMP_PR_LOG" "pr-merged 302 --repo bumporg/repo-lost-b --merge" \
        "sweep, lost key with review: gh pr merge was called"

    # ── A held draft whose review has since landed: marked ready ─────
    rm -rf "$TEST_DIR/bare-lost" "$TEST_DIR/lost-pr-dir"
    make_lost_key_sweep_repo repo-lost-c 303 true
    write_lost_key_pulls "$pulls" $'Adversarial-review: pass https://example.com/runs/1\n'
    log="$TEST_DIR/sweep-lost-ready.txt"
    run_lost_key_sweep "$log" "$pulls"
    assert_contains "$log" "bumporg/repo-lost-c#303: marked ready" "sweep, held draft now reviewed: marked ready"
    assert_contains "$BUMP_PR_LOG" "pr-ready 303 bumporg/repo-lost-c" "sweep, held draft now reviewed: gh pr ready was called"
    assert_not_contains "$BUMP_PR_LOG" "pr-merged 303 " "sweep, held draft now reviewed: not merged in the same run"

    # ── A held draft still unreviewed: left alone ────────────────────
    rm -rf "$TEST_DIR/bare-lost" "$TEST_DIR/lost-pr-dir"
    make_lost_key_sweep_repo repo-lost-d 304 true
    write_lost_key_pulls "$pulls" $'Retire writing-adrs.\n'
    log="$TEST_DIR/sweep-lost-draft.txt"
    run_lost_key_sweep "$log" "$pulls"
    assert_contains "$log" "bumporg/repo-lost-d#304: not merged — it is a draft" "sweep, held draft unreviewed: still a draft"
    assert_not_contains "$BUMP_PR_LOG" "pr-ready 304 " "sweep, held draft unreviewed: not marked ready"

    # ── A held draft past BUMP_HOLD_ALERT_DAYS: a counted failure ─────
    # Opened 2026-11-20T00:00:00Z; "now" is 2026-11-24T00:00:00Z (4 days).
    rm -rf "$TEST_DIR/bare-lost" "$TEST_DIR/lost-pr-dir"
    make_lost_key_sweep_repo repo-lost-f 306 true 2026-11-20T00:00:00Z
    write_lost_key_pulls "$pulls" $'Retire writing-adrs.\n'
    log="$TEST_DIR/sweep-lost-old-draft.txt"
    BUMP_NOW_EPOCH=1795478400 run_lost_key_sweep "$log" "$pulls"
    assert_contains "$log" "bumporg/repo-lost-f#306: HELD for 4 days — it drops 1 skill key(s) without a recorded review" \
        "old held draft: reported as a failure naming its age"
    assert_contains "$log" "Every skill update for this consumer waits behind it" \
        "old held draft: says what the hold blocks"
    [[ $BUMP_EXIT -ne 0 ]] && pass "old held draft: the run exits non-zero" || fail "old held draft: the run exits non-zero"
    assert_not_contains "$BUMP_PR_LOG" "pr-ready 306 " "old held draft: not marked ready"
    assert_not_contains "$BUMP_PR_LOG" "pr-merged 306 " "old held draft: not merged"

    # ── Exactly BUMP_HOLD_ALERT_DAYS old (3 days): already a failure ─
    rm -rf "$TEST_DIR/bare-lost" "$TEST_DIR/lost-pr-dir"
    make_lost_key_sweep_repo repo-lost-h 308 true 2026-11-21T00:00:00Z
    write_lost_key_pulls "$pulls" $'Retire writing-adrs.\n'
    log="$TEST_DIR/sweep-lost-boundary-draft.txt"
    BUMP_NOW_EPOCH=1795478400 run_lost_key_sweep "$log" "$pulls"
    assert_contains "$log" "bumporg/repo-lost-h#308: HELD for 3 days" "held draft at the threshold: a failure"
    # ── A raised threshold keeps a 4-day hold quiet ───────────────────
    rm -rf "$TEST_DIR/bare-lost" "$TEST_DIR/lost-pr-dir"
    make_lost_key_sweep_repo repo-lost-i 309 true 2026-11-20T00:00:00Z
    write_lost_key_pulls "$pulls" $'Retire writing-adrs.\n'
    log="$TEST_DIR/sweep-lost-raised-draft.txt"
    BUMP_HOLD_ALERT_DAYS=7 BUMP_NOW_EPOCH=1795478400 run_lost_key_sweep "$log" "$pulls"
    assert_not_contains "$log" "HELD for " "raised threshold: a 4-day hold stays quiet"
    [[ $BUMP_EXIT -eq 0 ]] && pass "raised threshold: the run exits 0" || fail "raised threshold: the run exits 0 (got $BUMP_EXIT)"

    # ── The same draft one day old: still a quiet hold (#566) ────────
    rm -rf "$TEST_DIR/bare-lost" "$TEST_DIR/lost-pr-dir"
    make_lost_key_sweep_repo repo-lost-g 307 true 2026-11-23T00:00:00Z
    write_lost_key_pulls "$pulls" $'Retire writing-adrs.\n'
    log="$TEST_DIR/sweep-lost-young-draft.txt"
    BUMP_NOW_EPOCH=1795478400 run_lost_key_sweep "$log" "$pulls"
    assert_contains "$log" "bumporg/repo-lost-g#307: not merged — it is a draft" "young held draft: still a quiet draft"
    assert_not_contains "$log" "HELD for " "young held draft: no age failure"
    [[ $BUMP_EXIT -eq 0 ]] && pass "young held draft: the run exits 0" || fail "young held draft: the run exits 0 (got $BUMP_EXIT)"

    # ── A held draft that went STALE (#566): the branch differs from tonight's
    # re-pin, and tonight's is held too. Not a failure, never force-pushed,
    # reported as a hold and in the job summary; the gate itself is unchanged.
    rm -rf "$TEST_DIR/bare-lost" "$TEST_DIR/lost-pr-dir"
    make_lost_key_sweep_repo repo-lost-e 305 true
    make_lost_key_branch_stale repo-lost-e
    write_lost_key_pulls "$pulls" $'Retire writing-adrs.\n'
    log="$TEST_DIR/sweep-lost-stale-draft.txt"
    stale_before=$(git -C "$TEST_DIR/bare-lost/bumporg_repo-lost-e" rev-parse refs/heads/skills-lock-bump/update)
    GITHUB_STEP_SUMMARY="$TEST_DIR/stale-draft-summary.md" run_lost_key_sweep "$log" "$pulls"
    assert_contains "$log" "bumporg/repo-lost-e: skills-lock-bump/update already carries this bumper's HELD draft #305" \
        "stale held draft: named as a hold"
    assert_not_contains "$log" "ERROR:" "stale held draft: nothing is reported as an error"
    assert_contains "$log" " 0 failed ===" \
        "stale held draft: zero failures"
    assert_contains "$log" "=== Held: 1 bump pull request(s)" "stale held draft: counted as a hold"
    assert_contains "$TEST_DIR/stale-draft-summary.md" "HELD draft #305" "stale held draft: the job summary carries the notice"
    [[ $BUMP_EXIT -eq 0 ]] && pass "stale held draft: the run exits 0" || fail "stale held draft: the run exits 0 (got $BUMP_EXIT)"
    if [[ "$(git -C "$TEST_DIR/bare-lost/bumporg_repo-lost-e" rev-parse refs/heads/skills-lock-bump/update)" == "$stale_before" ]]; then
        pass "stale held draft: the branch was not force-pushed"
    else
        fail "stale held draft: the branch was not force-pushed"
    fi

    # ── The same stale branch under a pull request that is NOT this bumper's
    # draft keeps failing: the carve-out is that one shape and no other.
    rm -rf "$TEST_DIR/bare-lost" "$TEST_DIR/lost-pr-dir"
    make_lost_key_sweep_repo repo-lost-f 306 true
    make_lost_key_branch_stale repo-lost-f
    sed -i 's/agents-md-sync\[bot\]/someone-else/' "$TEST_DIR/lost-pr-dir/bumporg_repo-lost-f.json"
    log="$TEST_DIR/sweep-lost-stale-foreign.txt"
    run_lost_key_sweep "$log" "$pulls"
    assert_contains "$log" "ERROR: bumporg/repo-lost-f: skills-lock-bump/update already exists with different content" \
        "stale foreign draft: still a failure"
    [[ $BUMP_EXIT -ne 0 ]] && pass "stale foreign draft: the run exits non-zero" || fail "stale foreign draft: the run exits non-zero"

    # ── A STALE held draft whose review has since landed (#880): marked
    # ready in this run, so the branch it occupies is not yet a failure.
    rm -rf "$TEST_DIR/bare-lost" "$TEST_DIR/lost-pr-dir"
    make_lost_key_sweep_repo repo-lost-j 310 true
    make_lost_key_branch_stale repo-lost-j generated_from_older_state
    write_lost_key_pulls "$pulls" $'Adversarial-review: pass https://example.com/runs/1\n'
    log="$TEST_DIR/sweep-lost-stale-ready.txt"
    stale_before=$(git -C "$TEST_DIR/bare-lost/bumporg_repo-lost-j" rev-parse refs/heads/skills-lock-bump/update)
    run_lost_key_sweep "$log" "$pulls"
    assert_contains "$log" "bumporg/repo-lost-j#310: marked ready" "stale readied draft: marked ready"
    assert_contains "$log" "holds the draft this run just marked ready" "stale readied draft: says why it waits"
    assert_not_contains "$log" "ERROR:" "stale readied draft: nothing is reported as an error"
    [[ $BUMP_EXIT -eq 0 ]] && pass "stale readied draft: the run exits 0" || fail "stale readied draft: the run exits 0 (got $BUMP_EXIT)"
    if [[ "$(git -C "$TEST_DIR/bare-lost/bumporg_repo-lost-j" rev-parse refs/heads/skills-lock-bump/update)" == "$stale_before" ]]; then
        pass "stale readied draft: the branch was not force-pushed"
    else
        fail "stale readied draft: the branch was not force-pushed"
    fi

    rm -rf "$TEST_DIR/bare-lost" "$TEST_DIR/lost-pr-dir" "$pulls"
}

# ── Test 8h1: a lock with NO digests is not a lock with BAD digests ───────
#
# The distinction this asserts is the difference between reporting a repo and
# REWRITING it, and it is carried entirely by which prefix --check-format
# prints. `FAILED:` is this script's licence to re-pin a consumer's lock;
# everything else routes to report-and-count. An empty `skills` map is not an
# answer about digest shape at all — there are no digests — so the generator
# says ERROR:, and this run must leave the lock alone.
#
# Why it needs its own test rather than riding on 8h2: the two conditions are
# one `if` apart in the generator and both exit 1, so a generator that
# collapsed them would look identical from the exit code. Reading it as
# "malformed" is not merely imprecise — it re-pins, --repin over a registry
# whose bundles vanished writes the same empty map straight back, the shrink
# guard refuses to propose it, and tomorrow night does it again. A loop with
# no exit, every step of which reports as progress.
#
# It is also the one place the stub generator's FIDELITY to the real one is
# checked. Nothing else in this repo reads --check-format's ERROR: branch, so
# without this the stub could drift back to FAILED: — as it did once — and the
# whole suite would stay green while the fleet script it exists to test took
# the opposite branch in production.
test_bump_format_gate_empty_skills() {
    echo ""
    echo "=== Test: bump-consumer-locks.sh (a lock that lists no skills at all) ==="

    local root="$TEST_DIR/bare-empty-skills"
    local work="$TEST_DIR/work/bumporg-repo-empty-skills"
    local bare="$root/bumporg_repo-empty-skills"
    rm -rf "$root" "$work"
    mkdir -p "$bare" "$work"
    git init --bare --initial-branch=main "$bare" >/dev/null 2>&1
    git init --initial-branch=main "$work" >/dev/null 2>&1
    cd "$work"
    git config commit.gpgsign false
    git remote add origin "$bare"
    echo "# repo-empty-skills" > README.md
    # BUMP_REF_CONTENT so --check-current answers OK at exit 0 and the format
    # gate is what decides this run, exactly as in 8h2.
    seed_bump_lock skills.lock "bumporg/agentskills" "$BUMP_REF_CONTENT"
    python3 -c '
import json, sys
path = sys.argv[1]
with open(path, encoding="utf-8") as handle:
    doc = json.load(handle)
if not doc.get("skills"):
    sys.exit("fixture: %s already lists no skills, so emptying it proves nothing" % path)
doc["skills"] = {}
with open(path, "w", encoding="utf-8") as handle:
    handle.write(json.dumps(doc, indent=2, ensure_ascii=False) + "\n")
' skills.lock
    git add -A
    git commit -m "init" >/dev/null 2>&1
    git push origin HEAD:main >/dev/null 2>&1
    cd "$REPO_ROOT"

    BUMP_BARE_DIR_FOR_RUN="$root" run_bump "$TEST_DIR/bump-empty-skills.txt"
    unset BUMP_BARE_DIR_FOR_RUN

    assert_contains "$TEST_DIR/bump-empty-skills.txt" \
        "could not decide whether skills.lock's digests are well-formed" \
        "empty skills: routed to report-and-count, not to the rewrite path"
    assert_contains "$TEST_DIR/bump-empty-skills.txt" "lists no skills at all" \
        "empty skills: the log quotes what the generator actually said"
    assert_contains "$TEST_DIR/bump-empty-skills.txt" "1 failed" \
        "empty skills: counted, so the scheduled run goes red"
    assert_contains "$TEST_DIR/bump-empty-skills.txt" "0 proposed" \
        "empty skills: nothing is proposed on an answer nobody got"
    if [[ $BUMP_EXIT -ne 0 ]]; then
        pass "empty skills: the run exits non-zero"
    else
        fail "empty skills: the run exits non-zero (got 0)"
    fi
    # The load-bearing one. A re-pin here would write the same empty map back
    # and be refused downstream, so the only evidence that it never STARTED is
    # that no branch exists to have pushed it to.
    if [[ -z "$(git -C "$bare" rev-parse --verify -q refs/heads/skills-lock-bump/update 2>/dev/null || true)" ]]; then
        pass "empty skills: the consumer's lock is left untouched"
    else
        fail "empty skills: the consumer's lock is left untouched"
    fi

    rm -rf "$root" "$work"
}

# ── Test 8h2: a lock of the right CONTENT but the wrong digest SHAPE ──────
#
# The gate this asserts exists because the old one could not fail. A lock that
# stores bare 64-hex where the canonical shape is `sha256:<hex>` is wrong, and
# `--check-current` — the only question this script used to ask — cannot see
# it: it digests the pinned tree and the working tree afresh and never reads
# the stored values at all (the generator labels at the DOCUMENT boundary
# expressly so that comparison keeps working on bare hex). Eight real consumer
# locks sat malformed on 94cdcc81 for exactly as long as the `adam` bundle
# stood still, with this script logging "no re-pin needed" at them nightly.
#
# So the fixtures are a MATCHED PAIR pinned at the same content-current ref,
# differing in nothing but digest shape. That pairing is the point: a test that
# only proved the malformed lock gets re-pinned would pass just as well if the
# gate had degenerated into "re-pin everything", which is the anti-churn
# property this repo's whole design is built to protect (ADR 0005). One must be
# proposed and the other must be left alone, in the same run.
#
# Its own bare dir and its own consumers, so the shared fixture set — and the
# exact "2 proposed" count another test asserts on it — never sees these.
test_bump_digest_format_gate() {
    echo ""
    echo "=== Test: bump-consumer-locks.sh (a lock whose digests are the wrong shape) ==="

    local root="$TEST_DIR/bare-format"
    rm -rf "$root" "$TEST_DIR/work/bumporg-repo-bare-digests" \
           "$TEST_DIR/work/bumporg-repo-labelled"

    local name bare work
    for name in repo-bare-digests repo-labelled; do
        bare="$root/bumporg_$name"
        work="$TEST_DIR/work/bumporg-$name"
        mkdir -p "$bare" "$work"
        git init --bare --initial-branch=main "$bare" >/dev/null 2>&1
        git init --initial-branch=main "$work" >/dev/null 2>&1
        cd "$work"
        git config commit.gpgsign false
        git remote add origin "$bare"
        echo "# $name" > README.md
        # BUMP_REF_CONTENT is the ref whose bundle content equals the
        # registry's working tree, so --check-current answers OK at exit 0 for
        # both of these. Whatever happens next is the shape gate's doing and
        # nothing else's.
        seed_bump_lock skills.lock "bumporg/agentskills" "$BUMP_REF_CONTENT"
        [[ "$name" == "repo-bare-digests" ]] && strip_digest_labels skills.lock
        git add -A
        git commit -m "init" >/dev/null 2>&1
        git push origin HEAD:main >/dev/null 2>&1
        cd "$REPO_ROOT"
    done

    # The fixture is only meaningful if seeding really produced the two shapes
    # asked for. Asserted rather than assumed: seed_bump_lock fills the lock by
    # calling the stub's --repin, so a stub that stopped labelling would make
    # BOTH fixtures bare, and every assertion below would still "pass" while
    # testing one case twice.
    local bare_lock labelled_lock
    bare_lock=$(git -C "$root/bumporg_repo-bare-digests" show main:skills.lock)
    labelled_lock=$(git -C "$root/bumporg_repo-labelled" show main:skills.lock)
    if grep -qF '"adam/finding-unknowns": "sha256:' <<< "$labelled_lock" \
       && ! grep -qF '"adam/finding-unknowns": "sha256:' <<< "$bare_lock"; then
        pass "format gate: the fixtures really are one labelled lock and one bare one"
    else
        fail "format gate: the fixtures really are one labelled lock and one bare one"
    fi

    BUMP_BARE_DIR_FOR_RUN="$root" run_bump "$TEST_DIR/bump-format.txt"
    unset BUMP_BARE_DIR_FOR_RUN

    # ── The malformed lock is repaired ────────────────────────────────────
    assert_contains "$TEST_DIR/bump-format.txt" \
        "stored digests are not sha256:<64 hex> — re-pin needed to relabel them" \
        "format gate: the malformed lock is re-pinned, and the log says the shape is why"
    assert_contains "$TEST_DIR/bump-format.txt" "1 proposed" \
        "format gate: exactly one of the two consumers is proposed"

    # ── ...and the reason is legible, not the bundle-moved boilerplate ────
    local body="$BUMP_PR_BODY_DIR/bumporg_repo-bare-digests.body"
    assert_contains "$body" "The bundle content at the pinned ref is UNCHANGED" \
        "format gate: the PR body says plainly that nothing diverged"
    assert_contains "$body" '`--check-format`' \
        "format gate: the PR body names the flag whose verdict it quotes"
    # The old body claimed divergence unconditionally. On this PR that sentence
    # would contradict the diff it introduces, in which not one digest's hex
    # differs — so its absence is the assertion, not a nicety.
    assert_not_contains "$body" "no longer matches the registry's tree" \
        "format gate: the PR body does not claim the bundle diverged"
    # The HEADER, not just the paragraph. The first cut of this gate branched
    # the paragraph and left `**What moved:** <registry> — <old> → <new>`
    # unconditional six lines above it, so the PR announced a bundle move
    # directly over a paragraph denying one — the self-contradicting-in-its-own
    # -diff shape this whole change set exists to stop. Both halves are
    # asserted because either alone is satisfiable by deleting the header
    # outright, which is why test_bump_consumer_locks asserts the content-side
    # header is still there.
    assert_not_contains "$body" "**What moved:**" \
        "format gate: a format re-pin is not headed by a bundle move"
    assert_contains "$body" "pin stays at \`${BUMP_REF_CONTENT:0:7}\`" \
        "format gate: the header says the pin does not move, and names where it stays"

    # ── The repair actually lands in the pushed lock ──────────────────────
    # The gate is worth nothing if it proposes a re-pin that does not fix the
    # thing it fired on, so the pushed bytes are read back rather than trusted.
    local pushed
    pushed=$(git -C "$root/bumporg_repo-bare-digests" \
        show "refs/heads/skills-lock-bump/update:skills.lock" 2>/dev/null || true)
    if [[ -n "$pushed" ]] && ! grep -qE '"adam/[a-z-]+": "[0-9a-f]{64}"' <<< "$pushed" \
       && grep -qF '"adam/finding-unknowns": "sha256:' <<< "$pushed"; then
        pass "format gate: the pushed lock has every digest relabelled, none left bare"
    else
        fail "format gate: the pushed lock has every digest relabelled, none left bare"
    fi

    # ── A SHAPE repair is not a CONTENT advance ──────────────────────────
    #
    # `--repin` does not inherit `ref` — advancing the pin IS the operation —
    # so an invocation without `--ref` re-pins onto whatever commit the
    # registry checkout is sitting on. Correct for a content re-pin, which is
    # what test_bump_consumer_locks asserts still happens; wrong here, where
    # `--check-current` has already answered OK and the only complaint is
    # about the digests STORED in the file.
    #
    # This is not hypothetical and it is not small. Eight real consumer locks
    # sat bare on 94cdcc81 at once; they were healed BY HAND, every pin
    # preserved. Had the nightly bumper reached them first, one sweep would
    # have moved all eight pins — a fleet-wide content advance wearing a shape
    # repair's PR body, whose every digest line proves nothing diverged.
    #
    # These artifacts are written to files rather than held in `$( )` for one
    # reason: `assert_not_contains` PASSES on a file that does not exist
    # (`grep -qF` simply finds nothing in nothing), so the emptiness check
    # below is what stops the whole block from going green on a run that
    # pushed no branch at all.
    local before_lock="$TEST_DIR/format-before.lock"
    local after_lock="$TEST_DIR/format-after.lock"
    printf '%s\n' "$bare_lock" > "$before_lock"
    printf '%s\n' "$pushed" > "$after_lock"
    local title="$BUMP_PR_BODY_DIR/bumporg_repo-bare-digests.title"
    if [[ -s "$after_lock" && -s "$body" && -s "$title" && -n "$pushed" ]]; then
        pass "format gate: there is a pushed lock, a body and a title to assert on at all"
    else
        fail "format gate: there is a pushed lock, a body and a title to assert on at all"
    fi

    # The pin, read as a field rather than grepped: `ref` and `generated_from`
    # must BOTH still name the commit the lock arrived pinned to. Read with
    # `|| true` so an absent lock reaches the assertion as an empty string and
    # FAILS there, instead of aborting the suite from a command substitution.
    local pushed_ref pushed_generated_from
    pushed_ref=$(lock_field_of "$after_lock" ref 2>/dev/null) || pushed_ref=""
    pushed_generated_from=$(lock_field_of "$after_lock" generated_from 2>/dev/null) \
        || pushed_generated_from=""
    if [[ "$pushed_ref" == "$BUMP_REF_CONTENT" \
       && "$pushed_generated_from" == "$BUMP_REF_CONTENT" ]]; then
        pass "format gate: the re-pin holds the pin at the commit the lock already named"
    else
        fail "format gate: the re-pin holds the pin — got '${pushed_ref:-<no lock>}'"
    fi
    # The negative half, and the one that would notice a pin moved to a commit
    # nobody named: the registry's HEAD is two commits ahead of this lock's
    # ref, so it can appear here only by having been resolved.
    assert_not_contains "$after_lock" "$BUMP_REF_HEAD" \
        "format gate: the registry checkout's HEAD is nowhere in the repaired lock"

    # A pure RELABEL: same names, same hex, the label added. Distinct from the
    # pin assertions above because it is what makes "every digest here is
    # re-derived from the newly pinned commit" true of a diff a reviewer can
    # check by eye — and it fails loudly rather than vacuously if either side
    # lists nothing, which is the shape a comparison of two empty maps takes.
    if python3 -c '
import json, sys
locks = []
for path in sys.argv[1:3]:
    try:
        locks.append(json.load(open(path, encoding="utf-8")))
    except (OSError, ValueError) as exc:
        sys.exit("relabel: %s is not a readable lock (%s) — there is nothing to "
                 "compare, which is not the same as nothing being wrong" % (path, exc))
before, after = locks
was, now = before.get("skills") or {}, after.get("skills") or {}
if not was or not now:
    sys.exit("relabel: %d digests before and %d after — an empty comparison is not a "
             "clean one" % (len(was), len(now)))
if set(was) != set(now):
    sys.exit("relabel: the skill names changed: %s" % sorted(set(was) ^ set(now)))
wrong = [name for name in sorted(was) if now[name] != "sha256:" + was[name]]
if wrong:
    sys.exit("relabel: %d of %d digests are not the same hex relabelled: %s"
             % (len(wrong), len(was), wrong[:3]))
' "$before_lock" "$after_lock" 2>"$TEST_DIR/format-relabel.err"; then
        pass "format gate: every digest is the same hex it was, wearing its label"
    else
        fail "format gate: every digest is the same hex it was — \
$(cat "$TEST_DIR/format-relabel.err")"
    fi

    # ── The PR cannot contradict its own diff ────────────────────────────
    # The body QUOTES `--check-format`'s verdict verbatim, remediation line
    # included, and then tells the reviewer that line is the command that ran.
    # With the pin held that is true; without `--ref` the quoted command names
    # the old pin above a diff that moved it — a body that cannot reproduce
    # itself, which is how this defect was found.
    # A RELATION, not a constant: the ref the body's quoted command names has to
    # be the ref the pushed lock actually carries. Asserting the constant
    # `$BUMP_REF_CONTENT` here would pass unchanged while the diff moved the
    # pin out from under it, which is precisely the contradiction being
    # guarded — the quoted verdict is `--check-format`'s and always names the
    # lock's OWN pin, whatever the re-pin then did.
    local quoted_ref
    quoted_ref=$(sed -n 's/.*--repin --ref \([0-9a-f]\{40\}\).*/\1/p' "$body" 2>/dev/null \
        | head -1) || quoted_ref=""
    if [[ -n "$quoted_ref" && "$quoted_ref" == "$pushed_ref" ]]; then
        pass "format gate: the quoted remediation names the ref this PR actually pinned"
    else
        fail "format gate: the quoted remediation names the ref this PR actually pinned \
— body says '${quoted_ref:-<none>}', lock says '$pushed_ref'"
    fi
    assert_contains "$body" "the command this PR ran" \
        "format gate: the body claims that command, so the assertion above has a subject"
    # The two sentences in the body's SHARED tail that a held pin makes false.
    # Both are asserted from both sides — the content-side controls sit in
    # test_bump_consumer_locks — because either alone is satisfiable by
    # deleting the sentence outright from both branches.
    assert_not_contains "$body" "re-derived from the newly pinned commit" \
        "format gate: nothing claims a NEWLY pinned commit — the pin is the one it had"
    assert_contains "$body" "re-derived from the commit this lock already pinned" \
        "format gate: the body says which commit the digests came from instead"
    assert_not_contains "$body" "re-resolves only \`ref\`" \
        "format gate: the body does not claim ref was re-resolved when it was pinned"
    assert_contains "$body" "so even \`ref\` is unchanged" \
        "format gate: the body says ref was held, and why"

    # The commit message is the same artifact one layer in, and it carried the
    # same unconditional bundle-moved sentence the header used to.
    local msg="$TEST_DIR/format-commit-msg.txt"
    git -C "$root/bumporg_repo-bare-digests" log -1 --format=%B \
        refs/heads/skills-lock-bump/update > "$msg" 2>/dev/null || : > "$msg"
    assert_not_contains "$msg" "has moved since" \
        "format gate: the commit message does not claim the bundle moved"
    assert_contains "$msg" "has NOT moved" \
        "format gate: the commit message says plainly what did not happen"

    # The TITLE. A PR list shows nothing else, so "re-pin onto <registry>@<sha>"
    # over a diff whose ref line is unchanged sends a reviewer looking for a
    # move that is not there.
    assert_contains "$title" "pin unchanged" \
        "format gate: the title says the pin did not move"
    assert_not_contains "$title" "re-pin skills.lock onto" \
        "format gate: the title does not announce a re-pin onto a commit"

    # ── ANTI-CHURN. The well-formed twin is left completely alone ─────────
    assert_contains "$TEST_DIR/bump-format.txt" \
        "bundle content unchanged since ${BUMP_REF_CONTENT:0:7} — no re-pin needed." \
        "format gate: a well-formed lock with unchanged content is still skipped"
    if [[ -z "$(git -C "$root/bumporg_repo-labelled" rev-parse --verify -q \
                refs/heads/skills-lock-bump/update 2>/dev/null || true)" ]]; then
        pass "format gate: nothing is pushed to the well-formed consumer"
    else
        fail "format gate: nothing is pushed to the well-formed consumer"
    fi

    rm -rf "$root" "$TEST_DIR/work/bumporg-repo-bare-digests" \
           "$TEST_DIR/work/bumporg-repo-labelled"
}

# ── Test 8h3: a generator too old to answer the shape question ────────────
#
# The flag is newer than the rest of this script's requirements and the
# generator comes from whatever checkout BUMP_GENERATOR points at, so a run can
# meet one that lacks it. Unlike --repin it is not load-bearing: without it the
# gate asks one question instead of two, which is exactly what the script did
# before. So the required behaviour is DEGRADE — never a hard exit (that would
# ground the fleet over a flag that only ever adds a case) and never silence
# (the caller is a nightly scheduled run, where an unannounced downgrade is
# indistinguishable from the gate working).
test_bump_generator_without_check_format() {
    echo ""
    echo "=== Test: bump-consumer-locks.sh (a generator with no shape flag) ==="

    local root="$TEST_DIR/bare-noformat"
    local work="$TEST_DIR/work/bumporg-repo-bare-old-gen"
    rm -rf "$root" "$work"
    mkdir -p "$root/bumporg_repo-bare-old-gen" "$work"
    git init --bare --initial-branch=main "$root/bumporg_repo-bare-old-gen" >/dev/null 2>&1
    git init --initial-branch=main "$work" >/dev/null 2>&1
    cd "$work"
    git config commit.gpgsign false
    git remote add origin "$root/bumporg_repo-bare-old-gen"
    echo "# repo-bare-old-gen" > README.md
    seed_bump_lock skills.lock "bumporg/agentskills" "$BUMP_REF_CONTENT"
    strip_digest_labels skills.lock
    git add -A
    git commit -m "init" >/dev/null 2>&1
    git push origin HEAD:main >/dev/null 2>&1
    cd "$REPO_ROOT"

    # Carries --repin (so the load-bearing probe passes and the run proceeds)
    # and --check-current (exit 0 — this fixture's content genuinely has not
    # moved), and nothing else. The absence of --check-format from --help is
    # the whole fixture.
    local gen="$TEST_DIR/generator-no-check-format.py"
    cat > "$gen" <<'NOFORMAT'
#!/usr/bin/env python3
"""A generator from before the shape flag existed: current/re-pin only."""
import argparse
import sys

parser = argparse.ArgumentParser()
parser.add_argument("--check-current", action="store_true")
parser.add_argument("--repin", action="store_true")
parser.add_argument("--repo")
parser.add_argument("--ref")
parser.add_argument("--source-repo", action="append", default=[])
parser.add_argument("-o", "--output", required=True)
parser.parse_args()
sys.exit(0)
NOFORMAT

    BUMP_BARE_DIR_FOR_RUN="$root" BUMP_GENERATOR_FOR_RUN="$gen" \
        run_bump "$TEST_DIR/bump-noformat.txt"
    unset BUMP_BARE_DIR_FOR_RUN BUMP_GENERATOR_FOR_RUN

    assert_contains "$TEST_DIR/bump-noformat.txt" "has no --check-format" \
        "old generator: the missing flag is announced, by name"
    assert_scoped_probe_warnings "$TEST_DIR/bump-noformat.txt" 2 \
        "old generator: both soft federated probes degraded, one warning each"
    if [[ $BUMP_EXIT -eq 0 ]]; then
        pass "old generator: degrades instead of failing the run"
    else
        fail "old generator: degrades instead of failing the run (exit $BUMP_EXIT)"
    fi
    # Degrading means behaving as this script did before the gate existed —
    # which for a content-current lock is to skip it. A run that instead
    # re-pinned on a question it could not ask would be the worse failure.
    assert_contains "$TEST_DIR/bump-noformat.txt" \
        "bundle content unchanged since ${BUMP_REF_CONTENT:0:7} — no re-pin needed." \
        "old generator: falls back to the bundle-moved question alone"
    assert_contains "$TEST_DIR/bump-noformat.txt" "0 proposed" \
        "old generator: proposes nothing it could not justify"

    rm -rf "$root" "$work"
}

# ── Test 8h3b: a generator too old to scope, or to advance a source ───────
#
# The two federated flags arrive in the registry's own pull request, and this
# script's generator comes from a checkout of that registry's DEFAULT BRANCH.
# So there is a window — however short — in which the nightly meets a
# generator that has neither. A hard probe would ground every run in that
# window over the ordering of two green PRs, which is why both probes are soft
# and why this test exists: the required behaviour is DEGRADE to exactly what
# this script did before (report the federated half, act on nothing), say so
# where a scheduled run's reader will actually see it, and leave the lock
# alone.
#
# Run against a copy of the real fixture stub with the two flags STRIPPED,
# rather than a hand-written toy, so the degraded run still answers the
# primary and shape questions truthfully and the only difference is the two
# missing flags. The strip is verified line by line and aborts if the stub
# moved out from under it — a strip that silently did nothing would leave the
# flags present and this whole test asserting the ordinary path.
test_bump_generator_without_scoped_flags() {
    echo ""
    echo "=== Test: bump-consumer-locks.sh (a generator with no federated flags) ==="

    local gen="$TEST_DIR/generator-no-scoped-flags.py"
    write_stub_generator "$gen"
    python3 "$TEST_DIR/strip-scoped-flags.py" "$gen" || {
        fail "no scoped flags: could not strip the stub's federated flags"
        return
    }
    # Proof the strip did what its name says, before anything is asserted
    # about the run: the flags must be gone from --help AND rejected if passed.
    if python3 "$gen" --help 2>&1 | grep -q -- '--only'; then
        fail "no scoped flags: --only is still advertised by the stripped stub"
    else
        pass "no scoped flags: the stripped stub no longer advertises --only"
    fi
    if python3 "$gen" --help 2>&1 | grep -q -- '--repin-source'; then
        fail "no scoped flags: --repin-source is still advertised by the stripped stub"
    else
        pass "no scoped flags: the stripped stub no longer advertises --repin-source"
    fi

    local before_lock="$TEST_DIR/fedcur-before-degraded.lock"
    bump_lock_at repo-fed-current main > "$before_lock"

    BUMP_GENERATOR_FOR_RUN="$gen" run_bump "$TEST_DIR/bump-noscoped.txt" --dry-run
    unset BUMP_GENERATOR_FOR_RUN
    local log="$TEST_DIR/bump-noscoped.txt"

    assert_contains "$log" "has no '--check-current --only <REGISTRY>'" \
        "no scoped flags: the missing gate primitive is announced, by name"
    assert_contains "$log" "has no '--repin --repin-source <REGISTRY>@'" \
        "no scoped flags: the missing remedy is announced too"
    assert_contains "$log" "::warning::" \
        "no scoped flags: announced as an annotation, which survives to a scheduled run's summary"
    # Exit 2 is what this script uses for "the run is refused before any repo
    # is touched", which is what a HARD probe would have produced. Anything
    # else means the run went ahead — this fleet fixture always ends 1 because
    # repo-error cannot be assessed, and that failure is not this one.
    if [[ $BUMP_EXIT -ne 2 ]]; then
        pass "no scoped flags: degrades instead of grounding the run"
    else
        fail "no scoped flags: degrades instead of grounding the run (exit 2 — the run was refused)"
    fi
    assert_contains "$log" "=== bumporg/repo-stale ===" \
        "no scoped flags: every consumer is still assessed"
    # Degrading means behaving as this script did before: the moved federated
    # half is reported and nothing is re-pinned for it. repo-fed-current's
    # primary is content-current, so with no scoped question there is no
    # reason left to propose anything for it at all.
    # The `::warning::` prefix is asserted as part of the SAME needle, not on
    # its own line: `log()` writes to stdout, and a green nightly's stdout is
    # read by nobody. Split the two and the escalation from log() to an
    # annotation passes on the probe's warnings alone, while this line quietly
    # goes back to being invisible.
    assert_prose_contains "$log" "::warning::bumporg/repo-fed-current: a FEDERATED source has moved on since the ref this lock pins for it, and this run did not ask which one or advance it — this generator has no $(scoped_flag_pair) pair" \
        "no scoped flags: the moved federated half is reported as an annotation, not acted on"
    assert_not_contains "$log" "federated sources whose pins this re-pin advances" \
        "no scoped flags: no federated pin is advanced on a question this generator could not answer"
    local after_lock="$TEST_DIR/fedcur-after-degraded.lock"
    bump_lock_at repo-fed-current main > "$after_lock"
    if cmp -s "$before_lock" "$after_lock"; then
        pass "no scoped flags: the consumer's lock is byte-identical"
    else
        fail "no scoped flags: the consumer's lock is byte-identical"
    fi
}

# ── Test 8h2b: a re-pin that is BOTH a shape repair and a source advance ──
#
# TWO REASONS AT ONCE, and the combination had no fixture. `repin_reason` is
# `format` here — a malformed digest is malformed whatever else is true — while
# `fed_drifted_regs` is non-empty, and every artifact used to branch on the
# reason ALONE. The result was a PR titled "(pin unchanged)" and bodied "the
# digest SHAPE ... and nothing else / every digest below is the same hex it
# was" over a diff that advanced a source ref and changed one of that source's
# digests, above a body line marking that source **advanced**. Worse, it told
# the reviewer that the quoted `--check-format` remediation was "the command
# this PR ran ... so you can reproduce this diff from it", while that line
# carries no `--repin-source` and reproduces no such thing.
#
# Reachable now, not hypothetically: the fleet has eight bare-hex consumer
# locks and two federated ones, and these PRs merge themselves on the sweep.
test_bump_format_and_federated() {
    echo ""
    echo "=== Test: bump-consumer-locks.sh (a shape repair that also advances a source) ==="

    local root="$TEST_DIR/bare-fmtfed"
    local work="$TEST_DIR/work/bumporg-repo-fmtfed"
    rm -rf "$root" "$work"
    mkdir -p "$root/bumporg_repo-fmtfed" "$work"
    git init --bare --initial-branch=main "$root/bumporg_repo-fmtfed" >/dev/null 2>&1
    git init --initial-branch=main "$work" >/dev/null 2>&1
    cd "$work"
    git config commit.gpgsign false
    git remote add origin "$root/bumporg_repo-fmtfed"
    echo "# repo-fmtfed" > README.md
    # Primary content-CURRENT and bare (so the shape gate is what fires for it)
    # with a federated source that HAS moved (so the other axis fires too).
    seed_bump_lock skills.lock "bumporg/agentskills" "$BUMP_REF_CONTENT" "$BUMP_SRC_REF"
    strip_digest_labels skills.lock
    git add -A
    git commit -m "init" >/dev/null 2>&1
    git push origin HEAD:main >/dev/null 2>&1
    cd "$REPO_ROOT"

    BUMP_BARE_DIR_FOR_RUN="$root" run_bump "$TEST_DIR/bump-fmtfed.txt"
    unset BUMP_BARE_DIR_FOR_RUN
    local body="$BUMP_PR_BODY_DIR/bumporg_repo-fmtfed.body"
    local title="$BUMP_PR_BODY_DIR/bumporg_repo-fmtfed.title"
    local after="$TEST_DIR/fmtfed-after.lock"
    git -C "$root/bumporg_repo-fmtfed" show \
        "refs/heads/skills-lock-bump/update:skills.lock" > "$after" 2>/dev/null || : > "$after"
    if [[ -s "$body" && -s "$title" && -s "$after" ]]; then
        pass "format+federated: there is a PR, a title and a pushed lock to assert on"
    else
        fail "format+federated: there is a PR, a title and a pushed lock to assert on"
        rm -rf "$root" "$work"
        return
    fi

    # ── The diff. Both halves really do move, so the claims below have a
    #    subject: the primary's pin held, the source's pin advanced.
    if [[ "$(lock_field_of "$after" ref)" == "$BUMP_REF_CONTENT" \
       && "$(lock_source_ref_of "$after" bumporg/cms-platform)" == "$BUMP_SRC_HEAD" ]]; then
        pass "format+federated: the primary pin is held and the source pin advanced"
    else
        fail "format+federated: the primary pin is held and the source pin advanced — ref $(lock_field_of "$after" ref), source $(lock_source_ref_of "$after" bumporg/cms-platform)"
    fi

    # ── The TITLE, which is all a PR list shows.
    assert_prose_contains "$title" "advance its federated pin for bumporg/cms-platform" \
        "format+federated: the title names the pin that moved"
    assert_prose_omits "$title" "hex> (pin unchanged)" \
        "format+federated: the title does not read as shape-only"
    assert_prose_contains "$title" "(primary pin unchanged)" \
        "format+federated: and still says which pin did NOT move"

    # ── The HEADER and the two sentences that were false.
    assert_prose_contains "$body" "and the federated pins listed below." \
        "format+federated: the header names both halves"
    assert_prose_omits "$body" "the digest SHAPE stored in \`skills.lock\`, and nothing else." \
        "format+federated: the header does not claim nothing else changed"
    assert_prose_omits "$body" "and every digest below is the same hex it was, wearing its label." \
        "format+federated: nothing claims every digest is a relabel"

    # ── The reproducibility claim, which is the one with a checkable subject.
    assert_prose_omits "$body" "**That remediation line is the command this PR ran**, \`--ref\` included, so you can reproduce this diff from it." \
        "format+federated: no claim that the quoted line reproduces this diff"
    assert_prose_contains "$body" "**That remediation line is the SHAPE half of the command this PR ran**, \`--ref\` included." \
        "format+federated: the body says which half that line is"
    assert_prose_contains "$body" "--repin-source 'bumporg/cms-platform@'" \
        "format+federated: and names the --repin-source this run appended"
    # BOTH additions. The generator looks for a source's clone beside --repo
    # at the sibling ../<repo-name>, and --source-repo is what overrides that
    # lookup — so a reconstructed command carrying only the flags above can
    # stop at "no checkout at <path>" before it writes. The needle carries the
    # PLACEHOLDER, not this machine's path — the `$TEST_DIR` assertion further
    # down forbids a real one from reaching a PR body at all.
    assert_prose_contains "$body" "--source-repo 'bumporg/cms-platform=<a clone of it>'" \
        "format+federated: and the --source-repo that points it at each source's clone"

    # ── The evidence for the **advanced** label, which used to be absent on
    #    this path: the scoped verdict is quoted, so the label is checkable.
    assert_contains "$body" "cms-platform/deploy-site" \
        "format+federated: the scoped verdict for the advanced source is quoted"
    assert_contains "$body" "**advanced**" \
        "format+federated: and the source is listed as advanced"
    assert_not_contains "$body" "$TEST_DIR" \
        "format+federated: no path from the machine that ran the bump"

    # ── Where the digests came from. Two repositories, so no single commit
    #    is the answer.
    assert_prose_omits "$body" "**Every digest here is re-derived from the commit this lock already pinned**" \
        "format+federated: nothing claims one commit for digests from two repositories"
    assert_prose_contains "$body" "and each from the pin of the half it belongs to" \
        "format+federated: the body says each half's digests came from its own pin"

    # ── The commit message, the same artifact one layer in.
    local msg="$TEST_DIR/fmtfed-commit-msg.txt"
    git -C "$root/bumporg_repo-fmtfed" log -1 --format=%B \
        refs/heads/skills-lock-bump/update > "$msg" 2>/dev/null || : > "$msg"
    assert_prose_contains "$msg" "and advance its federated pin for bumporg/cms-platform" \
        "format+federated: the commit subject names the pin that moved"
    assert_prose_contains "$msg" "A FEDERATED source moved too: bumporg/cms-platform." \
        "format+federated: the commit body says so too"
    assert_prose_omits "$msg" "so the pin does not move and" \
        "format+federated: the commit body does not claim no pin moved"

    rm -rf "$root" "$work"
}

# ── Test 8h3c: a lock that federates one registry twice ───────────────────
#
# Two things at once, and the second is a policy this run PINS rather than
# discovers. `source_registries` is keyed on the registry NAME everywhere
# downstream — one scoped question, one `--repin-source <name>@`, one line in
# the PR body — so leaving duplicates in it makes the gate ask the same
# question twice and build the same flag twice. The generator then refuses the
# bumper's own duplicated flag ("names <reg> twice; one pin per source") and
# its accurate diagnosis of the LOCK never reaches the log.
#
# THE POLICY: with the flag built once, the generator refuses it because one
# spec names two entries and advancing "it" has two answers. This script does
# not then drop that source and re-pin the rest. Half-re-pinning a federated
# lock is the damage ADR 0001 named, and which of two entries a spec meant is
# an adjudication a retry cannot make — so the failure is counted, the lock is
# left alone, and the night goes red with the reason a human can act on. That
# is the same policy already written for a cross-registry basename collision
# and for the shrink guard.
test_bump_twice_federated_lock() {
    echo ""
    echo "=== Test: bump-consumer-locks.sh (a lock federating one registry twice) ==="

    local root="$TEST_DIR/bare-twicefed"
    local work="$TEST_DIR/work/bumporg-repo-twicefed"
    rm -rf "$root" "$work"
    mkdir -p "$root/bumporg_repo-twicefed" "$work"
    git init --bare --initial-branch=main "$root/bumporg_repo-twicefed" >/dev/null 2>&1
    git init --initial-branch=main "$work" >/dev/null 2>&1
    cd "$work"
    git config commit.gpgsign false
    git remote add origin "$root/bumporg_repo-twicefed"
    echo "# repo-twicefed" > README.md
    # Primary content-current, so the ONLY thing that can force a re-pin here
    # is the federated half — and the federated half is the ambiguous one.
    #
    # Seeded with ONE source and generated like every other fixture lock, then
    # the duplicate entry is appended afterwards: the stand-in now refuses to
    # --repin a twice-federated lock at all, which is the behaviour under test,
    # so the fixture cannot be filled in that shape. The second entry names a
    # bundle no registry carries, so it contributes no digests and the
    # generated `skills` map stays true of the file.
    seed_bump_lock skills.lock "bumporg/agentskills" "$BUMP_REF_CONTENT" "$BUMP_SRC_REF"
    python3 -c '
import json, sys
path = sys.argv[1]
with open(path, encoding="utf-8") as handle:
    doc = json.load(handle)
first = doc["sources"][0]
doc["sources"].append({**first, "bundles": ["other"]})
with open(path, "w", encoding="utf-8") as handle:
    handle.write(json.dumps(doc, indent=2, ensure_ascii=False) + "\n")
' skills.lock
    git add -A
    git commit -m "init" >/dev/null 2>&1
    git push origin HEAD:main >/dev/null 2>&1
    local before="$TEST_DIR/twicefed-before.lock"
    cp skills.lock "$before"
    cd "$REPO_ROOT"

    BUMP_BARE_DIR_FOR_RUN="$root" run_bump "$TEST_DIR/bump-twicefed.txt"
    unset BUMP_BARE_DIR_FOR_RUN
    local log="$TEST_DIR/bump-twicefed.txt"

    assert_contains "$log" "federates that registry twice" \
        "twice-federated: the generator's diagnosis of the LOCK is what the run reports"
    assert_not_contains "$log" "one pin per source" \
        "twice-federated: not the bumper's own duplicated flag"
    assert_contains "$log" "1 failed" \
        "twice-federated: counted, so a human adjudicates rather than a retry"
    if [[ -z "$(git -C "$root/bumporg_repo-twicefed" rev-parse --verify -q \
                refs/heads/skills-lock-bump/update 2>/dev/null || true)" ]]; then
        pass "twice-federated: nothing is proposed — a lock is never half re-pinned"
    else
        fail "twice-federated: nothing is proposed — a lock is never half re-pinned"
    fi

    rm -rf "$root" "$work"
}

# ── Test 8h3a: the stand-in refuses everything the real generator refuses ─
#
# THE HOLLOW-VERIFIER TRAP, in the one place this suite is exposed to it. Every
# federated assertion in this file is green against `write_stub_generator`, so
# a refusal the real generator has and the stand-in lacks is a lane where the
# fleet script is measured against something that cannot fail. The bumper's
# gate reads only whether a `FAILED:` line exists, never whether that block
# carried a repair — so a stand-in that always prints a `--repin-source`
# command hides that the real generator sometimes prints none and then refuses
# the flag.
#
# Measured against Adam-S-Daniel/agentskills@ag58-generator. These are its
# refusals as they stand there NOW, including the two its round-3 and round-4
# work added (the report-side suppression, and the source-checkout identity
# probe). The list is asserted here rather than described in a comment,
# because a comment cannot go red.
#
# THE STUB INVENTORY, recorded so the next flag does not rediscover it. TWELVE
# generator stand-ins live in this file, in two kinds, and only the first is
# under test here.
#
# HAND-ROLLED, each a whole small generator written for one shortfall:
#   * write_stub_generator          — the fleet stand-in, all lanes
#   * generator-no-repin.py         — lacks --repin; the run exits 2 at the one
#                                     HARD probe before any flag here matters
#   * generator-no-check-format.py  — lacks --check-format
#   * generator-format-error.py     — --check-format present, unanswerable
#   * generator-errline.py          — rejects --check-current, argparse-style
#
# DERIVED BY SURGERY on write_stub_generator's output, so each keeps every
# other refusal the stand-in has:
#   * generator-no-scoped-flags.py     — both scoped flags stripped
#   * generator-missing-only.py        — only --only stripped
#   * generator-missing-repin-source.py — only --repin-source stripped
#   * generator-degraded-fed.py        — both stripped, for the body lane
#   * generator-degraded-halves.py     — both stripped, for the which-half lane
#   * generator-degraded-selffed.py    — both stripped, for the self-federating
#                                        lane where the log and the body must agree
#   * generator-only-bundles.py        — --only replaced by --only-bundles
#
# COUNTED BY A TEST, not by this comment. An inventory that states a number
# nothing checks is the defect this repo files against itself, and the first
# version of this block proved it: it said FOUR above a list of five, three
# lines before a sentence that only parses for five, while four more stand-ins
# it never mentioned already existed. The assertion in this test counts them.
#
# The four besides `write_stub_generator` carry neither `--only` nor
# `--repin-source`. There are TWO soft federated probes, so three of these four
# lanes are annotated TWICE — one `::warning::` per probe, not one per lane.
# generator-no-repin.py is annotated not at all, because the run exits 2 at the
# one HARD probe before either soft probe is reached; its own bullet above says
# so. Every one of those four numbers is COUNTED, by assert_scoped_probe_warnings
# in each lane, because the previous wording of this sentence said "a
# `::warning::` apiece" over a set that included the silent one and nothing
# could tell it was wrong twice over. Those three lanes pass today only because
# both probes are SOFT; harden either into an exit 2 and they go red without
# having changed.
test_bump_stub_generator_parity() {
    echo ""
    echo "=== Test: the stand-in generator's refusals match the real one's ==="

    # THE INVENTORY ABOVE, CHECKED. Both directions and the two numbers it
    # states, because a list is only as good as its completeness and the first
    # version of this block was wrong in every way one can be: it said FOUR
    # over a list of five, followed by a sentence that only parses for five,
    # while four stand-ins it never mentioned already existed in the file. A
    # comment asserting a count nothing counts is what this repo files issues
    # about; the count is here instead.
    if python3 -c '
import re, sys
src = open(sys.argv[1], encoding="utf-8").read()
block = re.search(r"THE STUB INVENTORY.*?without having changed\\.", src, re.S)
if not block:
    sys.exit("the inventory block is gone")
block = block.group(0)
listed = re.findall(r"^#   \* (\S+)", block, re.M)
hand = re.findall(r"^#   \* (\S+)", block.split("DERIVED BY SURGERY")[0], re.M)
words = {"four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10, "eleven": 11,
         "twelve": 12}
stated = re.search(r"([A-Z]+) *\n?#? *generator stand-ins", block)
if not stated:
    sys.exit("the inventory no longer states how many stand-ins there are")
if words.get(stated.group(1).lower()) != len(listed):
    sys.exit("the inventory says %s but lists %d" % (stated.group(1), len(listed)))
# The off-by-one is STATED, not encoded here: the sentence says "besides
# `write_stub_generator`", so the number it gives is the list minus that one
# entry and a reader counting the bullets against it lands on the same answer.
# The previous wording said "The four hand-rolled ones" over a five-bullet
# list and left this check subtracting 1 to make it true.
hand_stated = re.search(r"The (\w+) besides .write_stub_generator.", block)
if not hand_stated:
    sys.exit("the inventory no longer says how many stand-ins are hand-rolled besides write_stub_generator")
if words.get(hand_stated.group(1).lower()) != len(hand) - 1:
    sys.exit("the inventory says %s besides write_stub_generator but lists %d"
             % (hand_stated.group(1), len(hand) - 1))
# Both directions, against the CODE of this file — every comment line is
# dropped first, the inventory bullets among them, so no prose can vouch for a
# stand-in that nothing builds. And every reference has to be a literal path:
# a name assembled from a shell variable resolves to nothing a checker can
# match, and the listed-but-never-built direction used to skip any listed name
# sharing such a prefix, which let the two partial-strip stand-ins vouch for
# each other.
body = "\n".join(l for l in src.splitlines() if not l.lstrip().startswith("#"))
used = set(re.findall(r"generator-[A-Za-z0-9$_.-]+\.py", body))
literal = {u for u in used if "$" not in u}
problems = ["a stand-in is named by interpolation, so nothing can resolve it: " + u
            for u in sorted(used - literal)]
if "write_stub_generator" not in listed or "write_stub_generator() {" not in body:
    problems.append("write_stub_generator is not both listed and defined")
for name in listed:
    if name == "write_stub_generator" or name in literal:
        continue
    problems.append("listed but never built: " + name)
for name in literal:
    if name not in listed:
        problems.append("built but not listed: " + name)
if problems:
    sys.exit("; ".join(sorted(problems)))
' <(cat "$REPO_ROOT/test/run-tests.sh" "$REPO_ROOT"/test/groups/*.sh) 2>"$TEST_DIR/stub-inventory.err"; then
        pass "stub inventory: it names every stand-in in this file, and only those, in the numbers it states"
    else
        fail "stub inventory: it names every stand-in in this file, and only those, in the numbers it states — $(cat "$TEST_DIR/stub-inventory.err")"
    fi

    local dir="$TEST_DIR/stubparity"
    rm -rf "$dir"; mkdir -p "$dir"
    local gen="$TEST_DIR/registry/scripts/generate_skills_lock.py"

    # One ordinary federated lock, and one that federates the SAME registry
    # twice — representable, and green to a --check keyed on bundle uniqueness.
    python3 -c '
import json, sys
out, ref, src = sys.argv[1:4]
def lock(sources, primary_ref=None):
    return {"registry": "bumporg/agentskills", "ref": primary_ref or ref,
            "bundles": ["adam"], "sources": sources, "skills": {},
            "generated_from": primary_ref or ref}
def source(bundles, r=None):
    return {"registry": "bumporg/cms-platform", "ref": r or src,
            "bundles": bundles, "layout": "skills"}
docs = {
    "one.lock": lock([source(["cms-platform"])]),
    "twice.lock": lock([source(["cms-platform"]), source(["other"])]),
    "branchpin.lock": lock([source(["cms-platform"])], primary_ref="main"),
}
for name, doc in docs.items():
    with open("%s/%s" % (out, name), "w", encoding="utf-8") as handle:
        handle.write(json.dumps(doc, indent=2, ensure_ascii=False) + "\n")
' "$dir" "$BUMP_REF_CONTENT" "$BUMP_SRC_REF"

    local out before after
    local src_arg="--source-repo=bumporg/cms-platform=$TEST_DIR/cms-platform"

    # 1. `--only ''` is a value the caller passed, not an absent flag. Guarding
    #    on truthiness silently degrades the run into a DIFFERENT command.
    before=$(cat "$dir/one.lock")
    out=$(python3 "$gen" --only '' --repin --repo "$TEST_DIR/registry" \
          "$src_arg" -o "$dir/one.lock" 2>&1) && out="EXIT0: $out"
    if grep -q 'EXIT0' <<< "$out"; then
        fail "stub parity: --only '' is refused, not silently ignored"
    else
        pass "stub parity: --only '' is refused, not silently ignored"
    fi
    if [[ "$before" == "$(cat "$dir/one.lock")" ]]; then
        pass "stub parity: and nothing is written while it is refused"
    else
        fail "stub parity: and nothing is written while it is refused"
    fi

    # 2. The source-checkout IDENTITY probe. Point --source-repo at the wrong
    #    repository and the pin the lock already carries is what catches it —
    #    without this the impostor's HEAD lands under the right registry's name
    #    at exit 0.
    out=$(python3 "$gen" --repin --repo "$TEST_DIR/registry" \
          --repin-source 'bumporg/cms-platform@' \
          --source-repo "bumporg/cms-platform=$TEST_DIR/registry" \
          -o "$dir/one.lock" 2>&1) && out="EXIT0: $out"
    assert_stub_refusal "$out" "does not contain" \
        "stub parity: a --source-repo pointing at the wrong repository is refused"
    if [[ "$before" == "$(cat "$dir/one.lock")" ]]; then
        pass "stub parity: and the lock is byte-identical afterwards"
    else
        fail "stub parity: and the lock is byte-identical afterwards"
    fi

    # 3. A registry federated TWICE. One spec names two sources, so advancing
    #    "it" has two answers — and the REPORT must not print a command the
    #    flag then rejects.
    out=$(python3 "$gen" --check-current --only bumporg/cms-platform \
          --repo "$TEST_DIR/registry" "$src_arg" -o "$dir/twice.lock" 2>&1) && out="EXIT0: $out"
    assert_stub_refusal "$out" "FAILED:" \
        "stub parity: a twice-federated source still reports its drift"
    # The COMMAND line, not the flag name: the headline names the flag while
    # explaining why no command follows, so a bare substring match on
    # `--repin-source` reports a command that is not there.
    if grep -qE '^ +python3 .*--repin-source' <<< "$out"; then
        fail "stub parity: and prints no --repin-source command the flag would refuse"
    else
        pass "stub parity: and prints no --repin-source command the flag would refuse"
    fi
    assert_stub_refusal "$out" "federates that registry twice" \
        "stub parity: the headline carries the reason instead of a command"
    out=$(python3 "$gen" --repin --repo "$TEST_DIR/registry" \
          --repin-source 'bumporg/cms-platform@' "$src_arg" \
          -o "$dir/twice.lock" 2>&1) && out="EXIT0: $out"
    assert_stub_refusal "$out" "federates that registry twice" \
        "stub parity: and the flag refuses it in the same words"

    # 4. A PRIMARY pinned at a branch name proves nothing about which clone
    #    --repin is reading: `main^{commit}` resolves anywhere.
    out=$(python3 "$gen" --repin --repo "$TEST_DIR/registry" "$src_arg" \
          -o "$dir/branchpin.lock" 2>&1) && out="EXIT0: $out"
    assert_stub_refusal "$out" "which is not a commit sha" \
        "stub parity: a --repin whose pin is a branch name is refused"

    # 5. The two refusals the stand-in already had, kept under the predicate so
    #    the consolidation cannot have dropped them.
    out=$(python3 "$gen" --repin --repo "$TEST_DIR/registry" \
          --repin-source 'bumporg/agentskills@' "$src_arg" \
          -o "$dir/one.lock" 2>&1) && out="EXIT0: $out"
    assert_stub_refusal "$out" "PRIMARY registry" \
        "stub parity: --repin-source naming the primary is refused"
    out=$(python3 "$gen" --repin --repo "$TEST_DIR/registry" \
          --repin-source 'bumporg/nowhere@' "$src_arg" \
          -o "$dir/one.lock" 2>&1) && out="EXIT0: $out"
    assert_stub_refusal "$out" "not a source this lock federates" \
        "stub parity: --repin-source naming an unfederated registry is refused"

    rm -rf "$dir"
    cd "$REPO_ROOT"
}

# ── Test 8h3b: a lock that federates its own primary registry ─────────────
#
# Representable, and nothing rejects it: `plan_sources`' uniqueness check is
# keyed on BUNDLE, so one registry may appear as both the primary and a source
# with different bundles and its own pin. The generator refuses to SCOPE to
# such a name, correctly — one name, two entries, two answers — so a scoped
# loop that asks anyway lands on the else-fail path, which is safe and has no
# way back: red every night until a human edits the consumer's lock. On the
# combined-verdict behaviour this replaced, the same lock was re-pinned
# normally, so asking made a passing case a permanent failure.
#
# The primary here is STALE, so a re-pin is genuinely due: this measures that
# the re-pin still happens, not merely that nothing exploded.
test_bump_self_federating_lock() {
    echo ""
    echo "=== Test: bump-consumer-locks.sh (a lock naming its primary as a source) ==="

    local root="$TEST_DIR/bare-selffed"
    local work="$TEST_DIR/work/bumporg-repo-selffed"
    rm -rf "$root" "$work"
    mkdir -p "$root/bumporg_repo-selffed" "$work"
    git init --bare --initial-branch=main "$root/bumporg_repo-selffed" >/dev/null 2>&1
    git init --initial-branch=main "$work" >/dev/null 2>&1
    cd "$work"
    git config commit.gpgsign false
    git remote add origin "$root/bumporg_repo-selffed"
    echo "# repo-selffed" > README.md
    # Written here rather than through seed_bump_lock, which hardcodes the
    # sibling registry: the whole shape under test is a `sources` entry whose
    # registry EQUALS the lock's own. The bundle is one no registry carries, so
    # that entry contributes no skills and cannot collide with the primary's.
    python3 -c '
import json, sys
path, ref = sys.argv[1:3]
doc = {
    "registry": "bumporg/agentskills",
    "ref": ref,
    "bundles": ["adam"],
    "sources": [{
        "registry": "bumporg/agentskills",
        "ref": ref,
        "bundles": ["extra"],
        "layout": "skills",
    }],
    "skills": {},
    "generated_from": ref,
}
with open(path, "w", encoding="utf-8") as handle:
    handle.write(json.dumps(doc, indent=2, ensure_ascii=False) + "\n")
' skills.lock "$BUMP_REF_OLD"
    python3 "$TEST_DIR/registry/scripts/generate_skills_lock.py" --repin \
        --repo "$TEST_DIR/registry" --ref "$BUMP_REF_OLD" \
        --source-repo "bumporg/agentskills=$TEST_DIR/registry" -o skills.lock >/dev/null
    git add -A
    git commit -m "init" >/dev/null 2>&1
    git push origin HEAD:main >/dev/null 2>&1
    cd "$REPO_ROOT"

    BUMP_BARE_DIR_FOR_RUN="$root" run_bump "$TEST_DIR/bump-selffed.txt"
    unset BUMP_BARE_DIR_FOR_RUN
    local log="$TEST_DIR/bump-selffed.txt"

    assert_contains "$log" "names bumporg/agentskills as both its primary registry and a federated source" \
        "self-federating: the question this script cannot ask is named, not asked"
    assert_not_contains "$log" "could not decide whether skills.lock's bumporg/agentskills source is current" \
        "self-federating: no unanswerable scoped question is put"
    assert_contains "$log" "0 failed" \
        "self-federating: not a permanent nightly failure"
    assert_contains "$log" "1 proposed" \
        "self-federating: the stale primary is still re-pinned"

    local after="$TEST_DIR/selffed-after.lock"
    git -C "$root/bumporg_repo-selffed" show \
        "refs/heads/skills-lock-bump/update:skills.lock" > "$after" 2>/dev/null || : > "$after"
    if [[ "$(lock_field_of "$after" ref)" == "$BUMP_REF_HEAD" ]]; then
        pass "self-federating: the primary pin advanced"
    else
        fail "self-federating: the primary pin advanced — got $(lock_field_of "$after" ref)"
    fi
    if [[ "$(lock_source_ref_of "$after" bumporg/agentskills)" == "$BUMP_REF_OLD" ]]; then
        pass "self-federating: the self-named source entry is carried through untouched"
    else
        fail "self-federating: the self-named source entry is carried through — got $(lock_source_ref_of "$after" bumporg/agentskills)"
    fi
    local body="$BUMP_PR_BODY_DIR/bumporg_repo-selffed.body"
    assert_prose_contains "$body" "**One \`sources\` entry names \`bumporg/agentskills\`, this lock's own primary registry.**" \
        "self-federating: the PR body discloses the entry nothing asked about"
    assert_not_contains "$body" "**unchanged**" \
        "self-federating: and gives it no verdict, because no question was put"

    rm -rf "$root" "$work"
}

# ── Test 8h3b2: a self-federating lock met by a generator with no flags ──
#
# THE TWO ARTIFACTS OF ONE RUN, CHECKED AGAINST EACH OTHER. The lock names its
# own primary as a source AND the generator has neither scoped flag, so the
# entry's pin is carried through for two independent reasons — and only one of
# them is a reason this run can stand behind. Round 2 filed the paragraph that
# explained a `--check-current --only` refusal on a run with no `--only`;
# round 3 split it into two claims and fixed the PR body, and left the `log()`
# line saying the scoped reason to whoever reads a nightly.
#
# So both artifacts are read here, and the assertion is that they AGREE.
test_bump_degraded_self_federating_lock() {
    echo ""
    echo "=== Test: bump-consumer-locks.sh (a self-federating lock, no scoped flags) ==="

    local root="$TEST_DIR/bare-selffed-degraded"
    local work="$TEST_DIR/work/bumporg-repo-selffed-degraded"
    rm -rf "$root" "$work"
    mkdir -p "$root/bumporg_repo-selffed-degraded" "$work"
    git init --bare --initial-branch=main "$root/bumporg_repo-selffed-degraded" >/dev/null 2>&1
    git init --initial-branch=main "$work" >/dev/null 2>&1
    cd "$work"
    git config commit.gpgsign false
    git remote add origin "$root/bumporg_repo-selffed-degraded"
    echo "# repo-selffed-degraded" > README.md
    python3 -c '
import json, sys
path, ref = sys.argv[1:3]
doc = {
    "registry": "bumporg/agentskills",
    "ref": ref,
    "bundles": ["adam"],
    "sources": [{
        "registry": "bumporg/agentskills",
        "ref": ref,
        "bundles": ["extra"],
        "layout": "skills",
    }],
    "skills": {},
    "generated_from": ref,
}
with open(path, "w", encoding="utf-8") as handle:
    handle.write(json.dumps(doc, indent=2, ensure_ascii=False) + "\n")
' skills.lock "$BUMP_REF_OLD"
    python3 "$TEST_DIR/registry/scripts/generate_skills_lock.py" --repin \
        --repo "$TEST_DIR/registry" --ref "$BUMP_REF_OLD" \
        --source-repo "bumporg/agentskills=$TEST_DIR/registry" -o skills.lock >/dev/null
    git add -A
    git commit -m "init" >/dev/null 2>&1
    git push origin HEAD:main >/dev/null 2>&1
    cd "$REPO_ROOT"

    # The generator, stripped of both scoped flags. Verified before anything
    # is asserted about the run, or this would be the ORDINARY self-federating
    # lane wearing a different name.
    local gen="$TEST_DIR/generator-degraded-selffed.py"
    write_stub_generator "$gen"
    if ! python3 "$TEST_DIR/strip-scoped-flags.py" "$gen"; then
        fail "degraded self-federating: could not strip the stub's federated flags"
        rm -rf "$root" "$work"
        return
    fi
    if python3 "$gen" --help 2>&1 | grep -q -- '--only'; then
        fail "degraded self-federating: --only is still advertised by the stripped stub"
        rm -rf "$root" "$work"
        return
    fi
    pass "degraded self-federating: the stripped stub no longer advertises --only"

    BUMP_BARE_DIR_FOR_RUN="$root" BUMP_GENERATOR_FOR_RUN="$gen" \
        run_bump "$TEST_DIR/bump-selffed-degraded.txt"
    unset BUMP_BARE_DIR_FOR_RUN BUMP_GENERATOR_FOR_RUN
    local log="$TEST_DIR/bump-selffed-degraded.txt"
    local body="$BUMP_PR_BODY_DIR/bumporg_repo-selffed-degraded.body"

    if [[ -s "$body" ]]; then
        pass "degraded self-federating: the stale primary still gets its PR"
    else
        fail "degraded self-federating: the stale primary still gets its PR"
        rm -rf "$root" "$work"
        return
    fi

    # THE LOG. The fact survives the degrade; the reason does not. A run with
    # no `--only` cannot have declined to put a `--check-current --only`
    # question BECAUSE the name has two answers — it could not have put one
    # about any source, whatever the name meant.
    assert_prose_contains "$log" "names bumporg/agentskills as both its primary registry and a federated source" \
        "degraded self-federating: the log still names the entry nothing asked about"
    assert_prose_omits "$log" "$(self_named_log_line_text true skills.lock bumporg/agentskills)" \
        "degraded self-federating: and does not give a reason this generator could not have had"
    assert_prose_contains "$log" "$(self_named_log_line_text false skills.lock bumporg/agentskills)" \
        "degraded self-federating: it gives the reason this run actually has"

    # THE PR BODY OF THE SAME RUN, which must say the same thing. This is the
    # pair that contradicted each other.
    assert_prose_contains "$body" "No per-source question was put about any source in this run" \
        "degraded self-federating: the body gives the degraded reason too"
    assert_prose_omits "$body" "A \`--check-current --only bumporg/agentskills\` has two answers" \
        "degraded self-federating: and neither artifact describes a refusal nothing here could make"

    # ── AND THE PER-REPO ANNOTATION OF THE SAME RUN, which is the third
    #    artifact and was the one nothing here read. It told the reader to
    #    "Update the registry checkout to ask one scoped question per source"
    #    over a lock whose only `sources` entry names its own primary
    #    registry — a remedy whose result is ZERO scoped questions, because
    #    this script never scopes a question to that name and
    #    `--repin-source` refuses it. The same run's body says so outright:
    #    "No federated source in this lock could be asked about."
    #
    #    Both halves asserted, because the fix is a branch and only one arm
    #    of it is exercised here: the unactionable remedy is gone, and what
    #    replaced it says why no checkout upgrade would add a question. The
    #    OTHER arm — a lock that does have an askable source, where the
    #    remedy is the right advice — is asserted in test_bump_degraded_-
    #    federated_body, so neither arm can be deleted unnoticed.
    assert_prose_omits "$log" "$(degraded_fed_remedy_text 1 bumporg/agentskills)" \
        "degraded self-federating: no remedy is offered that would yield no question"
    assert_prose_contains "$log" "$(degraded_fed_remedy_text 0 bumporg/agentskills)" \
        "degraded self-federating: the annotation says why, instead of sending the reader to a no-op"

    # And the lock: the primary advances, the self-named entry does not.
    local after="$TEST_DIR/selffed-degraded-after.lock"
    git -C "$root/bumporg_repo-selffed-degraded" show \
        "refs/heads/skills-lock-bump/update:skills.lock" > "$after" 2>/dev/null || : > "$after"
    if [[ "$(lock_field_of "$after" ref)" == "$BUMP_REF_HEAD" ]]; then
        pass "degraded self-federating: the primary pin still advanced"
    else
        fail "degraded self-federating: the primary pin still advanced — got $(lock_field_of "$after" ref)"
    fi
    if [[ "$(lock_source_ref_of "$after" bumporg/agentskills)" == "$BUMP_REF_OLD" ]]; then
        pass "degraded self-federating: the self-named entry is carried through untouched"
    else
        fail "degraded self-federating: the self-named entry is carried through untouched — got $(lock_source_ref_of "$after" bumporg/agentskills)"
    fi

    rm -rf "$root" "$work"
}

# ── Test 8h3f: what the PR body's 20-line cap does and does not keep ──────
#
# The bumper builds `$fed_check_out` by CONCATENATING one
# `--check-current --only <registry>` report per drifted source and slices it
# with `sed -n '/^FAILED:/,$p' | head -20` into a PR body. That slice is a NEW
# consumer of the cap and inherits no guarantee from the unscoped one beside
# it: a scoped stream carries no primary block at all, so "the primary's
# headline and command survive" is not merely unhelpful there, it is about a
# block that is not present.
#
# So the comment beside that slice states a bounded claim rather than an
# absolute, and this test is what makes the claim checkable — it runs the exact
# pipeline over a synthetic stream and measures the SLICED output, which is the
# only thing a reader of the PR body ever sees.
test_bump_pr_body_slice_arithmetic() {
    echo ""
    echo "=== Test: the PR body's 20-line cap over a concatenated scoped stream ==="

    # THE PIPELINE THIS RUNS IS THE LIBRARY'S OWN, called, not copied. It used
    # to be half derived and half re-typed: `head -20` was grepped for out of
    # the library, but the `sed -n '/^FAILED:/,$p'` range beside it was a hand
    # copy — so changing the library's range to, say, `/^FAILED:/,+5p` left
    # this test happily measuring the old pipeline under a comment claiming it
    # ran the current one. `failed_slice` is now the one definition of both
    # halves, and this sources the library and calls it.
    local claims="$REPO_ROOT/scripts/lib/bump-pr-claims.sh"
    if grep -qF -- '$(failed_slice <<< "$fed_check_out"' "$claims"; then
        pass "slice: the PR body's federated evidence is sliced by failed_slice"
    else
        fail "slice: the PR body's federated evidence is sliced by failed_slice"
        return
    fi

    # THE CAP IS MEASURED off that function rather than read off its source,
    # so nothing here can keep asserting a number the code stopped using — and
    # the fixture below is built FROM the measurement, so the arithmetic under
    # test is the arithmetic the library actually performs.
    local cap="" i
    cap=$( { echo "FAILED: probe"; seq 1 200 | sed 's/^/  - line /'; } \
           | ( source "$claims" && failed_slice ) | wc -l ) || cap=""
    if [[ "$cap" =~ ^[0-9]+$ ]] && [[ "$cap" -ge 4 ]]; then
        pass "slice: failed_slice caps a report at $cap lines"
    else
        fail "slice: failed_slice caps a report at a countable number of lines — got '$cap'"
        return
    fi
    # AND THE COMMENT BESIDE IT STATES THAT SAME ARITHMETIC. It names three
    # numbers a reader would otherwise have to take on trust; all three are
    # derived from the one measurement above.
    if python3 -c '
import re, sys
cap = int(sys.argv[2])
text = re.sub(r"(?m)^[ \t]*#[ \t]?", "", open(sys.argv[1], encoding="utf-8").read())
text = re.sub(r"\s+", " ", text)
m = re.search(r"a first source with (\d+) difference lines puts the second "
              r"source.s headline on line (\d+) and its command on line (\d+)", text)
if not m:
    sys.exit("the comment beside the slice no longer states the arithmetic")
diffs, headline, command = (int(g) for g in m.groups())
if (diffs, headline, command) != (cap - 3, cap, cap + 1):
    sys.exit("the comment says %d/%d/%d; a cap of %d makes it %d/%d/%d"
             % (diffs, headline, command, cap, cap - 3, cap, cap + 1))
' "$claims" "$cap" 2>"$TEST_DIR/slice-arith.err"; then
        pass "slice: and the comment beside it states that cap's own arithmetic"
    else
        fail "slice: and the comment beside it states that cap's own arithmetic — $(cat "$TEST_DIR/slice-arith.err")"
    fi

    local stream="$TEST_DIR/fedslice.in" sliced="$TEST_DIR/fedslice.out"
    # Two scoped blocks, each 1 headline + 1 remediation + its differences.
    # `cap - 3` differences in the first is what puts the second block's
    # headline on the LAST line kept and its command one past the cap:
    # 1 + 1 + (cap - 3) = cap - 1.
    {
        echo "FAILED: org/src-a's bundles have moved on since aaaaaaa, which skills.lock still pins for it."
        echo "  python3 scripts/generate_skills_lock.py --repin --ref bbbbbbb --repin-source 'org/src-a@'"
        for i in $(seq 1 $((cap - 3))); do
            echo "  - changed: 'src-a/skill-$i' differs from its content at aaaaaaa"
        done
        echo "FAILED: org/src-b's bundles have moved on since ccccccc, which skills.lock still pins for it."
        echo "  python3 scripts/generate_skills_lock.py --repin --ref bbbbbbb --repin-source 'org/src-b@'"
        echo "  - changed: 'src-b/skill-1' differs from its content at ccccccc"
    } > "$stream"
    ( source "$claims" && failed_slice ) < "$stream" > "$sliced" || :
    if [[ "$(wc -l < "$sliced")" -eq "$cap" ]]; then
        pass "slice: the fixture is long enough that the cap is what truncates it"
    else
        fail "slice: the fixture is long enough that the cap is what truncates it — kept $(wc -l < "$sliced") of $cap"
    fi

    # WHAT HOLDS: the first block's headline is line 1 and its command line 2,
    # whichever block is first, so the pair a reader needs most cannot be split.
    if [[ "$(sed -n '1p' "$sliced")" == FAILED:\ org/src-a* ]]; then
        pass "slice: the first block's headline is the first line kept"
    else
        fail "slice: the first block's headline is the first line kept — got '$(sed -n '1p' "$sliced")'"
    fi
    if grep -qF -- "--repin-source 'org/src-a@'" <<< "$(sed -n '2p' "$sliced")"; then
        pass "slice: and its command is the line under it"
    else
        fail "slice: and its command is the line under it — got '$(sed -n '2p' "$sliced")'"
    fi

    # WHAT DOES NOT HOLD, and is stated rather than promised away: a LATER
    # block can keep its headline and lose the command beneath it.
    if [[ "$(sed -n "${cap}p" "$sliced")" == FAILED:\ org/src-b* ]]; then
        pass "slice: a later block's headline can be the last line kept"
    else
        fail "slice: a later block's headline can be the last line kept — line $cap is '$(sed -n "${cap}p" "$sliced")'"
    fi
    assert_not_contains "$sliced" "--repin-source 'org/src-b@'" \
        "slice: while its command falls outside the cap"

    # And the comment beside the slice must say the same. TWO HALVES, because
    # only the pair is checkable: the bound has to be STATED, and the absolute
    # has to be ABSENT. A lone `assert_not_contains` passes just as well on a
    # file with no comment at all.
    #
    # THE NEEDLE IS THE WORDING THAT EXISTS, not a paraphrase of it. The
    # previous version of this guard forbade "can never separate a headline
    # from the command" — a phrase that had never appeared in the file it
    # grepped, in either version, so it was a green light wired to nothing:
    # 0 matches before the fix and 0 after. The sentence a reader would
    # actually carry over is agentskills' own, beside its own report, which
    # reads "must never separate a headline from the command that fixes it" —
    # so that is what this forbids, in the shortest form of it. Through
    # `assert_prose_*`, so the wrap the sentence lands on when it is pasted
    # into a comment block cannot hide it: measured, pasting it back into the
    # library across two comment lines reds this, and `assert_not_contains`
    # did not.
    assert_prose_contains "$claims" "a later block can lose its command to the cap" \
        "slice: the comment beside the slice states the bound this test measured"
    assert_prose_omits "$claims" "never separate a headline from the command" \
        "slice: and does not restate the absolute that belongs to the other stream"
}

# ── Test 8h3g: every sentence a bump PR can carry, over every run state ───
#
# THE DEFECT CLASS THIS LANE EXISTS FOR, and it is one defect found five
# separate times by five separate readers: a sentence written for one shape of
# run is left unbranched when a second shape becomes reachable, and then
# asserts something that run never established. A degraded body said each
# source "answered that its bundles have not moved" from a generator with no
# way to ask; the paragraph beside it explained a `--repin-source` refusal by a
# generator that had no `--repin-source`; a federated-only header said a source
# moved "and nothing else" further up the same body than a block saying one
# moved "too"; a body pointed at "the ref listed for it below" with nothing listed
# below; and a body called a partial command "the whole of it".
#
# scripts/lib/bump-pr-claims.sh makes the omission a construction error at
# runtime. This is what makes the claim CHECKABLE, and it is deliberately not
# a second copy of that file's condition table — a test that restates the
# conditions passes whenever the conditions are wrong in both places. What it
# asserts instead are PROHIBITIONS derived from the run state itself: a run
# with no scoped flags cannot name one, a run that held the pin cannot
# announce a move, a body that points below must have something below.
#
# THE SENTENCE LIST IS NOT WRITTEN HERE. It is read off the library — every
# `claim_text_*` it defines — and every one of them has to be reachable from
# some cell of the cross product, so a sentence nothing can emit is a failure
# too. And every cell's artifacts are checked to be EXACTLY their emitted
# claims plus whitespace, which is what stops a sentence being typed straight
# into the composer where no condition governs it.
#
# The cross product is 4 x 7 x 2:
#   PRIMARY   drifted (content) | current, either reason it can still open a
#             PR (format, federated) | unanswerable
#   FEDERATED advanced | unchanged | not asked | self-named | self-named
#             ALONGSIDE a source that MOVED | self-named alongside one that
#             did NOT | no sources at all
#   SCOPED    the generator has --check-current --only and --repin-source, or
#             it does not
# The brief's three primary states and four federated ones are all in there;
# the three extra federated columns are the ones the four cannot reach — a
# lock with no `sources` at all, and the two shapes that name the primary as a
# source BESIDE a real one, which are the only ones where the digest paragraph
# both points at a list and has an entry that is not in it.
#
# THE QUIET ONE IS THERE BECAUSE ITS ABSENCE HID A DEFECT. Until this column
# existed the grid never rendered `federated_unchanged` beside a self-named
# entry — self_named_plus always drifts its real source — so that claim's
# unrestricted "Each was put its own question" was denied two paragraphs
# further down a body no cell ever built.
#
# Thirty of the fifty-six are impossible, and each one is asserted to be
# impossible rather than skipped: an unanswerable primary must produce no
# artifact at all, an advance is unreachable without the flag that makes one,
# and `federated` as a reason means a source moved.
test_bump_pr_claims_cross_product() {
    echo ""
    echo "=== Test: every sentence a bump PR can carry, over every run state ==="

    local claims="$REPO_ROOT/scripts/lib/bump-pr-claims.sh"
    local dir="$TEST_DIR/claimgrid"
    rm -rf "$dir"; mkdir -p "$dir/fx"

    # Two locks, because the "advanced" line prints an arrow and the two ends
    # of it come from two different files: the lock as the default branch has
    # it, and the re-pinned working copy. One file cannot show a move.
    cat > "$dir/fx/before.lock" <<'LOCK'
{"registry": "org/reg", "ref": "aaaaaaaaaaaaaaaa", "bundles": ["b"],
 "sources": [{"registry": "org/src", "ref": "1111111111111111", "bundles": ["c"]}],
 "skills": {}, "generated_from": "aaaaaaaaaaaaaaaa"}
LOCK
    cat > "$dir/fx/skills.lock" <<'LOCK'
{"registry": "org/reg", "ref": "bbbbbbbbbbbbbbbb", "bundles": ["b"],
 "sources": [{"registry": "org/src", "ref": "2222222222222222", "bundles": ["c"]}],
 "skills": {}, "generated_from": "bbbbbbbbbbbbbbbb"}
LOCK

    # The renderer. A subshell per cell, so no cell can inherit another's
    # state — which is the failure mode a single long-lived shell would hide.
    cat > "$dir/render.sh" <<'RENDER'
#!/usr/bin/env bash
set -uo pipefail
source "$1"
fx="$2"; out="$3"; reason="$4"; fed="$5"; scoped="$6"; removal="${7:-none}"
mkdir -p "$out"
# The #488 axis: what this re-pin drops, and what the registry recorded.
case "$removal" in
    reviewed) lost_keys=("b/gone"); lost_key_notes=("REVIEWED https://example.com/pull/7 https://example.com/runs/1"); removal_reviewed=true ;;
    held)     lost_keys=("b/gone"); lost_key_notes=("HELD https://example.com/pull/7 carries no Adversarial-review: pass line"); removal_reviewed=false ;;
    mixed)    lost_keys=("b/gone" "c/moved"); lost_key_notes=("REVIEWED https://example.com/pull/7 https://example.com/runs/1" "HELD no merge removes it"); removal_reviewed=false ;;
    *)        ;;
esac
cd "$fx" || exit 9
LOCK_REL_PATH="skills.lock"
LOCK_DIGEST_SHAPE='sha256:<64 hex>'
BUMPER_SOURCE='`_agent-guidance`'
primary_registry="org/reg"
old_ref="aaaaaaaaaaaaaaaa"
if [[ "$reason" == "content" ]]; then new_ref="bbbbbbbbbbbbbbbb"; else new_ref="$old_ref"; fi
repin_reason="$reason"
FED_ADVANCE_AVAILABLE="$scoped"
case "$fed" in
    advanced)        source_registries=("org/src"); fed_drifted_regs=("org/src") ;;
    self_named)      source_registries=("org/reg"); fed_drifted_regs=() ;;
    self_named_plus) source_registries=("org/reg" "org/src"); fed_drifted_regs=("org/src") ;;
    self_named_quiet) source_registries=("org/reg" "org/src"); fed_drifted_regs=() ;;
    none)            source_registries=(); fed_drifted_regs=() ;;
    *)               source_registries=("org/src"); fed_drifted_regs=() ;;
esac
check_out="FAILED: org/reg's bundles have moved on since aaaaaaa, which skills.lock still pins for it."
format_out="FAILED: skills.lock stores 1 digest that is not sha256:<64 lowercase hex>."
fed_check_out="FAILED: org/src's bundles have moved on since 1111111, which skills.lock still pins for it."
primary_lock="$fx/copy.primary.lock"
lock_file="$fx/before.lock"
repin_source_flags_shown="--repin-source 'org/src@'"
repin_source_repo_shown="--source-repo 'org/src=<a clone of it>'"
status=0
compose_bump_artifacts || status=1
printf '%s' "$status" > "$out/status"
printf '%s' "$CLAIM_ERRORS" > "$out/errors"
: > "$out/claims"
for id in ${EMITTED_CLAIMS[@]+"${EMITTED_CLAIMS[@]}"}; do printf '%s\n' "$id" >> "$out/claims"; done
[[ "$status" == "0" ]] || exit 0
printf '%s' "$PR_TITLE" > "$out/title"
printf '%s' "$PR_BODY" > "$out/body"
printf '%s\n%s\n%s\n%s' "$PR_TITLE" "$COMMIT_SUBJECT" "$COMMIT_BODY" "$PR_BODY" > "$out/all"
# The log() line this run would print, which is an artifact of the run like
# the four above and is governed with them below. It is not part of $out/all,
# because that file is what the CLOSURE check accounts for claim by claim and
# this sentence is not emitted through `emit` — see the library's note on why.
: > "$out/log"
case "$fed" in
    self_named|self_named_plus)
        self_named_log_line "$scoped" "$LOCK_REL_PATH" "$primary_registry" > "$out/log" ;;
esac
: > "$out/parts.bin"
for text in ${EMITTED_TEXT[@]+"${EMITTED_TEXT[@]}"}; do printf '%s\0' "$text" >> "$out/parts.bin"; done
exit 0
RENDER

    local reason fed scoped cell out expect
    local r_reach="" r_scoped="" r_held="" r_advance="" r_below="" r_only="" r_whole="" r_label="" r_closure="" r_each=""
    # Read once, out of the library, for the degraded-sentence check below.
    local pair_needle
    pair_needle="$(scoped_flag_pair)"
    local rendered=0 refused=0
    : > "$dir/all-claims.txt"

    for reason in content format federated unanswerable; do
        for fed in advanced unchanged not_asked self_named self_named_plus self_named_quiet none; do
            for scoped in true false; do
              for removal in none reviewed held mixed; do
                cell="$reason-$fed-$scoped-$removal"
                out="$dir/out/$cell"
                bash "$dir/render.sh" "$claims" "$dir/fx" "$out" "$reason" "$fed" "$scoped" "$removal"

                # WHAT THIS CELL IS ALLOWED TO PRODUCE, declared before it is
                # read. `expect=refuse` is a positive claim about the script —
                # that this run state cannot yield an artifact — and it is
                # checked, not assumed.
                local advancing=false
                [[ "$fed" == "advanced" || "$fed" == "self_named_plus" ]] && advancing=true

                expect=render
                if [[ "$reason" == "unanswerable" ]]; then
                    expect=refuse           # nothing establishes anything
                elif [[ "$reason" == "federated" ]] && ! $advancing; then
                    expect=refuse           # `federated` IS a source advance
                elif $advancing && [[ "$scoped" != "true" ]]; then
                    expect=refuse           # no flag to advance a pin with
                fi

                if [[ "$expect" == "refuse" ]]; then
                    [[ "$(cat "$out/status")" == "1" ]] || r_reach="$r_reach $cell(rendered)"
                    refused=$((refused + 1))
                    continue
                fi
                if [[ "$(cat "$out/status")" != "0" ]]; then
                    r_reach="$r_reach $cell(refused: $(cat "$out/errors"))"
                    continue
                fi
                rendered=$((rendered + 1))
                cat "$out/claims" >> "$dir/all-claims.txt"

                # FLATTENED, because every needle below guards a sentence
                # in a hard-wrapped artifact and `grep -F` matches inside one
                # line. Measured on this branch's own artifact needle: a
                # forbidden sentence that lands across a wrap matches nothing
                # and the guard passes silently. `$out/body` stays unflattened
                # for the one check that is about line structure — whether the
                # body has a `- \`` bullet.
                tr -s '[:space:]' ' ' < "$out/all" > "$out/flat"
                # Prose only: a fenced block is the generator's own verdict,
                # quoted verbatim, and quoting evidence is not asserting it.
                awk '/^```/{f=!f; next} !f' "$out/all" > "$out/prose"
                # THE LOG LINE IS PROSE TOO, appended as its own paragraph.
                # Nothing governed log() output until this: the same run's
                # body was split into a scoped claim and a degraded one while
                # the log kept printing the scoped reason, so two artifacts of
                # one run said opposite things about whether a question could
                # have been put at all.
                if [[ -s "$out/log" ]]; then
                    printf '\n\n' >> "$out/prose"
                    cat "$out/log" >> "$out/prose"
                fi

                # A degraded run may name a scoped flag ONLY to report that
                # the generator did not carry it — never to describe what one
                # did or refused, because the flags were not there to do or
                # refuse anything. That much this check always said. Two
                # things it did not, both measured:
                #
                #   * The exemption was the two-word substring "has no"
                #     ANYWHERE IN THE PARAGRAPH, and the one paragraph that
                #     legitimately carries those words is the disclosure — so
                #     the single place the shipped defect lived was the place
                #     the prohibition could not reach. Rewriting
                #     self_named_degraded to say "`--repin-source` refuses it
                #     outright. This generator has no scoped flag." put the
                #     production defect back and the full gate stayed at
                #     681 passed / 0 failed.
                #   * "has no <one flag>" is not a thing a degraded run
                #     established. FED_ADVANCE_AVAILABLE goes false when
                #     EITHER probe fails, so the only absence in evidence is
                #     the absence of the PAIR; a body naming one conjunct is
                #     false on the generator that carries the other.
                #
                #   * A sentence can be false about the flags without naming
                #     one. The degraded log line said "this run's generator
                #     cannot put a per-source question about any source" —
                #     no flag spelled, and false of a generator that carries
                #     `--only`. Reverting that line to its old wording left
                #     this lane at 14 passed / 0 failed while the flag-naming
                #     rule below was already live, so the trigger reads
                #     capability ascription too, not just flag spellings.
                #
                # So: sentence by sentence, and the exemption is the library's
                # own ${SCOPED_FLAG_PAIR} — READ OUT OF THE LIBRARY, not
                # re-typed here, and matched whitespace-normalised so the wrap
                # a claim happens to take cannot decide whether it is checked.
                if [[ "$scoped" != "true" ]] && ! SCOPED_PAIR="$pair_needle" python3 -c '
import os, re, sys
prose = open(sys.argv[1], encoding="utf-8").read()
pair = " ".join(os.environ["SCOPED_PAIR"].split())
if not pair:
    sys.exit("the library exports no SCOPED_FLAG_PAIR to check against")
# TWO WAYS A SENTENCE REACHES THIS. Naming a flag is the obvious one. The
# other is ascribing a CAPABILITY to the generator without naming any flag at
# all, which is the shape the log line shipped in — "this run\u0027s generator
# cannot put a per-source question about any source" names nothing, and is
# false of a generator carrying --only and not --repin-source. A needle list
# of flag spellings could not see it.
MODAL = r"\b(can|cannot|could|able|unable|has|have|had|carries|carried|lacks|supports)\b"
for sentence in re.split(r"(?<=[.!?:])\s+", prose):
    flat = " ".join(sentence.split())
    names_flag = re.search(r"--only|--repin-source|scoped question", flat)
    rates_generator = "generator" in flat and re.search(MODAL, flat)
    if not (names_flag or rates_generator):
        continue
    # The pair, in this sentence, reported as ABSENT in this sentence. Both
    # halves matter: the pair alone would let "<pair> refused that name"
    # through, and an absence word alone is what the paragraph-wide "has no"
    # already was.
    if pair not in flat:
        sys.exit(1)
    if not re.search(r"\b(has|have|had|carries|carried) (no|neither)\b", flat):
        sys.exit(1)
' "$out/prose"; then
                    r_scoped="$r_scoped $cell"
                fi

                # A held pin is never announced as a move.
                if [[ "$reason" != "content" ]] \
                   && grep -qF -- 'newly pinned commit' "$out/flat"; then
                    r_held="$r_held $cell"
                fi
                if [[ "$reason" != "content" ]] \
                   && grep -qF -- 'bbbbbbb' "$out/flat"; then
                    r_held="$r_held $cell(new ref)"
                fi

                # Nothing moved that this run did not move.
                if ! $advancing \
                   && grep -qE -- 'moved too|\*\*advanced\*\*|advance its federated pin' "$out/flat"; then
                    r_advance="$r_advance $cell"
                fi

                # A pointer at the body's own list has something in that
                # list. THE POINTER IS RECOGNISED BY ITS SHAPE, not by a list
                # of the phrasings that existed when this was written: the
                # three alternatives here were a hand copy of the body's
                # wordings, and when two more pointers were added ("Each
                # source listed below…", "Each one listed below…") neither
                # matched any of them, so two of the four pointers in the
                # artifact sat outside the guard that exists for them.
                #
                # The one form that must NOT count is the NEGATIVE pointer —
                # "that entry is not listed below", which a body prints
                # precisely when there is nothing below — so it is removed
                # before the positive one is looked for. That needle is
                # hand-typed and it is the safe direction to be wrong in: if
                # the negation is reworded this guard goes RED over a body
                # that is fine, rather than green over one that is not.
                if python3 -c '
import re, sys
flat = open(sys.argv[1], encoding="utf-8").read()
flat = re.sub(r"\b(is|are) not listed below", "", flat)
sys.exit(0 if re.search(r"listed below|below was checked", flat) else 1)
' "$out/flat" && ! grep -qE '^- `' "$out/body"; then
                    r_below="$r_below $cell"
                fi

                # "and nothing else" is exclusive or it is not a claim.
                if grep -qF -- 'and nothing else' "$out/flat" \
                   && grep -qF -- 'moved too' "$out/flat"; then
                    r_only="$r_only $cell"
                fi
                if grep -qF -- 'SHAPE stored in `skills.lock`, and nothing' "$out/flat" \
                   && grep -qF -- '**advanced**' "$out/flat"; then
                    r_only="$r_only $cell(shape)"
                fi

                # No artifact presents a partial command as a complete one.
                # The body quotes the generator's remediation line for the
                # whole, and names its own additions as additions.
                if grep -qF -- 'whole of it' "$out/flat"; then
                    r_whole="$r_whole $cell"
                fi
                if [[ "$reason" == "format" ]] && $advancing \
                   && ! grep -qF -- "--repin-source 'org/src@'" "$out/flat"; then
                    r_whole="$r_whole $cell(addition unnamed)"
                fi
                # AND NAMED COMPLETELY. A command the body says this run RAN
                # has to be one that would run: the generator looks for a
                # source's clone at the sibling ../<repo-name> beside --repo
                # and stops at "no checkout at ..." when it is not there, so a
                # reconstruction carrying the --repin-source additions alone
                # can fail before it writes. Incomplete rather than false,
                # which is the shape the "whole of it" fix left behind.
                #
                # Keyed off the CELL, not off a sentence. The first cut
                # selected cells by grepping the artifact for "half of the
                # command this PR ran" — a hand copy of the claim's own
                # opening, so rewording the claim silently deselected every
                # cell and the check passed over a body that named no
                # --source-repo at all. Measured: rewording that clause to
                # "SHAPE half of what this PR ran" and dropping the flag left
                # test_bump_pr_claims_cross_product at 14 passed / 0 failed.
                # `format` + advancing is the condition claim_holds uses to
                # emit repro_shape_half, and it is what the sibling check
                # above already keys on.
                if [[ "$reason" == "format" ]] && $advancing \
                   && ! grep -qF -- "--source-repo 'org/src=" "$out/flat"; then
                    r_whole="$r_whole $cell(addition incomplete)"
                fi

                # A QUANTIFIED CLAIM ABOUT SCOPED QUESTIONS NAMES THE LIST IT
                # RANGES OVER. Same shape as "and nothing else" beside "moved
                # too", one axis over: the federated header used to say EVERY
                # source was put its own scoped question, and two paragraphs
                # later the same body said one was not — the self-named entry,
                # which gets no line in that list and no question.
                #
                # THE RESTRICTION IS THE INVARIANT, which is why this no longer
                # pairs a quantifier against a denial. Matching the denial too
                # made the guard an approximation of one sentence: it read
                # `(Each|Every)( [a-z]+)? was put its`, whose single optional
                # word cannot span "Each federated source was put its OWN" —
                # measured, that restores the unrestricted claim over a body
                # that still says one source's question "was not put", at
                # 14 passed / 0 failed here and 681 passed / 0 failed on the
                # full gate. It also saw none of the three OTHER unrestricted
                # quantifiers in the same artifact ("was asked once per source",
                # "One scoped question per source"), which are denied by that
                # same paragraph in exactly the same way.
                #
                # So the rule is the property itself: a sentence that puts a
                # universal quantifier beside the scoped question has to say
                # WHICH sources — and the only list a reader can check is the
                # one printed below it, which r_below above proves is there.
                if ! python3 -c '
import re, sys
prose = open(sys.argv[1], encoding="utf-8").read()
for sentence in re.split(r"(?<=[.!?:])\s+", prose):
    flat = " ".join(sentence.split())
    if not re.search(r"--check-current --only|scoped question", flat):
        continue
    if not re.search(r"\b(each|every)\b|\b(once|one)\b[^.]{0,40}\bper[- ]source\b",
                     flat, re.I):
        continue
    if "listed below" not in flat:
        sys.exit(1)
' "$out/prose"; then
                    r_each="$r_each $cell"
                fi

                # `unchanged` is a VERDICT and `not asked` is the absence of
                # one. The lock and the drift set are identical in those two
                # columns; what separates them is whether anything could ask.
                if [[ "$fed" == "unchanged" || "$fed" == "not_asked" || "$fed" == "self_named_quiet" ]]; then
                    if [[ "$scoped" == "true" ]]; then
                        grep -qF -- '**unchanged**' "$out/body" || r_label="$r_label $cell"
                        grep -qF -- '**not asked**' "$out/body" && r_label="$r_label $cell(both)"
                    else
                        grep -qF -- '**not asked**' "$out/body" || r_label="$r_label $cell"
                        grep -qF -- '**unchanged**' "$out/body" && r_label="$r_label $cell(both)"
                    fi
                fi

                # CLOSURE. Every artifact is exactly the claims it emitted,
                # in order, with whitespace between them — so a sentence typed
                # into the composer, where no condition governs it, is a
                # residue this cannot explain.
                if ! python3 -c '
import sys
whole = open(sys.argv[1], encoding="utf-8").read()
parts = open(sys.argv[2], "rb").read().decode("utf-8").split("\0")[:-1]
cursor = 0
for part in parts:
    found = whole.find(part, cursor)
    if found < 0:
        sys.exit("claim not found in artifact: %r" % part[:60])
    whole = whole[:found] + whole[found + len(part):]
    cursor = found
if whole.strip():
    sys.exit("text outside every claim: %r" % whole.strip()[:120])
' "$out/all" "$out/parts.bin" 2>"$out/closure.err"; then
                    r_closure="$r_closure $cell($(head -1 "$out/closure.err"))"
                fi
              done
            done
        done
    done

    # 56 run states, each under four removal states (#488): nothing dropped,
    # a reviewed drop, an unreviewed drop, and one of each.
    if [[ $rendered -eq 104 && $refused -eq 120 ]]; then
        pass "claims: the cross product is 224 cells — 104 that produce an artifact, 120 that cannot"
    else
        fail "claims: the cross product is 224 cells — 104 that produce an artifact, 120 that cannot (got $rendered / $refused)"
    fi
    [[ -z "$r_reach" ]] && pass "claims: every cell produces exactly what its run state allows" \
        || fail "claims: every cell produces exactly what its run state allows —$r_reach"
    [[ -z "$r_scoped" ]] && pass "claims: a run with no scoped flags never names one" \
        || fail "claims: a run with no scoped flags never names one —$r_scoped"
    [[ -z "$r_held" ]] && pass "claims: a held pin is never announced as a move" \
        || fail "claims: a held pin is never announced as a move —$r_held"
    [[ -z "$r_advance" ]] && pass "claims: nothing says a source advanced on a run where none did" \
        || fail "claims: nothing says a source advanced on a run where none did —$r_advance"
    [[ -z "$r_below" ]] && pass "claims: a body that points below has something listed below" \
        || fail "claims: a body that points below has something listed below —$r_below"
    [[ -z "$r_only" ]] && pass "claims: 'and nothing else' never sits beside a second thing moving" \
        || fail "claims: 'and nothing else' never sits beside a second thing moving —$r_only"
    [[ -z "$r_whole" ]] && pass "claims: no body presents a partial command as the whole one" \
        || fail "claims: no body presents a partial command as the whole one —$r_whole"
    [[ -z "$r_each" ]] && pass "claims: a quantified claim about scoped questions names the list it ranges over" \
        || fail "claims: a quantified claim about scoped questions names the list it ranges over —$r_each"
    [[ -z "$r_label" ]] && pass "claims: a source is labelled with the verdict this run actually got" \
        || fail "claims: a source is labelled with the verdict this run actually got —$r_label"
    [[ -z "$r_closure" ]] && pass "claims: every artifact is exactly its claims plus whitespace" \
        || fail "claims: every artifact is exactly its claims plus whitespace —$r_closure"

    # NO DEAD SENTENCES. The registry is read off the library, so this cannot
    # drift into a hand-maintained list: a claim no cell can reach is either
    # unreachable prose or a condition nobody can satisfy, and both are the
    # thing this lane is about.
    local registered emitted missing
    # `|| true` because this suite runs under `set -e`: a grep that matched
    # nothing would take the WHOLE run down with it, Results line and all,
    # instead of failing the vacuity guard below — which is the isolation
    # failure this file's own header is about.
    registered=$(grep -oE '^claim_text_[a-z0-9_]+' "$claims" | sed 's/^claim_text_//' | sort -u || true)
    emitted=$(sort -u "$dir/all-claims.txt" | grep -v '^$' || true)
    missing=$(comm -23 <(printf '%s\n' "$registered") <(printf '%s\n' "$emitted") | tr '\n' ' ')
    if [[ -z "${missing// /}" ]]; then
        pass "claims: every sentence the library registers is reachable from some run"
    else
        fail "claims: every sentence the library registers is reachable from some run — never emitted: $missing"
    fi
    if [[ $(printf '%s\n' "$registered" | wc -l) -ge 40 ]]; then
        pass "claims: the sentence list came off the library, and it is not empty"
    else
        fail "claims: the sentence list came off the library, and it is not empty"
    fi
}

# ── Test 8h3e: a scoped question that cannot be answered at all ───────────
#
# The branch between "this source drifted" and "acting on a question nobody
# answered", and it had no fixture: every other federated test drives either
# the FAILED path or the degrade. It is the landing place for a bad --only
# value, an unreadable source checkout, and any refusal the generator makes
# about the lock — so a run that read a non-zero exit as drift would re-pin a
# consumer on the strength of an error.
#
# Reached here through an unresolvable SOURCE pin, which is the shape that
# needs no cooperation from the generator's argument handling: the scoped
# question is well formed and the answer is ERROR: rather than FAILED:.
test_bump_scoped_question_unanswerable() {
    echo ""
    echo "=== Test: bump-consumer-locks.sh (a scoped question with no answer) ==="

    local root="$TEST_DIR/bare-scopederr"
    local work="$TEST_DIR/work/bumporg-repo-scopederr"
    rm -rf "$root" "$work"
    mkdir -p "$root/bumporg_repo-scopederr" "$work"
    git init --bare --initial-branch=main "$root/bumporg_repo-scopederr" >/dev/null 2>&1
    git init --initial-branch=main "$work" >/dev/null 2>&1
    cd "$work"
    git config commit.gpgsign false
    git remote add origin "$root/bumporg_repo-scopederr"
    echo "# repo-scopederr" > README.md
    # Seeded and FILLED at a real source ref, then the source pin is rewritten
    # to a commit no repository has. The digests stay the true ones, so the
    # only thing wrong with this fixture is the one thing under test — the same
    # discipline strip_digest_labels uses.
    seed_bump_lock skills.lock "bumporg/agentskills" "$BUMP_REF_OLD" "$BUMP_SRC_REF"
    python3 -c '
import json, sys
path = sys.argv[1]
with open(path, encoding="utf-8") as handle:
    doc = json.load(handle)
doc["sources"][0]["ref"] = "7777777777777777777777777777777777777777"
with open(path, "w", encoding="utf-8") as handle:
    handle.write(json.dumps(doc, indent=2, ensure_ascii=False) + "\n")
' skills.lock
    git add -A
    git commit -m "init" >/dev/null 2>&1
    git push origin HEAD:main >/dev/null 2>&1
    cd "$REPO_ROOT"

    BUMP_BARE_DIR_FOR_RUN="$root" run_bump "$TEST_DIR/bump-scopederr.txt"
    unset BUMP_BARE_DIR_FOR_RUN
    local log="$TEST_DIR/bump-scopederr.txt"

    assert_contains "$log" "could not decide whether skills.lock's bumporg/cms-platform source is current" \
        "unanswerable scope: reported as a failure to decide, naming the source it was about"
    assert_contains "$log" "cannot resolve ref" \
        "unanswerable scope: the generator's own reason survives into the report"
    assert_contains "$log" "1 failed" \
        "unanswerable scope: counted, so the scheduled run goes red"
    assert_not_contains "$log" "federated sources whose pins this re-pin advances" \
        "unanswerable scope: a non-zero exit is not read as drift"
    # The PRIMARY is stale here, so a run that fell through would have plenty
    # to re-pin. Nothing does.
    if [[ -z "$(git -C "$root/bumporg_repo-scopederr" rev-parse --verify -q \
                refs/heads/skills-lock-bump/update 2>/dev/null || true)" ]]; then
        pass "unanswerable scope: nothing is written, though the primary is stale"
    else
        fail "unanswerable scope: nothing is written, though the primary is stale"
    fi

    rm -rf "$root" "$work"
}

# ── Test 8h3d: ONE of the two scoped flags missing, either one ────────────
#
# The script's own comment makes "BOTH, OR NEITHER" load-bearing — a scoped
# question with no way to act on it is the report-only behaviour this script
# already had, and acting without the scoped question is the fleet-wide
# over-advance ADR 0009 exists to prevent. Stripping both flags together, which
# is the only shape the degrade test had, cannot exercise that: a run that set
# FED_ADVANCE_AVAILABLE per flag would degrade identically. These two are the
# shapes that would notice, and they are reachable — the flags land in
# agentskills in one PR but a rollback, a partial revert or a pinned checkout
# can leave either alone.
test_bump_generator_with_one_scoped_flag() {
    echo ""
    echo "=== Test: bump-consumer-locks.sh (one scoped flag present, one missing) ==="

    # EACH STAND-IN IS NAMED IN FULL, never assembled from $which. An
    # interpolated path is a name no reader and no checker can resolve back to
    # a file: the stub inventory's "listed but never built" direction had to
    # skip any listed name sharing an interpolated prefix, which made
    # generator-missing-only.py and generator-missing-repin-source.py vouch
    # for each other. Measured before this: dropping repin-source from this
    # loop left its stand-in listed in the inventory, built by nothing, and
    # test_bump_stub_generator_parity at 12 passed / 0 failed.
    local spec which gen log
    for spec in "only=$TEST_DIR/generator-missing-only.py" \
                "repin-source=$TEST_DIR/generator-missing-repin-source.py"; do
        which="${spec%%=*}"
        gen="${spec#*=}"
        write_stub_generator "$gen"
        if ! python3 "$TEST_DIR/strip-scoped-flags.py" "$gen" "$which"; then
            fail "one flag ($which): could not strip just that flag"
            continue
        fi
        # The fixture is a PARTIAL strip or it is nothing: the named flag gone
        # from --help, the other one still there. Without both halves this
        # would be the both-missing test wearing a different name.
        if python3 "$gen" --help 2>&1 | grep -q -- "--$which"; then
            fail "one flag ($which): --$which is still advertised by the stripped stub"
        else
            pass "one flag ($which): --$which is gone from the stripped stub"
        fi
        local kept; [[ "$which" == "only" ]] && kept="--repin-source" || kept="--only"
        if python3 "$gen" --help 2>&1 | grep -q -- "$kept"; then
            pass "one flag ($which): $kept is still there, so this is a partial strip"
        else
            fail "one flag ($which): $kept is still there, so this is a partial strip"
        fi

        log="$TEST_DIR/bump-onemissing-$which.txt"
        BUMP_GENERATOR_FOR_RUN="$gen" run_bump "$log" --dry-run
        unset BUMP_GENERATOR_FOR_RUN

        # Exactly ONE probe warning: the pair degrades together, but each probe
        # reports only its own flag. Both warnings would mean the probes are
        # not independent; none would mean the gate armed on half a capability.
        local warnings
        warnings=$(grep -c "this run cannot" "$log" || true)
        if [[ "$warnings" == "1" ]]; then
            pass "one flag ($which): exactly one probe reports a shortfall"
        else
            fail "one flag ($which): exactly one probe reports a shortfall — got $warnings"
        fi
        # DEGRADE, never ground the run. Exit 2 is "refused before any repo was
        # touched", which is what a hard probe would produce; this fleet
        # fixture always ends 1 because repo-error cannot be assessed.
        if [[ $BUMP_EXIT -ne 2 ]]; then
            pass "one flag ($which): the run is not grounded"
        else
            fail "one flag ($which): the run is not grounded (exit 2)"
        fi
        assert_not_contains "$log" "federated sources whose pins this re-pin advances" \
            "one flag ($which): no federated pin is advanced on half a capability"
        # And no argparse rejection reaches the log, which is what would happen
        # if the gate armed and then passed the flag that is missing.
        assert_not_contains "$log" "unrecognized arguments" \
            "one flag ($which): the missing flag is never passed"

        # ── THE HALF-CAPABILITY RUN IS THE ONE THAT NOTICES a sentence
        #    written as if the gate were one flag. `FED_ADVANCE_AVAILABLE`
        #    goes false when EITHER probe fails, so on this generator every
        #    degraded sentence naming one conjunct as the reason is FALSE
        #    about the flag it names — and it contradicts this same run's
        #    annotation, which named the other one.
        #
        #    Measured before this lane asserted anything: with `--only`
        #    present and `--repin-source` stripped, the per-repo annotation
        #    read "this generator cannot say whether a FEDERATED source has
        #    moved with it" and the PR body of the same run read "The
        #    generator this run used has no `--check-current --only
        #    <registry>`". It had both.
        #
        #    The needle is the library's own SCOPED_FLAG_PAIR, read out of
        #    the file rather than re-typed, so a reworded pair cannot leave a
        #    guard matching a string nothing prints.
        local pair
        pair="$(scoped_flag_pair)"
        assert_prose_contains "$log" "has no $pair pair" \
            "one flag ($which): the degraded annotation names the PAIR, which is what this run established"
        assert_prose_omits "$log" "this generator cannot say whether a FEDERATED source has moved with it" \
            "one flag ($which): and not one conjunct it does not establish"
    done
}

# ── Test 8h4a: a flag whose name merely BEGINS --only is not --only ───────
#
# THE FALSE POSITIVE the capability probe exists to close, and it lands on this
# suite's own negative control. `grep -q -- '--only'` over --help matches any
# longer flag beginning with those characters, and argparse's default
# `allow_abbrev=True` then accepts `--only <registry>` as an unambiguous prefix
# abbreviation of that other flag — so the gate arms, the "scoped" question is
# silently an UNSCOPED one, and its FAILED: for a primary-only drift is read as
# source drift. The lock that must not move is the measurement: this fixture's
# source is content-CURRENT but pinned behind its own HEAD, so "left alone" and
# "advanced to HEAD" are different bytes.
test_bump_only_prefix_flag() {
    echo ""
    echo "=== Test: bump-consumer-locks.sh (a flag that only looks like --only) ==="

    local root="$TEST_DIR/bare-onlypfx"
    local work="$TEST_DIR/work/bumporg-repo-onlypfx"
    rm -rf "$root" "$work"
    mkdir -p "$root/bumporg_repo-onlypfx" "$work"
    git init --bare --initial-branch=main "$root/bumporg_repo-onlypfx" >/dev/null 2>&1
    git init --initial-branch=main "$work" >/dev/null 2>&1
    cd "$work"
    git config commit.gpgsign false
    git remote add origin "$root/bumporg_repo-onlypfx"
    echo "# repo-onlypfx" > README.md
    # repo-federated's shape: stale primary, source content-current and pinned
    # behind its own HEAD.
    seed_bump_lock skills.lock "bumporg/agentskills" "$BUMP_REF_OLD" "$BUMP_SRC_CONTENT"
    git add -A
    git commit -m "init" >/dev/null 2>&1
    git push origin HEAD:main >/dev/null 2>&1
    cd "$REPO_ROOT"

    local gen="$TEST_DIR/generator-only-bundles.py"
    write_stub_generator "$gen"
    if ! python3 "$TEST_DIR/only-bundles-stub.py" "$gen"; then
        fail "only-prefix: could not build the --only-bundles stub"
        rm -rf "$root" "$work"
        return
    fi
    # The fixture's two load-bearing properties, verified before the run so a
    # PASS below cannot come from a stub that failed to be built.
    if python3 "$gen" --help 2>&1 | grep -q -- '--only'; then
        pass "only-prefix: --help still contains the characters a substring probe matched"
    else
        fail "only-prefix: --help still contains the characters a substring probe matched"
    fi
    if python3 "$gen" --only x --check-current -o "$work/skills.lock" 2>&1 \
       | grep -q -- 'unrecognized arguments'; then
        fail "only-prefix: argparse swallows --only as a prefix abbreviation"
    else
        pass "only-prefix: argparse swallows --only as a prefix abbreviation"
    fi

    BUMP_BARE_DIR_FOR_RUN="$root" BUMP_GENERATOR_FOR_RUN="$gen" \
        run_bump "$TEST_DIR/bump-onlypfx.txt"
    unset BUMP_BARE_DIR_FOR_RUN BUMP_GENERATOR_FOR_RUN
    local log="$TEST_DIR/bump-onlypfx.txt"

    assert_contains "$log" "has no '--check-current --only <REGISTRY>'" \
        "only-prefix: the missing gate primitive is announced, not inferred from a substring"
    assert_not_contains "$log" "federated sources whose pins this re-pin advances" \
        "only-prefix: no federated pin is advanced on a question that was never scoped"
    local after="$TEST_DIR/onlypfx-after.lock"
    git -C "$root/bumporg_repo-onlypfx" show \
        "refs/heads/skills-lock-bump/update:skills.lock" > "$after" 2>/dev/null || : > "$after"
    if [[ "$(lock_source_ref_of "$after" bumporg/cms-platform)" == "$BUMP_SRC_CONTENT" ]]; then
        pass "only-prefix: the federated pin is exactly where it was"
    else
        fail "only-prefix: the federated pin is exactly where it was — got $(lock_source_ref_of "$after" bumporg/cms-platform)"
    fi
    if [[ "$(lock_field_of "$after" ref)" == "$BUMP_REF_HEAD" ]]; then
        pass "only-prefix: the stale primary is still re-pinned, so the degrade cost nothing else"
    else
        fail "only-prefix: the stale primary is still re-pinned — got $(lock_field_of "$after" ref)"
    fi

    rm -rf "$root" "$work"
}

# ── Test 8h4b: a failure report quotes the line that says what went wrong ─
#
# argparse writes its `usage:` banner on the FIRST line and
# `<prog>: error: ...` on the LAST, so `head -1` on a rejected argument reports
# the one line of that output which says nothing — and a scheduled run then
# goes red every night with a message nobody can act on. Commit 6744fcf fixed
# exactly this in the sweep; the federated work reintroduced it on newly
# reachable paths, so the extraction is a helper now and every generator-output
# failure report goes through it.
#
# Driven through the PRIMARY currency question, which is the one path a
# generator can reject an argument on while still advertising `--repin` and so
# clearing this script's only hard probe.
test_bump_generator_error_line() {
    echo ""
    echo "=== Test: bump-consumer-locks.sh (which line of a rejection is reported) ==="

    local root="$TEST_DIR/bare-errline"
    local work="$TEST_DIR/work/bumporg-repo-errline"
    rm -rf "$root" "$work"
    mkdir -p "$root/bumporg_repo-errline" "$work"
    git init --bare --initial-branch=main "$root/bumporg_repo-errline" >/dev/null 2>&1
    git init --initial-branch=main "$work" >/dev/null 2>&1
    cd "$work"
    git config commit.gpgsign false
    git remote add origin "$root/bumporg_repo-errline"
    echo "# repo-errline" > README.md
    seed_bump_lock skills.lock "bumporg/agentskills" "$BUMP_REF_OLD"
    git add -A
    git commit -m "init" >/dev/null 2>&1
    git push origin HEAD:main >/dev/null 2>&1
    cd "$REPO_ROOT"

    # Advertises --repin, so the hard probe passes, and then rejects an
    # argument the way argparse does: banner first, reason last, on stderr.
    local gen="$TEST_DIR/generator-errline.py"
    cat > "$gen" <<'ERRLINE'
#!/usr/bin/env python3
"""--repin is advertised; --check-current rejects an argument, argparse-style."""
import sys

if "--help" in sys.argv:
    print("usage: gen.py [-h] [--check-current] [--check-format] [--repin]")
    sys.exit(0)
if "--check-current" in sys.argv:
    sys.stderr.write("usage: gen.py [-h] [--check-current] [--check-format] [--repin]\n")
    sys.stderr.write("gen.py: error: unrecognized arguments: --check-current\n")
    sys.exit(2)
sys.exit("this generator must never be asked for anything else")
ERRLINE

    BUMP_BARE_DIR_FOR_RUN="$root" BUMP_GENERATOR_FOR_RUN="$gen" \
        run_bump "$TEST_DIR/bump-errline.txt"
    unset BUMP_BARE_DIR_FOR_RUN BUMP_GENERATOR_FOR_RUN
    local log="$TEST_DIR/bump-errline.txt"

    assert_contains "$log" "could not decide whether skills.lock is current — gen.py: error: unrecognized arguments" \
        "error line: the reported line is the one that says what went wrong"
    assert_scoped_probe_warnings "$log" 2 \
        "error line: both soft federated probes degraded, one warning each"
    assert_not_contains "$log" "current — usage:" \
        "error line: the usage banner is not what the failure quotes"
    assert_contains "$log" "1 failed" \
        "error line: still a counted failure, so the scheduled run goes red"
    if [[ -z "$(git -C "$root/bumporg_repo-errline" rev-parse --verify -q \
                refs/heads/skills-lock-bump/update 2>/dev/null || true)" ]]; then
        pass "error line: nothing is re-pinned on an answer nobody got"
    else
        fail "error line: nothing is re-pinned on an answer nobody got"
    fi

    rm -rf "$root" "$work"
}

# ── Test 8h6b: which HALF a failure names, when either could be blamed ────
#
# A failure report that names the wrong half sends its reader to the wrong
# repository, and on a degraded run the two halves are answered by the SAME
# generator call — so the report is a choice, not an observation.
#
# THE DEFECT THIS HOLDS SHUT. The degraded federated check was moved out of the
# `current_exit -eq 0` branch so that a stale-primary consumer would still get
# its "nothing here was verified" annotation. That hoist put a combined
# `--check-current` in front of a lock whose PRIMARY question had already come
# back unanswerable, and the combined call returns the SAME primary-side error
# — which that path reports as "could not read this lock's federated half".
# Measured on the shape below: the unresolvable ref is the primary's, in the
# primary's checkout, and the lock's federated half is intact and readable.
#
# Two fixtures in one run, because only the pair pins the attribution down. A
# script that always blamed the primary would pass the first assertion and fail
# the second; one that always blamed the federated half does the reverse.
#   * repo-badprim  — a federated lock whose PRIMARY pin no registry contains
#   * repo-badsrc   — a federated lock whose SOURCE pin its registry does not
#                     contain, with the primary perfectly readable
test_bump_which_half_could_not_be_read() {
    echo ""
    echo "=== Test: bump-consumer-locks.sh (which half a failure names) ==="

    local root="$TEST_DIR/bare-halves"
    local work
    rm -rf "$root"
    mkdir -p "$root/bumporg_repo-badprim" "$root/bumporg_repo-badsrc"

    local name
    for name in repo-badprim repo-badsrc; do
        work="$TEST_DIR/work/bumporg-$name"
        rm -rf "$work"; mkdir -p "$work"
        git init --bare --initial-branch=main "$root/bumporg_$name" >/dev/null 2>&1
        git init --initial-branch=main "$work" >/dev/null 2>&1
        cd "$work"
        git config commit.gpgsign false
        git remote add origin "$root/bumporg_$name"
        echo "# $name" > README.md
        if [[ "$name" == "repo-badprim" ]]; then
            # Primary unreadable, source at a ref its own registry really has.
            seed_bump_lock skills.lock "bumporg/agentskills" \
                "9999999999999999999999999999999999999999" "$BUMP_SRC_REF" nofill
        else
            # Primary readable, source pinned at a ref cms-platform never had.
            seed_bump_lock skills.lock "bumporg/agentskills" \
                "$BUMP_REF_OLD" "8888888888888888888888888888888888888888" nofill
        fi
        git add -A
        git commit -m "init" >/dev/null 2>&1
        git push origin HEAD:main >/dev/null 2>&1
        cd "$REPO_ROOT"
    done

    # DEGRADED, because that is the only mode in which one generator call has
    # to answer for both halves. With the scoped flags present the two
    # questions are separate and the attribution is free.
    local gen="$TEST_DIR/generator-degraded-halves.py"
    write_stub_generator "$gen"
    if ! python3 "$TEST_DIR/strip-scoped-flags.py" "$gen"; then
        fail "halves: could not strip the stub's federated flags"
        rm -rf "$root"; return
    fi
    if python3 "$gen" --help 2>&1 | grep -q -- '--only'; then
        fail "halves: --only is still advertised by the stripped stub"
        rm -rf "$root"; return
    else
        pass "halves: the stripped stub no longer advertises --only"
    fi

    BUMP_BARE_DIR_FOR_RUN="$root" BUMP_GENERATOR_FOR_RUN="$gen" \
        run_bump "$TEST_DIR/bump-halves.txt"
    unset BUMP_BARE_DIR_FOR_RUN BUMP_GENERATOR_FOR_RUN
    local log="$TEST_DIR/bump-halves.txt"

    # Each repo's own line, isolated, so one repo's message cannot satisfy an
    # assertion about the other.
    local prim src
    prim=$(grep -F 'bumporg/repo-badprim:' "$log" || true)
    src=$(grep -F 'bumporg/repo-badsrc:' "$log" || true)

    if grep -qF 'could not decide whether skills.lock is current' <<< "$prim"; then
        pass "halves: an unreadable PRIMARY is reported as the primary question failing"
    else
        fail "halves: an unreadable PRIMARY is reported as the primary question failing — got '${prim:-no line at all}'"
    fi
    if grep -qF "could not read this lock's federated half" <<< "$prim"; then
        fail "halves: and never as the federated half — got '$prim'"
    else
        pass "halves: and never as the federated half"
    fi
    if grep -qF "could not read this lock's federated half" <<< "$src"; then
        pass "halves: an unreadable SOURCE is still reported as the federated half"
    else
        fail "halves: an unreadable SOURCE is still reported as the federated half — got '${src:-no line at all}'"
    fi

    # Both are counted failures and neither is re-pinned: "cannot say" is never
    # a licence to write a consumer's lock.
    assert_contains "$log" "2 failed" "halves: both are counted failures, so the run goes red"
    for name in repo-badprim repo-badsrc; do
        if [[ -z "$(git -C "$root/bumporg_$name" rev-parse --verify -q \
                    refs/heads/skills-lock-bump/update 2>/dev/null || true)" ]]; then
            pass "halves: nothing is pushed to $name"
        else
            fail "halves: nothing is pushed to $name"
        fi
    done

    rm -rf "$root"
}

# ── Test 8h5: a degraded run's PR body says only what it asked ────────────
#
# THE WORST OUTPUT THIS SCRIPT HAS, and it was reachable on exactly the window
# the two soft probes exist to survive. With a generator predating `--only`,
# `fed_drifted_regs` is empty for every consumer — and the first cut branched
# the federated disclosure on that emptiness alone, so a degraded run's PR body
# claimed each source "was put its own `--check-current --only <registry>`
# question and answered that its bundles have not moved" and labelled it
# **unchanged**. Both halves false: no such question exists on that generator,
# and this fixture's source HAS moved.
#
# The fixture is repo-fed-stale's shape (both halves moved) in a bare dir of its
# own. Both halves matter: the stale PRIMARY is the only reason a degraded run
# opens a PR here at all, and the moved SOURCE is what makes "unchanged" a
# checkable falsehood rather than an accidental truth.
test_bump_degraded_federated_body() {
    echo ""
    echo "=== Test: bump-consumer-locks.sh (what a degraded run discloses) ==="

    local root="$TEST_DIR/bare-degradedfed"
    local work="$TEST_DIR/work/bumporg-repo-degraded-fed"
    rm -rf "$root" "$work"
    mkdir -p "$root/bumporg_repo-degraded-fed" "$work"
    git init --bare --initial-branch=main "$root/bumporg_repo-degraded-fed" >/dev/null 2>&1
    git init --initial-branch=main "$work" >/dev/null 2>&1
    cd "$work"
    git config commit.gpgsign false
    git remote add origin "$root/bumporg_repo-degraded-fed"
    echo "# repo-degraded-fed" > README.md
    seed_bump_lock skills.lock "bumporg/agentskills" "$BUMP_REF_OLD" "$BUMP_SRC_REF"
    git add -A
    git commit -m "init" >/dev/null 2>&1
    git push origin HEAD:main >/dev/null 2>&1
    cd "$REPO_ROOT"

    local gen="$TEST_DIR/generator-degraded-fed.py"
    write_stub_generator "$gen"
    if ! python3 "$TEST_DIR/strip-scoped-flags.py" "$gen"; then
        fail "degraded body: could not strip the stub's federated flags"
        rm -rf "$root" "$work"
        return
    fi
    # The strip is the fixture, so it is verified before anything is asserted
    # about the run — a strip that matched nothing would leave the ORDINARY
    # path under test while this function reported on the degraded one.
    if python3 "$gen" --help 2>&1 | grep -q -- '--only'; then
        fail "degraded body: --only is still advertised by the stripped stub"
    else
        pass "degraded body: the stripped stub no longer advertises --only"
    fi

    BUMP_BARE_DIR_FOR_RUN="$root" BUMP_GENERATOR_FOR_RUN="$gen" \
        run_bump "$TEST_DIR/bump-degradedfed.txt"
    unset BUMP_BARE_DIR_FOR_RUN BUMP_GENERATOR_FOR_RUN
    local log="$TEST_DIR/bump-degradedfed.txt"
    local body="$BUMP_PR_BODY_DIR/bumporg_repo-degraded-fed.body"

    if [[ -s "$body" ]]; then
        pass "degraded body: the stale primary still gets its PR"
    else
        fail "degraded body: the stale primary still gets its PR"
        rm -rf "$root" "$work"
        return
    fi
    # The two sentences that were false. Asserted as absences AND as a
    # presence, because deleting the disclosure entirely would satisfy the
    # absences alone.
    assert_prose_omits "$body" "answered that its bundles have not moved" \
        "degraded body: no claim that a scoped question was asked and answered"
    assert_not_contains "$body" "**unchanged**" \
        "degraded body: a source this run never asked about is not labelled unchanged"
    assert_prose_contains "$body" "**Federated sources keep their pins, and this run could not ask whether they should.**" \
        "degraded body: says the question could not be put"
    assert_contains "$body" "**not asked**" \
        "degraded body: each pin carries the only verdict this run has for it"
    assert_contains "$body" "bumporg/cms-platform@${BUMP_SRC_REF:0:7}" \
        "degraded body: names the pin the lock keeps"
    # The annotation for the OTHER half of the degraded population. It used to
    # live inside the primary-is-current branch, so the repos that actually
    # open a PR in degraded mode — these — got no annotation at all, which is
    # where the body above is read. Its wording is asserted whole, `::warning::`
    # included: log() writes to stdout and a green nightly's stdout is read by
    # nobody, so splitting the prefix off would let this pass on the two probe
    # warnings alone.
    assert_prose_contains "$log" "::warning::bumporg/repo-degraded-fed: the primary has moved, and this run did not ask whether a FEDERATED source has moved with it — this generator has no $(scoped_flag_pair) pair" \
        "degraded body: a drifted primary does not silence the federated annotation"
    assert_not_contains "$log" "::warning::bumporg/repo-degraded-fed: a FEDERATED source has moved on since the ref" \
        "degraded body: and it does not claim to know which half moved"
    # THE ARM WHERE THE REMEDY IS ACTIONABLE. This lock names a source that is
    # not its own primary registry, so an updated checkout really would put
    # one scoped question about it — which is what makes the other arm, in
    # test_bump_degraded_self_federating_lock, a branch rather than a deletion.
    assert_prose_contains "$log" "Every federated pin here is carried through unverified. $(degraded_fed_remedy_text 1 bumporg/cms-platform)" \
        "degraded body: and the remedy is offered where it would actually yield a question"
    # And the pin really is kept — the body would be true of a run that
    # advanced it and said nothing, so the lock is read as well.
    local after="$TEST_DIR/degradedfed-after.lock"
    git -C "$root/bumporg_repo-degraded-fed" show \
        "refs/heads/skills-lock-bump/update:skills.lock" > "$after" 2>/dev/null || : > "$after"
    if [[ "$(lock_source_ref_of "$after" bumporg/cms-platform)" == "$BUMP_SRC_REF" ]]; then
        pass "degraded body: the federated pin is carried through, not advanced"
    else
        fail "degraded body: the federated pin is carried through — got $(lock_source_ref_of "$after" bumporg/cms-platform)"
    fi

    rm -rf "$root" "$work"
}

# ── Test 8h4: "cannot tell" is not "the digests are bad" ──────────────────
#
# --check-format exits 1 for a malformed lock AND for a lock it could not read
# at all — a missing file, unparseable JSON — exactly as --check-current exits
# 1 both for real drift and for an unresolvable ref. Measured against the real
# generator: `--check-format -o <missing>` prints `ERROR: ... does not exist`
# and exits 1, byte-identical in exit code to the FAILED: case. So the gate
# must branch on the flag's own verdict, never on the exit code, or a run that
# merely lost sight of a lock would rewrite it — the same mistake the
# --check-current branch already refuses to make, and the reason this fixture
# exists rather than being assumed from that one.
test_bump_format_check_unreadable() {
    echo ""
    echo "=== Test: bump-consumer-locks.sh (the shape question cannot be answered) ==="

    local root="$TEST_DIR/bare-formaterr"
    local work="$TEST_DIR/work/bumporg-repo-format-error"
    rm -rf "$root" "$work"
    mkdir -p "$root/bumporg_repo-format-error" "$work"
    git init --bare --initial-branch=main "$root/bumporg_repo-format-error" >/dev/null 2>&1
    git init --initial-branch=main "$work" >/dev/null 2>&1
    cd "$work"
    git config commit.gpgsign false
    git remote add origin "$root/bumporg_repo-format-error"
    echo "# repo-format-error" > README.md
    # Content-current and bare, i.e. the exact shape that SHOULD be re-pinned.
    # That is what makes this a real test of the verdict check: the only thing
    # standing between this lock and a rewrite is the ERROR:/FAILED: split.
    seed_bump_lock skills.lock "bumporg/agentskills" "$BUMP_REF_CONTENT"
    strip_digest_labels skills.lock
    git add -A
    git commit -m "init" >/dev/null 2>&1
    git push origin HEAD:main >/dev/null 2>&1
    cd "$REPO_ROOT"

    # Advertises the flag, so the probe arms the gate, then cannot answer it.
    local gen="$TEST_DIR/generator-format-error.py"
    cat > "$gen" <<'FORMATERR'
#!/usr/bin/env python3
"""--check-format is present but can only report that it could not tell."""
import argparse
import sys

parser = argparse.ArgumentParser()
parser.add_argument("--check-current", action="store_true")
parser.add_argument("--check-format", action="store_true")
parser.add_argument("--repin", action="store_true")
parser.add_argument("--repo")
parser.add_argument("--ref")
parser.add_argument("--source-repo", action="append", default=[])
parser.add_argument("-o", "--output", required=True)
args = parser.parse_args()
if args.check_format:
    print("ERROR: %s is not valid JSON" % args.output)
    sys.exit(1)
if args.repin:
    sys.exit("this generator must never be asked to re-pin")
sys.exit(0)
FORMATERR

    BUMP_BARE_DIR_FOR_RUN="$root" BUMP_GENERATOR_FOR_RUN="$gen" \
        run_bump "$TEST_DIR/bump-formaterr.txt"
    unset BUMP_BARE_DIR_FOR_RUN BUMP_GENERATOR_FOR_RUN

    assert_contains "$TEST_DIR/bump-formaterr.txt" \
        "could not decide whether skills.lock's digests are well-formed" \
        "unanswerable shape: reported as a failure to decide, not as a verdict"
    assert_scoped_probe_warnings "$TEST_DIR/bump-formaterr.txt" 2 \
        "format unreadable: both soft federated probes degraded, one warning each"
    assert_contains "$TEST_DIR/bump-formaterr.txt" "1 failed" \
        "unanswerable shape: counted, so the scheduled run goes red"
    assert_contains "$TEST_DIR/bump-formaterr.txt" "0 proposed" \
        "unanswerable shape: nothing is proposed on an answer nobody got"
    if [[ $BUMP_EXIT -ne 0 ]]; then
        pass "unanswerable shape: the run exits non-zero"
    else
        fail "unanswerable shape: the run exits non-zero (got 0)"
    fi
    if [[ -z "$(git -C "$root/bumporg_repo-format-error" rev-parse --verify -q \
                refs/heads/skills-lock-bump/update 2>/dev/null || true)" ]]; then
        pass "unanswerable shape: the consumer's lock is left untouched"
    else
        fail "unanswerable shape: the consumer's lock is left untouched"
    fi

    rm -rf "$root" "$work"
}
