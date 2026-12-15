# shellcheck shell=bash
# The memory_home group's tests, sourced by test/run-tests.sh, which owns the
# fixtures, helpers and globals they use. Split out of run-tests.sh by
# scripts/split-run-tests.py (#757 H9); the group's run order is its
# GROUP_memory_home array in run-tests.sh.

# ── memory-home.sh: a memory note names the committed copy of its fact ─────
#
# The subject is a hook that runs on TWO events against files that live
# OUTSIDE every repo, so every leg below pins all three environment variables
# that decide where it looks: CLAUDE_CONFIG_DIR (the notes and the session
# markers), CLAUDE_PROJECT_DIR (the first three clone candidates) and HOME
# (the fourth, `$HOME/repos/<repo>`, and the fallback config dir). HOME is the
# one it is tempting to leave alone and the one that would quietly invalidate
# the fixtures: this machine really does have ~/repos/_agent-guidance, so a run
# that inherited it would resolve a fixture's home against a REAL checkout and
# pass for a reason the fixture never arranged.
#
# `MEMORY.md` is in the fixture on purpose and carries no frontmatter. It is
# the note-shaped file the scan must skip, and skipping it is asserted
# NEGATIVELY — if it were scanned the whole run would print DEGRADED — which is
# why several legs below also assert the absence of that word.
test_memory_home_hook() {
    echo ""
    echo "TEST: memory-home.sh (a memory note names its repo home)"

    local d="$TEST_DIR/memoryhome"
    rm -rf "$d"
    local MH_HOOK="$REPO_ROOT/.claude/hooks/memory-home.sh"
    local MH_CFG="$d/cfg"
    local MH_HOME="$d/home"
    local MH_PROJ="$d/proj"
    local mem="$MH_CFG/projects/-home-x/memory"
    mkdir -p "$mem" "$MH_HOME" "$MH_PROJ/_agent-guidance/docs/decisions"

    # The one clone the fixtures resolve against, and the one file in it.
    : > "$MH_PROJ/_agent-guidance/docs/decisions/0013-real.md"

    # <outfile> <event json> — runs the hook, captures stdout+stderr, records
    # the exit code in MH_RC. Nothing here lets a non-zero code through
    # silently: "always exits 0" is itself one of the claims under test.
    mh() {
        MH_RC=0
        printf '%s' "$2" | env HOME="$MH_HOME" CLAUDE_CONFIG_DIR="$MH_CFG" \
            CLAUDE_PROJECT_DIR="$MH_PROJ" bash "$MH_HOOK" > "$1" 2>&1 || MH_RC=$?
    }
    local MH_RC=0

    local ss='{"session_id":"sess-a","hook_event_name":"SessionStart","source":"startup"}'

    printf -- '---\nname: index\n---\nnot a note\n' > "$mem/MEMORY.md"
    cat > "$mem/homed.md" <<'EOF'
---
name: homed
description: a fact whose durable copy is committed
metadata:
  type: reference
  home: Adam-S-Daniel/_agent-guidance:docs/decisions/0013-real.md
---
body
EOF
    cat > "$mem/person.md" <<'EOF'
---
name: person
description: how the operator likes to be written to
metadata:
  type: user
---
body
EOF

    # 1. CLEAN → SILENT. The anti-nag claim, and the reason this hook can be
    #    left registered: an operator who is greeted by a status line they did
    #    not ask for learns to skim it, and the next real finding goes with it.
    mh "$d/out-clean" "$ss"
    if [[ $MH_RC -eq 0 ]]; then
        pass "memory-home: SessionStart exits 0 on a clean scan"
    else
        fail "memory-home: SessionStart exits 0 on a clean scan — got $MH_RC"
    fi
    if [[ ! -s "$d/out-clean" ]]; then
        pass "memory-home: SessionStart prints NOTHING when every note has a resolvable home"
    else
        fail "memory-home: SessionStart prints NOTHING when every note has a resolvable home — got '$(cat "$d/out-clean")'"
    fi

    # 2. A homeless note is named; the `type: user` note beside it is not.
    cat > "$mem/homeless.md" <<'EOF'
---
name: homeless
description: a fact that lives only here
metadata:
  type: project
---
body
EOF
    mh "$d/out-homeless" "$ss"
    assert_contains "$d/out-homeless" "have no repo home" \
        "memory-home: SessionStart names a homeless note"
    assert_contains "$d/out-homeless" "$mem/homeless.md" \
        "memory-home: the nudge names the note's path"
    assert_contains "$d/out-homeless" "set metadata.home" \
        "memory-home: the nudge says what to set"
    assert_not_contains "$d/out-homeless" "$mem/person.md" \
        "memory-home: a type: user note is exempt"
    assert_not_contains "$d/out-homeless" "$mem/homed.md" \
        "memory-home: a note with a resolvable home is not flagged"
    assert_not_contains "$d/out-homeless" "$mem/MEMORY.md" \
        "memory-home: MEMORY.md is excluded from the scan, not judged as a note"
    assert_not_contains "$d/out-homeless" "DEGRADED" \
        "memory-home: a scan that found something is not a degraded scan"

    # 2a. TOP-LEVEL type: user AND no metadata — the note is exempt.
    cat > "$mem/toplevel-user.md" <<'EOF'
---
name: toplevel-user
description: user note with top-level type, no metadata
type: user
---
body
EOF
    mh "$d/out-toplevel-user" "$ss"
    assert_not_contains "$d/out-toplevel-user" "$mem/toplevel-user.md" \
        "memory-home: a top-level type: user note is exempt (no metadata.home required)"

    # 2b. TOP-LEVEL type: project AND no home — the note is flagged.
    cat > "$mem/toplevel-project.md" <<'EOF'
---
name: toplevel-project
description: project note with top-level type, no metadata
type: project
---
body
EOF
    mh "$d/out-toplevel-project" "$ss"
    assert_contains "$d/out-toplevel-project" "$mem/toplevel-project.md" \
        "memory-home: a top-level type: project note without home is flagged"

    # 2c. TOP-LEVEL type: user BUT metadata.type: project — metadata wins.
    cat > "$mem/toplevel-user-meta-project.md" <<'EOF'
---
name: toplevel-user-meta-project
description: conflicting types - metadata should win
type: user
metadata:
  type: project
---
body
EOF
    mh "$d/out-toplevel-user-meta-project" "$ss"
    assert_contains "$d/out-toplevel-user-meta-project" "$mem/toplevel-user-meta-project.md" \
        "memory-home: metadata.type wins over top-level type field"
    rm -f "$mem/toplevel-user.md" "$mem/toplevel-project.md" "$mem/toplevel-user-meta-project.md"

    # 3. DANGLING: the clone is present, the file it names is not. This is the
    #    promotion that was promised and never made, which a presence check on
    #    `metadata.home` alone cannot see.
    cat > "$mem/dangling.md" <<'EOF'
---
name: dangling
description: home names a file that was never committed
metadata:
  type: project
  home: Adam-S-Daniel/_agent-guidance:docs/decisions/9999-never-written.md
---
body
EOF
    mh "$d/out-dangling" "$ss"
    assert_contains "$d/out-dangling" "$mem/dangling.md" \
        "memory-home: a dangling home is flagged (clone present, path absent)"
    assert_not_contains "$d/out-dangling" "$mem/homed.md" \
        "memory-home: the resolvable home in the same clone still passes"

    # 4. TRUNCATION. Eight more homeless notes, in a second project directory:
    #    ten flagged in total with the two above, so five paths and then
    #    "+5 more". A nudge that pastes thirty paths into context costs more
    #    than the thing it is warning about. The count is asserted alongside
    #    the truncation marker so the arithmetic is checked rather than
    #    assumed — `-home-many` sorts before `-home-x`, so the five shown are
    #    n1..n5 whatever else is flagged.
    local many="$MH_CFG/projects/-home-many/memory"
    mkdir -p "$many"
    local i
    for i in 1 2 3 4 5 6 7 8; do
        printf -- '---\nname: n%s\nmetadata:\n  type: project\n---\nbody\n' "$i" > "$many/n$i.md"
    done
    mh "$d/out-many" "$ss"
    assert_contains "$d/out-many" "memory-home: 10 memory note(s)" \
        "memory-home: the nudge counts every flagged note, not only the listed ones"
    assert_contains "$d/out-many" "+5 more" \
        "memory-home: more than five flagged notes truncate with +K more"
    assert_contains "$d/out-many" "$many/n5.md" \
        "memory-home: the fifth flagged note is still listed"
    assert_not_contains "$d/out-many" "$many/n6.md" \
        "memory-home: the sixth flagged note is folded into +K more"
    rm -rf "$MH_CFG/projects/-home-many"

    # 5. THE MARKER, and the prune. 14 days is the cutoff; the stale marker's
    #    mtime is set with `touch -d` rather than by waiting, so this is a fact
    #    about the file, not about the clock.
    if [[ -f "$MH_CFG/memory-home/sess-a" ]]; then
        pass "memory-home: SessionStart writes a marker for this session"
    else
        fail "memory-home: SessionStart writes a marker for this session — no file at $MH_CFG/memory-home/sess-a"
    fi
    : > "$MH_CFG/memory-home/stale-session"
    touch -d '20 days ago' "$MH_CFG/memory-home/stale-session"
    : > "$MH_CFG/memory-home/recent-session"
    touch -d '3 days ago' "$MH_CFG/memory-home/recent-session"
    mh "$d/out-prune" '{"session_id":"sess-b","hook_event_name":"SessionStart","source":"resume"}'
    if [[ ! -e "$MH_CFG/memory-home/stale-session" ]]; then
        pass "memory-home: a marker older than 14 days is pruned"
    else
        fail "memory-home: a marker older than 14 days is pruned — stale-session survived"
    fi
    if [[ -f "$MH_CFG/memory-home/recent-session" ]]; then
        pass "memory-home: a marker inside 14 days is kept"
    else
        fail "memory-home: a marker inside 14 days is kept — recent-session was pruned"
    fi

    # 6. A session id from stdin becomes a PATH. Anything outside [A-Za-z0-9_-]
    #    is dropped rather than escaped, so no id can walk out of the marker
    #    directory — asserted on the directory's contents, not on the sanitizer.
    mh "$d/out-traversal" '{"session_id":"../../escaped","hook_event_name":"SessionStart","source":"startup"}'
    if [[ ! -e "$MH_CFG/escaped" && ! -e "$MH_CFG/projects/escaped" ]]; then
        pass "memory-home: a traversing session id cannot write outside the marker directory"
    else
        fail "memory-home: a traversing session id wrote outside the marker directory"
    fi

    # ── Stop ───────────────────────────────────────────────────────────────
    #
    # Scoped to THIS session's writes: notes whose mtime is at or after the
    # session's own marker. Everything below sets those mtimes explicitly.
    local stop_open='{"session_id":"sess-stop","hook_event_name":"Stop","stop_hook_active":false}'
    local stop_again='{"session_id":"sess-stop","hook_event_name":"Stop","stop_hook_active":true}'

    mh "$d/out-mark-stop" '{"session_id":"sess-stop","hook_event_name":"SessionStart","source":"startup"}'
    find "$MH_CFG/projects" -name '*.md' -exec touch -d '2 days ago' {} +

    # 7. Everything predates the marker → this session wrote none of it → the
    #    turn ends. The gate is about what THIS session left behind, not about
    #    the backlog the SessionStart nudge already named.
    mh "$d/out-stop-old" "$stop_open"
    if [[ $MH_RC -eq 0 && ! -s "$d/out-stop-old" ]]; then
        pass "memory-home: Stop allows a note whose mtime predates the session marker"
    else
        fail "memory-home: Stop allows a note whose mtime predates the session marker — rc=$MH_RC out='$(cat "$d/out-stop-old")'"
    fi

    # 8. THE BLOCK LANE. Same fixture, one note touched forward.
    touch "$mem/homeless.md"
    mh "$d/out-stop-block" "$stop_open"
    if [[ $MH_RC -eq 0 ]]; then
        pass "memory-home: a blocking Stop still exits 0 (the JSON is the decision, not the code)"
    else
        fail "memory-home: a blocking Stop still exits 0 — got $MH_RC"
    fi
    assert_contains "$d/out-stop-block" '"decision": "block"' \
        "memory-home: Stop blocks on a note this session wrote with no repo home"
    assert_contains "$d/out-stop-block" "$mem/homeless.md" \
        "memory-home: the block reason names the note"
    assert_contains "$d/out-stop-block" "the repo copy is the source of truth" \
        "memory-home: the block reason states the contract"
    assert_not_contains "$d/out-stop-block" "$mem/person.md" \
        "memory-home: Stop exempts a type: user note too"
    # The output has to be the JSON object and nothing else — a stray line
    # beside it is what turns a decision into a parse error.
    local first_byte
    first_byte=$(head -c 1 "$d/out-stop-block")
    if [[ "$first_byte" == "{" && "$(wc -l < "$d/out-stop-block")" -eq 1 ]]; then
        pass "memory-home: a blocking Stop prints only the JSON object"
    else
        fail "memory-home: a blocking Stop prints only the JSON object — got '$(cat "$d/out-stop-block")'"
    fi
    if python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); assert d["decision"]=="block"; assert d["reason"].startswith("memory-home:")' "$d/out-stop-block" 2>/dev/null; then
        pass "memory-home: the block is a parseable object with decision and reason"
    else
        fail "memory-home: the block is a parseable object with decision and reason"
    fi

    # 9. THE LOOP GUARD. stop_hook_active true means Claude is already
    #    continuing because of a stop hook; blocking again would spend Claude
    #    Code's eight consecutive continuations on one sentence.
    mh "$d/out-stop-again" "$stop_again"
    assert_not_contains "$d/out-stop-again" '"decision": "block"' \
        "memory-home: stop_hook_active true does not block again"
    assert_contains "$d/out-stop-again" "not blocking again" \
        "memory-home: the second pass still says what is unhomed"
    assert_contains "$d/out-stop-again" "systemMessage" \
        "memory-home: the second pass surfaces through systemMessage"

    # 10. No marker — the hook was registered mid-session — so there is no
    #     honest way to tell what this session wrote, and a gate that blocks on
    #     a guess is worse than no gate.
    mh "$d/out-stop-nomarker" '{"session_id":"never-started","hook_event_name":"Stop","stop_hook_active":false}'
    if [[ $MH_RC -eq 0 && ! -s "$d/out-stop-nomarker" ]]; then
        pass "memory-home: Stop with no session marker does nothing"
    else
        fail "memory-home: Stop with no session marker does nothing — out='$(cat "$d/out-stop-nomarker")'"
    fi

    # 11. An event this hook is not registered for is a silent no-op.
    mh "$d/out-other" '{"session_id":"sess-stop","hook_event_name":"PreToolUse"}'
    if [[ $MH_RC -eq 0 && ! -s "$d/out-other" ]]; then
        pass "memory-home: any other event exits 0 silently"
    else
        fail "memory-home: any other event exits 0 silently — out='$(cat "$d/out-other")'"
    fi

    # ── A note this script cannot parse is a FINDING, not a verdict ────────
    #
    # 12. The fixture is the real one: Claude Code writes `description:` itself
    #     and may not quote it, so an ordinary description containing `: ` is
    #     frontmatter PyYAML rejects outright. FOUR such notes existed on this
    #     machine the day this hook was written, and an earlier draft that
    #     treated a parse failure as a run-level degrade printed their names
    #     and gated nothing — every session DEGRADED forever, no note ever
    #     nudged. So: flagged like a homeless note, labelled with the remedy,
    #     and the scan keeps going.
    printf -- '---\nname: colon\ndescription: Decap delete uses the git data api with delete: true + editorial_workflow\nmetadata:\n  type: feedback\n---\nbody\n' > "$mem/colon.md"
    printf 'just a body, no frontmatter at all\n' > "$mem/nofm.md"
    mh "$d/out-colon" "$ss"
    assert_not_contains "$d/out-colon" "memory-home: DEGRADED" \
        "memory-home: an unparseable note does not degrade the run"
    assert_contains "$d/out-colon" "$mem/colon.md (unparseable frontmatter" \
        "memory-home: an unparseable note is flagged, labelled with why"
    assert_contains "$d/out-colon" "quote the description or fix the YAML" \
        "memory-home: the label names the remedy, not the exception class"
    assert_contains "$d/out-colon" "$mem/nofm.md (no YAML frontmatter block" \
        "memory-home: a note with no frontmatter at all is flagged and labelled"
    # THE HALF THAT MATTERS MOST: the notes beside the bad one are still judged.
    assert_contains "$d/out-colon" "$mem/homeless.md" \
        "memory-home: the scan continues past an unparseable note"
    assert_not_contains "$d/out-colon" "$mem/homed.md" \
        "memory-home: a resolvable home still passes in a run that hit a bad note"
    assert_not_contains "$d/out-colon" "$mem/person.md" \
        "memory-home: a type: user note is still exempt in that run"

    # 12b. On Stop it blocks exactly like a homeless note — it has no home this
    #      hook can see — and only when THIS session wrote it.
    find "$MH_CFG/projects" -name '*.md' -exec touch -d '2 days ago' {} +
    touch "$mem/colon.md"
    mh "$d/out-colon-stop" "$stop_open"
    assert_contains "$d/out-colon-stop" '"decision": "block"' \
        "memory-home: Stop blocks on an unparseable note this session wrote"
    assert_contains "$d/out-colon-stop" "$mem/colon.md (unparseable frontmatter" \
        "memory-home: the block reason carries the label too"
    assert_not_contains "$d/out-colon-stop" "$mem/homeless.md" \
        "memory-home: an older homeless note is still out of this session's scope"
    mh "$d/out-colon-again" "$stop_again"
    assert_not_contains "$d/out-colon-again" '"decision": "block"' \
        "memory-home: the one-nudge loop guard covers the unparseable case too"
    rm -f "$mem/colon.md" "$mem/nofm.md"

    # ── Notes as Claude Code 2.1.214+ writes them (issue #179) ─────────────
    #
    # 12c. The real shape, copied from a CLI-written note: `metadata: ` with a
    #      trailing space, extra keys (`node_type`, `originSessionId`) and a
    #      bare ISO `modified`. A homed one passes; a homeless one with the
    #      same extra keys is still flagged, so the extra keys cannot be what
    #      makes a note pass.
    : > "$MH_PROJ/_agent-guidance/docs/c#-notes.md"
    printf -- '---\nname: cli-modified\ndescription: a note the CLI stamped with modified\nmetadata: \n  node_type: memory\n  type: reference\n  home: Adam-S-Daniel/_agent-guidance:docs/decisions/0013-real.md\n  originSessionId: 7b2ce908-4845-4b48-a2c7-c76e4d6b5ab7\n  modified: 2026-09-14T23:52:52.782Z\n---\nbody\n' > "$mem/cli-modified.md"
    printf -- '---\nname: cli-homeless-modified\ndescription: same extra keys, no home\nmetadata: \n  node_type: memory\n  type: project\n  originSessionId: 7b2ce908-4845-4b48-a2c7-c76e4d6b5ab7\n  modified: 2026-09-14T23:52:52.782Z\n---\nbody\n' > "$mem/cli-homeless-modified.md"
    # A timestamp-shaped value that is not a date is a key this hook never
    # reads; it must not turn a homed note "unparseable".
    printf -- '---\nname: cli-badts\ndescription: modified is not a real date\nmetadata:\n  type: project\n  home: Adam-S-Daniel/_agent-guidance:docs/decisions/0013-real.md\n  modified: 2026-13-45T25:00:00Z\n---\nbody\n' > "$mem/cli-badts.md"
    # `#` in values: a quoted description holding `#` and `: `, a bare one
    # whose ` #…` YAML reads as a comment, a URL home with an anchor and
    # `?plain=1`, and a short-form home whose filename really contains `#`.
    printf -- '---\nname: cli-hash\ndescription: "fixes #179: keep C# and #anchors intact"\nmetadata:\n  type: project\n  home: "Adam-S-Daniel/_agent-guidance:docs/decisions/0013-real.md"\n---\nbody\n' > "$mem/cli-hash.md"
    printf -- '---\nname: cli-hash-bare\ndescription: tracked in #179\nmetadata:\n  type: project\n  home: Adam-S-Daniel/_agent-guidance:docs/decisions/0013-real.md\n---\nbody\n' > "$mem/cli-hash-bare.md"
    printf -- '---\nname: cli-hash-url\ndescription: "home points at a section"\nmetadata:\n  type: project\n  home: "https://github.com/Adam-S-Daniel/_agent-guidance/blob/main/docs/decisions/0013-real.md?plain=1#L3"\n---\nbody\n' > "$mem/cli-hash-url.md"
    printf -- '---\nname: cli-hash-literal\ndescription: "a # inside a filename"\nmetadata:\n  type: project\n  home: "Adam-S-Daniel/_agent-guidance:docs/c#-notes.md"\n---\nbody\n' > "$mem/cli-hash-literal.md"
    # Project directories not named by the path encoder: a short name, as
    # CLAUDE_CODE_PROJECT_DIR_NAME allows, and a >200-character one. Whether
    # the memory folder follows that name is unmeasured; the scan must find a
    # note under either name regardless.
    local short_mem="$MH_CFG/projects/p/memory"
    local long_name
    long_name="-home-$(printf 'a%.0s' {1..210})"
    local long_mem="$MH_CFG/projects/$long_name/memory"
    mkdir -p "$short_mem" "$long_mem"
    printf -- '---\nname: short-dir\nmetadata:\n  type: project\n---\nbody\n' > "$short_mem/short-dir.md"
    printf -- '---\nname: long-dir\nmetadata:\n  type: project\n---\nbody\n' > "$long_mem/long-dir.md"

    mh "$d/out-cli" "$ss"
    # The count pins the whole set: a homed fixture flagged by mistake could
    # otherwise hide in "+K more" and pass every assert_not_contains below.
    # Five = homeless, dangling, cli-homeless-modified, short-dir, long-dir.
    assert_contains "$d/out-cli" "memory-home: 5 memory note(s)" \
        "memory-home: the 2.1.214+ fixtures flag exactly the five homeless or dangling notes"
    assert_not_contains "$d/out-cli" "DEGRADED" \
        "memory-home: CLI-written frontmatter does not degrade the run"
    assert_not_contains "$d/out-cli" "$mem/cli-modified.md" \
        "memory-home: a homed note with metadata.modified and node_type/originSessionId passes"
    assert_contains "$d/out-cli" "$mem/cli-homeless-modified.md" \
        "memory-home: a homeless note with the same extra metadata keys is still flagged"
    assert_not_contains "$d/out-cli" "$mem/cli-badts.md" \
        "memory-home: a non-date timestamp in metadata.modified does not make a homed note unparseable"
    assert_not_contains "$d/out-cli" "$mem/cli-hash.md" \
        "memory-home: a quoted description containing # and : parses"
    assert_not_contains "$d/out-cli" "$mem/cli-hash-bare.md" \
        "memory-home: a bare description with an inline # comment parses"
    assert_not_contains "$d/out-cli" "$mem/cli-hash-url.md" \
        "memory-home: a URL home's ?query and #anchor are not part of the path"
    assert_not_contains "$d/out-cli" "$mem/cli-hash-literal.md" \
        "memory-home: a short-form home keeps a literal # in the filename"
    assert_contains "$d/out-cli" "$short_mem/short-dir.md" \
        "memory-home: a note under a short-named project directory is scanned"
    assert_contains "$d/out-cli" "$long_mem/long-dir.md" \
        "memory-home: a note under a >200-character project directory is scanned"

    # 12d. On Stop, a session that wrote all of them blocks only on the three
    #      homeless ones: cli-homeless-modified, short-dir and long-dir.
    find "$MH_CFG/projects" -name '*.md' -exec touch -d '2 days ago' {} +
    touch "$mem"/cli-*.md "$short_mem/short-dir.md" "$long_mem/long-dir.md"
    mh "$d/out-cli-stop" "$stop_open"
    assert_contains "$d/out-cli-stop" '"decision": "block"' \
        "memory-home: Stop still blocks on a homeless 2.1.214+ note this session wrote"
    assert_contains "$d/out-cli-stop" "wrote 3 memory note(s)" \
        "memory-home: Stop counts only the homeless ones among the 2.1.214+ notes"
    assert_not_contains "$d/out-cli-stop" "$mem/cli-modified.md" \
        "memory-home: Stop does not block on a homed note carrying metadata.modified"
    assert_not_contains "$d/out-cli-stop" "$mem/cli-badts.md" \
        "memory-home: Stop does not block on a homed note with a non-date modified"
    rm -f "$mem"/cli-*.md "$MH_PROJ/_agent-guidance/docs/c#-notes.md"
    rm -rf "$MH_CFG/projects/p" "$MH_CFG/projects/$long_name"

    # ── Degrade, never crash: RUN-LEVEL faults only ────────────────────────
    #
    # 13. PyYAML absent. Simulated by a `yaml` module on PYTHONPATH that raises
    #     on import, which is what a machine without it does from this script's
    #     point of view — and it is checked before any note is opened, so the
    #     verdict cannot depend on which note happened to be first.
    mkdir -p "$d/fakelib"
    printf 'raise ImportError("PyYAML is not installed in this fixture")\n' > "$d/fakelib/yaml.py"
    MH_RC=0
    printf '%s' "$stop_open" | env HOME="$MH_HOME" CLAUDE_CONFIG_DIR="$MH_CFG" \
        CLAUDE_PROJECT_DIR="$MH_PROJ" PYTHONPATH="$d/fakelib" \
        bash "$MH_HOOK" > "$d/out-noyaml" 2>&1 || MH_RC=$?
    assert_contains "$d/out-noyaml" "memory-home: DEGRADED" \
        "memory-home: a missing PyYAML degrades"
    assert_contains "$d/out-noyaml" "PyYAML" \
        "memory-home: the DEGRADED line names PyYAML"
    assert_not_contains "$d/out-noyaml" '"decision": "block"' \
        "memory-home: a missing PyYAML blocks nothing"
    if [[ $MH_RC -eq 0 ]]; then
        pass "memory-home: a missing PyYAML still exits 0"
    else
        fail "memory-home: a missing PyYAML still exits 0 — got $MH_RC"
    fi

    # 14. Nothing under the notes directory was written to or removed. The hook
    #     nudges and gates; the agent does the promotion.
    if [[ -f "$mem/homeless.md" && -f "$mem/person.md" && -f "$mem/homed.md" \
          && -f "$mem/dangling.md" && -f "$mem/MEMORY.md" ]]; then
        pass "memory-home: every note survives the run untouched"
    else
        fail "memory-home: a note was removed by the hook"
    fi
    if grep -qF -- "no repo home" "$mem/homeless.md" 2>/dev/null; then
        fail "memory-home: the hook wrote into a note"
    else
        pass "memory-home: the hook never writes into a note"
    fi

    unset -f mh
}

# ── register-memory-home-hook.sh ───────────────────────────────────────────
#
# Same posture as register-codex-hook and register-bootstrap-hook, one event
# further: TWO groups, on two different events, appended separately. The legs
# that matter are the ones about the operator's own file — a settings.json this
# script cannot parse is one it cannot safely edit, and losing a machine's
# harness config is far worse than missing this gate.
test_register_memory_home_hook() {
    echo ""
    echo "=== Test: register-memory-home-hook.sh (user-level SessionStart + Stop) ==="

    local script="$REPO_ROOT/scripts/register-memory-home-hook.sh"
    local d="$TEST_DIR/memoryhomehook"
    rm -rf "$d"
    mkdir -p "$d/cfg"
    local target="$d/cfg/settings.json"
    local out rc shape

    # 1. Absent file → created, with both groups in the documented shape.
    rc=0
    out=$(CLAUDE_CONFIG_DIR="$d/cfg" "$script" 2>&1) || rc=$?
    printf '%s\n' "$out" > "$d/out1"
    if [[ $rc -eq 0 ]]; then
        pass "register-memory-home-hook: a first run exits 0"
    else
        fail "register-memory-home-hook: a first run exits 0 — got $rc: $out"
    fi
    assert_contains "$d/out1" "registered" "register-memory-home-hook: says it registered"
    assert_contains "$d/out1" ".claude/hooks/memory-home.sh" \
        "register-memory-home-hook: names the hook path it wired"

    rc=0
    shape=$(python3 - "$target" 2>&1 <<'PY'
import json, sys

doc = json.load(open(sys.argv[1], encoding="utf-8"))
hooks = doc["hooks"]
assert set(hooks) == {"SessionStart", "Stop"}, "unexpected events: %r" % sorted(hooks)

ss = hooks["SessionStart"]
assert len(ss) == 1, "expected one SessionStart group, got %d" % len(ss)
assert ss[0]["matcher"] == "startup|resume|fork", "matcher is %r" % ss[0].get("matcher")

stop = hooks["Stop"]
assert len(stop) == 1, "expected one Stop group, got %d" % len(stop)
assert "matcher" not in stop[0], "the Stop group carries a matcher: %r" % stop[0]

for label, group in (("SessionStart", ss[0]), ("Stop", stop[0])):
    entries = group["hooks"]
    assert len(entries) == 1, "%s: expected one handler, got %d" % (label, len(entries))
    e = entries[0]
    assert e["type"] == "command", "%s: type is %r" % (label, e.get("type"))
    assert e["timeout"] == 15, "%s: timeout is %r" % (label, e.get("timeout"))
    assert "memory-home.sh" in e["command"], "%s: command does not name the hook" % label
    # The missing-script arm SAYS so rather than failing silently: a gate that
    # is off without announcing it is the failure this hook exists to prevent.
    assert "DEGRADED" in e["command"], "%s: command has no degraded arm" % label
print("OK")
PY
) || rc=$?
    if [[ $rc -eq 0 && "$shape" == "OK" ]]; then
        pass "register-memory-home-hook: the written JSON has both groups in the documented shape"
    else
        fail "register-memory-home-hook: the written JSON has both groups in the documented shape — $shape"
    fi

    # 2. Idempotent: says so, and does not rewrite a single byte.
    cp "$target" "$d/after-first.json"
    rc=0
    out=$(CLAUDE_CONFIG_DIR="$d/cfg" "$script" 2>&1) || rc=$?
    printf '%s\n' "$out" > "$d/out2"
    if [[ $rc -eq 0 ]]; then
        pass "register-memory-home-hook: a second run exits 0"
    else
        fail "register-memory-home-hook: a second run exits 0 — got $rc: $out"
    fi
    assert_contains "$d/out2" "already-registered" \
        "register-memory-home-hook: a second run says already-registered"
    if cmp -s "$d/after-first.json" "$target"; then
        pass "register-memory-home-hook: a second run changes nothing"
    else
        fail "register-memory-home-hook: a second run rewrote the file"
    fi

    # 3. An operator's own SessionStart group survives byte-for-byte as parsed
    #    JSON, ours is appended after it, and unrelated keys do not move.
    mkdir -p "$d/existing"
    local existing="$d/existing/settings.json"
    cat > "$existing" <<'EOF'
{
  "model": "opus",
  "hooks": {
    "SessionStart": [
      {
        "matcher": "startup",
        "hooks": [
          {
            "type": "command",
            "command": "bash \"$CLAUDE_PROJECT_DIR/.claude/hooks/skills-bootstrap.sh\"",
            "timeout": 90
          }
        ]
      }
    ],
    "PreToolUse": [
      {
        "matcher": "Bash",
        "hooks": [{ "type": "command", "command": "true" }]
      }
    ]
  }
}
EOF
    cp "$existing" "$d/existing-before.json"
    rc=0
    out=$(CLAUDE_CONFIG_DIR="$d/existing" "$script" 2>&1) || rc=$?
    printf '%s\n' "$out" > "$d/out3"
    if [[ $rc -eq 0 ]]; then
        pass "register-memory-home-hook: appending to an existing file exits 0"
    else
        fail "register-memory-home-hook: appending to an existing file exits 0 — got $rc: $out"
    fi

    rc=0
    shape=$(python3 - "$d/existing-before.json" "$existing" 2>&1 <<'PY'
import json, sys

before = json.load(open(sys.argv[1], encoding="utf-8"))
after = json.load(open(sys.argv[2], encoding="utf-8"))

b = before["hooks"]["SessionStart"]
a = after["hooks"]["SessionStart"]
assert len(a) == len(b) + 1, "expected one added group, got %d -> %d" % (len(b), len(a))
# Order AND content: the operator's group is still first and is deep-equal.
assert a[0] == b[0], "the pre-existing group changed: %r -> %r" % (b[0], a[0])
assert "memory-home.sh" in a[-1]["hooks"][0]["command"], "ours was not appended last"
assert len(after["hooks"]["Stop"]) == 1, "the Stop group was not added"
# Nothing else in the document moved.
assert after["model"] == before["model"], "an unrelated top-level key changed"
assert after["hooks"]["PreToolUse"] == before["hooks"]["PreToolUse"], "an unrelated event changed"
print("OK")
PY
) || rc=$?
    if [[ $rc -eq 0 && "$shape" == "OK" ]]; then
        pass "register-memory-home-hook: an existing SessionStart group survives and ours is appended"
    else
        fail "register-memory-home-hook: an existing SessionStart group survives and ours is appended — $shape"
    fi

    # 4. --hook is embedded VERBATIM. This is what lets a run from a worktree
    #    wire the main checkout's copy rather than a path that disappears with
    #    the worktree, so the exact string has to survive into the file.
    mkdir -p "$d/hookflag"
    rc=0
    out=$(CLAUDE_CONFIG_DIR="$d/hookflag" "$script" --hook /opt/checkouts/_agent-guidance/.claude/hooks/memory-home.sh 2>&1) || rc=$?
    printf '%s\n' "$out" > "$d/out4"
    if [[ $rc -eq 0 ]]; then
        pass "register-memory-home-hook: --hook exits 0"
    else
        fail "register-memory-home-hook: --hook exits 0 — got $rc: $out"
    fi
    rc=0
    shape=$(python3 - "$d/hookflag/settings.json" 2>&1 <<'PY'
import json, sys

doc = json.load(open(sys.argv[1], encoding="utf-8"))
want = "h=/opt/checkouts/_agent-guidance/.claude/hooks/memory-home.sh;"
for event in ("SessionStart", "Stop"):
    cmd = doc["hooks"][event][0]["hooks"][0]["command"]
    assert want in cmd, "%s command does not embed the --hook path verbatim: %r" % (event, cmd)
print("OK")
PY
) || rc=$?
    if [[ $rc -eq 0 && "$shape" == "OK" ]]; then
        pass "register-memory-home-hook: the --hook path is embedded verbatim on both events"
    else
        fail "register-memory-home-hook: the --hook path is embedded verbatim on both events — $shape"
    fi

    # 4a. Migration (#173): a machine registered before Claude Code reported
    #     `fork`. Re-running widens OUR SessionStart matcher in place, leaves
    #     the operator's own startup|resume group and the Stop group alone,
    #     adds nothing, and a third run is a byte-for-byte no-op.
    mkdir -p "$d/legacy"
    rc=0
    out=$(MEMORY_HOME_HOOK_MATCHER="startup|resume" CLAUDE_CONFIG_DIR="$d/legacy" "$script" 2>&1) || rc=$?
    python3 - "$d/legacy/settings.json" <<'PY'
import json, sys
p = sys.argv[1]
doc = json.load(open(p, encoding="utf-8"))
doc["hooks"]["SessionStart"].insert(0, {"matcher": "startup|resume", "hooks": [
    {"type": "command", "command": "bash /opt/mine.sh"}]})
open(p, "w", encoding="utf-8").write(json.dumps(doc, indent=2) + "\n")
PY
    cp "$d/legacy/settings.json" "$d/legacy-before.json"
    rc=0
    out=$(CLAUDE_CONFIG_DIR="$d/legacy" "$script" 2>&1) || rc=$?
    printf '%s\n' "$out" > "$d/out4a"
    if [[ $rc -eq 0 ]]; then
        pass "register-memory-home-hook: migrating a legacy matcher exits 0"
    else
        fail "register-memory-home-hook: migrating a legacy matcher exits 0 — got $rc: $out"
    fi
    assert_contains "$d/out4a" "register-memory-home-hook: migrated" \
        "register-memory-home-hook: a legacy matcher run says migrated"
    rc=0
    shape=$(python3 - "$d/legacy-before.json" "$d/legacy/settings.json" 2>&1 <<'PY'
import json, sys
before = json.load(open(sys.argv[1], encoding="utf-8"))
after = json.load(open(sys.argv[2], encoding="utf-8"))
ss = after["hooks"]["SessionStart"]
assert len(ss) == 2, "expected 2 SessionStart groups, got %d" % len(ss)
assert len(after["hooks"]["Stop"]) == 1, "the Stop group was duplicated"
assert ss[0]["matcher"] == "startup|resume", "the operator's matcher changed: %r" % ss[0]["matcher"]
assert ss[1]["matcher"] == "startup|resume|fork", "ours is %r" % ss[1]["matcher"]
ss[1]["matcher"] = "startup|resume"
assert after == before, "something besides our matcher changed"
print("OK")
PY
) || rc=$?
    if [[ $rc -eq 0 && "$shape" == "OK" ]]; then
        pass "register-memory-home-hook: migration widens only our matcher, adds nothing"
    else
        fail "register-memory-home-hook: migration widens only our matcher, adds nothing — $shape"
    fi
    cp "$d/legacy/settings.json" "$d/legacy-after.json"
    out=$(CLAUDE_CONFIG_DIR="$d/legacy" "$script" 2>&1) || true
    printf '%s\n' "$out" > "$d/out4b"
    assert_contains "$d/out4b" "already-registered" \
        "register-memory-home-hook: a run after migrating says already-registered"
    if cmp -s "$d/legacy-after.json" "$d/legacy/settings.json"; then
        pass "register-memory-home-hook: a run after migrating changes nothing"
    else
        fail "register-memory-home-hook: a run after migrating rewrote the file"
    fi

    # 4b. Shapes the operator owns are never migrated: our command sharing a
    #     startup|resume group with another command (widening it would widen
    #     theirs), and a hand-tuned matcher. Both stay byte-identical.
    local f mh_cmd
    mh_cmd=$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(json.dumps(d["hooks"]["Stop"][0]["hooks"][0]))' "$d/legacy/settings.json")
    for f in shared custom; do
        mkdir -p "$d/$f"
        python3 - "$d/$f/settings.json" "$f" "$mh_cmd" <<'PY'
import json, sys
path, kind, ours = sys.argv[1], sys.argv[2], json.loads(sys.argv[3])
if kind == "shared":
    ss = {"matcher": "startup|resume", "hooks": [
        {"type": "command", "command": "bash /opt/mine.sh"}, ours]}
else:
    ss = {"matcher": "startup", "hooks": [ours]}
doc = {"hooks": {"SessionStart": [ss], "Stop": [{"hooks": [ours]}]}}
open(path, "w", encoding="utf-8").write(json.dumps(doc, indent=2) + "\n")
PY
        cp "$d/$f/settings.json" "$d/$f-before.json"
        out=$(CLAUDE_CONFIG_DIR="$d/$f" "$script" 2>&1) || true
        printf '%s\n' "$out" > "$d/out4b-$f"
        assert_contains "$d/out4b-$f" "already-registered" \
            "register-memory-home-hook: a $f legacy-looking group reads already-registered"
        if cmp -s "$d/$f-before.json" "$d/$f/settings.json"; then
            pass "register-memory-home-hook: a $f group is left byte-identical"
        else
            fail "register-memory-home-hook: a $f group was rewritten"
        fi
    done

    # 4c. A file it cannot write is a clean refusal (exit 5), not a traceback.
    if [[ $(id -u) -ne 0 ]]; then
        mkdir -p "$d/readonly"
        printf '{}\n' > "$d/readonly/settings.json"
        chmod 0444 "$d/readonly/settings.json"
        rc=0
        out=$(CLAUDE_CONFIG_DIR="$d/readonly" "$script" 2>&1) || rc=$?
        chmod 0644 "$d/readonly/settings.json"
        if [[ $rc -eq 5 && "$out" == *"refused-unwritable"* && "$out" != *Traceback* ]]; then
            pass "register-memory-home-hook: a read-only file exits 5 with refused-unwritable"
        else
            fail "register-memory-home-hook: a read-only file exits 5 with refused-unwritable — got $rc: $out"
        fi
    fi

    # 5. Unparseable → exit 3, and NOT ONE BYTE written.
    mkdir -p "$d/broken"
    local broken="$d/broken/settings.json"
    printf '{ "hooks": { "Stop": [ oops\n' > "$broken"
    cp "$broken" "$d/broken-before.json"
    rc=0
    out=$(CLAUDE_CONFIG_DIR="$d/broken" "$script" 2>&1) || rc=$?
    printf '%s\n' "$out" > "$d/out5"
    if [[ $rc -eq 3 ]]; then
        pass "register-memory-home-hook: an unparseable file exits 3"
    else
        fail "register-memory-home-hook: an unparseable file exits 3 — got $rc: $out"
    fi
    assert_contains "$d/out5" "refused-unparseable" \
        "register-memory-home-hook: the refusal says why"
    if cmp -s "$d/broken-before.json" "$broken"; then
        pass "register-memory-home-hook: an unparseable file is left untouched"
    else
        fail "register-memory-home-hook: an unparseable file was rewritten"
    fi

    # 6. No config dir → refuse, and create NOTHING. A missing ~/.claude means
    #    Claude Code has never run for this user; conjuring one so a hook can be
    #    registered into it writes config for a tool that is not set up.
    rc=0
    out=$(CLAUDE_CONFIG_DIR="$d/no-claude-here" "$script" 2>&1) || rc=$?
    printf '%s\n' "$out" > "$d/out6"
    if [[ $rc -eq 4 ]]; then
        pass "register-memory-home-hook: a missing config dir exits 4"
    else
        fail "register-memory-home-hook: a missing config dir exits 4 — got $rc: $out"
    fi
    assert_contains "$d/out6" "refused-no-config-dir" \
        "register-memory-home-hook: the refusal names the missing config dir"
    if [[ -e "$d/no-claude-here" ]]; then
        fail "register-memory-home-hook: a missing config dir was created"
    else
        pass "register-memory-home-hook: a missing config dir is not created"
    fi
}
