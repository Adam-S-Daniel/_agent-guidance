#!/usr/bin/env node
/*
 * health-escalation.js — email once when a health-audit tracking issue has
 * been open more than 7 days (_agent-guidance#757, owner decision 5).
 *
 * The scheduled-run health audit (cms-platform's
 * scripts/audit-scheduled-runs.js) keeps one open issue titled
 * "Workflow runs are failing (automated health audit)", labeled `ci`, in each
 * repo whose scheduled workflows keep failing. fastmail-actions' issue
 * collected 14 comments over 16 failing days with nobody acting on it. This
 * sweep reads those issues in every repo of every owner in SYNC_OWNERS, picks
 * the ones open more than STALE_DAYS, and emails each one once.
 *
 * Once only. A ledger issue in this repo (label LEDGER_LABEL, marker
 * LEDGER_MARKER) keeps every stale issue it has seen, by the issue's GraphQL
 * node id, with whether its email went out. An issue already emailed sends
 * nothing again; an issue that closes drops off the ledger; an issue whose
 * email could not be sent (email off, or the dispatch refused) stays pending
 * and is sent by the first run that can. Nothing depends on when a run
 * starts: a late or skipped run only delays the email.
 *
 * Email. It dispatches send-self-alert.yml in SELF_ALERT_REPO with a token for
 * an App installed only there (Actions: read and write), as cms-platform's
 * publish-watchdog.js does. With no token (the secret or variable is not set)
 * it says so in a ::notice::, still updates the ledger, and exits 0.
 *
 * Privacy. The alert repo, this repo's logs and the ledger are public. A
 * public repo's issue is named and linked; a private repo's issue appears
 * only in a count ("1 in private repositories"), in the email and the
 * ledger alike, and its node id is the only thing kept for it. The log
 * prints counts, never a title, body or repository name.
 *
 * Env: SYNC_OWNERS (space-separated owners); GH_TOKEN_<OWNER> per owner (the
 * agents-md-sync App, reads); GH_TOKEN (this job's token: the ledger, in
 * LEDGER_REPO); SELF_ALERT_TOKEN and SELF_ALERT_REPO (the email). Every API
 * call goes through `gh`.
 */
"use strict";

const { execFileSync } = require("node:child_process");

const ISSUE_TITLE = "Workflow runs are failing (automated health audit)";
const ISSUE_LABEL = "ci";
const STALE_DAYS = 7;
const DAY_MS = 24 * 60 * 60 * 1000;
const LEDGER_LABEL = "health-escalation";
const LEDGER_MARKER = "<!-- health-escalation-ledger -->";
const LEDGER_TITLE = "Health-audit issues open over 7 days (escalation ledger)";
const SELF_ALERT_WORKFLOW = "send-self-alert.yml";
const REPO_RE = /^[A-Za-z0-9][A-Za-z0-9_-]{0,38}\/(?!\.{1,2}$)[A-Za-z0-9_.-]{1,100}$/;

// ── Pure: selection, ledger, rendering ────────────────────────────────────

// The health audit's open tracking issues among `issues` (one repo's
// `issues?state=open&labels=ci` answer): its exact title, not a pull request.
function trackingIssues(issues) {
  return (Array.isArray(issues) ? issues : []).filter(
    (i) => i && i.title === ISSUE_TITLE && !i.pull_request && i.state !== "closed",
  );
}

// The entries open more than STALE_DAYS at nowMs. Each entry:
// {id, repo, private, number, url, createdAt}.
function selectStale(entries, nowMs, days = STALE_DAYS) {
  return entries.filter((e) => {
    const t = Date.parse(e.createdAt);
    return Number.isFinite(t) && nowMs - t > days * DAY_MS;
  });
}

// The ledger's state from its issue body: a JSON array in an HTML comment
// after the marker. Anything unreadable reads as an empty ledger.
function parseLedger(body) {
  const m = /<!-- health-escalation-state ([\s\S]*?) -->/.exec(typeof body === "string" ? body : "");
  if (!m) return [];
  try {
    const rows = JSON.parse(m[1]);
    return Array.isArray(rows)
      ? rows.filter((r) => r && typeof r.id === "string" && typeof r.owner === "string")
      : [];
  } catch (e) {
    return [];
  }
}

// What a run does with the stale issues it found and the ledger it read.
// readOwners: the owners whose issues were all read this run; an owner that
// could not be read keeps its ledger rows untouched, never dropped.
// Returns {rows, toSend}: rows is the new ledger (public rows keep repo,
// number and url; private rows keep only id, owner and emailed), toSend the
// stale entries whose email is due now.
function planLedger(stale, ledger, readOwners) {
  const read = new Set(readOwners);
  const old = new Map(ledger.map((r) => [r.id, r]));
  const rows = [];
  const toSend = [];
  for (const e of stale) {
    const was = old.get(e.id);
    const emailed = Boolean(was && was.emailed);
    rows.push(rowFor(e, emailed));
    if (!emailed) toSend.push(e);
  }
  const seen = new Set(stale.map((e) => e.id));
  for (const r of ledger) {
    if (!seen.has(r.id) && !read.has(r.owner)) rows.push(r);
  }
  return { rows, toSend };
}

function rowFor(e, emailed) {
  const owner = e.repo.split("/")[0];
  return e.private
    ? { id: e.id, owner, private: true, emailed }
    : { id: e.id, owner, private: false, repo: e.repo, number: e.number, url: e.url, createdAt: e.createdAt, emailed };
}

function plural(n, one, many) {
  return `${n} ${n === 1 ? one : many}`;
}

// The ledger issue's body: what it is, the public rows, a count of private
// ones, and the state the next run reads.
function renderLedger(rows) {
  const pub = rows.filter((r) => !r.private);
  const priv = rows.filter((r) => r.private).length;
  const lines = [
    LEDGER_MARKER,
    "",
    `Health-audit tracking issues (\`${ISSUE_TITLE}\`) open more than ${STALE_DAYS} days, kept by`,
    "[`health-escalation.yml`](../blob/main/.github/workflows/health-escalation.yml). Each one is emailed",
    "once; an issue that closes drops off. Edited by the workflow, not by hand.",
    "",
  ];
  if (!pub.length && !priv) lines.push("None right now.");
  for (const r of pub) {
    lines.push(`- ${r.url} (open since ${String(r.createdAt).slice(0, 10)}; ${r.emailed ? "emailed" : "email pending"})`);
  }
  if (priv) lines.push(`- ${plural(priv, "issue", "issues")} in private repositories`);
  lines.push("", `<!-- health-escalation-state ${JSON.stringify(rows)} -->`);
  return lines.join("\n");
}

// The email for the entries due now: subject and body, naming public issues
// only.
function renderEmail(due, ledgerUrl) {
  const pub = due.filter((e) => !e.private);
  const priv = due.length - pub.length;
  const subject = `${plural(due.length, "health-audit issue has", "health-audit issues have")} been open over ${STALE_DAYS} days`;
  const lines = [
    `The scheduled-run health audit has kept these tracking issues open more than ${STALE_DAYS} days:`,
    "",
  ];
  for (const e of pub) lines.push(`- ${e.url} (open since ${String(e.createdAt).slice(0, 10)})`);
  if (priv) lines.push(`- ${plural(priv, "issue", "issues")} in private repositories (names withheld here; see that owner's repositories)`);
  lines.push("", `Each issue is emailed once. The full list: ${ledgerUrl}`);
  return { subject, body: lines.join("\n") };
}

// ── gh plumbing ───────────────────────────────────────────────────────────

class ApiError extends Error {
  constructor(message, status) {
    super(message);
    this.status = status;
  }
}

function ownerTokenEnvName(owner) {
  return "GH_TOKEN_" + owner.toUpperCase().replace(/[-.]/g, "_");
}

function gh(args, token, input) {
  try {
    return execFileSync("gh", args, {
      encoding: "utf8",
      input,
      stdio: [input === undefined ? "ignore" : "pipe", "pipe", "pipe"],
      maxBuffer: 64 * 1024 * 1024,
      env: { ...process.env, GH_TOKEN: token || "" },
    });
  } catch (e) {
    const m = /HTTP (\d{3})/.exec(String(e.stderr || ""));
    throw new ApiError(m ? `HTTP ${m[1]}` : "gh failed", m ? Number(m[1]) : null);
  }
}

function buildApi(env) {
  const json = (args, token) => JSON.parse(gh(args, token) || "null");
  const ownerToken = (owner) => env[ownerTokenEnvName(owner)] || "";
  return {
    hasOwnerToken: (owner) => Boolean(ownerToken(owner)),
    listRepos(owner) {
      return json(
        ["repo", "list", owner, "--source", "--no-archived", "--limit", "1000", "--json", "nameWithOwner,isPrivate"],
        ownerToken(owner),
      ).map((r) => ({ repo: r.nameWithOwner, private: Boolean(r.isPrivate) }));
    },
    openCiIssues(owner, repo) {
      return json(["api", "--paginate", `repos/${repo}/issues?state=open&labels=${ISSUE_LABEL}&per_page=100`], ownerToken(owner));
    },
    findLedger(repo) {
      const rows = json(["api", `repos/${repo}/issues?state=open&labels=${LEDGER_LABEL}&per_page=100`], env.GH_TOKEN);
      return (rows || []).find((i) => typeof i.body === "string" && i.body.includes(LEDGER_MARKER)) || null;
    },
    createLedger(repo, body) {
      return JSON.parse(
        gh(
          ["api", "-X", "POST", `repos/${repo}/issues`, "--input", "-"],
          env.GH_TOKEN,
          JSON.stringify({ title: LEDGER_TITLE, body, labels: [LEDGER_LABEL] }),
        ),
      );
    },
    writeLedger(repo, number, body) {
      gh(["api", "-X", "PATCH", `repos/${repo}/issues/${number}`, "--input", "-"], env.GH_TOKEN, JSON.stringify({ body }));
    },
    sendEmail(alertRepo, token, subject, body) {
      const target = json(["api", `repos/${alertRepo}`], token);
      const ref = target && target.default_branch;
      if (typeof ref !== "string" || !ref) throw new ApiError("no default branch", null);
      gh(
        ["api", "-X", "POST", `repos/${alertRepo}/actions/workflows/${SELF_ALERT_WORKFLOW}/dispatches`, "--input", "-"],
        token,
        JSON.stringify({ ref, inputs: { subject, body } }),
      );
    },
  };
}

// ── The sweep ─────────────────────────────────────────────────────────────

// runSweep({api, owners, ledgerRepo, alert, nowMs, log}) -> exit code.
// alert: {repo, token} or null (email off).
function runSweep({ api, owners, ledgerRepo, alert, nowMs, log }) {
  const found = [];
  const readOwners = [];
  let unread = 0;
  for (const owner of owners) {
    if (!api.hasOwnerToken(owner)) {
      log(`::warning::No token for ${owner}; its repositories were not read, and its ledger rows are kept as they were.`);
      unread++;
      continue;
    }
    let repos;
    try {
      repos = api.listRepos(owner);
    } catch (e) {
      log(`::warning::Listing ${owner}'s repositories failed (${e.message}); its ledger rows are kept as they were.`);
      unread++;
      continue;
    }
    let ok = true;
    for (const r of repos) {
      let issues;
      try {
        issues = api.openCiIssues(owner, r.repo);
      } catch (e) {
        // Issues turned off (410) or the repo gone (404): it has none.
        if (e.status !== 404 && e.status !== 410) ok = false;
        continue;
      }
      for (const i of trackingIssues(issues)) {
        found.push({ id: String(i.node_id), repo: r.repo, private: r.private, number: i.number, url: i.html_url, createdAt: i.created_at });
      }
    }
    if (ok) readOwners.push(owner);
    else {
      log(`::warning::Some of ${owner}'s repositories could not be read; its ledger rows are kept as they were.`);
      unread++;
    }
  }
  const stale = selectStale(found, nowMs);
  const ledgerIssue = api.findLedger(ledgerRepo);
  const ledger = ledgerIssue ? parseLedger(ledgerIssue.body) : [];
  const { rows, toSend } = planLedger(stale, ledger, readOwners);
  log(`Tracking issues open: ${found.length}; open over ${STALE_DAYS} days: ${stale.length}; email due: ${toSend.length}.`);

  let ledgerNumber = ledgerIssue ? ledgerIssue.number : null;
  if (ledgerNumber === null && rows.length) {
    const created = api.createLedger(ledgerRepo, renderLedger(rows));
    ledgerNumber = created && created.number;
  }
  const ledgerUrl = `https://github.com/${ledgerRepo}/issues/${ledgerNumber}`;

  if (toSend.length) {
    if (!alert) {
      log("::notice::Self-alert email is off: it needs the SELF_ALERT_APP_ID variable and the SELF_ALERT_APP_PRIVATE_KEY secret, with that App installed on the alert repository. The ledger still lists every issue; each one is emailed once the email is on.");
    } else {
      const { subject, body } = renderEmail(toSend, ledgerUrl);
      try {
        api.sendEmail(alert.repo, alert.token, subject, body);
        const sent = new Set(toSend.map((e) => e.id));
        for (const r of rows) if (sent.has(r.id)) r.emailed = true;
        log(`Self-alert email requested for ${toSend.length} issue(s).`);
      } catch (e) {
        log(`::warning::The self-alert email was not sent (${e.message}); those issues stay pending and the next run tries again.`);
      }
    }
  }
  if (ledgerNumber !== null && (ledgerIssue || rows.length)) {
    const next = renderLedger(rows);
    if (!ledgerIssue || ledgerIssue.body !== next) api.writeLedger(ledgerRepo, ledgerNumber, next);
  }
  if (unread === owners.length && owners.length) {
    log("::error::No owner's repositories could be read.");
    return 1;
  }
  return 0;
}

function main() {
  const env = process.env;
  const owners = String(env.SYNC_OWNERS || "").split(/\s+/).filter(Boolean);
  const ledgerRepo = String(env.LEDGER_REPO || "");
  if (!owners.length || !REPO_RE.test(ledgerRepo)) {
    console.log("::error::health-escalation needs SYNC_OWNERS and LEDGER_REPO (<owner>/<name>).");
    return 2;
  }
  const alertRepo = String(env.SELF_ALERT_REPO || "");
  const token = env.SELF_ALERT_TOKEN || "";
  delete env.SELF_ALERT_TOKEN;
  const alert = token && REPO_RE.test(alertRepo) ? { repo: alertRepo, token } : null;
  return runSweep({ api: buildApi(env), owners, ledgerRepo, alert, nowMs: Date.now(), log: (m) => console.log(m) });
}

if (require.main === module) {
  try {
    process.exit(main());
  } catch (e) {
    console.log(`::error::health-escalation stopped: ${e instanceof ApiError ? e.message : "an unexpected error"}.`);
    process.exit(1);
  }
}

module.exports = {
  ISSUE_TITLE, STALE_DAYS, LEDGER_MARKER,
  trackingIssues, selectStale, parseLedger, planLedger, renderLedger, renderEmail, runSweep,
};
