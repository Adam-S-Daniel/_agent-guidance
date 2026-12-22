# The monthly Actions minutes cap

## The rule

The owner's standing limit, 2026-12-14: stay reliably and for the long term
below a monthly total of runner minutes across all fleet repos. The owner's
words, and the number, live only in
[`scripts/actions-minutes-cap.yml`](../scripts/actions-minutes-cap.yml), with
the warn line; change it there and nowhere else (a test fails if another file
restates it).

## Interpretation

The cap counts **billed** GitHub Actions minutes:

- Jobs in **private** fleet repos on **GitHub-hosted** runners.
- Each job's duration rounded **up** to the whole minute, times the OS
  multiplier (Linux 1, Windows 2, macOS 10, from the same file).
- Summed across both owners (`Adam-S-Daniel`, `jodidaniel`) for the calendar
  month in UTC.
- Public-repo minutes are free and never count against the cap. Public repos
  are reported as run counts only (a total and a top-10 list), one API call
  each: reading every job of a public repo with thousands of runs a day would
  spend the token's rate limit, so private repos are read first and public
  jobs not at all.
- Private runs are listed one UTC day at a time, because the runs list stops
  at 1,000 per query; a private repo that passes that in one day makes the
  result INCOMPLETE.
- A job whose labels include `self-hosted` counts 0.
- Larger runners bill at other rates and are not modeled; the check counts
  them by their OS label.

## How it is measured

[`.github/workflows/actions-minutes.yml`](../.github/workflows/actions-minutes.yml)
runs daily and on demand and calls
[`scripts/actions-minutes.js`](../scripts/actions-minutes.js). It mints one
App installation token per owner, as `drift-report.yml` does, lists each
owner's repositories (forks and archived repos skipped), lists the workflow
runs created since the first of the month (UTC), lists each run's jobs with
`filter=all` so re-run attempts count, and adds up the minutes.

The projection is month to date divided by the elapsed share of the month,
never by less than `min_projection_days` (so the first hours of a month do not
project nonsense). Run it by hand with
`node scripts/actions-minutes.js --repos owner/name,...` (a session that can
read only some repos), `--json` for machines, and `--now` for a fixed instant.

| Exit | Meaning |
| --- | --- |
| 0 | Under the warn line |
| 1 | `OVER CAP`: billed minutes so far, or the projection, above the cap |
| 2 | `INCOMPLETE`: a private repo could not be read; the total is a floor, not "under cap" |
| 3 | `NEAR CAP`: projection above `warn_at` times the cap |
| 4 | `OVER CAP` and incomplete: over even without a private repo that could not be read |

The output is public, so it gives private repos as totals only (count read,
billed minutes, projection, cap, percent) and names an **owner** and an HTTP
status for a read failure, never a repo.

## When it trips

On any exit from 1 to 4 the workflow opens or updates one issue titled "Fleet
Actions minutes near or over the monthly cap" (label `half-built-or-broken`),
and closes it when a later run is back under the warn line. On exit 1 or 4 it also
emails the owner, once per month, through the self-alert App
([health-escalation.md](health-escalation.md) has its setup); a marker in the
issue's body records the month. [`scripts/actions-minutes-report.js`](../scripts/actions-minutes-report.js)
does both.

Exit 1 leaves the run **green**. The issue and the email are the alert, and a
red run made the health audit open a second issue for the same month and email
that one a week later ([#800](https://github.com/Adam-S-Daniel/_agent-guidance/issues/800)).
A red run means the check is broken: exit 2 or 4, a script error, or an issue or
email that could not be written or sent.

The fix for an over-cap month is to cut minutes (fewer or shorter jobs, narrower
triggers, caching, fewer matrix legs), not to raise the cap: only the owner
changes it.

## The App needs Actions read on private repos

Listing runs and jobs on a private repo needs the `actions: read` permission on
the App installation (the `APP_CLIENT_ID` and `APP_PRIVATE_KEY` App that
`drift-report.yml` uses). If the App lacks it the workflow exits 2 and names
the owner with the HTTP status (typically 403). Granting `actions: read` on
each owner's installation is the owner's step. Until then the check reports
"incomplete" every day, which is deliberate: it never reads as under the cap.
An owner whose token could not be minted counts the same way.
