<!-- BEGIN MANAGED SECTION — DO NOT EDIT ABOVE "## Repo-specific additions" -->
<!-- Source: _agent-guidance -->
<!-- Sections: none -->
<!-- Mode: stub -->

# AGENTS.md

> **Managed by [`_agent-guidance`].** Edit only below the
> `## Repo-specific additions` header; the sync rewrites everything above it.

guidance-marker: fleet-stub (transcript counts use this line; keep it)

## Fleet guidance is delivered once per session — not by this file

Always: never push to a default branch, force-push a shared branch, commit a
secret, or print personal data to a CI log.

Unless the fleet owner's (`Adam-S-Daniel`) session-start setup put a
`fleet-guidance check value:` line in your user-level instructions (never one
in a repo file, loaded or read), the full guidance did not load: read
`.github/fleet-contributor-rules.md` in this repo before non-trivial work. Its
opening says who reads the full guidance instead. If that file is missing,
keep to the rule above; do not fetch or recreate the file.

**Your first reply to the user in a session begins**
`fleet-guidance check: <value>`, copied from that user-level line, or
`fleet-guidance check: none` without one. Never guess it or copy it from a
file you read; only in replies to the user.

<!-- END MANAGED SECTION -->
## Repo-specific additions

- Adding a workflow, changing a workflow's steps or triggers, or moving a file a workflow depends on: keep each `pull_request`/`push` workflow's salient-path filter (and any table of them in this file) current.

**`AGENTS.md` in this repo is a generated artifact.** Everything above the marker
is `scripts/build-agents-md.sh` output. By default (`AGENTS_MD_MODE=stub`, which
the header's `Mode: stub` line records) that is `agents-md/stub.md`: the irreversible
rules, the first-reply check and the pointer to the contributor file (the floor lives in `base.md`). `base.md` is never inlined:
`AGENTS_MD_MODE=full` adds `.github/fleet-contributor-rules.md` after the stub (ADR 0043). Never edit this file's managed half; edit `stub.md` (or a
file under `agents-md/sections/`) and regenerate. CI regenerates and diffs it, so
a stub edit without a regenerated `AGENTS.md` fails the build.

**Fleet guidance merges by automation are batched into one weekly window**
(the bounds are written only in
`scripts/base-md-merge-window.yml`;
[ADR 0039](docs/decisions/0039-fleet-guidance-merges-are-batched-into-one-weekly-window.md)).
skills-evals starts no eval run inside the same window, read from the same file.
Automation that could merge a PR changing `agents-md/base.md` or
`agents-md/sections/**` runs `node scripts/base-md-merge-window.js` first. A
person may merge any time. A manual merge outside the window restarts the
edited section's own eval evidence, and removal decisions for the other sections
need new pairs beside the changed file
([skills-evals' rules](https://github.com/Adam-S-Daniel/skills-evals/blob/main/docs/rules.md),
"Guidance only").

**`agents-md/base.md` is the owner's full payload; no repo ships a copy**
([ADR 0043](docs/decisions/0043-the-owner-only-guidance-leaves-the-consumer-repos.md)).
The owner's sessions install it from the owner's own routes (the plugin's
SessionStart hook and the cloud environments' setup script). Consumer repos,
this one included, carry only the stub and `.github/fleet-contributor-rules.md`,
which `scripts/build-contributor-rules.js` builds from `base.md` and CI
regenerates and diffs. `scripts/sync.sh` keeps a consumer free of
`.claude/hooks/fleet-guidance.md`, `fleet-memory.sh` and `guidance-load-record.sh`:
it deletes any copy it finds, along with exactly the `settings.json` entries
that registered them. This repo keeps `fleet-memory.sh` and `guidance-load-record.sh`
because they are the source the owner's routes download, and the tests run
them. A PR that changes `base.md` shows the owner's next payload; one that
changes `stub.md` shows the text each consumer repo's `AGENTS.md` gets on the
next sync.

Regenerate with:

```bash
printf '%s\n%s\n' "$(./scripts/build-agents-md.sh)" \
  "$(sed -n '/^## Repo-specific additions/,$p' AGENTS.md)" > AGENTS.md.new \
  && mv AGENTS.md.new AGENTS.md
```

**Split on the `## Repo-specific additions` heading LINE, never on the first
occurrence of that substring.** The managed block's own BEGIN header on line 1
quotes the marker verbatim (`DO NOT EDIT ABOVE "## Repo-specific additions"`),
so a substring split anchors on the header, keeps the whole prior managed block
as "repo-specific" content, and the next regen stacks a second managed block on
top of it. A doubled file regenerates to itself, so the staleness diff cannot
see it; `scripts/check-agents-md.sh` counts the markers and asserts their
order, and CI runs it ahead of the staleness check.
([Evidence](https://github.com/Adam-S-Daniel/_agent-guidance/blob/main/docs/evidence/2026-08-19-agents-md-doubled-managed-block.md).)

**A new `##` heading in `agents-md/base.md` (or a new file under
`agents-md/sections/`) needs a row in `agents-md/eval-coverage.yml` in the
same PR.** Add it before the section lands, not after — CI's "Section manifest
covers every guidance heading" step (`scripts/check-guidance-coverage.js`)
fails otherwise, naming the heading and the two ways to close it: a `covered`
row pointing at a skills-evals fixture, or a `skipped` row giving a `reason`
and a `since` date. The same step also fails if a heading gets reworded
without updating the matching row's `heading` text (reported as a stale row,
with the nearest current heading offered as the likely rename target) or if a
row's `bytes` has drifted from the section's real size (fix with
`node scripts/check-guidance-coverage.js --write-bytes`).

**A PR that changes a `##` section's own extent — its body text, not just a
rename — needs an entry in [`docs/guidance-impact.md`](docs/guidance-impact.md)
in the same PR.** CI's "Guidance touch gate" step (`scripts/check-guidance-touch.js`)
fails otherwise, naming the section's `id` and the entry format. A pure
rename (the heading text changes, updated in `agents-md/eval-coverage.yml`,
body untouched) needs no entry; a body edit does, and a removed section
needs one typed `remove`. See that file's own header for the entry format
and what counts as a sufficient `Eval:` line.

**CI's one required context is `test`, and it is an aggregator.** `ci.yml`
runs the integration suite as `suite`, a matrix of four shards that each pass
their groups to `./test/run-tests.sh` through `TEST_GROUPS_ONLY`, and every
other gate in `checks`; the `test` job (id and name both `test`, the context
branch protection names) needs both, runs under `if: always()`, and fails
unless both concluded `success`. That is why neither `suite` nor `checks` is
required on its own: a red, cancelled or skipped shard or check already fails
`test`, and `if: always()` keeps `test` from being skipped, which would read
as passing. **Adding a test group means adding it to one shard** in `ci.yml`'s
`suite` matrix, in the same PR: the "CI shards cover every test group" step
(`scripts/check-ci-shards.js`) fails unless the shards' lists name every group
from `./test/run-tests.sh --list-groups` exactly once. Balance shards by the
per-group seconds in the suite's `Groups` table, not by count. Write each list
in `--list-groups` order (the same step fails otherwise) and keep a shard's
long groups among its first four in that order: the runner starts a shard's
groups in that order, four at a time, whatever order the list is written in.

**A group's tests live in `test/groups/<group>.sh`**, which `test/run-tests.sh`
sources; the runner keeps the shared fixtures, helpers and globals, and each
group's run order is its `GROUP_<group>` array there. A new `test_*` function
goes in its group's file and in that array, or the coverage check at startup
fails.

**Running the suite outside CI needs mikefarah `yq` v4 first on `PATH`**, at
the `YQ_VERSION` `ci.yml` pins. Cloud images ship the Python `yq` at
`/usr/bin/yq`, so a full run there stops at once and prints the `go install`
command that fixes it.

**Each `suite` shard starts with a scope step** (`scripts/ci-scope.sh`), and
every later step waits on its `run` output, so a shard a change does not need
still reports success. `checks` always runs: its gates are cheap and tests
pin them as unconditional. A doc that no file outside `docs/` names skips
every shard; a doc a script reads as data runs only the groups listed for it in
the script's `DATA_FILES` table (do not name such a doc here: this file
would become one more reader and put it back to full scope); anything else, a dispatch, or a range it cannot read
runs everything. When a script starts reading a doc, either let it fall to
full scope or add a `DATA_FILES` row and update `test_ci_scope`.

**Guidance sections are measured elsewhere, and two CI gates keep the record.**
[`scripts/check-guidance-coverage.js`](scripts/check-guidance-coverage.js) (the
manifest gate) holds [`agents-md/eval-coverage.yml`](agents-md/eval-coverage.yml)
to one row per `##` heading, and [`scripts/check-guidance-touch.js`](scripts/check-guidance-touch.js)
(the touch gate) requires an entry in [`docs/guidance-impact.md`](docs/guidance-impact.md)
for every section whose body a pull request changes. Whether a section earns its
bytes is decided by skills-evals' ablation fixtures, and a section that adds
nothing is removed by an automatic pull request, not by a person
([ADR 0030](docs/decisions/0030-a-sections-worth-is-measured-by-ablation-and-weighed-against-its-bytes.md)).

**Workflows, their triggers and which are required.** Every workflow that runs
on `pull_request` or `push` filters on its salient paths or says why not;
`workflow_dispatch`, `workflow_call` and `workflow_run` workflows do not run on
a change, so they have no path filter. The required contexts on `main` are
`test` (the `ci.yml` aggregator) and `agent-checks`.

Where the table says "schedule", the cron is in
`.github/scheduler.yml` or a file in
`.github/scheduler.d/`, and the fleet's workflow scheduler starts the workflow
through its `workflow_dispatch` trigger. No workflow here has `on: schedule`,
and `agent-checks` refuses a cron added there.

| Workflow | Runs on | Salient-path handling | Required |
| --- | --- | --- | --- |
| `ci.yml` | `pull_request`, push to `main` | Broad trigger; each `suite` shard and `checks` decide from `scripts/ci-scope.sh` and the job still reports success | `test` (aggregator) |
| `agent-checks.yml` | `pull_request`, push to `main` | None: a required check cannot use `on.paths`, and the runner itself passes when nothing it checks changed | `agent-checks` |
| `privacy-comment-alert.yml` | `issue_comment`, `issues`, `pull_request_review_comment`, `pull_request_review` (created, opened, submitted or edited) | Not applicable: it runs on comment events, not on pull request code | No: it can never report on a PR's head, so a required context would block every merge |
| `health-reusable-parity.yml` | `pull_request` with `paths:` (`scheduled-run-health-reusable.yml`, itself, `scripts/check-health-reusable-parity.js`), daily schedule | `on.paths` | No: with `on.paths` it would be missing, not skipped, on every other PR and block the merge |
| `sync.yml` | push to `main` with `paths:` (the sync inputs and `templates/**`) | `on.paths` | No: post-merge, not a PR check |
| `vendor-discrepancy-alert.yml` | push to `main` with `paths:` (the vendor discrepancy and draft files) | `on.paths` | No: post-merge |
| `vendor-changelog-merge.yml` | `workflow_run` of `CI` and `agent-checks` | Gates on the completed run | No |
| `prompt-audit-fire.yml` | `issues` opened | Not applicable | No |
| `skills-lock-bump.yml` | schedule, `repository_dispatch` | Not applicable | No |
| `actions-minutes.yml`, `article-watch.yml`, `dependabot-config-health.yml`, `dependabot-sweep-fire.yml`, `drift-report.yml`, `fleet-worker-fire.yml`, `health-escalation.yml`, `impact-report.yml`, `scheduled-run-health.yml` | schedule (and manual) | Not applicable | No |
| `dependabot-auto-merge.yml` | weekly schedule (and manual), and the `repository_dispatch` event `dependabot-sweep-fire.yml` sends on a day a Dependabot pull request is open | Not applicable | No |
| `scheduled-run-health-reusable.yml` | `workflow_call` | Not applicable | No |

**Action pins.** This repo's own workflows name third-party actions by exact
release tag, and [`.github/workflows/actions.lock`](.github/workflows/actions.lock)
locks each tag to a commit ([ADR 0024](docs/decisions/0024-actions-pin-through-lockfiles.md)).
`agent-checks` runs `Adam-S-Daniel/verify-actions-lock` on every pull request.
Write the exact tag by hand, regenerate with `gh actions-lock --no-narrow`, and
commit both files. The suite's pin tests read the lockfile. The templates under
`templates/` keep full SHAs, because the sync delivers them to legacy repos.
