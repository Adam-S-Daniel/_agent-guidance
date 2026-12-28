# Comment: the same first-session miss happens for plugins in user settings, on 2.1.347

- **Vendor repo:** `anthropics/claude-code`
- **Form:** comment on [#114707](https://github.com/anthropics/claude-code/issues/114707)
- **Discrepancy:** [agent-claude-code.DISCREPANCIES.md](../../agent-claude-code.DISCREPANCIES.md), entry "2026-12-15 — A plugin enabled in user settings but not yet on the computer still doesn't load in the session that installs it"
- **Status:** submitted https://github.com/anthropics/claude-code/issues/114707#issuecomment-8077010354 (2026-12-25, with a recheck on 2.1.358 added)

## Fields

### Comment

The same thing happens when the plugin is enabled in user settings, and it still happens on 2.1.347, whose release notes say "Fixed plugins in your own `enabledPlugins` settings not loading when they weren't on your computer yet".

Repro, Linux, fresh `HOME`:

1. `~/.claude/settings.json`:
   ```json
   {
     "extraKnownMarketplaces": { "<marketplace>": { "source": { "source": "github", "repo": "<owner>/<repo>" } } },
     "enabledPlugins": { "<plugin>@<marketplace>": true }
   }
   ```
2. In an empty git repo, run `claude -p "List every skill name you have that contains <skill>, or NONE."`.
3. Run the same command again with the same `HOME`.

Result:

- Step 2: `installed_plugins.json` lists the plugin afterwards (7 of 9 runs), but the answer is `NONE` (0 of 9, on 2.1.346, 2.1.347 and 2.1.348). In a two-turn `--input-format stream-json` session the plugin is installed before a second turn 40 seconds later, which still doesn't list the skill.
- Step 3: 2.1.347 and 2.1.348 list `<plugin>:<skill>` (9 of 9); 2.1.346 doesn't (0 of 5).

So 2.1.347 fixed the later start, not the first one. On a laptop that's a one-time miss; in a cloud session the container is new every time, so the plugin never loads. The plugin loading docs say Claude Code "reloads plugins" after it clones a missing marketplace; that reload doesn't make the plugin's skills available in the same session.
