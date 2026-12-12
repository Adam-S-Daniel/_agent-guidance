# 0053 — Agents create, delete and attach repos to scheduled tasks, and laptop sessions are pre-approved

**Status:** Accepted (2026-12-09).

## Context

A 2026-12-08 sweep of the loop's last seven weeks listed 18 steps that had
needed the owner's own hands. Ten of them a settings change could remove, at
the cost of a looser permission. Six were scheduled-task chores: recreating
three tasks at account level, and attaching repos to three tasks (the Loop
worker's 16 repos, acsi-kit to the Fleet worker, the private registry to a
fix routine). One was approving a Remote Control session on the owner's
laptop so an agent could set an environment variable and run a hook
installer there.

What held those steps back was text, not a platform limit:

- the owner's claude.ai personal preferences told every session not to create
  a scheduled task from a project, except a one-time check-in, and to hand him
  a setup to paste instead;
- the `scheduled-task-setup` skill (adam-agentskills) said the owner pastes the
  setup at claude.ai;
- `docs/routines/fleet-worker.md` said the owner pastes the worker prompts.

A laptop session's Claude Code (`/schedule`) creates an account-level task
with its model and repos; a project thread's `create_trigger` creates a task in
the project, with the thread's model and the project's repos. `update_trigger`
edits only a task the same account's tools created, cannot switch a
fresh-thread task back on, and `delete_trigger` deletes every session the task
started.

On 2026-12-09 the owner approved two of the four loosening groups:

- (a) agents may create, delete and attach repos to scheduled tasks (sweep rows
  1, 3, 4, 5, 6, 11);
- (b) laptop Remote Control sessions are pre-approved, so an agent does not
  need his Allow each time (row 15).

He declined, for now, the GitHub App's repo-creation and release permissions
(rows 7, 8) and dropping the repo-settings apply reviewers (row 16), and left
skills-evals#1219 (the removal bot refreshing an on-hold issue's body) as it is.

## Decision

1. An agent creates, edits, deletes and attaches repos to scheduled tasks
   itself, from the setup kept in a repo. An account-level task is made from a
   laptop session (`/schedule`); a thread's own check-in with `create_trigger`.
   It attaches only the repos the setup names. The owner gets a paste only when
   the tools refuse, and the agent names the tool that refused.
2. These guards stay:
   - every task's model is set explicitly from its setup, and read back after
     creating;
   - a new or more frequent in-loop task is priced first and the loop stays
     within its 25% weekly cap; a task that would cross it waits for the owner;
   - an agent never switches off a task that starts a fresh thread per run;
   - an agent prefers an in-place edit over delete-and-recreate, because a
     delete takes every session the task started with it;
   - `plugin-runtime-review` approvals stay the owner's (adam-agentskills ADR
     0016).
3. Remote Control sessions on the owner's laptop start without a per-session
   Allow for the repo folders (`D:\repos` and the WSL `~/repos`); other laptop
   folders keep asking.
4. Rows 7, 8 and 16 stay with the owner, and skills-evals#1219 is unchanged.

## Consequences

- The owner stops recreating tasks and attaching repos by hand, and a laptop
  step no longer waits for him to be at a screen.
- An agent can now start unattended recurring spend and widen a task's reach to
  any repo the GitHub App can see. The cap check and the setup-in-a-repo rule
  are the remaining guards; a task outside its setup is the drift the owner's
  "check the task's fields match the repo" rule catches.
- An agent on the laptop runs commands and changes files there without a fresh
  Allow. Its auto-mode safety check still refuses high-impact GitHub writes.
- The owner's personal preferences live in claude.ai Settings, which no agent
  can change, so this decision takes effect for every session only once he
  pastes the new paragraph kept in adam-agentskills-private
  `docs/claude-account-preferences.md`.
