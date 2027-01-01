# 0021 — The sync delivers the agent-checks runner, CI check and --no-verify guard to every fleet repo

**Status:** Accepted (2026-10-21)

## Context

adam-agentskills' ADR 0020 piloted commit-time checks for agents: one bash
runner, `.githooks/agent-checks`, run by Git 2.54 config-based hooks on owner
machines and cloud sessions, and by a CI job that is the real enforcement. The
pilot merged and behaved on the owner's Windows and WSL machines and in all four
cloud environments. Two things were left for later: a guard against the easy
skip (`--no-verify`), and the same checks in every other repo.

The machine-level install already covers every repo of both owners: the global
`includeIf "hasconfig:remote.*.url:..."` include runs `.githooks/agent-checks`
in any clone whose remote is Adam-S-Daniel or jodidaniel, and does nothing
where that file is absent. So what each repo lacks is only the runner and the
CI check. This repo's sync already reaches every repo of both owners, and
already ships managed files (`fleet-memory.sh`), an add-only workflow (the
Dependabot auto-merge one) and a `.gitattributes` line (ADR 0019).

## Decision

A fifth sync lane, on when `repos.yml` has `agent_checks: deliver: true`, takes
its files from `templates/agent-checks/`:

1. **The runner** `.githooks/agent-checks` is **managed**: overwritten whenever
   it differs from the template, so a check added here reaches every repo on
   the next sync. This repo now holds the canonical copy; adam-agentskills'
   pilot copy is overwritten like any other.
2. **The CI workflow** `.github/workflows/agent-checks.yml` is **added once**
   and never overwritten, so Dependabot can keep its pinned checkout current.
   It is not added where any workflow already runs `.githooks/agent-checks`
   (adam-agentskills runs it as a job in `ci.yml`), where `actions.lock` pins
   the repo's actions as tags, in a cms-platform consumer (a root
   `platform.lock`), or where the path is gitignored.
3. **The guard** `.claude/hooks/agent-checks-guard.sh` is a Claude Code
   PreToolUse hook (matcher `Bash|Edit|Write|MultiEdit|NotebookEdit`), managed
   like the runner and registered through the same registrar as the other
   hooks. It refuses `--no-verify` and `git commit -n`, hook config overridden
   with `-c`, `--config-env` or `GIT_CONFIG_*`, `git config` writes to
   `core.hooksPath`, `hook.*` or `includeIf.*`, and deleting or editing
   `.githooks/` or `agent-hooks.inc`. It is delivered wherever fleet-memory is
   (same refusals: `.claude/` gitignored, unparseable `settings.json`).
4. **A second `.gitattributes` line**, `.githooks/* text eol=lf`, written by
   the same helper as ADR 0019's line, because the runner has no `.sh` suffix
   and bash cannot parse it from a CRLF checkout.

## Consequences

- Every fleet repo gets the same checks, and a new check is one change here.
- The guard stops habit, not intent: a string check can be got around, and it
  fails open on any error of its own (no python3, input it cannot parse) so a
  broken guard never stops work. CI stays the enforcement, and it is only that
  once `agent-checks` is a required status check, which repo-settings declares.
- Codex and people at a terminal get no guard; for them the CI check is the
  only stop after a skipped hook.
- The workflow template pins `actions/checkout` by SHA, so repos that lock
  actions with `actions.lock` get the runner but must add the workflow by hand.
- A cms-platform consumer's `platform-pin-consistency` check fails on any
  workflow the platform does not dictate (measured on adamdaniel.ai and
  jodidaniel.com, 2026-10-21), so those sites get the runner and guard only.
  Their CI check has to come from the platform's own
  `examples/site/.github/workflows/`.
- The runner's pre-push check refuses a push to the default branch. This
  sync pushes to default branches directly, so a run on an owner machine with
  the hooks installed falls back to its PR path; CI runs have no hooks and are
  unaffected.

## Addendum (2026-10-26): the run log

Every `problem` call names a stable kebab-case check id (`rules-dir`,
`secret-file`, `skill-shell`, `staged-index`, `push-to-default`, `repo-local`, a lesson's
`lesson-<id>`, ...). Each local pre-commit and pre-push run appends one JSON
line, `{"v":1,"ts","event","repo","checks","failed"}`, to `$AGENT_CHECKS_LOG`
(default `${XDG_STATE_HOME:-$HOME/.local/state}/agent-checks/runs.jsonl`), so
a dashboard can show how often each check runs and refuses per repo. `repo`
is origin's GitHub `owner/name` or null; the line holds no paths, messages,
branches or user names. CI and `tree` runs write nothing.
`AGENT_CHECKS_LOG=off` turns it off, and a failed write is silent. The
runner's header comment is the reference.

## Addendum (2026-10-26): the guard refuses persistent/* deletes

The guard also refuses deleting a remote `persistent/*` branch
(`git push <remote> --delete`/`-d`, a `:persistent/...` refspec, or
`gh api -X DELETE .../git/refs/heads/persistent/...`). Those branches outlive
their pull requests and hold data, and a private repo has no ruleset to stop
the delete.

## Addendum (2026-10-29): a warn-only pass, dated-phrasing

The runner gains its first check that never refuses, closing the last item
of [#348](https://github.com/Adam-S-Daniel/_agent-guidance/issues/348). After
the refusing checks, every event runs `.githooks/dated-phrasing.js` over the
same paths: it warns on dated history (an ISO date) and migration-relative
phrasing ("is now", "no longer", "moved to", ...) in the prose of every
`AGENTS.md` (its repo-specific half), `CLAUDE.md`, `SKILL.md` and
`agents-md/**`. That text loads into every session and is read as the rule
that holds now, so a story about what changed goes stale there; it belongs in
`docs/evidence/` or git ([ADR 0018](0018-incident-narratives-live-in-docs-evidence.md)).
It warns and never blocks, as [ADR 0017](0017-prompt-audit-runs-as-an-event-triggered-sweep.md)
requires of checks that grow out of the prompt audit: it never changes the
exit status, appears in the run log's `checks` only when it read a file, and
any failure of its own (no node or npm, an offline install) is one warning
line.

- **It parses Markdown with markdown-it**, because the fleet rule forbids a
  line scan for structure. The dependency is not vendored: a minified bundle
  in every repo's history is a gitleaks false-positive risk on repos whose
  scan reads full history. The sync delivers
  `.githooks/dated-phrasing/package.json` and `package-lock.json`, pinning
  markdown-it exactly with integrity hashes, and the runner installs them
  with `npm ci --ignore-scripts` into a cache keyed by the lockfile's sha256
  (`${XDG_CACHE_HOME:-$HOME/.cache}/agent-checks/dated-phrasing/`, under
  `$RUNNER_TEMP` in CI), only when a path in scope changed.
- **The script, the fleet allowlist and the two package files are managed**
  like the runner (`AC_DATED_FILES` in `scripts/sync.sh`), and this repo keeps
  byte-identical self-copies under `.githooks/`, which the suite compares.
- **Text that is right as written is allowlisted, not reworded.** The fleet
  list is `templates/agent-checks/dated-phrasing-allowlist.txt`, reviewed
  against every fleet repo's default branch; a repo adds its own lines in
  `.agent-checks/dated-phrasing-allowlist.txt`, which the sync never touches.
  An entry, `<owner/repo> <path> :: <text>`, silences the Markdown block
  whose source holds `<text>`.

## Addendum (2026-11-02): pr-tldr, and one edit to the added-once workflow

The owner asked that every pull request description begin with a
plain-English TLDR. The runner's `ci` event gains a `pr-tldr` check for it,
because this workflow is already a required check in every fleet repo, so
the rule reaches the fleet with no ruleset change.

- **The test is lexical, never a model.** In a `pull_request` or
  `pull_request_target` run the runner reads the description from the event
  payload (`$GITHUB_EVENT_PATH`) with node: after HTML comments, blank lines
  and a `_Requested by ..._` attribution line, the first line must be an ATX
  heading reading TLDR or TL;DR, with text under it before the next heading.
  The same description always gets the same answer, and the refusal says
  what is wrong and how to fix it. It never prints the description.
- **Bots are warned, not refused.** A pull request whose author's type is
  `Bot` (Dependabot, a GitHub App, github-actions) gets a warning line, so
  automation that cannot write a TLDR is not blocked. The runner decides this
  in one place, so it can be tightened later.
- **Pull requests opened before the cutoff are exempt**
  (`pr_tldr_cutoff`, 2026-11-03T00:00:00Z), so a pull request already open
  when the rule ships is not failed retroactively.
- **The sync makes one narrow edit to the workflow.** Item 2 above adds the
  workflow once and never overwrites it. A re-run reads the payload of the
  event that started the run, so only a new `edited` event sees a corrected
  description, and a repo whose workflow has a bare `pull_request:` trigger
  would stay red after the fix. The template lists
  `types: [opened, edited, reopened, synchronize]`, and for an existing
  `.github/workflows/agent-checks.yml` that runs the runner the sync adds
  `edited` to that trigger: a `types` line under a bare `pull_request:`, or
  the word added to a one-line `types: [...]` list. It reads the shape with
  yq, edits one line, and keeps the edit only when yq reads the same
  document with `edited` added; any other shape (an `on:` list, a block
  list) is left alone with a WARN naming the repo. A repo that runs the
  runner from another workflow (adam-agentskills' `ci.yml`) is not edited.
- **This does not conflict with Dependabot keeping the pin current.** The
  reason for item 2 is that Dependabot rewrites the workflow's `uses:` line,
  and an overwrite from the template would undo its bump. This edit never
  touches `uses:` or anything outside the `pull_request` trigger's `types`,
  so Dependabot's pin and the sync's trigger edit change different lines, and
  once `edited` is listed the sync leaves the file alone again.

## Addendum (2026-11-12): hosted sessions turn the git hooks on themselves

The runner is delivered to every repo, but a cloud session never ran it as a git hook. Config-based hooks need git 2.54, which cloud containers have, and adam-agentskills' `scripts/install-agent-hooks.sh --system` wires them, but the cloud setup script runs that installer only when an attached repo ships it, and most projects ship none. So no cloud commit or push was checked or logged, and the explorer's hook counts left cloud sessions out.

`fleet-memory.sh` is the one user-scope SessionStart hook every cloud session already runs, and the sync already delivers it to every repo, so it now does the wiring. In a hosted session only (`CLAUDE_CODE_REMOTE=true`, the test phases 2 and 3 of the usage hook use too), with a git version it can parse that is 2.54 or newer, and unless the include file exists and the system or global config already has an `includeIf` naming it (a partial install is repaired, entry by entry), it writes `~/.config/git/agent-hooks.inc` with the installer's exact text and adds the installer's nine `includeIf` entries (three owners times three URL forms), to the system config when that file is writable and to the global config otherwise.

- **Same fail-safe as the installer.** Nothing points at an absolute script path. Git ignores a missing include file, and a repo without `.githooks/agent-checks` runs nothing, so no state this step leaves behind can break a commit or push by itself.
- **A refusal is the point.** In a repo that has the runner, a pre-commit or pre-push check that refuses now stops the commit or push in a cloud session, as it does on a laptop. Fix the cause; do not use `--no-verify`.
- **Remotes in the hosted local-proxy form do not get the hooks.** The conditions match `github.com` remotes only, exactly as the installer's do, so a repo whose remote is `http://...@127.0.0.1:<port>/git/<owner>/<repo>` matches none of them. The matching must stay identical to the installer's.
- **It never fails the session start.** The step is a function run in a subshell with its output discarded; any error skips it, and the verdict line and exit code are unchanged. It is silent on success and idempotent.
- **No sibling script.** The sync and the plugin copies deliver `fleet-memory.sh` alone, so a helper beside it would not arrive. The step is a function in the file.
- **Opt-out.** `FLEET_GIT_HOOKS=off` skips it. The test suite sets it, so a cloud container running the suite does not edit its own git config.
- **The include text is copied, not read.** adam-agentskills is not available in CI, so `test_fleet_memory_git_hooks` embeds the expected text with a comment naming its source. If the installer's output changes, change both.
- **Their runs are uploaded.** With the hooks running, the cloud runs reach the private usage store as phase 3 of `guidance-load-record.sh` (ADR 0036, ADR 0037 addenda).

## Addendum (2026-11-26): the CI privacy scan

The pre-push `privacy` check (a denylist file, `~/.config/privacy-denylist.txt`) only protects a machine that has the file. The runner's `ci` event now runs the same checker, `.githooks/privacy-denylist.py`, over the whole change, so the `agent-checks` context every fleet repo already requires also refuses a denylisted term in:

- a line the range adds (`--diff BASE HEAD`; binary files are skipped, and a base the clone does not have scans the head commit's own diff, as the lint pass falls back);
- each commit's message and author and committer identity (`--commits-stdin`);
- the branch name (`GITHUB_HEAD_REF`, `--ref`);
- the pull request's title and body, read by the checker from `GITHUB_EVENT_PATH` (`--event-path`), never interpolated into shell.

The denylist is the `PRIVACY_DENYLIST` repository secret. A secret reaches a step only through its `env:`, so the delivered workflow's runner step passes `PRIVACY_DENYLIST: ${{ secrets.PRIVACY_DENYLIST }}`, and the sync patches an existing copy the same narrow way it adds `edited` (the shape read with yq, a lexical edit, yq proving only that key was added, else the file is restored and a WARN says to add the line by hand). Output follows the checker's rule: `path:line: pattern #N`, the place and pattern number only, never the matched text or a pattern; a path that itself holds a denylisted term is shown as `<path withheld>`. A path the range adds or renames to is matched too, empty and binary files included (their lines are not scanned, but their names are public); a pure rename adds no lines, so it does not re-flag the file's existing content. A trailing `\r` is dropped from each added line, so `^term$` anchors on CRLF files.

- **Enforced by default.** A match, or a checker that could not run (an invalid pattern, an unreadable event file, git failing, no python3), fails the job. Enforcement was switched on once repo-settings#231 showed the secret in every managed repo. `AGENT_CHECKS_PRIVACY_CI=warn` in the job's environment is the escape hatch: every outcome becomes a `::warning title=privacy::` line and the job passes.
- **A missing secret warns and skips, in both modes, for every author.** It does not fail closed. The runner is also synced to repos outside repo-settings' `fleet.yml` (dormant scratch repos) and copied by the acsi-kit to outside adopters who have no denylist, and failing closed would turn all of their pull requests red. A pull request from a fork, and a Dependabot one, gets no secrets, so it skips for the same reason. A managed repo that loses the secret is caught by repo-settings' drift report, not by a red build here. A secret that holds only comments or blank lines counts as missing.
- **Outside Actions** the scan runs only when a denylist file exists and says nothing otherwise.
- **Scope.** Public and private repos alike (a private repo can be made public later). Only the range is scanned, so old history does not turn a repo red; a full-history audit is a separate, local task.

## Addendum (2026-11-26): a comment that holds a denylisted term alerts the owner

A cloud session has no local denylist file, so a private term in its prompt can reach an issue or PR comment that no pre-push check sees. The sync now also delivers `templates/privacy-comment-alert/` (issue 636) under the same `agent_checks.deliver` switch:

- **`.github/workflows/privacy-comment-alert.yml`** runs on `issue_comment`, `pull_request_review_comment` (created, edited), `issues` (opened, edited) and `pull_request_review` (submitted, edited), with `contents: read` only. It is added once and never overwritten, and skipped like `agent-checks.yml` for a repo with `actions.lock` (add it by hand with tag-locked actions) or `platform.lock`.
- **`.githooks/privacy-comment-scan.py`** is managed like the runner. It reads the text from `$GITHUB_EVENT_PATH`, loads the `PRIVACY_DENYLIST` secret's patterns through `privacy-denylist.py` (same format, case-insensitive), and prints one word: `match`, `clean`, `skipped`, `no-denylist` or `error`. Only the step output holds `match` or `clean`; the log shows nothing else. It matches line by line, like `privacy-denylist.py`.
- **Alert only.** It never edits or deletes the text: an edit leaves history, and a delete could remove the evidence. On a match it mints an App token and dispatches `send-self-alert.yml` in the repository named by the `SELF_ALERT_REPO` variable (the route cms-platform's publish watchdog uses; `SELF_ALERT_APP_ID`, `SELF_ALERT_REPO`, secret `SELF_ALERT_APP_PRIVATE_KEY`). The dispatch inputs are public run metadata, so they carry fixed text naming the repository and the scanning run's URL, never the text, a pattern or a link to the comment. With the route unconfigured it warns on every run that scanned text (a trusted author), match or not, and says nothing otherwise; with no `PRIVACY_DENYLIST` it skips.
- **No oracle for outsiders.** On a public repo anyone can open an issue and read the run log and step graph, so a log that said "match" would let a stranger test guesses against the denylist. Two rules close that. First, only text from a trusted author is scanned: `author_association` OWNER, MEMBER or COLLABORATOR, or a `Bot` user, read from the event payload; anything else prints `skipped` and nothing is scanned (the threat is the owner's own agents posting a term; an outsider can post anything anyway). Second, the log and the step graph are identical for match and clean: no step's `if:` reads the result (the token mint and the send step depend only on the author being trusted and the route being configured), and no line or warning appears on one outcome only. The send step decides internally and never fails on a dispatch error, because a failure would show a match; the alert repository's own run is where a failed dispatch shows. A scan `error` may still fail the job, since it says nothing about a match.
- **Not a required check, and not path-filtered.** It runs on comment events, not on `pull_request` code, so it can never report on a PR's head and a required context would block every merge. Workflows for these events run the default branch's copy.
- **Bots are scanned too.** The workflow writes no comment, so it cannot loop, and a bot that posts the term is a leak like any other.

## Addendum (2026-12-09): action-release-age, and the job's token in the runner step

The fleet waits 7 days after a third-party action release before pinning it. Dependabot's cooldown holds back only Dependabot's own bumps, and `verify-actions-lock` checks pins against the lockfile, not release age, so a pin bumped by hand went unchecked. The owner chose a CI step over a git hook (issue 712): it needs no network allowance in cloud sessions, adds nothing to a commit, and runs once per pull request.

- **Where.** The runner's `ci` event runs `.githooks/action-release-age.js` for a `pull_request` or `pull_request_target` run only; a push re-reads what its pull request passed. Local hooks never run it. It is a sidecar like `dated-phrasing.js`, delivered and overwritten with the runner, and its one dependency, `yaml`, is pinned in the same `dated-phrasing/package-lock.json` and installed into the same cache.
- **Scope.** It does nothing unless the change touches `.github/workflows/**`, `.github/actions/**`, an `action.yml`/`action.yaml` or `actions.lock`, detected inside the step because the job is a required check and cannot use `on.paths`. It parses the files with `yaml` and checks only pins the head adds or changes, against the merge base: `actions.lock` entries (`owner/repo@tag`) and legacy `uses: owner/repo@<40-hex sha>`.
- **Age.** A release's `published_at`, else the tagged commit's committer date; a sha is dated by a release under 7 days old (among the newest 100) whose tag points at it, else its commit's date. A file the change does not touch is skipped when it does not parse, since its pins are the same at the base. Under 7 days refuses; exactly 7 passes.
- **Exempt, matching the action-bump policy** (third-party after the cooldown, security at once, own actions with no cooldown): owners `Adam-S-Daniel` and `jodidaniel`; a pull request opened by `dependabot[bot]`, because Dependabot applies the cooldown itself and skips it only for a security update; and a pull request whose description holds a line `Release-age-exempt: <GHSA id, CVE id or GitHub advisory URL>`, for a hand-made security bump. A line with no advisory id exempts nothing. The workflow's `edited` trigger re-runs the check after the line is added.
- **Fails closed.** An API answer it cannot use refuses as "could not check", naming the HTTP status and nothing else, never the body; so does a head file that does not parse, a missing `node`, or a `yaml` package that could not be installed.
- **The token.** It reads `GH_TOKEN` from the runner step's env. The delivered workflow passes `GH_TOKEN: ${{ github.token }}` (the job's `contents: read` token, which reads public repos' releases), and the sync adds that line to an existing copy with the same narrow edit as `PRIVACY_DENYLIST` (log key `token=`). A step without it asks the API unauthenticated, with a notice, and an exhausted anonymous limit refuses as "could not check" rather than passing. Repos whose workflow the sync does not edit (an `actions.lock` repo, `platform.lock`, a different shape) get the line by hand.

## Addendum (2027-01-01): a pull request template that opens with the TLDR heading

A pull request opened in the browser started with no TLDR heading, so its first `agent-checks` run failed ([skills-evals#1621](https://github.com/Adam-S-Daniel/skills-evals/pull/1621)). The sync now adds `.github/pull_request_template.md` beside the runner: the `## TLDR` heading and a hidden hint. It is added once, and only where the repo has no template GitHub would use, so a repo's own template or later edits stay.

- **The rule is unchanged.** The template left as it is still fails: the heading has no text under it.
- **A branch with one commit that has a description needs one move by hand.** GitHub puts that description above the template, so it lands over the heading. The hint says to move it below.
- **A file in each repo, not an account-wide default.** GitHub reads a default template from a public repository named `.github`, which would also reach repos outside the fleet that have no TLDR check.
