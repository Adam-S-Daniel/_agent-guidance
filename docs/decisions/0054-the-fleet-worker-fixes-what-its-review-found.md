# 0054 — The fleet worker fixes what its review found

**Status:** Accepted (2026-12-11). Amends
[0041](0041-the-fleet-worker-merges-reviewed-agent-made-changes.md) and
[0045](0045-the-fleet-worker-merges-its-reviewed-issue-fixes.md): a `FINDINGS`
review no longer goes straight to the owner.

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

**The fleet worker fixes a step 2a or 2d `FINDINGS` review on an agent-made
PR, and the fixed head goes back through the same review** (spec: step 2f of
[`fleet-worker.md`](../routines/fleet-worker.md)).

1. **Which PRs.** Authored by `Adam-S-Daniel`, labeled `agent-authored`, on
   an `agent/` branch in the same repo, not a draft, nothing `on-hold`. The
   hook pin bump and the kit's re-sync branch are not fixed here.
2. **What stays with the owner.** A finding that a control was weakened or an
   authority widened, a secret or personal data already committed, or a
   change the reviewer says should not be made at all. Also any PR after two
   fix rounds, and any fix that cannot finish with passing tests.
3. **What the fixer may do.** Fix each finding and nothing else: only files
   the PR already changes, plus tests; never a control file from step 2d's
   list; never skip a test; push without force.
4. **The review is unchanged.** The fixed head is reviewed by a fresh
   subagent in a later run, under step 2d's one-hour wait, and merges only on
   its `CLEAN`. No run reviews its own fix.

## Consequences

- A PR with fixable findings merges a run or two later instead of waiting for
  the owner. The cost is one fix subagent and one more review per round, at
  most 3 fixes a run.
- The worker now pushes to agent PR branches it did not open. It already
  pushes to branches it opens in the issue pass; the merge rules and what
  needs a `CLEAN` do not change.
- A fixer that misreads a finding produces a head the next review rejects;
  two rounds bound that, and the PR then goes to the owner as before.
- Step 2e (skill removals) and the kit's re-sync PRs keep their old routing:
  a `FINDINGS` review there still goes to the owner.
