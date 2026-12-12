# 0045 — The fleet worker merges its own reviewed issue fixes

**Status:** Accepted (2026-11-15); widened by the addendum below
(2026-12-08). Widens
[0041](0041-the-fleet-worker-merges-reviewed-agent-made-changes.md) to the
issue worker's own PRs. Amended by
[0054](0054-the-fleet-worker-fixes-what-its-review-found.md) (2026-12-11): a `FINDINGS` review on one goes to a fix subagent first.

## Context

The issue worker turns each `agent-ready` issue into a PR on an
`agent/issue-<n>-<slug>` branch. 0041 let the fleet worker merge reviewed
agent-made PRs, but left every `agent/issue-*` PR to
[0025](0025-a-cloud-fleet-worker-merges-narrow-instruction-fixes.md)'s
narrow rule, which covers only prompt-audit sweep and memory-promotion
issues that change instruction text. So a fix for any other issue, such as
a health-audit `ci` issue or an issue a thread filed, was listed as "ready
for his merge" and labeled `needs-owner`, even when CI was green.

On 2026-11-15 a sweep of the open `needs-owner` queue across the loop repos
found most items were agent-doable. The owner's standing rule is a closed
loop that puts as few decisions to him as it can, and 0041 itself says a
change that widens merge authority goes to the owner. He was asked on
2026-11-15 whether the fleet worker should merge its own reviewed fixes for
regular issues, and answered yes.

## Decision

An `agent/issue-<n>-<slug>` PR whose issue is neither a sweep nor a
memory-promotion issue (the title patterns in the narrow rule's item 1) is
an agent-made change under step 2d of `docs/routines/fleet-worker.md`, and
merges when every step 2d item holds: not a draft, no `on-hold`, a head at
least an hour old, all checks green with a required check and a passing
test run, the eval-protection gate, the merge window for fleet guidance,
and a `CLEAN` verdict from the run's own fresh-context reviewer.

The issue is the one the branch names, in the same repo, and the body's
first line after `## TLDR` must close or refer to that same issue; anything
else goes to the owner, so a sweep fix cannot pass as a regular one by
naming another issue. After the merge the worker handles the issue as the
narrow rule does: a `Closes` issue is confirmed closed, and a `Refs` issue
goes back to `agent-ready` for the findings left.

Sweep and memory-promotion PRs stay under the narrow rule alone: their
issues ask for instruction edits only, and the narrow rule's file list is
the stricter check for them.

## Consequences

- A green, reviewed issue fix merges within one fleet worker interval after
  its head is an hour old, with no owner step.
- What bounds a wrong `CLEAN` is unchanged from 0041: required CI with a
  passing test run, the review's refusal list (which still sends any change
  that widens merge or push authority to the owner), a merge commit that
  one revert undoes, and the next health audit.
- The cms-platform-managed repos stay excluded, as in 0041: a merge there
  publishes the live site.

## Addendum (2026-12-08)

Two green, reviewed PRs from the 2026-11-25 maintenance run had no rule
that let the worker merge them
([`_agent-guidance` #647](https://github.com/Adam-S-Daniel/_agent-guidance/issues/647)):
a memory-promotion fix whose right home was a repo doc, outside the narrow
rule's file list, and a fix on an `agent/issue-621-*` branch in another
repo that refers to a `_agent-guidance` issue the owner had allowed to be
worked across the fleet. Step 2d excluded the first by its issue's kind and
the second by its issue's repo, so both waited for the owner, and four to
six more like them waited by 2026-12-08. The owner asked for the change on
2026-12-08.

**Decision.** A sweep or memory-promotion fix that the narrow rule cannot
take, because a changed file falls outside its list, a file is deleted or
renamed, or its issue is in another repo, is an agent-made change under
step 2d. It gets step 2d's full review plus every condition step 2a's
`CLEAN` requires (among them: each hunk fixes a finding the issue lists,
each `Correctness fix:` line is of the class it names, and for a memory
promotion, no personal data and nothing the file already says).
When the eval-protection gate refuses one, step 2c parks it, as it would
under the narrow rule, instead of sending it to the owner, except that for a cross-repo issue
it only comments which findings were held and never closes the issue or
changes its labels. A fix the narrow
rule can take stays under that rule alone, so this widens nothing for the
instruction-text fixes the narrow rule was built for. These PRs stay with
the loop role, which already handles their issues; this amends the role
split of [0046](0046-the-fleet-worker-splits-into-a-loop-worker-and-a-maintenance-worker.md),
which gave all of step 2d but the hook pin bump to the maintenance role.

Any step 2d PR may also name its issue in another fleet repo, when the
issue is in `_agent-guidance` and its body names the PR's repo, or when it
has an unmarked comment from `Adam-S-Daniel`, older than the PR, allowing
it to be worked in the PR's repo or in every fleet repo. The issue number
must still match the branch, and when the PR's own repo has an issue of
that number, that issue is the one, so a PR cannot pick which issue it
claims. The Decision's guard against a sweep fix passing as a regular one
now rests on that rule and on a new review requirement: every hunk of an
`agent/issue-*` PR addresses a finding the named issue lists. A cross-repo
PR uses `Refs` unless the issue names no other repo, and after its merge
the worker only comments on the issue, leaving its labels alone, since the
issue may still need work in other repos. Every agent
session posts as `Adam-S-Daniel`, and only the fleet's write hook adds the
agent marker, so the comment test is a pointer to the issue the change
fixes, not the authority to merge it: the review, the checks and the
refusal list still decide.

**Consequences.** Kept as they were: the cms-platform-managed repos stay
out, a change that widens merge or push authority or touches a plugin
runtime still goes to the owner, and fleet guidance still waits for its
merge window.
