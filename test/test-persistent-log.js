"use strict";
// test-persistent-log.js — node:test coverage for scripts/persistent-log.sh.
// Every remote is a local bare repo in a temp dir; nothing reaches the
// network, and no test sleeps. A rejected push is staged with --precheck,
// which runs after the script's fetch and before its push: it lands a
// commit on the remote from a second clone, so the script's push is a real
// non-fast-forward. Run via test/run-tests.sh's test_persistent_log.

const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const { spawnSync } = require("node:child_process");

const SCRIPT = path.join(__dirname, "..", "scripts", "persistent-log.sh");
const BRANCH = "persistent/test-runs";
const FILE = "docs/runs.md";

const ENV = {
  PATH: process.env.PATH,
  HOME: os.tmpdir(),
  GIT_CONFIG_GLOBAL: "/dev/null",
  GIT_CONFIG_SYSTEM: "/dev/null",
  GIT_AUTHOR_NAME: "Test Author",
  GIT_AUTHOR_EMAIL: "author@example.com",
  GIT_COMMITTER_NAME: "Test Author",
  GIT_COMMITTER_EMAIL: "author@example.com",
  GIT_AUTHOR_DATE: "2026-01-01T00:00:00Z",
  GIT_COMMITTER_DATE: "2026-01-01T00:00:00Z",
};

function git(cwd, ...args) {
  const r = spawnSync("git", args, { cwd, env: ENV, encoding: "utf8" });
  assert.equal(r.status, 0, `git ${args.join(" ")}: ${r.stderr}`);
  return r.stdout.trim();
}

// A bare remote with main (one file), plus a caller clone on a feature branch.
function fixture() {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "persistent-log-"));
  const remote = path.join(dir, "remote.git");
  const seed = path.join(dir, "seed");
  const caller = path.join(dir, "caller");
  git(dir, "init", "--bare", "--initial-branch=main", remote);
  git(dir, "clone", "--quiet", remote, seed);
  fs.writeFileSync(path.join(seed, "README.md"), "seed\n");
  git(seed, "add", "README.md");
  git(seed, "commit", "-m", "seed");
  git(seed, "push", "--quiet", "origin", "HEAD:main");
  git(dir, "clone", "--quiet", remote, caller);
  git(caller, "checkout", "--quiet", "-b", "feature");
  fs.writeFileSync(path.join(caller, "wip.txt"), "uncommitted work\n");
  return { dir, remote, seed, caller };
}

function run(f, args) {
  return spawnSync("bash", [SCRIPT, ...args], { cwd: f.caller, env: ENV, encoding: "utf8" });
}

function base(extra = []) {
  return ["--branch", BRANCH, "--file", FILE, ...extra];
}

function remoteFile(f, ref = BRANCH) {
  return git(f.remote, "show", `${ref}:${FILE}`);
}

function snapshot(f) {
  return [git(f.caller, "rev-parse", "HEAD"), git(f.caller, "branch", "--show-current"), git(f.caller, "status", "--porcelain"), git(f.caller, "worktree", "list")].join("|");
}

function assertCallerUntouched(f, before) {
  assert.equal(snapshot(f), before);
  assert.equal(fs.readFileSync(path.join(f.caller, "wip.txt"), "utf8"), "uncommitted work\n");
}

// A second clone lands a commit on the remote branch: the concurrent writer.
function racer(f, n) {
  const clone = path.join(f.dir, `racer${n}`);
  return [
    `rm -rf '${clone}'`,
    `git clone --quiet '${f.remote}' '${clone}'`,
    `cd '${clone}'`,
    `git checkout --quiet -B work origin/${BRANCH}`,
    `echo 'racer ${n}' >> ${FILE}`,
    `git add ${FILE}`,
    `git commit --quiet -m racer`,
    `git push --quiet origin HEAD:${BRANCH}`,
  ].join(" && ");
}

test("appends a new line and creates the branch from main when allowed", () => {
  const f = fixture();
  const before = snapshot(f);
  const r = run(f, base(["--key", "run-1", "--line", "run-1 in progress", "--create-if-absent"]));
  assert.equal(r.status, 0, r.stderr);
  const sha = r.stdout.trim();
  assert.match(sha, /^[0-9a-f]{40}$/);
  assert.equal(git(f.remote, "rev-parse", BRANCH), sha);
  assert.equal(remoteFile(f), "run-1 in progress");
  assert.equal(git(f.remote, "show", `${BRANCH}:README.md`), "seed");
  assertCallerUntouched(f, before);
});

test("appends below an existing line and replaces the line holding the key", () => {
  const f = fixture();
  assert.equal(run(f, base(["--key", "run-1", "--line", "run-1 in progress", "--create-if-absent"])).status, 0);
  const before = snapshot(f);
  let r = run(f, base(["--key", "run-2", "--line", "run-2 in progress"]));
  assert.equal(r.status, 0, r.stderr);
  assert.equal(remoteFile(f), "run-1 in progress\nrun-2 in progress");
  r = run(f, base(["--key", "run-1", "--line", "run-1 done"]));
  assert.equal(r.status, 0, r.stderr);
  assert.equal(remoteFile(f), "run-1 done\nrun-2 in progress");
  assert.equal(git(f.remote, "rev-list", "--count", BRANCH), "4");
  assertCallerUntouched(f, before);
});

test("an absent branch without --create-if-absent fails and creates nothing", () => {
  const f = fixture();
  const before = snapshot(f);
  const r = run(f, base(["--key", "k", "--line", "k line"]));
  assert.equal(r.status, 1);
  assert.equal(spawnSync("git", ["rev-parse", "--verify", BRANCH], { cwd: f.remote, env: ENV }).status !== 0, true);
  assertCallerUntouched(f, before);
});

test("refuses a branch that does not start with persistent/", () => {
  const f = fixture();
  const before = snapshot(f);
  for (const b of ["main", "claude/persistent/x", "persistent/", "feature"]) {
    const r = run(f, ["--branch", b, "--file", FILE, "--key", "k", "--line", "l", "--create-if-absent"]);
    assert.equal(r.status, 2, `${b}: ${r.stderr}`);
  }
  assert.equal(git(f.remote, "branch", "--list").replace(/[* ]/g, ""), "main");
  assertCallerUntouched(f, before);
});

test("usage errors exit 2", () => {
  const f = fixture();
  assert.equal(run(f, []).status, 2);
  assert.equal(run(f, base(["--key", "k"])).status, 2);
  assert.equal(run(f, base(["--key", "k", "--line", "a\nb"])).status, 2);
  assert.equal(run(f, ["--branch", BRANCH, "--file", "../x", "--key", "k", "--line", "l"]).status, 2);
  assert.equal(run(f, base(["--key", "k", "--line", "l", "--sync-main", "rebase"])).status, 2);
  assert.equal(run(f, base(["--key", "k", "--line", "l", "--bogus"])).status, 2);
});

test("a rejected push refetches, reapplies the line and succeeds on retry", () => {
  const f = fixture();
  assert.equal(run(f, base(["--key", "run-1", "--line", "run-1 in progress", "--create-if-absent"])).status, 0);
  const before = snapshot(f);
  const counter = path.join(f.dir, "tries");
  // Race on the first try only: the second try's precheck sees the counter.
  const precheck = `if [ ! -e '${counter}' ]; then : > '${counter}'; ${racer(f, 1)}; fi`;
  const r = run(f, base(["--key", "run-2", "--line", "run-2 in progress", "--precheck", precheck]));
  assert.equal(r.status, 0, r.stderr);
  assert.equal((r.stderr.match(/push rejected or failed/g) || []).length, 1);
  assert.equal(remoteFile(f), "run-1 in progress\nracer 1\nrun-2 in progress");
  // Nothing was forced: the racer's commit is an ancestor of the result.
  assert.equal(git(f.remote, "rev-list", "--count", BRANCH), "4");
  assert.equal(git(f.remote, "rev-parse", BRANCH), r.stdout.trim());
  assertCallerUntouched(f, before);
});

test("gives up with exit 1 after 3 rejected tries and never forces", () => {
  const f = fixture();
  assert.equal(run(f, base(["--key", "run-1", "--line", "run-1 in progress", "--create-if-absent"])).status, 0);
  const before = snapshot(f);
  const counter = path.join(f.dir, "count");
  const precheck = `echo x >> '${counter}'; ${racer(f, 2)}`;
  const r = run(f, base(["--key", "run-2", "--line", "run-2 in progress", "--precheck", precheck]));
  assert.equal(r.status, 1);
  assert.equal(fs.readFileSync(counter, "utf8").trim().split("\n").length, 3);
  assert.match(r.stderr, /after 3 tries/);
  // The remote kept every racer commit and never got this run's line.
  assert.doesNotMatch(remoteFile(f), /run-2/);
  assert.equal(git(f.remote, "rev-list", "--count", BRANCH), "5");
  assertCallerUntouched(f, before);
});

test("a failing --precheck exits 3 and pushes nothing", () => {
  const f = fixture();
  assert.equal(run(f, base(["--key", "run-1", "--line", "run-1 in progress", "--create-if-absent"])).status, 0);
  const head = git(f.remote, "rev-parse", BRANCH);
  const r = run(f, base(["--key", "run-2", "--line", "run-2 in progress", "--precheck", "grep -q 'in progress' \"$PERSISTENT_LOG_FILE\" && exit 7"]));
  assert.equal(r.status, 3);
  assert.equal(git(f.remote, "rev-parse", BRANCH), head);
});

test("--sync-main merge merges main with a merge commit; ff fast-forwards; none leaves it", () => {
  for (const mode of ["merge", "ff", "none"]) {
    const f = fixture();
    assert.equal(run(f, base(["--key", "run-1", "--line", "run-1 in progress", "--create-if-absent"])).status, 0);
    // main moves ahead; for ff the branch was first merged into main, the
    // case the changelog routine fast-forwards.
    if (mode === "ff") {
      git(f.seed, "fetch", "--quiet", "origin", BRANCH);
      git(f.seed, "merge", "--quiet", "--ff-only", "FETCH_HEAD");
    }
    fs.writeFileSync(path.join(f.seed, "later.md"), "later\n");
    git(f.seed, "add", "later.md");
    git(f.seed, "commit", "-m", "later");
    git(f.seed, "push", "--quiet", "origin", "HEAD:main");
    const r = run(f, base(["--key", "run-2", "--line", "run-2 in progress", "--sync-main", mode]));
    assert.equal(r.status, 0, `${mode}: ${r.stderr}`);
    const hasLater = spawnSync("git", ["cat-file", "-e", `${BRANCH}:later.md`], { cwd: f.remote, env: ENV }).status === 0;
    assert.equal(hasLater, mode !== "none", mode);
    if (mode === "merge") {
      assert.equal(git(f.remote, "log", "--merges", "--oneline", BRANCH).split("\n").length, 1);
    }
    if (mode === "ff") {
      assert.equal(git(f.remote, "log", "--merges", "--oneline", BRANCH), "");
    }
    assert.equal(remoteFile(f), "run-1 in progress\nrun-2 in progress");
  }
});

test("--sync-main works from a shallow clone, which hides the shared history", () => {
  for (const mode of ["merge", "ff"]) {
    const f = fixture();
    const commit = (name, text, target) => {
      fs.mkdirSync(path.dirname(path.join(f.seed, name)), { recursive: true });
      fs.writeFileSync(path.join(f.seed, name), text);
      git(f.seed, "add", name);
      git(f.seed, "commit", "-m", name);
      git(f.seed, "push", "--quiet", "origin", `HEAD:${target}`);
    };
    git(f.seed, "push", "--quiet", "origin", `HEAD:refs/heads/${BRANCH}`);
    if (mode === "merge") {
      commit(FILE, "- old run\n", BRANCH);
      git(f.seed, "reset", "--quiet", "--hard", "HEAD~1");
    }
    // Both sides hold README.md, and main changes it: without the shared
    // history that is an add/add conflict.
    commit("README.md", "changed on main\n", "main");
    fs.rmSync(f.caller, { recursive: true });
    git(f.dir, "clone", "--quiet", "--depth=1", `file://${f.remote}`, f.caller);
    assert.equal(git(f.caller, "rev-parse", "--is-shallow-repository"), "true");
    const r = run(f, base(["--key", "RUN1", "--line", "- RUN1 done", "--sync-main", mode]));
    assert.equal(r.status, 0, `${mode}: ${r.stderr}`);
    assert.equal(git(f.remote, "show", `${BRANCH}:README.md`), "changed on main", mode);
    assert.equal(remoteFile(f), mode === "merge" ? "- old run\n- RUN1 done" : "- RUN1 done");
    git(f.remote, "merge-base", "--is-ancestor", "main", BRANCH);
  }
});

test("the script never invokes a forced push", () => {
  const src = fs.readFileSync(SCRIPT, "utf8");
  const pushes = src.split("\n").filter(l => /git .*\bpush\b/.test(l) && !l.trim().startsWith("#"));
  assert.ok(pushes.length > 0);
  for (const l of pushes) assert.doesNotMatch(l, /--force|-f\b|--force-with-lease|\+HEAD/);
});

test("--live-hours stops on a live in-progress line and abandons a dead one", () => {
  const f = fixture();
  const seedLine = (k, l) => assert.equal(run(f, base(["--key", k, "--line", l, "--create-if-absent"])).status, 0);
  seedLine("old", "- 2026-12-12 02:10Z | trigger: manual | in progress");
  seedLine("new", "- 2026-12-14 (run started 2026-12-14T09:00Z): in progress");
  const live = ["--live-hours", "6", "--abandon", "abandoned (no result after 6 hours)"];
  const before = git(f.remote, "rev-parse", BRANCH);
  // 11:00Z: the 09:00Z line is 2 hours old, so this run stops and pushes nothing.
  let r = run(f, base(["--key", "mine", "--line", "- 2026-12-14 11:00Z | in progress", ...live, "--now", "2026-12-14T11:00:00Z"]));
  assert.equal(r.status, 3, r.stderr);
  assert.equal(r.stdout.trim(), "in progress since 2026-12-14 09:00Z");
  assert.equal(git(f.remote, "rev-parse", BRANCH), before);
  // 16:00Z: both are older than 6 hours, so both become abandoned and this run's line is appended.
  r = run(f, base(["--key", "mine", "--line", "- 2026-12-14 16:00Z | in progress", ...live, "--now", "2026-12-14T16:00:00Z"]));
  assert.equal(r.status, 0, r.stderr);
  assert.equal(remoteFile(f), [
    "- 2026-12-12 02:10Z | trigger: manual | abandoned (no result after 6 hours)",
    "- 2026-12-14 (run started 2026-12-14T09:00Z): abandoned (no result after 6 hours)",
    "- 2026-12-14 16:00Z | in progress",
  ].join("\n"));
  // This run's own line (it holds the key) is never treated as another run.
  r = run(f, base(["--key", "2026-12-14 16:00Z", "--line", "- 2026-12-14 16:00Z | done", ...live, "--now", "2026-12-14T16:30:00Z"]));
  assert.equal(r.status, 0, r.stderr);
  assert.match(remoteFile(f), /16:00Z \| done$/);
});

test("--live-hours without --abandon, or a bad --now, is a usage error", () => {
  const f = fixture();
  assert.equal(run(f, base(["--key", "k", "--line", "l", "--live-hours", "6"])).status, 2);
  assert.equal(run(f, base(["--key", "k", "--line", "l", "--live-hours", "6", "--abandon", "x", "--now", "not a time"])).status, 2);
});
