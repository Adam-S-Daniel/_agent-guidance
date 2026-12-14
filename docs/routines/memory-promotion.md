# Routine: memory promotion

The memory role's entry file. The `Memory promotion` scheduled task runs once
a day and does the one job [memory curation](memory-curation.md) leaves
behind: it turns the `Memory promotion <date>: ...` issues that routine files
into reviewed, merged lessons in their repos. The spec for the steps it runs
is [`fleet-worker.md`](fleet-worker.md), "Three tasks". Why it exists and why
it is not paused by the pace hold:
[ADR 0055](../decisions/0055-memory-promotion-gets-its-own-daily-task-and-curation-runs-daily.md).

This file is short on purpose: a day with nothing waiting reads only this
section and ends.

## Start check

Do this before reading anything else. It is one command, from this repo's
checkout on `origin/main`, after `npm ci`:

`SYNC_OWNERS="Adam-S-Daniel jodidaniel" node scripts/worker-preflight.js --role memory`

It applies the rules below and prints what is waiting, or the one
nothing-waiting line below. Exit 2 means the repos it names after
`NOT REACHED` were not read: attach them with `add_repo` and rerun it once.
Only if it exits 1 or is missing, do the check by hand, and say so.

By hand: resolve the repos exactly as `fleet-worker.md`, "Constraints", says:
the names under `cron_coverage.fleet` in `repos.yml` on `origin/main`, under
both owners, each through REST `GET /repos/<owner>/<name>`, deduped on
`full_name`.

Work is waiting when any of those repos has:

- an open issue whose title starts `Memory promotion ` followed by a date and
  `: `, that is not the `<n> agent-checks` issue (the Loop worker's
  lesson-check pass takes that one), and that carries `agent-ready`, or
  `agent-working` (the issue pass decides later whether the claim is stale;
  the start check does not), or `agent-blocked` without `needs-owner` (the
  owner has not been told yet); or
- an open PR on an `agent/issue-<n>-<slug>` branch whose issue is such a
  memory-promotion issue.

An issue or PR labeled `on-hold` is not waiting.

When nothing is waiting, the run's whole output is one line:

`Memory promotion: nothing waiting (<n> of <m> repos read)`

`<m>` is the count of names under `cron_coverage.fleet`, never the count of
the session's attached repos: a fleet repo the task does not attach is unread,
not absent. If a repo could not be read, append `; NOT REACHED: <repos>`. An unread repo
is never clean. The run then ends: it reads no other file and makes no write.

## When work is waiting

Read, in [`fleet-worker.md`](fleet-worker.md), only:

- the opening above the first `##` heading, which states the run order and
  the same-run rule below;
- "Three tasks";
- "Constraints";
- the opening of "The PR pass" (how it lists PRs), then the PR pass steps its table gives the memory role: "2. Review and merge a
  narrow instruction fix" (with 2b and 2c), "2d. Review and merge an agent-made
  change or a hook pin bump", "2f. Fix what a review found" and "3. Tell the
  owner which PRs need him";
- "The issue pass" and "Tell the owner which issues are blocked";
- "Summary".

Also read [`agent-issue-worker.md`](../reference/agent-issue-worker.md). Run
only the memory role's steps, for memory-promotion issues and their PRs.

Order and the same-run rule are the ones `fleet-worker.md` states in its
opening: the issue pass runs first, and the PR pass skips the PRs this run's
issue pass opened, because the next run reviews them. The PR pass reviews and
merges, or hands to the owner, the memory-promotion fix PRs that an earlier
run opened.

The expected rhythm: an issue a curation run files gets its PR on the next
Memory promotion run, and its review and merge come on the run after that. A
PR that changes the fleet guidance merges only inside the weekly window
(`fleet-worker.md`, step 2b), which the Monday run falls in.

The summary has the `Repos:` line and the `Issues:` line, and no `Lessons:`
line.

## Cost and measurement

Its runs show under the routine name `Memory promotion`. The estimate at the
decision was 0.4 to 1.2% of the account's weekly allowance a week. The first
measured report is due 2026-12-18.
