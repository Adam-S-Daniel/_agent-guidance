# 0053 — The fleet worker merges reviewed doc-text fixes and cross-repo Refs PRs

**Status:** Accepted (2026-12-08). Widens
[0045](0045-the-fleet-worker-merges-its-reviewed-issue-fixes.md), which left
sweep and memory-promotion PRs under the narrow rule alone and required the
issue to be in the PR's own repo. 0045 is immutable; this is its addendum.

## Context

Two things kept green, independently reviewed agent PRs waiting for the
owner, against his standing rule never to hand him a green agent-authored PR
to merge:

- A sweep or memory-promotion fix that edits a repo doc, such as
  `dashboard/tasks/refresh.md`, or a code comment, falls outside the narrow
  rule's file list, and 0045 kept those branches out of step 2d.
  [skills-evals#1154](https://github.com/Adam-S-Daniel/skills-evals/pull/1154)
  (2026-11-25) was one. On 2026-12-08 four more sat labeled `needs-owner` for
  1 to 8 days:
  [wsl-automation#136](https://github.com/Adam-S-Daniel/wsl-automation/pull/136),
  [adam-agentskills-private#104](https://github.com/Adam-S-Daniel/adam-agentskills-private/pull/104),
  [skills-evals#1197](https://github.com/Adam-S-Daniel/skills-evals/pull/1197)
  and [skills-evals#1202](https://github.com/Adam-S-Daniel/skills-evals/pull/1202).
- Step 2d required the issue in the PR's own repo, so
  [claude-memory-map#99](https://github.com/Adam-S-Daniel/claude-memory-map/pull/99),
  whose `Refs` line named `_agent-guidance#621`, an issue the owner had
  authorized across fleet repos, went to him
  ([#647](https://github.com/Adam-S-Daniel/_agent-guidance/issues/647)).

## Decision

Step 2d of `docs/routines/fleet-worker.md` gains two paths. Every step 2d
item and every review bullet still applies to both: not a draft, no
`on-hold`, a head at least an hour old, a required check with a passing test
run, the eval-protection gate, the base.md merge window, a fresh `CLEAN`
verdict on the current head from the run's own reviewer, no cms-platform-
managed repo, no authority-widening change, no workflow or hook change.

1. **Doc-text path.** A sweep or memory-promotion `agent/issue-*` PR whose
   files are all doc text merges: the narrow rule's files, Markdown under
   `docs/` (not `docs/decisions/`), or a source file whose only changes are
   comments and docstrings (base and head identical with those removed). Any
   code, workflow, test or config change, and any test, `.github/`,
   `.claude/`, `.githooks/`, hooks, JSON, YAML, TOML, INI or lock file, still
   goes to the owner. The loop role runs it, with the rest of the sweep PRs.
2. **Cross-repo path.** A `Refs` (never `Closes`) line may name an open issue
   in another fleet repo when the issue is in `_agent-guidance` and its body
   names the PR's repo, or it carries an owner comment without the agent
   marker that authorizes the work. The reviewer sees the issue and its
   comments and checks that each hunk is covered. Sweep and memory-promotion
   issues never qualify. The maintenance role runs it.

## Consequences

- A green, reviewed doc fix merges within one worker interval after its head
  is an hour old; the owner hears only about a `FINDINGS` or refused PR.
- The risk this adds is a wrong `CLEAN` on a doc or comment change. A doc can
  mislead an agent, so the review's checks, CI, and one revert of a merge
  commit bound it; code behavior cannot change through this path.
- The marker test for an owner comment assumes agents always sign their
  comments; an unsigned agent comment could pass, so the reviewer's reading
  of the authorization is the second check.
