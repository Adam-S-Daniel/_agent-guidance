// Every job in this repo's own workflows carries `timeout-minutes`, so a hung
// step cannot hold a runner for GitHub's 6-hour default. A job that calls a
// reusable workflow is exempt (GitHub rejects the key there; the callee sets
// it). The exemptions below each say why, and an exemption for a job that
// has since gained a limit fails, so the list cannot go stale.
"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const YAML = require("yaml");

const WF_DIR = path.join(__dirname, "..", ".github", "workflows");

const EXEMPT = new Map([
  // A kill in the middle of the fleet fan-out needs an owner ruling first
  // (issue 754, row 11), and any change to sync.yml starts a fleet sync.
  ["sync.yml:sync", "needs a ruling on a mid-fan-out kill"],
  // Delivered from templates/; the limit goes in at the template (issue 757, H8).
  ["agent-checks.yml:agent-checks", "delivered from templates/agent-checks"],
  ["privacy-comment-alert.yml:scan", "delivered from templates/privacy-comment-alert"],
  // Bounded by pull request 755.
  ["ci.yml:suite", "pull request 755"],
  ["ci.yml:checks", "pull request 755"],
  ["ci.yml:test", "pull request 755"],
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
    .filter(({ key, job }) => typeof job.uses !== "string" && job["timeout-minutes"] === undefined && !EXEMPT.has(key))
    .map(({ key }) => key);
  assert.deepEqual(missing, []);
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
