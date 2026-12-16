#!/usr/bin/env node
/*
 * check-section-descriptions.js — every guidance section in
 * agents-md/eval-coverage.yml has a plain description in
 * agents-md/descriptions.yml.
 *
 * WHY THIS EXISTS. The Improvement Loop Explorer (skills-evals) shows what each
 * guidance section asks of agents beside it, from agents-md/descriptions.yml.
 * A section added without an entry there would show nothing, and nothing would
 * flag it. This gate makes the description part of adding the section, as
 * scripts/check-agent-check-descriptions.js does for the hard checks in agent-checks.
 *
 * An entry whose manifest row is gone is a NOTE, not a failure: skills-evals'
 * retire_skill.py removes a section by deleting its manifest row and its text,
 * and a gate that failed on the leftover entry would block every automatic
 * removal pull request.
 *
 * Usage: node scripts/check-section-descriptions.js [--manifest <file>] [--descriptions <file>]
 *   defaults: agents-md/eval-coverage.yml and descriptions.yml beside it
 * Exit 0 when every row id has a non-empty string entry; exit 1 with one line
 * per violation; exit 2 on an input it cannot read or parse.
 */
'use strict';
const fs = require('fs');
const path = require('path');
const YAML = require('yaml');

function verify(manifestText, descText) {
  let rows, doc;
  try {
    rows = YAML.parse(manifestText);
    doc = YAML.parse(descText);
  } catch (e) {
    return { code: 2, errors: ['an input does not parse as YAML: ' + e.message], notes: [] };
  }
  if (!Array.isArray(rows)) return { code: 2, errors: ['the manifest is not a list of rows'], notes: [] };
  const sections = doc && typeof doc === 'object' ? doc.sections : undefined;
  if (!sections || typeof sections !== 'object' || Array.isArray(sections)) {
    return { code: 2, errors: ['descriptions file has no `sections:` mapping'], notes: [] };
  }
  const ids = new Set(rows.filter((r) => r && typeof r === 'object' && typeof r.id === 'string' && r.id).map((r) => r.id));
  if (ids.size === 0) return { code: 2, errors: ['found no row ids in the manifest'], notes: [] };
  const errors = [];
  const notes = [];
  for (const id of [...ids].sort()) {
    if (!Object.prototype.hasOwnProperty.call(sections, id)) {
      errors.push(`section "${id}" has no description: add one plain sentence for it under sections: in agents-md/descriptions.yml`);
    } else if (typeof sections[id] !== 'string' || sections[id].trim() === '') {
      errors.push(`section "${id}": its description must be a non-empty string`);
    }
  }
  for (const key of Object.keys(sections).sort()) {
    if (!ids.has(key)) notes.push(`description "${key}" names no manifest row (a removed section?): delete it`);
  }
  return { code: errors.length ? 1 : 0, errors, notes };
}

function main(argv) {
  const root = path.resolve(__dirname, '..');
  let manifest = path.join(root, 'agents-md/eval-coverage.yml');
  let desc = null;
  for (let i = 0; i < argv.length; i++) {
    if (argv[i] === '--manifest') manifest = argv[++i];
    else if (argv[i] === '--descriptions') desc = argv[++i];
    else { console.error('unknown argument: ' + argv[i]); return 2; }
  }
  if (!desc) desc = path.join(path.dirname(manifest), 'descriptions.yml');
  let manifestText, descText;
  try {
    manifestText = fs.readFileSync(manifest, 'utf8');
    descText = fs.readFileSync(desc, 'utf8');
  } catch (e) {
    console.error('check-section-descriptions: cannot read input: ' + e.code);
    return 2;
  }
  const { code, errors, notes } = verify(manifestText, descText);
  for (const n of notes) console.log('check-section-descriptions: note: ' + n);
  for (const e of errors) console.error('check-section-descriptions: ' + e);
  if (code === 0) console.log('check-section-descriptions: every section has a description');
  return code;
}

module.exports = { verify };
if (require.main === module) process.exit(main(process.argv.slice(2)));
