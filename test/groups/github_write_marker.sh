# shellcheck shell=bash
# The github_write_marker group's tests, sourced by test/run-tests.sh, which owns the
# fixtures, helpers and globals they use. The group's run order is its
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
    gwmc 0 "a quoted heredoc whose prose quotes a gh command in backticks" \
        "cat >> notes.md <<'EOF'${nl}Run \`gh pr create --body-file x.md\` next.${nl}EOF"
    gwmc 2 "unmarked gh pr comment after a heredoc" \
        "cat <<'EOF' > notes.txt${nl}It's a note; gh is mentioned.${nl}EOF${nl}gh pr comment 1 --body hi"

    # ── Closing, reopening and merging with text; GitHub in capitals ──
    gwmc 2 "unmarked gh issue close --comment" \
        'gh issue close 5 --comment "Done."'
    gwmc 2 "unmarked gh issue close -c" \
        'gh issue close 5 -r completed -c "Done."'
    gwmc 2 "unmarked gh pr reopen --comment=" \
        'gh pr reopen 5 --comment="Back."'
    gwmc 2 "unmarked gh pr merge --body" \
        'gh pr merge 5 --merge --body "All good."'
    gwmc 2 "gh pr merge whose --body-file lacks the marker" \
        "gh pr merge 5 --merge --body-file $d/unmarked.md"
    gwmc 2 "unmarked gh issue close --comment in an untokenizable command" \
        "gh issue close 5 --comment it's done"
    gwmc 0 "marked gh issue close --comment" \
        "gh issue close 5 --comment \"Done. $mark\""
    gwmc 0 "marked gh pr merge --body" \
        "gh pr merge 5 --merge --body \"All good. $mark\""
    gwmc 0 "gh issue close with no comment" \
        'gh issue close 5 --reason completed'
    gwmc 0 "gh pr merge with an empty --body" \
        'gh pr merge 5 --squash --body ""'
    gwmc 0 "gh issue close with an empty --comment" \
        'gh issue close 5 --comment ""'
    gwmc 0 "an untokenizable gh pr merge beside another command's -b" \
        "# don't wait${nl}gh pr merge 5 --squash${nl}git checkout -b next"
    gwmc 0 "gh pr merge with no body" \
        'gh pr merge 5 --merge --delete-branch'
    gwm 2 "unmarked MCP add_issue_comment (mcp__GitHub__)" \
        '{"tool_name":"mcp__GitHub__add_issue_comment","tool_input":{"owner":"o","repo":"r","issue_number":5,"body":"Done."}}'
    gwm 0 "marked MCP add_issue_comment (mcp__GitHub__)" \
        "{\"tool_name\":\"mcp__GitHub__add_issue_comment\",\"tool_input\":{\"body\":\"Done. $mark\"}}"
    gwm 0 "an MCP read (mcp__GitHub__) with a body" \
        '{"tool_name":"mcp__GitHub__issue_read","tool_input":{"body":"Done."}}'

    # ── A relative path after cd ──
    mkdir -p "$d/sub" "$d/bare"
    cp "$d/marked.md" "$d/sub/body.md"
    cp "$d/unmarked.md" "$d/body.md"
    gwmc 0 "--body-file relative to a cd in the command" \
        "cd $d/sub && gh pr create --title T --body-file body.md" "$d"
    gwmc 0 "--body-file relative to a relative cd" \
        'cd sub; gh api repos/o/r/issues -X POST -F body=@body.md' "$d"
    gwmc 0 "--body-file ../ after a cd" \
        "cd $d/bare && gh pr edit 5 --body-file ../marked.md" "/"
    gwmc 2 "an unmarked --body-file after a cd" \
        "cd $d && gh pr create --title T --body-file body.md" "$d/sub"
    gwmc 2 "a cd inside ( ) does not outlive it" \
        '(cd sub && ls); gh pr create --title T --body-file body.md' "$d"
    gwmc 0 "a --body-file inside the same ( ) as its cd" \
        '(cd sub && gh pr create --title T --body-file body.md)' "$d"

    gwmc 0 "a path the cd does not reach is read from the hook's cwd" \
        'cd sub && ls; cd - && gh pr comment 5 --body-file marked.md' "$d"
    gwmc 0 "a cd to a folder that does not exist" \
        'cd nowhere 2>/dev/null || true; gh pr comment 5 --body-file marked.md' "$d"

    # ── A body file the same command writes ──
    # None of the written files exists when the hook runs. Each form has an
    # accepted leg and, beside it, the unmarked one that must still block.
    printf '{"body":"Someone said: %s"}\n' "$mark" > "$d/data.json"
    printf '%s\n' "open('made.md', 'w').write('x $mark')" > "$d/gen.py"
    printf '%s\n' "open('made.md', 'w').write('x')" > "$d/genbare.py"
    local post='gh pr edit 5 --body-file new.md' live='gh pr view 5 --json body --jq .body'
    gwmc 0 "sed of a marked file into the body file" \
        "sed 's|Q|B|' marked.md > new.md && $post" "$d"
    gwmc 2 "sed of an unmarked file into the body file" \
        "sed 's|Q|B|' unmarked.md > new.md && $post" "$d"
    gwmc 0 "cat of parts, one of them marked" \
        "cat unmarked.md marked.md > new.md && $post" "$d"
    gwmc 2 "cat of parts, none marked" \
        "cat unmarked.md body.md > new.md && $post" "$d"
    gwmc 0 "cp of a marked file, then an append" \
        "cp marked.md new.md && printf 'more' >> new.md && $post" "$d"
    gwmc 2 "cp of an unmarked file, then an append" \
        "cp unmarked.md new.md && printf 'more' >> new.md && $post" "$d"
    gwmc 2 "a marked copy overwritten with new text" \
        "cp marked.md new.md; echo fresh > new.md; $post" "$d"
    gwmc 0 "a fetched live body posted back" \
        "$live > new.md && $post" "$d"
    gwmc 0 "a fetched live body edited by python" \
        "$live > new.md && python3 - <<'E'${nl}p='new.md'; s=open(p).read(); open(p,'w').write(s+'x')${nl}E${nl}$post" "$d"
    gwmc 0 "a fetched comment body edited by sed" \
        "gh api repos/o/r/issues/comments/9 --jq .body > new.md; sed -i 's/q/b/' new.md; gh api -X PATCH repos/o/r/issues/comments/9 -F body=@new.md" "$d"
    gwmc 2 "a fetched body posted to another item" \
        "$live > new.md && gh issue create --title T --body-file new.md" "$d"
    gwmc 2 "a fetched comment quoted in a reply" \
        "gh api repos/o/r/issues/comments/9 --jq .body | sed 's/^/> /' > new.md; printf 'Fixed.' >> new.md; gh pr comment 5 --body-file new.md" "$d"
    gwmc 2 "a fetched comment quoted inline" \
        'gh pr comment 5 --body "> $(gh api repos/o/r/issues/comments/9 --jq .body) Fixed."' "$d"
    gwmc 2 "a fetched body summarized by a program" \
        "gh pr view 5 --json title,body | python3 -c 'print(1)' > new.md && $post" "$d"
    gwmc 2 "an edit, then an unmarked comment" \
        "$live > new.md && sed -i 's/q/b/' new.md && $post && gh pr comment 5 --body 'Updated.'" "$d"
    gwmc 2 "a traced comment, then an unmarked one" \
        "cat marked.md > new.md; $post; gh issue comment 9 --body-file unmarked.md" "$d"
    gwmc 2 "one section cut from a marked file by sed -n" \
        "sed -n '/A/,/B/p' marked.md > new.md && $post" "$d"
    gwmc 2 "the footer deleted from a marked file by sed" \
        "sed '/Written by/d' marked.md > new.md && $post" "$d"
    gwmc 2 "one line cut from a marked file by awk" \
        "awk 'NR==1' marked.md > new.md && $post" "$d"
    gwmc 0 "cp of a marked file with its errors discarded" \
        "cp marked.md new.md 2>/dev/null; $post" "$d"
    gwmc 2 "a marked copy overwritten by a cp with its errors discarded" \
        "cp marked.md new.md; cp unmarked.md new.md 2>/dev/null; $post" "$d"
    # A chain too long to trace is not accepted, and hides no approval.
    local chain
    chain="cp marked.md a0$(seq 0 1199 | awk '{printf "; cp a%d a%d", $1, $1+1}')"
    gwmc 2 "a chain of copies too long to trace" \
        "$chain; gh pr comment 5 --body-file a1200" "$d"
    gwmc 2 "an approval after that chain" \
        "$chain; gh pr comment 5 --body-file a1200; gh pr review 3 --approve" "$d"
    assert_contains "$d/err-$n" "never submits an APPROVE review" \
        "github-write-marker: the approval is what that block names"
    gwmc 2 "a new body python writes beside a fetched one" \
        "$live > old.md && python3 - <<'E'${nl}s=open('old.md').read(); open('new.md','w').write('fresh')${nl}E${nl}$post" "$d"
    gwmc 2 "a fetched title is not a body" \
        "gh pr view 5 --json title > new.md && $post" "$d"
    gwmc 2 "a fetched list of comments is not a body" \
        "gh api repos/o/r/issues/5/comments --jq '.[].body' > new.md && $post" "$d"
    gwmc 0 "python fills a marked template into the body file" \
        "python3 - <<'E'${nl}open('$d/new.md','w').write(open('$d/marked.md').read())${nl}E${nl}gh pr create --title T --body-file $d/new.md" "$d"
    gwmc 2 "python writes an unmarked body" \
        "python3 - <<'E'${nl}open('$d/new.md','w').write('hi')${nl}E${nl}gh pr create --title T --body-file $d/new.md" "$d"
    gwmc 2 "python reads marked data and writes an unmarked body" \
        "python3 -c \"import json; d=json.load(open('data.json')); open('new.md','w').write(str(len(d)))\" && $post" "$d"
    gwmc 0 "a script whose text holds the marker writes the body file" \
        'cd '"$d"' && python3 gen.py && gh issue create --title T --body-file made.md' "/"
    gwmc 2 "a script whose text holds no marker writes the body file" \
        'cd '"$d"' && python3 genbare.py && gh issue create --title T --body-file made.md' "/"
    gwmc 2 "a heredoc with no marker writes the body file" \
        "cat > new.md <<'EOF'${nl}Plain.${nl}EOF${nl}$post" "$d"
    gwmc 0 "--body \"\$(cat <marked file>)\"" \
        'gh pr comment 5 --body "$(cat marked.md)"' "$d"
    gwmc 2 "--body \"\$(cat <unmarked file>)\"" \
        'gh pr comment 5 --body "$(cat unmarked.md)"' "$d"
    gwmc 0 "an inline body edited from the live one through a variable" \
        "new=\$($live | sed 's/q/b/'); gh issue edit 5 --body \"\$new\"" "$d"
    gwmc 2 "an inline body from an unrelated command" \
        'gh pr comment 5 --body "$(date)"' "$d"

    # Only forms the hook fully understands are followed: any other step
    # between a marked file and the body keeps the block.
    local cut
    for cut in "sed -i '/Written by/d' new.md" "sed -i '\$d' new.md" \
        "truncate -s 5 new.md" "perl -i -ne 'print if \$. < 2' new.md" \
        "sed -i '/written/Id' new.md" "sed -i '\\|sub|d' new.md" \
        "sed -i 'c\\\\gone' new.md" "sed -i -f cut.sed new.md" \
        "sed -i 's/<sub>.*//' new.md" "sed -i 's/^.*\$//' new.md" \
        "head -1 new.md > b.md; mv b.md new.md" "echo fresh | tee new.md" \
        "python3 -c \"open('new.md','w').write('fresh')\"" \
        "true > new.md" ": > new.md" "{ echo a; } > new.md" \
        "sh -c 'echo a > new.md'" "git show x > new.md" "ls | xargs cp -t new.md" \
        "ls | xargs sed -i '\$d'" "sed -i 's/q/b/' *.md; sed -i '\$d' *.md" \
        "sed -i '\$d' n{ew,ot}.md" "f=\$(ls); cp unmarked.md \$f" \
        "find . -name '*.md' -exec sed -i '\$d' {} +" \
        "sed -i 's/@//g' new.md" "sed -i 's/ *🤖.*//' new.md" \
        "sed -i 's/Claude Code.*\$//' new.md" "sed -i 's/<[^>]*>.*//' new.md" \
        "sed -i -E 's/(Written|x).*//' new.md" "sed -i 's/written.*//I' new.md" \
        "O=Adam-S-Daniel; sed -i \"s/\$O/x/g\" new.md" \
        "sed -i \"s/\$(git config user.name)/x/g\" new.md" \
        "sed -i 's/\\<Adam\\>/x/g' new.md" "sed -i '' 's/@//g' new.md" \
        "sed -i 's/x*/_/g' new.md"; do
        gwmc 2 "a marked copy, then: $cut" "cp marked.md new.md; $cut; $post" "$d"
    done
    # These patterns hold a `_`, which no login can, so no owner's marker matches.
    for cut in "sed -i 's/q_q/b/' new.md" "sed -i 's/v1\\.[0-9]*/v2/g' new.md" \
        "sed -i 's/^/> /' new.md" "sed -i 's/(x)/y/' new.md" "sed -i -e 's|q_q|b|g' -e 's/c_c/d/' new.md" \
        "cat new.md" "wc -c new.md" "grep -c x new.md" "head -3 new.md" \
        "echo more >> new.md" "echo more | tee -a new.md" \
        "python3 -c \"print(len(open('new.md').read()))\"" \
        "python3 -c \"s=open('new.md').read(); open('new.md','w').write(s+'x')\"" \
        "mv new.md b.md; cp b.md new.md" "git add -A" "rm -f old.md" "cp other.md elsewhere.md"; do
        gwmc 0 "a marked copy, then: $cut" "cp marked.md new.md; $cut; $post" "$d"
    done
    # A step that may not run does not vouch for the body.
    for cut in "[ -f body.md ] || cp marked.md body.md" \
        "[ ! -f body.md ] && cp marked.md body.md" \
        "if [ ! -f body.md ]; then cp marked.md body.md; fi" \
        "cp -n marked.md body.md" \
        "[ ! -f body.md ] &&${nl}  cp marked.md body.md" \
        "[ ! -f body.md ] && ${nl}  cp marked.md body.md" \
        "LC_ALL=C grep -q TODO body.md && cp marked.md body.md" \
        "rg -q TODO body.md && cp marked.md body.md" \
        "git diff --quiet body.md && cp marked.md body.md" \
        "bash -c '[ ! -f body.md ] && cp marked.md body.md'" \
        "cat > body.md <<'E'${nl}x${nl}E${nl}[ -s body.md ] || cp marked.md body.md" \
        "cp marked.md body.md &" "sleep 1 & cp marked.md body.md" \
        "for i in; do cp marked.md body.md; done"; do
        printf 'plain\n' > "$d/body.md"
        gwmc 2 "a marked copy that may not be made: $cut" \
            "$cut; gh pr edit 5 --body-file body.md" "$d"
    done
    rm -f "$d/body.md"
    gwmc 0 "every step joined to the write by &&" \
        "python3 -c 'print(1)' && test -f marked.md && cp marked.md new.md &&${nl}$post; echo done" "$d"
    gwmc 2 "a later write inside an assignment" \
        "test -f x && cp marked.md new.md && gh auth status; U=\"\$($post)\"" "$d"
    gwmc 2 "a second write after that chain" \
        "test -f x && cp marked.md new.md && $post; gh pr comment 5 --body-file new.md" "$d"
    gwmc 2 "a program that only checks the body" \
        "python3 -c \"import sys; sys.stdout.write(str(open('marked.md').read()==open('unmarked.md').read()))\"; gh pr edit 5 --body-file unmarked.md" "$d"
    local start=$SECONDS
    gwmc 2 "a long sed pattern, then an unmarked comment" \
        "sed -i 's/\\([0-9]\\+\\)\\.\\([0-9]\\+\\)\\.\\([0-9]\\+\\)-\\(rc\\|beta\\)\\.\\([0-9]\\+\\)+\\([a-z0-9]\\+\\)/v\\1\\.\\2\\.\\3\\.\\4\\.\\5/p' x; gh pr comment 5 --body 'no marker'"
    if ((SECONDS - start < 5)); then
        pass "github-write-marker: a long sed pattern is read quickly"
    else
        fail "github-write-marker: a long sed pattern is read quickly — $((SECONDS - start)) s"
    fi
    # A fetched body goes back only to the item it came from.
    gwmc 0 "a fetched body sent back to the same repo's item" \
        "gh pr view 5 -R o/r --json body --jq .body > new.md; gh pr edit 5 --repo o/r --body-file new.md" "$d"
    gwmc 2 "a fetched body sent to the same number in another repo" \
        "gh pr view 5 -R o/r --json body --jq .body > new.md; gh pr edit 5 -R o/z --body-file new.md" "$d"
    gwmc 2 "a fetched comment sent to the same number in another repo" \
        "gh api repos/o/r/issues/comments/9 --jq .body > new.md; gh api -X PATCH repos/o/z/issues/comments/9 -F body=@new.md" "$d"
    gwmc 0 "a fetched body with the flags before the number" \
        "gh pr view --json body --jq .body 5 > new.md; gh pr edit --body-file new.md 5" "$d"
    gwmc 2 "a fetched body sent to two items" \
        "$live > new.md; gh pr edit 5 6 --body-file new.md" "$d"
    gwmc 2 "a fetched body of an unnamed item" \
        "gh pr view --json body --jq .body > new.md; gh pr edit --body-file new.md" "$d"
    gwmc 2 "a fetched body, the variable then set to new text" \
        "b=\$($live); b=\$(date); gh pr edit 5 --body \"\$b\"" "$d"
    gwmc 2 "new text, sent before the variable holds the fetched body" \
        "b=\$(date); gh pr edit 5 --body \"\$b\"; b=\$($live)" "$d"
    gwmc 0 "an empty body where the text cannot be tokenized" \
        "gh issue close 5 --comment \"\" # don't" "$d"
    mkdir -p "$d/two" "$d/real/deep"
    cp "$d/marked.md" "$d/two/marked.md"
    cp "$d/marked.md" "$d/real/up.md"
    ln -s "$d/real/deep" "$d/link"
    printf 'plain\n' > "$d/up.md"
    gwmc 0 "cd - returns to the folder before" \
        "cd two && ls; cd -; cp marked.md new.md; $post" "$d"
    gwmc 0 "a parent folder reached through a symbolic link" \
        "gh pr comment 5 --body-file $d/link/../up.md" "$d"
    gwm 0 "an unmarked MCP read under a mixed-case server name" \
        '{"tool_name":"mcp__GitHub__issue_read","tool_input":{"body":"x"}}'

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
    gwmc 2 "denylisted term in a file the body file is made from" \
        "sed 's/q/b/' $d/denied-body.md > $d/new.md && gh pr edit 5 --body-file $d/new.md"
    printf 'zebrafinch\n' > "$d/plain-denied.md"
    printf '%s\n' "$mark" > "$d/footer.md"
    gwmc 2 "denylisted heredoc text joined to a footer file" \
        "cat > new.md <<'EOF'${nl}About zebrafinch.${nl}EOF${nl}cat footer.md >> new.md; gh pr comment 5 --body-file new.md" "$d"
    gwmc 2 "a denylisted file joined to a footer file" \
        "cp plain-denied.md part.md; cat part.md footer.md > new.md; gh pr comment 5 --body-file new.md" "$d"
    gwmc 2 "a denylisted file a program joins to a footer file" \
        "python3 -c \"open('new.md','w').write(open('plain-denied.md').read()+open('footer.md').read())\"; gh pr comment 5 --body-file new.md" "$d"
    gwmc 2 "a denylisted file beside a footer file inline" \
        'gh pr edit 5 --body "$(cat footer.md) $(cat plain-denied.md)"' "$d"
    gwmc 2 "a denylisted word in a variable beside a footer file" \
        'N=zebrafinch; gh pr edit 5 --body "$N $(cat footer.md)"' "$d"
    local part
    for part in "head -5 plain-denied.md" "sed -n 1p plain-denied.md" \
        "cat plain-den*.md" "cat {plain-denied,body}.md" "tac plain-denied.md" \
        "printf '%s' \"\$(cat plain-denied.md)\"" "sed 's/q/z/' plain-denied.md" \
        "sed '1r plain-denied.md' body.md" "tail -1 < plain-denied.md" \
        "echo zebrafinch" "sed 's/q/zebrafinch/' unmarked.md" "cat <<< zebrafinch" \
        "jq -r .a plain-denied.md"; do
        gwmc 2 "a footer file after: $part" \
            "$part > new.md; cat footer.md >> new.md; gh pr comment 5 --body-file new.md" "$d"
        gwmc 2 "a footer file inline after: $part" \
            "gh pr comment 5 --body \"\$($part) \$(cat footer.md)\"" "$d"
    done
    printf '%s\n' "import sys; print(open('marked.md').read() + sys.argv[1])" > "$d/fill.py"
    for part in "cp marked.md new.md; (echo zebrafinch) | tee -a new.md" \
        "T=zebrafinch; python3 fill.py \"\$T\" > new.md" \
        "T=zebrafinch; python3 -c \"open('new.md','w').write('\$T'+open('footer.md').read())\"" \
        "python3 fill.py \"\$(cat plain-denied.md)\" > new.md" \
        "T=\$(cat plain-denied.md); python3 fill.py \"\$T\" > new.md" \
        "python3 fill.py --notes=plain-denied.md > new.md" \
        "python3 fill.py 'Ran on examplebox' > new.md" \
        "python3 -c \"open('new.md','w').write('Ran on examplebox. '+open('footer.md').read())\"" \
        "python3 -c \"open('new.md','w').write('Log: /home/exampleuser/run.log'+open('footer.md').read())\"" \
        "python3 - <<'E'${nl}open('new.md','w').write('Log: /home/exampleuser/run.log'+open('footer.md').read())${nl}E" \
        "python3 fill.py \"\$(hostname)\" > new.md" \
        "export T=zebrafinch; python3 fill.py x > new.md" \
        "cat > late.py <<'E'${nl}print('zebrafinch')${nl}E${nl}python3 late.py > new.md; cat footer.md >> new.md" \
        "echo /home/exampleuser/run > new.md; cat footer.md >> new.md" \
        "echo on examplebox > new.md; cat footer.md >> new.md"; do
        gwmc 2 "a private detail in: $part" "$part; gh pr comment 5 --body-file new.md" "$d"
    done
    gwmc 2 "the hostname in a variable beside a footer file" \
        'B="Ran on examplebox"; gh pr comment 5 --body "$B $(cat footer.md)"' "$d"
    gwmc 0 "a program that opens its files by full path" \
        "python3 - <<'E'${nl}t=open('$d/footer.md').read(); x='/home/exampleuser/y'; open('$d/new.md','w').write(t)${nl}E${nl}gh pr comment 5 --body-file new.md" "$d"
    gwmc 0 "a program filling a marked file from clean arguments" \
        "T=fine; python3 fill.py \"\$T\" > new.md; gh pr comment 5 --body-file new.md" "$d"
    gwmc 0 "a sed that takes a private detail out" \
        "sed 's/zebrafinch/a bird/' marked.md > new.md; gh pr comment 5 --body-file new.md" "$d"
    gwmc 0 "an unpaired backtick in a sed address before a marked body" \
        "sed -n '/a \` tick/p' notes.md && cat > /tmp/s/-home-exampleuser-repos/body.md <<'EOF'${nl}Use \`x\` here, and one more \`.${nl}$mark${nl}EOF${nl}gh pr create --title t --body-file /tmp/s/-home-exampleuser-repos/body.md"
    gwmc 2 "a denylisted file named by a loop variable" \
        "for f in plain-denied; do cat \$f.md footer.md > new.md; done; gh pr comment 5 --body-file new.md" "$d"
    gwmc 0 "a marked file on disk beside unrelated denylisted text" \
        "grep -c x plain-denied.md; echo zebrafinch; gh pr comment 5 --body-file marked.md" "$d"
    gwmc 0 "a traced body beside unrelated denylisted text" \
        "echo zebrafinch; cp marked.md new.md; gh pr comment 5 --body-file new.md" "$d"
    gwmc 0 "clean text joined to a footer file" \
        "cat > new.md <<'EOF'${nl}All fine in /srv/x.${nl}EOF${nl}cat footer.md >> new.md; gh pr comment 5 --body-file new.md" "$d"
    gwmc 2 "denylisted term in a --body-file relative to a cd" \
        "cd $d && gh pr create --title T --body-file denied-body.md" "/"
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
