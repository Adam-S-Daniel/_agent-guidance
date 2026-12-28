# shellcheck shell=bash
# The github_write_marker group's tests, sourced by test/run-tests.sh, which owns the
# fixtures, helpers and globals they use. Split out of run-tests.sh by
# scripts/split-run-tests.py (#757 H9); the group's run order is its
# GROUP_github_write_marker array in run-tests.sh.

# ── github-write-marker.sh: an agent's GitHub write carries the marker ─────
#
# A PreToolUse hook: hook JSON on stdin, exit 0 allows, exit 2 blocks. Every
# leg feeds a literal event and checks the exit code, so nothing here touches
# the network or a real `gh`. The `--body-file` legs point at files in this
# test's own temp dir, passed as absolute paths, so `cwd` cannot leak in.
# AGENT_NAME is pinned empty so the block message's footer is the Claude Code
# one whatever the invoking shell exports. The privacy denylist and the
# machine identity are pinned too (GWM_DENYLIST, GWM_USER, GWM_HOST; none by
# default), and GITHUB_ACTIONS is unset (under it the identity check is off),
# so no leg depends on the machine or CI the suite runs on. See
# docs/decisions/0023.
test_github_write_marker_hook() {
    echo ""
    echo "TEST: github-write-marker.sh (an agent's GitHub write carries the marker)"

    local d="$TEST_DIR/githubwritemarker"
    rm -rf "$d"
    mkdir -p "$d"
    local GWM_HOOK="$REPO_ROOT/.claude/hooks/github-write-marker.sh"
    local mark='<sub>🤖 Written by Claude Code on behalf of @Adam-S-Daniel</sub>'
    printf 'Body text.\n\n%s\n' "$mark" > "$d/marked.md"
    printf 'Body text with no marker.\n' > "$d/unmarked.md"

    # <expected rc> <label> <event json> — runs the hook and compares its exit
    # code. stderr is kept per leg for the message assertions below.
    local n=0
    gwm() {
        local want="$1" label="$2" event="$3" rc=0
        n=$((n + 1))
        printf '%s' "$event" | env -u GITHUB_ACTIONS AGENT_NAME= \
            PRIVACY_DENYLIST_FILE="${GWM_DENYLIST:-$d/no-denylist.txt}" \
            AGENT_CHECKS_LOCAL_USER="${GWM_USER:-}" \
            AGENT_CHECKS_LOCAL_HOST="${GWM_HOST:-}" \
            bash "$GWM_HOOK" > "$d/out-$n" 2> "$d/err-$n" || rc=$?
        if [[ "$rc" == "$want" ]]; then
            pass "github-write-marker: $label exits $want"
        else
            fail "github-write-marker: $label exits $want — got $rc: $(tr '\n' ' ' < "$d/err-$n")"
        fi
    }

    # ── Blocked: exit 2 ──
    gwm 2 "unmarked gh issue comment" \
        '{"tool_name":"Bash","tool_input":{"command":"gh issue comment 5 --body \"Looks good.\""}}'
    assert_contains "$d/err-$n" "$mark" \
        "github-write-marker: the block message names the exact footer line"
    assert_contains "$d/err-$n" "retry" \
        "github-write-marker: the block message tells the agent to retry"
    gwm 2 "unmarked gh pr create" \
        '{"tool_name":"Bash","tool_input":{"command":"gh pr create --title T --body \"Adds a thing.\""}}'
    gwm 2 "gh pr create whose --body-file lacks the marker" \
        "{\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"gh pr create --title T --body-file $d/unmarked.md\"}}"
    gwm 2 "unmarked gh api POST to a comments endpoint" \
        '{"tool_name":"Bash","tool_input":{"command":"gh api -X POST repos/o/r/issues/5/comments -f body=hi"}}'
    gwm 2 "unmarked MCP add_issue_comment (mcp__github__)" \
        '{"tool_name":"mcp__github__add_issue_comment","tool_input":{"owner":"o","repo":"r","issue_number":5,"body":"Done."}}'
    gwm 2 "unmarked MCP add_issue_comment (mcp__claude_ai_github-mcp__)" \
        '{"tool_name":"mcp__claude_ai_github-mcp__add_issue_comment","tool_input":{"owner":"o","repo":"r","issue_number":5,"body":"Done."}}'
    gwm 2 "MCP review with event APPROVE, even marked" \
        '{"tool_name":"mcp__github__pull_request_review_write","tool_input":{"method":"create","event":"APPROVE","body":"LGTM <sub>🤖 Written by Claude Code on behalf of @Adam-S-Daniel</sub>"}}'
    assert_contains "$d/err-$n" "never submits an APPROVE review" \
        "github-write-marker: the APPROVE block says why"
    gwm 2 "MCP review with event approve (lower case)" \
        '{"tool_name":"mcp__claude_ai_github-mcp__pull_request_review_write","tool_input":{"method":"submit_pending","event":"approve"}}'
    gwm 2 "gh pr review --approve" \
        '{"tool_name":"Bash","tool_input":{"command":"gh pr review 7 --approve"}}'
    gwm 2 "gh pr review -a" \
        '{"tool_name":"Bash","tool_input":{"command":"gh pr review 7 -a -b \"ok\""}}'

    # ── Allowed: exit 0 ──
    gwm 0 "marked gh issue comment" \
        '{"tool_name":"Bash","tool_input":{"command":"gh issue comment 5 --body \"Looks good.\n\n<sub>🤖 Written by Claude Code on behalf of @Adam-S-Daniel</sub>\""}}'
    gwm 0 "marked gh pr create" \
        '{"tool_name":"Bash","tool_input":{"command":"gh pr create --title T --body \"Adds a thing.\n\n<sub>🤖 Written by Claude Code on behalf of @Adam-S-Daniel</sub>\""}}'
    gwm 0 "gh pr create whose --body-file carries the marker" \
        "{\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"gh pr create --title T --body-file $d/marked.md\"}}"
    gwm 0 "gh api POST whose body=@file carries the marker" \
        "{\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"gh api -X POST repos/o/r/issues/5/comments -F body=@$d/marked.md\"}}"
    gwm 0 "marked MCP add_issue_comment (mcp__github__)" \
        '{"tool_name":"mcp__github__add_issue_comment","tool_input":{"body":"Done.\n\n<sub>🤖 Written by Claude Code on behalf of @Adam-S-Daniel</sub>"}}'
    gwm 0 "marked MCP add_issue_comment (mcp__claude_ai_github-mcp__)" \
        '{"tool_name":"mcp__claude_ai_github-mcp__add_issue_comment","tool_input":{"body":"Done.\n\n<sub>🤖 Written by Codex on behalf of @Adam-S-Daniel</sub>"}}'
    gwm 0 "marked MCP COMMENT review" \
        '{"tool_name":"mcp__github__pull_request_review_write","tool_input":{"method":"create","event":"COMMENT","body":"Notes. <sub>🤖 Written by Claude Code on behalf of @Adam-S-Daniel</sub>"}}'
    gwm 0 "MCP issue_write with labels only" \
        '{"tool_name":"mcp__github__issue_write","tool_input":{"method":"update","owner":"o","repo":"r","issue_number":5,"labels":["agent-authored"]}}'
    gwm 0 "gh issue edit --add-label (no body)" \
        '{"tool_name":"Bash","tool_input":{"command":"gh issue edit 5 --add-label agent-authored"}}'
    gwm 0 "gh pr view 1" \
        '{"tool_name":"Bash","tool_input":{"command":"gh pr view 1"}}'
    gwm 0 "a non-GitHub Bash command" \
        '{"tool_name":"Bash","tool_input":{"command":"ls -la /tmp"}}'
    gwm 0 "an unrelated MCP tool with an unmarked body" \
        '{"tool_name":"mcp__github__get_issue","tool_input":{"body":"Done."}}'
    # Malformed input carries `gh` so it gets past the fast path and reaches
    # the JSON parse, which is the arm under test.
    gwm 0 "malformed JSON" \
        '{"tool_name":"Bash","tool_input":{"command":"gh issue comment 5 --body'
    assert_contains "$d/err-$n" "WARNING" \
        "github-write-marker: malformed input is allowed with a stderr warning"

    # ── Tokenized Bash checks ──
    # <expected rc> <label> <command> [cwd] — the same as gwm, but the event
    # JSON is built by json.dumps, so a command can carry quotes, `$` and
    # newlines verbatim.
    gwmc() {
        local want="$1" label="$2" command="$3" cwd="${4:-}" event
        event="$(python3 -c 'import json, sys
ev = {"tool_name": "Bash", "tool_input": {"command": sys.argv[1]}}
if sys.argv[2]:
    ev["cwd"] = sys.argv[2]
print(json.dumps(ev))' "$command" "$cwd")"
        gwm "$want" "$label" "$event"
    }
    printf 'Body text.\n\n%s\n' "$mark" > "$HOME/gwm-marked.md"
    local nl=$'\n'

    # A body-file path built from a variable is expanded before it is read.
    gwmc 0 "--body-file \"\$S/...\" with S assigned earlier in the command" \
        'S='"$d"'; gh pr edit 320 --body-file "$S/marked.md"' "$d"
    gwmc 0 "--body-file \"\${S}/...\" with S as a prefix assignment" \
        'S='"$d"' gh pr edit 320 --body-file "${S}/marked.md"'
    gwmc 0 "--body-file with an exported variable" \
        'export S='"$d"' && gh pr edit 320 --body-file "$S/marked.md"'
    gwmc 0 "--body-file \"\$HOME/...\"" \
        'gh pr edit 320 --body-file "$HOME/gwm-marked.md"'
    gwmc 0 "--body-file ~/..." \
        'gh pr edit 320 --body-file ~/gwm-marked.md'
    gwmc 2 "--body-file under an unset variable" \
        'gh pr edit 320 --body-file "$UNSET_GWM_VAR/b.md"'
    assert_contains "$d/err-$n" '$UNSET_GWM_VAR/b.md' \
        "github-write-marker: the unresolved-variable block names the path"
    assert_contains "$d/err-$n" "literal path" \
        "github-write-marker: the unresolved-variable block asks for a literal path"
    gwmc 2 "--body-file naming a missing file" \
        "gh pr edit 320 --body-file $d/missing.md"
    assert_contains "$d/err-$n" "$d/missing.md" \
        "github-write-marker: the unreadable-file block names the path"

    # gh text inside an argument is not a GitHub write.
    gwmc 0 "python3 -c with a gh string argument" \
        "python3 -c 'import json,sys; print(sys.argv[1])' \"gh pr edit 320 --body-file x\""
    gwmc 0 "echo of a gh issue comment string" \
        'echo "gh issue comment 5 --body hi"'
    gwmc 0 "grep for a gh pr create string" \
        'grep -n "gh pr create" file'

    # gh in command position after an operator, prefix or wrapper still is.
    gwmc 2 "gh pr comment after &&" \
        'cd x && gh pr comment 1 --body hi'
    gwmc 2 "gh issue comment after an assignment prefix" \
        'FOO=1 gh issue comment 1 --body hi'
    gwmc 2 "gh pr review --approve after ;" \
        'true; gh pr review 3 --approve'
    assert_contains "$d/err-$n" "never submits an APPROVE review" \
        "github-write-marker: an approve after ; is blocked as an approval"
    gwmc 2 "gh pr create inside an unquoted \$(...)" \
        'url=$(gh pr create --title T --body hi)'
    gwmc 2 "gh pr create inside a quoted \$(...)" \
        'echo "$(gh pr create --title T --body hi)"'
    gwmc 2 "gh pr comment inside bash -c" \
        'bash -c "gh pr comment 1 --body hi"'
    gwmc 2 "unbalanced quote falls back to the regex check" \
        "gh issue comment 5 --body it's broken"

    # Heredocs: the body is cut out before tokenizing, and the gh segment
    # around or after it is still seen.
    gwmc 0 "heredoc gh pr create carrying the marker" \
        "gh pr create --title T --body-file - <<'EOF'${nl}It's a body.${nl}${nl}${mark}${nl}EOF"
    gwmc 2 "heredoc gh pr create without the marker" \
        "gh pr create --title T --body-file - <<'EOF'${nl}It's a body.${nl}EOF"
    assert_contains "$d/err-$n" "stdin" \
        "github-write-marker: the heredoc block says the body comes from stdin"
    gwmc 2 "unmarked gh pr comment after a heredoc" \
        "cat <<'EOF' > notes.txt${nl}It's a note; gh is mentioned.${nl}EOF${nl}gh pr comment 1 --body hi"

    # ── Privacy denylist: a personal detail never reaches GitHub ──
    # The terms are made up; the block message must name the field and the
    # pattern number and never the term or the pattern.
    printf '# a comment line\nzebrafinch\nsecret-place-[0-9]+\n' > "$d/denylist.txt"
    printf 'Body about zebrafinch.\n\n%s\n' "$mark" > "$d/denied-body.md"
    local GWM_DENYLIST="$d/denylist.txt" GWM_USER=exampleuser GWM_HOST=examplebox
    # <label> — no output file holds a denylisted term or pattern.
    gwm_quiet() {
        if grep -qiE 'zebrafinch|secret-place|exampleuser|examplebox' "$d/err-$n" "$d/out-$n"; then
            fail "github-write-marker: $1 — the hook's output names the detail"
        else
            pass "github-write-marker: $1 — the hook's output names no detail"
        fi
    }
    gwmc 2 "denylisted term in a gh issue comment body" \
        "gh issue comment 5 --body \"About ZebraFinch. $mark\""
    assert_contains "$d/err-$n" "body" \
        "github-write-marker: the denylist block names the field"
    assert_contains "$d/err-$n" "pattern #1" \
        "github-write-marker: the denylist block names the pattern number"
    gwm_quiet "a denylist block"
    gwmc 2 "denylisted term in a gh pr create title" \
        "gh pr create --title 'Fix zebrafinch' --body \"ok $mark\""
    assert_contains "$d/err-$n" "title" \
        "github-write-marker: a title match names the title"
    gwmc 2 "denylisted term in a gh pr create --head" \
        "gh pr create --title T --head secret-place-42 --body \"ok $mark\""
    assert_contains "$d/err-$n" "pattern #2" \
        "github-write-marker: the pattern number skips comment lines"
    gwm_quiet "a --head block"
    gwmc 2 "denylisted term in a --body-file" \
        "gh pr create --title T --body-file $d/denied-body.md"
    gwmc 2 "denylisted term in a heredoc read from stdin" \
        "gh pr create --title T --body-file - <<'EOF'${nl}About zebrafinch.${nl}${mark}${nl}EOF"
    gwmc 2 "denylisted term in a \$(cat <<EOF) body" \
        "gh pr create --title T --body \"\$(cat <<'EOF'${nl}About zebrafinch.${nl}${mark}${nl}EOF${nl})\""
    gwmc 2 "denylisted term in a gh issue close --comment" \
        "gh issue close 5 --comment 'zebrafinch done'"
    gwmc 2 "denylisted term in a gh api field" \
        "gh api -X POST repos/o/r/git/refs -f ref=refs/heads/zebrafinch -f sha=abc"
    gwmc 2 "denylisted term in a gh api body=@file" \
        "gh api repos/o/r/issues/5/comments -F body=@$d/denied-body.md"
    gwmc 2 "git push <sha>:refs/heads/<denylisted name>" \
        "git push origin 0123abc:refs/heads/zebrafinch-work"
    assert_contains "$d/err-$n" "pushed ref" \
        "github-write-marker: a push block names the pushed ref"
    gwmc 2 "git -C dir push -u origin <denylisted name>" \
        "git -C /tmp push -u origin feature/zebrafinch"
    git init -q -b zebrafinch-local "$d/pushrepo"
    gwmc 2 "git push of a current branch with a denylisted name" \
        "git push -u origin HEAD" "$d/pushrepo"
    assert_contains "$d/err-$n" "pushed branch" \
        "github-write-marker: a current-branch push block names the branch"
    gwmc 2 "the account name in a home-directory path" \
        "gh issue comment 5 --body \"see /home/exampleuser/x $mark\""
    assert_contains "$d/err-$n" "account name" \
        "github-write-marker: an identity block names which identity"
    gwm_quiet "an identity block"
    gwmc 2 "the hostname in a branch name" \
        "git push origin HEAD:examplebox-fix"
    assert_contains "$d/err-$n" "hostname" \
        "github-write-marker: a hostname block says hostname"
    gwm 2 "denylisted term in an MCP create_branch" \
        '{"tool_name":"mcp__github__create_branch","tool_input":{"owner":"o","repo":"r","branch":"zebrafinch-1"}}'
    assert_contains "$d/err-$n" "branch" \
        "github-write-marker: an MCP block names the input key"
    gwm 2 "denylisted term in a marked MCP add_issue_comment" \
        '{"tool_name":"mcp__claude_ai_github-mcp__add_issue_comment","tool_input":{"owner":"o","repo":"r","issue_number":5,"body":"zebrafinch <sub>🤖 Written by Claude Code on behalf of @Adam-S-Daniel</sub>"}}'
    gwm_quiet "an MCP block"

    gwmc 0 "a clean marked comment with the denylist on" \
        "gh issue comment 5 --body \"All clean. $mark\""
    gwmc 0 "the account name outside a home path" \
        "gh issue comment 5 --body \"exampleuser2 and /home/exampleuser2/x $mark\""
    gwmc 0 "a read: gh api -X GET with a denylisted query" \
        "gh api -X GET search/issues -f q=zebrafinch"
    gwmc 0 "a denylisted term outside any GitHub write" \
        "echo zebrafinch"
    gwm 0 "a denylisted term in an MCP read" \
        '{"tool_name":"mcp__github__search_issues","tool_input":{"query":"zebrafinch"}}'
    gwm 0 "a denylisted term in an MCP owner or repo" \
        '{"tool_name":"mcp__github__create_branch","tool_input":{"owner":"zebrafinch","repo":"zebrafinch","branch":"main-2"}}'
    gwmc 0 "git push of a clean branch" \
        "git push -u origin feature/clean"

    printf 'zebrafinch\n[unclosed\n' > "$d/bad-denylist.txt"
    GWM_DENYLIST="$d/bad-denylist.txt"
    gwmc 2 "a valid pattern still blocks beside an invalid one" \
        "gh issue comment 5 --body \"zebrafinch $mark\""
    assert_contains "$d/err-$n" "pattern #2 is not a valid" \
        "github-write-marker: an invalid pattern is named by number"
    gwm_quiet "an invalid-pattern warning"

    # No denylist file (a cloud session): identity names only, never a failure.
    GWM_DENYLIST="$d/no-denylist.txt"
    gwmc 0 "no denylist file: a clean write passes" \
        "gh issue comment 5 --body \"zebrafinch $mark\""
    gwmc 2 "no denylist file: the hostname is still checked" \
        "gh issue comment 5 --body \"from examplebox $mark\""
    local rc_ci=0
    python3 -c 'import json,sys; print(json.dumps({"tool_name":"Bash","tool_input":{"command":sys.argv[1]}}))' \
        "gh issue comment 5 --body \"from examplebox $mark\"" \
        | env GITHUB_ACTIONS=true PRIVACY_DENYLIST_FILE="$d/no-denylist.txt" \
            AGENT_CHECKS_LOCAL_USER=exampleuser AGENT_CHECKS_LOCAL_HOST=examplebox \
            bash "$GWM_HOOK" > /dev/null 2>&1 || rc_ci=$?
    if [[ "$rc_ci" == 0 ]]; then
        pass "github-write-marker: under GITHUB_ACTIONS=true the identity names are not checked"
    else
        fail "github-write-marker: under GITHUB_ACTIONS=true the identity names are not checked — rc $rc_ci"
    fi
    GWM_USER=root GWM_HOST=vm
    gwmc 0 "generic identity names are not checked" \
        "gh issue comment 5 --body \"/home/root/vm $mark\""
    GWM_USER= GWM_HOST=ubuntu
    gwmc 0 "a stock hostname (ubuntu) is not checked, so ubuntu-latest passes" \
        "gh issue comment 5 --body \"runs on ubuntu-latest $mark\""
    GWM_USER= GWM_HOST=examplebox
    gwmc 2 "a non-stock hostname is still checked" \
        "gh issue comment 5 --body \"runs on examplebox $mark\""

    # ── Codex runs the same script as a plugin hook ──
    GWM_USER= GWM_HOST= GWM_DENYLIST="$d/denylist.txt"
    gwm 2 "a Codex shell event with the command as a list of words" \
        '{"tool_name":"Bash","tool_input":{"command":["gh","issue","comment","5","--body","zebrafinch"]}}'
    gwm 2 "a Codex exec_command event" \
        '{"tool_name":"exec_command","tool_input":{"cmd":"gh pr comment 1 --body hi"}}'
    local codex_mark='<sub>🤖 Written by Codex on behalf of @Adam-S-Daniel</sub>'
    local rc=0
    printf '%s' '{"tool_name":"Bash","transcript_path":"/home/example/.codex/sessions/s.jsonl","tool_input":{"command":"gh pr comment 1 --body hi"}}' \
        | env -u AGENT_NAME PRIVACY_DENYLIST_FILE="$d/no-denylist.txt" \
            AGENT_CHECKS_LOCAL_USER= AGENT_CHECKS_LOCAL_HOST= \
            bash "$GWM_HOOK" > /dev/null 2> "$d/err-codex" || rc=$?
    if [[ "$rc" == 2 ]] && grep -qF -- "$codex_mark" "$d/err-codex"; then
        pass "github-write-marker: a Codex transcript_path gets the Codex footer"
    else
        fail "github-write-marker: a Codex transcript_path gets the Codex footer — rc $rc"
    fi

    unset -f gwm gwmc gwm_quiet
}
