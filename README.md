# _agent-guidance

The **guidance layer** of Adam Daniel's agent setup: shared `AGENTS.md` content
and the sync machinery that propagates it into every repo in the account, with a
nightly drift dashboard.

This repo deliberately does **not** carry skills. Reusable skills live in the
canonical registry, [Adam-S-Daniel/adam-agentskills](https://github.com/Adam-S-Daniel/adam-agentskills)
(private/sensitive ones in `adam-agentskills-private`) — consume them from there via
the plugin marketplace or that repo's `setup.sh`. The two-layer split (skills vs
guidance) is documented in the registry's
[`STRATEGY.md`](https://github.com/Adam-S-Daniel/adam-agentskills/blob/main/STRATEGY.md).
The skills that used to live here (`debug-github-workflows`,
`review-bash-ci-reliability`) were promoted into the registry.

## How it works

- `agents-md/base.md` + `agents-md/sections/<name>.md` — the managed guidance
  content, composed per-repo by `scripts/build-agents-md.sh`.
- Consumer repos opt into sections by dropping a `.agents-sync.yml` in their root
  (see `.agents-sync.example.yml`).
- `scripts/sync.sh` (CI: `sync.yml`) scans the account's repos, rebuilds each
  repo's managed `AGENTS.md` portion, preserves anything under
  `## Repo-specific additions`, and pushes the change directly to the
  default branch when content changed. This works because the
  `agents-md-sync` GitHub App holds a declared ruleset bypass on every
  fleet-managed repo — declared as code in
  [Adam-S-Daniel/repo-settings](https://github.com/Adam-S-Daniel/repo-settings)
  (see that repo's ADR 0001). Repos whose branch protection still rejects
  the direct push (the cms-platform-managed sites) fall back to opening a
  PR (`agents-md-sync/update`) and enabling auto-merge on it, left open
  for manual merge only if auto-merge can't be enabled. It also creates
  the `CLAUDE.md` bridge in repos that lack one, warns (in the sync log,
  and in the fallback PR's body) when an existing `CLAUDE.md` doesn't
  import `@AGENTS.md`, and can rewrite such a file when the repo opts in
  via `fix_claude_md: true` — see [The CLAUDE.md bridge](#the-claudemd-bridge).
  It also keeps one line, `.claude/hooks/*.sh text eol=lf`, with a comment
  above it, in each repo's root `.gitattributes`. It creates the file if it
  is absent and otherwise appends to it, preserving every other byte. A
  Windows `core.autocrlf=true` checkout would otherwise give the hook scripts
  CRLF, which bash in WSL cannot parse. `scripts/hook-eol-gitattributes.sh`
  owns the line; see
  [`docs/decisions/0019`](docs/decisions/0019-sync-pins-hook-scripts-to-lf-via-gitattributes.md),
  including how to fix a clone that already has CRLF copies.
- `scripts/drift-report.sh` (CI: nightly `drift-report.yml`) writes
  `drift-report.md`, a dashboard of which repos are missing or out of date,
  including a "CLAUDE.md bridge" column (`bridge-ok` / `no-import` /
  `missing`) and byte comparisons for the fleet-memory hook and guidance
  payload. The generated AGENTS.md `Mode` header records the sync's delivery
  decision: a stub-mode repo needs both files, while a full-mode repo keeps
  guidance inline. Without a recognized mode, missing files stay unverified;
  a present payload's expected and found SHA-256 prefixes appear in Notes.
  Notes also says `gitattr-ok` or `gitattr-missing` for the `.gitattributes`
  line above.
  This tracks **guidance delivery drift** — it is the guidance layer
  working as designed, not the skill-copy drift that the strategy
  consolidation removed. Per repo-settings' ADR 0001, this generated data
  never lands on the protected default branch — the old standing-PR model
  is gone — so the report is force-pushed nightly to its own unprotected
  results branch, the same pattern skills-evals uses for `persistent/eval-results`:
  [`persistent/drift-report`](https://github.com/Adam-S-Daniel/_agent-guidance/blob/persistent/drift-report/drift-report.md).
- `scripts/sync.sh` / `scripts/drift-report.sh` consult the central
  `repos.yml` registry for repos excluded from sync entirely, for
  `default_sections` applied to repos with no `.agents-sync.yml` of their own,
  and for the `skills_bootstrap` allowlist + pin (see
  [The skills-bootstrap hook](#the-skills-bootstrap-hook)).
- **This repo's own `AGENTS.md` is a committed artifact**, not a synced one:
  `sync.sh` excludes its own repo (`SYNC_SELF_REPO`), which left the repo where
  the guidance is written as the one repo whose agents never read it. It is
  rebuilt from `agents-md/` and diffed by CI ("Self-guidance is current"), so a
  `base.md` edit that forgets to regenerate it fails the build — and a PR that
  changes `base.md` shows the exact text the fleet is about to receive, in the
  same diff. Regeneration command: see `AGENTS.md`'s own "Repo-specific
  additions" section. Reasoning:
  [`docs/decisions/0002`](docs/decisions/0002-unconditional-rules-live-in-the-guidance-not-a-skill.md).

### Codex

Claude Code reads a repo's `AGENTS.md` whole; **Codex does not**. It walks the
`AGENTS.md` chain from the project root down to cwd under a running byte
budget, `project_doc_max_bytes`, **default 32768**, and a file that does not
fit is *cut at that byte* — not skipped, not reported. The only trace is a
`tracing::warn!` in `codex-rs/core/src/agents_md.rs` that no ordinary session
surfaces. Measured 2026-09-14 (codex-cli 0.154.0): `codex debug prompt-input`,
which renders the model-visible instructions without a model call, showed
exactly 32,768 bytes of a 55,788-byte checkout of cms-platform's AGENTS.md
(the copy on `main` was 71,794 bytes), ending mid-heading.

Three gates make that visible, and none of them blocks a repo — the managed
half is under budget by construction, so an overrun is always in the repo's own
`## Repo-specific additions`:

- `scripts/check-agents-md.sh` invariant **7**: a file over 32768 bytes fails,
  naming the byte count and the remedy.
- `scripts/sync.sh` emits a `::warning::` naming the repo and its size, and
  **syncs it anyway** — withholding the managed guidance over content the sync
  does not own would be the wrong half to punish.
- `scripts/drift-report.sh` adds a `codex-truncated: <bytes> > 32768` clause to
  that repo's **Notes**, explained in the report's own legend.

A fourth gate does block, but only the change that causes the overrun: the
agent-checks runner (`templates/agent-checks/agent-checks`, delivered to every
fleet repo) refuses, with check id `agents-md-size`, any commit, push or pull
request that touches the root `AGENTS.md` and leaves it over 32768 bytes. A
change that does not touch it passes, so a repo already over budget is not
blocked until someone edits the file.

The managed half is held clear of the budget by `test_agents_md_size_budget`
in `test/run-tests.sh`, which caps the **builds**, not `base.md` on its own: a
full-mode build with every section ≤ 29696 bytes (29 KiB), so even a full-mode
repo keeps ≥ 3 KiB for its own additions, and the stub build ≤ 1536 bytes (a
stub-mode repo loads it once per attached repo, so the floor lives in
`base.md` and the stub keeps only the irreversible rules, the first-reply
check and a pointer to the contributor file; _agent-guidance#473 and #684,
ADR 0052). `base.md` itself
is held under 26 KiB (26,624 bytes) by an assertion in
`test/test-on-hold-label.js`, raised from 25 KiB on 2026-11-04 to fit the
"Turn lessons into checks, skills and guidance" section. Measured
2026-12-08 with `wc -c`: `base.md` 26,615 bytes, full build 14,134 (stub plus
contributor rules, ADR 0043), stub build 1,278. These drift with every guidance edit; rerun `wc -c` on
`agents-md/base.md` and the output of `scripts/build-agents-md.sh` (with
`AGENTS_MD_MODE=full` for the full build) before quoting them.

The guidance itself reaches Codex a different way. The `fleet-memory`
SessionStart hook (`.claude/hooks/fleet-memory.sh`) writes its marked block to
**two** destinations: `~/.claude/CLAUDE.md`, Claude Code's user memory, and
`~/.codex/AGENTS.md`, Codex's global **user** instructions — which are loaded
by `codex-rs/codex-home/src/instructions/mod.rs` and are *not* counted against
the project-doc budget. The Codex write happens only when `~/.codex` already
exists; the hook never creates it, so a machine without Codex gets nothing new.
One verdict line covers both, and `FLEET_GUIDANCE_SKIP` opts out of both.
On a durable machine the hook writes nothing, prints nothing and exits 0
unless the run carries an owner signal: the marker file
`~/.config/fleet-guidance/owner` (adam-agentskills' `setup.sh --owner-machine`
writes it), `FLEET_GUIDANCE_OWNER=1` (the plugin passes it), or a
caller-chosen `FLEET_GUIDANCE_PAYLOAD`. Hosted sessions and `--codex-cloud`
need none. The Stop hook `guidance-load-record.sh` takes the same gate; see
[ADR 0042](docs/decisions/0042-the-guidance-hooks-are-opt-in-on-a-durable-machine.md).
Normal hook runs keep the freshest delivered block per destination and report
when a checkout is older; see [ADR 0016](docs/decisions/0016-the-freshest-delivery-wins-the-shared-global-block.md).

The [delivery hook](.claude/hooks/fleet-memory.sh) also appends one best-effort
JSON line to `fleet-delivery.jsonl` in the existing Claude config directory
(`CLAUDE_CONFIG_DIR`, otherwise `~/.claude`); Cloud mode uses `CODEX_HOME`
instead. `FLEET_GUIDANCE_RECEIPT=0` disables observation. A receipt records
`ts`, `hook`, `mode`, `load_reason: delivery`, and a `deliveries` array with
fixed relative `file_path` labels, `memory_type: User`, `outcome`, `bytes`, and
full `sha256`. The digest and byte count describe the exact managed block
read from the successfully written destination or computed from Cloud's
in-memory block. The detached read can race with later edits to that destination.
A stamp-only refresh can record bytes with outcome `current`. A `current` run
without replacement, `kept`, `skipped`,
or `degraded` records null digest and zero bytes: that invocation delivered no
guidance block. No personal content, resolved paths, or session identifiers
are recorded. These are delivery observations, not evidence of what an agent
loaded; [issue 123](https://github.com/Adam-S-Daniel/_agent-guidance/issues/123)
still covers load-time verification.

Each line is strictly below the opened descriptor's `PIPE_BUF` and 4 KiB,
and uses one `O_APPEND` write with no locks, retries, read/modify/write, or
rotation. Platforms without the required descriptor-relative operations and
POSIX primitives silently skip observation, including native Windows Python
under Git Bash without `O_DIRECTORY`, `O_NOFOLLOW`, or `geteuid`. A symlink
anywhere in the receipt
parent path (including `~/.claude`, `CLAUDE_CONFIG_DIR`, or Cloud `CODEX_HOME`)
also skips silently; guidance delivery still follows its existing path rules.
Descriptor-based checks reject symlink leaves, FIFOs, nonregular files,
foreign ownership, and hard links. The 1 MiB cap is
an advisory prewrite size check: a file already at the cap skips quietly,
and concurrent writers can overshoot it by their pending lines. Receipt
failures are silent and preserve delivery, stdout, and exit status. A missing,
unsafe, or ambiguous delivered source skips the receipt altogether. The hook launches one detached
Python receipt writer after its verdict and workspace notice are complete;
it never waits for that writer. The writer arms a five-second lifetime deadline
before Python startup customization, so a blocked observation exits silently.
The writer resets an inherited ignored alarm disposition and unblocks SIGALRM
before arming that deadline. A hook file owned by another user is also refused
silently: its embedded receipt logic cannot be trusted, and the detached
writer's streams stay closed so it cannot change the session's verdict. No
receipt or identifying diagnostic is emitted for that refusal.
Normal and workspace modes launch no foreground
Python process; Cloud retains its existing delivery process and launches the
same detached writer afterward. Metadata travels through bounded arguments,
never prompt text or the external hook event on stdin. The hook remains compatible
with Bash 3.2.

Observation creates no temporary files or directories and does not use `TMPDIR`.
The detached writer opens delivered files through validated parent descriptors,
rejects files larger than 4 MiB, and hashes only the managed block. Larger files
still deliver normally and skip observation. A missing receipt line can mean
observation was skipped because Python was unavailable or the platform was
unsupported, as well as that the hook never ran.
A failed or short append is not retried and can leave a torn trailing line;
consumers must tolerate it. The [receipt tests](test/test_codex_cloud_receipt.py)
exercise failure isolation, descriptor races, and concurrent whole-line writes.

Codex runs that hook through a **user-level** `SessionStart` entry, registered
once per machine with `scripts/register-codex-hook.sh` (default target
`~/.codex/hooks.json`) and then **trusted once** in the Codex TUI with
`/hooks` — Codex trusts non-managed hooks per definition hash per config layer,
so a per-repo `.codex/hooks.json` would cost one review prompt in every repo.
The registered command runs a per-user launcher, not a file in any repo
([ADR 0043](docs/decisions/0043-the-owner-only-guidance-leaves-the-consumer-repos.md)):
`${XDG_DATA_HOME:-$HOME/.local/share}/fleet-guidance/codex-session-start.sh`
(`XDG_DATA_HOME` counts only when absolute), which adam-agentskills'
`setup.sh --owner-machine` installs. The launcher runs the installed
`adam-anything-anywhere` plugin's fleet-guidance hook with
`FLEET_GUIDANCE_OWNER=1`, which writes `~/.codex/AGENTS.md`. The registrar
refuses (exit 6, `refused-no-launcher`) until that setup has run. Reasoning:
[`docs/decisions/0012`](docs/decisions/0012-codex-gets-the-guidance-as-user-instructions.md).
On **native Windows Codex**, run the registrar from Git Bash: Codex runs hooks
through `cmd.exe`, where a bare `bash` is WSL's launcher and single quotes are
not quoting, so the registrar also writes a `commandWindows` override that runs
the same launcher under Git Bash by explicit path (override with
`CODEX_HOOK_GIT_BASH` / `--launcher`). Re-running it upgrades an existing
registration in place, including either earlier command that ran a repo's own
`fleet-memory.sh`; re-trust the changed definition in `/hooks`.

**2026-09-28 — parent-directory launches (historical):** `fleet-memory.sh
--workspace <dir>` still selects the freshest immediate child's payload and
prints a `fleet-workspace:` line naming the child repos whose `AGENTS.md` must
be read, because Codex does not load child instructions from a parent (nor
through `--add-dir`). Since ADR 0043 the registered local-Codex command runs the
per-user launcher, which does not call that mode, so a Codex session started
from a multi-repo parent gets no such list; the guidance itself still arrives
through the plugin hook. **Upgrade once per machine:** run
[`scripts/register-codex-hook.sh`](scripts/register-codex-hook.sh) after
`setup.sh --owner-machine`, then re-trust the changed definition in `/hooks`.
Both earlier defaults, and a command naming the deleted
`.claude/hooks/codex-session-start.sh`, are upgraded in place; other
hand-written variants stay untouched.

The Codex Cloud cold-start path is verified with **Manual** environment setup
and persistent `CODEX_HOME=/opt/codex`: preserve `npm ci`, then run
`bash .claude/hooks/fleet-memory.sh --codex-cloud` in both setup and
maintenance, and reset the cache for the first verification. Setup and
maintenance are both verified in live Cloud sessions. Configuration and proof:
[`docs/codex-cloud.md`](docs/codex-cloud.md).

### Memory notes outside a repo

Claude Code's auto-memory writes one markdown file per fact under
`${CLAUDE_CONFIG_DIR:-~/.claude}/projects/<project-name>/memory/`. The name is
derived by default or can be selected with `CLAUDE_CODE_PROJECT_DIR_NAME` when
`CLAUDE_CONFIG_DIR` is set; see the official [project directory naming
documentation](https://code.claude.com/docs/en/sessions#name-the-project-directory-yourself).
A repository and its worktrees share an auto-memory directory by default;
memory remains machine-local. See the official [storage location
documentation](https://code.claude.com/docs/en/memory#storage-location).

**The contract:** every note whose `type` is not `user` carries
`metadata.home`, either `<owner>/<repo>:<path>` or
`https://github.com/<owner>/<repo>/blob/<ref>/<path>`, naming the *committed*
file that holds the durable copy — an ADR, a `docs/` page, that repo's
`## Repo-specific additions`, or a skill in the registry. The `type` field is
read from `metadata.type` (preferred) or, if absent, from a top-level `type:`
key in the frontmatter. With a home the note is a **pointer**; the repo copy is
the source of truth. A `type: user` note is exempt: it is about the person, not
the work. A home is **dangling** when a local clone of `<repo>` is found but
`<path>` is not in it.

- `.claude/hooks/memory-home.sh` runs on two events. On **SessionStart** it
  marks the session and names any homeless or dangling note (up to five, then
  `+K more`) — and prints **nothing** when every note has a home. On **Stop**
  it blocks with `{"decision":"block","reason":"…"}` when *this* session (notes
  newer than its marker) wrote one without a home, once: `stop_hook_active`
  turns the second pass into a `systemMessage` instead. It never edits or
  deletes a note and always exits 0. `memory-home: DEGRADED — <reason>` is
  reserved for **run-level** faults — no python3, no PyYAML, an unreadable hook
  event, an unwritable marker directory — and gates nothing. A note it cannot
  *parse* is a finding about that note, not a verdict about the run: the scan
  continues and the note is flagged with its reason,
  `<path> (unparseable frontmatter — quote the description or fix the YAML)`.
  That case is the common one, not the exotic one — Claude Code writes
  `description:` values and may not quote them, so an unquoted description
  containing `: ` can be YAML PyYAML rejects, and four such notes existed here
  the day the hook was written.
- `scripts/register-memory-home-hook.sh` wires both groups into
  `${CLAUDE_CONFIG_DIR:-~/.claude}/settings.json` — **user level**, because
  memory is per machine, not per repo. Same posture as the two registrars
  above: append never overwrite, exit 3 on an unparseable file with no write,
  idempotent, and it never creates the config directory. `--hook <abs path>`
  overrides the wired path, which is how a run from a worktree points at the
  main checkout.

The hooks never move a note — choosing which repo owns a fact, and which file
inside it, is judgment. Reasoning:
[`docs/decisions/0013`](docs/decisions/0013-a-memory-note-outside-a-repo-names-its-home.md).
Curation and promotion are a separate daily routine instead:
[`scripts/memory_audit.py`](scripts/memory_audit.py) reports homeless,
duplicate, stale, unindexed and oversize notes and proposes the text a home
file still lacks, and [`docs/routines/memory-curation.md`](docs/routines/memory-curation.md)
acts on it, filing promotions that the Memory promotion task
([`docs/routines/memory-promotion.md`](docs/routines/memory-promotion.md)) turns into reviewed changes
([`docs/decisions/0026`](docs/decisions/0026-memory-is-curated-by-a-routine-and-promoted-through-the-fleet-worker.md),
[`docs/decisions/0055`](docs/decisions/0055-memory-promotion-gets-its-own-daily-task-and-curation-runs-daily.md)).

```bash
python3 scripts/memory_audit.py <memory-dir> --clone-root ~/repos --summary summary.md > audit.json
```

#### Codex memory has an operator-run provenance audit

[`scripts/audit-codex-memory.py`](scripts/audit-codex-memory.py) reviews
Codex 0.160.0's Phase 1 rows, ad hoc notes, generated Markdown sections,
rollout summaries, and skills in both memory namespaces. It reads memory
without changing it and stores operator attestations in
`$CODEX_HOME/memory-homes.json`, outside the managed trees. It is an explicit
audit, not a hook or Stop gate. Run it after generation has settled:

```bash
python3 scripts/audit-codex-memory.py audit --codex-home /path/to/codex-home
python3 scripts/audit-codex-memory.py audit --codex-home /path/to/codex-home --show
python3 scripts/audit-codex-memory.py attest --codex-home /path/to/codex-home \
  --record '<id-from-audit>' --home 'owner/repo:docs/durable-copy.md'
```

Use Python 3.11+ for standard-library TOML configuration parsing. Omit
`--codex-home` to use `$CODEX_HOME`, otherwise `~/.codex`; `--sidecar` selects
another sidecar outside both managed roots. `audit` is the default command.
Exit 0 means all observed records are attested (or an explicitly reported
absent/empty store); 1 means findings; 2 means unsupported/unreadable state.
Attesting an invalid sidecar exits 3 without writing it. Default output
contains locators, digests, and verdicts; `--show` includes memory content
and must be used privately. Locators themselves may also be sensitive.

Repeat `--home` for several durable copies, or use `--exempt-user` only when
the entire reviewed record is personal. Mixed records need their work facts
homed or split through the native mechanism. A changed digest, source revision,
thread, path, or heading ancestry requires renewed review. The auditor checks
home syntax, not whether the named copy exists or owns every fact. Schema,
section granularity, read-only WAL handling, and remaining limits are specified
in [ADR 0015](docs/decisions/0015-audit-codex-memories-after-generation-not-at-stop.md).

### Section manifest

[`agents-md/eval-coverage.yml`](agents-md/eval-coverage.yml) is one row per
`##` heading in `agents-md/base.md` and per file under `agents-md/sections/`
(each of those is a single `##`). A heading has no identity but its own
wording, and wording changes — so each row carries a stable `id` alongside
the current `heading` text, and `id` never moves when a heading gets
reworded. Every row is `gap` (tracked, no eval yet), `covered` (names a
[skills-evals](https://github.com/Adam-S-Daniel/skills-evals) fixture path),
or `skipped` (names a `reason` and a `since` date).
[`scripts/check-guidance-coverage.js`](scripts/check-guidance-coverage.js)
(CI: the "Section manifest covers every guidance heading" step in
[`ci.yml`](.github/workflows/ci.yml)) is the graduation gate: it parses the
real markdown with `markdown-it` (never a line scan — a fenced code block can
contain a `## ` that is not a heading, and a line scanner cannot tell the
difference) and fails when a heading has no row, a row's heading no longer
exists anywhere (a stale row, reported with the nearest current heading as
the likely rename target), two rows share an `id`, two headings share the
same text, a `covered` row's fixture is missing, a `skipped` row has no
`reason` or no `since` date, or a row's generated `bytes` — the section's
byte extent, regenerated with `--write-bytes` — has drifted from the real
file. A section added with no row is red, naming the heading and the two ways
to close it.

### Touch gate

[`docs/guidance-impact.md`](docs/guidance-impact.md) is the audit trail for
every change to a `##` section's own content — creations, edits, renames,
removals, and rejected proposals — modeled on adam-agentskills'
[`docs/skill-impact.md`](https://github.com/Adam-S-Daniel/adam-agentskills/blob/main/docs/skill-impact.md).
[`scripts/check-guidance-touch.js`](scripts/check-guidance-touch.js) (CI: the
"Guidance touch gate" step in [`ci.yml`](.github/workflows/ci.yml),
`pull_request` runs only) enforces it: for every manifest `id` whose section
body differs between the merge-base of a PR's base and head shas and the
PR's head itself, this diff's addition to
`docs/guidance-impact.md` must carry an entry for that id whose `Eval:` line
is a real result, `exempt (skipped row)` (legal only while the row is
`skipped`), or `none — no fixture yet` (legal only while the row is `gap`). A
pure rename needs no entry; a removed section
needs one typed `remove`. On a branch that forked before
`agents-md/eval-coverage.yml` existed, the gate falls back to the base branch
tip's manifest and resolves each of its rows by **exact** heading text at the
PR's own commits, so a body edit under an unchanged heading is still caught.
It never approximates: a row the exact match cannot resolve is exit 2 naming
that row and the remedy — merge or rebase onto the base branch, after which
the manifest exists at both shas and no fallback runs at all.

### Guidance evals

Whether a section is worth its bytes is measured in
[skills-evals](https://github.com/Adam-S-Daniel/skills-evals), not here. The
flow: a pull request edits `agents-md/base.md`; the
[manifest gate](#section-manifest) requires a row for every heading and the
[touch gate](#touch-gate) requires a [`docs/guidance-impact.md`](docs/guidance-impact.md)
entry for every changed section. Fixtures under skills-evals'
[`evals/guidance/<section id>/`](https://github.com/Adam-S-Daniel/skills-evals/tree/main/evals/guidance)
are named by the manifest's `covered` rows and are unprompted
([ADR 0031](docs/decisions/0031-guidance-eval-fixtures-are-unprompted.md)). The
weekly routine fires each against the model roster, delivering the guidance
through the real `fleet-memory.sh` and proving each arm got it
([ADR 0032](docs/decisions/0032-guidance-evals-deliver-through-user-memory-and-prove-it-per-arm.md));
results go to skills-evals' [`persistent/eval-results`](https://github.com/Adam-S-Daniel/skills-evals/tree/persistent/eval-results)
branch. From there the regression detector and the gates read them. A section
is retired when its `full` against `full-minus-section` pair, pooled across
versions of the rest of the guidance, shows no benefit by the thresholds in
skills-evals' [`docs/rules.md`](https://github.com/Adam-S-Daniel/skills-evals/blob/main/docs/rules.md).
Retirement is an auto-merging pull
request in this repo, with no human approval. Each removal is followed by a
skills-evals notice issue to Adam with the way to revert it, and a section
that helps only alone gets a shorten-or-merge issue
([ADR 0030](docs/decisions/0030-a-sections-worth-is-measured-by-ablation-and-weighed-against-its-bytes.md),
2026-11-02 addendum).
The results are public in the
[Evals Explorer](https://adamdaniel.ai/tools/evals/)'s
guidance view.
The harness is described in skills-evals'
[DESIGN.md "Guidance subject"](https://github.com/Adam-S-Daniel/skills-evals/blob/main/DESIGN.md).

### Guidance markers and evidence pointers

[`scripts/check-fleet-guidance-mirror.js`](scripts/check-fleet-guidance-mirror.js)
(CI: the "Guidance markers and evidence pointers" step in
[`ci.yml`](.github/workflows/ci.yml), every pull request and push to main) fails
when a `docs/evidence/<file>` pointer in `base.md`, `stub.md` or `sections/*.md`
names a file that does not exist, or when a `guidance-marker:` line the
guidance-load Stop hook counts is missing, duplicated or in the wrong file. No
repo carries a copy of `base.md` any more (ADR 0043); the owner's own setup
installs it into the owner's sessions.

### Agent Markdown warnings

[`scripts/check-agent-markdown.js`](scripts/check-agent-markdown.js) (CI: the
"Agent Markdown warnings" step in [`ci.yml`](.github/workflows/ci.yml), every
push and pull request) is advisory — owner decision D5, "Warn" — and exits 0
whatever it finds, so it cannot fail the `checks` job or, through it, the
required `test` context. It prints one
`::warning file=...,line=...` annotation per finding over the Markdown agents
read (`agents-md/**`, `AGENTS.md`, `CLAUDE.md`, any `SKILL.md`):

- **British spellings**, from a fixed word list in the script (no generic
  `-ise` pattern). Fenced and inline code, block quotes, HTML and URLs are
  exempt; a word that is legitimate in context (a quoted vendor, a proper
  name) goes in `docs/agent-markdown-allowlist.txt`, one lowercase word per
  line, `#` comments allowed.
- **Dangling `see "X" above/below` references** — the named heading must exist
  in the same file (headings come from a real Markdown parse, so a `## ` inside
  a code fence is not one). `X` must be delimited (quotes, backticks,
  bold/italic or a link); an undelimited "see the rules above" is not guessed
  at.

`--strict` exits 1 on any finding and is for the tests
([`test/test-check-agent-markdown.js`](test/test-check-agent-markdown.js));
CI never passes it. Run `npm run check-agent-markdown` to see the same output
locally.

## The skills-bootstrap hook

The sync can also deliver `.claude/hooks/skills-bootstrap.sh` — a
`SessionStart` hook from the
[adam-agentskills](https://github.com/Adam-S-Daniel/adam-agentskills) registry that
installs a repo's declared skill bundles into **ephemeral** Claude surfaces
(cloud sessions, CI runners). It no-ops on a developer's machine, where the
marketplace install stays authoritative. This closes the gap where cloud
sessions get no plugins from repo-declared settings, without every repo
vendoring a mirror of the registry.

**It is opt-in, and the default reach is a deliberate decision, not whatever
repo discovery happens to do.** Delivery requires *two independent keys*:

1. the repo is listed in `repos.yml`'s `skills_bootstrap.repos` — the fleet
   operator's allowlist; **and**
2. the repo already carries its own `skills.lock` — the repo owner's
   declaration of which bundles it installs, at which pins.

Allowlisting a repo that has no lock is a no-op with a log line, not a
half-install: the hook *without* a lock is not inert — it prints a permanent
`skills: DEGRADED — no skills.lock found` verdict into every ephemeral session
of that repo, naming a generator script no consumer has.

**The sync never writes `skills.lock` — not even to create one.** Locks are
per-repo and some federate several registries (adamdaniel.ai's carries both
`adam-agentskills` and `cms-platform`), so a fleet-wide writer would eventually
flatten someone's declaration. There is deliberately no code path for it, and
`sync.sh` refuses to commit if that file is ever staged.

Mechanics:

- The hook is **fetched, not vendored**: `repos.yml` pins the registry, an
  immutable commit, and the file's sha256; the sync verifies the digest before
  writing. Fanning a hook fix across the fleet is a one-line pin bump. A digest
  mismatch disables delivery for the run and fails it — `AGENTS.md` still syncs.
- `.claude/settings.json` is **appended to, never overwritten**, as a separate
  `hooks.SessionStart` group, so an existing `scripts/setup-hooks.sh` entry
  keeps its own matcher, timeout and position. An unparseable file is refused
  rather than rewritten. Registration is idempotent
  (`scripts/register-bootstrap-hook.sh`), and `scripts/bootstrap-status.sh` is
  the shared classifier — `registered` / `stale-matcher` / `no-entry` /
  `unparseable` / `missing` — used by both the sync and the drift report.
- The same file also gets `"disableSkillShellExecution": true`
  ([ADR 0029](docs/decisions/0029-skills-never-run-shell-commands-on-load.md)),
  set by `scripts/set-skill-shell-setting.sh` the same way: one key added, every
  other key kept, an unparseable file refused, and a repo that gitignores
  `.claude/` skipped with a warning. The runner's `skill-shell` check refuses a
  `SKILL.md` or command file that would run a shell command on load.
- The matcher is `startup|resume|fork`: since Claude Code
  [2.1.214](https://github.com/anthropics/claude-code/releases/tag/v2.1.214) a
  forked session reports source `fork`, not `resume`. A group the sync wrote
  earlier with `startup|resume` and nothing but its own hook reads as
  `stale-matcher`, and the next sync widens that one matcher in place; a
  hand-tuned matcher or a shared group is left alone. Both `fleet-memory.sh`
  and `skills-bootstrap.sh` migrate this way, and re-running
  `scripts/register-memory-home-hook.sh` does the same for a machine.
- A hook that **drifts** from the pin is overwritten (it is machinery with no
  repo-specific seam; the escape hatch is the allowlist, not a `fix_*` flag).
- A repo that gitignores `.claude/` is **warned and skipped, never
  `git add -f`'d** — `git add` on an ignored path exits 1, which under
  `set -euo pipefail` would abort the whole fleet run.
- The drift report gains a `skills-bootstrap` column (`ok` / `no-entry` /
  `stale-matcher` / `drifted` / `missing` / `no-lock` / `unmanaged`) and prints each lock's pins
  in Notes — the only thing in the fleet that surfaces a stale lock, since a
  stale one installs cleanly and reports `OK` in-session.
- The drift report also reads the registry in **both directions**, since it is
  the only thing here that discovers what the account actually holds: a repo it
  found that neither `skills_bootstrap` key classifies, and a name those keys
  claim that no owner returned. Each is a section of the report plus its own
  sidecar — `drift-report-skills-unclassified.txt` and
  `drift-report-skills-orphans.txt` — which `drift-report.yml` turns into a
  `ci`-labelled issue, because a 06:00 cron notifies nobody. The second never
  concludes "deleted" (a private repo answers 404 exactly like a removed one)
  and is **withheld** rather than written empty on a run where any owner's
  listing failed, so a partial enumeration can neither raise it nor close it.

Full reasoning, including the repos deliberately left off the allowlist and
what this leaves unsolved:
[`docs/decisions/0001-skills-bootstrap-delivery-is-opt-in.md`](docs/decisions/0001-skills-bootstrap-delivery-is-opt-in.md),
then [`0004`](docs/decisions/0004-skills-bootstrap-adopted-where-sessions-happen.md)
for the widening to ten repos and why this one self-hosts instead of being
allowlisted.

## The CLAUDE.md bridge

### Why

Claude Code reads `CLAUDE.md` and, since
[v2.1.277](https://github.com/anthropics/claude-code/releases/tag/v2.1.277),
also reads `AGENTS.md` when a project has no `CLAUDE.md`. The native fallback
was extended in
[v2.1.281](https://github.com/anthropics/claude-code/releases/tag/v2.1.281)
to Bedrock, Vertex, Foundry, LLM gateways, and sessions with telemetry
disabled. The fleet keeps its bridge while the owner decides whether to change
it: older CLI compatibility and the `/config` Project instructions choices
need live measurement in
[#172](https://github.com/Adam-S-Daniel/_agent-guidance/issues/172). So the
sync creates a two-line bridge file in every repo it touches:

```
<!-- Managed by _agent-guidance: bridges Claude Code (which reads CLAUDE.md) to AGENTS.md. -->
@AGENTS.md
```

An existing `CLAUDE.md` is never rewritten without the repo opting in via
`fix_claude_md: true` (see `.agents-sync.example.yml`).

This isn't hypothetical: a `CLAUDE.md` in `adamdaniel.ai` that merely
*linked* to `AGENTS.md` (`See [AGENTS.md](./AGENTS.md) for the agent
guidance.`) instead of importing it left roughly 1,300 lines of managed
guidance completely unread by Claude Code for months
(Adam-S-Daniel/adamdaniel.ai#2545). Nothing failed loudly — the file existed,
it just wasn't a working bridge. That's why bridge status is now surfaced in
the drift report, the sync log, and the fallback PR's body when one exists,
not just checked silently.

### Bridge contract

- `@AGENTS.md` must start its own line, outside code spans and fenced code
  blocks — a fenced example of the syntax is documentation, not a working
  import. (`scripts/bridge-status.sh` enforces exactly this rule.)
- Only in-repo relative imports are reliable: importing an absolute path
  outside the repo triggers an interactive approval dialog, which is
  silently dropped in headless/CI runs.
- Import chains resolve at most 4 hops deep; the bridge here uses exactly 1.
- Imported files must keep the `.md` extension (anthropics/claude-code#18518).
- The HTML-comment header in the bridge file is stripped before injection —
  it's human-only signage and costs no context budget.

### Claude Code's instruction-size notice

Claude Code has its own size notice, separate from Codex's budget, and nothing
in this repo tests against it. Since
[v2.1.281](https://github.com/anthropics/claude-code/releases/tag/v2.1.281) it
also counts instruction files **together**, @-imports included, so the fleet
block the `fleet-memory` hook writes into user memory and each `AGENTS.md` a
bridge imports add up toward one total. Read from the minified 2.1.289 bundle
(not a documented contract, so any release can move it): one file draws
`Large <file> will impact performance` above max(40,000, 5% of the model's
context window × 3 or 4 characters per token) characters, and the set draws
`Instruction files will impact performance` when the files under that
per-file limit total more than max(120,000, the per-file limit). It counts
JavaScript string length, not bytes: measured 2026-10-04, `agents-md/base.md`
is 24,832 characters (24,930 bytes) and this repo's `AGENTS.md` 8,281 (8,327
bytes). Whether a multi-repo session reaches the combined notice has not been
measured:
[#180](https://github.com/Adam-S-Daniel/_agent-guidance/issues/180).

### Why not a symlink (decision record)

A `CLAUDE.md -> AGENTS.md` symlink looks simpler than a bridge file. It was
considered and rejected, so this isn't relitigated every time it comes up:

- On Windows without Developer Mode + `core.symlinks=true`, git checks out
  the symlink as a plain text file containing the literal string
  `AGENTS.md` — which is *exactly* the broken no-import state this whole
  mechanism exists to catch, and it happens silently.
- Open upstream bug anthropics/claude-code#66559: Edit/Write refuse to write
  through a symlinked `CLAUDE.md`, breaking `/init` and any agent-driven
  memory edit.
- GitHub's UI and API treat a symlink as indirection, not content — anything
  reading `CLAUDE.md` over the API (including this repo's own drift report)
  would need to resolve it specially.
- The upstream changelog has a track record of `.claude/`-path symlink bugs.
- And no upside: every context where the import fails is a context where
  `CLAUDE.md` isn't read at all, so a symlink buys nothing a plain file
  doesn't already provide.

### Verification

Static checks (`bridge-status.sh`, the drift report) prove the bridge has
the right *shape*. Only an end-to-end probe proves it actually *loads*. The
behavioral canary for that lives in a separate repo: a magic-token eval in
[Adam-S-Daniel/skills-evals](https://github.com/Adam-S-Daniel/skills-evals)
(`evals/guidance-bridge-canary`, skills-evals#5).

Loader behavior isn't stable enough to check once and forget: it changed at
least three times in about a year upstream — the SDK's `settingSources`
default flip (and revert), subagent memory-passing changes, and the
`--add-dir` flag. Run the canary again on Claude Code CLI major version
bumps.

### Watch upstream

Native `AGENTS.md` fallback has shipped in
[v2.1.277](https://github.com/anthropics/claude-code/releases/tag/v2.1.277)
when a project has no `CLAUDE.md`, with additional environment coverage in
[v2.1.281](https://github.com/anthropics/claude-code/releases/tag/v2.1.281).
The fleet still has `CLAUDE.md` bridges. Keep them pending the compatibility
and `/config` Project instructions measurements tracked in
[#172](https://github.com/Adam-S-Daniel/_agent-guidance/issues/172); do not
assume that both files load.

## Required secrets

The sync workflow scans repos across **two GitHub accounts** —
`Adam-S-Daniel` and the `jodidaniel` org (see `SYNC_OWNERS` in `sync.yml`) —
so whatever token(s) back the sync need `contents:write` and
`pull-requests:write` on **all target repos in both accounts**. `sync.sh` and
`drift-report.sh` resolve a **per-owner token** at the top of each owner's
loop iteration: for owner `$ORG` they look for `GH_TOKEN_<OWNER>`, where
`<OWNER>` is `$ORG` uppercased with `-` and `.` mapped to `_` (e.g.
`Adam-S-Daniel` → `GH_TOKEN_ADAM_S_DANIEL`, `jodidaniel` →
`GH_TOKEN_JODIDANIEL`). If that's set it's used for the whole iteration; if
not, they fall back to the plain `GH_TOKEN` captured before the loop started
(restored on every iteration, so one owner's per-owner token never leaks into
another's). The workflows populate `GH_TOKEN_<OWNER>` by minting a short-lived
token per owner from a GitHub App at runtime — **mode (a) below, now active**.
Modes (b) and (c) remain documented alternatives; using them means swapping the
`create-github-app-token` mint steps back for `secrets.*` env references.

### a) GitHub App (active — no rotation, ever)

The workflows run in this mode. One GitHub App (`agents-md-sync`) with
permissions `Contents: read & write`, `Pull requests: read & write`, and
`Metadata: read`, installed on **both** the `Adam-S-Daniel` account and the
`jodidaniel` org with access to every target repo. Its App ID is stored as the
repository **variable** `APP_CLIENT_ID` (the App's Client ID -- not its
numeric App ID; the action's `app-id` input is deprecated) and its private
key as the repository **secret** `APP_PRIVATE_KEY`.

`sync.yml` and `drift-report.yml` each mint a short-lived installation token
**per owner** at runtime with
[`actions/create-github-app-token`](https://github.com/actions/create-github-app-token)
(pinned to a full commit SHA) — one step per owner, writing into
`GH_TOKEN_ADAM_S_DANIEL` / `GH_TOKEN_JODIDANIEL`. Each token lives ~1 hour, is
scoped to that owner's repos, and is minted fresh every run, so nothing expires
and there is no PAT to rotate. The mint steps are `continue-on-error`, so a
missing installation on one owner only skips that owner's repos; sync hard-fails
only if **neither** token can be minted.

### b) Alternative: two fine-grained PATs (single-owner scope each)

A fine-grained PAT is scoped to a single GitHub resource owner, which maps
cleanly onto the per-owner token resolution above. Create one fine-grained
PAT per account with `contents:write` + `pull-requests:write` on all target
repos, and add them as repository secrets:

- `AGENTS_SYNC_READWRITE_TOKEN_ADAM_S_DANIEL`
- `AGENTS_SYNC_READWRITE_TOKEN_JODIDANIEL`

Optionally add a read-only pair for the nightly drift report (`contents:read`
+ `pull-requests:read`):

- `AGENTS_SYNC_READONLY_TOKEN_ADAM_S_DANIEL`
- `AGENTS_SYNC_READONLY_TOKEN_JODIDANIEL`

GitHub has no API to create or regenerate a PAT, so regeneration on expiry is
manual by design — GitHub emails the token owner before it expires. After
regenerating, update the secret with:

```
gh secret set <NAME> --repo Adam-S-Daniel/_agent-guidance
```

### c) Alternative: one classic PAT with `repo` scope (shared, coarser-grained)

Classic PATs aren't resource-owner-scoped, so a single token can cover repos
across both accounts (as long as the token's owner has access to both). Add
it as `AGENTS_SYNC_READWRITE_TOKEN` (and, for the drift report,
`AGENTS_SYNC_READONLY_TOKEN` with read-only scopes). This is the shared
fallback used by any owner that has no per-owner token of its own — the two
modes can be mixed, e.g. a per-owner PAT for one account and the shared
classic PAT covering the other.

Add the App credentials (or the alternative PAT secrets) under Settings →
Secrets and variables → Actions on this repo — `APP_CLIENT_ID` as a **variable**,
`APP_PRIVATE_KEY` as a **secret**. In App mode, `sync.yml`'s "Verify at least
one installation token was minted" step emits a `::warning::` for any owner
whose token could not be minted (App not installed there) and continues,
skipping that owner's repos; it hard-fails the whole job only if **neither**
owner's token could be minted, since `gh` would otherwise fail opaquely (exit
code 4) partway through the run.

The nightly drift report only reads repo contents, so it mints the same
per-owner App tokens but keeps the default `github.token` as a base fallback
(covering whichever account owns this repo). If an owner's App token can't be
minted, its private repos simply show up as fetch failures in the report — a
workable degraded mode rather than a hard failure.

## Dependabot config health

A daily sweep (`scripts/dependabot-config-health.js`) over every non-fork,
non-archived repo under both `SYNC_OWNERS`, filing ONE `ci`-labelled tracking
issue IN the affected repo when its `.github/dependabot.yml` is invalid
(GitHub's own `dependabot` check run on that config concluded failure) or
silent (no Dependabot update job has run within its own schedule's
threshold). See
[ADR 0014](docs/decisions/0014-dependabot-config-health-is-swept-centrally.md)
for the 36-day incident that motivated it, the measured facts the design
rests on, and the rejected alternatives.

Credential: the existing `agents-md-sync` GitHub App, widened on 2026-09-15
with Actions: Read, Checks: Read and Issues: Read & write (it already carried
Contents: write, Pull requests: write and Metadata: read for the AGENTS.md
sync) — no new App and no new private key.
`.github/workflows/dependabot-config-health.yml` mints the same per-owner
tokens `sync.yml`/`drift-report.yml` already do, from the same repository
**variable** `APP_CLIENT_ID` and repository **secret** `APP_PRIVATE_KEY`
(see "Required secrets" above), down-scoped at mint time via
`actions/create-github-app-token`'s `permission-*` inputs to exactly what the
sweep needs.

Local dry run:

```bash
SYNC_OWNERS="Adam-S-Daniel jodidaniel" node scripts/dependabot-config-health.js --dry-run
```

## Dependabot sweep fire

A daily job (`.github/workflows/dependabot-sweep-fire.yml`, running
`scripts/dependabot-sweep-fire.js`) lists the open pull requests of every
non-fork, non-archived repo under both `SYNC_OWNERS`. Where one is by
`dependabot[bot]` and the repo's `dependabot-auto-merge.yml` listens for it,
the job sends the `dependabot-auto-merge-sweep` `repository_dispatch` event,
which starts the sweep there. A repo with no Dependabot pull request gets no
run that day, so a private repo spends no billed minute on an empty sweep;
each repo's sweep also runs once a week whatever is open. See
[ADR 0057](docs/decisions/0057-the-dependabot-sweep-runs-where-a-pull-request-is-open.md)
for the measurements and the rejected alternatives.

Credential: the same `agents-md-sync` App tokens, down-scoped at mint time to
`contents: write` (what a `repository_dispatch` event needs) and
`pull-requests: read`. The log counts private repos and does not name them.

Local dry run (sends nothing):

```bash
SYNC_OWNERS="Adam-S-Daniel jodidaniel" node scripts/dependabot-sweep-fire.js --dry-run
```

## Impact report

A daily job (`.github/workflows/impact-report.yml`, running
`scripts/impact-report.js`) measures real-work outcomes for the project
dashboard's impact view. For every non-fork, non-archived repo under both
`SYNC_OWNERS`, and each of the last 8 ISO weeks (named by their Monday, UTC),
it counts PRs opened, merged, closed unmerged and reverted (`Revert "` titles),
merged PRs labelled `agent-authored`, merged PRs whose merge commit on the
default branch carries a failed check run, and the `agent-checks` CI job's
runs and failures on PR heads. Private repos are folded into one `private`
row per week; no titles, authors, branch names or PR numbers are recorded or
logged. Any read failure fails the run and publishes nothing.

It publishes `usage/weekly-ci.json` to skills-evals' `persistent/eval-results`
branch, committing that one path and nothing else, and skips the commit while
the rows are unchanged and the published file is under 6 days old.

Credential: the `agents-md-sync` App (see "Required secrets"), minted per owner
read-only (contents, pull requests, checks, actions, metadata) for the sweep,
plus one token for `Adam-S-Daniel` limited to the `skills-evals` repository
with Contents: write for the publish.

## Cron coverage

A `schedule:`-triggered workflow fails silently — no PR goes red, nothing
notifies. This repo's own `drift-report.yml` was red for 26 consecutive nights
before anyone noticed. `scripts/check-cron-coverage.js` is the gate that says a
repo running crons actually calls a `scheduled-run-health` reusable, and that
the caller it has can fire and can file. A repo without an `actions.lock` calls
cms-platform's. A repo with one calls this repo's
`scheduled-run-health-reusable.yml`, because a reusable is covered by the
lockfile of the repo that defines it and cms-platform has none (ADR 0024's
2026-10-31 addendum). The daily `health-reusable-parity.yml` keeps that copy in
step with cms-platform's and moves its release pin,
`.github/health-audit-platform-ref`, in a self-merging PR.

Two forms, answering two different questions:

```bash
# "Is THIS repo covered?" — what ci.yml runs. A runner has exactly one repo
# checked out, so this is the form that can exist in CI at all.
node scripts/check-cron-coverage.js

# "Is the FLEET covered?" — every repo repos.yml names under
# cron_coverage.fleet, resolved against a disk root. A named repo that is not
# there, or is not fully checked out, is an ERROR: absence is never a pass.
node scripts/check-cron-coverage.js --repos-root /home/user

# …or an explicit subset, on purpose.
node scripts/check-cron-coverage.js --repos-root /home/user \
  --require _agent-guidance,skills-evals
```

The gate is offline by design (pure filesystem, no network), so it can only
know the fleet `repos.yml` declares. `drift-report.sh` is the half that
discovers, and it flags any repo in either owner that neither
`cron_coverage.fleet` nor `cron_coverage.out_of_scope` classifies — so the list
can go stale, but not quietly. See
[ADR 0003](docs/decisions/0003-cron-coverage-is-fleet-listed.md) for why the
fleet is declared rather than inferred from whatever happens to be cloned.

## Repeated guidance across repos

No workflow here can judge whether a paragraph under one repo's
`## Repo-specific additions` is fleet-general. Finding text that repeats is
mechanical, though, so the nightly drift report does it: its
"Repo-specific guidance overlap" section
([`scripts/guidance-overlap.js`](scripts/guidance-overlap.js)) lists blocks
repeated across repos and local copies of `base.md` or a section file. It names repos and
line ranges only, because the report is public and some repos are private.
Nothing in it fails the run. The weekly
[Fleet health audit](docs/routines/fleet-health-audit.md) (item 8) makes the
judgment on each entry.

This replaced the daily "Guidance centralization audit" Routine, retired on
2026-11-09; its spec and run log are kept as
[evidence](docs/evidence/2026-11-09-guidance-centralization-audit-retired.md).

## Language fit

The nightly drift report also carries a "Language fit" section
([`scripts/language-fit.js`](scripts/language-fit.js)). Per repo it finds
sections requested for a language the repo lacks (and languages with no
section), languages whose GitHub bytes are mostly fixture, generated or
vendored files with no linguist attribute, and manifests Dependabot does not
cover. Private repos show a category and a count only. Findings feed the
"Language fit findings" issue, which a fleet worker fixes one repo per PR.

## Layout

```
agents-md/              # managed AGENTS.md content (base + opt-in sections)
scripts/                # build, sync, drift-report, guidance overlap,
                        #   lock bump, cron coverage, status, Codex hook
                        #   registration
docs/decisions/         # ADRs (start at the README there)
docs/routines/          # specs for the scheduled Claude Routines that audit
                        #   what no workflow here can check
.github/workflows/      # CI, sync-on-push, nightly drift report,
                        #   consumer-lock bump every six hours, cron
                        #   health, daily impact report, routine fires
.agents-sync.example.yml
repos.yml               # exclusions, default sections, skills-bootstrap pin,
                        #   cron-coverage fleet + out-of-scope
AGENTS.md               # GENERATED from agents-md/ — this repo's own copy
CLAUDE.md               # the bridge that makes AGENTS.md load here too
.gitattributes          # the hook-script LF line the sync appends everywhere
                        #   else (ADR 0019): nothing syncs this repo
.claude/                # self-hosted skills-bootstrap hook + its registration:
                        #   the sync skips this repo, so nothing delivers here
skills.lock             # which bundles THIS repo installs (never written by
                        #   the sync — see repos.yml's skills_bootstrap block)
test/run-tests.sh
```
