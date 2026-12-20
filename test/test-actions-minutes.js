// test-actions-minutes.js — node:test coverage for scripts/actions-minutes.js
// and its single-source config. No network and no wall clock: every instant
// is written out, and the GitHub API is a fake.
"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const YAML = require("yaml");

const m = require("../scripts/actions-minutes.js");

const ROOT = path.join(__dirname, "..");
const cfg = m.loadConfig();
const NOW = new Date("2026-12-16T12:00:00Z");

test("roundUpMinutes rounds every partial minute up and floors bad input at 0", () => {
  assert.equal(m.roundUpMinutes(0), 0);
  assert.equal(m.roundUpMinutes(1), 1);
  assert.equal(m.roundUpMinutes(60), 1);
  assert.equal(m.roundUpMinutes(61), 2);
  assert.equal(m.roundUpMinutes(-5), 0);
  assert.equal(m.roundUpMinutes(NaN), 0);
});

test("multiplierForLabels: OS multiplier, and self-hosted wins with 0", () => {
  const x = cfg.multipliers;
  assert.equal(m.multiplierForLabels(["ubuntu-latest"], x), 1);
  assert.equal(m.multiplierForLabels(["windows-2022"], x), 2);
  assert.equal(m.multiplierForLabels(["macos-14"], x), 10);
  assert.equal(m.multiplierForLabels(["self-hosted", "linux", "macOS"], x), 0);
  assert.equal(m.multiplierForLabels([], x), 1);
  assert.equal(m.multiplierForLabels(undefined, x), 1);
});

test("jobMinutes rounds each job up, runs an unfinished job to now, skips unstarted", () => {
  assert.equal(m.jobMinutes({ started_at: "2026-12-01T00:00:00Z", completed_at: "2026-12-01T00:00:01Z" }, NOW), 1);
  assert.equal(m.jobMinutes({ started_at: "2026-12-01T00:00:00Z", completed_at: "2026-12-01T00:02:01Z" }, NOW), 3);
  assert.equal(m.jobMinutes({ started_at: "2026-12-16T11:58:30Z", completed_at: null }, NOW), 2);
  assert.equal(m.jobMinutes({ started_at: null, completed_at: null }, NOW), 0);
});

test("monthBounds: UTC month edges, elapsed share, first day", () => {
  const b = m.monthBounds(new Date("2026-12-16T12:00:00Z"));
  assert.equal(b.firstDay, "2026-12-01");
  assert.equal(b.days, 31);
  assert.equal(b.start.toISOString(), "2026-12-01T00:00:00.000Z");
  assert.equal(b.end.toISOString(), "2027-01-01T00:00:00.000Z");
  assert.equal(b.elapsed, 15.5 / 31);
  assert.equal(m.monthBounds(new Date("2026-02-10T00:00:00Z")).days, 28);
});

test("projectMonthEnd scales by the elapsed share, with a floor of min days", () => {
  const half = { elapsed: 0.5, days: 30 };
  assert.equal(m.projectMonthEnd(100, half, 2), 200);
  const early = { elapsed: 0.001, days: 30 };
  assert.equal(m.projectMonthEnd(10, early, 3), 100);
  assert.equal(m.projectMonthEnd(10, { elapsed: 1, days: 30 }, 2), 10);
});

test("classify: precedence over, incomplete, near, ok", () => {
  const c = (billed, projected, incomplete = false) => m.classify({ billed, projected, incomplete }, cfg).code;
  const cap = cfg.monthly_billed_minutes_cap;
  assert.equal(c(0, 0), 0);
  assert.equal(c(0, cap * cfg.warn_at), 0);
  assert.equal(c(0, cap * cfg.warn_at + 1), 3);
  assert.equal(c(0, cap), 3);
  assert.equal(c(0, cap + 1), 1);
  assert.equal(c(cap + 1, 0), 1);
  assert.equal(c(0, 0, true), 2);
  assert.equal(c(0, cap * cfg.warn_at + 1, true), 2);
  assert.equal(c(0, cap + 1, true), 1);
});

test("checkConfig refuses missing, extra and out-of-range keys", () => {
  const good = YAML.parse(fs.readFileSync(path.join(ROOT, "scripts", "actions-minutes-cap.yml"), "utf8"));
  assert.doesNotThrow(() => m.checkConfig(good));
  assert.throws(() => m.checkConfig({ ...good, extra: 1 }), /keys wrong/);
  const { warn_at, ...noWarn } = good;
  assert.throws(() => m.checkConfig(noWarn), /missing: warn_at/);
  assert.throws(() => m.checkConfig({ ...good, warn_at: 1 }), /warn_at/);
  assert.throws(() => m.checkConfig({ ...good, monthly_billed_minutes_cap: 0 }), /positive integer/);
  assert.throws(() => m.checkConfig({ ...good, multipliers: { linux: 1 } }), /multipliers/);
});

test("tokenFor prefers the owner's token and flags the fallback", () => {
  const env = { GH_TOKEN_ADAM_S_DANIEL: "a", GH_TOKEN: "base" };
  assert.deepEqual(m.tokenFor("Adam-S-Daniel", env), { token: "a", scoped: true });
  assert.deepEqual(m.tokenFor("jodidaniel", env), { token: "base", scoped: false });
  assert.deepEqual(m.tokenFor("jodidaniel", { GH_TOKEN_JODIDANIEL: "" }), { token: "", scoped: false });
});

// A fake API over a table: {repos: [...]} per owner token, runs and jobs per repo.
function fakeApi(world) {
  const calls = [];
  const api = async (token, p) => {
    calls.push(p);
    const [pathname, query = ""] = p.split("?");
    const q = new URLSearchParams(query);
    const page = Number(q.get("page") || 1);
    const slice = (arr) => arr.slice((page - 1) * 100, page * 100);
    let mt;
    if (pathname === "/installation/repositories") {
      const w = world.tokens[token];
      if (!w || w.status) return { status: (w && w.status) || 401, body: null };
      return { status: 200, body: { repositories: slice(w.repos) } };
    }
    if ((mt = /^\/repos\/([^/]+\/[^/]+)\/actions\/runs\/(\d+)\/jobs$/.exec(pathname))) {
      return { status: 200, body: { jobs: slice(world.jobs[mt[2]] || []) } };
    }
    if ((mt = /^\/repos\/([^/]+\/[^/]+)\/actions\/runs$/.exec(pathname))) {
      const r = world.repos[mt[1]];
      if (!r || r.status) return { status: (r && r.status) || 404, body: null };
      const created = q.get("created") || "";
      // A month query (>=) is the public run count; a plain date lists that day.
      if (created.startsWith(">=")) return { status: 200, body: { total_count: r.runs.length, workflow_runs: r.runs.slice(0, 1) } };
      const day = r.runs.filter((run) => (run.day || "2026-12-02") === created);
      return { status: 200, body: { workflow_runs: slice(day) } };
    }
    if ((mt = /^\/repos\/([^/]+\/[^/]+)$/.exec(pathname))) {
      const r = world.repos[mt[1]];
      return r ? { status: 200, body: { private: r.private } } : { status: 404, body: null };
    }
    return { status: 404, body: null };
  };
  return { api, calls };
}

const job = (mins, labels = ["ubuntu-latest"], secs = 0) => ({
  labels,
  started_at: "2026-12-02T00:00:00Z",
  completed_at: new Date(Date.parse("2026-12-02T00:00:00Z") + (mins * 60 + secs) * 1000).toISOString(),
});
const runs = (...ids) => ids.map((id) => ({ id }));

test("measure: private billed with multipliers, public run counts sorted, forks/archived skipped", async () => {
  const world = {
    tokens: {
      ta: { repos: [
        { full_name: "Adam-S-Daniel/priv-a", private: true, owner: { login: "Adam-S-Daniel" } },
        { full_name: "Adam-S-Daniel/pub-a", private: false, owner: { login: "Adam-S-Daniel" } },
        { full_name: "Adam-S-Daniel/forked", private: true, fork: true, owner: { login: "Adam-S-Daniel" } },
        { full_name: "Adam-S-Daniel/old", private: true, archived: true, owner: { login: "Adam-S-Daniel" } },
      ] },
      tj: { repos: [
        { full_name: "jodidaniel/priv-j", private: true, owner: { login: "jodidaniel" } },
        { full_name: "jodidaniel/pub-j", private: false, owner: { login: "jodidaniel" } },
      ] },
    },
    repos: {
      "Adam-S-Daniel/priv-a": { runs: runs(1, 2) },
      "Adam-S-Daniel/pub-a": { runs: runs(3) },
      "jodidaniel/priv-j": { runs: runs(4) },
      "jodidaniel/pub-j": { runs: runs(5) },
    },
    jobs: {
      1: [job(2, ["ubuntu-latest"], 1), job(1, ["windows-latest"])], // 3 + 2 = 5
      2: [job(1, ["macos-14"]), job(9, ["self-hosted"])], // 10 + 0
      3: [job(7)],
      4: [job(4)],
      5: [job(20), job(1, ["macos-14"])], // public raw is 1x: 21
    },
  };
  const { api, calls } = fakeApi(world);
  const r = await m.measure({ api, env: { GH_TOKEN_ADAM_S_DANIEL: "ta", GH_TOKEN_JODIDANIEL: "tj" }, now: NOW, cfg });
  assert.equal(r.privateRepos, 2);
  assert.equal(r.billed, 5 + 10 + 4);
  assert.equal(r.publicRuns, 2);
  assert.deepEqual(r.publicTop.map((p) => p.repo), ["Adam-S-Daniel/pub-a", "jodidaniel/pub-j"]);
  assert.equal(r.incomplete, false);
  assert.equal(r.verdict.code, 0);
  // Private runs are listed one UTC day at a time; public repos get one count call and no job reads.
  assert.ok(calls.some((c) => c.includes("priv-a/actions/runs?created=2026-12-01&per_page=100&page=1")));
  assert.ok(calls.some((c) => c.includes("priv-a/actions/runs?created=2026-12-16&")));
  assert.ok(!calls.some((c) => c.includes("created=2026-12-17")));
  assert.ok(calls.some((c) => c.includes("pub-a/actions/runs?created=%3E%3D2026-12-01&per_page=1")));
  assert.ok(!calls.some((c) => c.includes("/runs/3/jobs") || c.includes("/runs/5/jobs")));
  // Every private read happens before any public one.
  const lastPriv = Math.max(...calls.map((c, i) => (c.includes("/priv-") ? i : -1)));
  const firstPub = calls.findIndex((c) => c.includes("/pub-"));
  assert.ok(lastPriv < firstPub);
  assert.ok(calls.some((c) => c.includes("/jobs?filter=all&per_page=100")));
  assert.ok(!calls.some((c) => c.includes("forked") || c.includes("/old/")));
});

test("measure: paginates runs and jobs past 100", async () => {
  const many = Array.from({ length: 150 }, (_, i) => ({ id: 1000 + i }));
  const world = {
    tokens: {},
    repos: { "o/r": { private: true, runs: many } },
    jobs: { 1000: Array.from({ length: 120 }, () => job(1)) },
  };
  const { api } = fakeApi(world);
  const r = await m.measure({ api, env: { GH_TOKEN: "x" }, repos: ["o/r"], now: NOW, cfg });
  assert.equal(r.billed, 120);
  assert.equal(r.privateRepos, 1);
});

test("measure: runs are listed per day, so a month past the list limit is not truncated", async () => {
  // 1,200 runs over two days: past the per-query limit for the month, under it per day.
  const many = Array.from({ length: 1200 }, (_, i) => ({ id: 5000 + i, day: i < 600 ? "2026-12-03" : "2026-12-04" }));
  const jobs = Object.fromEntries(many.map((r) => [r.id, [job(1)]]));
  const { api } = fakeApi({ tokens: {}, repos: { "o/r": { private: true, runs: many } }, jobs });
  const r = await m.measure({ api, env: { GH_TOKEN: "x" }, repos: ["o/r"], now: NOW, cfg });
  assert.equal(r.billed, 1200);
  assert.equal(r.truncated, false);
  assert.equal(r.incomplete, false);
});

test("measure: an unreadable private repo is INCOMPLETE (exit 2), and the output names no repo", async () => {
  const world = {
    tokens: {
      ta: { repos: [{ full_name: "Adam-S-Daniel/secret-name", private: true, owner: { login: "Adam-S-Daniel" } }] },
      tj: { status: 403 },
    },
    repos: { "Adam-S-Daniel/secret-name": { status: 403 } },
    jobs: {},
  };
  const { api } = fakeApi(world);
  const r = await m.measure({ api, env: { GH_TOKEN_ADAM_S_DANIEL: "ta", GH_TOKEN_JODIDANIEL: "tj" }, now: NOW, cfg });
  assert.equal(r.verdict.code, 2);
  assert.equal(r.incomplete, true);
  const md = m.renderMarkdown(r, cfg);
  assert.match(md, /OWNER Adam-S-Daniel: HTTP 403/);
  assert.match(md, /OWNER jodidaniel: HTTP 403/);
  assert.ok(!md.includes("secret-name"));
  assert.ok(!JSON.stringify(r).includes("secret-name"));
});

test("measure: an owner with only the fallback token is INCOMPLETE, never under cap", async () => {
  const { api } = fakeApi({ tokens: {}, repos: {}, jobs: {} });
  const r = await m.measure({ api, env: { GH_TOKEN: "base" }, now: NOW, cfg });
  assert.equal(r.verdict.code, 2);
  assert.match(m.renderMarkdown(r, cfg), /OWNER jodidaniel: no owner-scoped token/);
});

test("measure: over the cap exits 1 and near the cap exits 3", async () => {
  const cap = cfg.monthly_billed_minutes_cap;
  const build = (mins) => ({
    tokens: {},
    repos: { "o/r": { private: true, runs: runs(1) } },
    jobs: { 1: [job(mins)] },
  });
  // 15.5 of 31 days elapsed: the projection is double the month to date.
  const near = await m.measure({ api: fakeApi(build(Math.ceil((cap * cfg.warn_at) / 2) + 10)).api, env: { GH_TOKEN: "x" }, repos: ["o/r"], now: NOW, cfg });
  assert.equal(near.verdict.code, 3);
  const over = await m.measure({ api: fakeApi(build(Math.ceil(cap / 2) + 10)).api, env: { GH_TOKEN: "x" }, repos: ["o/r"], now: NOW, cfg });
  assert.equal(over.verdict.code, 1);
  assert.match(m.renderMarkdown(over, cfg), /OVER CAP/);
  assert.match(m.renderMarkdown(near, cfg), /Private repos read \| 1 \|/);
});

test("parseArgs takes --repos, --json, --now and refuses junk", () => {
  const a = m.parseArgs(["--repos", "a/b,c/d", "--json", "--now", "2026-12-16T00:00:00Z"]);
  assert.deepEqual(a.repos, ["a/b", "c/d"]);
  assert.equal(a.json, true);
  assert.throws(() => m.parseArgs(["--repos", "nope"]), /owner\/name/);
  assert.throws(() => m.parseArgs(["--wat"]), /unknown argument/);
});

test("the cap number is written only in the config", () => {
  const cap = String(cfg.monthly_billed_minutes_cap);
  const grouped = cap.replace(/\B(?=(\d{3})+(?!\d))/g, ",");
  const re = new RegExp(`(^|[^0-9.,])(${cap}|${grouped})([^0-9]|$)`);
  const files = [
    "scripts/actions-minutes.js",
    ".github/workflows/actions-minutes.yml",
    "docs/actions-minutes-cap.md",
    "test/test-actions-minutes.js",
  ];
  for (const f of files) {
    assert.ok(fs.existsSync(path.join(ROOT, f)), `${f} is missing`);
    assert.ok(!re.test(fs.readFileSync(path.join(ROOT, f), "utf8")), `${f} restates the cap`);
  }
  assert.match(fs.readFileSync(path.join(ROOT, "scripts", "actions-minutes-cap.yml"), "utf8"), re);
});

test("the workflow tests its script's exit codes the way the docs say", () => {
  const wf = YAML.parse(fs.readFileSync(path.join(ROOT, ".github", "workflows", "actions-minutes.yml"), "utf8"));
  assert.deepEqual(Object.keys(wf.permissions), ["contents"]);
  assert.equal(wf.permissions.contents, "read");
  assert.equal(wf.jobs.measure.permissions.contents, "read");
  assert.equal(wf.jobs.report.permissions.issues, "write");
  // The fleet's workflow scheduler runs it: no on: schedule in the file, and
  // a schedule under its name in .github/scheduler.yml.
  assert.equal(wf.on.schedule, undefined);
  assert.ok("workflow_dispatch" in wf.on);
  const sched = YAML.parse(fs.readFileSync(path.join(ROOT, ".github", "scheduler.yml"), "utf8"));
  assert.ok(sched["actions-minutes.yml"].schedules[0].cron.split(" ")[0] !== "0");
  assert.ok(!/\$\{\{\s*(inputs|github\.event)\./.test(fs.readFileSync(path.join(ROOT, ".github", "workflows", "actions-minutes.yml"), "utf8")));
});

test("measure: a public count at the listing ceiling is a floor, shown as 'or more'", async () => {
  const big = Array.from({ length: 2500 }, (_, i) => ({ id: i + 1 }));
  const world = {
    tokens: {},
    repos: { "o/busy": { private: false, runs: big }, "o/quiet": { private: false, runs: runs(1, 2) } },
    jobs: {},
  };
  const { api } = fakeApi(world);
  const r = await m.measure({ api, env: { GH_TOKEN: "x" }, repos: ["o/busy", "o/quiet"], now: NOW, cfg });
  assert.equal(r.publicRunsAtLeast, true);
  const md = m.renderMarkdown(r, cfg);
  assert.match(md, /at least 2502 runs this month/);
  assert.match(md, /\| o\/busy \| 2500 or more \|/);
  assert.match(md, /\| o\/quiet \| 2 \|/);
  const below = await m.measure({ api, env: { GH_TOKEN: "x" }, repos: ["o/quiet"], now: NOW, cfg });
  assert.equal(below.publicRunsAtLeast, false);
  assert.match(m.renderMarkdown(below, cfg), /: 2 runs this month/);
});
