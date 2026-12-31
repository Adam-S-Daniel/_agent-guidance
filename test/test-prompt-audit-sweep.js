#!/usr/bin/env node
'use strict';

// Policy checks for the prompt-audit sweep (ADR 0017): the sweep spec, the
// changelog routine's step 4a that fires it, and the ADR index. Markdown is
// parsed with markdown-it, never scanned by line. PROMPT_AUDIT_MUTATION
// alters one in-memory document so a negative control can prove a check
// fails; live files are never written.

const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { spawnSync } = require('node:child_process');
const MarkdownIt = require('markdown-it');
const YAML = require('yaml');

const root = path.resolve(__dirname, '..');
const md = new MarkdownIt();
const spec = 'docs/routines/prompt-audit-sweep.md';
const routine = 'docs/reference/agent-changelog-routine.md';
const adr = 'docs/decisions/0017-prompt-audit-runs-as-an-event-triggered-sweep.md';
const runs = 'docs/reference/prompt-audit-runs.md';
const index = 'docs/decisions/README.md';
const worker = 'docs/routines/fleet-worker.md';
const issueWorker = 'docs/reference/agent-issue-worker.md';
const adr25 = 'docs/decisions/0025-a-cloud-fleet-worker-merges-narrow-instruction-fixes.md';
const adr28 = 'docs/decisions/0028-the-fleet-worker-merges-skill-guidance-and-partial-fixes.md';

const mutations = {
  mergeall: [worker, '**Merge only what the merge rule (below) allows.**', '**Merge any green PR.**'],
  approve: [worker, 'never\n  approve a deployment waiting on an environment', 'approve\n  a deployment waiting on an environment'],
  stamp: [worker, 'exactly `Independent review: CLEAN at <the full head sha>`', 'exactly `Independent review: CLEAN`'],
  managed: [worker, 'below the `## Repo-specific additions` heading in both', 'anywhere in'],
  frontmatter: [worker, 'is byte-identical in the base and the\n     head', 'may change in the base and the\n     head'],
  allowlist: [worker, 'whose diff\n     only removes lines', 'whose diff\n     changes any lines'],
  noverdict: [worker, 'post nothing: the PR has no stamp, so it is never merged', 'merge it anyway'],
  guidanceappend: [worker, '`docs/guidance-impact.md`, whose diff only adds lines', '`docs/guidance-impact.md`, any change'],
  nodelete: [worker, 'No file is deleted or renamed.', 'Files may be deleted.'],
  dependabot: [worker, 'Skip Dependabot PRs:', 'Include Dependabot PRs:'],
  expected: [worker, 'with `expected_head_sha` set to the head you read', 'with no expected head'],
  once: [worker, '**Only a\nPR that just gained the label is news.**', '**Every labeled PR is news.**'],
  issueonce: [worker, '**Only an issue that just\ngained the label is news.**', '**Every blocked issue is news.**'],
  issueonhold: [worker, '`on-hold` issues\nleft out', '`on-hold` issues\nincluded'],
  joblink: [worker, '`https://github.com/<owner>/<repo>/actions/runs/<run_id>/job/<job_id>`', 'the PR page'],
  owners: [spec, 'and `jodidaniel`, and holds', 'and holds'],
  diffs: [spec, 'never apply one, in whole or in part', 'apply it when confident'],
  label: [routine, '- **No label.** It is not `agent-ready`', '- **Label `agent-ready`.** It is'],
  prefix: [routine, '**Title:** `Prompt-audit sweep trigger: Claude', '**Title:** `Prompt audit trigger: Claude'],
  warn: [adr, '**warns and never blocks**', '**blocks**'],
  payload: ['.github/workflows/prompt-audit-fire.yml', "'{text: $t}'", "'{text: ($t + \" DRY_RUN\")}'"],
  index: [index, '| [0016](0016-the-freshest', '| [0017](0016-the-freshest'],
  dedupe: [spec, '`^Prompt-audit sweep \\d{4}-\\d{2}-\\d{2}: `', '`^Prompt-audit sweep `'],
  canonical: [spec, 'dedupe on `full_name`', 'take the first that answers'],
  private: [spec, 'name a private repo and its finding count **only**', 'name a private repo with its findings'],
  pushonly: [spec, '**Push only to `Adam-S-Daniel/_agent-guidance`.**', '**Push to any reached repo.**'],
  fixed: [spec, '`git merge-base --is-ancestor <sha> origin/persistent/prompt-audit-runs`', '`git merge-base --is-ancestor <sha> origin/main`'],
  fforce: [spec, 'Never force it.', 'Force it when needed.'],
  retry: [spec, 'Try at most 3 times;', 'Try as often as needed;'],
  nestedmodel: [spec, '  --model sonnet \\\n', ''],
  sixhours: [spec, 'started less than 6 hours ago means', 'started less than 6 days ago means'],
  nopr: [spec, '- no pull request: the sweep never opens, updates or merges one;', '- one draft pull request, which the sweep may update;'],
  skip: [spec, 'second one: comment on it instead,', 'second one: skip the repo instead,'],
  newonly: [spec, 'The comment holds only findings that neither', 'The comment repeats every finding, including ones that neither'],
  relabel: [spec, "Never change that issue's labels, title or body.", 'Relabel it as needed.'],
  closeall: [spec, 'leave the issue\n  open and add the `agent-ready` label', 'close the issue\n  and add the `agent-ready` label'],
  skillimpact: [worker, '`docs/skill-impact.md`, whose diff only\n     adds lines', '`docs/skill-impact.md`, any change'],
  refsrequeue: [worker, 'swap\n`agent-working` for `agent-ready`', 'leave\n`agent-working` on the issue, not'],
  protectedsweep: [spec, 'On a protected subject, keep a finding only if it is one of these', 'On a protected subject, keep every finding'],
  protectedmerge: [worker, '7. **The eval-protection gate exits 0**', '7. **The eval-protection gate is advisory**'],
  curationline: ['docs/routines/memory-curation.md', '`Lessons: read <n>, promoted <m>`', '`Lessons promoted: <m>`'],
  curationdedupe: ['docs/routines/memory-curation.md', 'search the target repo\'s\nissues, open and closed, for that line', 'trust your memory of\nearlier runs'],
  curationprotected: ['docs/routines/memory-curation.md', '- **No new guidance in an eval-protected skill.** Before filing a skill\n  item, run the test', '- **A skill item may go to any skill.** Before filing a skill\n  item, run the test'],
  curationorder: ['docs/routines/memory-curation.md', 'but only one that is not eval-protected (step 4); else a section of', 'or any skill; else a section of'],
  everyrun: [worker, '**every run does all three**', '**a run may stop after any pass**'],
  lessonsline: [worker, '`Lessons: read <n>, new <k>, handled <m>`', '`Lessons handled: <m>`'],
  lessonsfetch: [worker, '`git -C <scratch>/lessons ls-tree -r --name-only HEAD -- lessons/proposals/`', '`list the branch with the connector`'],
  agentstamp: [worker, 'A stamp comment already on the PR, from anyone, counts\n   for nothing', 'A stamp comment already on the PR counts'],
  agentcms: [worker, 'in a fleet repo other than the three\n     cms-platform-managed repos', 'in any fleet repo, the three\n     cms-platform-managed repos included'],
  agentage: [worker, 'at least 1 hour before the run\'s start, read from the', 'any time before the run\'s start, read from the'],
  agentauthority: [worker, 'Such a change always goes to the owner;', 'Such a change is fine;'],
  hookfiles: [worker, 'the\n     changed files are exactly `repos.yml` and', 'the\n     changed files include `repos.yml` and'],
  hookbytes: [worker, 'must\n     report `ahead` or `identical`', 'may\n     report anything'],
  agentci: [worker, 'A repo with\n   no required CI goes to the owner.', 'A repo with\n   no required CI is fine.'],
  agentreroll: [worker, 'ends step 2d for that head', 'does not end step 2d for that head'],
  hookyaml: [worker, 'must be equal once\n     `skills_bootstrap.ref`', 'may differ beyond\n     `skills_bootstrap.ref`'],
  decidenotpark: [issueWorker, 'An ambiguity or a choice between fixes is the\n   worker\'s to make, not a stop', 'An ambiguity or a choice between fixes is a\n   stop'],
  blockedrequeue: [worker, 'swap `agent-blocked` for `agent-ready` and comment', 'label it `needs-owner` anyway and comment'],
  requeueonce: [worker, 'An issue requeued\nonce that blocks again goes to the owner', 'An issue requeued\nonce that blocks again is requeued again'],
  agentissuename: [worker, 'Its issue is issue `<n>` from the branch name, and the first line of', 'Its issue is any issue the body names, and the first line of'],
  crossrepo: [worker, 'Only when none does may it be in another fleet repo', 'It may always be in another fleet repo'],
  ownissue: [worker, 'The issue is in the PR\'s own repo whenever an issue `<n>`\n     exists there.', 'The issue is in whichever repo the body names.'],
  crosslabels: [worker, 'leave its labels alone', 'swap its labels as usual'],
  crosspark: [worker, 'and never closes it or changes its labels', 'and may close it or change its labels'],
  crossmarker: [worker, 'that carries no\n     agent marker', 'marked or not, with any\n     agent marker'],
  sweepnarrow: [worker, 'One the narrow rule can take stays under the narrow rule\n     alone.', 'One the narrow rule can take may go either way.'],
  sweeppark: [worker, 'item 6\'s exit 2 parks it as\n     step 2c does', 'item 6\'s exit 2 sends it to\n     the owner as usual'],
  agentissuerefs: [worker, 'After merging an\n`agent/issue-*` PR, handle its issue as step 2b does', 'After merging an\n`agent/issue-*` PR, leave its issue alone'],
  agentissue: [worker, 'A sweep or memory-promotion fix is this kind only when the narrow rule\n     cannot take it', 'A sweep or memory-promotion fix is this kind always, even when the narrow rule\n     can take it'],
  noskipissue: [worker, '**A run never skips the issue pass while its role has a candidate.**', '**A run may skip the issue pass when time is short.**'],
  issuesline: [worker, '`Issues: candidates <n>, taken <k>`', '`Issues taken: <k>`'],
  issuefirst: [worker, 'Start it before\n   reading any PR.', 'Start it after\n   the PR pass.'],
  sameRunSkip: [worker, "**It skips the PRs this run's issue pass opened**", "**It reviews the PRs this run's issue pass opened**"],
  oldestfirst: [worker, '**The oldest candidate is taken first**', '**Any candidate may be taken first**'],
  kitauthor: [worker, "Its author's login is `<app_slug>[bot]` and the author's `type` is\n   `Bot`.", 'Its author may be anyone.'],
  kitconfig: [worker, 'merge nothing under this block', 'merge them under this block anyway'],
  kitprivate: [worker, 'It changes neither `export/manifests/agentskills-private.yml` nor any', 'It may change `export/manifests/agentskills-private.yml` or any'],
  kitpins: [worker, 'A sha that is not on the\n   source\'s default branch goes to the owner.', 'A sha need not be on the\n   source\'s default branch.'],
  kitmarker: [worker, '<!-- kit-only:end -->\n', ''],
  oldtriggers: [routine, 'window only if it changes what `/doctor prompt-audit`', 'window if it adds a model or changes what `/doctor prompt-audit`'],
  loadcounts: [routine, 'These do not count:', 'These count too:'],
  skiptriggered: [spec, 'started audits every repo, because its release', 'started skips them too, although its release'],
  skipdry: [spec, 'and a `DRY_RUN` skips nothing', 'and a `DRY_RUN` skips them too'],
  skipowed: [spec, 'A manual run also skips nothing\n   while', 'A manual run skips them even\n   while'],
  skipchain: [spec, 'is not an audit: look past it', 'counts as an audit'],
  skipunread: [spec, 'or a commit that cannot be read', 'but not a commit that cannot be read'],
  skipclean: [spec, 'A `NOT REACHED` or `unchanged since` repo is never', 'A `NOT REACHED` repo is never'],
  argv: ['.github/workflows/prompt-audit-fire.yml', "curl -sS --config - -o", 'curl -sS -H "Authorization: Bearer $FIRE_BEARER" -o'],
};

const read = name => {
  let source = fs.readFileSync(path.join(root, name), 'utf8');
  const mutation = mutations[process.env.PROMPT_AUDIT_MUTATION];
  if (mutation && mutation[0] === name) {
    assert.ok(source.includes(mutation[1]), `mutation anchor missing: ${mutation[1]}`);
    source = source.replace(mutation[1], mutation[2]);
  }
  return source;
};
const parsed = new Map();
const tokens = name => {
  if (!parsed.has(name)) parsed.set(name, md.parse(read(name), {}));
  return parsed.get(name);
};
function section(name, heading) {
  const all = tokens(name);
  const start = all.findIndex((t, i) => t.type === 'heading_open' && all[i + 1].content === heading);
  assert.notEqual(start, -1, `${name}: missing heading ${heading}`);
  const end = all.findIndex((t, i) => i > start && t.type === 'heading_open' && t.tag <= all[start].tag);
  return all.slice(start + 3, end < 0 ? undefined : end);
}
const prose = list => list.filter(t => t.type === 'inline').map(t => t.content).join(' ').replaceAll('\n', ' ');
function includes(text, phrases) {
  for (const phrase of phrases) assert.ok(text.includes(phrase), `missing: ${phrase}`);
}
const links = list => list.flatMap(t => t.children || []).filter(c => c.type === 'link_open').map(c => c.attrGet('href'));

test('sweep covers the declared fleet across both owners', () => {
  const body = prose(section(spec, 'Repos considered'));
  includes(body, ["`cron_coverage.fleet` key on `origin/main`", '`Adam-S-Daniel` and `jodidaniel`', 'Never guess the owner', 'never treated as clean', 'dedupe on `full_name`', 'one canonical name is one repo']);
  const fleet = YAML.parse(read('repos.yml')).cron_coverage.fleet;
  assert.ok(Array.isArray(fleet) && fleet.includes('_agent-guidance') && fleet.length >= 10);
  const owners = Object.values(YAML.parse(read('.github/workflows/sync.yml')).jobs)
    .flatMap(job => job.steps).map(step => step.env?.SYNC_OWNERS).filter(Boolean);
  for (const owner of String(owners[0]).split(/[\s,]+/).filter(Boolean)) assert.ok(body.includes(`\`${owner}\``), `owner ${owner} not named`);
});

test('sweep is read-only, never merges, and files one labeled issue per repo', () => {
  includes(prose(section(spec, 'Constraints')), ['never apply one, in whole or in part', 'no pull request: the sweep never opens, updates or merges one', 'one comment on an open earlier sweep issue', 'at most one per repo', 'created with the `agent-ready` label and no other label', 'never fire another routine', 'on-hold']);
  includes(prose(section(spec, '4. Render one issue per repo')), ['One issue per repo', 'still open there', 'Do not apply the audit\'s proposed diff', 'Do not delete dated incident evidence']);
  includes(prose(section(spec, '5. File and verify')), ['`"labels": ["agent-ready"]` in the create call itself', 'raw REST `GET`']);
  includes(prose(section(spec, '3. Route every finding')), ['routes to `_agent-guidance`', '**warns and never blocks**', 'Confidence Low** stays in the run log']);
  // The nested audit is a CLI process of its own: with no --model it runs the
  // account default, not the model set on the task.
  const audit = section(spec, '2. Audit, read-only');
  const command = audit.filter(t => t.type === 'fence').map(t => t.content).find(c => c.includes('claude -p "/doctor prompt-audit'));
  assert.ok(command, 'no fenced nested audit command');
  assert.match(command, /\s--model sonnet\s/, 'the nested audit names no model');
  includes(prose(audit), ['`--model sonnet` matches the model set on the task']);
  includes(prose(section(spec, '0. Before anything else')), ['prints `true`, `firstParty` and either `claude.ai` or `oauth_token`', '`oauth_token` means an OAuth token supplied through the environment', 'BLOCKED: nested claude is not on the subscription (loggedIn=<loggedIn>, apiProvider=<apiProvider>, authMethod=<authMethod>)', '`ANTHROPIC_API_KEY` and `ANTHROPIC_AUTH_TOKEN` must be unset', 'is **not verified**', 'Never imitate the audit']);
});

test('each run logs on persistent/prompt-audit-runs and opens no pull request', () => {
  const branch = 'persistent/prompt-audit-runs';
  const rules = prose(section(spec, 'Constraints'));
  includes(rules, [`on the fixed branch \`${branch}\``, 'Nothing merges that branch', 'deletion-only ruleset on `persistent/**`', 'Pushing a branch the harness did not assign works', 'no pull request: the sweep never opens, updates or merges one', '**Push only to `Adam-S-Daniel/_agent-guidance`.**', 'is read-only', 'never push to a default branch, never force-push, never merge']);
  assert.ok(links(section(spec, 'Constraints')).some(h => h.endsWith('0007-persistent-branches-use-the-persistent-prefix-and-a-deletion-ruleset.md')), 'no link to repo-settings ADR 0007');
  const start = prose(section(spec, '0. Before anything else'));
  includes(start, [`\`${branch}\``, 'Fetch `origin persistent/prompt-audit-runs`', 'create the branch from `origin/main`', 'merge `origin/main` into it with a normal merge commit, never a rebase or a force', 'started less than 6 hours ago', 'BLOCKED: another sweep is in progress (started <time>)', '`abandoned (no result after 6 hours)`', 'push with a plain `git push origin HEAD:persistent/prompt-audit-runs`. Never force it.', 'fast-forward of the head this run just checked', 'A rejected push means another run got there first', 'Try at most 3 times', 'After 3 rejected tries, stop', 'BLOCKED: could not record the start on persistent/prompt-audit-runs (<status>)', 'never a response body', 'Never force-push or delete the branch']);
  const finish = prose(section(spec, '7. Finish'));
  includes(finish, [`\`git merge-base --is-ancestor <sha> origin/${branch}\``, 'No pull request is opened, updated or merged']);
  includes(prose(section(spec, '6. Write the run log')), ['Lines are appended in push order', 'push as a fast-forward (never force)', 'up to 3 times']);
  const all = tokens(spec).flatMap(t => [t, ...(t.children || [])]);
  const text = all.filter(t => t.type === 'inline').map(t => t.content).join(' ');
  for (const gone of ['git branch --show-current', 'sweep PR', 'Prompt-audit sweep: ', 'duplicate start', 'PR body']) {
    assert.ok(!text.includes(gone), `spec still names removed text: ${gone}`);
  }
  const code = all.filter(t => t.type === 'code_inline' || t.type === 'fence').map(t => t.content);
  assert.ok(code.some(c => c === branch || c.includes(`HEAD:${branch}`)), 'spec never names the persistent branch in code');
});

test('an open earlier sweep issue gets a comment of new findings, not a skip', () => {
  const step = prose(section(spec, '4. Render one issue per repo'));
  includes(step, ['do not file a second one: comment on it instead', 'at most one open sweep issue', 'The comment holds only findings that neither the body nor an earlier comment already lists', 'headed `Prompt-audit sweep <date>: <n> new findings`', 'same lint and private-repo rules', 'post no comment and log `still open: <link>, no new findings`', 'log `updated: <link>`', "Never change that issue's labels, title or body", 'agent-working', 'still comment', 'found again by the next sweep, because the audit re-reads the files', 'A trigger issue', 'never counts as an earlier sweep issue']);
  assert.ok(!step.includes('deferred:'), 'step 4 still defers');
  includes(prose(section(spec, '5. File and verify')), ['Under `DRY_RUN`, skip this step: no issue and no comment', 'REST `GET` of that comment']);
  includes(prose(section(spec, 'Constraints')), ['one comment on an open earlier sweep issue in a repo in **Repos considered**', 'carrying only new findings', "never changes that issue's labels, title or body", 'nothing else on any issue it did not create']);
  includes(prose(section(spec, '6. Write the run log')), ['`updated: <link>`', '`still open: <link>, no new findings`']);
});

test('a trigger issue with hands-on checks stays open and gets agent-ready', () => {
  const finish = prose(section(spec, '7. Finish'));
  includes(finish, ['comment `Swept: <run-log line link and issue links>`', 'any item other than the one about the sweep logging a result is still unchecked (`- [ ]`)', 'leave the issue open and add the `agent-ready` label', 'Otherwise close it as completed', 'On a `BLOCKED` stop, comment the `BLOCKED` line and leave it open with no label', 'Under `DRY_RUN`, change nothing on it']);
  includes(prose(section(spec, 'Constraints')), ['then either its closing or the `agent-ready` label']);
  includes(finish, ['names a question the audit did not answer', 'as a `- [ ]` item in the `Swept:` comment']);
  includes(prose(section(spec, 'Switches')), ['change nothing on the trigger issue']);
});

test('earlier-sweep dedupe matches sweep issues but never the trigger issue', () => {
  const text = prose(section(spec, '4. Render one issue per repo'));
  const pattern = text.match(/regular expression `([^`]+)`/);
  assert.ok(pattern, 'no dedupe pattern');
  const re = new RegExp(pattern[1]);
  const title = text.match(/\*\*Title:\*\* `Prompt-audit sweep <date>: ([^`]+)`/);
  assert.ok(title, 'no sweep issue title');
  assert.ok(re.test(`Prompt-audit sweep 2026-10-05: ${title[1].replace('<n>', '3')}`), 'pattern misses a sweep issue');
  const trigger = prose(section(routine, '4a. Fire the prompt-audit sweep')).match(/\*\*Title:\*\* `([^`]+)`/)[1];
  assert.ok(!re.test(trigger.replace('<version or range>', '2.1.290').replace('<what changed>', 'adds a prompt-audit check')), 'pattern defers on the trigger issue');
});

test('only a change to the audit itself starts a sweep; other bullets go through ordinary triage', () => {
  const step = prose(section(routine, '4a. Fire the prompt-audit sweep'));
  includes(step, [
    'only if it changes what `/doctor prompt-audit` (or `/checkup prompt-audit`) itself checks, or how it reports',
    'These do not count: a new model, or a change to the default model or a model alias; a change to how instruction files, skills or memory files load.',
    'it cannot answer how a session behaves',
    'still goes through ordinary triage: where it affects a repo, it gets its own group and issue',
    'the run log records `sweep: none`',
  ]);
  for (const [doc, text] of [[routine, prose(tokens(routine))], [spec, prose(tokens(spec))]]) {
    includes(text, ['Claude Code release changes what the prompt audit itself checks or how it reports']);
    for (const gone of ['changes models, `/doctor` or instruction-file loading', 'changes something this audit measures against', 'A fix that changes **what loads** does count']) {
      assert.ok(!text.includes(gone), `${doc} still describes the old trigger list: ${gone}`);
    }
  }
  includes(prose(section(adr, 'Addendum (2026-12-28): only a change to the audit itself starts a sweep')), ['narrowed the Decision\'s trigger list', 'still audits every repo']);
});

test('a manual live run skips a repo unchanged since its last real audit; a triggered run and a DRY_RUN skip none', () => {
  const start = prose(section(spec, '0. Before anything else'));
  includes(start, [
    '**Skip unchanged repos, in a manual live run only.**',
    'A run a trigger issue started audits every repo, because its release changed the audit\'s own checks',
    'a `DRY_RUN` skips nothing',
    'A manual run also skips nothing while an open trigger issue has no `Swept:` comment',
    'newest run-log line that is live (no `DRY_RUN`), ended plain `done`, and gives the repo a `reached <sha>` with no `not audited` path',
    'An `unchanged since <sha>` entry is not an audit: look past it.',
    '`git diff --name-only --no-renames <sha> HEAD`',
    'exits 0 and names no file on step 1\'s list, a deleted one included',
    'log `unchanged since <sha>, not audited again`, with that same sha',
    'audit the repo: no such line, no sha (private repos record none), or a commit that cannot be read',
    'smallest reached repo that item 3 did not skip',
  ]);
  // The probe is a repo's audit, so the skip has to be decided before it.
  assert.ok(start.indexOf('**Skip unchanged repos') < start.indexOf('**Probe the executor,**'), 'the skip is decided after the probe audit');
  includes(prose(section(spec, 'Repos considered')), ['`unchanged since <sha>, not audited again`: reached, and skipped', 'A `NOT REACHED` or `unchanged since` repo is never treated as clean']);
  includes(prose(section(spec, '2. Audit, read-only')), ['and any that step 0, item 3 skipped']);
  includes(prose(section(spec, '6. Write the run log')), ['An unchanged repo gets no `reached <sha>` and no finding count']);
});

test('private repos appear in public outputs as name and count only', () => {
  const text = prose(section(spec, 'Private repos'));
  includes(text, ['`private` field is `true` at run time', 'never rely on that list, read the field', 'name a private repo and its finding count **only**', 'the run log, `_agent-guidance`\'s issue', 'including a cross-repo item', 'push notification', 'no quote, no path']);
  includes(prose(section(spec, '6. Write the run log')), ['A private repo gets `private, reached` and its finding count']);
  includes(prose(section(adr, 'Decision')), ['names a private repo', 'finding count **only** in every public output']);
});

test('trigger issue prefix and payload agree between the routine and the sweep', () => {
  const step = section(routine, '4a. Fire the prompt-audit sweep');
  const title = prose(step).match(/\*\*Title:\*\* `([^`]*?: )/);
  assert.ok(title, 'routine names no trigger-issue title');
  const accepted = prose(section(spec, 'The trigger')).match(/title starts with exactly `([^`]+)`/);
  assert.ok(accepted, 'sweep names no accepted title prefix');
  assert.equal(title[1], accepted[1]);
  includes(prose(step), ['**No label.** It is not `agent-ready`', 'never fires by hand', 'File nothing, so nothing fires', 'Codex releases never fire it', '`sweep: requested <issue link>`']);
  includes(prose(section(routine, 'Constraints')), ['which it files with no label at all', 'The run fires no routine']);
});

const fireWorkflow = '.github/workflows/prompt-audit-fire.yml';
const fireDoc = () => YAML.parse(read(fireWorkflow));
const fireStep = () => fireDoc().jobs.fire.steps[0];

test('the fire workflow is narrow: owner-only trigger issues, no uses, no interpolation in run', () => {
  const doc = fireDoc();
  assert.deepEqual(Object.keys(doc.on).sort(), ['issues', 'workflow_dispatch']);
  assert.deepEqual(doc.on.issues.types, ['opened']);
  assert.equal(doc.on.workflow_dispatch.inputs.issue_number.required, false);
  assert.deepEqual(Object.keys(doc.on.workflow_dispatch.inputs).sort(), ['dry_run_scope', 'issue_number']);
  assert.deepEqual(doc.permissions, {});
  const job = doc.jobs.fire;
  assert.deepEqual(job.permissions, { issues: 'write' });
  assert.equal(job['runs-on'], 'ubuntu-24.04');
  assert.equal(job.concurrency['cancel-in-progress'], false);
  assert.ok(job.concurrency.group.includes('issue.number') && job.concurrency.group.includes('inputs.issue_number'));
  includes(job.if, ["startsWith(github.event.issue.title, 'Prompt-audit sweep trigger: ')", "github.event.issue.user.login == 'Adam-S-Daniel'", "github.event.issue.author_association == 'OWNER'"]);
  assert.equal(doc.jobs.fire.steps.length, 1);
  for (const step of Object.values(doc.jobs).flatMap(j => j.steps)) {
    assert.ok(!('uses' in step), 'the fire workflow must have no uses: step');
    assert.ok(!/\$\{\{/.test(step.run), 'no ${{ }} expression may reach a run: block');
  }
  assert.equal(fireStep().env.FIRE_BEARER, '${{ secrets.PROMPT_AUDIT_SWEEP_FIRE_BEARER }}');
  assert.equal(fireStep().env.FIRE_URL, '${{ vars.PROMPT_AUDIT_SWEEP_FIRE_URL }}');
});

// Runs the workflow's own script with a fake gh and curl on PATH.
function runFire({ issue, comments = [], url = 'https://api.example.com/fire', bearer = 'placeholder-value', status = 200, dispatch = false, inputs }) {
  const temp = fs.mkdtempSync(path.join(os.tmpdir(), 'sweep-fire-test-'));
  try {
    const log = path.join(temp, 'calls.jsonl');
    const state = path.join(temp, 'state.json');
    fs.writeFileSync(state, JSON.stringify({ issue, comments, status }));
    fs.writeFileSync(path.join(temp, 'curl'), `#!/usr/bin/env node
const fs = require('node:fs');
const args = process.argv.slice(2);
const config = args[args.indexOf('--config') + 1] === '-' ? fs.readFileSync(0, 'utf8') : '';
fs.appendFileSync(process.env.TEST_LOG, JSON.stringify({ tool: 'curl', args, config }) + '\\n');
const { status } = JSON.parse(fs.readFileSync(process.env.TEST_STATE, 'utf8'));
fs.writeFileSync(args[args.indexOf('-o') + 1], '{"claude_code_session_url":"https://claude.ai/code/session_x","secret_field":"response-canary"}');
process.stdout.write(String(status));
`, { mode: 0o755 });
    fs.writeFileSync(path.join(temp, 'gh'), `#!/usr/bin/env node
const fs = require('node:fs');
const args = process.argv.slice(2);
fs.appendFileSync(process.env.TEST_LOG, JSON.stringify({ tool: 'gh', args }) + '\\n');
const st = JSON.parse(fs.readFileSync(process.env.TEST_STATE, 'utf8'));
if (args[0] === 'api' && args.some(a => a.endsWith('/comments'))) process.stdout.write(st.comments.join('\\n') + '\\n');
else if (args[0] === 'api') process.stdout.write(JSON.stringify(st.issue));
`, { mode: 0o755 });
    const event = path.join(temp, 'event.json');
    fs.writeFileSync(event, JSON.stringify(dispatch
      ? { repository: { full_name: 'Adam-S-Daniel/_agent-guidance' }, inputs: inputs || { issue_number: String(issue.number) } }
      : { repository: { full_name: 'Adam-S-Daniel/_agent-guidance' }, issue: { number: issue.number } }));
    const result = spawnSync('bash', ['-c', fireStep().run], { encoding: 'utf8', env: {
      PATH: [temp, process.env.PATH].join(path.delimiter), TEST_LOG: log, TEST_STATE: state,
      GITHUB_EVENT_PATH: event, GITHUB_EVENT_NAME: dispatch ? 'workflow_dispatch' : 'issues',
      GH_TOKEN: 'placeholder-token', FIRE_URL: url, FIRE_BEARER: bearer } });
    const calls = fs.existsSync(log) ? fs.readFileSync(log, 'utf8').split('\n').filter(Boolean).map(l => JSON.parse(l)) : [];
    return { result, calls, curl: calls.filter(c => c.tool === 'curl'), posted: calls.filter(c => c.tool === 'gh' && c.args[0] === 'issue') };
  } finally { fs.rmSync(temp, { recursive: true, force: true }); }
}
const triggerIssue = (over = {}) => ({ number: 7, title: 'Prompt-audit sweep trigger: Claude Code 2.1.999 adds a prompt-audit check', user: { login: 'Adam-S-Daniel' }, author_association: 'OWNER', html_url: 'https://github.com/Adam-S-Daniel/_agent-guidance/issues/7', ...over });
const commentBody = call => call.args[call.args.indexOf('--body') + 1];

test('the fire workflow sends only the issue URL, keeps the bearer off argv and out of every output, and comments once', () => {
  const { result, curl, posted } = runFire({ issue: triggerIssue() });
  assert.equal(result.status, 0, result.stderr);
  for (const text of [result.stdout, result.stderr, ...posted.map(commentBody)]) {
    for (const canary of ['placeholder-value', 'response-canary']) assert.ok(!text.includes(canary), `leaked ${canary}`);
  }
  assert.equal(curl.length, 1);
  const { args, config } = curl[0];
  assert.deepEqual(JSON.parse(args[args.indexOf('-d') + 1]), { text: 'https://github.com/Adam-S-Daniel/_agent-guidance/issues/7' });
  assert.ok(!args.some(a => a.includes('placeholder-value')), 'bearer must not be in curl argv');
  assert.equal(config, 'header = "Authorization: Bearer placeholder-value"\n');
  for (const header of ['anthropic-beta: experimental-cc-routine-2026-04-01', 'anthropic-version: 2023-06-01', 'Content-Type: application/json']) {
    assert.ok(args.includes(header), `missing header ${header}`);
  }
  assert.equal(args[args.indexOf('-X') + 1], 'POST');
  assert.ok(args.some(a => a === 'https://api.example.com/fire'), 'curl must POST to the configured fire URL');
  assert.equal(posted.length, 1);
  assert.equal(commentBody(posted[0]), '<!-- prompt-audit-fired -->\nPrompt-audit sweep started: https://claude.ai/code/session_x');
});

test('the fire workflow skips an issue it already fired for and anything that is not the owner\'s trigger issue', () => {
  const again = runFire({ issue: triggerIssue(), comments: ['<!-- prompt-audit-fired -->\nPrompt-audit sweep started: https://claude.ai/code/session_y'] });
  assert.equal(again.result.status, 0, again.result.stderr);
  assert.deepEqual([again.curl.length, again.posted.length], [0, 0]);
  for (const [name, over] of [['title', { title: 'Something else' }], ['author', { user: { login: 'someone-else' } }], ['association', { author_association: 'CONTRIBUTOR' }], ['pull request', { pull_request: {} }]]) {
    for (const dispatch of [false, true]) {
      const run = runFire({ issue: triggerIssue(over), dispatch });
      assert.notEqual(run.result.status, 0, `${name} (dispatch ${dispatch}) must not fire`);
      assert.deepEqual([run.curl.length, run.posted.length], [0, 0], name);
    }
  }
  assert.equal(runFire({ issue: triggerIssue(), dispatch: true }).curl.length, 1);
});

test('a dry-run dispatch fires only the two switches, touches no issue, and refuses anything else', () => {
  const dry = (inputs, over = {}) => runFire({ dispatch: true, inputs, ...over });
  const ok = dry({ issue_number: '', dry_run_scope: 'adam-agentskills,_agent-guidance,cms-platform' });
  assert.equal(ok.result.status, 0, ok.result.stderr);
  assert.equal(ok.curl.length, 1);
  const { args, config } = ok.curl[0];
  assert.deepEqual(JSON.parse(args[args.indexOf('-d') + 1]), { text: 'DRY_RUN SCOPE=adam-agentskills,_agent-guidance,cms-platform' });
  assert.ok(!args.some(a => a.includes('placeholder-value')), 'bearer must not be in curl argv');
  assert.equal(config, 'header = "Authorization: Bearer placeholder-value"\n');
  assert.equal(ok.calls.filter(c => c.tool === 'gh').length, 0, 'a dry run reads and comments on no issue');
  for (const canary of ['placeholder-value', 'response-canary', 'session_x']) assert.ok(!(ok.result.stdout + ok.result.stderr).includes(canary), `leaked ${canary}`);
  for (const scope of ['a b', 'a, b', 'a,', ',a', 'a;b', 'a\nb', 'o/r', '$(id)']) {
    const run = dry({ dry_run_scope: scope });
    assert.notEqual(run.result.status, 0, `${JSON.stringify(scope)} must be refused`);
    assert.equal(run.calls.length, 0);
  }
  for (const [inputs, over] of [[{ issue_number: '7', dry_run_scope: 'a' }], [{}], [{ dry_run_scope: 'a' }, { url: '' }], [{ dry_run_scope: 'a' }, { bearer: '' }]]) {
    const run = dry(inputs, over);
    assert.notEqual(run.result.status, 0);
    assert.equal(run.calls.length, 0);
  }
  const failed = dry({ dry_run_scope: 'a' }, { status: 401 });
  assert.notEqual(failed.result.status, 0);
  assert.ok(failed.result.stdout.includes('dry run fire failed (HTTP 401)') && !failed.result.stdout.includes('response-canary'));
});

test('the fire workflow comments and fails instead of firing when unconfigured, and fails on a bad status', () => {
  for (const missing of [{ url: '' }, { bearer: '' }]) {
    const run = runFire({ issue: triggerIssue(), ...missing });
    assert.notEqual(run.result.status, 0, 'an unconfigured fire must fail the run, not pass it');
    assert.equal(run.curl.length, 0);
    assert.equal(run.posted.length, 1);
    assert.ok(commentBody(run.posted[0]).includes('start the sweep by hand'));
    assert.ok(commentBody(run.posted[0]).includes('re-run this workflow with this issue\'s number'));
    assert.ok(!commentBody(run.posted[0]).includes('<!-- prompt-audit-fired -->'));
    assert.ok(run.result.stdout.includes('fire URL or bearer not configured'));
  }
  const failed = runFire({ issue: triggerIssue(), status: 401 });
  assert.notEqual(failed.result.status, 0);
  assert.equal(failed.posted.length, 1);
  assert.equal(commentBody(failed.posted[0]), 'Prompt-audit sweep fire failed (HTTP 401)');
  assert.ok(!failed.posted.map(commentBody).join('').includes('response-canary'));
});

test('ADR 0017 records the trigger, subscription usage and warn-only checks', () => {
  includes(prose(section(adr, 'Decision')), ['**no schedule**', 'The changelog routine fires it', 'The owner starts it by hand', 'subscription', '`agent-ready`', '**warns and never blocks**', 'never merges or auto-merges']);
  includes(prose(section(adr, 'Consequences')), ['`CLAUDE_CODE_REMOTE`', 'never attached to `api.anthropic.com`', 'dedicated `Changelog Routine`', 'metered overage']);
  includes(prose(section(routine, 'The trigger')), ['dedicated `Changelog Routine`', 'plus `api.anthropic.com`', 'It holds no secret']);
  includes(prose(section(adr, 'Addendum (2026-11-04): the fire bearer moves to GitHub Actions')), ['readable by every session', 'never attaches secrets to `api.anthropic.com`', '`prompt-audit-fire.yml`', 'Actions secret']);
  for (const doc of [adr, spec]) {
    for (const href of links(tokens(doc)).filter(h => !/^[a-z]+:/.test(h))) {
      assert.ok(fs.existsSync(path.join(root, path.dirname(doc), href.split('#')[0])), `${doc}: dangling link ${href}`);
    }
  }
  assert.ok(fs.existsSync(path.join(root, runs)));
});

test('every ADR index row is numbered like the file it links', () => {
  const rows = links(tokens(index)).filter(h => /^\d{4}-.*\.md$/.test(h));
  assert.ok(rows.length >= 17);
  const labels = tokens(index).flatMap(t => t.children || []).reduce((acc, c, i, all) => {
    if (c.type === 'link_open' && /^\d{4}-/.test(c.attrGet('href'))) acc.push([all[i + 1].content, c.attrGet('href')]);
    return acc;
  }, []);
  for (const [label, href] of labels) {
    assert.equal(label, href.slice(0, 4), `index row ${label} links ${href}`);
    assert.ok(fs.existsSync(path.join(root, 'docs/decisions', href)), `missing ${href}`);
  }
  assert.ok(rows.includes(path.basename(adr)));
});

test('fleet worker merges only narrow, reviewed instruction fixes and approves nothing', () => {
  includes(prose(section(worker, 'Constraints')), ['**Merge only what the merge rule (below) allows.**', 'never enable auto-merge', 'never force-push', 'Never submit an APPROVE review', 'never approve a deployment waiting on an environment', '`plugin-runtime-review`', 'on-hold']);
  const merge = prose(section(worker, '2. Review and merge a narrow instruction fix'));
  includes(merge, ['`agent/issue-<n>-<slug>`', '`^Prompt-audit sweep \\d{4}-\\d{2}-\\d{2}: `', 'Every changed file is one of these.', 'a `CLAUDE.md` or `AGENTS.md` at any depth', 'a `SKILL.md` at any depth whose frontmatter', 'is byte-identical in the base and the head', '`Refs <owner>/<repo>#<n>`', 'in `_agent-guidance` only, the fleet guidance', 'ADR 0043 retired the `.claude/hooks/fleet-guidance.md` mirror; CI fails if it comes back', '`docs/guidance-impact.md`, whose diff only adds lines', 'no rule is weakened or dropped', 'If the subagent cannot run or gives no verdict, post nothing', 'it is never merged', 'No other file in a skill\'s directory qualifies.', 'a `.freshness-allow.yml` at any depth whose diff only removes lines', 'In a `SKILL.md`, `CLEAN` also requires that the frontmatter is untouched', 'No file is deleted or renamed.', 'below the `## Repo-specific additions` heading in both', 'exactly `Independent review: CLEAN at <the full head sha>`', 'A push after the stamp makes it stale', 'a fresh prompt', 'never this run\'s other context', '`expected_head_sha` set to the reviewed head', 'which squash', 'in `Adam-S-Daniel/adam-agentskills` only', '`docs/skill-impact.md`, whose diff only adds lines', 'the `PURPOSE.md` in the same directory as a changed `SKILL.md`', 'each changed skill has a new `docs/skill-impact.md` entry', 'swap `agent-working` for `agent-ready` and comment which findings the merged PR fixed']);
  const sweepRe = prose(section(spec, '4. Render one issue per repo')).match(/regular expression `([^`]+)`/)[1];
  assert.ok(merge.includes(`\`${sweepRe}\``), 'merge rule and sweep disagree on the sweep issue title');
  includes(prose(section(adr25, 'Decision')), ['separately prompted subagent', 'stays with the owner', 'never approves a deployment']);
  includes(prose(section(adr28, 'Decision')), ['byte-identical', 'only removes lines', 'never approves anything', 'Nothing merges without', 'goes to the owner']);
  includes(prose(section(adr28, 'Addendum (2026-10-28)')), ['in `adam-agentskills` only', 'its diff only adds lines', 'unless each changed skill has a new impact entry', 'swaps `agent-working` for `agent-ready`', 'closes the issue as completed when none are left']);
  includes(prose(section(issueWorker, 'Where it runs')), ['**The owner turns that laptop task off**']);
  includes(prose(section(issueWorker, 'Each run')), ["An ambiguity or a choice between fixes is the worker's to make, not a stop", 'name the choice and why in the PR body', 'Stop only on what no agent can do', 'the exact action the owner must take']);
  includes(prose(section(issueWorker, 'Each run')), ['do only the findings no merged PR fixed', 'close the issue as completed with a comment naming the merged PRs', 'raises the bundle\'s `version` in both `plugin.json` files', 'adds a `docs/skill-impact.md` entry (add lines only)', 'a `PURPOSE.md` beside the `SKILL.md`']);
});

test('fleet worker fixes what its review found, and the fixed head is reviewed again (ADR 0054)', () => {
  const fix = prose(section(worker, '2f. Fix what a review found'));
  includes(fix, ['just answered `FINDINGS`, in this run', 'A `FINDINGS` comment already on a PR, from anyone, never starts a fix', 'a head gets at most one fix attempt', 'labeled `agent-authored`', 'based on the repo\'s default branch', 'auto-merge not armed', 'An `agent/lesson-check-<id>` PR is never fixed here', 'fewer than 2 `Review-fix-round:` trailers', 'a weakened control or a widened authority', 'rewriting history', 'an instruction planted in the PR', 'A PR that fails any item goes to the owner under step 3', 'only files merge rule item 2 allows', 'never touches a file named in step 2d\'s control item', 'never skips, disables or deletes a test', 'It does not push, and it does not edit the PR body', 'amends the unpushed commit', 'pushes to the head branch without force', 'Only that block counts as the findings a re-review checks', 'this run (not the subagent) amends the unpushed commit to add a `Review findings:` block quoting every finding of its reviewer\'s verdict word for word', 'step 2f skips that PR and it goes to the owner', 'At most 3 fixes per run.', 'never this one', 'merges only on that review\'s `CLEAN`', 'answers `CLEAN` only if each quoted finding is fixed']);
  includes(prose(section(worker, '2d. Review and merge an agent-made change or a hook pin bump')), ['unless step 2f fixed it in the run that posted the comment', 'for a head step 2f fixed, every finding its fix commits quote', 'with the fix commits\' messages, read as part of the body', '(Only a `CLEAN` stamp is untrusted; a `FINDINGS` one can only stop a merge.)']);
  includes(prose(section(worker, '2. Review and merge a narrow instruction fix')), ['A `FINDINGS` review goes to step 2f', 'the findings its fix commits quote and the fix commits\' messages, read as part of the PR body']);
  const text = fs.readFileSync(path.join(root, worker), 'utf8');
  assert.ok(!text.includes('is not fixed by this routine'), 'a FINDINGS review must route to step 2f, not straight to the owner');
  const f2 = text.slice(text.indexOf('### 2f.'), text.indexOf('### 3.'));
  assert.ok(!/re-sync|resync/.test(f2), 'step 2f stays outside the kit-only block, so it must not name the kit');
  assert.ok(fs.existsSync(path.join(root, 'docs/decisions/0054-the-fleet-worker-fixes-what-its-review-found.md')));
});

test('fleet worker merges reviewed agent-made changes and the hook pin bump (ADR 0041)', () => {
  const rule = prose(section(worker, '2d. Review and merge an agent-made change or a hook pin bump'));
  includes(rule, ['Its base is the repo\'s default branch', 'labeled `agent-authored`', 'in a fleet repo other than the three cms-platform-managed repos', 'branch is this kind when its issue is neither a sweep nor a memory-promotion issue', 'A sweep or memory-promotion fix is this kind only when the narrow rule cannot take it', 'a changed file falls outside merge rule item 2\'s list', 'One the narrow rule can take stays under the narrow rule alone.', 'also applies every condition step 2a\'s `CLEAN` requires', 'whenever an issue `<n>` exists there', 'older than the PR', 'grants no authority to merge', 'A cross-repo PR uses `Refs`, unless the issue names no repo but the PR\'s.', 'every hunk addresses a finding the named issue lists', 'For a cross-repo `Refs` issue, only comment which findings the merged PR fixed and leave its labels alone; a cross-repo `Closes` issue is still confirmed closed.', 'it only comments on the issue which findings were held, and never closes it or changes its labels', 'item 6\'s exit 2 (except a sweep or memory-promotion fix, which step 2c parks) goes to the owner', 'item 6\'s exit 2 parks it as step 2c does', 'Its issue is issue `<n>` from the branch name, and the first line of', 'Only when none does may it be in another fleet repo', 'is in `Adam-S-Daniel/_agent-guidance` and its body names the PR\'s repo', 'older than the PR, that carries no agent marker', 'Any other first line, issue or repo goes to the owner.', 'except a sweep or memory-promotion fix (item 1), which step 2c parks', 'any issue it closes or refers to carries `on-hold`', 'handle its issue as step 2b does', '`(ADR 0045)` instead', '`agents-md-sync[bot]`', 'head branch `hook-pin-bump/update`', 'every commit on it authored and committed by `agents-md-sync[bot]`', 'the changed files are exactly `repos.yml` and `.claude/hooks/skills-bootstrap.sh`', 'must report `ahead` or `identical`', 'Any mismatch goes to the owner.', 'It is not a draft.', 'carries `on-hold`', 'at least 1 hour before the run\'s start', 'never from the commit\'s own date', 'Items 4 and 5 of the merge rule above hold', 'A repo with no required CI goes to the owner.', 'step 2c does not park it', 'A stamp comment already on the PR, from anyone, counts for nothing', 'a read-only checkout of the head commit', 'never this run\'s other context', 'is itself a finding', 'Its job is to break the change, not approve it.', 'no test skipped, disabled or deleted', 'no `${{ inputs.* }}` or `${{ github.event.* }}`', 'nothing adds an outbound network call', 'released at least 7 days ago', '`scripts/eval-protected.js`', 'Such a change always goes to the owner', 'the frontmatter is untouched and no hunk adds a step', 'a new `docs/guidance-impact.md` entry', 'ends step 2d for that head', 'Exit 1 is no decision: do not merge, and retry next run.', 'Nor is an `agent/lesson-check-<id>` PR or any PR with auto-merge armed', 'must be equal once `skills_bootstrap.ref` and `skills_bootstrap.sha256` are removed', '(ADR 0010\'s own guard)', 'the base copy of the hook beside the head copy', 'no closing keyword except before the issue the PR fixes', 'adds no network access', 'the PR is not merged this run and is retried next run', 'Run the window check of step 2b first', '`expected_head_sha` set to the reviewed head', 'goes to the owner under step 3']);
  includes(prose(section(worker, 'Constraints')), ['Step 2d\'s agent-change rule and step 2e\'s removal rule are part of it.']);
  includes(prose(section(worker, '3. Tell the owner which PRs need him')), ['(or the hook pin bump of step 2d)', 'A step 2d `FINDINGS` review step 2f does not take, a step 2e `FINDINGS` review, a hook pin bump failing step 2d item 1\'s checks, a failed step 2d item 5 or step 2e item 4 or 5, a step 2d item 6 (except a sweep or memory-promotion fix, which step 2c parks) or step 2e item 7 exit 2, or a refused merge does make it one.', 'is a PR that step 2d or step 2e may still merge']);
  const adr41 = 'docs/decisions/0041-the-fleet-worker-merges-reviewed-agent-made-changes.md';
  includes(prose(section(adr41, 'Decision')), ['independent review', 'Opting out is a draft or `on-hold`.', 'still wait for the owner', 'never approves anything']);
  includes(read('docs/decisions/0010-the-hook-pin-is-re-pinned-from-here.md'), ['Superseded in part by\n[0041]']);
});

test("fleet worker merges the kit's re-sync pull requests, named only in repos.yml (ADR 0051)", () => {
  // One balanced block, each marker alone on its line: the kit's export
  // removes whatever sits between them from the copy adopters get.
  const text = read(worker);
  const begin = '<!-- kit-only:begin -->', end = '<!-- kit-only:end -->';
  assert.deepEqual(text.split('\n').filter(line => line.includes('kit-only:')), [begin, end]);
  const from = text.indexOf(begin), to = text.indexOf(end);
  const block = text.slice(from + begin.length, to);
  const outside = text.slice(0, from) + text.slice(to + end.length);
  // The whole rule is inside the block, and inside step 2d.
  for (const word of ['resync/auto', 'resync-fix/', 'kit_resync', 'ADR 0051']) {
    assert.ok(block.includes(word), `the block lacks ${word}`);
    assert.ok(!outside.includes(word), `${word} appears outside the kit-only block`);
  }
  const step = '### 2d. Review and merge an agent-made change or a hook pin bump';
  assert.ok(text.indexOf(step) < from && to < text.indexOf('### 2e. Review and merge a skill removal'));
  includes(prose(md.parse(block, {})), [
    'for the maintenance role',
    'merge nothing under this block',
    '`Kit re-sync: not configured (repos.yml needs kit_resync.repo and kit_resync.app_slug)`',
    'its head is `resync/auto` or starts with `resync-fix/`, on a branch of that same repo, never a fork',
    "Its author's login is `<app_slug>[bot]` and the author's `type` is `Bot`.",
    'with any other author goes to the owner',
    'It is labeled `agent-authored` and auto-merge is not armed.',
    'A PR that changes anything else (a workflow, the export\'s own code, a test, a setup script) goes to the owner.',
    'It changes neither `export/manifests/agentskills-private.yml` nor any file under `starter/agent-skills-private/`.',
    'whose `to` is the file\'s path below `starter/agent-skills-private/`',
    'equals the blob sha of `starter/agent-guidance/<from>` at the head',
    'A deleted or renamed file, or any other file there, goes to the owner.',
    'must report `ahead` or `identical`',
    "A sha that is not on the source's default branch goes to the owner.",
    'Items 2 to 6 of the agent-change rule hold',
    'with the same `FINDINGS` stamp rule and the same shared cap',
    'not to the generated trees',
    'no guard, leak check or test list is loosened or emptied, an allowlist gains an entry only for a path that was never in the kit',
    'quotes or summarizes a file of the private source',
    '`expected_head_sha` set to the reviewed head',
    'a kit re-sync that passed CI and an independent review (ADR 0051).',
    'is treated as the hook pin bump is',
  ]);
  // The repo and the App are configuration: repos.yml names them, the spec
  // and the ADR do not name the App, and the block does not name the repo.
  const repos = YAML.parse(read('repos.yml'));
  const kit = repos.kit_resync;
  assert.deepEqual(Object.keys(kit).sort(), ['app_slug', 'repo']);
  for (const key of ['repo', 'app_slug']) assert.match(kit[key], /^[A-Za-z0-9][A-Za-z0-9._-]*$/, `kit_resync.${key}`);
  assert.ok(repos.cron_coverage.fleet.includes(kit.repo), 'kit_resync.repo is not under cron_coverage.fleet');
  const adr51 = 'docs/decisions/0051-the-fleet-worker-merges-the-kits-re-sync-pull-requests.md';
  for (const name of [worker, adr51]) assert.ok(!read(name).includes(kit.app_slug), `${name} names the App; it belongs in repos.yml only`);
  assert.ok(!block.includes(kit.repo), 'the block names the kit repo; it belongs in repos.yml only');
  includes(prose(section(adr51, 'Decision')), ['behind the same independent review as 0041', '`repos.yml` names them under `kit_resync`', 'goes to the owner', 'The kit does not ship this rule.']);
  includes(prose(section(adr51, 'Consequences')), ['The generated trees are merged unread.', 'it goes to the owner']);
  includes(read('docs/decisions/0041-the-fleet-worker-merges-reviewed-agent-made-changes.md'), ['Widened by [0051]']);
  includes(read(index), ['| [0051](0051-the-fleet-worker-merges-the-kits-re-sync-pull-requests.md) |']);
});

test('fleet worker removes skills the eval verdict retires (ADR 0044)', () => {
  const rule = prose(section(worker, '2e. Review and merge a skill removal'));
  includes(rule, ['its head branch is `retire-skill/<skill>` in that same repo', '`Closes Adam-S-Daniel/skills-evals#<n>`', 'is `retire` or `retire-pending`', 'A fetch that fails or a missing entry is no decision', 'No file that the _agent-guidance sync manages changes', 'every changed file is under `.claude/` or `docs/`', 'without the files under the removed skill\'s directory', 'the symptom and error strings of the skill\'s description included', 'label the PR `loop-withdrawn` and close it without merging', 'Every deleted file is under the skill\'s own directory', 'A run waiting on `plugin-runtime-review` or `regression-review` sends the PR to the owner', 'every remaining reference to the skill by name is repointed or dropped', 'rather than being lost', 'a squash in cms-platform and adamdaniel.ai', 'confirm the skills-evals issue closed', 'A refused merge or a `FINDINGS` review goes to the owner under step 3.']);
  // The lock bumper holds every consumer's updates until this line is there
  // (#488): cms-platform#1401 merged without it and froze both sites' locks.
  includes(rule, ['record the review where the lock bumper looks for it', '`Adversarial-review: pass <link to this run\'s CLEAN comment>`', 'Never write it for a removal this run\'s own subagent did not review.']);
  const issues = prose(section(issueWorker, 'Skill removal issues'));
  includes(issues, ['recorded as an `Adversarial-review: pass <url>` line in the body', 'never write the line itself, since no review has run yet']);
  includes(issues, ['opened by `github-actions[bot]`', '`<!-- skills-evals:retirement-issue:agent -->`', 'or a body that disagrees, is a stop under step 7', 'the one exception to "act only in that issue\'s own repo"', 'other than `retire` or `retire-pending`: comment that, remove `agent-ready`', 'on a branch named `retire-skill/<skill>`', 'moves into that repo\'s `docs/` or `AGENTS.md` first', 'leave the plugin manifests\' `version` alone']);
  includes(prose(section(issueWorker, 'Constraints')), ['The one exception is a skill removal issue']);
  includes(prose(section(worker, '2d. Review and merge an agent-made change or a hook pin bump')), ['Nor is a PR on a `retire-skill/*` branch: only step 2e may merge it.']);
  includes(prose(section(worker, 'The trigger')), ['and retire-skill/* branches for skill removals', 'closing the PRs and issues it says to close']);
  includes(issues, ['are never taken from the body alone', 'leave files the _agent-guidance sync manages alone', 'Never arm auto-merge on it.']);
  const adr44 = 'docs/decisions/0044-the-fleet-worker-removes-skills-the-eval-verdict-retires.md';
  includes(prose(section(adr44, 'Decision')), ['every `retire` verdict an automatic removal', 'labeled `agent-ready`', 'a new step 2e']);
  includes(read('docs/decisions/README.md'), ['[0044](0044-the-fleet-worker-removes-skills-the-eval-verdict-retires.md)']);
  const adr45 = 'docs/decisions/0045-the-fleet-worker-merges-its-reviewed-issue-fixes.md';
  includes(prose(section(adr45, 'Decision')), ['neither a sweep nor a memory-promotion issue', 'the narrow rule alone', 'every step 2d item']);
  includes(prose(section(adr45, 'Addendum (2026-12-08)')), ['that the narrow rule cannot take', 'step 2d\'s full review plus every condition step 2a\'s `CLEAN` requires', 'step 2c parks it', 'A fix the narrow rule can take stays under that rule alone', 'The issue number must still match the branch', 'a PR cannot pick which issue it claims', 'leaving its labels alone', 'never closes the issue or changes its labels', 'not the authority to merge it', 'the cms-platform-managed repos stay out']);
  includes(read(adr45), ['widened by the addendum below']);
  includes(prose(section(worker, 'Three tasks')), ['Step 2d, a sweep or memory-promotion fix the narrow rule cannot take']);
  includes(prose(section(worker, '3. Tell the owner which PRs need him')), ['unless it is a sweep or memory-promotion fix, which is parked', 'a step 2d item 6 (except a sweep or memory-promotion fix, which step 2c parks)']);
  includes(read('docs/decisions/0046-the-fleet-worker-splits-into-a-loop-worker-and-a-maintenance-worker.md'), ['Amended by 0045\'s']);
  includes(read('docs/decisions/README.md'), ['[0045](0045-the-fleet-worker-merges-its-reviewed-issue-fixes.md)']);
});

test('fleet worker updates PRs a required check never ran on and tells the owner once', () => {
  const update = prose(section(worker, '1. Bring it up to date when a required check never ran'));
  includes(update, ['`required_status_checks`', 'with **no** check run and **no** status at all', '`behind_by` above 0', 'with `expected_head_sha` set to the head you read', 'Skip Dependabot PRs:', 'do not resolve it here']);
  const dep = prose(section(worker, '1b. Ask Dependabot to rebase or recreate its own PR'));
  includes(dep, ['never pushes to a Dependabot branch and never comments', '`<!-- fleet-worker: behind at <head sha> -->`', '`<!-- fleet-worker: recreate at <head sha> -->`', 'first line is exactly `@dependabot rebase`', '`@dependabot recreate` as the first line', '`OWNER`, `MEMBER` or `COLLABORATOR` counts', 'do not post again for that head', 'Never push to, merge, approve or label a Dependabot PR', 'Dependabot rebase requests: <n>', '**Read the comment back after posting it.**', 'Delete only that comment, by the id this run\'s POST returned', 'Do not re-spell the command', '`<!-- fleet-worker: owner asked at <head sha> -->`', 'a later run at the same head posts nothing', '`Dependabot request needs the owner`', 'The mechanism is not established']);
  assert.ok(!dep.includes('safety filter'), 'the cause is not established');
  const tell = prose(section(worker, '3. Tell the owner which PRs need him'));
  includes(tell, ['`waiting` on an environment', '`https://github.com/<owner>/<repo>/actions/runs/<run_id>/job/<job_id>`', '`needs-owner` label once', '**Only a PR that just gained the label is news.**', 'starts with `Needs you:`']);
  const blocked = prose(section(worker, 'Tell the owner which issues are blocked'));
  includes(blocked, ['An ambiguity is never a reason', 'swap `agent-blocked` for `agent-ready` and comment', '`<!-- fleet-worker: requeued -->`', 'An issue requeued once that blocks again goes to the owner', 'open `agent-blocked` issues', 'both owners', '`on-hold` issues left out', '`needs-owner`', 'that label once', 'loses `needs-owner` too', '**Only an issue that just gained the label is news.**', '`Needs you:` list', '`unblock:`']);
  includes(prose(section(worker, 'The trigger')), ['Push notifications on', 'Read and follow `docs/routines/fleet-worker.md`', 'I authorize the writes that file describes', 'Never approve anything.']);
});

test('fleet worker runs the lesson-check pass every run and always reports it (#427)', () => {
  const intro = prose(tokens(worker).slice(0, tokens(worker).findIndex(t => t.type === 'heading_open' && t.tag === 'h2')));
  includes(intro, ['**every run does all three**', 'No pass\'s cap, budget or empty result ends the run early', 'still does the lesson-check pass afterwards', '"Nothing to do" is decided after the third pass', 'that ends the issue pass, not the run', 'A denied or failed write', 'is not a reason to stop either: skip that one write']);
  const inputs = prose(section(worker, 'Inputs'));
  includes(inputs, ['Call `add_repo` with owner `Adam-S-Daniel`, repo `adam-agentskills-private`', '`git clone --depth 1 --branch persistent/lessons --single-branch', '`git -C <scratch>/lessons ls-tree -r --name-only HEAD -- lessons/proposals/`', '`__agent-check.json`', 'never treat it as "no proposals"', '**read** is the number of lessons found', '**handled** is the number this run took']);
  includes(prose(section(worker, 'Summary')), ['**Always, as the last line, even when all three numbers are zero:**', '`Lessons: read <n>, new <k>, handled <m>`', '`; persistent/lessons NOT REACHED`', 'the lesson-check pass did not run']);
  includes(prose(section(issueWorker, 'Each run')), ['end this pass (in the fleet worker, the lesson-check pass still runs)']);
});

test('fleet worker never skips the issue pass and always reports it (skills-evals#1079)', () => {
  const intro = prose(tokens(worker).slice(0, tokens(worker).findIndex(t => t.type === 'heading_open' && t.tag === 'h2')));
  includes(intro, ['**A run never skips the issue pass while its role has a candidate.**', 'are not reasons', '**the issue pass now runs first**', 'Start it before reading any PR.', '**It skips the PRs this run\'s issue pass opened**']);
  const order = ['The issue pass', 'The PR pass', 'The lesson-check pass'].map(name => intro.indexOf(`**${name}**`));
  assert.ok(order.every(i => i >= 0) && order[0] < order[1] && order[1] < order[2], `passes out of order: ${order}`);
  includes(prose(section(worker, 'Three tasks')), ['The `Issues:` summary line']);
  includes(prose(section(worker, 'The issue pass')), ['**List candidates with the one search in step 1 of "Each run"**', 'never by listing each repo\'s issues', '**The oldest candidate is taken first**', 'named with its reason in the summary']);
  includes(prose(section(worker, 'Summary')), ['**Always, every role, even when both numbers are zero:**', '`Issues: candidates <n>, taken <k>`', '`; oldest <owner>/<repo>#<number>`', 'the issue pass did not run']);
  includes(prose(section(issueWorker, 'Each run')), ['`gh search issues --label agent-ready --state open --owner Adam-S-Daniel --owner jodidaniel`', 'sort oldest first']);
});

test('prompt-audit sweep issues belong to the maintenance role (ADR 0046 addendum, 2026-12-11)', () => {
  const two = section(worker, 'Three tasks');
  // The cells of every table in the section, row by row.
  const rows = [];
  for (let i = 0; i < two.length; i++) {
    if (two[i].type !== 'tr_open') continue;
    const end = two.findIndex((t, j) => j > i && t.type === 'tr_close');
    rows.push(two.slice(i, end).filter(t => t.type === 'inline').map(t => t.content));
  }
  const loopTable = rows.filter(r => r.length === 2);
  assert.ok(loopTable.some(r => r[0] === 'Prefix or label'), 'the loop issues table is missing');
  assert.ok(loopTable.some(r => r[0].startsWith('`Memory promotion <YYYY-MM-DD>: <n> agent-checks`')), 'the agent-checks issue stays the lesson-check pass\'s');
  assert.ok(!loopTable.some(r => r[0].includes('Prompt-audit')), 'a prompt-audit prefix is still listed as a loop issue');
  const byStep = Object.fromEntries(rows.filter(r => r.length === 4).map(r => [r[0], r.slice(1)]));
  assert.deepEqual(byStep['PR pass step 2 (narrow instruction fixes: skill text, guidance, instructions), with 2b and 2c'], ['no', 'yes, for sweep fixes', 'yes, for memory-promotion fixes']);
  assert.deepEqual(byStep['Step 2d, a sweep or memory-promotion fix the narrow rule cannot take'], ['no', 'yes, a sweep fix', 'yes, a memory-promotion fix']);
  assert.equal(byStep['Step 2f (fix what a review found)'][1], "for the PRs whose step 2 or 2d review is the maintenance role's");
  includes(prose(two), ["**Prompt-audit sweep issues are the maintenance role's**", 'do not wait on the Loop worker\'s cadence or its pace hold', 'The merge rule, the review and the eval-protection gate apply to them unchanged']);
  const adr46 = 'docs/decisions/0046-the-fleet-worker-splits-into-a-loop-worker-and-a-maintenance-worker.md';
  includes(prose(section(adr46, 'Addendum (2026-12-11)')), ['move from the loop role to the maintenance role', 'outside the 25% weekly eval cap', 'Owner decision, 2026-12-11.']);
});

test('fleet worker walks the whole queue and leaves no issue it read agent-ready (2026-12-11)', () => {
  const each = prose(section(issueWorker, 'Each run'));
  includes(each, ['Pass it every candidate in one call, not the first few.', '**keep going down the list until 3 are taken or no candidate is left**', 'never end the pass on a guess about issues it has not opened', 'work this session cannot do from where it runs', '**An issue the run opens never stays as it was.**', 'claim it first (step 2), then stop as above', 'never still plain `agent-ready`']);
  const pass = prose(section(worker, 'The issue pass'));
  includes(pass, ['**Before the first `node scripts/` call of the run, run `npm ci` in this repo\'s checkout.**', '**Walk the list until 3 are taken or it ends, and leave no issue you read as you found it**', 'is claimed and then stopped as `agent-blocked` with what it needs, which counts as taken', 'it is never a reason to end the pass']);
  assert.ok(pass.indexOf('run `npm ci`') < pass.indexOf('scripts/stale-claims.js --apply'), 'npm ci comes before the first script');
  includes(prose(section(worker, 'Summary')), ['So does `<k>` below 3 with a candidate left that the summary does not name with a skip reason: the pass ended early.']);
});

test('memory curation reads memory-note and guidance-edit lessons every run (skills-evals#657)', () => {
  const curation = 'docs/routines/memory-curation.md';
  includes(prose(section(curation, 'Constraints')), ['never an `examples` entry, an excerpt']);
  const read = prose(section(curation, "3b. Read the session miner's lesson proposals (once per run)"));
  includes(read, ['`memory-note` and `guidance-edit`', 'Call `add_repo` with owner `Adam-S-Daniel`, repo `adam-agentskills-private`', '`git clone --depth 1 --branch persistent/lessons --single-branch', '`git -C <scratch>/lessons ls-tree -r --name-only HEAD -- lessons/proposals/`', 'Keep only the newest', '`__memory-note.json`', '`__guidance-edit.json`', 'Never treat it as "no proposals"', 'search the target repo\'s issues, open and closed, for that line', 'Its target is `agents-md/base.md`', 'hard check first rule']);
  includes(prose(section(curation, '4. File promotions')), ['`Lesson: <id>`', 'never an example or excerpt from the proposal']);
  includes(prose(section(curation, '5. Summary')), ['**Always, as the last line, even when both numbers are zero:**', '`Lessons: read <n>, promoted <m>`', '`; persistent/lessons NOT REACHED`']);
});

test('memory curation holds guidance items only while an experiment is running (_agent-guidance#899)', () => {
  includes(prose(section('docs/routines/memory-curation.md', '3c. Reach: notes that apply beyond their project')), ['has an `end` date of today (`date -u +%F`) or later', 'stays on main as a record after the experiment ends', 'While one is running']);
});

test('memory curation never files new guidance into an eval-protected skill (_agent-guidance#791)', () => {
  const curation = 'docs/routines/memory-curation.md';
  includes(prose(section(curation, '3c. Reach: notes that apply beyond their project')), ["in the owner's order (`agents-md/base.md`, \"Turn lessons into checks, skills and guidance\")", 'a hard check (an `agent-check` item)', 'but only one that is not eval-protected (step 4); else a section of']);
  includes(prose(section(curation, '4. File promotions')), ['**No new guidance in an eval-protected skill.** Before filing a skill item, run the test', '`node scripts/eval-protected.js list --explorer <latest.json>`', 'after `npm ci`', 'Unless the item is such a fix, give the fact the next home in step 3c\'s order', '`Improve-lane input: <skill>`', 'Say in the issue which home was used', 'file no skill item this run']);
});

test('eval-protected subjects get correctness findings and fixes only (ADR 0033)', () => {
  const route = prose(section(spec, '3. Route every finding'));
  includes(route, ['On a protected subject, keep a finding only if it is one of these', '`node scripts/eval-protected.js list --explorer <that file>`', '`wrong-command`', '`broken-path`', '`contradiction`', '`safety-gap`', 'files no issue', '`<n> held (eval-protected)`', 'treat every skill and section as protected for this run']);
  // The 2026-12-09 sweep ran the script with no packages installed: it exited
  // non-zero, every subject was held, and the run still logged `done`.
  includes(route, ['**Install the script\'s packages first, outside the checkout:**', 'run `npm ci` there', '`NODE_PATH=<that directory>/node_modules`', 'Nothing is written into the checkout', 'every subject is held as protected (the 2026-12-09 sweep)']);
  includes(prose(section(spec, '4. Render one issue per repo')), ['`Correctness fix: <skill name or section id> — <class>: <one line>`']);
  const merge = prose(section(worker, '2. Review and merge a narrow instruction fix'));
  includes(merge, ['**The eval-protection gate exits 0**', '`node scripts/eval-protected.js pr', 'Exit 2 is a refusal', 'do not merge, leave the PR as it is, and retry next run', 'all seven items', 'the finding really is of the class it names', 'close the PR without merging', 'gets no `needs-owner` label']);
  includes(prose(section(worker, 'The issue pass')), ['Hold every other finding on a listed subject', 'closed as not planned']);
  assert.ok(fs.existsSync(path.join(root, 'scripts/eval-protected.js')), 'the gate script the specs name is missing');
});

test('fleet worker splits into a loop role and a maintenance role (ADR 0046)', () => {
  const two = prose(section(worker, 'Three tasks'));
  includes(two, ['**A run whose prompt names no role does all of them**', 'Step 2e (skill removals)', 'The lesson-check pass', 'The `Lessons:` summary line', 'The PRs the loop role handles', 'Every `agent-ready` issue that is neither a loop issue nor a memory-promotion issue is the maintenance role\'s', 'each one falls to exactly one role', '`Prompt-audit sweep <YYYY-MM-DD>: `', '`Prompt-audit sweep trigger: `', '`Memory promotion <YYYY-MM-DD>: <n> agent-checks`', '`Retire skill <skill>: `', 'label `hook-proposal`', 'A maintenance or memory run\'s summary has no `Lessons:` line']);
  const trigger = prose(section(worker, 'The trigger'));
  includes(trigger, ['Model: Sonnet 5.6, set explicitly', 'the GitHub connector only', 'This run\'s role is maintenance.', 'This run\'s role is loop.', '`LOOP_WORKER_FIRE_URL`', '`LOOP_WORKER_FIRE_BEARER`', '`LOOP_WORKER_EVERY_HOURS`', 'required, no default']);
  // The maintenance prompt is not authorized for the loop's extra writes.
  const maintenance = trigger.slice(trigger.indexOf('This run\'s role is maintenance.'), trigger.indexOf('This run\'s role is loop.'));
  for (const word of ['retire-skill', 'loop-withdrawn', 'auto-merge']) assert.ok(!maintenance.includes(word), `maintenance prompt must not authorize ${word}`);
  const loop = trigger.slice(trigger.indexOf('This run\'s role is loop.'), trigger.indexOf('This run\'s role is memory.'));
  includes(loop, ['loop-withdrawn', 'retire-skill/* branches', 'arming auto-merge only on its lesson-check PRs']);
  const adr46 = 'docs/decisions/0046-the-fleet-worker-splits-into-a-loop-worker-and-a-maintenance-worker.md';
  includes(prose(section(adr46, 'Decision')), ['A run whose prompt names no role does all of both', '`LOOP_WORKER_EVERY_HOURS`', 'required with no default', 'its own concurrency group']);
  includes(read('docs/decisions/README.md'), ['[0046](0046-the-fleet-worker-splits-into-a-loop-worker-and-a-maintenance-worker.md)']);
});

test('memory promotion is the memory role\'s own task (ADR 0055)', () => {
  const two = section(worker, 'Three tasks');
  const rows = [];
  for (let i = 0; i < two.length; i++) {
    if (two[i].type !== 'tr_open') continue;
    const end = two.findIndex((t, j) => j > i && t.type === 'tr_close');
    rows.push(two.slice(i, end).filter(t => t.type === 'inline').map(t => t.content));
  }
  // The step table has a Memory role column; its cells are read by row name.
  const header = rows.find(r => r[0] === 'Step');
  assert.deepEqual(header, ['Step', 'Loop role', 'Maintenance role', 'Memory role']);
  const byStep = Object.fromEntries(rows.filter(r => r.length === 4).map(r => [r[0], r[3]]));
  assert.equal(byStep['The issue pass'], 'memory-promotion issues only');
  assert.equal(byStep['The lesson-check pass'], 'no');
  assert.equal(byStep['Step 2e (skill removals)'], 'no');
  assert.equal(byStep['The `Lessons:` summary line'], 'no');
  assert.equal(byStep['PR pass step 1 (bring up to date) and 1b (Dependabot)'], 'no');
  // No row gives memory-promotion fixes to the loop role any more.
  const loopCell = Object.fromEntries(rows.filter(r => r.length === 4).map(r => [r[0], r[1]]));
  assert.equal(loopCell['PR pass step 2 (narrow instruction fixes: skill text, guidance, instructions), with 2b and 2c'], 'no');
  assert.equal(loopCell['Step 2d, a sweep or memory-promotion fix the narrow rule cannot take'], 'no');
  for (const [step, cell] of Object.entries(loopCell)) assert.ok(!/memory-promotion/.test(cell), `loop cell still names memory promotion: ${step}`);
  // The loop issues table has no facts row for Memory promotion.
  const loopTable = rows.filter(r => r.length === 2);
  assert.ok(!loopTable.some(r => /^`Memory promotion <YYYY-MM-DD>: <n> facts/.test(r[0]) || r[0] === '`Memory promotion <YYYY-MM-DD>: ` (facts for a file, or `<n> agent-checks`)'), 'a memory-promotion facts row is still a loop issue');
  const text = prose(two);
  includes(text, ['The issue titled `Memory promotion <YYYY-MM-DD>: <n> agent-checks` stays with the loop role\'s lesson-check pass', '**Memory-promotion issues are the memory role\'s**', 'The merge rule, the review and the eval-protection gate apply to them unchanged', 'A stored prompt that says "Two tasks" was saved under this section\'s earlier heading; it means this section.']);
  // A prompt that names a section names a heading this file has, so a task
  // created or updated from this file is told to read a section that exists.
  // Until 2026-12-19 the two older prompts named "Two tasks", a heading that
  // had been renamed.
  const trigger = prose(section(worker, 'The trigger'));
  const maintenancePrompt = trigger.slice(trigger.indexOf('This run\'s role is maintenance.'), trigger.indexOf('This run\'s role is loop.'));
  includes(maintenancePrompt, ['"Three tasks" section gives the maintenance role']);
  const loopPrompt = trigger.slice(trigger.indexOf('This run\'s role is loop.'), trigger.indexOf('This run\'s role is memory.'));
  includes(loopPrompt, ['"Three tasks" section gives the loop role']);
  const headings = new Set(tokens(worker).filter((t, i, all) => i > 0 && all[i - 1].type === 'heading_open').map(t => t.content));
  for (const prompt of [maintenancePrompt, loopPrompt]) {
    const cited = [...prompt.matchAll(/"([^"]+)" section/g)].map(m => m[1]);
    assert.deepEqual(cited, ['Three tasks']);
    for (const name of cited) assert.ok(headings.has(name), `a stored prompt names a heading the file does not have: ${name}`);
  }
  const memory = trigger.slice(trigger.indexOf('This run\'s role is memory.'));
  includes(trigger, ['`docs/routines/memory-promotion.md`', 'CRON_TZ=America/New_York 47 12 * * *', 'Model: Sonnet 5.6, set explicitly', 'neither `LOOP_WORKER_EVERY_HOURS` nor the pace hold applies']);
  assert.ok(memory.includes('`docs/routines/memory-promotion.md`'), 'the memory prompt must name its entry file');
  // Its daily time falls inside the weekly guidance merge window, or a
  // promotion that edits the fleet guidance would never have a run that may
  // merge it.
  const settings = trigger.slice(trigger.indexOf('Memory promotion task settings'), trigger.indexOf('Why a schedule of its own'));
  // The task has no connector attached: the spec must say what the task holds.
  includes(settings, ['Connectors: none.']);
  const cron = /CRON_TZ=(\S+) (\d+) (\d+) \* \* \*/.exec(settings);
  assert.ok(cron, 'the Memory promotion schedule is not a daily CRON_TZ line');
  const window = YAML.parse(read('scripts/base-md-merge-window.yml'));
  const at = `${cron[3].padStart(2, '0')}:${cron[2].padStart(2, '0')}`;
  assert.equal(cron[1], window.timezone);
  assert.ok(window.start <= at && at < window.end, `the Memory promotion run at ${at} is outside the merge window ${window.start} to ${window.end}`);
  const prompt = memory.slice(memory.indexOf('This run\'s role is memory.'), memory.indexOf('Never approve anything.'));
  for (const word of ['loop-withdrawn', 'retire-skill', 'auto-merge']) assert.ok(!prompt.includes(word), `memory prompt must not authorize ${word}`);
  includes(read('docs/decisions/README.md'), ['[0055](0055-memory-promotion-gets-its-own-daily-task-and-curation-runs-daily.md)']);
});

test('memory promotion entry file checks for work first and ends when none waits (ADR 0055)', () => {
  const file = 'docs/routines/memory-promotion.md';
  assert.ok(fs.existsSync(path.join(root, file)), `${file} is missing`);
  const headings = tokens(file).filter((t, i, all) => t.type === 'inline' && i > 0 && all[i - 1].type === 'heading_open' && all[i - 1].tag === 'h2').map(t => t.content);
  assert.equal(headings[0], 'Start check');
  includes(prose(section(file, 'Start check')), ['Memory promotion: nothing waiting', 'NOT REACHED', '`on-hold`', '`<n> agent-checks`']);
  for (const href of links(tokens(file)).filter(h => !h.startsWith('http'))) {
    assert.ok(fs.existsSync(path.join(root, path.dirname(file), href.split('#')[0])), `broken link ${href}`);
  }
});

test('memory curation runs daily, full on Mondays and light otherwise (ADR 0055)', () => {
  const curation = 'docs/routines/memory-curation.md';
  includes(prose(section(curation, 'The trigger')), ['`CRON_TZ=America/New_York 43 8 * * *`', 'made by the owner on the Routines page']);
  const modes = prose(section(curation, 'Full and light runs'));
  includes(modes, ['**full run**', '**light run**', '`Run: full` or `Run: light`', '`date -u +%u` is 1']);
  includes(prose(section(curation, '5. Summary')), ['`Run: full` or `Run: light`']);
  // A held guidance issue stays open for weeks; it must not stop the repo's
  // other promotions (on 2026-12-12 it held back 29 candidates).
  includes(prose(section(curation, '4. File promotions')), ['**A held issue does not count.**', 'never makes a run skip the repo', 'a repo never has two held issues']);
});

// ── scripts/prompt-audit-run.sh: step 1's inventory and step 2's nested audit ──
//
// Fixture repos in a temp directory, with a stub `claude`, `unshare` and
// `xargs` first on PATH. No real audit, no network, no signal. The expected
// argv comes from the spec's own fence, split into words by bash, so the
// spec and the script cannot drift apart.
const driver = path.join(root, 'scripts/prompt-audit-run.sh');
function fencedAudit() {
  const audit = section(spec, '2. Audit, read-only');
  const command = audit.filter(t => t.type === 'fence').map(t => t.content).find(c => c.includes('claude -p "/doctor prompt-audit'));
  assert.ok(command, 'no fenced nested audit command');
  const split = spawnSync('bash', ['-c', `set -- ${command}\nprintf '%s\\0' "$@"`], { encoding: 'utf8' });
  assert.equal(split.status, 0, split.stderr);
  const words = split.stdout.split('\0').slice(0, -1);
  const dashes = words.indexOf('--');
  assert.equal(words[0], 'unshare', 'the fence no longer starts with unshare');
  assert.equal(words[dashes + 1], 'claude', 'the fence no longer runs claude after --');
  assert.equal(words[dashes + 2], '-p');
  return { namespace: words.slice(1, dashes), flags: words.slice(dashes + 4) };
}
const fixtureFiles = {
  // Root and nested CLAUDE.md: the stub report cites only the nested one.
  alpha: ['AGENTS.md', 'CLAUDE.md', 'docs/CLAUDE.md', '.claude/skills/demo/SKILL.md', '.claude/agents/helper.md',
    '.claude/commands/group/run.md', '.claude/rules/style.md', 'README.md', 'agents-md/base.md',
    'node_modules/pkg/AGENTS.md', 'vendor/lib/SKILL.md', '.claude/agents/notes.txt'],
  '_agent-guidance': ['AGENTS.md', 'agents-md/base.md', 'agents-md/sections/one.md', 'agents-md/stub.md'],
  empty: ['README.md'],
  fails: ['AGENTS.md'],
};
const alphaPaths = ['.claude/agents/helper.md', '.claude/commands/group/run.md', '.claude/rules/style.md',
  '.claude/skills/demo/SKILL.md', 'AGENTS.md', 'CLAUDE.md', 'docs/CLAUDE.md'];
function runDriver(names, { env = {}, args, outIn } = {}) {
  const temp = fs.realpathSync(fs.mkdtempSync(path.join(os.tmpdir(), 'sweep-driver-test-')));
  try {
    const bin = path.join(temp, 'bin');
    const out = outIn ? path.join(temp, 'repos', outIn, 'audit-out') : path.join(temp, 'out');
    const log = path.join(temp, 'calls.jsonl');
    fs.mkdirSync(bin);
    const gitEnv = { PATH: process.env.PATH, HOME: temp, GIT_CONFIG_GLOBAL: '/dev/null', GIT_CONFIG_NOSYSTEM: '1',
      GIT_AUTHOR_NAME: 'Fixture', GIT_AUTHOR_EMAIL: 'fixture@example.com',
      GIT_COMMITTER_NAME: 'Fixture', GIT_COMMITTER_EMAIL: 'fixture@example.com' };
    const dirs = names.map(name => {
      const dir = path.join(temp, 'repos', name);
      for (const file of fixtureFiles[name]) {
        fs.mkdirSync(path.dirname(path.join(dir, file)), { recursive: true });
        fs.writeFileSync(path.join(dir, file), `fixture ${file}\n`);
      }
      for (const git of [['init', '-q'], ['add', '-A'], ['commit', '-q', '-m', 'fixture']]) {
        const made = spawnSync('git', ['-C', dir, ...git], { encoding: 'utf8', env: gitEnv });
        assert.equal(made.status, 0, made.stderr);
      }
      return dir;
    });
    // The stub report cites every path it was given except a root CLAUDE.md.
    fs.writeFileSync(path.join(bin, 'claude'), `#!/usr/bin/env node
const fs = require('node:fs');
const path = require('node:path');
const args = process.argv.slice(2);
const repo = path.basename(process.cwd());
fs.appendFileSync(process.env.TEST_LOG, JSON.stringify({ tool: 'claude', repo, cwd: process.cwd(), args }) + '\\n');
if (repo === 'fails') { process.stderr.write('stub failure\\n'); process.exit(3); }
const cited = args[args.indexOf('-p') + 1].split(' ').slice(2).filter(p => p !== 'CLAUDE.md');
process.stdout.write(JSON.stringify({ type: 'result', is_error: process.env.TEST_IS_ERROR === '1', num_turns: 4,
  total_cost_usd: 0.123456789, modelUsage: { 'claude-sonnet-5-5': {} },
  result: 'Audit report\\n' + cited.map(p => '- [' + p + ':1] reads fine').join('\\n') }));
`, { mode: 0o755 });
    fs.writeFileSync(path.join(bin, 'unshare'), `#!/usr/bin/env node
const fs = require('node:fs');
const { spawnSync } = require('node:child_process');
const args = process.argv.slice(2);
const dashes = args.indexOf('--');
fs.appendFileSync(process.env.TEST_LOG, JSON.stringify({ tool: 'unshare', namespace: args.slice(0, dashes), runs: args[dashes + 1] }) + '\\n');
if (process.env.TEST_UNSHARE === 'refused') { process.stderr.write('unshare: Operation not permitted\\n'); process.exit(1); }
const child = spawnSync(args[dashes + 1], args.slice(dashes + 2), { stdio: 'inherit' });
process.exit(child.status === null ? 1 : child.status);
`, { mode: 0o755 });
    const realXargs = spawnSync('bash', ['-c', 'command -v xargs'], { encoding: 'utf8' }).stdout.trim();
    assert.ok(realXargs, 'no xargs on PATH');
    fs.writeFileSync(path.join(bin, 'xargs'), `#!/usr/bin/env node
const fs = require('node:fs');
const { spawnSync } = require('node:child_process');
const args = process.argv.slice(2);
fs.appendFileSync(process.env.TEST_LOG, JSON.stringify({ tool: 'xargs', args }) + '\\n');
const child = spawnSync(${JSON.stringify(realXargs)}, args, { stdio: 'inherit' });
process.exit(child.status === null ? 1 : child.status);
`, { mode: 0o755 });
    const result = spawnSync('bash', args || [driver, '--out', out, ...dirs], { encoding: 'utf8', env: {
      PATH: [bin, process.env.PATH].join(path.delimiter), HOME: temp, TEST_LOG: log,
      GIT_CONFIG_GLOBAL: '/dev/null', GIT_CONFIG_NOSYSTEM: '1', ...env } });
    const calls = fs.existsSync(log) ? fs.readFileSync(log, 'utf8').split('\n').filter(Boolean).map(l => JSON.parse(l)) : [];
    const lines = result.stdout.split('\n').filter(Boolean).map(l => l.split('\t'));
    const header = lines[0] || [];
    const rows = lines.slice(1).map(cells => Object.fromEntries(header.map((h, i) => [h, cells[i]])));
    const file = name => (fs.existsSync(path.join(out, name)) ? fs.readFileSync(path.join(out, name), 'utf8') : null);
    const kept = Object.fromEntries(names.flatMap(n => ['json', 'paths', 'uncovered', 'stderr'].map(ext => [`${n}.${ext}`, file(`${n}.${ext}`)])));
    return { result, calls, header, rows, kept, dirs, audits: calls.filter(c => c.tool === 'claude'), outMade: fs.existsSync(out) };
  } finally { fs.rmSync(temp, { recursive: true, force: true }); }
}
const driverHeader = ['repo', 'sha', 'exit', 'unshare', 'model', 'turns', 'cost_usd', 'paths', 'uncovered'];

test('the sweep driver runs the spec\'s fenced audit once per repo and counts the paths the report missed', () => {
  const { namespace, flags } = fencedAudit();
  const { result, audits, calls, header, rows, kept, dirs } = runDriver(['alpha', '_agent-guidance', 'empty']);
  assert.equal(result.status, 0, result.stderr);
  assert.equal(result.stderr, '');
  assert.deepEqual(header, driverHeader);
  assert.deepEqual(rows.map(r => r.repo), ['alpha', '_agent-guidance', 'empty'], 'rows are not in argument order');
  // One nested run per repo with instruction files, from its checkout root,
  // with exactly the fence's arguments.
  assert.deepEqual(audits.map(a => a.repo).sort(), ['_agent-guidance', 'alpha']);
  const alpha = audits.find(a => a.repo === 'alpha');
  assert.equal(alpha.cwd, dirs[0]);
  assert.deepEqual(alpha.args, ['-p', `/doctor prompt-audit ${alphaPaths.join(' ')}`, ...flags]);
  const wrapped = calls.filter(c => c.tool === 'unshare' && c.runs === 'claude');
  assert.equal(wrapped.length, 2, 'each audit runs inside the PID namespace');
  for (const call of wrapped) assert.deepEqual(call.namespace, namespace);
  // Step 1's list: tracked instruction files only, base.md only in _agent-guidance.
  assert.equal(kept['alpha.paths'], alphaPaths.join('\n') + '\n');
  assert.equal(kept['_agent-guidance.paths'], 'AGENTS.md\nagents-md/base.md\nagents-md/sections/one.md\n');
  // The report cites docs/CLAUDE.md, which must not stand in for the root CLAUDE.md.
  assert.match(rows[0].sha, /^[0-9a-f]{7,}$/);
  assert.deepEqual({ ...rows[0], sha: '' }, { repo: 'alpha', sha: '', exit: '0', unshare: 'yes', model: 'claude-sonnet-5-5', turns: '4', cost_usd: '0.123456789', paths: '7', uncovered: '1' });
  assert.equal(kept['alpha.uncovered'], 'CLAUDE.md\n');
  assert.equal(rows[1].paths, '3');
  assert.equal(rows[1].uncovered, '0');
  // No instruction files: a row, and no nested run.
  assert.deepEqual({ ...rows[2], sha: '' }, { repo: 'empty', sha: '', exit: 'skipped', unshare: '-', model: '-', turns: '-', cost_usd: '-', paths: '0', uncovered: '0' });
  assert.equal(kept['empty.json'], null);
  // Rows only: no report text and no stderr of a nested run on stdout.
  assert.ok(!result.stdout.includes('Audit report'), 'the driver printed report text');
});

test('the sweep driver keeps going past a failed audit and reports it in that repo\'s row', () => {
  const { result, audits, rows, kept } = runDriver(['fails', 'alpha']);
  assert.equal(result.status, 0, result.stderr);
  assert.deepEqual(audits.map(a => a.repo).sort(), ['alpha', 'fails'], 'a failed audit stopped the others, or was retried');
  assert.deepEqual({ ...rows[0], sha: '' }, { repo: 'fails', sha: '', exit: '3', unshare: 'yes', model: '-', turns: '-', cost_usd: '-', paths: '1', uncovered: '1' });
  assert.equal(kept['fails.uncovered'], 'AGENTS.md\n', 'a failed audit covered nothing');
  assert.equal(rows[1].exit, '0');
  assert.ok(!result.stdout.includes('stub failure') && !result.stderr.includes('stub failure'), 'nested stderr was printed');
  assert.equal(kept['fails.stderr'], 'stub failure\n');
  // Exit 0 with is_error in the JSON is not a clean audit.
  const flagged = runDriver(['alpha'], { env: { TEST_IS_ERROR: '1' } });
  assert.equal(flagged.result.status, 0, flagged.result.stderr);
  assert.equal(flagged.rows[0].exit, 'is-error');
  // A directory that is not a checkout still gets a row.
  const stray = runDriver(['alpha'], { args: [driver, '--out', path.join(os.tmpdir(), 'sweep-driver-unused'), '/nonexistent/example-checkout'] });
  try {
    assert.equal(stray.result.status, 0, stray.result.stderr);
    assert.equal(stray.rows[0].exit, 'not-a-checkout');
    assert.equal(stray.audits.length, 0);
  } finally { fs.rmSync(path.join(os.tmpdir(), 'sweep-driver-unused'), { recursive: true, force: true }); }
});

test('the sweep driver runs without the PID namespace when the sandbox refuses it, and says so', () => {
  const { flags } = fencedAudit();
  const { result, audits, rows } = runDriver(['alpha'], { env: { TEST_UNSHARE: 'refused' } });
  assert.equal(result.status, 0, result.stderr);
  assert.equal(audits.length, 1, 'the audit ran once, not once per attempt');
  assert.deepEqual(audits[0].args.slice(2), flags);
  assert.equal(rows[0].unshare, 'no');
  assert.equal(rows[0].exit, '0');
});

test('the sweep driver runs three audits at a time by default and rejects arguments it cannot use', () => {
  const jobs = run => run.calls.filter(c => c.tool === 'xargs').map(c => c.args[c.args.indexOf('-P') + 1]);
  assert.deepEqual(jobs(runDriver(['alpha', 'empty'])), ['3']);
  assert.deepEqual(jobs(runDriver(['alpha', 'empty'], { env: { PROMPT_AUDIT_JOBS: '1' } })), ['1']);
  for (const bad of [{ env: { PROMPT_AUDIT_JOBS: '0' } }, { env: { PROMPT_AUDIT_JOBS: 'many' } }, { args: [driver] }, { args: [driver, '--out', os.tmpdir()] }]) {
    const refused = runDriver(['alpha'], bad);
    assert.equal(refused.result.status, 2, `accepted ${JSON.stringify(bad)}`);
    assert.equal(refused.audits.length, 0);
    assert.equal(refused.result.stdout, '');
  }
  // Nothing may be written into an audited repo: an --out inside a checkout is refused.
  const inside = runDriver(['alpha'], { outIn: 'alpha' });
  assert.equal(inside.result.status, 2, inside.result.stderr);
  assert.match(inside.result.stderr, /--out must be outside every checkout/);
  assert.equal(inside.audits.length, 0);
  assert.equal(inside.outMade, false, 'the refused --out directory was created inside the checkout');
  // The script sends no signal and starts no background job (a lexical check
  // of its own text: comments aside, neither word appears as a command).
  const code = fs.readFileSync(driver, 'utf8').split('\n').filter(l => !l.trimStart().startsWith('#')).join('\n');
  for (const word of ['kill', 'timeout', 'pkill', 'wait']) assert.ok(!new RegExp(`(^|[\\s;&|(])${word}(\\s|$)`, 'm').test(code), `the driver calls ${word}`);
});

test('the sweep spec starts the driver and copies coverage from the rows', () => {
  const audit = prose(section(spec, '2. Audit, read-only'));
  includes(audit, ['**Run every reached repo\'s audit with one command,**', 'three at a time', '(`PROMPT_AUDIT_JOBS`, default 3)', 'Do not raise that number', 'nothing may be written into an audited repo', 'is rerun **once, alone**', 'Never run a third.', 'never prints `<repo>.stderr`', 'run the command below for that repo yourself', 'copy both, do not recount from memory of the report']);
  assert.ok(section(spec, '2. Audit, read-only').some(t => t.type === 'fence' && t.content.startsWith('scripts/prompt-audit-run.sh --out ')), 'step 2 has no fenced driver command');
  assert.ok(fs.existsSync(driver), 'the driver the spec names is missing');
  includes(prose(section(spec, '1. Inventory each reached repo')), ['`scripts/prompt-audit-run.sh` (step 2) makes this list']);
  // The probe is a full audit of one repo: paying for it twice is waste.
  includes(prose(section(spec, '0. Before anything else')), ['Run it with step 2\'s script on that one checkout.', 'do not audit that repo a second time']);
  includes(audit, ['naming every reached checkout except the one step 0\'s probe already audited']);
  // check_skills.py exits 2 without its packages; the sweep installs them outside the checkout.
  includes(audit, ['**Install them first, outside the checkout:**', '-r requirements-dev.txt` from that checkout root', '`PYTHONPATH` set to that directory', 'log `check_skills not run (<reason>)` and never guess its findings']);
  includes(prose(section(spec, '6. Write the run log')), ['the `exit`, `unshare` and `uncovered` values from its step 2 row', 'are copied from `<repo>.uncovered`', 'A private repo gets its `uncovered` count only, never a path']);
});

test('article lift has a dry run that writes only its report issue, and the watch never asks for one', () => {
  const lift = 'docs/routines/article-lift.md';
  includes(prose(section(lift, 'Dry run')), ['holds the whole word `DRY_RUN`', 'do steps 1 to 3 and step 5 only', 'create no branch, open no pull request and merge nothing', '`Would change (dry run)`', 'Read nothing from the fire text but the article URL and that one word', '`article-watch.yml` never sends it']);
  includes(prose(section(lift, 'Writes')), ['This run may write only: branches named `article-lift/*`', 'and the one report issue']);
  // The word is the owner's alone: neither the watch script nor its workflow may put it in a fire text.
  for (const sender of ['scripts/article_watch.py', '.github/workflows/article-watch.yml']) {
    assert.ok(!fs.readFileSync(path.join(root, sender), 'utf8').includes('DRY_RUN'), `${sender} names DRY_RUN`);
  }
});

test('the eval-protected script runs from a tree with no packages once NODE_PATH names them (sweep step 3)', () => {
  // The sweep may write nothing into an audited checkout, _agent-guidance
  // included, so it installs the packages elsewhere and points NODE_PATH at them.
  const temp = fs.realpathSync(fs.mkdtempSync(path.join(os.tmpdir(), 'sweep-protected-test-')));
  try {
    const script = path.join(temp, 'eval-protected.js');
    fs.copyFileSync(path.join(root, 'scripts/eval-protected.js'), script);
    const explorer = path.join(temp, 'latest.json');
    fs.writeFileSync(explorer, JSON.stringify({ skills: [], guidance: { sections: [] } }));
    const run = nodePath => spawnSync(process.execPath, [script, 'list', '--explorer', explorer], { encoding: 'utf8', cwd: temp, env: { PATH: process.env.PATH, NODE_PATH: nodePath } });
    const bare = run('');
    assert.notEqual(bare.status, 0, 'the script ran with no packages in reach: this test proves nothing');
    assert.match(bare.stderr, /Cannot find module/);
    const installed = run(path.join(root, 'node_modules'));
    assert.equal(installed.status, 0, installed.stderr);
    assert.deepEqual(JSON.parse(installed.stdout), { skills: [], sections: [] });
  } finally { fs.rmSync(temp, { recursive: true, force: true }); }
});

test('a sweep that finished with a failed helper or uncounted coverage logs done (degraded: ...), never plain done', () => {
  const log = prose(section(spec, '6. Write the run log'));
  includes(log, [
    '`in progress`, `done`, `done (degraded: <what>)`, `abandoned (<why>)` or `BLOCKED (<reason>)`',
    'plain `done` only when none did',
    '`eval-protected.js` exited non-zero', '`check_skills` did not run', 'a repo\'s audit failed its one rerun',
    'the driver printed no row for a repo',
    'never contains the words `in progress`',
  ]);
});

test('Run now sends no fire text, so the sweep spec sends its switches by dispatch and Article lift by API fire', () => {
  // 2026-12-14: a Run now meant as a DRY_RUN started a live, unscoped sweep.
  includes(prose(section(spec, 'Switches')), ['**Run now** sends no fire text, so it can carry neither switch', 'by dispatching `prompt-audit-fire.yml` with `dry_run_scope`']);
  includes(prose(section('docs/routines/article-lift.md', 'Dry run')), ['It is for an API fire by the owner', '**Run now** sends no text, so it cannot carry it']);
  assert.ok(!/started by \*\*Run now\*\*/.test(fs.readFileSync(path.join(root, spec), 'utf8')), 'a spec step still says a switch run is started by Run now');
});
