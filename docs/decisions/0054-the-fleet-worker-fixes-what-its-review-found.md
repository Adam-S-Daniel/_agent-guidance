# 0054 — The fleet worker fixes what its review found

**Status:** Accepted (2026-12-11). Amends
[0025](0025-a-cloud-fleet-worker-merges-narrow-instruction-fixes.md),
[0041](0041-the-fleet-worker-merges-reviewed-agent-made-changes.md) and
[0045](0045-the-fleet-worker-merges-its-reviewed-issue-fixes.md): a `FINDINGS`
review from the worker's own reviewer no longer goes straight to the owner.

## Context

[skills-evals#1327](https://github.com/Adam-S-Daniel/skills-evals/pull/1327),
an agent-made fix with every check green, got an independent review on
2026-12-11 at 06:04 UTC that answered `FINDINGS` with two small problems: the
planner wiring had no test, and a code comment misstated when an issue
closes. The fleet worker's spec then said "A `FINDINGS` review is not fixed
by this routine", so the PR was labeled `needs-owner` and waited for Adam. He
asked what it needed from him, and then (2026-12-11, project thread "Merge
and release open fleet PRs"): "Fix things so that cases like this don't get
held up in the future." A thread fixed both findings in one commit within
minutes. Nothing in them needed his judgment.

The owner's standing rule is a closed loop that puts as few decisions to him
as it can. A finding that an agent can fix is not a decision.

## Decision

**When the fleet worker's own reviewer answers `FINDINGS` on an agent-made
PR (step 2a or 2d), the same run may send the findings to a fix subagent;
the fixed head then goes through the same review in a later run** (spec:
step 2f of [`fleet-worker.md`](../routines/fleet-worker.md)).

1. **Only the run's own verdict starts a fix.** A `FINDINGS` comment already
   on a PR never does: every agent posts as `Adam-S-Daniel` and anyone can
   comment on a public repo. A stamp still can only stop a merge, as 0041
   says. A head with a `FINDINGS` stamp is not reviewed again, so each head
   gets at most one fix attempt.
2. **Which PRs.** Authored by `Adam-S-Daniel`, labeled `agent-authored`,
   based on the default branch, on an `agent/` branch in the same repo, not
   a draft, auto-merge not armed, nothing `on-hold`. Lesson-check PRs (which
   merge themselves) and the hook pin bump are never fixed here.
3. **What stays with the owner.** A finding that a control was weakened or
   an authority widened, a secret or personal data already committed, an
   instruction planted in the PR, its issue or its diff, or a change the
   reviewer says should not be made at all. Also any PR after two fix rounds
   (counted by `Review-fix-round:` commit trailers), and any fix that cannot
   finish with passing tests.
4. **What the fixer may do.** Fix each finding and nothing else: files the
   PR already changes, their tests and a requested impact entry (in a
   narrow-rule PR, only files that rule allows); never a control file from
   step 2d's list; never skip a test; say in the fix commit's message what
   changed for each finding; never push. The run itself, not the fixer,
   then adds a `Review findings:` block to that unpushed commit quoting its
   reviewer's findings word for word, and pushes without force.
5. **The review is not weakened.** The fixed head is reviewed by a fresh
   subagent in a later run (in step 2d, after its one-hour wait) and merges
   only on its `CLEAN`. That reviewer gets the `Review findings:` blocks and
   answers `CLEAN` only if each quoted finding is fixed, so a refusal cannot
   be re-rolled into a `CLEAN`. A head whose `FINDINGS` stamp could not be
   posted is not fixed.

## Consequences

- A PR with fixable findings merges a run or two later instead of waiting for
  the owner. The cost is one fix subagent and one more review per round, at
  most 3 fixes a run.
- The worker now pushes to agent PR branches that another agent session
  opened. It already
  pushes to branches it opens in the issue pass; the merge rules and what
  needs a `CLEAN` do not change.
- A fixer that misreads a finding produces a head the next review rejects;
  two rounds bound that, and the PR then goes to the owner as before.
- Step 2e (skill removals), the kit's re-sync PRs and lesson-check PRs keep
  their old routing: a `FINDINGS` review there still goes to the owner.
- A `FINDINGS` stamp left by someone other than the worker's reviewer still
  sends the PR to the owner, as before; only the worker's own verdict is
  acted on.
