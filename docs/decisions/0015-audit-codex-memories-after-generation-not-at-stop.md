# 0015 — Audit Codex memories after generation, not at Stop

> Note: ADR 0015 is also used by [0015-bump-prs-never-ask-for-native-auto-merge.md](0015-bump-prs-never-ask-for-native-auto-merge.md) (bump pull requests never ask for native auto-merge); the two are distinct decisions, numbered in parallel by mistake.

**Status:** Accepted (2026-10-02). Superseded in part by [0026](0026-memory-is-curated-by-a-routine-and-promoted-through-the-fleet-worker.md). Extended 2026-12-25 to cover raw imported notes (last addendum).

## Context

[ADR 0013](0013-a-memory-note-outside-a-repo-names-its-home.md) makes a Claude
Code memory note either a pointer to a committed repo home or an explicit
`type: user` exemption, and its `Stop` hook gates only notes written by that
session. [_agent-guidance issue 129](https://github.com/Adam-S-Daniel/_agent-guidance/issues/129)
asked whether Codex can carry the same contract. The issue reserved ADR 0014;
[ADR 0014](0014-dependabot-config-health-is-swept-centrally.md) was already on
the branch when this research began, so this record is 0015. Nothing already
merged was renumbered.

The original investigation below is pinned to the public `rust-v0.154.0`
source for codex-cli 0.154.0. The implementation targets **0.160.0**, after
an offline comparison of the supplied tagged source trees. The
[re-pin evidence](../evidence/codex-memory-129.md#2026-10-02-implementation-re-pin-to-01600)
records every relevant delta. In particular, [migration 0002](https://github.com/openai/codex/blob/rust-v0.160.0/codex-rs/state/memory_migrations/0002_consolidation_progress.sql#L1-L6)
adds consolidation readiness state, and [dual-write startup](https://github.com/openai/codex/blob/rust-v0.160.0/codex-rs/memories/write/src/start.rs#L40-L73)
can write both `memories/` and `memories_v2/`, with
[separate databases using the same migrations](https://github.com/openai/codex/blob/rust-v0.160.0/codex-rs/state/src/sqlite.rs#L81-L95).
The earlier history remains below; it must not be read as the current file
layout specification. The [current hooks documentation](https://developers.openai.com/codex/hooks.md)
and [current configuration reference](https://developers.openai.com/codex/config-reference)
describe a moving product surface; source links below pin the claims on which
this decision depends. The investigation did not inspect a production Codex
home, copy credentials, enable native memory against an authenticated provider,
or demonstrate native extraction. Hook probes used an isolated temporary
`CODEX_HOME`; a mock provider, where used, proved request transport only. The
installed plugin inventory was deliberately not enumerated, so this record
makes no claim about production plugin-provided memory surfaces. The exact
probe boundary and transcript are recorded in
[`docs/evidence/codex-memory-129.md`](../evidence/codex-memory-129.md).

### The native writer is global, asynchronous and processes older threads

`features.memories` is a stable feature but
[off by default](https://github.com/openai/codex/blob/rust-v0.154.0/codex-rs/features/src/lib.rs#L1100-L1105).
When enabled, the only non-test app-server call site starts memory work after a
new input turn has successfully started and a primary environment is available
([`turn_processor.rs`](https://github.com/openai/codex/blob/rust-v0.154.0/codex-rs/app-server/src/request_processors/turn_processor.rs#L669-L681)).
That path includes standalone execution: `codex exec` starts an in-process app
server and sends `TurnStart`
([`exec/lib.rs`](https://github.com/openai/codex/blob/rust-v0.154.0/codex-rs/exec/src/lib.rs#L973),
[`exec/lib.rs`](https://github.com/openai/codex/blob/rust-v0.154.0/codex-rs/exec/src/lib.rs#L1137-L1141)).
The task then checks that the thread is non-ephemeral and a root thread, that
memory is enabled and that the state database exists; it spawns the writer
asynchronously
([`start.rs`](https://github.com/openai/codex/blob/rust-v0.154.0/codex-rs/memories/write/src/start.rs#L33-L80)).
Generation eligibility is resolved separately: `generate_memories` defaults to
true inside the enabled feature, while `dedicated_tools` defaults to false
([`types.rs`](https://github.com/openai/codex/blob/rust-v0.154.0/codex-rs/config/src/types.rs#L290-L355)).

The selection query deliberately excludes the current thread. It selects older
idle threads with `cwd_filters: None`, `project_id: None` and memory mode
enabled
([`memories.rs`](https://github.com/openai/codex/blob/rust-v0.154.0/codex-rs/state/src/runtime/memories.rs#L220-L249)).
The tagged defaults use six idle hours, ten days of maximum age, two rollouts
per pass, up to 256 raw records for consolidation, 30 days since last use, and
a 25-percent remaining-rate-limit threshold
([`types.rs`](https://github.com/openai/codex/blob/rust-v0.154.0/codex-rs/config/src/types.rs#L48-L53)).
An unavailable rate-limit snapshot does not block generation, so the threshold
is a guard when usage is known, not an authentication requirement.
The current configuration reference documents different rollout and age
defaults; this drift is why source claims here stay pinned to 0.154.0.
The `cwd` recorded in generated Markdown and its `applies_to` rules are useful
provenance and retrieval boundaries; they do not create separate per-project
stores. The writer's selection is CODEX_HOME-wide.

The jobs ledger does retain useful partial attribution. A Phase 1 claim records
the invoking root thread as `worker_id` while the claimed `job_key` identifies
the older source thread
([`memories.rs`](https://github.com/openai/codex/blob/rust-v0.154.0/codex-rs/state/src/runtime/memories.rs#L165-L278));
Phase 2 likewise claims work with the invoking root thread
([`phase2.rs`](https://github.com/openai/codex/blob/rust-v0.154.0/codex-rs/memories/write/src/phase2.rs#L234-L240)).
That makes a post-run audit of observed jobs plausible. It is not a durable
per-session completion log: Phase 1 upserts overwrite the worker and timing
fields for a reused job key, and Phase 2 rewrites one global job row
([`memories.rs`](https://github.com/openai/codex/blob/rust-v0.154.0/codex-rs/state/src/runtime/memories.rs#L735-L768),
[`memories.rs`](https://github.com/openai/codex/blob/rust-v0.154.0/codex-rs/state/src/runtime/memories.rs#L1170-L1193)).
The asynchronously spawned work is not joined to the invoking thread's
`Stop`, so a same-session gate can run before its eventual writes.

### Neither native storage layer carries ADR 0013's contract

Phase 1 stores one row per source `thread_id` in `stage1_outputs`, with source
update time, raw memory, rollout summary and slug, generation time, usage and
selection fields
([`0001_memories.sql`](https://github.com/openai/codex/blob/rust-v0.154.0/codex-rs/state/memory_migrations/0001_memories.sql#L1-L12)).
It and the jobs ledger live in `memories_1.sqlite`; source-thread metadata is
read from the separate `state_5.sqlite`. Both filenames resolve under the
configured SQLite home, which defaults to `CODEX_HOME`
([`sqlite.rs`](https://github.com/openai/codex/blob/rust-v0.154.0/codex-rs/state/src/sqlite.rs#L29-L47),
[`config/mod.rs`](https://github.com/openai/codex/blob/rust-v0.154.0/codex-rs/core/src/config/mod.rs#L3983-L3988)).
Its strict model output contains only `raw_memory`, `rollout_summary` and
`rollout_slug`
([`phase1.rs`](https://github.com/openai/codex/blob/rust-v0.154.0/codex-rs/memories/write/src/phase1.rs#L136-L148)).
There is no stable per-fact identity, `home` or user-exemption field in that
schema.

The generated filesystem root is `$CODEX_HOME/memories`
([`lib.rs`](https://github.com/openai/codex/blob/rust-v0.154.0/codex-rs/memories/write/src/lib.rs#L116-L117)).
Phase 2 materializes the extracted rollout summaries as timestamp/hash/slug
Markdown filenames whose slug can change, and rebuilds `raw_memories.md`
([`phase2.rs`](https://github.com/openai/codex/blob/rust-v0.154.0/codex-rs/memories/write/src/phase2.rs#L205-L222),
[`storage.rs`](https://github.com/openai/codex/blob/rust-v0.154.0/codex-rs/memories/write/src/storage.rs#L112-L237)).
It then consolidates and reorganizes the global
`MEMORY.md` and `memory_summary.md`
([`storage.rs`](https://github.com/openai/codex/blob/rust-v0.154.0/codex-rs/memories/write/src/storage.rs#L30-L77),
[`phase2.rs`](https://github.com/openai/codex/blob/rust-v0.154.0/codex-rs/memories/write/src/phase2.rs#L148-L186)).
The managed tree can also contain generated `skills/<name>/SKILL.md` with
scripts, templates and examples
([`consolidation.md`](https://github.com/openai/codex/blob/rust-v0.154.0/codex-rs/memories/write/templates/memories/consolidation.md#L20-L35)).
The consolidation format requires task groups, scope, `applies_to` and rollout
provenance, but it is a rewritten Markdown knowledge base rather than an
independent YAML record per fact
([`consolidation.md`](https://github.com/openai/codex/blob/rust-v0.154.0/codex-rs/memories/write/templates/memories/consolidation.md#L202-L241)).
Validation checks file shape and summary version; it does not validate
ownership, a durable home or a per-entry schema
([`workspace.rs`](https://github.com/openai/codex/blob/rust-v0.154.0/codex-rs/memories/write/src/workspace.rs#L50-L81)).
Embedding a custom `home` label in generated prose would therefore provide no
preservation guarantee.
The tree's internal `.git` baseline and `phase2_workspace_diff.md` do not form
an audit log: preparation removes the old diff, and successful consolidation
removes it again before resetting the baseline
([`workspace.rs`](https://github.com/openai/codex/blob/rust-v0.154.0/codex-rs/memories/write/src/workspace.rs#L10-L47)).

Codex does have an opt-in ad hoc note surface, so the conclusion is not that
all native memory is unwritable. On an explicit user request it can create one
timestamped Markdown note under `extensions/ad_hoc/notes`
([`read_path.md`](https://github.com/openai/codex/blob/rust-v0.154.0/codex-rs/ext/memories/templates/memories/read_path.md#L117-L123)).
The tool accepts only a filename and note, and writes the note verbatim with
create-new semantics
([`ad_hoc_note.rs`](https://github.com/openai/codex/blob/rust-v0.154.0/codex-rs/ext/memories/src/tools/ad_hoc_note.rs#L22-L37),
[`local/ad_hoc_note.rs`](https://github.com/openai/codex/blob/rust-v0.154.0/codex-rs/ext/memories/src/local/ad_hoc_note.rs#L12-L39)).
It supplies no native home or user-exemption metadata. The separate history
notes extension persists virtual notes only within a rollout across context
transitions and uses a backend API, so it is not a local cross-session memory
store that this contract can scan
([`tools.rs`](https://github.com/openai/codex/blob/rust-v0.154.0/codex-rs/ext/history-notes/src/tools.rs#L27-L28),
[`backend.rs`](https://github.com/openai/codex/blob/rust-v0.154.0/codex-rs/ext/history-notes/src/backend.rs#L29-L88)).

External-agent import is different again: imported Markdown keeps its source
frontmatter, and a project `scope.json` records cwd, but that metadata must not
be reinterpreted as a native Codex thread identity
([`memory_import.rs`](https://github.com/openai/codex/blob/rust-v0.154.0/codex-rs/external-agent-migration/src/memory_import.rs#L12-L32)).
When memory use is enabled, Codex reads and token-truncates a nonempty
`memory_summary.md` into developer policy
([`prompts.rs`](https://github.com/openai/codex/blob/rust-v0.154.0/codex-rs/ext/memories/src/prompts.rs#L23-L50)).
With `dedicated_tools` enabled it also exposes ad hoc write, list, read and
search tools over the same store
([`extension.rs`](https://github.com/openai/codex/blob/rust-v0.154.0/codex-rs/ext/memories/src/extension.rs#L104-L123),
[`tools/mod.rs`](https://github.com/openai/codex/blob/rust-v0.154.0/codex-rs/ext/memories/src/tools/mod.rs#L30-L52)).

The `/memories` command offers “Use memories”, “Generate memories” and “Reset
all memories” for the current Codex home
([`memories_settings_view.rs`](https://github.com/openai/codex/blob/rust-v0.154.0/codex-rs/tui/src/bottom_pane/memories_settings_view.rs#L80-L130)).
No singular `/memory` command appears in the 0.154.0 command enum
([`slash_command.rs`](https://github.com/openai/codex/blob/rust-v0.154.0/codex-rs/tui/src/slash_command.rs#L27-L148)).
The corresponding config switches independently prevent injection into future
sessions or generation from new threads
([configuration reference](https://developers.openai.com/codex/config-reference#memoriesgenerate_memories)).

> “When `false`, Codex skips injecting existing memories into future sessions.”
> — [Codex configuration reference](https://developers.openai.com/codex/config-reference#memoriesuse_memories)

Those controls can reduce exposure, but they do not attach repo ownership to a
fact that is retained.

### Lifecycle hooks expose partial evidence, not ADR 0013 parity

Codex hooks receive `session_id`, `cwd`, event name and an unstable transcript
path; turn-scoped events also receive `turn_id`. `SessionStart` adds a start
source; plain stdout or JSON `additionalContext` becomes developer context.

> “Plain text on `stdout` is added as extra developer context.”
> — [Codex hooks documentation](https://developers.openai.com/codex/hooks.md#sessionstart)

`PostCompact` adds only a manual/automatic trigger, ignores plain stdout, and
can stop after compaction with JSON `continue: false`. `Stop` adds the latest
assistant message and `stop_hook_active`; JSON `decision: "block"` continues
the turn with its reason as a new prompt, so the loop guard must prevent a
repeat. `SessionEnd` adds only reason `other`, can run after 30 idle minutes,
and is advisory: its output cannot keep the thread open
([hooks documentation](https://developers.openai.com/codex/hooks.md#hooks)).

The jobs ledger can tell a later auditor which invoking worker claimed which
Phase 1 source while that mutable row remains. The hook payload alone cannot,
and hook completion is not the memory task's completion boundary. Memory
consolidation also explicitly drops user, project, plugin and session `Stop`
hooks while retaining managed and executor hooks
([`stop.rs`](https://github.com/openai/codex/blob/rust-v0.154.0/codex-rs/hooks/src/events/stop.rs#L68-L89)).
An ordinary root `Stop` can therefore observe its own turn and a managed
consolidation `Stop` could observe a different authority surface, but neither
supplies the synchronous per-fact mutation/completion contract ADR 0013 uses.
A readable transcript shows what a session said; it does not prove that a later
global pass extracted a specific fact, merged it with other sources, or
preserved it after another rewrite.

Non-managed hooks also run only after the exact definition hash is reviewed
and trusted; project hooks require the project config layer to be trusted
([hooks documentation](https://developers.openai.com/codex/hooks.md#review-and-trust-hooks)).
That hash covers normalized hook configuration, not the contents of a script
named by an unchanged command
([probe source findings](../evidence/codex-memory-129.md#source-findings)).
`--dangerously-bypass-hook-trust` bypasses that review for one invocation; it
does not persist trust or change event data.
Trust determines whether an auditor runs. It does not add memory provenance to
the hook payload.

The credential-free 0.154.0 probe observed `SessionStart`, two `Stop` calls
whose loop guard changed from false to true, and `SessionEnd`; its 13 assertions
passed and a mutated expected guard failed assertion 5. `PostCompact` was
configured but did not fire, so its behavior above is source evidence only.
The manually created memory fixture reached the request as developer context,
but native memory was disabled and both native memory tables remained empty.
That proves hook transport, not native extraction or attribution
([probe transcript](../evidence/codex-memory-129.md#credential-free-cli-probe)).

## Decision

Ship [`scripts/audit-codex-memory.py`](../../scripts/audit-codex-memory.py) as
an operator-run, Python standard-library audit. It does not register a hook,
gate Stop, edit memory, promote facts, or choose homes. `--codex-home` selects
the store; the default is `$CODEX_HOME`, otherwise `~/.codex`. `audit` is the
default subcommand. Its store header reports the inspected home, both managed
roots, and the exact locally detectable `codex --version` (or `undetectable`).
That executable version does not prove which version originally wrote a store.

Scan both `memories_1.sqlite` and `memories_v2_1.sqlite`, and both `memories/`
and `memories_v2/`. The supported database schema is the tables and column
types from [0001](https://github.com/openai/codex/blob/rust-v0.160.0/codex-rs/state/memory_migrations/0001_memories.sql#L1-L35)
and [0002](https://github.com/openai/codex/blob/rust-v0.160.0/codex-rs/state/memory_migrations/0002_consolidation_progress.sql#L1-L6).
When SQLx migration metadata is present, require successful versions 1 and 2;
an otherwise exact hand-built schema may omit that bookkeeping. Missing or
extra tables/columns, a nonzero SQLite `user_version`, unknown migration
versions or database filenames, orphan WAL/SHM files, unreadable state,
special files, symlinks in inspected paths, and detected SQLite-home
overrides are errors, never a clean empty store. Configuration parsing uses
Python 3.11's standard-library `tomllib`; an unavailable parser is exit 2.

Read database and companion bytes into a private temporary snapshot, rejecting
files that change during capture. Open that snapshot with a `file:...?mode=ro`
SQLite URI and `PRAGMA query_only=ON`, in a read transaction. Do not use
`immutable=1`: it can omit committed data still in a live WAL. Reading the
original with `mode=ro` alone can change its shared-memory reader state; the
private copy keeps that coordination outside the memory store. Delete the
temporary snapshot after reading. Read filesystem artifacts twice, comparing
exact bytes and file identity/stat metadata, and reject observed movement.
The filesystem and separate databases do not share an atomic snapshot;
operators should audit after the writer has settled.

Fact records have these explicit review boundaries:

| Surface | Identity and revision | Exact content digested |
| --- | --- | --- |
| `phase1` | Namespace and `stage1_outputs.thread_id`; integer revision `source_updated_at` | UTF-8 JSON array `[raw_memory, rollout_summary, rollout_slug]`, serialized with `ensure_ascii=False` and separators `(',', ':')`. This framing preserves field boundaries, whitespace, and null versus empty slug. A summary-only v2 row is reviewed. |
| `ad-hoc` | Path relative to the selected home, including namespace, beneath `extensions/ad_hoc/notes/`; no native revision | Whole file bytes. |
| `consolidated` | Relative path plus numbered heading path and heading-ancestry fingerprints; no native revision | Exact section bytes in `MEMORY.md`, `memory_summary.md`, `raw_memories.md`, and Markdown under `rollout_summaries/`. |
| `skill` | Relative path and the same section locator for Markdown; file path for other files; no native revision | Markdown section bytes or whole non-Markdown file bytes under `skills/**`. |

Markdown granularity is a byte partition, not a claim that Codex emits one
record per semantic fact. Recognize ATX headings with up to three leading
spaces and one to six `#` characters followed by whitespace or end of line,
and setext underlines outside backtick/tilde fenced code. A section starts at
its heading, includes that heading, and ends immediately before the next
heading at any level. Bytes before the first heading are a preamble `[0]`;
a nonempty headingless file is one preamble record; an empty file has none.
Number headings from 1 among siblings under the nearest preceding lower-level
heading, so duplicate titles remain distinct. Fingerprint ancestor headings
so changing a parent's scope also invalidates descendant review. This is a
documented lexical partition, not a complete CommonMark renderer: other syntax
stays in the surrounding record and is still digested. No file bytes are
discarded. Internal `.git` data, generated diff/instruction tooling, and
other extension/plugin persistence surfaces are outside this audit's coverage.

Each record reports `surface`, `identity`, `revision`, SHA-256 `digest`, and
`id`. The id is SHA-256 of canonical UTF-8 JSON
`[surface, identity, revision, digest]` (sorted object keys, no extra
separators, `ensure_ascii=False`). Default output contains locators, digests,
and verdicts, including numeric/fingerprinted heading paths rather than
heading text. `--show` explicitly includes reviewed content. Locators can
themselves be sensitive; do not publish a production audit transcript.

`--sidecar` defaults to `$CODEX_HOME/memory-homes.json`, outside both managed
roots so native consolidation/reset does not own it, while it stays associated
with the selected profile. The auditor rejects a sidecar inside either managed
root or aliasing a memory database/companion. Its JSON schema is
`{"version": 1, "entries": {"<id>": <entry>}}`. Each entry repeats `surface`,
`identity`, `revision`, and `digest` and contains **either** a nonempty
`homes` array **or** `"exempt": "user"`. Reject duplicate keys, malformed
entries, invalid homes, key/content mismatches, and unknown sidecar versions.
Home validation ports the `split_home` parser in
[`memory-home.sh`](../../.claude/hooks/memory-home.sh): `<owner>/<repo>:<path>`
or `https://github.com/<owner>/<repo>/blob/<ref>/<path>`, with the same trimming
and empty-slash-component semantics. It validates form, not committed existence.

`attest --record <id> --home <home>` (repeat `--home` for several homes), or
`attest --record <id> --exempt-user`, rescans and requires that exact current
record. It writes only the sidecar, preserving other entries, through a
mode-0600 temporary file, flush/fsync, semantic reparse, and atomic replacement.
Its parent must already exist. An invalid/unparseable existing sidecar refuses
attestation with **exit 3 and no write**. Other unsupported/unreadable states
and invalid arguments use **exit 2**. Run attestations serially; atomic
replacement is not a concurrent-editor merge protocol.

`audit` exits **0** when every observed record is homed or exempt, **1** for
unattested records, and **2** for unsupported/unreadable state or invalid
sidecar. An absent home or empty supported surfaces exits 0 with the explicit
`no memory store (absent or empty supported surfaces)` line: there is no
observed fact to attest. A present but unreadable or incompatible database is
not absence. New content, digest changes, native revision changes, namespace,
thread-id or path changes, and heading-path changes produce new findings;
older sidecar entries remain historical and do not cover them.

A user exemption covers the **whole** reviewed record. One personal paragraph
cannot exempt neighboring work facts. The operator must split mixed material
through the appropriate native mechanism or supply durable homes for its work
facts and attest the record with those homes. The auditor does not classify
facts or silently rewrite the native store to accomplish that split.

## Consequences

- **The Claude contract remains stronger.** A Claude note has a stable file and
  explicit frontmatter that a same-session `Stop` hook can inspect. Codex gets
  an operator-run verifier, with no automatic gate.
- **A later audit can cover automatic and ad hoc memory without pretending the
  two have identical provenance.** Phase 1 has a source thread; ad hoc notes
  have a path but no source thread; consolidated entries may have only textual
  lineage. The record identities and sidecar preserve those distinctions.
- **A clean audit will be a statement about exact content at one store root and
  one Codex version, not proof that every fact was attributed correctly.** A
  model can combine or omit facts during extraction and consolidation before
  the auditor sees them.
- **Rewrites deliberately cause renewed review.** This is noisier than storing
  a free-form `home` line inside `MEMORY.md`, but it avoids treating stale
  metadata as proof after the content it described changed.
- **Review costs increase.** Raw rows, materialized rollouts, and consolidated
  sections can repeat the same fact and each needs review. Ordinal shifts and
  changed ancestor headings deliberately invalidate review. Old sidecar
  entries accumulate; there is no automatic pruning. Temporary database/WAL
  snapshots add disk use and memory use during a scan.
- **A home remains an operator assertion.** The auditor checks locator syntax
  and exact reviewed content, not whether a remote file exists, was committed,
  or actually owns every work fact. It neither resolves local clones nor
  sends network requests. A clean empty store is not evidence that generation
  was enabled or ever succeeded.
- **No lifecycle trigger is recommended yet.** A future SessionStart nudge
  could audit earlier completed writes, but a current-session Stop cannot
  establish global post-generation completion. Keep this operator-run until
  a reliable writer-completion boundary exists; ordinary consolidation Stop
  hooks remain filtered in the 0.160.0 source. A mixed filesystem/SQLite
  rewrite can also race a scan; capture checks detect observed changes but do
  not turn the entire store into one transaction.
- **Disabling generation is still available as an operator choice.** It closes
  the generation path but also discards the feature's benefit; it is not the
  fleet contract chosen here.
- **Chronicle remains outside the evidence boundary.** It is marked under
  development and off by default in this source version, but this source
  archive did not expose enough of its production persistence path to specify
  an audit target
  ([0.154.0 `lib.rs`](https://github.com/openai/codex/blob/rust-v0.154.0/codex-rs/features/src/lib.rs#L1130-L1135),
  [0.160.0 `lib.rs`](https://github.com/openai/codex/blob/rust-v0.160.0/codex-rs/features/src/lib.rs#L1188-L1193)).

## Alternatives considered

### Port the Claude `Stop` hook

Rejected for full parity because the selected source is an older thread, the
writer runs asynchronously from a later turn, the mutable job row is not a
durable completion ledger, and consolidation suppresses ordinary `Stop` hooks.
A gate can run before the write it is meant to inspect.

### Gate only auditor-owned ad hoc notes

Viable as a narrower contract because those notes have explicit paths and
create-new writes. Rejected as the answer to issue 129 because it leaves
automatic extraction and consolidation unaudited.

### Audit the worker-attributed jobs ledger

Rejected as a record-identity source because job rows are overwritten and the
global Phase 2 row aggregates sources. The auditor checks the `jobs` schema
but does not infer fact ownership from its mutable worker attribution; it
reviews persisted Phase 1 records and filesystem artifacts directly.

### Install a managed consolidation `Stop` hook

Potentially viable under a different authority model because managed and
executor hooks survive consolidation filtering. Rejected for this proposal
because it does not solve asynchronous root completion or provide per-fact
identity, and fleet user configuration does not own the managed hook surface.

### Put `home` inside generated Markdown

Rejected because consolidation owns and rewrites those artifacts, and the
validator has no per-entry extension field or preservation rule. A label that
survives one pass is not an enforceable contract.

### Treat `cwd` or `applies_to` as the durable home

Rejected because they describe where guidance applies, not which committed
file owns it. Selection is global and can combine sources from several repos.

### Audit SQLite alone

Rejected as the whole mechanism. SQLite offers the strongest Phase 1 source
identity, but ad hoc notes live on disk and consolidated content can differ
from raw extraction. It remains one input to a multi-surface audit.

### Automatically promote or delete every finding

Rejected for the same reason as ADR 0013: choosing a repo, destination and
user-only exemption requires judgment. Automatic promotion can publish
personal material; automatic deletion can erase useful context.

## Addendum — imported resources and audit scope (2026-10-04)

Observed CLI: `codex-cli 0.160.0`. For
[issue 183](https://github.com/Adam-S-Daniel/_agent-guidance/issues/183), the
[source evidence](../evidence/codex-memory-129.md#2026-10-04-import-memory-destination-source-evidence-cli-01600)
records source reads at the dereferenced `rust-v0.160.0` tag. `/import`
and consolidation have not been run, and no real memory store has been
inspected. The Decision above is unchanged.

The source copy path targets
`$CODEX_HOME/memories/extensions/external_agent_import/resources/<project-key>/`
and preserves each successful copy's bytes. Existing `metadata.home`
frontmatter should therefore survive; absent or invalid frontmatter is not
repaired or validated. A workspace change attempts to enqueue consolidation,
whose extension instructions ask it to retain detailed resource files and
route scoped knowledge into `MEMORY.md` and `memory_summary.md`. Neither a
successful consolidation nor complete propagation was observed.

The auditor covers derived text only when it reaches its supported files.
It does not cover the raw imported resource directory, which falls under the
Decision's excluded extension/plugin persistence surfaces. Source notes
cannot be presumed to have passed a Claude Stop hook or to name valid repo
homes. Whether to extend coverage requires an owner decision; this evidence
does not settle that policy or fully resolve the issue. The linked evidence
includes a disposable-profile experiment for live destination and byte
verification.

## Addendum — live import and the memory-home boundary (2026-10-08 UTC / 2026-10-07 EDT)

The [live fabricated import evidence](../evidence/codex-memory-129.md#2026-10-08-utc--2026-10-07-edt-live-fabricated-memory-import-cli-01610)
for [issue 183](https://github.com/Adam-S-Daniel/_agent-guidance/issues/183)
now establishes raw-resource byte preservation with installed
`codex-cli 0.161.0` and its stdio app-server migration RPC backend. The
Decision above remains unchanged. This is a disposable-profile backend
test, with no real credentials, memories, or model turns; it does not test
the `/import` UI or settle the session-availability documentation tracked
by [issue 278](https://github.com/Adam-S-Daniel/_agent-guidance/issues/278).

With `features.external_agent_memory_import=true`, the importer copied a
183-byte fabricated note retaining
`metadata.home: example/repo:docs/note.md` and a 77-byte note without
frontmatter into
`memories/extensions/external_agent_import/resources/fabricated-project/`,
preserving their relative paths and bytes. Its `scope.json` matched the
existing fabricated project. The completion notification reported one
synchronized memory project and no failures. A default-disabled control
detected the fabricated session but no memory item. The controls passed
28 and 7 assertions respectively, both exit 0, inside PID and network
namespaces with zero calls to a sentinel `claude` command. Changing the
copied home value made the byte verifier fail at assertion 10, exit 1;
a fresh restored import passed all 28 assertions, exit 0.

The imported note's home is still a source assertion, not proof that its
destination exists in committed repo content or that a Claude Stop hook
reviewed it. Copying the note without frontmatter confirms that import
does not enforce the memory-home contract established for
[issue 129](https://github.com/Adam-S-Daniel/_agent-guidance/issues/129).
With generation and use disabled, the native ledger retained a
`memory_consolidate_global` / `global` job with `status=pending`,
`finished_at=null`, and `last_success_watermark=0`. There were zero
`stage1_outputs` rows and no generated `MEMORY.md` or `memory_summary.md`.
Import completion and consolidation completion are separate boundaries;
the latter was not observed. Later preservation or propagation of home
metadata remains unverified.

The shipped [auditor](../../scripts/audit-codex-memory.py) exited 0 with
`records=0, findings=0` while both raw imported resources existed. Its
existing generated/ad hoc coverage therefore cannot be treated as a
clean bill for imported memory. Derived records that later reach supported
surfaces still require content-bound attestations under the existing
Decision; an imported home label does not substitute for those attestations.

**Recommendation awaiting the owner:** add separate raw-resource coverage
so a retained imported note without a home cannot remain invisible to the
audit. The alternative is to retain the current generated/ad hoc scope
and explicitly accept the unaudited raw-import surface. This addendum
records the measured gap and recommendation; it neither chooses for the
owner nor changes the auditor, accepted Decision, or automatic-gating
policy.

## Addendum — the importer is on by default from 0.179.0 (2026-12-25)

The control in the addendum above ("a default-disabled control detected the
fabricated session but no memory item") holds only through 0.178.0. The same
credential-free check, run on three versions with the feature unset, found:

| Codex | Memory item detected | Note copied |
| --- | --- | --- |
| 0.178.0 | no | no |
| 0.179.0 | yes | yes |
| 0.180.0 | yes | yes |

From 0.179.0 an import that selects memory copies raw notes with no setting.
`external_agent_memory_import = false` turns it off on all three versions. The
importer also writes a second copy under `memories_v2/`, which 0.161.0 did not.
[Evidence](../evidence/codex-memory-129.md#2026-12-25-the-importer-default-changed-in-01790).

The recommendation in the addendum above still awaits the owner, and matters
more now: raw imported notes stay outside the auditor's coverage, and no
opt-in stands in front of them. The Decision and the auditor are unchanged.

## Addendum — raw imported notes are audited (2026-12-25)

The owner accepted the recommendation above on 2026-12-25. The auditor now has
a fifth surface, which replaces the Decision's exclusion for this one directory:

| Surface | Identity and revision | Exact content digested |
| --- | --- | --- |
| `imported` | Path relative to the selected home, including namespace, beneath `extensions/external_agent_import/resources/`; no native revision | Whole file bytes, for every file except the importer's own `<project>/scope.json`. |

- **A home named inside an imported note does not clear it.** It is the source's
  claim. The note needs an attestation like any other record.
- **One note imported once gives two records**, one under `memories/` and one
  under `memories_v2/`. Each needs its own attestation, because the namespace is
  part of a record's identity.
- **`instructions.md` stays out**, as importer tooling. Other extension and
  plugin surfaces are still outside the audit.
- **It is still run by hand.** Nothing audits an import automatically.

The auditor also accepts an empty `memories.lock`, which 0.180.0 creates beside
`memories_v2.lock`. Without that it refused every profile that had it, exit 2.
[Evidence](../evidence/codex-memory-129.md#2026-12-25-the-auditor-covers-imported-notes).

## References

- [_agent-guidance issue 129](https://github.com/Adam-S-Daniel/_agent-guidance/issues/129)
- [ADR 0013](0013-a-memory-note-outside-a-repo-names-its-home.md)
- [Codex hooks documentation](https://developers.openai.com/codex/hooks.md)
- [Codex configuration reference](https://developers.openai.com/codex/config-reference)
- [Codex `rust-v0.154.0` source](https://github.com/openai/codex/tree/rust-v0.154.0)
- [Credential-free hook probe and source evidence](../evidence/codex-memory-129.md)
