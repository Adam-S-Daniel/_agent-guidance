# 0058 — A private repo's Dependabot looks for action updates weekly

**Status:** Accepted (2026-12-19). Amends
[0047](0047-the-sync-owns-an-actions-only-repos-dependabot-config.md), which
delivered one file to every repo.

## Context

The managed `.github/dependabot.yml` sets the `github-actions` entry to
`interval: daily`. Each look is a Dependabot update job, and it runs on
Actions. A public repo's minutes are free. A private repo's job bills a whole
minute against the monthly cap
([`docs/actions-minutes-cap.md`](../actions-minutes-cap.md)).

Measured for December 2026: those jobs ran about four times a day across the
private repos, about 124 billed minutes a month. Five private repos set a
daily interval for `github-actions`; four of them hold the managed file.

Most of those looks can find nothing. A third-party action's release waits
out the 7-day `cooldown` before Dependabot may propose it, so asking every
day only picks which day of the second week the pull request opens.

The interval does not govern security updates. GitHub's
[options reference](https://docs.github.com/en/code-security/reference/supply-chain-security/dependabot-options-reference)
labels `schedule` "Version updates only", and says `cooldown` too applies to
version updates and not to security updates. Its page
[about Dependabot security updates](https://docs.github.com/en/code-security/dependabot/dependabot-security-updates/about-dependabot-security-updates)
says a fix is attempted when a Dependabot alert is raised for a vulnerable
dependency, and no schedule in `dependabot.yml` controls that.

Nothing here could tell a private repo from a public one. The template is
static YAML, and the sync's owner listing asked GitHub only for each repo's
name.

## Decision

- **Two files.** `templates/dependabot/dependabot.private.yml` is
  `dependabot.yml` with the `github-actions` interval `weekly`. GitHub runs a
  weekly interval on Monday unless a day is set, and none is set.
- **The sync picks by visibility.** Its owner listing asks for `isPrivate`
  in the call it already makes, and the Dependabot config lane compares and
  writes the private copy for a repo the listing marked private. A repo it
  did not mark gets the daily file, so an unreadable flag changes nothing.
- **Everything else in ADR 0047 stands**: which repos are written, the
  managed header, the groups, the cooldown, and the `ignore` on the synced
  npm manifest.
- **The log does not say which repos are private.** The sync's log is a
  public repo's CI log.

### What weekly delays, in a private repo only

| | Daily | Weekly |
| --- | --- | --- |
| A third-party action's bump is proposed (7-day cooldown) | 7 to 8 days after release | 7 to 14 days after release |
| One of the owner's own actions is proposed (no cooldown) | within a day | within a week |
| The config-health sweep calls Dependabot silent (interval plus 3 days) | after 4 days | after 10 days |

Not delayed: a security update, and the merge of any Dependabot pull request
once it is open ([0057](0057-the-dependabot-sweep-runs-where-a-pull-request-is-open.md)).

### Rejected

- **Weekly for every repo.** One file, but a public repo's looks are free and
  there is no reason to slow them.
- **Rewrite the interval at sync time** with a text substitution. No second
  file, but nobody reviews the file a private repo receives.
- **A list of private repos in `repos.yml`.** That file is public.
- **A per-repo switch in `.agents-sync.yml`.** Each private repo would need a
  hand edit, and a new one would start daily.

## Consequences

- About 85 billed minutes a month saved: four private repos, one look a week
  in place of seven.
- A private repo that hand-maintains its file is not reached. One sets a
  daily interval; its owner changing that line saves about 21 more.
- The owner's own action releases reach a private repo up to six days later.
- There are two templates to keep in step. A test fails unless they are equal
  apart from that one value and the comment beside it.
- A repo whose visibility changes is rewritten with the other file at the
  next sync.
