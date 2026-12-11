# 0055 — Memory promotion gets its own daily task, and memory curation runs daily

**Status:** Accepted (2026-12-11). Amends
[0026](0026-memory-is-curated-by-a-routine-and-promoted-through-the-fleet-worker.md)
(curation was weekly; promotions went through the fleet worker) and
[0046](0046-the-fleet-worker-splits-into-a-loop-worker-and-a-maintenance-worker.md)
(memory-promotion issues were the loop role's).

## Context

Memory curation files `Memory promotion <date>: ...` issues in the repo that
should hold each lesson. Under ADR 0046 those issues, and their fix PRs, were
the Loop worker's. The Loop worker is fired by `fleet-worker-fire.yml`, which
skips it while skills-evals' pace hold is on. The hold kept it unfired from
2026-11-30 to 2026-12-11, so lessons sat in issues for eleven days.

The work could go to one of three places:

- the Loop worker, with the pace hold ignored for it: that spends the loop's
  capped share exactly when the hold says the account is ahead of pace;
- the Fleet worker's existing runs: it fires every 6 hours, mostly to find
  nothing, and a run that finds nothing still costs a session;
- a task of its own, which can run on a schedule that suits this one job.

The account's usage timeline gives the weights to compare: a Loop worker run
averaged 0.24% of the weekly allowance over 8 runs, a weekly project-memory
curation run 0.16 to 0.82%, and a machine curation run 0.03 to 0.09%.

## Decision

On 2026-12-11 (5:40 PM US Eastern) the owner answered a decision card that
asked "Build the memory promotion task and run memory curation daily?" by
picking "Build it and go daily", whose text was: "A new Sonnet task takes
memory-promotion issues and is not paused by the loop's pace hold. Both
curation runs go daily. I report the measured cost after one week."

- **A third role, `memory`, and a third task, `Memory promotion`.** The
  memory role takes memory-promotion issues (not the `<n> agent-checks`
  issue, which stays with the Loop worker's lesson-check pass) and their fix
  PRs on `agent/issue-<n>-<slug>` branches. The merge rule, the review and the
  eval-protection gate are unchanged; only the role that runs them differs.
  [`fleet-worker.md`](../routines/fleet-worker.md), "Three tasks", has the
  table.
- **Its own daily schedule and a start check, not a workflow fire.** The task
  runs daily at 12:47 PM US Eastern, after the day's project memory curation
  run. That hour is inside the weekly guidance merge window on Mondays
  ([ADR 0039](0039-fleet-guidance-merges-are-batched-into-one-weekly-window.md)),
  so a promotion that edits the fleet guidance has a run that may merge it.
  It is not fired by `fleet-worker-fire.yml`: whether a promotion is waiting can
  only be read with a credential that sees the private fleet repos, which the
  workflow's token does not have, and GitHub started that workflow's slots
  hours late or not at all on 2026-12-10 and 2026-12-11. So the task checks
  for work itself ([`memory-promotion.md`](../routines/memory-promotion.md))
  and ends at once when there is none.
- **Not paused by the pace hold.** The hold gates the Loop worker's fire; this
  task is never fired by it. Its runs count inside the loop's share, as
  memory curation's do.
- **Curation runs daily.** Both curation tasks move from weekly to daily. A
  Monday run is full; every other day is light and re-checks only notes
  changed in the last two days plus the index findings
  ([`memory-curation.md`](../routines/memory-curation.md), "Full and light
  runs").

## Consequences

- The estimated cost of all three daily tasks is 1.7 to 4.3% of the weekly
  allowance a week, against 0.55% before. These are estimates. The owner
  gets the measured figures on 2026-12-18.
- The pace hold no longer delays lessons. The Loop worker's remaining queue
  is loop-only work (skill removals, hook proposals, the lesson-check pass),
  which the hold may still delay.
- There is one more task to keep in step with its setup: its stored prompt
  names `memory-promotion.md`, and its settings are in `fleet-worker.md`,
  "The trigger".
- The Fleet worker's and Loop worker's stored prompts still say "Two tasks";
  `fleet-worker.md` says the heading they mean is now "Three tasks".
- A light curation run can miss a stale claim in an older note until the next
  Monday's full run.

Owner decision, 2026-12-11.
