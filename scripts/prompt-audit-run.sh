#!/usr/bin/env bash
# prompt-audit-run.sh: the mechanical half of the prompt-audit sweep's steps 1
# and 2 (docs/routines/prompt-audit-sweep.md), so the model running the sweep
# starts one command instead of one nested audit per repo, one after another.
#
# For each checkout it lists the instruction files (step 1), runs the spec's
# fenced `claude -p "/doctor prompt-audit ..."` command from the checkout root
# (step 2), and counts the listed paths the report never cites. Several
# checkouts run at once. test/test-prompt-audit-sweep.js compares the command
# here, flag for flag, with the spec's fence: change the two together.
#
# Usage:
#   prompt-audit-run.sh --out <dir> <checkout>...
#
# <dir> must be outside every checkout: the audit is read-only, and this
# script writes nowhere else.
#
# PROMPT_AUDIT_JOBS   audits running at once, 1 to 99 (default 3).
#
# Under <dir>, named by repo (the last segment of the checkout's origin URL,
# else of its directory), it writes:
#   <repo>.paths       the inventory, one path per line
#   <repo>.json        the nested run's stdout, its JSON result
#   <repo>.stderr      the nested run's stderr; never printed, it can name the account
#   <repo>.uncovered   inventory paths the report does not cite, one per line
#   <repo>.row         the row below
# and prints, in argument order, one tab-separated row per checkout under a
# header row:
#   repo  sha  exit  unshare  model  turns  cost_usd  paths  uncovered
#
# `exit` is the nested run's exit code, or one of:
#   skipped          no instruction files, so no nested run
#   not-a-checkout   git could not read the directory
#   no-json          exit 0, but stdout is not one JSON object
#   is-error         exit 0, but the result says is_error
# `unshare` is `yes`, or `no` when the sandbox refuses the PID namespace and
# the audit ran without it. A `-` means not known.
#
# Per-repo failures live only in the rows. The script exits 0 when every
# checkout produced a row, 1 when one did not, 2 on a usage error. It prints
# no report text, sends no signal and starts no background job: `xargs -P`
# does the fan-out and waits for every audit.

set -euo pipefail

self=${BASH_SOURCE[0]}
namespace=(--user --map-current-user --pid --fork --mount-proc)

usage_error() {
  printf 'prompt-audit-run: %s\n' "$1" >&2
  exit 2
}

# The repo's name: the last path segment of origin's URL, else of the directory.
repo_name() {
  local dir=$1 name
  name=$(git -C "$dir" remote get-url origin 2>/dev/null) || name=$dir
  name=${name%/}
  name=${name%.git}
  name=${name##*/}
  printf '%s' "${name//[!A-Za-z0-9._-]/_}"
}

# Does the report cite this path? A bare substring would let `docs/CLAUDE.md`
# stand in for the root `CLAUDE.md`, so the text before a match must end the
# previous word, or be `./` or the checkout root. Anything else counts as not
# cited: over-reporting an unaudited path is the safe direction.
cited() {
  local path=$1 rest=$2 root=$3 before
  while [[ $rest == *"$path"* ]]; do
    before=${rest%%"$path"*}
    rest=${rest#*"$path"}
    case $before in
      '' | *[!A-Za-z0-9_./-]) return 0 ;;
      *"$root/" | ./ | *[!A-Za-z0-9_./-]./) return 0 ;;
    esac
  done
  return 1
}

# Reads the caller's locals (bash scopes dynamically). Written whole, then
# renamed, so a reader never sees half a row.
write_row() {
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
    "$slug" "$sha" "$code" "$used" "$model" "$turns" "$cost" "$count" "$uncovered" \
    > "$out/$slug.row.tmp"
  mv -- "$out/$slug.row.tmp" "$out/$slug.row"
}

one() {
  local out=$1 slug=$2 dir=$3
  local sha=- code=- used=- model=- turns=- cost=- count=0 uncovered=0
  local root prompt fields report="" path
  local -a specs paths=() audit

  if ! sha=$(git -C "$dir" rev-parse --short HEAD 2>/dev/null); then
    sha=-
    code=not-a-checkout
    write_row
    return 0
  fi
  root=$(cd "$dir" && pwd -P)

  # Step 1's list. `git ls-files` reads the index, so `.git/` and untracked
  # trees never appear; a committed node_modules/ or vendor/ tree is excluded.
  specs=(
    ':(glob)**/CLAUDE.md' ':(glob)**/AGENTS.md' ':(glob)**/SKILL.md'
    ':(glob).claude/agents/*.md' ':(glob).claude/commands/**/*.md'
    ':(glob).claude/rules/**/*.md'
  )
  if [[ $slug == _agent-guidance ]]; then
    specs+=('agents-md/base.md' ':(glob)agents-md/sections/*')
  fi
  specs+=(':(exclude,glob)**/node_modules/**' ':(exclude,glob)**/vendor/**')
  if ! git -C "$dir" ls-files -z -- "${specs[@]}" > "$out/$slug.paths0" 2>/dev/null; then
    code=not-a-checkout
    write_row
    return 0
  fi
  mapfile -d '' -t paths < "$out/$slug.paths0"
  rm -f -- "$out/$slug.paths0" "$out/$slug.json" "$out/$slug.stderr"
  count=${#paths[@]}
  : > "$out/$slug.paths"
  : > "$out/$slug.uncovered"
  if ((count == 0)); then
    code=skipped
    write_row
    return 0
  fi
  printf '%s\n' "${paths[@]}" > "$out/$slug.paths"

  # Step 2's fenced command, argument for argument.
  prompt="/doctor prompt-audit ${paths[*]}"
  audit=(
    claude -p "$prompt"
    --permission-mode plan --tools "Read Glob Grep"
    --model sonnet
    --output-format json --no-session-persistence --max-budget-usd 5
  )
  # Probe the namespace with `true` first: a refusal is then told apart from
  # a failed audit without paying for the audit twice.
  used=yes
  if ! unshare "${namespace[@]}" -- true > /dev/null 2>&1; then
    used=no
  fi
  code=0
  if [[ $used == yes ]]; then
    (cd "$dir" && exec unshare "${namespace[@]}" -- "${audit[@]}") \
      > "$out/$slug.json" 2> "$out/$slug.stderr" < /dev/null || code=$?
  else
    (cd "$dir" && exec "${audit[@]}") \
      > "$out/$slug.json" 2> "$out/$slug.stderr" < /dev/null || code=$?
  fi

  if jq -e 'type == "object"' "$out/$slug.json" > /dev/null 2>&1; then
    fields=$(jq -r '[
        ((.modelUsage // {}) | keys | join(",") | if . == "" then "-" else . end),
        (.num_turns // "-"),
        (.total_cost_usd // "-")
      ] | map(tostring) | @tsv' "$out/$slug.json") || fields=$'-\t-\t-'
    IFS=$'\t' read -r model turns cost <<< "$fields"
    report=$(jq -r '(.result // "") | tostring' "$out/$slug.json") || report=""
    if [[ $code == 0 ]] && jq -e '.is_error == true' "$out/$slug.json" > /dev/null 2>&1; then
      code=is-error
    fi
  elif [[ $code == 0 ]]; then
    code=no-json
  fi

  for path in "${paths[@]}"; do
    if ! cited "$path" "$report" "$root"; then
      printf '%s\n' "$path" >> "$out/$slug.uncovered"
      uncovered=$((uncovered + 1))
    fi
  done
  write_row
}

main() {
  local out jobs=${PROMPT_AUDIT_JOBS:-3} dir slug root missing=0 seen=$'\n'
  local -a slugs=() pairs=()

  [[ ${1:-} == --out && $# -ge 3 ]] \
    || usage_error 'usage: prompt-audit-run.sh --out <dir> <checkout>...'
  out=$2
  shift 2
  [[ $jobs =~ ^[1-9][0-9]?$ ]] \
    || usage_error "PROMPT_AUDIT_JOBS must be 1 to 99, got: $jobs"
  command -v jq > /dev/null || usage_error 'jq is not on PATH'
  out=$(realpath -m -- "$out")

  for dir in "$@"; do
    slug=$(repo_name "$dir")
    [[ -n $slug ]] || usage_error "cannot name the checkout: $dir"
    [[ $seen != *$'\n'"$slug"$'\n'* ]] \
      || usage_error "two checkouts are both named $slug"
    seen+=$slug$'\n'
    # The audit is read-only: nothing this script writes may land in a checkout.
    root=$(cd "$dir" 2> /dev/null && pwd -P) || root=""
    if [[ -n $root && ($out == "$root" || $out == "$root"/*) ]]; then
      usage_error "--out must be outside every checkout: $out is inside $dir"
    fi
    slugs+=("$slug")
    pairs+=("$slug" "$dir")
    rm -f -- "$out/$slug.row"
  done

  mkdir -p -- "$out"
  # A failed audit is a row, not a failed run: the rows are checked below.
  printf '%s\0' "${pairs[@]}" \
    | xargs -0 -n 2 -P "$jobs" bash "$self" --one "$out" || true

  printf 'repo\tsha\texit\tunshare\tmodel\tturns\tcost_usd\tpaths\tuncovered\n'
  for slug in "${slugs[@]}"; do
    if [[ -s $out/$slug.row ]]; then
      cat -- "$out/$slug.row"
    else
      printf 'prompt-audit-run: no row for %s\n' "$slug" >&2
      missing=1
    fi
  done
  return "$missing"
}

if [[ ${1:-} == --one ]]; then
  [[ $# -eq 4 ]] || usage_error '--one is internal: --one <out> <repo> <checkout>'
  one "$2" "$3" "$4"
else
  main "$@"
fi
