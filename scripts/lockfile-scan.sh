#!/usr/bin/env bash
# lockfile-scan.sh — the read-only scan step of the weekly lockfile check
# (docs/routines/lockfile-weekly-check.md). It derives the lockfile repos,
# reads each one's pinned verify-actions-lock, its open lockfile or Dependabot
# github-actions pull requests, and each such head's check-run conclusions AND
# legacy combined status, and prints one tab-separated row per repo, with the
# check-run conclusions on the default branch's latest commit. Before the last
# line it compares the newest gh-actions-lock tag with the version
# verify-actions-lock installs, and names that repo's open issues, so a quiet
# week needs no other read.
#
# Usage: SYNC_OWNERS="owner-a owner-b" scripts/lockfile-scan.sh [extra-repo-name ...]
#        (extra names: lockfile repos repos.yml does not name; tried like the rest)
# Env:   SYNC_OWNERS  space-separated owners (required)
#        GH           the gh command (default: gh), so tests can stub it
#        SCAN_JOBS    parallelism (default 4)
#        UPSTREAM_URL gh-actions-lock's git URL (tests point it at a local repo)
#        REPOS_YML    registry to read (default: repo root's repos.yml)
# Exit:  0 complete, 2 partial (some repo NOT REACHED), 1 usage error.
#
# Scope: every repo named in repos.yml (bare names, tried under every owner)
# plus verify-actions-lock, kept when its .github/workflows/actions.lock pins
# adam-s-daniel/verify-actions-lock (verify-actions-lock itself is always kept).
# A probe that errors with anything but 404 is NOT REACHED, never "no lockfile".
# A 404 can mean "not authorized", so a candidate that 404s as a repo under
# every owner is printed on its own `Unreadable (404)` line, not hidden.
# No API response body is ever printed: errors are reduced to a status code.

set -uo pipefail

SELF="${BASH_SOURCE[0]}"
LOCK_PATH=".github/workflows/actions.lock"
VAL="verify-actions-lock"
PIN_RE="adam-s-daniel/verify-actions-lock@[^' \"]+"

# ── api <url> [accept]: sets OUT (body) and STATUS (200, a code, or ERR) ────
api() {
    local errf e
    errf=$(mktemp "$WORK/err.XXXXXX") || { STATUS=ERR; OUT=""; return 1; }
    if OUT=$("${GH:-gh}" api -H "Accept: ${2:-application/vnd.github+json}" "$1" 2>"$errf"); then
        STATUS=200
        rm -f "$errf"
        return 0
    fi
    e=$(<"$errf")
    rm -f "$errf"
    OUT=""
    if [[ $e =~ HTTP\ ([0-9]{3}) ]]; then STATUS="${BASH_REMATCH[1]}"; else STATUS=ERR; fi
    return 1
}

# ── pages <url> <jq-array-expr>: sets ALL (JSON array) or returns 1 ─────────
pages() {
    local url="$1" expr="$2" p=1 sep="?" arr n
    [[ $url == *\?* ]] && sep="&"
    ALL="[]"
    while ((p <= 20)); do
        api "${url}${sep}per_page=100&page=${p}" || return 1
        arr=$(jq -c "$expr" <<<"$OUT" 2>/dev/null) || { STATUS=ERR; return 1; }
        n=$(jq 'length' <<<"$arr" 2>/dev/null) || { STATUS=ERR; return 1; }
        ALL=$(jq -c -n --argjson a "$ALL" --argjson b "$arr" '$a + $b') || { STATUS=ERR; return 1; }
        ((n < 100)) && return 0
        p=$((p + 1))
    done
    return 0
}

# ── probe owner repo: writes one line to $WORK/probe/<owner>__<repo> ────────
do_probe() {
    local owner="$1" repo="$2" res force=0
    [[ $repo == "$VAL" ]] && force=1
    if api "repos/$owner/$repo/contents/$LOCK_PATH" "application/vnd.github.raw"; then
        if ((force)) || grep -qiE "$PIN_RE" <<<"$OUT"; then res="LOCK"; else res="NOLOCK"; fi
    elif [[ $STATUS == 404 ]]; then
        # Probe the repo, not the object: a 404 on the repo too means this
        # credential cannot see it (or the owner is wrong).
        if api "repos/$owner/$repo"; then
            if ((force)); then res="LOCK"; else res="NOLOCK"; fi
        elif [[ $STATUS == 404 ]]; then res="NOREPO"
        else res="ERR $STATUS"; fi
    else
        res="ERR $STATUS"
    fi
    printf '%s\n' "$res" >"$WORK/probe/${owner}__${repo}"
}

# ── worker owner/repo: writes the row to $WORK/row/<owner>__<repo> ──────────
do_worker() {
    local full="$1" owner repo pin="-" ok=yes errs="" prs="" row
    owner="${full%%/*}"
    repo="${full#*/}"

    if api "repos/$full/contents/$LOCK_PATH" "application/vnd.github.raw"; then
        pin=$(grep -ioE -m1 "$PIN_RE" <<<"$OUT" || true)
        pin="${pin#*@}"
        [[ -z $pin ]] && { pin="none"; [[ $repo == "$VAL" ]] && pin="self"; }
    else
        pin="ERR($STATUS)"
        ok=no
    fi

    local list="[]" nopr=0
    if pages "repos/$full/pulls?state=open" '[.[] | {n:.number, ref:.head.ref, sha:.head.sha}]'; then
        list="$ALL"
    else
        errs="pulls ERR($STATUS)"
        ok=no
        nopr=1
    fi

    local line n ref sha dep touches checks status safe
    while IFS=$'\t' read -r n ref sha; do
        [[ -z $n ]] && continue
        dep=0
        [[ $ref == dependabot/github_actions/* ]] && dep=1
        touches=$dep
        if ((!dep)); then
            if pages "repos/$full/pulls/$n/files" '[.[] | .filename]'; then
                if jq -e --arg f "$LOCK_PATH" 'index($f) != null' <<<"$ALL" >/dev/null 2>&1; then touches=1; fi
            else
                prs+="${prs:+; }#$n files ERR($STATUS)"
                ok=no
                continue
            fi
        fi
        ((touches)) || continue
        if pages "repos/$full/commits/$sha/check-runs" '[.check_runs[] | (.conclusion // .status)]'; then
            checks=$(jq -r 'if length == 0 then "none" else (group_by(.) | map("\(.[0]):\(length)") | join(",")) end' <<<"$ALL")
        else
            checks="ERR($STATUS)"
            ok=no
        fi
        if api "repos/$full/commits/$sha/status"; then
            status=$(jq -r 'if .total_count == 0 then "none" else .state end' <<<"$OUT" 2>/dev/null) || status="ERR(parse)"
        else
            status="ERR($STATUS)"
            ok=no
        fi
        safe=$(printf '%s' "$ref" | tr -c 'A-Za-z0-9._/@-' '_')
        prs+="${prs:+; }#$n($safe) checks=$checks status=$status"
    done < <(jq -r '.[] | [.n, .ref, .sha] | @tsv' <<<"$list" 2>/dev/null)

    # `HEAD` is the default branch's latest commit.
    local main="-"
    if pages "repos/$full/commits/HEAD/check-runs" '[.check_runs[] | (.conclusion // .status)]'; then
        main=$(jq -r 'if length == 0 then "none" else (group_by(.) | map("\(.[0]):\(length)") | join(",")) end' <<<"$ALL")
    else
        main="ERR($STATUS)"
        ok=no
    fi

    [[ -n $errs ]] && prs+="${prs:+; }$errs"
    ((nopr)) && prs="${prs:-ERR}"
    [[ -z $prs ]] && prs="-"
    printf '%s\t%s\t%s\t%s\t%s\n' "$full" "$pin" "$ok" "$prs" "$main" >"$WORK/row/${owner}__${repo}"
}

# ── internal re-entry points used by xargs ──────────────────────────────────
if [[ ${1:-} == --probe || ${1:-} == --worker ]]; then
    mode="$1"; shift
    set +e
    if [[ $mode == --probe ]]; then do_probe "$1" "$2"; else do_worker "$1"; fi
    exit 0
fi

# ── main ────────────────────────────────────────────────────────────────────
# Extra bare repo names: lockfile repos that repos.yml does not name.
EXTRA=()
for a in "$@"; do
    if ! [[ $a =~ ^[A-Za-z0-9._-]+$ ]]; then
        echo "usage: SYNC_OWNERS=\"owner ...\" $0 [extra-repo-name ...]" >&2
        exit 1
    fi
    EXTRA+=("$a")
done
if [[ -z ${SYNC_OWNERS:-} ]]; then
    echo "usage: SYNC_OWNERS is required (space-separated owners)" >&2
    exit 1
fi
JOBS="${SCAN_JOBS:-4}"
if ! [[ $JOBS =~ ^[1-9][0-9]*$ ]]; then
    echo "usage: SCAN_JOBS must be a positive integer" >&2
    exit 1
fi
for tool in jq yq xargs; do
    command -v "$tool" >/dev/null 2>&1 || { echo "lockfile-scan: $tool is not on PATH" >&2; exit 1; }
done
REPO_ROOT="$(cd "$(dirname "$SELF")/.." && pwd)"
REPOS_YML="${REPOS_YML:-$REPO_ROOT/repos.yml}"
[[ -r $REPOS_YML ]] || { echo "lockfile-scan: cannot read $REPOS_YML" >&2; exit 1; }

WORK=$(mktemp -d) || exit 1
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$WORK/probe" "$WORK/row"
export WORK GH SCAN_JOBS

# Every bare repo name repos.yml mentions, plus verify-actions-lock.
names=$(yq -r '[.exclude[]?, .skills_bootstrap.repos[]?, .skills_bootstrap.out_of_scope[]?.repo,
    .cron_coverage.fleet[]?, .cron_coverage.out_of_scope[]?, .kit_resync.repo?] | .[]' "$REPOS_YML") \
    || { echo "lockfile-scan: yq could not read $REPOS_YML" >&2; exit 1; }
names=$(printf '%s\n%s\n' "$names" "$VAL"; printf '%s\n' "${EXTRA[@]}")
names=$(printf '%s\n' "$names" | grep -E '^[A-Za-z0-9._-]+$' | grep -vx 'null' | sort -u)

partial=0
pairs=""
for o in $SYNC_OWNERS; do
    while IFS= read -r r; do
        pairs+="$o $r"$'\n'
    done <<<"$names"
done
printf '%s' "$pairs" | xargs -r -P "$JOBS" -L1 bash "$SELF" --probe || partial=1

lockrepos=()
notreached=()
unreadable=()
while IFS= read -r r; do
    [[ -z $r ]] && continue
    seen=0
    for o in $SYNC_OWNERS; do
        f="$WORK/probe/${o}__${r}"
        if [[ ! -r $f ]]; then notreached+=("$o/$r (no probe result)"); seen=1; continue; fi
        res=$(<"$f")
        case "$res" in
            LOCK) lockrepos+=("$o/$r"); seen=1 ;;
            NOLOCK) seen=1 ;;
            NOREPO) ;;
            *) notreached+=("$o/$r (${res#ERR })"); seen=1 ;;
        esac
    done
    ((seen)) || unreadable+=("$r")
done <<<"$names"

printf '%s\n' "${lockrepos[@]}" | grep -v '^$' | xargs -r -P "$JOBS" -n1 bash "$SELF" --worker || partial=1

printf 'repo\tpinned\treached\topen lockfile PRs (head checks, status)\tdefault branch checks\n'
for full in "${lockrepos[@]}"; do
    f="$WORK/row/${full%%/*}__${full#*/}"
    if [[ -r $f ]]; then
        cat "$f"
        reached=$(cut -f3 "$f")
        [[ $reached == yes ]] || notreached+=("$full")
    else
        printf '%s\t-\tno\t-\t-\n' "$full"
        notreached+=("$full")
    fi
done

if ((${#unreadable[@]})); then
    printf 'Unreadable (404 as a repo under every owner, counted as no lockfile): %s\n' "${unreadable[*]}"
fi

# ── upstream: gh-actions-lock's newest release tag against ours ─────────────
UPSTREAM_URL="${UPSTREAM_URL:-https://github.com/github/gh-actions-lock}"
newest=$(git ls-remote --tags --refs "$UPSTREAM_URL" 2>/dev/null \
    | sed -nE 's#^[0-9a-f]+[[:space:]]refs/tags/(v[0-9]+\.[0-9]+\.[0-9]+)$#\1#p' | sort -V | tail -n 1)
[[ -n $newest ]] || { newest="ERR"; partial=1; }
ours="ERR"
issues="ERR"
for full in "${lockrepos[@]}"; do
    [[ ${full#*/} == "$VAL" ]] || continue
    if api "repos/$full/contents/scripts/install.sh" "application/vnd.github.raw"; then
        ours=$(sed -nE 's/^[[:space:]]*(readonly )?VERSION="?(v?[0-9]+\.[0-9]+\.[0-9]+)"?.*/\2/p' <<<"$OUT" | head -n 1)
        ours="${ours:-ERR}"
    fi
    if pages "repos/$full/issues?state=open" '[.[] | select(.pull_request | not) | .number]'; then
        issues=$(jq -r 'if length == 0 then "none" else map("#\(.)") | join(", ") end' <<<"$ALL")
    fi
done
[[ $ours == ERR || $issues == ERR ]] && partial=1
printf 'Upstream gh-actions-lock: newest tag %s; ours %s\n' "$newest" "$ours"
printf 'Open verify-actions-lock issues: %s\n' "$issues"

nr="none"
if ((${#notreached[@]})); then
    nr=$(printf '%s, ' "${notreached[@]}")
    nr="${nr%, }"
    partial=1
fi
printf 'Lockfile repos: %d; NOT REACHED: %s\n' "${#lockrepos[@]}" "$nr"
((partial)) && exit 2
exit 0
