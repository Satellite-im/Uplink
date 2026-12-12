// The README's badges and what feeds them: node --test tool/ci/badges.test.mjs (messaging-badges.yml runs it before it
// draws, and test/ci_badges_test.dart with the app's own tests).
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { existsSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { after, test } from 'node:test';
import { fileURLToPath } from 'node:url';
import { draw, LISTED, OLD_DAYS, PARTS, read, svg, table } from './badges.mjs';
import { gather, readCargo, readChecks, readDart, readGo, readTap, readVitest, REPOS, verdict } from './parts.mjs';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '../..');
const temp = mkdtempSync(join(tmpdir(), 'badges-'));
after(() => rmSync(temp, { recursive: true, force: true }));
const folder = (name) => { const d = join(temp, name); mkdirSync(d, { recursive: true }); return d; };

const GREEN = '#1a7f37', RED = '#cf222e', GREY = '#6a737d', AMBER = '#9a6700', BLUE = '#3f6a8f';
const now = Date.parse('2026-12-12T03:00:00Z');
const at = (days) => new Date(now - days * 864e5).toISOString();
const of = { repo: 'uplink-relay', check: 'tests', now };
const status = (more) => JSON.stringify({ repo: 'uplink-relay', check: 'tests', state: 'passed', says: '1,204 passed', commit: 'a918ce9a07486d97f1452e99e26f750337fb1feb', at: at(1), run: 'https://github.com/InfamousVague/glyph/actions/runs/123', ...more });
const seen = (text) => { const { says, colour } = read(text, of); return [says, colour]; };

test('a status file becomes its words and its colour', () => {
  assert.deepEqual(seen(status()), ['1,204 passed', GREEN]);
  assert.deepEqual(seen(status({ state: 'failed', says: '3 of 1,204 failed' })), ['3 of 1,204 failed', RED]);
  assert.deepEqual(seen(status({ state: 'unknown', says: 'did not finish' })), ['did not finish', GREY]);
  assert.deepEqual(seen(status({ says: 'builds, no tests', tests: false })), ['builds, no tests', BLUE], 'no tests is not the green of tests that passed');
  assert.deepEqual(seen(status({ says: '  ' })), ['passed', GREEN], 'no words: the state itself');
});

test('a check that has not run says so, in grey', () => {
  assert.deepEqual(seen(null), ['no result yet', GREY]);
});

test('a file that cannot be read is grey, whatever it holds', () => {
  for (const bad of [
    '', '{', 'passed', 'null', '[]', '"passed"', '{}',
    status().slice(0, 60),
    status({ state: 'PASSED' }), status({ state: undefined }), status({ state: ['passed'] }),
    status({ repo: 'uplink-p2p' }), status({ check: 'security' }),
    status({ at: undefined }), status({ at: 'yesterday' }), status({ at: 1765508400 }), status({ at: at(-2) }),
  ]) assert.deepEqual(seen(bad), ['result unreadable', GREY], bad);
});

test('an old result says how old, and is not green', () => {
  assert.deepEqual(seen(status({ at: at(OLD_DAYS - 0.1) })), ['1,204 passed', GREEN]);
  assert.deepEqual(seen(status({ at: at(OLD_DAYS + 0.1) })), ['1,204 passed, 2 weeks ago', AMBER]);
  assert.deepEqual(seen(status({ at: at(45), tests: false, says: 'builds, no tests' })), ['builds, no tests, 6 weeks ago', AMBER]);
  assert.deepEqual(seen(status({ at: at(100) })), ['1,204 passed, 3 months ago', AMBER]);
  assert.deepEqual(seen(status({ at: at(800) })), ['1,204 passed, 2 years ago', AMBER]);
  assert.deepEqual(seen(status({ at: at(30), state: 'failed', says: 'failed' })), ['failed, 4 weeks ago', RED], 'old and failed is still failed');
});

test('only a run on GitHub is linked, and only a commit is called one', () => {
  assert.equal(read(status(), of).run, 'https://github.com/InfamousVague/glyph/actions/runs/123');
  for (const run of ['https://example.com/InfamousVague/glyph/actions/runs/1', 'javascript:alert(1)', 'https://github.com/a/b/actions/runs/1)](https://example.com', null, 7]) assert.equal(read(status({ run }), of).run, null);
  for (const commit of ['glyph:a918ce9a', 'main', '', null]) assert.equal(read(status({ commit }), of).commit, null);
});

test('a badge is one SVG that holds its words, whatever they are', () => {
  const b = svg({ says: '1,204 passed', colour: GREEN, title: 'uplink-relay, tests: 1,204 passed' });
  assert.match(b, /^<svg xmlns="http:\/\/www\.w3\.org\/2000\/svg" width="\d+" height="20"/);
  assert.match(b, />1,204 passed<\/text>/);
  assert.equal(b.match(/<rect x=/g).length, 1);
  assert.equal(svg({ says: '91%', colour: GREEN, title: '', name: 'Coverage' }).match(/<rect x=/g).length, 2, 'one with a name has a part for it');
  const nasty = svg({ says: '<script>"&\u0001', colour: GREY, title: `'><image href="x"/>` });
  assert.ok(!/<script|<image|\u0001/.test(nasty));
  const long = svg({ says: 'w'.repeat(500), colour: GREY, title: 'long' });
  assert.ok(+/width="(\d+)"/.exec(long)[1] < 350 && long.includes('…'), 'long words are cut short');
  // The text never reaches past its own colour.
  for (const [, w, tw] of svg({ says: 'iiiiiWWWWW 0123', colour: GREY, title: '' }).matchAll(/width="(\d+)" height="20" fill[\s\S]*?textLength="([\d.]+)"/g)) assert.ok(+tw <= +w - 13);
});

test('the branch is drawn whole: what is listed, what else was said, and nothing left from before', () => {
  const root = folder('branch');
  mkdirSync(join(root, 'status/uplink-relay'), { recursive: true });
  mkdirSync(join(root, 'status/uplink-sdk'), { recursive: true });
  mkdirSync(join(root, 'status/uplink-p2p/tests.json'), { recursive: true }); // A folder where a file should be.
  mkdirSync(join(root, 'badges/gone'), { recursive: true });
  writeFileSync(join(root, 'badges/gone/tests.svg'), 'old');
  writeFileSync(join(root, 'status/uplink-relay/tests.json'), status({ note: '12 skipped; a | and a [link](x)' }));
  writeFileSync(join(root, 'status/uplink-relay/quality.json'), 'not json');
  writeFileSync(join(root, 'status/uplink-sdk/quality.json'), status({ repo: 'uplink-sdk', check: 'quality', says: '2 to look at' }));
  writeFileSync(join(root, 'status/stray.json'), '{}');
  draw(root, { now });
  const badge = (b) => readFileSync(join(root, 'badges', `${b}.svg`), 'utf8');
  for (const [repo, check] of LISTED) assert.ok(existsSync(join(root, 'badges', repo, `${check}.svg`)), `${repo}/${check}`);
  assert.ok(badge('uplink-relay/tests').includes('>1,204 passed<') && badge('uplink-relay/tests').includes(GREEN));
  assert.ok(badge('uplink-relay/quality').includes('>result unreadable<'));
  assert.ok(badge('uplink-p2p/tests').includes('>result unreadable<'));
  assert.ok(badge('uplink-relay/security').includes('>no result yet<'));
  assert.ok(badge('uplink-sdk/quality').includes('>2 to look at<'), 'a check the README does not list is drawn too');
  assert.ok(!existsSync(join(root, 'badges/gone')));
  const page = readFileSync(join(root, 'README.md'), 'utf8');
  assert.ok(page.includes('## uplink-relay\n') && page.includes('[The run](https://github.com/InfamousVague/glyph/actions/runs/123)'));
  assert.ok(page.includes('https://github.com/UplinkMessenger/uplink-relay/commit/a918ce9a07486d97f1452e99e26f750337fb1feb'));
  assert.ok(page.includes('a &#124; and a &#91;link'), 'a note cannot break the table');
  const own = readFileSync(join(root, 'results/uplink-relay.md'), 'utf8');
  assert.ok(own.includes('[The run](https://github.com/InfamousVague/glyph/actions/runs/123)') && own.includes('![](../badges/uplink-relay/tests.svg)'));
  for (const [repo] of LISTED) assert.ok(existsSync(join(root, 'results', `${repo}.md`)), `the page a badge opens: ${repo}`);
  // Drawn again, the same: a push is made only where something changed.
  const again = () => execFileSync('find', [root, '-type', 'f', '-exec', 'cksum', '{}', '+']).toString();
  const before = again();
  draw(root, { now });
  assert.equal(again(), before);
});

test("the README's table is the one this makes, with every submodule in it", { skip: !existsSync(join(ROOT, '.gitmodules')) }, () => {
  const repos = [...readFileSync(join(ROOT, '.gitmodules'), 'utf8').matchAll(/^\s*url = .*\/([\w-]+?)(?:\.git)?$/gm)].map((m) => m[1]);
  assert.deepEqual(PARTS, repos, "tool/ci/badges.mjs's PARTS are .gitmodules' repositories, in its order");
  assert.deepEqual([...REPOS].sort(), [...repos, 'uplink-sdk'].sort(), 'tool/ci/parts.mjs tests each of them, and the SDK');
  const jobs = [...readFileSync(join(ROOT, 'tool/ci/messaging-parts.yml'), 'utf8').matchAll(/- \{ repo: ([\w-]+)(?:, at: ([\w/-]+))?/g)];
  assert.deepEqual(jobs.map((m) => m[1]), [...repos, 'uplink-sdk'], 'tool/ci/messaging-parts.yml has a job for each');
  const paths = [...readFileSync(join(ROOT, '.gitmodules'), 'utf8').matchAll(/^\s*path = (.*)$/gm)].map((m) => m[1]);
  assert.deepEqual(jobs.map((m) => m[2]), [...paths, undefined], 'and each at the folder .gitmodules gives');
  // Left out of the README until Matt says it may be seen (2026-12-12): held to this once its heading is there.
  const readme = readFileSync(join(ROOT, 'README.md'), 'utf8');
  assert.ok(!/^## Checks$/m.test(readme) || readme.includes(table()), 'README.md: put in it what `node tool/ci/badges.mjs table` prints');
});

// --- What the parts' tests say (tool/ci/parts.mjs) ---------------------------------------------------------------------

const said = ({ passed, skipped, failures }) => ({ passed, skipped, failures });

test("each runner's output is counted", () => {
  const dart = join(temp, 'dart.jsonl');
  writeFileSync(dart, [
    { type: 'start' }, { type: 'testStart', test: { id: 1, name: 'loading a_test.dart' } }, { type: 'testDone', testID: 1, result: 'success', hidden: true, skipped: false },
    { type: 'testStart', test: { id: 2, name: 'adds' } }, { type: 'testDone', testID: 2, result: 'success', hidden: false, skipped: false },
    { type: 'testStart', test: { id: 3, name: 'takes away' } }, { type: 'testDone', testID: 3, result: 'failure', hidden: false, skipped: false },
    { type: 'testStart', test: { id: 4, name: 'waits' } }, { type: 'testDone', testID: 4, result: 'success', hidden: false, skipped: true },
    { type: 'testStart', test: { id: 5, name: 'loading b_test.dart' } }, { type: 'testDone', testID: 5, result: 'error', hidden: false, skipped: false },
  ].map((e) => JSON.stringify(e)).join('\n') + '\n{"type":"testDo');
  assert.deepEqual(said(readDart(dart)), { passed: 1, skipped: 1, failures: ['takes away', 'loading b_test.dart'] });
  assert.deepEqual(said(readDart(join(temp, 'none'))), { passed: 0, skipped: 0, failures: [] });

  const cargo = `running 3 tests\ntest a::b ... ok\ntest a::c ... FAILED\ntest a::d ... ignored, by hand\n\nfailures:\n\n---- a::c stdout ----\nthread panicked\n    a frame\n\nfailures:\n    a::c\n\ntest result: FAILED. 1 passed; 1 failed; 1 ignored; 0 measured; 0 filtered out; finished in 0.1s\n\nrunning 2 tests\ntest result: ok. 2 passed; 0 failed; 0 ignored; 0 measured; 0 filtered out; finished in 0.1s\n`;
  assert.deepEqual(said(readCargo(cargo)), { passed: 3, skipped: 1, failures: ['a::c'] });

  const go = [
    { Action: 'run', Package: 'p', Test: 'TestA' }, { Action: 'pass', Package: 'p', Test: 'TestA' }, { Action: 'output', Package: 'p', Test: 'TestB/x', Output: 'wrong\n' },
    { Action: 'fail', Package: 'p', Test: 'TestB/x' }, { Action: 'fail', Package: 'p', Test: 'TestB' }, { Action: 'skip', Package: 'p', Test: 'TestC' }, { Action: 'output', Package: 'p', Output: 'FAIL\n' }, { Action: 'fail', Package: 'p' },
  ].map((e) => JSON.stringify(e)).join('\n');
  assert.deepEqual(said(readGo(go, 'discord')), { passed: 1, skipped: 1, failures: ['discord: TestB'] });
  assert.equal(readGo(go).words, 'wrong\nFAIL\n', 'what is shown is the packages and what failed');

  const vitest = join(temp, 'vitest.json');
  writeFileSync(vitest, JSON.stringify({ testResults: [{ status: 'failed', name: 'a', assertionResults: [{ status: 'passed' }, { status: 'failed', fullName: 'a b' }, { status: 'pending' }] }, { status: 'failed', name: 'c.test.ts', assertionResults: [] }] }));
  assert.deepEqual(said(readVitest(vitest)), { passed: 1, skipped: 1, failures: ['a b', 'c.test.ts'] });

  assert.deepEqual(said(readTap('TAP version 13\nok 1 - a\nnot ok 2 - b\nok 3 - c # SKIP\n1..3\n# tests 3\n')), { passed: 1, skipped: 1, failures: ['b'] });
  assert.deepEqual(said(readTap('# Subtest: a\n    ok 1 - a step\n    not ok 2 - another\nnot ok 1 - a\nok 2 - b\n')), { passed: 1, skipped: 0, failures: ['a'] }, 'stopped halfway: no count at its end');
  assert.deepEqual(said(readChecks("ok: quiet\nFAIL: loud\nPASS\nthe Mac's own FLAC decoder read it bit for bit: 12 bytes\n")), { passed: 3, skipped: 0, failures: ['loud'] });
});

test('a trial is called what it was', () => {
  const trial = (more) => ({ passed: 0, skipped: 0, failures: [], broke: [], ...more });
  const v = (t, part) => { const { state, says } = verdict('uplink-relay', trial(t), part); return [state, says]; };
  assert.deepEqual(v({ passed: 5281 }), ['passed', '5,281 passed']);
  assert.deepEqual(v({ passed: 9, failures: ['a'] }), ['failed', '1 failed, 9 passed']);
  assert.deepEqual(v({ passed: 9, broke: ['the build'] }), ['failed', '9 passed, a build failed']);
  assert.deepEqual(v({ broke: ['pub get'] }), ['failed', 'did not run']);
  assert.deepEqual(v({}, { tests: false }), ['passed', 'builds, no tests']);
  assert.deepEqual(v({ broke: ['the analyzer'] }, { tests: false }), ['failed', 'does not build']);
  assert.equal(verdict('glacier-flutter', trial(), { tests: false }).tests, false);
  assert.equal(verdict('uplink-relay', trial({ passed: 1, skipped: 2, notes: ['x'] })).note, '2 skipped; x');
});

test('a repository whose job never said anything is unknown', () => {
  const from = folder('results'), to = folder('status');
  writeFileSync(join(from, 'uplink-relay.json'), status());
  writeFileSync(join(from, 'uplink-p2p.json'), '{"repo":');
  gather(from, to, { run: 'https://github.com/InfamousVague/glyph/actions/runs/9', at: at(0) });
  assert.deepEqual(readdirSync(to).sort(), [...REPOS].sort());
  const of = (r) => JSON.parse(readFileSync(join(to, r, 'tests.json'), 'utf8'));
  assert.equal(of('uplink-relay').says, '1,204 passed');
  for (const r of ['uplink-p2p', 'uplink-sdk']) assert.deepEqual([of(r).state, of(r).says, of(r).run], ['unknown', 'did not finish', 'https://github.com/InfamousVague/glyph/actions/runs/9']);
});
