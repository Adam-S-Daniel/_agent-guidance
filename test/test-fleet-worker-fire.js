#!/usr/bin/env node
'use strict';

// Checks for .github/workflows/fleet-worker-fire.yml, which fires the fleet
// worker and the loop worker (ADR 0046) from one matrix job. The YAML is
// parsed, never scanned by line, and the two steps' own scripts run against
// a fake curl, date, git and python3 on PATH, once per matrix entry. The
// fake curl answers the two Actions API URLs from fixture JSON.

const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { spawnSync } = require('node:child_process');
const YAML = require('yaml');

const root = path.resolve(__dirname, '..');
const workflow = '.github/workflows/fleet-worker-fire.yml';
const doc = () => YAML.parse(fs.readFileSync(path.join(root, workflow), 'utf8'));
const steps = () => doc().jobs.fire.steps;
const decideStep = () => steps().find(st => st.id === 'decide');
const sendStep = () => steps().find(st => st.name === 'Send the fire');
const entries = () => doc().jobs.fire.strategy.matrix.include;
const entry = role => entries().find(e => e.worker === role);
// Every slot of a 3-hour schedule, each line on the longest cadence it serves.
const LINES = ['20 0 * * 2', '20 0 * * 0,1,3-6', '20 12 * * *', '20 6,18 * * *', '20 3,9,15,21 * * *'];
// The fleet's workflow scheduler dispatches it as this bot, from
// .github/scheduler.yml, naming the cron line as the schedule_line input.
const SCHEDULER_BOT = 'asd-fleet-workflow-scheduler[bot]';

test('fires on the schedule or by hand, with no permissions, no uses and no interpolation in run', () => {
  const d = doc();
  assert.deepEqual(Object.keys(d.on), ['workflow_dispatch'], 'no on.schedule: the workflow scheduler dispatches it');
  assert.deepEqual(d.on.workflow_dispatch.inputs.schedule_line, {
    description: d.on.workflow_dispatch.inputs.schedule_line.description, type: 'string', default: '' });
  const sched = YAML.parse(fs.readFileSync(path.join(root, '.github/scheduler.yml'), 'utf8'))['fleet-worker-fire.yml'];
  assert.deepEqual(sched.schedules, LINES.map(cron => ({ cron, inputs: { schedule_line: cron } })));
  assert.deepEqual(d.permissions, {});
  const job = d.jobs.fire;
  assert.deepEqual(Object.keys(d.jobs), ['fire']);
  assert.equal(job.permissions, undefined, 'the job must not widen permissions');
  assert.equal(job.steps.length, 2);
  for (const st of job.steps) {
    assert.ok(!('uses' in st), 'no uses: step');
    assert.ok(!/\$\{\{/.test(st.run), 'no ${{ }} expression may reach a run: block');
  }
  assert.equal(job.steps[0].id, 'decide');
  assert.equal(job.steps[1].name, 'Send the fire');
  assert.equal(job.steps[1].if, "steps.decide.outputs.fire == 'true'");
  assert.equal(job.steps[0].if, undefined, 'the deciding step always runs');
  assert.ok(!/secrets\[/.test(fs.readFileSync(path.join(root, workflow), 'utf8')),
    'no dynamic secrets[...] index: it exposes every secret to the runner');
  assert.deepEqual(decideStep().env, {
    GH_TOKEN: '${{ github.token }}',
    EVERY_HOURS: '${{ vars[matrix.every_var] }}',
    WORKER: '${{ matrix.worker }}',
    EVERY_VAR: '${{ matrix.every_var }}',
    EVERY_REQUIRED: '${{ matrix.every_required }}',
    EVALS_REPO: '${{ vars.EVALS_REPO }}',
    SCHEDULED: `\${{ github.event_name == 'schedule' || github.actor == '${SCHEDULER_BOT}' }}`,
    SCHEDULE_LINE: '${{ github.event.schedule || inputs.schedule_line }}',
  });
  assert.deepEqual(sendStep().env, {
    FIRE_URL: '${{ vars[matrix.url_var] }}',
    FLEET_BEARER: '${{ secrets.FLEET_WORKER_FIRE_BEARER }}',
    LOOP_BEARER: '${{ secrets.LOOP_WORKER_FIRE_BEARER }}',
    WORKER: '${{ matrix.worker }}',
    URL_VAR: '${{ matrix.url_var }}',
    BEARER_VAR: '${{ matrix.bearer_var }}',
    FIRE_TEXT: '${{ matrix.text }}',
  });
});

test('the bearer secrets appear only in Send the fire, and no permissions are declared anywhere', () => {
  const text = fs.readFileSync(path.join(root, workflow), 'utf8');
  assert.ok(!/permissions:\s*\n\s+\w/.test(text), 'no permissions: block with scopes');
  const [decide, send] = steps();
  assert.ok(!JSON.stringify(decide).includes('secrets.'), 'the deciding step holds no secret');
  assert.ok(!/BEARER/.test(decide.run), 'the deciding step never names a bearer');
  assert.ok(JSON.stringify(send.env).includes('secrets.FLEET_WORKER_FIRE_BEARER'));
  assert.ok(JSON.stringify(send.env).includes('secrets.LOOP_WORKER_FIRE_BEARER'));
  assert.equal(doc().jobs.fire.permissions, undefined);
  assert.deepEqual(doc().permissions, {});
});

test('the matrix fires the fleet worker and the loop worker, each with its own names and group', () => {
  const job = doc().jobs.fire;
  assert.equal(job.strategy['fail-fast'], false, 'one failed fire must not cancel the other');
  assert.equal(doc().concurrency, undefined, 'no workflow-level group: it would couple the two fires');
  assert.equal(job.concurrency.group, '${{ matrix.concurrency }}');
  assert.equal(job.concurrency['cancel-in-progress'], false);
  assert.deepEqual(entries().map(e => e.worker), ['fleet', 'loop']);
  const pick = k => entries().map(e => e[k]);
  assert.equal(new Set(pick('concurrency')).size, 2, 'the groups must differ');
  assert.deepEqual(entry('fleet'), { worker: 'fleet', concurrency: 'fleet-worker-fire',
    url_var: 'FLEET_WORKER_FIRE_URL', bearer_var: 'FLEET_WORKER_FIRE_BEARER',
    every_var: 'FLEET_WORKER_EVERY_HOURS', every_required: 'false',
    text: 'Scheduled fire from fleet-worker-fire.yml' });
  assert.deepEqual(entry('loop'), { worker: 'loop', concurrency: 'loop-worker-fire',
    url_var: 'LOOP_WORKER_FIRE_URL', bearer_var: 'LOOP_WORKER_FIRE_BEARER',
    every_var: 'LOOP_WORKER_EVERY_HOURS', every_required: 'true',
    text: 'Scheduled fire of the loop worker from fleet-worker-fire.yml' });
});

test('actions.lock lists the workflow with no actions', () => {
  const lock = YAML.parse(fs.readFileSync(path.join(root, '.github/workflows/actions.lock'), 'utf8'));
  assert.deepEqual(lock.workflows[workflow], []);
});

// A step's env: with the matrix entry and the configured values.
// event 'scheduler' is the workflow scheduler's dispatch: a workflow_dispatch
// event whose actor is its bot, with the cron line as an input.
function stepEnv(which, role, { url, bearer, every, evals, event, line }) {
  const e = entry(role);
  const out = {};
  for (const [name, expr] of Object.entries(which.env)) {
    const lookup = expr.match(/^\$\{\{ (vars|secrets)\[matrix\.(\w+)\] \}\}$/);
    const plain = expr.match(/^\$\{\{ matrix\.(\w+) \}\}$/);
    const named = expr.match(/^\$\{\{ secrets\.(\w+) \}\}$/);
    if (expr === '${{ vars.EVALS_REPO }}') out[name] = evals;
    else if (expr === '${{ github.token }}') out[name] = 'job-token-placeholder';
    else if (named) out[name] = named[1] === e.bearer_var ? bearer : 'other-task-value';
    else if (lookup) out[name] = ({ [e.url_var]: url, [e.bearer_var]: bearer, [e.every_var]: every })[e[lookup[2]]];
    else if (plain) out[name] = e[plain[1]];
    else if (expr === `\${{ github.event_name == 'schedule' || github.actor == '${SCHEDULER_BOT}' }}`) {
      out[name] = String(event === 'schedule' || event === 'scheduler');
    } else if (expr === '${{ github.event.schedule || inputs.schedule_line }}') {
      out[name] = event === 'schedule' || event === 'scheduler' ? line : '';
    } else throw new Error(`unresolved env expression ${expr}`);
  }
  return out;
}

const NOW = 1796000000; // a fixed clock: the fake date prints this, never the wall clock
const iso = epoch => new Date(epoch * 1000).toISOString().replace(/\.\d{3}Z$/, 'Z');

// A recent run of this workflow as the API lists it: the loop job's steps by
// name and conclusion, plus a fleet job whose own fire must never count.
function priorRun(id, hoursAgo, { sendConclusion = 'success', singleStep = false, worker = 'loop' } = {}) {
  const done = iso(NOW - Math.round(hoursAgo * 3600));
  const stepsOf = single => (single
    ? [{ name: 'Fire the loop worker routine', conclusion: sendConclusion, completed_at: done }]
    : [{ name: 'Decide whether to fire the loop worker routine', conclusion: 'success', completed_at: done },
      { name: 'Send the fire', conclusion: sendConclusion, completed_at: done }]);
  return { id, jobs: [
    { name: 'Fire the fleet worker routine', steps: [{ name: 'Send the fire', conclusion: 'success', completed_at: done }] },
    { name: `Fire the ${worker} worker routine`, steps: stepsOf(singleStep) },
  ] };
}

function runFire({ role = 'fleet', url = 'https://api.example.com/fire', bearer = 'placeholder-value', status = 200,
  every = role === 'loop' ? '6' : '', event = 'schedule', line = '20 3,9,15,21 * * *', now = NOW,
  hold = 'pace_hold=false', gitStatus = 0, evals = 'Adam-S-Daniel/skills-evals',
  runs = [], api = 200 } = {}) {
  const temp = fs.mkdtempSync(path.join(os.tmpdir(), 'fleet-fire-test-'));
  try {
    const log = path.join(temp, 'calls.jsonl');
    // The fake curl logs every call. A POST answers TEST_STATUS; a GET answers
    // the listing fixtures (TEST_API: an HTTP status, or "curl-error").
    fs.writeFileSync(path.join(temp, 'curl'), `#!/usr/bin/env node
const fs = require('node:fs');
const args = process.argv.slice(2);
const config = args[args.indexOf('--config') + 1] === '-' ? fs.readFileSync(0, 'utf8') : '';
fs.appendFileSync(process.env.TEST_LOG, JSON.stringify({ args, config }) + '\\n');
const out = args[args.indexOf('-o') + 1];
if (args.includes('POST')) {
  fs.writeFileSync(out, '{"secret_field":"response-canary"}');
  process.stdout.write(process.env.TEST_STATUS);
  process.exit(0);
}
if (process.env.TEST_API === 'curl-error') process.exit(7);
if (process.env.TEST_API !== '200') {
  fs.writeFileSync(out, '{"message":"response-canary"}');
  process.stdout.write(process.env.TEST_API);
  process.exit(0);
}
const url = args[args.length - 1];
const dir = process.env.TEST_FIXTURES;
const jobsMatch = url.match(/\\/actions\\/runs\\/(\\d+)\\/jobs\\?per_page=100$/);
let file;
if (jobsMatch) file = dir + '/jobs-' + jobsMatch[1] + '.json';
else if (/\\/actions\\/workflows\\/fleet-worker-fire\\.yml\\/runs\\?created=>=[0-9TZ:-]+&per_page=100$/.test(url)) file = dir + '/runs.json';
if (!file) { fs.writeFileSync(out, '{"message":"response-canary"}'); process.stdout.write('404'); process.exit(0); }
fs.copyFileSync(file, out);
process.stdout.write('200');
`, { mode: 0o755 });
    // A fake date: the script reads the clock only through \`date -u +%s\`.
    fs.writeFileSync(path.join(temp, 'date'), `#!/usr/bin/env bash
[[ "$*" == "-u +%s" ]] || { echo "unexpected date call: $*" >&2; exit 2; }
echo "$TEST_NOW"
`, { mode: 0o755 });
    fs.writeFileSync(path.join(temp, 'runs.json'), JSON.stringify({ workflow_runs: runs.map(r => ({ id: r.id })) }));
    for (const r of runs) fs.writeFileSync(path.join(temp, `jobs-${r.id}.json`), JSON.stringify({ jobs: r.jobs }));
    // Fake git and python3 for the Loop worker's pace hold: git logs its
    // arguments and makes the clone directory; python3 imports yaml and
    // prints TEST_HOLD for `allowance_guard.py hold`.
    const gitLog = path.join(temp, 'git.jsonl');
    fs.writeFileSync(path.join(temp, 'git'), `#!/usr/bin/env node
const fs = require('node:fs');
const args = process.argv.slice(2);
fs.appendFileSync(process.env.TEST_GIT_LOG, JSON.stringify(args) + '\\n');
if (args[0] === 'clone') fs.mkdirSync(args[args.length - 1], { recursive: true });
process.exit(Number(process.env.TEST_GIT_STATUS));
`, { mode: 0o755 });
    fs.writeFileSync(path.join(temp, 'python3'), `#!/usr/bin/env node
const args = process.argv.slice(2);
if (args[0] === '-c') process.exit(0);
if (args[0] === 'scripts/allowance_guard.py' && args[1] === 'hold') {
  if (args.slice(-2).join(' ') !== '--on-demand .') process.exit(2);
  process.stdout.write(process.env.TEST_HOLD ? process.env.TEST_HOLD + '\\n' : '');
  process.exit(0);
}
process.exit(2);
`, { mode: 0o755 });
    const eventPath = path.join(temp, 'event.json');
    fs.writeFileSync(eventPath, JSON.stringify(event === 'schedule' ? { schedule: line }
      : event === 'scheduler' ? { inputs: { schedule_line: line } } : {}));
    const outputPath = path.join(temp, 'output.txt');
    fs.writeFileSync(outputPath, '');
    const base = { PATH: [temp, process.env.PATH].join(path.delimiter), TEST_LOG: log, TEST_STATUS: String(status),
      GITHUB_EVENT_NAME: event === 'scheduler' ? 'workflow_dispatch' : event, GITHUB_EVENT_PATH: eventPath, GITHUB_OUTPUT: outputPath,
      GITHUB_REPOSITORY: 'example-org/example-repo', GITHUB_API_URL: 'https://api.example.com',
      TEST_NOW: String(now), TEST_FIXTURES: temp, TEST_API: String(api), TEST_HOLD: hold,
      TEST_GIT_LOG: gitLog, TEST_GIT_STATUS: String(gitStatus) };
    const vals = { url, bearer, every, evals, event, line };
    const decide = spawnSync('bash', ['-c', decideStep().run], { encoding: 'utf8',
      env: { ...base, ...stepEnv(decideStep(), role, vals) } });
    const outputs = fs.readFileSync(outputPath, 'utf8');
    const fire = /^fire=true$/m.test(outputs);
    const lines = f => fs.existsSync(f) ? fs.readFileSync(f, 'utf8').split('\n').filter(Boolean).map(l => JSON.parse(l)) : [];
    // The deciding step's own curl calls, before anything is sent.
    const decideCalls = lines(log).length;
    let result = decide;
    if (decide.status === 0 && fire) {
      const send = spawnSync('bash', ['-c', sendStep().run], { encoding: 'utf8',
        env: { ...base, ...stepEnv(sendStep(), role, vals) } });
      result = { status: send.status, stdout: decide.stdout + send.stdout, stderr: decide.stderr + send.stderr };
    }
    const calls = lines(log);
    return { result, decide, outputs: outputs.trim(), fire, decideCalls,
      curl: calls.filter(c => c.args.includes('POST')), api: calls.filter(c => !c.args.includes('POST')),
      git: lines(gitLog) };
  } finally { fs.rmSync(temp, { recursive: true, force: true }); }
}

test('fires once with the bearer on stdin only, and never prints the bearer or the response', () => {
  const { result, curl } = runFire();
  assert.equal(result.status, 0, result.stderr);
  assert.equal(curl.length, 1);
  const { args, config } = curl[0];
  assert.equal(args[args.indexOf('-X') + 2], 'https://api.example.com/fire');
  assert.ok(!args.some(a => a.includes('placeholder-value')), 'bearer must not be in curl argv');
  assert.equal(config, 'header = "Authorization: Bearer placeholder-value"\n');
  assert.deepEqual(JSON.parse(args[args.indexOf('-d') + 1]), { text: 'Scheduled fire from fleet-worker-fire.yml' });
  for (const text of [result.stdout, result.stderr]) {
    for (const canary of ['placeholder-value', 'response-canary']) assert.ok(!text.includes(canary), `leaked ${canary}`);
  }
});

test('an unconfigured URL or bearer fails naming it, and fires nothing', () => {
  for (const [over, name] of [[{ url: '' }, 'FLEET_WORKER_FIRE_URL'], [{ bearer: '' }, 'FLEET_WORKER_FIRE_BEARER']]) {
    const { result, curl } = runFire(over);
    assert.equal(result.status, 1);
    assert.equal(curl.length, 0);
    assert.ok(result.stdout.includes(name), `error must name ${name}`);
  }
});

test('a failed fire fails the run with the status code only', () => {
  const { result } = runFire({ status: 401 });
  assert.equal(result.status, 1);
  assert.ok(result.stdout.includes('fire failed (HTTP 401)'));
  assert.ok(!result.stdout.includes('response-canary'));
});

test('FLEET_WORKER_EVERY_HOURS thins the fleet worker\'s scheduled fires and never blocks a dispatch', () => {
  const cases = [
    [{ every: '' }, 1],
    [{ every: '3', line: '20 3,9,15,21 * * *' }, 1],
    [{ every: '6', line: '20 3,9,15,21 * * *' }, 0],
    [{ every: '6', line: '20 6,18 * * *' }, 1],
    [{ every: '6', line: '20 12 * * *' }, 1],
    [{ every: '12', line: '20 6,18 * * *' }, 0],
    [{ every: '12', line: '20 12 * * *' }, 1],
    [{ every: '24', line: '20 12 * * *' }, 0],
    [{ every: '24', line: '20 0 * * 0,1,3-6' }, 1],
    [{ every: '24', line: '20 0 * * 2' }, 1],
    [{ every: '168', line: '20 0 * * 2' }, 1],
    [{ every: '168', line: '20 0 * * 0,1,3-6' }, 0],
    [{ every: '168', line: '20 12 * * *' }, 0],
    [{ every: '168', line: '20 3,9,15,21 * * *', event: 'workflow_dispatch' }, 1],
    [{ every: '24', line: '20 3,9,15,21 * * *', event: 'workflow_dispatch' }, 1],
    // The workflow scheduler's dispatch is thinned like a schedule event.
    [{ every: '24', line: '20 3,9,15,21 * * *', event: 'scheduler' }, 0],
    [{ every: '24', line: '20 0 * * 0,1,3-6', event: 'scheduler' }, 1],
    [{ every: '168', line: '20 0 * * 2', event: 'scheduler' }, 1],
  ];
  for (const [over, fires] of cases) {
    const { result, curl } = runFire(over);
    assert.equal(result.status, 0, `${JSON.stringify(over)}: ${result.stdout}${result.stderr}`);
    assert.equal(curl.length, fires, JSON.stringify(over));
  }
});

test('a FLEET_WORKER_EVERY_HOURS outside 3, 6, 12, 24 and 168 fails naming it, and fires nothing', () => {
  for (const every of ['5', '0', 'daily', '48', '72']) {
    const { result, curl } = runFire({ every });
    assert.equal(result.status, 1, every);
    assert.equal(curl.length, 0, every);
    assert.ok(result.stdout.includes('FLEET_WORKER_EVERY_HOURS'), every);
  }
});

test('a late start still fires on its cron line, whatever the clock says (2026-11-10 to 11-12 regression)', () => {
  // The 18:20 UTC slot started at 19:43; the old UTC-hour test skipped it.
  for (const hours of [1, 11, 19, 7]) {
    const { result, curl } = runFire({ every: '6', line: '20 6,18 * * *', now: NOW + hours * 3600 });
    assert.equal(result.status, 0, result.stdout + result.stderr);
    assert.equal(curl.length, 1, `${hours} hours late`);
  }
});

test('the five cron lines cover each 3-hour slot of the week once, and each cadence fires at its own spacing', () => {
  // Expand each line to its exact (day, hour) slots, so a line moved to
  // another day or hour fails here, not just a changed total.
  const hoursOf = l => l.split(' ')[1].split(',').map(Number);
  const daysOf = l => {
    const field = l.split(' ')[4];
    if (field === '*') return [0, 1, 2, 3, 4, 5, 6];
    return field.split(',').flatMap(p => {
      const [a, b = a] = p.split('-').map(Number);
      return Array.from({ length: b - a + 1 }, (_, i) => a + i);
    });
  };
  const slotsOf = l => daysOf(l).flatMap(d => hoursOf(l).map(h => `${d}@${h}`));
  const sorted = a => [...a].sort((x, y) => x.localeCompare(y, 'en', { numeric: true }));
  const all = [];
  for (let d = 0; d < 7; d++) for (let h = 0; h < 24; h += 3) all.push(`${d}@${h}`);
  assert.deepEqual(sorted(LINES.flatMap(slotsOf)), sorted(all));
  assert.equal(LINES[0].split(' ')[4], '2', 'the weekly line fires on Tuesday');
  const want = {
    '3': all,
    '6': all.filter(s => Number(s.split('@')[1]) % 6 === 0),
    '12': all.filter(s => Number(s.split('@')[1]) % 12 === 0),
    '24': all.filter(s => s.endsWith('@0')),
    '168': ['2@0'],
  };
  for (const [every, slots] of Object.entries(want)) {
    const fired = LINES.filter(line => runFire({ every, line }).curl.length === 1).flatMap(slotsOf);
    assert.deepEqual(sorted(fired), sorted(slots), `every ${every}`);
  }
});

test('an unknown schedule line fails naming it, and fires nothing', () => {
  const { result, curl } = runFire({ every: '6', line: '20 */3 * * *' });
  assert.equal(result.status, 1);
  assert.equal(curl.length, 0);
  assert.ok(result.stdout.includes('unknown schedule line'));
});

test('the loop worker fires once with its own text, and the bearer on stdin only', () => {
  const { result, curl } = runFire({ role: 'loop', line: '20 6,18 * * *', bearer: 'loop-placeholder', url: 'https://api.example.com/loop' });
  assert.equal(result.status, 0, result.stderr);
  assert.equal(curl.length, 1);
  const { args, config } = curl[0];
  assert.equal(args[args.indexOf('-X') + 2], 'https://api.example.com/loop');
  assert.ok(!args.some(a => a.includes('loop-placeholder')), 'bearer must not be in curl argv');
  assert.equal(config, 'header = "Authorization: Bearer loop-placeholder"\n');
  assert.deepEqual(JSON.parse(args[args.indexOf('-d') + 1]), { text: 'Scheduled fire of the loop worker from fleet-worker-fire.yml' });
  assert.ok(result.stdout.includes('loop worker fired'));
  for (const text of [result.stdout, result.stderr]) {
    for (const canary of ['loop-placeholder', 'response-canary']) assert.ok(!text.includes(canary), `leaked ${canary}`);
  }
});

test('the loop worker has no hidden defaults: a missing URL, bearer or cadence fails naming it, and fires nothing', () => {
  for (const [over, name] of [[{ url: '' }, 'LOOP_WORKER_FIRE_URL'], [{ bearer: '' }, 'LOOP_WORKER_FIRE_BEARER'],
    [{ every: '' }, 'LOOP_WORKER_EVERY_HOURS'], [{ every: '', event: 'workflow_dispatch' }, 'LOOP_WORKER_EVERY_HOURS']]) {
    const { result, curl } = runFire({ role: 'loop', line: '20 6,18 * * *', ...over });
    assert.equal(result.status, 1, JSON.stringify(over));
    assert.equal(curl.length, 0);
    assert.ok(result.stdout.includes(name), `error must name ${name}`);
    assert.ok(!result.stdout.includes('FLEET_WORKER'), 'must not name the other task\'s variables');
  }
  // The fleet worker's names never leak into the loop's own lookups.
  const { result } = runFire({ role: 'fleet', url: '' });
  assert.ok(result.stdout.includes('FLEET_WORKER_FIRE_URL') && !result.stdout.includes('LOOP_WORKER'));
});

const LOOP = { role: 'loop', every: '24' };
const OFF_LINE = '20 3,9,15,21 * * *';
const DAILY_LINE = '20 0 * * 0,1,3-6';

test('the loop worker is tried at every slot: off the cadence line, with no fire in the window and the hold off, it fires', () => {
  for (const line of LINES) {
    const { result, curl, outputs, api } = runFire({ ...LOOP, line, runs: [priorRun(1, 40)] });
    assert.equal(result.status, 0, line + result.stdout + result.stderr);
    assert.equal(outputs, 'fire=true', line);
    assert.equal(curl.length, 1, line);
    assert.ok(api.length >= 2, 'the runs and the job of the older run were read');
  }
  const { fire } = runFire({ ...LOOP, line: OFF_LINE });
  assert.ok(fire, 'no earlier run at all fires too');
});

test('a Loop worker fire inside the window skips the run with a notice, at any slot, before the hold is read', () => {
  for (const line of LINES) {
    const { result, curl, git, outputs } = runFire({ ...LOOP, line, hold: 'pace_hold=true',
      runs: [priorRun(1, 3)] });
    assert.equal(result.status, 0, result.stdout + result.stderr);
    assert.equal(outputs, 'fire=false', line);
    assert.equal(curl.length, 0, line);
    assert.equal(git.length, 0, 'the hold is never read');
    assert.ok(result.stdout.includes('::notice::skipped: the Loop worker fired 3 hours ago'), result.stdout);
  }
});

test('the 90-minute slack: a fire 23 hours ago lets a 24-hour cadence fire, 22 hours ago does not', () => {
  for (const [hoursAgo, fires] of [[23, true], [22.6, true], [22.4, false], [22, false], [30, true], [0.1, false]]) {
    const { result, fire, curl } = runFire({ ...LOOP, line: OFF_LINE, runs: [priorRun(1, hoursAgo)] });
    assert.equal(result.status, 0, `${hoursAgo}: ${result.stdout}${result.stderr}`);
    assert.equal(fire, fires, `${hoursAgo} hours ago`);
    assert.equal(curl.length, fires ? 1 : 0, `${hoursAgo} hours ago`);
  }
  // The window is the cadence less the slack, for every cadence.
  for (const [every, hoursAgo, fires] of [['3', 1.4, false], ['3', 1.6, true], ['12', 10.4, false], ['12', 10.6, true],
    ['168', 166, false], ['168', 167, true]]) {
    const { fire } = runFire({ role: 'loop', every, line: OFF_LINE, runs: [priorRun(1, hoursAgo)] });
    assert.equal(fire, fires, `every ${every}, ${hoursAgo} hours ago`);
  }
});

test('the newest successful fire decides: newer failed or skipped runs are passed over, and an older success counts', () => {
  const runs = [priorRun(3, 2, { sendConclusion: 'failure' }), priorRun(2, 5, { sendConclusion: 'skipped' }), priorRun(1, 10)];
  const { result, fire, api } = runFire({ ...LOOP, line: OFF_LINE, runs });
  assert.equal(result.status, 0);
  assert.equal(fire, false, 'the success 10 hours ago is inside the window');
  assert.equal(api.length, 4, 'the runs, then each job listing down to the success');
  assert.ok(result.stdout.includes('fired 10 hours ago'), result.stdout);
});

test('a skipped Send the fire, a fire by the fleet job and a run from before this change do not count as a loop fire', () => {
  const fleetOnly = { id: 1, jobs: [priorRun(1, 3).jobs[0]] };
  for (const run of [priorRun(1, 3, { sendConclusion: 'skipped' }), priorRun(1, 3, { sendConclusion: 'failure' }),
    priorRun(1, 3, { singleStep: true }), fleetOnly]) {
    const { result, fire, curl } = runFire({ ...LOOP, line: OFF_LINE, runs: [run] });
    assert.equal(result.status, 0, result.stdout + result.stderr);
    assert.equal(fire, true, JSON.stringify(run));
    assert.equal(curl.length, 1);
  }
});

test('an unreadable listing falls back to the cron-line rule both ways, with a notice and no body printed', () => {
  for (const api of [404, 403, 500, 'curl-error']) {
    const on = runFire({ ...LOOP, line: DAILY_LINE, api });
    assert.equal(on.result.status, 0, on.result.stdout + on.result.stderr);
    assert.ok(on.result.stdout.includes('::notice::could not read this workflow\'s recent fires, so the cron line decided'), String(api));
    assert.equal(on.fire, true, `${api}: the on-cadence line goes on to the hold and fires`);
    assert.equal(on.curl.length, 1);
    const off = runFire({ ...LOOP, line: OFF_LINE, api });
    assert.equal(off.result.status, 0, off.result.stdout + off.result.stderr);
    assert.ok(off.result.stdout.includes('could not read this workflow\'s recent fires'), String(api));
    assert.ok(off.result.stdout.includes('is on the 3-hour cadence'), 'the cron-line notice follows');
    assert.equal(off.outputs, 'fire=false');
    assert.equal(off.curl.length, 0);
    assert.equal(off.git.length, 0, 'an off-cadence slot skips before the hold');
    for (const text of [on.result.stdout, on.result.stderr, off.result.stdout, off.result.stderr]) {
      assert.ok(!text.includes('response-canary'), 'no response body is printed');
    }
  }
  // The hold still applies on the fallback's on-cadence line, and 168 fires only on the Tuesday line.
  assert.equal(runFire({ ...LOOP, line: DAILY_LINE, api: 404, hold: 'pace_hold=true' }).fire, false);
  assert.equal(runFire({ role: 'loop', every: '168', line: DAILY_LINE, api: 404 }).fire, false);
  assert.equal(runFire({ role: 'loop', every: '168', line: '20 0 * * 2', api: 404 }).fire, true);
  assert.equal(runFire({ ...LOOP, line: '20 */3 * * *', api: 404 }).result.status, 1, 'an unknown line still fails');
});

test('a malformed listing or job listing falls back too', () => {
  const { result, fire } = runFire({ ...LOOP, line: OFF_LINE, runs: [{ id: 1, jobs: 'not-an-array' }] });
  assert.equal(result.status, 0);
  assert.ok(result.stdout.includes('could not read this workflow\'s recent fires'), result.stdout);
  assert.equal(fire, false, 'the off-cadence line skips');
});

test('the listing is read from the API URL with the job token on stdin only, and the last fire is looked up newest first', () => {
  const { api } = runFire({ ...LOOP, line: OFF_LINE, runs: [priorRun(7, 40)] });
  assert.equal(api.length, 2);
  const urls = api.map(c => c.args[c.args.length - 1]);
  assert.match(urls[0], /^https:\/\/api\.example\.com\/repos\/example-org\/example-repo\/actions\/workflows\/fleet-worker-fire\.yml\/runs\?created=>=\d{4}-\d\d-\d\dT[\d:]+Z&per_page=100$/);
  assert.equal(urls[1], 'https://api.example.com/repos/example-org/example-repo/actions/runs/7/jobs?per_page=100');
  for (const c of api) {
    assert.equal(c.config, 'header = "Authorization: Bearer job-token-placeholder"\n');
    assert.ok(!c.args.some(a => a.includes('job-token-placeholder')), 'the token is never in argv');
  }
});

test('the listing window starts a day before the fire window, from the fake clock', () => {
  const { api } = runFire({ ...LOOP, line: OFF_LINE });
  const created = api[0].args[api[0].args.length - 1].match(/created=>=([^&]+)/)[1];
  assert.equal(created, iso(NOW - (24 * 3600 - 5400) - 86400));
});

test('a dispatch fires both workers without reading the listing, the cadence or the hold', () => {
  for (const role of ['fleet', 'loop']) {
    const { result, curl, api, git } = runFire({ role, every: '168', event: 'workflow_dispatch', hold: 'pace_hold=true',
      runs: [priorRun(1, 1)] });
    assert.equal(result.status, 0, result.stdout + result.stderr);
    assert.equal(curl.length, 1, role);
    assert.equal(api.length, 0, role);
    assert.equal(git.length, 0, role);
  }
});

test('LOOP_WORKER_EVERY_HOURS outside 3, 6, 12, 24 and 168 fails naming it, and fires nothing', () => {
  for (const every of ['5', 'daily', '48']) {
    const { result, curl, api } = runFire({ role: 'loop', every });
    assert.equal(result.status, 1, every);
    assert.equal(curl.length, 0, every);
    assert.equal(api.length, 0, every);
    assert.ok(result.stdout.includes('LOOP_WORKER_EVERY_HOURS'), every);
  }
});

test('EVALS_REPO none skips the loop worker before any other check, and fires and clones nothing', () => {
  for (const extra of [{}, { every: '' }, { event: 'workflow_dispatch' }, { url: '', bearer: '' }]) {
    const { result, curl, git } = runFire({ role: 'loop', evals: 'none', ...extra });
    assert.equal(result.status, 0, result.stdout + result.stderr);
    assert.ok(result.stdout.includes('::notice::skipped: EVALS_REPO is none'), result.stdout);
    assert.equal(curl.length, 0, 'nothing fires');
    assert.equal(git.length, 0, 'nothing is cloned');
  }
});

test('an unset, empty or malformed EVALS_REPO fails the loop worker naming it, and the fleet worker ignores it', () => {
  for (const evals of ['', 'not-a-repo']) {
    const { result, curl } = runFire({ role: 'loop', evals });
    assert.equal(result.status, 1);
    assert.ok(result.stdout.includes('EVALS_REPO'), result.stdout);
    assert.equal(curl.length, 0);
  }
  for (const evals of ['', 'none']) {
    const { result, curl } = runFire({ role: 'fleet', evals });
    assert.equal(result.status, 0, result.stdout + result.stderr);
    assert.equal(curl.length, 1, 'the fleet worker still fires');
  }
});

test('the pace hold clones the repository EVALS_REPO names', () => {
  const { result, git } = runFire({ role: 'loop', line: '20 6,18 * * *', evals: 'example-org/my-evals' });
  assert.equal(result.status, 0, result.stdout + result.stderr);
  assert.ok(git.some(a => a.includes('https://github.com/example-org/my-evals.git')), JSON.stringify(git));
});

test('a scheduled loop fire is skipped while skills-evals reports the pace hold', () => {
  const { result, curl, git } = runFire({ role: 'loop', line: '20 6,18 * * *', hold: 'pace_hold=true' });
  assert.equal(result.status, 0, result.stdout + result.stderr);
  assert.equal(curl.length, 0);
  assert.ok(result.stdout.includes('skipped: the account is ahead of its weekly pace'));
  // It reads skills-evals' main and its persistent/eval-results branch.
  const clones = git.filter(a => a[0] === 'clone');
  assert.equal(clones.length, 2);
  assert.ok(clones.every(a => a.includes('https://github.com/Adam-S-Daniel/skills-evals.git')));
  assert.ok(clones[1].includes('persistent/eval-results'));
  assert.ok(!clones[0].includes('--branch'), 'the hold is read from the default branch');
  const sparse = git.filter(a => a.includes('sparse-checkout'));
  assert.deepEqual(sparse.map(a => a.slice(a.indexOf('set') + 1)),
    [['scripts', 'harness', 'evals', 'vendor'], ['routine-results', 'spend']]);
});

test('a held loop run says why, and a long hold for want of a reading fails (2026-12-30 to 2027-01-02)', () => {
  const held = (reason, over = {}) => runFire({ ...LOOP, line: OFF_LINE, hold: `hold_reason=${reason}\npace_hold=true`, ...over });
  for (const [reason, words] of [['ahead', 'ahead of its weekly pace'], ['cap', 'used its weekly cap']]) {
    const { result, curl, outputs } = held(reason);
    assert.equal(result.status, 0, result.stdout + result.stderr);
    assert.equal(outputs, 'fire=false');
    assert.equal(curl.length, 0);
    assert.ok(result.stdout.includes(words), result.stdout);
  }
  // No fire in the cadence plus a day: red, so the health audit reports it.
  const long = held('no-reading');
  assert.equal(long.result.status, 1);
  assert.equal(long.curl.length, 0);
  assert.ok(long.result.stdout.includes('::error::the Loop worker has not fired in over 24 hours'), long.result.stdout);
  // A fire within that, or a listing that could not be read, is only a notice.
  for (const over of [{ runs: [priorRun(1, 25)] }, { api: 404, line: DAILY_LINE }]) {
    const { result, curl } = held('no-reading', over);
    assert.equal(result.status, 0, result.stdout + result.stderr);
    assert.equal(curl.length, 0);
    assert.ok(result.stdout.includes('::notice::skipped: there is no recent usage reading'), result.stdout);
  }
});

test('a scheduled loop fire goes when the hold is off', () => {
  const { result, curl } = runFire({ role: 'loop', line: '20 6,18 * * *', hold: 'pace_hold=false' });
  assert.equal(result.status, 0, result.stdout + result.stderr);
  assert.equal(curl.length, 1);
});

test('an unreadable pace hold fails the loop fire closed, and fires nothing', () => {
  for (const over of [{ hold: '' }, { hold: 'something else' }, { gitStatus: 128 }]) {
    const { result, curl } = runFire({ role: 'loop', line: '20 6,18 * * *', ...over });
    assert.equal(result.status, 1, JSON.stringify(over));
    assert.equal(curl.length, 0, JSON.stringify(over));
    assert.ok(result.stdout.includes('could not read the pace hold'), JSON.stringify(over));
  }
});

test('the pace hold never gates the fleet worker or a dispatch', () => {
  for (const over of [{ role: 'fleet', hold: 'pace_hold=true' },
    { role: 'loop', event: 'workflow_dispatch', hold: 'pace_hold=true' }]) {
    const { result, curl, git } = runFire(over);
    assert.equal(result.status, 0, result.stdout + result.stderr);
    assert.equal(curl.length, 1, JSON.stringify(over));
    assert.equal(git.length, 0, JSON.stringify(over));
  }
});

test('a held loop run writes fire=false and fires nothing, however long since the last fire', () => {
  const { result, curl, outputs, api } = runFire({ ...LOOP, line: OFF_LINE, hold: 'pace_hold=true', runs: [priorRun(1, 100)] });
  assert.equal(result.status, 0);
  assert.equal(outputs, 'fire=false');
  assert.equal(curl.length, 0);
  assert.ok(api.length >= 2, 'the fires were read first');
});

test('the fleet worker makes no API calls on any cron line and is unchanged by recent runs', () => {
  for (const line of LINES) {
    for (const every of ['', '3', '6', '12', '24', '168']) {
      const { result, api, git, outputs } = runFire({ role: 'fleet', every, line, runs: [priorRun(1, 1)] });
      assert.equal(result.status, 0, `${every} ${line}: ${result.stdout}`);
      assert.equal(api.length, 0, `${every} ${line}`);
      assert.equal(git.length, 0);
      assert.ok(['fire=true', 'fire=false'].includes(outputs));
    }
  }
});

test('Send the fire does not run when the deciding step says fire=false', () => {
  // The step's condition is the only gate: pin it by evaluating the output the way Actions does.
  const { outputs, curl } = runFire({ ...LOOP, line: OFF_LINE, runs: [priorRun(1, 2)] });
  assert.equal(outputs, 'fire=false');
  assert.equal(curl.length, 0);
  assert.equal(sendStep().if, "steps.decide.outputs.fire == 'true'");
});

// ── What the fired run reads: docs/routines/fleet-worker.md ─────────────────
//
// A cloud session shows a tool output past its cap as a 2 KB preview, and this
// spec is over 85 KB, so a run that prints it whole sees only the opening.
// The 2026-12-14 14:33 UTC maintenance run then read slices by its own
// judgment, never reached "The issue pass" or "Summary", and still counted as
// a success. So the reading order has to sit inside the first 2,000 bytes and
// name every section. The `##` headings come from a real markdown parse
// (markdown-it, through scripts/lib/markdown-sections.js), never a line scan:
// a `## ` inside a fenced block is not a section.

const { extractHeadings } = require('../scripts/lib/markdown-sections.js');

const SPEC = 'docs/routines/fleet-worker.md';
const PREVIEW_BYTES = 2000;
const FIRES = '**Fires:**';
const spec = () => fs.readFileSync(path.join(root, SPEC), 'utf8');
const specHeadings = () => extractHeadings(spec(), SPEC);
const flat = text => text.replace(/\s+/g, ' ').trim();
// The reading order is everything between the title line and the paragraph
// that starts `**Fires:**`.
const readFirst = () => {
  const src = spec();
  const start = src.indexOf('\n') + 1;
  const end = src.indexOf(FIRES);
  assert.ok(src.startsWith('# '), `${SPEC} starts with its title`);
  assert.ok(end > start, `${SPEC} has a ${FIRES} paragraph below its title`);
  return flat(src.slice(start, end));
};
const specSection = name => {
  const found = specHeadings().find(h => h.heading === name);
  assert.ok(found, `${SPEC} has a "${name}" section`);
  return flat(spec().split('\n').slice(found.startLine, found.endLine).join('\n'));
};

test('the spec opens with its reading order, inside the 2 KB a cloud session is shown', () => {
  const src = spec();
  const block = readFirst();
  assert.ok(block.startsWith('**Read this first.**'), 'the reading order sits directly under the title');
  const firesAt = Buffer.byteLength(src.slice(0, src.indexOf(FIRES)), 'utf8');
  assert.ok(firesAt < PREVIEW_BYTES, `${FIRES} starts at byte ${firesAt}: the reading order must end inside the first ${PREVIEW_BYTES}`);
  assert.ok(Buffer.byteLength(block, 'utf8') < 1800, 'the reading order stays under 1,800 bytes');
  for (const phrase of [
    '> /tmp/fw.md', "`grep -n '^##' /tmp/fw.md`", 'Before listing a single issue or PR, read in full, in file order',
    '[`memory-promotion.md`](memory-promotion.md) first', 'A run with no role reads everything.',
    'A section not read has not been followed.',
  ]) assert.ok(block.includes(phrase), `missing: ${phrase}`);
});

test('the reading order names every ## section of the spec, in file order, and none that is not there', () => {
  const headings = specHeadings().map(h => h.heading);
  assert.ok(headings.length >= 7, `expected the spec's sections, got ${headings.length}`);
  // The block quotes section names, and nothing else, in double quotes.
  const named = [...readFirst().matchAll(/"([^"]+)"/g)].map(m => m[1]);
  for (const h of headings) assert.ok(named.includes(h), `the reading order must name "${h}"`);
  for (const n of named) assert.ok(headings.includes(n), `the reading order names "${n}", which is not a ## heading of ${SPEC}`);
  assert.deepEqual([...new Set(named)], headings, 'first mentions follow the file order');
});

test('every summary carries a Repos: line counted against repos.yml, never against the attached repos', () => {
  const summary = specSection('Summary');
  for (const phrase of [
    '**Always, every role, on its own line:** `Repos: reached <n> of <m>`',
    'the count of names under `cron_coverage.fleet`', '`; NOT REACHED: <names>`',
    "never comes from the session's attached repos", 'is a defect in the run',
  ]) assert.ok(summary.includes(phrase), `Summary is missing: ${phrase}`);
  assert.ok(specSection('Constraints').includes("**The list is `repos.yml`'s, never the session's attached repos.**"),
    'Constraints says where the repo list comes from');
  // The memory role's nothing-waiting run reads only its entry file, so the same count is stated there.
  const promotion = flat(fs.readFileSync(path.join(root, 'docs/routines/memory-promotion.md'), 'utf8'));
  for (const phrase of [
    '`Memory promotion: nothing waiting (<n> of <m> repos read)`',
    "`<m>` is the count of names under `cron_coverage.fleet`, never the count of the session's attached repos",
    'The summary has the `Repos:` line and the `Issues:` line, and no `Lessons:` line.',
    // fleet-worker.md's opening hands the memory role to this file, so this
    // file's read list must include the opening, where the run order lives.
    '- the opening above the first `##` heading, which states the run order',
    '- the opening of "The PR pass"',
  ]) assert.ok(promotion.includes(phrase), `memory-promotion.md is missing: ${phrase}`);
  // The line's <m> is a real count today, so the rule cannot rot into an empty list.
  const fleet = YAML.parse(fs.readFileSync(path.join(root, 'repos.yml'), 'utf8')).cron_coverage.fleet;
  assert.ok(Array.isArray(fleet) && fleet.length >= 10 && new Set(fleet).size === fleet.length);
});
