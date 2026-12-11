"use strict";
// test-findings-stamps.js — node:test coverage for scripts/findings-stamps.js.
// `gh` is a fake that records its argument arrays and nothing reaches the
// network. Run via test/run-tests.sh's test_live_work.

const test = require("node:test");
const assert = require("node:assert/strict");
const { spawnSync } = require("node:child_process");
const path = require("node:path");

const mod = require("../scripts/findings-stamps.js");

const REPO = "example-owner/widgets";
const HEAD = "a3b8eab9" + "0".repeat(32);
const OLD = "6f1ca496" + "1".repeat(32);

function fakeGh(prs, pages) {
  const calls = [];
  const gh = (args) => {
    calls.push(args);
    const url = args[1];
    const pr = /\/pulls\/([0-9]+)$/.exec(url);
    if (pr) return JSON.stringify({ head: { sha: prs[Number(pr[1])] } });
    const m = /\/issues\/([0-9]+)\/comments\?.*page=([0-9]+)/.exec(url);
    return JSON.stringify(((pages[Number(m[1])] || [])[Number(m[2]) - 1]) || []);
  };
  return { gh, calls };
}

function go(comments, number = 1224) {
  const { gh, calls } = fakeGh({ [number]: HEAD }, { [number]: [comments] });
  return { out: mod.run({ gh, items: [`${REPO}#${number}`] }).items[0], calls };
}

test("a FINDINGS stamp for the current head marks the PR stamped", () => {
  const { out } = go([{ body: `Independent review: FINDINGS at ${HEAD}\n\n- a problem` }]);
  assert.equal(out.stamped, true);
  assert.equal(out.head, HEAD);
});

test("a stamp for an older head does not count", () => {
  assert.equal(go([{ body: `Independent review: FINDINGS at ${OLD}\n- x` }]).out.stamped, false);
});

test("a CLEAN comment is never a stamp", () => {
  assert.equal(go([{ body: `Independent review: CLEAN at ${HEAD}` }]).out.stamped, false);
});

test("the stamp must be the first line, exactly", () => {
  assert.equal(go([{ body: `note\nIndependent review: FINDINGS at ${HEAD}` }]).out.stamped, false);
  assert.equal(go([{ body: `Independent review: FINDINGS at ${HEAD} and more` }]).out.stamped, false);
  assert.equal(go([{ body: `Independent review: FINDINGS at ${HEAD.slice(0, 8)}` }]).out.stamped, false);
});

test("any author counts, CRLF and case are tolerated", () => {
  const body = `independent review: findings at ${HEAD.toUpperCase()}\r\n- x`;
  assert.equal(go([{ user: { login: "someone-else" }, body }]).out.stamped, true);
});

test("no comments, or an empty body, is not stamped", () => {
  assert.equal(go([]).out.stamped, false);
  assert.equal(go([{ body: null }, {}]).out.stamped, false);
});

test("comments are paged until a short page", () => {
  const full = Array.from({ length: 100 }, () => ({ body: "noise" }));
  const { gh, calls } = fakeGh({ 7: HEAD }, { 7: [full, [{ body: `Independent review: FINDINGS at ${HEAD}` }]] });
  const out = mod.run({ gh, items: [`${REPO}#7`] }).items[0];
  assert.equal(out.stamped, true);
  assert.equal(calls.filter((c) => c[1].includes("/comments")).length, 2);
});

test("a PR with no head sha throws, so the caller fails closed", () => {
  const gh = () => JSON.stringify({ head: {} });
  assert.throws(() => mod.run({ gh, items: [`${REPO}#1`] }), /no head sha/);
});

test("bad items and flags are refused", () => {
  assert.throws(() => mod.parseArgs(["nope"]), /bad item/);
  assert.throws(() => mod.parseArgs(["--x", `${REPO}#1`]), /unknown argument/);
  assert.throws(() => mod.parseArgs([]), /no items/);
});

test("the command line exits 1 on a usage error and prints no body", () => {
  const r = spawnSync("node", [path.join(__dirname, "..", "scripts", "findings-stamps.js")], { encoding: "utf8" });
  assert.equal(r.status, 1);
  assert.match(r.stderr, /^findings-stamps: no items/);
  assert.equal(r.stdout, "");
});
