#!/usr/bin/env node
"use strict";
/*
 * worker-preflight.js — the mechanical start of a fleet worker run: resolve
 * the fleet repos, list their open issues and PRs, and print the run's role's
 * candidates, so the model does not re-derive the listing every run.
 *
 * The rules it applies are written in docs/routines/fleet-worker.md ("Three
 * tasks": the role split and the loop-issue prefixes; "Constraints": how the
 * repo list is resolved; "The issue pass": what a candidate is; "Summary":
 * the `Repos:` and `Issues:` lines) and docs/routines/memory-promotion.md
 * ("Start check": what is waiting for the memory role).
 *
 * Usage:
 *   SYNC_OWNERS="<owner> <owner>" node scripts/worker-preflight.js --role maintenance|loop|memory [--now <ISO>]
 *   node scripts/worker-preflight.js --owners "<owner> <owner>" --role ...
 *
 * Output, in order: one line per candidate (`<owner>/<repo>#<n> <title>`,
 * oldest first; for the memory role, the issues and PRs the start check calls
 * waiting), then `Repos: reached <n> of <m>`, with `; NOT REACHED: <names>`
 * when a fleet name could not be read. A memory run with nothing waiting
 * prints `Memory promotion: nothing waiting (<n> of <m> repos read)` instead
 * of the Repos line. A name is reached only when it resolved under some owner
 * AND every resolved repo's issues and PRs were read; an unread name is never
 * counted as clean.
 *
 * Exit 0 when every fleet name was read, 2 when some were not, 1 on a usage
 * error. stderr carries the repo and an HTTP status or error type, never a
 * response body. Issue bodies are never read into the output.
 *
 * GitHub access is REST only, through `gh api` with an argument array and
 * explicit `per_page=100&page=N` paging (never `--paginate`). Tests inject a
 * fake runner: test/test-worker-preflight.js.
 */

const fs = require("node:fs");
const path = require("node:path");
const { execFileSync } = require("node:child_process");

const ROLES = ["maintenance", "loop", "memory"];
const READY = "agent-ready";
const WORKING = "agent-working";
const BLOCKED = "agent-blocked";
const NEEDS_OWNER = "needs-owner";
const HOLD = "on-hold";
const HOOK_PROPOSAL = "hook-proposal";
const HOOK_PROPOSAL_REPO = "adam-s-daniel/skills-evals";
const PER_PAGE = 100;
const MAX_PAGES = 100;

// Title prefixes are lexical tokens (fleet-worker.md, "Three tasks").
const MEMORY_RE = /^Memory promotion \d{4}-\d{2}-\d{2}: /;
const CHECKS_RE = /^Memory promotion \d{4}-\d{2}-\d{2}: \d+ agent-checks/;
const LOOP_TITLE_RE = /^(?:Retire skill|Diagnose|Trace) \S+: /;
const ISSUE_BRANCH_RE = /^agent\/issue-(\d+)-/;

function labelNames(labels) {
  return (labels || []).map((l) => (typeof l === "string" ? l : l.name));
}

const isChecksIssue = (title) => CHECKS_RE.test(title);
const isMemoryIssue = (title) => MEMORY_RE.test(title) && !isChecksIssue(title);

function isLoopIssue(issue) {
  if (LOOP_TITLE_RE.test(issue.title)) return true;
  return issue.repo.toLowerCase() === HOOK_PROPOSAL_REPO && issue.labels.includes(HOOK_PROPOSAL);
}

// Which role owns an `agent-ready` issue; null for the agent-checks issue,
// which the lesson-check pass takes and no role's issue pass does.
function roleOf(issue) {
  if (isChecksIssue(issue.title)) return null;
  if (isMemoryIssue(issue.title)) return "memory";
  if (isLoopIssue(issue)) return "loop";
  return "maintenance";
}

// The issue pass's candidates for a loop or maintenance run.
function issueCandidates(role, issues) {
  return issues.filter((i) => i.labels.includes(READY) && !i.labels.includes(HOLD) && roleOf(i) === role);
}

// The memory role's "Start check": waiting issues and PRs of one repo.
function memoryWaiting(issues, prs) {
  const memory = issues.filter((i) => isMemoryIssue(i.title) && !i.labels.includes(HOLD));
  const waitingIssues = memory.filter((i) =>
    i.labels.includes(READY) || i.labels.includes(WORKING) ||
    (i.labels.includes(BLOCKED) && !i.labels.includes(NEEDS_OWNER)));
  const byNumber = new Map(memory.map((i) => [i.number, i]));
  const waitingPrs = prs.filter((p) => {
    if (p.labels.includes(HOLD)) return false;
    const m = ISSUE_BRANCH_RE.exec(p.branch);
    return Boolean(m) && byNumber.has(Number(m[1]));
  });
  return [...waitingIssues, ...waitingPrs.map((p) => ({ ...p, pr: true }))];
}

function errorBrief(e) {
  return e && e.httpStatus ? `HTTP ${e.httpStatus}` : `${(e && e.name) || "Error"}`;
}

function defaultGh(args) {
  try {
    return execFileSync("gh", args, { encoding: "utf8", stdio: ["ignore", "pipe", "pipe"], maxBuffer: 64 * 1024 * 1024 });
  } catch (e) {
    // Keep only the HTTP status; stderr can carry a response body.
    const m = /HTTP (\d{3})/.exec(String(e.stderr || ""));
    const err = new Error("gh api failed");
    if (m) err.httpStatus = Number(m[1]);
    throw err;
  }
}

function ghJson(gh, apiPath) {
  const out = gh(["api", apiPath]);
  return out.trim() ? JSON.parse(out) : null;
}

function pageAll(gh, base) {
  const rows = [];
  for (let page = 1; page <= MAX_PAGES; page++) {
    const got = ghJson(gh, `${base}${base.includes("?") ? "&" : "?"}per_page=${PER_PAGE}&page=${page}`) || [];
    rows.push(...got);
    if (got.length < PER_PAGE) break;
  }
  return rows;
}

function loadFleet(root) {
  const YAML = require("yaml");
  const doc = YAML.parse(fs.readFileSync(path.join(root, "repos.yml"), "utf8"));
  const fleet = doc && doc.cron_coverage && doc.cron_coverage.fleet;
  if (!Array.isArray(fleet) || !fleet.length) throw new Error("repos.yml has no cron_coverage.fleet");
  return [...new Set(fleet.map((n) => String(n)))];
}

// One-line, control-free title for output.
function oneLine(s) {
  return String(s || "").replace(/[\u0000-\u001f\u007f]+/g, " ").trim();
}

// Resolves each fleet name under every owner, reads each resolved repo, and
// returns {rows, reached, notReached, errors}. errors: [{repo, brief}].
function run({ gh = defaultGh, owners, fleet, role }) {
  const errors = [];
  const rows = [];
  const reached = [];
  const notReached = [];
  const seen = new Set();
  const uniqueOwners = [...new Set(owners)];
  for (const name of fleet) {
    const found = [];
    const nameErrors = [];
    let blocked = false;
    let scoped = false;
    for (const owner of uniqueOwners) {
      try {
        const repo = ghJson(gh, `repos/${owner}/${name}`);
        if (repo && repo.full_name) found.push(repo.full_name);
      } catch (e) {
        nameErrors.push({ repo: `${owner}/${name}`, brief: errorBrief(e) });
        // A 404 under an owner that does not hold the name is normal. A cloud
        // session's GitHub proxy answers 403 for every repo not attached to
        // the session, existing or not, so a 403 counts only when the name
        // resolved under no owner (2026-12-16: every jodidaniel/<name> 403
        // marked all 19 repos NOT REACHED in a Memory promotion run).
        if (e.httpStatus === 403) scoped = true;
        else if (e.httpStatus !== 404) blocked = true;
      }
    }
    if (scoped && found.length === 0) blocked = true;
    let ok = found.length > 0 && !blocked;
    for (const fullName of found) {
      const key = fullName.toLowerCase();
      if (seen.has(key)) continue;
      seen.add(key);
      try {
        const issues = pageAll(gh, `repos/${fullName}/issues?state=open`)
          .filter((i) => !i.pull_request)
          .map((i) => ({ repo: fullName, number: i.number, title: oneLine(i.title), labels: labelNames(i.labels), created: i.created_at || "" }));
        if (role === "memory") {
          const prs = pageAll(gh, `repos/${fullName}/pulls?state=open`).map((p) => ({
            repo: fullName,
            number: p.number,
            title: oneLine(p.title),
            labels: labelNames(p.labels),
            branch: (p.head && p.head.ref) || "",
            created: p.created_at || "",
          }));
          rows.push(...memoryWaiting(issues, prs));
        } else {
          rows.push(...issueCandidates(role, issues));
        }
      } catch (e) {
        errors.push({ repo: fullName, brief: errorBrief(e) });
        ok = false;
      }
    }
    // A normal 404 under the owner that lacks the name is not worth a line.
    if (!ok) errors.push(...nameErrors);
    (ok ? reached : notReached).push(name);
  }
  rows.sort((a, b) => a.created.localeCompare(b.created) || a.repo.localeCompare(b.repo) || a.number - b.number);
  return { rows, reached, notReached, errors };
}

function render(role, result, total) {
  const lines = [];
  const suffix = result.notReached.length ? `; NOT REACHED: ${result.notReached.join(" ")}` : "";
  for (const r of result.rows) lines.push(`${r.repo}#${r.number}${r.pr ? " (PR)" : ""} ${r.title}`);
  if (role === "memory" && !result.rows.length) {
    lines.push(`Memory promotion: nothing waiting (${result.reached.length} of ${total} repos read)${suffix}`);
  } else {
    lines.push(`Repos: reached ${result.reached.length} of ${total}${suffix}`);
  }
  return lines.join("\n") + "\n";
}

function parseArgs(argv, env) {
  const opts = { role: null, now: null, owners: (env.SYNC_OWNERS || "").split(/\s+/).filter(Boolean) };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === "--role") opts.role = argv[++i];
    else if (a === "--now") opts.now = argv[++i];
    else if (a === "--owners") opts.owners = String(argv[++i] || "").split(/\s+/).filter(Boolean);
    else throw new Error(`unknown argument ${a}`);
  }
  if (!ROLES.includes(opts.role)) throw new Error(`--role must be one of ${ROLES.join("|")}`);
  if (!opts.owners.length) throw new Error("no owners: set SYNC_OWNERS or pass --owners");
  const now = opts.now ? new Date(opts.now) : new Date();
  if (Number.isNaN(now.getTime())) throw new Error("--now is not a date");
  opts.now = now;
  return opts;
}

// The whole CLI with its inputs injected; returns the exit code. `out` and
// `err` are line sinks (default: the process streams).
function cli({ argv, env, gh = defaultGh, fleet = null, out = (t) => process.stdout.write(t), err = (t) => process.stderr.write(t + "\n") }) {
  let opts;
  try {
    opts = parseArgs(argv, env);
  } catch (e) {
    err(`worker-preflight: ${e.message}`);
    return 1;
  }
  try {
    const names = fleet || loadFleet(path.join(__dirname, ".."));
    const result = run({ gh, owners: opts.owners, fleet: names, role: opts.role });
    out(render(opts.role, result, names.length));
    for (const e of result.errors) err(`worker-preflight: ${e.repo}: ${e.brief}`);
    return result.notReached.length ? 2 : 0;
  } catch (e) {
    if (e && e.code === "MODULE_NOT_FOUND") {
      err("worker-preflight: failed (a dependency is not installed: run `npm ci` in this repo's checkout, then rerun)");
    } else {
      err(`worker-preflight: failed (${errorBrief(e)})`);
    }
    return 1;
  }
}

module.exports = { cli, roleOf, issueCandidates, memoryWaiting, run, render, parseArgs, errorBrief };

if (require.main === module) process.exitCode = cli({ argv: process.argv.slice(2), env: process.env });
