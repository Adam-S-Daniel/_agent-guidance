# Changelog — Claude Code releases that may affect the fleet

Tracks [Claude Code's release log](https://github.com/anthropics/claude-code/releases)
against the repos named in each entry. Twin file, same structure:
[`agent-codex.CHANGELOG.md`](agent-codex.CHANGELOG.md).

## How to add an entry

Add each new entry at the top of **Entries**, in the same structure as the one
below it:

1. Heading `### YYYY-MM-DD — <first version> through <last version>`, starting
   at the first release after the previous entry's last version.
2. **Checked** (UTC time you read the release log), **Latest version in the
   change log** (with its publish time), **Window**, **Source text**, **Repos
   considered**.
3. One `####` group per change, or set of related changes, that may affect a
   repo: a list item per change linking its release page and giving the
   release's GitHub publish time (UTC, `YYYY-MM-DDTHH:MMZ`), with the exact
   quote beneath it as a `>` line; then **Issues** you opened, written to
   [`agent-changelog-issues.md`](agent-changelog-issues.md).

The full procedure, including the traps the first entry hit, is
[`agent-changelog-routine.md`](agent-changelog-routine.md).

Behavior found to contradict an entry goes in
[`agent-claude-code.DISCREPANCIES.md`](agent-claude-code.DISCREPANCIES.md). Before
writing a new entry, re-check that file's open discrepancies against the new
window ([process](agent-discrepancy-process.md), last section).

## Entries

### 2026-12-25 — 2.1.358 through 2.1.358

- **Checked:** 2026-12-25T02:05Z, [release log](https://github.com/anthropics/claude-code/releases)
- **Latest version in the change log:** [v2.1.358](https://github.com/anthropics/claude-code/releases/tag/v2.1.358), published 2026-12-24T03:55Z
- **Window:** v2.1.358 (published 2026-12-24T03:55Z), the first stable release after v2.1.357: 1 release, 1 bullet (none indexed). The publish time is the `datetime` attribute on the tag page, in UTC.
- **Source text:** the matching `CHANGELOG.md` section in `anthropics/claude-code` (shallow clone) and the tag page, which match; tag `v2.1.358` listed by `git ls-remote --tags`.
- **Repos considered:** all 19 in `repos.yml` `cron_coverage.fleet`, each read at its remote default-branch head (reached: `_agent-guidance` 604d64e, `acsi-kit` 2d35b78, `adam-agentskills` 9768e52, `adam-agentskills-private` 73ac0f6, `adamdaniel.ai` b9869d1, `ai-usage-dashboard` 08dd0d5, `aws-estate` 720b091, `claude-memory-map` fd90806, `claude-plan-usage-estimator` adfba0c, `claude-platform` 731bb3f, `cms-platform` 3530b88, `fastmail-actions` 2eeb33d, `jodidaniel.com` 5bab830 (owner `jodidaniel`), `repo-settings` fcc2353, `rss-inator` 6c3a391, `security-alerts` 3112a47, `skills-evals` b98771f, `verify-actions-lock` b2bb6bc, `wsl-automation` 57ed49a).

No group. The release's only bullet ([v2.1.358](https://github.com/anthropics/claude-code/releases/tag/v2.1.358)) reads:

> Windows: Improved auto mode to check an `rm` in Git Bash whose target isn't written out, such as `cd out && rm -rf *`, instead of asking or refusing

It changes how auto mode treats one `rm` form on Windows. A search of the 19 heads for claims about auto mode with Git Bash or `rm` found none for it to change. It is not a prompt-audit sweep bullet, and the open discrepancies are unchanged.

### 2026-12-24 — 2.1.357 through 2.1.357

- **Checked:** 2026-12-24T02:10Z, [release log](https://github.com/anthropics/claude-code/releases)
- **Latest version in the change log:** [v2.1.357](https://github.com/anthropics/claude-code/releases/tag/v2.1.357), published 2026-12-23T03:05Z
- **Window:** v2.1.357 (published 2026-12-23T03:05Z), the first stable release after v2.1.356: 1 release, 1 bullet (none indexed). The publish time is the `datetime` attribute on the tag page, in UTC.
- **Source text:** the matching `CHANGELOG.md` section in `anthropics/claude-code` (shallow clone) and the tag page, which match; tag `v2.1.357` listed by `git ls-remote --tags`.
- **Repos considered:** all 19 in `repos.yml` `cron_coverage.fleet`, each read at its remote default-branch head (reached: `_agent-guidance` 7917d51, `acsi-kit` 06c4fe2, `adam-agentskills` 4dc9c62, `adam-agentskills-private` c2b1f94, `adamdaniel.ai` a193a3b, `ai-usage-dashboard` 582a54a, `aws-estate` 4d552f1, `claude-memory-map` f6efa79, `claude-plan-usage-estimator` 26ca83d, `claude-platform` 86f1db4, `cms-platform` 3530b88, `fastmail-actions` a1f0264, `jodidaniel.com` 3107041 (owner `jodidaniel`), `repo-settings` 29ef6dd, `rss-inator` 980aa63, `security-alerts` 277103e, `skills-evals` ebe575b, `verify-actions-lock` 8a7c4a3, `wsl-automation` 208a679).

No group. The release's only bullet reads "Bug fixes and reliability improvements" ([v2.1.357](https://github.com/anthropics/claude-code/releases/tag/v2.1.357)), so there is nothing to triage and no prompt-audit sweep bullet. The open discrepancies are unchanged.

### 2026-12-23 — 2.1.355 through 2.1.356

- **Checked:** 2026-12-23T02:10Z, [release log](https://github.com/anthropics/claude-code/releases)
- **Latest version in the change log:** [v2.1.356](https://github.com/anthropics/claude-code/releases/tag/v2.1.356), published 2026-12-22T18:45Z
- **Window:** v2.1.355 (published 2026-12-22T05:55Z) through v2.1.356: 2 releases, 2 bullets (none indexed). The publish times are the `datetime` attributes on the tag pages, in UTC.
- **Source text:** the matching `CHANGELOG.md` sections in `anthropics/claude-code` (shallow clone) and both tag pages, which match; tags `v2.1.355` and `v2.1.356` listed by `git ls-remote --tags`.
- **Repos considered:** all 19, the same heads as the Codex entry of this date.

No group. Each release's only bullet reads "Bug fixes and reliability improvements" ([v2.1.355](https://github.com/anthropics/claude-code/releases/tag/v2.1.355), [v2.1.356](https://github.com/anthropics/claude-code/releases/tag/v2.1.356)), so there is nothing to triage and no prompt-audit sweep bullet. The open discrepancies are unchanged.

### 2026-12-22 — 2.1.354 through 2.1.354

- **Checked:** 2026-12-22T02:30Z, [release log](https://github.com/anthropics/claude-code/releases)
- **Latest version in the change log:** [v2.1.354](https://github.com/anthropics/claude-code/releases/tag/v2.1.354), published 2026-12-21T19:35Z
- **Window:** v2.1.354 (published 2026-12-21T19:35Z), the first stable release after v2.1.353: 1 release, 160 bullets (the 5 in group 1 are indexed). The publish time is the `datetime` attribute on the tag page, in UTC.
- **Source text:** the matching `CHANGELOG.md` section in `anthropics/claude-code` (shallow clone; the section is the top one; tag `v2.1.354` listed by `git ls-remote --tags`); the tag page was fetched (HTTP 200, not marked Pre-release) for its publish time.
- **Repos considered:** all 19 in `repos.yml` `cron_coverage.fleet`, each fetched at its remote default-branch head (reached: `_agent-guidance` 6dfca22, `acsi-kit` 83a4af0, `adam-agentskills` a72c86f, `adam-agentskills-private` adeea201, `adamdaniel.ai` 1b120843, `ai-usage-dashboard` 28c5d5b, `aws-estate` 638c560, `claude-memory-map` 25fec7d, `claude-plan-usage-estimator` 26ca83d, `claude-platform` 95c9ab8, `cms-platform` d78d5a10, `fastmail-actions` a1f0264, `jodidaniel.com` dd956fe (owner `jodidaniel`), `repo-settings` 29ef6dd, `rss-inator` 59dfc41, `security-alerts` 6fbfda7, `skills-evals` 9617c148f, `verify-actions-lock` 8a7c4a3, `wsl-automation` 208a679; `aws-estate` and `claude-platform` were attached with `add_repo`), and assessed with a fleet grep of the fetched heads.

#### 1. Prompt-audit sweep trigger

- [v2.1.354](https://github.com/anthropics/claude-code/releases/tag/v2.1.354), published 2026-12-21T19:35Z (bullet 2.1.354/0)
  > Added Claude Opus 5.6 (`claude-opus-5-6`), now the default Opus model on most plans and providers — 1M context, $4/$20 per Mtok
- [v2.1.354](https://github.com/anthropics/claude-code/releases/tag/v2.1.354), published 2026-12-21T19:35Z (bullet 2.1.354/1)
  > Added Claude Sonnet 5.6 (`claude-sonnet-5-6`), now the default Sonnet model on most plans and providers — 1M context, $2/$10 per Mtok
- [v2.1.354](https://github.com/anthropics/claude-code/releases/tag/v2.1.354), published 2026-12-21T19:35Z (bullet 2.1.354/2)
  > Changed Opus 5.5 and Sonnet 5.5 picks saved to your account to move to 5.6 (on Enterprise, once an admin allows it); model IDs in settings stay. To go back, use `/model claude-opus-5-5`
- [v2.1.354](https://github.com/anthropics/claude-code/releases/tag/v2.1.354), published 2026-12-21T19:35Z (bullet 2.1.354/8)
  > Changed the default Opus to one that requires data retention, unless your organization is confirmed for zero data retention with it; to stay on Opus 5.5, set `ANTHROPIC_DEFAULT_OPUS_MODEL`
- [v2.1.354](https://github.com/anthropics/claude-code/releases/tag/v2.1.354), published 2026-12-21T19:35Z (bullet 2.1.354/116)
  > Improved `/doctor prompt-audit` to check saved memories and find writing-style rules, such as "sacrifice grammar", that make Claude's writing worse

**Issues:** none filed. [_agent-guidance#742](https://github.com/Adam-S-Daniel/_agent-guidance/issues/742) is an open `Prompt-audit sweep trigger:` issue, so no second one is filed and nothing fires (step 4a, item 2); the sweep it asked for has not finished.

No other group met the name-the-surface bar. Considered and dropped: the move of the default Opus and Sonnet to 5.6 (2.1.354/0 to /2) for fleet files that name a model: the Cross-post watcher and Security alert triage routines pin `claude-sonnet-5-5` by name, `cms-platform`'s media discovery pins `claude-opus-5-5` in `scripts/media_discovery/llm.py`, and `skills-evals`' `evals/roster.yml` seats models from its own probe under ADR 0002, so none follows a changed alias; `ai-usage-dashboard`'s `Get-CallPoints` prices a model the weights table lacks from its family's newest row and counts all of it as assumed, so the 5.6 rows missing from `claude-plan-usage-estimator`'s dated table are handled in code and no earlier model launch filed an issue there; the effort start at medium on 5.6 (2.1.354/3), because `skills-evals` records `harness.effort` null as the CLI default and no fixture seats a 5.6 model yet; the `MEMORY.md` over-limit warning (the 200-line or 25 KB claims in `claude-memory-map`, `_agent-guidance` and `acsi-kit` stay true, the warning is additive); the CLAUDE.md-import symlink fix (2.1.354/95; no fleet `CLAUDE.md` or `AGENTS.md` is a symlink); `sandbox.filesystem.ask` (`skills-evals` validates `sandbox.filesystem` keys but no fleet file sets it); the `claude -p` fixes (`skills-evals` reads the `result` field and no documented behavior depends on the old exits); and the SessionStart read-only config folder fix (the `skills-bootstrap` hook is unaffected when the folder is writable). A grep of the fleet for `SubagentStop`, `/goal`, `forceLoginOrgUUID`, `CLAUDE_CODE_EXTRA_BODY`, `ANTHROPIC_DEFAULT_OPUS_MODEL` and npm plugin sources found no fleet file the other bullets change. Codex: no stable release after 0.179.0 (pages 1 and 2 of the release list hold 0.179.0 as the newest stable, and 0.180.0 alphas above it). The open discrepancies are unchanged: no bullet fixes the first-session plugin miss (the closest, a plugin newly enabled in server-managed settings staying off in VS Code and the desktop app, is another surface), the Remote Control startup case or the `cd` skills case.

**Prompt-audit sweep:** not requested. Bullets 2.1.354/0, /1, /2 and /8 add Opus 5.6 and Sonnet 5.6 and change the default Opus and Sonnet, and bullet 2.1.354/116 changes `/doctor prompt-audit`, but the trigger issue [_agent-guidance#742](https://github.com/Adam-S-Daniel/_agent-guidance/issues/742) is still open, so no second one is filed (step 4a).

### 2026-12-19 — 2.1.353 through 2.1.353

- **Checked:** 2026-12-19T02:20Z, [release log](https://github.com/anthropics/claude-code/releases)
- **Latest version in the change log:** [v2.1.353](https://github.com/anthropics/claude-code/releases/tag/v2.1.353), published 2026-12-18T20:34Z
- **Window:** v2.1.353 (published 2026-12-18T20:34Z), the first stable release after v2.1.352: 1 release, 137 bullets (none indexed: no group). The publish time is the `datetime` attribute on the tag page, in UTC.
- **Source text:** the matching `CHANGELOG.md` section in `anthropics/claude-code` (shallow clone; the section is the top one; tag `v2.1.353` listed by `git ls-remote --tags`); the tag page was fetched (HTTP 200, not marked Pre-release) for its publish time.
- **Repos considered:** all 19 in `repos.yml` `cron_coverage.fleet`, each read at its remote default-branch head with `git ls-remote` and fetched (reached: `_agent-guidance` c449a1b, `acsi-kit` 83a4af0, `adam-agentskills` a3a3e06, `adam-agentskills-private` c0b0228, `adamdaniel.ai` b1c392d, `ai-usage-dashboard` 4b72b98, `aws-estate` e6a74a8, `claude-memory-map` 5c57eaf, `claude-plan-usage-estimator` 310612c, `claude-platform` f64a1c0, `cms-platform` c53058a, `fastmail-actions` 78fa01b, `jodidaniel.com` 6897764 (owner `jodidaniel`), `repo-settings` 16d2b11, `rss-inator` ca12960, `security-alerts` 3ebdf2e, `skills-evals` 39edccc, `verify-actions-lock` 25c1dd9, `wsl-automation` ef4fab7; `aws-estate` and `claude-platform` were attached with `add_repo`), and assessed with a fleet grep of the fetched heads.

No group. Considered and dropped: `disableAllHooks`, `disableSkillShellExecution` and `skipWebFetchPreflight: false` in user settings now winning over a project's `.claude/settings.json` (2.1.353/107; every fleet repo's project file sets `disableSkillShellExecution: true` and the user-level setting is converged to the same value, so no value changes, and ADR 0029 states no precedence rule; `skills-evals` refuses managed `disableAllHooks`, which is a different scope); `x-api-key` with `ANTHROPIC_AUTH_TOKEN` and a custom `ANTHROPIC_BASE_URL` (2.1.353/95; `skills-evals`' `eval.yml` exports `ANTHROPIC_AUTH_TOKEN` but sets no custom base URL); the `claude -p` empty-result fix on a fallback-model switch and the new `earlier_results` field (2.1.353/23 and /1; no fleet file passes a fallback model, and the field is additive); the folder trust dialog redesign (2.1.353/98; `wsl-automation` writes `hasTrustDialogAccepted`, which the bullet does not change); the cloud scheduled-task listing past 20 (2.1.353/63; the fleet's `list_triggers` calls go through the connector, which pages on its own); `claude plugin validate --strict` (2.1.353/49; the `--strict` CI step in `adam-agentskills` and `cms-platform` is unaffected by the one case named, a manifest file with the wrong extension); the `with-network-secrets` setup-script helper (2.1.353/131; additive, no fleet setup script uses network secrets); native installs staying on their version (2.1.353/111; no fleet file pins a native install or channel); the Opus 4.1 retirement warnings (2.1.353/6; no fleet file selects that model); the `claude doctor` additions (2.1.353/7 and /8); the `claude purge` memory fix (2.1.353/18; no fleet file names the command); and the `SubagentStop` and `FileChanged` hook fixes (2.1.353/35 and /36; no fleet hook uses either event). "Skills from MCP servers are now generally available" (2.1.353/0) touches skill listing, but the fleet delivers no skill through an MCP server, so it does not meet step 4a's surface test.

**Prompt-audit sweep:** none (no bullet met step 4a's bar; [_agent-guidance#742](https://github.com/Adam-S-Daniel/_agent-guidance/issues/742) is still open).

### 2026-12-18 — 2.1.352 through 2.1.352

- **Checked:** 2026-12-18T02:12Z, [release log](https://github.com/anthropics/claude-code/releases)
- **Latest version in the change log:** [v2.1.352](https://github.com/anthropics/claude-code/releases/tag/v2.1.352), published 2026-12-17T18:35Z
- **Window:** v2.1.352 (published 2026-12-17T18:35Z), the first stable release after v2.1.351: 1 release, 112 bullets (the 3 in groups 1 to 3 are indexed). The publish time is the `datetime` attribute on the tag page, in UTC.
- **Source text:** the matching `CHANGELOG.md` section in `anthropics/claude-code` (shallow clone; the section is the top one; tag `v2.1.352` listed by `git ls-remote --tags`); the tag page was fetched (HTTP 200, not marked Pre-release) for its publish time.
- **Repos considered:** all 19 in `repos.yml` `cron_coverage.fleet`, each read at its remote default-branch head after a fresh fetch (reached: `_agent-guidance` b27c3a9, `acsi-kit` 83a4af0, `adam-agentskills` 2faf8cc, `adam-agentskills-private` 020dda9, `adamdaniel.ai` ba9203d, `ai-usage-dashboard` 07d7596, `aws-estate` f131d81, `claude-memory-map` 7d2209e, `claude-plan-usage-estimator` 310612c, `claude-platform` f64a1c0, `cms-platform` d4c2831, `fastmail-actions` 5f4a2d0, `jodidaniel.com` b3a762c (owner `jodidaniel`), `repo-settings` c68b62f, `rss-inator` ca12960, `security-alerts` 3ebdf2e, `skills-evals` 074189d, `verify-actions-lock` fd1ac9b, `wsl-automation` 43b2765; `aws-estate` and `claude-platform` were attached with `add_repo`), and assessed with a fleet grep of the local checkouts.

#### 1. `claude -p` results may no longer be cut short

- [v2.1.352](https://github.com/anthropics/claude-code/releases/tag/v2.1.352), published 2026-12-17T18:35Z (bullet 2.1.352/19)
  ```text
  Fixed `claude -p` results holding only the last part of Claude's answer, or nothing when the reply ends in thinking (anthropics/claude-code#117290, anthropics/claude-code#117229)
  ```

**Issues:** [skills-evals#1425](https://github.com/Adam-S-Daniel/skills-evals/issues/1425). `skills-evals`' harness takes the agent's answer, the judge's verdict and the canary's reply from the CLI's `result` field (`harness/run_eval.py`, `harness/scorers/judge.py`, `harness/cli_json.py`), so a `result` that held only the end of an answer, or nothing, would have been scored as the answer. Not measured here.

#### 2. A background session restarted before its first turn keeps its conversation

- [v2.1.352](https://github.com/anthropics/claude-code/releases/tag/v2.1.352), published 2026-12-17T18:35Z (bullet 2.1.352/23)
  > Fixed a background copy made with `claude --bg --resume <id>` losing its conversation when restarted before its first turn

**Issues:** [wsl-automation#176](https://github.com/Adam-S-Daniel/wsl-automation/issues/176). `wsl-automation`'s keeper restores lost sessions with `claude --bg --resume` and its `AGENTS.md` says the session comes back "idle, history intact"; a restored session that is stopped again before its first turn is the case the quoted fix names. Not measured here.

#### 3. Prompt-audit sweep trigger

- [v2.1.352](https://github.com/anthropics/claude-code/releases/tag/v2.1.352), published 2026-12-17T18:35Z (bullet 2.1.352/28)
  > Fixed skills synced from claude.ai failing with "Unknown skill" after another session renewed the login, and synced plugins disappearing on a computer signed in to two accounts or organizations

**Issues:** [_agent-guidance#742](https://github.com/Adam-S-Daniel/_agent-guidance/issues/742) (the open trigger issue, filed 2026-12-12; no new trigger filed, step 4a). The bullet changes what loads on a surface the fleet uses: skills synced from claude.ai, which `.claude/hooks/skills-bootstrap.sh` treats as the account-sync channel's own directory. The sweep that #742 asked for has not finished.

**Prompt-audit sweep:** not requested ([_agent-guidance#742](https://github.com/Adam-S-Daniel/_agent-guidance/issues/742) is still open).

No other group met the name-the-surface bar. Considered and dropped: `sandbox.network.allowLocalPorts` and the Node `fetch` hint `NODE_USE_ENV_PROXY=1` (2.1.352/4 and /74; `skills-evals` sets `autoAllowBashIfSandboxed` for eval arms, but no fleet file names either new setting or documents Node's sandbox behavior); the `CLAUDE_CODE_DISABLE_AUTO_MEMORY` and `--safe-mode` fix for resumed conversations (2.1.352/62; the `skills-evals` harness and `scripts/removal_review.py` set the variable on fresh headless runs, and none resumes a conversation); the `claude setup-token` line break (2.1.352/65; `skills-evals` names `setup-token` only as a rejected route, in ADR 0002); the `/code-review` change under `claude -p` (2.1.352/77; `skills-evals`' `HANDOFF.md` names `/code-review` only as a review step it runs); the Artifact tool's 32 MiB limit (2.1.352/87; no fleet file states the old 23 MiB figure); the `/v1/messages` proxy-path notes (2.1.352/82 and /83; no fleet file names a proxy rule); the Remote Control fixes (2.1.352/44; `wsl-automation` documents `claude rc` only as a process it keeps alive).

### 2026-12-17 — 2.1.349 through 2.1.351

- **Checked:** 2026-12-17T02:09Z, [release log](https://github.com/anthropics/claude-code/releases)
- **Latest version in the change log:** [v2.1.351](https://github.com/anthropics/claude-code/releases/tag/v2.1.351), published 2026-12-16T23:15Z
- **Window:** v2.1.349 (published 2026-12-16T18:15Z), v2.1.350 (published 2026-12-16T19:45Z) and v2.1.351 (published 2026-12-16T23:15Z), the first stable releases after v2.1.348: 3 releases, 89 bullets (87 in v2.1.349; v2.1.350 and v2.1.351 each say only "Bug fixes and reliability improvements"; the 4 in group 1 are indexed). The publish times are the `datetime` attributes on the tag pages, in UTC.
- **Source text:** the matching `CHANGELOG.md` sections in `anthropics/claude-code` (shallow clone; the three sections are the top ones; tags `v2.1.349`, `v2.1.350` and `v2.1.351` listed by `git ls-remote --tags`); each tag page was fetched (HTTP 200, not marked Pre-release) for its publish time, and the v2.1.349 page's list was compared with the clone's section (87 items each).
- **Repos considered:** all 19 in `repos.yml` `cron_coverage.fleet`, each read at its remote default-branch head with `git ls-remote` after the checkout (reached: `_agent-guidance` e5c4940, `acsi-kit` 83a4af0, `adam-agentskills` 4443148, `adam-agentskills-private` d7de76a, `adamdaniel.ai` f81f81c, `ai-usage-dashboard` bae2a92, `aws-estate` cdd791c, `claude-memory-map` e82947a, `claude-plan-usage-estimator` 0909952, `claude-platform` 03ec276, `cms-platform` ae6563e, `fastmail-actions` dec2750, `jodidaniel.com` bac4ac2 (owner `jodidaniel`), `repo-settings` 13035dd, `rss-inator` 771dbd8, `security-alerts` 971bbe8, `skills-evals` 1b93949, `verify-actions-lock` 32ed769, `wsl-automation` 7d4355f; `aws-estate` and `claude-platform` were attached with `add_repo`), and assessed with a fleet grep of the local checkouts.

#### 1. Prompt-audit sweep trigger

- [v2.1.349](https://github.com/anthropics/claude-code/releases/tag/v2.1.349), published 2026-12-16T18:15Z (bullet 2.1.349/1)
  > Added Claude Platform, a built-in plugin that searches the Claude API docs as you build, on Pro, Max and Ultra in interactive terminal sessions; turn it off in `/plugin`
- [v2.1.349](https://github.com/anthropics/claude-code/releases/tag/v2.1.349), published 2026-12-16T18:15Z (bullet 2.1.349/25)
  > Fixed skills and agents not loading from trusted folders listed in `permissions.additionalDirectories` in `.claude/settings.local.json`
- [v2.1.349](https://github.com/anthropics/claude-code/releases/tag/v2.1.349), published 2026-12-16T18:15Z (bullet 2.1.349/57)
  > Changed interactive sessions to stop loading uninstalled plugins from a project's `enabledPlugins` when its `extraKnownMarketplaces` are set up. Install them, or run `/reload-plugins`
- [v2.1.349](https://github.com/anthropics/claude-code/releases/tag/v2.1.349), published 2026-12-16T18:15Z (bullet 2.1.349/58)
  > Changed startup to stop downloading a plugin from your own `enabledPlugins` when only the project declares its marketplace or the project sets custom environment variables; run `claude plugin install`

**Issues:** [_agent-guidance#742](https://github.com/Adam-S-Daniel/_agent-guidance/issues/742) (the open trigger issue, filed 2026-12-12; no new trigger filed, step 4a). The four bullets change which skills and plugins load, or add one to the session's listing, on the terminal and cloud surfaces the fleet uses: skills and agents from `permissions.additionalDirectories` in `.claude/settings.local.json`, a project's uninstalled `enabledPlugins` no longer loading, a user's `enabledPlugins` plugin no longer downloading when only the project declares its marketplace, and a built-in Claude Platform plugin on some plans. The sweep that #742 asked for has not finished. No fleet repo's committed `.claude/settings.json` sets `enabledPlugins`, `extraKnownMarketplaces` or `env`, so the two plugin-loading changes touch no checked-in file; `skills-bootstrap.sh` reads `enabledPlugins` only from user, project and local settings to decide what to install.

**Prompt-audit sweep:** not requested ([_agent-guidance#742](https://github.com/Adam-S-Daniel/_agent-guidance/issues/742) is still open).

No other group met the name-the-surface bar. Considered and dropped: the sandbox changes (2.1.349/32, 2.1.349/59 and 2.1.349/60: Monitor commands, shell startup files, a Bash command that sets a variable; `skills-evals`' `harness/run_eval.py` sets `autoAllowBashIfSandboxed` for eval arms, but no fleet file documents the old Monitor, startup-file or variable behavior); `git status`, `diff` and `log` asking first (2.1.349/64; the only fleet `Bash(git status)` strings are test fixtures in `adam-agentskills` and `wsl-automation`, which do not depend on prompting); `claude plugin validate` and the marketplace `hooks` warning (2.1.349/31; no `marketplace.json` entry in `adam-agentskills` carries `hooks`); the self-hosted runner agent rule (2.1.349/67; no fleet repo has a `.claude/agents` folder); the `pgrep -f` fix (2.1.349/47; `wsl-automation` runs `pgrep -af claude` from PowerShell through `wsl.exe`, never inside `claude -p`); the `sleep` and `PostToolUse` changes (2.1.349/55 and 2.1.349/56; the one fleet `PostToolUse` hook, `clone-sync/on-merge.sh`, reads merge commands); the OpenTelemetry fixes (2.1.349/43; no fleet file sets an `OTEL_` variable); `CLAUDE_CODE_WEB_SEARCH_MODEL` and the subagent limit (2.1.349/3 and 2.1.349/54; no fleet file names them); the VS Code notice about `~/.claude/CLAUDE.md` under `CLAUDE_CONFIG_DIR` (2.1.349/70; the fleet's `CLAUDE_CONFIG_DIR` uses are test and hook scripts, not the VS Code extension).

### 2026-12-16 — 2.1.348 through 2.1.348

- **Checked:** 2026-12-16T02:30Z, [release log](https://github.com/anthropics/claude-code/releases)
- **Latest version in the change log:** [v2.1.348](https://github.com/anthropics/claude-code/releases/tag/v2.1.348), published 2026-12-15T20:07Z
- **Window:** v2.1.348 (published 2026-12-15T20:07Z), the first stable release after v2.1.347: 1 release, 104 bullets (the 3 in group 1 are indexed). The publish time is the `datetime` attribute on the tag page, in UTC.
- **Source text:** the matching `CHANGELOG.md` section in `anthropics/claude-code` (shallow clone; the section is the top one; tag `v2.1.348` listed by `git ls-remote --tags`); the tag page was fetched (HTTP 200, not marked Pre-release) for its publish time.
- **Repos considered:** all 19 in `repos.yml` `cron_coverage.fleet`, each read at its remote default-branch head with `git ls-remote` after the checkout (reached: `_agent-guidance` b38591e, `acsi-kit` b2d70eb, `adam-agentskills` 4443148, `adam-agentskills-private` 73fb5e7, `adamdaniel.ai` 9a7e04b, `ai-usage-dashboard` bae2a92, `aws-estate` 9f5608c, `claude-memory-map` 76bba3a, `claude-plan-usage-estimator` 0909952, `claude-platform` 03ec276, `cms-platform` a147dfa, `fastmail-actions` dec2750, `jodidaniel.com` 204c870 (owner `jodidaniel`), `repo-settings` 13035dd, `rss-inator` 771dbd8, `security-alerts` 971bbe8, `skills-evals` 855a799, `verify-actions-lock` 32ed769, `wsl-automation` 9d771c0; `aws-estate` and `claude-platform` were attached with `add_repo`), and assessed with a fleet grep of the local checkouts.

#### 1. Prompt-audit sweep trigger

- [v2.1.348](https://github.com/anthropics/claude-code/releases/tag/v2.1.348), published 2026-12-15T20:07Z (bullet 2.1.348/36)
  > Fixed subagents not getting the new folder's `CLAUDE.md` after a `/cd`, and `InstructionsLoaded` hooks not firing for that folder's `CLAUDE.md`, `AGENTS.md` and rules
- [v2.1.348](https://github.com/anthropics/claude-code/releases/tag/v2.1.348), published 2026-12-15T20:07Z (bullet 2.1.348/70)
  > Changed auto memory so that `MEMORY.md` is no longer presented to Claude as instructions it must follow exactly; put strict rules in `CLAUDE.md`
- [v2.1.348](https://github.com/anthropics/claude-code/releases/tag/v2.1.348), published 2026-12-15T20:07Z (bullet 2.1.348/98)
  > [Claude Code on the web] Added `/memory` to some cloud sessions, where it shows the `CLAUDE.md` files that the session loaded

**Issues:** [_agent-guidance#742](https://github.com/Adam-S-Daniel/_agent-guidance/issues/742) (the open trigger issue, filed 2026-12-12; no new trigger filed, step 4a). The three bullets change what loads or how it is presented on surfaces the fleet uses (a subagent's `CLAUDE.md` after `/cd`, the framing of `MEMORY.md`, and `/memory` in cloud sessions); the sweep that #742 asked for has not finished. The first is the same surface as #742's own bullet. No fleet guidance file read says `MEMORY.md` is presented to Claude as must-follow instructions.

**Prompt-audit sweep:** not requested ([_agent-guidance#742](https://github.com/Adam-S-Daniel/_agent-guidance/issues/742) is still open).

No other group met the name-the-surface bar. Considered and dropped: `attachments` on `UserPromptSubmit` hook input (2.1.348/0; the only fleet `UserPromptSubmit` hook, the credit lane's `on-prompt.sh`, reads other fields, and the field is additive); `CLAUDE_CODE_RESTORE_CONFIG_FROM_BACKUP` and the `claude -p` managed-hook warning (2.1.348/2 and 2.1.348/3; no fleet file names either); the change to `!` shell lines in skills under piped `claude -p` (2.1.348/74; no `SKILL.md` or command in the fleet uses one); the Remote Control fixes (2.1.348/60; `wsl-automation` documents `claude rc` only as a process it keeps running, not its session handling); the `OTEL_LOG_TOOL_DETAILS` change (2.1.348/72; no fleet file sets an `OTEL_` variable); the Artifact tool size limit (2.1.348/76; no fleet file states the old one); plugin marketplace update fixes (2.1.348/30 and 2.1.348/31; no fleet doc names the marketplace folder's contents).

### 2026-12-15 — 2.1.347 through 2.1.347

- **Checked:** 2026-12-15T02:25Z, [release log](https://github.com/anthropics/claude-code/releases)
- **Latest version in the change log:** [v2.1.347](https://github.com/anthropics/claude-code/releases/tag/v2.1.347), published 2026-12-14T19:55Z
- **Window:** v2.1.347 (published 2026-12-14T19:55Z), the first stable release after v2.1.346: 1 release, 109 bullets (the 4 in groups 1 and 2 are indexed). The publish time is the `datetime` attribute on the tag page, in UTC.
- **Source text:** the matching `CHANGELOG.md` section in `anthropics/claude-code` (shallow clone; the section is the top one; tag `v2.1.347` listed by `git ls-remote --tags`); the tag page was fetched (HTTP 200, not marked Pre-release) for its publish time.
- **Repos considered:** all 19 in `repos.yml` `cron_coverage.fleet`, each read at its remote default-branch head after a fresh fetch (reached: `_agent-guidance` 8f15093, `acsi-kit` 178d06c, `adam-agentskills` fce4f5a, `adam-agentskills-private` 04c3f44, `adamdaniel.ai` cd5fd85, `ai-usage-dashboard` 38765b6, `aws-estate` c8fd74f, `claude-memory-map` 9bc676c, `claude-plan-usage-estimator` 0428328, `claude-platform` 38a7bd2, `cms-platform` ffe3caf, `fastmail-actions` daf5a2a, `jodidaniel.com` d627843 (owner `jodidaniel`), `repo-settings` 5d46c93, `rss-inator` e0393f0, `security-alerts` 613d1e6, `skills-evals` e158891, `verify-actions-lock` a28e9f0, `wsl-automation` a98f7f7; `aws-estate` and `claude-platform` were attached with `add_repo`), and assessed with a fleet grep of the local checkouts.

#### 1. enabledPlugins settings now load plugins that are not on the computer yet

- [v2.1.347](https://github.com/anthropics/claude-code/releases/tag/v2.1.347), published 2026-12-14T19:55Z (bullet 2.1.347/28)
  ```text
  Fixed plugins in your own `enabledPlugins` settings not loading when they weren't on your computer yet (anthropics/claude-code#76759), and claude.ai plugins never loading in short `claude -p` runs
  ```

**Issues:** [adam-agentskills#251](https://github.com/Adam-S-Daniel/adam-agentskills/issues/251). `adam-agentskills`' `README.md` ("What works where") and ADR 0001's experiment evidence say repo-declared `enabledPlugins` install nothing in cloud sessions, as of 2026-07; the quoted fix is about a person's own settings, so whether it changes that is not measured.

#### 2. Prompt-audit sweep trigger

- [v2.1.347](https://github.com/anthropics/claude-code/releases/tag/v2.1.347), published 2026-12-14T19:55Z (bullet 2.1.347/20)
  > Fixed `claude --continue` in a worktree opening an old copy of a Claude Desktop conversation, and `/resume` listing a stopped background conversation twice or giving Claude an old `CLAUDE.md`
- [v2.1.347](https://github.com/anthropics/claude-code/releases/tag/v2.1.347), published 2026-12-14T19:55Z (bullet 2.1.347/22)
  > Fixed Claude overwriting saved memories that it hadn't read, or lines that another session had added to `MEMORY.md`
- [v2.1.347](https://github.com/anthropics/claude-code/releases/tag/v2.1.347), published 2026-12-14T19:55Z (bullet 2.1.347/61)
  > Changed (breaking) `CLAUDE_CONFIG_DIR`: when it's set, `~/.claude` instructions stop loading. To keep them, add `@~/.claude/CLAUDE.md` to its `CLAUDE.md` and link its `rules` to `~/.claude/rules`

**Issues:** [_agent-guidance#742](https://github.com/Adam-S-Daniel/_agent-guidance/issues/742) (the open trigger issue, filed 2026-12-12; no new trigger filed, step 4a). The three bullets change what loads on surfaces the fleet uses (the `CLAUDE.md` a resumed session gets, memory files, and which instructions load when `CLAUDE_CONFIG_DIR` is set); the sweep that #742 asked for has not finished. Every fleet writer of a user-level instruction file already follows `${CLAUDE_CONFIG_DIR:-$HOME/.claude}` (the fleet-guidance hook, `cloud-env-setup.sh`, `register-memory-home-hook.sh`), so the breaking change may leave them as they are; the sweep should confirm it.

**Prompt-audit sweep:** not requested ([_agent-guidance#742](https://github.com/Adam-S-Daniel/_agent-guidance/issues/742) is still open).

No other group met the name-the-surface bar. Considered and dropped: `SessionStart` hooks appending to `CLAUDE_ENV_FILE` once per resume (2.1.347/30; the only fleet writer, `setup-hooks.sh` in `cms-platform` and `adamdaniel.ai`, already skips the append when the line exists); `SessionStart` hook messages after `/clear` and plugin `InstructionsLoaded` hooks under `claude -p` (2.1.347/31; no fleet file documents either); the refusal to `rm` a home folder or top-level system folder (2.1.347/3; no fleet script removes one, the only matches are hostile-input fixtures in tests); Bash allow rules no longer covering `xargs rm` and `xargs sed` (2.1.347/63; no fleet settings file allows `Bash(rm *)` or `Bash(sed *)`); TLS refusing non-CA certificates (2.1.347/62; the fleet only forwards CA-bundle variables in `skills-evals` and documents no certificate rule); `$N` placeholders in skills (2.1.347/27 and /68; the one fleet skill with a price, `rename-pdfs`, shows `$42.15` in an example filename and relies on no argument syntax); `/code-review` findings and target changes (2.1.347/70 and /71; only `skills-evals`' `HANDOFF.md` mentions the command, as a review habit); `/remote-control <message>` (2.1.347/66; `wsl-automation` starts `claude rc` as a command, never the slash command); the owner setting for personal cloud environments and scheduled-task run states in cloud sessions (2.1.347/103 and /107; no fleet doc claims either); the self-hosted runner, VS Code, Bedrock, Vertex, Foundry, gateway, managed-settings, telemetry, Windows and macOS items, which name surfaces the fleet's files do not.

### 2026-12-12 — 2.1.346 through 2.1.346

- **Checked:** 2026-12-12T02:06Z, [release log](https://github.com/anthropics/claude-code/releases)
- **Latest version in the change log:** [v2.1.346](https://github.com/anthropics/claude-code/releases/tag/v2.1.346), published 2026-12-11T19:54Z
- **Window:** v2.1.346 (published 2026-12-11T19:54Z), the first stable release after v2.1.345: 1 release, 83 bullets (the 1 in group 1 is indexed). The publish time is the `datetime` attribute on the tag page, in UTC.
- **Source text:** the matching `CHANGELOG.md` section in `anthropics/claude-code` (shallow clone; the section is the top one; tag `v2.1.346` listed by `git ls-remote --tags`); the tag page was fetched (HTTP 200) for its publish time.
- **Repos considered:** all 19 in `repos.yml` `cron_coverage.fleet`, each read at its remote default-branch head after a fresh fetch (reached: `_agent-guidance` b0522a7, `acsi-kit` bd15999, `adam-agentskills` d9bdeed, `adam-agentskills-private` 73094f3, `adamdaniel.ai` 65b79f9, `ai-usage-dashboard` 4f449a2, `aws-estate` 9d3b994, `claude-memory-map` 4da5cf1, `claude-plan-usage-estimator` 64aca11, `claude-platform` 7b4315b, `cms-platform` 50d6c2e, `fastmail-actions` 74b5393, `jodidaniel.com` fcf7754 (owner `jodidaniel`), `repo-settings` 69c30d7, `rss-inator` 8f71a96, `security-alerts` 0343c5d, `skills-evals` 4114eec, `verify-actions-lock` 6f05bae, `wsl-automation` a89d2fa), and assessed with a fleet grep of those fetches. `aws-estate` joined the list on 2026-12-11 or 2026-12-12 and was attached this run with `add_repo` (read access); it was not in the session's repository list at the start.

#### 1. Prompt-audit sweep trigger

- [v2.1.346](https://github.com/anthropics/claude-code/releases/tag/v2.1.346), published 2026-12-11T19:54Z (bullet 2.1.346/19)
  > Fixed Claude not getting a folder's `AGENTS.md` after you `/cd` into it, and `InstructionsLoaded` hooks not firing for a subfolder's `AGENTS.md` when Claude reads a file there

**Issues:** [_agent-guidance#742](https://github.com/Adam-S-Daniel/_agent-guidance/issues/742) (the trigger issue, filed with no label; step 4a). The bullet changes what loads on a surface the fleet uses (a repo's `AGENTS.md` after `/cd`; each fleet `CLAUDE.md` holds `@AGENTS.md`). No trigger issue was open (_agent-guidance#703 is closed), so this run files one (step 4a).

**Prompt-audit sweep:** requested ([_agent-guidance#742](https://github.com/Adam-S-Daniel/_agent-guidance/issues/742); the `prompt-audit-fire.yml` workflow fires it).

No other group met the name-the-surface bar. Considered and dropped: auto mode checking Claude's edits to scripts that `PreToolUse` and `PermissionRequest` hooks run (2.1.346/53; no fleet file documents the old behavior, and the fleet's hooks are not edited by an auto-mode session as a documented step); the sandbox keeping Claude Code's own program read-only and starting the system `bwrap` and `socat` (2.1.346/57 and /61; `skills-evals`' `harness/run_eval.py` names no sandbox setting, its workflows install a pinned CLI outside any sandbox, and `acsi-kit`'s manifest and `adam-agentskills`' `scripts/cloud-env-setup.sh` only install `bubblewrap` and `socat`); `claude -p` exiting 1 when a skill's prompt cannot be built (2.1.346/54; no fleet script relies on exit 0 there); `claude mcp get` hiding secrets and background MCP results over 50,000 characters going to a file (no fleet file reads either); the OpenTelemetry additions (`OTEL_LOG_SYSTEM_PROMPTS`, span fields, `cc_entrypoint`; no fleet file sets an `OTEL_` variable, and `_agent-guidance` ADR 0037 defers the export); the longer `timeout` fix, `/code-review` in a shallow clone and `claude plugin eval` login fixes (no fleet claim names them); cloud-session network-block wording (no fleet claim); and the self-hosted runner, VS Code, Windows, macOS, Bedrock, Vertex and Remote Control notes (nothing in the fleet names them).

### 2026-12-11 — 2.1.345 through 2.1.345

- **Checked:** 2026-12-11T02:25Z, [release log](https://github.com/anthropics/claude-code/releases)
- **Latest version in the change log:** [v2.1.345](https://github.com/anthropics/claude-code/releases/tag/v2.1.345), published 2026-12-10T22:04Z
- **Window:** v2.1.345 (published 2026-12-10T22:04Z), the first stable release after v2.1.341: 1 release, 105 bullets (the 4 in group 1 are indexed). 2.1.342 to 2.1.344 have no tag and no changelog section, so they are skipped as gaps. The publish time is the `datetime` attribute on the tag page, in UTC.
- **Source text:** the matching `CHANGELOG.md` section in `anthropics/claude-code` (shallow clone; the section is the top one; tag `v2.1.345` listed by `git ls-remote --tags`); the tag page was fetched (HTTP 200, not marked Pre-release) for its publish time.
- **Repos considered:** all 18 in `repos.yml` `cron_coverage.fleet`, each read at its remote default-branch head after a fresh fetch (reached: `_agent-guidance` 40ef5c4, `acsi-kit` bd15999, `adam-agentskills` 0f3d6ca, `adam-agentskills-private` 73094f3, `adamdaniel.ai` 65b79f9, `ai-usage-dashboard` 859b261, `claude-memory-map` 4da5cf1, `claude-plan-usage-estimator` 64aca11, `claude-platform` c897678, `cms-platform` 50d6c2e, `fastmail-actions` b4da14d, `jodidaniel.com` fcf7754 (owner `jodidaniel`), `repo-settings` 69c30d7, `rss-inator` 8f71a96, `security-alerts` 0343c5d, `skills-evals` 4114eec, `verify-actions-lock` 6f05bae, `wsl-automation` a89d2fa), and assessed with a fleet grep of those fetches. `claude-platform` joined the list on 2026-12-10 and was attached this run with `add_repo` (read access); it was not in the session's repository list at the start.

#### 1. Prompt-audit sweep trigger

- [v2.1.345](https://github.com/anthropics/claude-code/releases/tag/v2.1.345), published 2026-12-10T22:04Z (bullet 2.1.345/23)
  > Fixed hooks in a project's settings getting the wrong `$CLAUDE_PROJECT_DIR` after `/cd`, and a CLAUDE.md that a `SessionStart` hook creates not being read
- [v2.1.345](https://github.com/anthropics/claude-code/releases/tag/v2.1.345), published 2026-12-10T22:04Z (bullet 2.1.345/24)
  > Fixed rules in `~/.claude/rules` being ignored when that folder has a link that Claude Code can't read
- [v2.1.345](https://github.com/anthropics/claude-code/releases/tag/v2.1.345), published 2026-12-10T22:04Z (bullet 2.1.345/34)
  > Fixed "Unknown skill" errors when Claude calls a skill it just saved with Write or Edit in an existing skills folder
- [v2.1.345](https://github.com/anthropics/claude-code/releases/tag/v2.1.345), published 2026-12-10T22:04Z (bullet 2.1.345/36)
  > Fixed Claude still saving memories in an open conversation after you turn auto-memory off

**Issues:** [_agent-guidance#703](https://github.com/Adam-S-Daniel/_agent-guidance/issues/703) (the open trigger issue, filed 2026-12-09; no new trigger filed, step 4a). The four bullets change what loads on surfaces the fleet uses (a `SessionStart` hook's `CLAUDE.md`, `~/.claude/rules`, a skill saved mid-session, auto-memory); the sweep that #703 asked for has not finished.

**Prompt-audit sweep:** not requested ([_agent-guidance#703](https://github.com/Adam-S-Daniel/_agent-guidance/issues/703) is still open).

No other group met the name-the-surface bar. Considered and dropped: `claude login` and `claude logout` now point to `claude auth login` (2.1.345/61; `ai-usage-dashboard`'s `claudeRenew` runs `claude -p`, never `claude login`, `collector/AiUsage.psm1`); auto mode no longer trusting `sandbox.autoAllowBashIfSandboxed` or hook approvals from skills (2.1.345/62 and /63; `skills-evals`' agent arm runs `--permission-mode bypassPermissions`, `harness/run_eval.py`, not auto mode); the sandbox looking for `@anthropic-ai/sandbox-runtime` on PATH and invalid managed `sandbox` values (2.1.345/67 and /68; no fleet file sets managed settings); `npm install` on Node.js 18 and 20 resolving a June version (2.1.345/10; the fix is for an unpinned install: `cms-platform`'s `self-ci.yml` installs on Node.js 20 but pins `CLAUDE_CODE_VERSION`, `skills-evals` pins 2.1.211 and 2.1.231, and `adam-agentskills`' CI runs Node.js 22); `/stop` in `claude agents` and long background sessions stalling after a restart (2.1.345/31 and /32; `wsl-automation`'s keeper only lists agents and runs `claude --bg --resume`, and the stall is not described as affecting a resume); `claude remote-control` log escape codes (2.1.345/48; the keeper does not parse that log); subagents of a scheduled task getting the whole task (2.1.345/27; no fleet file documents the old behavior); scheduled-task start retries, the Claude Tag general availability, self-hosted runner, VS Code and Windows notes (nothing in the fleet names them).

### 2026-12-10 — 2.1.341 through 2.1.341

- **Checked:** 2026-12-10T02:20Z, [release log](https://github.com/anthropics/claude-code/releases)
- **Latest version in the change log:** [v2.1.341](https://github.com/anthropics/claude-code/releases/tag/v2.1.341), published 2026-12-09T20:25Z
- **Window:** v2.1.341 (published 2026-12-09T20:25Z), the first stable release after v2.1.340: 1 release, 90 bullets (the 2 in groups 1 and 2 are indexed). The publish time is the `datetime` attribute on the tag page, in UTC.
- **Source text:** the matching `CHANGELOG.md` section in `anthropics/claude-code` (shallow clone; the section is the top one; tag `v2.1.341` listed by `git ls-remote --tags`); the tag page was fetched (HTTP 200) for its publish time.
- **Repos considered:** all 17 in `repos.yml` `cron_coverage.fleet`, each read at its remote default-branch head after a fresh fetch (reached: `_agent-guidance` ac2556b, `acsi-kit` 51da59e, `adam-agentskills` 767eae0, `adam-agentskills-private` 5020dee, `adamdaniel.ai` 678adb4, `ai-usage-dashboard` 5abc4d7, `claude-memory-map` 83ba796, `claude-plan-usage-estimator` d30db98, `cms-platform` d9b9484, `fastmail-actions` 4b25480, `jodidaniel.com` e20f9f3 (owner `jodidaniel`), `repo-settings` e1e7e81, `rss-inator` c21661a, `security-alerts` ac9e006, `skills-evals` 28f10b6, `verify-actions-lock` 6630460, `wsl-automation` 515a0bc), and assessed with a fleet grep of the local checkouts' `origin/main`.

#### 1. Background sessions ask for folder trust

- [v2.1.341](https://github.com/anthropics/claude-code/releases/tag/v2.1.341), published 2026-12-09T20:25Z (bullet 2.1.341/50)
  > Changed demo mode (`IS_DEMO`) and background sessions to ask for folder trust; to skip it, set `projects["<path>"].hasTrustDialogAccepted` to `true` in `~/.claude.json` (use `/` in Windows paths)

**Issues:** [wsl-automation#151](https://github.com/Adam-S-Daniel/wsl-automation/issues/151). The keeper's restore (`src/WslAutomation/Private/Start-ClaudeSessionResume.ps1`, `AGENTS.md`) runs `claude --bg --resume` from each lost session's cwd and documents the session coming back idle; a cwd with no trust entry may now stall on the prompt. Not measured.

#### 2. Prompt-audit sweep trigger

- [v2.1.341](https://github.com/anthropics/claude-code/releases/tag/v2.1.341), published 2026-12-09T20:25Z (bullet 2.1.341/2)
  > Fixed plugins and skills from your claude.ai account not syncing when `DISABLE_TELEMETRY` or `DO_NOT_TRACK` is set, or when your editor's telemetry is off in VS Code

**Issues:** [_agent-guidance#703](https://github.com/Adam-S-Daniel/_agent-guidance/issues/703) (the open trigger issue, filed 2026-12-09; no new trigger filed, step 4a). The bullet changes what loads on a surface the fleet uses (claude.ai-synced skills and plugins); the sweep that #703 asked for has not finished.

**Prompt-audit sweep:** not requested ([_agent-guidance#703](https://github.com/Adam-S-Daniel/_agent-guidance/issues/703) is still open).

No other group met the name-the-surface bar. Considered and dropped: `claude -p` stopping before it continues another account's session (2.1.341/52; the only fleet `--resume` with `-p` is skills-evals' fixture follow-up turns, `DESIGN.md` "followups", which resume within one run and one profile); sandboxed commands no longer reading saved SSH and cloud logins by default (2.1.341/47; skills-evals' `DESIGN.md` arm sandbox sets its own `denyRead` and `allowRead` and makes no claim about the default); a top-level `defaultMode` starting auto mode (2.1.341/1; no fleet file sets a top-level `defaultMode`, and `permissions.defaultMode` in `run_eval.py` and `Sync-ClaudeSettings.ps1` is a different key); scheduled tasks running in several sessions at once and background sessions repeating a prompt after a restart (2.1.341/6 and 2.1.341/7; no fleet doc claims either behavior); auto mode telling Claude to stop only the programs it started (2.1.341/53; it adds a protection, and no fleet file documents the prior behavior); the agents view keeping finished agents ready for up to 4 hours (2.1.341/42; the keeper restores only ids missing from the list, so a longer list can only skip finished work); lower-case key hints in dialogs (2.1.341/57; no fleet file matches dialog text); the worktree trust change for other repositories (2.1.341/51; no fleet claim); the Windows Bash and `.lnk` changes (the keeper runs Claude inside WSL); the self-hosted runner, Gateway, managed settings, MDM, Vertex, Bedrock, VS Code, Claude Tag, Code Review, Remote Control and other cloud-session bullets (no fleet file names the setting or relies on the behavior).

### 2026-12-09 — 2.1.340 through 2.1.340

- **Checked:** 2026-12-09T02:30Z, [release log](https://github.com/anthropics/claude-code/releases)
- **Latest version in the change log:** [v2.1.340](https://github.com/anthropics/claude-code/releases/tag/v2.1.340), published 2026-12-08T22:05Z
- **Window:** v2.1.340 (published 2026-12-08T22:05Z), the first stable release after v2.1.339: 1 release, 75 bullets (the 2 in group 1 are indexed). The publish time is the `datetime` attribute on the tag page, in UTC.
- **Source text:** the matching `CHANGELOG.md` section in `anthropics/claude-code` (shallow clone; the section is the top one; tag `v2.1.340` listed by `git ls-remote --tags`); the tag page was fetched (HTTP 200) for its publish time.
- **Repos considered:** all 17 in `repos.yml` `cron_coverage.fleet`, each read at its remote default-branch head with `git ls-remote` (reached: `_agent-guidance` 26bcde5, `acsi-kit` 1bec0f6, `adam-agentskills` 8d0239c, `adam-agentskills-private` f393ead, `adamdaniel.ai` 9e2ec2b, `ai-usage-dashboard` 8a38e9d, `claude-memory-map` 0bbdda5, `claude-plan-usage-estimator` 7e2f22a, `cms-platform` ef05da6, `fastmail-actions` cb621c7, `jodidaniel.com` 5eeb65c (owner `jodidaniel`), `repo-settings` db1d986, `rss-inator` f0d7e04, `security-alerts` f71385d, `skills-evals` 4da35c7, `verify-actions-lock` 0b30383, `wsl-automation` 263ef7a), and assessed with a fleet grep of fresh fetches of the local checkouts (`origin/main`).

#### 1. Prompt-audit sweep trigger

- [v2.1.340](https://github.com/anthropics/claude-code/releases/tag/v2.1.340), published 2026-12-08T22:05Z (bullet 2.1.340/25)
  > Fixed some plugins being turned off by an update (regression in 2.1.339)
- [v2.1.340](https://github.com/anthropics/claude-code/releases/tag/v2.1.340), published 2026-12-08T22:05Z (bullet 2.1.340/48)
  > Changed skills, commands, and agents from a project or plugin to not load if the frontmatter at the top of their file is over 64 KB; `/status` names the file

**Issues:** [_agent-guidance#703](https://github.com/Adam-S-Daniel/_agent-guidance/issues/703) (the trigger issue, filed with no label; step 4a). Both bullets change what loads on a surface the fleet uses (plugins delivering skills and hooks): a plugin turned off by an update leaves its skills and hooks out of the session, and a skill header over 64 KB no longer loads. The largest `SKILL.md` header in `adam-agentskills` at `8d0239c` is about 1.3 KB, so none there should be affected; other registries are not measured (a to-check box in the issue).

**Prompt-audit sweep:** requested, [_agent-guidance#703](https://github.com/Adam-S-Daniel/_agent-guidance/issues/703); the previous trigger, [_agent-guidance#668](https://github.com/Adam-S-Daniel/_agent-guidance/issues/668), is closed and no other `Prompt-audit sweep trigger: ` issue is open.

No other group met the name-the-surface bar. Considered and dropped: accept edits mode asking before every `mv` (2.1.340/41; no fleet file sets `acceptEdits` or an allow rule for `mv`, and the fleet's headless `claude -p` runs use auto mode, tracked by [wsl-automation#123](https://github.com/Adam-S-Daniel/wsl-automation/issues/123)); the auto mode change for MCP browser and simulator actions (no fleet MCP config names Playwright or a simulator); the Windows Bash backslash change (the fleet's `SKILL.md` and `AGENTS.md` files hold no doubled backslashes in commands, and `wsl-automation` runs Claude inside WSL); the self-hosted runner, Gateway, managed settings and Enterprise Admin Console bullets (no fleet file names `managed-settings.json` keys such as `lockedEffortLevel`, or uses the self-hosted runner as a Claude host); the plugin marketplace listing and `insteadOf` changes (no fleet doc claims either behavior); SessionStart hook output after an edit in the desktop app (the fleet hooks run in the CLI and cloud); the `pkill` and `kill` fix and the `claude respawn --all` fix (no fleet file documents either); cloud scheduled-task, Remote Control and Claude Tag fixes (no fleet claim depends on them).

### 2026-12-08 — 2.1.339 through 2.1.339

- **Checked:** 2026-12-08T02:40Z, [release log](https://github.com/anthropics/claude-code/releases)
- **Latest version in the change log:** [v2.1.339](https://github.com/anthropics/claude-code/releases/tag/v2.1.339), published 2026-12-07T21:23Z
- **Window:** v2.1.339 (published 2026-12-07T21:23Z), the first stable release after v2.1.337: 1 release, 123 bullets (the 2 in group 1 are indexed). Version 2.1.338 has no tag and no changelog section, so it is skipped as a gap. The publish time is the `datetime` attribute on the tag page, in UTC.
- **Source text:** the matching `CHANGELOG.md` section in `anthropics/claude-code` (shallow clone; the section is the top one; tag `v2.1.339` listed by `git ls-remote --tags`); the tag page was fetched (HTTP 200) for its publish time.
- **Repos considered:** all 17 in `repos.yml` `cron_coverage.fleet`, each read at its remote default-branch head with `git ls-remote` (reached: `_agent-guidance` 1da496e, `acsi-kit` 9a7ce8f, `adam-agentskills` c334139, `adam-agentskills-private` 5349a89, `adamdaniel.ai` 4d61ae7, `ai-usage-dashboard` e50f2a6, `claude-memory-map` 46aae80, `claude-plan-usage-estimator` c09d088, `cms-platform` b773f30, `fastmail-actions` eadf3f9, `jodidaniel.com` 58b73db (owner `jodidaniel`), `repo-settings` c5aef7e, `rss-inator` 429e125, `security-alerts` d4bdfc3, `skills-evals` 53f3a79, `verify-actions-lock` 59b533c, `wsl-automation` 1015f77), and assessed with a fleet grep of the local checkouts.

#### 1. Remote Control asks before it turns on; `remoteControlAtStartup` is now an admin setting

- [v2.1.339](https://github.com/anthropics/claude-code/releases/tag/v2.1.339), published 2026-12-07T21:23Z (bullet 2.1.339/53)
  > Changed Remote Control to ask in the terminal before it turns on by default; admins can still turn it on with `remoteControlAtStartup` in MDM or `managed-settings.json`
- [v2.1.339](https://github.com/anthropics/claude-code/releases/tag/v2.1.339), published 2026-12-07T21:23Z (bullet 2.1.339/54)
  > Changed how `disableRemoteControl` is read: to get Remote Control back where it's now off, remove `disableRemoteControl: true` from your settings files

**Issues:** [adam-agentskills#210](https://github.com/Adam-S-Daniel/adam-agentskills/issues/210). `adam-agentskills`' `plugins/adam-coding-local/skills/launch-top-level-claude-session/SKILL.md` (line 198) says Remote Control engages automatically at startup when `remoteControlAtStartup: true` is set in the user's settings, so a launch needs no flag; the quoted change names only MDM and `managed-settings.json` and adds a terminal prompt. `wsl-automation`'s keeper starts `claude rc --spawn same-dir` explicitly (`Start-ClaudeSession.ps1`), which is probably not "by default"; that is named in the issue's checks, not filed separately.

**Prompt-audit sweep:** not requested, because one is already open ([_agent-guidance#668](https://github.com/Adam-S-Daniel/_agent-guidance/issues/668)). One bullet fixes what loads on a surface the fleet uses ("Fixed `CLAUDE.md` imports of Markdown files not loading when a comma or period follows, and `@agent-name` mentions being ignored when a period follows", 2.1.339/28), but the fleet's `CLAUDE.md` files import with `@AGENTS.md` on a line of its own, so it would not have changed what loads; the others that touch loading are the plugin install and `/plugin` changes (2.1.339/57 to 2.1.339/58), which change a prompt or a command, not which files load.

No other group met the name-the-surface bar. Considered and dropped: the auto mode warnings and "ask instead of refuse" changes (2.1.339/5, 2.1.339/6, 2.1.339/55; the fleet's hooks (`github-write-marker.sh`, the memory-home Stop hook) read tool input but none is documented as editing it, and `claude -p` auto mode use is already tracked by [wsl-automation#123](https://github.com/Adam-S-Daniel/wsl-automation/issues/123)); `/btw` now following `promptCacheTtl` (`skills-evals`' `docs/cache-ttl.md` names `promptCacheTtl` but not `/btw`); the HTTP hook and `sandbox.network.allowedDomains` change (no fleet hook is of type `http`; `skills-evals`' `allowedDomains` use is its sandbox for eval arms, not hooks); the worktree removal fix (no fleet file depends on the removal rule); the Stop hook `last_assistant_message` fix and the numeric environment variable unit fix (no fleet file reads `last_assistant_message` or sets such a variable); the scheduled task and routine fixes (the fleet's routines run on claude.ai, and none of its text describes the fixed schedule or resume behavior); the Haiku 5.5 on Bedrock, Vertex and Foundry addition (the fleet uses none of them); the self-hosted runner, VS Code, Windows, mod, Claude Tag and Code Mode bullets (surfaces the fleet does not use).

### 2026-12-05 — 2.1.337 through 2.1.337

- **Checked:** 2026-12-05T02:20Z, [release log](https://github.com/anthropics/claude-code/releases)
- **Latest version in the change log:** [v2.1.337](https://github.com/anthropics/claude-code/releases/tag/v2.1.337), published 2026-12-04T19:25Z
- **Window:** v2.1.337 (published 2026-12-04T19:25Z), the first stable release after v2.1.336: 1 release, 120 bullets (the 1 in group 1 is indexed). The publish time is the `datetime` attribute on the tag page, in UTC.
- **Source text:** the matching `CHANGELOG.md` section in `anthropics/claude-code` (shallow clone; the section is the top one; tag `v2.1.337` listed by `git ls-remote --tags`); the tag page was fetched (HTTP 200) for its publish time and carries the group 1 bullet.
- **Repos considered:** all 17 in `repos.yml` `cron_coverage.fleet`, each read at its remote default-branch head with `git ls-remote` (reached: `_agent-guidance` 5e9ac05, `acsi-kit` 9a7ce8f, `adam-agentskills` c74a35d, `adam-agentskills-private` 3f53cc5, `adamdaniel.ai` d5bf38e, `ai-usage-dashboard` 0f1bf23, `claude-memory-map` 065a078, `claude-plan-usage-estimator` 2ab185f, `cms-platform` 60d793c, `fastmail-actions` aa1b071, `jodidaniel.com` 7984606, `repo-settings` 8f16012, `rss-inator` dc14d12, `security-alerts` d727aa0, `skills-evals` af6a76e, `verify-actions-lock` 86d5a75, `wsl-automation` 7e7707d), and assessed with a fleet grep of the local checkouts.

#### 1. `claude -p` exits 1 when auto mode could not check an action

- [v2.1.337](https://github.com/anthropics/claude-code/releases/tag/v2.1.337), published 2026-12-04T19:25Z (bullet 2.1.337/88)
  > Changed `claude -p` and SDK runs to end with `is_error: true` and exit 1 when auto mode could not check an action; set `CLAUDE_CODE_DISABLE_UNCHECKED_ACTIONS_ERROR=1` to opt out

**Issues:** none filed; [wsl-automation#123](https://github.com/Adam-S-Daniel/wsl-automation/issues/123) (open, from the 2026-11-18 entry's group 1) already covers the surface. `wsl-automation`'s `scripts/run-memory-curation.sh` (line 181) runs `claude -p ... --permission-mode auto` and ends with `exit "$rc"`, so a run that auto mode could not check now ends nonzero and logs `exit=1`; `tests/run-memory-curation.test.sh` (line 225) pins that a nonzero claude exit propagates. `skills-evals` runs `claude -p` in auto mode too (`harness/run_eval.py` and `harness/scorers/judge.py`), but already records a nonzero exit or an `is_error` result as an error, so nothing documented there changes.

**Prompt-audit sweep:** not requested, because one is already open ([_agent-guidance#668](https://github.com/Adam-S-Daniel/_agent-guidance/issues/668)). The bullets that touch loading are 2.1.337/46 (the `/plugin` usage page omitting a plugin's skills), 2.1.337/47 (skills from MCP servers, beta), 2.1.337/48 (read-only side chats in the desktop app's Code tab saying CLAUDE.md and rules files were gone) and 2.1.337/78 (an open session loading plugins installed in another terminal or by a SessionStart hook without `/reload-plugins`); none changes which instruction, memory or skill files load for a surface the fleet uses, so none would have counted.

No other group met the name-the-surface bar. Considered and dropped: the `--allowedTools`/`--tools` fix for an old tool name or a bare `*` (no fleet file passes either; the only `--tools` uses pass an empty string); the new `built_in` field in hook MCP server details and the `/plugin install <git address>` addition (no fleet hook or doc reads or claims either); the Enterprise Admin Console sign-in, `allowedMcpServers` and gateway changes (no fleet file sets them); the Windows Bash fixes (`wsl-automation` runs Claude inside WSL); the auto mode wording and self-hosted runner changes (no fleet dependency beyond group 1); and the VS Code, desktop app and mod bullets (not used by the fleet).

### 2026-12-04 — 2.1.336 through 2.1.336

- **Checked:** 2026-12-04T02:20Z, [release log](https://github.com/anthropics/claude-code/releases)
- **Latest version in the change log:** [v2.1.336](https://github.com/anthropics/claude-code/releases/tag/v2.1.336), published 2026-12-03T20:16Z
- **Window:** v2.1.336 (published 2026-12-03T20:16Z), the first stable release after v2.1.335: 1 release, 182 bullets (the 1 in group 1 is indexed). The publish time is the `datetime` attribute on the tag page, in UTC.
- **Source text:** the matching `CHANGELOG.md` section in `anthropics/claude-code` (shallow clone; the section is the top one; tag `v2.1.336` listed by `git ls-remote --tags`); the tag page was fetched (HTTP 200) for its publish time.
- **Repos considered:** all 17 in `repos.yml` `cron_coverage.fleet`, each read at its remote default-branch head with `git ls-remote` (reached: `_agent-guidance` f48c0a4, `acsi-kit` 459acfc, `adam-agentskills` c74a35d, `adam-agentskills-private` 7e83e7d, `adamdaniel.ai` 8375d2e, `ai-usage-dashboard` 9e7ce77, `claude-memory-map` 065a078, `claude-plan-usage-estimator` 2ab185f, `cms-platform` 66941a8, `fastmail-actions` aa1b071, `jodidaniel.com` 22db617, `repo-settings` 8f16012, `rss-inator` dc14d12, `security-alerts` d727aa0, `skills-evals` f797736, `verify-actions-lock` 86d5a75, `wsl-automation` 7e7707d), and assessed with a fleet grep of the local checkouts.

#### 1. `claude plugin validate --strict` fails a plugin with a `bin/` folder

- [v2.1.336](https://github.com/anthropics/claude-code/releases/tag/v2.1.336), published 2026-12-03T20:16Z (bullet 2.1.336/8)
  > Added a `claude plugin validate` warning for a plugin with files in its `bin/` folder, which claude.ai refuses; `--strict` now fails on such a plugin

**Issues:** [adam-agentskills#207](https://github.com/Adam-S-Daniel/adam-agentskills/issues/207). `adam-agentskills`' `.github/workflows/ci.yml` runs `claude plugin validate . --strict` on npm-latest Claude Code, and `plugins/adam-coding-local/bin/claude-credit` is a tracked `bin/` file.

**Prompt-audit sweep:** not requested, because one is already open ([_agent-guidance#668](https://github.com/Adam-S-Daniel/_agent-guidance/issues/668)). The only bullets that touch loading are 2.1.336/54 (Stop not ending a turn while some built-in skills still load) and 2.1.336/79 (a plugin's hooks sometimes dropped after `/reload-plugins`); neither changes what instruction, memory or skill files load for a fleet surface, so none would have counted.

No other group met the name-the-surface bar. Considered and dropped: the Enterprise Admin Console settings and sign-in changes (no fleet file sets `allowedAdminConsoleOrgUUIDs`; `forceLoginOrgUUID` appears only in the vendor's own examples); the status line `used_percentage` fix and the new `BASH_DEFAULT_BACKGROUND_TIMEOUT_MS` and `CLAUDE_CODE_WEBFETCH_SILENCE_MS` variables (no fleet file reads or sets them); the `claude plugin update` HTTPS fallback and the `/reload-plugins` hook fix (the fleet's plugin installs are digest-verified by `skills-bootstrap`, not by `plugin update`); the Windows Bash fixes (`wsl-automation` runs Claude inside WSL); the auto mode review change (no new fleet dependency beyond the earlier groups); and the VS Code and Claude Code on the web bullets (not used by the fleet).

### 2026-12-03 — 2.1.335 through 2.1.335

- **Checked:** 2026-12-03T02:20Z, [release log](https://github.com/anthropics/claude-code/releases)
- **Latest version in the change log:** [v2.1.335](https://github.com/anthropics/claude-code/releases/tag/v2.1.335), published 2026-12-03T00:17Z
- **Window:** v2.1.335 (published 2026-12-03T00:17Z), the first stable release after v2.1.334: 1 release, 125 bullets, none indexed (no group). The publish time is the `datetime` attribute on the tag page, in UTC.
- **Source text:** the matching `CHANGELOG.md` section in `anthropics/claude-code` (shallow clone; the section is the top one; tag `v2.1.335` listed by `git ls-remote --tags`); the tag page was fetched (HTTP 200) for its publish time.
- **Repos considered:** all 17 in `repos.yml` `cron_coverage.fleet`, each read at its remote default-branch head with `git ls-remote` (reached: `_agent-guidance` f48c0a4, `acsi-kit` 58ee292, `adam-agentskills` 19309d4, `adam-agentskills-private` 2982362, `adamdaniel.ai` 005e756, `ai-usage-dashboard` 4ab89a7, `claude-memory-map` 065a078, `claude-plan-usage-estimator` 2ab185f, `cms-platform` 0492875, `fastmail-actions` aa1b071, `jodidaniel.com` d1736c9, `repo-settings` 8f16012, `rss-inator` dc14d12, `security-alerts` d727aa0, `skills-evals` 7da0f00, `verify-actions-lock` 86d5a75, `wsl-automation` 7e7707d), and assessed against the local checkouts with a fleet grep.

No group met the name-the-surface bar. Considered and dropped: cloud sessions loading the plugins and mods in a repository's `.claude/skills`, where a hook reaching out of its plugin's folder with `../` fails (the only fleet repos with `.claude/skills` are `adamdaniel.ai` and `acsi-kit`, whose skills hold no plugin manifest and no hooks); plugins fetched during a headless first start that may not load until a later start (the fleet's headless runs use plugins already installed); and the `/claude-api prompt-audit` improvement (not one of the commands the sweep trigger names).

**Prompt-audit sweep:** none. No bullet changes models, `/doctor`, `/skill-doctor` or how instruction files load on a surface the fleet uses (`_agent-guidance#668` is also still open).

**Issues:** none.

### 2026-12-02 — 2.1.334 through 2.1.334

- **Checked:** 2026-12-02T02:20Z, [release log](https://github.com/anthropics/claude-code/releases)
- **Latest version in the change log:** [v2.1.334](https://github.com/anthropics/claude-code/releases/tag/v2.1.334), published 2026-12-01T22:12Z
- **Window:** v2.1.334 (published 2026-12-01T22:12Z), the first stable release after v2.1.333: 1 release, 283 bullets, none indexed (no group). The publish time is the `datetime` attribute on the tag page, in UTC.
- **Source text:** the matching `CHANGELOG.md` section in `anthropics/claude-code` (shallow clone; the section is the top one; tag `v2.1.334` listed by `git ls-remote --tags`); the tag page was fetched (HTTP 200) for its publish time.
- **Repos considered:** all 17 in `repos.yml` `cron_coverage.fleet`, each read at the head of its local checkout (`_agent-guidance` ecc3aa8, `acsi-kit` 721a4a7, `adam-agentskills` e4f7058, `adam-agentskills-private` 2d4343c, `adamdaniel.ai` 6c4871c, `ai-usage-dashboard` fe8917c, `claude-memory-map` 2d07961, `claude-plan-usage-estimator` 2ab185f, `cms-platform` e1796f5, `fastmail-actions` 07e644b, `jodidaniel.com` e698f9f, `repo-settings` 336e2b2, `rss-inator` 53fb936, `security-alerts` ba77875, `skills-evals` b7be53e, `verify-actions-lock` 86d5a75, `wsl-automation` 50a36fd), and assessed with a fleet grep; none was re-fetched from the remote.

No group met the name-the-surface bar. Considered and dropped: the plugin `SessionStart` hook fix (bullet 2.1.334/12, a plugin whose load finished after the session started now runs its hook, and "a mod on that event can now hear it twice"): `adam-agentskills`' `plugins/adam-anything-anywhere/hooks/fleet-guidance/on-session-start.sh` is a plugin `SessionStart` hook, but its install replaces a block rather than appending, so a second run changes nothing; the nested-brace `paths` fix for rules and skills (2.1.334/100): no fleet `SKILL.md` or rules file has a nested-brace `paths` glob, and the fleet has no `.claude/rules/` file; the `gh api --paginate` fix for cloud sessions (2.1.334/221): no fleet doc claims it fails, and the fleet's `--paginate` notes are about `gh pr list`, which has no such flag; the `/model` search box, `modelPricing` keys, `/autocompact` default and gateway fixes (no fleet file names them); and every `[VSCode]`, `[Claude Code on the web]`, `[Claude Tag]`, `[Code Review]` and Windows-only bullet (the fleet uses the terminal and cloud CLI, and no fleet file depends on the web app's settings screens).

**Prompt-audit sweep:** not requested, because one is already open. Two bullets change what loads on a surface the fleet uses: "Fixed `/cd` not loading the new folder's CLAUDE.md after entering and leaving a worktree" (bullet 2.1.334/35) and "Fixed plugins enabled through `--settings` or user settings not loading on the second start of a new machine, including resumed and background sessions" (bullet 2.1.334/13). A trigger issue, [_agent-guidance#668](https://github.com/Adam-S-Daniel/_agent-guidance/issues/668), is still open, so by step 4a nothing is filed and the sweep is not fired. This run edits no issue it did not create.

**Issues:** none.

### 2026-12-01 — 2.1.333 through 2.1.333

- **Checked:** 2026-12-01T02:15Z, [release log](https://github.com/anthropics/claude-code/releases)
- **Latest version in the change log:** [v2.1.333](https://github.com/anthropics/claude-code/releases/tag/v2.1.333), published 2026-11-30T22:30Z
- **Window:** v2.1.333 (published 2026-11-30T22:30Z), the first stable release after v2.1.332: 1 release, 268 bullets (the 2 in group 1 are indexed). The publish time is the `datetime` attribute on the tag page, in UTC.
- **Source text:** the matching `CHANGELOG.md` section in `anthropics/claude-code` (shallow clone; the section is the top one); the tag page was fetched (HTTP 200) for its publish time.
- **Repos considered:** 16 of the 17 in `repos.yml` `cron_coverage.fleet` read at the head of their local checkout (`_agent-guidance` 793bb31, `acsi-kit` 4fdcd36, `adam-agentskills` e4f7058, `adam-agentskills-private` 2d4343c, `adamdaniel.ai` b2b2b01, `ai-usage-dashboard` 20630bd, `claude-memory-map` 2d07961, `cms-platform` 9383368, `fastmail-actions` a3ec5c9, `jodidaniel.com` 5c870b9, `repo-settings` 336e2b2, `rss-inator` 53fb936, `security-alerts` 57f4940, `skills-evals` b22a699, `verify-actions-lock` 86d5a75, `wsl-automation` 84aa03e), assessed with a fleet grep; none was re-fetched from the remote this run. `claude-plan-usage-estimator`: its remote head `2ab185f` was read with `git ls-remote`, but it has no local checkout and was not grepped, so its claims stay unassessed until a run can attach it.

#### 1. Prompt-audit sweep trigger

- [v2.1.333](https://github.com/anthropics/claude-code/releases/tag/v2.1.333), published 2026-11-30T22:30Z (bullet 2.1.333/96)
  > Fixed rules, skills, commands, agents and output styles with Windows line endings ignoring their header (paths, name) when it held an unquoted colon or glob (anthropics/claude-code#80890)
- [v2.1.333](https://github.com/anthropics/claude-code/releases/tag/v2.1.333), published 2026-11-30T22:30Z (bullet 2.1.333/129)
  > Fixed a plugin skill name running a different skill from one session to the next when two skill folders get the same name, and added a `/plugin` warning that names the folders

**Issues:** [_agent-guidance#668](https://github.com/Adam-S-Daniel/_agent-guidance/issues/668) (no label). The fire workflow's comment, if any, is on the issue.

**Prompt-audit sweep:** requested through group 1. Bullet 2.1.333/96 fixes a header (`paths`, `name`) ignored in a skill or rules file with CRLF line endings, and `cms-platform`'s `skills/admin-config-render/SKILL.md` and `skills/editorial-label-audit/SKILL.md` have unquoted globs in their descriptions. Bullet 2.1.333/129 fixes which skill runs when two plugin skill folders share a name. Considered and not counted: 2.1.333/0 (`/code-review` now follows a root `REVIEW.md`; no fleet repo has one), 2.1.333/175 (compaction no longer re-attaches uploaded files and saved tool results; not an instruction file), 2.1.333/130 (tool descriptions refresh on compaction and `/clear`; not an instruction file), and the mod, built-in plugin and spinner changes (the fleet loads no mod; `spinnerVerbs` still shows). No `Prompt-audit sweep trigger:` issue was open at the start of the run ([_agent-guidance#639](https://github.com/Adam-S-Daniel/_agent-guidance/issues/639) is closed).

No other group met the name-the-surface bar. Considered and dropped: the `--allowedTools` and `--tools` launch change (every fleet call passes one value, such as `--tools ""` or a comma list; `skills-evals`' `removal_review.py` and `retire_skill.py` pass one string); the `claude -p` piped-output wait and the SDK background-command change with `keep_alive` lines (no fleet parser reads stream-json beyond the init event); the `asyncRewake`, `SessionEnd` and `FileChanged` hook fixes (no fleet settings file names them); the plugin marketplace concurrency, optional-dependency and zip-plugin fixes (no fleet doc claims how many sessions may update at once); the Artifact upload limit and the REVIEW.md, PowerShell, memory, CPU and freeze fixes (no fleet doc names them); and all the `[VSCode]`, Windows-only, macOS-only, Bedrock and desktop-app bullets (the fleet uses the terminal and cloud CLI).

### 2026-11-25 — 2.1.332 through 2.1.332

- **Checked:** 2026-11-25T02:15Z, [release log](https://github.com/anthropics/claude-code/releases)
- **Latest version in the change log:** [v2.1.332](https://github.com/anthropics/claude-code/releases/tag/v2.1.332), published 2026-11-25T01:32Z
- **Window:** v2.1.332 (published 2026-11-25T01:32Z), the first stable release after v2.1.331: 1 release, 150 bullets (the 1 in group 1 is indexed). The publish time is the `datetime` attribute on the tag page, in UTC.
- **Source text:** the matching `CHANGELOG.md` section in `anthropics/claude-code` (shallow clone; the section is the top one); the tag page was fetched (HTTP 200) for its publish time.
- **Repos considered:** 16 of the 17 in `repos.yml` `cron_coverage.fleet` read at the head of their local checkout (`_agent-guidance` a8b1b8d, `acsi-kit` b7d3dfc, `adam-agentskills` eeeb02f, `adam-agentskills-private` 5ff1765, `adamdaniel.ai` 9d706e6, `ai-usage-dashboard` 42d25cd, `claude-memory-map` 8df34c3, `cms-platform` 76bfec9, `fastmail-actions` c115644, `jodidaniel.com` 50caef0, `repo-settings` c7a30e6, `rss-inator` 1c61886, `security-alerts` 125d3d1, `skills-evals` 4dcf6db, `verify-actions-lock` 03ef6b9, `wsl-automation` 3ef89b4), assessed with a fleet grep; none was re-fetched from the remote this run. `claude-plan-usage-estimator` is new to the list: its remote head `cce1ca1` was read with `git ls-remote`, but it has no local checkout and was not grepped, so its claims stay unassessed until the next run.

#### 1. Prompt-audit sweep trigger

- [v2.1.332](https://github.com/anthropics/claude-code/releases/tag/v2.1.332), published 2026-11-25T01:32Z (bullet 2.1.332/21)
  > Fixed CLAUDE.md and rules files being sent to the model a second time, in most cases, after a session moves into a worktree under `.claude/worktrees` with EnterWorktree or is resumed there

**Issues:** [_agent-guidance#639](https://github.com/Adam-S-Daniel/_agent-guidance/issues/639) (no label). The fire workflow's comment, if any, is on the issue.

**Prompt-audit sweep:** requested through group 1. Bullet 2.1.332/21 changes how instruction files load in a worktree session, and the fleet guidance puts each independent coding session in a worktree under `.claude/worktrees/`. Considered and not counted: 2.1.332/0 (skills from MCP servers, an additive beta; no fleet repo configures an MCP skill), the `sonnet`/`opus` alias and default-model changes (Bedrock Mantle, Google Cloud's Agent Platform and Foundry only; the fleet uses the terminal and cloud CLI), and the reserved `computer-use` skill name (Macs with computer use on; no fleet skill has that name). No `Prompt-audit sweep trigger:` issue was open at the start of the run ([_agent-guidance#631](https://github.com/Adam-S-Daniel/_agent-guidance/issues/631) is closed).

No other group met the name-the-surface bar. Considered and dropped: the new `PreSkillShellCommand` hook event (no fleet settings file names it); the `CLAUDE_CODE_OAUTH_TOKEN` prefix note for self-hosted runners (the fleet's only `oat01` mentions are a federation-token comment and fake test values in `skills-evals`, masked whole; no scrubber matches the prefix); the OpenTelemetry `service.name` and `tool_input` changes (no fleet file sets either); the hook, MCP and compaction freeze fixes (no doc claim names them); and all the `[VSCode]`, Windows-only and desktop-app bullets (the fleet uses the terminal and cloud CLI).

### 2026-11-24 — 2.1.331 through 2.1.331

- **Checked:** 2026-11-24T02:20Z, [release log](https://github.com/anthropics/claude-code/releases)
- **Latest version in the change log:** [v2.1.331](https://github.com/anthropics/claude-code/releases/tag/v2.1.331), published 2026-11-23T21:34Z
- **Window:** v2.1.331 (published 2026-11-23T21:34Z), the first stable release after v2.1.330: 1 release, 135 bullets (the 1 in group 1 is indexed). The publish time is the `datetime` attribute on the tag page, in UTC.
- **Source text:** the matching `CHANGELOG.md` section in `anthropics/claude-code` (shallow clone; the section is the top one); the tag page was fetched (HTTP 200) for its publish time.
- **Repos considered:** all 16 in `repos.yml` `cron_coverage.fleet`, each read at the head of its local checkout (`_agent-guidance` 265e16f, `acsi-kit` b7d3dfc, `adam-agentskills` eeeb02f, `adam-agentskills-private` 5ff1765, `adamdaniel.ai` a7457fa, `ai-usage-dashboard` 42d25cd, `claude-memory-map` 8df34c3, `cms-platform` de728f4, `fastmail-actions` c115644, `jodidaniel.com` c77cd16, `repo-settings` c7a30e6, `rss-inator` 1c61886, `security-alerts` 125d3d1, `skills-evals` 4dcf6db, `verify-actions-lock` 03ef6b9, `wsl-automation` 3ef89b4), and assessed with a fleet grep; none was re-fetched from the remote this run.

#### 1. Prompt-audit sweep trigger

- [v2.1.331](https://github.com/anthropics/claude-code/releases/tag/v2.1.331), published 2026-11-23T21:34Z (bullet 2.1.331/23)
  > Fixed an interrupted or failed plugin update leaving a partial plugin folder that later loaded with skills or other components missing (anthropics/claude-code#102186)

**Issues:** [_agent-guidance#631](https://github.com/Adam-S-Daniel/_agent-guidance/issues/631) (no label). The fire workflow's comment, if any, is on the issue.

**Prompt-audit sweep:** requested through group 1. Bullet 2.1.331/23 changes what loads on a surface the fleet uses (plugins), as the 2.1.326/325 fix did. Considered and not counted: 2.1.331/7 (`optionalDependencies` in plugin manifests, an additive field no fleet manifest sets), 2.1.331/2 (`claude doctor` gains an API connectivity section, which does not change its instruction-file checks) and 2.1.331/55 (managed `extraKnownMarketplaces` will auto-update by default from November 30, 2026; `adam-agentskills`' `setup.sh` writes the key to user settings, not managed settings). No `Prompt-audit sweep trigger:` issue was open at the start of the run ([_agent-guidance#596](https://github.com/Adam-S-Daniel/_agent-guidance/issues/596) is closed).

No other group met the name-the-surface bar. Considered and dropped: the Code Mode additions and fixes and the `gen_ai.*` trace span fields (no fleet file uses them); the PushNotification headless-run fix (only a stored 2.1.231 fixture in `skills-evals` names the tool); `PermissionDenied` hook `retry` wording and `PermissionRequest` `Skill(name:*)` saving (no fleet hook uses either); the Workflow agent shell cleanup; and all the `[VSCode]` and Windows-only bullets (the fleet uses the terminal and cloud CLI).

### 2026-11-21 — 2.1.330 through 2.1.330

- **Checked:** 2026-11-21T02:10Z, [release log](https://github.com/anthropics/claude-code/releases)
- **Latest version in the change log:** [v2.1.330](https://github.com/anthropics/claude-code/releases/tag/v2.1.330), published 2026-11-20T22:32Z
- **Window:** v2.1.330 (published 2026-11-20T22:32Z), the first stable release after v2.1.329: 1 release, 142 bullets, none indexed (no group). The publish time is the `datetime` attribute on the tag page, in UTC.
- **Source text:** the matching `CHANGELOG.md` section in `anthropics/claude-code` (shallow clone; tag `v2.1.330` listed by `git ls-remote --tags`); the tag page was fetched (HTTP 200) for its publish time.
- **Repos considered:** all 18 checkouts under the session's home directory were read at their local heads (`_agent-guidance` 4a62a5d, `acsi-kit` 1e2cab5, `adam-agentskills` e3ff82a, `adam-agentskills-private` fefac11, `adamdaniel.ai` f8183a6, `ai-usage-dashboard` 7ecc977, `claude-memory-map` d5df08d, `cms-platform` ac60a53, `fastmail-actions` 0c4de45, `jodidaniel.com` 9aba856, `repo-settings` 67b9d10, `rss-inator` 59d75b4, `security-alerts` 5e07282, `skills-evals` 3418eda, `verify-actions-lock` edf92cb, `wsl-automation` f91e279; the two vendor repos `claude-code` and `codex` are also checked out and not assessed). `repos.yml` `cron_coverage.fleet` was not re-read this run.

No group met the name-the-surface bar. A grep of the fleet for `--continue`, `deniedMcpServers`, `opusplan`, `forceLoginOrgUUID`, `claude plugin install`, `ExitWorktree`, `bashEditDiffEnabled`, `SELF_HOSTED_RUNNER` and `CLAUDE_CODE_SIMPLE_SYSTEM_PROMPT` found only the `skills-bootstrap` hooks' `claude plugin install` calls, which 2.1.330 extends with extra `--json` fields and a concurrency fix without changing what they call, and vendor example files. Nothing in the fleet depends on a changed behavior.

**Prompt-audit sweep:** not requested, because one is already open. One bullet changes what loads: "Fixed link reference definitions being dropped from CLAUDE.md and memory files that contain an HTML comment" (bullet 2.1.330/52). A trigger issue, [_agent-guidance#596](https://github.com/Adam-S-Daniel/_agent-guidance/issues/596), is still open, so by step 4a nothing is filed and the sweep is not fired. This run edits no issue it did not create.

**Issues:** none.

### 2026-11-20 — 2.1.329 through 2.1.329

- **Checked:** 2026-11-20T02:10Z, [release log](https://github.com/anthropics/claude-code/releases)
- **Latest version in the change log:** [v2.1.329](https://github.com/anthropics/claude-code/releases/tag/v2.1.329), published 2026-11-19T22:14Z
- **Window:** v2.1.329 (published 2026-11-19T22:14Z), the first stable release after v2.1.328: 1 release, 130 bullets, none indexed (no group). The publish time is the `datetime` attribute on the tag page, in UTC.
- **Source text:** the matching `CHANGELOG.md` section in `anthropics/claude-code` (shallow clone; tag `v2.1.329` listed by `git ls-remote --tags`); the tag page was fetched (HTTP 200) for its publish time.
- **Repos considered:** all 16 in `repos.yml` `cron_coverage.fleet`, each read at the head of its local checkout (`_agent-guidance` 9a27ea9, `acsi-kit` d7bfd93, `adam-agentskills` dadc729, `adam-agentskills-private` 0b5f605, `adamdaniel.ai` faf8f91, `ai-usage-dashboard` e775dcc, `claude-memory-map` e900083, `cms-platform` d5541bb, `fastmail-actions` 18c7705, `jodidaniel.com` e81aa63, `repo-settings` b2b6ec9, `rss-inator` 019626e, `security-alerts` 26e008a, `skills-evals` ef9b2ac, `verify-actions-lock` 9fb13df, `wsl-automation` b3adb1e).

No group met the name-the-surface bar. A grep of the fleet for `background_tasks`, `Code Mode`, `/code-review`, `Plugin directory does not exist`, `CLAUDE_CODE_MAX_OUTPUT_TOKENS`, `--add-dir` and saved scheduled tasks found no file that depends on a changed behavior: no fleet hook reads `background_tasks`; no fleet file sets `CLAUDE_CODE_MAX_OUTPUT_TOKENS` (the removed `max_tokens` retry is for gateways); the `/code-review` changes touch only a skill the fleet names as a reviewer role; the scheduled-task change is for tasks saved in a session, not the claude.ai routines the fleet uses; and the `claude.ai`-synced plugin hook fix is for macOS, which no fleet machine runs. The `keeper` resume path in `wsl-automation` (`claude --bg --resume`) is not changed by the background-agent resume fix, which is about a stop racing a resume.

**Prompt-audit sweep:** not requested, because one is already open. Two bullets change what loads: "Fixed a new skills, commands or agents folder being missed when `--add-dir` names the working directory or Claude Code starts in the home folder" (bullet 2.1.329/39; bullet 2.1.329/90, "Improved cloud sessions to retry plugins that failed to download at startup", also changes what loads). A trigger issue, [_agent-guidance#596](https://github.com/Adam-S-Daniel/_agent-guidance/issues/596), is still open, so by step 4a nothing is filed and the sweep is not fired; the owner or the sweep can fold the new bullet into that issue's check. This run edits no issue it did not create.

**Issues:** none.

### 2026-11-19 — 2.1.328 through 2.1.328

- **Checked:** 2026-11-19T02:20Z, [release log](https://github.com/anthropics/claude-code/releases)
- **Latest version in the change log:** [v2.1.328](https://github.com/anthropics/claude-code/releases/tag/v2.1.328), published 2026-11-19T01:14Z
- **Window:** v2.1.328 (published 2026-11-19T01:14Z), the first stable release after v2.1.327: 1 release, 190 bullets, none indexed (no group). The publish time is the `datetime` attribute on the tag page, in UTC.
- **Source text:** the matching `CHANGELOG.md` section in `anthropics/claude-code` (shallow clone; tag `v2.1.328` listed by `git ls-remote --tags`); the tag page was fetched (HTTP 200) for its publish time.
- **Repos considered:** all 16 in `repos.yml` `cron_coverage.fleet`, each read at the head of its local checkout (`_agent-guidance 239eaef, `acsi-kit` b954d54, `adam-agentskills` 72e900f, `adam-agentskills-private` 109ce02, `adamdaniel.ai` 1c075d9, `ai-usage-dashboard` f4a1f7a, `claude-memory-map` 0f9a642, `cms-platform` e35791b, `fastmail-actions` 7c121ba, `jodidaniel.com` f0597b0, `repo-settings` 0af9a50, `rss-inator` d2a555e, `security-alerts` e2a410c, `skills-evals` 2e5a515, `verify-actions-lock` 02bd2ce, `wsl-automation` e8f5494`).

No group met the name-the-surface bar. A grep of the fleet for `/code-review`, `onFailure`, `mcp_tool`, `deniedMcpServers`, `PermissionRequest`, `PostToolUse`, `CLAUDE_CODE_FORK_SUBAGENT`, `CLAUDE_STREAM_IDLE_TIMEOUT`, `OTEL_` and `--permission-mode` found no dependence on a changed behavior: the `PostToolUse` hooks are plugin hooks, and the change is to managed ones; the `--permission-mode auto` calls (`wsl-automation` memory curation, `skills-evals` harness) run on the Anthropic API, while the auto-mode additions and fixes are for third-party providers; `skills-evals/HANDOFF.md` only names `/code-review` as a reviewer role, and the report format change (bugs and CLAUDE.md violations only, findings marked Important, Pre-existing or Nit) contradicts nothing it says. The new `/status` and `claude doctor` OpenTelemetry notice adds a warning and does not change `/doctor`'s checks of instruction files, so the prompt-audit sweep was not triggered (no bullet adds a model, changes the default model or an alias, or changes how instruction files, skills or memory load on a surface the fleet uses; the skill and hook-context fix is for Code Mode).

**Issues:** none.

### 2026-11-18 — 2.1.327 through 2.1.327

- **Checked:** 2026-11-18T02:20Z, [release log](https://github.com/anthropics/claude-code/releases)
- **Latest version in the change log:** [v2.1.327](https://github.com/anthropics/claude-code/releases/tag/v2.1.327), published 2026-11-17T23:17Z
- **Window:** v2.1.327 (published 2026-11-17T23:17Z), the first stable release after v2.1.326: 1 release, 173 bullets (the 2 in groups 1 and 2 are indexed). The publish time is the `datetime` attribute on the tag page, in UTC.
- **Source text:** the matching `CHANGELOG.md` section in `anthropics/claude-code` (shallow clone; tag `v2.1.327` listed by `git ls-remote --tags`); the tag page was fetched (HTTP 200) for its publish time and its opening bullets matched the clone.
- **Repos considered:** all 16 in `repos.yml` `cron_coverage.fleet`, each read at the head of its local checkout (`_agent-guidance` af7cbb8, `acsi-kit` 7e8042d, `adam-agentskills` 0370ab7, `adam-agentskills-private` e92225e, `adamdaniel.ai` e4e8f34, `ai-usage-dashboard` 8374f1a, `claude-memory-map` 8fe887a, `cms-platform` a8f8c4c, `fastmail-actions` 34f6c49, `jodidaniel.com` 7610d3b, `repo-settings` 86b8a51, `rss-inator` 416e320, `security-alerts` 732082f, `skills-evals` 21cf8d7, `verify-actions-lock` 563524b, `wsl-automation` ea9a6d8), and assessed with a fleet grep; none was re-fetched from the remote this run.

#### 1. Auto mode: the classifier fallback goes away

- [v2.1.327](https://github.com/anthropics/claude-code/releases/tag/v2.1.327), published 2026-11-17T23:17Z (bullet 2.1.327/137)
  > Changed auto mode's notice about falling back to billed classifier requests to say that an upcoming release removes the fallback; each action it would have checked will be asked about or denied

**Issues:** [skills-evals#1091](https://github.com/Adam-S-Daniel/skills-evals/issues/1091), [wsl-automation#123](https://github.com/Adam-S-Daniel/wsl-automation/issues/123).

#### 2. Prompt-audit sweep trigger

- [v2.1.327](https://github.com/anthropics/claude-code/releases/tag/v2.1.327), published 2026-11-17T23:17Z (bullet 2.1.327/70)
  > Fixed `claudeMdExcludes` patterns on Windows not matching a path whose drive letter is written in the other case

**Issues:** [_agent-guidance#596](https://github.com/Adam-S-Daniel/_agent-guidance/issues/596) (no label). The fire workflow's comment, if any, is on the issue.

**Prompt-audit sweep:** requested through group 2. Bullet 2.1.327/70 (`claudeMdExcludes` patterns on Windows failed to match when the drive letter's case differed) changes what loads on a surface the fleet uses (the Windows terminal CLI), as 2.1.311/312 fixes did. Considered and not counted: 2.1.327/30 and 2.1.327/31 (plugin and `--agents` agents dropped; no fleet plugin ships an `agents/` folder), 2.1.327/87 (the `/` menu listing a row for each skill of the same name, a display fix) and 2.1.327/3 (`/status` lists broken skill and agent files, display only). The 2026-11-17 trigger issue, [_agent-guidance#590](https://github.com/Adam-S-Daniel/_agent-guidance/issues/590), is closed, so no `Prompt-audit sweep trigger:` issue was open at the start of the run.

No other group met the name-the-surface bar. Considered and dropped: the auto-mode change to ignore allow rules that run any package (no fleet file sets such a rule; `skills-evals` only validates the key's type); the PowerShell tool ask and the Bash long-variable denial (the `skills-evals` PowerShell fixtures use a stand-in `bin/pwsh` through Bash, and `wsl-automation`'s memory curation runs bash); the path and symlink checks and `blockReadsOutsideWorkingDirectories` changes (`claude-memory-map` and `skills-evals` document the setting but none depends on which paths count as inside); `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC` in cloud sessions (`skills-evals` sets it only in its model-alias probe's scrubbed local environment); the `ExitWorktree` ask (no fleet routine or script calls it); the prompt-history change for `claude --bg` launches (`wsl-automation`'s keeper resumes with `claude --bg --resume`, and the change is to history only); `claude mcp add` and `.mcp.json` changes (no fleet repo carries a project `.mcp.json`); the artifact approval changes (no fleet routine publishes an artifact unattended); and the VS Code, Windows start-up and terminal display items.

### 2026-11-17 — 2.1.326 through 2.1.326

- **Checked:** 2026-11-17T02:09Z, [release log](https://github.com/anthropics/claude-code/releases)
- **Latest version in the change log:** [v2.1.326](https://github.com/anthropics/claude-code/releases/tag/v2.1.326), published 2026-11-16T22:11Z
- **Window:** v2.1.326 (published 2026-11-16T22:11Z), the first stable release after v2.1.325: 1 release, 367 bullets (the 11 in groups 1 to 4 are indexed). The publish time is the `datetime` attribute on the tag page, in UTC.
- **Source text:** the matching `CHANGELOG.md` section in `anthropics/claude-code` (shallow clone; tag `v2.1.326` listed by `git ls-remote --tags`); the tag page was fetched (HTTP 200) for its publish time and its opening and a mid-section bullet matched the clone.
- **Repos considered:** all 16 in `repos.yml` `cron_coverage.fleet`, each read at the head of its local checkout (`_agent-guidance` 64a78b7, `acsi-kit` 0f46394, `adam-agentskills` 0370ab7, `adam-agentskills-private` 492d995, `adamdaniel.ai` 99cf30c, `ai-usage-dashboard` 8374f1a, `claude-memory-map` 1e61380, `cms-platform` 3bf0193, `fastmail-actions` 34f6c49, `jodidaniel.com` 7610d3b, `repo-settings` 5eb0115, `rss-inator` 416e320, `security-alerts` 732082f, `skills-evals` 680af7d, `verify-actions-lock` 563524b, `wsl-automation` 9b8e990), and assessed with a fleet grep; none was re-fetched from the remote this run.

#### 1. Bash sandbox and auto mode tighten; unexpected `.git` entries set aside

- [v2.1.326](https://github.com/anthropics/claude-code/releases/tag/v2.1.326), published 2026-11-16T22:11Z (bullet 2.1.326/230)
  > Improved Bash permission checks: some commands now ask first, or are refused where no one can answer
- [v2.1.326](https://github.com/anthropics/claude-code/releases/tag/v2.1.326), published 2026-11-16T22:11Z (bullet 2.1.326/293)
  > Changed auto mode to stop some shell commands that ran before
- [v2.1.326](https://github.com/anthropics/claude-code/releases/tag/v2.1.326), published 2026-11-16T22:11Z (bullet 2.1.326/298)
  > Changed the Bash sandbox to keep its state in some cases during a session, until you run `/sandbox` or `/cd`; Bash may ask first
- [v2.1.326](https://github.com/anthropics/claude-code/releases/tag/v2.1.326), published 2026-11-16T22:11Z (bullet 2.1.326/299)
  > Changed sandboxed commands on macOS, Linux and WSL to no longer write to some sensitive home folders by default; some can be allowed with `sandbox.filesystem.allowWrite` in user or managed settings
- [v2.1.326](https://github.com/anthropics/claude-code/releases/tag/v2.1.326), published 2026-11-16T22:11Z (bullet 2.1.326/300)
  > Changed the Bash sandbox to set aside unexpected entries in a repository's `.git` folder after a command
- [v2.1.326](https://github.com/anthropics/claude-code/releases/tag/v2.1.326), published 2026-11-16T22:11Z (bullet 2.1.326/319)
  > Changed auto mode to ignore some wildcard shell allow rules, such as ones that name no program or that start with `$HOME`, so the safety check decides those commands

**Issues:** [skills-evals#1082](https://github.com/Adam-S-Daniel/skills-evals/issues/1082).

#### 2. Background session resume and Remote Control idle status

- [v2.1.326](https://github.com/anthropics/claude-code/releases/tag/v2.1.326), published 2026-11-16T22:11Z (bullet 2.1.326/32)
  > Fixed a background session being killed and its request lost when you opened, stopped or removed the older session whose conversation it had resumed
- [v2.1.326](https://github.com/anthropics/claude-code/releases/tag/v2.1.326), published 2026-11-16T22:11Z (bullet 2.1.326/92)
  > Remote Control: Fixed terminal sessions showing as idle on your phone while background subagents were still running; Stop on your phone or the web now ends them together with the turn

**Issues:** [wsl-automation#119](https://github.com/Adam-S-Daniel/wsl-automation/issues/119).

#### 3. Hook `"decision": "block"` holds in more cases

- [v2.1.326](https://github.com/anthropics/claude-code/releases/tag/v2.1.326), published 2026-11-16T22:11Z (bullet 2.1.326/295)
  > Changed a hook's `"decision": "block"` to hold in more cases, so a hook that always prints one may start blocking calls

**Issues:** [_agent-guidance#589](https://github.com/Adam-S-Daniel/_agent-guidance/issues/589).

#### 4. Prompt-audit sweep trigger

- [v2.1.326](https://github.com/anthropics/claude-code/releases/tag/v2.1.326), published 2026-11-16T22:11Z (bullet 2.1.326/128)
  > Fixed a first skill, command or agent created during a session not being found right away
- [v2.1.326](https://github.com/anthropics/claude-code/releases/tag/v2.1.326), published 2026-11-16T22:11Z (bullet 2.1.326/325)
  > Changed enabled plugins that were refused for a malformed `plugin.json` display field: they now load, with their hooks and MCP servers; administrators should check the plugins they deploy

**Issues:** [_agent-guidance#590](https://github.com/Adam-S-Daniel/_agent-guidance/issues/590) (no label). The fire workflow's comment, if any, is on the issue.

**Prompt-audit sweep:** requested through group 4. Bullets 2.1.326/128 (a first skill, command or agent created during a session was not found right away) and 2.1.326/325 (enabled plugins refused for a malformed `plugin.json` display field now load) change what loads on surfaces the fleet uses, as 2.1.321/18 did. Considered and not counted: 2.1.326/259 (`/doctor` shares findings as it works, which changes its progress display only) and 2.1.326/4 (a note when a malformed `plugin.json` field is ignored, display only). No `Prompt-audit sweep trigger:` issue was open at the start of the run.

No other group met the name-the-surface bar. Considered and dropped: the hook `updatedInput` and exit 127 changes (no fleet hook rewrites tool input or exits 127 by design); the `allowedHttpHookUrls` and `httpHookAllowedEnvVars` change and the HTTP hook header change (no fleet file sets either); the stricter `PATH` for worktree creation and `/teleport` (no fleet repo declares a git `filter=` driver in `.gitattributes`); the worktree-isolated subagent git refusals and `ExitWorktree` change (no fleet routine or script spawns an isolated subagent); the refusal to write Claude Code's sign-in files (`ai-usage-dashboard`'s collector only reads `~/.claude/.credentials.json`); the `--bg --await-initialize` refusal and the `--bare` background change (`wsl-automation` passes neither); the Remote Control CONNECT-tunnel change and the `--verbose` debug-log move (the keeper passes neither a proxy nor `--verbose` to `claude rc`); and the `claude plugin` output marks and wording (piped and `--json` output keep their forms, and no fleet script parses the terminal text). Codex: no stable release after 0.169.0 (page 1 holds 0.169.0 and 0.171.0 alphas only). The open discrepancy about repo skills after `cd` is not fixed by this release.

### 2026-11-14 — 2.1.325 through 2.1.325

- **Checked:** 2026-11-14T02:15Z, [release log](https://github.com/anthropics/claude-code/releases)
- **Latest version in the change log:** [v2.1.325](https://github.com/anthropics/claude-code/releases/tag/v2.1.325), published 2026-11-13T20:40Z
- **Window:** v2.1.325 (published 2026-11-13T20:40Z), the first stable release after v2.1.323 (no tag or changelog section exists for 2.1.324, so it is skipped as a gap): 1 release, 139 bullets (the 3 in groups 1 and 2 are indexed). The publish time is the `datetime` attribute on the tag page, in UTC.
- **Source text:** the matching `CHANGELOG.md` section in `anthropics/claude-code` (shallow clone; tag `v2.1.325` listed by `git ls-remote --tags`); the tag page was fetched (HTTP 200) for its publish time and its opening bullets matched the clone.
- **Repos considered:** all 16 in `repos.yml` `cron_coverage.fleet`; this run did not re-read their heads and relied on local checkouts, so none is newly assessed beyond a fleet grep.

#### 1. Sandboxed Bash no longer auto-allowed by default

- [v2.1.325](https://github.com/anthropics/claude-code/releases/tag/v2.1.325), published 2026-11-13T20:40Z (bullet 2.1.325/95)
  > Changed sandboxed Bash commands to follow the normal permission flow by default; set `sandbox.autoAllowBashIfSandboxed: true` to keep running them without prompts
- [v2.1.325](https://github.com/anthropics/claude-code/releases/tag/v2.1.325), published 2026-11-13T20:40Z (bullet 2.1.325/96)
  > Changed managed settings that turn the sandbox on: to keep commands running without prompts, set `sandbox.autoAllowBashIfSandboxed: true` in your highest-ranking managed source

**Issues:** [skills-evals#1023](https://github.com/Adam-S-Daniel/skills-evals/issues/1023).

#### 2. Cloud sessions start despite `sandbox.failIfUnavailable`

- [v2.1.325](https://github.com/anthropics/claude-code/releases/tag/v2.1.325), published 2026-11-13T20:40Z (bullet 2.1.325/116)
  > Changed Claude Code on the web, cloud scheduled tasks and Cowork cloud sessions to start despite `sandbox.failIfUnavailable`: the hosted container has no command sandbox

**Issues:** [skills-evals#1024](https://github.com/Adam-S-Daniel/skills-evals/issues/1024).

**Prompt-audit sweep:** not requested. No bullet changes models, `/doctor` or how an instruction file loads on a surface the fleet uses (the nested skill loading change is for `--plugin-dir` plugins, which no fleet file passes), and the earlier trigger issue [_agent-guidance#501](https://github.com/Adam-S-Daniel/_agent-guidance/issues/501) is still open, so none would be filed in any case (step 4a).

No other group met the name-the-surface bar. Considered and dropped: scheduled tasks and `/loop` asking before running a skill that declares `allowed-tools` or hooks (the only such skills, in `adam-agentskills`' `adam-non-coding-local` plugin, are run by hand, not scheduled); read-only git commands asking in a repository outside the project (`wsl-automation`'s `run-memory-curation.sh` already names its extra folder with `--add-dir`); the marketplace `ref` change (no fleet marketplace pins a commit); the `pluginDigests`, `prependPlugins` and `appendPlugins` entries (no fleet use); the saved `sonnet[1m]` fix (no fleet setting holds it); and the `ALL_PROXY` CONNECT change (`skills-evals` only forwards the variable). Codex: no stable release after 0.169.0 (page 1 holds 0.169.0 and 0.170.0 and 0.171.0 alphas). The open discrepancy about repo skills after `cd` is not fixed by this release.

### 2026-11-13 — 2.1.322 through 2.1.323

- **Checked:** 2026-11-13T17:40Z, [release log](https://github.com/anthropics/claude-code/releases)
- **Latest version in the change log:** [v2.1.323](https://github.com/anthropics/claude-code/releases/tag/v2.1.323), published 2026-11-12T22:12Z
- **Window:** v2.1.322 (published 2026-11-10T02:29Z) and v2.1.323 (published 2026-11-12T22:12Z), the first stable releases after v2.1.321: 2 releases, 295 bullets (the 2 in group 1 are indexed). Publish times are the `datetime` attributes on the tag pages, in UTC.
- **Source text:** the matching `CHANGELOG.md` sections in `anthropics/claude-code` (shallow clone; tags `v2.1.322` and `v2.1.323` listed by `git ls-remote --tags`); both tag pages were fetched (HTTP 200) for their publish times.
- **Repos considered:** all 14 in `repos.yml` `cron_coverage.fleet`; this run did not re-read their heads and relied on local checkouts, so none is newly assessed beyond a fleet grep.

#### 1. subagentStatusLine removed, plugin agent setting deprecated

- [v2.1.323](https://github.com/anthropics/claude-code/releases/tag/v2.1.323), published 2026-11-12T22:12Z (bullet 2.1.323/246)
  > Removed the `subagentStatusLine` setting: subagent rows always use the default look, and settings files that still hold the key load as before
- [v2.1.323](https://github.com/anthropics/claude-code/releases/tag/v2.1.323), published 2026-11-12T22:12Z (bullet 2.1.323/247)
  > Deprecated a plugin's `agent` setting: it still applies, and now warns at startup, in `claude plugin list` and in `claude plugin validate`

**Issues:** [adam-agentskills#155](https://github.com/Adam-S-Daniel/adam-agentskills/issues/155).

**Prompt-audit sweep:** not requested. Bullets 2.1.323/72 (plugins with `defaultEnabled: false` staying off in a claude.ai cloud session) and 2.1.323/86 (plugins with a version list in `enabledPlugins` staying off with no message) touch plugin loading, but the sweep trigger issue [_agent-guidance#501](https://github.com/Adam-S-Daniel/_agent-guidance/issues/501) is still open, so no second one is filed (step 4a).

No other group met the name-the-surface bar. Considered and dropped: the `engines["claude-code"]` plugin manifest key, the Bash sandbox change that makes `git worktree add` read-only (no fleet script runs it in a sandbox), the `CLAUDE_CODE_SUBPROCESS_ENV_SCRUB` and `CLAUDE_AUTOCOMPACT_PCT_OVERRIDE` entries (no fleet use), and 2.1.322 (one bullet, Vertex fast mode). The open discrepancy about repo skills after `cd` is not fixed by either release.

### 2026-11-10 — 2.1.321 through 2.1.321

- **Checked:** 2026-11-10T02:30Z, [release log](https://github.com/anthropics/claude-code/releases)
- **Latest version in the change log:** [v2.1.321](https://github.com/anthropics/claude-code/releases/tag/v2.1.321), published 2026-11-09T19:22Z
- **Window:** v2.1.321 (published 2026-11-09T19:22Z), the first stable release after v2.1.319 (no tag or changelog section exists for 2.1.320, so it is skipped as a gap): 1 release, 118 bullets (the 4 in group 1 are indexed). The publish time is the `datetime` attribute on the tag page, in UTC.
- **Source text:** the matching `CHANGELOG.md` section in `anthropics/claude-code` (shallow clone; tag `v2.1.321` listed by `git ls-remote --tags`); the tag page was fetched (HTTP 200) for its publish time.
- **Repos considered:** all 14 in `repos.yml` `cron_coverage.fleet`; this run did not re-read their heads and relied on local checkouts, so none is newly assessed beyond a fleet grep.

#### 1. Prompt-audit sweep trigger

- [v2.1.321](https://github.com/anthropics/claude-code/releases/tag/v2.1.321), published 2026-11-09T19:22Z (bullet 2.1.321/0)
  > Added Claude Fable 5.2 (`claude-fable-5-2`), now the default Fable model — 1M context, $8/$40 per Mtok with $0.20/Mtok cache reads
- [v2.1.321](https://github.com/anthropics/claude-code/releases/tag/v2.1.321), published 2026-11-09T19:22Z (bullet 2.1.321/18)
  > Fixed project skills, commands and agents staying missing after their folder was removed and came back mid-session, such as with `git stash`, including after entering a worktree
- [v2.1.321](https://github.com/anthropics/claude-code/releases/tag/v2.1.321), published 2026-11-09T19:22Z (bullet 2.1.321/95)
  > Changed saved Fable 5.1 model picks to move to `fable`: on Pro and Max plans at once, on Team and Enterprise plans once your organization allows it; use `/model claude-fable-5-1` to switch back
- [v2.1.321](https://github.com/anthropics/claude-code/releases/tag/v2.1.321), published 2026-11-09T19:22Z (bullet 2.1.321/97)
  > Changed nested skill loading: `.claude/skills` folders inside `~/.claude/plugins` no longer load when Claude works on files there

**Issues:** [_agent-guidance#501](https://github.com/Adam-S-Daniel/_agent-guidance/issues/501) (no label). No earlier trigger issue was open.

No other group met the name-the-surface bar. Codex: no stable release after 0.167.0 (page 1 holds 0.167.0 and alphas only). The open discrepancy about repo skills after `cd` into a nested repo is not fixed by this release: the nearest bullet names a skills folder that is removed and returns mid-session, not `cd`.

### 2026-11-07 — 2.1.319 through 2.1.319

- **Checked:** 2026-11-07T02:20Z, [release log](https://github.com/anthropics/claude-code/releases)
- **Latest version in the change log:** [v2.1.319](https://github.com/anthropics/claude-code/releases/tag/v2.1.319), published 2026-11-06T17:04Z
- **Window:** v2.1.319 (published 2026-11-06T17:04Z), the first stable release after v2.1.318: 1 release, 146 bullets (only the one in group 1 is indexed). The publish time is the `datetime` attribute on the tag page, in UTC.
- **Source text:** the matching `CHANGELOG.md` section in `anthropics/claude-code` (clone checked out at tag `v2.1.319`, listed by `git ls-remote --tags`); the tag page was fetched (HTTP 200) for its publish time.
- **Repos considered:** all 14 in `repos.yml` `cron_coverage.fleet`; this run did not re-read their heads and relied on local checkouts, so none is newly assessed beyond a fleet grep.

#### 1. Prompt-audit sweep trigger

- [v2.1.319](https://github.com/anthropics/claude-code/releases/tag/v2.1.319), published 2026-11-06T17:04Z (bullet 2.1.319/113)
  > Changed nested skill loading: with the Bash sandbox on, skills in `.claude/skills` folders below the starting folder load only if you start Claude Code there or `/cd` there

**Issues:** [_agent-guidance#459](https://github.com/Adam-S-Daniel/_agent-guidance/issues/459) (no label). The fire workflow commented that the fire URL or bearer is not configured, so nothing fired; the owner starts the sweep by hand.

No other group met the name-the-surface bar. A fleet grep for `permission-mode auto`, `autoMode`, `CLAUDE_CODE_AUTO_MODE`, `CLAUDE_CODE_LOOP`, `PostToolUse` and `CLAUDE_CODE_PROXY_RESOLVES` found no fleet-repo file that the auto-mode, `/loop`, hook-timing or proxy bullets change. The fleet's `skills-bootstrap` hook installs skills into `~/.claude/skills`, not into a nested `.claude/skills` folder, so the nested-loading bullet is a sweep trigger only. Codex: no stable release after 0.167.0 (page 1 holds 0.167.0 and alphas above it).

### 2026-11-04 — 2.1.318 through 2.1.318

- **Checked:** 2026-11-04T02:15Z, [release log](https://github.com/anthropics/claude-code/releases)
- **Latest version in the change log:** [v2.1.318](https://github.com/anthropics/claude-code/releases/tag/v2.1.318), published 2026-11-04T00:01Z
- **Window:** v2.1.318 (published 2026-11-04T00:01Z), the stable release after v2.1.317: 1 release, 99 bullets (none individually indexed: no group was drafted). The publish time is the `datetime` attribute on the tag page, in UTC.
- **Source text:** the matching `CHANGELOG.md` section in `anthropics/claude-code` (shallow clone; tag `v2.1.318` listed by `git ls-remote --tags`); the tag page was fetched (HTTP 200) for its publish time.
- **Repos considered:** all fleet repos in `repos.yml` `cron_coverage.fleet`; this run did not re-read their heads and assessed the local checkouts by fleet grep.

No group met the name-the-surface bar. The closest candidates were the `~/.claude.json` robustness fixes (a non-interactive launch no longer replaces an invalid file with defaults, and unattended runs stop rewriting an unchanged file) and the `Setup`-hook `CLAUDE_ENV_FILE` fix for cloud sessions. `wsl-automation`'s `Grant-ClaudeProjectTrust` only sets `hasTrustDialogAccepted` in that file and never creates it, so no documented behavior changes, and no fleet repo documents `CLAUDE_ENV_FILE`. No bullet adds a model, changes the default model or an alias, changes `/doctor` or `/skill-doctor`, or changes how instruction files load, so the prompt-audit sweep was not fired.

### 2026-11-03 — 2.1.317 through 2.1.317

- **Checked:** 2026-11-03T02:15Z, [release log](https://github.com/anthropics/claude-code/releases)
- **Latest version in the change log:** [v2.1.317](https://github.com/anthropics/claude-code/releases/tag/v2.1.317), published 2026-11-03T01:25Z
- **Window:** v2.1.317 (published 2026-11-03T01:25Z), the stable release after v2.1.316: 1 release, 99 bullets (none individually indexed: no group was drafted). The publish time is the `datetime` attribute on the tag page, in UTC.
- **Source text:** the matching `CHANGELOG.md` section in `anthropics/claude-code` (shallow clone; tag `v2.1.317` listed by `git ls-remote --tags`); the tag page was fetched (HTTP 200) for its publish time.
- **Repos considered:** all fleet repos in `repos.yml` `cron_coverage.fleet`; this run did not re-read their heads and assessed the local checkouts by fleet grep.

No group met the name-the-surface bar. The closest candidate was the fix that makes `claude -p` run inside a cloud or self-hosted runner session stop sharing that session's ID (with the new `CLAUDE_CODE_DISABLE_NESTED_SESSION_ID` switch to restore the old behavior). `GHA-bench`'s `AGENTS.md` says its runner scrubs `CLAUDE_CODE_SESSION_ID` and forbids launching the benchmark from an ephemeral session, and `runner.py` sets neither variable, so nothing documented changes. No bullet adds a model, changes the default model or an alias, changes `/doctor` or `/skill-doctor`, or changes how instruction files load, so the prompt-audit sweep was not fired.

### 2026-10-31 — 2.1.314 through 2.1.316

- **Checked:** 2026-10-31T01:25Z, [release log](https://github.com/anthropics/claude-code/releases)
- **Latest version in the change log:** [v2.1.316](https://github.com/anthropics/claude-code/releases/tag/v2.1.316), published 2026-10-31T01:01Z
- **Window:** v2.1.314 (published 2026-10-30T01:06Z) and v2.1.316 (published 2026-10-31T01:01Z), the stable releases after v2.1.312: 2 releases, 174 bullets (119 in 2.1.314, 55 in 2.1.316; only the two in group 1 are indexed). v2.1.313 and v2.1.315 have no tag or changelog section and are skipped as gaps. The publish times are the `datetime` attributes on the tag pages, in UTC.
- **Source text:** the matching `CHANGELOG.md` sections in `anthropics/claude-code` (shallow clone; tags `v2.1.314` and `v2.1.316` listed by `git ls-remote --tags`); both tag pages were fetched (HTTP 200, no pre-release label) for their publish times.
- **Repos considered:** all 13 in `repos.yml` `cron_coverage.fleet`; this run did not re-read their heads and assessed the local checkouts by fleet grep.

#### 1. Headless isolation flags and exit code

- [v2.1.314](https://github.com/anthropics/claude-code/releases/tag/v2.1.314), published 2026-10-30T01:06Z (bullet 2.1.314/5)
  > Fixed `claude -p` exiting with code 0 and no output when startup failed; it now prints the error and exits 1
- [v2.1.314](https://github.com/anthropics/claude-code/releases/tag/v2.1.314), published 2026-10-30T01:06Z (bullet 2.1.314/33)
  > Fixed a settings file excluded with `--setting-sources` still supplying some settings, such as auto mode rules and saved permission consents

**Issues:** [skills-evals#484](https://github.com/Adam-S-Daniel/skills-evals/issues/484) (`agent-ready`).

No other group met the name-the-surface bar. No Claude Code bullet in the window adds a model, changes the default model or an alias, changes `/doctor` or `/skill-doctor`, or changes how instruction files load, so the prompt-audit sweep was not fired. A fleet grep for `ultrathink`, `CLAUDE_CODE_SUBAGENT_EFFORT`, `PreCompact`, Monitor-matched hooks, fast mode and `blockWritesOutsideWorkingDirectories` found no fleet-repo file using them; the 2.1.316 fast-mode deprecation for Opus 4.8 matched only the archived benchmark repo's notes. The cloud-session, VS Code, Claude Tag, Code Review, Remote Control, gateway and display bullets remove failures or adjust display without changing a documented command, flag or setting the fleet uses. Codex: no stable release after 0.166.0.

### 2026-10-28 — 2.1.312 through 2.1.312

- **Checked:** 2026-10-28T01:15Z, [release log](https://github.com/anthropics/claude-code/releases)
- **Latest version in the change log:** [v2.1.312](https://github.com/anthropics/claude-code/releases/tag/v2.1.312), published 2026-10-27T20:24Z
- **Window:** v2.1.312 (published 2026-10-27T20:24Z), the first stable release after v2.1.311: 1 release, 39 bullets (only the two in group 1 are indexed). The publish time is the `datetime` attribute on the tag page, in UTC.
- **Source text:** the matching `CHANGELOG.md` section in `anthropics/claude-code` (shallow clone; tag `v2.1.312` listed by `git ls-remote --tags`); the tag page was fetched (HTTP 200) for its publish time.
- **Repos considered:** all 14 in `repos.yml` `cron_coverage.fleet`; this run did not re-read their heads and relied on the 2026-10-22 reach list, so none is newly assessed beyond a fleet grep. Last reached: `_agent-guidance`, `adam-agentskills`, `adam-agentskills-private`, `adamdaniel.ai`, `ai-usage-dashboard`, `claude-memory-map`, `cms-platform`, `fastmail-actions`, `GHA-bench` (archived), `jodidaniel.com`, `repo-settings`, `rss-inator`, `skills-evals`, `wsl-automation` (local checkouts present this session).

#### 1. Prompt-audit sweep trigger

- [v2.1.312](https://github.com/anthropics/claude-code/releases/tag/v2.1.312), published 2026-10-27T20:24Z (bullet 2.1.312/3)
  > Fixed Claude overwriting a very large CLAUDE.md, rules file or @-included file in a subdirectory after seeing only its start; Write now asks Claude to read it all or edit in place
- [v2.1.312](https://github.com/anthropics/claude-code/releases/tag/v2.1.312), published 2026-10-27T20:24Z (bullet 2.1.312/4)
  > Fixed per-directory and `paths:` skills not being found after a Bash `cd` deeper into a git repository

**Issues:** [_agent-guidance#358](https://github.com/Adam-S-Daniel/_agent-guidance/issues/358) (no label). Sweep fired: https://claude.ai/code/cse_01SphsQALvzaFjKqVqwYqpxp.

No other group met the name-the-surface bar. The remaining bullets (VS Code, Claude Tag, Code Review, cloud-session, Remote Control, OpenTelemetry, effort-indicator, vim-mode and hook-concurrency changes) remove failures or adjust display without changing a documented command, flag or setting the fleet uses. Codex: no stable release after 0.164.0 (page 1 holds only 0.165.0 and 0.166.0 alphas above it).

### 2026-10-27 — 2.1.311 through 2.1.311

- **Checked:** 2026-10-27T01:15Z, [release log](https://github.com/anthropics/claude-code/releases)
- **Latest version in the change log:** [v2.1.311](https://github.com/anthropics/claude-code/releases/tag/v2.1.311), published 2026-10-26T21:51Z
- **Window:** v2.1.311 (published 2026-10-26T21:51Z), the first stable release after v2.1.310: 1 release, 92 bullets (only the one in group 1 is indexed). The publish time is the `datetime` attribute on the tag page, in UTC.
- **Source text:** the matching `CHANGELOG.md` section in `anthropics/claude-code` (shallow clone; tag `v2.1.311` listed by `git ls-remote --tags`); the tag page was fetched (HTTP 200) for its publish time.
- **Repos considered:** all 14 in `repos.yml` `cron_coverage.fleet`; this run did not re-read their heads and relied on the 2026-10-22 reach list, so none is newly assessed beyond a fleet grep. Last reached: `_agent-guidance`, `adam-agentskills`, `adam-agentskills-private`, `adamdaniel.ai`, `ai-usage-dashboard`, `claude-memory-map`, `cms-platform`, `fastmail-actions`, `GHA-bench` (archived), `jodidaniel.com`, `repo-settings`, `rss-inator`, `skills-evals`, `wsl-automation` (local checkouts present this session).

#### 1. Prompt-audit sweep trigger

- [v2.1.311](https://github.com/anthropics/claude-code/releases/tag/v2.1.311), published 2026-10-26T21:51Z (bullet 2.1.311/7)
  > Fixed Claude seeing stale MEMORY.md and CLAUDE.md content right after automatic compaction when those files were edited earlier in the session

**Issues:** [_agent-guidance#345](https://github.com/Adam-S-Daniel/_agent-guidance/issues/345) (no label). Sweep fired: https://claude.ai/code/cse_01UzAgQJGNAcMNs6W4eQB3Fp.

No other group met the name-the-surface bar. A fleet grep for `DISABLE_COMPACT`, `SubagentStop`, `CLAUDE_CODE_SYNC_SKILLS`, `CLAUDE_CODE_MODEL_CATALOG`, `ultrathink`, `CLAUDE_CODE_RETRY_WATCHDOG` and `self-hosted-runner` found no fleet-repo file using them (hits were only in the vendor checkouts `claude-code` and `codex`, and `adam-agentskills` `setup.sh` for `syncClaudeAiSkills`, which the bullet about reusing a recent claude.ai skills list does not contradict). One candidate surface exists but cannot take an issue: the bullet about model names and IDs dropping the `[1m]` suffix may touch `GHA-bench` `combine_results.py` `_context` and `runner.py`, which key `modelUsage` by the requested model id with a `[1m]` fallback, but `GHA-bench` is archived, so no issue was filed; the suffix is still accepted and the fallback chain ends at the same 1M default for the models involved. The remaining bullets (VS Code, Claude Tag, Code Review, cloud-session, screen-reader and MCP fixes) remove failures without changing a documented command, flag or setting. Codex: no stable release after 0.164.0 (page 1 holds only 0.165.0 and 0.164.0 alphas above it).

### 2026-10-24 — 2.1.310 through 2.1.310

- **Checked:** 2026-10-24T01:12Z, [release log](https://github.com/anthropics/claude-code/releases)
- **Latest version in the change log:** [v2.1.310](https://github.com/anthropics/claude-code/releases/tag/v2.1.310), published 2026-10-23T23:39Z
- **Window:** v2.1.310 (published 2026-10-23T23:39Z), the first stable release after v2.1.309: 1 release, 26 bullets (not individually indexed: no group was drafted). The publish time is the `datetime` attribute on the tag page, in UTC.
- **Source text:** the matching `CHANGELOG.md` section in `anthropics/claude-code` (shallow clone; tag `v2.1.310` listed by `git ls-remote --tags`); the tag page was fetched (HTTP 200) for its publish time.
- **Repos considered:** all 14 in `repos.yml` `cron_coverage.fleet`; this run did not re-read their heads and relied on the 2026-10-22 reach list, so none is newly assessed beyond a fleet grep. Last reached: `_agent-guidance`, `adam-agentskills`, `adam-agentskills-private`, `adamdaniel.ai`, `ai-usage-dashboard`, `claude-memory-map`, `cms-platform`, `fastmail-actions`, `GHA-bench` (archived), `jodidaniel.com`, `repo-settings`, `rss-inator`, `skills-evals`, `wsl-automation` (local checkouts present this session).

No group met the name-the-surface bar, and no bullet changes models, `/doctor` or instruction-file loading, so the prompt-audit sweep is not triggered. A grep of the fleet for `cleanupPeriodDays`, `PreToolUse` and `PermissionRequest` found only `adam-agentskills` ADR 0010, which cites `cleanupPeriodDays` for the earlier trash behavior (the 2.1.310 fix, about background cleanup deleting recent files at very large values, changes nothing it documents), and no fleet hook registered on either Windows-affected event.

### 2026-10-23 — 2.1.308 through 2.1.309

- **Checked:** 2026-10-23T01:10Z, [release log](https://github.com/anthropics/claude-code/releases)
- **Latest version in the change log:** [v2.1.309](https://github.com/anthropics/claude-code/releases/tag/v2.1.309), published 2026-10-22T22:18Z
- **Window:** v2.1.308 (published 2026-10-22T04:34Z, "Bug fixes and reliability improvements") and v2.1.309 (published 2026-10-22T22:18Z), the first stable releases after v2.1.307: 2 releases, 82 bullets (1 + 81; only the two in group 1 are indexed). Publish times are the `datetime` attribute on each tag page, in UTC.
- **Source text:** the matching `CHANGELOG.md` sections in `anthropics/claude-code` (shallow clone; tags `v2.1.308` and `v2.1.309` listed by `git ls-remote --tags`); both tag pages were fetched (HTTP 200) for their publish times.
- **Repos considered:** all 14 in `repos.yml` `cron_coverage.fleet`; this run did not re-read their heads and relied on the 2026-10-22 reach list below, so none is newly assessed beyond a fleet grep. Last reached: `_agent-guidance`, `adam-agentskills`, `adam-agentskills-private`, `adamdaniel.ai`, `ai-usage-dashboard`, `claude-memory-map`, `cms-platform`, `fastmail-actions`, `GHA-bench` (archived), `jodidaniel.com`, `repo-settings`, `rss-inator`, `skills-evals`, `wsl-automation` (local checkouts present this session).

#### 1. Prompt-audit sweep trigger

- [v2.1.309](https://github.com/anthropics/claude-code/releases/tag/v2.1.309), published 2026-10-22T22:18Z
  > Fixed sessions compacting repeatedly after reading files under a very large nested CLAUDE.md; a nested CLAUDE.md over the size limit now loads only its start
- [v2.1.309](https://github.com/anthropics/claude-code/releases/tag/v2.1.309), published 2026-10-22T22:18Z
  > Fixed a skill in an `--add-dir` folder being unreachable when another skill already held its name; it is now offered as `<folder>:<name>`

**Issues:** [_agent-guidance#317](https://github.com/Adam-S-Daniel/_agent-guidance/issues/317) (no label). Sweep fired: https://claude.ai/code/cse_01Du2rKYDkUecMsqz1Anp17Q.

No other group met the name-the-surface bar. A fleet grep for `ultrareview`, `--mcp-config`, `synced/manifest.json`, `"shell": "powershell"`, `BEDROCK_BASE_URL` and `git replace` found only `GHA-bench` `runner.py` passing an empty `--mcp-config` (unaffected by the fix about the config file being modified by sandboxed commands) and documentation of the `synced` store in `adam-agentskills` and `skills-evals`, which the 2.1.309 fix about synced plugins being removed after a disk read error does not contradict. The sandbox, permission-check, worktree, VS Code, cloud-session and Claude Tag bullets remove failures without changing a documented command, flag or setting. Codex: no stable release after 0.163.0 (pages 1 to 3 walked: page 1 holds only 0.163.0 and 0.164.0 alphas, 0.163.0 is on page 2, 0.162.0 and 0.162.1 on page 3).

### 2026-10-22 — 2.1.306 through 2.1.307

- **Checked:** 2026-10-22T01:08Z, [release log](https://github.com/anthropics/claude-code/releases)
- **Latest version in the change log:** [v2.1.307](https://github.com/anthropics/claude-code/releases/tag/v2.1.307), published 2026-10-21T22:17Z
- **Window:** v2.1.306 (published 2026-10-21T03:16Z) and v2.1.307 (published 2026-10-21T22:17Z), the first stable releases after v2.1.305: 2 releases, 45 bullets (2 + 43; not individually indexed: no group was drafted). Publish times are the `datetime` attribute on each tag page, in UTC.
- **Source text:** the matching `CHANGELOG.md` sections in `anthropics/claude-code` (shallow clone; tags `v2.1.306` and `v2.1.307` listed by `git ls-remote --tags`); both tag pages were fetched (HTTP 200, neither flagged pre-release) for their publish times.
- **Repos considered:** all 14 in `repos.yml` `cron_coverage.fleet`, each reached (working-tree head read): `_agent-guidance` 506f9d2 (the `persistent/vendor-changelog` checkout; origin/main is ahead), `adam-agentskills` 59c8c74, `adam-agentskills-private` 2465891, `adamdaniel.ai` ab557c5, `ai-usage-dashboard` 09d9845, `claude-memory-map` 676d7f9, `cms-platform` 3b0a799, `fastmail-actions` f3c799f, `GHA-bench` bf0f9875 (archived, read-only), `jodidaniel.com` 3626102, `repo-settings` a9dc5ea, `rss-inator` 346595f, `skills-evals` b644ea2, `wsl-automation` baa2d20.

No group met the name-the-surface bar. A grep of the fleet for `CLAUDE_CODE_DISABLE_1M_CONTEXT`, `claude_code.safety_event`, `OTEL_EXPORTER_OTLP_HEADERS`, `CLAUDE_STREAM_FIRST_BYTE_TIMEOUT_MS`, `axScreenReader`, `CLAUDE_AX_SCREEN_READER`, `prompt-caching-scope`, `/autocompact`, `@claude review` and `setModel` found no dependence on a changed behavior; the one `claude-api` hit is a skill-name list in an `adam-agentskills` experiment note. The v2.1.306 fix for `claude -p` reporting "Not logged in" inside cloud sessions and the v2.1.307 MCP and subagent fixes remove failures without changing a documented command, flag or setting. No bullet adds a model, changes what an alias resolves to, or changes `/doctor` or instruction-file loading, so the prompt-audit sweep (step 4a) was not triggered (`sweep: none`).

### 2026-10-21 — 2.1.296 through 2.1.305

- **Checked:** 2026-10-21T01:35Z, [release log](https://github.com/anthropics/claude-code/releases)
- **Latest version in the change log:** [v2.1.305](https://github.com/anthropics/claude-code/releases/tag/v2.1.305), published 2026-10-20T20:46Z
- **Window:** eight stable releases after v2.1.295, in publish order: v2.1.296 (2026-10-09T19:28Z), v2.1.299 (2026-10-14T02:49Z), v2.1.300 (2026-10-14T18:24Z), v2.1.301 (2026-10-15T19:22Z), v2.1.302 (2026-10-16T20:53Z), v2.1.303 (2026-10-18T22:26Z), v2.1.304 (2026-10-19T21:34Z), v2.1.305 (2026-10-20T20:46Z): 586 bullets (79 + 190 + 88 + 51 + 63 + 1 + 76 + 38; not individually indexed, the quotes below are copied from the file by script). v2.1.297 and v2.1.298 have no tag or changelog section and were skipped as gaps. Publish times are the `datetime` attribute on each tag page, in UTC. The runs of 2026-10-10 through 2026-10-20 are not on this branch, so the window spans 12 days.
- **Source text:** the matching `CHANGELOG.md` sections in `anthropics/claude-code` (shallow clone; the eight tags listed by `git ls-remote --tags`); all eight tag pages were fetched (HTTP 200, none flagged pre-release) for their publish times, and the bodies of v2.1.302 and v2.1.305 were spot-checked against them.
- **Repos considered:** all 14 in `repos.yml` `cron_coverage.fleet`, each reached (working-tree head read): `_agent-guidance` 7eb07f0 (origin/main; the checkout head `5b142c9` is this branch), `adam-agentskills` dd2852e, `adam-agentskills-private` 6b88a54, `adamdaniel.ai` 6afabe6, `ai-usage-dashboard` f6806a6, `claude-memory-map` 5f785a2, `cms-platform` 95579a3, `fastmail-actions` f4aafb1, `GHA-bench` bf0f9875, `jodidaniel.com` 815d6ba, `repo-settings` 942f203, `rss-inator` fe32eeb, `skills-evals` e97dce5, `wsl-automation` bc2862a.

#### 1. `claude -p` subagent defaults changed

- [v2.1.302](https://github.com/anthropics/claude-code/releases/tag/v2.1.302), published 2026-10-16T20:53Z
  > Changed fork subagents (`subagent_type: "fork"`) to be on by default in `claude -p`, the Agent SDK, the desktop app and VS Code, as they already are in the terminal; `CLAUDE_CODE_FORK_SUBAGENT=0` turns them off, and `claude mcp serve` never offers them
- [v2.1.302](https://github.com/anthropics/claude-code/releases/tag/v2.1.302), published 2026-10-16T20:53Z
  > Changed the desktop app and VS Code to always run the main conversation's subagents in the background, as the terminal does, rather than let Claude choose; a subagent's own Agent calls in `claude -p`, the Agent SDK, the desktop app and VS Code now run in the foreground by default

**Issues:** none filed: `GHA-bench` is archived (read-only; `POST /repos/Adam-S-Daniel/GHA-bench/issues` answered 403 "Repository was archived so is read-only"). The surface is `runner.py`'s `claude -p` command, where `CLAUDE_CODE_FORK_SUBAGENT` is not pinned; a future un-archive should re-check it. Trap: [_agent-guidance#307](https://github.com/Adam-S-Daniel/_agent-guidance/issues/307). `adam-agentskills`' credit lane runs a `claude -p` child (ADR 0018) but pins nothing a subagent default changes, so no issue.

#### 2. Prompt-audit sweep trigger

- [v2.1.299](https://github.com/anthropics/claude-code/releases/tag/v2.1.299), published 2026-10-14T02:49Z
  > Changed skill and command loading: one whose file or folder name has hidden, direction-changing or blank-like characters, `<` or `>` is no longer offered until renamed; such a `name:` is ignored
- [v2.1.299](https://github.com/anthropics/claude-code/releases/tag/v2.1.299), published 2026-10-14T02:49Z
  > Improved `/reload-skills` to say it re-sends the full skill list to Claude, which is how to get skills back after compaction
- [v2.1.301](https://github.com/anthropics/claude-code/releases/tag/v2.1.301), published 2026-10-15T19:22Z
  > Fixed the `fable` (and `best`) model alias erroring on the Anthropic API when the newest Fable model is not available to your organization: Claude Code now retries once on the previous Fable model
- [v2.1.301](https://github.com/anthropics/claude-code/releases/tag/v2.1.301), published 2026-10-15T19:22Z
  > Fixed skills no longer being listed to the model after using `/rewind`
- [v2.1.304](https://github.com/anthropics/claude-code/releases/tag/v2.1.304), published 2026-10-19T21:34Z
  > Fixed resumed and cloud sessions sending Claude the whole skill list again each time plugins reloaded at startup
- [v2.1.304](https://github.com/anthropics/claude-code/releases/tag/v2.1.304), published 2026-10-19T21:34Z
  > Changed compaction to send Claude the skill list again afterwards; `/reload-skills` now sends only new or changed skills

**Issues:** [_agent-guidance#308](https://github.com/Adam-S-Daniel/_agent-guidance/issues/308) (no label). Sweep fired: https://claude.ai/code/cse_01KRBZ2XyLTLMHoDwU5VfwvT.

No other group met the name-the-surface bar. A grep of the fleet for `UserPromptSubmit`, `PreToolUse`, `PermissionRequest`, `mcp__`, `claude plugin eval`, `claude rc`, `claude agents`, `--bg`, `sessions/`, `sandbox.` and `unshare` found no dependence on a changed behavior. The credit lane's `UserPromptSubmit` hook (`adam-agentskills`, `hooks/credit-lane/on-prompt.sh`) always exits 0 and only prints context, so running before skill expansion changes nothing. `wsl-automation` pins `claude rc --spawn same-dir`, so the saved spawn mode added in v2.1.305 does not apply, and it passes neither removed flag. The `claude plugin eval` additions in v2.1.299 add no script-running grader, so the monitor-don't-wrap decision in `skills-evals`' `DESIGN.md` stands. `sandbox.allowNestedUserNamespaces` (v2.1.305) leaves the fleet's "run in a PID namespace, never escalate out of the sandbox" rule true. `GHA-bench`'s `models.py` has no Sonnet 5.5 row, so the v2.1.296 cache-read price change touches nothing there. Other bullets cover mods, VS Code, Claude Tag, Code Review, cloud-session and self-hosted-runner internals.

### 2026-10-09 — 2.1.294 through 2.1.295

- **Checked:** 2026-10-09T01:25Z, [release log](https://github.com/anthropics/claude-code/releases)
- **Latest version in the change log:** [v2.1.295](https://github.com/anthropics/claude-code/releases/tag/v2.1.295), published 2026-10-08T19:48Z
- **Window:** v2.1.294 (published 2026-10-08T05:03Z) and v2.1.295 (published 2026-10-08T19:48Z), the first stable releases after v2.1.293: 2 releases, 145 bullets (2 + 143; not individually indexed: no group was drafted). Publish times are the `datetime` attribute on each tag page, in UTC.
- **Source text:** the matching `CHANGELOG.md` sections in `anthropics/claude-code` (shallow clone; tags `v2.1.294` and `v2.1.295` listed by `git ls-remote --tags`); both tag pages were fetched (HTTP 200) for their publish times.
- **Repos considered:** all 14 in `repos.yml` `cron_coverage.fleet` (`ai-usage-dashboard` is new since the 2026-10-08 entry, which listed 13), each reached (working-tree head read): `_agent-guidance` 962a9d7, `adam-agentskills` 746881e, `adam-agentskills-private` 43e8448, `adamdaniel.ai` 3d1c2c0, `ai-usage-dashboard` 5115bdc (anonymous shallow clone, read-only), `claude-memory-map` 9873811, `cms-platform` 9dd9454, `fastmail-actions` 760ee52, `GHA-bench` bf0f987, `jodidaniel.com` 713c807, `repo-settings` c062ce2, `rss-inator` 49297d6, `skills-evals` 2fb97f8, `wsl-automation` 9303b57.

No group met the name-the-surface bar. A grep of the fleet for `"type": "prompt"`/`"agent"` hooks, `CLAUDE_ENV_FILE`, `FORCE_COLOR`, `CLAUDE_CODE_RETRY_WATCHDOG`, `onFailure`, `CLAUDE_AUTO_BACKGROUND_TASKS`, `seed-admin`, `forceLoginMethod`, async hooks, subagent `skills:` frontmatter and `claude -p` output formats found no dependence on a changed behavior. The only `prompt` hook type is a test fixture string in `adam-agentskills`' `test_check_consistency.py`, so the 2.1.294 fixes to instruction-style `prompt` and `agent` hooks touch no fleet hook. The `CLAUDE_ENV_FILE` hits (`setup-hooks.sh` in `adamdaniel.ai`, `cms-platform` and `jodidaniel.com`) append a `LANG` export once, which the `/resume` and `/branch` fix leaves alone. Every fleet `claude -p` call (`GHA-bench`, `skills-evals`) uses `--output-format json` or `stream-json`, not the text output the `claude -p` fix changes. No fleet repo has a `.claude/agents` directory, so the cap of 32 preloaded subagent skills changes no fleet instruction file; it did not mark the prompt-audit sweep (`sweep: none`). The `ai-usage-dashboard` collector reads `~/.claude/.credentials.json`, and no bullet changes that file. Other bullets cover the Claude apps gateway, mods and plugin hooks workers, Remote Control and cloud-session fixes, terminal rendering and vim mode, VS Code, Claude Tag and Code Review, none of which a fleet repo depends on.

### 2026-10-08 — 2.1.293 through 2.1.293

- **Checked:** 2026-10-08T01:20Z, [release log](https://github.com/anthropics/claude-code/releases)
- **Latest version in the change log:** [v2.1.293](https://github.com/anthropics/claude-code/releases/tag/v2.1.293), published 2026-10-07T18:10Z
- **Window:** v2.1.293 (published 2026-10-07T18:10Z), the first stable release after v2.1.292: 1 release, 56 bullets (not individually indexed; the quotes below are copied from the file). Publish time is the `datetime` attribute on the tag page, in UTC.
- **Source text:** the matching `CHANGELOG.md` section in `anthropics/claude-code` (shallow clone); the tag page was fetched (HTTP 200) for its publish time and its body matches the file.
- **Repos considered:** all 13 in `repos.yml` `cron_coverage.fleet`, each reached (working-tree head read): `_agent-guidance` 11e53c9, `adam-agentskills` b552eb2, `adam-agentskills-private` acb07c2, `adamdaniel.ai` 6ff477d, `claude-memory-map` c4e5e1e, `cms-platform` 86ae606, `fastmail-actions` a0522c5, `GHA-bench` 21916084, `jodidaniel.com` e75f43a, `repo-settings` 7b63640, `rss-inator` f9fe3a8, `skills-evals` 9b7f610, `wsl-automation` 20f7246.

#### 1. Claude Haiku 5.5 is now the default Haiku model

- [v2.1.293](https://github.com/anthropics/claude-code/releases/tag/v2.1.293), published 2026-10-07T18:10Z
  > Added Claude Haiku 5.5 (`claude-haiku-5-5`), now the default Haiku model on the Anthropic API — 1M context, $0.10/$0.50 per Mtok ($0.50/$2.50 for prompts over 100K)

**Issues:** [GHA-bench#101](https://github.com/Adam-S-Daniel/GHA-bench/issues/101). `skills-evals` also names the `haiku` tier, but its roster reads vendor defaults from the installed CLI by design (ADR 0002), so no issue.

#### 2. Prompt-audit sweep trigger

- [v2.1.293](https://github.com/anthropics/claude-code/releases/tag/v2.1.293), published 2026-10-07T18:10Z
  > Added Claude Haiku 5.5 (`claude-haiku-5-5`), now the default Haiku model on the Anthropic API — 1M context, $0.10/$0.50 per Mtok ($0.50/$2.50 for prompts over 100K)
- [v2.1.293](https://github.com/anthropics/claude-code/releases/tag/v2.1.293), published 2026-10-07T18:10Z
  > Fixed path-scoped rules and nested CLAUDE.md files not loading when Claude views a file with a single-file cat, head, tail, sed -n or grep command in the Bash tool instead of the Read tool

**Issues:** [_agent-guidance#279](https://github.com/Adam-S-Daniel/_agent-guidance/issues/279) (no label). Sweep fired: https://claude.ai/code/cse_01CYXc6JQZ11XvyXuKdj5qRT.

### 2026-10-07 — 2.1.291 through 2.1.292

- **Checked:** 2026-10-07T01:20Z, [release log](https://github.com/anthropics/claude-code/releases)
- **Latest version in the change log:** [v2.1.292](https://github.com/anthropics/claude-code/releases/tag/v2.1.292), published 2026-10-06T18:59Z
- **Window:** v2.1.291 (published 2026-10-06T03:55Z) and v2.1.292 (published 2026-10-06T18:59Z), the first stable releases after v2.1.290: 2 releases, 93 bullets (not individually indexed: no group was drafted). Publish times are the `datetime` attribute on each tag page, in UTC.
- **Source text:** the matching `CHANGELOG.md` sections in `anthropics/claude-code` (shallow clone; tags `v2.1.291` and `v2.1.292` listed by `git ls-remote --tags`); both tag pages were fetched (HTTP 200) for their publish times.
- **Repos considered:** all 13 in `repos.yml` `cron_coverage.fleet`, each reached (working-tree head read): `_agent-guidance` a655590, `adam-agentskills` 9c35b2e, `adam-agentskills-private` 10b02f6, `adamdaniel.ai` 7fddbde, `claude-memory-map` 08e1701, `cms-platform` 8442e97, `fastmail-actions` 3beea0a, `GHA-bench` 982faa83, `jodidaniel.com` 22b6007, `repo-settings` 1189e72, `rss-inator` 8dce2eb, `skills-evals` 78f5a88, `wsl-automation` a9e16c1.

No group met the name-the-surface bar. A grep of the fleet for `system-reminder`, `NO_PROXY`, `MCP_PROTOCOL`, `OVERLOADED_RETRY`, `claude plugin install` and `permissionMode: auto` found no dependence on a changed behavior: the `skills-bootstrap.sh` hooks mention `claude plugin install` only in a comment saying it is not a substitute for the hook, `skills-evals` passes `NO_PROXY` through as an environment variable unchanged, and `skills-evals`' `arms.py` runs `claude plugin install <bundle>@<market>`, to which the new `--marketplace` flag is additive. The 2.1.292 bullet escaping `<system-reminder>` tags in hook output touches no fleet hook, since none writes that tag. Other bullets cover mod and plugin hook types, `claude plugin validate`/`test`, stdio MCP protocol negotiation, scheduled-task and `/loop` resume, cloud-session and Remote Control fixes, vim mode and prompt-box input, and Claude Tag and Code Review, none of which a fleet repo depends on. No bullet changes models, `/doctor` or instruction-file loading in a way the sweep triggers on (the "instruction file not loaded" line fix is a display fix), so the prompt-audit sweep was not marked (`sweep: none`).

### 2026-10-06 — 2.1.290 through 2.1.290

- **Checked:** 2026-10-06T01:15Z, [release log](https://github.com/anthropics/claude-code/releases)
- **Latest version in the change log:** [v2.1.290](https://github.com/anthropics/claude-code/releases/tag/v2.1.290), published 2026-10-05T23:33Z
- **Window:** v2.1.290 (published 2026-10-05T23:33Z), the first stable release after v2.1.289: 1 release, 190 bullets (not individually indexed: no group was drafted). Publish time is the `datetime` attribute on the tag page, in UTC.
- **Source text:** the matching `CHANGELOG.md` section in `anthropics/claude-code` (shallow clone; tag `v2.1.290` listed by `git ls-remote --tags`); the tag page was fetched (HTTP 200) for its publish time.
- **Repos considered:** all 13 in `repos.yml` `cron_coverage.fleet`, each reached (working-tree head read): `_agent-guidance` fe83f32, `adam-agentskills` 9c35b2e, `adam-agentskills-private` 10b02f6, `adamdaniel.ai` b9b91b3, `claude-memory-map` c9497b6, `cms-platform` c6d3125, `fastmail-actions` b268cde, `GHA-bench` 4f165b48, `jodidaniel.com` cc75080, `repo-settings` 6f1e7a6, `rss-inator` 8dce2eb, `skills-evals` a2c129e, `wsl-automation` a9e16c1.

No group met the name-the-surface bar. A grep of the fleet for `blockReadsOutsideWorkingDirectories`, `plansDirectory`, `claude attach`, `claude logs` and `managed-agents-onboard` found no dependence on a changed behavior (the `plansDirectory` hits in `claude-memory-map` and `migrate-claude-memory` concern documentation of the setting, not a backslash path). The bullet on a symlinked `CLAUDE.md`, rule or `AGENTS.md` loading under `permissions.blockReadsOutsideWorkingDirectories` or a `Read` deny rule is a permission fix; no fleet repo symlinks its instruction files or sets that option (fleet `CLAUDE.md` files import `@AGENTS.md`), so it did not mark the prompt-audit sweep (`sweep: none`). Other bullets cover mod and plugin hook types, `claude plugin validate`, scheduled-task resume, `/ultrareview` and Remote Control streaming, none of which a fleet repo depends on.

### 2026-10-04 — 2.1.289 through 2.1.289

- **Checked:** 2026-10-04T16:25Z, [release log](https://github.com/anthropics/claude-code/releases)
- **Latest version in the change log:** [v2.1.289](https://github.com/anthropics/claude-code/releases/tag/v2.1.289), published 2026-10-03T23:07Z
- **Window:** v2.1.289 (published 2026-10-03T23:07Z), the first stable release after v2.1.288: 1 release, 27 bullets (not individually indexed: no group was drafted). Publish time is the `datetime` attribute on the tag page, in UTC.
- **Source text:** the matching `CHANGELOG.md` section in `anthropics/claude-code` (shallow clone); the tag page was fetched (HTTP 200) for its publish time.
- **Repos considered:** all 13 in `repos.yml` `cron_coverage.fleet`, each reached (working-tree head read): `_agent-guidance` c298b8b, `adam-agentskills` a70ed64, `adam-agentskills-private` b9f3a1d, `adamdaniel.ai` b827045, `claude-memory-map` 92a7314, `cms-platform` 0c3b80c, `fastmail-actions` 163a13c, `GHA-bench` 68f1671c, `jodidaniel.com` 08354be, `repo-settings` eecc371, `rss-inator` 43578af, `skills-evals` 7f21575, `wsl-automation` 49dbdfa.

No group met the name-the-surface bar. Most bullets concern plugin panes and mods, Bash/Read deny and ask rules under sandbox auto-allow, and a VS Code auth change, none of which a fleet repo depends on (no fleet `settings.json` carries deny rules or sandbox auto-allow). The three `claude plugin validate` fixes do not match how the fleet calls it: `adam-agentskills` CI runs `claude plugin validate . --strict` on a root holding only a marketplace manifest, and `cms-platform`'s `plugin-validate` lane runs it on a root holding only a plugin manifest, so the "folder holds both" and `--json` fixes do not apply to either.

### 2026-10-03 — 2.1.288 through 2.1.288

- **Checked:** 2026-10-03T01:10Z, [release log](https://github.com/anthropics/claude-code/releases)
- **Latest version in the change log:** [v2.1.288](https://github.com/anthropics/claude-code/releases/tag/v2.1.288), published 2026-10-02T20:19Z
- **Window:** v2.1.288 (published 2026-10-02T20:19Z), the first stable release after v2.1.287: 1 release, about 90 bullets (not individually indexed: no group was drafted). Publish time is the `datetime` attribute on the tag page, in UTC.
- **Source text:** the matching `CHANGELOG.md` section in `anthropics/claude-code` (shallow clone; tag `v2.1.288` listed by `git ls-remote --tags`); the tag page was fetched (HTTP 200) for its publish time.
- **Repos considered:** all 13 in `repos.yml` `cron_coverage.fleet`, each reached (working-tree head read): `_agent-guidance b0065eb, `adam-agentskills` 766357e, `adam-agentskills-private` b9f3a1d, `adamdaniel.ai` 3f1070d, `claude-memory-map` 92a7314, `cms-platform` 91392c2, `fastmail-actions` 163a13c, `GHA-bench` 68f1671c, `jodidaniel.com` 08354be, `repo-settings` eecc371, `rss-inator` 43578af, `skills-evals` 7f21575, `wsl-automation` 49dbdfa`.

No group met the name-the-surface bar: a grep of the fleet for `idle_prompt`, `InstructionsLoaded`, `PreToolUse`/`PermissionRequest`, `CLAUDE_CODE_RETRY_WATCHDOG`, `claude project purge`, `claude mcp serve`, `claude plugin test`, `ANTHROPIC_DEFAULT_SONNET_MODEL`, `sandbox.credentials` and `blockReadsOutsideWorkingDirectories` found no dependence on a changed behavior (the `InstructionsLoaded` hook fix concerns a hook that is not on any fleet default branch; `_agent-guidance#124` is still open). The background-command time-limit change is already tracked by `Adam-S-Daniel/cms-platform#497`, filed for the 2.1.285 entry.

### 2026-10-02 — 2.1.287 through 2.1.287

- **Checked:** 2026-10-02T01:20Z, [release log](https://github.com/anthropics/claude-code/releases)
- **Latest version in the change log:** [v2.1.287](https://github.com/anthropics/claude-code/releases/tag/v2.1.287), published 2026-10-01T18:00Z
- **Window:** v2.1.287 (published 2026-10-01T18:00Z), the first stable release after v2.1.286: 1 release, about 110 bullets (not individually indexed: no group was drafted). Publish time is the `datetime` attribute on the tag page, in UTC.
- **Source text:** the matching `CHANGELOG.md` section in `anthropics/claude-code` (shallow clone; the section for v2.1.287 is the top one); the tag page was fetched (HTTP 200) for its publish time.
- **Repos considered:** all 13 in `repos.yml` `cron_coverage.fleet`, each reached (working-tree head read): `_agent-guidance` d4ed931, `adam-agentskills` ca1e575, `adam-agentskills-private` e488539, `adamdaniel.ai` 7a54558, `claude-memory-map` 52c2306, `cms-platform` 5f1bcd3, `fastmail-actions` df3c001, `GHA-bench` 67e67ff8, `jodidaniel.com` c203ff2, `repo-settings` 2596138, `rss-inator` f3ee6b4, `skills-evals` 4368def, `wsl-automation` f05a86a.

No group met the name-the-surface bar: a grep of the fleet for `asyncRewake`, `alwaysLoad`, `availableModels`, `opusplan`, `CLAUDE_CODE_DISABLE_EXPERIMENTAL_BETAS`, `git-subdir`, `--sparse` and the `CLAUDE_CODE_SKIP_*_AUTH` variables found no dependence on a changed behavior. The fix for SessionStart hooks from synced plugins in new cloud sessions concerns claude.ai-synced plugins, not the repo-declared settings the fleet's "no plugins from repo-declared settings" claim covers, so that claim is unchanged. No issue was filed.

### 2026-10-01 — 2.1.286 through 2.1.286

- **Checked:** 2026-10-01T01:20Z, [release log](https://github.com/anthropics/claude-code/releases)
- **Latest version in the change log:** [v2.1.286](https://github.com/anthropics/claude-code/releases/tag/v2.1.286), published 2026-09-30T19:10Z
- **Window:** v2.1.286 (published 2026-09-30T19:10Z), the first stable release after v2.1.285: 1 release, about 100 bullets (not individually indexed: no group was drafted). Publish time is the `datetime` attribute on the tag page, in UTC.
- **Source text:** the matching `CHANGELOG.md` section in `anthropics/claude-code` (shallow clone; tag `v2.1.286` listed by `git ls-remote --tags`); the tag page was fetched (HTTP 200) for its publish time and body, which matched.
- **Repos considered:** all 13 in `repos.yml` `cron_coverage.fleet`, each reached (working-tree head read): `_agent-guidance` f951789, `adam-agentskills` ca1e575, `adam-agentskills-private` e488539, `adamdaniel.ai` c827165, `claude-memory-map` 52c2306, `cms-platform` fffc5db, `fastmail-actions` df3c001, `GHA-bench` 67e67ff8, `jodidaniel.com` be8eaa5, `repo-settings` 2596138, `rss-inator` f3ee6b4, `skills-evals` 4368def, `wsl-automation` f05a86a.

No group met the name-the-surface bar: a grep of the fleet for `--bare` (only `git init --bare` hits), `--fallback-model`, `verify` skills, npm plugin sources, and `awsAuthRefresh`/`gcpAuthRefresh` (only a settings-key list copied by a sync script, unaffected by the login-browser fix) found no dependence on a changed behavior, so no issue was filed.

### 2026-09-30 — 2.1.285 through 2.1.285

- **Checked:** 2026-09-30T17:08Z, [release log](https://github.com/anthropics/claude-code/releases)
- **Latest version in the change log:** [v2.1.285](https://github.com/anthropics/claude-code/releases/tag/v2.1.285), published 2026-09-29T19:27Z
- **Window:** v2.1.285 (published 2026-09-29T19:27Z), the first stable release after v2.1.284: 1 release, 136 bullets (2.1.285/0-135). Publish times are the `datetime` attribute on the tag page, in UTC.
- **Source text:** the release body is the matching `CHANGELOG.md` section in `anthropics/claude-code` (shallow clone; tag `v2.1.285` listed by `git ls-remote --tags`); quotes are copied from that file. The v2.1.285 tag page was fetched (HTTP 200) for its publish time.
- **Repos considered:** all 13 in `repos.yml` `cron_coverage.fleet`, each reached (working-tree head read): `_agent-guidance` 6655756, `adam-agentskills` 41d223e, `adam-agentskills-private` f5d5d9e, `adamdaniel.ai` 4aa1acf, `claude-memory-map` d86a4da, `cms-platform` 7cbbe4c, `fastmail-actions` 4b092d6, `GHA-bench` a7cb9ec8, `jodidaniel.com` 92441f8, `repo-settings` a5f4781, `rss-inator` f3ee6b4, `skills-evals` cb3b084, `wsl-automation` 0ec6313.

#### 1. Background Bash and PowerShell commands now stop after a time limit

- [v2.1.285](https://github.com/anthropics/claude-code/releases/tag/v2.1.285), published 2026-09-29T19:27Z
  > Changed background Bash and PowerShell commands to stop after a time limit (their `timeout` with `run_in_background`, default 30 min, max 2 h); Claude is notified when one is stopped

**Issues:** [cms-platform#497](https://github.com/Adam-S-Daniel/cms-platform/issues/497)

### 2026-09-29 — 2.1.283 through 2.1.284

- **Checked:** 2026-09-29T01:10Z, [release log](https://github.com/anthropics/claude-code/releases)
- **Latest version in the change log:** [v2.1.284](https://github.com/anthropics/claude-code/releases/tag/v2.1.284), published 2026-09-28T18:02Z
- **Window:** v2.1.283 (published 2026-09-25T21:50Z), the first stable release after v2.1.282, through v2.1.284: 2 releases, 194 bullets. Publish times are the `datetime` attribute on each tag page, in UTC.
- **Source text:** each release body is the matching `CHANGELOG.md` section in `anthropics/claude-code`; quotes are copied from that file. The v2.1.284 and v2.1.283 tag pages were fetched (HTTP 200) for their publish times only; one body (v2.1.284) was spot-checked against its tag page and matched.
- **Repos considered:** `Adam-S-Daniel/_agent-guidance` only (run scoped with `SCOPE=claude-code,_agent-guidance`): reached 542e19a. The other fleet repos were not assessed in this run.

#### 1. `installed_plugins.json` and plugin cache recovery (durable-machine install check)

- [v2.1.283](https://github.com/anthropics/claude-code/releases/tag/v2.1.283), published 2026-09-25T21:50Z
  > Fixed plugins that declare no version being silently restored at their source's newest commit, not the installed one, when their cached files were missing
- [v2.1.283](https://github.com/anthropics/claude-code/releases/tag/v2.1.283), published 2026-09-25T21:50Z
  > Fixed user-installed plugins and marketplaces failing to load with "cache-miss" after the home or config directory was moved, for example in bind-mounted devcontainers
- [v2.1.283](https://github.com/anthropics/claude-code/releases/tag/v2.1.283), published 2026-09-25T21:50Z
  > Fixed `installed_plugins.json` showing no plugins when it holds a record under an invalid plugin id; such a file loads again
- [v2.1.283](https://github.com/anthropics/claude-code/releases/tag/v2.1.283), published 2026-09-25T21:50Z
  > Fixed `installed_plugins.json` being rewritten, losing records, when it holds a record this version cannot read; `claude plugin` commands now name the record and say how to recover
- [v2.1.283](https://github.com/anthropics/claude-code/releases/tag/v2.1.283), published 2026-09-25T21:50Z
  > Improved recovery from an `installed_plugins.json` that cannot be read at all: its contents are kept in a file beside it before it is rebuilt, and `claude plugin list` names that file
- [v2.1.284](https://github.com/anthropics/claude-code/releases/tag/v2.1.284), published 2026-09-28T18:02Z
  > Fixed `sparsePaths` plugin marketplaces cloning empty and replacing a working local copy on older git (before 2.39), which failed every refresh with "marketplace.json file is no longer present"

**Issues:** none filed. [_agent-guidance#175](https://github.com/Adam-S-Daniel/_agent-guidance/issues/175) already covers this surface (`agents-md/base.md`, "Durable machine" paragraph: the stale-install check reads `gitCommitSha` from `installed_plugins.json`). These fixes may further change what that file holds on CLI 2.1.283 and later; add them to that issue's "To check" when it is worked.

### 2026-09-25 — 2.1.206 through 2.1.282

- **Checked:** 2026-09-25T16:20Z, [release log](https://github.com/anthropics/claude-code/releases)
- **Latest version in the change log:** [v2.1.282](https://github.com/anthropics/claude-code/releases/tag/v2.1.282), published 2026-09-24T18:38Z
- **Window:** v2.1.206, the latest release on 2026-07-10 (published 2026-07-10T01:45Z; v2.1.207 followed at 2026-07-11T00:52Z, 20:52 ET on 7/10), through v2.1.282: 65 releases, 2,527 bullets.
- **Source text:** each release body matches its `CHANGELOG.md` section in `anthropics/claude-code`; quotes are copied from that file.
- **Repos considered:** `Adam-S-Daniel/_agent-guidance`, `adam-agentskills`, `adam-agentskills-private`, `claude-memory-map` and `skills-evals`, the five attached to the session that wrote this entry. Other fleet repos, including the `jodidaniel` owner's, were not assessed.

#### 1. Native `AGENTS.md` support

- [v2.1.277](https://github.com/anthropics/claude-code/releases/tag/v2.1.277), published 2026-09-18T18:06Z
  > Added AGENTS.md support: in a project with no CLAUDE.md, Claude Code reads AGENTS.md instead; change it under "Project instructions" in `/config`
- [v2.1.281](https://github.com/anthropics/claude-code/releases/tag/v2.1.281), published 2026-09-23T19:19Z
  > Changed AGENTS.md support to also work on Amazon Bedrock, Google Vertex AI, Microsoft Foundry, LLM gateways, and sessions with telemetry disabled

**Issues:** [_agent-guidance#172](https://github.com/Adam-S-Daniel/_agent-guidance/issues/172), [claude-memory-map#47](https://github.com/Adam-S-Daniel/claude-memory-map/issues/47), [skills-evals#191](https://github.com/Adam-S-Daniel/skills-evals/issues/191)

**Rechecked 2026-10-04:** [README.md](../../README.md) already describes the
native fallback; [bridge-status.sh](../../scripts/bridge-status.sh) and the
[sync comments and generated prose](../../scripts/sync.sh) now agree. The
fleet retains its bridge pending the owner's migration decision in
[_agent-guidance#172](https://github.com/Adam-S-Daniel/_agent-guidance/issues/172).
Still pending: on CLI ≥ 2.1.281, test each `/config` Project instructions
option in bridged and unbridged temporary repos with a unique canary to
record once, twice or missing loading. The provider-extension quote above
is present in [CHANGELOG.md 2.1.281](https://github.com/anthropics/claude-code/blob/2bfb629dfaff0c8318047a4beb93cf1dc5b58b18/CHANGELOG.md#21281),
although the current release body omits it. No live CLI check was performed.

#### 2. SessionStart and Stop hook behavior the fleet's hooks rely on

- [v2.1.214](https://github.com/anthropics/claude-code/releases/tag/v2.1.214), published 2026-07-18T01:20Z
  > Changed SessionStart hooks to report source `"fork"` when a session begins as a fork instead of `"resume"`
- [v2.1.239](https://github.com/anthropics/claude-code/releases/tag/v2.1.239), published 2026-08-21T19:54Z
  > Remote sessions keep sending keep-alives while a long `SessionStart` or `Setup` hook runs, so the container is not idle-reaped mid-hook
- [v2.1.248](https://github.com/anthropics/claude-code/releases/tag/v2.1.248), published 2026-08-27T22:12Z
  > Fixed hooks silently treating a stdout `{…}` object that isn't valid JSON as plain text; it's now reported as a hook error with the parse message
- [v2.1.259](https://github.com/anthropics/claude-code/releases/tag/v2.1.259), published 2026-09-02T22:33Z
  > Fixed blocking Stop hooks causing the turn after a block to lose the model's reasoning from that turn and, on some models, miss the prompt cache
- [v2.1.268](https://github.com/anthropics/claude-code/releases/tag/v2.1.268), published 2026-09-10T20:30Z
  > Improved `--continue` / `--resume`: the conversation appears immediately instead of waiting for SessionStart hooks, and the first message no longer re-reads the whole transcript
- [v2.1.271](https://github.com/anthropics/claude-code/releases/tag/v2.1.271), published 2026-09-14T22:12Z
  > Improved hook feedback: while a SessionStart, UserPromptSubmit, PreToolUse or SessionEnd hook runs, the spinner says so with elapsed time, and Esc cancels a prompt waiting on a SessionStart hook
- [v2.1.277](https://github.com/anthropics/claude-code/releases/tag/v2.1.277), published 2026-09-18T18:06Z
  > Fixed sessions continued after `/clear` (restart, `--continue`, `--resume`) missing part of their first message when a SessionStart hook printed output, causing a full prompt-cache miss

**Issues:** [_agent-guidance#173](https://github.com/Adam-S-Daniel/_agent-guidance/issues/173), [adam-agentskills#7](https://github.com/Adam-S-Daniel/adam-agentskills/issues/7)

**Rechecked 2026-10-04:** The [memory-home registrar](../../scripts/register-memory-home-hook.sh),
[bootstrap registrar](../../scripts/register-bootstrap-hook.sh),
[repo settings](../../.claude/settings.json) and [tests](../../test/run-tests.sh)
already use `startup|resume|fork`; [fleet-memory.sh](../../.claude/hooks/fleet-memory.sh)
needs no matcher correction. Its loading-order premise remains unverified.
Static inspection of the [memory-home](../../.claude/hooks/memory-home.sh),
[skills-bootstrap](../../.claude/hooks/skills-bootstrap.sh) and fleet-memory
output paths found JSON serialization or fixed prose prefixes, with no path
deliberately emitting `{`-leading non-JSON text; this is not live parsing proof.
[_agent-guidance#173](https://github.com/Adam-S-Daniel/_agent-guidance/issues/173)
still needs a first-turn unique canary for startup, fork and resume on CLI
≥ 2.1.268, beginning with user memory absent, plus cancellation checks.
A conversation appearing early in the UI does not prove instruction-loading order.

#### 3. `DirectoryAdded` hook for repos attached mid-session

- [v2.1.219](https://github.com/anthropics/claude-code/releases/tag/v2.1.219), published 2026-07-24T17:14Z
  > Added `DirectoryAdded` hook that fires after `/add-dir` or the SDK `register_repo_root` control request registers a new working directory mid-session

**Issues:** [adam-agentskills#8](https://github.com/Adam-S-Daniel/adam-agentskills/issues/8)

#### 4. claude.ai-synced skills: naming, namespace, sync to terminals, trash

- [v2.1.228](https://github.com/anthropics/claude-code/releases/tag/v2.1.228), published 2026-08-11T19:50Z
  > Hardened skills synced from claude.ai: they no longer shadow local commands or MCP prompts, their descriptions are sanitized and labeled, and on your machine their bodies don't run `!` commands or expand `@` files
- [v2.1.269](https://github.com/anthropics/claude-code/releases/tag/v2.1.269), published 2026-09-11T19:17Z
  > Changed skills synced from claude.ai in cloud sessions to be named `anthropic-skills:<name>`, matching Claude Desktop; the bare name still works when nothing else uses it
- [v2.1.271](https://github.com/anthropics/claude-code/releases/tag/v2.1.271), published 2026-09-14T22:12Z
  > Fixed skills synced from claude.ai staying on disk indefinitely after signing out; copies not refreshed within `cleanupPeriodDays` now move to the recoverable trash at the next launch
- [v2.1.273](https://github.com/anthropics/claude-code/releases/tag/v2.1.273), published 2026-09-15T20:23Z
  > Fixed skills synced from claude.ai staying available after your organization turns Skills off; they now move to the recoverable trash
- [v2.1.275](https://github.com/anthropics/claude-code/releases/tag/v2.1.275), published 2026-09-17T22:33Z
  > Added syncing of the skills and plugins enabled on your claude.ai account to terminal sessions signed in with it; opt out with `syncClaudeAiSkills: false` or `syncClaudeAiPlugins: false`
- [v2.1.275](https://github.com/anthropics/claude-code/releases/tag/v2.1.275), published 2026-09-17T22:33Z
  > Improved Write and Edit results for files in the synced account-skills folder: they now say the change is not saved to your account and how to save it
- [v2.1.280](https://github.com/anthropics/claude-code/releases/tag/v2.1.280), published 2026-09-22T16:38Z
  > Fixed skills in `~/.claude/skills/` being moved to `~/.claude/skills/.trash/` when a `manifest.json` in that folder listed their names
- [v2.1.281](https://github.com/anthropics/claude-code/releases/tag/v2.1.281), published 2026-09-23T19:19Z
  > Improved the `/` menu, `/skills`, `/context` and the `/plugin` Installed list to show skills synced from claude.ai by their short name when no other command uses it, not `anthropic-skills:<name>`
- [v2.1.282](https://github.com/anthropics/claude-code/releases/tag/v2.1.282), published 2026-09-24T18:38Z
  > Changed `Skill(anthropic-skills:*)` and `Skill(claude-ai:*)` allow rules to cover only skills synced from claude.ai, not plugins or other skills that merely use such a name
- [v2.1.282](https://github.com/anthropics/claude-code/releases/tag/v2.1.282), published 2026-09-24T18:38Z
  > Changed skill folders, command files and workflow commands in the `anthropic-skills` or `claude-ai` namespace to no longer load; a plugin so named still loads but yields name ties to synced skills

**Issues:** [_agent-guidance#174](https://github.com/Adam-S-Daniel/_agent-guidance/issues/174), [adam-agentskills#9](https://github.com/Adam-S-Daniel/adam-agentskills/issues/9), [skills-evals#196](https://github.com/Adam-S-Daniel/skills-evals/issues/196)

**Rechecked 2026-10-04:** [base.md](../../agents-md/base.md) already removed
the disputed 2.1.273 floor and describes short names with a namespace fallback.
The quoted releases date terminal account sync to 2.1.275 and short menu names
to 2.1.281. No further guidance edit is needed for
[_agent-guidance#174](https://github.com/Adam-S-Daniel/_agent-guidance/issues/174).

#### 5. `installed_plugins.json` commit recording and update hints

- [v2.1.268](https://github.com/anthropics/claude-code/releases/tag/v2.1.268), published 2026-09-10T20:30Z
  > Added `--json` to `claude plugin install`, `uninstall`, `update`, `enable` and `disable`, and `errorDetails`/`noteDetails` to each row of `claude plugin list --json`
- [v2.1.277](https://github.com/anthropics/claude-code/releases/tag/v2.1.277), published 2026-09-18T18:06Z
  > Fixed plugins from the official marketplace being recorded without their commit in `installed_plugins.json`, and `installed_plugins.json` keeping the old commit after updating a pinned-commit plugin
- [v2.1.277](https://github.com/anthropics/claude-code/releases/tag/v2.1.277), published 2026-09-18T18:06Z
  > Improved `claude plugin install` on an already-installed plugin: it now says when the marketplace offers a newer version and names the `claude plugin update` command
- [v2.1.280](https://github.com/anthropics/claude-code/releases/tag/v2.1.280), published 2026-09-22T16:38Z
  > Fixed `installed_plugins.json` keeping the install-time commit after updating a plugin from a GitHub repository or git URL that tracks a branch or tag

**Issues:** [_agent-guidance#175](https://github.com/Adam-S-Daniel/_agent-guidance/issues/175), [adam-agentskills#10](https://github.com/Adam-S-Daniel/adam-agentskills/issues/10), [skills-evals#192](https://github.com/Adam-S-Daniel/skills-evals/issues/192)

**Rechecked 2026-10-04:** [base.md](../../agents-md/base.md) now requires CLI
≥ 2.1.280 for recorded commits and says to try update, recheck, then
uninstall/reinstall only if still stale. The 2.1.277/2.1.280 metadata fixes do
not prove bundle contents refresh or that the historical version gate is fixed;
2.1.283 file-recovery fixes do not prove content refresh either. Keep the
file-based check for [_agent-guidance#175](https://github.com/Adam-S-Daniel/_agent-guidance/issues/175)
until a controlled fixture on CLI ≥ 2.1.280 compares `installPath` contents
and recorded SHA before and after `claude plugin update`: pinned commits,
branch/tag sources, and a same-version new commit. Compare `claude plugin list
--json` fields against `installed_plugins.json` before switching the check's
source. No live plugin update was performed.

#### 6. `claude plugin validate` checks added after the CI pin (2.1.223)

- [v2.1.233](https://github.com/anthropics/claude-code/releases/tag/v2.1.233), published 2026-08-14T22:20Z
  > Improved `claude plugin validate` to check a bare `.claude/skills` directory, reporting SKILL.md files whose frontmatter fails to parse
- [v2.1.259](https://github.com/anthropics/claude-code/releases/tag/v2.1.259), published 2026-09-02T22:33Z
  > Added `--json` to `claude plugin validate` for a machine-readable validation report
- [v2.1.281](https://github.com/anthropics/claude-code/releases/tag/v2.1.281), published 2026-09-23T19:19Z
  > Added MCP server checks to `claude plugin validate`: it reports `.mcp.json` entries that would be silently dropped at load, undeclared `${user_config.*}` references, and insecure URLs
- [v2.1.281](https://github.com/anthropics/claude-code/releases/tag/v2.1.281), published 2026-09-23T19:19Z
  > Fixed `claude plugin validate` reporting `privacyPolicyUrl`, `supportUrl` and other listing metadata keys in plugin.json as unknown fields
- [v2.1.281](https://github.com/anthropics/claude-code/releases/tag/v2.1.281), published 2026-09-23T19:19Z
  > Improved plugin hook-failure errors to name the offending plugin, and added a `claude plugin validate` warning when a shell-form hook leaves `${CLAUDE_PLUGIN_ROOT}` unquoted (it breaks on plugin paths with spaces)

**Issues:** [adam-agentskills#11](https://github.com/Adam-S-Daniel/adam-agentskills/issues/11)

#### 7. Marketplace refresh and plugin install flow

- [v2.1.221](https://github.com/anthropics/claude-code/releases/tag/v2.1.221), published 2026-08-04T00:14Z
  > Changed `/plugin install` to refresh a stale marketplace catalog and retry before reporting a plugin not found
- [v2.1.221](https://github.com/anthropics/claude-code/releases/tag/v2.1.221), published 2026-08-04T00:14Z
  > Changed plugins installed from `/plugin` to activate immediately when safe, instead of always requiring `/reload-plugins`
- [v2.1.232](https://github.com/anthropics/claude-code/releases/tag/v2.1.232), published 2026-08-13T23:29Z
  > `/plugin install plugin@marketplace` now refreshes the marketplace first, so newly published plugins install without a manual marketplace update
- [v2.1.268](https://github.com/anthropics/claude-code/releases/tag/v2.1.268), published 2026-09-10T20:30Z
  > Improved `/plugin`: installing, enabling or disabling a plugin now takes effect when you close the menu; `/reload-plugins` is no longer needed afterwards
- [v2.1.275](https://github.com/anthropics/claude-code/releases/tag/v2.1.275), published 2026-09-17T22:33Z
  > Fixed `claude plugin marketplace update` deleting a GitHub marketplace's local copy when the fetch failed and the marketplace was named after its repository
- [v2.1.280](https://github.com/anthropics/claude-code/releases/tag/v2.1.280), published 2026-09-22T16:38Z
  > Fixed background plugin marketplace auto-update ignoring git credential helpers, so private-repo marketplaces were re-cloned every run or never updated

**Issues:** [adam-agentskills#12](https://github.com/Adam-S-Daniel/adam-agentskills/issues/12), [adam-agentskills-private#25](https://github.com/Adam-S-Daniel/adam-agentskills-private/issues/25)

#### 8. Built-in tooling that overlaps the registry's own: `/skill-doctor`, `claude plugin eval`

- [v2.1.261](https://github.com/anthropics/claude-code/releases/tag/v2.1.261), published 2026-09-04T19:58Z
  > Added `/skill-doctor` to show which loaded skills go unused and what they cost in context, so you can prune them
- [v2.1.269](https://github.com/anthropics/claude-code/releases/tag/v2.1.269), published 2026-09-11T19:17Z
  > Added `claude plugin eval`: run a plugin's eval suite against Claude Code and get scored, reproducible results (JSON + HTML report); see `claude plugin eval --help`

**Issues:** [adam-agentskills#13](https://github.com/Adam-S-Daniel/adam-agentskills/issues/13), [skills-evals#193](https://github.com/Adam-S-Daniel/skills-evals/issues/193)

#### 9. Which instructions subagents and headless runs load

- [v2.1.271](https://github.com/anthropics/claude-code/releases/tag/v2.1.271), published 2026-09-14T22:12Z
  > Added `omitClaudeMd` to agent frontmatter and `--agents` JSON, letting custom and plugin subagents run without user, project and local CLAUDE.md files; managed policy files still load
- [v2.1.277](https://github.com/anthropics/claude-code/releases/tag/v2.1.277), published 2026-09-18T18:06Z
  > Improved session start-up for SDK and headless (`-p`) use: the first turn no longer waits on the per-directory CLAUDE.md lookup
- [v2.1.281](https://github.com/anthropics/claude-code/releases/tag/v2.1.281), published 2026-09-23T19:19Z
  > Fixed `--setting-sources` (and SDK `settingSources`) not being forwarded to spawned sessions: teammates, `/bg`, `claude agents` sessions and `--worktree --tmux` now start with the parent's restriction

**Issues:** [_agent-guidance#176](https://github.com/Adam-S-Daniel/_agent-guidance/issues/176), [skills-evals#194](https://github.com/Adam-S-Daniel/skills-evals/issues/194)

#### 10. New models vs. the CLI versions the eval workflows pin

- [v2.1.219](https://github.com/anthropics/claude-code/releases/tag/v2.1.219), published 2026-07-24T17:14Z
  > Added Claude Opus 5 (`claude-opus-5`), now the default Opus model — 1M context, fast mode at $10/$50 per Mtok
- [v2.1.223](https://github.com/anthropics/claude-code/releases/tag/v2.1.223), published 2026-08-06T00:52Z
  > Changed auto-compact to keep sessions on unrecognized model IDs within the assumed context window instead of letting them grow past it; set `CLAUDE_CODE_DISABLE_UNKNOWN_MODEL_WINDOW_ENFORCEMENT=1` to restore the previous behavior
- [v2.1.233](https://github.com/anthropics/claude-code/releases/tag/v2.1.233), published 2026-08-14T22:20Z
  > Improved print mode diagnostics: a `[claude-code:unrecognized_model]` line is written to stderr when a request goes out for a model ID Claude Code doesn't recognize; map it with `modelOverrides` to silence
- [v2.1.257](https://github.com/anthropics/claude-code/releases/tag/v2.1.257), published 2026-09-01T17:53Z
  > Added Claude Fable 5.1 (`claude-fable-5-1`), now the default Fable model — 1M context, $10/$50 per Mtok with $0.25/Mtok cache reads
- [v2.1.280](https://github.com/anthropics/claude-code/releases/tag/v2.1.280), published 2026-09-22T16:38Z
  > Added Claude Opus 5.5 (`claude-opus-5-5`), now the default Opus model — 1M context, $4/$20 per Mtok with $0.20/Mtok cache reads

**Issues:** [skills-evals#195](https://github.com/Adam-S-Daniel/skills-evals/issues/195)

#### 11. Cloud sessions can attach a repo from a different owner

- [v2.1.282](https://github.com/anthropics/claude-code/releases/tag/v2.1.282), published 2026-09-24T18:38Z
  > [Cloud sessions] Added attaching a repository from a different GitHub owner, such as a fork's upstream, to a running cloud session that already has one, including sessions started from Slack

**Issues:** [_agent-guidance#177](https://github.com/Adam-S-Daniel/_agent-guidance/issues/177)

**Rechecked 2026-10-04:** [base.md](../../agents-md/base.md) already removed
the cross-owner refusal; its session-reach disclaimer remains valid. For
[_agent-guidance#177](https://github.com/Adam-S-Daniel/_agent-guidance/issues/177),
the owner still needs to attempt attaching a `jodidaniel` repo to an
`Adam-S-Daniel` cloud session and record the result, including a Slack-started
session if that variant is covered. No attachment was attempted.

#### 12. Cloud environment network access

- [v2.1.239](https://github.com/anthropics/claude-code/releases/tag/v2.1.239), published 2026-08-21T19:54Z
  > Claude Code on the web: requests from Bash and other tools to non-API anthropic.com hosts (e.g. www, docs) now go through the session's network proxy, so your environment's allowed domains apply
- [v2.1.275](https://github.com/anthropics/claude-code/releases/tag/v2.1.275), published 2026-09-17T22:33Z
  > [Claude Code on the web] Fixed cloud environments with a very long allowed-domains list saving fine and then failing every session start; saving now fails up front and says how much to trim
- [v2.1.277](https://github.com/anthropics/claude-code/releases/tag/v2.1.277), published 2026-09-18T18:06Z
  > [Claude Code on the web] Fixed a cloud environment saved with Custom network access and no domains silently reverting to Trusted; the dialog now asks for at least one domain

**Issues:** [_agent-guidance#178](https://github.com/Adam-S-Daniel/_agent-guidance/issues/178)

**Rechecked 2026-10-07 (UTC):** Release quotes and dates were re-fetched from
the GitHub release API; all three original quotes agree with the upstream
[CHANGELOG at `765f236fe1bfcc678e0ec59af9170fb7d6771a3a`](https://github.com/anthropics/claude-code/blob/765f236fe1bfcc678e0ec59af9170fb7d6771a3a/CHANGELOG.md#21239), including [v2.1.275](https://github.com/anthropics/claude-code/blob/765f236fe1bfcc678e0ec59af9170fb7d6771a3a/CHANGELOG.md#21275) and [v2.1.277](https://github.com/anthropics/claude-code/blob/765f236fe1bfcc678e0ec59af9170fb7d6771a3a/CHANGELOG.md#21277).
The [network allowlist changelog](network-allowlist-claude-environments.CHANGELOG.md)
records the existing mechanics, and [merged PR #239](https://github.com/Adam-S-Daniel/_agent-guidance/pull/239)
already fixed them. No domain changes are justified from this workstation;
live probes of `docs.anthropic.com`, `code.claude.com` and `www.anthropic.com`
in the actual cloud environment's My Whitelist remain pending. This
`_agent-guidance` follow-up remains open; no live behavior was measured.

#### 13. Auto-memory files, index limits and project directories

- [v2.1.210](https://github.com/anthropics/claude-code/releases/tag/v2.1.210), published 2026-07-14T23:45Z
  > Memory writes that leave a MEMORY.md index over its read limit now produce an explicit error instead of silent truncation
- [v2.1.211](https://github.com/anthropics/claude-code/releases/tag/v2.1.211), published 2026-07-15T23:02Z
  > Improved the memory index over-limit warning to measure only loaded content, excluding frontmatter and HTML comments
- [v2.1.214](https://github.com/anthropics/claude-code/releases/tag/v2.1.214), published 2026-07-18T01:20Z
  > Added an ISO `modified` timestamp to memory file frontmatter
- [v2.1.214](https://github.com/anthropics/claude-code/releases/tag/v2.1.214), published 2026-07-18T01:20Z
  > Fixed memory frontmatter values being silently truncated at an inline `#` when memory files are saved
- [v2.1.224](https://github.com/anthropics/claude-code/releases/tag/v2.1.224), published 2026-08-07T04:00Z
  > Fixed long (>200 char) project paths resolving to another project's session directory under a shared sanitized prefix; session list, rename, fork, delete and `/resume` no longer cross projects
- [v2.1.228](https://github.com/anthropics/claude-code/releases/tag/v2.1.228), published 2026-08-11T19:50Z
  > Fixed session cleanup deleting contents inside a project's memory folder
- [v2.1.234](https://github.com/anthropics/claude-code/releases/tag/v2.1.234), published 2026-08-17T20:20Z
  > Added the optional `CLAUDE_CODE_PROJECT_DIR_NAME` environment variable: hosts that give each session its own config directory can choose a short name for the per-project transcript directory
- [v2.1.268](https://github.com/anthropics/claude-code/releases/tag/v2.1.268), published 2026-09-10T20:30Z
  > Improved the MEMORY.md truncation warning to say how many lines were cut and where the cut starts
- [v2.1.273](https://github.com/anthropics/claude-code/releases/tag/v2.1.273), published 2026-09-15T20:23Z
  > Fixed `permissions.blockReadsOutsideWorkingDirectories`: a memory directory chosen by a repository's settings is no longer loaded into the prompt, recalled, indexed, or used by memory extraction

**Issues:** [_agent-guidance#179](https://github.com/Adam-S-Daniel/_agent-guidance/issues/179), [adam-agentskills#14](https://github.com/Adam-S-Daniel/adam-agentskills/issues/14), [claude-memory-map#48](https://github.com/Adam-S-Daniel/claude-memory-map/issues/48)

**Rechecked 2026-10-07 (UTC):** All nine quotes and release dates match the
fetched release bodies and the pinned upstream [CHANGELOG at
`765f236fe1bfcc678e0ec59af9170fb7d6771a3a`](https://github.com/anthropics/claude-code/blob/765f236fe1bfcc678e0ec59af9170fb7d6771a3a/CHANGELOG.md#21214).
[memory-home.sh](../../.claude/hooks/memory-home.sh) and
[run-tests.sh](../../test/run-tests.sh) are covered by [merged PR #237](https://github.com/Adam-S-Daniel/_agent-guidance/pull/237),
which already tests timestamps, quoted hashes, URL anchors, literal short-path
hashes, and ordinary short and long project-directory fixtures. Those fixtures
do not measure the CLI-selected directory with
`CLAUDE_CODE_PROJECT_DIR_NAME`. The current [session documentation](https://code.claude.com/docs/en/sessions#name-the-project-directory-yourself),
checked 2026-10-07, documents names of 1–64 letters, digits, hyphens or
underscores, excluding Windows device names; it says the variable is ignored
unless `CLAUDE_CONFIG_DIR` is also set, and auto-memory uses
`projects/<name>/memory`. The [environment-variable documentation](https://code.claude.com/docs/en/env-vars)
confirms this is a launch environment variable, not a settings `env` entry.
The documented naming contract is unverified in a live CLI launch. This
`_agent-guidance` follow-up remains open; no live behavior was measured. No
parser edits were made.
The [README intro](../../README.md#memory-notes-outside-a-repo) and
[hook header](../../.claude/hooks/memory-home.sh) now describe the documented
project-name path. The existing `projects/*/memory/*.md` scan covers these
names, including the existing selected-name `p` fixture.

#### 14. Instruction-size warnings

- [v2.1.206](https://github.com/anthropics/claude-code/releases/tag/v2.1.206), published 2026-07-10T01:45Z
  > Added a `/doctor` check that proposes trimming checked-in `CLAUDE.md` files by cutting content Claude could derive from the codebase
- [v2.1.281](https://github.com/anthropics/claude-code/releases/tag/v2.1.281), published 2026-09-23T19:19Z
  > Improved the large CLAUDE.md startup notice to also count instruction files together, so many mid-sized files and @-imports are caught

**Issues:** [_agent-guidance#180](https://github.com/Adam-S-Daniel/_agent-guidance/issues/180)

**Rechecked 2026-10-07 (UTC):** Both quotes and dates match the fetched release
bodies and pinned upstream [CHANGELOG sections for v2.1.206 and v2.1.281](https://github.com/anthropics/claude-code/blob/765f236fe1bfcc678e0ec59af9170fb7d6771a3a/CHANGELOG.md#21206), [including the v2.1.281 entry](https://github.com/anthropics/claude-code/blob/765f236fe1bfcc678e0ec59af9170fb7d6771a3a/CHANGELOG.md#21281).
The [README notice](../../README.md#claude-codes-instruction-size-notice)
and [merged PR #239](https://github.com/Adam-S-Daniel/_agent-guidance/pull/239)
already document the aggregated notice. Current
[memory documentation](https://code.claude.com/docs/en/memory#my-claudemd-is-too-large)
says the combined limit counts each `CLAUDE.md`, rules and `@import` file, but
does not establish a numeric limit. The README's bundle-derived threshold
remains identified as a 2.1.289 observation. The owner still needs to measure
the real multi-repo startup notice; no budget changes or real CLI runs were
made here. This confirms the notice's scope but gives no measured threshold for
this account's repositories. This `_agent-guidance` follow-up remains open; no
live behavior was measured.

#### 15. Worktree-isolated subagents can no longer reach the main checkout

- [v2.1.210](https://github.com/anthropics/claude-code/releases/tag/v2.1.210), published 2026-07-14T23:45Z
  > Fixed `isolation: 'worktree'` subagents being able to run git-mutating commands against the main repo checkout instead of their own isolated worktree
- [v2.1.216](https://github.com/anthropics/claude-code/releases/tag/v2.1.216), published 2026-07-20T22:14Z
  > Fixed worktree-isolated subagents redirecting git into the shared checkout via `git -C`, `--git-dir`, or `GIT_DIR`/`GIT_WORK_TREE`
- [v2.1.222](https://github.com/anthropics/claude-code/releases/tag/v2.1.222), published 2026-08-04T22:39Z
  > Fixed worktree-isolated sessions and their subagents being able to run destructive git commands against the main checkout; isolation now applies to file edits and Bash in every session type

**Issues:** [adam-agentskills#15](https://github.com/Adam-S-Daniel/adam-agentskills/issues/15)

#### 16. Claude Code on the web renamed to cloud sessions

- [v2.1.274](https://github.com/anthropics/claude-code/releases/tag/v2.1.274), published 2026-09-17T00:12Z
  > Changed the `/status` GitHub line to read "Cloud sessions", and `/web-setup`, `/ultrareview`, and teleport messages to say "cloud session" instead of "Claude Code on the web"
- [v2.1.277](https://github.com/anthropics/claude-code/releases/tag/v2.1.277), published 2026-09-18T18:06Z
  > [Claude Code on the web] Changed the admin Claude Code setting labeled "Web" to "Cloud sessions" and removed the redundant read-only Mobile row beneath it

**Issues:** [claude-memory-map#49](https://github.com/Adam-S-Daniel/claude-memory-map/issues/49)
