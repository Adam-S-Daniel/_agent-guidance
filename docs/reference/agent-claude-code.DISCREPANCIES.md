# Discrepancies — Claude Code behavior vs. its release log

Cases where observed Claude Code behavior contradicts, or goes beyond, what its
[release log](https://github.com/anthropics/claude-code/releases) says. Sidecar to
[`agent-claude-code.CHANGELOG.md`](agent-claude-code.CHANGELOG.md). Twin file, same
structure: [`agent-codex.DISCREPANCIES.md`](agent-codex.DISCREPANCIES.md).

## How to add an entry

Add one entry per discrepancy at the top of **Entries**, in a PR to this repo,
and link it from the issue or PR where you found it. Consult vendor docs only
to resolve an ambiguity, and quote what you relied on. When the vendor fixes it,
update **Status**; don't delete the entry. Keep evidence public-safe: no tokens,
emails, or personal paths.

In the same PR, follow [`agent-discrepancy-process.md`](agent-discrepancy-process.md):
search the vendor's tracker, decide whether to propose a vendor issue, and draft
it. Merging the PR alerts the repo owner.

```markdown
### YYYY-MM-DD — <one-line summary>

- **Kind:** contradicts changelog | undocumented change | changelog ambiguous | docs disagree with changelog
- **Status:** open | worked around | reported upstream | fixed in <version>
- **Observed on:** `claude --version` output; surface (local CLI, cloud session, CI, SDK); OS
- **Changelog says:** > exact quote — [v2.1.N](https://github.com/anthropics/claude-code/releases/tag/v2.1.N), published YYYY-MM-DDTHH:MMZ, or "nothing" plus the version range where the behavior appeared
- **Docs say:** > exact quote — [page](URL), read YYYY-MM-DD (only if consulted)
- **Observed:** what happened, with the minimal repro commands and the output that shows it
- **Evidence:** link to the commit, test, CI run, or transcript that demonstrates it
- **Found in / action taken:** issue or PR link; what the repo did (workaround, pin, test, upstream report)
- **Vendor issues:** [#N](link) (open | closed, fixed in <version>), or `none found — searched YYYY-MM-DD: "<query>"; "<query>"`
- **Vendor proposal:** `draft: [<file>](vendor-issue-drafts/claude-code/<file>.md)` | `covered by an existing issue` | `not proposed — <reason>` | `submitted: <link>`
```

## Entries

### 2026-12-15 — A plugin enabled in user settings but not yet on the computer still doesn't load in the session that installs it

- **Kind:** changelog ambiguous
- **Status:** reported upstream
- **Observed on:** `2.1.347 (Claude Code)` and `2.1.348 (Claude Code)`, compared with `2.1.346 (Claude Code)`; headless `claude -p` (plain and two-turn `--input-format stream-json`) with a fresh `HOME`, inside a Claude Code cloud container; Linux. Also one real cloud session on 2.1.347, started with `claude --cloud` on a scratch repo.
- **Changelog says:** > Fixed plugins in your own `enabledPlugins` settings not loading when they weren't on your computer yet (anthropics/claude-code#76759), and claude.ai plugins never loading in short `claude -p` runs — [v2.1.347](https://github.com/anthropics/claude-code/releases/tag/v2.1.347), published 2026-12-14T19:55Z
- **Docs say:** > After the session starts, Claude Code checks the declared marketplaces in the background: A marketplace that settings declare but `known_marketplaces.json` lacks: Claude Code clones it, then reloads plugins and downloads enabled plugins that aren't cached yet — [Plugin loading](https://code.claude.com/docs/en/plugins/loading#plugins-and-marketplaces-that-arent-on-disk-at-session-start), read 2026-12-15
- **Observed:** The bullet reads as if such a plugin now loads in the session that finds it missing. It installs there but does not load until the next start. Setup: a fresh `HOME` whose `~/.claude/settings.json` declares a public GitHub marketplace in `extraKnownMarketplaces` and one of its plugins in `enabledPlugins`; an empty git repo as the working directory; the prompt asks the model to list skill names containing one of the plugin's skill names.
  - First start, `claude -p`: `installed_plugins.json` lists the plugin afterwards in 7 of 9 runs across the three versions, but the skill is in the listing in 0 of 9.
  - First start, two turns 40 seconds apart in one stream-json session: `installedAt` shows the plugin installed before the second turn, and neither turn lists the skill (0 of 2 turns, on 2.1.346, 2.1.347 and 2.1.348 each).
  - Second start on the same `HOME`, `claude -p`: 2.1.347 and 2.1.348 list the skill, namespaced `<plugin>:<skill>`, in 9 of 9 runs; 2.1.346 in 0 of 5. So the fix changed the later start, not the first.
  - The same keys in the repo's committed `.claude/settings.json` instead of user settings: nothing installs on any version (0 of 9, `claude -p`), and a real cloud session on 2.1.347 had an empty `installed_plugins.json`, no `known_marketplaces.json` and no skill. That matches the open vendor issues below, not this changelog bullet, which names only "your own" settings.
  - Control: the same skill copied as a plain folder into `~/.claude/skills/` is listed on the first start (1 of 1).
  - Rechecked on `2.1.358 (Claude Code)`, 2026-12-25, local WSL2, two-turn stream-json with no credentials, reading the `skills` and `plugins` lists in each turn's `system`/`init` event: installed before the second turn, listed in neither (0 of 3 runs); listed on the next start (3 of 3).
  On a laptop the plugin works from the next session on. In a cloud session, whose container is new every time, it never loads.
- **Evidence:** the probe and counts are in the comment that closes [adam-agentskills#251](https://github.com/Adam-S-Daniel/adam-agentskills/issues/251).
- **Found in / action taken:** [adam-agentskills#251](https://github.com/Adam-S-Daniel/adam-agentskills/issues/251). No workaround change: adam-agentskills keeps its `skills-bootstrap` `SessionStart` hook, which copies skill folders before the first turn, and its README records the re-check.
- **Vendor issues:** [#114707](https://github.com/anthropics/claude-code/issues/114707) (open; the same first-session miss for plugins from server-managed settings in cloud sessions), [#78119](https://github.com/anthropics/claude-code/issues/78119) and [#88214](https://github.com/anthropics/claude-code/issues/88214) (open; repo-committed keys never processed in cloud sessions), [#105549](https://github.com/anthropics/claude-code/issues/105549) (open; project `enabledPlugins` doesn't install headless), [#76759](https://github.com/anthropics/claude-code/issues/76759) (closed; the issue the bullet cites). Searched 2026-12-15: "enabledPlugins cloud"; "enabledPlugins not installed"; "extraKnownMarketplaces web session"; "plugin not loaded first session enabledPlugins".
- **Vendor proposal:** `submitted: https://github.com/anthropics/claude-code/issues/114707#issuecomment-8077010354` (a comment adding the user-settings case to an existing issue; draft: [2026-12-15-user-settings-plugin-loads-next-start.md](vendor-issue-drafts/claude-code/2026-12-15-user-settings-plugin-loads-next-start.md))

### 2026-12-08 — `remoteControlAtStartup: true` in user settings still turns Remote Control on at startup, with no prompt

- **Kind:** changelog ambiguous
- **Status:** open
- **Observed on:** `2.1.339 (Claude Code)`; interactive local CLI in tmux, and `claude rc`; WSL2 (Linux)
- **Changelog says:** > Changed Remote Control to ask in the terminal before it turns on by default; admins can still turn it on with `remoteControlAtStartup` in MDM or `managed-settings.json` — [v2.1.339](https://github.com/anthropics/claude-code/releases/tag/v2.1.339), published 2026-12-07T21:23Z
- **Docs say:** > To turn auto-connect on from a settings file instead, set `remoteControlAtStartup` to `true` in your user `~/.claude/settings.json` or in managed settings. — [Remote Control](https://code.claude.com/docs/en/remote-control), "Enable Remote Control for all sessions", read 2026-12-08
- **Observed:** The bullet names only admin sources for `remoteControlAtStartup`, which reads as if a user-level `true` stopped working. It did not. With `remoteControlAtStartup: true` only in the user's `~/.claude/settings.json` (no managed settings, not in `~/.claude.json`), in a fresh scratch directory after the trust prompt:
  - `claude`: no prompt; the header shows `· /rc` and the `/remote-control` command reads "Disconnect Remote Control" (connected).
  - `claude --remote-control <name>`: no prompt; prints `/remote-control is active · Continue here, on your phone, or at https://claude.ai/code/session_…`.
  - `claude --settings '{"remoteControlAtStartup":false}'`: no prompt, Remote Control off (no `/rc` in the header).
  - `claude --settings '{"remoteControlAtStartup":false}' --remote-control <name>`: no prompt; active.
  - `claude rc --spawn same-dir`: no prompt; `Connected`.
  Not measured: the key absent from every settings file, which is where the docs' one-time confirmation (`Enable Remote Control? (y/n)` for `claude remote-control`) would show. This account may already have accepted it, so the absence of a prompt above may come from that, not from the setting.
- **Evidence:** the run recorded in [adam-agentskills#210](https://github.com/Adam-S-Daniel/adam-agentskills/issues/210).
- **Found in / action taken:** [adam-agentskills#210](https://github.com/Adam-S-Daniel/adam-agentskills/issues/210). No change: the `launch-top-level-claude-session` skill's "Remote control" section (user-level `true` engages it; otherwise pass `-RemoteControlName`) is still correct, and wsl-automation's keeper (`claude rc --spawn same-dir`) is unaffected.
- **Vendor issues:** none found — searched 2026-12-08: "remoteControlAtStartup"; "Remote Control ask before"
- **Vendor proposal:** `not proposed — works as the docs describe; only the changelog bullet is ambiguous`

### 2026-11-08 — A repo's own skills never load after `cd` into it from a multi-repo parent folder

- **Kind:** contradicts changelog
- **Status:** reported upstream
- **Observed on:** `2.1.319 (Claude Code)`; headless `claude -p` inside a cloud session; Linux. Still present on `2.1.325 (Claude Code)`, headless `claude -p` on a local WSL2 workstation, 2026-11-14 (see the last bullet under **Observed**).
- **Changelog says:** > Fixed per-directory and `paths:` skills not being found after a Bash `cd` deeper into a git repository — [v2.1.312](https://github.com/anthropics/claude-code/releases/tag/v2.1.312), published 2026-10-27T20:24Z
- **Observed:** Layout: a parent folder that is not a git repo, holding `sub/`, its own git repo with `sub/.claude/skills/probe-sub/SKILL.md` (the layout of a multi-repo cloud session). Started in the parent with `claude -p --setting-sources project,local --allowedTools "Bash(cd sub)" Read`:
  - Read `sub/file.txt` with no `cd`: the `system`/`commands_changed` event names `probe-sub` (2 of 2 runs).
  - Bash `cd sub`, then Read `file.txt` there: `probe-sub` never appears in any event (3 of 3 runs). Bash `cd sub` alone: never (2 of 2).
  - Same steps when the parent is the git repo and `sub/` is a plain folder: `cd sub` then Read names `probe-sub` (2 of 2).
  - With `"sandbox":{"enabled":true}`, Read `sub/file.txt` never names it (3 of 3), which matches the 2.1.319 entry on nested skill loading.
  - Re-run on 2.1.325, 2026-11-14, same probe (`--model haiku`, stream-json events checked, not the answer), for [#501](https://github.com/Adam-S-Daniel/_agent-guidance/issues/501): multi-repo layout, Read `sub/file.txt` names `probe-sub` (2 of 2); multi-repo layout, `cd sub` then Read `file.txt` never names it (0 of 3, with the `Bash` `cd sub` and `Read` tool calls confirmed in a fourth run); parent-is-repo layout, `cd sub` then Read names it (2 of 2). The 2.1.321 fix for skills missing "after their folder was removed and came back mid-session" does not cover this case.
- **Evidence:** the probe scripts and counts are in the comment that closed [#358](https://github.com/Adam-S-Daniel/_agent-guidance/issues/358).
- **Found in / action taken:** [#358](https://github.com/Adam-S-Daniel/_agent-guidance/issues/358) and [#459](https://github.com/Adam-S-Daniel/_agent-guidance/issues/459). Workaround: in a multi-repo session, Read a file in the repo before `cd`-ing into it. Repos with their own `.claude/skills`: `adamdaniel.ai` (`embeddable-tool-pages`), `acsi-kit` (`adopt`, `adopt-evals`).
- **Vendor issues:** [#108499](https://github.com/anthropics/claude-code/issues/108499) (this case, filed 2026-11-09; still open 2026-11-14). Related, not the same case: [#93403](https://github.com/anthropics/claude-code/issues/93403) (open; nested skills trigger only on Read/Edit/Write, not Bash). Searched 2026-11-08: "nested skills cd"; "skills not found after cd"; ".claude/skills subdirectory git repository cwd".
- **Vendor proposal:** `submitted: https://github.com/anthropics/claude-code/issues/108499` (draft: [2026-11-08-skills-after-cd-into-nested-repo.md](vendor-issue-drafts/claude-code/2026-11-08-skills-after-cd-into-nested-repo.md))
