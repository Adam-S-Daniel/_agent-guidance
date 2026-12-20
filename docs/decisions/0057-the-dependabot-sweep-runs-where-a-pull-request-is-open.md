# 0057 — The Dependabot sweep runs where a pull request is open

**Status:** Accepted (2026-12-19). Changes when the sweep of
[0006](0006-bump-prs-land-on-a-sweep.md)'s kind runs for Dependabot pull
requests; what it merges, and how it decides, are unchanged.

## Context

The sync delivers `dependabot-auto-merge.yml` to every fleet repo, and the
fleet's workflow scheduler started it in each repo once a day. Its one job
lists the repo's open Dependabot pull requests and merges those that pass its
gates.

GitHub bills a job by the whole minute, and a private repo's minutes count
against the monthly cap ([`docs/actions-minutes-cap.md`](../actions-minutes-cap.md)).
Measured for December 2026 across the six private repos:

- the sweep's median job is 5 seconds, billed as one minute;
- one run a day in each repo is about 186 billed minutes a month, which made
  it one of the larger steady costs under the cap;
- over the 30 days to 2026-12-19, 19 of the 139 daily slots those repos had
  (14%) fell while a Dependabot pull request was open. The other 86% of runs
  listed nothing and exited.

Looking costs nothing from a public repo, whose minutes are free. What a job
here can do in another repo is set by the `agents-md-sync` App
([0014](0014-dependabot-config-health-is-swept-centrally.md) lists what it
holds): Contents and Pull requests write, Actions read. Starting a workflow
with `workflow_dispatch` needs Actions write, which it lacks. Sending a
`repository_dispatch` event needs Contents write, which it has
([permissions required for GitHub Apps](https://docs.github.com/en/rest/authentication/permissions-required-for-github-apps)).

## Decision

- **A daily job here looks first.** `dependabot-sweep-fire.yml` runs
  `scripts/dependabot-sweep-fire.js` once a day, in the 06:17 UTC slot the
  sweeps had. For each non-fork, non-archived repo under both owners it lists
  the open pull requests, and where one is by `dependabot[bot]` it reads the
  repo's `.github/workflows/dependabot-auto-merge.yml` on the default branch.
- **It sends an event only to a sweep that asks for it.** The delivered
  template lists the `repository_dispatch` type `dependabot-auto-merge-sweep`.
  The job sends that event to a repo whose copy names it, and to no other: a
  repo still on an older copy keeps its own daily schedule, and cms-platform,
  its callers and the adoption kit keep their own merge paths. The event
  carries no payload and the sweep reads none.
- **Each repo keeps one run a week.** The template's
  `scheduler.d/dependabot-auto-merge.yml` asks the workflow scheduler for
  Tuesday 06:47 UTC, whatever is open, so a Dependabot pull request still
  lands if the daily job is broken. It is half an hour after the daily job,
  so two sweeps never start in the same minute and race for one merge.
- **In doubt, it fires.** If a repo's pull request list cannot be read and its
  sweep listens, the event is sent anyway and the run ends red. A wasted
  minute is the cheaper mistake.
- **No new credential.** The job mints the existing App's tokens down-scoped
  to `contents: write` and `pull-requests: read`.
- **One template for every repo.** A public repo's sweep moves to the same
  two triggers. Its minutes were free either way; a second template to keep
  its daily run would be one more thing to hold in step.

### Rejected

- **Have the workflow scheduler look before it dispatches.** Its App holds no
  Pull requests permission. It could look for a `dependabot/` branch with the
  Contents read it has, but that is a code change and a deploy in a private
  repo, for a rule only this one workflow needs.
- **`workflow_dispatch` from here.** It needs Actions write on every fleet
  repo: a new permission on both installations.
- **Run the sweep weekly and nothing else.** No new job, but every Dependabot
  pull request in a private repo, a security update included, could wait a
  week, and the config-health sweep's "open more than 4 days" rule would call
  healthy pull requests stale.
- **Trigger the sweep from the repo's own events** (`pull_request`,
  `workflow_run`). Each event is a billed run, a `workflow_run` trigger has
  to name each repo's CI workflows, and a pull request that needs a second
  look (behind its base, checks still running) gets none until another event.
- **No weekly run.** It would save about 27 more minutes a month, and leave
  one job here as the only way any Dependabot pull request in the fleet
  merges.

## Consequences

- For the 30 days measured, the six private repos would have run the sweep 34
  times (16 fired, 18 weekly) in place of 139: about 140 of the 186 billed
  minutes a month. A month with more Dependabot pull requests saves less.
- A Dependabot pull request waits as long as before: the next 06:17 UTC.
- One more daily job here holds a token that can write contents in every
  fleet repo. `sync.yml` and `skills-lock-bump.yml` already mint the same
  App's tokens with more.
- Every Dependabot merge in the fleet now depends on this repo's job on six
  days out of seven. A failed run is reported by this repo's
  scheduled-run-health within its 48 hour window; the weekly run bounds the
  damage at a week.
- A sweep the event starts is a `repository_dispatch` run. Scheduled-run-health
  reports a failing one in its other-event lane, not its scheduled lane, so a
  blocked pull request still reaches the repo's tracking issue. A repo with
  no scheduled-run-health caller has no alarm for it, as before.
- Until a repo's sync pull request merges ([0056](0056-the-sync-proposes-workflow-file-changes-by-pull-request.md)),
  it keeps the daily schedule and gets no event. Nothing runs twice and
  nothing is missed in between.
- Anyone with write access to a repo can send the event, as they could
  already start the workflow by hand. The sweep's own gates decide what
  merges.
- A private repo is counted in the job's public log and never named.
