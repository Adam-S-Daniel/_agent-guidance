#!/usr/bin/env node
/*
 * check-agent-check-descriptions.js — every agent-checks check has a plain
 * description, and every description names a real check.
 *
 * WHY THIS EXISTS. The Improvement Loop Explorer (skills-evals) shows what each
 * check enforces from templates/agent-checks/descriptions.yml. A check added
 * to the runner without an entry there showed "A plain description of this
 * check has not been written yet." on its page, and nothing flagged it: seven
 * checks did by 2026-12-08. This gate makes the description part of adding
 * the check.
 *
 * THE CHECK IDS are the ones skills-evals' explorer catalogs
 * (scripts/explorer_public.py fleet_check_ids): the literal first word of
 * every `note_ran` call, and the words of the `lesson_checks` assignment. A
 * computed id (`note_ran "$id"`, `note_ran "lint-required-$lang"`) is not a
 * catalog entry and is skipped. Comment lines are ignored. Unlike the
 * explorer, `repo-local` is kept: its rows on the explorer read the same file.
 *
 * Usage: node scripts/check-agent-check-descriptions.js [--runner <file>] [--descriptions <file>]
 *   defaults: templates/agent-checks/agent-checks and descriptions.yml beside it
 * Exit 0 when the ids and the entries match one to one, each entry a
 * non-empty string; exit 1 with one line per violation; exit 2 on an input it
 * cannot read or parse.
 */
'use strict';
const fs = require('fs');
const path = require('path');
const YAML = require('yaml');

const ID_RE = /^[a-z0-9][a-z0-9-]*$/;

function checkIds(source) {
  const ids = new Set();
  for (const raw of source.split('\n')) {
    const line = raw.replace(/^\s+/, '');
    if (line.startsWith('#')) continue;
    // note_ran <word> at a command position: line start or after ; && || then do
    for (const m of line.matchAll(/(?:^|[;&|]\s*|\bthen\s+|\bdo\s+)note_ran\s+([^\s;&|)]+)/g)) {
      const word = m[1].replace(/^["']|["']$/g, '');
      if (ID_RE.test(word)) ids.add(word);
    }
    const lc = line.match(/^lesson_checks=(["']?)([^"'$`]*)\1\s*$/);
    if (lc) for (const w of lc[2].split(/\s+/)) if (ID_RE.test(w)) ids.add(w);
  }
  return ids;
}

function verify(runnerText, descText) {
  let doc;
  try {
    doc = YAML.parse(descText);
  } catch (e) {
    return { code: 2, errors: ['descriptions file does not parse as YAML: ' + e.message] };
  }
  const checks = doc && typeof doc === 'object' ? doc.checks : undefined;
  if (!checks || typeof checks !== 'object' || Array.isArray(checks)) {
    return { code: 2, errors: ['descriptions file has no `checks:` mapping'] };
  }
  const ids = checkIds(runnerText);
  const errors = [];
  if (ids.size === 0) return { code: 2, errors: ['found no check ids in the runner'] };
  for (const id of [...ids].sort()) {
    if (!Object.prototype.hasOwnProperty.call(checks, id)) {
      errors.push(`check "${id}" has no description: add one plain sentence for it under checks: in templates/agent-checks/descriptions.yml`);
    } else if (typeof checks[id] !== 'string' || checks[id].trim() === '') {
      errors.push(`check "${id}": its description must be a non-empty string`);
    }
  }
  for (const key of Object.keys(checks).sort()) {
    if (!ids.has(key)) errors.push(`description "${key}" names no check in the runner: remove it, or rename it to the check's id`);
  }
  return { code: errors.length ? 1 : 0, errors };
}

function main(argv) {
  const root = path.resolve(__dirname, '..');
  let runner = path.join(root, 'templates/agent-checks/agent-checks');
  let desc = null;
  for (let i = 0; i < argv.length; i++) {
    if (argv[i] === '--runner') runner = argv[++i];
    else if (argv[i] === '--descriptions') desc = argv[++i];
    else { console.error('unknown argument: ' + argv[i]); return 2; }
  }
  if (!desc) desc = path.join(path.dirname(runner), 'descriptions.yml');
  let runnerText, descText;
  try {
    runnerText = fs.readFileSync(runner, 'utf8');
    descText = fs.readFileSync(desc, 'utf8');
  } catch (e) {
    console.error('check-agent-check-descriptions: cannot read input: ' + e.code);
    return 2;
  }
  const { code, errors } = verify(runnerText, descText);
  for (const e of errors) console.error('check-agent-check-descriptions: ' + e);
  if (code === 0) console.log('check-agent-check-descriptions: every check has a description');
  return code;
}

module.exports = { checkIds, verify };
if (require.main === module) process.exit(main(process.argv.slice(2)));
