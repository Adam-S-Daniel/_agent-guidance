# guidance-impact.md — the fleet-guidance change audit trail

Every change to a `##` section of `agents-md/base.md` or a file under
`agents-md/sections/` gets an entry here — creations, edits, renames,
removals, and **rejected proposals**. The rejected ones are the reason the
file exists: git history records what landed, but nothing records what was
tried and turned down, so the next session re-derives and re-proposes it. An
approach already ruled out is the expensive thing to lose. Modeled on
agentskills' [`docs/skill-impact.md`](https://github.com/Adam-S-Daniel/adam-agentskills/blob/main/docs/skill-impact.md),
with `<section-id>` (the stable key in `agents-md/eval-coverage.yml`) in
place of `<bundle>/<skill>` — guidance sections have no bundle to sit in.

What this file is NOT for: harness, hook, CI, lock or docs changes that don't
touch a `##` section's own extent. Entries append in the same PR as the
change, newest first — a convention for readers, not a rule the gate checks:
`scripts/check-guidance-touch.js` (CI: the "Guidance touch gate" step in
`ci.yml`) compares entries by membership, never by position, so a merge that
re-sorts them is not a violation. What it does enforce is that a PR touching
a section's extent adds an entry for it here.

**This repo is public and scanned. Nothing sensitive in an entry, ever** — a
sensitive rejection is recorded by PR link alone.

## Entry format

```
## YYYY-MM-DD — <section-id> — <create|edit|rename|remove|rejected>
- Motivation: one line — the incident, pattern, or issue that prompted it
- Change: one line — what changed (PR #558)
- Eval: a real result naming both what was measured and its outcome — an
  exit code (`exit 0`), a score fraction (`7.0/8`), or a sample size (`n=3`),
  alongside a fixture path, eval id, or report link for context; "none — no
  fixture yet" (legal only while the manifest row is `gap`); or "exempt
  (skipped row)" (legal only while the manifest row is `skipped`). Nothing
  else satisfies this bullet — a placeholder like "TBD" or "TBD (PR #558)"
  does not, even though the latter contains a digit.
- Outcome: merged YYYY-MM-DD, or rejected YYYY-MM-DD — one line why. The
  full proposal survives in the closed PR; link it rather than pasting it.
```

Rules:

- **A rejected proposal is the highest-value entry.** Record it even when it
  feels like noise — especially then.
- **Append-only.** A wrong entry gets a correcting entry, not an edit.
- **Whitespace-only changes are still changes.** There is no "small edit"
  exemption — one line in the log costs nothing, and the exemption would be
  the hole every edit walks through.

Entries before 2026-09-04 predate this file and live only in git history —
no backfill is planned; the file adds the fields git does not capture.

## 2026-12-30 — two-setup-gaps — remove
- Motivation: owner decision, 2026-12-30: a list of cuts drawn from how often each section comes up in 628 laptop sessions (https://claude.ai/artifact/4SqgTm12tU1vnkQpUmR6n8); this one came up in 5.3%, and its cloud test reads the project settings file although the setup script has written the user settings file since 2026-10-31, so it called for a false prompt
- Change: the section, its manifest row and its description are gone; the plugin update commands stay in adam-agentskills' README and ADR 0009, the cloud wiring in its docs/multi-repo-delivery.md
- Eval: trimmed-guidance test, 2026-12-08 to 2026-12-28 (n=133 cloud sessions, 60 of them on the trimmed file): the trimmed file lacked this section, 0 harmful misses found
- Outcome: pending

## 2026-12-30 — finding-your-unknowns — edit
- Motivation: owner decision, 2026-12-30: a list of cuts drawn from how often each section comes up in 628 laptop sessions (https://claude.ai/artifact/4SqgTm12tU1vnkQpUmR6n8); 8.9%, and it repeated the `finding-unknowns` skill and "Turn lessons into checks, skills and guidance"
- Change: keeps when to use the skill and the memory-note pointer rule; drops the method and the routing of a new rule
- Eval: exempt (skipped row)
- Outcome: pending

## 2026-12-30 — skills-ecosystem — edit
- Motivation: owner decision, 2026-12-30: a list of cuts drawn from how often each section comes up in 628 laptop sessions (https://claude.ai/artifact/4SqgTm12tU1vnkQpUmR6n8); 16.7%, 9.6% in the last 56 days; mostly setup facts that adam-agentskills' README and ADRs hold
- Change: keeps where the registry is, where new skills go and how a repo opts in; points at `skills-doctor`; drops the plugin list, the retired-hook symptom, the cloud install facts and the account-skill names
- Eval: exempt (skipped row)
- Outcome: pending

## 2026-12-30 — automation-vs-branch-protection — edit
- Motivation: owner decision, 2026-12-30: a list of cuts drawn from how often each section comes up in 628 laptop sessions (https://claude.ai/artifact/4SqgTm12tU1vnkQpUmR6n8); 9.6%; agent-checks' `workflow-rules` now refuses any `concurrency` group or `paths` filter on a required check, more strictly than the text, and `persistent-delete` refuses deleting a `persistent/*` branch
- Change: one line per rule; the exceptions for bot write paths are left to repo-settings' ADRs; the concurrency rule loses its exception, to match the check
- Eval: trimmed-guidance test, 2026-12-08 to 2026-12-28 (n=133 cloud sessions, 60 of them on the trimmed file): the trimmed file kept 3 of 8 bullets, 0 harmful misses found; `node scripts/check-guidance-coverage.js` exit 0; the section's evals were not re-run on the shorter text
- Outcome: pending

## 2026-12-30 — two-github-connectors — edit
- Motivation: owner decision, 2026-12-30: a list of cuts drawn from how often each section comes up in 628 laptop sessions (https://claude.ai/artifact/4SqgTm12tU1vnkQpUmR6n8); 2.2%, cloud sessions not counted; it said to prefer `mcp__github__`, which project threads no longer have
- Change: keeps: check which tools you hold, each can merge, push and delete, and read both CI status calls; adds `gh`; drops the tool-by-tool comparison and the preference
- Eval: trimmed-guidance test, 2026-12-08 to 2026-12-28 (n=133 cloud sessions, 60 of them on the trimmed file): the trimmed file lacked this section, 0 harmful misses found; `node scripts/check-guidance-coverage.js` exit 0; the section's evals were not re-run on the shorter text
- Outcome: pending

## 2026-12-30 — github-404-means-not-authorized — edit
- Motivation: owner decision, 2026-12-30: a list of cuts drawn from how often each section comes up in 628 laptop sessions (https://claude.ai/artifact/4SqgTm12tU1vnkQpUmR6n8); 10.5%, and followed in 3 of 14 laptop cases in 30 days
- Change: keeps the core rule and the probe in one paragraph; drops the list
- Eval: trimmed-guidance test, 2026-12-08 to 2026-12-28 (n=133 cloud sessions, 60 of them on the trimmed file): a script counted the rule missed in 15/15 cloud cases with the section and 11/11 without it; `node scripts/check-guidance-coverage.js` exit 0; the section's evals were not re-run on the shorter text
- Outcome: pending

## 2026-12-29 — anything-you-name-gets-its-link — remove
- Motivation: issue 710: the section is about replies to the owner, but `~/.claude/CLAUDE.md` also loads into subagents, whose output only the parent session reads
- Change: moved, not dropped: the same text now reaches the main session only, from `reply-rules.md` in adam-agentskills' adam-anything-anywhere plugin, printed at session start
- Eval: trimmed-guidance test, 2026-12-08 to 2026-12-28: PR and issue numbers named without a link were 26% (n=879) in cloud sessions with the section and 34% (n=565) without it, 95% interval of the difference -5 to 22 points; it leans toward keeping the rule and does not prove it (results linked from issue 710)
- Outcome: pending

## 2026-12-29 — working-in-these-repos — edit
- Motivation: issue 710, as above
- Change: the `adam-writing-style` and text-to-paste bullets moved to the same plugin file, wording unchanged
- Eval: not re-run (no eval harness in the authoring session); `node scripts/check-guidance-coverage.js` exit 0
- Outcome: pending

## 2026-12-29 — pinning-github-actions — remove
- Motivation: issue 713 (owner decision, 2026-12-09): the how-to moves into a skill in adam-agentskills, which loads only when an action pin is being added, bumped or audited; the release-age step in agent-checks (issue 712) now fails a pull request that pins a third-party release under 7 days old
- Change: the section, its manifest row and its description are gone; ADR 0024 still holds the decision, and "Dependency updates" still states the 7-day wait
- Eval: trimmed-guidance test, 2026-12-08 to 2026-12-28: n=13 sessions edited a `uses:` line or an action lockfile, 0 would have made a wrong edit without the two lines the trimmed file kept, 1 applied one of them. Both arms carried those lines, so this shows use, not effect (results linked from issue 713)
- Outcome: pending

## 2026-12-29 — working-in-these-repos — edit
- Motivation: issue 708 (memory promotion, trimmed by the owner on 2026-12-09): three rules kept in one project's memory apply in every repo
- Change: removing unused code, config and docs counts as much as closing a gap; a count that a report or model depends on comes from a re-runnable script; text to paste goes inline in a code block, not only as an attached file
- Eval: not re-run (no eval harness in the authoring session); `node scripts/check-guidance-coverage.js` exit 0; fixture evals/guidance/working-in-these-repos/ re-runs on the new text
- Outcome: pending

## 2026-12-29 — working-in-these-repos — edit
- Motivation: Adam (2026-12-29): when local tests fail without changes, an issue must be opened and labeled for an agent to fix. A fleet worker run had only mentioned six such failures in its text
- Change: new bullet with that rule; the AST bullet lost an example and its template-literal aside, no rule change, to stay under base.md's 26,624-byte cap
- Eval: not re-run (no eval harness in the authoring session); `node scripts/check-guidance-coverage.js` exit 0; fixture evals/guidance/working-in-these-repos/ re-runs on the new text
- Outcome: pending

## 2026-12-28 — automation-vs-branch-protection — edit
- Motivation: the `workflow-path-audit` skill is being removed (skills-evals issue 1566: its tests showed no measurable difference), and the salient-paths bullet sent agents to it
- Change: the pointer to the skill is dropped; the rule itself is unchanged
- Eval: not re-run (a dead pointer, no rule change); `node scripts/check-guidance-coverage.js` exit 0
- Outcome: pending

## 2026-12-28 — turn-lessons-into-checks — edit
- Motivation: issue 870 (prompt-audit sweep, 2026-12-28): the list sent every lesson that is neither a check nor a skill into `base.md`, one repo's fact included, though each repo keeps those below its own `## Repo-specific additions` heading
- Change: the last bullet names both places; the preamble keeps the 26 KiB limit but drops its reason (Codex cutting a full-mode AGENTS.md at 32 KiB), which stopped applying when consumer repos went to the stub (ADR 0043)
- Eval: not re-run (no eval harness in the authoring session); `node scripts/check-guidance-coverage.js` exit 0
- Outcome: pending

## 2026-12-22 — turn-lessons-into-checks — edit
- Motivation: issue 848: the section gave the trailer as `Captures: check|skill|section <id>`, but agent-checks' `captures-cause` check (PR #673) refuses one without `asked`, `approved` or `unasked`, so a push written from the guidance was refused (2026-12-22, a claude-memory-map commit). The 2026-11-04 entry below describes the same short form; this entry corrects it.
- Change: the trailer reads `Captures: check|skill|section <id> asked|approved|unasked [memory]`, with a short gloss of `approved` and `memory`; the clause saying the evals dashboard counts these is dropped, to stay under base.md's 26,624-byte cap; the captures-cause test now fails if base.md and the check's own message disagree
- Eval: not re-run (no eval harness in the authoring session); the explorer shows 0 runs on the section's text before this edit, and the fixtures' trailer check accepts both forms; `node scripts/check-guidance-coverage.js` exit 0
- Outcome: pending

## 2026-11-19 — dependency-updates — edit
- Motivation: Adam's policy (2026-11-19): third-party action bumps auto-merge after the Dependabot cooldown, a bump that resolves a security alert merges at once, and the owner's own actions (`Adam-S-Daniel/*`, `jodidaniel/*`) skip the cooldown; the section still said only cms-platform is `exclude`d, which contradicted the github-actions configs merged fleet-wide on 2026-11-18
- Change: the cms-platform note became "advisories and own actions (`exclude` `Adam-S-Daniel/*`, `jodidaniel/*`) skip it" and "Action bumps auto-merge once it passes" was added; the advisories, 3-day, minor/patch and harness-CLI notes are kept, with words trimmed (534 to 526 bytes) to hold base.md under its 26,624-byte cap
- Eval: not re-run (no eval harness in the authoring session); `node test/test-dependabot-config-health.js` and `node scripts/check-guidance-coverage.js` exit 0; fixture evals/guidance/dependency-updates/ re-runs on the new text
- Outcome: pending

## 2026-11-14 — pasted-config-is-a-stub — create
- Motivation: Adam's 2026-11-13 rule (routine prompts point at repo files so the task rarely needs edits) lived only in one project's memory; on 2026-11-14 an agent handed him a ~180-line environment setup script to paste, and he had to ask whether it maximized what a versioned file could hold
- Change: new one-line owner section: a pasted routine prompt or setup script only runs or reads a repo file
- Eval: exempt (skipped row)
- Outcome: pending — opened 2026-11-14

## 2026-11-14 — pr-tldr — edit
- Motivation: base.md sat 5 bytes under its 26 KiB budget (test/test-on-hold-label.js), so the new pasted-config section needed room, and pr-tldr is one of the few sections with no eval evidence to reset (scripts/eval-protected.js)
- Change: dropped the attribution-block examples and "editing the description re-runs the check"; `agent-checks` enforces the rule and its failure message names the fix
- Eval: exempt (skipped row)
- Outcome: pending — opened 2026-11-14

## 2026-11-13 — pinning-github-actions — edit
- Motivation: issue 540: gh-actions-lock v0.4.1 no longer rewrites `./` to `$/` by default (a plain run fails) and the shared check no longer fails on every finding, so two sentences were wrong (evidence docs/evidence/2026-11-13-gh-actions-lock-v0.4.1.md)
- Change: local actions read `$/<path>`, not `./`; verify-actions-lock "fails on a pin error"; "40-character" shortened to "40-hex" to hold the section at its size (0 bytes net)
- Eval: the evals/guidance/pinning-github-actions/ fixture was NOT re-run (no eval harness in the authoring session); the only results are the base.md checks, `node --test test/test-on-hold-label.js test/test-fleet-guidance-mirror.js test/test-check-agent-markdown.js` exit 0 (104 tests) and `node scripts/check-guidance-coverage.js` exit 0
- Outcome: pending

## 2026-11-13 — eval-rules — create
- Motivation: Adam asked (2026-11-13) for one source of truth on the eval, keep/remove and pause rules that agents in any repo can check against; restated thresholds had drifted (a project memory note still gave a superseded keep level)
- Change: new one-line section pointing at skills-evals' generated `docs/rules.md`, generated from its policy YAMLs (PR #558)
- Eval: exempt (skipped row)
- Outcome: pending — opened 2026-11-13

## 2026-11-08 — subagent-delegation — edit
- Motivation: the 2026-11-08 rewrite (PR #472) dropped the old "Don't write code in the orchestrating session" mandate; a thread started right after it built three fixtures in its own Opus context with no subagent (session transcript, 19:50-20:33 UTC)
- Change: "Do judgment and ~10-call tasks yourself (...); delegate bigger implementation" restores the mandate; the reported-subagent bullet drops its 999/0 example to stay inside the full-build byte cap
- Eval: observation n=1 (one project thread, 0 Agent calls over ~46 tool calls of fixture building, 2026-11-08 19:50-20:33 UTC); this wording is not yet measured; fixture evals/guidance/subagent-delegation/ re-runs on the new text
- Outcome: merged 2026-11-08

## 2026-11-08 — subagent-delegation — edit
- Motivation: review and planning agents passed no `model` on 91 of 95 and 11 of 12 calls (Nov 2-8), because the rule read "Don't write code in the orchestrating session", so they inherited Opus; nothing kept security review off cheaper models; a week's thread spend was 65% context re-reads
- Change: every delegation (code, review, plan, research) passes `model`, routed by what a miss costs (`haiku` search and checked mechanical edits, never security review; `sonnet` clear-spec implementation; `opus` correctness review and security review at high effort); effort defaults; do ~10-call tasks yourself; fork only under ~100k tokens; context-cost bullet (hand off past ~150k, small tool output, scripted polling); the other bullets reflowed and trimmed, wording only, to stay under the 26,624-byte cap (PR #472)
- Eval: review-task reproduction in WSL, CLI headless runs: fleet text alone 0/9 delegations passed a model (n=2 trials); proposed wording 8/8 and 6/6 (n=2 each); Haiku security review missed a planted auth bypass 3/3 (n=3). Owner-side report, not committed; fixture evals/guidance/subagent-delegation/ re-runs on the new text
- Outcome: merged 2026-11-08

## 2026-11-07 — security — edit
- Motivation: the owner corrected an agent (2026-11-07) that answered unescaped web text in a Jekyll layout by rejecting any value containing `<` or `>`; the rule is universal: escape or encode untrusted data, with an established library, for each context, just before placing it there.
- Change: the concatenation bullet becomes an escape-or-encode-per-context rule naming the library requirement, the common contexts, and that rejecting or stripping characters does not replace it (base.md 26,419 bytes, under the 26 KiB cap).
- Eval: the evals/guidance/security/ fixture was NOT re-run (no eval harness in the authoring session); the only result is the base.md checks, `node --test test/test-on-hold-label.js test/test-fleet-guidance-mirror.js test/test-check-agent-markdown.js` exit 0.
- Outcome: pending

## 2026-11-04 — turn-lessons-into-checks — create
- Motivation: the owner asked (2026-11-04) that the fleet guidance tell every agent to make git hook checks, skills and guidance sections when a lesson could recur, and that the system can count what agents made and its impact. The routing rule lived only inside "Finding your unknowns", as where durable findings go, with no instruction to make them unasked and no marker to count them by.
- Change: new section with the check, skill, guidance order, where each goes, and a `Captures: check|skill|section <id>` commit trailer that the evals dashboard counts; base.md's size cap goes from 25 KiB to 26 KiB to fit it, since every existing section is eval-protected and cannot be trimmed for room.
- Eval: none — no fixture yet
- Outcome: pending

## 2026-11-02 — two-github-connectors — edit
- Motivation: _agent-guidance#291: the org connector (`github-mcp`) returned `403 Resource not accessible by integration` on issue writes (`issue_write` 2026-10-10, `add_issue_comment` 2026-10-31) in cloud sessions, while the section said it has the same issue writes.
- Change: the bullet drops "issue" from the connector's write list and says issue writes can 403; no bytes added elsewhere (base.md stays under its 25 KiB cap).
- Eval: evals/guidance/two-github-connectors/org-connector-ci, local run on the edited text, claude-sonnet-5-5, n=1 per arm, exit 0; objective 2/2 section, 1/2 none, 2/2 full, 1/2 full-minus-section. The fixture tests the CI-read and Actions-gap lines, not the changed sentence.
- Outcome: pending

## 2026-11-02 — pr-tldr — create
- Motivation: owner asked on 2026-11-02 that every pull request description begin with a plain-English TLDR.
- Change: new section after the contribution-marker section: open each PR description with a `## TLDR` heading and one to three sentences; agent-checks' new pr-tldr check fails a PR without one, and editing the description re-runs it.
- Eval: exempt (skipped row)
- Outcome: pending

## 2026-10-29 — automation-vs-branch-protection — edit
- Motivation: the bullet said PR + auto-merge is sanctioned only for skills-evals' roster PR, but repo-settings ADRs 0012-0015 have since sanctioned it for the eval and guidance loops, lesson-check PRs and the changelog routine; owner asked for the fix 2026-10-29.
- Change: the bullet now names where a repo-settings ADR declares the exception, the loops' PRs (0003, 0012, 0014), lesson-check PRs (0013) and the changelog routine's (0015).
- Eval: evals/guidance/automation-vs-branch-protection/required-check-concurrency, n=1 per arm, objective 3/4 in all four arms (judge 8.7 section, 9.0 none, 6.5 full, 8.7 full-minus-section); run 20261029T181020Z-014a70 on persistent/eval-results. Measured against main's text before this edit; the fixture tests the required-check concurrency bullet, which this edit does not touch.
- Outcome: pending

## 2026-10-29 — section-javascript — edit
- Motivation: _agent-guidance#348 (prompt audit): the section restated defaults the model already follows; owner chose "Trim as the audit says" on 2026-10-29.
- Change: removed const/let over var, strict equality, async/await, no globals or prototype changes; the project-specific rules and verification gates stay.
- Eval: no eval run; the fleet opt-in census measured 0/22 repos loading this section (no session loads it today). The fixture's checks for the removed lines are dropped in a skills-evals PR.
- Outcome: pending

## 2026-10-29 — section-go — edit
- Motivation: _agent-guidance#348 (prompt audit): the section restated defaults the model already follows; owner chose "Trim as the audit says" on 2026-10-29.
- Change: removed check every error, return errors rather than panic, defer for cleanup; the project-specific rules and verification gates stay.
- Eval: no eval run; the fleet opt-in census measured 0/22 repos loading this section (no session loads it today). The fixture's checks for the removed lines are dropped in a skills-evals PR.
- Outcome: pending

## 2026-10-29 — section-rust — edit
- Motivation: _agent-guidance#348 (prompt audit): the section restated defaults the model already follows; owner chose "Trim as the audit says" on 2026-10-29.
- Change: removed Result over panic with ?, derive traits only when meaningful, borrow over clone; the project-specific rules and verification gates stay.
- Eval: no eval run; the fleet opt-in census measured 0/22 repos loading this section (no session loads it today). The fixture's checks for the removed lines are dropped in a skills-evals PR.
- Outcome: pending

## 2026-10-29 — section-dotnet — edit
- Motivation: _agent-guidance#348 (prompt audit): the section restated defaults the model already follows; owner chose "Trim as the audit says" on 2026-10-29.
- Change: removed async I/O without .Result/.Wait(), built-in DI, framework naming, using for disposal; the project-specific rules and verification gates stay.
- Eval: no eval run; the fleet opt-in census measured 0/22 repos loading this section (no session loads it today). The fixture's checks for the removed lines are dropped in a skills-evals PR.
- Outcome: pending

## 2026-10-29 — section-docker — edit
- Motivation: _agent-guidance#348 (prompt audit): the section restated defaults the model already follows; owner chose "Trim as the audit says" on 2026-10-29.
- Change: removed multi-stage builds, combined RUN layers; the project-specific rules and verification gates stay.
- Eval: no eval run; the fleet opt-in census measured 0/22 repos loading this section (no session loads it today). The fixture's checks for the removed lines are dropped in a skills-evals PR.
- Outcome: pending

## 2026-10-29 — anything-you-name-gets-its-link — edit
- Motivation: _agent-guidance#348 (prompt audit): dated incident IDs and dates inside always-loaded rules cost context and go stale.
- Change: dates and incident numbers dropped from the rule text, the mechanism kept; the originals moved to docs/evidence/base-md-incidents.md, which base.md's opening now points to. No rule changed.
- Eval: section fixture not re-run, as the rule wording is unchanged; the dated-phrasing prototype run on base.md went from 12 dates to 0 (exit 0).
- Outcome: pending

## 2026-10-29 — two-github-connectors — edit
- Motivation: _agent-guidance#348 (prompt audit): dated incident IDs and dates inside always-loaded rules cost context and go stale.
- Change: dates and incident numbers dropped from the rule text, the mechanism kept; the originals moved to docs/evidence/base-md-incidents.md, which base.md's opening now points to. No rule changed.
- Eval: section fixture not re-run, as the rule wording is unchanged; the dated-phrasing prototype run on base.md went from 12 dates to 0 (exit 0).
- Outcome: pending

## 2026-10-29 — github-404-means-not-authorized — edit
- Motivation: _agent-guidance#348 (prompt audit): dated incident IDs and dates inside always-loaded rules cost context and go stale.
- Change: dates and incident numbers dropped from the rule text, the mechanism kept; the originals moved to docs/evidence/base-md-incidents.md, which base.md's opening now points to. No rule changed.
- Eval: section fixture not re-run, as the rule wording is unchanged; the dated-phrasing prototype run on base.md went from 12 dates to 0 (exit 0).
- Outcome: pending

## 2026-10-29 — fleet-spans-two-owners — edit
- Motivation: _agent-guidance#348 (prompt audit): dated incident IDs and dates inside always-loaded rules cost context and go stale.
- Change: dates and incident numbers dropped from the rule text, the mechanism kept; the originals moved to docs/evidence/base-md-incidents.md, which base.md's opening now points to. No rule changed.
- Eval: section fixture not re-run, as the rule wording is unchanged; the dated-phrasing prototype run on base.md went from 12 dates to 0 (exit 0).
- Outcome: pending

## 2026-10-29 — watch-finished-is-not-ci-passed — edit
- Motivation: _agent-guidance#348 (prompt audit): dated incident IDs and dates inside always-loaded rules cost context and go stale.
- Change: dates and incident numbers dropped from the rule text, the mechanism kept; the originals moved to docs/evidence/base-md-incidents.md, which base.md's opening now points to. No rule changed.
- Eval: section fixture not re-run, as the rule wording is unchanged; the dated-phrasing prototype run on base.md went from 12 dates to 0 (exit 0).
- Outcome: pending

## 2026-10-29 — git-push-does-not-mean-commit-exists — edit
- Motivation: _agent-guidance#348 (prompt audit): dated incident IDs and dates inside always-loaded rules cost context and go stale.
- Change: dates and incident numbers dropped from the rule text, the mechanism kept; the originals moved to docs/evidence/base-md-incidents.md, which base.md's opening now points to. No rule changed.
- Eval: section fixture not re-run, as the rule wording is unchanged; the dated-phrasing prototype run on base.md went from 12 dates to 0 (exit 0).
- Outcome: pending

## 2026-10-29 — dependency-updates — edit
- Motivation: _agent-guidance#348 (prompt audit): dated incident IDs and dates inside always-loaded rules cost context and go stale.
- Change: dates and incident numbers dropped from the rule text, the mechanism kept; the originals moved to docs/evidence/base-md-incidents.md, which base.md's opening now points to. No rule changed.
- Eval: section fixture not re-run, as the rule wording is unchanged; the dated-phrasing prototype run on base.md went from 12 dates to 0 (exit 0).
- Outcome: pending

## 2026-10-29 — name-becomes-scanner-data — edit
- Motivation: _agent-guidance#348 (prompt audit): dated incident IDs and dates inside always-loaded rules cost context and go stale.
- Change: dates and incident numbers dropped from the rule text, the mechanism kept; the originals moved to docs/evidence/base-md-incidents.md, which base.md's opening now points to. No rule changed.
- Eval: section fixture not re-run, as the rule wording is unchanged; the dated-phrasing prototype run on base.md went from 12 dates to 0 (exit 0).
- Outcome: pending

## 2026-10-29 — test-that-can-signal-kills-every-session — edit
- Motivation: _agent-guidance#348 (prompt audit): dated incident IDs and dates inside always-loaded rules cost context and go stale.
- Change: dates and incident numbers dropped from the rule text, the mechanism kept; the originals moved to docs/evidence/base-md-incidents.md, which base.md's opening now points to. No rule changed.
- Eval: section fixture not re-run, as the rule wording is unchanged; the dated-phrasing prototype run on base.md went from 12 dates to 0 (exit 0).
- Outcome: pending

## 2026-10-29 — subagent-delegation — edit
- Motivation: _agent-guidance#348 (prompt audit): dated incident IDs and dates inside always-loaded rules cost context and go stale.
- Change: dates and incident numbers dropped from the rule text, the mechanism kept; the originals moved to docs/evidence/base-md-incidents.md, which base.md's opening now points to. No rule changed.
- Eval: section fixture not re-run, as the rule wording is unchanged; the dated-phrasing prototype run on base.md went from 12 dates to 0 (exit 0).
- Outcome: pending

## 2026-10-29 — git-practices — edit
- Motivation: _agent-guidance#348 (prompt audit): dated incident IDs inside always-loaded rules; same issue's 2026-10-28 finding, that the stub's merge floor lacked the squash exception this section states, was fixed in stub.md in the same PR.
- Change: the squash-stranding date and the closing-keyword incident IDs moved to docs/evidence/base-md-incidents.md; mechanism and rules unchanged.
- Eval: section fixture not re-run, as the rule wording is unchanged; the dated-phrasing prototype run on base.md went from 12 dates to 0 (exit 0).
- Outcome: pending

## 2026-10-29 — read-before-you-start — edit
- Motivation: 2026-10-28/29, a cms-platform session got 403 from the code scanning alerts API and neither GitHub MCP server has a code scanning tool; the owner asked for the workaround to be recorded here.
- Change: a third pointer, to docs/reference/code-scanning-alerts.md (first a read-only `gh api` call through a Remote Control session on the owner's device, then a pinned local CodeQL run as the fallback). The full build sat 2 bytes under the 29696-byte Codex budget, so the three pointers now share one base URL and name their files, instead of three full URLs; section 342 -> 295 bytes.
- Eval: skills-evals fixture not re-run for this bullet; the technique itself was checked on cms-platform, device route 37/37 alerts read and the local CodeQL fallback matching 37/37 by rule and file.
- Outcome: pending

## 2026-10-26 — working-in-these-repos — edit
- Motivation: owner, 2026-10-26: handed edits to apply to the eval routine's saved prompt, he asked for the whole text to paste instead, and for a rule to always do that.
- Change: a bullet saying text the owner must paste (a routine prompt, a settings field) is given whole, never as edits; worded tight for the 29696-byte Codex budget (PR #342).
- Eval: none — no fixture yet
- Outcome: pending

## 2026-10-26 — finding-your-unknowns — edit
- Motivation: owner rule 2026-10-26: a git hook is the first choice for a durable finding, ahead of a skill or text, both for fleet rules and for a repo's own.
- Change: the "durable findings" list now puts a commit-checkable rule first, as a check in `templates/agent-checks/agent-checks` (fleet) or the repo's `.agent-checks/local.sh` (one repo), with a pointer to the how-to atop `.githooks/agent-checks`; section 786 -> 1015 bytes (ADR 0027 branch; PR number not yet assigned).
- Eval: none — no fixture yet
- Outcome: pending

## 2026-10-23 — read-before-you-start — create
- Motivation: owner decision 2026-10-23: niche guidance that concerns few sessions should be a pointer, not always-on text; this section is the home for such pointers (base.md is copied into other repos, so the links are absolute URLs).
- Change: new section with two bullets: settings schema design (docs/reference/settings-schema-design.md, the one-meaning-one-value rule, scope and access keys required unless their default selects nothing, JSON/GitHub terminology) and network allowlists (docs/reference/network-allowlists.md).
- Eval: none — no fixture yet
- Outcome: pending

## 2026-10-23 — network-allowlists — remove
- Motivation: owner decision 2026-10-23: editing an egress allowlist concerns few sessions, so the section moves behind a pointer to free always-on budget.
- Change: removed the section and its eval-coverage.yml row; every fact (the two allowlists, the changelog-sidecar rule, the `*.example.com` apex trap, the default-list checkbox) moved to docs/reference/network-allowlists.md, reached from read-before-you-start. Section 611 bytes removed.
- Eval: none — no fixture yet
- Outcome: pending

## 2026-10-23 — working-in-these-repos — edit
- Motivation: owner decision 2026-10-23: the settings-schema rule concerns a tiny fraction of sessions and should not cost always-on context, so it moves behind a pointer and the wording trims made only to fit it are not wanted.
- Change: reverted to main: removed the inline **One meaning, one value** bullet (and the earlier **Never two forms for one meaning** and **One meaning, one spelling** wordings); the rule now lives in docs/reference/settings-schema-design.md. Section 1,909 -> 1,376 bytes (-533).
- Eval: none — no fixture yet
- Outcome: pending

## 2026-10-23 — section-docker — edit
- Motivation: owner decision 2026-10-23: the settings-schema rule concerns a tiny fraction of sessions and should not cost always-on context, so it moves behind a pointer and the wording trims made only to fit it are not wanted.
- Change: reverted to main the wording trims made to fit the inline rule (Pin base image tags, HEALTHCHECK); no rule changed.
- Eval: none — no fixture yet
- Outcome: pending

## 2026-10-23 — section-dotnet — edit
- Motivation: owner decision 2026-10-23: the settings-schema rule concerns a tiny fraction of sessions and should not cost always-on context, so it moves behind a pointer and the wording trims made only to fit it are not wanted.
- Change: reverted to main the wording trims made to fit the inline rule (using, .NET version); no rule changed.
- Eval: none — no fixture yet
- Outcome: pending

## 2026-10-23 — section-go — edit
- Motivation: owner decision 2026-10-23: the settings-schema rule concerns a tiny fraction of sessions and should not cost always-on context, so it moves behind a pointer and the wording trims made only to fit it are not wanted.
- Change: reverted to main the wording trims made to fit the inline rule (interface); no rule changed.
- Eval: none — no fixture yet
- Outcome: pending

## 2026-10-23 — section-javascript — edit
- Motivation: owner decision 2026-10-23: the settings-schema rule concerns a tiny fraction of sessions and should not cost always-on context, so it moves behind a pointer and the wording trims made only to fit it are not wanted.
- Change: reverted to main the wording trims made to fit the inline rule (const/let/var); no rule changed.
- Eval: none — no fixture yet
- Outcome: pending

## 2026-10-23 — section-rust — edit
- Motivation: owner decision 2026-10-23: the settings-schema rule concerns a tiny fraction of sessions and should not cost always-on context, so it moves behind a pointer and the wording trims made only to fit it are not wanted.
- Change: reverted to main the wording trims made to fit the inline rule (two bullets); no rule changed.
- Eval: none — no fixture yet
- Outcome: pending

## 2026-10-23 — working-in-these-repos — edit
- Motivation: owner review 2026-10-23 of the narrowed rule: its terms did not match JSON and GitHub documentation, and "a deliberate per-entry decision" is a judgment call two agents would settle differently.
- Change: replaced **Never two forms for one meaning** with **One meaning, one value**. Terms aligned with JSON and GitHub docs: array not list, element not entry, type not shape, omitted not absent, JSON array syntax (`["none"]`). Replaced the criterion "a deliberate per-entry decision" with a testable one: a key that selects what a tool acts on or what access it grants is required unless its default selects nothing, so omitting it must not widen either; other keys may default, in one place, documented with the key. Example: repo-settings' `manage` (in progress), an array, required in each `repos` element. Section 1,930 -> 1,909 bytes (-21).
- Eval: none — no fixture yet
- Outcome: pending

## 2026-10-23 — working-in-these-repos — edit
- Motivation: owner narrowed the rule 2026-10-23: the first version (same PR) banned defaults on every setting, and ordinary tunables with a documented default are fine. Corrects the 2026-10-23 working-in-these-repos entry below.
- Change: replaced the **One meaning, one spelling** bullet with **Never two forms for one meaning** (no two types, shapes or synonyms for one value of a key, alternates rejected with an error naming the accepted form; a per-entry decision such as scope, inclusion, ownership or permissions is a required key with no default; other keys may default, in one place, documented beside the key; example repo-settings' `manage:`, redesign underway). Restored the on-hold bullet's original wording, which `test/test-on-hold-label.js` pins. Section 1,376 -> 1,930 bytes on main (+554; the bullet is 573).
- Eval: none — no fixture yet
- Outcome: pending

## 2026-10-23 — section-docker — edit
- Motivation: make room for the narrowed one-form-per-meaning rule in working-in-these-repos (base.md's full build would otherwise be 164 bytes over its 29696-byte budget). Wording-only: no rule removed.
- Change: `Pin base image tags to a specific digest or version; never use latest` -> `Pin base images to a digest or version; never latest`; `HEALTHCHECK instructions for services that run as long-lived processes` -> `HEALTHCHECK for long-lived services`; section 604 -> 552 bytes (-52).
- Eval: none — no fixture yet
- Outcome: pending

## 2026-10-23 — section-dotnet — edit
- Motivation: make room for the narrowed one-form-per-meaning rule in working-in-these-repos (base.md's full build would otherwise be 164 bytes over its 29696-byte budget). Wording-only: no rule removed.
- Change: `using statements or using declarations` -> `using`; `Target the .NET version already in use in the project —` -> `Keep the project's .NET version;`; section 662 -> 602 bytes (-60).
- Eval: none — no fixture yet
- Outcome: pending

## 2026-10-23 — section-go — edit
- Motivation: make room for the narrowed one-form-per-meaning rule in working-in-these-repos (base.md's full build would otherwise be 164 bytes over its 29696-byte budget). Wording-only: no rule removed.
- Change: `at the point of use, not at the point of implementation` -> `where used, not where implemented`; section 553 -> 531 bytes (-22).
- Eval: none — no fixture yet
- Outcome: pending

## 2026-10-23 — section-javascript — edit
- Motivation: make room for the narrowed one-form-per-meaning rule in working-in-these-repos (base.md's full build would otherwise be 164 bytes over its 29696-byte budget). Wording-only: no rule removed.
- Change: `use let only when reassignment is necessary; never use var` -> `let only when reassigning, never var`; section 495 -> 473 bytes (-22).
- Eval: none — no fixture yet
- Outcome: pending

## 2026-10-23 — section-rust — edit
- Motivation: make room for the narrowed one-form-per-meaning rule in working-in-these-repos (base.md's full build would otherwise be 164 bytes over its 29696-byte budget). Wording-only: no rule removed.
- Change: `only when they are meaningful` -> `only when meaningful`, `acceptable only in tests` -> `fine only in tests`; section 555 -> 539 bytes (-16).
- Eval: none — no fixture yet
- Outcome: pending

## 2026-10-23 — working-in-these-repos — edit
- Motivation: owner request 2026-10-23: meeting two representations of one meaning sends the owner on a research expedition to prove they behave the same; spare the next reader that ambiguity.
- Change: added the bullet **One meaning, one spelling** (a key, field, flag, CLI option or API parameter gets one representation per meaning: no default equal to an explicit value, no synonyms, no mixed shapes; require the key and reject the alternates with an error naming the accepted form; example repo-settings' `manage:`, redesign underway). To fit, tightened the on-hold bullet (work list `no commits, ... follow-ups that do it` -> `commits, ... follow-ups`; `Only the owner adds or removes the label, or an agent the owner directs in that session` -> `Only the owner, or an agent they direct that session, changes the label`), `until the final output` -> `to the final output`, `the display or write` -> `display or write`, and the writing-style bullet to one line; section 1,376 -> 1,765 bytes (+389; the new bullet is 440).
- Eval: none — no fixture yet
- Outcome: pending

## 2026-10-23 — finding-your-unknowns — edit
- Motivation: make room for the one-meaning-one-spelling rule in working-in-these-repos; the full build was 4 bytes under its 29696-byte budget before it. Wording-only: no rule, threshold or command removed.
- Change: memory-home hook clause reworded (`blocks a session that skips it`), `a type: user note about the person` -> `a type: user note`, finding-unknowns sentence tightened, `it is` -> `it's`; section 786 -> 746 bytes (-40).
- Eval: none — no fixture yet
- Outcome: pending

## 2026-10-23 — workstation-layout — edit
- Motivation: make room for the one-meaning-one-spelling rule in working-in-these-repos; the full build was 4 bytes under its 29696-byte budget before it. Wording-only: no rule, threshold or command removed.
- Change: reflowed the one bullet onto two lines; section 149 -> 147 bytes (-2).
- Eval: none — no fixture yet
- Outcome: pending

## 2026-10-23 — network-allowlists — edit
- Motivation: make room for the one-meaning-one-spelling rule in working-in-these-repos; the full build was 4 bytes under its 29696-byte budget before it. Wording-only: no rule, threshold or command removed.
- Change: `Add a changelog entry when you change one` -> `Changing one adds a changelog entry`; `the dialog at claude.ai/code is` -> `whose claude.ai/code dialog is`; section 618 -> 611 bytes (-7).
- Eval: none — no fixture yet
- Outcome: pending

## 2026-10-23 — automation-vs-branch-protection — edit
- Motivation: make room for the one-meaning-one-spelling rule in working-in-these-repos; the full build was 4 bytes under its 29696-byte budget before it. Wording-only: no rule, threshold or command removed.
- Change: bypass-actor bullet reflowed; concurrency bullet `win the context and block the merge for good` -> `take the context and block the merge`, reflowed; section 2,083 -> 2,071 bytes (-12).
- Eval: none — no fixture yet
- Outcome: pending

## 2026-10-23 — two-github-connectors — edit
- Motivation: make room for the one-meaning-one-spelling rule in working-in-these-repos; the full build was 4 bytes under its 29696-byte budget before it. Wording-only: no rule, threshold or command removed.
- Change: #83 citation shortened to `get_status` `pending`, every check run green; github-mcp bullet reflowed; section 1,259 -> 1,248 bytes (-11).
- Eval: none — no fixture yet
- Outcome: pending

## 2026-10-23 — github-404-means-not-authorized — edit
- Motivation: make room for the one-meaning-one-spelling rule in working-in-these-repos; the full build was 4 bytes under its 29696-byte budget before it. Wording-only: no rule, threshold or command removed.
- Change: 2026-08-19 citation shortened to `a reconnected MCP server was blind to a private repo the other read`; probe bullet reflowed; section 884 -> 863 bytes (-21).
- Eval: none — no fixture yet
- Outcome: pending

## 2026-10-23 — fleet-spans-two-owners — edit
- Motivation: make room for the one-meaning-one-spelling rule in working-in-these-repos; the full build was 4 bytes under its 29696-byte budget before it. Wording-only: no rule, threshold or command removed.
- Change: `sync.yml and sibling workflows` -> `sync.yml and siblings`; 2026-08-25 citation shortened to `search missed jodidaniel.com's skills.lock`; `per-session and` -> `per-session,`; section 986 -> 967 bytes (-19).
- Eval: none — no fixture yet
- Outcome: pending

## 2026-10-23 — watch-finished-is-not-ci-passed — edit
- Motivation: make room for the one-meaning-one-spelling rule in working-in-these-repos; the full build was 4 bytes under its 29696-byte budget before it. Wording-only: no rule, threshold or command removed.
- Change: issue #81 citation shortened to `0/20 trials at 48 kB, 18/20 at 95 kB` (both measurements kept); here-string example joined onto one line; section 1,375 -> 1,363 bytes (-12).
- Eval: none — no fixture yet
- Outcome: pending

## 2026-10-23 — git-push-does-not-mean-commit-exists — edit
- Motivation: make room for the one-meaning-one-spelling rule in working-in-these-repos; the full build was 4 bytes under its 29696-byte budget before it. Wording-only: no rule, threshold or command removed.
- Change: 2026-08-29 wrong-ref citation shortened to `commit on main, stale branch pushed`; section 1,143 -> 1,109 bytes (-34).
- Eval: none — no fixture yet
- Outcome: pending

## 2026-10-23 — dependency-updates — edit
- Motivation: make room for the one-meaning-one-spelling rule in working-in-these-repos; the full build was 4 bytes under its 29696-byte budget before it. Wording-only: no rule, threshold or command removed.
- Change: `semver-minor-days` / `-patch-days` -> `semver-minor-days`/`-patch-days`; section 546 -> 544 bytes (-2).
- Eval: none — no fixture yet
- Outcome: pending

## 2026-10-23 — name-becomes-scanner-data — edit
- Motivation: make room for the one-meaning-one-spelling rule in working-in-these-repos; the full build was 4 bytes under its 29696-byte budget before it. Wording-only: no rule, threshold or command removed.
- Change: cms-platform-secrets incident shortened to one parenthetical clause (`reddened both consumer sites; full-history scans outlive a rename`); check-a-name bullet reflowed; section 1,022 -> 957 bytes (-65).
- Eval: none — no fixture yet
- Outcome: pending

## 2026-10-23 — pinning-github-actions — edit
- Motivation: make room for the one-meaning-one-spelling rule in working-in-these-repos; the full build was 4 bytes under its 29696-byte budget before it. Wording-only: no rule, threshold or command removed.
- Change: `so a tag in a third-party reusable-workflow ref is for review to catch` -> `review catches a tag in a third-party reusable-workflow ref`; section 1,150 -> 1,139 bytes (-11).
- Eval: none — no fixture yet
- Outcome: pending

## 2026-10-23 — test-that-can-signal-kills-every-session — edit
- Motivation: make room for the one-meaning-one-spelling rule in working-in-these-repos; the full build was 4 bytes under its 29696-byte budget before it. Wording-only: no rule, threshold or command removed.
- Change: dropped the repeated `(2026-10-04)` on the mid-verifier bullet (the section opens with that date), `re-running the suite` -> `re-running it`; section 943 -> 923 bytes (-20).
- Eval: none — no fixture yet
- Outcome: pending

## 2026-10-23 — subagent-delegation — edit
- Motivation: make room for the one-meaning-one-spelling rule in working-in-these-repos; the full build was 4 bytes under its 29696-byte budget before it. Wording-only: no rule, threshold or command removed.
- Change: reflowed the orchestrator, verifier and live-test bullets; `that it must not copy real credentials` -> `no copying real credentials`; `fix the staleness threshold and the fallback` -> `set the staleness threshold and fallback`; section 2,554 -> 2,535 bytes (-19).
- Eval: none — no fixture yet
- Outcome: pending

## 2026-10-23 — skills-ecosystem — edit
- Motivation: make room for the one-meaning-one-spelling rule in working-in-these-repos; the full build was 4 bytes under its 29696-byte budget before it. Wording-only: no rule, threshold or command removed.
- Change: reflowed the registry and cloud-session bullets; `a repo may be deliberately out` -> `a repo may opt out`; section 1,228 -> 1,214 bytes (-14).
- Eval: none — no fixture yet
- Outcome: pending

## 2026-10-23 — two-setup-gaps — edit
- Motivation: make room for the one-meaning-one-spelling rule in working-in-these-repos; the full build was 4 bytes under its 29696-byte budget before it. Wording-only: no rule, threshold or command removed.
- Change: `not as a greeting, not only for skills work` -> `not as a greeting or only for skills work`; `nearest ancestor of the cwd holding more than one repo checkout` -> `nearest cwd ancestor holding several repo checkouts`; condition 3 `does not already register a` -> `lacks a`; snippet-home sentence tightened; section 1,970 -> 1,922 bytes (-48).
- Eval: none — no fixture yet
- Outcome: pending

## 2026-10-23 — git-practices — edit
- Motivation: make room for the one-meaning-one-spelling rule in working-in-these-repos; the full build was 4 bytes under its 29696-byte budget before it. Wording-only: no rule, threshold or command removed.
- Change: closing-keyword citations shortened to `cms-platform#283, _agent-guidance#136` (dropped the commit and source-PR detail); squash exception names the three repos once; stale-WIP clause tightened; section 1,484 -> 1,435 bytes (-49).
- Eval: none — no fixture yet
- Outcome: pending

## 2026-10-20 — agent-contribution-markers — create
- Motivation: owner decision 2026-10-20: every agent write on GitHub goes out as Adam's account and only Claude Code's default commit trailer and PR footer marked it; issue comments, reviews and replies were indistinguishable from Adam's own (ADR 0023).
- Change: new section: the `<sub>🤖 Written by <agent> on behalf of @Adam-S-Daniel</sub>` footer, the `agent-authored` label, the `Agent:` commit trailer, a marked comment after a merge, close or label change, never an APPROVE review; enforced by the new `.claude/hooks/github-write-marker.sh`.
- Eval: none — no fixture yet
- Outcome: pending

## 2026-10-20 — anything-you-name-gets-its-link — edit
- Motivation: make room for the new agent-contribution-markers section; the full build was 1 byte under its 29696-byte budget before it.
- Change: shortened the two incident citations to one clause each (jodidaniel.com#176, 2026-08-29); the three rules are unchanged.
- Eval: none — no fixture yet
- Outcome: pending

## 2026-10-20 — two-github-connectors — edit
- Motivation: make room for the new agent-contribution-markers section; the full build was 1 byte under its 29696-byte budget before it.
- Change: tightened the `github-mcp` bullet's wording and dropped the obsolete example prefix `mcp__b26ebb34-…__*`; the probe-by-name rule, the #83 citation and every capability fact stay.
- Eval: none — no fixture yet
- Outcome: pending

## 2026-10-20 — fleet-spans-two-owners — edit
- Motivation: make room for the new agent-contribution-markers section; the full build was 1 byte under its 29696-byte budget before it.
- Change: shortened the issue #37 citation to one clause; the denominator rule is unchanged.
- Eval: none — no fixture yet
- Outcome: pending

## 2026-10-20 — pinning-github-actions — edit
- Motivation: make room for the new agent-contribution-markers section; the full build was 1 byte under its 29696-byte budget before it.
- Change: shortened the stale-comment citation to `2026-08-20, GHA-bench#52`, and stated the cms-platform carve-out once for both ref shapes instead of spelling out both full paths.
- Eval: none — no fixture yet
- Outcome: pending

## 2026-10-20 — subagent-delegation — edit
- Motivation: make room for the new agent-contribution-markers section; the full build was 1 byte under its 29696-byte budget before it.
- Change: shortened the orphan-loop citation to `2026-08-29: a 999/0 tree read 985/14`.
- Eval: none — no fixture yet
- Outcome: pending

## 2026-10-20 — two-setup-gaps — edit
- Motivation: make room for the new agent-contribution-markers section; the full build was 1 byte under its 29696-byte budget before it.
- Change: reworded the durable-machine paragraph in fewer words; every command, threshold and step stays.
- Eval: none — no fixture yet
- Outcome: pending

## 2026-10-20 — security — edit
- Motivation: owner request after an agent recommended a fine-grained PAT for a skills-evals workflow, then switched to a read-only GitHub App; only the repo-settings skill steered toward Apps, nothing fleet-wide did.
- Change: added one bullet, automation authenticates as a scoped GitHub App, not a PAT; merged the secrets and TLS bullets to stay inside the 29696-byte full-build budget (a longer draft overran it by 224 bytes).
- Eval: none — no fixture yet
- Outcome: pending

## 2026-10-19 — pinning-github-actions — edit
- Motivation: GitHub workflow lockfiles (public preview 2026-10-14) allow tags in `uses:` with an immutable pin; the ai-usage-dashboard pilot (PR https://github.com/Adam-S-Daniel/ai-usage-dashboard/pull/11) showed the runner runs whatever commit the lockfile names and that `--verify` v0.2.0 exits 0 when the API fails.
- Change: two accepted forms (lockfile target, 40-hex SHA legacy); exact tag written by hand, local actions as `$/`, cross-repo reusable workflows take a full SHA in both forms (no lockfile locks them, tested); a repo with local actions that runs actionlint, or with `./` refs into a runtime checkout (cms-platform), stays legacy; a lockfile repo runs the shared action `Adam-S-Daniel/verify-actions-lock` (gh-actions-lock `--verify`, sha256-checked, verifying only on workflow or local-action changes, failing on any pin finding but the Dependabot-config warning `cooldown-config-ignored`) in a required check, and turns on GitHub's Require lockfile policy; ADR 0024 (tested behavior, recovery, cms-platform consumers), evidence `docs/evidence/2026-10-20-stale-lockfile.md`. Stub floor bullet updated to match.
- Eval: none — no fixture yet
- Outcome: pending

## 2026-10-17 — working-in-these-repos — edit
- Motivation: owner request to drop the spreadsheet example from the full-precision rule. Also corrects the entry below: PR #294 merged 2026-10-17, so its "Outcome: pending" is superseded.
- Change: removed the parenthetical `=TRUNC(A2/60,2)` example from the bullet added in PR #294.
- Eval: none — no fixture yet
- Outcome: merged 2026-10-17 (PR #295)

## 2026-10-17 — working-in-these-repos — edit
- Motivation: owner rule, stated 2026-10-17 after a spreadsheet percent nested ROUND inside the division and a page rounded minutes before truncating a percent: never discard precision before the final output.
- Change: one bullet added — carry full precision through intermediate steps in code and formulas; round or truncate only at the final display or write.
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-10-17

## 2026-10-04 — test-that-can-signal-kills-every-session — edit
- Motivation: owner decision on the session-7 prompt audit's "History narratives" findings: move incident narratives longer than about two lines to `docs/evidence/` and leave a pointer (ADR 0018).
- Change: the four-line `kill(-1)` story moved verbatim to `docs/evidence/2026-10-04-killpg-on-a-mocked-pid.md`, replaced by a one-clause dated pointer with its full URL; the five rules are unchanged; section 1,011 -> 943 bytes (-68).
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-10-04

## 2026-10-04 — two-github-connectors — edit
- Motivation: the section says to probe the org connector by NAME, never a remembered prefix, yet labeled it `mcp__github-mcp__*`; a 2026-10-04 terminal session exposed it as `mcp__claude_ai_github-mcp__*` (flagged by 6 of the session-7 prompt audits).
- Change: label the bullet by connector name `github-mcp` and say its tool prefix varies by surface; the dated `mcp__b26ebb34-…__*` history stays; section 1,396 -> 1,410 bytes (+14).
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-10-04

## 2026-10-04 — two-setup-gaps — edit
- Motivation: [_agent-guidance#175](https://github.com/Adam-S-Daniel/_agent-guidance/issues/175) rechecks plugin commit-recording fixes without treating metadata changes as proof that installed contents refresh.
- Change: require CLI ≥ 2.1.280 for recorded SHAs, inspect differing commits, locate bundle contents via `installPath`, try update and recheck before conditional reinstall; retain the historical version-gate distinction and next-session loading rule; section 2,146 -> 2,029 bytes (-117).
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-10-04

## 2026-10-04 — test-that-can-signal-kills-every-session — create
- Motivation: 2026-10-04 skills-evals test (https://github.com/Adam-S-Daniel/skills-evals/pull/250) killed every process the user owned: a mocked `Popen` made cleanup run `os.killpg(1, SIGKILL)`, i.e. `kill(-1, SIGKILL)`; the kill recurred ~15 times when resumed agents re-ran the suite.
- Change: new section: refuse any pid or group but an `int` > 1, patch every signal call when mocking a spawn, treat a sandboxed 137 with no OOM as a finding (never escalate out), a session dying mid-verifier is evidence against the verifier, run spawning/signaling suites in a PID namespace; section 1,011 bytes (new).
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-10-04

## 2026-10-04 — working-in-these-repos — edit
- Motivation: Making room under the 25,600-byte cap for the new kill-minus-one section (skills-evals#250 incident); wording-only trim, no rule, date or link dropped.
- Change: dropped `(email, bio, proposal)` after the writing-style rule; AST-check bullet: dropped the parenthetical `(jodidaniel host-loop gap, `cms-platform`)` and the `page.goto(...)` example, keeping `regex cannot see a template-literal variable`; section 1,376 -> 1,268 bytes (-108).
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-10-04

## 2026-10-04 — finding-your-unknowns — edit
- Motivation: Making room under the 25,600-byte cap for the new kill-minus-one section (skills-evals#250 incident); wording-only trim, no rule, date or link dropped.
- Change: removed emphasis bold from two words; section 794 -> 786 bytes (-8).
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-10-04

## 2026-10-04 — workstation-layout — edit
- Motivation: Making room under the 25,600-byte cap for the new kill-minus-one section (skills-evals#250 incident); wording-only trim, no rule, date or link dropped.
- Change: removed emphasis bold from `Windows`/`WSL`; section 157 -> 149 bytes (-8).
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-10-04

## 2026-10-04 — data-exposure-in-ci — edit
- Motivation: Making room under the 25,600-byte cap for the new kill-minus-one section (skills-evals#250 incident); wording-only trim, no rule, date or link dropped.
- Change: removed emphasis bold on `public` and `PRs`, dropped the undated aside `(a workflow once logged email addresses)` and the parenthetical `(objects stay fetchable by SHA until GC)`; section 1,289 -> 1,197 bytes (-92).
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-10-04

## 2026-10-04 — network-allowlists — edit
- Motivation: Making room under the 25,600-byte cap for the new kill-minus-one section (skills-evals#250 incident); wording-only trim, no rule, date or link dropped.
- Change: condensed the intro sentence, removed emphasis bold, shortened the quoted checkbox label to `also include default list…`; section 662 -> 618 bytes (-44).
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-10-04

## 2026-10-04 — automation-vs-branch-protection — edit
- Motivation: Making room under the 25,600-byte cap for the new kill-minus-one section (skills-evals#250 incident); wording-only trim, no rule, date or link dropped.
- Change: dropped the quoted `405 ... is cancelled` error text and `(e.g. the AGENTS.md sync App)`, removed emphasis bold on `parses`; section 2,170 -> 2,083 bytes (-87).
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-10-04

## 2026-10-04 — two-github-connectors — edit
- Motivation: Making room under the 25,600-byte cap for the new kill-minus-one section (skills-evals#250 incident); wording-only trim, no rule, date or link dropped.
- Change: removed emphasis bold on `strict subset` and `only`; section 1,404 -> 1,396 bytes (-8).
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-10-04

## 2026-10-04 — fleet-spans-two-owners — edit
- Motivation: Making room under the 25,600-byte cap for the new kill-minus-one section (skills-evals#250 incident); wording-only trim, no rule, date or link dropped.
- Change: removed emphasis bold on `to a search index` and `plausible, complete-shaped, wrong`; section 1,061 -> 1,053 bytes (-8).
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-10-04

## 2026-10-04 — github-404-means-not-authorized — edit
- Motivation: Making room under the 25,600-byte cap for the new kill-minus-one section (skills-evals#250 incident); wording-only trim, no rule, date or link dropped.
- Change: removed emphasis bold on `404, not 403`; `add_repo "already attached" is session scope, not the connector's` -> `... is session scope`, `the other had just read` -> `the other had read`; section 918 -> 884 bytes (-34).
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-10-04

## 2026-10-04 — watch-finished-is-not-ci-passed — edit
- Motivation: Making room under the 25,600-byte cap for the new kill-minus-one section (skills-evals#250 incident); wording-only trim, no rule, date or link dropped.
- Change: dropped the undated `(e2e and lint FAILURE once read green)` and `(it broke sync.sh)` asides and the second, redundant here-string idiom for the `grep -q` fix; the first idiom and the rule stay; section 1,485 -> 1,375 bytes (-110).
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-10-04

## 2026-10-04 — name-becomes-scanner-data — edit
- Motivation: Making room under the 25,600-byte cap for the new kill-minus-one section (skills-evals#250 incident); wording-only trim, no rule, date or link dropped.
- Change: removed emphasis bold on `keyword`, tightened the `cms-platform-secrets` anecdote (same facts, minus `until history is rewritten`); section 1,106 -> 1,022 bytes (-84).
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-10-04

## 2026-10-04 — pinning-github-actions — edit
- Motivation: Making room under the 25,600-byte cap for the new kill-minus-one section (skills-evals#250 incident); wording-only trim, no rule, date or link dropped.
- Change: dropped the example `uses:` block (the sentence above states it), the closing `Nothing third-party is ever a tag.` (the lead already says never a tag), and `Resolve a version with` -> `Resolve one with`, dropped `or the Dependabot PR title`; section 1,506 -> 1,357 bytes (-149).
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-10-04

## 2026-10-04 — subagent-delegation — edit
- Motivation: Making room under the 25,600-byte cap for the new kill-minus-one section (skills-evals#250 incident); wording-only trim, no rule, date or link dropped.
- Change: dropped the undated `(a reviewer once did)`, shortened the `echo $?` parenthetical, dropped `output faces the same test/CI proof` (restated by the verifier bullet and Working in these repos), removed emphasis bold on two phrases, `e.g. ` before Explore/Plan, `before disarming anything` -> `before disarming`; section 2,681 -> 2,581 bytes (-100).
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-10-04

## 2026-10-04 — skills-ecosystem — edit
- Motivation: Making room under the 25,600-byte cap for the new kill-minus-one section (skills-evals#250 incident); wording-only trim, no rule, date or link dropped.
- Change: dropped the `(cloud-safe, default-on)` and `(machine-bound)` plugin annotations, removed emphasis bold on `into` and `no`; section 1,277 -> 1,228 bytes (-49).
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-10-04

## 2026-10-04 — two-setup-gaps — edit
- Motivation: Making room under the 25,600-byte cap for the new kill-minus-one section (skills-evals#250 incident); wording-only trim, no rule, date or link dropped.
- Change: removed emphasis bold on six phrases, `Neither check` -> `Neither`; section 2,184 -> 2,146 bytes (-38).
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-10-04

## 2026-10-04 — git-practices — edit
- Motivation: Making room under the 25,600-byte cap for the new kill-minus-one section (skills-evals#250 incident); wording-only trim, no rule, date or link dropped.
- Change: condensed the worktree bullet (`other checkouts untouched`), `redo the work there` -> `redo the work`; section 1,518 -> 1,484 bytes (-34).
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-10-04

## 2026-10-04 — section-python — edit
- Motivation: the same 2026-10-04 incident: `MagicMock` implements `__index__`/`__int__` as `1`, so a mock reaching an int-taking OS call acts on pid 1.
- Change: added a bullet: patch `os.kill`/`os.killpg`/`os.waitpid`/`os.close` whenever `subprocess` is mocked, or use `spec=subprocess.Popen` with an explicit `pid`; section 544 -> 786 bytes (+242).
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-10-04

## 2026-10-04 — working-in-these-repos — edit
- Motivation: review found the new pause rule unclear about `on-hold` being a label and the owner pausing the item.
- Change: clarified the label, prohibition, passive status, and owner control; the base grew from 25,154 to 25,251 bytes (+97 this revision; +321 total versus origin/main, including the initial +224-byte addition).
- Eval: local deterministic [test/test-on-hold-label.js](../test/test-on-hold-label.js), policy mutation: 1 failed, 8 skipped, exit 1; unmutated suite: 9 passed, exit 0.
- Outcome: pending — proposed 2026-10-04

## 2026-10-04 — working-in-these-repos — edit
- Motivation: the owner requested a standard pause for issues and PRs on 2026-10-04, using the [GHA-bench cloud benchmark PR](https://github.com/Adam-S-Daniel/GHA-bench/pull/44) as the example.
- Change: added the owner-controlled `on-hold` rule, passive status allowance, and prohibition on paused work and follow-ups; full policy and provisioning in [on-hold-label.md](reference/on-hold-label.md); +224 bytes.
- Eval: local deterministic [test/test-on-hold-label.js](../test/test-on-hold-label.js): `node --test test/test-on-hold-label.js`, 9 tests, exit 0; all 9 guards independently reject in-memory policy or provisioning mutations (each 1 failed, 8 skipped, exit 1).
- Outcome: pending — proposed 2026-10-04

## 2026-10-04 — fleet-spans-two-owners — edit
- Motivation: [#177](https://github.com/Adam-S-Daniel/_agent-guidance/issues/177): CLI 2.1.282 added attaching a repo from a different GitHub owner to a running cloud session, so "hosted sessions refuse cross-owner attachment" is stale.
- Change: the reach bullet now says a session's reach is per-session and may miss an owner, true with or without cross-owner attachment; -6 bytes.
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-10-04

## 2026-10-04 — two-setup-gaps — edit
- Motivation: [#175](https://github.com/Adam-S-Daniel/_agent-guidance/issues/175): the "install behind" check failed silently. Measured on CLI 2.1.289 in a scratch config: the marketplace clone is `git clone --depth 1` (re-cloned on update), so after a refresh `merge-base --is-ancestor <gitCommitSha> HEAD` exits 128 and `rev-list --count` prints nothing; at sha == HEAD the ancestor test succeeds, reading "behind".
- Change: compare `gitCommitSha` with the clone's `rev-parse HEAD` (equal current, other behind, missing unknown) and say why ancestry and counting fail; to stay byte-neutral, locate the clone and bundle by `installLocation`/`installPath` (both measured in the same run) instead of spelled-out paths; -46 bytes.
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-10-04

## 2026-10-04 — subagent-delegation — edit
- Motivation: [#176](https://github.com/Adam-S-Daniel/_agent-guidance/issues/176): since CLI 2.1.271, custom and plugin subagents with `omitClaudeMd` run without user, project and local CLAUDE.md, so they never see this guidance.
- Change: named `omitClaudeMd` agents among the children that skip this file; +6 bytes.
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-10-04

## 2026-10-04 — skills-ecosystem — edit
- Motivation: [#174](https://github.com/Adam-S-Daniel/_agent-guidance/issues/174): the "CLI 2.1.273+" floor is disputed (docs say 2.1.273, the changelog 2.1.275) and synced skills answer to their short name since 2.1.269/2.1.281.
- Change: dropped the version floor; synced skills run as `/<name>`, or `/anthropic-skills:<name>` when the short name is taken; +14 bytes.
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-10-04

## 2026-10-02 — subagent-delegation — edit
- Motivation: the owner's user-level delegation preamble (`~/.claude/CLAUDE.md`) had no repo source and was Claude-only; the fleet section named model families and Claude-specific mechanics.
- Change: made the delegation bullet vendor-neutral (cheapest capable tier, mid tier, orchestrator, child session), folded in the spec contents and test/CI-proof gate, kept the Claude Code `settingSources: []` trap as a labeled example (PR #231).
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-10-02 (PR #231)

## 2026-10-02 — git-practices — edit
- Motivation: the owner's user-level "Separate workspaces" preamble (`~/.codex/AGENTS.md`) had no repo source and reached Codex only.
- Change: added the one-worktree-per-independent-coding-session rule, vendor-neutral (PR #231).
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-10-02 (PR #231)

## 2026-09-29 — dependency-updates — edit
- Motivation: cms-platform, fastmail-actions, adam-agentskills, repo-settings, and claude-memory-map already exclude their own cms-platform releases from cooldown because required checks gate the release tag; scheduled-run-health callers fell 20 releases behind in [cms-platform#424](https://github.com/Adam-S-Daniel/cms-platform/issues/424), closed 2026-09-22.
- Change: Records cms-platform's cooldown exclusion (#424) (PR #214).
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-09-29 (PR #214)

## 2026-09-29 — pinning-github-actions — edit
- Motivation: cms-platform, fastmail-actions, adam-agentskills, repo-settings, and claude-memory-map already exclude their own cms-platform releases from cooldown because required checks gate the release tag; scheduled-run-health callers fell 20 releases behind in [cms-platform#424](https://github.com/Adam-S-Daniel/cms-platform/issues/424), closed 2026-09-22.
- Change: Limits the 7-day wait to third-party releases, preserving the cms-platform release-tag carve-out (PR #214).
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-09-29 (PR #214)

## 2026-09-29 — sessions-get-cut-off — remove
- Motivation: the owner said the section is out of date (2026-09-29): the laptop-drops-sessions premise, and the commit-as-you-go / resume-pointer duties built on it, no longer apply.
- Change: removed the "Sessions get cut off" section and its eval-coverage.yml row (PR #213).
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-09-29 (PR #213)

## 2026-09-28 — workstation-layout — edit
- Motivation: One item was missing and one did not belong.
- Change: Added WSL paths. Removed misplaced prompt-elevation note. Dropped the `$env:COMPUTERNAME` hint. A Git Bash full-path note drafted for this section was left out because adam-agentskills' README already carries it (adam-agentskills PR #36).
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-09-28 (PR #203)

## 2026-09-28 — skills-ecosystem — edit
- Motivation: adam-agentskills PR #34 (ADR 0014) retired sync-skills and its global pre-push hook, so the "re-run `bash setup.sh`" advice for a push failing in every repo was false; a machine that pulled it without cleanup still fails because the hook points at a deleted script.
- Change: the every-repo push-failure bullet now names the retired hook and `setup.sh --owner-machine` as the cleanup; ADR 0014 reference dropped for budget (PR pending).
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-09-28

## 2026-09-22 — workstation-layout — edit
- Motivation: ZENDA is retired (_agent-guidance#117); a bullet naming the old host sends every session to a machine that no longer exists.
- Change: Windows guidance no longer includes a real machine name. It also adds where clones live in WSL; the manifest row moves from `skipped` (it was parked pending this rewrite) to `gap` (PR #157)
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-09-22 (PR #157)
## 2026-09-28 — working-in-these-repos — edit
- Motivation: the owner asked that every added or changed text use American English spelling (behavior, not behaviour), fleet-wide across both owners; the managed text itself said "behaviour".
- Change: new bullet requiring American English spelling in all added or changed text, comments and commits included; "New behaviour" → "New behavior". Room made inside the 28 KiB full-build budget by shortening the preamble's truncation sentence (PR #193).
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-09-28

## 2026-09-28 — name-becomes-scanner-data — edit
- Motivation: same owner request; the section said "serialising".
- Change: "serialising" → "serializing", no other change (PR #193).
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-09-28

## 2026-09-28 — two-setup-gaps — edit
- Motivation: bytes for the American English bullet inside the full-build size budget (28,668 of 28,672 before).
- Change: the opening sentence stops restating the heading ("Two setup gaps no repo can commit" → "No repo can commit either"); meaning unchanged (PR #193).
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-09-28

## 2026-09-28 — dependency-updates — edit
- Motivation: the owner reversed "the installed one, else latest" (written with a frequently updated laptop CLI in mind): a runner's preinstalled CLI can be any age, so a run should always install the newest release.
- Change: a run (CI, an eval) installs the harness CLI at npm `latest`, not the installed one, and records the version and models used (PR #188; companions https://github.com/Adam-S-Daniel/skills-evals/pull/203 and https://github.com/Adam-S-Daniel/adam-agentskills/pull/29).
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-09-28

## 2026-09-27 — dependency-updates — edit
- Motivation: the owner asked to stop adopting harness releases through manual pin-bump PRs: use the harness the environment already has, else install latest, and record which harness and model versions each run used.
- Change: harness CLIs (Claude Code, Codex; not `uses:` refs or SDK packages) are no longer pinned at all: the installed one, else latest, recording the harness version and the models used. Replaces this PR's earlier "newest release, still exact" wording; the "(they inherit `default-days`)" aside is dropped to stay inside the 28,672-byte full-build cap (PR #186; companions https://github.com/Adam-S-Daniel/skills-evals/pull/203 and https://github.com/Adam-S-Daniel/adam-agentskills/pull/28).
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-09-27

## 2026-09-27 — dependency-updates — edit
- Motivation: the owner adopts new model harnesses on day one in practice, and asked the fleet rule to match; the 7-day wait had CI running Claude Code 2.1.211 while `latest` was 2.1.283.
- Change: model harnesses (Claude Code, Codex CLI) skip the 7-day wait for a hand bump and take the newest release, still pinned exact; the rest of the section is reworded to pay for it inside the 28,672-byte full-build cap (PR #186; companion pin bumps in https://github.com/Adam-S-Daniel/skills-evals/pull/203 and https://github.com/Adam-S-Daniel/adam-agentskills/pull/28).
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-09-27

## 2026-09-24 — workstation-layout — edit
- Motivation: the public skills registry moved from Adam-S-Daniel/agentskills to Adam-S-Daniel/adam-agentskills (its ADR 0013), and the owner asked for the laptop's hostname to leave the fleet guidance.
- Change: The clone-location bullet names "the owner's Windows laptop" instead of a hostname; the WSL-elevation bullet drops the retired `adam-local` bundle name and keeps the skill name (PR #167)
- Eval: exempt (skipped row)
- Outcome: pending — opened 2026-09-24 (PR #167)

## 2026-09-24 — sessions-get-cut-off — edit
- Motivation: the owner asked for the laptop's hostname to leave the fleet guidance; the full build sits at its 28,672-byte cap, so the added words are paid for in the same PR.
- Change: The opening line names "the owner's laptop" instead of a hostname; "frequently" -> "often" and "the commit message ... or an ADR" -> "a commit message ... or ADR", wording only (PR #167)
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-09-24 (PR #167)

## 2026-09-24 — subagent-delegation — edit
- Motivation: the public skills registry moved to Adam-S-Daniel/adam-agentskills, where `disarm-inherited-reach` ships in the `adam-coding-anywhere` plugin, so `/adam:disarm-inherited-reach` no longer resolves.
- Change: The invocation is now `/adam-coding-anywhere:disarm-inherited-reach`; "(a reviewer once did, unasked)" loses "unasked" to stay inside the byte cap (PR #167)
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-09-24 (PR #167)

## 2026-09-24 — skills-ecosystem — edit
- Motivation: the public skills registry moved from Adam-S-Daniel/agentskills (bundles `adam`, `adam-local`, `fastmail`) to Adam-S-Daniel/adam-agentskills (plugins `adam-anything-anywhere`, `adam-coding-anywhere`, `adam-coding-local`, `adam-non-coding-local`), and agentskills-private was renamed adam-agentskills-private.
- Change: Names the new registry, its four plugins and the `/<plugin>:<skill>` invocation form; ADR citations read "registry ADR NNNN" (same numbers in adam-agentskills); the private registry's new name; "at session start" -> "at start" for the byte cap (PR #167)
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-09-24 (PR #167)

## 2026-09-24 — two-setup-gaps — edit
- Motivation: the marketplace a durable machine adds and updates is now adam-agentskills, the multi-repo snippet lives in that repo, and the owner asked for the laptop's hostname to leave the fleet guidance.
- Change: `marketplace add`/`update` name adam-agentskills; the snippet's home names adam-agentskills; the INSTALL example names "the owner's laptop"; small wording trims ("Once per session", "unset in", "never assume it", "yet says it did") keep the full build inside its 28,672-byte cap (PR #167)
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-09-24 (PR #167)

## 2026-09-22 — skills-ecosystem — edit
- Motivation: Claude Code 2.1.273+ syncs the claude.ai account store into terminal sessions too (agentskills issue #158); the section still read as though that channel were cloud-only.
- Change: Added the terminals bullet (setup.sh opts a machine out, cloud sessions can't; agentskills' ADR 0010) and tightened the section's other bullets, wording only, so the full build stays at the 28,672-byte cap; section 1274 -> 1287 bytes (PR #153)
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-09-22 (PR #153)

## 2026-09-15 — two-github-connectors — edit
- Motivation: room for the closing-keyword rule (_agent-guidance#132): the full build with every section was 28,648 of the suite's 28,672-byte ceiling.
- Change: Drops "a 404 means not visible to THIS connector — re-check on the other", which the adjacent 404 section already says (PR #137)
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-09-15 (PR #137)

## 2026-09-15 — fleet-spans-two-owners — edit
- Motivation: room for the closing-keyword rule (_agent-guidance#132), same size budget as the two-github-connectors entry.
- Change: Folds the "Enumerate owners; never hardcode one" bullet into the intro sentence that already names `SYNC_OWNERS` (PR #137)
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-09-15 (PR #137)

## 2026-09-15 — dependency-updates — edit
- Motivation: the section prescribed `semver-major-days: 30` for every ecosystem with no exception; GitHub rejects that key on `github-actions` as a schema error, and four repos ran zero Dependabot updates from 2026-08-10 until found (#133).
- Change: restricts `semver-major-days` to ecosystems that support SemVer cooldown and states it is never valid on `github-actions` (PR #136)
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-09-15 (PR #136)

## 2026-09-15 — git-practices — edit
- Motivation: cms-platform#434's body put a closing keyword before the full URL of _agent-guidance#136, a PR in another repo, and merging #434 left that PR closed unmerged; the rule from PR #137 named only issue numbers (_agent-guidance#132).
- Change: The closing-keyword bullet now covers full issue/PR URLs in any repo, says a PR is closed too, and no longer implies backticks protect anything (PR #142)
- Eval: scratch tests 2026-09-15, n=6, one per case: a keyword before a full URL closed its target 4/4 where no backtick touched the URL (same-repo issue and cross-repo PR from a PR body; cross-repo PR from a commit message, plain and in backticks with a trailing space) and 0/2 where one did (PR-body code span; commit-message backticks abutting the URL) — https://github.com/Adam-S-Daniel/_agent-guidance/issues/132
- Outcome: pending — opened 2026-09-15 (PR #142)

## 2026-09-15 — git-practices — edit
- Motivation: cms-platform#283 closed unfixed through merge commit `78617e1`, whose hand-written message quoted the closing keyword in a code span (_agent-guidance#132).
- Change: Adds the closing-keyword rule and tightens the squash bullet so the full build stays under its 28,672-byte ceiling (PR #137)
- Eval: scratch-claude-001 tests, n=6, one per case: a code span in a commit message closed its issue 3/3 (branch commit, merge-time `--body`, `PR_BODY` merge commit); a PR body closed 1/1 plain and 1/1 in double quotes, 0/1 in a code span — https://github.com/Adam-S-Daniel/_agent-guidance/issues/132#issuecomment-5687434470
- Outcome: pending — opened 2026-09-15 (PR #137)

## 2026-09-14 — finding-your-unknowns — edit
- Motivation: a memory note written this session held facts that lived only on a PR branch; nothing checked the "never the only copy" rule.
- Change: States the memory-home contract (metadata.home) and the Stop gate that enforces it (PR #128)
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-09-14 (PR #128)

## 2026-09-14 — working-in-these-repos — edit
- Motivation: Codex 0.154 truncates project instructions at 32,768 bytes (`project_doc_max_bytes`) silently; base.md alone was 55,954 bytes.
- Change: Condensed from 1366 to 862 bytes (section) so the full-mode AGENTS.md and the ~/.codex/AGENTS.md copy fit Codex's project-doc budget (PR #128)
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-09-14 (PR #128)

## 2026-09-14 — anything-you-name-gets-its-link — edit
- Motivation: Codex 0.154 truncates project instructions at 32,768 bytes (`project_doc_max_bytes`) silently; base.md alone was 55,954 bytes.
- Change: Condensed from 2681 to 1056 bytes (section) so the full-mode AGENTS.md and the ~/.codex/AGENTS.md copy fit Codex's project-doc budget (PR #128)
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-09-14 (PR #128)

## 2026-09-14 — finding-your-unknowns — edit
- Motivation: Codex 0.154 truncates project instructions at 32,768 bytes (`project_doc_max_bytes`) silently; base.md alone was 55,954 bytes.
- Change: Condensed from 1520 to 729 bytes (section) so the full-mode AGENTS.md and the ~/.codex/AGENTS.md copy fit Codex's project-doc budget (PR #128)
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-09-14 (PR #128)

## 2026-09-14 — workstation-layout — edit
- Motivation: Codex 0.154 truncates project instructions at 32,768 bytes (`project_doc_max_bytes`) silently; base.md alone was 55,954 bytes.
- Change: Condensed from 653 to 462 bytes (section) so the full-mode AGENTS.md and the ~/.codex/AGENTS.md copy fit Codex's project-doc budget (PR #128)
- Eval: exempt (skipped row)
- Outcome: pending — opened 2026-09-14 (PR #128)

## 2026-09-14 — sessions-get-cut-off — edit
- Motivation: Codex 0.154 truncates project instructions at 32,768 bytes (`project_doc_max_bytes`) silently; base.md alone was 55,954 bytes.
- Change: Condensed from 1152 to 536 bytes (section) so the full-mode AGENTS.md and the ~/.codex/AGENTS.md copy fit Codex's project-doc budget (PR #128)
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-09-14 (PR #128)

## 2026-09-14 — security — edit
- Motivation: Codex 0.154 truncates project instructions at 32,768 bytes (`project_doc_max_bytes`) silently; base.md alone was 55,954 bytes.
- Change: Condensed from 493 to 372 bytes (section) so the full-mode AGENTS.md and the ~/.codex/AGENTS.md copy fit Codex's project-doc budget (PR #128)
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-09-14 (PR #128)

## 2026-09-14 — data-exposure-in-ci — edit
- Motivation: Codex 0.154 truncates project instructions at 32,768 bytes (`project_doc_max_bytes`) silently; base.md alone was 55,954 bytes.
- Change: Condensed from 2247 to 1331 bytes (section) so the full-mode AGENTS.md and the ~/.codex/AGENTS.md copy fit Codex's project-doc budget (PR #128)
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-09-14 (PR #128)

## 2026-09-14 — network-allowlists — edit
- Motivation: Codex 0.154 truncates project instructions at 32,768 bytes (`project_doc_max_bytes`) silently; base.md alone was 55,954 bytes.
- Change: Condensed from 1223 to 688 bytes (section) so the full-mode AGENTS.md and the ~/.codex/AGENTS.md copy fit Codex's project-doc budget (PR #128)
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-09-14 (PR #128)

## 2026-09-14 — automation-vs-branch-protection — edit
- Motivation: Codex 0.154 truncates project instructions at 32,768 bytes (`project_doc_max_bytes`) silently; base.md alone was 55,954 bytes.
- Change: Condensed from 2483 to 1242 bytes (section) so the full-mode AGENTS.md and the ~/.codex/AGENTS.md copy fit Codex's project-doc budget (PR #128)
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-09-14 (PR #128)

## 2026-09-14 — two-github-connectors — edit
- Motivation: Codex 0.154 truncates project instructions at 32,768 bytes (`project_doc_max_bytes`) silently; base.md alone was 55,954 bytes.
- Change: Condensed from 4055 to 1492 bytes (section) so the full-mode AGENTS.md and the ~/.codex/AGENTS.md copy fit Codex's project-doc budget (PR #128)
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-09-14 (PR #128)

## 2026-09-14 — github-404-means-not-authorized — edit
- Motivation: Codex 0.154 truncates project instructions at 32,768 bytes (`project_doc_max_bytes`) silently; base.md alone was 55,954 bytes.
- Change: Condensed from 1787 to 938 bytes (section) so the full-mode AGENTS.md and the ~/.codex/AGENTS.md copy fit Codex's project-doc budget (PR #128)
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-09-14 (PR #128)

## 2026-09-14 — fleet-spans-two-owners — edit
- Motivation: Codex 0.154 truncates project instructions at 32,768 bytes (`project_doc_max_bytes`) silently; base.md alone was 55,954 bytes.
- Change: Condensed from 2987 to 1169 bytes (section) so the full-mode AGENTS.md and the ~/.codex/AGENTS.md copy fit Codex's project-doc budget (PR #128)
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-09-14 (PR #128)

## 2026-09-14 — watch-finished-is-not-ci-passed — edit
- Motivation: Codex 0.154 truncates project instructions at 32,768 bytes (`project_doc_max_bytes`) silently; base.md alone was 55,954 bytes.
- Change: Condensed from 3988 to 1509 bytes (section) so the full-mode AGENTS.md and the ~/.codex/AGENTS.md copy fit Codex's project-doc budget (PR #128)
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-09-14 (PR #128)

## 2026-09-14 — git-push-does-not-mean-commit-exists — edit
- Motivation: Codex 0.154 truncates project instructions at 32,768 bytes (`project_doc_max_bytes`) silently; base.md alone was 55,954 bytes.
- Change: Condensed from 3026 to 1182 bytes (section) so the full-mode AGENTS.md and the ~/.codex/AGENTS.md copy fit Codex's project-doc budget (PR #128)
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-09-14 (PR #128)

## 2026-09-14 — dependency-updates — edit
- Motivation: Codex 0.154 truncates project instructions at 32,768 bytes (`project_doc_max_bytes`) silently; base.md alone was 55,954 bytes.
- Change: Condensed from 1086 to 531 bytes (section) so the full-mode AGENTS.md and the ~/.codex/AGENTS.md copy fit Codex's project-doc budget (PR #128)
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-09-14 (PR #128)

## 2026-09-14 — name-becomes-scanner-data — edit
- Motivation: Codex 0.154 truncates project instructions at 32,768 bytes (`project_doc_max_bytes`) silently; base.md alone was 55,954 bytes.
- Change: Condensed from 3292 to 1215 bytes (section) so the full-mode AGENTS.md and the ~/.codex/AGENTS.md copy fit Codex's project-doc budget (PR #128)
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-09-14 (PR #128)

## 2026-09-14 — pinning-github-actions — edit
- Motivation: Codex 0.154 truncates project instructions at 32,768 bytes (`project_doc_max_bytes`) silently; base.md alone was 55,954 bytes.
- Change: Condensed from 3963 to 1513 bytes (section) so the full-mode AGENTS.md and the ~/.codex/AGENTS.md copy fit Codex's project-doc budget (PR #128)
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-09-14 (PR #128)

## 2026-09-14 — subagent-delegation — edit
- Motivation: Codex 0.154 truncates project instructions at 32,768 bytes (`project_doc_max_bytes`) silently; base.md alone was 55,954 bytes.
- Change: Condensed from 7761 to 2714 bytes (section) so the full-mode AGENTS.md and the ~/.codex/AGENTS.md copy fit Codex's project-doc budget (PR #128)
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-09-14 (PR #128)

## 2026-09-14 — skills-ecosystem — edit
- Motivation: Codex 0.154 truncates project instructions at 32,768 bytes (`project_doc_max_bytes`) silently; base.md alone was 55,954 bytes.
- Change: Condensed from 2612 to 1274 bytes (section) so the full-mode AGENTS.md and the ~/.codex/AGENTS.md copy fit Codex's project-doc budget (PR #128)
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-09-14 (PR #128)

## 2026-09-14 — two-setup-gaps — edit
- Motivation: Codex 0.154 truncates project instructions at 32,768 bytes (`project_doc_max_bytes`) silently; base.md alone was 55,954 bytes.
- Change: Condensed from 5615 to 2256 bytes (section) so the full-mode AGENTS.md and the ~/.codex/AGENTS.md copy fit Codex's project-doc budget (PR #128)
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-09-14 (PR #128)

## 2026-09-14 — git-practices — edit
- Motivation: Codex 0.154 truncates project instructions at 32,768 bytes (`project_doc_max_bytes`) silently; base.md alone was 55,954 bytes.
- Change: Condensed from 1393 to 714 bytes (section) so the full-mode AGENTS.md and the ~/.codex/AGENTS.md copy fit Codex's project-doc budget (PR #128)
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-09-14 (PR #128)

## 2026-09-24 — git-practices — edit
- Motivation: agentskills#179 said "For #176", so merging it left #176 open for a manual close.
- Change: The closing-keyword bullet now says `Closes #N`, not `For #N`, when closing is meant; net −2 bytes (dropped the `--body`/`PR_BODY` aside) because the full build sat at its 28672-byte budget.
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-09-24

## 2026-09-24 — subagent-delegation — edit
- Motivation: a delegated `_agent-guidance#163` check ran `bash test/run-tests.sh; echo "Exit code: $?"`, printed `Exit code: 1` and `1409 passed, 2 failed`, and reported "exit code 0" — the tool's code for the trailing `echo`. The parent caught it by re-running.
- Change: The verifier bullet now says to run the verifier LAST in the delegated command and to re-run a self-contradicting report; the section was trimmed elsewhere to fit, net +2 bytes (the full build was at its 28672-byte budget).
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-09-24

## 2026-09-28 — automation-vs-branch-protection — edit
- Motivation: repo-settings#51 — skills-evals' roster PR (opened and auto-merged with GITHUB_TOKEN behind the required `test` check) became the declared exception to "PR + auto-merge is not a sanctioned bot-write path"; the rule said the opposite with no exception.
- Change: the auto-merge bullet names the exception and cites repo-settings ADR 0003 (PR #191); three phrases trimmed to fit, net +1 byte, full build 28668 of 28672.
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-09-28

## 2026-09-28 — skills-ecosystem — edit
- Motivation: adam-agentskills ADR 0014 retires the claude.ai account-store upload path and the global sync-skills pre-push hook; the section still described the hook as live and implied the account store carries the fleet's skills.
- Change: the every-repo push-failure bullet now names a missing `sync-skills` hook script and `setup.sh --owner-machine` (which unregisters it); the terminal bullet says terminals still load Anthropic's own account skills; net small byte change.
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-09-28

## 2026-10-02 — automation-vs-branch-protection — edit
- Motivation: the vendor changelog routine now accumulates on a branch that outlives its PRs, and nothing in such a branch's name told a person, an agent or delete-on-merge to leave it alone (repo-settings ADR 0007).
- Change: one bullet naming `persistent/<purpose>` for branches that outlive their PRs, guarded by a per-repo deletion-only `extra_rulesets` entry in `fleet.yml`, never deleted and skipped by stale-branch cleanups; +278 bytes.
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-10-02

## 2026-10-02 — automation-vs-branch-protection — edit
- Motivation: skills-evals' results branch was renamed `eval-results` → `persistent/eval-results` (repo-settings ADR 0007), so the section's example named a branch about to be deleted.
- Change: the results-branch example now names `persistent/eval-results`; +11 bytes.
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-10-02

## 2026-10-02 — working-in-these-repos — edit
- Motivation: Fold the Claude-only user-level rules (~/.claude/AGENTS.md) into the fleet block so Codex receives them too; the block had 520 bytes of headroom under 24 KiB, so every section was condensed.
- Change: one bullet routing writing under Adam's name to the `adam-writing-style` skill; test and tests-for-interface bullets tightened; +75 bytes.
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-10-02

## 2026-10-02 — git-practices — edit
- Motivation: Fold the Claude-only user-level rules (~/.claude/AGENTS.md) into the fleet block so Codex receives them too; the block had 520 bytes of headroom under 24 KiB, so every section was condensed.
- Change: new bullet: before a PR, `git log origin/<base>..HEAD` lists only this task's commits (stale worktree WIP trap); +295 bytes.
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-10-02

## 2026-10-02 — automation-vs-branch-protection — edit
- Motivation: Fold the Claude-only user-level rules (~/.claude/AGENTS.md) into the fleet block so Codex receives them too; the block had 520 bytes of headroom under 24 KiB, so every section was condensed.
- Change: two bullets: every PR CI job is a required check with its ruleset change in the same PR; workflows filter on salient paths, required checks use always-run + early-skip; +667 bytes.
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-10-02

## 2026-10-02 — anything-you-name-gets-its-link — edit
- Motivation: Fold the Claude-only user-level rules (~/.claude/AGENTS.md) into the fleet block so Codex receives them too; the block had 520 bytes of headroom under 24 KiB, so every section was condensed.
- Change: wording condensed, no rule change; -65 bytes.
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-10-02

## 2026-10-02 — finding-your-unknowns — edit
- Motivation: Fold the Claude-only user-level rules (~/.claude/AGENTS.md) into the fleet block so Codex receives them too; the block had 520 bytes of headroom under 24 KiB, so every section was condensed.
- Change: wording condensed, no rule change; -14 bytes.
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-10-02

## 2026-10-02 — workstation-layout — edit
- Motivation: Fold the Claude-only user-level rules (~/.claude/AGENTS.md) into the fleet block so Codex receives them too; the block had 520 bytes of headroom under 24 KiB, so every section was condensed.
- Change: clone-location list collapsed to one sentence, no rule change; -117 bytes.
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-10-02

## 2026-10-02 — security — edit
- Motivation: Fold the Claude-only user-level rules (~/.claude/AGENTS.md) into the fleet block so Codex receives them too; the block had 520 bytes of headroom under 24 KiB, so every section was condensed.
- Change: wording condensed, no rule change; -4 bytes.
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-10-02

## 2026-10-02 — data-exposure-in-ci — edit
- Motivation: Fold the Claude-only user-level rules (~/.claude/AGENTS.md) into the fleet block so Codex receives them too; the block had 520 bytes of headroom under 24 KiB, so every section was condensed.
- Change: wording condensed, no rule change; -42 bytes.
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-10-02

## 2026-10-02 — network-allowlists — edit
- Motivation: Fold the Claude-only user-level rules (~/.claude/AGENTS.md) into the fleet block so Codex receives them too; the block had 520 bytes of headroom under 24 KiB, so every section was condensed.
- Change: wording condensed, no rule change; -26 bytes.
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-10-02

## 2026-10-02 — two-github-connectors — edit
- Motivation: Fold the Claude-only user-level rules (~/.claude/AGENTS.md) into the fleet block so Codex receives them too; the block had 520 bytes of headroom under 24 KiB, so every section was condensed.
- Change: wording condensed, no rule change; -11 bytes.
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-10-02

## 2026-10-02 — github-404-means-not-authorized — edit
- Motivation: Fold the Claude-only user-level rules (~/.claude/AGENTS.md) into the fleet block so Codex receives them too; the block had 520 bytes of headroom under 24 KiB, so every section was condensed.
- Change: wording condensed, no rule change; -20 bytes.
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-10-02

## 2026-10-02 — fleet-spans-two-owners — edit
- Motivation: Fold the Claude-only user-level rules (~/.claude/AGENTS.md) into the fleet block so Codex receives them too; the block had 520 bytes of headroom under 24 KiB, so every section was condensed.
- Change: two bullets merged and wording condensed, no rule change; -55 bytes.
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-10-02

## 2026-10-02 — watch-finished-is-not-ci-passed — edit
- Motivation: Fold the Claude-only user-level rules (~/.claude/AGENTS.md) into the fleet block so Codex receives them too; the block had 520 bytes of headroom under 24 KiB, so every section was condensed.
- Change: wording condensed, no rule change; -53 bytes.
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-10-02

## 2026-10-02 — git-push-does-not-mean-commit-exists — edit
- Motivation: Fold the Claude-only user-level rules (~/.claude/AGENTS.md) into the fleet block so Codex receives them too; the block had 520 bytes of headroom under 24 KiB, so every section was condensed.
- Change: wording condensed, no rule change; -39 bytes.
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-10-02

## 2026-10-02 — dependency-updates — edit
- Motivation: Fold the Claude-only user-level rules (~/.claude/AGENTS.md) into the fleet block so Codex receives them too; the block had 520 bytes of headroom under 24 KiB, so every section was condensed.
- Change: wording condensed, no rule change; -3 bytes.
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-10-02

## 2026-10-02 — name-becomes-scanner-data — edit
- Motivation: Fold the Claude-only user-level rules (~/.claude/AGENTS.md) into the fleet block so Codex receives them too; the block had 520 bytes of headroom under 24 KiB, so every section was condensed.
- Change: wording condensed, no rule change; -52 bytes.
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-10-02

## 2026-10-02 — subagent-delegation — edit
- Motivation: Fold the Claude-only user-level rules (~/.claude/AGENTS.md) into the fleet block so Codex receives them too; the block had 520 bytes of headroom under 24 KiB, so every section was condensed.
- Change: wording condensed, no rule change; -76 bytes.
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-10-02

## 2026-10-02 — skills-ecosystem — edit
- Motivation: Fold the Claude-only user-level rules (~/.claude/AGENTS.md) into the fleet block so Codex receives them too; the block had 520 bytes of headroom under 24 KiB, so every section was condensed.
- Change: wording condensed, no rule change; -28 bytes.
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-10-02

## 2026-10-02 — two-setup-gaps — edit
- Motivation: Fold the Claude-only user-level rules (~/.claude/AGENTS.md) into the fleet block so Codex receives them too; the block had 520 bytes of headroom under 24 KiB, so every section was condensed.
- Change: wording condensed, no rule change; -71 bytes.
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-10-02

## 2026-10-02 — pinning-github-actions — edit
- Motivation: Fold the Claude-only user-level rules (~/.claude/AGENTS.md) into the fleet block so Codex receives them too; the block had 520 bytes of headroom under 24 KiB, so every section was condensed.
- Change: one punctuation tweak, no rule change; 0 bytes net.
- Eval: none — no fixture yet
- Outcome: pending — opened 2026-10-02
