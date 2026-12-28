# Routine: lockfile weekly check

**Fires:** weekly, Monday 9:59 AM US Eastern
(`CRON_TZ=America/New_York 59 9 * * 1`), from a claude.ai scheduled task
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

- **Scheduled task settings.** Schedule weekly, Monday 9:59 AM,
  America/New_York. Model: Opus 5.6, set explicitly on the task, never left
  to a default: the run reviews an upstream release diff for changes that
  could fail a lockfile. Push notifications on. Connectors: the GitHub
  connector only. Repositories: the lockfile repos `scripts/lockfile-scan.sh`
  reports ([Scope](#scope)), 19 on 2026-12-24 with
  `Adam-S-Daniel/_agent-guidance` among them, plus four fleet repos without a
  lockfile, attached so that the scan can read them:
  `Adam-S-Daniel/claude-plan-usage-estimator`, `Adam-S-Daniel/cms-platform`,
  `Adam-S-Daniel/adamdaniel.ai` and `jodidaniel/jodidaniel.com`.
- **Take a deleted repo off the task the day it is deleted.** The session
  clones every attached repo before it starts, and one that no longer exists
  stops the run: the 2026-12-21 run failed with
  `ROUTINE_RUN_FAILURE_REASON_REPO_SETUP_FAILED` on `scratch-claude-001`,
  which its owner had deleted.
- **Prompt, exactly:**

  > Read and follow `docs/routines/lockfile-weekly-check.md` in
  > `Adam-S-Daniel/_agent-guidance` (origin/main).

## Scope

The lockfile repos are every fleet repo, under both owners, whose
`.github/workflows/actions.lock` pins `adam-s-daniel/verify-actions-lock`,
plus verify-actions-lock itself.

First call `add_repo` with `access: "push"` for `Adam-S-Daniel/aws-estate` and
`Adam-S-Daniel/claude-platform`, for this session only (never pass
`save_to_project`). Both are private and not attached to the task, and the
scan reads through `gh api`, which refuses an unattached repo. Agents may
attach repos to a scheduled task's session (ADR 0053). A refusal is that
repo's result: report it as not read, with the reason.

Then run
`SYNC_OWNERS="Adam-S-Daniel jodidaniel" scripts/lockfile-scan.sh 4A` from a
checkout of `Adam-S-Daniel/_agent-guidance` (origin/main). It derives the
repos from `repos.yml`, plus the names on its command line, and a
contents-API probe of each one's `actions.lock`. The command-line names are
the lockfile repos `repos.yml` does not name (on 2026-12-15, only `4A`;
`scratch-claude-001` left the list when the owner deleted it); a run that
finds another names it in its report, and the owner adds it here. The script
then prints one row per lockfile repo: the pinned verify-actions-lock tag, its
open lockfile or Dependabot github-actions PRs, each such head's
check-run conclusions and combined status, and the check-run conclusions on
the default branch's latest commit. Below the rows it prints gh-actions-lock's
newest release tag beside the version we install, and verify-actions-lock's
open issue numbers. Its last line is
`Lockfile repos: <n>; NOT REACHED: <names or none>`; exit 2 means a repo was
not reached, and an `Unreadable (404...)` line names candidates no owner's
credential could see. A repo it names as NOT REACHED is a finding, never a
pass, and a 404 is never "gone". Two kinds of name are not findings. The
script tries each name under both owners, so ignore a pairing when the same
name was read under the other owner. `superoutrigger` belongs to a third
owner (`repos.yml`, `cron_coverage.out_of_scope`) and is out of scope. Read
repos the script could not reach anonymously (`git ls-remote`, a shallow
clone) and say which you could not read. Its output is steps 1 and 2: do not
read any of it again. Nothing changed when it shows no newer tag, no open
issue, no open PR older than two days, and only `success`, `neutral`,
`skipped`, `cancelled` or unfinished checks: go straight to step 5, and give
any `cancelled` count from its row without reading the runs. A quiet week
takes four tool calls at most (this file, the two `add_repo` calls, the scan).
Attach any other repo with `add_repo` only when a step needs to change it.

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

1. **Upstream.** The scan's `Upstream gh-actions-lock` line. When the newest
   tag is newer than ours, step 4 applies.
2. **Our side.** The scan's rows and its issues line; read an open issue it
   names (an upstream-release-watch issue is step 4). On a default branch,
   report any conclusion other than `success`, `neutral` or `skipped`; an
   unfinished run is not a finding. A Dependabot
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
