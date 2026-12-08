"use strict";
// test-check-agent-check-descriptions.js — node:test coverage for
// scripts/check-agent-check-descriptions.js. Fixtures are in-memory strings or
// temp files; each failure test breaks exactly one thing, so the gate is shown
// able to fail for that reason. Run via test/run-tests.sh's
// test_check_agent_check_descriptions, which requires `# fail 0` and a
// minimum `# pass` count.

const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const { spawnSync } = require("node:child_process");

const REPO = path.join(__dirname, "..");
const SCRIPT = path.join(REPO, "scripts", "check-agent-check-descriptions.js");
const { checkIds, verify } = require(SCRIPT);

const RUNNER = [
  "#!/usr/bin/env bash",
  "# note_ran commented-out — a comment is not a check",
  'lesson_checks="lesson-a"',
  "check_x() {",
  "  note_ran alpha",
  "  if [ -n \"$x\" ]; then note_ran beta; fi",
  '  note_ran "$id"',
  '  note_ran "lint-required-$lang"',
  '  for id in $lesson_checks; do note_ran "$id"; done',
  "}",
].join("\n");
const GOOD = "checks:\n  alpha: Refuses A.\n  beta: Refuses B.\n  lesson-a: Refuses L.\n";

test("ids: literal note_ran words and lesson_checks, never comments or computed ids", () => {
  assert.deepEqual([...checkIds(RUNNER)].sort(), ["alpha", "beta", "lesson-a"]);
});

test("green: every id described, no extra entry", () => {
  assert.deepEqual(verify(RUNNER, GOOD), { code: 0, errors: [] });
});

test("fails: a check with no description", () => {
  const r = verify(RUNNER + "\n  note_ran gamma\n", GOOD);
  assert.equal(r.code, 1);
  assert.match(r.errors.join("\n"), /check "gamma" has no description/);
});

test("fails: an empty description", () => {
  const r = verify(RUNNER, GOOD.replace("Refuses B.", "''"));
  assert.equal(r.code, 1);
  assert.match(r.errors.join("\n"), /"beta": its description must be a non-empty string/);
});

test("fails: a non-string description", () => {
  const r = verify(RUNNER, GOOD.replace("Refuses B.", "[a, b]"));
  assert.equal(r.code, 1);
});

test("fails: a description naming no check", () => {
  const r = verify(RUNNER, GOOD + "  stale: Old.\n");
  assert.equal(r.code, 1);
  assert.match(r.errors.join("\n"), /description "stale" names no check/);
});

test("exit 2: no checks mapping, bad YAML, or a runner with no ids", () => {
  assert.equal(verify(RUNNER, "other: 1\n").code, 2);
  assert.equal(verify(RUNNER, "checks: [\n").code, 2);
  assert.equal(verify("echo hi\n", GOOD).code, 2);
});

test("cli: the real runner and descriptions.yml agree", () => {
  const r = spawnSync(process.execPath, [SCRIPT], { encoding: "utf8" });
  assert.equal(r.status, 0, r.stderr);
});

test("cli: a missing description file exits 2", () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "acd-"));
  try {
    const runner = path.join(dir, "agent-checks");
    fs.writeFileSync(runner, RUNNER);
    const r = spawnSync(process.execPath, [SCRIPT, "--runner", runner], { encoding: "utf8" });
    assert.equal(r.status, 2);
    fs.writeFileSync(path.join(dir, "descriptions.yml"), GOOD + "  stale: x\n");
    const r2 = spawnSync(process.execPath, [SCRIPT, "--runner", runner], { encoding: "utf8" });
    assert.equal(r2.status, 1);
  } finally {
    fs.rmSync(dir, { recursive: true, force: true });
  }
});
