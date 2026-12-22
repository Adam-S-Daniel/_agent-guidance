#!/usr/bin/env node
"use strict";
/**
 * actions-minutes.js — month-to-date and projected GitHub Actions minutes for
 * the whole fleet, against the owner's standing cap
 * (scripts/actions-minutes-cap.yml, docs/actions-minutes-cap.md).
 *
 * Billed minutes are jobs in PRIVATE repos on GitHub-hosted runners, each
 * job's duration rounded up to the whole minute, times the OS multiplier.
 * Public-repo minutes are free: reported raw (rounded up, no multiplier),
 * never counted against the cap. A `self-hosted` job counts 0.
 *
 * Usage:
 *   node scripts/actions-minutes.js [--repos owner/name,...] [--json]
 *        [--now <ISO instant>] [--config <file>]
 * Tokens come from GH_TOKEN_ADAM_S_DANIEL / GH_TOKEN_JODIDANIEL (an owner's
 * name upper-cased, non-alphanumerics as _), else GH_TOKEN. Without --repos
 * each owner's installation repositories are enumerated (forks and archived
 * repos skipped); with it only the named repos are read.
 *
 * Exit codes: 0 under the warn line; 1 OVER CAP (actual or projected billed
 * minutes above the cap); 2 INCOMPLETE (a private repo could not be read, so
 * the total is a floor, not a result); 3 NEAR CAP (projected above
 * warn_at * cap); 4 OVER CAP and INCOMPLETE (over even without the repos that
 * could not be read). Precedence: 4, 1, 2, 3.
 *
 * This repo is public: output names an owner and an HTTP status for a read
 * failure, never a private repo, and gives private repos as totals only.
 */

const fs = require("node:fs");
const path = require("node:path");
const YAML = require("yaml");

const DEFAULT_CONFIG = path.join(__dirname, "actions-minutes-cap.yml");
const OWNERS = ["Adam-S-Daniel", "jodidaniel"];
const KEYS = ["monthly_billed_minutes_cap", "warn_at", "min_projection_days", "multipliers"];
const MS_PER_DAY = 86400000;
const JOB_FETCH_BATCH = 8; // runs whose jobs are fetched at once
const RUNS_CAP = 1000; // the runs list API returns at most this many per query

/** Validate a parsed config document. Throws on anything unexpected. */
function checkConfig(doc) {
  if (doc === null || typeof doc !== "object" || Array.isArray(doc)) throw new Error("config is not a mapping");
  const extra = Object.keys(doc).filter((k) => !KEYS.includes(k));
  const missing = KEYS.filter((k) => !(k in doc));
  if (extra.length || missing.length) {
    throw new Error(`config keys wrong (extra: ${extra.join(",") || "none"}; missing: ${missing.join(",") || "none"})`);
  }
  if (!Number.isInteger(doc.monthly_billed_minutes_cap) || doc.monthly_billed_minutes_cap <= 0) {
    throw new Error("monthly_billed_minutes_cap must be a positive integer");
  }
  if (typeof doc.warn_at !== "number" || !(doc.warn_at > 0 && doc.warn_at < 1)) throw new Error("warn_at must be above 0 and below 1");
  if (typeof doc.min_projection_days !== "number" || !(doc.min_projection_days > 0)) throw new Error("min_projection_days must be positive");
  const m = doc.multipliers;
  if (!m || typeof m !== "object" || ["linux", "windows", "macos"].some((k) => !(m[k] > 0))) {
    throw new Error("multipliers needs positive linux, windows and macos");
  }
  return doc;
}

function loadConfig(file = DEFAULT_CONFIG) {
  return checkConfig(YAML.parse(fs.readFileSync(file, "utf8")));
}

/** Whole minutes, rounded up; a missing or non-positive duration is 0. */
function roundUpMinutes(seconds) {
  if (!Number.isFinite(seconds) || seconds <= 0) return 0;
  return Math.ceil(seconds / 60);
}

/** "self-hosted" (0), or the multiplier for the runner OS named in labels. */
function multiplierForLabels(labels, multipliers) {
  const l = (labels || []).map((x) => String(x).toLowerCase());
  if (l.includes("self-hosted")) return 0;
  if (l.some((x) => x.startsWith("macos"))) return multipliers.macos;
  if (l.some((x) => x.startsWith("windows"))) return multipliers.windows;
  return multipliers.linux;
}

/** Whole minutes a job ran: an unfinished job runs to `now`, one that never started is 0. */
function jobMinutes(job, now) {
  if (!job || !job.started_at) return 0;
  const start = Date.parse(job.started_at);
  const end = job.completed_at ? Date.parse(job.completed_at) : now.getTime();
  return roundUpMinutes((end - start) / 1000);
}

/** UTC calendar month holding `now`: start, end (exclusive), elapsed share, YYYY-MM-01. */
function monthBounds(now) {
  const y = now.getUTCFullYear();
  const mo = now.getUTCMonth();
  const start = new Date(Date.UTC(y, mo, 1));
  const end = new Date(Date.UTC(y, mo + 1, 1));
  const days = (end - start) / MS_PER_DAY;
  return {
    start,
    end,
    days,
    elapsed: (now - start) / (end - start),
    firstDay: start.toISOString().slice(0, 10),
  };
}

/** Month-to-date scaled to the whole month; the elapsed share never counts for less than minDays. */
function projectMonthEnd(mtd, bounds, minDays) {
  const share = Math.max(bounds.elapsed, minDays / bounds.days);
  return share >= 1 ? mtd : mtd / share;
}

/** The verdict and exit code for a result (see the header for the precedence). */
function classify({ billed, projected, incomplete }, cfg) {
  const cap = cfg.monthly_billed_minutes_cap;
  if (billed > cap || projected > cap) return { label: "OVER CAP", code: incomplete ? 4 : 1 };
  if (incomplete) return { label: "INCOMPLETE", code: 2 };
  if (projected > cfg.warn_at * cap) return { label: "NEAR CAP", code: 3 };
  return { label: "OK", code: 0 };
}

function tokenFor(owner, env) {
  const specific = env["GH_TOKEN_" + owner.toUpperCase().replace(/[^A-Z0-9]/g, "_")];
  if (specific) return { token: specific, scoped: true };
  return { token: env.GH_TOKEN || "", scoped: false };
}

/** GET against api.github.com. Resolves {status, body}; never rejects on HTTP errors. */
async function githubGet(token, apiPath) {
  let res;
  try {
    res = await fetch("https://api.github.com" + apiPath, {
      headers: {
        Accept: "application/vnd.github+json",
        "X-GitHub-Api-Version": "2022-11-28",
        "User-Agent": "fleet-actions-minutes",
        ...(token ? { Authorization: `Bearer ${token}` } : {}),
      },
    });
  } catch {
    return { status: 0, body: null };
  }
  let body = null;
  try {
    body = await res.json();
  } catch {
    body = null;
  }
  return { status: res.status, body };
}

/** Every item of a paged list, page by page (never `--paginate`). Returns {status, items}. */
async function listAll(api, token, base, pick) {
  const items = [];
  for (let page = 1; ; page++) {
    const sep = base.includes("?") ? "&" : "?";
    const { status, body } = await api(token, `${base}${sep}per_page=100&page=${page}`);
    if (status !== 200) return { status, items };
    const got = pick(body) || [];
    items.push(...got);
    if (got.length < 100) return { status: 200, items };
  }
}

/**
 * Read one repo's runs and jobs. Returns {status, billed, raw, truncated}.
 * `billed` applies the OS multiplier; `raw` is rounded-up minutes at 1x.
 */
/** Each UTC date of the month from its first day through `now`, as YYYY-MM-DD. */
function monthDays(bounds, now) {
  const out = [];
  for (let t = bounds.start.getTime(); t <= now.getTime() && t < bounds.end.getTime(); t += MS_PER_DAY) {
    out.push(new Date(t).toISOString().slice(0, 10));
  }
  return out;
}

/**
 * Read one private repo's runs and jobs. Returns {status, billed, raw, truncated}.
 * `billed` applies the OS multiplier; `raw` is rounded-up minutes at 1x.
 * Runs are listed one UTC day at a time: the list API stops at RUNS_CAP per
 * query, which a busy repo passes within a month but not within a day.
 */
async function readRepo(api, token, fullName, bounds, cfg, now) {
  const items = [];
  let truncated = false;
  for (const day of monthDays(bounds, now)) {
    const runs = await listAll(api, token, `/repos/${fullName}/actions/runs?created=${day}`, (b) => b && b.workflow_runs);
    if (runs.status !== 200) return { status: runs.status, billed: 0, raw: 0, truncated: false };
    if (runs.items.length >= RUNS_CAP) truncated = true;
    items.push(...runs.items);
  }
  let billed = 0;
  let raw = 0;
  for (let i = 0; i < items.length; i += JOB_FETCH_BATCH) {
    const batch = await Promise.all(
      items.slice(i, i + JOB_FETCH_BATCH).map((run) =>
        listAll(api, token, `/repos/${fullName}/actions/runs/${run.id}/jobs?filter=all`, (b) => b && b.jobs)),
    );
    for (const jobs of batch) {
      if (jobs.status !== 200) return { status: jobs.status, billed: 0, raw: 0, truncated: false };
      for (const job of jobs.items) {
        const mult = multiplierForLabels(job.labels, cfg.multipliers);
        if (mult === 0) continue;
        const mins = jobMinutes(job, now);
        raw += mins;
        billed += mins * mult;
      }
    }
  }
  return { status: 200, billed, raw, truncated };
}

/**
 * A filtered runs listing stops counting at this value: four repos showed
 * exactly 2500 in the 2026-12-19 report. A count at or above it is a floor.
 */
const RUN_COUNT_CEILING = 2500;

/**
 * A public repo's run count for the month: one call, from total_count. Its
 * minutes are free, and reading every job of a repo with thousands of runs a
 * day would spend the token's rate limit before the private repos are read.
 */
async function countRuns(api, token, fullName, bounds) {
  const { status, body } = await api(token, `/repos/${fullName}/actions/runs?created=%3E%3D${bounds.firstDay}&per_page=1`);
  if (status !== 200 || !body || typeof body.total_count !== "number") return { status: status === 200 ? 0 : status, runs: 0 };
  return { status: 200, runs: body.total_count, atLeast: body.total_count >= RUN_COUNT_CEILING };
}

/** The repos to read: [{owner, full, private}], plus read failures per owner. */
async function enumerate({ api, env, repos }) {
  const targets = [];
  const failures = []; // {owner, status}
  if (repos && repos.length) {
    for (const full of repos) {
      const owner = full.split("/")[0];
      const { token } = tokenFor(owner, env);
      const { status, body } = await api(token, `/repos/${full}`);
      if (status === 200 && body) targets.push({ owner, full, private: Boolean(body.private), token });
      else failures.push({ owner, status });
    }
    return { targets, failures };
  }
  for (const owner of OWNERS) {
    const { token, scoped } = tokenFor(owner, env);
    if (!scoped) {
      // A fallback token (the workflow's own) lists public repos only: the
      // private ones would be silently missing, so the owner counts as unread.
      failures.push({ owner, status: 0 });
      continue;
    }
    const list = await listAll(api, token, "/installation/repositories", (b) => b && b.repositories);
    if (list.status !== 200) {
      failures.push({ owner, status: list.status });
      continue;
    }
    for (const r of list.items) {
      if (r.fork || r.archived) continue;
      if (r.owner && r.owner.login && r.owner.login.toLowerCase() !== owner.toLowerCase()) continue;
      targets.push({ owner, full: r.full_name, private: Boolean(r.private), token });
    }
  }
  return { targets, failures };
}

/** Measure the fleet. `api(token, path)` is injected so tests never touch the network. */
async function measure({ api, env, repos, now, cfg }) {
  const bounds = monthBounds(now);
  const { targets, failures } = await enumerate({ api, env, repos });
  const result = { privateRepos: 0, billed: 0, publicRuns: 0, publicRunsAtLeast: false, publicTop: [], publicUnread: 0, failures: [...failures], truncated: false };
  const publicRepos = [];
  // Private repos first: they are the cap, and nothing public may starve them.
  const ordered = [...targets.filter((t) => t.private), ...targets.filter((t) => !t.private)];
  for (const t of ordered) {
    if (!t.private) {
      const c = await countRuns(api, t.token, t.full, bounds);
      if (c.status !== 200) result.publicUnread++;
      else {
        result.publicRuns += c.runs;
        if (c.atLeast) result.publicRunsAtLeast = true;
        publicRepos.push({ repo: t.full, runs: c.runs, atLeast: c.atLeast });
      }
      continue;
    }
    const r = await readRepo(api, t.token, t.full, bounds, cfg, now);
    if (r.status !== 200) {
      result.failures.push({ owner: t.owner, status: r.status });
      continue;
    }
    if (r.truncated) result.truncated = true;
    result.privateRepos++;
    result.billed += r.billed;
  }
  publicRepos.sort((a, b) => b.runs - a.runs || a.repo.localeCompare(b.repo));
  result.publicTop = publicRepos.slice(0, 10);
  result.bounds = bounds;
  result.projected = projectMonthEnd(result.billed, bounds, cfg.min_projection_days);
  result.incomplete = result.failures.length > 0 || result.truncated;
  result.verdict = classify(result, cfg);
  return result;
}

const fmt = (n) => (Number.isInteger(n) ? String(n) : n.toFixed(1));

/** Markdown for the step summary and the issue body. Private repos: totals only. */
function renderMarkdown(r, cfg) {
  const cap = cfg.monthly_billed_minutes_cap;
  const lines = [
    `## Fleet Actions minutes, ${r.bounds.firstDay.slice(0, 7)} (UTC)`,
    "",
    `**${r.verdict.label}**`,
    "",
    "| Private repos (billed) | |",
    "| --- | --- |",
    `| Private repos read | ${r.privateRepos} |`,
    `| Billed minutes, month to date | ${fmt(r.billed)} |`,
    `| Projected month end | ${fmt(r.projected)} |`,
    `| Cap | ${cap} |`,
    `| Projected, percent of cap | ${fmt((r.projected / cap) * 100)}% |`,
    `| Actual, percent of cap | ${fmt((r.billed / cap) * 100)}% |`,
    "",
  ];
  if (r.failures.length) {
    lines.push("Not read (the total above is a floor, not a result):", "");
    const seen = new Map();
    for (const f of r.failures) {
      const k = `${f.owner}|${f.status}`;
      seen.set(k, (seen.get(k) || 0) + 1);
    }
    for (const [k, n] of seen) {
      const [owner, status] = k.split("|");
      lines.push(`- OWNER ${owner}: ${status === "0" ? "no owner-scoped token or no response" : "HTTP " + status} (${n} read${n > 1 ? "s" : ""})`);
    }
    lines.push("");
  }
  if (r.truncated) lines.push("A private repo hit the runs list limit on one day; its minutes are a floor.", "");
  const total = r.publicRunsAtLeast ? `at least ${r.publicRuns}` : String(r.publicRuns);
  lines.push(`Public repos (free, informational only, not counted against the cap): ${total} runs this month.`, "");
  if (r.publicTop.length) {
    lines.push("| Public repo | Runs |", "| --- | --- |");
    for (const p of r.publicTop) lines.push(`| ${p.repo} | ${p.atLeast ? `${p.runs} or more` : p.runs} |`);
    lines.push("");
  }
  if (r.publicRunsAtLeast) lines.push(`A count of ${RUN_COUNT_CEILING} or more is a floor: the runs listing stops counting there.`, "");
  if (r.publicUnread) lines.push(`${r.publicUnread} public repo(s) could not be read.`, "");
  return lines.join("\n");
}

function parseArgs(argv) {
  const out = { repos: [], json: false, now: null, config: DEFAULT_CONFIG };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === "--json") out.json = true;
    else if (a === "--repos") out.repos = (argv[++i] || "").split(",").map((s) => s.trim()).filter(Boolean);
    else if (a === "--now") out.now = argv[++i];
    else if (a === "--config") out.config = argv[++i];
    else throw new Error(`unknown argument ${a}`);
  }
  for (const r of out.repos) if (!/^[\w.-]+\/[\w.-]+$/.test(r)) throw new Error("--repos takes owner/name,owner/name");
  return out;
}

async function main(argv, env, api) {
  const args = parseArgs(argv);
  const cfg = loadConfig(args.config);
  const now = args.now ? new Date(args.now) : new Date();
  if (Number.isNaN(now.getTime())) throw new Error("--now is not an ISO instant");
  const r = await measure({ api, env, repos: args.repos, now, cfg });
  if (args.json) {
    const { bounds, ...rest } = r;
    process.stdout.write(JSON.stringify({ month: bounds.firstDay.slice(0, 7), cap: cfg.monthly_billed_minutes_cap, ...rest }, null, 2) + "\n");
  } else {
    process.stdout.write(renderMarkdown(r, cfg) + "\n");
  }
  if (r.verdict.code !== 0) process.stderr.write(`${r.verdict.label}\n`);
  return r.verdict.code;
}

module.exports = {
  checkConfig, loadConfig, roundUpMinutes, multiplierForLabels, jobMinutes, monthBounds,
  projectMonthEnd, classify, tokenFor, listAll, readRepo, measure, renderMarkdown, parseArgs, main,
};

if (require.main === module) {
  main(process.argv.slice(2), process.env, githubGet).then(
    (code) => process.exit(code),
    (err) => { process.stderr.write(`error: ${err.message}\n`); process.exit(64); },
  );
}
