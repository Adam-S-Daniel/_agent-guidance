"use strict";
// test-stamped-heads.js — node:test coverage for scripts/stamped-heads.js.
// `gh` is a fake that serves canned REST bodies; nothing reaches the network.
// Run via test/run-tests.sh's test_stamped_heads.

const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const { spawnSync } = require("node:child_process");

const SCRIPT = path.join(__dirname, "..", "scripts", "stamped-heads.js");
const mod = require(SCRIPT);

const REPO = "example-owner/widgets";
const HEAD = "a".repeat(40);
const OLD = "b".repeat(40);

// prs: {number: {head, comments:[body,...]}}; unreadable: set of "repo#n".
function fakeGh(prs, unreadable = new Set()) {
  const calls = [];
  const gh = (args) => {
    calls.push(args);
    const m = /^repos\/([^/]+\/[^/]+)\/(pulls|issues)\/(\d+)(?:\/comments\?per_page=100&page=(\d+))?$/.exec(args[1]);
    assert.ok(m, `unexpected gh call ${args.join(" ")}`);
    assert.ok(!args.includes("--paginate"), "paging is by hand");
    const [, repo, kind, n, page] = m;
    if (unreadable.has(`${repo}#${n}`)) throw Object.assign(new Error("HTTP 403 body that must not be echoed"), { status: 1 });
    const pr = prs[n];
    if (kind === "pulls") return JSON.stringify({ head: { sha: pr.head } });
    const all = pr.comments.map((body, i) => ({ body, html_url: `https://github.com/${repo}/pull/${n}#c${i}` }));
    return JSON.stringify(all.slice((Number(page) - 1) * 100, Number(page) * 100));
  };
  return { gh, calls };
}

const stamp = (sha, verdict = "FINDINGS") => `Independent review: ${verdict} at ${sha}\n\n- a finding`;
const rowOf = (out, n) => out.prs.find((p) => p.number === n);
const cand = (...ns) => ns.map((number) => ({ repo: REPO, number }));

test("a FINDINGS stamp for the current head is stamped", () => {
  const { gh } = fakeGh({ 1: { head: HEAD, comments: ["hi", stamp(HEAD)] } });
  const row = rowOf(mod.run({ gh, candidates: cand(1) }), 1);
  assert.equal(row.stamped, true);
  assert.equal(row.head, HEAD);
  assert.equal(row.stamp_url, `https://github.com/${REPO}/pull/1#c1`);
});

test("a stamp for an older sha is kept for review (not stamped)", () => {
  const { gh } = fakeGh({ 2: { head: HEAD, comments: [stamp(OLD)] } });
  assert.equal(rowOf(mod.run({ gh, candidates: cand(2) }), 2).stamped, false);
});

test("a PR with no stamp is kept, and a CLEAN stamp or a non-first-line stamp does not count", () => {
  const { gh } = fakeGh({
    3: { head: HEAD, comments: [] },
    4: { head: HEAD, comments: [stamp(HEAD, "CLEAN")] },
    5: { head: HEAD, comments: [`quoting:\n${stamp(HEAD)}`] },
    6: { head: HEAD, comments: [`Independent review: FINDINGS at ${HEAD.slice(0, 12)}`, `Independent review: FINDINGS at ${HEAD}x`] },
  });
  const out = mod.run({ gh, candidates: cand(3, 4, 5, 6) });
  assert.deepEqual(out.prs.map((p) => p.stamped), [false, false, false, false]);
});

test("a stamp on page 2 of the comments is found, and every page is requested by hand", () => {
  const filler = Array.from({ length: 100 }, (_, i) => `comment ${i}`);
  const { gh, calls } = fakeGh({ 7: { head: HEAD, comments: [...filler, stamp(HEAD)] } });
  assert.equal(rowOf(mod.run({ gh, candidates: cand(7) }), 7).stamped, true);
  assert.ok(calls.some((a) => a[1].endsWith("per_page=100&page=2")));
});

test("the stamp may come from anyone: the author is not read", () => {
  const { gh } = fakeGh({ 8: { head: HEAD, comments: [stamp(HEAD)] } });
  assert.equal(rowOf(mod.run({ gh, candidates: cand(8) }), 8).stamped, true);
});

test("an unreadable repo is an unreadable row, never stamped, and the rest are read", () => {
  const { gh } = fakeGh({ 9: { head: HEAD, comments: [stamp(HEAD)] }, 10: { head: HEAD, comments: [] } }, new Set([`${REPO}#10`]));
  const out = mod.run({ gh, candidates: cand(10, 9) });
  const bad = rowOf(out, 10);
  assert.deepEqual([bad.unreadable, bad.stamped, bad.error], [true, false, "Error, exit 1"]);
  assert.ok(!JSON.stringify(bad).includes("403"), "never echo the error message");
  assert.equal(rowOf(out, 9).stamped, true);
});

test("the CLI exits 2 naming an unreadable PR, and 1 on a usage error", () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "stamped-heads-cli-"));
  try {
    const bin = path.join(dir, "bin");
    fs.mkdirSync(bin);
    fs.writeFileSync(path.join(bin, "gh"), "#!/bin/sh\necho 'HTTP 403 secret body' >&2\nexit 1\n", { mode: 0o755 });
    const env = { PATH: `${bin}:${process.env.PATH}` };
    const out = spawnSync(process.execPath, [SCRIPT, `${REPO}#11`], { env, encoding: "utf8" });
    assert.equal(out.status, 2);
    assert.match(out.stderr, /example-owner\/widgets#11/);
    assert.ok(!out.stderr.includes("secret body"));
    assert.equal(JSON.parse(out.stdout).prs[0].unreadable, true);
    assert.equal(spawnSync(process.execPath, [SCRIPT], { env, encoding: "utf8" }).status, 1);
    assert.equal(spawnSync(process.execPath, [SCRIPT, "not-a-pr"], { env, encoding: "utf8" }).status, 1);
  } finally {
    fs.rmSync(dir, { recursive: true, force: true });
  }
});

test("negative control: with the sha comparison removed, the older-sha case is wrongly stamped", () => {
  const src = fs.readFileSync(SCRIPT, "utf8");
  const needle = "sha !== null && sha === head.toLowerCase()";
  assert.ok(src.includes(needle), "the comparison this control mutates must exist");
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "stamped-heads-mut-"));
  try {
    const copy = path.join(dir, "stamped-heads-mutant.js");
    fs.writeFileSync(copy, src.replace(needle, "sha !== null"));
    const mutant = require(copy);
    const { gh } = fakeGh({ 2: { head: HEAD, comments: [stamp(OLD)] } });
    // The real script keeps this PR; the mutant drops it, so the older-sha test above would fail.
    assert.equal(rowOf(mutant.run({ gh, candidates: cand(2) }), 2).stamped, true);
    assert.equal(rowOf(mod.run({ gh, candidates: cand(2) }), 2).stamped, false);
  } finally {
    fs.rmSync(dir, { recursive: true, force: true });
  }
});

test("fleet-worker.md requires the script before each review step", () => {
  const doc = fs.readFileSync(path.join(__dirname, "..", "docs", "routines", "fleet-worker.md"), "utf8");
  assert.ok((doc.match(/scripts\/stamped-heads\.js/g) || []).length >= 1);
  for (const step of ["**2a. The independent review.**", "**The review.** Before any review", "**The review.** Exactly as step 2d's"]) {
    const at = doc.indexOf(step);
    assert.ok(at >= 0, `${step} must exist`);
    const section = doc.slice(at, at + 2500);
    assert.ok(section.includes("scripts/stamped-heads.js"), `${step} must call scripts/stamped-heads.js`);
  }
});

test("fleet-worker.md step 3 offers a red auto-merge-armed PR to step 2f, then labels needs-owner once per head (issue #697)", () => {
  const doc = fs.readFileSync(path.join(__dirname, "..", "docs", "routines", "fleet-worker.md"), "utf8");
  const at = doc.indexOf("### 3. Tell the owner which PRs need him");
  const end = doc.indexOf("## The issue pass");
  assert.ok(at >= 0 && end > at);
  const s = doc.slice(at, end).replace(/\s+/g, " ");
  assert.match(s, /\*\*A red PR with auto-merge armed:\*\*/);
  assert.match(s, /any author or label/);
  assert.match(s, /offered to step 2f first/);
  assert.match(s, /fleet-worker: red-armed at <the full head sha>/);
  assert.match(s, /failing check and the run link/);
});
