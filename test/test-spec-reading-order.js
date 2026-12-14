'use strict';
// A cloud session shows a tool output past its cap (measured: between 17 KB
// and 83 KB) as a 2 KB preview, so a routine that prints a long spec whole
// sees only its opening and then improvises. One generic rule: a spec over
// 17,000 bytes opens, inside its first 2,000 bytes, with a reading order that
// names every `##` section in file order. docs/routines/fleet-worker.md has
// its own, stricter tests in test-fleet-worker-fire.js; this rule covers it
// too. The `##` headings come from a real markdown parse, never a line scan.

const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { extractHeadings } = require('../scripts/lib/markdown-sections.js');

const root = path.join(__dirname, '..');
const LONG_BYTES = 17000;
const PREVIEW_BYTES = 2000;
const MARK = '**Read this first.**';
const END = 'A section not read has not been followed.';

// Returns a list of violations for one spec's text (empty when it passes).
function violations(src, file) {
  if (Buffer.byteLength(src, 'utf8') <= LONG_BYTES) return [];
  const head = Buffer.from(src, 'utf8').subarray(0, PREVIEW_BYTES).toString('utf8');
  const at = head.indexOf(MARK);
  if (at < 0) return [`${file}: the first ${PREVIEW_BYTES} bytes lack ${MARK}`];
  const rest = head.slice(at);
  const stop = rest.search(/\n\s*\n/);
  if (stop < 0) return [`${file}: the ${MARK} paragraph does not end inside the first ${PREVIEW_BYTES} bytes`];
  const block = rest.slice(0, stop).replace(/\s+/g, ' ');
  const out = [];
  if (!block.includes(END)) out.push(`${file}: the reading order lacks "${END}"`);
  const headings = extractHeadings(src, file).map(h => h.heading);
  const named = [...block.matchAll(/"([^"]+)"/g)].map(m => m[1]);
  for (const h of headings) if (!named.includes(h)) out.push(`${file}: the reading order must name "${h}"`);
  for (const n of named) if (!headings.includes(n)) out.push(`${file}: the reading order names "${n}", which is not a ## heading`);
  if (JSON.stringify([...new Set(named)]) !== JSON.stringify(headings)) out.push(`${file}: first mentions do not follow file order`);
  return out;
}

const files = [
  ...fs.readdirSync(path.join(root, 'docs/routines')).filter(f => f.endsWith('.md')).sort().map(f => `docs/routines/${f}`),
  'docs/reference/agent-changelog-routine.md',
  'docs/reference/agent-issue-worker.md',
];

for (const file of files) {
  test(`${file}: a spec over ${LONG_BYTES} bytes opens with its reading order`, () => {
    const src = fs.readFileSync(path.join(root, file), 'utf8');
    assert.deepEqual(violations(src, file), []);
  });
}

test('the rule can fail: an 18 KB spec without the paragraph is reported', () => {
  const body = '## One\n\n' + 'word '.repeat(3700) + '\n\n## Two\n\ntext\n';
  const src = `# Title\n\nIntro.\n\n${body}`;
  assert.ok(Buffer.byteLength(src) > 18000);
  assert.ok(violations(src, 'x.md').length > 0);
});

test('the rule can fail: a paragraph that misses a section is reported', () => {
  const src = `# T\n\n${MARK} Read "One". ${END}\n\nIntro.\n\n## One\n\n${'word '.repeat(3600)}\n\n## Two\n\nx\n`;
  assert.ok(violations(src, 'x.md').includes('x.md: the reading order must name "Two"'));
});

test('a ## inside a fenced block is not a section', () => {
  const src = `# T\n\n${MARK} Read "One". ${END}\n\n## One\n\n\`\`\`\n## Not a section\n\`\`\`\n\n${'word '.repeat(3600)}\n`;
  assert.deepEqual(violations(src, 'x.md'), []);
});
