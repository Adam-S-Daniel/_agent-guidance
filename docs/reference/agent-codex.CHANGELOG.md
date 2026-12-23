# Changelog — Codex releases that may affect the fleet

Tracks [Codex's release log](https://github.com/openai/codex/releases)
against the repos named in each entry. Twin file, same structure:
[`agent-claude-code.CHANGELOG.md`](agent-claude-code.CHANGELOG.md).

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
[`agent-codex.DISCREPANCIES.md`](agent-codex.DISCREPANCIES.md). Before
writing a new entry, re-check that file's open discrepancies against the new
window ([process](agent-discrepancy-process.md), last section).

## Entries

### 2026-12-23 — 0.180.0 through 0.180.0

- **Checked:** 2026-12-23T02:10Z, [release log](https://github.com/openai/codex/releases)
- **Latest version in the change log:** [0.180.0](https://github.com/openai/codex/releases/tag/rust-v0.180.0), published 2026-12-23T01:47Z
- **Window:** 0.180.0 (2026-12-23T01:47Z), the first stable release after 0.179.0: 1 stable release, 182 bullets (16 note bullets in new features, bug fixes and documentation and chores, plus a pull request list; the 2 in group 1 are indexed). Pre-releases (`-alpha`) excluded. The publish time is read from the tag page's `datetime` attribute, in UTC.
- **Source text:** the GitHub release list pages 1 to 3 (page 3 holds `rust-v0.179.0`, the previous entry's last version) and the tag page. Pre-release tags above and below 0.180.0 were excluded.
- **Repos considered:** all 19 in `repos.yml` `cron_coverage.fleet`, each fetched at its remote default-branch head (reached: `_agent-guidance` 2298c70, `acsi-kit` 06c4fe2, `adam-agentskills` a72c86f, `adam-agentskills-private` c2b1f94, `adamdaniel.ai` 7c2d8bf, `ai-usage-dashboard` 40472c2, `aws-estate` 4d552f1, `claude-memory-map` f6efa79, `claude-plan-usage-estimator` 26ca83d, `claude-platform` 86f1db4, `cms-platform` 3530b88, `fastmail-actions` a1f0264, `jodidaniel.com` cf1d957 (owner `jodidaniel`), `repo-settings` 29ef6dd, `rss-inator` 980aa63, `security-alerts` 277103e, `skills-evals` 107ca21, `verify-actions-lock` 8a7c4a3, `wsl-automation` 208a679; `aws-estate` and `claude-platform` were attached with `add_repo`), and assessed from two read-only inventories of those heads.

#### 1. Eligible workspace-write sessions default to auto review

- [0.180.0](https://github.com/openai/codex/releases/tag/rust-v0.180.0), published 2026-12-23T01:47Z (bullet 0.180.0/2)
  ```text
  Eligible workspace-write sessions now default to automatic approval review, while respecting explicit reviewer choices and managed policies. (#68884)
  ```
- [0.180.0](https://github.com/openai/codex/releases/tag/rust-v0.180.0), published 2026-12-23T01:47Z (bullet 0.180.0/128)
  ```text
  #68884 Default to auto review for eligible workspace-write sessions @jif-oai
  ```

**Issues:** [wsl-automation#183](https://github.com/Adam-S-Daniel/wsl-automation/issues/183). `wsl-automation` marks folders trusted in `~/.codex/config.toml` and keeps a Codex remote-control daemon, and no file in it sets `approvals_reviewer`, so approval requests there may now be decided by a model. Not measured here.

No other group met the name-the-surface bar. Considered and dropped: the Linux sandbox symlink and bind-mount fixes (0.180.0/11 and /134; no fleet file claims anything about Codex's sandbox there); the skill catalog items (0.180.0/97 and /147; in the source they act on the read-by-name catalog, and the parser in `_agent-guidance`'s `scripts/check-codex-cloud-skills.py` is already tracked for catalog shape changes in [_agent-guidance#729](https://github.com/Adam-S-Daniel/_agent-guidance/issues/729)); the new `codex exec` flags (0.180.0/0 and /1; no fleet script passes them or needs them); diagnostic logs on by default (0.180.0/15; no fleet file documents those logs); and `incremental_exec_tools` on by default (0.180.0/78; no fleet file depends on the tool declaration shape).

### 2026-12-18 — 0.179.0 through 0.179.0

- **Checked:** 2026-12-18T02:14Z, [release log](https://github.com/openai/codex/releases)
- **Latest version in the change log:** [0.179.0](https://github.com/openai/codex/releases/tag/rust-v0.179.0), published 2026-12-17T22:51Z
- **Window:** 0.179.0 (2026-12-17T22:51Z), the first stable release after 0.178.0: 1 stable release, 180 bullets (16 note bullets in new features, bug fixes, documentation and chores, plus a pull request list; the 4 in groups 1 and 2 are indexed). Pre-releases (`-alpha`) excluded. The publish time is read from the tag page's `datetime` attribute, in UTC.
- **Source text:** the GitHub release list pages 1 and 2 and the tag page. Page 1 holds `rust-v0.179.0` and `rust-v0.178.0` (the previous entry's last version) as its only stable releases, neither marked Pre-release; the tag page returned HTTP 200 and carries no Pre-release label.
- **Repos considered:** all 19 in `repos.yml` `cron_coverage.fleet`, each read at its remote default-branch head after a fresh fetch (reached: `_agent-guidance` b27c3a9, `acsi-kit` 83a4af0, `adam-agentskills` 2faf8cc, `adam-agentskills-private` 020dda9, `adamdaniel.ai` ba9203d, `ai-usage-dashboard` 07d7596, `aws-estate` f131d81, `claude-memory-map` 7d2209e, `claude-plan-usage-estimator` 310612c, `claude-platform` f64a1c0, `cms-platform` d4c2831, `fastmail-actions` 5f4a2d0, `jodidaniel.com` b3a762c (owner `jodidaniel`), `repo-settings` c68b62f, `rss-inator` ca12960, `security-alerts` 3ebdf2e, `skills-evals` 074189d, `verify-actions-lock` fd1ac9b, `wsl-automation` 43b2765; `aws-estate` and `claude-platform` were attached with `add_repo`), and assessed with a fleet grep of the local checkouts.

#### 1. External-agent memory import is on by default

- [0.179.0](https://github.com/openai/codex/releases/tag/rust-v0.179.0), published 2026-12-17T22:51Z (bullet 0.179.0/148)
  ```text
  #68286 Enable external agent memory import by default @aramaraju-oai
  ```

**Issues:** [_agent-guidance#828](https://github.com/Adam-S-Daniel/_agent-guidance/issues/828). `_agent-guidance`'s ADR 0015 addendum tested the importer on 0.161.0 with `features.external_agent_memory_import=true` and recorded that "a default-disabled control detected the fabricated session but no memory item"; that control may no longer hold. The item is in the release's pull request list, not its notes. Not measured here.

#### 2. Skill catalog grouping and description length

- [0.179.0](https://github.com/openai/codex/releases/tag/rust-v0.179.0), published 2026-12-17T22:51Z (bullet 0.179.0/98)
  ```text
  #68032 Configure skill tool deferral and description length per model @paris-oai
  ```
- [0.179.0](https://github.com/openai/codex/releases/tag/rust-v0.179.0), published 2026-12-17T22:51Z (bullet 0.179.0/173)
  ```text
  #68348 List skills across enabled authorities by default @adaley-openai
  ```
- [0.179.0](https://github.com/openai/codex/releases/tag/rust-v0.179.0), published 2026-12-17T22:51Z (bullet 0.179.0/174)
  ```text
  #68354 Hide redundant authority labels in the grouped skill catalog @adaley-openai
  ```

**Issues:** [_agent-guidance#729](https://github.com/Adam-S-Daniel/_agent-guidance/issues/729) (open, labeled `agent-blocked` and `needs-owner`; it tracks 0.176.0's skill catalog changes, and no new issue is filed). The same surface is touched again: `scripts/check-codex-cloud-skills.py` parses each `### Available skills` line, and the three items change the catalog's description length per model, which authorities it lists and how they are labeled. The three items are in the release's pull request list, not its notes.

No other group met the name-the-surface bar. Considered and dropped: the warning about deprecated `-c` overrides (0.179.0/172; no fleet script passes `-c` to `codex`); the sandbox items (0.179.0/6, /7, /50, /99 and /108: approval of a retry outside the sandbox, symlink aliases and the removed Landlock enforcement; no fleet file names Landlock or documents how such a retry is approved); `skills.list` and `skills.read` app-server changes (0.179.0/62 and /142; no fleet file calls them); the `--approve-for-me` resume fix (0.179.0/123; no fleet file passes it); MCP startup and OAuth callback fixes (0.179.0/8 and /171; no fleet file configures an MCP server for Codex).

### 2026-12-16 — 0.178.0 through 0.178.0

- **Checked:** 2026-12-16T02:30Z, [release log](https://github.com/openai/codex/releases)
- **Latest version in the change log:** [0.178.0](https://github.com/openai/codex/releases/tag/rust-v0.178.0), published 2026-12-15T22:13Z
- **Window:** 0.178.0 (2026-12-15T22:13Z), the first stable release after 0.177.4: 1 stable release, 84 bullets. Pre-releases (`-alpha`) excluded. The publish time is read from the tag page's `datetime` attribute, in UTC.
- **Source text:** the GitHub release list page 1 and the tag page. Page 1 holds `rust-v0.178.0` and `rust-v0.177.4` (the previous entry's last version) as its only stable releases, neither marked Pre-release; the tag page returned HTTP 200, carries no Pre-release label and is marked Latest.
- **Repos considered:** all 19 in `repos.yml` `cron_coverage.fleet`, each read at its remote default-branch head with `git ls-remote` after the checkout (reached: `_agent-guidance` b38591e, `acsi-kit` b2d70eb, `adam-agentskills` 4443148, `adam-agentskills-private` 73fb5e7, `adamdaniel.ai` 9a7e04b, `ai-usage-dashboard` bae2a92, `aws-estate` 9f5608c, `claude-memory-map` 76bba3a, `claude-plan-usage-estimator` 0909952, `claude-platform` 03ec276, `cms-platform` a147dfa, `fastmail-actions` dec2750, `jodidaniel.com` 204c870 (owner `jodidaniel`), `repo-settings` 13035dd, `rss-inator` 771dbd8, `security-alerts` 971bbe8, `skills-evals` 855a799, `verify-actions-lock` 32ed769, `wsl-automation` 9d771c0; `aws-estate` and `claude-platform` were attached with `add_repo`), and assessed with a fleet grep of the local checkouts.

No group. The bullets were read against the fleet's Codex surfaces (the plugin `hooks.json` handlers, `AGENTS.md` loading, `codex remote-control start` in `wsl-automation`, skill discovery). Considered and dropped: `codex exec --json` reporting more event kinds and `codex exec resume` and `fork` keeping the saved model (0.178.0/5 and 0.178.0/7; the only `codex exec --json` text in the fleet is a process-list fixture in `wsl-automation`'s keeper tests); opt-in workspace roots in hook inputs (0.178.0/61; additive and opt-in); faster skill discovery (0.178.0/72; no behavior change named). The open Codex `/import` discrepancy is untouched by this release.

### 2026-12-13 — 0.177.4 through 0.177.4

- **Checked:** 2026-12-13T02:10Z, [release log](https://github.com/openai/codex/releases)
- **Latest version in the change log:** [0.177.4](https://github.com/openai/codex/releases/tag/rust-v0.177.4), published 2026-12-12T21:59Z
- **Window:** 0.177.4 (2026-12-12T21:59Z), the first stable release after 0.177.3: 1 stable release. It has no notes (only a link to the full changelog). Pre-releases (`-alpha`) excluded. The publish time is read from the tag page's `datetime` attribute, in UTC.
- **Source text:** the GitHub release list page 1 and the tag page. Page 1 holds `rust-v0.177.4`, `rust-v0.177.3` (the previous entry's last version), `rust-v0.177.1` and `rust-v0.176.1`, none of them marked Pre-release; the tag page returned HTTP 200 and carries no Pre-release label.
- **Repos considered:** all 19 in `repos.yml` `cron_coverage.fleet`, each read at its remote default-branch head with `git ls-remote` (reached: `_agent-guidance` 51cef8b, `acsi-kit` b666e21, `adam-agentskills` 3c6133c, `adam-agentskills-private` ba1e1c8, `adamdaniel.ai` df6dbfe, `ai-usage-dashboard` 5f1e691, `aws-estate` 9d3b994, `claude-memory-map` 5a0aafc, `claude-plan-usage-estimator` af20cd8, `claude-platform` 7b4315b, `cms-platform` 6462201, `fastmail-actions` 74b5393, `jodidaniel.com` a467d44 (owner `jodidaniel`), `repo-settings` 528cff6, `rss-inator` 0df5b3a, `security-alerts` 8da961b, `skills-evals` fa252fc, `verify-actions-lock` 9b620a3, `wsl-automation` a25222c). `aws-estate` and `claude-platform` were attached this run with `add_repo` (read access).

No group: 0.177.4 has no notes, so there is nothing to index or triage. The open Codex `/import` discrepancy is untouched by this release.

### 2026-12-12 — 0.176.1 through 0.177.3

- **Checked:** 2026-12-12T02:06Z, [release log](https://github.com/openai/codex/releases)
- **Latest version in the change log:** [0.177.3](https://github.com/openai/codex/releases/tag/rust-v0.177.3), published 2026-12-11T23:26Z
- **Window:** 0.176.1 (2026-12-11T04:46Z), 0.177.1 (2026-12-11T05:52Z) and 0.177.3 (2026-12-11T23:26Z), the first stable releases after 0.177.0: 3 stable releases. 0.176.1 and 0.177.1 have no notes (only a link to the full changelog); 0.177.3 has 2 bullets (0.177.3/0 and 0.177.3/1). 0.177.2 has no tag on the list pages and is skipped as a gap. Pre-releases (`-alpha`) excluded. The publish time is read from the tag page's `datetime` attribute, in UTC.
- **Source text:** the GitHub release list pages 1 and 2 and the tag pages. Page 1 holds `rust-v0.177.3` (marked Latest), `rust-v0.177.1`, `rust-v0.177.0` (the previous entry's last version) and `rust-v0.176.1`, none of them marked Pre-release; the three tag pages returned HTTP 200 and carry no Pre-release label.
- **Repos considered:** all 19 in `repos.yml` `cron_coverage.fleet`, each read at its remote default-branch head after a fresh fetch (reached: `_agent-guidance` b0522a7, `acsi-kit` bd15999, `adam-agentskills` d9bdeed, `adam-agentskills-private` 73094f3, `adamdaniel.ai` 65b79f9, `ai-usage-dashboard` 4f449a2, `aws-estate` 9d3b994, `claude-memory-map` 4da5cf1, `claude-plan-usage-estimator` 64aca11, `claude-platform` 7b4315b, `cms-platform` 50d6c2e, `fastmail-actions` 74b5393, `jodidaniel.com` fcf7754 (owner `jodidaniel`), `repo-settings` 69c30d7, `rss-inator` 8f71a96, `security-alerts` 0343c5d, `skills-evals` 4114eec, `verify-actions-lock` 6f05bae, `wsl-automation` a89d2fa), and assessed with a fleet grep of those fetches. `aws-estate` joined the list on 2026-12-11 or 2026-12-12 and was attached this run with `add_repo` (read access); it was not in the session's repository list at the start.

No group met the name-the-surface bar. The notes cover the default model in Codex's bundled catalog (GPT-6.3 Astra, 0.177.3/0) and hiding unsupported reasoning options on Bedrock and Vertex AI (0.177.3/1). Considered and dropped: no fleet file names a Codex default model or its bundled catalog (a fleet grep for model names found none for Codex), and none uses Codex on Bedrock or Vertex AI. 0.176.1 and 0.177.1 have no notes. The open Codex `/import` discrepancy is untouched by these releases.

### 2026-12-11 — 0.176.0 through 0.177.0

- **Checked:** 2026-12-11T02:25Z, [release log](https://github.com/openai/codex/releases)
- **Latest version in the change log:** [0.177.0](https://github.com/openai/codex/releases/tag/rust-v0.177.0), published 2026-12-11T00:32Z
- **Window:** 0.176.0 (2026-12-10T19:52Z) and 0.177.0 (2026-12-11T00:32Z), the first stable releases after 0.175.0: 2 stable releases, 15 and 11 note bullets (new features, bug fixes, documentation, chores) plus a pull request list each (the 2 indexed items in group 1 are both in 0.176.0's pull request list: 0.176.0/86 and 0.176.0/95, counting the notes first). Pre-releases (`-alpha`) excluded. The publish time is read from the tag page's `datetime` attribute, in UTC.
- **Source text:** the GitHub release list pages 1 to 3 and the tag pages. Page 1 holds `rust-v0.177.0` (marked Latest) and `rust-v0.175.0`, the previous entry's last version; `rust-v0.176.0` is on none of pages 1 to 3 of the list (page 2 holds only its alphas), but its tag page returns HTTP 200, carries no Pre-release label (an alpha's tag page does), has a published time, and `git ls-remote` lists the tag with no alpha suffix, so it is taken as a stable release.
- **Repos considered:** all 18 in `repos.yml` `cron_coverage.fleet`, each read at its remote default-branch head after a fresh fetch (reached: `_agent-guidance` 40ef5c4, `acsi-kit` bd15999, `adam-agentskills` 0f3d6ca, `adam-agentskills-private` 73094f3, `adamdaniel.ai` 65b79f9, `ai-usage-dashboard` 859b261, `claude-memory-map` 4da5cf1, `claude-plan-usage-estimator` 64aca11, `claude-platform` c897678, `cms-platform` 50d6c2e, `fastmail-actions` b4da14d, `jodidaniel.com` fcf7754 (owner `jodidaniel`), `repo-settings` 69c30d7, `rss-inator` 8f71a96, `security-alerts` 0343c5d, `skills-evals` 4114eec, `verify-actions-lock` 6f05bae, `wsl-automation` a89d2fa), and assessed with a fleet grep of those fetches. `claude-platform` joined the list on 2026-12-10 and was attached this run with `add_repo` (read access); it was not in the session's repository list at the start.

#### 1. Skill catalog entries may lose descriptions and compress paths

- [0.176.0](https://github.com/openai/codex/releases/tag/rust-v0.176.0), published 2026-12-10T19:52Z (bullet 0.176.0/86)
  ```text
  #65791 Compress reconstructible host skill paths in prompts @adaley-openai
  ```
- [0.176.0](https://github.com/openai/codex/releases/tag/rust-v0.176.0), published 2026-12-10T19:52Z (bullet 0.176.0/95)
  ```text
  #65812 Omit skill descriptions from model-facing catalogs by default @adaley-openai
  ```

**Issues:** [_agent-guidance#729](https://github.com/Adam-S-Daniel/_agent-guidance/issues/729). `scripts/check-codex-cloud-skills.py` parses each `### Available skills` line as `- name: description (file: /path/SKILL.md)` and `docs/codex-cloud.md` documents the `$HOME/.agents/skills/<name>/SKILL.md` path, so a catalog without descriptions or with compressed paths may fail the check. Not measured; the two items are in the release's pull request list, not its notes.

No other group met the name-the-surface bar. Considered and dropped: manual approval review as the new default (0.176.0/0; no fleet file sets `approvals_reviewer` or relies on the old default, and the unattended runs use `codex exec`); `codex exec --json` now reporting message phases and subagent creation events (0.176.0/5; no fleet script parses its events); `codex exec review` ending when Git cannot resolve its target (0.176.0/9; none is run); more time for loading project instructions (0.177.0/7; the guidance reaches Codex as user instructions, so the 32 KiB `project_doc_max_bytes` budget in `docs/codex-cloud.md` is untouched); hook arguments no longer in model metadata (0.177.0/8; the fleet's shared hooks are `PreToolUse` and do not read model metadata); a `UserPromptSubmit` hook message item in 0.176.0's pull request list (no fleet Codex hook uses that event; the credit lane's `UserPromptSubmit` hook is Claude Code only); TUI, Vim mode, plugin, Windows sandbox and Cloud picker notes.

### 2026-12-09 — 0.175.0 through 0.175.0

- **Checked:** 2026-12-09T02:30Z, [release log](https://github.com/openai/codex/releases)
- **Latest version in the change log:** [0.175.0](https://github.com/openai/codex/releases/tag/rust-v0.175.0), published 2026-12-09T01:53Z
- **Window:** 0.175.0 (2026-12-09T01:53Z), the first stable release after 0.174.0: 1 stable release, 16 note bullets (new features, bug fixes, documentation, chores; the 1 in group 1 is indexed) plus a pull request list. Pre-releases (`-alpha`) excluded. The publish time is read from the tag page's `datetime` attribute, in UTC; the release was published about eleven minutes before this run started.
- **Source text:** the GitHub release list page 1 and the tag page; page 1 holds `rust-v0.175.0`, and the previous entry's last version, 0.174.0, is on a later page (read at the previous run). The tag page is not marked Pre-release.
- **Repos considered:** all 17 in `repos.yml` `cron_coverage.fleet`, each read at its remote default-branch head with `git ls-remote` (reached: `_agent-guidance` 26bcde5, `acsi-kit` 1bec0f6, `adam-agentskills` 8d0239c, `adam-agentskills-private` f393ead, `adamdaniel.ai` 9e2ec2b, `ai-usage-dashboard` 8a38e9d, `claude-memory-map` 0bbdda5, `claude-plan-usage-estimator` 7e2f22a, `cms-platform` ef05da6, `fastmail-actions` cb621c7, `jodidaniel.com` 5eeb65c (owner `jodidaniel`), `repo-settings` db1d986, `rss-inator` f0d7e04, `security-alerts` f71385d, `skills-evals` 4da35c7, `verify-actions-lock` 0b30383, `wsl-automation` 263ef7a), and assessed with a fleet grep of fresh fetches of the local checkouts (`origin/main`).

#### 1. The legacy `codex cloud` commands are removed

- [0.175.0](https://github.com/openai/codex/releases/tag/rust-v0.175.0), published 2026-12-09T01:53Z (bullet 0.175.0/15)
  ```text
  Removed the legacy codex cloud and codex apply commands. Use codex exec --cloud for non-interactive Cloud runs. (#65173, #65586)
  ```

**Issues:** [wsl-automation#147](https://github.com/Adam-S-Daniel/wsl-automation/issues/147). `wsl-automation`'s `scripts/sync-codex-cloud-environments.sh` (line 192) runs `codex cloud list --limit 1` as its credential-refresh step and exits 1 when it fails, so on 0.175.0 or later the `Codex Cloud Environment Sync` task may stop before it reconciles anything; no test reads a stub `codex`.

No other group met the name-the-surface bar. The notes also cover `codex exec --cloud`, `/diff` across the worktree, `tui.max_conversation_width`, keyboard shortcut layers, custom provider rate limits in `/status`, plugin-declared hooks in `plugin.json`, image paste responsiveness in WSL, `--add-dir` preservation, `--approve-for-me` carry-over, interruptible `codex exec`, theme refresh and documentation. Considered and dropped: the deprecation of `-c` and `--config` for non-legacy keys (0.175.0/14; no fleet script passes `-c` to `codex`, and `wsl-automation`'s `tests/KeeperRestore.Tests.ps1` (line 676) only holds a process-list line with `-c` as test data); plugin-declared hooks (optional and new; the fleet's Codex hooks register through `hooks.json` and `register-codex-hook.sh`); the `--add-dir`, `codex exec` interrupt and WSL paste fixes (no fleet claim depends on them).

### 2026-12-04 — 0.174.0 through 0.174.0

- **Checked:** 2026-12-04T02:30Z, [release log](https://github.com/openai/codex/releases)
- **Latest version in the change log:** [0.174.0](https://github.com/openai/codex/releases/tag/rust-v0.174.0), published 2026-12-04T02:05Z
- **Window:** 0.174.0 (2026-12-04T02:05Z), the first stable release after 0.173.0: 1 stable release, 17 note bullets (new features, bug fixes, documentation, chores) plus a pull request list, none indexed (no group). Pre-releases (`-alpha`) excluded. The publish time is read from the tag page's `datetime` attribute, in UTC; the release was published about a minute before this run started.
- **Source text:** the GitHub release list page 1 and the tag page; page 1 holds `rust-v0.174.0`, and the previous entry's last version, 0.173.0, is on the list's later pages (read at the previous run).
- **Repos considered:** all 17 in `repos.yml` `cron_coverage.fleet`, each read at its remote default-branch head (heads as in the Claude Code entry of the same date).

No group met the name-the-surface bar. The notes cover `codex --cloud` and `codex resume --cloud`, the Agent Command Center, `/diff` and file citations, reasoning summary choices in `/config`, Vertex AI and custom gateway sign-in, a tabbed `/status`, Cloud reconnection, read-only chat restrictions on resume, sandbox symlink and junction checks, `codex exec` approval handling, multiline pastes, bidirectional text, signed remote plugin archives and ripgrep 16.0.0. Considered and dropped: `codex exec` honoring configured approvals (no fleet workflow or script runs `codex exec`; `acsi-kit`'s hook registration script only mentions it in a comment); the sandbox and read-only resume fixes (`wsl-automation` registers the Codex tasks disabled by default and its keeper only checks the `codex remote-control` daemon, which these notes do not touch); `/status` (no fleet file parses it); and the Cloud reconnection items (no fleet file depends on `codex --cloud`). The open Codex `/import` discrepancy is untouched by this release.

**Issues:** none.

### 2026-12-03 — 0.173.0 through 0.173.0

- **Checked:** 2026-12-03T02:30Z, [release log](https://github.com/openai/codex/releases)
- **Latest version in the change log:** [0.173.0](https://github.com/openai/codex/releases/tag/rust-v0.173.0), published 2026-12-02T02:16Z
- **Window:** 0.173.0 (2026-12-02T02:16Z), the first stable release after 0.172.0: 1 stable release, 14 note bullets (new features, bug fixes, documentation, chores) plus a pull request list of 85 entries, none indexed (no group). Pre-releases (`-alpha`) excluded. The publish time is read from the tag page's `datetime` attribute, in UTC. The 2026-12-02 run saw this tag with no published release; it now has one.
- **Source text:** the GitHub release list pages 1 and 2 and the tag page; page 1 holds `rust-v0.173.0`, and the previous entry's last version, 0.172.0, is on page 2 of the list.
- **Repos considered:** all 17 in `repos.yml` `cron_coverage.fleet`, each read at its remote default-branch head (heads as in the Claude Code entry of the same date).

No group met the name-the-surface bar. The notes cover status line alignment, Mermaid and LaTeX rendering in the terminal, MCP connection sharing on by default, `onFailure` blocking for command and MCP tool hooks, `features.daemon_updates` in managed requirements, OAuth discovery for config servers, sidebar previews, pasted image paths and WebSocket error reporting. Considered and dropped: `onFailure` (optional and new; the fleet's Codex hooks in `register-codex-hook.sh` and the `adam-agentskills` harness-agnostic `hooks.json` set no such key, so nothing changes) and the daemon-update switch (`wsl-automation`'s keeper only checks that the `codex app-server ... --managed-daemon` process is alive and does not depend on updates).

**Issues:** none.

### 2026-11-24 — 0.172.0 through 0.172.0

- **Checked:** 2026-11-24T02:25Z, [release log](https://github.com/openai/codex/releases)
- **Latest version in the change log:** [0.172.0](https://github.com/openai/codex/releases/tag/rust-v0.172.0), published 2026-11-24T00:03Z
- **Window:** 0.172.0 (2026-11-24T00:03Z), the first stable release after 0.171.0: 1 stable release, 15 note bullets (new features, bug fixes, documentation, chores) plus a pull request list, none indexed (no group). Pre-releases (`-alpha`) excluded. The publish time is read from the tag page's `datetime` attribute, in UTC.
- **Source text:** the GitHub release list page 1 and the tag page; page 1 included `rust-v0.171.0`, the previous entry's last version.
- **Repos considered:** all 16 in `repos.yml` `cron_coverage.fleet`, each read at the head of its local checkout (heads as in the Claude Code entry of the same date).

No group met the name-the-surface bar. The notes cover thread links, Tab completion for slash commands, agent command center navigation, lazily started optional MCP servers, a per-tool approval reviewer, Bedrock Runtime selection, `codex exec resume` restoring saved sandbox permissions, remote-session paths, provider error reporting, the bundled `openai-docs` skill and Code Mode gRPC. Considered and dropped: `codex exec resume` (fleet uses of `codex exec` are in `register-codex-hook.sh`, the memory-audit evidence files and `wsl-automation`'s remote-control checks, none of which resume a session) and the lazily started MCP servers (no fleet file configures a stdio MCP server for Codex).

**Issues:** none.

### 2026-11-20 — 0.171.0 through 0.171.0

- **Checked:** 2026-11-20T02:15Z, [release log](https://github.com/openai/codex/releases)
- **Latest version in the change log:** [0.171.0](https://github.com/openai/codex/releases/tag/rust-v0.171.0), published 2026-11-20T00:44Z
- **Window:** 0.171.0 (2026-11-20T00:44Z), the first stable release after 0.170.0: 1 stable release, 14 note bullets (new features, bug fixes, chores) plus a 339-line pull request list, none indexed (no group). Pre-releases (`-alpha`) excluded. The publish time is read from the tag page's `datetime` attribute, in UTC.
- **Source text:** the GitHub release list page 1 and the tag page; page 1 included `rust-v0.170.0`, the previous entry's last version.
- **Repos considered:** all 16 in `repos.yml` `cron_coverage.fleet`, each read at the head of its local checkout (heads as in the Claude Code entry of the same date).

No group met the name-the-surface bar. The notes cover GPT-6.2 model catalog entries (Sol as the default selection), the TUI workspace, undo and redo shortcuts, `codex exec --remote`, `/rc` and `/remote`, statusline MCP providers, session-resume and approval fixes, and a Rust 1.99.1 toolchain update. Considered and dropped: `/rc` and `/remote` (the `wsl-automation` keeper tests the daemon process, `codex app-server ... --remote-control ... --managed-daemon`, which the notes do not say changes) and the npm wrapper's repeated-signal forwarding (no fleet script signals a `codex` wrapper).

**Issues:** none.

### 2026-11-19 — 0.170.0 through 0.170.0

- **Checked:** 2026-11-19T02:20Z, [release log](https://github.com/openai/codex/releases)
- **Latest version in the change log:** [0.170.0](https://github.com/openai/codex/releases/tag/rust-v0.170.0), published 2026-11-18T03:40Z
- **Window:** 0.170.0 (2026-11-18T03:40Z), the first stable release after 0.169.1: 1 stable release, 58 bullets, none indexed (no group). Pre-releases (`-alpha`) excluded. The publish time is read from the tag page's `datetime` attribute, in UTC.
- **Source text:** the GitHub release list page 1 and the tag page; page 1 included `rust-v0.169.1`, the previous entry's last version.
- **Repos considered:** all 16 in `repos.yml` `cron_coverage.fleet`, each read at the head of its local checkout (heads as in the Claude Code entry of the same date).

No group met the name-the-surface bar. The notes cover realtime voice, OpenTelemetry header refresh, same-named MCP servers across environments, MCP OAuth races, Cloud reconnection and sandbox permission-profile fixes; no fleet file depends on any of them.

**Issues:** none.

### 2026-11-18 — 0.169.1 through 0.169.1

- **Checked:** 2026-11-18T02:20Z, [release log](https://github.com/openai/codex/releases)
- **Latest version in the change log:** [0.169.1](https://github.com/openai/codex/releases/tag/rust-v0.169.1), published 2026-11-17T22:21Z
- **Window:** 0.169.1 (2026-11-17T22:21Z), the first stable release after 0.169.0: 1 stable release with no notes (its page says "No verified release highlights available" and lists only a full-changelog compare link, so no bullets are indexed). Pre-releases (`-alpha`) excluded. The publish time is read from the tag page's `datetime` attribute, in UTC.
- **Source text:** the GitHub release list pages 1-2 and the tag page; page 2 included `rust-v0.169.0`, the previous entry's last version.
- **Repos considered:** all 16 in `repos.yml` `cron_coverage.fleet`; this run did not re-read their heads and relied on local checkouts, so none is newly assessed.

No notes, so no group.

**Issues:** none.

### 2026-11-13 — 0.167.1 through 0.169.0

- **Checked:** 2026-11-13T17:40Z, [release log](https://github.com/openai/codex/releases)
- **Latest version in the change log:** [0.169.0](https://github.com/openai/codex/releases/tag/rust-v0.169.0), published 2026-11-13T08:37Z
- **Window:** 0.167.1 (2026-11-10T21:32Z), 0.167.2 (2026-11-11T22:44Z), 0.168.0 (2026-11-13T03:54Z) and 0.169.0 (2026-11-13T08:37Z), the first stable releases after 0.167.0: 4 stable releases, 32 highlight bullets (not individually indexed: no group was drafted). Pre-releases (`-alpha`) excluded. Publish times are read from the tag pages' `datetime` attribute, in UTC.
- **Source text:** the GitHub release list pages 1-3 and the four tag pages; page 3 included `rust-v0.167.0`, the previous entry's last version.
- **Repos considered:** all 14 in `repos.yml` `cron_coverage.fleet`; this run did not re-read their heads and relied on local checkouts, so none is newly assessed beyond a fleet grep.

No group met the name-the-surface bar. The closest was 0.169.0's note that `codex exec` keeps project configuration and MCP servers disabled in untrusted directories (new `--trust` flag): `docs/evidence/codex-trust-and-daemon-0160.md` already records that missing trust disables the project config layer, and `scripts/register-codex-hook.sh` only names `--dangerously-bypass-hook-trust`, so nothing documented changes. A grep of the fleet for `multi_agent`, `tui_workspace` and `codex review` found no use outside the vendor repo.

**Issues:** none.

### 2026-11-06 — 0.167.0 through 0.167.0

- **Checked:** 2026-11-06T02:10Z, [release log](https://github.com/openai/codex/releases)
- **Latest version in the change log:** [0.167.0](https://github.com/openai/codex/releases/tag/rust-v0.167.0), published 2026-11-06T01:40Z
- **Window:** 0.167.0 (published 2026-11-06T01:40Z), the first stable release after 0.166.0: 1 stable release, 136 bullets (not individually indexed: no group was drafted). Pre-releases (`-alpha`) excluded. Publish time read from the tag page's `datetime` attribute, UTC.
- **Source text:** the GitHub release list page 1 and the tag page; page 1 included `rust-v0.166.0`, the previous entry's last version.
- **Repos considered:** all 14 in `repos.yml` `cron_coverage.fleet`; this run did not re-read their heads and relied on local checkouts, so none is newly assessed beyond a fleet grep.

No group met the name-the-surface bar. The highlights (`codex agents --no-daemon`, backend switching in the session picker, image previews, a Vertex AI setup wizard, system proxy opt-in, network approval prompt fixes) and the hook, plugin and `permissions.network` changelog lines touch no command line, setting or documented behavior in the fleet. The new `--no-daemon` flag is on `codex agents` only; the `codex app-server ... --managed-daemon` liveness check in wsl-automation is unchanged by this release's notes.

**Issues:** none.

### 2026-10-30 — 0.166.0 through 0.166.0

- **Checked:** 2026-10-30T01:20Z, [release log](https://github.com/openai/codex/releases)
- **Latest version in the change log:** [0.166.0](https://github.com/openai/codex/releases/tag/rust-v0.166.0), published 2026-10-29T19:47Z
- **Window:** 0.166.0 (published 2026-10-29T19:47Z), the first stable release after 0.165.0: 1 stable release, 19 highlight bullets (not individually indexed: no group was drafted). Pre-releases (`-alpha`) excluded. Publish time read from the tag page's `datetime` attribute, UTC.
- **Source text:** the GitHub release list pages 1-2 and the tag page; the pages walked included `rust-v0.165.0`, the previous entry's last version.
- **Repos considered:** all 14 in `repos.yml` `cron_coverage.fleet`; this run did not re-read their heads and relied on the 2026-10-22 reach list, so none is newly assessed beyond a fleet grep (local checkouts present).

No group met the name-the-surface bar. The highlights (transcript selection, `codex queue --resume`, `codex doctor --network-only`, GPT-6.1 Terra in the model catalogs, approval and permission settings kept across resume and fork, app-server startup and shutdown race fixes) touch no command line, setting or documented behavior in the fleet. One changelog line was read closely: "Replace the npm wrapper with the native binary using execve" (#57513). `wsl-automation`'s `Test-CodexRemoteControl` matches `pgrep -af codex` lines, and its pattern accepts a bare or path-prefixed `codex` command as well as a `node`-prefixed one, with the same `app-server ... --remote-control ... --managed-daemon` arguments, so an exec'd native binary still matches. The open `/import` discrepancy in `agent-codex.DISCREPANCIES.md` is not touched by any bullet and stays open. Claude Code: no stable release after 2.1.312 (`git ls-remote --tags` ends at `v2.1.312`).

### 2026-10-29 — 0.165.0 through 0.165.0

- **Checked:** 2026-10-29T01:20Z, [release log](https://github.com/openai/codex/releases)
- **Latest version in the change log:** [0.165.0](https://github.com/openai/codex/releases/tag/rust-v0.165.0), published 2026-10-27T20:09Z
- **Window:** 0.165.0 (published 2026-10-27T20:09Z), the first stable release after 0.164.0: 1 stable release, 12 highlight bullets (only the one in group 1 is indexed). Pre-releases (`-alpha`) excluded. Publish time read from the tag page's `datetime` attribute, UTC.
- **Source text:** the GitHub release list pages 1-2 and the tag page; the pages walked included `rust-v0.164.0`, the previous entry's last version.
- **Repos considered:** all 14 in `repos.yml` `cron_coverage.fleet`; this run did not re-read their heads and relied on the 2026-10-22 reach list, so none is newly assessed beyond a fleet grep (local checkouts present).

#### 1. Memory v2 default for fresh profiles

- [0.165.0](https://github.com/openai/codex/releases/tag/rust-v0.165.0), published 2026-10-27T20:09Z (bullet 0.165.0/5)
  ```text
  Enabled memory v2 by default for fresh profiles and added support for importing external-agent memories into it. (#56211, #56414)
  ```

**Issues:** [_agent-guidance#363](https://github.com/Adam-S-Daniel/_agent-guidance/issues/363) (`agent-ready`).

No other group met the name-the-surface bar. A fleet grep for `memory v2`, `memories_v2`, `model_provider` and `gpt-6` found Codex memory references only in `_agent-guidance` (`scripts/audit-codex-memory.py`, ADR 0015, `test/fixtures/build-codex-memory.py`, covered by group 1) and `wsl-automation`'s Codex cloud-environment sync, which names no changed setting. The other highlights (built-in Google Cloud Vertex AI provider, GPT-6.1 Terra in the model catalogs, session-picker repository filter, experimental attached thread forks, reasoning-effort changes mid-conversation, and fixes to TUI approval-reviewer defaults, MCP request cancellation, queued agent messages, model-not-found retries and marketplace URL validation) touch no command line, setting or documented behavior in the fleet. The open `/import` discrepancy in `agent-codex.DISCREPANCIES.md` is not contradicted or fixed by any bullet (the import bullet concerns memory v2, not session availability) and stays open. Claude Code: no stable release after 2.1.312.

### 2026-10-24 — 0.164.0 through 0.164.0

- **Checked:** 2026-10-24T01:20Z, [release log](https://github.com/openai/codex/releases)
- **Latest version in the change log:** [0.164.0](https://github.com/openai/codex/releases/tag/rust-v0.164.0), published 2026-10-23T04:48Z
- **Window:** 0.164.0 (published 2026-10-23T04:48Z), the first stable release after 0.163.0: 1 stable release, 14 highlight bullets (not individually indexed: no group was drafted). Pre-releases (`-alpha`) excluded. Publish time read from the tag page's `datetime` attribute, UTC.
- **Source text:** the GitHub release list pages 1-2 and the tag page; the pages walked included `rust-v0.163.0`, the previous entry's last version.
- **Repos considered:** same 14 as the Claude Code entry of this date, relying on the 2026-10-22 reach list.

No group met the name-the-surface bar. The highlights (`/presets`, inline `/model` and `/permissions` arguments, enterprise MCP sign-in, credential masking, Bedrock wizard, compaction and resume fixes, daemon log bounding and install pruning) touch no command line or documented behavior in the fleet; `wsl-automation`'s keeper still identifies the `codex app-server ... --remote-control ... --managed-daemon` process by its arguments, which no bullet changes. The open `/import` discrepancy in `agent-codex.DISCREPANCIES.md` is not touched by any highlight bullet and stays open.

### 2026-10-22 — 0.162.1 through 0.163.0

- **Checked:** 2026-10-22T01:08Z, [release log](https://github.com/openai/codex/releases)
- **Latest version in the change log:** [0.163.0](https://github.com/openai/codex/releases/tag/rust-v0.163.0), published 2026-10-15T21:30Z
- **Window:** 0.162.1 (published 2026-10-09T19:44Z) and 0.163.0 (published 2026-10-15T21:30Z), the first stable releases after 0.162.0, in publish order: 2 stable releases, 18 highlight bullets (2 + 16; not individually indexed: no group was drafted). Pre-releases (`-alpha`) excluded. Publish times read from each tag page's `datetime` attribute, UTC. The 2026-10-21 run did not cover Codex, so this entry spans 13 days.
- **Source text:** the GitHub release list pages 1-3 and both tag pages; the pages walked included `rust-v0.162.0`, the previous entry's last version.
- **Repos considered:** all 14 in `repos.yml` `cron_coverage.fleet`, each reached (working-tree head read): `_agent-guidance` 506f9d2 (the `persistent/vendor-changelog` checkout; origin/main is ahead), `adam-agentskills` 59c8c74, `adam-agentskills-private` 2465891, `adamdaniel.ai` ab557c5, `ai-usage-dashboard` 09d9845, `claude-memory-map` 676d7f9, `cms-platform` 3b0a799, `fastmail-actions` f3c799f, `GHA-bench` bf0f9875 (archived, read-only), `jodidaniel.com` 3626102, `repo-settings` a9dc5ea, `rss-inator` 346595f, `skills-evals` b644ea2, `wsl-automation` baa2d20.

No group met the name-the-surface bar. A grep of the fleet for `zsh_path`, `shell_zsh`, `managed-daemon`, `remote-control`, `app-server`, `codex exec`, `/daemon` and `/keymap` found only `wsl-automation` (the keeper runs `codex remote-control start` and identifies the `codex app-server ... --remote-control --managed-daemon` process by its arguments) and `_agent-guidance`'s evidence notes on the daemon. The 0.162.1 startup fix (feature-settings mismatch with a running background server) and the 0.163.0 `/daemon` restart and remote-control preference changes do not alter that command line or any documented behavior; no fleet file names the retired patched-zsh shell flags. The open `/import` discrepancy in `agent-codex.DISCREPANCIES.md` is not touched by any highlight bullet and stays open.

### 2026-10-09 — 0.162.0 through 0.162.0

- **Checked:** 2026-10-09T01:25Z, [release log](https://github.com/openai/codex/releases)
- **Latest version in the change log:** [0.162.0](https://github.com/openai/codex/releases/tag/rust-v0.162.0), published 2026-10-08T18:55Z
- **Window:** 0.162.0 (published 2026-10-08T18:55Z), the first stable release after 0.161.0: 1 stable release, 14 highlight bullets (not individually indexed: no group was drafted). Pre-releases (`-alpha`) excluded. Publish time read from the tag page's `datetime` attribute, UTC.
- **Source text:** the GitHub release list pages 1-2 and the tag page; the pages walked included `rust-v0.161.0`, the previous entry's last version.
- **Repos considered:** all 14 in `repos.yml` `cron_coverage.fleet` (`ai-usage-dashboard` is new since the 2026-10-08 entry, which listed 13), each reached (working-tree head read): `_agent-guidance` 962a9d7, `adam-agentskills` 746881e, `adam-agentskills-private` 43e8448, `adamdaniel.ai` 3d1c2c0, `ai-usage-dashboard` 5115bdc (anonymous shallow clone, read-only), `claude-memory-map` 9873811, `cms-platform` 9dd9454, `fastmail-actions` 760ee52, `GHA-bench` bf0f987, `jodidaniel.com` 713c807, `repo-settings` c062ce2, `rss-inator` 49297d6, `skills-evals` 2fb97f8, `wsl-automation` 9303b57.

No group met the name-the-surface bar. The release covers TUI, transcript and Command Center features, sandbox fixes, Windows installer packaging and model-provider options. A grep of the fleet for `codex exec`, `codex app-server`, `codex remote-control` and `apply_patch` found only `wsl-automation`, which identifies the `codex app-server ... --remote-control --managed-daemon` process by its arguments and runs `codex remote-control start`; no bullet changes those commands or flags, and the remote-control reconnect back-off appears only in the PR list, not in the highlights. `ai-usage-dashboard` reads `~/.codex/auth.json`, which no bullet touches. The open `/import` discrepancy in `agent-codex.DISCREPANCIES.md` is unchanged: nothing in this release's notes mentions `/import`.

### 2026-10-08 — 0.161.0 through 0.161.0

- **Checked:** 2026-10-08T01:20Z, [release log](https://github.com/openai/codex/releases)
- **Latest version in the change log:** [0.161.0](https://github.com/openai/codex/releases/tag/rust-v0.161.0), published 2026-10-07T15:58Z
- **Window:** 0.161.0 (published 2026-10-07T15:58Z), the first stable release after 0.160.1: 1 stable release (not individually indexed: no group was drafted). Pre-releases (`-alpha`) excluded. Publish time read from the tag page's `datetime` attribute, UTC.
- **Source text:** the GitHub release list page 1 and the tag page; the page walked included `rust-v0.160.1`, the previous entry's last version.
- **Repos considered:** all 13 in `repos.yml` `cron_coverage.fleet`, each reached (working-tree head read): `_agent-guidance` 11e53c9, `adam-agentskills` b552eb2, `adam-agentskills-private` acb07c2, `adamdaniel.ai` 6ff477d, `claude-memory-map` c4e5e1e, `cms-platform` 86ae606, `fastmail-actions` a0522c5, `GHA-bench` 21916084, `jodidaniel.com` e75f43a, `repo-settings` 7b63640, `rss-inator` f9fe3a8, `skills-evals` 9b7f610, `wsl-automation` 20f7246.

No group met the name-the-surface bar. A grep of the fleet for `gpt-`, `cyber`, `daybreak`, `/mcp login`, `auth.json` and keyring found only `wsl-automation`'s `sync-codex-cloud-environments.sh`, which reads `auth.json`; the release's keyring line is a documentation change ("Authentication guidance now accounts for keyring storage"), not a changed behavior, so no issue was filed.

### 2026-10-06 — 0.160.1 through 0.160.1

- **Checked:** 2026-10-06T01:15Z, [release log](https://github.com/openai/codex/releases)
- **Latest version in the change log:** [0.160.1](https://github.com/openai/codex/releases/tag/rust-v0.160.1), published 2026-10-05T18:29Z
- **Window:** 0.160.1 (published 2026-10-05T18:29Z), the first stable release after 0.160.0: 1 stable release, 2 bullets (0.160.1/0: preserve `SYSTEMROOT`, `TEMP` and `TMP` when launching remote stdio MCP servers on Windows; 0.160.1/1: the backport changelog line). Pre-releases (`-alpha`) excluded. Publish time read from the tag page's `datetime` attribute, UTC.
- **Source text:** the GitHub release list pages 1-2 and the tag page; the pages walked included `rust-v0.160.0`, the previous entry's last version.
- **Repos considered:** all 13 in `repos.yml` `cron_coverage.fleet`, each reached (working-tree head read): `_agent-guidance` fe83f32, `adam-agentskills` 9c35b2e, `adam-agentskills-private` 10b02f6, `adamdaniel.ai` b9b91b3, `claude-memory-map` c9497b6, `cms-platform` c6d3125, `fastmail-actions` b268cde, `GHA-bench` 4f165b48, `jodidaniel.com` cc75080, `repo-settings` 6f1e7a6, `rss-inator` 8dce2eb, `skills-evals` a2c129e, `wsl-automation` a9e16c1.

No group met the name-the-surface bar: the release is a Windows remote-MCP environment backport, and no fleet repo configures remote stdio MCP servers for Codex, so no issue was filed.

### 2026-10-02 — 0.160.0 through 0.160.0

- **Checked:** 2026-10-02T01:20Z, [release log](https://github.com/openai/codex/releases)
- **Latest version in the change log:** [0.160.0](https://github.com/openai/codex/releases/tag/rust-v0.160.0), published 2026-10-01T20:19Z
- **Window:** 0.160.0 (published 2026-10-01T20:19Z), the first stable release after 0.159.3: 1 stable release, 13 highlight bullets (not individually indexed: no group was drafted). Pre-releases (`-alpha`) excluded. Publish time read from the tag page's `datetime` attribute, UTC.
- **Source text:** the GitHub release list pages 1-2 and the tag page; the pages walked included `rust-v0.159.3`, the previous entry's last version.
- **Repos considered:** all 13 in `repos.yml` `cron_coverage.fleet`, each reached (working-tree head read): `_agent-guidance` d4ed931, `adam-agentskills` ca1e575, `adam-agentskills-private` e488539, `adamdaniel.ai` 7a54558, `claude-memory-map` 52c2306, `cms-platform` 5f1bcd3, `fastmail-actions` df3c001, `GHA-bench` 67e67ff8, `jodidaniel.com` c203ff2, `repo-settings` 2596138, `rss-inator` f3ee6b4, `skills-evals` 4368def, `wsl-automation` f05a86a.

No group met the name-the-surface bar: the highlights are TUI, Windows sandbox, Guardian review, SQLite and plugin-manifest caching changes, and no fleet repo depends on any of them, so no issue was filed.

### 2026-10-01 — 0.159.3 through 0.159.3

- **Checked:** 2026-10-01T01:20Z, [release log](https://github.com/openai/codex/releases)
- **Latest version in the change log:** [0.159.3](https://github.com/openai/codex/releases/tag/rust-v0.159.3), published 2026-09-30T22:57Z
- **Window:** 0.159.3 (published 2026-09-30T22:57Z), the first stable release after 0.159.2: 1 stable release, 1 bullet (0.159.3/0: optional account security setup reminders for ChatGPT-signed-in local sessions). Pre-releases (`-alpha`) excluded. Publish time read from the tag page's `datetime` attribute, UTC.
- **Source text:** the GitHub release list pages 1-2 and the tag page; the pages walked included `rust-v0.158.0`, an earlier entry's version, and `rust-v0.159.2`, the previous entry's last version.
- **Repos considered:** all 13 in `repos.yml` `cron_coverage.fleet`, each reached (working-tree head read): `_agent-guidance` f951789, `adam-agentskills` ca1e575, `adam-agentskills-private` e488539, `adamdaniel.ai` c827165, `claude-memory-map` 52c2306, `cms-platform` fffc5db, `fastmail-actions` df3c001, `GHA-bench` 67e67ff8, `jodidaniel.com` be8eaa5, `repo-settings` 2596138, `rss-inator` f3ee6b4, `skills-evals` 4368def, `wsl-automation` f05a86a.

No group met the name-the-surface bar: the one bullet is a ChatGPT sign-in UI reminder, and no fleet repo depends on it, so no issue was filed.

### 2026-09-30 — 0.159.0 through 0.159.2

- **Checked:** 2026-09-30T17:08Z, [release log](https://github.com/openai/codex/releases)
- **Latest version in the change log:** [0.159.2](https://github.com/openai/codex/releases/tag/rust-v0.159.2), published 2026-09-29T23:57Z
- **Window:** 0.159.0 (published 2026-09-29T08:05Z) through 0.159.2: 3 stable releases, 16 bullets indexed (0.159.0/0-13, 0.159.1/0, 0.159.2/0; the release-note highlights, not the trailing per-PR "Changelog" lists). Pre-releases (`-alpha`) excluded. Publish times read from each tag page's `datetime` attribute, UTC: 0.159.1 2026-09-29T20:32Z, 0.159.2 2026-09-29T23:57Z.
- **Source text:** the GitHub release list pages 1-2 and each release's tag page; the pages walked included `rust-v0.158.0`, the previous entry's last version.
- **Repos considered:** all 13 in `repos.yml` `cron_coverage.fleet`, each reached (working-tree head read): `_agent-guidance` 6655756, `adam-agentskills` 41d223e, `adam-agentskills-private` f5d5d9e, `adamdaniel.ai` 4aa1acf, `claude-memory-map` d86a4da, `cms-platform` 7cbbe4c, `fastmail-actions` 4b092d6, `GHA-bench` a7cb9ec8, `jodidaniel.com` 92441f8, `repo-settings` a5f4781, `rss-inator` f3ee6b4, `skills-evals` cb3b084, `wsl-automation` 0ec6313.

No group met the name-the-surface bar: a grep of the fleet for `prompt_suggestions`, `plugin-creator`, `instant_interrupt`, GPT-6 model names and `.aws` sandbox paths found no Codex dependency on any of them, so no issue was filed.

### 2026-09-28 — 0.157.1 through 0.158.0

- **Checked:** 2026-09-28T21:26Z, [release log](https://github.com/openai/codex/releases) (`DRY_RUN`, `SCOPE=codex`)
- **Latest version in the change log:** [0.158.0](https://github.com/openai/codex/releases/tag/rust-v0.158.0), published 2026-09-28T05:07Z
- **Window:** 0.157.1 (published 2026-09-26T01:02Z; no notes) through 0.158.0: 2 stable releases, 11 bullets indexed (0.157.1/none, 0.158.0/0-10). Pre-releases (`-alpha`) excluded. Publish times read from each tag page's `datetime` attribute, UTC.
- **Source text:** the GitHub release list pages 1-2 and each release's tag page; the pages walked included `rust-v0.157.0`, the previous entry's last version.
- **Repos considered:** all 13 in `repos.yml` `cron_coverage.fleet`, each reached (default-branch head read): `_agent-guidance` 85e3d8d, `adam-agentskills` 9a754d1, `adam-agentskills-private` 3bb77f4, `adamdaniel.ai` 61893ff, `claude-memory-map` 62c5bd4, `cms-platform` 21810a6, `fastmail-actions` ae5e1ca, `GHA-bench` 8b1c7c2, `jodidaniel.com` 3e61a3a, `repo-settings` 523215d, `rss-inator` a10cfd9, `skills-evals` 18e5839, `wsl-automation` ce73630.

No groups: a keyword grep over all 13 repos found the fleet's Codex dependencies to be the `AGENTS.md` chain, `codex debug prompt-input`, the SessionStart hook and its trust flag (`register-codex-hook.sh`), and the plugin-compatibility notes in `adam-agentskills`. None of the 0.158.0 bullets (copy-on-select, MCP OAuth client secrets, exec-server bearer tokens, transparent image backgrounds, terminal input approval, sandbox and Mermaid fixes, command completion events) touches one, so no issue is filed. 0.157.1's notes say only that release highlights could not be determined.

### 2026-09-25 — 0.144.1 through 0.157.0

- **Checked:** 2026-09-25T16:20Z, [release log](https://github.com/openai/codex/releases)
- **Latest version in the change log:** [0.157.0](https://github.com/openai/codex/releases/tag/rust-v0.157.0), published 2026-09-25T02:31Z
- **Window:** 0.144.1, the latest release on 2026-07-10 (published 2026-07-09T23:02Z; 0.144.2 followed on 2026-07-13), through 0.157.0: 29 stable releases. Pre-releases (`-alpha`) excluded; 0.149.1 has no notes.
- **Source text:** the GitHub release pages; for 0.152.0 onward, cross-checked against OpenAI's changelog feed, which mirrors the release bodies.
- **Repos considered:** `Adam-S-Daniel/_agent-guidance`, `adam-agentskills`, `adam-agentskills-private`, `claude-memory-map` and `skills-evals`, the five attached to the session that wrote this entry. Other fleet repos, including the `jodidaniel` owner's, were not assessed.

#### 1. Project trust now gates project `AGENTS.md` and workspace helpers

- [0.147.0](https://github.com/openai/codex/releases/tag/rust-v0.147.0), published 2026-08-07T01:41Z
  > Require explicit trust for unfamiliar local projects and enforce managed authentication restrictions before credentials are used. (#36960, #37132)
- [0.150.0](https://github.com/openai/codex/releases/tag/rust-v0.150.0), published 2026-08-26T19:37Z
  > Untrusted projects no longer supply project-level `AGENTS.md` instructions, and managed deny-read rules remain enforced after permission changes. (#39837, #40004)
- [0.154.0](https://github.com/openai/codex/releases/tag/rust-v0.154.0), published 2026-09-09T22:35Z
  > Startup avoids running workspace-controlled helpers before trust is established, and the macOS sandbox blocks terminal input injection. (#42324, #42590)

**Issues:** [_agent-guidance#181](https://github.com/Adam-S-Daniel/_agent-guidance/issues/181)

#### 2. Background server on by default; instruction refresh

- [0.148.0](https://github.com/openai/codex/releases/tag/rust-v0.148.0), published 2026-08-18T22:26Z
  > Model switches and settings updates no longer leave stale instructions behind or change an active turn midstream. (#37260, #38785)
- [0.154.0](https://github.com/openai/codex/releases/tag/rust-v0.154.0), published 2026-09-09T22:35Z
  > Windows sessions can now share a background Codex server, with daemon lifecycle commands and managed updates. (#42405, #42392)
- [0.156.0](https://github.com/openai/codex/releases/tag/rust-v0.156.0), published 2026-09-22T19:51Z
  > Update the local background server through `/daemon`, or bypass it with `--no-daemon`. (#45854, #46088)
- [0.157.0](https://github.com/openai/codex/releases/tag/rust-v0.157.0), published 2026-09-25T02:31Z
  > Enabled automatic background-server startup for eligible interactive sessions, with recovery choices when server settings are incompatible. (#47179, #47318)

**Issues:** [_agent-guidance#182](https://github.com/Adam-S-Daniel/_agent-guidance/issues/182)

#### 3. Plugins, marketplaces and skill catalogs

- [0.146.0](https://github.com/openai/codex/releases/tag/rust-v0.146.0), published 2026-07-29T01:42Z
  > Support Agent Plugins manifests, workspace plugin publishing, and additional plugin marketplaces for Amazon Bedrock and Claude Code. (#35105, #35254, #34931, #34979)
- [0.146.0](https://github.com/openai/codex/releases/tag/rust-v0.146.0), published 2026-07-29T01:42Z
  > Retain more available skills under tight context budgets and warn when skill catalogs must be truncated. (#34732, #34738, #34997)
- [0.147.0](https://github.com/openai/codex/releases/tag/rust-v0.147.0), published 2026-08-07T01:41Z
  > Install portable Agent Plugins and search across local, personal, workspace, and remote plugin catalogs. (#36544, #36409, #36919, #36796)
- [0.151.0](https://github.com/openai/codex/releases/tag/rust-v0.151.0), published 2026-08-29T09:55Z
  > Plugin catalogs now combine per-repository configuration and report invalid project marketplaces without hiding valid plugins. (#41208)
- [0.153.0](https://github.com/openai/codex/releases/tag/rust-v0.153.0), published 2026-09-03T01:37Z
  > The plugin CLI can list, install, and remove plugins from remote marketplaces. (#42150)
- [0.154.0](https://github.com/openai/codex/releases/tag/rust-v0.154.0), published 2026-09-09T22:35Z
  > Existing sessions pick up newly installed plugin tools and refresh skills and hooks after external plugin upgrades or rollbacks. (#42284, #42593, #42990)

**Issues:** [adam-agentskills#16](https://github.com/Adam-S-Daniel/adam-agentskills/issues/16)

#### 4. `/import` of Claude Code settings and project-scoped memories

- [0.145.0](https://github.com/openai/codex/releases/tag/rust-v0.145.0), published 2026-07-21T18:21Z
  > Expanded `/import` to migrate Cursor and Claude Code settings, MCP servers, plugins, sessions, commands, and project-scoped memories. (#31672, #33411, #33426, #33444)
- [0.147.0](https://github.com/openai/codex/releases/tag/rust-v0.147.0), published 2026-08-07T01:41Z
  > Import Cursor-managed skills and synchronize changes to imported Claude and Cursor conversations without creating duplicates. (#36361, #36356, #35623)
- [0.157.0](https://github.com/openai/codex/releases/tag/rust-v0.157.0), published 2026-09-25T02:31Z
  > Made `/import` available in remote sessions and local background-server sessions. (#47317)

**Issues:** [_agent-guidance#183](https://github.com/Adam-S-Daniel/_agent-guidance/issues/183)
