// scripts/health-escalation.js: which health-audit issues count, the 7-day
// threshold, the once-only ledger, and that a private repo is never named.
// Fixed records, a fake API and a fixed clock: no network, no wall clock.
"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");
const H = require("../scripts/health-escalation.js");

const NOW = Date.parse("2026-12-14T12:00:00Z");
const DAY = 24 * 60 * 60 * 1000;
const at = (days) => new Date(NOW - days * DAY).toISOString();

// Is `url` one of the listed issues in an email or ledger body? An exact
// comparison against each list line, not a pattern.
const listed = (text, url) => text.split("\n").some((l) => l.startsWith(`- ${url} (`));

function issue(n, days, extra = {}) {
  return {
    number: n,
    node_id: `I_node${n}`,
    title: H.ISSUE_TITLE,
    state: "open",
    html_url: `https://github.com/x/y/issues/${n}`,
    created_at: at(days),
    ...extra,
  };
}

// A fake API: owners -> repos -> issues; records ledger writes and emails.
function fakeApi({ repos, issues, ledger = null, failRepos = [], goneRepos = [], tokens = ["pub", "priv"], sendFails = false }) {
  const calls = { emails: [], writes: [], creates: [] };
  let ledgerIssue = ledger;
  const api = {
    hasOwnerToken: (o) => tokens.includes(o),
    listRepos: (o) => repos[o] || [],
    openCiIssues(o, r) {
      if (failRepos.includes(r)) throw Object.assign(new Error("HTTP 502"), { status: 502 });
      if (goneRepos.includes(r)) throw Object.assign(new Error("HTTP 410"), { status: 410 });
      return issues[r] || [];
    },
    findLedger: () => ledgerIssue,
    createLedger(repo, body) {
      calls.creates.push(body);
      ledgerIssue = { number: 9, body };
      return { number: 9 };
    },
    writeLedger(repo, n, body) {
      calls.writes.push(body);
      ledgerIssue = { number: n, body };
    },
    sendEmail(repo, token, subject, body) {
      if (sendFails) throw new Error("HTTP 403");
      calls.emails.push({ repo, subject, body });
    },
  };
  return { api, calls, ledger: () => ledgerIssue };
}

function sweep(f, alert = { repo: "pub/alerts", token: "t" }) {
  const log = [];
  const rc = H.runSweep({ api: f.api, owners: ["pub", "priv"], ledgerRepo: "pub/guidance", alert, nowMs: NOW, log: (m) => log.push(m) });
  return { rc, log };
}

const FLEET = {
  repos: { pub: [{ repo: "pub/a", private: false }, { repo: "pub/b", private: false }], priv: [{ repo: "priv/secret-name", private: true }] },
  issues: {
    "pub/a": [issue(1, 10), issue(2, 10, { title: "Some other ci issue" }), issue(3, 10, { pull_request: {} })],
    "pub/b": [issue(4, 3)],
    "priv/secret-name": [issue(5, 20, { html_url: "https://github.com/priv/secret-name/issues/5" })],
  },
};

test("only the health audit's own open issues count", () => {
  const got = H.trackingIssues(FLEET.issues["pub/a"]).map((i) => i.number);
  assert.deepEqual(got, [1]);
});

test("the threshold is more than 7 days, measured from creation", () => {
  const e = (d) => ({ id: String(d), createdAt: at(d) });
  const got = H.selectStale([e(6.9), e(7), e(7.01), e(30)], NOW).map((x) => x.id);
  assert.deepEqual(got, ["7.01", "30"]);
});

test("a first run emails each stale issue once and records it", () => {
  const f = fakeApi(FLEET);
  const { rc } = sweep(f);
  assert.equal(rc, 0);
  assert.equal(f.calls.emails.length, 1);
  assert.match(f.calls.emails[0].subject, /^2 health-audit issues have been open over 7 days$/);
  const rows = H.parseLedger(f.ledger().body);
  assert.deepEqual(rows.map((r) => [r.id, r.emailed]).sort(), [["I_node1", true], ["I_node5", true]]);
});

test("a second run sends nothing for issues already emailed", () => {
  const f = fakeApi(FLEET);
  sweep(f);
  f.calls.emails.length = 0;
  sweep(f);
  assert.equal(f.calls.emails.length, 0);
});

test("an issue that closes drops off the ledger; a new stale one is emailed alone", () => {
  const f = fakeApi(FLEET);
  sweep(f);
  f.calls.emails.length = 0;
  const later = { ...FLEET, issues: { ...FLEET.issues, "pub/a": [], "pub/b": [issue(4, 8)] } };
  const g = fakeApi({ ...later, ledger: f.ledger() });
  sweep(g);
  assert.equal(g.calls.emails.length, 1);
  assert.ok(listed(g.calls.emails[0].body, "https://github.com/x/y/issues/4"));
  assert.ok(!listed(g.calls.emails[0].body, "https://github.com/x/y/issues/1"));
  assert.deepEqual(H.parseLedger(g.ledger().body).map((r) => r.id).sort(), ["I_node4", "I_node5"]);
});

test("a private repo is counted, never named, in the email and the ledger", () => {
  const f = fakeApi(FLEET);
  sweep(f);
  const email = f.calls.emails[0].body;
  const ledger = f.ledger().body;
  for (const text of [email, ledger]) {
    assert.doesNotMatch(text, /secret-name/);
    assert.match(text, /1 issue in private repositories/);
  }
  assert.ok(listed(email, "https://github.com/x/y/issues/1"));
});

test("the log carries counts only", () => {
  const f = fakeApi(FLEET);
  const { log } = sweep(f);
  const all = log.join("\n");
  assert.doesNotMatch(all, /secret-name|issues\/\d|Workflow runs are failing/);
  assert.match(all, /open over 7 days: 2; email due: 2/);
});

test("with email off it notes so, keeps the ledger, and the issues stay pending", () => {
  const f = fakeApi(FLEET);
  const { rc, log } = sweep(f, null);
  assert.equal(rc, 0);
  assert.equal(f.calls.emails.length, 0);
  assert.ok(log.some((l) => l.startsWith("::notice::Self-alert email is off")));
  assert.ok(H.parseLedger(f.ledger().body).every((r) => r.emailed === false));
  // Once the email is on, the pending issues go out, once.
  const g = fakeApi({ ...FLEET, ledger: f.ledger() });
  sweep(g);
  assert.equal(g.calls.emails.length, 1);
});

test("a refused dispatch warns, stays green, and leaves the issues pending", () => {
  const f = fakeApi({ ...FLEET, sendFails: true });
  const { rc, log } = sweep(f);
  assert.equal(rc, 0);
  assert.ok(log.some((l) => l.startsWith("::warning::The self-alert email was not sent")));
  assert.ok(H.parseLedger(f.ledger().body).every((r) => r.emailed === false));
});

test("an owner that could not be read keeps its rows; issues turned off are not a failure", () => {
  const f = fakeApi(FLEET);
  sweep(f);
  const g = fakeApi({ ...FLEET, issues: { ...FLEET.issues, "priv/secret-name": [] }, failRepos: ["priv/secret-name"], goneRepos: ["pub/b"], ledger: f.ledger() });
  sweep(g);
  const ids = H.parseLedger(g.ledger().body).map((r) => r.id).sort();
  assert.deepEqual(ids, ["I_node1", "I_node5"]);
  assert.equal(g.calls.emails.length, 0);
});

test("no token for any owner fails the run", () => {
  const f = fakeApi({ ...FLEET, tokens: [] });
  assert.equal(sweep(f).rc, 1);
});

test("an unreadable ledger body reads as empty", () => {
  assert.deepEqual(H.parseLedger("<!-- health-escalation-state not json -->"), []);
  assert.deepEqual(H.parseLedger(null), []);
});
