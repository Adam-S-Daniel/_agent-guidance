"use strict";
// test-stale-claims.js — node:test coverage for scripts/stale-claims.js.
// Every instant is a fixed ISO string, `gh` is a fake that records its
// argument arrays, and nothing reaches the network. Run via
// test/run-tests.sh's test_stale_claims.

const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const { spawnSync } = require("node:child_process");

const mod = require("../scripts/stale-claims.js");

const ROOT = path.join(__dirname, "..");
const NOW = new Date("2026-11-22T05:00:00Z");
const REPO = "example-owner/widgets";
const ISSUE = { repo: REPO, number: 120, title: "Sweep findings", labels: ["agent-working"] };

function claimed(at) {
  return { event: "labeled", label: { name: "agent-working" }, created_at: at };
}

function pr({ repo = REPO, number = 121, state = "closed", merged_at = null, body = "", labels = [] }) {
  return {
    event: "cross-referenced",
    source: {
      issue: {
        number,
        state,
        body,
        labels: labels.map((name) => ({ name })),
        repository: { full_name: repo },
        html_url: `https://github.com/${repo}/pull/${number}`,
        pull_request: { merged_at },
      },
    },
  };
}

test("a merged Refs PR after the claim, with none open, is requeued (the wsl-automation#120 shape)", () => {
  const tl = [claimed("2026-11-17T08:01:04Z"),
    pr({ merged_at: "2026-11-18T20:54:01Z", body: `## TLDR\nx\n\nRefs ${REPO}#120\n` })];
  const v = mod.classify(ISSUE, tl, NOW);
  assert.equal(v.action, "requeue");
  assert.deepEqual(v.prs.map((p) => p.number), [121]);
});

test("a short #n reference counts only for a PR in the issue's own repo", () => {
  assert.deepEqual(mod.references("Refs #120", REPO, REPO, 120), { refs: true, closes: false });
  assert.deepEqual(mod.references("Refs #120", "example-owner/other", REPO, 120), { refs: false, closes: false });
  assert.deepEqual(mod.references(`Refs ${REPO}#120`, "example-owner/other", REPO, 120), { refs: true, closes: false });
  assert.deepEqual(mod.references("Refs #1200", REPO, REPO, 120), { refs: false, closes: false });
  assert.deepEqual(mod.references(`Closes ${REPO}#120`, REPO, REPO, 120), { refs: false, closes: true });
  assert.deepEqual(mod.references("fixes #120", REPO, REPO, 120), { refs: false, closes: true });
});

test("a Refs PR from another repo requeues a cross-repo tracking issue", () => {
  const tl = [claimed("2026-11-21T19:26:00Z"),
    pr({ repo: "example-owner/other", number: 9, merged_at: "2026-11-21T22:00:00Z", body: `Refs ${REPO}#120` })];
  assert.equal(mod.classify(ISSUE, tl, NOW).action, "requeue");
});

test("an open linked PR means the work is in progress", () => {
  const tl = [claimed("2026-11-17T08:01:04Z"),
    pr({ merged_at: "2026-11-18T20:54:01Z", body: `Refs ${REPO}#120` }),
    pr({ number: 130, state: "open", body: `Refs ${REPO}#120` })];
  assert.equal(mod.classify(ISSUE, tl, NOW).action, "in-progress");
});

test("a Refs PR merged before the latest claim does not requeue again", () => {
  const tl = [claimed("2026-11-17T08:01:04Z"),
    pr({ merged_at: "2026-11-18T20:54:01Z", body: `Refs ${REPO}#120` }),
    claimed("2026-11-19T08:00:00Z")];
  assert.equal(mod.classify(ISSUE, tl, NOW).action, "stale");
});

test("on-hold on the issue or a linked PR is report only", () => {
  const tl = [claimed("2026-11-17T08:01:04Z"),
    pr({ merged_at: "2026-11-18T20:54:01Z", body: `Refs ${REPO}#120` })];
  assert.equal(mod.classify({ ...ISSUE, labels: ["agent-working", "on-hold"] }, tl, NOW).action, "hold");
  const held = [claimed("2026-11-17T08:01:04Z"), pr({ state: "open", labels: ["on-hold"] })];
  assert.equal(mod.classify(ISSUE, held, NOW).action, "hold");
});

test("a fixture-request issue with a merged Refs PR and none open is released, not requeued", () => {
  for (const label of ["needs-fixtures", "needs-harder-fixtures"]) {
    const tl = [claimed("2026-11-17T08:01:04Z"),
      pr({ merged_at: "2026-11-18T20:54:01Z", body: `Refs ${REPO}#120` })];
    const v = mod.classify({ ...ISSUE, labels: ["agent-working", label] }, tl, NOW);
    assert.equal(v.action, "release");
    assert.deepEqual(v.prs.map((p) => p.number), [121]);
  }
});

test("--apply on a fixture-request issue removes agent-working, never adds agent-ready", () => {
  const { gh, calls } = fakeGh({ issueLabels: ["agent-working", "needs-fixtures"], searchLabels: ["agent-working", "needs-fixtures"] });
  const out = mod.run({ gh, owners: ["example-owner"], fleet: new Set(["widgets"]), now: NOW, apply: true });
  assert.deepEqual([out.issues[0].action, out.issues[0].applied], ["release", true]);
  const w = writes(calls);
  assert.equal(w.length, 2);
  assert.deepEqual(w[0], ["api", "-X", "DELETE", `repos/${REPO}/issues/120/labels/agent-working`]);
  assert.ok(!w.some((a) => a.includes("labels[]=agent-ready")));
  const body = w[1][w[1].length - 1];
  assert.ok(body.startsWith(`body=${mod.RELEASE_MARKER}`));
  assert.ok(body.includes(`https://github.com/${REPO}/pull/121`));
});

test("a fixture-request issue with an open linked PR stays in progress", () => {
  for (const label of ["needs-fixtures", "needs-harder-fixtures"]) {
    const tl = [claimed("2026-11-17T08:01:04Z"),
      pr({ merged_at: "2026-11-18T20:54:01Z", body: `Refs ${REPO}#120` }),
      pr({ number: 130, state: "open", body: `Refs ${REPO}#120` })];
    assert.equal(mod.classify({ ...ISSUE, labels: ["agent-working", label] }, tl, NOW).action, "in-progress");
  }
});

test("a merged Closes PR on a still-open issue is reported, not requeued", () => {
  const tl = [claimed("2026-11-17T08:01:04Z"),
    pr({ merged_at: "2026-11-18T20:54:01Z", body: `Closes ${REPO}#120` })];
  assert.equal(mod.classify(ISSUE, tl, NOW).action, "closes-open");
});

test("no PR: stale after 24 hours, fresh before", () => {
  assert.equal(mod.classify(ISSUE, [claimed("2026-11-21T04:59:59Z")], NOW).action, "stale");
  assert.equal(mod.classify(ISSUE, [claimed("2026-11-21T05:00:01Z")], NOW).action, "fresh");
});

test("a closed, unmerged PR does not requeue", () => {
  const tl = [claimed("2026-11-17T08:01:04Z"), pr({ body: `Refs ${REPO}#120` })];
  assert.equal(mod.classify(ISSUE, tl, NOW).action, "stale");
});

function fakeGh({ issueLabels = ["agent-working"], searchLabels = ["agent-working"], state = "open" } = {}) {
  const calls = [];
  const timeline = [claimed("2026-11-17T08:01:04Z"),
    pr({ merged_at: "2026-11-18T20:54:01Z", body: `Refs ${REPO}#120` })];
  const gh = (args) => {
    calls.push(args);
    const target = args.find((a) => a.startsWith("repos/") || a === "search/issues");
    if (target === "search/issues") {
      return JSON.stringify([{ items: [
        { repository_url: `https://api.github.com/repos/${REPO}`, number: 120, title: "t", labels: searchLabels.map((name) => ({ name })) },
        { repository_url: "https://api.github.com/repos/example-owner/not-fleet", number: 1, title: "t", labels: [{ name: "agent-working" }] },
      ] }]);
    }
    if (target.includes("/timeline")) return JSON.stringify([timeline]);
    if (args.includes("-X")) return "{}";
    return JSON.stringify({ state, labels: issueLabels.map((name) => ({ name })) });
  };
  return { gh, calls };
}

const writes = (calls) => calls.filter((a) => a.includes("-X") && a[a.indexOf("-X") + 1] !== "GET");

test("a dry run writes nothing and keeps to fleet repos", () => {
  const { gh, calls } = fakeGh();
  const out = mod.run({ gh, owners: ["example-owner"], fleet: new Set(["widgets"]), now: NOW, apply: false });
  assert.deepEqual(out.issues.map((i) => [i.number, i.action, i.applied]), [[120, "requeue", false]]);
  assert.equal(writes(calls).length, 0);
  const search = calls[0];
  assert.ok(search.includes("q=label:agent-working state:open is:issue user:example-owner"));
});

test("--apply swaps the labels and comments with the marker, in that order", () => {
  const { gh, calls } = fakeGh();
  const out = mod.run({ gh, owners: ["example-owner"], fleet: new Set(["widgets"]), now: NOW, apply: true });
  assert.equal(out.issues[0].applied, true);
  const w = writes(calls);
  assert.equal(w.length, 3);
  assert.deepEqual(w[0], ["api", "-X", "DELETE", `repos/${REPO}/issues/120/labels/agent-working`]);
  assert.deepEqual(w[1], ["api", "-X", "POST", `repos/${REPO}/issues/120/labels`, "-f", "labels[]=agent-ready"]);
  const body = w[2][w[2].length - 1];
  assert.ok(body.startsWith(`body=${mod.MARKER}`));
  assert.ok(body.includes(`https://github.com/${REPO}/pull/121`));
  assert.ok(body.trimEnd().endsWith("on behalf of @Adam-S-Daniel</sub>"));
});

test("--apply re-reads the labels and refuses on on-hold or a claim already gone", () => {
  for (const issueLabels of [["agent-working", "on-hold"], ["agent-ready"]]) {
    const { gh, calls } = fakeGh({ issueLabels });
    const out = mod.run({ gh, owners: ["example-owner"], fleet: new Set(["widgets"]), now: NOW, apply: true });
    assert.equal(out.issues[0].applied, false);
    assert.equal(writes(calls).length, 0);
  }
});

test("owners come from SYNC_OWNERS or --owners, never a default", () => {
  assert.throws(() => mod.parseArgs([], {}), /no owners/);
  assert.deepEqual(mod.parseArgs([], { SYNC_OWNERS: "a b" }).owners, ["a", "b"]);
  assert.deepEqual(mod.parseArgs(["--owners", "c"], { SYNC_OWNERS: "a b" }).owners, ["c"]);
  assert.throws(() => mod.parseArgs(["--now", "nope"], { SYNC_OWNERS: "a" }), /not a date/);
});

test("a missing dependency says to run npm ci, and any other failure names only its type", () => {
  const missing = Object.assign(new Error("Cannot find module 'yaml'"), { code: "MODULE_NOT_FOUND" });
  assert.match(mod.failureLine(missing), /^stale-claims: failed \(a dependency is not installed: run `npm ci`/);
  assert.equal(mod.failureLine(Object.assign(new Error("secret body"), { status: 1 })), "stale-claims: failed (Error, exit 1)");
});

test("a checkout without node_modules exits 1 naming npm ci (every fresh cloud session, until 2026-12-11)", () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "stale-claims-bare-"));
  try {
    fs.mkdirSync(path.join(dir, "scripts"));
    fs.copyFileSync(path.join(ROOT, "scripts", "stale-claims.js"), path.join(dir, "scripts", "stale-claims.js"));
    const env = { PATH: process.env.PATH, SYNC_OWNERS: "example-owner", NODE_PATH: "" };
    const out = spawnSync(process.execPath, [path.join(dir, "scripts", "stale-claims.js")], { env, encoding: "utf8" });
    assert.equal(out.status, 1);
    assert.match(out.stderr, /run `npm ci` in this repo's checkout/);
    assert.equal(out.stdout, "");
  } finally {
    fs.rmSync(dir, { recursive: true, force: true });
  }
});

test("the fleet worker and the issue worker docs name the script", () => {
  for (const doc of ["docs/routines/fleet-worker.md", "docs/reference/agent-issue-worker.md"]) {
    const text = fs.readFileSync(path.join(ROOT, doc), "utf8");
    assert.ok(text.includes("scripts/stale-claims.js"), `${doc} must name scripts/stale-claims.js`);
  }
});

test("an unreadable repo does not stop the run: its issue is an unreadable row and the rest are handled", () => {
  const { gh: base, calls } = fakeGh();
  const gh = (args) => {
    const target = args.find((a) => a.startsWith("repos/") || a === "search/issues");
    if (target === "search/issues") {
      return JSON.stringify([{ items: [
        { repository_url: "https://api.github.com/repos/example-owner/locked", number: 5, title: "t", labels: [{ name: "agent-working" }] },
        { repository_url: `https://api.github.com/repos/${REPO}`, number: 120, title: "t", labels: [{ name: "agent-working" }] },
      ] }]);
    }
    if (target.startsWith("repos/example-owner/locked/")) {
      const e = new Error("gh: HTTP 403 with a body that must not be echoed");
      e.status = 1;
      throw e;
    }
    return base(args);
  };
  const out = mod.run({ gh, owners: ["example-owner"], fleet: new Set(["widgets", "locked"]), now: NOW, apply: true });
  const rows = Object.fromEntries(out.issues.map((i) => [`${i.repo}#${i.number}`, i]));
  assert.equal(rows["example-owner/locked#5"].action, "unreadable");
  assert.equal(rows["example-owner/locked#5"].applied, false);
  assert.ok(!rows["example-owner/locked#5"].reason.includes("403"), "never echo the error message");
  assert.deepEqual([rows[`${REPO}#120`].action, rows[`${REPO}#120`].applied], ["requeue", true]);
  assert.equal(writes(calls).length, 3);
});

test("a failed write marks the row and the run goes on", () => {
  const { gh: base } = fakeGh();
  const gh = (args) => {
    if (args.includes("DELETE")) { const e = new Error("boom"); e.status = 1; throw e; }
    return base(args);
  };
  const out = mod.run({ gh, owners: ["example-owner"], fleet: new Set(["widgets"]), now: NOW, apply: true });
  assert.equal(out.issues[0].applied, false);
  assert.equal(out.issues[0].error, "write failed (Error, exit 1)");
});
