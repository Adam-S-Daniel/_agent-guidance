# 0056 — The sync proposes workflow-file changes by pull request

**Status:** Accepted (2026-12-14). Narrows the direct push the sync has made
since the App's ruleset bypass (repo-settings ADR 0001) for one kind of file.

## Context

`scripts/sync.sh` commits each consumer's changes and pushes them straight to
its default branch, through the sync App's ruleset bypass. That push skips
the consumer's required checks. For `AGENTS.md`, the contributor rules and the
hook scripts that costs little: they do not change what CI runs. A change to a
file under `.github/workflows/` does. On 2026-11-26 a patch to the delivered
`agent-checks.yml` left fastmail-actions' `main` red for 5.7 days, and no
check had run on it before it landed.

Measured from the logs of the 40 `sync.yml` runs from 2026-11-15 to
2026-12-14 ([issue 757](https://github.com/Adam-S-Daniel/_agent-guidance/issues/757), H7):

- 26 runs pushed to at least one consumer;
- 7 of those carried a workflow-file change (`agent-checks.yml`,
  `privacy-comment-alert.yml`, `dependabot-auto-merge.yml` or
  `actions.lock`), to 1 to 18 repos each;
- the other 19 were `AGENTS.md`, contributor-rules or hook deliveries only.

So moving only workflow files to pull requests touches about a quarter of the
runs that fan out, and leaves the common delivery as it is.

On 2026-12-14 the owner decided (owner decision 3 in issue 757): sync patches
to consumer workflow files move to pull requests; everything else stays
direct; hook-only deliveries do not skip the consumer's push CI.

## Decision

- **Every staged path under `.github/workflows/` is split off** before the
  commit: a new workflow, a patch to an existing one, and an `actions.lock`
  edit alike. A new workflow runs on the default branch as soon as it lands,
  so it carries the same risk as a patch.
- **The rest is committed and pushed directly**, as before, and runs the
  consumer's push CI there. No `[skip ci]` is added.
- **The workflow files are committed on top of that** and force-pushed to
  `agents-md-sync/workflows`, and a pull request is opened from it, with a
  `## TLDR` body naming the files and this ADR. Auto-merge is armed with a
  merge commit (squash as the fallback, as the existing fallback does), so the
  pull request merges when the consumer's required checks pass.
- **The force-push guard is shared.** `guard_sync_branch` refuses to force
  over any commit on the branch not written by the sync's own identity, the
  rule the protected-branch fallback already kept; the run then fails for that
  repo and names the committer.
- **A re-run while the pull request waits moves no ref**: if the branch's
  tree already equals the one this run built, it is left alone.
- **Where the direct push is rejected** (the protected-branch fallback), the
  rest already goes by pull request, so the workflow commit rides that same
  pull request as a second commit instead of opening another.
- The commit message for the rest describes only the rest: the flags that
  name workflow changes are cleared once those files are split off, and their
  notes move to the workflow commit.

## Consequences

- A consumer's required checks run on every workflow change before it lands.
  A change that fails them stays in an open pull request instead of turning
  `main` red.
- A repo that requires no check gets no protection from this: `gh pr merge
  --auto` merges at once when nothing is pending, which is no worse than the
  direct push it replaces.
- Until the pull request merges, the drift report and each later sync see the
  workflow as still out of date. That is true, and the sync does not push
  again unless the proposed tree changes.
- A person who closes the pull request without merging gets a new one on the
  next sync that still finds the change missing. Stopping a delivery is done
  in `repos.yml` or the template, not by closing the pull request.
- The sync App needs pull-request write access on every consumer, which the
  fallback path already used on the protected repos.
