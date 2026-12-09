"use strict";
// test-check-section-descriptions.js — node:test coverage for
// scripts/check-section-descriptions.js. Each failure test breaks exactly one
// thing, so the gate is shown able to fail for that reason. Run via
// test/run-tests.sh's test_check_section_descriptions, which requires
// `# fail 0` and a minimum `# pass` count.

const test = require("node:test");
const assert = require("node:assert/strict");
const path = require("node:path");
const { spawnSync } = require("node:child_process");

const REPO = path.join(__dirname, "..");
const SCRIPT = path.join(REPO, "scripts", "check-section-descriptions.js");
const { verify } = require(SCRIPT);

const MANIFEST = [
  "# a comment",
  "- id: alpha",
  "  heading: Alpha",
  "  status: gap",
  "- id: beta",
  "  heading: Beta",
  "  status: gap",
].join("\n");
const GOOD = "sections:\n  alpha: Asks for A.\n  beta: Asks for B.\n";

test("green: every row described", () => {
  assert.deepEqual(verify(MANIFEST, GOOD), { code: 0, errors: [], notes: [] });
});

test("fails: a row with no description", () => {
  const r = verify(MANIFEST + "\n- id: gamma\n  heading: Gamma\n", GOOD);
  assert.equal(r.code, 1);
  assert.match(r.errors.join("\n"), /section "gamma" has no description/);
});

test("fails: an empty description", () => {
  const r = verify(MANIFEST, GOOD.replace("Asks for B.", "''"));
  assert.equal(r.code, 1);
  assert.match(r.errors.join("\n"), /"beta": its description must be a non-empty string/);
});

test("fails: a non-string description", () => {
  const r = verify(MANIFEST, GOOD.replace("Asks for B.", "[a, b]"));
  assert.equal(r.code, 1);
});

test("passes with a note: an entry whose row is gone (an automatic removal)", () => {
  const r = verify(MANIFEST, GOOD + "  removed: Old.\n");
  assert.equal(r.code, 0);
  assert.match(r.notes.join("\n"), /"removed" names no manifest row/);
});

test("exit 2: no sections mapping", () => {
  assert.equal(verify(MANIFEST, "checks:\n  alpha: x\n").code, 2);
});

test("exit 2: a manifest that is not a list", () => {
  assert.equal(verify("id: alpha\n", GOOD).code, 2);
});

test("exit 2: unparseable YAML", () => {
  assert.equal(verify(MANIFEST, "sections: [\n").code, 2);
});

test("the real manifest and descriptions file pass", () => {
  const r = spawnSync(process.execPath, [SCRIPT], { encoding: "utf8" });
  assert.equal(r.status, 0, r.stderr);
  assert.match(r.stdout, /every section has a description/);
});
