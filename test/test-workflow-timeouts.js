// Every job in this repo's own workflows carries `timeout-minutes`, so a hung
// step cannot hold a runner for GitHub's 6-hour default. Two kinds of job are
// left out. A job that calls a reusable workflow: GitHub rejects the key there,
// and the callee sets it. And a job that reports a REQUIRED check, which must
// carry no limit at all (owner decision on #754, 2026-12-14): a time limit
// ends a job `cancelled`, and a cancelled required context blocks every merge
// until someone re-runs it. Any other exemption says why, and a stale one fails.
"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const YAML = require("yaml");

const WF_DIR = path.join(__dirname, "..", ".github", "workflows");

// Jobs that report a required context on `main` (AGENTS.md: `test` and
// `agent-checks`). These must NOT have `timeout-minutes`.
const REQUIRED = new Map([
  ["ci.yml:test", "the required `test` aggregator"],
  ["agent-checks.yml:agent-checks", "the required `agent-checks` check"],
]);

const EXEMPT = new Map([
  // A kill in the middle of the fleet fan-out needs confirming safe first
  // (issue 754, row 11), and any change to sync.yml starts a fleet sync.
  ["sync.yml:sync", "needs a ruling on a mid-fan-out kill"],
]);

function jobs() {
  const out = [];
  for (const f of fs.readdirSync(WF_DIR).filter((n) => /\.ya?ml$/.test(n)).sort()) {
    const doc = YAML.parse(fs.readFileSync(path.join(WF_DIR, f), "utf8"));
    for (const [id, job] of Object.entries((doc && doc.jobs) || {})) {
      out.push({ key: `${f}:${id}`, job });
    }
  }
  return out;
}

test("the workflow directory parses and has jobs", () => {
  assert.ok(jobs().length > 10);
});

test("every job that runs steps has timeout-minutes, or a recorded exemption", () => {
  const missing = jobs()
    .filter(({ key, job }) => typeof job.uses !== "string" && job["timeout-minutes"] === undefined
      && !EXEMPT.has(key) && !REQUIRED.has(key))
    .map(({ key }) => key);
  assert.deepEqual(missing, []);
});

test("no job that reports a required check has timeout-minutes", () => {
  const byKey = new Map(jobs().map(({ key, job }) => [key, job]));
  for (const key of REQUIRED.keys()) assert.ok(byKey.has(key), `${key} no longer exists`);
  const limited = [...REQUIRED.keys()].filter((k) => byKey.get(k)["timeout-minutes"] !== undefined);
  assert.deepEqual(limited, []);
});

test("no exemption names a job that already has a limit or no longer exists", () => {
  const byKey = new Map(jobs().map(({ key, job }) => [key, job]));
  const stale = [...EXEMPT.keys()].filter((k) => !byKey.has(k) || byKey.get(k)["timeout-minutes"] !== undefined);
  assert.deepEqual(stale, []);
});

test("a limit is a positive number of minutes", () => {
  for (const { key, job } of jobs()) {
    const t = job["timeout-minutes"];
    if (t === undefined) continue;
    assert.ok(Number.isInteger(t) && t > 0, `${key}: timeout-minutes ${t}`);
  }
});
