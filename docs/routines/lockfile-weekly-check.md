# Routine: lockfile weekly check

**Fires:** weekly, Monday 8:59 AM US Eastern
(`CRON_TZ=America/New_York 59 8 * * 1`), from a claude.ai scheduled task
named `Lockfile weekly check`, made on the Routines page (account level, not
in a project). Each fire starts a fresh session with no memory of earlier
runs, so everything it needs is here or in the repos. The prompt is short and
points here, so the procedure changes by pull request.

It keeps [`Adam-S-Daniel/verify-actions-lock`](https://github.com/Adam-S-Daniel/verify-actions-lock),
the shared check behind [ADR 0024](../decisions/0024-actions-pin-through-lockfiles.md),
on a current, reviewed `github/gh-actions-lock`, and the fleet's lockfiles
green. That repo's own `upstream-release-watch.yml` already opens an issue
there when a newer gh-actions-lock release is past the 7-day wait; this
routine does the work that issue asks for, up to a pull request.

## The trigger

- **Scheduled task settings.** Schedule weekly, Monday 8:59 AM,
  America/New_York. Model: Opus 5.5, set explicitly on the task, never left
  to a default: the run reviews an upstream release diff for changes that
  could fail a lockfile. Push notifications on. Connectors: the GitHub
  connector only. Repositories: `Adam-S-Daniel/_agent-guidance` plus the 20
  lockfile repos listed in [Scope](#scope).
- **Prompt, exactly:**

  > Read and follow `docs/routines/lockfile-weekly-check.md` in
  > `Adam-S-Daniel/_agent-guidance` (origin/main).

## Scope

The lockfile repos are every fleet repo, under both owners, whose
`.github/workflows/actions.lock` pins `adam-s-daniel/verify-actions-lock`,
plus verify-actions-lock itself. On 2026-12-14 there were 20 (the run of
that day found two the list of 2026-12-12 lacked, `4A` and
`scratch-claude-001`):

- `Adam-S-Daniel/verify-actions-lock`
- `Adam-S-Daniel/4A`
- `Adam-S-Daniel/_agent-guidance`
- `Adam-S-Daniel/acsi-kit`
- `Adam-S-Daniel/adam-agentskills`
- `Adam-S-Daniel/adam-agentskills-private`
- `Adam-S-Daniel/ai-usage-dashboard`
- `Adam-S-Daniel/claude-memory-map`
- `Adam-S-Daniel/fastmail-actions`
- `Adam-S-Daniel/jc`
- `Adam-S-Daniel/repo-settings`
- `Adam-S-Daniel/rss-inator`
- `Adam-S-Daniel/scratch-claude-001`
- `Adam-S-Daniel/scratch-jules-001`
- `Adam-S-Daniel/security-alerts`
- `Adam-S-Daniel/skills-evals`
- `Adam-S-Daniel/waiting-feed`
- `Adam-S-Daniel/wsl-automation`
- `jodidaniel/scratch-claude-002`
- `jodidaniel/squarespacetemp`

Each run also checks `repos.yml` on `main` and a live repo listing of both
owners for a repo that gained or lost a lockfile since, and reports it so
this list can be updated. Attach each repo with `add_repo` before reading
it; when that fails, read it anonymously (`git ls-remote`, a shallow clone)
and say which repos you could not read. Never treat a 404 as "gone".

**A listing that was refused is a finding, not a pass.** If the session
cannot list an owner's repos (a cloud session may be refused anything
outside its attached repos), say so in the report, name the owner, and say
that a repo which gained a lockfile since this list was written would not
have been seen. Never report "no new lockfile repos" from a listing that
did not run.

Repos without an `actions.lock` are out of scope: `cms-platform`,
`adamdaniel.ai` and `jodidaniel/jodidaniel.com` stay on full SHA pins by
design (ADR 0024).

## Each run

1. **Upstream.** List gh-actions-lock tags with
   `git ls-remote --tags https://github.com/github/gh-actions-lock`
   (dereference annotated tags with `^{}`). Compare with `VERSION` in
   verify-actions-lock's `scripts/install.sh`.
2. **Our side.** In verify-actions-lock: tags, open issues (including any
   upstream-release-watch issue) and open PRs. In each lockfile repo: which
   verify-actions-lock tag `actions.lock` pins, open Dependabot or lockfile
   PRs, and the check-run conclusions on `main`'s latest commit
   (`gh api repos/<owner>/<repo>/commits/<sha>/check-runs`; report any
   conclusion other than `success`, `neutral` or `skipped`). A Dependabot
   bump of an own action takes no cooldown and the daily
   `dependabot-auto-merge.yml` sweep merges it once CI passes; one left open
   for more than two days is a finding, with the reason from the sweep's
   latest log.
3. **Fix what is ours.** This step covers only two kinds of open PR in the
   lockfile repos: lockfile PRs (any PR that changes `actions.lock`,
   Dependabot's bumps included) and PRs this routine opened (head branch
   `lockfile-weekly/*`). Skip any PR labeled `agent-working` or
   `agent-blocked`: another agent holds it. On a PR in scope that is red or
   conflicted: merge the base branch in (never rebase or force-push), keep
   locked-tag pins, regenerate `actions.lock` with `gh actions-lock
   --no-narrow`, run the repo's own tests, push only if they pass, and
   confirm with `git merge-base --is-ancestor <sha> origin/<branch>`. On a
   Dependabot PR, comment `@dependabot rebase` instead of pushing: a push to
   its branch stops Dependabot from maintaining it.
4. **Adopt a new gh-actions-lock release** once it is at least 7 days old
   and not a prerelease:
   1. Read the diff between the pinned tag and the new one, and name every
      change that could fail a lockfile that passes today.
   2. Download the `linux-amd64` asset into its own empty directory. Check it
      with `gh attestation verify <file> -R github/gh-actions-lock`, and check
      its SHA-256 against the digest upstream publishes in
      `verify/checksums.json` at its `verify/<version>` tag. If either check
      cannot run, say so in the PR.
   3. Run the new binary's `--verify-local` on `main` of every lockfile repo,
      and its full `--verify` wherever the session can read the pinned
      actions. Show that a lockfile with one entry removed fails.
   4. Open (or update) one verify-actions-lock PR, from a branch named
      `lockfile-weekly/gh-actions-lock-<version>`, that changes `VERSION` and
      `SHA256` in `scripts/install.sh` together, updates the README's pinned
      version and digest, and adds a `CHANGELOG.md` entry headed with the next
      minor version. `self-verify` skips on a PR that changes no workflow
      file, so dispatch `ci.yml` on the PR branch and link the run that
      verified with the new binary. Stop there.
5. **Report.** End with a short summary that leads with anything Adam needs
   to decide or do, each with its link. If nothing changed and nothing needs
   him, say so in one line.

## Never without Adam's explicit approval

Merging, releasing or tagging; posting or commenting anywhere outside our own
PRs (nothing in `github/*` repos, and no cross-repo `#` references to them in
a PR body, which post a backlink there); changing repo settings or Actions
policies, including Require lockfile; approving a `plugin-runtime-review`
deployment; or touching anything labeled `on-hold`.

Every PR body starts with `## TLDR` and ends with the agent marker, every PR
gets the `agent-authored` label, and every commit carries an
`Agent: claude-code` trailer.
