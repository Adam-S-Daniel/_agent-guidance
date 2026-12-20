#!/usr/bin/env node
"use strict";
/*
 * dependabot-sweep-fire.js — start a fleet repo's Dependabot auto-merge sweep
 * only on a day that repo has an open Dependabot pull request. The decision
 * record is
 * docs/decisions/0057-the-dependabot-sweep-runs-where-a-pull-request-is-open.md.
 *
 * THE PROBLEM. The sweep (templates/dependabot-auto-merge/) ran in every
 * fleet repo every day. GitHub bills a job by the whole minute, a private
 * repo's minutes count against the monthly cap (docs/actions-minutes-cap.md),
 * and on most days a repo has no Dependabot pull request, so most of those
 * runs bought nothing.
 *
 * THE REMEDY. Look first, from a repo whose minutes are free. This script
 * runs in _agent-guidance, a public repo. For every non-fork, non-archived
 * repo under each owner it:
 *   1. lists the open pull requests and keeps those by `dependabot[bot]`;
 *   2. if there is one, reads the repo's
 *      .github/workflows/dependabot-auto-merge.yml on its default branch and
 *      checks that it listens for the `dependabot-auto-merge-sweep`
 *      repository_dispatch event (the delivered template does; a repo with
 *      an older copy, or with its own merge path, does not);
 *   3. if it listens, sends that event, which starts the sweep there.
 * The sweep itself is unchanged and decides everything about merging. This
 * script never reads a check, never merges and never comments.
 *
 * WHY repository_dispatch. Sending one needs "Contents: write", which the
 * agents-md-sync App already holds for the sync. A workflow_dispatch needs
 * "Actions: write", which it does not hold (ADR 0014 lists what it holds).
 * dependabot-sweep-fire.yml mints its tokens with contents: write and
 * pull-requests: read and nothing else.
 *
 * IN DOUBT, FIRE. A sweep that finds nothing costs one minute; a sweep that
 * never starts strands a pull request. So when the pull request list cannot
 * be read (or is too long to finish reading) and the repo's sweep listens,
 * the event is sent anyway, and the run still ends red so the gap is seen.
 * The weekly run the fleet's workflow scheduler starts in every repo
 * (.github/scheduler.d/dependabot-auto-merge.yml there) covers a day this
 * script does not run at all.
 *
 * WHAT IT PRINTS. This runs in a public repo, so its log is public. A private
 * repo is counted and never named, and no API response body is printed for
 * any repo: an error is the action that failed plus the HTTP status.
 * --reveal-private is for a terminal, never for the workflow.
 *
 * Exit codes:
 *   0 — every owner was listed and every repo was read; each repo that
 *       needed the event got it (or would have, under --dry-run).
 *   1 — an owner could not be listed (or, with --require-owner-tokens, had
 *       no token), a repo could not be read, or an event could not be sent.
 *       The other repos are still handled first.
 *   2 — could not run at all: no owners, or an unknown flag.
 *
 * Usage:
 *   SYNC_OWNERS="Adam-S-Daniel jodidaniel" node scripts/dependabot-sweep-fire.js --dry-run
 *   node scripts/dependabot-sweep-fire.js --owners "Adam-S-Daniel jodidaniel" --require-owner-tokens
 */
const { execFileSync } = require("node:child_process");
const YAML = require("yaml");

// ── Constants ──────────────────────────────────────────────────────────────
// The event the delivered sweep listens for. The template's
// `on.repository_dispatch.types` names the same string, and a test holds the
// two together.
const EVENT_TYPE = "dependabot-auto-merge-sweep";
const SWEEP_WORKFLOW_PATH = ".github/workflows/dependabot-auto-merge.yml";
const DEPENDABOT_LOGIN = "dependabot[bot]";
const PER_PAGE = 100;
const MAX_PAGES = 10; // 1,000 open pull requests; past that the answer is "unknown"

// ── Errors ─────────────────────────────────────────────────────────────────

// Thrown on any non-zero `gh` exit. `status` is the HTTP status parsed from
// stderr, or null. `message` is the last stderr line only: gh writes the
// error BODY to stdout, and that never reaches a log line here.
class ApiError extends Error {
  constructor(message, status) {
    super(message);
    this.name = "ApiError";
    this.status = status === undefined ? null : status;
  }
}

// The action that failed and the HTTP status, nothing else: safe for a public
// log whatever repo it is about.
function describeFailure(action, err) {
  const status = err instanceof ApiError && err.status ? ` (HTTP ${err.status})` : "";
  return `${action} failed${status}`;
}

// ── Tokens ─────────────────────────────────────────────────────────────────

function ownerTokenEnvName(owner) {
  return "GH_TOKEN_" + owner.toUpperCase().replace(/[-.]/g, "_");
}

// That owner's minted token when one is set; otherwise the child inherits
// `env` unchanged (a developer's own `gh auth login`).
function envForOwner(owner, env) {
  const token = env[ownerTokenEnvName(owner)];
  return token ? { ...env, GH_TOKEN: token } : env;
}

// ── gh plumbing (the only impure layer) ────────────────────────────────────

function execGh(args, env) {
  try {
    return execFileSync("gh", args, {
      encoding: "utf8",
      stdio: ["ignore", "pipe", "pipe"],
      maxBuffer: 64 * 1024 * 1024,
      env,
    });
  } catch (e) {
    const stderr = (e.stderr || "").toString();
    const lines = stderr.split("\n").map((l) => l.trim()).filter(Boolean);
    const last = lines.length ? lines[lines.length - 1] : "gh printed no error output";
    const m = /HTTP (\d{3})/.exec(stderr);
    throw new ApiError(last, m ? Number(m[1]) : null);
  }
}

function buildApi(env) {
  const call = (owner, args) => execGh(args, envForOwner(owner, env));
  const getJson = (owner, args) => JSON.parse(call(owner, args));
  return {
    listRepos(owner) {
      const rows = getJson(owner, [
        "repo", "list", owner,
        "--source", "--no-archived", "--limit", "1000",
        "--json", "nameWithOwner,isPrivate,defaultBranchRef",
      ]);
      return rows.map((r) => ({
        repo: r.nameWithOwner,
        private: Boolean(r.isPrivate),
        defaultBranch: (r.defaultBranchRef && r.defaultBranchRef.name) || null,
      }));
    },
    openPullsPage(owner, repo, page) {
      return getJson(owner, ["api", `repos/${repo}/pulls?state=open&per_page=${PER_PAGE}&page=${page}`]);
    },
    getContent(owner, repo, filePath, ref) {
      return getJson(owner, ["api", `repos/${repo}/contents/${filePath}?ref=${encodeURIComponent(ref)}`]);
    },
    // POST /repos/{owner}/{repo}/dispatches answers 204 with no body. No
    // client_payload is sent: the sweep reads nothing from the event.
    dispatch(owner, repo, eventType) {
      call(owner, ["api", "-X", "POST", `repos/${repo}/dispatches`, "-f", `event_type=${eventType}`]);
    },
  };
}

// ── Pure helpers ───────────────────────────────────────────────────────────

// Does this workflow text name EVENT_TYPE under on.repository_dispatch.types?
// A real YAML parse, never a line scan. A workflow that takes EVERY
// repository_dispatch (no `types`) does not count: only a file that names
// this event has asked for it. Unparseable text is "no".
function listensForFire(workflowText) {
  let doc;
  try {
    doc = YAML.parse(String(workflowText));
  } catch {
    return false;
  }
  if (!doc || typeof doc !== "object" || Array.isArray(doc)) return false;
  // `on:` is the string key "on" under YAML 1.2 and boolean true under 1.1.
  const on = Object.prototype.hasOwnProperty.call(doc, "on") ? doc.on : doc.true;
  if (!on || typeof on !== "object" || Array.isArray(on)) return false;
  const trigger = on.repository_dispatch;
  if (!trigger || typeof trigger !== "object" || Array.isArray(trigger)) return false;
  const types = Array.isArray(trigger.types) ? trigger.types : [trigger.types];
  return types.includes(EVENT_TYPE);
}

function dependabotPulls(pulls) {
  return (Array.isArray(pulls) ? pulls : []).filter(
    (p) => p && p.user && p.user.login === DEPENDABOT_LOGIN,
  );
}

// openDependabotPulls — { state: "open" | "none" | "unknown", count, problem }.
// "unknown" is a list that could not be read (problem names the failure) or
// one still full at MAX_PAGES with no Dependabot pull request seen so far.
function openDependabotPulls(owner, repo, api) {
  let count = 0;
  for (let page = 1; page <= MAX_PAGES; page++) {
    let rows;
    try {
      rows = api.openPullsPage(owner, repo, page);
    } catch (e) {
      return { state: "unknown", count, problem: describeFailure("listing the open pull requests", e) };
    }
    if (!Array.isArray(rows)) {
      return { state: "unknown", count, problem: "listing the open pull requests answered something that is not a list" };
    }
    count += dependabotPulls(rows).length;
    if (rows.length < PER_PAGE) return { state: count > 0 ? "open" : "none", count, problem: null };
  }
  if (count > 0) return { state: "open", count, problem: null };
  return { state: "unknown", count, problem: `more than ${MAX_PAGES * PER_PAGE} open pull requests, so the list was not read to its end` };
}

// The sweep workflow's text on the default branch, or null when the repo has
// none (HTTP 404). Any other failure throws.
function sweepWorkflowText(target, api) {
  let content;
  try {
    content = api.getContent(target.owner, target.repo, SWEEP_WORKFLOW_PATH, target.defaultBranch);
  } catch (e) {
    if (e instanceof ApiError && e.status === 404) return null;
    throw e;
  }
  if (!content || typeof content.content !== "string" || content.encoding !== "base64") {
    throw new ApiError("the contents API answered without base64 file content", null);
  }
  return Buffer.from(content.content, "base64").toString("utf8");
}

// assessRepo — decide and act for one repo. Returns
//   { repo, private, outcome, count, problems: [] }
// outcome:
//   no-pull        no open Dependabot pull request; nothing is sent
//   no-workflow    one is open, but the repo has no sweep workflow
//   not-listening  one is open, but the sweep there does not name the event
//                  (an older copy on its own schedule, or its own merge path)
//   fired          the event was sent
//   would-fire     --dry-run: it would have been
//   failed         the workflow could not be read, or the event not sent
// `problems` holds every read or send that failed, in public-safe words; a
// repo can be `fired` and still carry one (IN DOUBT, FIRE in the header).
function assessRepo(target, api, { dryRun } = {}) {
  const result = { repo: target.repo, private: Boolean(target.private), outcome: "no-pull", count: 0, problems: [] };
  if (!target.defaultBranch) {
    // An empty repo: no branch, so no workflow and no pull request.
    return result;
  }
  const pulls = openDependabotPulls(target.owner, target.repo, api);
  result.count = pulls.count;
  if (pulls.problem) result.problems.push(pulls.problem);
  if (pulls.state === "none") return result;

  let text;
  try {
    text = sweepWorkflowText(target, api);
  } catch (e) {
    result.outcome = "failed";
    result.problems.push(describeFailure("reading the sweep workflow", e));
    return result;
  }
  if (text === null) {
    result.outcome = "no-workflow";
    return result;
  }
  if (!listensForFire(text)) {
    result.outcome = "not-listening";
    return result;
  }
  if (dryRun) {
    result.outcome = "would-fire";
    return result;
  }
  try {
    api.dispatch(target.owner, target.repo, EVENT_TYPE);
    result.outcome = "fired";
  } catch (e) {
    result.outcome = "failed";
    result.problems.push(describeFailure("sending the repository_dispatch event", e));
  }
  return result;
}

const OUTCOME_TEXT = {
  "no-pull": "no open Dependabot pull request",
  "no-workflow": "a Dependabot pull request is open, but there is no sweep workflow to start",
  "not-listening": "a Dependabot pull request is open, but its sweep does not listen for the event (it keeps its own schedule or merge path)",
  fired: "sweep started",
  "would-fire": "sweep would be started (dry run)",
  failed: "FAILED",
};

// The one line a repo gets in the log, or null for a private repo (counted in
// the summary instead). Every per-repo line goes through here, which is what
// keeps a private repo's name out of a public log.
function logLine(result, { revealPrivate } = {}) {
  if (result.private && !revealPrivate) return null;
  const parts = [`${result.repo}: ${OUTCOME_TEXT[result.outcome]}`];
  if (result.count > 0) parts.push(`open Dependabot pull requests: ${result.count}`);
  if (result.problems.length) parts.push(`problems: ${result.problems.join("; ")}`);
  return parts.join(" — ");
}

function summaryLine(results) {
  const n = (pred) => results.filter(pred).length;
  const split = (outcome) => {
    const all = n((r) => r.outcome === outcome);
    const priv = n((r) => r.outcome === outcome && r.private);
    return `${all} (${priv} private)`;
  };
  return [
    `Summary: ${results.length} repo(s) read (${n((r) => r.private)} private)`,
    `sweep started ${split("fired")}`,
    `would be started ${split("would-fire")}`,
    `no open Dependabot pull request ${split("no-pull")}`,
    `not listening ${split("not-listening")}`,
    `no sweep workflow ${split("no-workflow")}`,
    `failed ${split("failed")}`,
    `repos with a problem ${n((r) => r.problems.length > 0)}`,
  ].join("; ");
}

// ── runFire ────────────────────────────────────────────────────────────────

function runFire({ owners, api, dryRun, revealPrivate, requireOwnerTokens, env, out }) {
  const output = out || console.log;
  const ownerFailures = [];
  const results = [];

  for (const owner of owners) {
    if (requireOwnerTokens && !env[ownerTokenEnvName(owner)]) {
      const msg = `${owner}: no installation token (env ${ownerTokenEnvName(owner)} is empty), so none of its repos was looked at`;
      output(`::error::${msg}`);
      ownerFailures.push({ owner, reason: msg });
      continue;
    }
    let repos;
    try {
      repos = api.listRepos(owner);
    } catch (e) {
      const msg = `${owner}: ${describeFailure("listing its repositories", e)}, so none of its repos was looked at`;
      output(`::error::${msg}`);
      ownerFailures.push({ owner, reason: msg });
      continue;
    }
    for (const r of repos) {
      const result = assessRepo({ ...r, owner }, api, { dryRun });
      results.push(result);
      const line = logLine(result, { revealPrivate });
      if (line !== null) output(result.problems.length ? `::error::${line}` : line);
    }
  }

  const hiddenProblems = results.filter((r) => r.private && !revealPrivate && r.problems.length > 0);
  if (hiddenProblems.length) {
    // Named by count and by the public-safe problem text only.
    const kinds = [...new Set(hiddenProblems.flatMap((r) => r.problems))].sort();
    output(`::error::${hiddenProblems.length} private repo(s) had a problem: ${kinds.join("; ")}`);
  }
  output(summaryLine(results));

  const failed = ownerFailures.length > 0 || results.some((r) => r.problems.length > 0);
  return { exitCode: failed ? 1 : 0, results, ownerFailures };
}

// ── CLI ────────────────────────────────────────────────────────────────────

function parseArgs(argv, env) {
  const flags = {
    dryRun: false,
    revealPrivate: false,
    requireOwnerTokens: false,
    owners: (env.SYNC_OWNERS || "").split(/\s+/).filter(Boolean),
    unknown: null,
  };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === "--dry-run") { flags.dryRun = true; continue; }
    if (a === "--reveal-private") { flags.revealPrivate = true; continue; }
    if (a === "--require-owner-tokens") { flags.requireOwnerTokens = true; continue; }
    if (a === "--owners") { flags.owners = (argv[++i] || "").split(/\s+/).filter(Boolean); continue; }
    flags.unknown = a;
    break;
  }
  return flags;
}

function main() {
  const flags = parseArgs(process.argv.slice(2), process.env);
  if (flags.unknown !== null) {
    console.error(`dependabot-sweep-fire: unknown flag ${flags.unknown}`);
    process.exit(2);
  }
  if (!flags.owners.length) {
    console.error('dependabot-sweep-fire: no owners — set SYNC_OWNERS or pass --owners "<space separated>"');
    process.exit(2);
  }
  const result = runFire({
    owners: flags.owners,
    api: buildApi(process.env),
    dryRun: flags.dryRun,
    revealPrivate: flags.revealPrivate,
    requireOwnerTokens: flags.requireOwnerTokens,
    env: process.env,
    out: console.log,
  });
  process.exit(result.exitCode);
}

if (require.main === module) {
  main();
}

module.exports = {
  EVENT_TYPE, SWEEP_WORKFLOW_PATH, DEPENDABOT_LOGIN, PER_PAGE, MAX_PAGES,
  ApiError, describeFailure, ownerTokenEnvName, envForOwner,
  listensForFire, dependabotPulls, openDependabotPulls, sweepWorkflowText,
  assessRepo, logLine, summaryLine, runFire, parseArgs,
};
