# shellcheck shell=bash
# The agent_checks_sync group's tests, sourced by test/run-tests.sh, which owns the
# fixtures, helpers and globals they use. The group's run order is its
# GROUP_agent_checks_sync array in run-tests.sh.

test_sync_agent_checks() {
    echo ""
    echo "=== Test: sync.sh delivers the agent-checks runner, CI check and guard ==="

    local bare="$TEST_DIR/ac-bare" out="$TEST_DIR/ac-sync" before after rc got
    local tmpl="$REPO_ROOT/templates/agent-checks"
    local runner=".githooks/agent-checks" wf=".github/workflows/agent-checks.yml"
    local guard=".claude/hooks/agent-checks-guard.sh"
    setup_ac_repos "$bare"

    printf 'exclude: []\ndefault_sections: []\n' > "$TEST_DIR/ac-repos-off.yml"
    printf 'exclude: []\ndefault_sections: []\nagent_checks:\n  deliver: true\n' > "$TEST_DIR/ac-repos-on.yml"

    run_ac_sync() {   # <repos.yml> <log> [--dry-run]
        local yml="$1" log="$2"; shift 2
        GITHUB_REPOSITORY_OWNER=acorg \
        MOCK_BARE_DIR="$bare" \
        MOCK_PR_BODY_DIR="$TEST_DIR/ac-pr-bodies" \
        REPOS_YML="$yml" \
        PATH="$TEST_DIR/bin:$PATH" \
        "$REPO_ROOT/scripts/sync.sh" "$@" > "$log" 2>&1
    }
    ac_section() {    # <log> <repo>
        awk -v start="=== acorg/$2 ===" '
            $0 == start { on = 1; print; next }
            on && /^=== / { on = 0 }
            on { print }
        ' "$1"
    }

    # ── Switch off (the default): nothing of the lane is touched ──
    rc=0; run_ac_sync "$TEST_DIR/ac-repos-off.yml" "$out-off.log" || rc=$?
    if [[ $rc -eq 0 && -z "$(ac_show ac-none "$runner")" && -z "$(ac_show ac-none "$wf")" \
          && -z "$(ac_show ac-none "$guard")" ]]; then
        pass "agent-checks (off): with deliver unset the sync runs and delivers none of the lane"
    else
        fail "agent-checks (off): with deliver unset the sync runs and delivers none of the lane — exit $rc"
    fi
    assert_not_contains "$out-off.log" "agent-checks" \
        "agent-checks (off): the run does not mention the lane at all"
    if [[ -z "$(ac_show ac-none .githooks/privacy-comment-scan.py)" && -z "$(ac_show ac-none .github/workflows/privacy-comment-alert.yml)" ]]; then
        pass "privacy-comment-alert (off): with deliver unset neither file is delivered"
    else
        fail "privacy-comment-alert (off): with deliver unset neither file is delivered"
    fi

    # ── Dry run with the switch on: reported, nothing written ──
    before=$(bare_fleet_fingerprint "$bare")
    rc=0; run_ac_sync "$TEST_DIR/ac-repos-on.yml" "$out-dry.log" --dry-run || rc=$?
    after=$(bare_fleet_fingerprint "$bare")
    if [[ $rc -eq 0 && "$before" == "$after" ]]; then
        pass "agent-checks (dry run): exits 0 and moves no ref"
    else
        fail "agent-checks (dry run): exits 0 and moves no ref — exit $rc"
    fi
    ac_section "$out-dry.log" ac-none > "$out-dry-none"
    assert_contains "$out-dry-none" "[DRY RUN] Would write $runner (runner missing)" \
        "agent-checks (dry run): the runner is reported"
    assert_contains "$out-dry-none" "[DRY RUN] Would add .github/pull_request_template.md" \
        "agent-checks (dry run): the pull request template is reported"
    assert_contains "$out-dry-none" "[DRY RUN] Would add $wf" \
        "agent-checks (dry run): the workflow is reported"
    assert_contains "$out-dry-none" "[DRY RUN] Would write .githooks/dated-phrasing.js, its allowlist and package files, action-release-age.js, workflow-rules.js and privacy-denylist.py (dated-phrasing missing)" \
        "agent-checks (dry run): the dated-phrasing files are reported"
    assert_contains "$out-dry-none" "[DRY RUN] Would register the agent-checks guard on PreToolUse" \
        "agent-checks (dry run): the guard registration is reported"
    ac_section "$out-dry.log" ac-trig-bare > "$out-dry-trig"
    assert_contains "$out-dry-trig" "[DRY RUN] Would add edited to the pull_request types in $wf" \
        "agent-checks (dry run): a workflow whose pull_request trigger lacks edited is reported"
    if cmp -s <(ac_show ac-trig-bare "$wf") <(ac_trig_wf); then
        pass "agent-checks (dry run): the workflow lacking edited is left as it was"
    else
        fail "agent-checks (dry run): the workflow lacking edited is left as it was"
    fi

    ac_section "$out-dry.log" ac-sec-bare > "$out-dry-sec"
    assert_contains "$out-dry-sec" "[DRY RUN] Would add PRIVACY_DENYLIST: \${{ secrets.PRIVACY_DENYLIST }} to the env of the runner step in $wf" \
        "agent-checks (dry run): a workflow whose runner step lacks the privacy secret is reported"
    if cmp -s <(ac_show ac-sec-bare "$wf") <(ac_sec_wf); then
        pass "agent-checks (dry run): the workflow lacking the privacy secret is left as it was"
    else
        fail "agent-checks (dry run): the workflow lacking the privacy secret is left as it was"
    fi
    assert_contains "$out-dry-none" "[DRY RUN] Would write .githooks/privacy-comment-scan.py (privacy-comment-alert scan missing)" \
        "privacy-comment-alert (dry run): the scan script is reported"
    assert_contains "$out-dry-none" "[DRY RUN] Would add .github/workflows/privacy-comment-alert.yml" \
        "privacy-comment-alert (dry run): the workflow is reported"

    # ── The real run ──
    rc=0; run_ac_sync "$TEST_DIR/ac-repos-on.yml" "$out-1.log" || rc=$?
    if [[ $rc -eq 0 ]]; then
        pass "agent-checks (sync): the run exits 0"
    else
        fail "agent-checks (sync): the run exits 0 — got $rc"
    fi

    if cmp -s <(ac_show ac-none "$runner") "$tmpl/agent-checks" \
       && cmp -s <(ac_show ac-none "$wf") "$tmpl/agent-checks.yml" \
       && cmp -s <(ac_show ac-none "$guard") "$tmpl/agent-checks-guard.sh"; then
        pass "agent-checks (sync): runner, workflow and guard arrive byte for byte"
    else
        fail "agent-checks (sync): runner, workflow and guard arrive byte for byte"
    fi
    local dated_file dated_ok=true
    for dated_file in dated-phrasing.js dated-phrasing-allowlist.txt dated-phrasing/package.json dated-phrasing/package-lock.json privacy-denylist.py workflow-rules.js; do
        cmp -s <(ac_show ac-none ".githooks/$dated_file") "$tmpl/$dated_file" || dated_ok=false
    done
    if $dated_ok; then
        pass "agent-checks (sync): the dated-phrasing script, allowlist and package files arrive byte for byte under .githooks/"
    else
        fail "agent-checks (sync): the dated-phrasing script, allowlist and package files arrive byte for byte under .githooks/"
    fi
    got=$(gattr_git -C "$bare/acorg_ac-none" ls-tree main -- "$runner" "$guard" | awk '{print $1}' | sort -u | tr '\n' ' ')
    if [[ "$got" == "100755 " ]]; then
        pass "agent-checks (sync): runner and guard are committed executable"
    else
        fail "agent-checks (sync): runner and guard are committed executable — modes $got"
    fi
    got=$(ac_show ac-none .claude/settings.json | python3 -c '
import json, sys
doc = json.load(sys.stdin)
for g in doc["hooks"]["PreToolUse"]:
    for h in g["hooks"]:
        if "agent-checks-guard.sh" in h["command"]:
            print(g["matcher"], h["timeout"], h["command"])
')
    if [[ "$got" == 'Bash|Edit|Write|MultiEdit|NotebookEdit 10 bash "$CLAUDE_PROJECT_DIR/.claude/hooks/agent-checks-guard.sh"' ]]; then
        pass "agent-checks (sync): the guard is registered on PreToolUse with its matcher and timeout"
    else
        fail "agent-checks (sync): the guard is registered on PreToolUse with its matcher and timeout — got: $got"
    fi
    if ac_show ac-none .gitattributes | grep -qxF '.githooks/* text eol=lf' \
       && ac_show ac-none .gitattributes | grep -qxF '.claude/hooks/*.sh text eol=lf'; then
        pass "agent-checks (sync): .gitattributes pins the runner to LF beside the hook-script line"
    else
        fail "agent-checks (sync): .gitattributes pins the runner to LF beside the hook-script line"
    fi
    got=$(gattr_git -C "$bare/acorg_ac-none" log -1 --format=%B main)
    # The workflows went to their own pull request (ADR 0056), so main's
    # commit names neither the CI check nor the privacy workflow as delivered.
    if [[ "$(head -1 <<< "$got")" == "chore: deliver the agent-checks git hooks" \
          && "$got" != *"privacy-comment-alert.yml and"* \
          && "$got" == *"is proposed"*"in its own pull request"* ]]; then
        pass "agent-checks (sync): the commit says what it delivers"
    else
        fail "agent-checks (sync): the commit says what it delivers — got: $(head -1 <<< "$got")"
    fi

    # The delivered runner does its job in the delivered repo: a commit adding
    # a .env file fails the CI mode the workflow runs.
    local clone="$TEST_DIR/ac-clone"
    rm -rf "$clone"
    gattr_git clone -q "$bare/acorg_ac-none" "$clone"
    echo "TOKEN=x" > "$clone/.env"
    gattr_git -C "$clone" add .env
    gattr_git -C "$clone" commit -q -m "add env"
    # No GITHUB_EVENT_*: under CI they name this suite's own pull request, and
    # the runner's pr-tldr check would read its description.
    rc=0; (cd "$clone" && env -u GITHUB_EVENT_NAME -u GITHUB_EVENT_PATH bash "$runner" ci HEAD~1 HEAD) > "$out-ci.log" 2>&1 || rc=$?
    if [[ $rc -ne 0 ]] && grep -q '\.env' "$out-ci.log"; then
        pass "agent-checks (sync): the delivered runner's ci mode refuses a committed .env"
    else
        fail "agent-checks (sync): the delivered runner's ci mode refuses a committed .env — exit $rc"
    fi

    if [[ -z "$(ac_show ac-present "$wf")" ]]; then
        pass "agent-checks (sync): a repo whose own workflow already runs the runner gets no second workflow"
    else
        fail "agent-checks (sync): a repo whose own workflow already runs the runner gets no second workflow"
    fi
    if cmp -s <(ac_show ac-drift "$runner") "$tmpl/agent-checks"; then
        pass "agent-checks (sync): a drifted runner is overwritten with the managed copy"
    else
        fail "agent-checks (sync): a drifted runner is overwritten with the managed copy"
    fi
    if cmp -s <(ac_show ac-drift .githooks/dated-phrasing.js) "$tmpl/dated-phrasing.js" \
       && cmp -s <(ac_show ac-drift .githooks/dated-phrasing/package-lock.json) "$tmpl/dated-phrasing/package-lock.json"; then
        pass "agent-checks (sync): a drifted dated-phrasing script is overwritten, and its missing siblings added"
    else
        fail "agent-checks (sync): a drifted dated-phrasing script is overwritten, and its missing siblings added"
    fi
    if [[ -z "$(ac_show ac-lock "$wf")" ]] && cmp -s <(ac_show ac-lock "$runner") "$tmpl/agent-checks"; then
        pass "agent-checks (sync): a repo with actions.lock gets the runner but not the SHA-pinned workflow"
    else
        fail "agent-checks (sync): a repo with actions.lock gets the runner but not the SHA-pinned workflow"
    fi
    ac_section "$out-1.log" ac-lock > "$out-lock"
    assert_contains "$out-lock" "WARN: acorg/ac-lock locks its actions in .github/workflows/actions.lock" \
        "agent-checks (sync): the actions.lock skip is named in the log"
    if [[ -z "$(ac_show ac-platform "$wf")" ]] && cmp -s <(ac_show ac-platform "$runner") "$tmpl/agent-checks"; then
        pass "agent-checks (sync): a cms-platform consumer (platform.lock) gets the runner but no extra workflow"
    else
        fail "agent-checks (sync): a cms-platform consumer (platform.lock) gets the runner but no extra workflow"
    fi
    ac_section "$out-1.log" ac-platform > "$out-platform"
    assert_contains "$out-platform" "acorg/ac-platform is a cms-platform consumer (platform.lock)" \
        "agent-checks (sync): the platform.lock skip is named in the log"
    if [[ -z "$(ac_show ac-ignored "$guard")" ]] && cmp -s <(ac_show ac-ignored "$wf") "$tmpl/agent-checks.yml"; then
        pass "agent-checks (sync): a repo with .claude/ gitignored gets the CI check but no guard"
    else
        fail "agent-checks (sync): a repo with .claude/ gitignored gets the CI check but no guard"
    fi

    # The one edit the sync makes to an existing workflow (ADR 0021's
    # 2026-11-02 addendum): edited added to the pull_request types.
    if cmp -s <(ac_show ac-trig-bare "$wf") <(ac_trig_wf '    types: [opened, edited, reopened, synchronize]
'); then
        pass "agent-checks (trigger): a bare pull_request: gets a types line with edited, and nothing else changes"
    else
        fail "agent-checks (trigger): a bare pull_request: gets a types line with edited, and nothing else changes — got: $(ac_show ac-trig-bare "$wf" | head -6 | tr '\n' '|')"
    fi
    if cmp -s <(ac_show ac-trig-types "$wf") <(ac_trig_wf '    types: [opened, edited, synchronize]
'); then
        pass "agent-checks (trigger): a types list without edited gets edited added after opened"
    else
        fail "agent-checks (trigger): a types list without edited gets edited added after opened — got: $(ac_show ac-trig-types "$wf" | head -6 | tr '\n' '|')"
    fi
    if cmp -s <(ac_show ac-trig-current "$wf") <(ac_trig_wf '    types: [opened, edited]
'); then
        pass "agent-checks (trigger): a types list that has edited is left alone"
    else
        fail "agent-checks (trigger): a types list that has edited is left alone"
    fi
    if cmp -s <(ac_show ac-trig-list "$wf") <(printf 'name: agent-checks\non: [pull_request, push]\njobs:\n  a:\n    runs-on: ubuntu-latest\n    steps:\n      - run: bash .githooks/agent-checks ci "$B" "$H"\n'); then
        pass "agent-checks (trigger): an on: list is left alone"
    else
        fail "agent-checks (trigger): an on: list is left alone"
    fi
    ac_section "$out-1.log" ac-trig-list > "$out-trig-list"
    assert_contains "$out-trig-list" "WARN: acorg/ac-trig-list's $wf is not patched to re-run on a description edit (its on: is not a map of triggers)" \
        "agent-checks (trigger): the on: list is named in a WARN"
    ac_section "$out-1.log" ac-trig-bare > "$out-trig-bare"
    assert_contains "$out-trig-bare" "trigger=missing-edited" \
        "agent-checks (trigger): the classify line reports the missing edited"
    ac_section "$out-1.log" ac-trig-current > "$out-trig-current"
    assert_contains "$out-trig-current" "trigger=current" \
        "agent-checks (trigger): the classify line reports a current trigger"
    got=$(gattr_git -C "$bare/acorg_ac-trig-bare" log -1 --format=%B agents-md-sync/workflows 2>/dev/null) || got=""
    if [[ "$got" == *"Adds edited to the pull_request types of $wf"* ]]; then
        pass "agent-checks (trigger): the commit says why the workflow was edited"
    else
        fail "agent-checks (trigger): the commit says why the workflow was edited — got: $(head -1 <<< "$got")"
    fi

    # The second edit the sync makes to an existing workflow: the privacy
    # secret in the runner step's env:.
    # The token line (action-release-age, issue 712) rides the same edit, run
    # after the secret's, so it lands first in the block.
    local sec_line='          PRIVACY_DENYLIST: ${{ secrets.PRIVACY_DENYLIST }}'
    local tok_line='          GH_TOKEN: ${{ github.token }}'
    if cmp -s <(ac_show ac-sec-bare "$wf") <(ac_sec_wf "        env:
$tok_line
$sec_line
"); then
        pass "agent-checks (secret): a runner step with no env: gets one holding the privacy secret, and nothing else changes"
    else
        fail "agent-checks (secret): a runner step with no env: gets one holding the privacy secret — got: $(ac_show ac-sec-bare "$wf" | tail -5 | tr '\n' '|')"
    fi
    if cmp -s <(ac_show ac-sec-env "$wf") <(ac_sec_wf "        env:
$tok_line
$sec_line
          BASE: \${{ github.event.pull_request.base.sha }}  # the base
          HEAD_SHA: \${{ github.sha }}
"); then
        pass "agent-checks (secret): an existing env: block gets the line first, its comments and keys intact"
    else
        fail "agent-checks (secret): an existing env: block gets the line first — got: $(ac_show ac-sec-env "$wf" | tail -6 | tr '\n' '|')"
    fi
    if cmp -s <(ac_show ac-sec-current "$wf") <(ac_sec_wf "        env:
$tok_line
$sec_line
"); then
        pass "agent-checks (secret): a step that already passes the secret keeps it, and only the token line is added"
    else
        fail "agent-checks (secret): a step that already passes the secret keeps it, and only the token line is added — got: $(ac_show ac-sec-current "$wf" | tail -5 | tr '\n' '|')"
    fi
    if cmp -s <(ac_show ac-sec-inline "$wf") <(ac_sec_wf '        env: { BASE: x }
'); then
        pass "agent-checks (secret): an inline env: map is left alone"
    else
        fail "agent-checks (secret): an inline env: map is left alone"
    fi
    ac_section "$out-1.log" ac-sec-inline > "$out-sec-inline"
    assert_contains "$out-sec-inline" "WARN: acorg/ac-sec-inline's $wf was not patched (that step's env: is not a block it can add to) — add PRIVACY_DENYLIST: \${{ secrets.PRIVACY_DENYLIST }} to the env of the step that runs the runner by hand." \
        "agent-checks (secret): an unrecognized shape is named in a WARN"
    ac_section "$out-1.log" ac-trig-list > "$out-sec-list"
    assert_contains "$out-sec-list" "was not patched (it has no single \`run:\` line of its own running .githooks/agent-checks ci)" \
        "agent-checks (secret): a step the patch cannot find is named in a WARN"
    ac_section "$out-1.log" ac-sec-bare > "$out-sec-bare"
    assert_contains "$out-sec-bare" "secret=missing-secret token=missing-secret" \
        "agent-checks (secret): the classify line reports the missing secret and token"
    assert_contains "$out-sec-inline" "WARN: acorg/ac-sec-inline's $wf was not patched (that step's env: is not a block it can add to) — add GH_TOKEN: \${{ github.token }} to the env of the step that runs the runner by hand." \
        "agent-checks (secret): an unrecognized shape names the token line in a WARN too"
    ac_section "$out-1.log" ac-sec-caller > "$out-sec-caller"
    assert_contains "$out-sec-caller" "secret=n/a" \
        "agent-checks (secret): a thin caller (job-level uses:, no steps) reports secret=n/a"
    if ! grep -q "WARN" "$out-sec-caller"; then
        pass "agent-checks (secret): a thin caller gets no WARN about the secret"
    else
        fail "agent-checks (secret): a thin caller gets no WARN about the secret — got: $(grep WARN "$out-sec-caller" | head -2)"
    fi
    ac_section "$out-1.log" ac-sec-current > "$out-sec-current"
    assert_contains "$out-sec-current" "secret=current" \
        "agent-checks (secret): the classify line reports a current secret"
    got=$(gattr_git -C "$bare/acorg_ac-sec-bare" log -1 --format=%B agents-md-sync/workflows 2>/dev/null) || got=""
    if [[ "$got" == *"Adds the PRIVACY_DENYLIST secret to the env of the step in $wf"* \
          && "$got" == *"Adds GH_TOKEN: \${{ github.token }} to the env of the step in $wf"* ]]; then
        pass "agent-checks (secret): the commit says why the workflow was edited"
    else
        fail "agent-checks (secret): the commit says why the workflow was edited — got: $(head -1 <<< "$got")"
    fi
    if grep -qF 'PRIVACY_DENYLIST: ${{ secrets.PRIVACY_DENYLIST }}' "$tmpl/agent-checks.yml" \
       && grep -qF 'PRIVACY_DENYLIST: ${{ secrets.PRIVACY_DENYLIST }}' "$REPO_ROOT/.github/workflows/agent-checks.yml" \
       && grep -qF 'GH_TOKEN: ${{ github.token }}' "$tmpl/agent-checks.yml" \
       && grep -qF 'GH_TOKEN: ${{ github.token }}' "$REPO_ROOT/.github/workflows/agent-checks.yml"; then
        pass "agent-checks (secret): the delivered template and this repo's own workflow both pass the secret"
    else
        fail "agent-checks (secret): the delivered template and this repo's own workflow both pass the secret"
    fi

    # The pull request template: added once, never over a repo's own.
    local prtpl=".github/pull_request_template.md"
    if cmp -s <(ac_show ac-none "$prtpl") "$tmpl/pull_request_template.md" \
       && cmp -s "$REPO_ROOT/$prtpl" "$tmpl/pull_request_template.md"; then
        pass "pull request template (sync): arrives byte for byte, and this repo uses the same one"
    else
        fail "pull request template (sync): arrives byte for byte, and this repo uses the same one"
    fi
    if [[ -z "$(ac_show ac-present-tpl "$prtpl")" && "$(ac_show ac-present-tpl docs/PULL_REQUEST_TEMPLATE.md)" == "own template" ]]; then
        pass "pull request template (sync): a repo with its own template keeps it and gets no second one"
    else
        fail "pull request template (sync): a repo with its own template keeps it and gets no second one"
    fi

    # The privacy-comment-alert lane rides the same switch and the same skips.
    local pca_tmpl="$REPO_ROOT/templates/privacy-comment-alert"
    local pca_scan=".githooks/privacy-comment-scan.py" pca_wf=".github/workflows/privacy-comment-alert.yml"
    if cmp -s <(ac_show ac-none "$pca_scan") "$pca_tmpl/privacy-comment-scan.py" \
       && cmp -s <(ac_show ac-none "$pca_wf") "$pca_tmpl/privacy-comment-alert.yml"; then
        pass "privacy-comment-alert (sync): the scan script and workflow arrive byte for byte"
    else
        fail "privacy-comment-alert (sync): the scan script and workflow arrive byte for byte"
    fi
    if [[ -z "$(ac_show ac-lock "$pca_wf")" ]] && cmp -s <(ac_show ac-lock "$pca_scan") "$pca_tmpl/privacy-comment-scan.py"; then
        pass "privacy-comment-alert (sync): a repo with actions.lock gets the scan script but not the workflow"
    else
        fail "privacy-comment-alert (sync): a repo with actions.lock gets the scan script but not the workflow"
    fi
    assert_contains "$out-lock" "the privacy-comment-alert workflow is not delivered" \
        "privacy-comment-alert (sync): the actions.lock skip is named in the log"
    if [[ -z "$(ac_show ac-platform "$pca_wf")" ]]; then
        pass "privacy-comment-alert (sync): a cms-platform consumer (platform.lock) gets no workflow"
    else
        fail "privacy-comment-alert (sync): a cms-platform consumer (platform.lock) gets no workflow"
    fi
    assert_contains "$out-platform" "privacy-comment-alert: acorg/ac-platform is a cms-platform consumer (platform.lock)" \
        "privacy-comment-alert (sync): the platform.lock skip is named in the log"
    assert_contains "$out-platform" "privacy-comment-alert: acorg/ac-platform is a cms-platform consumer (platform.lock) — the workflow is not delivered; its platform-pin-consistency check rejects any workflow the platform does not dictate. The platform carries it instead" \
        "privacy-comment-alert (sync): the platform.lock line says the platform carries the workflow (#653)"
    got=$(gattr_git -C "$bare/acorg_ac-none" log -1 --format=%B main)
    if [[ "$got" == *"Delivers the privacy-comment-alert check"* ]]; then
        pass "privacy-comment-alert (sync): the commit says what it delivers"
    else
        fail "privacy-comment-alert (sync): the commit says what it delivers"
    fi

    # ── Re-run: nothing left to do ──
    before=$(bare_fleet_fingerprint "$bare")
    rc=0; run_ac_sync "$TEST_DIR/ac-repos-on.yml" "$out-2.log" || rc=$?
    after=$(bare_fleet_fingerprint "$bare")
    if [[ $rc -eq 0 && "$before" == "$after" ]]; then
        pass "agent-checks (re-run): a second run moves no ref"
    else
        fail "agent-checks (re-run): a second run moves no ref — exit $rc"
    fi

    # ── Workflow files go by pull request (ADR 0056) ──
    # ac-none got hooks AND workflows in the real run: the hooks were pushed to
    # main, and the two workflows sit on agents-md-sync/workflows, one commit
    # on top of that main, with a pull request opened for them.
    local wfb="agents-md-sync/workflows" pca_wf=".github/workflows/privacy-comment-alert.yml"
    if gattr_git -C "$bare/acorg_ac-none" cat-file -e "main:$runner" 2>/dev/null \
       && ! gattr_git -C "$bare/acorg_ac-none" cat-file -e "main:$wf" 2>/dev/null \
       && ! gattr_git -C "$bare/acorg_ac-none" cat-file -e "main:$pca_wf" 2>/dev/null; then
        pass "workflow PR: the hooks reach main directly and no workflow file does"
    else
        fail "workflow PR: the hooks reach main directly and no workflow file does"
    fi
    got=$(gattr_git -C "$bare/acorg_ac-none" show --name-only --format= "$wfb" 2>/dev/null | sed '/^$/d' | sort | tr '\n' ' ') || got=""
    if [[ "$got" == "$wf $pca_wf " \
          && "$(gattr_git -C "$bare/acorg_ac-none" rev-parse "$wfb^")" == "$(gattr_git -C "$bare/acorg_ac-none" rev-parse main)" ]]; then
        pass "workflow PR: the branch is one commit on top of main holding exactly the workflow files"
    else
        fail "workflow PR: the branch is one commit on top of main holding exactly the workflow files — files: $got"
    fi
    got=$(gattr_git -C "$bare/acorg_ac-none" log -1 --format=%B "$wfb" 2>/dev/null) || got=""
    if [[ "$got" == "chore: update the fleet-managed workflow files"* \
          && "$got" == *"Files: $wf, $pca_wf"* && "$got" == *"docs/decisions/0056"* ]]; then
        pass "workflow PR: the commit names its files and the ADR"
    else
        fail "workflow PR: the commit names its files and the ADR — got: $(head -1 <<< "$got")"
    fi
    if [[ "$(head -1 "$TEST_DIR/ac-pr-bodies/acorg_ac-none.body")" == "## TLDR" ]] \
       && grep -qF "**Files:** $wf, $pca_wf" "$TEST_DIR/ac-pr-bodies/acorg_ac-none.body" \
       && [[ "$(cat "$TEST_DIR/ac-pr-bodies/acorg_ac-none.title")" == "chore: update the fleet-managed workflow files" ]]; then
        pass "workflow PR: the pull request opens with a TLDR and names its files"
    else
        fail "workflow PR: the pull request opens with a TLDR and names its files"
    fi
    ac_section "$out-1.log" ac-none > "$out-wfpr"
    assert_contains "$out-wfpr" "Opened PR https://github.com/mock/pr/1 for the workflow-file change." \
        "workflow PR: the log names the pull request it opened"
    ac_section "$out-2.log" ac-none > "$out-wfpr-2"
    assert_contains "$out-wfpr-2" "$wfb already proposes this workflow-file change — branch left as it is." \
        "workflow PR: a re-run while the pull request waits leaves the branch alone"

    # A re-push while the pull request is open updates that pull request's
    # title and description, so they name what the branch now holds.
    local seed0="$TEST_DIR/ac-seed-refresh" pr_log="$TEST_DIR/ac-pr-refresh.log"
    rm -rf "$seed0" "$pr_log"; gattr_git clone -q "$bare/acorg_ac-none" "$seed0"
    echo "x" > "$seed0/other.txt"; gattr_git -C "$seed0" add other.txt
    gattr_git -C "$seed0" commit -q -m "main moves on"; gattr_git -C "$seed0" push -q origin HEAD:main
    rc=0; MOCK_OPEN_PR_REPOS="acorg_ac-none" MOCK_PR_LOG="$pr_log" \
        run_ac_sync "$TEST_DIR/ac-repos-on.yml" "$out-refresh.log" || rc=$?
    if [[ $rc -eq 0 ]] && grep -qxF "pr-edited 42" "$pr_log" 2>/dev/null \
       && [[ "$(cat "$TEST_DIR/ac-pr-bodies/acorg_ac-none.edited-title" 2>/dev/null)" == "chore: update the fleet-managed workflow files" ]]; then
        pass "workflow PR: a re-push updates the open pull request's title and description"
    else
        fail "workflow PR: a re-push updates the open pull request's title and description — exit $rc, log: $(tr '\n' '|' < "$pr_log" 2>/dev/null)"
    fi

    # A person's commit on the branch is never forced over: the repo FAILS,
    # named, and the branch keeps the commit.
    local human_tip tree
    tree=$(gattr_git -C "$bare/acorg_ac-none" rev-parse "$wfb^{tree}")
    human_tip=$(GIT_AUTHOR_NAME="A Human" GIT_AUTHOR_EMAIL="human@example.com" \
                GIT_COMMITTER_NAME="A Human" GIT_COMMITTER_EMAIL="human@example.com" \
                gattr_git -C "$bare/acorg_ac-none" commit-tree "$tree" -p "$wfb" -m "a review fix")
    gattr_git -C "$bare/acorg_ac-none" update-ref "refs/heads/$wfb" "$human_tip"
    # A new main commit makes the proposed tree stale, so the run must push.
    local seed="$TEST_DIR/ac-seed-human"
    rm -rf "$seed"; gattr_git clone -q "$bare/acorg_ac-none" "$seed"
    echo "more" > "$seed/notes.txt"; gattr_git -C "$seed" add notes.txt
    gattr_git -C "$seed" commit -q -m "a later main commit"; gattr_git -C "$seed" push -q origin HEAD:main
    rc=0; run_ac_sync "$TEST_DIR/ac-repos-on.yml" "$out-3.log" || rc=$?
    ac_section "$out-3.log" ac-none > "$out-wfpr-3"
    if [[ $rc -ne 0 && "$(gattr_git -C "$bare/acorg_ac-none" rev-parse "$wfb")" == "$human_tip" ]]; then
        pass "workflow PR: a person's commit on the branch stops the run and stays"
    else
        fail "workflow PR: a person's commit on the branch stops the run and stays — exit $rc"
    fi
    assert_contains "$out-wfpr-3" "$wfb carries a commit this sync did not write (committer human@example.com)" \
        "workflow PR: the refusal names the branch and the committer"

    # Where the direct push is rejected (a protected default branch), the
    # fallback pull request already exists for the rest, so the workflow files
    # ride it as a second commit and no separate workflow branch is pushed.
    gattr_git -C "$bare/acorg_ac-none" update-ref -d "refs/heads/$wfb"
    gattr_git -C "$seed" pull -q origin main
    gattr_git -C "$seed" rm -q "$runner"
    gattr_git -C "$seed" commit -q -m "drop the runner"; gattr_git -C "$seed" push -q origin HEAD:main
    install_reject_main_hook "$bare/acorg_ac-none"
    rc=0; run_ac_sync "$TEST_DIR/ac-repos-on.yml" "$out-4.log" || rc=$?
    ac_section "$out-4.log" ac-none > "$out-wfpr-4"
    assert_contains "$out-wfpr-4" "The workflow-file change rides the same pull request: $wf, $pca_wf." \
        "workflow PR (protected): the log says the workflow files ride the fallback pull request"
    if [[ $rc -eq 0 ]] \
       && ! gattr_git -C "$bare/acorg_ac-none" rev-parse -q --verify "refs/heads/$wfb" >/dev/null \
       && [[ "$(gattr_git -C "$bare/acorg_ac-none" log -1 --format=%s agents-md-sync/update 2>/dev/null)" == "chore: update the fleet-managed workflow files" ]] \
       && gattr_git -C "$bare/acorg_ac-none" show --name-only --format= agents-md-sync/update~1 2>/dev/null | grep -qxF "$runner"; then
        pass "workflow PR (protected): one fallback branch carries the rest, then the workflow files"
    else
        fail "workflow PR (protected): one fallback branch carries the rest, then the workflow files — exit $rc"
    fi
    rm -f "$bare/acorg_ac-none/hooks/pre-receive"
}

# The privacy-comment-alert workflow template (issue 636): its parsed shape,
# and the scan script on fixture event files. Patterns are invented.
test_privacy_comment_alert() {
    echo ""
    echo "=== Test: privacy-comment-alert workflow shape and scan script ==="
    local tmpl="$REPO_ROOT/templates/privacy-comment-alert" own="$REPO_ROOT/.github/workflows/privacy-comment-alert.yml"
    local wf got want d="$TEST_DIR/pca" scan ev out rc
    rm -rf "$d"; mkdir -p "$d"
    scan="$tmpl/privacy-comment-scan.py"

    for wf in "$tmpl/privacy-comment-alert.yml" "$own"; do
        local label="${wf#"$REPO_ROOT"/}"
        got=$(yq -r '.on | to_entries | .[] | .key + ":" + (.value.types | join(","))' "$wf" | tr '\n' ' ')
        want="issue_comment:created,edited issues:opened,edited pull_request_review_comment:created,edited pull_request_review:submitted,edited "
        if [[ "$got" == "$want" ]]; then
            pass "privacy-comment-alert: $label triggers on the four comment events"
        else
            fail "privacy-comment-alert: $label triggers on the four comment events — got: $got"
        fi
        got=$(yq -o=json -I=0 '.permissions' "$wf")
        if [[ "$got" == '{"contents":"read"}' ]]; then
            pass "privacy-comment-alert: $label asks for contents: read and nothing more"
        else
            fail "privacy-comment-alert: $label asks for contents: read and nothing more — got: $got"
        fi
        got=$(yq -r '.jobs | to_entries | .[] | .value.steps[] | select(.uses != null and (.uses | test("checkout"))) | .with."persist-credentials"' "$wf")
        if [[ "$got" == "false" ]]; then
            pass "privacy-comment-alert: $label checks out without persisting credentials"
        else
            fail "privacy-comment-alert: $label checks out without persisting credentials — got: $got"
        fi
        # No step interpolates an event field into a shell script.
        got=$(yq -r '.jobs[].steps[] | select(.run != null) | .run' "$wf" | grep -c 'github\.event' || true)
        if [[ "$got" == "0" ]]; then
            pass "privacy-comment-alert: $label never interpolates event data into a run: block"
        else
            fail "privacy-comment-alert: $label never interpolates event data into a run: block"
        fi
    done
    got=$(yq -r '.jobs[].steps[] | select(.uses != null) | .uses' "$tmpl/privacy-comment-alert.yml" | grep -cvE '@[0-9a-f]{40}$' || true)
    if [[ "$got" == "0" ]]; then
        pass "privacy-comment-alert: the template pins every action to a full commit SHA"
    else
        fail "privacy-comment-alert: the template pins every action to a full commit SHA"
    fi
    got=$(yq -r '.on | has("pull_request") or has("push")' "$tmpl/privacy-comment-alert.yml")
    if [[ "$got" == "false" ]]; then
        pass "privacy-comment-alert: the template has no pull_request or push trigger (so it cannot be a required check)"
    else
        fail "privacy-comment-alert: the template has no pull_request or push trigger"
    fi
    # cms-platform's node-unit-lints hold every workflow in its root to three
    # rules the delivered copy must meet, or the sync PR there stays red
    # (cms-platform#1131): a multi-event run-name branches on the trigger, a
    # python3 step follows actions/setup-python, and no job is named `scan`.
    got=$(yq -r '."run-name"' "$tmpl/privacy-comment-alert.yml")
    if [[ "$got" == *"github.event_name =="* ]]; then
        pass "privacy-comment-alert: the template's run-name branches on the trigger"
    else
        fail "privacy-comment-alert: the template's run-name branches on the trigger — got: $got"
    fi
    got=$(yq -r '.jobs | keys | .[]' "$tmpl/privacy-comment-alert.yml")
    if ! grep -qxF -- scan <<<"$got"; then
        pass "privacy-comment-alert: the template has no job named scan"
    else
        fail "privacy-comment-alert: the template has no job named scan"
    fi
    got=$(yq -r '.jobs[].steps[] | select(((.uses // "") | test("^actions/setup-python@")) or ((.run // "") | test("python3"))) | (.uses // "python3")' "$tmpl/privacy-comment-alert.yml")
    got=${got%%$'\n'*}
    if [[ "$got" == actions/setup-python@* ]]; then
        pass "privacy-comment-alert: the template sets up Python before its first python3 step"
    else
        fail "privacy-comment-alert: the template sets up Python before its first python3 step — got: ${got:-none}"
    fi

    # The scan script, template layout (privacy-denylist.py is found in
    # templates/agent-checks) and delivered layout (beside it in .githooks).
    run_scan() {   # <script> <event name> <event json> [PRIVACY_DENYLIST]; sets out, rc
        printf '%s' "$3" > "$d/event.json"
        rc=0
        out=$(env -i PATH="$PATH" GITHUB_EVENT_NAME="$2" GITHUB_EVENT_PATH="$d/event.json" \
              ${4+PRIVACY_DENYLIST="$4"} python3 -I "$1" 2> "$d/err") || rc=$?
    }
    local pat=$'# a comment\nzebra-canary\n\nnever-(zzz)-matches'
    local s
    for s in "$scan" "$REPO_ROOT/.githooks/privacy-comment-scan.py"; do
        local sl="${s#"$REPO_ROOT"/}"
        run_scan "$s" issue_comment '{"comment":{"author_association":"OWNER","body":"see the Zebra-Canary notes"}}' "$pat"
        if [[ $rc -eq 0 && "$out" == "match" ]]; then pass "privacy-comment-alert: $sl prints match for a denylisted comment (any case)"; else fail "privacy-comment-alert: $sl prints match for a denylisted comment — got '$out' rc $rc"; fi
        run_scan "$s" issue_comment '{"comment":{"author_association":"OWNER","body":"nothing here"}}' "$pat"
        if [[ "$out" == "clean" ]]; then pass "privacy-comment-alert: $sl prints clean for a clean comment"; else fail "privacy-comment-alert: $sl prints clean — got '$out'"; fi
        run_scan "$s" issue_comment '{"comment":{"author_association":"OWNER","body":"zebra-canary"}}'
        if [[ "$out" == "no-denylist" ]]; then pass "privacy-comment-alert: $sl prints no-denylist when PRIVACY_DENYLIST is unset"; else fail "privacy-comment-alert: $sl prints no-denylist when unset — got '$out'"; fi
        run_scan "$s" issue_comment '{"comment":{"author_association":"OWNER","body":"zebra-canary"}}' $'# only a comment\n\n'
        if [[ "$out" == "no-denylist" ]]; then pass "privacy-comment-alert: $sl prints no-denylist when the denylist holds no pattern"; else fail "privacy-comment-alert: $sl prints no-denylist for an empty list — got '$out'"; fi
        run_scan "$s" issues '{"issue":{"author_association":"MEMBER","title":"zebra-canary","body":null}}' "$pat"
        if [[ "$out" == "match" ]]; then pass "privacy-comment-alert: $sl scans an issue's title"; else fail "privacy-comment-alert: $sl scans an issue's title — got '$out'"; fi
        run_scan "$s" issues '{"issue":{"author_association":"MEMBER","title":"t","body":"zebra-canary"}}' "$pat"
        if [[ "$out" == "match" ]]; then pass "privacy-comment-alert: $sl scans an issue's body"; else fail "privacy-comment-alert: $sl scans an issue's body — got '$out'"; fi
        run_scan "$s" issue_comment '{"comment":{"author_association":"OWNER","body":"fine"},"issue":{"title":"zebra-canary","body":"zebra-canary"}}' "$pat"
        if [[ "$out" == "clean" ]]; then pass "privacy-comment-alert: $sl leaves the parent issue's text to the issues event"; else fail "privacy-comment-alert: $sl leaves the parent issue's text to the issues event — got '$out'"; fi
        run_scan "$s" pull_request_review '{"review":{"author_association":"COLLABORATOR","body":"zebra-canary"}}' "$pat"
        if [[ "$out" == "match" ]]; then pass "privacy-comment-alert: $sl scans a review body"; else fail "privacy-comment-alert: $sl scans a review body — got '$out'"; fi
        run_scan "$s" pull_request_review '{"review":{"author_association":"COLLABORATOR","body":null}}' "$pat"
        if [[ "$out" == "clean" ]]; then pass "privacy-comment-alert: $sl reads an empty review body as clean"; else fail "privacy-comment-alert: $sl reads an empty review body as clean — got '$out'"; fi
        run_scan "$s" pull_request_review_comment '{"comment":{"author_association":"OWNER","body":"zebra-canary"}}' "$pat"
        if [[ "$out" == "match" ]]; then pass "privacy-comment-alert: $sl scans a review comment"; else fail "privacy-comment-alert: $sl scans a review comment — got '$out'"; fi
        run_scan "$s" push '{"comment":{"author_association":"OWNER","body":"zebra-canary"}}' "$pat"
        if [[ "$out" == "error" ]]; then pass "privacy-comment-alert: $sl prints error for an event it does not scan"; else fail "privacy-comment-alert: $sl prints error for an unscanned event — got '$out'"; fi
        run_scan "$s" issue_comment 'not json' "$pat"
        if [[ "$out" == "error" ]]; then pass "privacy-comment-alert: $sl prints error for an unreadable event file"; else fail "privacy-comment-alert: $sl prints error for an unreadable event file — got '$out'"; fi
        run_scan "$s" issue_comment '{"comment":{"author_association":"OWNER","body":"x"}}' $'(unclosed'
        if [[ "$out" == "error" ]] && ! grep -q 'unclosed' "$d/err"; then pass "privacy-comment-alert: $sl prints error for an invalid pattern, without quoting it"; else fail "privacy-comment-alert: $sl prints error for an invalid pattern without quoting it — got '$out'"; fi
        run_scan "$s" issue_comment '{"comment":{"author_association":"OWNER","body":"the zebra-canary and more text"}}' "$pat"
        if [[ "$out" != *zebra* && "$out" != *canary* && "$(cat "$d/err")" != *zebra* && "$out" != *"#"* ]]; then pass "privacy-comment-alert: $sl never prints the text, the pattern or a number"; else fail "privacy-comment-alert: $sl never prints the text, the pattern or a number"; fi
    done

    # Only a trusted author's text is scanned: an outsider must not be able to
    # test guesses against the denylist, so their text reads "skipped", match or not.
    for s in "$scan" "$REPO_ROOT/.githooks/privacy-comment-scan.py"; do
        local sl="${s#"$REPO_ROOT"/}" assoc
        for assoc in NONE CONTRIBUTOR FIRST_TIME_CONTRIBUTOR FIRST_TIMER MANNEQUIN ""; do
            run_scan "$s" issue_comment '{"comment":{"author_association":"'"$assoc"'","user":{"type":"User"},"body":"zebra-canary"}}' "$pat"
            if [[ "$out" == "skipped" ]]; then pass "privacy-comment-alert: $sl skips a matching comment from author_association '${assoc:-empty}'"; else fail "privacy-comment-alert: $sl skips a matching comment from '${assoc:-empty}' — got '$out'"; fi
        done
        run_scan "$s" issue_comment '{"comment":{"body":"zebra-canary"}}' "$pat"
        if [[ "$out" == "skipped" ]]; then pass "privacy-comment-alert: $sl skips a matching comment with no author information"; else fail "privacy-comment-alert: $sl skips a comment with no author information — got '$out'"; fi
        run_scan "$s" issue_comment '{"comment":{"author_association":"NONE","user":{"type":"User"},"body":"fine"}}' "$pat"
        if [[ "$out" == "skipped" ]]; then pass "privacy-comment-alert: $sl answers an outsider's clean comment the same way (skipped)"; else fail "privacy-comment-alert: $sl answers an outsider's clean comment the same way — got '$out'"; fi
        run_scan "$s" issues '{"issue":{"author_association":"NONE","title":"zebra-canary","body":"x"}}' "$pat"
        if [[ "$out" == "skipped" ]]; then pass "privacy-comment-alert: $sl skips an outsider's matching issue"; else fail "privacy-comment-alert: $sl skips an outsider's matching issue — got '$out'"; fi
        run_scan "$s" pull_request_review '{"review":{"author_association":"CONTRIBUTOR","body":"zebra-canary"}}' "$pat"
        if [[ "$out" == "skipped" ]]; then pass "privacy-comment-alert: $sl skips an outsider's matching review"; else fail "privacy-comment-alert: $sl skips an outsider's matching review — got '$out'"; fi
        run_scan "$s" issue_comment '{"comment":{"author_association":"NONE","user":{"type":"Bot"},"body":"zebra-canary"}}' "$pat"
        if [[ "$out" == "match" ]]; then pass "privacy-comment-alert: $sl scans a Bot's text"; else fail "privacy-comment-alert: $sl scans a Bot's text — got '$out'"; fi
        run_scan "$s" issue_comment '{"comment":{"author_association":"COLLABORATOR","body":"zebra-canary"}}' "$pat"
        if [[ "$out" == "match" ]]; then pass "privacy-comment-alert: $sl scans a collaborator's text"; else fail "privacy-comment-alert: $sl scans a collaborator's text — got '$out'"; fi
        # Line by line, like privacy-denylist.py: `^term$` anchors per line, and a CR does not break `$`.
        run_scan "$s" issue_comment '{"comment":{"author_association":"OWNER","body":"intro\nzebra-canary\r\nmore"}}' $'^zebra-canary$'
        if [[ "$out" == "match" ]]; then pass "privacy-comment-alert: $sl anchors a pattern per line, ignoring a CR"; else fail "privacy-comment-alert: $sl anchors a pattern per line — got '$out'"; fi
        run_scan "$s" issue_comment '{"comment":{"author_association":"OWNER","body":"a zebra-canary b"}}' $'^zebra-canary$'
        if [[ "$out" == "clean" ]]; then pass "privacy-comment-alert: $sl does not match an anchored pattern inside a longer line"; else fail "privacy-comment-alert: $sl anchored pattern inside a longer line — got '$out'"; fi
    done

    # No oracle in the log or the step graph: no step's if: reads the scan
    # result, and nothing in the workflow prints a word that exists only on a match.
    for wf in "$tmpl/privacy-comment-alert.yml" "$own"; do
        local label="${wf#"$REPO_ROOT"/}"
        got=$(yq -r '.jobs[].steps[] | select(.if != null) | .if' "$wf" | grep -c 'steps.scan.outputs.result' || true)
        if [[ "$got" == 0 ]]; then pass "privacy-comment-alert: $label has no step whose if: reads the scan result"; else fail "privacy-comment-alert: $label has a step whose if: reads the scan result"; fi
        got=$(yq -r '.jobs[].steps[].run // ""' "$wf" | grep -ciE '(echo|printf).*(found|match)' || true)
        if [[ "$got" == 0 ]]; then pass "privacy-comment-alert: $label prints no found/not-found line"; else fail "privacy-comment-alert: $label prints a found/not-found line"; fi
    done

    # The fallback loader (no privacy-denylist.py anywhere near the script).
    cp "$scan" "$d/lone-scan.py"
    run_scan "$d/lone-scan.py" issue_comment '{"comment":{"author_association":"OWNER","body":"a ZEBRA-canary"}}' "$pat"
    if [[ "$out" == "match" ]]; then pass "privacy-comment-alert: the fallback loader matches case-insensitively without privacy-denylist.py"; else fail "privacy-comment-alert: the fallback loader matches — got '$out'"; fi
    run_scan "$d/lone-scan.py" issue_comment '{"comment":{"author_association":"OWNER","body":"nothing"}}' "$pat"
    if [[ "$out" == "clean" ]]; then pass "privacy-comment-alert: the fallback loader reads clean"; else fail "privacy-comment-alert: the fallback loader reads clean — got '$out'"; fi
}
