# AGENTS.md

> **Managed by [`_agent-guidance`].**
> Edit only below the `## Repo-specific additions` header.
> Everything above it will be overwritten on the next sync.

guidance-marker: fleet-full (transcript counts use this line; keep it)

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

## Automation vs branch protection

Fleet repos are PR-only on the default branch via ruleset, managed in
`repo-settings` (ADR 0001).

- Never design a bot that pushes to a protected default branch — rejected
  (GH013), even from its own workflows.

- **A required status check gets no `concurrency` group** when its job can
  fire twice on one head sha (label events, `opened` + `synchronize`): a
  cancelled run can win the context and block the merge for good.
  `cancel-in-progress: false` does not help (only the latest pending run
  survives), a shared group cancels older siblings, so make triggers pairwise
  disjoint; `push`/`synchronize`-only jobs may keep `cancel-in-progress:
  true`. Lock it with a test that parses the YAML.

- **Every `pull_request`/`push` workflow filters on its salient paths**
  (`/adam-coding-anywhere:workflow-path-audit`); update them when a step or
  dependency moves; table them in the repo's `AGENTS.md`.
  **A required check cannot use `on.paths`** — a missing check blocks the
  merge. Keep the trigger broad, detect salient changes in an early step,
  gate every later step on its output: the job still reports success.

## "The watch finished" is not "CI passed"

- **A pipe into `grep -q` is a race.** `grep -q` exits at the first match, so
  past the 64 KiB pipe buffer the writer dies 141 and `pipefail` reads a
  present marker as absent (20 trials per size: 48 kB 0/20,
  95 kB 18/20). Feed data as an argument or here-string —
  `grep -qxF -- "$m" <<<"$s"`.
  A size-dependent bug needs trials, not a probe; say how many.
  `$( ... || true )` is safe by accident — say so where you find it.

## A successful `git push` does not mean your commit exists

A pre-commit hook that refuses the commit does not stop the push: `git push`
pushes the base commit and prints an ordinary success. The
fleet's `secrets-scan` guard (cms-platform's `dev-hooks-sync.yml`) FAILS
CLOSED without `gitleaks` on `PATH`, which a fresh container lacks.

- **Verify the commit, not the push:** `git log --oneline -1` shows your
  message and `git status --short` is clean, or `git rev-parse HEAD` differs
  from `git rev-parse origin/<base>`.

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

- **Suppress by value, never by path.** A `paths` entry skips the file before
  any rule runs.

## Pinning GitHub Actions

- **The runner runs whatever commit the lockfile names**, even off-tag:
  require `Adam-S-Daniel/verify-actions-lock` (fails on a pin error) and
  the Require lockfile policy. Review `actions.lock` as pins.
- **Wait 7 days after a third-party release**, else pin the previous.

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

- **A live-test prompt states the credential boundary** — which
  `HOME`/profile, what it may read, and that it must not copy real
  credentials to pass: a throwaway one, or none; else it's the operator's
  call.
- **A scratch tree can still reach production.** `cp -a` copies
  `.git/config`, so a copy inherits `origin`; but `git remote remove origin`
  in a `git worktree` strips the PARENT's remote. Run
  `/adam-coding-anywhere:disarm-inherited-reach` before disarming.

## Skills ecosystem

- New reusable skills graduate into the registry (sensitive ones in
  `adam-agentskills-private`); a long skill splits across files.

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

## Rules a hook or check enforces

- Start every PR description with a `## TLDR` heading and one to three plain-English sentences; only an attribution block may precede it (the `agent-checks` pr-tldr check refuses it in CI otherwise).
- End each PR or issue body, comment, review or reply with `<sub>🤖 Written by <agent> on behalf of @Adam-S-Daniel</sub>` (`Claude Code`/`Codex`), and never submit an APPROVE review (the `github-write-marker.sh` PreToolUse hook blocks both).
- A memory note under `~/.claude/projects/*/memory/` is a pointer: its `metadata.home` names the copy as `<owner>/<repo>:<path>` (the `memory-home` Stop hook blocks a session that wrote one without it; a `type: user` note about the person is exempt).
- A `Captures:` commit trailer reads `Captures: check|skill|section <id> asked|approved|unasked [memory]` (the `captures-cause` check in `agent-checks` refuses one that does not say who chose the target).
- Commit with the `...@users.noreply.github.com` identity and keep this machine's account name or hostname out of branch names and commit messages (the `privacy` and `local-identity` checks in `agent-checks` refuse the push or file).
- Never delete a `persistent/*` branch (the `persistent-delete` check in `agent-checks` refuses it).
