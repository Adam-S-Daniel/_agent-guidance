#!/usr/bin/env node
"use strict";
/**
 * actions-minutes-report.js — keep the one tracking issue for the monthly
 * Actions minutes cap, and email the owner once a month when it goes over
 * (docs/actions-minutes-cap.md).
 *
 * The tracking issue is the alert for an over-cap month. The run itself stays
 * green then: a red run made the scheduled-run health audit open a second
 * issue for the same fact and email that one too (_agent-guidance#800).
 *
 * Environment:
 *   CODE               exit code of scripts/actions-minutes.js
 *   SUMMARY            its Markdown (public: private repos as totals only)
 *   GH_TOKEN           issues: write on GH_REPO
 *   GH_REPO            owner/name holding the issue
 *   RUN_URL            this run
 *   SELF_ALERT_REPO    repo holding send-self-alert.yml
 *   SELF_ALERT_TOKEN   token that may dispatch it; empty when email is off
 *
 * The body keeps `<!-- over-cap-emailed: YYYY-MM -->` so a month is emailed
 * once. The mark is written only after the dispatch is accepted, so a refused
 * one is tried again by the next daily run.
 *
 * Exit codes: 0 done; 1 the issue could not be read or written, or an
 * over-cap email that is set up could not be sent. Both turn the run red.
 */

const { execFileSync } = require("node:child_process");

const TITLE = "Fleet Actions minutes near or over the monthly cap";
const LABEL = "half-built-or-broken";
const OVER = ["1", "4"]; // 4: over the cap, and a repo could not be read
const MARK = /<!-- over-cap-emailed: (\d{4}-\d{2}) -->/;

/** The YYYY-MM the summary measures, from its heading. */
function summaryMonth(summary) {
  const m = /^## Fleet Actions minutes, (\d{4}-\d{2}) \(UTC\)$/m.exec(summary || "");
  if (!m) throw new Error("the summary names no month");
  return m[1];
}

/** The month already emailed, or null. */
function emailedMonth(body) {
  const m = MARK.exec(body || "");
  return m ? m[1] : null;
}

function renderBody(summary, runUrl, emailed) {
  const lines = [
    summary.trimEnd(),
    "",
    `Totals only; the rule and what to do are in docs/actions-minutes-cap.md. Run: ${runUrl}`,
  ];
  if (emailed) lines.push("", `<!-- over-cap-emailed: ${emailed} -->`);
  return lines.join("\n") + "\n";
}

function renderEmail(month, summary, issueUrl) {
  const row = (name) => {
    const m = new RegExp(`^\\| ${name} \\| ([^|]+) \\|$`, "m").exec(summary);
    return m ? m[1].trim() : "unknown";
  };
  return {
    subject: `Fleet Actions minutes are over the monthly cap for ${month}`,
    body: [
      `Billed so far: ${row("Billed minutes, month to date")} minutes. Projected month end: ${row("Projected month end")}. Cap: ${row("Cap")}.`,
      "",
      `The issue below is updated daily and closes itself once the projection is back under the warn line: ${issueUrl}`,
      "",
      "This is emailed once a month at most.",
    ].join("\n"),
  };
}

/** Apply one result. `api` is injected so tests never touch the network. Returns the exit code. */
function report({ api, code, summary, runUrl, emailOn, log }) {
  if (!["0", "1", "2", "3", "4"].includes(code)) {
    log(`::warning::script error (exit ${code}); the issue is left as it is`);
    return 0;
  }
  const existing = api.findIssue();
  if (code === "0") {
    if (existing) api.closeIssue(existing.number, "Back under the warn line; closing. The month is measured again tomorrow.");
    return 0;
  }
  const month = summaryMonth(summary);
  // A month that dips under the warn line closes its issue; the mark is still
  // on that closed issue if the month goes over again.
  const marked = existing || api.findClosedIssue();
  const emailed = marked ? emailedMonth(marked.body) : null;
  const body = renderBody(summary, runUrl, emailed);
  let issue = existing;
  if (issue) api.writeIssue(issue.number, body);
  else issue = api.createIssue(body);
  if (!OVER.includes(code) || emailed === month) return 0;
  if (!emailOn) {
    log("::notice::over the cap, but the self-alert email is not set up; the issue is the only alert");
    return 0;
  }
  const mail = renderEmail(month, summary, issue.html_url);
  try {
    api.sendEmail(mail.subject, mail.body);
  } catch {
    log("::error::the over-cap email could not be sent; the next run tries again");
    return 1;
  }
  api.writeIssue(issue.number, renderBody(summary, runUrl, month));
  log("The over-cap email was sent.");
  return 0;
}

function buildApi(env) {
  const gh = (path, token, method, payload) => {
    const args = ["api", path];
    if (method) args.push("-X", method, "--input", "-");
    const out = execFileSync("gh", args, {
      encoding: "utf8",
      input: payload === undefined ? "" : JSON.stringify(payload),
      stdio: ["pipe", "pipe", "ignore"], // an API error body never reaches the public log
      maxBuffer: 64 * 1024 * 1024,
      env: { ...process.env, GH_TOKEN: token },
    });
    return out.trim() ? JSON.parse(out) : null;
  };
  const issues = `repos/${env.GH_REPO}/issues`;
  return {
    findIssue() {
      for (let page = 1; ; page++) {
        const rows = gh(`${issues}?state=open&labels=${LABEL}&per_page=100&page=${page}`, env.GH_TOKEN);
        const hit = rows.find((i) => i.title === TITLE && !i.pull_request);
        if (hit) return hit;
        if (rows.length < 100) return null;
      }
    },
    // The most recently closed one: a month closes it only days before, so the
    // first page, newest first, holds it.
    findClosedIssue() {
      const rows = gh(`${issues}?state=closed&labels=${LABEL}&sort=updated&direction=desc&per_page=100`, env.GH_TOKEN);
      return rows.filter((i) => i.title === TITLE && !i.pull_request)
        .sort((a, b) => Date.parse(b.closed_at) - Date.parse(a.closed_at))[0] || null;
    },
    createIssue: (body) => gh(issues, env.GH_TOKEN, "POST", { title: TITLE, labels: [LABEL], body }),
    writeIssue: (n, body) => gh(`${issues}/${n}`, env.GH_TOKEN, "PATCH", { body }),
    closeIssue(n, comment) {
      gh(`${issues}/${n}/comments`, env.GH_TOKEN, "POST", { body: comment });
      gh(`${issues}/${n}`, env.GH_TOKEN, "PATCH", { state: "closed" });
    },
    sendEmail(subject, body) {
      const ref = gh(`repos/${env.SELF_ALERT_REPO}`, env.SELF_ALERT_TOKEN).default_branch;
      gh(`repos/${env.SELF_ALERT_REPO}/actions/workflows/send-self-alert.yml/dispatches`, env.SELF_ALERT_TOKEN, "POST", { ref, inputs: { subject, body } });
    },
  };
}

function main(env) {
  for (const k of ["CODE", "GH_TOKEN", "GH_REPO", "RUN_URL"]) {
    if (!env[k]) throw new Error(`${k} is not set`);
  }
  return report({
    api: buildApi(env),
    code: env.CODE,
    summary: env.SUMMARY || "",
    runUrl: env.RUN_URL,
    emailOn: Boolean(env.SELF_ALERT_TOKEN && env.SELF_ALERT_REPO),
    log: (s) => process.stdout.write(s + "\n"),
  });
}

module.exports = { TITLE, LABEL, summaryMonth, emailedMonth, renderBody, renderEmail, report };

if (require.main === module) {
  try {
    process.exitCode = main(process.env);
  } catch (err) {
    // execFileSync's message holds the command line only: no token, no body.
    process.stderr.write(`::error::the tracking issue could not be updated (${err.status === undefined ? err.message : `gh exit ${err.status}`})\n`);
    process.exitCode = 1;
  }
}
