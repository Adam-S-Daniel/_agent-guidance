"use strict";
// test-lockfile-scan.js — node:test coverage for scripts/lockfile-scan.sh.
// `gh` is a fake script answering from fixture files by URL; nothing reaches
// the network and no clock is read. Run via test/run-tests.sh's
// test_lockfile_scan.

const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const { spawnSync } = require("node:child_process");

const SCRIPT = path.join(__dirname, "..", "scripts", "lockfile-scan.sh");
const MARKER = "SECRET-BODY-MARKER-4471";
const OWNER = "example-owner";
const LOCK = ".github/workflows/actions.lock";

const FAKE_GH = `#!/usr/bin/env bash
# Fake gh: answers "api ... <url>" from files named after the url.
url=""
for a in "$@"; do case "$a" in repos/*) url="$a" ;; esac; done
key=$(printf '%s' "$url" | tr '/?&=' '____')
f="$FIXTURES/$key"
if [[ ! -f $f ]]; then echo "gh: Not Found (HTTP 404)" >&2; exit 1; fi
if [[ $(head -c 4 "$f") == "ERR:" ]]; then
  code=$(head -1 "$f" | cut -c5-)
  echo '{"message":"${MARKER}"}'
  echo "gh: ${MARKER} (HTTP $code)" >&2
  exit 1
fi
cat "$f"
`;

function lockText(pin) {
  return `version: 'v0.0.3'\nworkflows:\n    '.github/workflows/ci.yml':\n        - 'actions/checkout@v7.0.1'\n        - '${pin}'\n`;
}

// A local stand-in for github/gh-actions-lock: ls-remote reads its tags.
function upstreamRepo(at) {
  const env = {
    PATH: process.env.PATH, HOME: path.dirname(at), GIT_CONFIG_NOSYSTEM: "1",
    GIT_AUTHOR_NAME: "t", GIT_AUTHOR_EMAIL: "t@example.com", GIT_COMMITTER_NAME: "t", GIT_COMMITTER_EMAIL: "t@example.com",
  };
  const git = (...a) => assert.equal(spawnSync("git", ["-C", at, ...a], { env }).status, 0, a.join(" "));
  fs.mkdirSync(at);
  git("init", "-q");
  git("commit", "-q", "--allow-empty", "-m", "x");
  for (const t of ["v0.5.1", "v0.10.0", "v0.11.0-rc.1", "verify/v0.12.0"]) git("tag", t);
}

function setup(files, { repos = "exclude:\n  - alpha\n  - beta\n  - gamma\n" } = {}) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "lockscan-"));
  const fx = path.join(dir, "fx");
  fs.mkdirSync(fx);
  fs.writeFileSync(path.join(dir, "gh"), FAKE_GH, { mode: 0o755 });
  fs.writeFileSync(path.join(dir, "repos.yml"), repos);
  upstreamRepo(path.join(dir, "upstream"));
  for (const [url, body] of Object.entries(files)) {
    const key = url.replace(/[/?&=]/g, "_");
    fs.writeFileSync(path.join(fx, key), typeof body === "string" ? body : JSON.stringify(body));
  }
  return dir;
}

function run(dir, extra = {}, args = []) {
  const r = spawnSync("bash", [SCRIPT, ...args], {
    encoding: "utf8",
    env: {
      PATH: process.env.PATH,
      HOME: dir,
      SYNC_OWNERS: OWNER,
      GH: path.join(dir, "gh"),
      FIXTURES: path.join(dir, "fx"),
      MARKER,
      REPOS_YML: path.join(dir, "repos.yml"),
      UPSTREAM_URL: path.join(dir, "upstream"),
      ...extra,
    },
  });
  return r;
}

const lockUrl = (r) => `repos/${OWNER}/${r}/contents/${LOCK}`;
const heads = (r) => `repos/${OWNER}/${r}/commits/HEAD/check-runs?per_page=100&page=1`;
const VAL_ISSUES = `repos/${OWNER}/verify-actions-lock/issues?state=open&per_page=100&page=1`;
const INSTALL = `repos/${OWNER}/verify-actions-lock/contents/scripts/install.sh`;
const pulls = (r) => `repos/${OWNER}/${r}/pulls?state=open&per_page=100&page=1`;

function baseFiles() {
  return {
    [lockUrl("alpha")]: lockText("adam-S-Daniel/verify-actions-lock@v1.3.0"),
    [lockUrl("beta")]: "version: 'v0.0.3'\nworkflows: {}\n",
    [lockUrl("gamma")]: `ERR:500`,
    [`repos/${OWNER}/verify-actions-lock`]: { id: 1 },
    [lockUrl("verify-actions-lock")]: "version: 'v0.0.3'\nworkflows: {}\n",
    [pulls("alpha")]: [],
    [pulls("verify-actions-lock")]: [],
    [heads("alpha")]: { check_runs: [{ conclusion: "success", status: "completed" }] },
    [heads("verify-actions-lock")]: { check_runs: [] },
    [INSTALL]: "#!/bin/sh\nVERSION=v0.5.1\nSHA256=00\n",
    [VAL_ISSUES]: [],
  };
}

test("scope: lockfile repo kept, no-lockfile dropped, erroring probe NOT REACHED", () => {
  const dir = setup(baseFiles());
  const r = run(dir);
  assert.equal(r.status, 2, r.stdout + r.stderr);
  const lines = r.stdout.trim().split("\n");
  assert.match(lines[0], /^repo\tpinned\treached\t/);
  const rows = lines.filter((l) => l.startsWith(`${OWNER}/`));
  assert.deepEqual(rows.map((l) => l.split("\t")[0]).sort(), [`${OWNER}/alpha`, `${OWNER}/verify-actions-lock`]);
  assert.equal(rows.find((l) => l.startsWith(`${OWNER}/alpha\t`)).split("\t")[1], "v1.3.0");
  assert.equal(rows.find((l) => l.includes("verify-actions-lock\t")).split("\t")[1], "self");
  assert.ok(!r.stdout.includes(`${OWNER}/beta\t`), "beta has no lockfile");
  assert.equal(lines[lines.length - 1], `Lockfile repos: 2; NOT REACHED: ${OWNER}/gamma (500)`);
});

test("a complete scan exits 0 and says NOT REACHED: none", () => {
  const f = baseFiles();
  delete f[lockUrl("gamma")];
  const dir = setup(f);
  const r = run(dir);
  assert.equal(r.status, 0, r.stdout + r.stderr);
  const last = r.stdout.trim().split("\n").pop();
  assert.equal(last, "Lockfile repos: 2; NOT REACHED: none");
  // gamma 404s as a file and as a repo: printed, not hidden.
  assert.match(r.stdout, /Unreadable \(404[^)]*\): gamma/);
});

test("PR rows read both check runs and combined status", () => {
  const f = baseFiles();
  const sha = "a".repeat(40);
  const sha2 = "b".repeat(40);
  f[pulls("alpha")] = [
    { number: 7, head: { ref: "dependabot/github_actions/foo-1", sha } },
    { number: 8, head: { ref: "feature/lock", sha: sha2 } },
    { number: 9, head: { ref: "feature/other", sha: "c".repeat(40) } },
  ];
  f[`repos/${OWNER}/alpha/pulls/8/files?per_page=100&page=1`] = [{ filename: LOCK }];
  f[`repos/${OWNER}/alpha/pulls/9/files?per_page=100&page=1`] = [{ filename: "README.md" }];
  f[`repos/${OWNER}/alpha/commits/${sha}/check-runs?per_page=100&page=1`] = {
    check_runs: [{ conclusion: "success", status: "completed" }, { conclusion: "failure", status: "completed" }],
  };
  f[`repos/${OWNER}/alpha/commits/${sha}/status`] = { state: "pending", total_count: 1 };
  f[`repos/${OWNER}/alpha/commits/${sha2}/check-runs?per_page=100&page=1`] = {
    check_runs: [{ conclusion: null, status: "in_progress" }],
  };
  f[`repos/${OWNER}/alpha/commits/${sha2}/status`] = { state: "pending", total_count: 0 };
  delete f[lockUrl("gamma")];
  const dir = setup(f);
  const r = run(dir);
  assert.equal(r.status, 0, r.stdout + r.stderr);
  const row = r.stdout.split("\n").find((l) => l.startsWith(`${OWNER}/alpha\t`));
  const prs = row.split("\t")[3];
  assert.match(prs, /#7\(dependabot\/github_actions\/foo-1\) checks=failure:1,success:1 status=pending/);
  assert.match(prs, /#8\(feature\/lock\) checks=in_progress:1 status=none/);
  assert.ok(!prs.includes("#9"), "a PR that does not touch actions.lock is skipped");
});

test("an erroring PR list makes the repo NOT REACHED, not clean", () => {
  const f = baseFiles();
  delete f[lockUrl("gamma")];
  f[pulls("alpha")] = "ERR:502";
  const dir = setup(f);
  const r = run(dir);
  assert.equal(r.status, 2);
  assert.equal(r.stdout.trim().split("\n").pop(), `Lockfile repos: 2; NOT REACHED: ${OWNER}/alpha`);
});

test("no API body text leaks to stdout or stderr", () => {
  const f = baseFiles();
  f[pulls("alpha")] = "ERR:502";
  const dir = setup(f);
  const r = run(dir);
  assert.equal(r.status, 2);
  assert.ok(!r.stdout.includes(MARKER), "stdout leaked a body");
  assert.ok(!r.stderr.includes(MARKER), "stderr leaked a body");
  assert.match(r.stdout, /ERR\(502\)/);
});

test("an extra name on the command line is scanned like a repos.yml name", () => {
  const f = baseFiles();
  delete f[lockUrl("gamma")];
  f[lockUrl("delta")] = lockText("adam-s-daniel/verify-actions-lock@v1.3.0");
  f[pulls("delta")] = [];
  f[heads("delta")] = { check_runs: [] };
  const dir = setup(f);
  const without = run(dir);
  assert.ok(!without.stdout.includes(`${OWNER}/delta\t`), "delta is not in repos.yml");
  const r = run(dir, {}, ["delta"]);
  assert.equal(r.status, 0, r.stdout + r.stderr);
  assert.ok(r.stdout.includes(`${OWNER}/delta\t`), r.stdout);
  assert.equal(r.stdout.trim().split("\n").pop(), "Lockfile repos: 3; NOT REACHED: none");
});

test("each row ends with the default branch's check conclusions", () => {
  const f = baseFiles();
  delete f[lockUrl("gamma")];
  f[heads("alpha")] = { check_runs: [{ conclusion: "failure" }, { conclusion: "success" }] };
  const r = run(setup(f));
  assert.equal(r.status, 0, r.stdout + r.stderr);
  const cell = (name) => r.stdout.split("\n").find((l) => l.startsWith(`${OWNER}/${name}\t`)).split("\t")[4];
  assert.equal(cell("alpha"), "failure:1,success:1");
  assert.equal(cell("verify-actions-lock"), "none");
  f[heads("alpha")] = "ERR:502";
  const bad = run(setup(f));
  assert.equal(bad.status, 2);
  assert.match(bad.stdout, /NOT REACHED: example-owner\/alpha$/m);
});

test("upstream: newest release tag, our version, and open issues", () => {
  const f = baseFiles();
  delete f[lockUrl("gamma")];
  f[VAL_ISSUES] = [{ number: 4, title: MARKER }, { number: 5, pull_request: {} }];
  const r = run(setup(f));
  assert.equal(r.status, 0, r.stdout + r.stderr);
  // v0.10.0 sorts after v0.5.1; a prerelease and a verify/ tag are not releases.
  assert.match(r.stdout, /^Upstream gh-actions-lock: newest tag v0\.10\.0; ours v0\.5\.1$/m);
  assert.match(r.stdout, /^Open verify-actions-lock issues: #4$/m);
  assert.ok(!r.stdout.includes(MARKER), "an issue title leaked");
});

test("an unreadable upstream or installer is partial, never up to date", () => {
  const f = baseFiles();
  delete f[lockUrl("gamma")];
  const dir = setup(f);
  const gone = run(dir, { UPSTREAM_URL: path.join(dir, "nowhere") });
  assert.equal(gone.status, 2);
  assert.match(gone.stdout, /newest tag ERR; ours v0\.5\.1/);
  f[INSTALL] = "ERR:500";
  const noInstall = run(setup(f));
  assert.equal(noInstall.status, 2);
  assert.match(noInstall.stdout, /ours ERR/);
});

test("usage errors exit 1", () => {
  const dir = setup(baseFiles());
  assert.equal(run(dir, {}, ["../evil"]).status, 1);
  assert.equal(run(dir, { SYNC_OWNERS: "" }).status, 1);
  assert.equal(run(dir, { SCAN_JOBS: "0" }).status, 1);
});
