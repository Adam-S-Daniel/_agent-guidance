# Handoffs

A handoff is the durable form of a session's unfinished work: what was
established, what is still true, and what to do next — written so a session that
was never in the room can pick it up.

It exists because the expensive part of a task is the investigation, not the
diff. A fresh session regenerates a patch quickly; it cannot cheaply re-derive
why the obvious fix was wrong, which lane a green check was actually testing, or
which of two plausible mechanisms the evidence ruled out. Chat scrollback does
not survive; a scratchpad does not survive; a repo file does.

## Conventions

- One directory per handoff, `YYYY-MM-DD-<short-topic>/`.
- A `README.md` that states current state **with the timestamp it was verified**,
  and says plainly what is merged, what is open, and what is blocked on what.
- Task files a session can be pointed at directly.
- Where several tasks share hard-won facts, a `SHARED-CONTEXT.md` so each task
  file stays about its task.

## Three rules that make them worth writing

**Date the state and say it was verified, not recalled.** A handoff whose status
block is written from memory is worse than none: it reads authoritative and sends
someone to re-do finished work, or to skip a step that never happened.

**Record the corrections, not just the conclusions.** The claims that turned out
wrong are the ones a fresh session is most likely to re-derive and act on. Every
handoff here carries a section for them.

**Say who may merge, in the owner's words.** A session working a handoff has no
person in the room, so its permission check refuses to merge its own pull
requests: on 2026-12-14 a handoff session had every check green and was refused
until Adam approved in the chat. If merging without asking is wanted, the owner
writes that in the handoff or in the prompt that starts the session: which pull
requests, which merge method, and on what condition (every check green on the
current head, say). An agent drafting the handoff cannot grant it on the
owner's behalf. Without that line, the session leaves each pull request green
and says in its handoff issue that it is ready to merge and waiting on the
owner.

This rule lives here, not in the skills registry's
`launch-top-level-claude-session` skill. A copy there was proposed and closed
([adam-agentskills#236](https://github.com/Adam-S-Daniel/adam-agentskills/pull/236)):
that skill covers starting a session, not what a handoff says, and it is
eval-protected, so it takes correctness fixes only. Its `rejected` entry in
that repo's `docs/skill-impact.md` keeps the reasoning. When another session
stalls with green pull requests for want of merge authority, record the case
here (date, repository, what the handoff said). Reopen the skill change only
if a session launched through that skill stalled while this rule was in
place, and bring a fixture that asserts the stall.

## Index

- [`2026-08-20-gitleaks-and-silent-failures/`](2026-08-20-gitleaks-and-silent-failures/README.md)
  — a gitleaks false positive traced to a skill's NAME, and the several
  mechanisms that reported green while checking nothing.
