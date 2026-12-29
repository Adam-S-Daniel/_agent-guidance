# Codex Cloud fleet guidance

The manual environment bootstrap is verified for a fresh Codex Cloud
container. It does not depend on user-hook registration or trust; Cloud runs
the installer directly before assembling the agent's instructions.

Local Codex sessions are different. From the source, the fleet hook there is a
user-level hook that needs its definition trusted before it runs (a different
hook was observed not to run without the bypass flag; the fleet hook itself
was not exercised). Project `AGENTS.md` is skipped in a project marked
untrusted (observed). See the
[ADR 0012 addendum](decisions/0012-codex-gets-the-guidance-as-user-instructions.md#addendum--trust-and-daemon-evidence-boundaries-2026-10-04)
for what was observed and what remains open.

**Codex does not get the plugin's reply rules.** The rules about replies to the
owner are printed at session start by a Claude Code hook in the
`adam-anything-anywhere` plugin
([adam-agentskills ADR 0023](https://github.com/Adam-S-Daniel/adam-agentskills/blob/main/docs/decisions/0023-deliver-the-fleet-guidance-from-a-plugin-hook-that-fetches-it.md)),
which Codex does not run. Codex, local or Cloud, has those rules only while
`base.md` carries its own copy, which
[#890](https://github.com/Adam-S-Daniel/_agent-guidance/pull/890) removes. This
is accepted: Codex support is best effort.

## Local Codex

The owner's guidance reaches `~/.codex/AGENTS.md` (Codex's global user
instructions, outside its 32 KiB `project_doc_max_bytes` project-doc budget)
whenever `~/.codex` exists and the machine carries the owner signal. Local
Codex gets it from a per-user launcher that adam-agentskills'
`setup.sh --owner-machine` installs at
`${XDG_DATA_HOME:-$HOME/.local/share}/fleet-guidance/codex-session-start.sh`;
it runs the installed `adam-anything-anywhere` plugin's fleet-guidance hook
with `FLEET_GUIDANCE_OWNER=1`
([ADR 0043](decisions/0043-the-owner-only-guidance-leaves-the-consumer-repos.md)).
Register it once per machine with `scripts/register-codex-hook.sh` from an
`_agent-guidance` checkout (it refuses until the launcher exists), then trust
it in `/hooks`. The same `setup.sh --owner-machine` writes the marker file
`~/.config/fleet-guidance/owner` ([ADR 0042](decisions/0042-the-guidance-hooks-are-opt-in-on-a-durable-machine.md)).
Codex Cloud's `--codex-cloud` mode needs no marker.

`codex debug prompt-input` renders instructions loaded from disk by its own
diagnostic process; it does not run SessionStart hooks or inspect an existing
session or daemon. Verify delivery in the launched session's initial
instructions and verdict; see the
[prompt-debugging evidence](evidence/codex-trust-and-daemon-0160.md#prompt-debugging-source-read-2026-10-04-cli-01600-rust-v01600).

## Configure the environment

1. Select **Manual** environment setup. Merely adding setup and maintenance
   text while automatic setup remains enabled does not run those scripts, and
   an existing automatic-setup cache can keep using its old setup.
2. For the current supported recipe, set `CODEX_HOME=/opt/codex` as a
   persistent environment variable. This gives setup and the agent the same
   destination; it is not an inherent Codex requirement, as measured below.
3. Preserve the repository's dependency installation, then run the guidance
   hook in both the **setup script** and the **maintenance script**. For this
   repo the dependency step is `npm ci`:

```bash
npm ci
```

followed by this block, which no longer runs the checkout's copy of the hook
([ADR 0043](decisions/0043-the-owner-only-guidance-leaves-the-consumer-repos.md)):
a consumer repo does not carry `fleet-memory.sh` or the payload, so setup
downloads the reviewed installer at a pinned commit, verifies its SHA-256 before
running it, and passes it `base.md` from `main`'s HEAD as the payload. A failed
download, digest check or commit lookup stops setup (the `--codex-cloud` mode
fails closed rather than launching without the guidance):

```bash
# The pin is these two variables and nothing else. To bump it, fetch first,
# then take this repository's current main commit and that file's digest:
#   git rev-parse origin/main
#   git show origin/main:.claude/hooks/fleet-memory.sh | sha256sum
# Then re-paste this block into every environment's setup AND maintenance script.
fleet_pin_commit=700123f4092d20e4da9adc1242220faa0808d350
fleet_pin_sha256=81e4e2b8fd7822555f83b582ed835d0ec1181aa434f9155c7d2ae89e9d216dac
fleet_guidance_install() (
  # Every step exits on failure explicitly: a caller's `||` (as below) turns
  # off `set -e` inside this function, so `set -e` alone would let a failed
  # digest check fall through to running the unverified download.
  set -euo pipefail
  raw=https://raw.githubusercontent.com/Adam-S-Daniel/_agent-guidance
  # The verified installer stays at a digest-named path: it re-reads its own
  # file after it exits (to write its receipt), so it must outlive this function.
  hook_dir="${CODEX_HOME:-/opt/codex}/fleet-guidance"
  umask 077
  mkdir -p "$hook_dir" || exit 1
  chmod 700 "$hook_dir" || exit 1
  tmp=$(mktemp -d) || exit 1
  dl=$(mktemp "$hook_dir/.download.XXXXXX") || exit 1
  trap 'rm -rf "$tmp"; rm -f "$dl"' EXIT
  hook="$hook_dir/fleet-memory-$fleet_pin_sha256.sh"
  # Reuse a verified copy; else fetch the pin, verify, then move it into place.
  if ! { [ -f "$hook" ] && [ ! -L "$hook" ] &&
         [ "$(sha256sum < "$hook" | cut -d' ' -f1)" = "$fleet_pin_sha256" ]; }; then
    curl -q -fsS --proto '=https' --connect-timeout 5 --max-time 20 \
      --max-filesize 4194304 -o "$dl" \
      "$raw/$fleet_pin_commit/.claude/hooks/fleet-memory.sh" || exit 1
    printf '%s  %s\n' "$fleet_pin_sha256" "$dl" | sha256sum --check --status || exit 1
    mv -f "$dl" "$hook" || exit 1
  fi
  # The payload: main's HEAD commit (commit-only fetch), base.md at that commit,
  # stamped with the commit's committer time.
  g=(env -u GIT_DIR -u GIT_WORK_TREE -u GIT_COMMON_DIR -u GIT_INDEX_FILE
     -u GIT_OBJECT_DIRECTORY -u GIT_ALTERNATE_OBJECT_DIRECTORIES
     -u GIT_SHALLOW_FILE -u GIT_NAMESPACE -u GIT_GRAFT_FILE
     GIT_TERMINAL_PROMPT=0 GCM_INTERACTIVE=never GIT_ASKPASS=)
  "${g[@]}" git init -q --bare --template= "$tmp/g" || exit 1
  "${g[@]}" timeout -k 5 30 git --git-dir="$tmp/g" \
    -c credential.helper= -c core.askPass= -c core.hooksPath=/dev/null \
    -c protocol.allow=never -c protocol.https.allow=always \
    fetch -q --no-tags --depth=1 --filter=tree:0 \
    https://github.com/Adam-S-Daniel/_agent-guidance refs/heads/main || exit 1
  line=$("${g[@]}" git --git-dir="$tmp/g" log -1 --no-show-signature --format='%H %ct' FETCH_HEAD) || exit 1
  line=${line//$'\r'/}
  head_sha=${line%% *}
  stamp=${line#* }
  [[ "$head_sha" =~ ^[0-9a-f]{40}$ && "$stamp" =~ ^[1-9][0-9]{0,9}$ ]] || exit 1
  curl -q -fsS --proto '=https' --connect-timeout 5 --max-time 20 \
    --max-filesize 1048576 -o "$tmp/base.md" "$raw/$head_sha/agents-md/base.md" || exit 1
  # The plugin's own check: the exact header every base.md starts with.
  header=$'# AGENTS.md\n\n> **Managed by [`_agent-guidance`].**'
  n="$(LC_ALL=C; printf '%s' "${#header}")"
  [ "$(head -c "$n" "$tmp/base.md"; printf x)" = "${header}x" ] || exit 1
  CODEX_HOME="${CODEX_HOME:-/opt/codex}" FLEET_GUIDANCE_PAYLOAD="$tmp/base.md" \
    FLEET_GUIDANCE_PAYLOAD_STAMP="$stamp" bash "$hook" --codex-cloud || exit 1
  echo "fleet-guidance-source: _agent-guidance@$head_sha"
)
```

Then call it once, in the setup script and again in the maintenance script:

```bash
fleet_guidance_install || exit 1
```

Because it fails closed, setup and maintenance now fail while GitHub or
`raw.githubusercontent.com` is unreachable (an outage), instead of launching
without the guidance.

4. Reset the environment cache before the first verification. Cloud runs setup
   while caching the default branch for a fresh container, then checks out the
   task's selected branch. It runs maintenance after checkout when resuming a
   cached container.

### Fleet skill setup

Each environment script enters its **selected repository's** checkout under
`/workspace` before running setup. It installs Node dependencies only when
that checkout has `package-lock.json`, runs the guidance hook, then enrolls in
skill delivery only when the same checkout has `skills.lock` and the delivered
`.claude/hooks/skills-bootstrap.sh`. An invalid or symlinked lock, or a missing
or symlinked delivered hook in an enrolled repo, fails setup. Repos without a
lock deliberately skip fleet skills.

The reviewed Codex-capable bootstrap is pinned to
[`1ecea259`](https://github.com/Adam-S-Daniel/adam-agentskills/commit/1ecea2593bcbca6b6073eedf50bb4ffa90ee77e8)
with SHA-256
`e1c79a80a00bad2ade61c959115bf366366c34f5f7f616dcc236ad6e95dc5d19`.
For an enrolled repo, setup and maintenance download that exact file, verify
its bytes, and run it with `--codex-cloud` and `CLAUDE_PROJECT_DIR` set to the
selected checkout. This keeps the Cloud invocation on the reviewed revision
while older delivered hook copies are still being refreshed across the fleet;
the local delivered hook is the opt-in guard, not the invoked file.
The hook drains SessionStart JSON from stdin. Cloud setup can keep stdin open,
so the environment command redirects the hook's stdin from `/dev/null` to let
setup finish.

The environment script's relevant steps are:

```bash
cd "/workspace/$repository_name"
if [[ -f package-lock.json ]]; then npm ci; fi
fleet_guidance_install || exit 1   # defined in "Configure the environment", step 3
if [[ ! -e skills.lock && ! -L skills.lock ]]; then
  printf '%s\n' 'skills: skipped (no skills.lock in selected repository)'
else
  [[ -f skills.lock && ! -L skills.lock ]] || exit 1
  [[ -f .claude/hooks/skills-bootstrap.sh && ! -L .claude/hooks/skills-bootstrap.sh ]] || exit 1
  bootstrap_file=$(mktemp)
  trap 'rm -f -- "$bootstrap_file"' EXIT
  curl --fail --silent --show-error --location --output "$bootstrap_file" \
    'https://raw.githubusercontent.com/Adam-S-Daniel/adam-agentskills/1ecea2593bcbca6b6073eedf50bb4ffa90ee77e8/.claude/hooks/skills-bootstrap.sh'
  printf '%s  %s\n' \
    'e1c79a80a00bad2ade61c959115bf366366c34f5f7f616dcc236ad6e95dc5d19' \
    "$bootstrap_file" | sha256sum --check --status
  CLAUDE_PROJECT_DIR="$PWD" CODEX_HOME="${CODEX_HOME:-/opt/codex}" \
    bash "$bootstrap_file" --codex-cloud </dev/null
fi
```

Here `repository_name` is supplied from each environment's validated target,
not copied from another environment. This recipe is for the rollout script;
keep the existing environment's other setup commands when applying it.

The installer is pinned by commit and digest in the block above, so no bridge
is needed before a change merges: the payload always comes from `main`'s HEAD,
and the pinned installer is the only reviewed code the setup runs. Before
ADR 0043, setup ran the checkout's own `.claude/hooks/fleet-memory.sh`, with a
temporary pinned bridge (reviewed commit
[`f417c13`](https://github.com/Adam-S-Daniel/_agent-guidance/commit/f417c13d27f99336169966c9709c1a8293686f74),
SHA-256 `d33d8e08de029bb118eb1f395b2b4b2f0f4c70b9cb85828ceb2e9580617e1845`)
for the pre-merge check; that history is in the verification record below.

### Setup and agent environments

A controlled 2026-09-15 probe removed the persistent UI `CODEX_HOME` and ran
the installer (then the checkout's copy, now the downloaded one) with a
command-local default:

```bash
CODEX_HOME="${CODEX_HOME:-/opt/codex}" \
  bash .claude/hooks/fleet-memory.sh --codex-cloud
```

The setup log had no `CODEX_HOME`; it also had none of `CODEX_CLOUD`,
`CODEX_CI`, `CODEX_ENVIRONMENT`, or `CODEX_ENV`. This is a measured distinction,
not an exhaustive test of possible signals. In the resulting agent process,
`CODEX_HOME` was `/opt/codex`, and the exact
[`check-codex-cloud-context.py`](../scripts/check-codex-cloud-context.py) check
passed. The persistent UI variable is therefore a convenient way to align both
phases; a command-local default, or an equivalent repo-owned Cloud default,
can provide the same alignment.

The explicit mode targets Codex only. It selects a nonempty
`$CODEX_HOME/AGENTS.override.md` when one exists, otherwise
`$CODEX_HOME/AGENTS.md`, and preserves content outside the fleet's markers. It
also persists one `fleet-guidance:` verdict inside the managed block because
setup stdout is not agent context. Missing payloads, malformed existing
markers, and unwritable destinations print one `DEGRADED` line and exit
nonzero, allowing setup or maintenance to stop instead of silently launching
without the full guidance.

### Mode selection

`--codex-cloud` is this hook's implemented mode switch; setup and maintenance
supply it directly. `CODEX_HOME` chooses the destination location only. The
hook does not currently infer Cloud from the operating system, hostname, or
path. This design choice does not prove automatic detection is impossible, but
detection inside the script could only affect an invocation that already
happened—it cannot cause Cloud to invoke the hook. A normal SessionStart run
keeps the legacy behavior: it writes Claude plus an already-existing Codex home
and retains its exit-zero failure policy.

The Claude multi-repo bootstrap in
[agentskills' delivery guide](https://github.com/Adam-S-Daniel/adam-agentskills/blob/main/docs/multi-repo-delivery.md)
addresses hook discovery across child repositories. The reproduction in
[issue #130](https://github.com/Adam-S-Daniel/_agent-guidance/issues/130) uses
one repository, so the two gaps are separate.

`FLEET_GUIDANCE_SKIP=1` removes the payload and persists an explicit skipped
verdict. Removing the flag (or setting it to `0`, `false`, `no`, or `off`) on a
later setup or maintenance run restores the payload.

## Diagnose delivery without a Codex CLI

Some Cloud shells do not provide a `codex` executable. A short read-only
diagnostic prompt is:

> Do not use tools. Reply with exactly one word: the final word of the
> `fleet-guidance: installed` line in your initial instructions.

The expected word is `maintenance`. This is a convenient session check. The
saved raw task response below is the stronger proof because it does not depend
on a model report.

To prove the installer wrote the file, select the same global file it does and
inspect its persisted verdict:

```bash
codex_home_dir="${CODEX_HOME:-$HOME/.codex}"
if [[ -s "$codex_home_dir/AGENTS.override.md" ]]; then
    codex_global_instructions="$codex_home_dir/AGENTS.override.md"
else
    codex_global_instructions="$codex_home_dir/AGENTS.md"
fi
grep -F 'fleet-guidance:' "$codex_global_instructions"
```

That result proves the setup or maintenance command installed the file. It
does not prove the Cloud harness included the file in the model's context. A
model-visible proof uses
`current_assistant_turn.thread_events.events` in the completed task response.
The checker reads only the initial `rawResponseItem/completed` user
instructions before any tool output, reasoning, or assistant response can echo
the text. In a signed-in browser's developer tools, open the **Network** tab,
reload the completed task, and save the JSON response from
`GET /backend-api/wham/tasks/<task_id>` locally. Then run:

```bash
python3 scripts/check-codex-cloud-context.py \
  saved-task-response.json \
  base.md-at-the-delivered-commit.md \
  AGENTS.md
```

The second argument is the `agents-md/base.md` the setup delivered (the
checker computes the expected block from its bytes). The logged
`fleet-guidance: installed (v...)` version is the first eight hex digits of that
file's SHA-256, so find the commit of `main` whose `base.md` hashes to it, for
example with `git log --format=%H -- agents-md/base.md`, then
`git show <commit>:agents-md/base.md > base.md-at-the-delivered-commit.md`.

The checker fails closed unless that envelope contains the payload exactly
as the hook delivers it (byte-exact after dropping the repo-only `# AGENTS.md`
header that the hook's `PAYLOAD_REPO_HEADER` names) inside one complete
managed block, its one persisted installed verdict, the check value line that
ends the block ([ADR 0035](decisions/0035-sessions-prove-the-guidance-loaded-with-a-check-value.md)),
and the expected repo-specific additions through end of file. It prints only a
non-identifying result; it does not fetch authenticated task data. Raw task
captures are authenticated and stay local—do not commit them or paste private
environment IDs or task URLs into the repo. This response shape is an observed
internal endpoint and may change; the checker fails closed if the response is
unavailable or its structure changes.

### Verify skill discovery

For a repo with a committed `skills.lock`, run the separate catalog check on
the same saved, completed task response:

```bash
python3 scripts/check-codex-cloud-skills.py saved-task-response.json skills.lock
```

The checker derives expected names from the basenames of `skills` keys, including
any `sources[*].skills` rows, and requires each name to appear once in the
initial developer `### Available skills` catalog with a
`$HOME/.agents/skills/<name>/SKILL.md` path. The catalog must be complete. An
assistant answer, tool result, or `output_items` echo cannot satisfy this check.
The lock records verified content digests; the catalog check establishes that
Codex actually discovered the installed skills for this task.

For an exact check of installed frontmatter names and paths, make a local
manifest after verifying the installed files against their lock digests:

```json
{"skills": [{"name": "example-skill", "file": "/home/agent/.agents/skills/example-skill/SKILL.md"}]}
```

Pass that JSON file as the second argument instead of `skills.lock`. Each
manifest entry requires `name`; `file` and `description` are optional. Supply
`file` when the frontmatter name differs from its installed directory or when
the absolute path matters; without it, the checker requires the same fleet
path suffix as lock mode. A supplied `description` must match the catalog text
exactly. For an environment whose repo deliberately has no lock, use
`{"skills": []}`; this requires zero fleet skills while allowing Codex's
built-in catalog entries.
Keep local manifests and raw responses outside the repo when they contain
private paths or task data.

The fleet rollout covers 19 environments: 12 repos carry a lock and seven
deliberately do not. The [2026-09-30 verification record](#2026-09-30-fleet-skill-rollout)
documents fresh and cached skill discovery for all 19.

## Verification record

### 2026-09-30 fleet skill rollout

The reviewed implementation is in the [skill installer PR #37](https://github.com/Adam-S-Daniel/adam-agentskills/pull/37),
[environment reconciler PR #41](https://github.com/Adam-S-Daniel/wsl-automation/pull/41),
and [Cloud catalog verifier PR #220](https://github.com/Adam-S-Daniel/_agent-guidance/pull/220).
An initial pilot reached Cloud setup but waited for the bootstrap hook to drain
stdin that setup kept open. Redirecting that invocation from `/dev/null` let
setup finish. A final reconciliation dry run proposed no changes across the 19
environments; their other settings and repository membership stayed in place.
Two `repo_map.size` metadata values refreshed.

All 19 fresh tasks completed and passed
[`check-codex-cloud-skills.py`](../scripts/check-codex-cloud-skills.py) against
their repository's committed `skills.lock`, or `{"skills": []}` for a repo
without one. None of those fresh tasks had a maintenance marker. All 19 cached
tasks completed, logged `Running maintenance scripts...`, and passed the same
initial developer skill catalog check. Each locked repo's expected skill names and
`SKILL.md` paths were present exactly once before assistant or tool output:
ten repos expected nine skills each and two federated repos expected 23 each,
for 136 expected fleet catalog entries per phase (272 across both phases).
Each of the seven lockless repos had zero fleet skills in both phases. These
38 saved-response checks report model-visible discovery; the earlier guidance
checks below established the separate global-instruction delivery path.

### 2026-09-15 fleet guidance delivery

On 2026-09-15, the original automatic-setup baseline contained complete
repo-specific additions but no global block or full payload. After switching
to Manual setup, persisting `CODEX_HOME`, and resetting the cache, two completed
Cloud sessions at reviewed commit `f417c13` passed
`check-codex-cloud-context.py`: the 24,465 byte fleet payload appeared exactly
once in each raw initial instruction envelope, and the repo-specific additions
were complete. Both logs said `Running setup scripts...` and
`fleet-guidance: installed`. A third task resumed the cached environment, also
passed the exact initial-envelope checker, and logged
`Running maintenance scripts...` followed by
`fleet-guidance: current (ve8a1ff3c, 24465 bytes) — ~/.codex/AGENTS.md`.
Together these runs verify both cold setup delivery and cached maintenance
delivery. The public record is
[PR #131](https://github.com/Adam-S-Daniel/_agent-guidance/pull/131) and
[issue #130](https://github.com/Adam-S-Daniel/_agent-guidance/issues/130).

A local Codex CLI control independently loaded the complete 24,465 byte global
payload plus a 32,760 byte project `AGENTS.md` into one 57,583 byte instruction
envelope. Refresh and byte-idempotence through the maintenance command have
deterministic test coverage as well as the live cached verification above.
Live Cloud user-hook availability remains unverified; this manual lifecycle
route does not depend on it.

See OpenAI's documentation for [Cloud environment setup and maintenance](https://learn.chatgpt.com/docs/environments/cloud-environment)
and the [Codex `AGENTS.md` instruction hierarchy](https://learn.chatgpt.com/docs/agent-configuration/agents-md).
