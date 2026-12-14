// No `run:` block in this repo's workflows, or in the workflow templates it
// delivers, holds a `${{ }}` expression. GitHub renders an expression into
// the script before the shell sees it and echoes the rendered command to the
// log, so an input or event field there is both an injection path and a
// leak. Pass the value through the step's `env:` and read the variable.
"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const YAML = require("yaml");

const ROOT = path.join(__dirname, "..");

function workflowFiles() {
  const dir = path.join(ROOT, ".github", "workflows");
  const own = fs.readdirSync(dir).filter((n) => /\.ya?ml$/.test(n)).map((n) => path.join(dir, n));
  const tpl = path.join(ROOT, "templates");
  const delivered = [];
  for (const d of fs.readdirSync(tpl)) {
    const sub = path.join(tpl, d);
    if (!fs.statSync(sub).isDirectory()) continue;
    for (const n of fs.readdirSync(sub)) {
      if (!/\.ya?ml$/.test(n)) continue;
      const doc = YAML.parse(fs.readFileSync(path.join(sub, n), "utf8"));
      if (doc && doc.jobs) delivered.push(path.join(sub, n));
    }
  }
  return [...own, ...delivered].sort();
}

function expressionsInRun(file) {
  const doc = YAML.parse(fs.readFileSync(file, "utf8"));
  const hits = [];
  for (const [id, job] of Object.entries((doc && doc.jobs) || {})) {
    (job.steps || []).forEach((step, i) => {
      if (typeof step.run !== "string") return;
      for (const m of step.run.match(/\$\{\{[\s\S]*?\}\}/g) || []) {
        hits.push(`${path.relative(ROOT, file)} job ${id} step ${step.name || step.id || i + 1}: ${m}`);
      }
    });
  }
  return hits;
}

test("the scan reads this repo's workflows and the delivered templates", () => {
  const files = workflowFiles().map((f) => path.relative(ROOT, f));
  assert.ok(files.includes(path.join(".github", "workflows", "sync.yml")));
  assert.ok(files.includes(path.join("templates", "agent-checks", "agent-checks.yml")));
});

test("the scan finds an expression inside a run block", () => {
  const tmp = fs.mkdtempSync(path.join(require("node:os").tmpdir(), "run-expr-"));
  const f = path.join(tmp, "bad.yml");
  fs.writeFileSync(f, 'on: workflow_dispatch\njobs:\n  a:\n    runs-on: ubuntu-latest\n    steps:\n      - run: echo "${{ inputs.x }}"\n');
  try {
    assert.equal(expressionsInRun(f).length, 1);
  } finally {
    fs.rmSync(tmp, { recursive: true, force: true });
  }
});

test("no run block holds a ${{ }} expression", () => {
  assert.deepEqual(workflowFiles().flatMap(expressionsInRun), []);
});
