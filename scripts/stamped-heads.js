#!/usr/bin/env node
"use strict";
/*
 * stamped-heads.js — tells the fleet worker which candidate PRs already carry
 * an `Independent review: FINDINGS at <sha>` stamp for their CURRENT head, so
 * it does not review them again.
 *
 * Why it exists: docs/routines/fleet-worker.md (steps 2a, 2d, 2e) says a
 * FINDINGS stamp for a PR's current head ends the review for that head, but
 * that was prompt-only, and the worker re-reviewed stamped heads
 * (issue #696). A script reads the head and the comments the same way every
 * run, so the rule no longer depends on the model remembering it.
 *
 * What counts as a stamp: a comment whose FIRST line is exactly
 * `Independent review: FINDINGS at <40 hex>` and whose sha token equals the
 * PR's current head sha (compared whole, never as a prefix or a substring).
 * A stamp for an older head is stale and does not count. Only FINDINGS is
 * read: a CLEAN stamp is untrusted by design (fleet-worker.md step 2d item 7)
 * and decides nothing here. The comment's AUTHOR is deliberately not checked:
 * every agent session posts as Adam-S-Daniel and anyone can comment on a
 * public repo, so no identity could tell a real stamp from a forged one, and
 * a FINDINGS stamp can only stop a merge, never allow one.
 *
 * Usage:
 *   node scripts/stamped-heads.js <owner>/<repo>#<n> [<owner>/<repo>#<n> ...]
 * Prints {"prs":[{repo,number,head,stamped,stamp_url}]} on stdout; the worker
 * drops every row with `stamped: true` (unless step 2f pushed to that head in
 * this run, which makes the new head unstamped anyway: re-run this script).
 * A PR that could not be read gets {"unreadable": true, "stamped": false}:
 * it is NOT dropped, so the worker decides, and the exit status is 2 (stderr
 * names it, never a response body). Exit 0 all read; 1 usage error or a
 * failure of the run itself.
 *
 * GitHub access is REST only through `gh api` with an argument array, paged
 * by hand (per_page=100&page=N, no --paginate). Tests inject a fake runner:
 * test/test-stamped-heads.js.
 */

const { execFileSync } = require("node:child_process");

const STAMP = /^Independent review: FINDINGS at ([0-9a-f]{40})$/;
const PER_PAGE = 100;
const MAX_PAGES = 50;

function defaultGh(args) {
  return execFileSync("gh", args, { encoding: "utf8", stdio: ["ignore", "pipe", "pipe"], maxBuffer: 64 * 1024 * 1024 });
}

function ghJson(gh, args) {
  const out = gh(args);
  return out.trim() ? JSON.parse(out) : null;
}

// The stamped sha of one comment body, or null. First line only, exact.
function stampSha(body) {
  const first = String(body || "").split("\n", 1)[0].replace(/\r$/, "").trim();
  const m = STAMP.exec(first);
  return m ? m[1] : null;
}

function commentsOf(gh, repo, number) {
  const all = [];
  for (let page = 1; page <= MAX_PAGES; page++) {
    const rows = ghJson(gh, ["api", `repos/${repo}/issues/${number}/comments?per_page=${PER_PAGE}&page=${page}`]) || [];
    all.push(...rows);
    if (rows.length < PER_PAGE) return all;
  }
  throw new Error("more comment pages than MAX_PAGES");
}

function stampFor(head, comments) {
  for (const c of comments) {
    const sha = stampSha(c.body);
    if (sha !== null && sha === head.toLowerCase()) return c;
  }
  return null;
}

function errorBrief(e) {
  return `${e.name}${e.status != null ? `, exit ${e.status}` : ""}`;
}

function run({ gh = defaultGh, candidates }) {
  const prs = [];
  for (const { repo, number } of candidates) {
    try {
      const pr = ghJson(gh, ["api", `repos/${repo}/pulls/${number}`]);
      const head = pr && pr.head && pr.head.sha;
      if (!/^[0-9a-f]{40}$/i.test(String(head))) throw new Error("no head sha");
      const hit = stampFor(head, commentsOf(gh, repo, number));
      prs.push({ repo, number, head, stamped: Boolean(hit), stamp_url: hit ? hit.html_url || null : null });
    } catch (e) {
      prs.push({ repo, number, head: null, stamped: false, unreadable: true, error: errorBrief(e) });
    }
  }
  return { prs };
}

function parseArgs(argv) {
  if (!argv.length) throw new Error("no candidates: pass <owner>/<repo>#<n> ...");
  return argv.map((a) => {
    const m = /^([A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+)#([0-9]+)$/.exec(a);
    if (!m) throw new Error(`bad candidate ${a} (want <owner>/<repo>#<n>)`);
    return { repo: m[1], number: Number(m[2]) };
  });
}

function main() {
  let candidates;
  try {
    candidates = parseArgs(process.argv.slice(2));
  } catch (e) {
    console.error(`stamped-heads: ${e.message}`);
    return 1;
  }
  try {
    const out = run({ candidates });
    process.stdout.write(JSON.stringify(out, null, 2) + "\n");
    const bad = out.prs.filter((p) => p.unreadable);
    if (bad.length) {
      console.error(`stamped-heads: ${bad.length} PR(s) not read (attach the repo and rerun): ${bad.map((p) => `${p.repo}#${p.number} (${p.error})`).join(" ")}`);
      return 2;
    }
    return 0;
  } catch (e) {
    console.error(`stamped-heads: failed (${errorBrief(e)})`);
    return 1;
  }
}

module.exports = { stampSha, stampFor, commentsOf, run, parseArgs, errorBrief };

if (require.main === module) process.exitCode = main();
