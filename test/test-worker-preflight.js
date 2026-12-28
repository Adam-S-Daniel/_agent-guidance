"use strict";
// test-worker-preflight.js — node:test coverage for scripts/worker-preflight.js.
// `gh` is a fake over an in-memory fleet, every instant is a fixed ISO string,
// and nothing reaches the network. Run via test/run-tests.sh's
// test_worker_preflight.

const test = require("node:test");
const assert = require("node:assert/strict");

const mod = require("../scripts/worker-preflight.js");

const NOW = "2026-12-14T05:00:00Z";
const BODY_MARKER = "SECRET-BODY-MARKER-9f3a";

// world: { "<owner>/<name>": { issues: [...], pulls: [...] , fail: {resolve?, issues?: status} } }
function issue(number, title, labels, created = "2026-12-01T00:00:00Z", extra = {}) {
  return { number, title, labels: labels.map((name) => ({ name })), created_at: created, body: BODY_MARKER, ...extra };
}
function pull(number, ref, labels = [], created = "2026-12-02T00:00:00Z") {
  return { number, title: `PR ${number}`, labels: labels.map((name) => ({ name })), head: { ref }, created_at: created, pull_request: {} };
}
function httpError(status) {
  const e = new Error(`HTTP ${status}: ${BODY_MARKER}`);
  e.httpStatus = status;
  return e;
}

function fakeGh(world) {
  const calls = [];
  const gh = (args) => {
    calls.push(args);
    assert.equal(args[0], "api");
    assert.ok(!args.includes("--paginate"), "never --paginate");
    const url = new URL(`https://example.com/${args[1]}`);
    const m = /^\/repos\/([^/]+)\/([^/]+)(?:\/(issues|pulls))?$/.exec(url.pathname);
    assert.ok(m, `unexpected path ${args[1]}`);
    const [, owner, name, kind] = m;
    const entry = world[`${owner}/${name}`.toLowerCase()];
    if (!entry) throw httpError(404);
    if (!kind) {
      if (entry.fail && entry.fail.resolve) throw httpError(entry.fail.resolve);
      return JSON.stringify({ full_name: entry.full_name || `${owner}/${name}` });
    }
    if (entry.fail && entry.fail[kind]) throw httpError(entry.fail[kind]);
    const rows = kind === "issues" ? [...(entry.issues || []), ...(entry.pulls || [])] : entry.pulls || [];
    const page = Number(url.searchParams.get("page"));
    assert.equal(url.searchParams.get("per_page"), "100");
    return JSON.stringify(rows.slice((page - 1) * 100, page * 100));
  };
  return { gh, calls };
}

function exec(world, { role, fleet, owners = "example-owner other-owner", extra = [] }) {
  const { gh, calls } = fakeGh(world);
  let stdout = "";
  let stderr = "";
  const code = mod.cli({
    argv: [...(role ? ["--role", role] : []), "--now", NOW, ...extra],
    env: { SYNC_OWNERS: owners },
    gh,
    fleet,
    out: (t) => { stdout += t; },
    err: (t) => { stderr += `${t}\n`; },
  });
  return { code, stdout, stderr, calls };
}

const READY = ["agent-ready"];

test("a complete read exits 0 with the Repos line", () => {
  const world = {
    "example-owner/alpha": { issues: [issue(1, "Fix the thing", READY)] },
    "other-owner/beta": { issues: [] },
  };
  const r = exec(world, { role: "maintenance", fleet: ["alpha", "beta"] });
  assert.equal(r.code, 0);
  assert.equal(r.stdout, "example-owner/alpha#1 Fix the thing\nRepos: reached 2 of 2\n");
  assert.equal(r.stderr, "");
});

test("a repo unreadable under both owners exits 2 with NOT REACHED and never prints a body", () => {
  for (const status of [404, 500]) {
    const world = {
      "example-owner/alpha": { issues: [issue(1, "Fix the thing", READY)] },
      ...(status === 500 ? { "example-owner/beta": { fail: { resolve: 500 } }, "other-owner/beta": { fail: { resolve: 500 } } } : {}),
    };
    const r = exec(world, { role: "maintenance", fleet: ["alpha", "beta"] });
    assert.equal(r.code, 2, `status ${status}`);
    assert.equal(r.stdout, "example-owner/alpha#1 Fix the thing\nRepos: reached 1 of 2; NOT REACHED: beta\n");
    assert.ok(!r.stdout.includes(BODY_MARKER) && !r.stderr.includes(BODY_MARKER));
    assert.match(r.stderr, new RegExp(`example-owner/beta: HTTP ${status}`));
  }
});

test("an issue-list failure marks the repo not reached, never clean, and prints no body", () => {
  const world = { "example-owner/alpha": { fail: { issues: 502 } } };
  const r = exec(world, { role: "memory", fleet: ["alpha"] });
  assert.equal(r.code, 2);
  assert.equal(r.stdout, "Memory promotion: nothing waiting (0 of 1 repos read); NOT REACHED: alpha\n");
  assert.ok(!r.stdout.includes(BODY_MARKER) && !r.stderr.includes(BODY_MARKER));
  assert.match(r.stderr, /example-owner\/alpha: HTTP 502/);
});

test("a 404 under the owner that does not hold the name is normal; a 500 there is not", () => {
  const ok = exec({ "example-owner/alpha": { issues: [] } }, { role: "loop", fleet: ["alpha"] });
  assert.equal(ok.code, 0);
  const bad = exec({ "example-owner/alpha": { issues: [] }, "other-owner/alpha": { fail: { resolve: 500 } } }, { role: "loop", fleet: ["alpha"] });
  assert.equal(bad.code, 2);
  assert.equal(bad.stdout, "Repos: reached 0 of 1; NOT REACHED: alpha\n");
});

test("a 403 under another owner (a cloud session's unattached repo) does not block a name that resolved", () => {
  const ok = exec({ "example-owner/alpha": { issues: [issue(1, "Fix the thing", READY)] }, "other-owner/alpha": { fail: { resolve: 403 } } }, { role: "maintenance", fleet: ["alpha"] });
  assert.equal(ok.code, 0);
  assert.equal(ok.stdout, "example-owner/alpha#1 Fix the thing\nRepos: reached 1 of 1\n");
  const none = exec({ "example-owner/alpha": { fail: { resolve: 403 } } }, { role: "memory", fleet: ["alpha"] });
  assert.equal(none.code, 2);
  assert.equal(none.stdout, "Memory promotion: nothing waiting (0 of 1 repos read); NOT REACHED: alpha\n");
  assert.match(none.stderr, /example-owner\/alpha: HTTP 403/);
});

test("one repo resolved under two owner spellings is read once (dedupe on full_name)", () => {
  const entry = { full_name: "example-owner/alpha", issues: [issue(1, "Fix the thing", READY)] };
  const world = { "example-owner/alpha": entry, "other-owner/alpha": entry };
  const r = exec(world, { role: "maintenance", fleet: ["alpha"] });
  assert.equal(r.stdout, "example-owner/alpha#1 Fix the thing\nRepos: reached 1 of 1\n");
  assert.equal(r.calls.filter((a) => a[1].includes("/issues?")).length, 1);
});

test("pull requests in the issues listing are not issues, and paging walks every page", () => {
  const many = Array.from({ length: 150 }, (_, i) => issue(i + 1, `T${i + 1}`, READY, `2026-12-01T00:00:${String(i % 60).padStart(2, "0")}Z`));
  const world = { "example-owner/alpha": { issues: many, pulls: [pull(500, "agent/issue-1-x")] } };
  const r = exec(world, { role: "maintenance", fleet: ["alpha"] });
  assert.equal(r.stdout.split("\n").filter((l) => l.includes("#")).length, 150);
  assert.ok(!r.stdout.includes("#500"));
  assert.ok(r.calls.some((a) => a[1].endsWith("page=2")));
});

test("role split: loop prefixes, hook-proposal in skills-evals only, memory issues, the agent-checks issue and on-hold", () => {
  const world = {
    "adam-s-daniel/skills-evals": { full_name: "Adam-S-Daniel/skills-evals", issues: [
      issue(1, "Retire skill foo: remove it", READY, "2026-12-01T00:00:01Z"),
      issue(2, "Add a hook", [...READY, "hook-proposal"], "2026-12-01T00:00:02Z"),
      issue(3, "Plain issue", READY, "2026-12-01T00:00:03Z"),
      issue(4, "Memory promotion 2026-12-10: 3 facts for alpha", READY, "2026-12-01T00:00:04Z"),
      issue(5, "Memory promotion 2026-12-10: 2 agent-checks", READY, "2026-12-01T00:00:05Z"),
      issue(6, "Retire skill bar: held", [...READY, "on-hold"], "2026-12-01T00:00:06Z"),
      issue(7, "Not ready", ["agent-working"], "2026-12-01T00:00:07Z"),
      issue(8, "Prompt-audit sweep 2026-12-10: 4 findings", READY, "2026-12-01T00:00:08Z"),
      issue(10, "Diagnose skill-foo: three runs scored zero", READY, "2026-12-01T00:00:10Z"),
      issue(11, "Trace part-7: it changed", READY, "2026-12-01T00:00:11Z"),
      issue(12, "Diagnose why the sweep is slow", READY, "2026-12-01T00:00:12Z"),
    ] },
    "example-owner/alpha": { issues: [issue(9, "Add a hook", [...READY, "hook-proposal"], "2026-12-01T00:00:09Z")] },
  };
  const fleet = ["skills-evals", "alpha"];
  const nums = (role) => exec(world, { role, fleet, owners: "Adam-S-Daniel example-owner" }).stdout.split("\n").filter((l) => l.includes("#")).map((l) => l.split(" ")[0].split("#")[1]);
  assert.deepEqual(nums("loop"), ["1", "2", "10", "11"]);
  assert.deepEqual(nums("maintenance"), ["3", "8", "9", "12"]);
  assert.deepEqual(nums("memory"), ["4"]);
});

test("candidates print oldest first", () => {
  const world = { "example-owner/alpha": { issues: [issue(2, "Newer", READY, "2026-12-05T00:00:00Z"), issue(1, "Older", READY, "2026-12-01T00:00:00Z")] } };
  const r = exec(world, { role: "maintenance", fleet: ["alpha"] });
  assert.equal(r.stdout.split("\n")[0], "example-owner/alpha#1 Older");
});

test("memory start check: label states, the on-hold skip and the PR rule", () => {
  const mp = (n) => `Memory promotion 2026-12-1${n}: 3 facts for alpha`;
  const world = { "example-owner/alpha": {
    issues: [
      issue(1, mp(0), ["agent-working"], "2026-12-01T00:00:01Z"),
      issue(2, mp(1), ["agent-blocked"], "2026-12-01T00:00:02Z"),
      issue(3, mp(2), ["agent-blocked", "needs-owner"], "2026-12-01T00:00:03Z"),
      issue(4, mp(3), ["agent-ready", "on-hold"], "2026-12-01T00:00:04Z"),
      issue(5, mp(4), [], "2026-12-01T00:00:05Z"),
      issue(6, "Other thing", ["agent-working"], "2026-12-01T00:00:06Z"),
      issue(7, mp(5), ["agent-ready", "on-hold"], "2026-12-01T00:00:07Z"),
    ],
    pulls: [
      pull(20, "agent/issue-5-fix-memory", [], "2026-12-03T00:00:00Z"),
      pull(21, "agent/issue-6-fix-other", [], "2026-12-03T00:00:01Z"),
      pull(22, "agent/issue-5-held", ["on-hold"], "2026-12-03T00:00:02Z"),
      pull(23, "agent/issue-7-held-issue", [], "2026-12-03T00:00:03Z"),
      pull(24, "feature/issue-5-nope", [], "2026-12-03T00:00:04Z"),
    ],
  } };
  const r = exec(world, { role: "memory", fleet: ["alpha"] });
  assert.equal(r.code, 0);
  assert.equal(r.stdout, [
    "example-owner/alpha#1 Memory promotion 2026-12-10: 3 facts for alpha",
    "example-owner/alpha#2 Memory promotion 2026-12-11: 3 facts for alpha",
    "example-owner/alpha#20 (PR) PR 20",
    "Repos: reached 1 of 1",
    "",
  ].join("\n"));
});

test("memory with nothing waiting prints exactly the one line", () => {
  const world = { "example-owner/alpha": { issues: [issue(1, "Fix", READY)] }, "other-owner/beta": { issues: [] } };
  const r = exec(world, { role: "memory", fleet: ["alpha", "beta"] });
  assert.equal(r.code, 0);
  assert.equal(r.stdout, "Memory promotion: nothing waiting (2 of 2 repos read)\n");
});

test("--role missing or invalid, an unknown flag, no owners or a bad --now exit 1", () => {
  const world = { "example-owner/alpha": { issues: [] } };
  for (const opts of [{ fleet: ["alpha"] }, { role: "bogus", fleet: ["alpha"] }, { role: "loop", fleet: ["alpha"], extra: ["--bogus"] }, { role: "loop", fleet: ["alpha"], owners: "" }, { role: "loop", fleet: ["alpha"], extra: ["--now", "not-a-date"] }]) {
    const r = exec(world, opts);
    assert.equal(r.code, 1, JSON.stringify(opts));
    assert.equal(r.stdout, "");
    assert.match(r.stderr, /^worker-preflight: /);
  }
});

test("the real repos.yml fleet is read when no fleet is injected", () => {
  const { gh } = fakeGh({});
  let stdout = "";
  const code = mod.cli({ argv: ["--role", "loop", "--now", NOW], env: { SYNC_OWNERS: "example-owner" }, gh, out: (t) => { stdout += t; }, err: () => {} });
  assert.equal(code, 2);
  assert.match(stdout, /^Repos: reached 0 of \d+; NOT REACHED: /);
});

// fleet-worker.md "The trigger" lists the repos attached to the Fleet worker,
// Loop worker and Memory promotion tasks (issue #761 decision 3). The list
// must be exactly repos.yml's cron_coverage.fleet, so a repo added to the
// fleet is attached to the tasks too.
function attachedRepos(spec) {
  const at = spec.indexOf("**Attached repos, the same for the Fleet worker");
  assert.ok(at >= 0, "fleet-worker.md lacks the Attached repos bullet");
  const m = /```text\n([\s\S]*?)\n\s*```/.exec(spec.slice(at));
  assert.ok(m, "the Attached repos bullet lacks its ```text block");
  return m[1].split("\n").map((l) => l.trim()).filter(Boolean);
}
function attachedMismatch(listed, fleet) {
  const out = [];
  const names = listed.map((full) => {
    if (!/^[A-Za-z0-9-]+\/[A-Za-z0-9._-]+$/.test(full)) out.push(`not <owner>/<name>: ${full}`);
    return full.split("/").pop();
  });
  if (new Set(names).size !== names.length) out.push("a repo is listed twice");
  for (const n of fleet) if (!names.includes(n)) out.push(`missing: ${n}`);
  for (const n of names) if (!fleet.includes(n)) out.push(`not in cron_coverage.fleet: ${n}`);
  return out;
}

test("fleet-worker.md's attached-repo list is exactly repos.yml cron_coverage.fleet", () => {
  const fs = require("node:fs");
  const path = require("node:path");
  const YAML = require("yaml");
  const root = path.join(__dirname, "..");
  const fleet = YAML.parse(fs.readFileSync(path.join(root, "repos.yml"), "utf8")).cron_coverage.fleet.map(String);
  const spec = fs.readFileSync(path.join(root, "docs/routines/fleet-worker.md"), "utf8");
  assert.deepEqual(attachedMismatch(attachedRepos(spec), fleet), []);
});

test("the attached-repo comparison can fail: a missing, extra or doubled repo is reported", () => {
  const fleet = ["alpha", "beta"];
  assert.deepEqual(attachedMismatch(["example-owner/alpha", "example-owner/beta"], fleet), []);
  assert.deepEqual(attachedMismatch(["example-owner/alpha"], fleet), ["missing: beta"]);
  assert.deepEqual(attachedMismatch(["example-owner/alpha", "example-owner/beta", "example-owner/gamma"], fleet), ["not in cron_coverage.fleet: gamma"]);
  assert.deepEqual(attachedMismatch(["example-owner/alpha", "example-net/alpha", "example-owner/beta"], fleet), ["a repo is listed twice"]);
});
