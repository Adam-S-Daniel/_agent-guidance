// Tests for scripts/dependabot-sweep-fire.js, its workflow, and the contract
// between the two and the delivered sweep template (ADR 0057). Run via
// test/run-tests.sh's test_dependabot_sweep_fire, or directly:
//   node --test test/test-dependabot-sweep-fire.js
// Every API call goes through an injected fake; nothing here reaches GitHub.
"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const YAML = require("yaml");

const ROOT = path.join(__dirname, "..");
const fire = require(path.join(ROOT, "scripts", "dependabot-sweep-fire.js"));
const {
  EVENT_TYPE, SWEEP_WORKFLOW_PATH, PER_PAGE, MAX_PAGES, ApiError,
  describeFailure, ownerTokenEnvName, listensForFire, openDependabotPulls,
  assessRepo, logLine, runFire, parseArgs,
} = fire;

const TEMPLATE = path.join(ROOT, "templates", "dependabot-auto-merge", "dependabot-auto-merge.yml");
const TEMPLATE_SCHED = path.join(ROOT, "templates", "dependabot-auto-merge", "scheduler.d", "dependabot-auto-merge.yml");
const OWN_COPY = path.join(ROOT, ".github", "workflows", "dependabot-auto-merge.yml");
const FIRE_WORKFLOW = path.join(ROOT, ".github", "workflows", "dependabot-sweep-fire.yml");
const SCHEDULER = path.join(ROOT, ".github", "scheduler.yml");

const read = (p) => fs.readFileSync(p, "utf8");
const triggers = (doc) => (Object.prototype.hasOwnProperty.call(doc, "on") ? doc.on : doc.true);

// ── Fixtures ───────────────────────────────────────────────────────────────

const LISTENING = read(TEMPLATE);
const NOT_LISTENING = "name: Dependabot auto-merge\non:\n  workflow_dispatch:\njobs:\n  sweep:\n    runs-on: ubuntu-latest\n    steps:\n      - run: 'true'\n";

const pull = (login, number = 1) => ({ number, user: { login } });
const DEPENDABOT = pull("dependabot[bot]", 7);
const HUMAN = pull("example-person", 8);
const contentOf = (text) => ({ encoding: "base64", content: Buffer.from(text, "utf8").toString("base64") });
const notFound = () => { throw new ApiError("gh: Not Found (HTTP 404)", 404); };

// A fake `api`. `repos` maps "owner/name" to { pulls, workflow, private,
// defaultBranch, pullsError, contentError, dispatchError }. Every call is
// recorded in `calls`.
function fakeApi(repos, { listError } = {}) {
  const calls = [];
  const api = {
    calls,
    listRepos(owner) {
      calls.push(["listRepos", owner]);
      if (listError && listError[owner]) throw listError[owner];
      return Object.entries(repos)
        .filter(([name]) => name.startsWith(owner + "/"))
        .map(([name, r]) => ({
          repo: name,
          private: Boolean(r.private),
          defaultBranch: r.defaultBranch === undefined ? "main" : r.defaultBranch,
        }));
    },
    openPullsPage(owner, repo, page) {
      calls.push(["openPullsPage", repo, page]);
      const r = repos[repo];
      if (r.pullsError) throw r.pullsError;
      const all = r.pulls || [];
      return all.slice((page - 1) * PER_PAGE, page * PER_PAGE);
    },
    getContent(owner, repo, filePath, ref) {
      calls.push(["getContent", repo, filePath, ref]);
      const r = repos[repo];
      if (r.contentError) throw r.contentError;
      if (r.workflow === undefined) return notFound();
      return contentOf(r.workflow);
    },
    dispatch(owner, repo, eventType) {
      calls.push(["dispatch", repo, eventType]);
      const r = repos[repo];
      if (r.dispatchError) throw r.dispatchError;
    },
  };
  return api;
}
const dispatched = (api) => api.calls.filter((c) => c[0] === "dispatch").map((c) => c[1]);
const target = (repo, extra = {}) => ({ owner: repo.split("/")[0], repo, private: false, defaultBranch: "main", ...extra });

// ── 1. listensForFire ──────────────────────────────────────────────────────

test("listensForFire: the delivered template listens", () => {
  assert.equal(listensForFire(LISTENING), true);
});

test("listensForFire: a workflow with only workflow_dispatch does not", () => {
  assert.equal(listensForFire(NOT_LISTENING), false);
});

test("listensForFire: another event type, or every type, is not this event", () => {
  assert.equal(listensForFire("on:\n  repository_dispatch:\n    types: [something-else]\n"), false);
  // No `types` takes every repository_dispatch, but the file never named
  // this event, so it has not asked for it.
  assert.equal(listensForFire("on:\n  repository_dispatch:\n"), false);
  assert.equal(listensForFire("on: repository_dispatch\n"), false);
  assert.equal(listensForFire("on: [push, repository_dispatch]\n"), false);
});

test("listensForFire: a single type written as a string counts", () => {
  assert.equal(listensForFire(`on:\n  repository_dispatch:\n    types: ${EVENT_TYPE}\n`), true);
});

test("listensForFire: text that is not a workflow is a plain no", () => {
  assert.equal(listensForFire("on: [\n"), false);
  assert.equal(listensForFire(""), false);
  assert.equal(listensForFire("- a\n- b\n"), false);
  assert.equal(listensForFire("just a string"), false);
});

// ── 2. openDependabotPulls ─────────────────────────────────────────────────

test("openDependabotPulls: none, some, and only other authors", () => {
  const api = fakeApi({
    "o/none": { pulls: [] },
    "o/some": { pulls: [HUMAN, DEPENDABOT, pull("dependabot[bot]", 9)] },
    "o/others": { pulls: [HUMAN, pull("renovate[bot]", 3)] },
  });
  assert.deepEqual(openDependabotPulls("o", "o/none", api), { state: "none", count: 0, problem: null });
  assert.deepEqual(openDependabotPulls("o", "o/some", api), { state: "open", count: 2, problem: null });
  assert.deepEqual(openDependabotPulls("o", "o/others", api), { state: "none", count: 0, problem: null });
});

test("openDependabotPulls: a Dependabot pull request on the second page is found", () => {
  const pulls = Array.from({ length: PER_PAGE }, (_, i) => pull("example-person", i + 1)).concat([DEPENDABOT]);
  const api = fakeApi({ "o/long": { pulls } });
  assert.deepEqual(openDependabotPulls("o", "o/long", api), { state: "open", count: 1, problem: null });
  assert.equal(api.calls.filter((c) => c[0] === "openPullsPage").length, 2);
});

test("openDependabotPulls: an unreadable list is unknown, with the status and no message", () => {
  const api = fakeApi({ "o/x": { pullsError: new ApiError("secret text from the API", 403) } });
  const got = openDependabotPulls("o", "o/x", api);
  assert.equal(got.state, "unknown");
  assert.equal(got.problem, "listing the open pull requests failed (HTTP 403)");
  assert.ok(!got.problem.includes("secret"));
});

test("openDependabotPulls: a list still full at the page limit is unknown, not none", () => {
  const pulls = Array.from({ length: PER_PAGE * MAX_PAGES }, (_, i) => pull("example-person", i + 1));
  const api = fakeApi({ "o/huge": { pulls } });
  const got = openDependabotPulls("o", "o/huge", api);
  assert.equal(got.state, "unknown");
  assert.match(got.problem, /more than 1000 open pull requests/);
});

// ── 3. assessRepo ──────────────────────────────────────────────────────────

test("assessRepo: no Dependabot pull request sends nothing and reads no workflow", () => {
  const api = fakeApi({ "o/quiet": { pulls: [HUMAN], workflow: LISTENING } });
  const r = assessRepo(target("o/quiet"), api);
  assert.equal(r.outcome, "no-pull");
  assert.deepEqual(r.problems, []);
  assert.deepEqual(dispatched(api), []);
  assert.equal(api.calls.filter((c) => c[0] === "getContent").length, 0);
});

test("assessRepo: an open Dependabot pull request and a listening sweep sends the event once", () => {
  const api = fakeApi({ "o/busy": { pulls: [DEPENDABOT], workflow: LISTENING } });
  const r = assessRepo(target("o/busy"), api);
  assert.equal(r.outcome, "fired");
  assert.equal(r.count, 1);
  assert.deepEqual(api.calls.filter((c) => c[0] === "dispatch"), [["dispatch", "o/busy", EVENT_TYPE]]);
  // The workflow is read from the default branch: repository_dispatch only
  // ever runs the default branch's copy.
  assert.deepEqual(api.calls.find((c) => c[0] === "getContent"), ["getContent", "o/busy", SWEEP_WORKFLOW_PATH, "main"]);
});

test("assessRepo: --dry-run decides the same and sends nothing", () => {
  const api = fakeApi({ "o/busy": { pulls: [DEPENDABOT], workflow: LISTENING } });
  const r = assessRepo(target("o/busy"), api, { dryRun: true });
  assert.equal(r.outcome, "would-fire");
  assert.deepEqual(dispatched(api), []);
});

test("assessRepo: a sweep that does not listen, or is absent, gets no event", () => {
  const api = fakeApi({
    "o/old": { pulls: [DEPENDABOT], workflow: NOT_LISTENING },
    "o/bare": { pulls: [DEPENDABOT] },
  });
  assert.equal(assessRepo(target("o/old"), api).outcome, "not-listening");
  assert.equal(assessRepo(target("o/bare"), api).outcome, "no-workflow");
  assert.deepEqual(dispatched(api), []);
});

test("assessRepo: an unreadable workflow or a refused event is a failure with a problem", () => {
  const api = fakeApi({
    "o/unread": { pulls: [DEPENDABOT], contentError: new ApiError("boom", 500) },
    "o/refused": { pulls: [DEPENDABOT], workflow: LISTENING, dispatchError: new ApiError("Resource not accessible by integration", 403) },
  });
  const a = assessRepo(target("o/unread"), api);
  assert.equal(a.outcome, "failed");
  assert.deepEqual(a.problems, ["reading the sweep workflow failed (HTTP 500)"]);
  const b = assessRepo(target("o/refused"), api);
  assert.equal(b.outcome, "failed");
  assert.deepEqual(b.problems, ["sending the repository_dispatch event failed (HTTP 403)"]);
});

test("assessRepo: in doubt, fire — an unreadable pull request list still starts a listening sweep, and is reported", () => {
  const api = fakeApi({ "o/doubt": { pullsError: new ApiError("x", 502), workflow: LISTENING } });
  const r = assessRepo(target("o/doubt"), api);
  assert.equal(r.outcome, "fired");
  assert.deepEqual(dispatched(api), ["o/doubt"]);
  assert.deepEqual(r.problems, ["listing the open pull requests failed (HTTP 502)"]);
});

test("assessRepo: a repo with no default branch is left alone without a call", () => {
  const api = fakeApi({ "o/empty": { defaultBranch: null } });
  const r = assessRepo(target("o/empty", { defaultBranch: null }), api);
  assert.equal(r.outcome, "no-pull");
  assert.deepEqual(api.calls, []);
});

// ── 4. runFire ─────────────────────────────────────────────────────────────

const FLEET = () => ({
  "Adam-S-Daniel/public-busy": { pulls: [DEPENDABOT], workflow: LISTENING },
  "Adam-S-Daniel/public-quiet": { pulls: [HUMAN], workflow: LISTENING },
  "Adam-S-Daniel/hidden-busy": { private: true, pulls: [DEPENDABOT], workflow: LISTENING },
  "Adam-S-Daniel/hidden-quiet": { private: true, pulls: [], workflow: LISTENING },
  "jodidaniel/own-path": { pulls: [DEPENDABOT], workflow: NOT_LISTENING },
});
const run = (api, extra = {}) => {
  const lines = [];
  const result = runFire({
    owners: ["Adam-S-Daniel", "jodidaniel"], api, dryRun: false, revealPrivate: false,
    requireOwnerTokens: false, env: {}, out: (l) => lines.push(l), ...extra,
  });
  return { result, lines, text: lines.join("\n") };
};

test("runFire: only repos with an open Dependabot pull request and a listening sweep get the event", () => {
  const api = fakeApi(FLEET());
  const { result, text } = run(api);
  assert.equal(result.exitCode, 0);
  assert.deepEqual(dispatched(api).sort(), ["Adam-S-Daniel/hidden-busy", "Adam-S-Daniel/public-busy"]);
  assert.match(text, /Summary: 5 repo\(s\) read \(2 private\); sweep started 2 \(1 private\)/);
  assert.match(text, /no open Dependabot pull request 2 \(1 private\)/);
  assert.match(text, /not listening 1 \(0 private\)/);
});

test("NEGATIVE CONTROL: with no Dependabot pull request anywhere, nothing is sent (the fire is not always-on)", () => {
  const repos = FLEET();
  for (const r of Object.values(repos)) r.pulls = [HUMAN];
  const api = fakeApi(repos);
  const { result } = run(api);
  assert.equal(result.exitCode, 0);
  assert.deepEqual(dispatched(api), []);
});

test("runFire: a private repo is counted and never named, even when it fails", () => {
  const repos = FLEET();
  repos["Adam-S-Daniel/hidden-busy"].dispatchError = new ApiError("hidden-busy says no", 403);
  const api = fakeApi(repos);
  const { result, text } = run(api);
  assert.equal(result.exitCode, 1);
  assert.ok(!text.includes("hidden-busy"), text);
  assert.ok(!text.includes("hidden-quiet"), text);
  assert.ok(!text.includes("says no"), text);
  assert.match(text, /::error::1 private repo\(s\) had a problem: sending the repository_dispatch event failed \(HTTP 403\)/);
  assert.match(text, /failed 1 \(1 private\)/);
  // The public repo beside it was still handled.
  assert.deepEqual(dispatched(api).sort(), ["Adam-S-Daniel/hidden-busy", "Adam-S-Daniel/public-busy"]);
  // --reveal-private is the terminal's switch, not the workflow's.
  assert.ok(run(fakeApi(repos), { revealPrivate: true }).text.includes("Adam-S-Daniel/hidden-busy"));
});

test("runFire: a missing owner token or a failed listing is red, and the other owner is still handled", () => {
  const missing = run(fakeApi(FLEET()), { requireOwnerTokens: true, env: { [ownerTokenEnvName("Adam-S-Daniel")]: "t" } });
  assert.equal(missing.result.exitCode, 1);
  assert.match(missing.text, /::error::jodidaniel: no installation token \(env GH_TOKEN_JODIDANIEL is empty\)/);
  assert.equal(missing.result.results.length, 4);

  const api = fakeApi(FLEET(), { listError: { "Adam-S-Daniel": new ApiError("nope", 401) } });
  const failed = run(api);
  assert.equal(failed.result.exitCode, 1);
  assert.match(failed.text, /::error::Adam-S-Daniel: listing its repositories failed \(HTTP 401\)/);
  assert.equal(failed.result.results.length, 1);
});

test("runFire: a problem on a public repo is an ::error:: line naming it, with no API message", () => {
  const repos = FLEET();
  repos["Adam-S-Daniel/public-busy"].contentError = new ApiError("body text", 500);
  const { result, text } = run(fakeApi(repos));
  assert.equal(result.exitCode, 1);
  assert.match(text, /::error::Adam-S-Daniel\/public-busy: FAILED — open Dependabot pull requests: 1 — problems: reading the sweep workflow failed \(HTTP 500\)/);
  assert.ok(!text.includes("body text"));
});

test("logLine and describeFailure: fixed words only", () => {
  assert.equal(logLine({ repo: "o/r", private: true, outcome: "fired", count: 1, problems: [] }), null);
  assert.equal(logLine({ repo: "o/r", private: false, outcome: "no-pull", count: 0, problems: [] }), "o/r: no open Dependabot pull request");
  assert.equal(describeFailure("doing a thing", new ApiError("leaky", 418)), "doing a thing failed (HTTP 418)");
  assert.equal(describeFailure("doing a thing", new Error("leaky")), "doing a thing failed");
});

test("parseArgs: flags, owners from the environment, and an unknown flag", () => {
  assert.deepEqual(parseArgs([], { SYNC_OWNERS: "a  b" }).owners, ["a", "b"]);
  const f = parseArgs(["--dry-run", "--require-owner-tokens", "--owners", "x y"], {});
  assert.equal(f.dryRun, true);
  assert.equal(f.requireOwnerTokens, true);
  assert.deepEqual(f.owners, ["x", "y"]);
  assert.equal(parseArgs(["--merge"], {}).unknown, "--merge");
});

// ── 5. The contract with the delivered sweep ───────────────────────────────

test("template: the sweep's triggers are workflow_dispatch and this one repository_dispatch type", () => {
  for (const file of [TEMPLATE, OWN_COPY]) {
    const on = triggers(YAML.parse(read(file)));
    assert.deepEqual(Object.keys(on).sort(), ["repository_dispatch", "workflow_dispatch"], file);
    assert.deepEqual(on.repository_dispatch, { types: [EVENT_TYPE] }, file);
  }
});

test("template: the sweep never reads the event's payload", () => {
  // The event carries nothing, and anyone with write access can send one.
  assert.ok(!/client_payload/.test(read(TEMPLATE).replace(/^\s*#.*$/gm, "")));
});

test("schedules: the fire is daily, each repo's own run is weekly, and they never share a slot", () => {
  const fireSched = YAML.parse(read(SCHEDULER))["dependabot-sweep-fire.yml"].schedules;
  assert.equal(fireSched.length, 1);
  const [fMin, fHour, fDom, fMon, fDow] = fireSched[0].cron.split(" ");
  assert.deepEqual([fDom, fMon, fDow], ["*", "*", "*"], "the fire runs every day");

  const own = YAML.parse(read(TEMPLATE_SCHED))["dependabot-auto-merge.yml"].schedules;
  assert.equal(own.length, 1);
  const [oMin, oHour, oDom, oMon, oDow] = own[0].cron.split(" ");
  assert.deepEqual([oDom, oMon], ["*", "*"]);
  assert.match(oDow, /^[0-6]$/, "the repo's own run is on one weekday");
  assert.notEqual(`${fHour}:${fMin}`, `${oHour}:${oMin}`, "two sweeps started in the same minute would race for one pull request");
  // The fleet's workflow scheduler ticks at minutes ending in 2 and 7.
  for (const m of [fMin, oMin]) assert.match(m, /^[0-5]?[27]$/);
});

// ── 6. Workflow shape ──────────────────────────────────────────────────────

const fireDoc = () => YAML.parse(read(FIRE_WORKFLOW));

test("workflow shape: dispatch only, scheduled from .github/scheduler.yml", () => {
  const on = triggers(fireDoc());
  assert.deepEqual(Object.keys(on), ["workflow_dispatch"]);
});

test("workflow shape: top-level permissions is exactly {contents: read}, and the job has a time limit", () => {
  const doc = fireDoc();
  assert.deepEqual(doc.permissions, { contents: "read" });
  assert.deepEqual(Object.keys(doc.jobs), ["fire"]);
  assert.equal(typeof doc.jobs.fire["timeout-minutes"], "number");
  assert.equal(doc.jobs.fire.permissions, undefined);
});

test("workflow shape: each minted token is down-scoped to contents: write and pull-requests: read, nothing else", () => {
  const mints = fireDoc().jobs.fire.steps.filter((s) => typeof s.uses === "string" && s.uses.startsWith("actions/create-github-app-token@"));
  assert.deepEqual(mints.map((s) => s.with.owner), ["Adam-S-Daniel", "jodidaniel"]);
  for (const s of mints) {
    const perms = Object.fromEntries(Object.entries(s.with).filter(([k]) => k.startsWith("permission-")));
    assert.deepEqual(perms, { "permission-contents": "write", "permission-pull-requests": "read" });
    assert.equal(s["continue-on-error"], true);
  }
});

test("workflow shape: no run: block interpolates ${{, and the script runs with --require-owner-tokens", () => {
  const steps = fireDoc().jobs.fire.steps;
  for (const s of steps) {
    if (typeof s.run === "string") assert.ok(!s.run.includes("${{"), s.run);
  }
  const last = steps[steps.length - 1];
  assert.match(last.run, /args=\(--require-owner-tokens\)/);
  assert.match(last.run, /node scripts\/dependabot-sweep-fire\.js "\$\{args\[@\]\}"/);
  assert.equal(last.env.GH_TOKEN, undefined, "no plain GH_TOKEN fallback");
});
