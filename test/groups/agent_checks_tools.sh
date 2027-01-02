# shellcheck shell=bash
# The agent_checks_tools group's tests, sourced by test/run-tests.sh, which owns the
# fixtures, helpers and globals they use. The group's run order is its
# GROUP_agent_checks_tools array in run-tests.sh.

# gha-template-injection: the runner hands changed workflow and action files to
# zizmor and refuses its Medium and High template-injection findings. A stub
# zizmor stands in for the real one (no PyPI, no network): it prints a fixed
# report naming the first .yml it was given, so these tests pin the plumbing
# (which paths go in, which findings refuse, what an unavailable zizmor does).
test_agent_checks_gha_injection() {
    echo ""
    echo "=== Test: agent-checks gha-template-injection (zizmor findings refuse; others pass) ==="
    local repo="$TEST_DIR/ac-gha" out="$TEST_DIR/ac-gha-run" stub="$TEST_DIR/ac-gha-zizmor" rc
    local -a g=(git -C "$repo" -c user.name=Example -c user.email=agent@example.com -c commit.gpgsign=false)
    git init -q -b main "$repo"
    "${g[@]}" commit -q --allow-empty -m base
    # The stub reports, for every file it finds, findings chosen by a marker
    # line in that file: HIGH (refuse), INFO (Informational, pass) or OTHER (a
    # different audit, pass). It also records that it ran.
    cat > "$stub" <<'STUB'
#!/usr/bin/env bash
echo ran >> "$ZIZMOR_STUB_LOG"
first=true
printf '['
while IFS= read -r f; do
  for kind in HIGH INFO OTHER; do
    grep -q "# $kind" "$f" || continue
    case $kind in HIGH) id=template-injection sev=High ;; INFO) id=template-injection sev=Informational ;; OTHER) id=unpinned-uses sev=High ;; esac
    $first || printf ','
    first=false
    printf '{"ident":"%s","determinations":{"severity":"%s"},"locations":[{"symbolic":{"kind":"Related","key":{"Local":{"given_path":"%s"}}},"concrete":{"location":{"start_point":{"row":0}}}},{"symbolic":{"kind":"Primary","key":{"Local":{"given_path":"%s"}}},"concrete":{"location":{"start_point":{"row":6}}}}]}' "$id" "$sev" "$f" "$f"
  done
done < <(find . -name '*.y*ml' | sort)
printf ']\n'
$first && exit 0 || exit 14
STUB
    chmod +x "$stub"
    ac_gha_run() {   # <event...> — run the runner in $repo with the stub; prints the exit code
        local r=0
        # A local run: CI's own GITHUB_ACTIONS=true would make it fail closed.
        (cd "$repo" && env -u GITHUB_ACTIONS GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 AGENT_CHECKS_LOG=off \
            ZIZMOR_STUB_LOG="$out.log" AGENT_CHECKS_ZIZMOR="${AC_GHA_ZIZMOR:-$stub}" \
            bash "$REPO_ROOT/templates/agent-checks/agent-checks" "$@") \
            > "$out.out" 2> "$out.err" < /dev/null || r=$?
        echo "$r"
    }
    mkdir -p "$repo/.github/workflows" "$repo/.github/actions/a" "$repo/docs/.github/workflows"
    rm -f "$out.log"

    # A non-workflow YAML file never reaches zizmor.
    printf 'x: 1 # HIGH\n' > "$repo/docs/notes.yml"
    printf 'x: 1 # HIGH\n' > "$repo/docs/.github/workflows/seed.yml"
    "${g[@]}" add docs
    rc=$(ac_gha_run pre-commit)
    if [[ $rc -eq 0 && ! -e "$out.log" ]]; then
        pass "gha-template-injection: YAML outside .github/workflows/ and action.yml (a fixture's nested .github too) is not audited"
    else
        fail "gha-template-injection: YAML outside the workflow paths is not audited — exit $rc, stub ran: $([[ -e $out.log ]] && echo yes || echo no): $(cat "$out.err")"
    fi

    # A High template-injection refuses with the path, the Primary line and the fix.
    printf 'on: push # HIGH\n' > "$repo/.github/workflows/w.yml"
    "${g[@]}" add .github/workflows/w.yml
    rc=$(ac_gha_run pre-commit)
    if [[ $rc -eq 1 ]] && grep -qF 'agent-checks: .github/workflows/w.yml:7: a ${{ }} expression an outsider can steer' "$out.err" \
       && grep -qF "pass it through the step's env:" "$out.err" && [[ -e "$out.log" ]]; then
        pass "gha-template-injection: a High finding refuses, naming path:line (the Primary location) and the env: fix"
    else
        fail "gha-template-injection: a High finding refuses, naming path:line and the env: fix — exit $rc: $(cat "$out.err")"
    fi
    # It reads the staged blob, not the worktree.
    printf 'on: push\n' > "$repo/.github/workflows/w.yml"
    rc=$(ac_gha_run pre-commit)
    [[ $rc -eq 1 ]] && pass "gha-template-injection: pre-commit audits the staged content, not the worktree" \
        || fail "gha-template-injection: pre-commit audits the staged content, not the worktree — exit $rc"

    # Informational template-injection and other audits pass.
    printf 'on: push # INFO\n# OTHER\n' > "$repo/.github/workflows/w.yml"
    "${g[@]}" add .github/workflows/w.yml
    rc=$(ac_gha_run pre-commit)
    [[ $rc -eq 0 ]] && ! grep -q 'gha-template-injection\|outsider can steer' "$out.err" \
        && pass "gha-template-injection: Informational findings and other zizmor audits do not refuse" \
        || fail "gha-template-injection: Informational findings and other zizmor audits do not refuse — exit $rc: $(cat "$out.err")"

    # A local action's action.yml is audited; ci reads the head commit.
    printf 'runs: {} # HIGH\n' > "$repo/.github/actions/a/action.yml"
    "${g[@]}" add -A .github
    "${g[@]}" commit -q -m "action"
    rc=$(ac_gha_run ci "$("${g[@]}" rev-parse HEAD~1)" HEAD)
    if [[ $rc -eq 1 ]] && grep -qF '.github/actions/a/action.yml:7:' "$out.err" && ! grep -qF 'w.yml:7' "$out.err"; then
        pass "gha-template-injection: ci audits a changed .github/actions/*/action.yml at the head commit"
    else
        fail "gha-template-injection: ci audits a changed local action — exit $rc: $(cat "$out.err")"
    fi

    # zizmor unavailable: a local run warns and passes; CI refuses.
    rc=$(AC_GHA_ZIZMOR="$TEST_DIR/ac-gha-none" ac_gha_run tree HEAD)
    if [[ $rc -eq 0 ]] && grep -qF 'agent-checks (warning): gha-template-injection skipped: zizmor 1.31.1 could not be installed' "$out.err"; then
        pass "gha-template-injection: locally, an unavailable zizmor warns and does not refuse"
    else
        fail "gha-template-injection: locally, an unavailable zizmor warns and does not refuse — exit $rc: $(cat "$out.err")"
    fi
    rc=0
    (cd "$repo" && GITHUB_ACTIONS=true GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 AGENT_CHECKS_LOG=off \
        AGENT_CHECKS_ZIZMOR="$TEST_DIR/ac-gha-none" \
        bash "$REPO_ROOT/templates/agent-checks/agent-checks" tree HEAD) > "$out.out" 2> "$out.err" < /dev/null || rc=$?
    if [[ $rc -eq 1 ]] && grep -qF '::error title=agent-checks gha-template-injection::agent-checks: workflow expressions were not checked' "$out.err"; then
        pass "gha-template-injection: in CI, an unavailable zizmor refuses (CI is the enforcement)"
    else
        fail "gha-template-injection: in CI, an unavailable zizmor refuses — exit $rc: $(cat "$out.err")"
    fi
}

# The lint pass (templates/agent-checks/agent-checks, "Lint pass"): stub tools
# on an isolated PATH emit canned output, so no real linter and no network is
# needed. A line holding LINT_ERR makes a stub report an error on that line,
# LINT_WARN a warning.
test_agent_checks_lint() {
    echo ""
    echo "=== Test: agent-checks lint pass (required tier refuses, advisory warns, config and opt-outs) ==="
    local repo="$TEST_DIR/ac-lint" out="$TEST_DIR/ac-lint-run" bindir="$TEST_DIR/ac-lint-bin" corebin="$TEST_DIR/ac-lint-core" log="$TEST_DIR/ac-lint-stub.log" rc base c
    local -a g=(git -C "$repo" -c user.name=Example -c user.email=agent@example.com -c commit.gpgsign=false)
    local -a AC_LINT_ENV=()
    local AC_LINT_PATH=""
    mkdir -p "$bindir" "$corebin"
    # An isolated PATH: only the tools the runner needs, never a real linter.
    for c in git awk sed grep tr head tail mktemp cat cut sort uname dirname basename id hostname date mv rm mkdir cp chmod wc find tar sha256sum ls ln node bash env xargs gzip; do
        [[ -x "$corebin/$c" ]] || ln -s "$(command -v "$c")" "$corebin/$c" 2> /dev/null || true
    done
    usable_rm_in "$corebin"
    cat > "$bindir/stub-lib" <<'STUB'
# files <args...> — the arguments after `--`
stub_files() { local a seen=false; for a in "$@"; do $seen && printf '%s\n' "$a"; [ "$a" = -- ] && seen=true; done; }
# marker <file> <MARK> — line numbers holding the marker
stub_lines() { grep -n -F -- "$2" "$1" | cut -d: -f1; }
STUB
    cat > "$bindir/shellcheck" <<'STUB'
#!/usr/bin/env bash
. "$(dirname "$0")/stub-lib"
echo "shellcheck $*" >> "$STUB_LOG"
[ -f .shellcheckrc ] && echo "shellcheck cfg .shellcheckrc" >> "$STUB_LOG"
rc=0
while IFS= read -r f; do
  for n in $(stub_lines "$f" LINT_ERR); do echo "$f:$n:1: error: bad thing [SC1073]"; rc=1; done
  for n in $(stub_lines "$f" LINT_WARN); do echo "$f:$n:1: note: meh [SC2086]"; rc=1; done
done < <(stub_files "$@")
exit $rc
STUB
    cat > "$bindir/ruff" <<'STUB'
#!/usr/bin/env bash
. "$(dirname "$0")/stub-lib"
echo "ruff $*" >> "$STUB_LOG"
req=false; case " $* " in *" --select E9,F63,F7,F82 "*) req=true ;; esac
rc=0
while IFS= read -r f; do
  for n in $(stub_lines "$f" LINT_ERR); do echo "$f:$n:1: F821 Undefined name \`x\`"; rc=1; done
  $req || for n in $(stub_lines "$f" LINT_WARN); do echo "$f:$n:1: F401 [*] unused"; rc=1; done
done < <(stub_files "$@")
echo "Found things."
exit $rc
STUB
    cat > "$bindir/actionlint" <<'STUB'
#!/usr/bin/env bash
. "$(dirname "$0")/stub-lib"
echo "actionlint $*" >> "$STUB_LOG"
plain=true; case " $* " in *" -shellcheck "*) plain=false ;; esac
rc=0
while IFS= read -r f; do
  for n in $(stub_lines "$f" LINT_ERR); do echo "$f:$n:1: bad expression [expression]"; rc=1; done
  for n in $(stub_lines "$f" LINT_LABEL); do echo "$f:$n:1: label \"x\" is unknown [runner-label]"; rc=1; done
  $plain || for n in $(stub_lines "$f" LINT_WARN); do echo "$f:$n:1: shellcheck reported issue in this script: SC2086:info [shellcheck]"; rc=1; done
done < <(stub_files "$@")
exit $rc
STUB
    cat > "$bindir/pwsh" <<'STUB'
#!/usr/bin/env bash
. "$(dirname "$0")/stub-lib"
echo "pwsh $*" >> "$STUB_LOG"
case " $* " in *" -Command "*) exit 0 ;; esac
while [ $# -gt 0 ]; do case "$1" in -List) list=$2; shift ;; -Settings) echo "pwsh settings=$2" >> "$STUB_LOG"; shift ;; esac; shift; done
while IFS= read -r f; do
  for n in $(stub_lines "$f" LINT_ERR); do echo "$f:$n:1: Error: PSBadThing: bad thing"; done
  for n in $(stub_lines "$f" LINT_WARN); do echo "$f:$n:1: Warning: PSMeh: meh"; done
done < "$list"
STUB
    cat > "$bindir/ruby" <<'STUB'
#!/usr/bin/env bash
echo "ruby $*" >> "$STUB_LOG"
f=${@: -1}
if grep -qF LINT_ERR "$f"; then echo "$f:2: syntax error, unexpected end-of-input" >&2; exit 1; fi
echo "Syntax OK"
STUB
    chmod +x "$bindir"/*
    for c in git awk sed grep tr head tail mktemp cat cut sort uname dirname basename id hostname date mv rm mkdir cp chmod wc find tar sha256sum ls ln node bash env xargs gzip; do
        ln -sf "$corebin/$c" "$bindir/$c" 2> /dev/null || true
    done
    git init -q -b main "$repo"
    "${g[@]}" commit -q --allow-empty -m base
    ac_lint_run() {   # <runner args...> — prints the exit code
        local r=0
        (cd "$repo" && env -u GITHUB_ACTIONS -u GITHUB_EVENT_NAME -u GITHUB_EVENT_PATH -u AGENT_CHECKS_LINT \
            GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 AGENT_CHECKS_LOG=off STUB_LOG="$log" \
            PATH="${AC_LINT_PATH:-$bindir}" ${AC_LINT_ENV[@]+"${AC_LINT_ENV[@]}"} \
            "$corebin/bash" "$REPO_ROOT/templates/agent-checks/agent-checks" "$@") \
            > "$out.out" 2> "$out.err" < /dev/null || r=$?
        echo "$r"
    }
    ac_lint_reset() { "${g[@]}" rm -q -r -f --cached . > /dev/null 2>&1 || true; find "$repo" -mindepth 1 -maxdepth 1 ! -name .git -exec rm -rf {} +; : > "$log"; AC_LINT_ENV=(); AC_LINT_PATH=""; }
    ac_lint_reset
    mkdir -p "$repo/.github/workflows" "$repo/.githooks"

    # ── required tier: one refusal per tool, whole-file, with path:line ──
    printf '#!/bin/bash\n# LINT_ERR\n' > "$repo/a.sh"
    printf 'x = 1\n# LINT_ERR\n' > "$repo/a.py"
    printf 'on: push\n# LINT_ERR\n' > "$repo/.github/workflows/w.yml"
    printf '# LINT_ERR\n' > "$repo/a.ps1"
    printf 'var x = ;\n' > "$repo/a.js"
    printf '# LINT_ERR\n' > "$repo/a.rb"
    "${g[@]}" add -A
    rc=$(ac_lint_run pre-commit)
    if [[ $rc -eq 1 ]] \
       && grep -qF 'agent-checks: a.sh:2: shellcheck: bad thing [SC1073]' "$out.err" \
       && grep -qF 'agent-checks: a.py:2: ruff: F821 Undefined name' "$out.err" \
       && grep -qF 'agent-checks: .github/workflows/w.yml:2: actionlint: bad expression [expression]' "$out.err" \
       && grep -qF 'agent-checks: a.ps1:1: PSScriptAnalyzer: PSBadThing: bad thing' "$out.err" \
       && grep -qF "agent-checks: a.js:1: node --check: SyntaxError" "$out.err" \
       && grep -qF 'agent-checks: a.rb:2: ruby -wc: ' "$out.err"; then
        pass "lint (required): a shellcheck, ruff, actionlint, PSScriptAnalyzer, node --check and ruby -wc error each refuses with path:line"
    else
        fail "lint (required): each tool's error refuses with path:line — exit $rc: $(cat "$out.err")"
    fi
    # The ruff run that refuses is the explicit required select list, with the repo's excludes kept.
    if grep -qF 'ruff check --no-cache --force-exclude --select E9,F63,F7,F82 --output-format=concise' "$log"; then
        pass "lint (required): ruff runs with --select E9,F63,F7,F82 (syntax errors and undefined names, not unused imports)"
    else
        fail "lint (required): ruff runs with --select E9,F63,F7,F82 — log: $(cat "$log")"
    fi
    # The same F821 must not also print as a warning (the tiers do not overlap).
    if ! grep -q 'warning.*F821\|warning.*SC1073\|warning.*bad expression' "$out.err"; then
        pass "lint: a finding in the required tier is not repeated as an advisory warning"
    else
        fail "lint: a finding in the required tier is not repeated as an advisory warning: $(cat "$out.err")"
    fi

    # ── run log: lint refusals count as check names ──
    rc=0
    (cd "$repo" && env -u GITHUB_ACTIONS -u AGENT_CHECKS_LINT GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 \
        AGENT_CHECKS_LOG="$out.jsonl" STUB_LOG="$log" PATH="$bindir" "$corebin/bash" "$REPO_ROOT/templates/agent-checks/agent-checks" pre-commit) > /dev/null 2>&1 < /dev/null || rc=$?
    if grep -q '"failed":\[[^]]*"lint-required-shell"' "$out.jsonl" && grep -q '"lint-required-python"' "$out.jsonl" \
       && grep -q '"lint-required-workflow"' "$out.jsonl" && grep -q '"lint-required-javascript"' "$out.jsonl"; then
        pass "lint: the run log names each refusal lint-required-<language>"
    else
        fail "lint: the run log names each refusal lint-required-<language> — $(cat "$out.jsonl" 2> /dev/null)"
    fi

    # ── advisory tier: warns, never changes the exit status ──
    ac_lint_reset
    mkdir -p "$repo/.github/workflows"
    printf '#!/bin/bash\n# LINT_WARN\n' > "$repo/a.sh"
    printf 'x = 1\n# LINT_WARN\n' > "$repo/a.py"
    printf 'on: push\n# LINT_WARN\n# LINT_LABEL\n' > "$repo/.github/workflows/w.yml"
    printf '# LINT_WARN\n' > "$repo/a.ps1"
    "${g[@]}" add -A
    rc=$(ac_lint_run pre-commit)
    if [[ $rc -eq 0 ]] \
       && grep -qF 'agent-checks (warning): a.sh:2: shellcheck: note: meh [SC2086]' "$out.err" \
       && grep -qF 'agent-checks (warning): a.py:2: ruff: F401 [*] unused' "$out.err" \
       && grep -qF 'agent-checks (warning): .github/workflows/w.yml:2: actionlint: shellcheck reported issue' "$out.err" \
       && grep -qF 'agent-checks (warning): .github/workflows/w.yml:3: actionlint: label "x" is unknown [runner-label]' "$out.err" \
       && grep -qF 'agent-checks (warning): a.ps1:1: PSScriptAnalyzer: PSMeh: meh' "$out.err"; then
        pass "lint (advisory): warnings print as agent-checks (warning) lines, a runner-label finding is advisory, and the exit status stays 0"
    else
        fail "lint (advisory): warnings print and the exit status stays 0 — exit $rc: $(cat "$out.err")"
    fi
    AC_LINT_ENV=(GITHUB_ACTIONS=true AGENT_CHECKS_ZIZMOR="$TEST_DIR/no-zizmor" AGENT_CHECKS_LINT_FETCH=/nonexistent)
    rc=$(ac_lint_run pre-commit)
    # (the workflow file also reaches zizmor, which has no python here: its own refusal, not lint's)
    if grep -qF '::warning file=a.sh,line=2,title=agent-checks lint shellcheck::note: meh [SC2086]' "$out.err" && ! grep -qF 'lint-required' "$out.err"; then
        pass "lint (advisory): in CI a warning is a ::warning file=,line= annotation"
    else
        fail "lint (advisory): in CI a warning is a ::warning file=,line= annotation — exit $rc: $(cat "$out.err")"
    fi
    AC_LINT_ENV=()

    # ── changed lines only (pre-commit, ci); tree shows all ──
    ac_lint_reset
    printf '#!/bin/bash\n# LINT_WARN old\nx=1\n' > "$repo/old.sh"
    "${g[@]}" add -A && "${g[@]}" commit -q -m "old.sh"
    base=$("${g[@]}" rev-parse HEAD)
    printf '#!/bin/bash\n# LINT_WARN old\nx=1\n# LINT_WARN new\n' > "$repo/old.sh"
    "${g[@]}" add -A
    rc=$(ac_lint_run pre-commit)
    if [[ $rc -eq 0 ]] && grep -qF 'old.sh:4: shellcheck' "$out.err" && ! grep -qF 'old.sh:2: shellcheck' "$out.err"; then
        pass "lint (changed lines): pre-commit warns only on the staged hunk, not on older lines of the file"
    else
        fail "lint (changed lines): pre-commit warns only on the staged hunk — exit $rc: $(cat "$out.err")"
    fi
    "${g[@]}" commit -q -m "new line"
    rc=$(ac_lint_run ci "$base" HEAD)
    if [[ $rc -eq 0 ]] && grep -qF 'old.sh:4: shellcheck' "$out.err" && ! grep -qF 'old.sh:2: shellcheck' "$out.err"; then
        pass "lint (changed lines): ci warns only on lines changed between base and head"
    else
        fail "lint (changed lines): ci warns only on lines changed between base and head — exit $rc: $(cat "$out.err")"
    fi
    rc=$(ac_lint_run tree HEAD)
    if [[ $rc -eq 0 ]] && grep -qF 'old.sh:4: shellcheck' "$out.err" && grep -qF 'old.sh:2: shellcheck' "$out.err"; then
        pass "lint (changed lines): tree mode reports every finding"
    else
        fail "lint (changed lines): tree mode reports every finding — exit $rc: $(cat "$out.err")"
    fi
    # The required tier covers the whole changed file: an old error refuses when any line is touched.
    printf '#!/bin/bash\n# LINT_ERR old\nx=1\n# touched\n' > "$repo/old.sh"
    "${g[@]}" add -A
    rc=$(ac_lint_run pre-commit)
    if [[ $rc -eq 1 ]] && grep -qF 'agent-checks: old.sh:2: shellcheck: bad thing' "$out.err"; then
        pass "lint (changed lines): a required-tier error on an untouched line of a changed file still refuses"
    else
        fail "lint (changed lines): a required-tier error anywhere in a changed file refuses — exit $rc: $(cat "$out.err")"
    fi
    # Advisory output is capped per file.
    ac_lint_reset
    { printf '#!/bin/bash\n'; for c in $(seq 1 25); do printf '# LINT_WARN %s\n' "$c"; done; } > "$repo/many.sh"
    "${g[@]}" add -A
    rc=$(ac_lint_run pre-commit)
    if [[ $rc -eq 0 && "$(grep -c 'many.sh:[0-9]*: shellcheck' "$out.err")" -eq 20 ]] && grep -qF 'many.sh: 5 more findings in this file are not shown' "$out.err"; then
        pass "lint (advisory): at most 20 findings per file print, then a count of the rest"
    else
        fail "lint (advisory): at most 20 findings per file print, then a count — exit $rc: $(grep -c 'many.sh' "$out.err") lines"
    fi

    # ── a missing tool locally: one notice, no refusal, no network ──
    ac_lint_reset
    printf '#!/bin/bash\n# LINT_ERR\n' > "$repo/a.sh"
    printf '#!/bin/bash\n# LINT_ERR\n' > "$repo/b.sh"
    "${g[@]}" add -A
    "${g[@]}" commit -q -m "two shell files"
    printf '# touched\n' >> "$repo/a.sh"; printf '# touched\n' >> "$repo/b.sh"
    "${g[@]}" add -A
    AC_LINT_PATH="$corebin"
    rc=$(ac_lint_run pre-commit)
    if [[ $rc -eq 0 && "$(grep -c '^agent-checks (NOT RUN): shell lint did not run: shellcheck is not on PATH' "$out.err")" -eq 1 ]] \
       && ! grep -qF 'agent-checks (warning): shell lint did not run' "$out.err"; then
        pass "lint (missing tool): locally it skips the language with ONE plainly labeled NOT RUN notice and does not refuse"
    else
        fail "lint (missing tool): locally one notice, no refusal — exit $rc: $(cat "$out.err")"
    fi
    AC_LINT_PATH=""

    # ── CI installs a pinned tool; a bad digest or a failed download refuses ──
    if [[ "$(uname -s)" == Linux ]]; then
        local pkg="$TEST_DIR/ac-lint-pkg" arch digest
        arch=$(uname -m); [[ $arch == amd64 ]] && arch=x86_64; [[ $arch == arm64 ]] && arch=aarch64
        mkdir -p "$pkg/shellcheck-v0.11.0"
        # Only the named member is extracted, so the stub carries its helpers inline.
        { head -n 1 "$bindir/shellcheck"; cat "$bindir/stub-lib"; tail -n +2 "$bindir/shellcheck" | grep -v '^\. '; } > "$pkg/shellcheck-v0.11.0/shellcheck"
        chmod +x "$pkg/shellcheck-v0.11.0/shellcheck"
        tar -czf "$pkg.tar.gz" -C "$pkg" shellcheck-v0.11.0
        digest=$(sha256sum "$pkg.tar.gz" | cut -d' ' -f1)
        cat > "$TEST_DIR/ac-lint-fetch" <<'STUB'
#!/usr/bin/env bash
echo "$1" >> "$FETCH_LOG"
[ -z "${FETCH_FAIL:-}" ] || exit 22
cp "$FETCH_TARBALL" "$2"
STUB
        chmod +x "$TEST_DIR/ac-lint-fetch"
        rm -f "$TEST_DIR/ac-lint-fetch.log"
        AC_LINT_PATH="$corebin"
        AC_LINT_ENV=(GITHUB_ACTIONS=true AGENT_CHECKS_ZIZMOR="$TEST_DIR/no-zizmor" AGENT_CHECKS_LINT_FETCH="$TEST_DIR/ac-lint-fetch" FETCH_LOG="$TEST_DIR/ac-lint-fetch.log" FETCH_TARBALL="$pkg.tar.gz" AGENT_CHECKS_LINT_TEST_SHA256="$digest")
        rc=$(ac_lint_run tree HEAD)
        if [[ $rc -eq 1 ]] && grep -qF '::error title=agent-checks lint-required-shell::agent-checks: a.sh:2: shellcheck: bad thing' "$out.err" \
           && grep -qF "koalaman/shellcheck/releases/download/v0.11.0/shellcheck-v0.11.0.linux.$arch.tar.gz" "$TEST_DIR/ac-lint-fetch.log"; then
            pass "lint (CI): a missing shellcheck is downloaded from its pinned release URL, digest-verified, and run"
        else
            fail "lint (CI): a missing shellcheck is downloaded from its pinned release, verified and run — exit $rc: $(cat "$out.err")"
        fi
        # The pinned digest is the real one, so the stub archive (not the test override) is refused.
        AC_LINT_ENV=(GITHUB_ACTIONS=true AGENT_CHECKS_ZIZMOR="$TEST_DIR/no-zizmor" AGENT_CHECKS_LINT_FETCH="$TEST_DIR/ac-lint-fetch" FETCH_LOG="$TEST_DIR/ac-lint-fetch.log" FETCH_TARBALL="$pkg.tar.gz")
        rc=$(ac_lint_run tree HEAD)
        if [[ $rc -eq 1 ]] && grep -qF '::error title=agent-checks lint-tool-install::' "$out.err" && grep -qF 'did not match its pinned sha256' "$out.err" \
           && ! grep -qF 'shellcheck: bad thing' "$out.err"; then
            pass "lint (CI): a download whose sha256 does not match the pin is refused and never run"
        else
            fail "lint (CI): a download whose sha256 does not match the pin is refused — exit $rc: $(cat "$out.err")"
        fi
        AC_LINT_ENV=(GITHUB_ACTIONS=true AGENT_CHECKS_ZIZMOR="$TEST_DIR/no-zizmor" AGENT_CHECKS_LINT_FETCH="$TEST_DIR/ac-lint-fetch" FETCH_LOG="$TEST_DIR/ac-lint-fetch.log" FETCH_TARBALL="$pkg.tar.gz" FETCH_FAIL=1)
        rc=$(ac_lint_run tree HEAD)
        if [[ $rc -eq 1 ]] && grep -qF 'shellcheck could not be downloaded from https://github.com/koalaman/shellcheck/' "$out.err"; then
            pass "lint (CI): a failed download refuses (fail closed) with a clear message"
        else
            fail "lint (CI): a failed download refuses — exit $rc: $(cat "$out.err")"
        fi
        # A platform with no pin (a Windows runner) skips with a notice, not a refusal.
        mkdir -p "$TEST_DIR/ac-lint-winuname"
        printf '#!/bin/sh\ncase "$1" in -s) echo MINGW64_NT-10.0 ;; -m) echo x86_64 ;; *) echo MINGW64_NT-10.0 ;; esac\n' > "$TEST_DIR/ac-lint-winuname/uname"
        chmod +x "$TEST_DIR/ac-lint-winuname/uname"
        rm -f "$TEST_DIR/ac-lint-fetch.log"
        AC_LINT_PATH="$TEST_DIR/ac-lint-winuname:$corebin"
        AC_LINT_ENV=(GITHUB_ACTIONS=true AGENT_CHECKS_ZIZMOR="$TEST_DIR/no-zizmor" AGENT_CHECKS_LINT_FETCH="$TEST_DIR/ac-lint-fetch" FETCH_LOG="$TEST_DIR/ac-lint-fetch.log" FETCH_TARBALL="$pkg.tar.gz")
        rc=$(ac_lint_run tree HEAD)
        if [[ $rc -eq 0 ]] && ! grep -qF 'lint-tool-install' "$out.err" \
           && grep -qF 'no pinned release binary exists for this platform (MINGW64_NT-10.0 x86_64)' "$out.err" \
           && [[ ! -e "$TEST_DIR/ac-lint-fetch.log" ]]; then
            pass "lint (CI): a platform with no pinned binary skips with a notice and downloads nothing"
        else
            fail "lint (CI): a platform with no pinned binary skips with a notice — exit $rc: $(cat "$out.err")"
        fi
        AC_LINT_PATH="$corebin"
        # With the tool opted out, CI downloads nothing.
        mkdir -p "$repo/.agent-checks"
        printf 'shell=off\n' > "$repo/.agent-checks/lint.conf"
        "${g[@]}" add -A && "${g[@]}" commit -q -m "opt out of shell lint"
        rm -f "$TEST_DIR/ac-lint-fetch.log"
        rc=$(ac_lint_run tree HEAD)
        if [[ $rc -eq 0 && ! -e "$TEST_DIR/ac-lint-fetch.log" ]]; then
            pass "lint (CI): a language turned off in lint.conf downloads nothing"
        else
            fail "lint (CI): a language turned off in lint.conf downloads nothing — exit $rc: $(cat "$out.err")"
        fi
        AC_LINT_ENV=(); AC_LINT_PATH=""
    else
        echo "  SKIP: lint (CI) install tests need Linux release binaries"
    fi

    # ── a repo's own config wins ──
    ac_lint_reset
    printf 'x = 1\n# LINT_WARN\n' > "$repo/plain.py"
    "${g[@]}" add -A
    rc=$(ac_lint_run pre-commit)
    if grep -qF -- '--select F,B,PLE,PLW,W605,E711' "$log" && grep -qF 'agent-checks (warning): plain.py:2: ruff' "$out.err"; then
        pass "lint (config): with no ruff config the advisory tier uses the fleet's default rule set"
    else
        fail "lint (config): the advisory tier uses the fleet's default rule set — $(cat "$log")"
    fi
    ac_lint_reset
    mkdir -p "$repo/pkg"
    printf '[tool.ruff]\nline-length = 100\n' > "$repo/pyproject.toml"
    printf 'x = 1\n# LINT_WARN\n' > "$repo/pkg/m.py"
    printf '#!/bin/bash\n' > "$repo/s.sh"; printf 'disable=SC2086\n' > "$repo/.shellcheckrc"
    printf '# LINT_WARN\n' > "$repo/a.ps1"; printf '@{ ExcludeRules = @() }\n' > "$repo/PSScriptAnalyzerSettings.psd1"
    "${g[@]}" add -A
    rc=$(ac_lint_run pre-commit)
    if [[ $rc -eq 0 ]] \
       && grep -qF 'ruff check --no-cache --force-exclude --output-format=concise -- pkg/m.py' "$log" \
       && ! grep -F 'ruff check' "$log" | grep -F -- '--ignore' | grep -qF 'pkg/m.py' \
       && grep -qF 'shellcheck cfg .shellcheckrc' "$log" \
       && grep -qF 'pwsh settings=./PSScriptAnalyzerSettings.psd1' "$log"; then
        pass "lint (config): a repo's ruff table, .shellcheckrc and PSScriptAnalyzerSettings.psd1 are used, from the content being checked"
    else
        fail "lint (config): a repo's own ruff, shellcheck and PSScriptAnalyzer config are used — exit $rc: $(cat "$log")"
    fi

    # ── lint.conf opt-outs ──
    ac_lint_reset
    mkdir -p "$repo/.agent-checks"
    printf '#!/bin/bash\n# LINT_ERR\n# LINT_WARN\n' > "$repo/a.sh"
    printf 'x = 1\n# LINT_ERR\n# LINT_WARN\n' > "$repo/a.py"
    printf 'python=off\n' > "$repo/.agent-checks/lint.conf"
    "${g[@]}" add -A
    rc=$(ac_lint_run pre-commit)
    if [[ $rc -eq 1 ]] && grep -qF 'a.sh:2: shellcheck' "$out.err" && ! grep -qF 'a.py' "$out.err" && ! grep -qF 'ruff' "$log"; then
        pass "lint (opt-out): python=off skips ruff entirely and leaves shell linted"
    else
        fail "lint (opt-out): python=off skips ruff — exit $rc: $(cat "$out.err")"
    fi
    printf '# a comment\nrequired = off\n' > "$repo/.agent-checks/lint.conf"
    "${g[@]}" add -A
    rc=$(ac_lint_run pre-commit)
    if [[ $rc -eq 0 ]] && grep -qF 'agent-checks (warning): a.sh:3: shellcheck' "$out.err"; then
        pass "lint (opt-out): required=off removes the refusals and keeps the warnings"
    else
        fail "lint (opt-out): required=off removes the refusals — exit $rc: $(cat "$out.err")"
    fi
    printf 'advisory=off\n' > "$repo/.agent-checks/lint.conf"
    "${g[@]}" add -A
    rc=$(ac_lint_run pre-commit)
    if [[ $rc -eq 1 ]] && grep -qF 'agent-checks: a.sh:2: shellcheck' "$out.err" && ! grep -qF 'agent-checks (warning): a.sh' "$out.err"; then
        pass "lint (opt-out): advisory=off keeps the refusals and removes the warnings"
    else
        fail "lint (opt-out): advisory=off removes the warnings — exit $rc: $(cat "$out.err")"
    fi
    mkdir -p "$repo/gen"; printf '#!/bin/bash\n# LINT_ERR\n' > "$repo/gen/g.sh"; printf 'x = 1\n# LINT_ERR\n' > "$repo/gen/g.py"
    printf 'shell.required=off\nshell.advisory=on\npython.advisory=off\nnonsense\npython=maybe\n$(touch %s/pwned)=off\nexclude=gen/*\nexclude=a;b\n' "$TEST_DIR" > "$repo/.agent-checks/lint.conf"
    "${g[@]}" add -A
    rc=$(ac_lint_run pre-commit)
    if [[ $rc -eq 1 ]] && grep -qF 'a.py:2: ruff' "$out.err" && grep -qF 'agent-checks (warning): a.sh:3: shellcheck' "$out.err" && ! grep -qF 'agent-checks: a.sh' "$out.err" \
       && [[ "$(grep -c 'lint.conf line [0-9]* is not' "$out.err")" -eq 4 ]] && [[ ! -e "$TEST_DIR/pwned" ]] && ! grep -qF 'gen/' "$out.err"; then
        pass "lint (opt-out): per-language tier keys and exclude= globs work; unknown lines warn once each and are never executed"
    else
        fail "lint (opt-out): per-language tier keys work, unknown lines warn and are never executed — exit $rc: $(cat "$out.err")"
    fi
    rm -f "$repo/.agent-checks/lint.conf"; "${g[@]}" add -A
    AC_LINT_ENV=(AGENT_CHECKS_LINT=off)
    : > "$log"
    rc=$(ac_lint_run pre-commit)
    AC_LINT_ENV=()
    if [[ $rc -eq 0 && ! -s "$log" ]]; then
        pass "lint (opt-out): AGENT_CHECKS_LINT=off runs no linter"
    else
        fail "lint (opt-out): AGENT_CHECKS_LINT=off runs no linter — exit $rc: $(cat "$log")"
    fi

    # ── untrusted names, skips and file types ──
    ac_lint_reset
    mkdir -p "$repo/fixtures" "$repo/node_modules/p"
    printf '#!/bin/bash\n# LINT_ERR\n' > "$repo/-dash.sh"
    printf '#!/bin/bash\n# LINT_ERR\n' > "$repo/a b.sh"
    printf '#!/bin/bash\n# LINT_ERR\n' > "$repo/\$(touch pwned).sh"
    printf '#!/bin/bash\n# LINT_ERR\n' > "$repo/$(printf 'NEW\nLINEFILE').sh"
    printf '#!/bin/bash\n# LINT_ERR\n' > "$repo/fixtures/x.sh"
    printf '#!/bin/bash\n# LINT_ERR\n' > "$repo/node_modules/p/x.sh"
    printf '#!/usr/bin/env zsh\n# LINT_ERR\n' > "$repo/z.sh"
    printf '#!/usr/bin/env bash\n# LINT_ERR\n' > "$repo/runme"
    printf 'plain text LINT_ERR\n' > "$repo/NOTES"
    printf '# LINT_ERR\n' > "$repo/target.sh.txt"
    ln -s target.sh.txt "$repo/link.sh"
    printf -- '---\n---\nvar x = ;\n' > "$repo/page.js"
    "${g[@]}" add -A
    rc=$(ac_lint_run pre-commit)
    if [[ $rc -eq 1 ]] \
       && grep -qF 'agent-checks: -dash.sh:2: shellcheck' "$out.err" \
       && grep -qF 'agent-checks: a b.sh:2: shellcheck' "$out.err" \
       && grep -qF 'agent-checks: $(touch pwned).sh:2: shellcheck' "$out.err" \
       && grep -qF 'agent-checks: runme:2: shellcheck' "$out.err" \
       && ! grep -qE 'fixtures|node_modules|z\.sh|NOTES|link\.sh|page\.js|LINEFILE' "$out.err" \
       && [[ ! -e "$repo/pwned" ]]; then
        pass "lint (names): spaces, leading dashes and shell metacharacters in names are data; fixtures, vendored, newline-named, symlinked, zsh and front-matter files are skipped; an extensionless shebang file is linted"
    else
        fail "lint (names): untrusted names are data and the skip rules hold — exit $rc: $(cat "$out.err")"
    fi
    # Every tool call passes the files after `--`.
    if grep -F 'shellcheck ' "$log" | grep -vF -- ' -- ' | grep -q .; then
        fail "lint (names): shellcheck is always called with -- before the file names"
    else
        pass "lint (names): shellcheck is always called with -- before the file names"
    fi
    ac_lint_reset
}

test_agent_checks_british_spelling() {
    echo ""
    echo "=== Test: agent-checks warns on British spelling in prose and never blocks ==="
    local tmpl="$REPO_ROOT/templates/agent-checks" mods="$REPO_ROOT/node_modules"
    local repo="$TEST_DIR/ac-british" out="$TEST_DIR/ac-british" rc got
    if [[ ! -f "$mods/markdown-it/package.json" ]]; then
        fail "british-spelling: markdown-it is installed in $mods (run npm ci at the repo root)"
        return
    fi
    rm -rf "$repo"
    mkdir -p "$repo"
    git init -q "$repo"
    git -C "$repo" remote add origin https://github.com/example-owner/widgets.git
    printf '%s\n' \
        '# AGENTS.md' \
        '' \
        '## Repo-specific additions' \
        '' \
        'Keep the colour and behaviour stable.' \
        '' \
        'Organise, recognise, catalogue, programme, centre, favour, honour and analyse.' \
        '' \
        'Color, behavior, organize, analyses, licence and a centered view are fine.' \
        '' \
        'Inline `colour`, a [colour link](https://example.com/colour) and https://example.com/colour are exempt.' \
        '' \
        '```' \
        'colour in code' \
        '```' \
        '' \
        'The honourable exception is quoted here.' > "$repo/AGENTS.md"
    git -C "$repo" add -A
    GIT_CONFIG_GLOBAL=/dev/null git -C "$repo" -c user.name=Example -c user.email=agent@example.com commit -q -m base
    rc=0
    (cd "$repo" && env -u GITHUB_ACTIONS -u RUNNER_TEMP GIT_CONFIG_GLOBAL=/dev/null AGENT_CHECKS_DATED_PHRASING_MODULES="$mods" \
        bash "$tmpl/agent-checks" tree) > "$out.out" 2> "$out.err" || rc=$?
    got=$(sed -n 's/^agent-checks (warning): AGENTS.md:\([0-9]*\): British spelling: "\([^"]*\)".*/\1:\2/p' "$out.err" | tr '\n' ' ')
    if [[ $rc -eq 0 && "$got" == "5:colour 5:behaviour 7:Organise 7:recognise 7:catalogue 7:programme 7:centre 7:favour 7:honour 7:analyse 17:honourable " ]]; then
        pass "british-spelling: listed words warn in prose at their line, the exit stays 0, and American forms, code, links and URLs do not warn"
    else
        fail "british-spelling: listed words warn in prose at their line, the exit stays 0 — exit $rc, got: $got"
    fi
    if grep -qF 'AGENTS.md:5: British spelling: "colour". The fleet writes American English (color).' "$out.err" \
       && grep -qF '.agent-checks/dated-phrasing-allowlist.txt' "$out.err"; then
        pass "british-spelling: a warning names the word, the American form and the allowlist"
    else
        fail "british-spelling: a warning names the word, the American form and the allowlist — $(head -2 "$out.err")"
    fi
    mkdir -p "$repo/.agent-checks"
    echo 'example-owner/widgets AGENTS.md :: The honourable exception' > "$repo/.agent-checks/dated-phrasing-allowlist.txt"
    git -C "$repo" add -A
    GIT_CONFIG_GLOBAL=/dev/null git -C "$repo" -c user.name=Example -c user.email=agent@example.com commit -q -m allow
    rc=0
    (cd "$repo" && env -u GITHUB_ACTIONS -u RUNNER_TEMP GIT_CONFIG_GLOBAL=/dev/null AGENT_CHECKS_DATED_PHRASING_MODULES="$mods" \
        bash "$tmpl/agent-checks" tree) > "$out.out" 2> "$out.err" || rc=$?
    if [[ $rc -eq 0 ]] && ! grep -qF 'honourable' "$out.err" && grep -qF 'British spelling: "colour"' "$out.err"; then
        pass "british-spelling: the repo allowlist silences its entry's block only"
    else
        fail "british-spelling: the repo allowlist silences its entry's block only — exit $rc: $(head -3 "$out.err")"
    fi
}

test_agent_checks_dated_phrasing() {
    echo ""
    echo "=== Test: agent-checks warns on dated phrasing and never blocks ==="
    local tmpl="$REPO_ROOT/templates/agent-checks" mods="$REPO_ROOT/node_modules"
    local repo="$TEST_DIR/ac-dated" out="$TEST_DIR/ac-dated" rc got line label n
    if [[ ! -f "$mods/markdown-it/package.json" ]]; then
        fail "dated-phrasing: markdown-it is installed in $mods (run npm ci at the repo root)"
        return
    fi
    rm -rf "$repo"
    mkdir -p "$repo/skills/x" "$repo/agents-md" "$repo/.claude/hooks" "$repo/notes"
    git init -q "$repo"
    git -C "$repo" remote add origin https://github.com/example-owner/widgets.git
    printf '%s\n' \
        '# AGENTS.md' \
        '' \
        'Managed text: the runner is now current, since 2026-01-02.' \
        '' \
        '## Repo-specific additions' \
        '' \
        'The build is now green.' \
        '' \
        'Fixed on 2026-08-29 by hand.' \
        '' \
        '```' \
        'code: the build is now green, 2026-08-29' \
        '```' \
        '' \
        'Run `is now 2026-08-29` here.' \
        '' \
        'See [the 2026-08-29 evidence, no longer current](https://example.com/e).' \
        '' \
        '> Quoted: the build is now green on 2026-08-29.' \
        '' \
        '<div>html: is now 2026-08-29</div>' \
        '' \
        'A second paragraph that is now flagged.' \
        '' \
        'Not a date: 2026-02-30. A link: https://example.com/2026-08-29/x.' \
        '' \
        '    indented code is now 2026-08-29' \
        '' \
        'The gate now closes the loop (#123, example-owner/widgets#45), same as before this existed.' \
        '' \
        'Watch done means now verify, and now this: [issue #67](https://example.com/issues/67), `#89`, https://example.com/x#10.' > "$repo/AGENTS.md"
    printf '%s\n' 'This repo was formerly a fork.' '' 'Right now it is a fork, today. Once the fix lands, it is not.' > "$repo/CLAUDE.md"
    printf '# Skill\n\nUse it as of today.\n' > "$repo/skills/x/SKILL.md"
    echo 'The rule recently changed.' > "$repo/agents-md/base.md"
    echo 'The payload is now copied here.' > "$repo/.claude/hooks/fleet-guidance.md"
    echo 'This readme is now out of scope.' > "$repo/README.md"
    echo 'Notes are now out of scope.' > "$repo/notes/guide.md"
    mkdir -p "$repo/evals/real-work/x/seed"
    echo 'A frozen fixture that is now out of scope.' > "$repo/evals/real-work/x/seed/AGENTS.md"
    git -C "$repo" add -A
    GIT_CONFIG_GLOBAL=/dev/null git -C "$repo" -c user.name=Example -c user.email=agent@example.com commit -q -m base

    # The suite itself runs under GitHub Actions in CI, so each run drops
    # GITHUB_ACTIONS and RUNNER_TEMP unless DATED_GHA asks for the CI form.
    run_dated() {   # <runner> <log stem> <event...> — env passes through
        local runner=$1 stem=$2; shift 2
        local -a ci=(env -u GITHUB_ACTIONS -u RUNNER_TEMP)
        [ -n "${DATED_GHA:-}" ] && ci=(env GITHUB_ACTIONS=true)
        (cd "$repo" && GIT_CONFIG_GLOBAL=/dev/null "${ci[@]}" bash "$runner" "$@") > "$stem.out" 2> "$stem.err"
    }

    # ── Tree mode over every path in scope ──
    rc=0; AGENT_CHECKS_DATED_PHRASING_MODULES="$mods" run_dated "$tmpl/agent-checks" "$out-tree" tree || rc=$?
    if [[ $rc -eq 0 ]] && grep -q '^agent-checks (warning): ' "$out-tree.err"; then
        pass "dated-phrasing: the runner exits 0 when it warns"
    else
        fail "dated-phrasing: the runner exits 0 when it warns — exit $rc: $(head -3 "$out-tree.err")"
    fi
    got=$(dated_lines "$out-tree.err")
    if [[ "$got" == "AGENTS.md:23 AGENTS.md:29 AGENTS.md:29 AGENTS.md:29 AGENTS.md:29 AGENTS.md:7 AGENTS.md:9 CLAUDE.md:1 CLAUDE.md:3 CLAUDE.md:3 CLAUDE.md:3 agents-md/base.md:1 skills/x/SKILL.md:3 skills/x/SKILL.md:3 " ]]; then
        pass "dated-phrasing: a date and a phrase in prose warn, in every file in scope, at their own line"
    else
        fail "dated-phrasing: a date and a phrase in prose warn, in every file in scope, at their own line — got: $got"
    fi
    for line in "3:the managed half of AGENTS.md" "12:a fenced code block" "15:inline code" \
                "17:link text" "19:a block quote" "21:an HTML block" "25:a URL and a date that is no calendar day" \
                "27:an indented code block" \
                "31:a bare \"now <verb>\", \"now this\", an issue number in link text or inline code, and a URL fragment"; do
        label=${line#*:}
        if [[ " $got " != *" AGENTS.md:${line%%:*} "* ]]; then
            pass "dated-phrasing: no warning in $label"
        else
            fail "dated-phrasing: no warning in $label (AGENTS.md:${line%%:*})"
        fi
    done
    if ! grep -qE '^agent-checks \(warning\): (README\.md|notes/|evals/|\.claude/hooks/fleet-guidance\.md)' "$out-tree.err"; then
        pass "dated-phrasing: README.md, other Markdown, eval fixture seeds and the fleet-guidance payload are out of scope"
    else
        fail "dated-phrasing: README.md, other Markdown, eval fixture seeds and the fleet-guidance payload are out of scope"
    fi
    if grep -qF 'AGENTS.md:29: dated phrasing: the phrase "now closes".' "$out-tree.err" \
       && grep -qF 'AGENTS.md:29: dated phrasing: an issue or pull request number in prose, "#123".' "$out-tree.err" \
       && grep -qF 'AGENTS.md:29: dated phrasing: an issue or pull request number in prose, "example-owner/widgets#45".' "$out-tree.err" \
       && grep -qF 'AGENTS.md:29: dated phrasing: the phrase "before this existed".' "$out-tree.err"; then
        pass "dated-phrasing: \"now <verb>s\", \"before this existed\" and an issue or PR number each warn by name"
    else
        fail "dated-phrasing: \"now <verb>s\", \"before this existed\" and an issue or PR number each warn by name — $(grep -c 'AGENTS.md:29' "$out-tree.err") hits on line 29"
    fi
    if grep -qF 'AGENTS.md:7: dated phrasing: the phrase "is now".' "$out-tree.err" \
       && grep -qF 'AGENTS.md:9: dated phrasing: a date in prose, "2026-08-29".' "$out-tree.err" \
       && grep -qF '.agent-checks/dated-phrasing-allowlist.txt' "$out-tree.err" \
       && ! grep -qF 'green' "$out-tree.err"; then
        pass "dated-phrasing: a warning names the phrase and the allowlist, and prints nothing more of the file"
    else
        fail "dated-phrasing: a warning names the phrase and the allowlist, and prints nothing more of the file — $(head -2 "$out-tree.err")"
    fi

    # ── GitHub Actions: annotations ──
    rc=0; DATED_GHA=1 AGENT_CHECKS_DATED_PHRASING_MODULES="$mods" run_dated "$tmpl/agent-checks" "$out-gha" tree || rc=$?
    n=$(grep -c '^::warning file=[^,]*,line=[0-9]*,title=dated-phrasing::dated phrasing: ' "$out-gha.out" || true)
    if [[ $rc -eq 0 && "$n" == 14 ]] \
       && grep -qxF '::warning file=AGENTS.md,line=7,title=dated-phrasing::dated phrasing: the phrase "is now". Instruction files load into every session and are read as the rule that holds now, so history (what changed, and when) goes stale here and belongs in docs/evidence/ or git. Reword it as the present-tense rule; if it is right as written, add a line to .agent-checks/dated-phrasing-allowlist.txt (format: the header of .githooks/dated-phrasing-allowlist.txt). Warning only.' "$out-gha.out"; then
        pass "dated-phrasing: under GitHub Actions each hit is one ::warning annotation with file, line and title"
    else
        fail "dated-phrasing: under GitHub Actions each hit is one ::warning annotation with file, line and title — exit $rc, $n annotations: $(head -1 "$out-gha.out")"
    fi

    # ── Allowlists: a fleet entry and a repo entry each silence their block only ──
    local fleet="$TEST_DIR/ac-dated-fleet"
    rm -rf "$fleet"
    mkdir -p "$fleet"
    cp "$tmpl/agent-checks" "$tmpl/dated-phrasing.js" "$fleet/"
    printf '%s\n' '# test list' '' \
        'example-owner/widgets AGENTS.md :: The build is now green.' \
        'other-owner/widgets CLAUDE.md :: was formerly a fork' \
        '* agents-md/base.md :: rule   recently' > "$fleet/dated-phrasing-allowlist.txt"
    rc=0; AGENT_CHECKS_DATED_PHRASING_MODULES="$mods" run_dated "$fleet/agent-checks" "$out-allow" tree || rc=$?
    got=$(dated_lines "$out-allow.err")
    if [[ $rc -eq 0 && "$got" == "AGENTS.md:23 AGENTS.md:29 AGENTS.md:29 AGENTS.md:29 AGENTS.md:29 AGENTS.md:9 CLAUDE.md:1 CLAUDE.md:3 CLAUDE.md:3 CLAUDE.md:3 skills/x/SKILL.md:3 skills/x/SKILL.md:3 " ]]; then
        pass "dated-phrasing: a fleet allowlist entry silences exactly its block; another repo's entry does not apply; * matches any repo"
    else
        fail "dated-phrasing: a fleet allowlist entry silences exactly its block; another repo's entry does not apply; * matches any repo — exit $rc, got: $got"
    fi
    mkdir -p "$repo/.agent-checks"
    printf '%s\n' 'Example-Owner/Widgets AGENTS.md :: Fixed on 2026-08-29' 'not an entry' > "$repo/.agent-checks/dated-phrasing-allowlist.txt"
    git -C "$repo" add -A
    GIT_CONFIG_GLOBAL=/dev/null git -C "$repo" -c user.name=Example -c user.email=agent@example.com commit -q -m allow
    rc=0; AGENT_CHECKS_DATED_PHRASING_MODULES="$mods" run_dated "$tmpl/agent-checks" "$out-own" tree || rc=$?
    got=$(dated_lines "$out-own.err")
    if [[ $rc -eq 0 && "$got" == "AGENTS.md:23 AGENTS.md:29 AGENTS.md:29 AGENTS.md:29 AGENTS.md:29 AGENTS.md:7 CLAUDE.md:1 CLAUDE.md:3 CLAUDE.md:3 CLAUDE.md:3 agents-md/base.md:1 skills/x/SKILL.md:3 skills/x/SKILL.md:3 " ]]; then
        pass "dated-phrasing: the repo's own .agent-checks/dated-phrasing-allowlist.txt silences its entry's block"
    else
        fail "dated-phrasing: the repo's own .agent-checks/dated-phrasing-allowlist.txt silences its entry's block — exit $rc, got: $got"
    fi
    if grep -qF 'agent-checks (warning): .agent-checks/dated-phrasing-allowlist.txt:2: not an allowlist entry' "$out-own.err"; then
        pass "dated-phrasing: a malformed allowlist line is named and ignored"
    else
        fail "dated-phrasing: a malformed allowlist line is named and ignored"
    fi

    # ── pre-commit reads the index, and the run log counts the pass ──
    echo 'Staged: this is now staged.' > "$repo/agents-md/staged.md"
    git -C "$repo" add agents-md/staged.md
    echo 'Clean worktree text.' > "$repo/agents-md/staged.md"
    rc=0; AGENT_CHECKS_LOG="$TEST_DIR/ac-dated-runs.jsonl" AGENT_CHECKS_DATED_PHRASING_MODULES="$mods" \
        run_dated "$tmpl/agent-checks" "$out-pc" pre-commit || rc=$?
    got=$(dated_lines "$out-pc.err")
    if [[ $rc -eq 0 && "$got" == "agents-md/staged.md:1 " ]]; then
        pass "dated-phrasing: pre-commit reads the staged content, and only the staged paths"
    else
        fail "dated-phrasing: pre-commit reads the staged content, and only the staged paths — exit $rc, got: $got"
    fi
    if grep -qE '"checks":\["rules-dir","secret-file","skill-shell"(,"lesson-[a-z0-9-]+")*,"dated-phrasing"\],"failed":\[\]' "$TEST_DIR/ac-dated-runs.jsonl"; then
        pass "dated-phrasing: the run log lists the pass as run and never as failed"
    else
        fail "dated-phrasing: the run log lists the pass as run and never as failed — $(cat "$TEST_DIR/ac-dated-runs.jsonl")"
    fi
    git -C "$repo" reset -q -- agents-md/staged.md
    rm -f "$repo/agents-md/staged.md"

    # ── It never blocks: a refusal still refuses, a warning adds nothing ──
    echo 'TOKEN=x' > "$repo/.env"
    echo 'This is now staged beside it.' > "$repo/agents-md/staged.md"
    git -C "$repo" add .env agents-md/staged.md
    rc=0; AGENT_CHECKS_DATED_PHRASING_MODULES="$mods" run_dated "$tmpl/agent-checks" "$out-env" pre-commit || rc=$?
    if [[ $rc -eq 1 && "$(dated_lines "$out-env.err")" == "agents-md/staged.md:1 " ]] \
       && grep -q '^agent-checks: .env: looks like a secret' "$out-env.err"; then
        pass "dated-phrasing: a refusal in the same run still refuses beside the warnings"
    else
        fail "dated-phrasing: a refusal in the same run still refuses beside the warnings — exit $rc"
    fi
    git -C "$repo" reset -q -- .env agents-md/staged.md
    rm -f "$repo/.env" "$repo/agents-md/staged.md"

    # ── Failures of its own: one warning line, exit 0 ──
    local nonode="$TEST_DIR/ac-dated-nonode" dir f
    rm -rf "$nonode"
    mkdir -p "$nonode"
    local IFS_SAVE=$IFS
    IFS=:
    for dir in $PATH; do
        for f in "$dir"/*; do
            [[ -x "$f" && ! -d "$f" ]] || continue
            case "${f##*/}" in node|npm|npx|corepack) continue ;; esac
            [[ -e "$nonode/${f##*/}" ]] || ln -s "$f" "$nonode/${f##*/}"
        done
    done
    IFS=$IFS_SAVE
    usable_rm_in "$nonode"
    rc=0; PATH="$nonode" run_dated "$tmpl/agent-checks" "$out-nonode" tree || rc=$?
    n=$(grep -c '' "$out-nonode.err" || true)
    if [[ $rc -eq 0 && "$n" == 1 ]] && grep -qF 'agent-checks (warning): dated-phrasing skipped: node is not on PATH' "$out-nonode.err"; then
        pass "dated-phrasing: with no node on PATH it prints one warning line and exits 0"
    else
        fail "dated-phrasing: with no node on PATH it prints one warning line and exits 0 — exit $rc, $n lines: $(cat "$out-nonode.err")"
    fi
    rc=0; run_dated "$tmpl/agent-checks" "$out-nomods" tree || rc=$?
    n=$(grep -c '' "$out-nomods.err" || true)
    if [[ $rc -eq 0 && "$n" == 1 ]] && grep -qF 'agent-checks (warning): dated-phrasing skipped: markdown-it could not be loaded' "$out-nomods.err"; then
        pass "dated-phrasing: with no markdown-it it prints one warning line and exits 0"
    else
        fail "dated-phrasing: with no markdown-it it prints one warning line and exits 0 — exit $rc, $n lines: $(cat "$out-nomods.err")"
    fi

    # ── The install: npm ci once into a cache keyed by the lockfile, then reused ──
    local stub="$TEST_DIR/ac-dated-npm" cache="$TEST_DIR/ac-dated-cache"
    rm -rf "$stub" "$cache"
    mkdir -p "$stub"
    printf '#!/bin/sh\necho "$*" >> "%s/calls"\nexit 1\n' "$stub" > "$stub/npm"
    chmod +x "$stub/npm"
    rc=0; env -u AGENT_CHECKS_DATED_PHRASING_MODULES PATH="$stub:$PATH" XDG_CACHE_HOME="$cache" \
        env -u GITHUB_ACTIONS -u RUNNER_TEMP bash -c 'cd "$1" && GIT_CONFIG_GLOBAL=/dev/null bash "$2" tree' _ "$repo" "$tmpl/agent-checks" \
        > "$out-npmfail.out" 2> "$out-npmfail.err" || rc=$?
    n=$(grep -c '' "$out-npmfail.err" || true)
    if [[ $rc -eq 0 && "$n" == 1 ]] && grep -qF 'dated-phrasing skipped: installing markdown-it with npm ci failed' "$out-npmfail.err" \
       && grep -qxF 'ci --ignore-scripts --no-audit --no-fund --loglevel=error' "$stub/calls"; then
        pass "dated-phrasing: a failed npm ci --ignore-scripts prints one warning line and exits 0"
    else
        fail "dated-phrasing: a failed npm ci --ignore-scripts prints one warning line and exits 0 — exit $rc: $(cat "$out-npmfail.err")"
    fi
    rm -f "$stub/calls"
    printf '#!/bin/sh\necho "$*" >> "%s/calls"\ncmp -s package-lock.json "%s/dated-phrasing/package-lock.json" || exit 1\nmkdir -p node_modules && cp -RL "%s"/. node_modules/\n' \
        "$stub" "$tmpl" "$mods" > "$stub/npm"
    for n in 1 2; do
        env -u AGENT_CHECKS_DATED_PHRASING_MODULES PATH="$stub:$PATH" XDG_CACHE_HOME="$cache" \
            env -u GITHUB_ACTIONS -u RUNNER_TEMP bash -c 'cd "$1" && GIT_CONFIG_GLOBAL=/dev/null bash "$2" tree' _ "$repo" "$tmpl/agent-checks" \
            > "$out-npm$n.out" 2> "$out-npm$n.err" || true
    done
    got=$(sha256sum "$tmpl/dated-phrasing/package-lock.json" | cut -d' ' -f1)
    if [[ "$(grep -c '' "$stub/calls")" == 1 && -f "$cache/agent-checks/dated-phrasing/$got/node_modules/markdown-it/package.json" ]] \
       && [[ "$(dated_lines "$out-npm1.err")" == "$(dated_lines "$out-own.err")" && "$(dated_lines "$out-npm2.err")" == "$(dated_lines "$out-own.err")" ]]; then
        pass "dated-phrasing: markdown-it is installed once, into a cache keyed by the lockfile's sha256, and reused"
    else
        fail "dated-phrasing: markdown-it is installed once, into a cache keyed by the lockfile's sha256, and reused — calls: $(cat "$stub/calls" 2>/dev/null | wc -l), $(head -2 "$out-npm1.err")"
    fi
    if [[ -z "$(ls -A "$cache/agent-checks/dated-phrasing" | grep -v "^$got\$")" ]]; then
        pass "dated-phrasing: the install leaves no temp directory behind"
    else
        fail "dated-phrasing: the install leaves no temp directory behind — $(ls -A "$cache/agent-checks/dated-phrasing")"
    fi
}

test_agent_checks_workflow_rules() {
    echo ""
    echo "=== Test: agent-checks workflow-rules refuses the six workflow-rule breaks ==="
    local repo="$TEST_DIR/wr-repo" head
    if [[ ! -f "$REPO_ROOT/node_modules/yaml/package.json" ]]; then
        fail "workflow-rules: yaml is installed in $REPO_ROOT/node_modules (run npm ci at the repo root)"
        return
    fi
    echo '{}' > "$TEST_DIR/wr-empty.json"
    cat > "$TEST_DIR/wr-api.json" <<'JSON'
{"/repos/example-org/wr/rules/branches/main": {"status": 200, "body": [
  {"type": "pull_request"},
  {"type": "required_status_checks", "parameters": {"required_status_checks": [{"context": "test"}, {"context": "build (linux)"}, {"context": "scan / scan"}]}}
]}}
JSON
    rm -rf "$repo"; mkdir -p "$repo/.github/workflows"
    git -C "$repo" init -q --initial-branch=main
    printf "version: 'v0.0.3'\nworkflows:\n    '.github/workflows/w.yml':\n        - 'actions/checkout@v7.0.1'\n" > "$repo/.github/workflows/actions.lock"
    # A workflow the change does not touch breaks every rule; it is never read.
    printf 'on: [push, pull_request]\njobs:\n  x:\n    runs-on: ubuntu-latest\n    steps:\n      - uses: actions/checkout@v4\n      - run: echo ${{ github.sha }}\n' \
        > "$repo/.github/workflows/old.yml"
    echo base > "$repo/README.md"
    ra_commit "$repo" base
    WR_BASE=$(git -C "$repo" rev-parse HEAD)

    wr_case "a workflow that keeps every rule" pass "$(wr_wf)"
    wr_case "push with no branch filter beside pull_request" refuse:double-run "$(wr_wf push-any)"
    wr_case "push on a wildcard branch beside pull_request" refuse:double-run "$(wr_wf push-wild)"
    wr_case "no top-level permissions" refuse:permissions "$(wr_wf no-perms)"
    wr_case "a tag the lockfile does not list" refuse:pin "$(wr_wf tag-unlocked)"
    wr_case "a cross-repo reusable workflow on a tag" refuse:pin "$(wr_wf call-tag)"
    wr_case "a cms-platform reusable workflow on its release tag" pass "$(wr_wf call-cms)"
    wr_case "an expression inside run:" refuse:run-expression "$(wr_wf run-expr)"
    wr_case "a required check behind a concurrency group" refuse:required-check "$(wr_wf job-conc)"
    wr_case "a required check behind pull_request paths" refuse:required-check "$(wr_wf pr-paths)"
    wr_case "a required matrix context behind a workflow concurrency group" refuse:required-check "$(wr_wf matrix-conc)"
    wr_case "a concurrency group on a job no rule requires" pass "$(wr_wf lint-conc)"
    wr_case "a job with no timeout" "note:job lint has no timeout-minutes" "$(wr_wf lint-no-timeout)"

    wr_case "a required check with a time limit" refuse:required-check "$(wr_wf limited)"
    wr_case "a required check with no timeout" pass "$(wr_wf no-timeout)"
    wr_case "a workflow that adds a GitHub cron" refuse:schedule "$(wr_wf cron)"
    # The scheduler's manual is in a private repo, so the refusal must carry the
    # whole entry: an agent that had to guess its shape left out `schedules:`.
    local entry; entry=$(sed -n 's/.*in exactly this form: \(.*\)\. Keep a workflow_dispatch.*/\1/p' <<< "$wr_got")
    if node -e '
        const d = require(process.argv[1]).parse(process.argv[2]);
        const c = d["w.yml"].schedules[0].cron;
        process.exit(typeof c === "string" && c.split(" ").length === 5 ? 0 : 1);
    ' "$REPO_ROOT/node_modules/yaml" "$entry" 2>/dev/null; then
        pass "workflow-rules: the cron refusal shows a scheduler.yml entry that parses"
    else
        fail "workflow-rules: the cron refusal shows a scheduler.yml entry that parses — got: $entry"
    fi
    if [[ "$wr_got" != *"job test has no timeout-minutes"* ]]; then
        pass "workflow-rules: a required check with no timeout is not reported (required checks keep none)"
    else
        fail "workflow-rules: a required check with no timeout is not reported (required checks keep none)"
    fi

    # A job is the producer only when it can report that exact context on a
    # pull request, not when it shares the name (cms-platform#1426).
    wr_body() { # <on: flow map> <job id> <job body, one line each>
        printf 'name: w\non: %s\npermissions: {contents: read}\njobs:\n  %s:\n' "$1" "$2"
        shift 2; printf '    %s\n' "$@"
    }
    local plain='runs-on: ubuntu-latest' steps='steps: [{run: echo hi}]' limit='timeout-minutes: 5'
    wr_case "a plain job that shares a called check's first name" pass \
        "$(wr_body '{pull_request: {}}' scan "$plain" "$limit" "$steps")"
    wr_case "a reusable workflow nothing here calls" pass \
        "$(wr_body '{workflow_call: {}}' scan "$plain" "$limit" "$steps")"
    wr_case "a job without a matrix that shares a matrix check's name" pass \
        "$(wr_body '{pull_request: {}}' build "$plain" "$limit" "$steps")"
    wr_case "a comment-triggered job that shares a required name" pass \
        "$(wr_body '{issue_comment: {}, schedule: []}' test "$plain" "$limit" "$steps")"
    wr_case "a job on push to the default branch that shares a required name" pass \
        "$(wr_body '{push: {branches: [main]}}' test "$plain" "$limit" "$steps")"
    wr_case "a required name on push to another branch" refuse:required-check \
        "$(wr_body '{push: {branches: [main, dev]}}' test "$plain" "$limit" "$steps")"
    wr_case "a required name on workflow_dispatch" refuse:required-check \
        "$(wr_body '{workflow_dispatch: {}}' test "$plain" "$limit" "$steps")"
    wr_case "a required name on merge_group" refuse:required-check \
        "$(wr_body '{merge_group: {}}' test "$plain" "$limit" "$steps")"
    wr_case "a required check from a reusable workflow in another repo" refuse:required-check \
        "$(wr_body '{pull_request: {}}' scan 'concurrency: x' 'uses: Adam-S-Daniel/cms-platform/.github/workflows/x.yml@v0.1.221')"
    # The same callee, now with a caller this change does not touch. Its base
    # is the commit that holds the caller, so only w.yml is checked.
    local wr_plain_base=$WR_BASE caller
    for caller in 'scan|./|refuse:required-check|a reusable workflow whose caller makes it the required check' \
                  'scan|$/|refuse:required-check|a reusable workflow called through $/ as the required check' \
                  'scan|example-org/wr/|refuse:required-check|a reusable workflow called by its full path as the required check' \
                  'sweep|./|pass|a reusable workflow whose caller has another name'; do
        local c_id c_pre c_want c_label c_at=''
        IFS='|' read -r c_id c_pre c_want c_label <<< "$caller"
        [[ "$c_pre" == example-org/* ]] && c_at='@0123456789abcdef0123456789abcdef01234567'
        git -C "$repo" checkout -q -B with-caller "$wr_plain_base"
        wr_body '{pull_request: {}}' "$c_id" "uses: ${c_pre}.github/workflows/w.yml$c_at" > "$repo/.github/workflows/caller.yml"
        ra_commit "$repo" "caller"
        WR_BASE=$(git -C "$repo" rev-parse HEAD)
        wr_case "$c_label" "$c_want" "$(wr_body '{workflow_call: {}}' scan "$plain" "$limit" "$steps")"
    done
    # A caller of a local reusable workflow reports only that workflow's jobs.
    local callee_job
    for callee_job in 'scan|refuse:required-check|a caller whose reusable workflow holds the required job' \
                      'other|pass|a caller whose reusable workflow holds no such job'; do
        IFS='|' read -r c_id c_want c_label <<< "$callee_job"
        git -C "$repo" checkout -q -B with-callee "$wr_plain_base"
        wr_body '{workflow_call: {}}' "$c_id" "$plain" "$steps" > "$repo/.github/workflows/callee.yml"
        ra_commit "$repo" "callee"
        WR_BASE=$(git -C "$repo" rev-parse HEAD)
        wr_case "$c_label" "$c_want" "$(wr_body '{pull_request: {}}' scan 'concurrency: x' 'uses: ./.github/workflows/callee.yml')"
    done
    # The break sits in the file this change leaves alone: a limited callee
    # gains its caller, and a path-filtered caller's callee gains the job.
    git -C "$repo" checkout -q -B with-callee "$wr_plain_base"
    wr_body '{workflow_call: {}}' scan "$plain" "$limit" "$steps" > "$repo/.github/workflows/callee.yml"
    wr_body '{pull_request: {paths: [x]}}' unrelated "$plain" "$limit" "$steps" > "$repo/.github/workflows/other.yml"
    ra_commit "$repo" "limited callee"
    WR_BASE=$(git -C "$repo" rev-parse HEAD)
    wr_case "a new caller of a limited reusable workflow" refuse:required-check \
        "$(wr_body '{pull_request: {}}' scan 'uses: ./.github/workflows/callee.yml')"
    wr_case "a new caller under another name of a limited reusable workflow" pass \
        "$(wr_body '{pull_request: {}}' sweep 'uses: ./.github/workflows/callee.yml')"
    git -C "$repo" checkout -q -B with-caller "$wr_plain_base"
    wr_body '{pull_request: {paths: [x]}}' scan 'uses: ./.github/workflows/w.yml' > "$repo/.github/workflows/caller.yml"
    wr_body '{workflow_call: {}}' other "$plain" "$steps" > "$repo/.github/workflows/w.yml"
    ra_commit "$repo" "path-filtered caller"
    WR_BASE=$(git -C "$repo" rev-parse HEAD)
    wr_case "a job renamed into a path-filtered caller's required check" refuse:required-check \
        "$(wr_body '{workflow_call: {}}' scan "$plain" "$steps")"
    WR_BASE=$wr_plain_base

    # No branch rules answer: a committed ruleset names the required checks.
    echo '{}' > "$TEST_DIR/wr-api.json"
    git -C "$repo" checkout -q -B case "$WR_BASE"
    mkdir -p "$repo/.github/rulesets"
    printf '{"rules":[{"type":"required_status_checks","parameters":{"required_status_checks":[{"context":"test"}]}}]}\n' \
        > "$repo/.github/rulesets/main.json"
    wr_wf job-conc > "$repo/.github/workflows/w.yml"
    ra_commit "$repo" "ruleset"
    head=$(git -C "$repo" rev-parse HEAD)
    wr_run "$repo" "$WR_BASE" "$head"
    if [[ $wr_rc -ne 0 && "$wr_got" == *"(workflow-rules: required-check)"* ]]; then
        pass "workflow-rules: with no rules API, .github/rulesets/ names the required checks"
    else
        fail "workflow-rules: with no rules API, .github/rulesets/ names the required checks — exit $wr_rc: $(head -2 <<< "$wr_got")"
    fi

    # Neither answers: the required-check rule is skipped, and a note says so.
    git -C "$repo" rm -q -r .github/rulesets
    ra_commit "$repo" "no ruleset"
    head=$(git -C "$repo" rev-parse HEAD)
    wr_run "$repo" "$WR_BASE" "$head"
    if [[ $wr_rc -eq 0 && "$wr_got" == *"the required checks could not be read"* ]]; then
        pass "workflow-rules: with no source of required checks, that rule is skipped and named"
    else
        fail "workflow-rules: with no source of required checks, that rule is skipped and named — exit $wr_rc: $(head -2 <<< "$wr_got")"
    fi

    # A default branch name GitHub would not write never reaches the API: the
    # fixture answers for it, and still nothing is read.
    printf '{"/repos/example-org/wr/rules/branches/a%%3Fb": {"status": 200, "body": [{"type": "required_status_checks", "parameters": {"required_status_checks": [{"context": "test"}]}}]}}\n' \
        > "$TEST_DIR/wr-api.json"
    wr_run "$repo" "$WR_BASE" "$head" '{"repository":{"default_branch":"a?b"},"pull_request":{"body":"## TLDR\nA change.","user":{"login":"someone"}}}'
    if [[ $wr_rc -eq 0 && "$wr_got" == *"the required checks could not be read"* ]]; then
        pass "workflow-rules: a default branch name that is not a branch name is not sent to the API"
    else
        fail "workflow-rules: a default branch name that is not a branch name is not sent to the API — exit $wr_rc: $(head -2 <<< "$wr_got")"
    fi
    echo '{}' > "$TEST_DIR/wr-api.json"

    # The schedule rule refuses only a cron the change adds, and never in a
    # repo that keeps GitHub's cron (KEEPS_GITHUB_CRON).
    git -C "$repo" checkout -q -B case "$WR_BASE"
    wr_wf cron > "$repo/.github/workflows/w.yml"
    ra_commit "$repo" "a cron already on the base"
    local wr_cron_base; wr_cron_base=$(git -C "$repo" rev-parse HEAD)
    printf '# an edit that keeps the cron\n' >> "$repo/.github/workflows/w.yml"
    ra_commit "$repo" "keep the cron"
    head=$(git -C "$repo" rev-parse HEAD)
    wr_run "$repo" "$wr_cron_base" "$head"
    if [[ $wr_rc -eq 0 && "$wr_got" != *"(workflow-rules: schedule)"* ]]; then
        pass "workflow-rules: an edit that keeps an existing cron passes"
    else
        fail "workflow-rules: an edit that keeps an existing cron passes — exit $wr_rc: $(head -2 <<< "$wr_got")"
    fi
    git -C "$repo" checkout -q -B case "$WR_BASE"
    wr_wf cron > "$repo/.github/workflows/w.yml"
    ra_commit "$repo" "a cron in the adoption kit"
    head=$(git -C "$repo" rev-parse HEAD)
    wr_run "$repo" "$WR_BASE" "$head" "" GITHUB_REPOSITORY=example-org/acsi-kit
    if [[ $wr_rc -eq 0 && "$wr_got" != *"(workflow-rules: schedule)"* ]]; then
        pass "workflow-rules: a repo that keeps GitHub's cron may add one"
    else
        fail "workflow-rules: a repo that keeps GitHub's cron may add one — exit $wr_rc: $(head -2 <<< "$wr_got")"
    fi

    # A push event (the default branch after a merge) does not run it.
    wr_wf no-perms > "$repo/.github/workflows/w.yml"
    ra_commit "$repo" "push"
    head=$(git -C "$repo" rev-parse HEAD)
    wr_run "$repo" "$WR_BASE" "$head" '{}' GITHUB_EVENT_NAME=push
    if [[ $wr_rc -eq 0 && -z "$wr_got" ]]; then
        pass "workflow-rules: a push event does not run it"
    else
        fail "workflow-rules: a push event does not run it — exit $wr_rc"
    fi

    # The repo's own workflows pass it, read in full.
    wr_run "$REPO_ROOT" "" HEAD
    if [[ "$wr_got" != *"(workflow-rules: "* ]]; then
        pass "workflow-rules: every workflow in this repo keeps the six rules"
    else
        fail "workflow-rules: every workflow in this repo keeps the six rules — $(grep -F '(workflow-rules: ' <<< "$wr_got" | head -3)"
    fi
    cmp -s "$REPO_ROOT/templates/agent-checks/workflow-rules.js" "$REPO_ROOT/.githooks/workflow-rules.js" \
        && pass "workflow-rules: .githooks/ carries the template's script" \
        || fail "workflow-rules: .githooks/ carries the template's script"
}

test_agent_checks_release_age() {
    echo ""
    echo "=== Test: agent-checks action-release-age refuses a third-party pin under 7 days old ==="
    local repo="$TEST_DIR/ac-release-age" base head got sha=0123456789abcdef0123456789abcdef01234567
    local body='{"pull_request":{"body":"## TLDR\nBumps a pin.","user":{"login":"someone"}}}'
    if [[ ! -f "$REPO_ROOT/node_modules/yaml/package.json" ]]; then
        fail "release-age: yaml is installed in $REPO_ROOT/node_modules (run npm ci at the repo root)"
        return
    fi
    # Release dates against the fixed clock 2026-12-09T12:00:00Z.
    cat > "$TEST_DIR/ra-api.json" <<'JSON'
{
  "/repos/example-org/young/releases/tags/v2.0.0": {"status": 200, "body": {"published_at": "2026-12-02T12:00:01Z"}},
  "/repos/example-org/edge/releases/tags/v3.0.0": {"status": 200, "body": {"published_at": "2026-12-02T12:00:00Z"}},
  "/repos/example-org/norelease/commits/v1.0.0": {"status": 200, "body": {"commit": {"committer": {"date": "2026-11-29T00:00:00Z"}}}},
  "/repos/example-org/broken/releases/tags/v1.0.0": {"status": 500, "body": {"message": "a body that must never be printed"}},
  "/repos/example-org/legacy/releases?per_page=100": {"status": 200, "body": [{"tag_name": "v10.0.0", "published_at": "2026-12-08T00:00:00Z"}, {"tag_name": "v9.9.9", "published_at": "2026-12-07T00:00:00Z"}, {"tag_name": "v1.0.0", "published_at": "2026-01-01T00:00:00Z"}]},
  "/repos/example-org/legacy/commits/v10.0.0": {"status": 200, "body": {"sha": "fedcba9876543210fedcba9876543210fedcba98"}},
  "/repos/example-org/legacy/commits/v9.9.9": {"status": 200, "body": {"sha": "0123456789abcdef0123456789abcdef01234567"}}
}
JSON
    rm -rf "$repo"
    mkdir -p "$repo/.github/workflows"
    git init -q "$repo"
    printf '%s\n' "version: 'v0.0.3'" "workflows:" "    '.github/workflows/ci.yml':" "        - 'actions/checkout@v7.0.1'" > "$repo/.github/workflows/actions.lock"
    printf '%s\n' 'name: CI' 'on: push' 'jobs:' '  a:' '    runs-on: ubuntu-latest' '    steps:' '      - uses: actions/checkout@v7.0.1' > "$repo/.github/workflows/ci.yml"
    ra_commit "$repo" base
    base=$(git -C "$repo" rev-parse HEAD)

    # ra_lock <entry...> — rewrite the lockfile's ci.yml list and commit it.
    ra_lock() {
        { printf '%s\n' "version: 'v0.0.3'" "workflows:" "    '.github/workflows/ci.yml':"
          local e; for e in "$@"; do printf "        - '%s'\n" "$e"; done; } > "$repo/.github/workflows/actions.lock"
        ra_commit "$repo" "lock $*"
        git -C "$repo" rev-parse HEAD
    }

    head=$(ra_lock 'actions/checkout@v7.0.1' 'example-org/young@v2.0.0')
    ra_run "$repo" "$base" "$head" "$body"; got=$ra_got
    if [[ $ra_rc -ne 0 && "$got" == *"example-org/young@v2.0.0 pins a third-party action whose release v2.0.0 is from 2026-12-02, 6.9 days ago"* \
          && "$got" == *"wait until 2026-12-09"* ]]; then
        pass "release-age: a lockfile pin one second short of 7 days refuses, naming the date and when it may land"
    else
        fail "release-age: a lockfile pin one second short of 7 days refuses — exit $ra_rc: $got"
    fi

    git -C "$repo" reset -q --hard "$base"
    head=$(ra_lock 'actions/checkout@v7.0.1' 'example-org/edge@v3.0.0' 'Adam-S-Daniel/own@v0.0.1' 'jodidaniel/own@v0.0.1' 'example-org/norelease@v1.0.0')
    ra_run "$repo" "$base" "$head" "$body"; got=$ra_got
    if [[ -z "$got" ]]; then
        pass "release-age: exactly 7 days passes, the fleet's own owners are exempt, and a tag with no release uses its commit's date"
    else
        fail "release-age: exactly 7 days passes, own owners exempt, commit-date fallback — got: $got"
    fi

    git -C "$repo" reset -q --hard "$base"
    printf '# a comment\n' >> "$repo/.github/workflows/ci.yml"
    ra_commit "$repo" "comment only"
    head=$(git -C "$repo" rev-parse HEAD)
    ra_run "$repo" "$base" "$head" "$body" AGENT_CHECKS_RELEASE_AGE_API="$TEST_DIR/no-such-api.json"; got=$ra_got
    if [[ -z "$got" ]]; then
        pass "release-age: a workflow change that adds no pin asks the API nothing and passes"
    else
        fail "release-age: a workflow change that adds no pin asks the API nothing and passes — got: $got"
    fi

    git -C "$repo" reset -q --hard "$base"
    head=$(ra_lock 'actions/checkout@v7.0.1' 'example-org/broken@v1.0.0')
    ra_run "$repo" "$base" "$head" "$body"; got=$ra_got
    if [[ $ra_rc -ne 0 && "$got" == *"could not check the release age of example-org/broken@v1.0.0: the GitHub API answered HTTP 500."* \
          && "$got" != *"must never be printed"* ]]; then
        pass "release-age: an API error refuses as could-not-check with the status code only"
    else
        fail "release-age: an API error refuses as could-not-check with the status code only — exit $ra_rc: $got"
    fi

    ra_run "$repo" "$base" "$head" '{"pull_request":{"body":"## TLDR\nx","user":{"login":"dependabot[bot]"}}}'; got=$ra_got
    if [[ "$got" == *"Dependabot opened this pull request"* && "$got" != *"could not check"* ]]; then
        pass "release-age: a Dependabot pull request is skipped with a note (Dependabot applies the cooldown itself)"
    else
        fail "release-age: a Dependabot pull request is skipped with a note — got: $got"
    fi

    ra_run "$repo" "$base" "$head" '{"pull_request":{"body":"## TLDR\nFixes an advisory.\n\nRelease-age-exempt: GHSA-xvch-5gv4-984h\n","user":{"login":"someone"}}}'; got=$ra_got
    if [[ "$got" == *"marks this as a security fix (GHSA-xvch-5gv4-984h)"* && "$got" != *"could not check"* ]]; then
        pass "release-age: a Release-age-exempt line naming an advisory skips the check with a note"
    else
        fail "release-age: a Release-age-exempt line naming an advisory skips the check — got: $got"
    fi
    ra_run "$repo" "$base" "$head" '{"pull_request":{"body":"## TLDR\nx\n\nRelease-age-exempt: it is urgent\n","user":{"login":"someone"}}}'; got=$ra_got
    if [[ "$got" == *"could not check the release age of example-org/broken"* ]]; then
        pass "release-age: a Release-age-exempt line without an advisory id exempts nothing"
    else
        fail "release-age: a Release-age-exempt line without an advisory id exempts nothing — got: $got"
    fi

    git -C "$repo" reset -q --hard "$base"
    printf '%s\n' '      - uses: example-org/legacy/sub@0123456789abcdef0123456789abcdef01234567' '      - uses: ./.github/actions/local' >> "$repo/.github/workflows/ci.yml"
    ra_commit "$repo" "legacy pin"
    head=$(git -C "$repo" rev-parse HEAD)
    ra_run "$repo" "$base" "$head" "$body"; got=$ra_got
    if [[ $ra_rc -ne 0 && "$got" == *".github/workflows/ci.yml: example-org/legacy@$sha pins a third-party action whose release v9.9.9 is from 2026-12-07"* ]]; then
        pass "release-age: a new legacy SHA pin is dated by the young release whose tag points at it"
    else
        fail "release-age: a new legacy SHA pin is dated by the release of its tag — exit $ra_rc: $got"
    fi

    got=$( (cd "$repo" && env -u GITHUB_ACTIONS GIT_CONFIG_GLOBAL=/dev/null GITHUB_EVENT_NAME=push \
        AGENT_CHECKS_DATED_PHRASING_MODULES="$REPO_ROOT/node_modules" AGENT_CHECKS_NOW=2026-12-09T12:00:00Z \
        AGENT_CHECKS_RELEASE_AGE_API="$TEST_DIR/ra-api.json" \
        bash "$REPO_ROOT/templates/agent-checks/agent-checks" ci "$base" "$head") 2>&1 | grep -F 'action-release-age' || true)
    if [[ -z "$got" ]]; then
        pass "release-age: a push run skips the check (the pull request lane enforces it)"
    else
        fail "release-age: a push run skips the check — got: $got"
    fi

    git -C "$repo" reset -q --hard "$base"
    printf 'jobs: [unclosed\n' > "$repo/.github/workflows/bad.yml"
    ra_commit "$repo" "bad yaml"
    head=$(git -C "$repo" rev-parse HEAD)
    ra_run "$repo" "$base" "$head" "$body"; got=$ra_got
    if [[ $ra_rc -ne 0 && "$got" == *"could not check action release ages: .github/workflows/bad.yml is not valid YAML"* ]]; then
        pass "release-age: a workflow at the head that does not parse refuses rather than passes"
    else
        fail "release-age: a workflow at the head that does not parse refuses — exit $ra_rc: $got"
    fi

    local base2
    git -C "$repo" reset -q --hard "$base"
    mkdir -p "$repo/fixtures/broken"
    printf 'runs: [unclosed\n' > "$repo/fixtures/broken/action.yml"
    ra_commit "$repo" "an unparseable fixture"
    base2=$(git -C "$repo" rev-parse HEAD)
    head=$(ra_lock 'actions/checkout@v7.0.1' 'example-org/norelease@v1.0.0')
    ra_run "$repo" "$base2" "$head" "$body"; got=$ra_got
    if [[ -z "$got" ]]; then
        pass "release-age: an unparseable action.yml the change does not touch does not block it"
    else
        fail "release-age: an unparseable action.yml the change does not touch does not block it — got: $got"
    fi

    git -C "$repo" reset -q --hard "$base"
    head=$(ra_lock 'actions/checkout@v7.0.1' 'example-org/young@v2.0.0')
    ra_run "$repo" "$base" "$head" "$body" AGENT_CHECKS_DATED_PHRASING_MODULES="$TEST_DIR/no-markdown-it"; got=$ra_got
    if [[ $ra_rc -ne 0 && "$got" == *"could not check action release ages: the yaml package could not be installed"* ]]; then
        pass "release-age: no yaml package refuses rather than passes"
    else
        fail "release-age: no yaml package refuses rather than passes — exit $ra_rc: $got"
    fi
}

# The pinned dependency: markdown-it exactly, with integrity hashes for every
# package, and the package files and the lockfile agree.
test_agent_checks_dated_phrasing_lock() {
    echo ""
    echo "=== Test: the dated-phrasing pass pins markdown-it exactly ==="
    local dir="$REPO_ROOT/templates/agent-checks/dated-phrasing" got
    got=$(node -e '
const pkg = require(process.argv[1] + "/package.json");
const lock = require(process.argv[1] + "/package-lock.json");
const deps = Object.entries(lock.packages).filter(([k]) => k);
const bad = deps.filter(([, v]) => !/^sha512-/.test(v.integrity || "") || !/^https:\/\/registry\.npmjs\.org\//.test(v.resolved || ""));
console.log([JSON.stringify(pkg.dependencies), lock.packages[""].dependencies["markdown-it"],
             lock.packages["node_modules/markdown-it"].version, deps.length, bad.length].join(" "));
' "$dir" 2>&1)
    if [[ "$got" == '{"markdown-it":"15.0.3","yaml":"2.9.0"} 15.0.3 15.0.3 8 0' ]]; then
        pass "dated-phrasing lock: markdown-it 15.0.3 and yaml 2.9.0 (action-release-age) are pinned, every package has an npm registry URL and a sha512 integrity"
    else
        fail "dated-phrasing lock: markdown-it 15.0.3 and yaml 2.9.0 are pinned, every package has an npm registry URL and a sha512 integrity — got: $got"
    fi
}
