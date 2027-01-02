# AGENTS.md

> **Managed by [`_agent-guidance`].**
> Edit only below the `## Repo-specific additions` header.
> Everything above it will be overwritten on the next sync.

guidance-marker: fleet-full (transcript counts use this line; keep it)

Only what is **specific to this account and learned the hard way**; depth
lives in each repo's `docs/` and the skills registry. Delivered once per
session to BOTH `~/.claude/CLAUDE.md` and `~/.codex/AGENTS.md`, so a rule for
every agent goes here, not in `~/.claude/AGENTS.md` (one tool only). Keep it
under 26 KiB. The incident behind each rule:
`docs/evidence/base-md-incidents.md`.

## Working in these repos

- **An issue or PR labeled `on-hold` is paused by the owner.** Do not work on
  it (no commits, reviews, merges, closing or follow-ups that do it); read,
  cite and list it as on hold without asking again. A held PR stays open.
  Only the owner adds or removes the label, or an agent the owner directs in
  that session.
- Fix what was asked: no speculative features, premature abstractions or
  unused helpers. Prefer editing an existing file over creating one.
  Removing unused code, config and docs counts as much as closing a gap.
- A public interface change updates its tests; new behavior gets a test, a
  bug fix a regression test. Run the suite before calling a task complete;
  say what you ran.
- **A local test that fails without your change gets an issue** in that repo,
  labeled `agent-ready`, unless an open one covers it. A mention is not
  enough.
- **American English spelling** in all text you add or change, comments and
  commits included: behavior, color, -ize.
- Tests are deterministic: no sleeps, network or wall-clock time.
- **Keep full numeric precision until the final output:** round or truncate
  only at the display or write. A count that a report or model depends on
  comes from a script that can be re-run, never from a count made by hand.
- **A lint or check that reasons about code SHAPE** (which functions exist,
  nesting, a call's arguments) **parses an AST, never a regex or line
  scan**: `acorn`/`acorn-walk` for JS, `yaml` for YAML; regex only for a
  lexical token.

## Pasted config is a stub

A pasted routine prompt or setup script only runs or reads a repo file.

## Finding your unknowns

On unfamiliar code, a new domain or subjective criteria, use the
**`finding-unknowns`** skill. Durable findings go in the repo, not agent
memory: a note in `~/.claude/projects/*/memory/` is a POINTER whose
`metadata.home` names the repo copy as `<owner>/<repo>:<path>` (a
`type: user` note about the person is exempt).

## Turn lessons into checks, skills and guidance

When a mistake, an owner correction or a procedure you had to work out
could recur, capture it before you finish, unasked (the one addition "fix
what was asked" allows), in its own commit:

- **A check first**, when a commit can show the problem: fleet-wide in
  `_agent-guidance`'s `templates/agent-checks/agent-checks`, one repo's in
  `.agent-checks/local.sh`.
- **Else a skill** for a multi-step procedure, in the skills registry.
- **Else guidance**: `_agent-guidance`'s `agents-md/base.md`; one repo's
  below its `## Repo-specific additions`.

Name each in a commit trailer:
`Captures: check|skill|section <id> asked|approved|unasked [memory]`
(approved: you proposed it; memory: from a note).

## Workstation layout

- Clones live under Windows
  `D:\repos\<github-owner-or-org>\<repo>` (never `C:\Users\<user>\...`),
  WSL `~/repos/<repo>`.

## Security

- Validate anything crossing a trust boundary — user input, API responses,
  file contents.
- **Escape or encode untrusted data for each context it reaches**, just
  before it is placed there, with a well-established library or built-in
  (else a thoroughly vetted algorithm): HTML text or attribute, URL, YAML,
  SQL (parameterized queries), shell (arrays). Rejecting or stripping
  characters does not replace it.
- Never commit secrets, credentials or `.env` files, or disable TLS
  verification, authentication or CSRF protection.
- **Automation authenticates as a scoped GitHub App, not a PAT.**

## Data exposure in CI and public repos

CI logs, summaries, artifacts, run pages and git history are public on a
public repo.

- **Never print personal or sensitive data to a log** — emails, contacts,
  names, IDs, mailbox counts, tokens. Deliver results out-of-band (email the
  account itself); log a non-identifying status.
- **Don't interpolate `${{ inputs.* }}` / `${{ github.event.* }}` into a
  `run:` block** — the rendered command is echoed. Read inputs from
  `$GITHUB_EVENT_PATH`; `::add-mask::` sensitive values first.
- **Sensitive config goes in secrets**, not inputs or `vars`.
- **Sanitize error output** — never dump an API/HTTP body; log a status code
  plus error type, the data-bearing call inside the try/catch.
- **Least privilege:** minimal `permissions:` (usually `contents: read`);
  require approval for outside-collaborator fork PRs.
- **Fixtures use `example.com` / `example.net` only.**
- **Sanitize before the first commit.** Committed sensitive data means
  rewriting history, deleting every ref to it (branches, tags, PRs) and
  force-pushing — the one sanctioned force-push.
- **Commit with the `…@users.noreply.github.com` identity** on public repos.

## Read before you start

Under https://github.com/Adam-S-Daniel/_agent-guidance/blob/main/docs/reference/:

- `settings-schema-design.md`: config keys, flags, fields
- `network-allowlists.md`: editing either egress allowlist
- `code-scanning-alerts.md`: reading alerts when the token gets 403

## Eval rules

Link skills-evals' `docs/rules.md`; never restate one.

## Automation vs branch protection

Fleet repos are PR-only on the default branch via ruleset, managed in
`repo-settings` (ADR 0001).

- Never design a bot that pushes to a protected default branch: rejected
  (GH013), even from its own workflows. Generated data goes on a
  `persistent/<purpose>` branch, treated as untrusted; never delete one.
  For any other bot write path, read `repo-settings`' ADRs first.
- **A required status check gets no `concurrency` group and no `on.paths`**:
  a cancelled or missing run blocks the merge. Keep the trigger broad, detect
  salient changes in an early step, gate every later step on its output.
- **Every CI job on pull requests is a required check** unless the repo's
  `AGENTS.md` documents why not. Ship the job and its ruleset change in one
  PR.
- Other `pull_request`/`push` workflows filter on their salient paths; table
  them in the repo's `AGENTS.md`.

## Two GitHub connectors, and which one you are holding

A session may hold `mcp__github__*` (attached repos; Actions tools),
`github-mcp` (the claude.ai connector, its prefix varies; its own repo list),
`gh`, or several. Check which before writing.

- Each can merge, push and delete, even where it has fewer tools.
- `github-mcp` reads CI with `pull_request_read`: read BOTH `get_check_runs`
  and `get_status`, which can say `pending` while every check run is green.

## Agent-made GitHub contributions carry a marker

They post as Adam
([ADR 0023](https://github.com/Adam-S-Daniel/_agent-guidance/blob/main/docs/decisions/0023-mark-agent-contributions.md)),
so each PR or issue body, comment, review or reply ends with
`<sub>🤖 Written by <agent> on behalf of @Adam-S-Daniel</sub>`
(`Claude Code`/`Codex`); a PR or issue you open gets `agent-authored`;
commits keep `Co-Authored-By:` and add `Agent: claude-code`/`codex`.
Explain a merge, close or label change in a marked comment.
**Never submit an APPROVE review**: it cannot be marked. The
`github-write-marker.sh` hook enforces it.

## PR descriptions open with a TLDR

Start every PR description with a `## TLDR` heading and one to three
plain-English sentences on what changes and why; only an attribution block
may precede it (`agent-checks` enforces it).

## A GitHub 404 means "not authorized", not "not there"

Never report a repo, PR or branch gone on a 404 alone: GitHub answers 404 when
the credential cannot see it. Probe the repo itself (`git ls-remote`, or the
other connector) and say what you checked with.

## The fleet spans TWO owners, and a scoped search will not say so

`Adam-S-Daniel` and `jodidaniel`, both in `SYNC_OWNERS` (_agent-guidance's
`sync.yml` and sibling workflows): enumerate it, never hardcode one. A
query scoped to one owner returns a plausible, complete-shaped, wrong
result (a `user:Adam-S-Daniel` search "proves" jodidaniel.com has no
`skills.lock`).

- **Prefer the fleet's registries** (`repos.yml`, `fleet.yml`,
  `cron_coverage.fleet`) to a search index; a zero result is weak
  evidence. **To ask whether repo X has file Y, ask the repo**
  (`git ls-remote`, the contents API).
- **Your session's reach is not the fleet's shape** — it is per-session and
  may miss an owner; "I cannot see it" and "it does not exist" differ.
- **The DENOMINATOR is the part that lies.** Enumerating local checkouts
  errs both ways (three deleted repos counted, a live one missed).
  Take it from a registry or the remote, never the disk, and say which.

## "The watch finished" is not "CI passed"

Never read pass/fail off a watch command's exit code: in `cmd | tail` `$?` is
`tail`'s, a backgrounded watch reports that pipeline code, and `tail -N`
hides FAILURE lines.

- Capture the real code with `${PIPESTATUS[0]}`, or don't pipe the watch.
- After any CI watch, query the conclusions and report the parsed result:

  ```bash
  gh pr view <n> --repo <owner>/<repo> --json statusCheckRollup --jq \
    '.statusCheckRollup[] | (.conclusion // .state) as $c
     | select($c != null and $c != "SUCCESS" and $c != "NEUTRAL")
     | "\(.name // .context): \($c)"'
  ```

  A check run carries `.conclusion`, a legacy status `.state`; filter on one
  and the other reads clean. "Watch done" means "now verify".
- **A pipe into `grep -q` is a race.** `grep -q` exits at the first match, so
  past the 64 KiB pipe buffer the writer dies 141 and `pipefail` reads a
  present marker as absent (20 trials per size: 48 kB 0/20,
  95 kB 18/20). Feed data as an argument or here-string —
  `grep -qxF -- "$m" <<<"$s"`.
  A size-dependent bug needs trials, not a probe; say how many.
  `$( ... || true )` is safe by accident — say so where you find it.
- **`gh api ... --jq` on an HTTP error prints the raw error body to stdout**,
  so `|| true` captures it. Discard explicitly:
  `out=$(gh api ... --jq '.foo') || out=""`.

## A successful `git push` does not mean your commit exists

A pre-commit hook that refuses the commit does not stop the push: `git push`
pushes the base commit and prints an ordinary success. The
fleet's `secrets-scan` guard (cms-platform's `dev-hooks-sync.yml`) FAILS
CLOSED without `gitleaks` on `PATH`, which a fresh container lacks.

- **Verify the commit, not the push:** `git log --oneline -1` shows your
  message and `git status --short` is clean, or `git rev-parse HEAD` differs
  from `git rev-parse origin/<base>`.
- **`&&`-chain commit into push**; a newline or `;` lets a refused commit
  become a pushed branch.
- **Install the tool; skip the bypass.** `SKIP_SECRETS_SCAN=1` is for
  emergencies; the binary is one `curl` away.
- **A push can carry the WRONG ref while both checks pass.**
  `git push -u origin <name>` pushes the LOCAL branch of that name, maybe
  not the one you are on (the commit lands on `main` and the push
  updates a stale local branch). The only check naming commit AND
  remote branch: `git merge-base --is-ancestor <sha> origin/<branch>`, after
  every push.

## Dependency updates

Dependabot `cooldown`: `default-days: 7`, `semver-major-days: 30` (not
`github-actions`); advisories and own actions (`exclude` `Adam-S-Daniel/*`,
`jodidaniel/*`) skip it; unset waits 3 days; leave
`semver-minor-days`/`-patch-days` undefined. Action bumps auto-merge once it
passes. **By hand**: newest release past 7 days
(`npm view <pkg> time --json`), pinned exact. **Harness CLIs are unpinned**
(Claude Code, Codex; not `uses:` or SDKs): a run installs npm `latest`;
record the version and models.

## A name you choose becomes data a scanner reads

gitleaks' `generic-api-key` rule fires on a keyword next to a
high-entropy value:

```
access  auth  api  credential  creds  key  passwd  password  secret  token
```

Any generated file serializing such a `name: value` beside a hash looks like
a leak: **`cms-platform-secrets`** in `skills.lock` turned both consumer sites
red on every push (PR lane scans `base..head`, push lane full history; the
name outlives a rename).

- **Check a name against that list** whenever it lands in a generated
  artifact; name the purpose (`consumer-repo-provisioning`), not the
  sensitive noun.
- **Fix it at the source, not with an allowlist.** A `.gitleaksignore`
  fingerprint is `<commit>:<file>:<rule>:<line>` — repo-unique, unpropagable.
- **Do not lean on a scanner's internals.** `sha256:<hex>` dodges the rule
  only because `:` is outside its capture class.
- **Suppress by value, never by path.** A `paths` entry skips the file before
  any rule runs.

## A test that can signal can kill every session

A mocked pid became `kill(-1, SIGKILL)`; every user process died
([evidence](https://github.com/Adam-S-Daniel/_agent-guidance/blob/main/docs/evidence/2026-10-04-killpg-on-a-mocked-pid.md)).

- **Code that signals refuses any pid or group but an `int` > 1**, before the
  call.
- **A test that mocks a spawn patches every signal call** the code can reach.
- **A sandboxed 137 with no OOM is a finding.** Never escalate out
  (`require_escalated`, `dangerouslyDisableSandbox`); it contained the
  kill. Find what sent the signal.
- **A session that dies mid-verifier is evidence against it.** After a
  restart, find what killed it (journal, 137, `dmesg`) before re-running:
  resumed agents re-running the suite made one kill fifteen.
- **Run spawning or signaling suites in a PID namespace:**
  `unshare --user --map-current-user --pid --fork --mount-proc -- <cmd>`.

## Subagent delegation (model routing)

- **Every delegation passes `model`** (code, review, plan, research); unset,
  it inherits yours. `haiku` for search, log extraction, test-checked
  mechanical edits, never security review; `sonnet` for clear-spec
  implementation you review; `opus` for fresh-context correctness review,
  and security review at `effort: "high"`. Else effort `medium`, never
  `max`.
- **Do judgment and ~10-call tasks yourself** (plan, architecture, root
  cause, the spec); delegate bigger implementation. Fork (your model and
  context) only under ~100k tokens. A child that skips this file
  (Explore/Plan, `omitClaudeMd`) needs constraints in its prompt.
- **Each call re-reads all context**: past ~150k tokens, hand off to a fresh
  session; keep tool output small; poll with scripts, not models.
- Delegated work is done when a verifier exits 0: name the exact command,
  run LAST (a trailing `echo $?` hides the tool's code), and require its
  code back. "Cannot run it" is BLOCKED; a count off-spec, stop-and-report;
  a self-contradicting report ("2 failed", "exit 0"), re-run it. **Prove the
  verifier can fail first:** `python3 test_foo.py` with no `__main__` block
  exits 0 having asserted nothing. Name the RUNNER
  (`python3 -m pytest <paths> -q`), never the file, and require the test
  COUNT too.
- **A working subagent OWNS the tree — do not commit or push under it.** A
  push mid-flight plus its `git commit --amend` diverges a published branch
  (recover by reset and a fresh commit, never force-push), and its
  `git checkout -- <file>` discards your edits. Wait for a clean
  `git status` plus a recorded result; decline a stop hook's "commit and
  push" nudge.
- **A subagent that has REPORTED can still be holding the tree**: its
  BACKGROUND CHILDREN are not reaped Check for descendants
  (`ps -eo pid,etimes,cmd | grep '[y]our-command'`); `md5sum` inputs before
  and after (differ → not evidence); prefer a per-run output path; kill
  orphans, and say so.
- **A subagent that goes quiet is not working — check activity, not the
  clock.** Watch its transcript's mtime, with threshold and fallback preset.
- **A live-test prompt states the credential boundary** — which
  `HOME`/profile, what it may read, and that it must not copy real
  credentials to pass: a throwaway one, or none; else it's the operator's
  call.
- **A scratch tree can still reach production.** `cp -a` copies
  `.git/config`, so a copy inherits `origin`; but `git remote remove origin`
  in a `git worktree` strips the PARENT's remote. Run
  `/adam-coding-anywhere:disarm-inherited-reach` before disarming.

## Skills ecosystem

- The registry is `Adam-S-Daniel/adam-agentskills`; invoke
  `/<plugin>:<skill>`. New reusable skills graduate into it (sensitive ones
  in `adam-agentskills-private`); a long skill splits across files.
- A repo gets skills only with an entry in `_agent-guidance`'s `repos.yml`
  AND its own committed `skills.lock`. One without may be deliberately out.
- A skill missing or stale: `/adam-coding-anywhere:skills-doctor`.

## Git practices

- Concise commit messages that explain *why*; one logical change per commit.
  Never amend published commits or force-push shared branches.
- **Merge with a merge commit — `gh pr merge --merge`.** Squash and rebase
  are off (`--squash` fails; do not offer it) except the three
  cms-platform-managed repos (`cms-platform`, `adamdaniel.ai`,
  `jodidaniel.com`), kept for Decap publishing. Squash strands commits a
  lockfile pins by sha (`cannot resolve ref`).
- **A closing keyword before `#N` or an issue/PR URL, any repo, closes it,
  PRs too**, from a PR body or any commit message; backticks don't help,
  and linked issues won't show it. To close: `Closes #N`, not
  `For #N`; else omit it. After merging, check what should stay open is.
- **Before a PR, `git log origin/<base>..HEAD --oneline` lists only this
  task's commits.** A reusable worktree (`.claude/worktrees/<name>/`) carries
  stale WIP, once a commit that *deleted* files the task edits. Anything
  extra: `git checkout -b <new> origin/<base>` and redo the work.
- **One worktree per independent coding session**, pre-authorized: reuse it
  on resume, not per turn; edit, build, test there, leaving other checkouts
  untouched. If creation fails, resolve or explain before using the shared
  checkout. No git: a separate copy. Read-only tasks and requested
  global-settings changes use targets directly.
