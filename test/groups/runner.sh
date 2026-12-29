# shellcheck shell=bash
# The runner group's tests, sourced by test/run-tests.sh, which owns the
# fixtures, helpers and globals they use. Split out of run-tests.sh by
# scripts/split-run-tests.py (#757 H9); the group's run order is its
# GROUP_runner array in run-tests.sh.

# The lesson-check lane (ADR 0027): the case table holds against the template
# runner the fleet receives, as the lane's `cases` gate runs it.
# ── ci-scope.sh: how much of CI a change needs ────────────────────────────
# ci.yml's suite shards and gates skip their steps when this says the change
# does not need them, so every answer that lets a step skip is pinned here:
# an unread doc skips everything, a doc a script reads runs only the groups
# that test it, and anything else (code, an extra reader, an
# unreadable range, a dispatch) runs everything.
test_ci_scope() {
    echo ""
    echo "=== Test: ci-scope.sh decides which CI steps a change needs ==="
    local dir="$TEST_DIR/ci-scope" ev="$TEST_DIR/ci-scope-event.json" base out
    rm -rf "$dir"; mkdir -p "$dir/docs" "$dir/scripts" "$dir/test"
    git -C "$dir" init -q
    git -C "$dir" config user.email ci@example.com
    git -C "$dir" config user.name ci
    printf '# unread\n' > "$dir/docs/unread.md"
    printf '# read\n' > "$dir/docs/read-by-code.md"
    printf '# ledger\n' > "$dir/docs/agent-checks-lessons.md"
    printf 'see read-by-code.md\n' > "$dir/scripts/reader.sh"
    printf 'p = "docs/agent-checks-lessons.md"\n' > "$dir/scripts/agent_check_lane.py"
    printf 'x = 1\n' > "$dir/scripts/code.py"
    # A vendor changelog file and two routine specs, with their real readers'
    # names, for the DATA_FILES rows added for #757 H4.
    mkdir -p "$dir/docs/reference" "$dir/docs/routines"
    printf '# log\n' > "$dir/docs/reference/agent-codex.CHANGELOG.md"
    printf '# curation\n' > "$dir/docs/routines/memory-curation.md"
    printf '# worker\n' > "$dir/docs/routines/fleet-worker.md"
    printf 'read("agent-codex.CHANGELOG.md")\n' > "$dir/scripts/routine-merge-gate.js"
    printf 'p = "memory-curation.md"\n' > "$dir/scripts/memory_audit.py"
    printf 'spec: fleet-worker.md\n' > "$dir/repos.yml"
    git -C "$dir" add -A; git -C "$dir" commit -qm base
    base=$(git -C "$dir" rev-parse HEAD)

    # $1 label, $2 expected output (two lines joined by a space), $3 MATRIX_GROUPS,
    # then the files to append to before committing (relative to $dir).
    scope_case() {
        local label="$1" want="$2" groups="$3" f head got
        shift 3
        git -C "$dir" checkout -q "$base"
        for f in "$@"; do printf 'more\n' >> "$dir/$f"; done
        git -C "$dir" add -A; git -C "$dir" commit -qm "$label" --allow-empty
        head=$(git -C "$dir" rev-parse HEAD)
        jq -n --arg b "$base" --arg h "$head" '{pull_request:{base:{sha:$b},head:{sha:$h}}}' > "$ev"
        got=$(GITHUB_EVENT_NAME=pull_request GITHUB_EVENT_PATH="$ev" MATRIX_GROUPS="$groups" \
            bash "$REPO_ROOT/scripts/ci-scope.sh" "$dir" | tr '\n' ' ' | sed 's/ $//')
        if [[ "$got" == "$want" ]]; then
            pass "ci-scope: $label -> $want"
        else
            fail "ci-scope: $label -> got '$got', want '$want'"
        fi
    }

    scope_case "an unread doc skips a shard" "scope=none run=false" "agent_checks sync" docs/unread.md
    scope_case "an unread doc with no shard groups reads run=false" "scope=none run=false" "" docs/unread.md
    scope_case "the lessons ledger runs the shard that tests its reader" \
        "scope=agent_checks run=true" "sync agent_checks" docs/agent-checks-lessons.md
    scope_case "the lessons ledger skips other shards" \
        "scope=agent_checks run=false" "bump drift" docs/agent-checks-lessons.md
    scope_case "the lessons ledger with no shard groups reads run=false" "scope=agent_checks run=false" "" docs/agent-checks-lessons.md
    scope_case "a doc a script names runs everything" "scope=full run=true" "bump" docs/read-by-code.md
    scope_case "code runs everything" "scope=full run=true" "bump" scripts/code.py
    scope_case "docs plus code runs everything" "scope=full run=true" "bump" docs/unread.md scripts/code.py
    scope_case "an empty diff runs everything" "scope=full run=true" "bump"
    scope_case "a vendor changelog file runs only self_hosted" \
        "scope=self_hosted run=true" "drift sweep_retry self_hosted" docs/reference/agent-codex.CHANGELOG.md
    scope_case "a vendor changelog file skips a shard without self_hosted" \
        "scope=self_hosted run=false" "runner bump" docs/reference/agent-codex.CHANGELOG.md
    scope_case "a routine spec runs each group that tests a reader" \
        "scope=memory_audit self_hosted run=true" "memory_audit" docs/routines/memory-curation.md
    scope_case "a changelog file and a routine spec take the union" \
        "scope=memory_audit self_hosted run=false" "bump" \
        docs/reference/agent-codex.CHANGELOG.md docs/routines/memory-curation.md
    scope_case "a routine spec with no DATA_FILES row that a file reads runs everything" \
        "scope=full run=true" "bump" docs/routines/fleet-worker.md
    scope_case "a mapped doc beside an unmapped read doc runs everything" \
        "scope=full run=true" "bump" docs/reference/agent-codex.CHANGELOG.md docs/routines/fleet-worker.md

    # A reader the table does not list puts the ledger back to full scope.
    git -C "$dir" checkout -q "$base"
    printf 'open("agent-checks-lessons.md")\n' > "$dir/scripts/new_reader.py"
    git -C "$dir" add -A; git -C "$dir" commit -qm reader
    base=$(git -C "$dir" rev-parse HEAD)
    scope_case "the ledger with an unlisted reader runs everything" "scope=full run=true" "bump" \
        docs/agent-checks-lessons.md

    # A `git grep` that ERRORS (exit 128: a missing object in a partial or
    # shallow checkout) is not "no file names this doc": it must widen to full
    # scope, never skip the shard. Only exit 1 means no match.
    local shim="$TEST_DIR/ci-scope-git-shim" real_git
    real_git=$(command -v git)
    mkdir -p "$shim"
    printf '#!/usr/bin/env bash\nfor a in "$@"; do [[ "$a" == grep ]] && exit 128; done\nexec %q "$@"\n' \
        "$real_git" > "$shim/git"
    chmod +x "$shim/git"
    git -C "$dir" checkout -q "$base"
    printf 'more\n' >> "$dir/docs/unread.md"
    git -C "$dir" add -A; git -C "$dir" commit -qm grep-error
    jq -n --arg b "$base" --arg h "$(git -C "$dir" rev-parse HEAD)" \
        '{pull_request:{base:{sha:$b},head:{sha:$h}}}' > "$ev"
    out=$(PATH="$shim:$PATH" GITHUB_EVENT_NAME=pull_request GITHUB_EVENT_PATH="$ev" MATRIX_GROUPS="bump" \
        bash "$REPO_ROOT/scripts/ci-scope.sh" "$dir" | tr '\n' ' ')
    [[ "$out" == "scope=full run=true " ]] && pass "ci-scope: a git grep error runs everything" \
        || fail "ci-scope: a git grep error runs everything — got '$out'"

    # The push run on main after a merge (issue 754, decision 1) reads the
    # same range from the event's before and after, and runs everything when
    # that range is all-zero, unknown or empty.
    push_case() {   # <label> <want> <before> <after>
        local got
        jq -n --arg b "$3" --arg a "$4" '{before:$b, after:$a}' > "$ev"
        got=$(GITHUB_EVENT_NAME=push GITHUB_EVENT_PATH="$ev" MATRIX_GROUPS="bump" \
            bash "$REPO_ROOT/scripts/ci-scope.sh" "$dir" | tr '\n' ' ' | sed 's/ $//')
        [[ "$got" == "$2" ]] && pass "ci-scope (push): $1 -> $2" \
            || fail "ci-scope (push): $1 -> got '$got', want '$2'"
    }
    git -C "$dir" checkout -q "$base"
    printf 'more\n' >> "$dir/docs/unread.md"
    git -C "$dir" add -A; git -C "$dir" commit -qm "push: unread doc"
    local push_doc push_code
    push_doc=$(git -C "$dir" rev-parse HEAD)
    printf 'more\n' >> "$dir/scripts/code.py"
    git -C "$dir" add -A; git -C "$dir" commit -qm "push: code"
    push_code=$(git -C "$dir" rev-parse HEAD)
    push_case "a merge of an unread doc skips the shard" "scope=none run=false" "$base" "$push_doc"
    push_case "a merge of code runs everything" "scope=full run=true" "$push_doc" "$push_code"
    push_case "an all-zero before (a new branch) runs everything" "scope=full run=true" \
        0000000000000000000000000000000000000000 "$push_doc"
    push_case "a before the checkout lacks runs everything" "scope=full run=true" \
        1111111111111111111111111111111111111111 "$push_doc"
    push_case "an empty range runs everything" "scope=full run=true" "$push_doc" "$push_doc"

    out=$(GITHUB_EVENT_NAME=workflow_dispatch bash "$REPO_ROOT/scripts/ci-scope.sh" "$dir" | tr '\n' ' ')
    [[ "$out" == "scope=full run=true " ]] && pass "ci-scope: a dispatch runs everything" \
        || fail "ci-scope: a dispatch runs everything — got '$out'"
    jq -n '{pull_request:{base:{sha:"0000000000000000000000000000000000000000"},head:{sha:"not-a-sha"}}}' > "$ev"
    out=$(GITHUB_EVENT_NAME=pull_request GITHUB_EVENT_PATH="$ev" bash "$REPO_ROOT/scripts/ci-scope.sh" "$dir" | tr '\n' ' ')
    [[ "$out" == "scope=full run=true " ]] && pass "ci-scope: an unreadable range runs everything" \
        || fail "ci-scope: an unreadable range runs everything — got '$out'"

    # The real table's readers are still the only files outside docs/ that
    # name the ledger, so the lessons shortcut is live and not stale.
    local readers
    readers=$(git -C "$REPO_ROOT" grep -lF -e agent-checks-lessons.md -- . ':(exclude)docs/' \
        | sort | tr '\n' ' ')
    [[ "$readers" == "scripts/agent_check_lane.py scripts/ci-scope.sh test/groups/runner.sh test/test_agent_check_lane.py " ]] \
        && pass "ci-scope: the ledger's readers match DATA_FILES" \
        || fail "ci-scope: the ledger's readers match DATA_FILES — found '$readers'"

    # Every row of the real table: the doc exists, and every file outside docs/
    # that names it is one of the row's allowed readers, so the shortcut is
    # live and each group named is a real test group. A new reader puts that
    # doc back to full scope (safe, only slower); this check says so.
    local row path allowed covers g known bad_rows=""
    # Without TEST_GROUPS_ONLY, which a shard sets and which narrows the list.
    known=" $(env -u TEST_GROUPS_ONLY "$REPO_ROOT/test/run-tests.sh" --list-groups | tr '\n' ' ') "
    while IFS= read -r row; do
        IFS='|' read -r path allowed covers <<<"$row"
        [[ -f "$REPO_ROOT/$path" ]] || { bad_rows+=" $path(missing)"; continue; }
        while IFS= read -r r; do
            [[ -z "$r" || " $allowed " == *" $r "* ]] || bad_rows+=" $path(reader $r)"
        done < <(git -C "$REPO_ROOT" grep -lF -e "${path##*/}" -- . ':(exclude)docs/')
        for g in $covers; do [[ "$known" == *" $g "* ]] || bad_rows+=" $path(group $g)"; done
    done < <(sed -n 's/^    "\(docs\/[^"]*\)"$/\1/p' "$REPO_ROOT/scripts/ci-scope.sh")
    local nrows
    nrows=$(sed -n 's/^    "\(docs\/[^"]*\)"$/\1/p' "$REPO_ROOT/scripts/ci-scope.sh" | wc -l)
    [[ -z "$bad_rows" && "$nrows" -ge 16 ]] \
        && pass "ci-scope: all $nrows DATA_FILES rows name a real doc, only listed readers and real groups" \
        || fail "ci-scope: DATA_FILES rows ($nrows, need >= 16) —$bad_rows"

    # And ci.yml gates every suite step after the scope step on it. `checks`
    # stays unconditional: its gates are cheap and other tests pin them as always-on.
    # Parsed, never grepped.
    local wired
    wired=$(node -e '
      const YAML = require("yaml"), fs = require("fs");
      const d = YAML.parse(fs.readFileSync(process.argv[1], "utf8"));
      const bad = [];
      for (const id of ["suite"]) {
        const steps = d.jobs[id].steps;
        const i = steps.findIndex(s => s.id === "scope");
        if (i !== 1) { bad.push(`${id}: scope is not the step after checkout`); continue; }
        if (!/scripts\/ci-scope\.sh/.test(steps[i].run || "")) bad.push(`${id}: scope step does not run ci-scope.sh`);
        if (id === "suite" && !/matrix\.groups/.test((steps[i].env || {}).MATRIX_GROUPS || ""))
          bad.push("suite: scope step does not pass MATRIX_GROUPS");
        for (const s of steps.slice(i + 1)) {
          if (!/steps\.scope\.outputs\.run == .true./.test(s.if || "")) bad.push(`${id}: ${s.name} is not gated`);
        }
      }
      process.stdout.write(bad.join("; ") || "ok");
    ' "$REPO_ROOT/.github/workflows/ci.yml" 2>&1)
    [[ "$wired" == "ok" ]] && pass "ci-scope: ci.yml gates its suite steps on the scope step" \
        || fail "ci-scope: ci.yml gates its steps on the scope step — $wired"
}

# Exercise the real group runners with local stubs. These probes never create
# mock repositories or run a child script; the parent probe replaces bash at
# the call site and checks the captured Results line and exit status.
test_runner_zero_counts() {
    echo ""
    echo "=== Test: every runner group executes a test ==="
    local base="$TEST_DIR/runner-probes" log rc mode expected needle
    mkdir -p "$base"

    for mode in empty no_assert pass fail; do
        log="$base/direct-$mode.log"
        case "$mode" in
            empty|no_assert) expected=1; needle="group runner_probe ran zero tests" ;;
            pass) expected=0; needle="Results: 1 passed, 0 failed" ;;
            fail) expected=1; needle="Results: 0 passed, 1 failed" ;;
        esac
        if (
            TEST_DIR="$base/direct-$mode"
            mkdir -p "$TEST_DIR"
            PASS=0; FAIL=0
            setup_fixtures() { :; }
            case "$mode" in
                empty) GROUP_runner_probe=() ;;
                no_assert) GROUP_runner_probe=(runner_probe_no_assert) ;;
                pass) GROUP_runner_probe=(runner_probe_pass) ;;
                fail) GROUP_runner_probe=(runner_probe_fail) ;;
            esac
            run_one_group runner_probe
        ) > "$log" 2>&1; then rc=0; else rc=$?; fi
        if [[ "$rc" == "$expected" ]]; then
            pass "runner direct $mode exits $expected"
        else
            fail "runner direct $mode exited $rc, expected $expected"
        fi
        assert_contains "$log" "$needle" "runner direct $mode reports its outcome"
    done

    for mode in no_groups zero mixed missing missing_error nonzero_report pass failed; do
        log="$base/parent-$mode.log"
        case "$mode" in
            pass) expected=0; needle="Results: 1 passed, 0 failed" ;;
            no_groups) expected=1; needle="suite ran zero tests" ;;
            zero) expected=1; needle="+1 failed: ran zero tests" ;;
            mixed) expected=1; needle="FAILED GROUPS: runner_probe_empty" ;;
            *) expected=1; needle="FAILED GROUPS: runner_probe" ;;
        esac
        if (
            TEST_DIR="$base/parent-$mode"
            mkdir -p "$TEST_DIR"
            PASS=0; FAIL=0
            if [[ "$mode" == no_groups ]]; then
                TEST_GROUPS=()
            elif [[ "$mode" == mixed ]]; then
                TEST_GROUPS=(runner_probe_good runner_probe_empty)
            else
                TEST_GROUPS=(runner_probe)
            fi
            TEST_JOBS=1
            RUNNER_CHILD_CASE="$mode"
            bash() {
                case "$RUNNER_CHILD_CASE" in
                    zero) echo "  Results: 0 passed, 0 failed" ;;
                    mixed)
                        if [[ "$TEST_GROUP" == runner_probe_good ]]; then
                            echo "  Results: 1 passed, 0 failed"
                        else
                            echo "  Results: 0 passed, 0 failed"
                        fi
                        ;;
                    missing) echo "child stopped before Results" ;;
                    missing_error) echo "child stopped before Results"; return 7 ;;
                    nonzero_report) echo "  Results: 1 passed, 0 failed"; return 7 ;;
                    pass) echo "  Results: 1 passed, 0 failed" ;;
                    failed) echo "  Results: 0 passed, 1 failed"; return 1 ;;
                esac
            }
            run_groups
        ) > "$log" 2>&1; then rc=0; else rc=$?; fi
        if [[ "$rc" == "$expected" ]]; then
            pass "runner parent $mode exits $expected"
        else
            fail "runner parent $mode exited $rc, expected $expected"
        fi
        assert_contains "$log" "$needle" "runner parent $mode reports its outcome"
    done

    mkdir -p "$base/python-positive" "$base/python-empty" "$base/python-skipped"
    cat > "$base/python-positive/test_codex_cloud_probe.py" <<'PY'
import unittest

class Probe(unittest.TestCase):
    def test_one(self):
        self.assertTrue(True)
PY
    cat > "$base/python-skipped/test_codex_cloud_probe.py" <<'PY'
import unittest

class Probe(unittest.TestCase):
    @unittest.skip("probe")
    def test_one(self):
        self.assertTrue(True)
PY
    for mode in positive empty skipped; do
        log="$base/python-$mode.log"
        if [[ "$mode" == positive ]]; then
            expected=0; needle="Results: 1 passed, 0 failed"
        else
            expected=1; needle="group codex_cloud ran zero tests"
        fi
        if (
            TEST_DIR="$base/python-run-$mode"
            mkdir -p "$TEST_DIR"
            SCRIPT_DIR="$base/python-$mode"
            PASS=0; FAIL=0
            run_one_group codex_cloud
        ) > "$log" 2>&1; then rc=0; else rc=$?; fi
        if [[ "$rc" == "$expected" ]]; then
            pass "runner Python $mode exits $expected"
        else
            fail "runner Python $mode exited $rc, expected $expected"
        fi
        assert_contains "$log" "$needle" "runner Python $mode reports its outcome"
    done

    # The real YAML parser must reject a present but empty allowlist.
    mkdir -p "$base/allowlist/node_modules" "$base/allowlist/scripts"
    ln -s "$REPO_ROOT/node_modules/yaml" "$base/allowlist/node_modules/yaml"
    printf 'exclude: []\nskills_bootstrap:\n  repos: []\n' > "$base/allowlist/repos.yml"
    printf 'SELF_REPO="${SYNC_SELF_REPO:-Adam-S-Daniel/_agent-guidance}"\n' > "$base/allowlist/scripts/sync.sh"
    if (
        REPO_ROOT="$base/allowlist"
        TEST_DIR="$base/allowlist"
        PASS=0; FAIL=0
        test_bootstrap_allowlist_disjoint
        [[ "$FAIL" == 1 ]]
    ) > "$base/allowlist.log" 2>&1; then
        pass "runner empty bootstrap allowlist fails"
    else
        fail "runner empty bootstrap allowlist did not fail"
    fi
    assert_contains "$base/allowlist.log" "must be a nonempty list" \
        "runner empty bootstrap allowlist reports why"
}

# TEST_GROUPS_ONLY and --list-groups, the two halves CI's shards stand on:
# the `suite` matrix runs each shard's groups through the first, and
# scripts/check-ci-shards.js reads the canonical list through the second. The
# selection is exercised in process, through the real select_groups and
# run_groups with the child stubbed exactly as test_runner_zero_counts stubs
# it, because a real child running the `runner` group would run this test
# again. The entry point itself is exercised as a child only on paths that
# exit before any group starts: --list-groups and a refused name.
test_runner_group_selection() {
    echo ""
    echo "=== Test: TEST_GROUPS_ONLY runs only the named groups; --list-groups prints them ==="
    # Recursion guard. Every child below carries RUNNER_SELECTION_PROBE, so if
    # a regressed selection ever lets one run the `runner` group, that run
    # fails here at once instead of spawning children of its own.
    if [[ -n "${RUNNER_SELECTION_PROBE:-}" ]]; then
        fail "runner selection: a child started by this test ran this test again — TEST_GROUPS_ONLY selected a group it should have refused"
        return
    fi
    local base="$TEST_DIR/runner-selection" log rc
    mkdir -p "$base"
    # The runner itself, not this group file (BASH_SOURCE here names the
    # file this function is defined in).
    local self="$SCRIPT_DIR/run-tests.sh"

    # --list-groups, unset selection: exactly TEST_GROUPS, in order, nothing
    # else on stdout. Compared against the array, not against a copy of it.
    if RUNNER_SELECTION_PROBE=1 env -u TEST_GROUPS_ONLY -u TEST_GROUP bash "$self" --list-groups > "$base/list.out" 2> "$base/list.err"; then rc=0; else rc=$?; fi
    if [[ "$rc" == 0 && "$(cat "$base/list.out")" == "$(printf '%s\n' "${TEST_GROUPS[@]}")" ]]; then
        pass "runner --list-groups prints every group, one per line, in TEST_GROUPS order"
    else
        fail "runner --list-groups exited $rc and printed: $(tr '\n' ' ' < "$base/list.out")"
    fi

    # --list-groups under a selection: the selection, in TEST_GROUPS order
    # rather than the order it was given in.
    if RUNNER_SELECTION_PROBE=1 TEST_GROUPS_ONLY="  sync   runner " env -u TEST_GROUP bash "$self" --list-groups > "$base/sel.out" 2> "$base/sel.err"; then rc=0; else rc=$?; fi
    if [[ "$rc" == 0 && "$(tr '\n' ' ' < "$base/sel.out")" == "runner sync " ]]; then
        pass "runner --list-groups under TEST_GROUPS_ONLY prints just the selection, in TEST_GROUPS order"
    else
        fail "runner --list-groups under TEST_GROUPS_ONLY='sync runner' exited $rc and printed: $(tr '\n' ' ' < "$base/sel.out")"
    fi

    # Refusals, through the real entry point WITHOUT --list-groups, so a
    # refusal is shown to stop the run itself: exit 2, a message naming the
    # problem, and no group started (no "Results:" line from anything).
    # Every child here runs under `env -u TEST_GROUP`: this test itself runs
    # inside a child whose TEST_GROUP is `runner`, and a grandchild that
    # inherited it would run this group, and so this test, again — without
    # end. For the same reason no value below names `runner`: should a
    # refusal regress into acceptance, the child runs one small group and
    # stops, rather than recursing.
    local mode value needle
    for mode in unknown duplicate blank; do
        case "$mode" in
            unknown) value="codex_memory_audit no_such_group"; needle="unknown group 'no_such_group' in TEST_GROUPS_ONLY" ;;
            duplicate) value="codex_memory_audit codex_memory_audit"; needle="group 'codex_memory_audit' is named more than once in TEST_GROUPS_ONLY" ;;
            blank) value="   "; needle="TEST_GROUPS_ONLY names no group" ;;
        esac
        log="$base/refuse-$mode.log"
        if RUNNER_SELECTION_PROBE=1 TEST_GROUPS_ONLY="$value" TEST_JOBS=1 env -u TEST_GROUP bash "$self" > "$log" 2>&1; then rc=0; else rc=$?; fi
        if [[ "$rc" == 2 ]]; then
            pass "runner refuses a $mode TEST_GROUPS_ONLY with exit 2"
        else
            fail "runner $mode TEST_GROUPS_ONLY exited $rc, expected 2"
        fi
        assert_contains "$log" "$needle" "runner $mode TEST_GROUPS_ONLY says why"
        assert_not_contains "$log" "Results:" "runner $mode TEST_GROUPS_ONLY starts no group"
    done

    # A subset runs only those groups: the real select_groups, then the real
    # run_groups with its child stubbed to record which group it was asked
    # for. Two of three selected, given out of order.
    log="$base/subset.log"
    if (
        TEST_DIR="$base/subset"
        mkdir -p "$TEST_DIR"
        PASS=0; FAIL=0
        TEST_GROUPS=(probe_a probe_b probe_c)
        TEST_GROUPS_ONLY="probe_c probe_a"
        TEST_JOBS=1
        bash() { echo "child ran $TEST_GROUP"; echo "  Results: 1 passed, 0 failed"; }
        select_groups
        run_groups
    ) > "$log" 2>&1; then rc=0; else rc=$?; fi
    if [[ "$rc" == 0 ]]; then
        pass "runner subset run exits 0"
    else
        fail "runner subset run exited $rc, expected 0"
    fi
    assert_contains "$log" "child ran probe_a" "runner subset runs the first selected group"
    assert_contains "$log" "child ran probe_c" "runner subset runs the second selected group"
    assert_not_contains "$log" "child ran probe_b" "runner subset does not run an unselected group"
    assert_contains "$log" "Results: 2 passed, 0 failed" "runner subset totals only the selected groups"
    if grep -qE '^  probe_b ' "$log"; then
        fail "runner subset lists the unselected group in its Groups table"
    else
        pass "runner subset's Groups table names only the selected groups"
    fi

    # And unset still means every group: the same stub, no selection.
    log="$base/all.log"
    if (
        TEST_DIR="$base/all"
        mkdir -p "$TEST_DIR"
        PASS=0; FAIL=0
        TEST_GROUPS=(probe_a probe_b probe_c)
        unset TEST_GROUPS_ONLY
        TEST_JOBS=1
        bash() { echo "child ran $TEST_GROUP"; echo "  Results: 1 passed, 0 failed"; }
        select_groups
        run_groups
    ) > "$log" 2>&1; then rc=0; else rc=$?; fi
    if [[ "$rc" == 0 ]] && grep -qF "Results: 3 passed, 0 failed" "$log"; then
        pass "runner with TEST_GROUPS_ONLY unset runs every group"
    else
        fail "runner with TEST_GROUPS_ONLY unset exited $rc: $(tail -3 "$log" | tr '\n' ' ')"
    fi
}

# A stand-in for Claude Code's rm check: it runs the next rm on PATH that is not
# itself, and fails as a missing command when there is none.
test_usable_rm_in() {
    echo ""
    echo "=== Test: a cut-down PATH gets an rm that works behind an rm wrapper ==="
    local base="$TEST_DIR/usable-rm" rc
    mkdir -p "$base/wrapper" "$base/linked"
    cat > "$base/wrapper/rm" <<'STUB'
#!/bin/bash
IFS=:
for d in $PATH; do
    [[ -x "$d/rm" && ! "$d/rm" -ef "$0" ]] || continue
    echo "wrapper ran" >&2
    exec "$d/rm" "$@"
done
echo "rm: command not found" >&2
exit 127
STUB
    chmod +x "$base/wrapper/rm"
    cp "$base/wrapper/rm" "$base/wrapper.before"
    ln -s "$base/wrapper/rm" "$base/linked/rm"

    touch "$base/victim"
    rc=0; PATH="$base/linked" "$base/linked/rm" -f "$base/victim" 2> "$base/err" || rc=$?
    if [[ $rc -eq 127 && -e "$base/victim" ]]; then
        pass "usable_rm_in: the wrapper linked alone cannot remove a file"
    else
        fail "usable_rm_in: the wrapper linked alone cannot remove a file — exit $rc"
    fi

    PATH="$base/wrapper:$PATH" usable_rm_in "$base/linked"
    rc=0; PATH="$base/linked" "$base/linked/rm" -f "$base/victim" 2> "$base/err" || rc=$?
    if [[ $rc -eq 0 && ! -e "$base/victim" ]]; then
        pass "usable_rm_in: rm works with that folder as the whole PATH"
    else
        fail "usable_rm_in: rm works with that folder as the whole PATH — exit $rc: $(cat "$base/err")"
    fi
    assert_contains "$base/err" "wrapper ran" "usable_rm_in: the wrapper's check still runs"
    if cmp -s "$base/wrapper/rm" "$base/wrapper.before"; then
        pass "usable_rm_in: the linked wrapper itself is not overwritten"
    else
        fail "usable_rm_in: the linked wrapper itself was overwritten"
    fi
}

# The function, not the runner: should the refusal regress, a real full run
# started from inside the suite would run the whole suite again.
test_runner_yq_preflight() {
    echo ""
    echo "=== Test: a full run stops at a yq that is not mikefarah's; a narrowed one warns ==="
    local base="$TEST_DIR/yq-preflight" rc kind path
    mkdir -p "$base"
    setup_yq_stub_dirs
    for kind in python none; do
        case "$kind" in
            python) path="$TEST_DIR/bin-yq-python:$PATH" ;;
            none) path="$TEST_DIR/bin-noyq" ;;
        esac
        rc=0; (unset TEST_GROUP TEST_GROUPS_ONLY; PATH="$path"; require_go_yq) > "$base/$kind.log" 2>&1 || rc=$?
        if [[ $rc -eq 2 ]]; then
            pass "runner yq preflight ($kind): a full run exits 2"
        else
            fail "runner yq preflight ($kind): a full run exited $rc, expected 2"
        fi
        assert_contains "$base/$kind.log" "go install github.com/mikefarah/yq/v4@v" "runner yq preflight ($kind): says how to install the pinned version"
        rc=0; (unset TEST_GROUP; TEST_GROUPS_ONLY=codex; PATH="$path"; require_go_yq) > "$base/$kind-narrow.log" 2>&1 || rc=$?
        if [[ $rc -eq 0 ]] && grep -qF "is not mikefarah's yq v4" "$base/$kind-narrow.log"; then
            pass "runner yq preflight ($kind): a narrowed run warns and goes on"
        else
            fail "runner yq preflight ($kind): a narrowed run exited $rc: $(cat "$base/$kind-narrow.log")"
        fi
    done
    rc=0; (unset TEST_GROUP TEST_GROUPS_ONLY; require_go_yq) > "$base/go.log" 2>&1 || rc=$?
    if [[ $rc -eq 0 && ! -s "$base/go.log" ]]; then
        pass "runner yq preflight: mikefarah's yq passes in silence"
    else
        fail "runner yq preflight: mikefarah's yq exited $rc: $(cat "$base/go.log")"
    fi
}
