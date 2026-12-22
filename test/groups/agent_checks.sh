# shellcheck shell=bash
# The agent_checks group's tests, sourced by test/run-tests.sh, which owns the
# fixtures, helpers and globals they use. Split out of run-tests.sh by
# scripts/split-run-tests.py (#757 H9); the group's run order is its
# GROUP_agent_checks array in run-tests.sh.

# The PreToolUse guard against skipping the hooks, over the cases in
# test/fixtures/agent-checks-guard-cases.jsonl (each line: expect block|allow,
# then the event Claude Code sends). Exit 2 is a block; anything else allows.
test_agent_checks_guard() {
    echo ""
    echo "=== Test: the agent-checks guard blocks hook skipping and persistent/* deletes, nothing else ==="
    local cases="$SCRIPT_DIR/fixtures/agent-checks-guard-cases.jsonl"
    local guard="$REPO_ROOT/templates/agent-checks/agent-checks-guard.sh"
    local line expect event rc got label n=0
    while IFS= read -r line; do
        [[ -n "$line" ]] || continue
        n=$((n + 1))
        expect=$(python3 -c 'import json,sys; print(json.loads(sys.argv[1])["expect"])' "$line")
        event=$(python3 -c 'import json,sys; d=json.loads(sys.argv[1]); d.pop("expect"); print(json.dumps(d))' "$line")
        label=$(python3 -c 'import json,sys; t=json.loads(sys.argv[1])["tool_input"]; print((t.get("command") or t.get("file_path") or "").split("\n")[0])' "$line")
        rc=0; bash "$guard" <<< "$event" >/dev/null 2>&1 || rc=$?
        if [[ $rc -eq 2 ]]; then got=block; else got=allow; fi
        if [[ "$got" == "$expect" ]]; then
            pass "agent-checks guard: $expect: $label"
        else
            fail "agent-checks guard: $expect: $label — got $got (exit $rc)"
        fi
    done < "$cases"
    if (( n >= 20 )); then
        pass "agent-checks guard: the case file was read ($n cases)"
    else
        fail "agent-checks guard: the case file was read — only $n cases"
    fi
    # A persistent/* delete says why and whom to ask, not the hook-skipping advice.
    rc=0; bash "$guard" <<< '{"tool_name":"Bash","tool_input":{"command":"git push origin --delete persistent/eval-results"}}' \
        > /dev/null 2> "$TEST_DIR/guard-persistent.err" || rc=$?
    if [[ $rc -eq 2 ]] && grep -qF 'deleting the remote branch persistent/eval-results' "$TEST_DIR/guard-persistent.err" \
       && grep -qF 'ask Adam' "$TEST_DIR/guard-persistent.err" \
       && ! grep -qF 'skipping the hook' "$TEST_DIR/guard-persistent.err"; then
        pass "agent-checks guard: a persistent/* delete names the branch and says to ask Adam"
    else
        fail "agent-checks guard: a persistent/* delete names the branch and says to ask Adam — exit $rc: $(cat "$TEST_DIR/guard-persistent.err")"
    fi
    rc=0; PATH=/nonexistent /bin/bash "$guard" <<< '{"tool_name":"Bash","tool_input":{"command":"git commit --no-verify"}}' >/dev/null 2>&1 || rc=$?
    if [[ $rc -eq 0 ]]; then
        pass "agent-checks guard: with no python3 it fails open"
    else
        fail "agent-checks guard: with no python3 it fails open — exit $rc"
    fi
}

# pre-push refuses deleting a persistent/* branch and nothing else: deleting
# any other branch, and pushing to a persistent/* branch, still pass.
test_agent_checks_persistent_delete() {
    echo ""
    echo "=== Test: agent-checks pre-push refuses deleting a persistent/* branch ==="
    local runner="$REPO_ROOT/templates/agent-checks/agent-checks"
    local repo="$TEST_DIR/ac-persistent" zero sha rc
    zero=0000000000000000000000000000000000000000
    git init -q "$repo"
    git -C "$repo" -c user.name=Example -c user.email=agent@example.com commit -q --allow-empty -m base
    sha=$(git -C "$repo" rev-parse HEAD)
    rc=0; (cd "$repo" && GIT_CONFIG_GLOBAL=/dev/null bash "$runner" pre-push origin https://example.com/r.git \
        <<< "(delete) $zero refs/heads/persistent/results $sha") >/dev/null 2>&1 || rc=$?
    if [[ $rc -eq 1 ]]; then
        pass "agent-checks persistent: deleting persistent/results is refused"
    else
        fail "agent-checks persistent: deleting persistent/results is refused — exit $rc"
    fi
    rc=0; (cd "$repo" && GIT_CONFIG_GLOBAL=/dev/null bash "$runner" pre-push origin https://example.com/r.git \
        <<< "(delete) $zero refs/heads/feature/x $sha") >/dev/null 2>&1 || rc=$?
    if [[ $rc -eq 0 ]]; then
        pass "agent-checks persistent: deleting an ordinary branch passes"
    else
        fail "agent-checks persistent: deleting an ordinary branch passes — exit $rc"
    fi
    rc=0; (cd "$repo" && GIT_CONFIG_GLOBAL=/dev/null bash "$runner" pre-push origin https://example.com/r.git \
        <<< "refs/heads/persistent/results $sha refs/heads/persistent/results $zero") >/dev/null 2>&1 || rc=$?
    if [[ $rc -eq 0 ]]; then
        pass "agent-checks persistent: pushing to persistent/results passes"
    else
        fail "agent-checks persistent: pushing to persistent/results passes — exit $rc"
    fi
}

# privacy: pre-push refuses a ref name, a commit message or an author identity
# holding this machine's names or a denylisted term, before anything is pushed,
# and never prints the matched text, the pattern, or the ref name. Invented
# names only (example-*); the denylist is a file in this test's own temp dir.
test_agent_checks_privacy() {
    echo ""
    echo "=== Test: agent-checks pre-push privacy (ref names, messages, identities) ==="
    local runner="$REPO_ROOT/templates/agent-checks/agent-checks"
    local checker="$REPO_ROOT/templates/agent-checks/privacy-denylist.py"
    local base="$TEST_DIR/ac-privacy" repo zero sha rc out err
    zero=0000000000000000000000000000000000000000
    rm -rf "$base"; mkdir -p "$base"
    repo="$base/repo"
    git init -q "$repo"
    git -C "$repo" -c user.name=Example -c user.email=agent@example.com commit -q --allow-empty -m "add a thing"
    sha=$(git -C "$repo" rev-parse HEAD)
    printf '# a comment\nexample-secret-word\n\nnever-matches-(zzz)\n' > "$base/denylist.txt"
    ac_priv_run() {   # <ref> <env...> — pre-push of <ref> at $sha, new branch; sets rc, out, err
        local ref=$1; shift
        rc=0
        (cd "$repo" && env -u GITHUB_ACTIONS GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 AGENT_CHECKS_LOG=off \
            PRIVACY_DENYLIST_FILE="$base/no-such-file" "$@" \
            bash "$runner" pre-push origin https://example.com/r.git \
            <<< "refs/heads/x $sha $ref $zero") > "$base/out" 2> "$base/err" || rc=$?
        out=$(cat "$base/out"); err=$(cat "$base/err")
    }

    # Local names: a branch name holding the hostname.
    ac_priv_run refs/heads/fix-examplebox-thing AGENT_CHECKS_LOCAL_HOST=examplebox AGENT_CHECKS_LOCAL_USER=
    if [[ $rc -eq 1 && "$err" == *"ref name"* && "$err" != *examplebox* ]]; then
        pass "agent-checks privacy: a branch name holding the hostname is refused without printing it"
    else
        fail "agent-checks privacy: a branch name holding the hostname is refused without printing it — exit $rc: $err"
    fi
    ac_priv_run refs/heads/fix-ordinary-thing AGENT_CHECKS_LOCAL_HOST=examplebox AGENT_CHECKS_LOCAL_USER=
    if [[ $rc -eq 0 ]]; then
        pass "agent-checks privacy: an ordinary branch name passes"
    else
        fail "agent-checks privacy: an ordinary branch name passes — exit $rc: $err"
    fi
    # A commit message holding the account name in a home path.
    git -C "$repo" -c user.name=Example -c user.email=agent@example.com commit -q --allow-empty -m "see /home/exampleuser/notes"
    local msg_sha; msg_sha=$(git -C "$repo" rev-parse HEAD)
    rc=0
    (cd "$repo" && env -u GITHUB_ACTIONS GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 AGENT_CHECKS_LOG=off \
        PRIVACY_DENYLIST_FILE="$base/no-such-file" AGENT_CHECKS_LOCAL_USER=exampleuser AGENT_CHECKS_LOCAL_HOST= \
        bash "$runner" pre-push origin https://example.com/r.git \
        <<< "refs/heads/x $msg_sha refs/heads/ok-name $zero") > "$base/out" 2> "$base/err" || rc=$?
    err=$(cat "$base/err")
    if [[ $rc -eq 1 && "$err" == *"${msg_sha:0:12} message"* && "$err" != *exampleuser* ]]; then
        pass "agent-checks privacy: a commit message with the account name in a home path is refused, naming only the commit"
    else
        fail "agent-checks privacy: a commit message with the account name in a home path is refused — exit $rc: $err"
    fi
    # An author identity holding the hostname.
    git -C "$repo" reset -q --hard "$sha"
    git -C "$repo" -c user.name=Example -c user.email=agent@examplebox.example.net commit -q --allow-empty -m "plain message"
    local id_sha; id_sha=$(git -C "$repo" rev-parse HEAD)
    rc=0
    (cd "$repo" && env -u GITHUB_ACTIONS GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 AGENT_CHECKS_LOG=off \
        PRIVACY_DENYLIST_FILE="$base/no-such-file" AGENT_CHECKS_LOCAL_USER= AGENT_CHECKS_LOCAL_HOST=examplebox \
        bash "$runner" pre-push origin https://example.com/r.git \
        <<< "refs/heads/x $id_sha refs/heads/ok-name $zero") > "$base/out" 2> "$base/err" || rc=$?
    err=$(cat "$base/err")
    if [[ $rc -eq 1 && "$err" == *"${id_sha:0:12} identity"* && "$err" != *examplebox* ]]; then
        pass "agent-checks privacy: an author identity holding the hostname is refused, naming only the commit"
    else
        fail "agent-checks privacy: an author identity holding the hostname is refused — exit $rc: $err"
    fi

    # The denylist file.
    ac_priv_run refs/heads/feat-Example-Secret-Word AGENT_CHECKS_LOCAL_USER= AGENT_CHECKS_LOCAL_HOST= PRIVACY_DENYLIST_FILE="$base/denylist.txt"
    if [[ $rc -eq 1 && "$err" == *"branch name: pattern #1"* && "$err" != *ecret* && "$err" != *"Example-S"* ]]; then
        pass "agent-checks privacy: a denylisted branch name is refused case-insensitively, by place and pattern number only"
    else
        fail "agent-checks privacy: a denylisted branch name is refused by place and pattern number only — exit $rc: $err"
    fi
    git -C "$repo" reset -q --hard "$sha"
    git -C "$repo" -c user.name=Example -c user.email=agent@example.com commit -q --allow-empty -m "mentions example-secret-word here"
    local dl_sha; dl_sha=$(git -C "$repo" rev-parse HEAD)
    rc=0
    (cd "$repo" && env -u GITHUB_ACTIONS GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 AGENT_CHECKS_LOG=off \
        AGENT_CHECKS_LOCAL_USER= AGENT_CHECKS_LOCAL_HOST= PRIVACY_DENYLIST_FILE="$base/denylist.txt" \
        bash "$runner" pre-push origin https://example.com/r.git \
        <<< "refs/heads/x $dl_sha refs/heads/ok-name $zero") > "$base/out" 2> "$base/err" || rc=$?
    err=$(cat "$base/err")
    if [[ $rc -eq 1 && "$err" == *"${dl_sha:0:12}:message:1: pattern #1"* && "$err" != *ecret* ]]; then
        pass "agent-checks privacy: a denylisted commit message is refused by commit, line and pattern number only"
    else
        fail "agent-checks privacy: a denylisted commit message is refused — exit $rc: $err"
    fi
    # The denylist as an environment value, and an invalid pattern.
    ac_priv_run refs/heads/ok-name AGENT_CHECKS_LOCAL_USER= AGENT_CHECKS_LOCAL_HOST= PRIVACY_DENYLIST=ok-nam
    if [[ $rc -eq 1 && "$err" != *ok-nam* ]]; then
        pass "agent-checks privacy: PRIVACY_DENYLIST works and is never echoed"
    else
        fail "agent-checks privacy: PRIVACY_DENYLIST works and is never echoed — exit $rc: $err"
    fi
    printf 'bad-(pattern\n' > "$base/bad.txt"
    ac_priv_run refs/heads/ok-name AGENT_CHECKS_LOCAL_USER= AGENT_CHECKS_LOCAL_HOST= PRIVACY_DENYLIST_FILE="$base/bad.txt"
    if [[ $rc -eq 1 && "$err" == *"could not be checked"* && "$err" != *bad-* ]]; then
        pass "agent-checks privacy: an invalid denylist holds the push without echoing a pattern"
    else
        fail "agent-checks privacy: an invalid denylist holds the push without echoing a pattern — exit $rc: $err"
    fi

    # No denylist file: nothing denylisted is checked, and the push passes.
    ac_priv_run refs/heads/feat-example-secret-word AGENT_CHECKS_LOCAL_USER= AGENT_CHECKS_LOCAL_HOST= HOME="$base/empty-home"
    if [[ $rc -eq 0 && -z "$err" ]]; then
        pass "agent-checks privacy: with no denylist file the push passes silently"
    else
        fail "agent-checks privacy: with no denylist file the push passes silently — exit $rc: $err"
    fi
    # The default file under HOME is read.
    mkdir -p "$base/home/.config"; cp "$base/denylist.txt" "$base/home/.config/privacy-denylist.txt"
    rc=0
    (cd "$repo" && env -u GITHUB_ACTIONS -u PRIVACY_DENYLIST_FILE GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 AGENT_CHECKS_LOG=off \
        AGENT_CHECKS_LOCAL_USER= AGENT_CHECKS_LOCAL_HOST= HOME="$base/home" \
        bash "$runner" pre-push origin https://example.com/r.git \
        <<< "refs/heads/x $sha refs/heads/example-secret-word $zero") > "$base/out" 2> "$base/err" || rc=$?
    if [[ $rc -eq 1 ]]; then
        pass "agent-checks privacy: ~/.config/privacy-denylist.txt is read when nothing names a file"
    else
        fail "agent-checks privacy: ~/.config/privacy-denylist.txt is read when nothing names a file — exit $rc"
    fi

    # No python3: warn, and still check the local names.
    local nopy="$base/nopy-bin" tool
    mkdir -p "$nopy"
    for tool in bash git grep sed tr cat head tail date mkdir dirname sha256sum env id hostname uname mktemp rm sort wc cut awk basename; do
        [[ -x "$(command -v "$tool")" ]] && ln -sf "$(command -v "$tool")" "$nopy/$tool"
    done
    ac_priv_run refs/heads/feat-example-secret-word PATH="$nopy" AGENT_CHECKS_LOCAL_USER= AGENT_CHECKS_LOCAL_HOST= PRIVACY_DENYLIST_FILE="$base/denylist.txt"
    if [[ $rc -eq 0 && "$err" == *"python3"* && "$err" != *ecret* ]]; then
        pass "agent-checks privacy: without python3 the denylist is skipped with a warning"
    else
        fail "agent-checks privacy: without python3 the denylist is skipped with a warning — exit $rc: $err"
    fi
    ac_priv_run refs/heads/fix-examplebox-thing PATH="$nopy" AGENT_CHECKS_LOCAL_HOST=examplebox AGENT_CHECKS_LOCAL_USER= PRIVACY_DENYLIST_FILE="$base/denylist.txt"
    if [[ $rc -eq 1 && "$err" == *"ref name"* && "$err" != *examplebox* ]]; then
        pass "agent-checks privacy: without python3 the local names are still checked"
    else
        fail "agent-checks privacy: without python3 the local names are still checked — exit $rc: $err"
    fi

    # The run log gets the id and nothing sensitive.
    rc=0
    (cd "$repo" && env -u GITHUB_ACTIONS GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 AGENT_CHECKS_LOG="$base/runs.jsonl" \
        AGENT_CHECKS_LOCAL_USER= AGENT_CHECKS_LOCAL_HOST=examplebox PRIVACY_DENYLIST_FILE="$base/no-such-file" \
        bash "$runner" pre-push origin https://example.com/r.git \
        <<< "refs/heads/x $sha refs/heads/fix-examplebox-thing $zero") > /dev/null 2>&1 || rc=$?
    if [[ $rc -eq 1 ]] && grep -qF '"privacy"' "$base/runs.jsonl" && ! grep -qiF examplebox "$base/runs.jsonl"; then
        pass "agent-checks privacy: the run log records the id, ran and failed, and no name"
    else
        fail "agent-checks privacy: the run log records the id, ran and failed, and no name — exit $rc"
    fi

    # Regressions from the independent review of PR #638.
    # A hostname that is part of an ordinary word, or of the author's name, is
    # not a hit: only a whole word is.
    ac_priv_run refs/heads/ci-rebuilds AGENT_CHECKS_LOCAL_HOST=build AGENT_CHECKS_LOCAL_USER=
    if [[ $rc -eq 0 ]]; then
        pass "agent-checks privacy: a hostname inside a longer word in a branch name is not a hit"
    else
        fail "agent-checks privacy: a hostname inside a longer word in a branch name is not a hit — exit $rc: $err"
    fi
    git -C "$repo" reset -q --hard "$sha"
    git -C "$repo" -c user.name="Examplehost Person" -c user.email=agent@example.com commit -q --allow-empty -m "Rebuild the cache"
    local word_sha; word_sha=$(git -C "$repo" rev-parse HEAD)
    rc=0
    (cd "$repo" && env -u GITHUB_ACTIONS GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 AGENT_CHECKS_LOG=off \
        PRIVACY_DENYLIST_FILE="$base/no-such-file" AGENT_CHECKS_LOCAL_USER= AGENT_CHECKS_LOCAL_HOST=build \
        bash "$runner" pre-push origin https://example.com/r.git \
        <<< "refs/heads/x $word_sha refs/heads/ok-name $zero") > "$base/out" 2> "$base/err" || rc=$?
    err=$(cat "$base/err")
    if [[ $rc -eq 0 ]]; then
        pass "agent-checks privacy: a hostname inside a word of a message is not a hit"
    else
        fail "agent-checks privacy: a hostname inside a word of a message is not a hit — exit $rc: $err"
    fi
    # Commits the remote already has (main merged into a branch) are not
    # checked: no one can reword them.
    local pub="$base/pub.git" pub_sha feat_sha
    git init -q --bare "$pub"
    git -C "$repo" reset -q --hard "$sha"
    git -C "$repo" -c user.name=Example -c user.email=agent@example.com commit -q --allow-empty -m "Merge pull request #5 from owner/fix-examplebox-thing"
    pub_sha=$(git -C "$repo" rev-parse HEAD)
    git -C "$repo" push -q --no-verify "$pub" "$pub_sha:refs/heads/main"
    git -C "$repo" fetch -q "$pub" "+refs/heads/main:refs/remotes/origin/main"
    git -C "$repo" checkout -q -b feat "$sha"
    git -C "$repo" -c user.name=Example -c user.email=agent@example.com commit -q --allow-empty -m "feature work"
    git -C "$repo" -c user.name=Example -c user.email=agent@example.com merge -q --no-edit origin/main
    feat_sha=$(git -C "$repo" rev-parse HEAD)
    git -C "$repo" checkout -q --detach
    rc=0
    (cd "$repo" && env -u GITHUB_ACTIONS GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 AGENT_CHECKS_LOG=off \
        PRIVACY_DENYLIST_FILE="$base/no-such-file" AGENT_CHECKS_LOCAL_USER= AGENT_CHECKS_LOCAL_HOST=examplebox \
        bash "$runner" pre-push origin https://example.com/r.git \
        <<< "refs/heads/feat $feat_sha refs/heads/feat $sha") > "$base/out" 2> "$base/err" || rc=$?
    err=$(cat "$base/err")
    if [[ $rc -eq 0 ]]; then
        pass "agent-checks privacy: a commit the remote already has is not checked"
    else
        fail "agent-checks privacy: a commit the remote already has is not checked — exit $rc: $err"
    fi
    # A stock hostname that is an ordinary word is not checked at all.
    ac_priv_run refs/heads/move-to-ubuntu-latest AGENT_CHECKS_LOCAL_HOST=ubuntu AGENT_CHECKS_LOCAL_USER=
    if [[ $rc -eq 0 ]]; then
        pass "agent-checks privacy: a generic hostname (ubuntu) is not a hit"
    else
        fail "agent-checks privacy: a generic hostname (ubuntu) is not a hit — exit $rc: $err"
    fi
    # A new branch pushed to a remote with no tracking refs (a fresh fork)
    # skips commits another remote already has.
    rc=0
    (cd "$repo" && env -u GITHUB_ACTIONS GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 AGENT_CHECKS_LOG=off \
        PRIVACY_DENYLIST_FILE="$base/no-such-file" AGENT_CHECKS_LOCAL_USER= AGENT_CHECKS_LOCAL_HOST=examplebox \
        bash "$runner" pre-push fork https://example.com/fork.git \
        <<< "refs/heads/feat $feat_sha refs/heads/feat2 $zero") > "$base/out" 2> "$base/err" || rc=$?
    err=$(cat "$base/err")
    if [[ $rc -eq 0 ]]; then
        pass "agent-checks privacy: a push to a fresh remote skips commits another remote has"
    else
        fail "agent-checks privacy: a push to a fresh remote skips commits another remote has — exit $rc: $err"
    fi
    # A checker crash (here an overflowing repeat count) holds the push as
    # "could not be checked", never as a denylist hit.
    printf 'a{99999999999}\n' > "$base/crash.txt"
    ac_priv_run refs/heads/ok-name AGENT_CHECKS_LOCAL_USER= AGENT_CHECKS_LOCAL_HOST= PRIVACY_DENYLIST_FILE="$base/crash.txt"
    if [[ $rc -eq 1 && "$err" == *"could not be checked"* && "$err" != *"denylisted term"* ]]; then
        pass "agent-checks privacy: a checker crash reads as could-not-check, not as a match"
    else
        fail "agent-checks privacy: a checker crash reads as could-not-check, not as a match — exit $rc: $err"
    fi

    # The checker's own interface (reused by a CI-mode check): exit codes and output.
    rc=0; out=$(env -u PRIVACY_DENYLIST HOME="$base/empty-home" python3 "$checker" --repo "$repo" --ref refs/heads/x 2>&1) || rc=$?
    [[ $rc -eq 3 && -z "$out" ]] && pass "privacy-denylist.py: no denylist exits 3 and prints nothing" \
        || fail "privacy-denylist.py: no denylist exits 3 and prints nothing — exit $rc: $out"
    rc=0; out=$(env -u PRIVACY_DENYLIST python3 "$checker" --repo "$repo" --denylist-file "$base/denylist.txt" --ref refs/heads/clean 2>&1) || rc=$?
    [[ $rc -eq 0 && "$out" == OK* ]] && pass "privacy-denylist.py: a clean ref exits 0" \
        || fail "privacy-denylist.py: a clean ref exits 0 — exit $rc: $out"
    rc=0; out=$(env -u PRIVACY_DENYLIST python3 "$checker" --repo "$repo" --denylist-file "$base/denylist.txt" --commits-stdin <<< "$dl_sha" 2>&1) || rc=$?
    [[ $rc -eq 1 && "$out" == *"message:1: pattern #1"* && "$out" != *ecret* ]] && pass "privacy-denylist.py: a denylisted commit message exits 1 and prints no text" \
        || fail "privacy-denylist.py: a denylisted commit message exits 1 and prints no text — exit $rc: $out"
    rc=0; out=$(env -u PRIVACY_DENYLIST python3 "$checker" --repo "$repo" --denylist-file "$base/denylist.txt" --commits-stdin <<< "not-a-sha" 2>&1) || rc=$?
    [[ $rc -eq 2 ]] && pass "privacy-denylist.py: a bad commit id exits 2" \
        || fail "privacy-denylist.py: a bad commit id exits 2 — exit $rc: $out"
}

# privacy (ci): the runner's ci event scans the whole change (added lines,
# commit messages and identities, the branch name, the PR title and body)
# against the PRIVACY_DENYLIST secret. Enforced by default (a missing
# secret only warns); AGENT_CHECKS_PRIVACY_CI=warn makes every finding a warning. Invented patterns only (zebra-canary); the
# matched text must never reach the output.
test_agent_checks_privacy_ci() {
    echo ""
    echo "=== Test: agent-checks ci privacy scan (added lines, commits, branch, PR title and body) ==="
    local runner="$REPO_ROOT/templates/agent-checks/agent-checks"
    local checker="$REPO_ROOT/templates/agent-checks/privacy-denylist.py"
    local base="$TEST_DIR/ac-privacy-ci" repo rc out err base_sha hit_sha clean_sha
    rm -rf "$base"; mkdir -p "$base"
    repo="$base/repo"
    git init -q "$repo"
    printf 'one\n' > "$repo/f.txt"
    git -C "$repo" add f.txt
    git -C "$repo" -c user.name=Example -c user.email=agent@example.com commit -q -m "base commit"
    base_sha=$(git -C "$repo" rev-parse HEAD)
    printf 'one\nclean line\n' > "$repo/f.txt"
    git -C "$repo" -c user.name=Example -c user.email=agent@example.com commit -q -a -m "a clean change"
    clean_sha=$(git -C "$repo" rev-parse HEAD)
    printf 'one\nclean line\nthe Zebra-Canary line\n' > "$repo/f.txt"
    git -C "$repo" -c user.name=Example -c user.email=agent@example.com commit -q -a -m "a change with a hit"
    hit_sha=$(git -C "$repo" rev-parse HEAD)
    local denylist=$'# invented patterns\nzebra-canary\nnever-matches-(zzz)\n'

    ac_pci_run() {   # <base> <head> <env...> — the ci event under Actions; sets rc, out, err
        local b=$1 h=$2; shift 2
        rc=0
        (cd "$repo" && env -u GITHUB_EVENT_NAME -u GITHUB_EVENT_PATH -u GITHUB_ACTOR -u GITHUB_HEAD_REF -u PRIVACY_DENYLIST \
            -u AGENT_CHECKS_PRIVACY_CI GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 AGENT_CHECKS_LOG=off \
            GITHUB_ACTIONS=true PRIVACY_DENYLIST_FILE="$base/no-such-file" "$@" \
            bash "$runner" ci "$b" "$h") > "$base/out" 2> "$base/err" || rc=$?
        out=$(cat "$base/out"); err=$(cat "$base/err")
    }
    ac_pci_event() {   # <title> <body> <login> — an event file path on stdout
        python3 -c 'import json,sys; print(json.dumps({"pull_request": {"title": sys.argv[1], "body": sys.argv[2], "user": {"login": sys.argv[3]}}}))' \
            "$1" "$2" "$3" > "$base/event.json"
        printf '%s' "$base/event.json"
    }

    # Warn mode (the escape hatch): every outcome is a warning, the job passes.
    ac_pci_run "$base_sha" "$hit_sha" PRIVACY_DENYLIST="$denylist" AGENT_CHECKS_PRIVACY_CI=warn
    if [[ $rc -eq 0 && "$err" == *"::warning title=privacy::"* && "$err" == *"f.txt:3: pattern #1"* && "$err" != *'::error'* ]]; then
        pass "agent-checks privacy ci: warn mode reports an added-line hit as a warning with place and pattern number, and passes"
    else
        fail "agent-checks privacy ci: warn mode reports an added-line hit as a warning — exit $rc: $err"
    fi
    if [[ "$out$err" != *anary* && "$out$err" != *ebra* && "$out$err" != *never-matches* ]]; then
        pass "agent-checks privacy ci: neither the matched text nor any pattern appears in the output"
    else
        fail "agent-checks privacy ci: neither the matched text nor any pattern appears in the output — $err"
    fi
    ac_pci_run "$base_sha" "$clean_sha" PRIVACY_DENYLIST="$denylist"
    if [[ $rc -eq 0 && "$err" != *privacy* ]]; then
        pass "agent-checks privacy ci: a clean change passes in the default (enforce) mode without a word"
    else
        fail "agent-checks privacy ci: a clean change passes in enforce mode — exit $rc: $err"
    fi

    # The default is enforce: a hit refuses with no switch set.
    ac_pci_run "$base_sha" "$hit_sha" PRIVACY_DENYLIST="$denylist"
    if [[ $rc -eq 1 && "$err" == *"::error title=agent-checks privacy::"* && "$err" == *"f.txt:3: pattern #1"* && "$err" != *anary* ]]; then
        pass "agent-checks privacy ci: the default (enforce) mode refuses an added-line hit, naming only the place and pattern number"
    else
        fail "agent-checks privacy ci: the default (enforce) mode refuses an added-line hit — exit $rc: $err"
    fi
    # An unknown or zero base scans the head commit's own diff.
    ac_pci_run 0000000000000000000000000000000000000000 "$hit_sha" PRIVACY_DENYLIST="$denylist" AGENT_CHECKS_PRIVACY_CI=enforce
    [[ $rc -eq 1 && "$err" == *"f.txt:3: pattern #1"* ]] && pass "agent-checks privacy ci: a zero base scans the head commit's own diff" \
        || fail "agent-checks privacy ci: a zero base scans the head commit's own diff — exit $rc: $err"
    ac_pci_run 0000000000000000000000000000000000000000 "$clean_sha" PRIVACY_DENYLIST="$denylist" AGENT_CHECKS_PRIVACY_CI=enforce
    [[ $rc -eq 0 ]] && pass "agent-checks privacy ci: a zero base does not scan commits before the head" \
        || fail "agent-checks privacy ci: a zero base does not scan commits before the head — exit $rc: $err"

    # Places: PR title, PR body, branch name, commit message, commit identity.
    local ev
    ev=$(ac_pci_event "Fix the zebra-canary" $'## TLDR\n\nline two ZEBRA-CANARY' someone)
    ac_pci_run "$base_sha" "$clean_sha" PRIVACY_DENYLIST="$denylist" GITHUB_EVENT_PATH="$ev"
    if [[ $rc -eq 1 && "$err" == *"PR title:1: pattern #1"* && "$err" == *"PR body:3: pattern #1"* && "$err" != *anary* ]]; then
        pass "agent-checks privacy ci: a PR title and body hit are refused by place and line"
    else
        fail "agent-checks privacy ci: a PR title and body hit are refused — exit $rc: $err"
    fi
    ev=$(ac_pci_event "Fix it" $'## TLDR\n\nclean' someone)
    ac_pci_run "$base_sha" "$clean_sha" PRIVACY_DENYLIST="$denylist" GITHUB_EVENT_PATH="$ev"
    [[ $rc -eq 0 ]] && pass "agent-checks privacy ci: a clean PR title and body pass" \
        || fail "agent-checks privacy ci: a clean PR title and body pass — exit $rc: $err"
    ac_pci_run "$base_sha" "$clean_sha" PRIVACY_DENYLIST="$denylist" AGENT_CHECKS_PRIVACY_CI=enforce GITHUB_HEAD_REF=feat/zebra-canary-thing
    if [[ $rc -eq 1 && "$err" == *"branch name: pattern #1"* && "$err" != *anary* ]]; then
        pass "agent-checks privacy ci: a branch name hit (GITHUB_HEAD_REF) is refused without printing the name"
    else
        fail "agent-checks privacy ci: a branch name hit is refused — exit $rc: $err"
    fi
    git -C "$repo" -c user.name=Example -c user.email=agent@example.com commit -q --allow-empty -m "mention zebra-canary here"
    local msg_sha; msg_sha=$(git -C "$repo" rev-parse HEAD)
    ac_pci_run "$base_sha" "$msg_sha" PRIVACY_DENYLIST="$denylist" AGENT_CHECKS_PRIVACY_CI=enforce
    if [[ $rc -eq 1 && "$err" == *"${msg_sha:0:12}:message:1: pattern #1"* && "$err" != *anary* ]]; then
        pass "agent-checks privacy ci: a commit message hit is refused, naming the commit and line"
    else
        fail "agent-checks privacy ci: a commit message hit is refused — exit $rc: $err"
    fi
    git -C "$repo" -c user.name=Example -c user.email=agent@zebra-canary.example.net commit -q --allow-empty -m "plain"
    local id_sha; id_sha=$(git -C "$repo" rev-parse HEAD)
    ac_pci_run "$msg_sha" "$id_sha" PRIVACY_DENYLIST="$denylist" AGENT_CHECKS_PRIVACY_CI=enforce
    if [[ $rc -eq 1 && "$err" == *"${id_sha:0:12}:identity:2: pattern #1"* && "$err" != *anary* ]]; then
        pass "agent-checks privacy ci: a commit identity hit is refused, naming the commit and identity line"
    else
        fail "agent-checks privacy ci: a commit identity hit is refused — exit $rc: $err"
    fi

    # A missing secret only ever warns and skips, in every mode and for every
    # author: the runner is also copied to repos with no denylist.
    local mode
    for mode in default warn enforce; do
        if [[ $mode == default ]]; then ac_pci_run "$base_sha" "$clean_sha"
        else ac_pci_run "$base_sha" "$clean_sha" AGENT_CHECKS_PRIVACY_CI=$mode; fi
        if [[ $rc -eq 0 && "$err" == *"::warning title=privacy::"* && "$err" == *PRIVACY_DENYLIST* && "$err" != *'::error'* ]]; then
            pass "agent-checks privacy ci: $mode mode with no secret warns, skips and passes"
        else
            fail "agent-checks privacy ci: $mode mode with no secret warns, skips and passes — exit $rc: $err"
        fi
    done
    ev=$(ac_pci_event "Fix" $'## TLDR\n\nx' 'someone-else')
    ac_pci_run "$base_sha" "$clean_sha" GITHUB_EVENT_PATH="$ev"
    [[ $rc -eq 0 && "$err" == *"::warning title=privacy::"* ]] && pass "agent-checks privacy ci: no secret on a non-Dependabot PR warns and passes too" \
        || fail "agent-checks privacy ci: no secret on a non-Dependabot PR warns and passes too — exit $rc: $err"
    ac_pci_run "$base_sha" "$clean_sha" PRIVACY_DENYLIST=$'# only a comment\n'
    [[ $rc -eq 0 && "$err" == *"::warning title=privacy::"* ]] && pass "agent-checks privacy ci: a secret holding no pattern warns and passes" \
        || fail "agent-checks privacy ci: a secret holding no pattern warns and passes — exit $rc: $err"
    # An event with no pull_request (a push) is ignored.
    printf '{"ref":"refs/heads/main"}\n' > "$base/push-event.json"
    ac_pci_run "$base_sha" "$clean_sha" PRIVACY_DENYLIST="$denylist" GITHUB_EVENT_PATH="$base/push-event.json"
    [[ $rc -eq 0 ]] && pass "agent-checks privacy ci: an event with no pull_request is ignored" \
        || fail "agent-checks privacy ci: an event with no pull_request is ignored — exit $rc: $err"

    # Outside Actions with no denylist: silent.
    rc=0
    (cd "$repo" && env -u GITHUB_ACTIONS -u GITHUB_EVENT_NAME -u GITHUB_EVENT_PATH -u PRIVACY_DENYLIST GIT_CONFIG_GLOBAL=/dev/null \
        AGENT_CHECKS_LOG=off AGENT_CHECKS_PRIVACY_CI=enforce PRIVACY_DENYLIST_FILE="$base/no-such-file" \
        bash "$runner" ci "$base_sha" "$clean_sha") > "$base/out" 2> "$base/err" || rc=$?
    [[ $rc -eq 0 && ! -s "$base/err" ]] && pass "agent-checks privacy ci: outside Actions with no denylist the scan is silent, even when enforcing" \
        || fail "agent-checks privacy ci: outside Actions with no denylist the scan is silent — exit $rc: $(cat "$base/err")"

    # A checker that cannot run: warn passes, enforce refuses, no pattern printed.
    ac_pci_run "$base_sha" "$clean_sha" 'PRIVACY_DENYLIST=a{99999999999}' AGENT_CHECKS_PRIVACY_CI=warn
    [[ $rc -eq 0 && "$err" == *"::warning title=privacy::"* && "$err" == *"could not be checked"* ]] && pass "agent-checks privacy ci: warn mode, a checker error warns and passes" \
        || fail "agent-checks privacy ci: warn mode, a checker error warns and passes — exit $rc: $err"
    ac_pci_run "$base_sha" "$clean_sha" 'PRIVACY_DENYLIST=a{99999999999}' AGENT_CHECKS_PRIVACY_CI=enforce
    [[ $rc -eq 1 && "$err" == *"could not be checked"* && "$err" != *99999* ]] && pass "agent-checks privacy ci: enforce mode, a checker error refuses without printing the pattern" \
        || fail "agent-checks privacy ci: enforce mode, a checker error refuses — exit $rc: $err"
    local nopy="$base/nopy" tool
    mkdir -p "$nopy"
    for tool in bash git grep sed tr cat head tail date mkdir dirname sha256sum env id hostname uname mktemp rm sort wc cut awk basename; do
        [[ -x "$(command -v "$tool")" ]] && ln -sf "$(command -v "$tool")" "$nopy/$tool"
    done
    ac_pci_run "$base_sha" "$hit_sha" PATH="$nopy" PRIVACY_DENYLIST="$denylist" AGENT_CHECKS_PRIVACY_CI=warn
    [[ $rc -eq 0 && "$err" == *"::warning title=privacy::"* && "$err" == *python3* ]] && pass "agent-checks privacy ci: warn mode without python3 warns and passes" \
        || fail "agent-checks privacy ci: warn mode without python3 warns and passes — exit $rc: $err"
    ac_pci_run "$base_sha" "$hit_sha" PATH="$nopy" PRIVACY_DENYLIST="$denylist" AGENT_CHECKS_PRIVACY_CI=enforce
    [[ $rc -eq 0 && "$err" == *"::warning title=privacy::"* && "$err" == *python3* && "$err" != *'::error'* ]] && pass "agent-checks privacy ci: enforce mode without python3 warns and passes" \
        || fail "agent-checks privacy ci: enforce mode without python3 warns and passes — exit $rc: $err"
    # A missing privacy-denylist.py (the sync can skip it) warns in both modes.
    local noscript="$base/noscript"
    rm -rf "$noscript"; mkdir -p "$noscript"
    cp "$runner" "$noscript/agent-checks"
    for mode in warn enforce; do
        rc=0
        (cd "$repo" && env -u GITHUB_EVENT_NAME -u GITHUB_EVENT_PATH -u GITHUB_HEAD_REF GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 \
            AGENT_CHECKS_LOG=off GITHUB_ACTIONS=true PRIVACY_DENYLIST_FILE="$base/no-such-file" PRIVACY_DENYLIST="$denylist" \
            AGENT_CHECKS_PRIVACY_CI=$mode bash "$noscript/agent-checks" ci "$base_sha" "$hit_sha") > "$base/out" 2> "$base/err" || rc=$?
        err=$(cat "$base/err")
        [[ $rc -eq 0 && "$err" == *"::warning title=privacy::"* && "$err" != *'::error'* ]] && pass "agent-checks privacy ci: $mode mode with privacy-denylist.py missing warns and passes" \
            || fail "agent-checks privacy ci: $mode mode with privacy-denylist.py missing warns and passes — exit $rc: $err"
    done

    # The checker's own interface: --diff and --event-path.
    printf 'zebra-canary\n' > "$base/pat.txt"
    local drepo="$base/drepo" d0 d1
    git init -q "$drepo"
    printf 'a\nb\n' > "$drepo/g.txt"
    git -C "$drepo" add g.txt
    git -C "$drepo" -c user.name=Example -c user.email=agent@example.com commit -q -m one
    d0=$(git -C "$drepo" rev-parse HEAD)
    printf 'a\nzebra-canary\nb\n++ b/zebra-canary\n' > "$drepo/g.txt"
    printf 'zebra-canary\n' > "$drepo/zebra-canary-name.txt"
    printf 'zebra-canary\0binary\n' > "$drepo/blob.bin"
    git -C "$drepo" add -A
    git -C "$drepo" -c user.name=Example -c user.email=agent@example.com commit -q -m two
    d1=$(git -C "$drepo" rev-parse HEAD)
    rc=0; out=$(env -u PRIVACY_DENYLIST python3 "$checker" --repo "$drepo" --denylist-file "$base/pat.txt" --diff "$d0" "$d1" 2>&1) || rc=$?
    if [[ $rc -eq 1 && "$out" == *"  g.txt:2: pattern #1"* && "$out" == *"  g.txt:4: pattern #1"* \
          && "$out" == *"<path withheld>:1: pattern #1"* && "$out" != *blob.bin* && "$out" != *zebra* ]]; then
        pass "privacy-denylist.py: --diff reports new-file line numbers, treats a '+++' content line as content, skips binary files, withholds a denylisted path"
    else
        fail "privacy-denylist.py: --diff reports new-file line numbers — exit $rc: $out"
    fi
    rc=0; out=$(env -u PRIVACY_DENYLIST python3 "$checker" --repo "$drepo" --denylist-file "$base/pat.txt" --diff "$d1" "$d1" 2>&1) || rc=$?
    [[ $rc -eq 0 && "$out" == OK* ]] && pass "privacy-denylist.py: --diff of an empty range is clean" \
        || fail "privacy-denylist.py: --diff of an empty range is clean — exit $rc: $out"
    rc=0; out=$(env -u PRIVACY_DENYLIST python3 "$checker" --repo "$drepo" --denylist-file "$base/pat.txt" --diff "" "$d1" 2>&1) || rc=$?
    [[ $rc -eq 1 && "$out" == *"g.txt:2: pattern #1"* ]] && pass "privacy-denylist.py: --diff with an empty base scans the head's own diff" \
        || fail "privacy-denylist.py: --diff with an empty base scans the head's own diff — exit $rc: $out"
    rc=0; out=$(env -u PRIVACY_DENYLIST python3 "$checker" --repo "$drepo" --denylist-file "$base/pat.txt" --diff "$d0" "--output=x" 2>&1) || rc=$?
    [[ $rc -eq 2 ]] && pass "privacy-denylist.py: --diff refuses a head that is not a commit name" \
        || fail "privacy-denylist.py: --diff refuses a head that is not a commit name — exit $rc: $out"
    # A path the range adds is matched even with no added lines (empty file),
    # binary content, or a rename; its text is never printed.
    local prepo="$base/prepo" p0 p1 p2 p3
    git init -q "$prepo"
    printf 'old content\n' > "$prepo/plain.txt"
    printf 'keep one\nkeep two\nkeep three\nkeep four\n' > "$prepo/zebra-canary-old.txt"
    git -C "$prepo" add -A
    git -C "$prepo" -c user.name=Example -c user.email=agent@example.com commit -q -m one
    p0=$(git -C "$prepo" rev-parse HEAD)
    : > "$prepo/empty-zebra-canary.txt"
    printf '\0\1binary' > "$prepo/blob-zebra-canary.bin"
    git -C "$prepo" add -A
    git -C "$prepo" -c user.name=Example -c user.email=agent@example.com commit -q -m two
    p1=$(git -C "$prepo" rev-parse HEAD)
    rc=0; out=$(env -u PRIVACY_DENYLIST python3 "$checker" --repo "$prepo" --denylist-file "$base/pat.txt" --diff "$p0" "$p1" 2>&1) || rc=$?
    if [[ $rc -eq 1 && "$out" == *"FAILED: 2 "* && "$out" == *"  <path withheld>: pattern #1"* && "$out" != *empty* && "$out" != *blob* && "$out" != *zebra-canary* ]]; then
        pass "privacy-denylist.py: --diff matches an added empty file and an added binary file by path, printing no path text"
    else
        fail "privacy-denylist.py: --diff matches added empty and binary paths — exit $rc: $out"
    fi
    # A pure rename of an old file adds no lines: the file's existing text is
    # not re-flagged. A rename into a matching path is still a path finding.
    printf 'zebra-canary\n' > "$prepo/plain.txt"
    git -C "$prepo" -c user.name=Example -c user.email=agent@example.com commit -q -a -m three
    p2=$(git -C "$prepo" rev-parse HEAD)
    git -C "$prepo" mv plain.txt renamed.txt
    git -C "$prepo" -c user.name=Example -c user.email=agent@example.com commit -q -m four
    p3=$(git -C "$prepo" rev-parse HEAD)
    rc=0; out=$(env -u PRIVACY_DENYLIST python3 "$checker" --repo "$prepo" --denylist-file "$base/pat.txt" --diff "$p2" "$p3" 2>&1) || rc=$?
    [[ $rc -eq 0 && "$out" == OK* ]] && pass "privacy-denylist.py: --diff does not re-flag the existing lines of a pure rename" \
        || fail "privacy-denylist.py: --diff does not re-flag a pure rename — exit $rc: $out"
    git -C "$prepo" mv renamed.txt zebra-canary-moved.txt
    git -C "$prepo" -c user.name=Example -c user.email=agent@example.com commit -q -m five
    rc=0; out=$(env -u PRIVACY_DENYLIST python3 "$checker" --repo "$prepo" --denylist-file "$base/pat.txt" --diff "$p3" HEAD 2>&1) || rc=$?
    [[ $rc -eq 1 && "$out" == *"  <path withheld>: pattern #1"* && "$out" != *zebra-canary-moved* && "$out" != *":1:"* ]] && pass "privacy-denylist.py: --diff flags a rename into a matching path, by path only" \
        || fail "privacy-denylist.py: --diff flags a rename into a matching path — exit $rc: $out"
    # A rename with an edit reports only the added line.
    printf 'one\ntwo\nthree\nfour\nfive\nsix\n' > "$prepo/mv-src.txt"
    git -C "$prepo" add -A
    git -C "$prepo" -c user.name=Example -c user.email=agent@example.com commit -q -m six
    p0=$(git -C "$prepo" rev-parse HEAD)
    git -C "$prepo" mv mv-src.txt mv-dst.txt
    printf 'one\ntwo\nthree\nfour\nfive\nsix\nzebra-canary\n' > "$prepo/mv-dst.txt"
    git -C "$prepo" add -A
    git -C "$prepo" -c user.name=Example -c user.email=agent@example.com commit -q -m seven
    rc=0; out=$(env -u PRIVACY_DENYLIST python3 "$checker" --repo "$prepo" --denylist-file "$base/pat.txt" --diff "$p0" HEAD 2>&1) || rc=$?
    [[ $rc -eq 1 && "$out" == *"FAILED: 1 "* && "$out" == *"mv-dst.txt:7: pattern #1"* ]] && pass "privacy-denylist.py: --diff of a rename with an edit reports only the added line" \
        || fail "privacy-denylist.py: --diff of a rename with an edit reports only the added line — exit $rc: $out"
    # CRLF: a trailing \r does not defeat an anchored pattern.
    printf '^zebra-canary$\n' > "$base/anchor.txt"
    printf 'zebra-canary\r\nother\r\n' > "$prepo/crlf.txt"
    git -C "$prepo" add -A
    git -C "$prepo" -c user.name=Example -c user.email=agent@example.com commit -q -m eight
    rc=0; out=$(env -u PRIVACY_DENYLIST python3 "$checker" --repo "$prepo" --denylist-file "$base/anchor.txt" --diff HEAD~1 HEAD 2>&1) || rc=$?
    [[ $rc -eq 1 && "$out" == *"crlf.txt:1: pattern #1"* ]] && pass "privacy-denylist.py: --diff strips a trailing CR so an anchored pattern matches a CRLF line" \
        || fail "privacy-denylist.py: --diff strips a trailing CR — exit $rc: $out"
    printf '{"pull_request":{"title":"ok","body":null}}\n' > "$base/ev-null.json"
    rc=0; out=$(env -u PRIVACY_DENYLIST python3 "$checker" --repo "$drepo" --denylist-file "$base/pat.txt" --event-path "$base/ev-null.json" 2>&1) || rc=$?
    [[ $rc -eq 0 ]] && pass "privacy-denylist.py: --event-path tolerates a null PR body" \
        || fail "privacy-denylist.py: --event-path tolerates a null PR body — exit $rc: $out"
    printf 'not json' > "$base/ev-bad.json"
    rc=0; out=$(env -u PRIVACY_DENYLIST python3 "$checker" --repo "$drepo" --denylist-file "$base/pat.txt" --event-path "$base/ev-bad.json" 2>&1) || rc=$?
    [[ $rc -eq 2 && "$out" != *"not json"* ]] && pass "privacy-denylist.py: --event-path with an unreadable payload exits 2" \
        || fail "privacy-denylist.py: --event-path with an unreadable payload exits 2 — exit $rc: $out"
}

# pre-push refuses a push to the lock bumper's branch, because a commit the
# bumper did not make strands its pull request; deleting that branch, which is
# the way to free it, and pushing to any other branch still pass.
test_agent_checks_bump_branch_push() {
    echo ""
    echo "=== Test: agent-checks pre-push refuses a push to skills-lock-bump/update ==="
    local runner="$REPO_ROOT/templates/agent-checks/agent-checks"
    local repo="$TEST_DIR/ac-bump-branch" zero sha rc
    zero=0000000000000000000000000000000000000000
    git init -q "$repo"
    git -C "$repo" -c user.name=Example -c user.email=agent@example.com commit -q --allow-empty -m base
    sha=$(git -C "$repo" rev-parse HEAD)
    rc=0; (cd "$repo" && GIT_CONFIG_GLOBAL=/dev/null AGENT_CHECKS_LOG=off bash "$runner" pre-push origin https://example.com/r.git \
        <<< "refs/heads/work $sha refs/heads/skills-lock-bump/update $zero") >/dev/null 2>"$TEST_DIR/ac-bump-branch.err" || rc=$?
    if [[ $rc -eq 1 ]] && grep -qF 'refusing to push to skills-lock-bump/update' "$TEST_DIR/ac-bump-branch.err"; then
        pass "agent-checks bump branch: a push to skills-lock-bump/update is refused"
    else
        fail "agent-checks bump branch: a push to skills-lock-bump/update is refused — exit $rc: $(cat "$TEST_DIR/ac-bump-branch.err")"
    fi
    rc=0; (cd "$repo" && GIT_CONFIG_GLOBAL=/dev/null AGENT_CHECKS_LOG=off bash "$runner" pre-push origin https://example.com/r.git \
        <<< "(delete) $zero refs/heads/skills-lock-bump/update $sha") >/dev/null 2>&1 || rc=$?
    if [[ $rc -eq 0 ]]; then
        pass "agent-checks bump branch: deleting skills-lock-bump/update passes"
    else
        fail "agent-checks bump branch: deleting skills-lock-bump/update passes — exit $rc"
    fi
    rc=0; (cd "$repo" && GIT_CONFIG_GLOBAL=/dev/null AGENT_CHECKS_LOG=off bash "$runner" pre-push origin https://example.com/r.git \
        <<< "refs/heads/work $sha refs/heads/skills-lock-bump/other $zero") >/dev/null 2>&1 || rc=$?
    if [[ $rc -eq 0 ]]; then
        pass "agent-checks bump branch: a push to another branch passes"
    else
        fail "agent-checks bump branch: a push to another branch passes — exit $rc"
    fi
}

# captures-cause: a commit whose Captures trailer does not say who chose the
# target (asked, approved or unasked, then optional memory) is refused on
# pre-push and ci; a full trailer, or no trailer, passes.
test_agent_checks_captures_cause() {
    echo ""
    echo "=== Test: agent-checks refuses a Captures trailer without who chose it ==="
    local runner="$REPO_ROOT/templates/agent-checks/agent-checks"
    local repo="$TEST_DIR/ac-captures" zero base sha rc label msg want
    zero=0000000000000000000000000000000000000000
    git init -q "$repo"
    git -C "$repo" -c user.name=Example -c user.email=agent@example.com commit -q --allow-empty -m base
    base=$(git -C "$repo" rev-parse HEAD)
    while IFS='|' read -r label want msg; do
        git -C "$repo" checkout -q --detach "$base"
        git -C "$repo" -c user.name=Example -c user.email=agent@example.com commit -q --allow-empty \
            -m "Add a thing" -m "$(printf '%b' "$msg")"
        sha=$(git -C "$repo" rev-parse HEAD)
        rc=0; (cd "$repo" && env -u GITHUB_ACTIONS -u GITHUB_EVENT_NAME GIT_CONFIG_GLOBAL=/dev/null AGENT_CHECKS_LOG=off \
            AGENT_CHECKS_DATED_PHRASING_MODULES="$TEST_DIR/ac-captures-no-modules" \
            bash "$runner" ci "$base" "$sha") >/dev/null 2>"$TEST_DIR/ac-captures.err" </dev/null || rc=$?
        if [[ $want == refuse ]]; then
            if [[ $rc -eq 1 ]] && grep -qF 'a Captures trailer must say who chose the target' "$TEST_DIR/ac-captures.err"; then
                pass "agent-checks captures-cause: ci refuses $label"
            else
                fail "agent-checks captures-cause: ci refuses $label — exit $rc: $(cat "$TEST_DIR/ac-captures.err")"
            fi
        elif [[ $rc -eq 0 ]]; then
            pass "agent-checks captures-cause: ci passes $label"
        else
            fail "agent-checks captures-cause: ci passes $label — exit $rc: $(cat "$TEST_DIR/ac-captures.err")"
        fi
    done <<'CASES'
a trailer with no cause word|refuse|Captures: skill fan-out
a trailer with an unknown cause word|refuse|Captures: check pr-tldr maybe
memory without a cause word|refuse|Captures: section security memory
an asked trailer|pass|Captures: check pr-tldr asked
an approved trailer from memory|pass|Captures: skill fan-out approved memory
an unasked trailer among other trailers|pass|Agent: claude-code\nCaptures: section security unasked
a commit with no trailer|pass|Agent: claude-code
CASES
    git -C "$repo" checkout -q --detach "$base"
    git -C "$repo" -c user.name=Example -c user.email=agent@example.com commit -q --allow-empty -m "Add a thing" -m "Captures: skill fan-out"
    sha=$(git -C "$repo" rev-parse HEAD)
    rc=0; (cd "$repo" && env -u GITHUB_ACTIONS GITHUB_EVENT_NAME=push GIT_CONFIG_GLOBAL=/dev/null AGENT_CHECKS_LOG=off \
        AGENT_CHECKS_DATED_PHRASING_MODULES="$TEST_DIR/ac-captures-no-modules" \
        bash "$runner" ci "$base" "$sha") >/dev/null 2>"$TEST_DIR/ac-captures.err" </dev/null || rc=$?
    if [[ $rc -eq 0 ]]; then
        pass "agent-checks captures-cause: a push run on the default branch does not re-check merged commits"
    else
        fail "agent-checks captures-cause: a push run on the default branch does not re-check merged commits — exit $rc: $(cat "$TEST_DIR/ac-captures.err")"
    fi
    rc=0; (cd "$repo" && env -u GITHUB_ACTIONS GIT_CONFIG_GLOBAL=/dev/null AGENT_CHECKS_LOG=off \
        AGENT_CHECKS_DATED_PHRASING_MODULES="$TEST_DIR/ac-captures-no-modules" \
        bash "$runner" pre-push origin https://example.com/r.git \
        <<< "refs/heads/work $sha refs/heads/work $zero") >/dev/null 2>"$TEST_DIR/ac-captures.err" || rc=$?
    if [[ $rc -eq 1 ]] && grep -qF "${sha:0:12}" "$TEST_DIR/ac-captures.err"; then
        pass "agent-checks captures-cause: pre-push of a new branch refuses the commit and names it"
    else
        fail "agent-checks captures-cause: pre-push of a new branch refuses the commit and names it — exit $rc: $(cat "$TEST_DIR/ac-captures.err")"
    fi
    # A branch that merges main pushes main's commits too. Those are on the
    # remote already, so an old trailer among them is not this push's to fix.
    local main_sha work_sha merge_sha
    git -C "$repo" checkout -q --detach "$base"
    git -C "$repo" -c user.name=Example -c user.email=agent@example.com commit -q --allow-empty -m "Old main commit" -m "Captures: skill fan-out"
    main_sha=$(git -C "$repo" rev-parse HEAD)
    git -C "$repo" update-ref refs/remotes/origin/main "$main_sha"
    git -C "$repo" checkout -q --detach "$base"
    git -C "$repo" -c user.name=Example -c user.email=agent@example.com commit -q --allow-empty -m "Branch work"
    work_sha=$(git -C "$repo" rev-parse HEAD)
    git -C "$repo" update-ref refs/remotes/origin/work "$work_sha"
    git -C "$repo" -c user.name=Example -c user.email=agent@example.com merge -q --no-edit "$main_sha"
    merge_sha=$(git -C "$repo" rev-parse HEAD)
    rc=0; (cd "$repo" && env -u GITHUB_ACTIONS GIT_CONFIG_GLOBAL=/dev/null AGENT_CHECKS_LOG=off \
        AGENT_CHECKS_DATED_PHRASING_MODULES="$TEST_DIR/ac-captures-no-modules" \
        bash "$runner" pre-push origin https://example.com/r.git \
        <<< "refs/heads/work $merge_sha refs/heads/work $work_sha") >/dev/null 2>"$TEST_DIR/ac-captures.err" || rc=$?
    if [[ $rc -eq 0 ]]; then
        pass "agent-checks captures-cause: pre-push of a merge of main does not re-check main's commits"
    else
        fail "agent-checks captures-cause: pre-push of a merge of main does not re-check main's commits — exit $rc: $(cat "$TEST_DIR/ac-captures.err")"
    fi
    # The guidance has to show the form the check accepts, or a push written
    # from the guidance is refused (issue 848). The form is read from the
    # check's own message, so a change to either side fails here.
    local form
    form=$(sed -n 's/.*captures-cause "commit(s).*Write \\`\(Captures: [^\\]*\)\\`.*/\1/p' "$runner")
    if [[ -n $form ]] && grep -qF -- "\`$form\`" "$REPO_ROOT/agents-md/base.md"; then
        pass "agent-checks captures-cause: base.md gives the trailer form the check accepts"
    else
        fail "agent-checks captures-cause: base.md does not give the trailer form the check accepts: '$form'"
    fi
}

test_agent_checks_agents_md_size() {
    echo ""
    echo "=== Test: agent-checks refuses a root AGENTS.md over 32768 bytes ==="
    local repo="$TEST_DIR/ac-size" out="$TEST_DIR/ac-size-run" base rc sha
    local -a g=(git -C "$repo" -c user.name=Example -c user.email=agent@example.com -c commit.gpgsign=false)
    git init -q -b main "$repo"
    "${g[@]}" commit -q --allow-empty -m base
    base=$("${g[@]}" rev-parse HEAD)

    # pre-commit reads the index: 32768 passes, 32769 refuses with the fix.
    ac_size_file "$repo/AGENTS.md" 32768
    "${g[@]}" add AGENTS.md
    rc=$(ac_size_run "$repo" "$out" pre-commit)
    [[ $rc -eq 0 ]] && pass "agents-md-size: pre-commit passes AGENTS.md of exactly 32768 bytes" \
        || fail "agents-md-size: pre-commit passes AGENTS.md of exactly 32768 bytes — exit $rc: $(cat "$out.err")"
    ac_size_file "$repo/AGENTS.md" 32769
    "${g[@]}" add AGENTS.md
    rc=$(ac_size_run "$repo" "$out" pre-commit)
    if [[ $rc -eq 1 ]] \
       && grep -qF 'agent-checks: AGENTS.md: it is 32769 bytes, over the 32768-byte limit. Codex silently truncates' "$out.err" \
       && grep -qF 'wc -c AGENTS.md' "$out.err"; then
        pass "agents-md-size: pre-commit refuses 32769 bytes, naming the size, the limit, Codex and the fix"
    else
        fail "agents-md-size: pre-commit refuses 32769 bytes, naming the size, the limit, Codex and the fix — exit $rc: $(cat "$out.err")"
    fi
    # The worktree copy does not matter; the staged blob does.
    ac_size_file "$repo/AGENTS.md" 100
    rc=$(ac_size_run "$repo" "$out" pre-commit)
    [[ $rc -eq 1 ]] && pass "agents-md-size: pre-commit measures the staged content, not the worktree" \
        || fail "agents-md-size: pre-commit measures the staged content, not the worktree — exit $rc"

    # Bytes, not characters: 16385 two-byte characters are 32770 bytes.
    head -c 16385 /dev/zero | tr '\0' 'a' | sed 's/a/é/g' > "$repo/AGENTS.md"
    "${g[@]}" add AGENTS.md
    rc=$(ac_size_run "$repo" "$out" pre-commit)
    if [[ $rc -eq 1 ]] && grep -qF 'it is 32770 bytes' "$out.err"; then
        pass "agents-md-size: multibyte text is measured in bytes (16385 characters, 32770 bytes)"
    else
        fail "agents-md-size: multibyte text is measured in bytes — exit $rc: $(cat "$out.err")"
    fi

    # ci over a range: 32769 bytes committed refuses; 32768 passes.
    ac_size_file "$repo/AGENTS.md" 32769
    "${g[@]}" add AGENTS.md
    "${g[@]}" commit -q -m "oversized AGENTS.md"
    rc=$(ac_size_run "$repo" "$out" ci "$base" HEAD)
    [[ $rc -eq 1 ]] && grep -qF 'AGENTS.md: it is 32769 bytes' "$out.err" \
        && pass "agents-md-size: ci refuses a range that leaves AGENTS.md at 32769 bytes" \
        || fail "agents-md-size: ci refuses a range that leaves AGENTS.md at 32769 bytes — exit $rc: $(cat "$out.err")"
    # pre-push over the same commit refuses too.
    sha=$("${g[@]}" rev-parse HEAD)
    rc=$(cd "$repo" && GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 AGENT_CHECKS_LOG=off \
        AGENT_CHECKS_DATED_PHRASING_MODULES="$TEST_DIR/ac-size-no-modules" \
        bash "$REPO_ROOT/templates/agent-checks/agent-checks" pre-push origin https://example.com/r.git \
        <<< "refs/heads/feature/x $sha refs/heads/feature/x $base" > "$out.out" 2> "$out.err"; echo $?)
    [[ $rc -eq 1 ]] && grep -qF 'AGENTS.md: it is 32769 bytes' "$out.err" \
        && pass "agents-md-size: pre-push refuses a push that leaves AGENTS.md at 32769 bytes" \
        || fail "agents-md-size: pre-push refuses a push that leaves AGENTS.md at 32769 bytes — exit $rc: $(cat "$out.err")"
    # tree measures the whole tree, so it reports the oversized file.
    rc=$(ac_size_run "$repo" "$out" tree HEAD)
    [[ $rc -eq 1 ]] && pass "agents-md-size: tree reports an oversized AGENTS.md" \
        || fail "agents-md-size: tree reports an oversized AGENTS.md — exit $rc"

    # A change that does not touch AGENTS.md passes although it is oversized.
    local over=$sha
    echo '# Example' > "$repo/README.md"
    mkdir -p "$repo/docs"
    ac_size_file "$repo/docs/AGENTS.md" 40000
    "${g[@]}" add README.md docs/AGENTS.md
    "${g[@]}" commit -q -m "unrelated change"
    rc=$(ac_size_run "$repo" "$out" ci "$over" HEAD)
    [[ $rc -eq 0 ]] && pass "agents-md-size: a change not touching the root AGENTS.md passes while it is oversized (a nested AGENTS.md is not measured)" \
        || fail "agents-md-size: a change not touching the root AGENTS.md passes while it is oversized — exit $rc: $(cat "$out.err")"

    # Shrinking it back to the limit passes, even though the range's earlier
    # commit was oversized: the check reads the head's content.
    ac_size_file "$repo/AGENTS.md" 32768
    "${g[@]}" add AGENTS.md
    "${g[@]}" commit -q -m "trim AGENTS.md"
    rc=$(ac_size_run "$repo" "$out" ci "$base" HEAD)
    [[ $rc -eq 0 ]] && pass "agents-md-size: ci passes a range whose head leaves AGENTS.md at exactly 32768 bytes" \
        || fail "agents-md-size: ci passes a range whose head leaves AGENTS.md at exactly 32768 bytes — exit $rc: $(cat "$out.err")"

    # This repo's own AGENTS.md (generated; the stub build) is under the limit.
    local own
    own=$(wc -c < "$REPO_ROOT/AGENTS.md")
    (( own <= 32768 )) && pass "agents-md-size: this repo's generated AGENTS.md is $own bytes, within the limit" \
        || fail "agents-md-size: this repo's generated AGENTS.md is $own bytes, over 32768"
}

# claude-md-pointer: the root CLAUDE.md stays a pointer to AGENTS.md. An ADDED
# heading, list item or code fence line is refused in every event; @ imports,
# HTML comments, blank lines and plain sentences pass; existing lines are never
# judged; with no root AGENTS.md, or for a nested CLAUDE.md, nothing is judged.
test_agent_checks_claude_md_pointer() {
    echo ""
    echo "=== Test: agent-checks claude-md-pointer (added heading, list or fence in CLAUDE.md refuses) ==="
    local repo="$TEST_DIR/ac-cmp" out="$TEST_DIR/ac-cmp-run" base rc sha label want content
    local -a g=(git -C "$repo" -c user.name=Example -c user.email=agent@example.com -c commit.gpgsign=false)
    git init -q -b main "$repo"
    printf '# Agents\n' > "$repo/AGENTS.md"
    printf '@AGENTS.md\n' > "$repo/CLAUDE.md"
    "${g[@]}" add -A
    "${g[@]}" commit -q -m base
    base=$("${g[@]}" rev-parse HEAD)

    # Each case appends one line to the root CLAUDE.md and runs pre-commit.
    while IFS='|' read -r label want content; do
        [[ -n "$label" ]] || continue
        printf '%b\n' "$content" >> "$repo/CLAUDE.md"
        "${g[@]}" add CLAUDE.md
        rc=$(ac_size_run "$repo" "$out" pre-commit)
        if [[ "$want" == refuse ]]; then
            if [[ $rc -eq 1 ]] && grep -qF 'CLAUDE.md`: put instructions in `AGENTS.md`. `CLAUDE.md` only imports it.' "$out.err"; then
                pass "agent-checks claude-md-pointer: pre-commit refuses $label"
            else
                fail "agent-checks claude-md-pointer: pre-commit refuses $label - exit $rc: $(cat "$out.err")"
            fi
        else
            if [[ $rc -eq 0 ]]; then
                pass "agent-checks claude-md-pointer: pre-commit passes $label"
            else
                fail "agent-checks claude-md-pointer: pre-commit passes $label - exit $rc: $(cat "$out.err")"
            fi
        fi
        "${g[@]}" reset -q --hard "$base"
    done <<'CASES'
an added heading|refuse|# Rules
an added deeper heading|refuse|  ### Rules
an added dash list item|refuse|- always run tests
an added star list item|refuse|* always run tests
an added numbered list item|refuse|1. run tests
an added code fence|refuse|```bash
an added tilde fence|refuse|~~~
an @ import line|pass|@docs/more.md
an HTML comment|pass|<!-- Managed by the sync -->
a blank line|pass|
a plain pointer sentence|pass|Instructions live in AGENTS.md.
a hash with no space|pass|#hashtag
a horizontal rule|pass|---
CASES

    # No root AGENTS.md: nothing is judged.
    "${g[@]}" rm -q --cached AGENTS.md
    printf '# Rules\n- x\n' >> "$repo/CLAUDE.md"
    "${g[@]}" add CLAUDE.md
    rc=$(ac_size_run "$repo" "$out" pre-commit)
    [[ $rc -eq 0 ]] && pass "agent-checks claude-md-pointer: no root AGENTS.md passes" \
        || fail "agent-checks claude-md-pointer: no root AGENTS.md passes - exit $rc: $(cat "$out.err")"
    "${g[@]}" reset -q --hard "$base"

    # A nested CLAUDE.md is not inspected.
    mkdir -p "$repo/sub"
    printf '# Sub\n- x\n' > "$repo/sub/CLAUDE.md"
    "${g[@]}" add sub/CLAUDE.md
    rc=$(ac_size_run "$repo" "$out" pre-commit)
    [[ $rc -eq 0 ]] && pass "agent-checks claude-md-pointer: a nested CLAUDE.md passes" \
        || fail "agent-checks claude-md-pointer: a nested CLAUDE.md passes - exit $rc: $(cat "$out.err")"
    "${g[@]}" reset -q --hard "$base"

    # An existing heading is never judged; an added pointer line next to it passes.
    printf '# Old heading\n@AGENTS.md\n' > "$repo/CLAUDE.md"
    "${g[@]}" add CLAUDE.md
    "${g[@]}" commit -q -m "existing heading"
    local with_heading
    with_heading=$("${g[@]}" rev-parse HEAD)
    printf 'Pointer only.\n' >> "$repo/CLAUDE.md"
    "${g[@]}" add CLAUDE.md
    rc=$(ac_size_run "$repo" "$out" pre-commit)
    [[ $rc -eq 0 ]] && pass "agent-checks claude-md-pointer: an existing heading is not judged" \
        || fail "agent-checks claude-md-pointer: an existing heading is not judged - exit $rc: $(cat "$out.err")"
    "${g[@]}" reset -q --hard "$with_heading"
    rc=$(ac_size_run "$repo" "$out" tree)
    [[ $rc -eq 0 ]] && pass "agent-checks claude-md-pointer: tree judges no existing line" \
        || fail "agent-checks claude-md-pointer: tree judges no existing line - exit $rc: $(cat "$out.err")"

    # ci and pre-push judge the commits' added lines.
    "${g[@]}" reset -q --hard "$base"
    printf '## Rules\n' >> "$repo/CLAUDE.md"
    "${g[@]}" add CLAUDE.md
    "${g[@]}" commit -q -m "add heading"
    sha=$("${g[@]}" rev-parse HEAD)
    rc=$(ac_size_run "$repo" "$out" ci "$base" "$sha")
    [[ $rc -eq 1 ]] && grep -qF 'put instructions in `AGENTS.md`' "$out.err" \
        && pass "agent-checks claude-md-pointer: ci refuses a range that adds a heading" \
        || fail "agent-checks claude-md-pointer: ci refuses a range that adds a heading - exit $rc: $(cat "$out.err")"
    rc=0
    (cd "$repo" && env -u GITHUB_ACTIONS GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 AGENT_CHECKS_LOG=off \
        AGENT_CHECKS_DATED_PHRASING_MODULES="$TEST_DIR/ac-size-no-modules" \
        bash "$REPO_ROOT/templates/agent-checks/agent-checks" pre-push origin https://example.com/r.git \
        <<< "refs/heads/work $sha refs/heads/work $base") > "$out.out" 2> "$out.err" || rc=$?
    [[ $rc -eq 1 ]] && grep -qF 'put instructions in `AGENTS.md`' "$out.err" \
        && pass "agent-checks claude-md-pointer: pre-push refuses a push that adds a heading" \
        || fail "agent-checks claude-md-pointer: pre-push refuses a push that adds a heading - exit $rc: $(cat "$out.err")"

    # This repo's own CLAUDE.md passes the check over its whole history range.
    if [[ -f "$REPO_ROOT/CLAUDE.md" && -f "$REPO_ROOT/AGENTS.md" ]]; then
        if ! grep -qE '^ {0,3}(#{1,6}([[:space:]]|$)|([-*+]|[0-9]{1,9}[.)])([[:space:]]|$)|```|~~~)' "$REPO_ROOT/CLAUDE.md"; then
            pass "agent-checks claude-md-pointer: this repo's own CLAUDE.md is a pointer"
        else
            fail "agent-checks claude-md-pointer: this repo's own CLAUDE.md holds a heading, list or fence line"
        fi
    fi
}

test_agent_checks_ci_annotation() {
    echo ""
    echo "=== Test: in CI a refusal is an ::error annotation titled with the check id ==="
    local repo="$TEST_DIR/ac-annot" out="$TEST_DIR/ac-annot-run" rc
    git init -q -b main "$repo"
    git -C "$repo" -c user.name=Example -c user.email=agent@example.com -c commit.gpgsign=false commit -q --allow-empty -m base
    printf 'EXAMPLE=1\n' > "$repo/.env"
    git -C "$repo" add -f .env
    rc=0
    (cd "$repo" && GITHUB_ACTIONS=true GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 AGENT_CHECKS_LOG=off \
        AGENT_CHECKS_DATED_PHRASING_MODULES="$TEST_DIR/ac-size-no-modules" \
        bash "$REPO_ROOT/templates/agent-checks/agent-checks" pre-commit) \
        > "$out.out" 2> "$out.err" < /dev/null || rc=$?
    if [[ $rc -eq 1 ]] && grep -qF '::error title=agent-checks secret-file::agent-checks: .env: looks like a secret' "$out.err"; then
        pass "agent-checks (CI): a refusal prints ::error title=agent-checks <id>::"
    else
        fail "agent-checks (CI): a refusal prints ::error title=agent-checks <id>:: — exit $rc: $(cat "$out.err")"
    fi
    rc=0
    (cd "$repo" && env -u GITHUB_ACTIONS GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 AGENT_CHECKS_LOG=off \
        AGENT_CHECKS_DATED_PHRASING_MODULES="$TEST_DIR/ac-size-no-modules" \
        bash "$REPO_ROOT/templates/agent-checks/agent-checks" pre-commit) \
        > "$out.out" 2> "$out.err" < /dev/null || rc=$?
    if [[ $rc -eq 1 ]] && grep -qF 'agent-checks: .env: looks like a secret' "$out.err" && ! grep -qF '::error' "$out.err"; then
        pass "agent-checks (CI): outside GitHub Actions the refusal has no ::error line"
    else
        fail "agent-checks (CI): outside GitHub Actions the refusal has no ::error line — exit $rc: $(cat "$out.err")"
    fi
}

# The sync never reaches this repo (SYNC_SELF_REPO), so it carries its own
# copies, by hand: the runner and its dated-phrasing files must stay
# byte-identical to the templates the fleet receives, and the guard is
# registered straight from the template.
test_self_agent_checks() {
    echo ""
    echo "=== Test: this repo runs the same agent-checks it delivers ==="
    if cmp -s "$REPO_ROOT/.githooks/agent-checks" "$REPO_ROOT/templates/agent-checks/agent-checks"; then
        pass "self agent-checks: .githooks/agent-checks matches templates/agent-checks/agent-checks"
    else
        fail "self agent-checks: .githooks/agent-checks matches templates/agent-checks/agent-checks — copy the template over it"
    fi
    local f
    for f in dated-phrasing.js dated-phrasing-allowlist.txt dated-phrasing/package.json dated-phrasing/package-lock.json; do
        if cmp -s "$REPO_ROOT/.githooks/$f" "$REPO_ROOT/templates/agent-checks/$f"; then
            pass "self agent-checks: .githooks/$f matches templates/agent-checks/$f"
        else
            fail "self agent-checks: .githooks/$f matches templates/agent-checks/$f — copy the template over it"
        fi
    done
    if grep -qF 'bash .githooks/agent-checks ci' "$REPO_ROOT/.github/workflows/agent-checks.yml" 2>/dev/null; then
        pass "self agent-checks: a workflow runs the runner in CI"
    else
        fail "self agent-checks: a workflow runs the runner in CI"
    fi
    if cmp -s "$REPO_ROOT/.githooks/privacy-comment-scan.py" "$REPO_ROOT/templates/privacy-comment-alert/privacy-comment-scan.py"; then
        pass "self agent-checks: .githooks/privacy-comment-scan.py matches its template"
    else
        fail "self agent-checks: .githooks/privacy-comment-scan.py matches its template — copy the template over it"
    fi
    if grep -qF 'templates/agent-checks/agent-checks-guard.sh' "$REPO_ROOT/.claude/settings.json"; then
        pass "self agent-checks: the guard is registered from the template"
    else
        fail "self agent-checks: the guard is registered from the template"
    fi
}

test_agent_check_lane_cases() {
    echo ""
    echo "=== Test: the agent-checks case table holds against the template runner ==="
    local log="$TEST_DIR/agent-check-lane-cases.log" rc=0
    python3 "$REPO_ROOT/scripts/agent_check_lane.py" cases \
        --runner "$REPO_ROOT/templates/agent-checks/agent-checks" > "$log" 2>&1 || rc=$?
    if [[ $rc -eq 0 ]]; then
        pass "agent-check lane: every case in test/fixtures/agent-checks-cases.jsonl holds ($(tail -1 "$log"))"
    else
        fail "agent-check lane: every case in test/fixtures/agent-checks-cases.jsonl holds — exit $rc: $(grep '^FAIL' "$log" | tr '\n' ' ')"
    fi
}

# The lane script's own unit tests, run as group_codex_cloud runs its modules:
# unittest's real count goes into PASS, so a module that discovers nothing
# cannot pass. The fleet-scan tests skip without mikefarah yq; CI's suite job
# installs it, so under CI a skip is a failure rather than a quiet gap.
test_agent_check_lane_module() {
    echo ""
    echo "=== Test: scripts/agent_check_lane.py unit tests ==="
    local count_file="$TEST_DIR/agent-check-lane-count" rc=0 passed=0 skipped=0
    python3 - "$SCRIPT_DIR" "$count_file" <<'PY' || rc=$?
import pathlib
import sys
import unittest

suite = unittest.TestLoader().discover(sys.argv[1], pattern="test_agent_check_lane.py")
result = unittest.TextTestRunner(verbosity=2).run(suite)
passed = result.testsRun - len(result.skipped) - len(result.expectedFailures)
pathlib.Path(sys.argv[2]).write_text(f"{passed} {len(result.skipped)}\n", encoding="ascii")
sys.exit(0 if result.wasSuccessful() else 1)
PY
    if [[ -s "$count_file" ]]; then read -r passed skipped < "$count_file"; fi
    if [[ $rc -ne 0 ]]; then
        fail "agent-check lane: unit tests failed (exit $rc)"
    elif (( passed == 0 )); then
        fail "agent-check lane: test/test_agent_check_lane.py ran zero tests"
    elif [[ "${CI:-}" == true ]] && (( skipped > 0 )); then
        fail "agent-check lane: $skipped unit test(s) skipped under CI, where yq is installed"
    else
        PASS=$((PASS + passed))
        echo "  agent-check lane: $passed unit test(s) passed, $skipped skipped"
    fi
}
