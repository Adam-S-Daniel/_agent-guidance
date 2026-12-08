# 0052 — The stub points at the contributor file, which holds the owner fallback

**Status:** Accepted (2026-12-08). Amends
[0040](0040-the-repo-stub-keeps-only-the-pointer-and-the-irreversible-rules.md)
and the degraded pointer of
[0043](0043-the-owner-only-guidance-leaves-the-consumer-repos.md).

## Context

The stub (`agents-md/stub.md`) is loaded once for every repo whose `AGENTS.md`
a session loads, on every model call. A 2026-12-07 check of what the guidance
adds on net found that a cloud call carries the instruction files of about 4
repos on average (2.4 to 8.3), so a stub byte costs about 4 times a `base.md`
byte there, and the stubs added about 1.1 to 1.5 points of the weekly
allowance
([_agent-guidance#684](https://github.com/Adam-S-Daniel/_agent-guidance/issues/684)).

Most of the stub's 1,830 bytes were the fallback for a session whose guidance
did not load: which verdict words mean "loaded", the owner test (GitHub login,
never a repo file, unsure means no), read `base.md` and report "degraded"
unless `skipped`, and what to do when the contributor file is missing. A
session whose guidance loaded, which is nearly every owner session, needs none
of it. The stub also told editors to keep the file under 32 KiB, which the
agent-checks `agents-md-size` check enforces in every fleet repo.

## Decision

1. The stub keeps the `fleet-stub` marker, its heading (the
   `guidance-load-record.sh` hook matches it), the irreversible rules, now
   first, and the first-reply check request of 0035 with the same meaning.
2. Its loaded test is the `fleet-guidance check value:` line alone, in the
   session's user-level instructions, never in a repo file, loaded or read
   (another attached repo's `AGENTS.md` is loaded without being read, so
   "never a file you read" no longer covers it). Without it, the
   session reads `.github/fleet-contributor-rules.md` before non-trivial work;
   if that file is missing, it keeps to the irreversible rules and does not
   fetch or recreate it.
3. The owner fallback moves to the opening of the contributor file, which
   `scripts/build-contributor-rules.js` writes: when the full guidance did not
   load, an agent that works for `Adam-S-Daniel` (its GitHub login or its
   user's own instructions outside any repository; unsure means no) reads
   `base.md` in its place and tells the user it ran degraded; after
   `fleet-guidance: skipped` it still reads `base.md` but neither reports nor
   repairs the skip. The sentence names its own condition
   because a full-mode `AGENTS.md` inlines the file after the stub, where a
   loaded session reads it too.
4. The 32 KiB sentence leaves the stub. `test_agents_md_size_budget` caps the
   stub build at 1,536 bytes, down from 2,048.

The stub build drops from 2,021 to 1,278 bytes. A full-mode build carries both
files, so it shrinks by about 200 bytes too.

## Consequences

- An owner session that never got the guidance and does only trivial work
  reads neither file, so it no longer says it ran degraded. Its first reply
  still begins `fleet-guidance check: none`, the hook's `DEGRADED` verdict
  still names `base.md` when the hook ran, and `guidance-load-record.sh` still
  records the miss.
- An owner session reaches `base.md` one read later, through the contributor
  file. If that file is missing as well, it works from the irreversible rules
  alone.
- A setup that installs the guidance without a check value line (no digest
  tool, version `unknown`) now sends the owner session to read `base.md` again
  and report "degraded". That setup is rare and the read is harmless.
- The trimmed-guidance test that runs from 2026-12-08 to 2026-12-28 sees the
  change in both arms alike: each arm carries the same stub, and the arms
  differ only in the installed block, which this change does not touch.

## Alternatives considered

- **Keep the fallback in the stub, in fewer words.** About 1,480 bytes, less
  than half of this decision's saving, with every per-call byte still paid by the
  sessions that never use it.
- **Move the first-reply request into the installed block.** It would cut
  another 230 bytes, but a session without the block would no longer be asked
  to say `none`, which is how 0035 and 0043 show the owner a degraded session
  in its first reply. It would also change the installed block, the one thing
  the trimmed-guidance test varies, in the middle of that test.
