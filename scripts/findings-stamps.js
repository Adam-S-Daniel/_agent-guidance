#!/usr/bin/env node
"use strict";
/*
 * findings-stamps.js — says which pull requests already carry a FINDINGS
 * stamp for their current head, so the fleet worker's review steps (2a, 2d)
 * drop them before spending one of the run's review slots.
 *
 * Why it exists: steps 2a and 2d say a comment whose first line is
 * `Independent review: FINDINGS at <full head sha>` ends the review for that
 * head. That rule lived only in the prompt, and on 2026-12-08 the loop worker
 * reviewed skills-evals PRs 1224, 1225 and 1226 a second time at unchanged
 * heads, using 3 of its 5 shared review slots (_agent-guidance#696).
 *
 * A PR is `stamped` when one of its issue comments, from any author, has a
 * first line that is exactly the FINDINGS stamp naming the PR's current head
 * sha in full. Only a FINDINGS stamp is read here: it can only stop a merge,
 * so a stranger's comment cannot do harm. A CLEAN comment is never looked at.
 * A stamp for an older head does not count: a new push is a new review.
 *
 * Usage:
 *   node scripts/findings-stamps.js <owner>/<repo>#<n> ...
 * Prints {"items":[{"item","head","stamped"}]} on stdout. Exit 0 on success,
 * 1 on a usage or API error (stderr carries a status and an error type, never
 * a response body). Callers fail closed on 1: review nothing this run.
 *
 * GitHub access is REST only, through `gh api` with an argument array (the
 * cloud refuses GraphQL). Tests inject a fake runner: test/test-findings-stamps.js.
 */

const { execFileSync } = require("node:child_process");

const PAGE = 100;
const SHA = /^[0-9a-f]{40}$/;

function defaultGh(args) {
  return execFileSync("gh", args, { encoding: "utf8", stdio: ["ignore", "pipe", "pipe"], maxBuffer: 64 * 1024 * 1024 });
}

function ghJson(gh, args) {
  const out = gh(args);
  return out.trim() ? JSON.parse(out) : null;
}

function parseItem(s) {
  const m = /^([^/\s#]+)\/([^/\s#]+)#([0-9]+)$/.exec(s);
  if (!m) throw new Error(`bad item ${s} (want <owner>/<repo>#<n>)`);
  return { repo: `${m[1]}/${m[2]}`, number: Number(m[3]) };
}

function commentsOf(gh, repo, number) {
  const all = [];
  for (let page = 1; ; page++) {
    const rows = ghJson(gh, ["api", `repos/${repo}/issues/${number}/comments?per_page=${PAGE}&page=${page}`]) || [];
    all.push(...rows);
    if (rows.length < PAGE) return all;
  }
}

// Pure decision. head: the PR's current head sha; comments: its issue comments.
function isStamped(head, comments) {
  const want = String(head || "").toLowerCase();
  if (!SHA.test(want)) return false;
  const line = `independent review: findings at ${want}`;
  return comments.some((c) => {
    const first = String((c && c.body) || "").replace(/^﻿/, "").split(/\r?\n/, 1)[0];
    return first.toLowerCase() === line;
  });
}

function run({ gh = defaultGh, items }) {
  return {
    items: items.map((s) => {
      const item = parseItem(s);
      const pr = ghJson(gh, ["api", `repos/${item.repo}/pulls/${item.number}`]);
      const head = pr && pr.head && pr.head.sha;
      if (!SHA.test(String(head || "").toLowerCase())) throw new Error(`no head sha for ${s}`);
      return { item: `${item.repo}#${item.number}`, head, stamped: isStamped(head, commentsOf(gh, item.repo, item.number)) };
    }),
  };
}

function parseArgs(argv) {
  const items = [];
  for (const a of argv) {
    if (a.startsWith("--")) throw new Error(`unknown argument ${a}`);
    parseItem(a);
    items.push(a);
  }
  if (!items.length) throw new Error("no items: pass <owner>/<repo>#<n> ...");
  return { items };
}

function main() {
  let opts;
  try {
    opts = parseArgs(process.argv.slice(2));
  } catch (e) {
    console.error(`findings-stamps: ${e.message}`);
    return 1;
  }
  try {
    process.stdout.write(JSON.stringify(run(opts), null, 2) + "\n");
    return 0;
  } catch (e) {
    // Never echo an HTTP body: report the exit status and the error type only.
    console.error(`findings-stamps: failed (${e.name}${e.status != null ? `, exit ${e.status}` : ""})`);
    return 1;
  }
}

module.exports = { isStamped, run, parseArgs, parseItem, commentsOf };

if (require.main === module) process.exitCode = main();
