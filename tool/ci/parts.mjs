#!/usr/bin/env node
// Runs the tests of one of the repositories Uplink is built from, and says what came of them (tool/ci/messaging-parts.yml;
// Matt, 2026-12-11: "add CI tags for each pass on the main Uplink repo for each of the repos it uses").
//
//   node tool/ci/parts.mjs run <repo> <its folder> <result.json>     e.g. run uplink-crypto packages/uplink_crypto /tmp/r.json
//   node tool/ci/parts.mjs gather <folder of results> <status folder>
//
// `run` uses what the repository itself has (PARTS, below): its own test command, or, where it has no tests, the nearest
// thing that can be checked, which it calls that ("builds, no tests") and never a pass of tests. It ends with 1 where
// something failed, after writing the result. $COMMIT is the repository's commit, $RUN the run's page.
//
// `gather` writes status/<repo>/tests.json for every repository here from the results found; one with none (its job
// stopped before it could say) is "unknown", "did not finish".
import { spawn } from 'node:child_process';
import { appendFileSync, existsSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const temp = mkdtempSync(join(tmpdir(), 'uplink-part-'));

// --- What each repository has to run ------------------------------------------------------------------------------

const PARTS = {
  // As its own workflow has it (.github/workflows/tests.yml): every test against relays of their own, on loopback.
  'uplink-relay': { run: (t) => t.dart(['-j', '2', '--timeout', '4x']) },
  'uplink-crypto': { run: (t) => t.dart() },
  'uplink-plugin-kit': { run: (t) => t.dart() },
  'uplink-routes': { run: (t) => t.flutter() },
  'uplink-voice': { run: (t) => t.flutter() },
  // Its pictures were taken on one macOS, and the runner's draws the edges of letters a little differently (0.05% to
  // 0.21% of a picture's pixels, 2026-12-12): they are held to within NEAR, and all else exactly.
  'uplink-notes': {
    run: async (t) => {
      const own = join(t.at, 'test/flutter_test_config.dart');
      if (!existsSync(own)) {
        writeFileSync(own, nearPictures(NEAR));
        t.note(`its pictures are held to within ${NEAR * 100}% of the Mac's they were taken on`);
      }
      await t.flutter();
    },
  },
  'uplink-p2p': { run: (t) => t.cargo(['--release', '--locked']) },

  // On a Mac: its scripts link Apple's C++ library, and read the music back with the Mac's own FLAC decoder. With
  // DeepFilterNet built first, the first script tries the microphone's test with it too.
  'uplink-voicefx': {
    run: async (t) => {
      const arch = process.arch === 'arm64' ? 'aarch64' : 'x86_64';
      await t.must('DeepFilterNet', 'cargo', ['build', '--release', '--locked', '--target', `${arch}-apple-darwin`], 'deepfilter');
      await t.script('test/run.sh');
      await t.script('test/run_pack.sh');
    },
  },

  // Every helper with a go.mod, as its own workflow has them. Signal's is linked with libsignal, a Rust library built
  // apart, so here it is only vetted: its tests can't be linked.
  'uplink-bridges': {
    run: async (t) => {
      await t.must('the files every helper shares', 'sh', ['tool/same.sh']);
      const helpers = readdirSync(t.at).filter((f) => existsSync(join(t.at, f, 'go.mod'))).sort();
      for (const h of helpers) {
        if (h === 'signal') {
          await t.must('signal builds', 'go', ['vet', './...'], h);
          t.note("Signal's own tests need libsignal, which is built apart: it is vetted, its tests not run");
        } else if (h === 'matrix') await t.go(h, ['-tags', 'goolm'], { CGO_ENABLED: '0' });
        else await t.go(h);
      }
    },
  },

  'uplink-keys-extension': {
    run: async (t) => {
      await t.must('npm ci', 'npm', ['ci', '--ignore-scripts']);
      await t.vitest();
      await t.must('the types', 'npm', ['run', 'typecheck']);
      await t.must('the build', 'npm', ['run', 'build']);
    },
  },

  // Each library against the shared vectors and, on a relay started here from the files beside it ($RELAY), against each
  // other: its own workflow's jobs, in one. UPLINK_TEST_HUB is what turns the live tests on.
  'uplink-sdk': {
    run: async (t) => {
      const hub = process.env.RELAY ? await t.relay(process.env.RELAY) : null;
      if (!hub) t.note('no relay beside it: its live tests not run');
      const env = hub ? { UPLINK_TEST_HUB: hub } : {};
      await t.must("the Rust peer the others' live tests talk to", 'cargo', ['build', '--locked', '-p', 'uplink-core', '--example', 'chat']);
      await t.cargo(['--workspace', '--locked'], env);
      if (await t.must('npm ci (js)', 'npm', ['ci', '--ignore-scripts'], 'js')) await t.nodeTest('js', 'test', env);
      await t.go('go', [], env);
      await t.dart([], 'dart', env);
      if (await t.must('npm ci (web)', 'npm', ['ci'], 'web')) {
        await t.nodeTest('web', 'test', env);
        if (hub) await t.nodeTest('web', 'test:browser', env);
      }
    },
  },

  // No tests of their own. Dart that analyzes without an error is Dart that compiles.
  'glacier-flutter': { tests: false, run: (t) => t.analyze() },
  'uplink-icons': { tests: false, run: (t) => t.analyze() },

  // The docs are built by the app, out of its icons and tokens. What can be held to account alone is the SDK's examples
  // the pages show, built against the SDK ($SDK) by the docs' own script, and that each page listed is there.
  'uplink-docs': {
    tests: false,
    run: async (t) => {
      // sections, developer and sdk: each a list of sections of pages, a page's slug its file in pages/.
      const listed = Object.values(await import(pathToFileURL(join(t.at, 'pages.mjs')).href)).flat();
      const slugs = listed.flatMap((s) => s.pages ?? []).map((p) => p.slug);
      const missing = slugs.filter((s) => !existsSync(join(t.at, 'pages', `${s}.html`)));
      if (!slugs.length) t.failed('pages.mjs names no pages');
      if (missing.length) t.failed(`pages.mjs names pages that are not there: ${missing.join(', ')}`);
      if (!process.env.SDK) return t.failed('no uplink-sdk to build the examples against ($SDK)');
      // What its script asks to be there already: the SDK's packages for JavaScript, and those for Dart in pub's cache.
      if (!(await t.must("the SDK's npm ci", 'npm', ['ci', '--ignore-scripts'], join(process.env.SDK, 'js')))) return;
      if (!(await t.must("the SDK's dart pub get", 'dart', ['pub', 'get'], join(process.env.SDK, 'dart')))) return;
      await t.must("the SDK's examples", 'node', ['sdk/check.mjs', process.env.SDK]);
      t.note("the SDK's examples its pages show are built against uplink-sdk; the pages themselves are built by the app");
    },
  },

  // Plugins are data, never code: each is read by the format's own library ($KIT, uplink-plugin-kit), as the app reads
  // one, and its SHA-256 held to the one the README gives.
  'uplink-plugins': {
    tests: false,
    says: 'checked, no tests',
    run: async (t) => {
      const kit = process.env.KIT;
      if (!kit) return t.failed('no uplink-plugin-kit to read them with ($KIT)');
      const packs = readdirSync(join(t.at, 'examples')).filter((f) => f.endsWith('.uplinkplugin')).sort();
      if (!packs.length) return t.failed('no plugins in examples/');
      mkdirSync(join(kit, 'tool'), { recursive: true });
      writeFileSync(join(kit, 'tool/read_packs.dart'), READ_PACKS);
      if (!(await t.must('dart pub get', 'dart', ['pub', 'get'], kit))) return;
      const given = readFileSync(join(t.at, 'examples/README.md'), 'utf8');
      for (const p of packs) {
        const read = await t.must(p, 'dart', ['run', 'tool/read_packs.dart', join(t.at, 'examples', p)], kit);
        if (!read) continue;
        const sha = /^sha256 ([0-9a-f]{64})$/m.exec(read)?.[1];
        if (!given.includes(`\`${sha}\``)) t.failed(`${p} is ${sha}, which examples/README.md doesn't give`);
      }
      t.note(`${packs.length} example plugins, read by uplink-plugin-kit`);
    },
  },
};

export const REPOS = Object.keys(PARTS);

const NEAR = 0.005;

const nearPictures = (most) => `import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  goldenFileComparator = _Near((goldenFileComparator as LocalFileComparator).basedir.resolve('flutter_test_config.dart'));
  await testMain();
}

class _Near extends LocalFileComparator {
  _Near(super.testFile);

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    final result = await GoldenFileComparator.compareLists(imageBytes, await getGoldenBytes(golden));
    if (result.passed || result.diffPercent <= ${most}) return true;
    throw FlutterError(await generateFailureOutput(result, golden, basedir));
  }
}
`;

const READ_PACKS = `import 'dart:io';
import 'package:uplink_plugin_kit/manifest.dart';

void main(List<String> a) {
  final read = parsePack(File(a.single).readAsBytesSync(), appVersion: '99.0.0', checkMinApp: false);
  for (final i in read.issues) {
    stdout.writeln('\${i.code} \${i.message}');
  }
  stdout.writeln('sha256 \${read.sha256}');
  exit(read.ok ? 0 : 1);
}
`;

// --- Running them ----------------------------------------------------------------------------------------------------

const QUIET_MINUTES = 8;

/** One run: what passed, failed and was skipped, and the names of what failed. */
class Trial {
  constructor(at) {
    this.at = resolve(at);
    this.passed = 0;
    this.skipped = 0;
    this.failures = []; // Tests, by name.
    this.broke = []; // Steps that are not tests: a build, a file missing.
    this.notes = [];
  }

  note(words) { this.notes.push(words); }
  failed(words) { this.broke.push(words); console.error(`FAILED: ${words}`); }

  /**
   * Runs a command, showing what it says, and gives its output and how it ended. One that has said nothing for
   * QUIET_MINUTES is stopped, with all it started: a test that failed can leave a connection open and never end.
   */
  async sh(cmd, args, { cwd = '', env = {}, quiet = false } = {}) {
    const where = resolve(this.at, cwd);
    console.log(`\n$ ${cmd} ${args.join(' ')}   (${where})`);
    return await new Promise((done) => {
      const p = spawn(cmd, args, { cwd: where, env: { ...process.env, ...env }, stdio: ['ignore', 'pipe', 'pipe'], detached: true });
      let out = '', timer;
      const listen = () => {
        clearTimeout(timer);
        timer = setTimeout(() => {
          this.failed(`\`${cmd} ${args.join(' ')}\` never ended: stopped after ${QUIET_MINUTES} minutes without a word`);
          try { process.kill(-p.pid, 'SIGKILL'); } catch { /* Ended just now. */ }
        }, QUIET_MINUTES * 60e3);
      };
      listen();
      for (const [from, to] of [[p.stdout, process.stdout], [p.stderr, process.stderr]]) {
        from.setEncoding('utf8');
        from.on('data', (d) => { out += d; listen(); if (!quiet) to.write(d); });
      }
      const end = (ok, said) => { clearTimeout(timer); done({ ok, out: said }); };
      p.on('error', (e) => end(false, String(e)));
      p.on('close', (code) => end(code === 0, out));
    });
  }

  /** A step that is not a test and has to work: its output, or null where it failed. */
  async must(what, cmd, args, cwd = '', env = {}) {
    const { ok, out } = await this.sh(cmd, args, { cwd, env });
    if (ok) return out || ' ';
    this.failed(`${what}: \`${cmd} ${args.join(' ')}\` failed`);
    return null;
  }

  /** Adds a suite's counts. One that ended badly with no test to blame is a step that broke. */
  add(what, ok, { passed = 0, skipped = 0, failures = [] }) {
    this.passed += passed;
    this.skipped += skipped;
    this.failures.push(...failures);
    if (!ok && !failures.length && !this.broke.length) this.failed(`${what} ended badly, and no test says why`);
    else if (ok && !passed && !failures.length) this.failed(`${what} ran no test`);
  }

  async dart(args = [], cwd = '', env = {}) {
    if (!(await this.must('dart pub get', 'dart', ['pub', 'get'], cwd))) return;
    const log = join(temp, `dart-${Math.random()}.jsonl`);
    const { ok } = await this.sh('dart', ['test', ...args, '--file-reporter', `json:${log}`], { cwd, env });
    this.add('dart test', ok, readDart(log));
  }

  async flutter(args = []) {
    if (!(await this.must('flutter pub get', 'flutter', ['pub', 'get']))) return;
    const log = join(temp, 'flutter.jsonl');
    const { ok } = await this.sh('flutter', ['test', ...args, '--file-reporter', `json:${log}`]);
    this.add('flutter test', ok, readDart(log));
  }

  async analyze() {
    if (!(await this.must('flutter pub get', 'flutter', ['pub', 'get']))) return;
    await this.must('the analyzer', 'flutter', ['analyze', '--no-pub', '--no-fatal-infos', '--no-fatal-warnings']);
  }

  async cargo(args, env = {}) {
    const { ok, out } = await this.sh('cargo', ['test', '--no-fail-fast', ...args], { env });
    this.add('cargo test', ok, readCargo(out));
  }

  async go(cwd, args = [], env = {}) {
    const { ok, out } = await this.sh('go', ['test', '-json', ...args, './...'], { cwd, env, quiet: true });
    const said = readGo(out, cwd);
    console.log(said.words);
    this.add(`go test (${cwd})`, ok, said);
  }

  async vitest() {
    const log = join(temp, 'vitest.json');
    const { ok } = await this.sh('npx', ['vitest', 'run', '--reporter=default', '--reporter=json', `--outputFile.json=${log}`]);
    this.add('vitest', ok, readVitest(log));
  }

  /** `npm run <script>`, which is node --test. */
  async nodeTest(cwd, script, env = {}) {
    const { ok, out } = await this.sh('npm', ['run', script], { cwd, env: { ...env, NODE_OPTIONS: '--test-reporter=tap' } });
    this.add(`npm run ${script} (${cwd})`, ok, readTap(out));
  }

  /** A C test's script, which says "ok: …" or "FAIL: …" for each thing it holds. */
  async script(path) {
    const { ok, out } = await this.sh('sh', [path]);
    this.add(path, ok, readChecks(out));
  }

  /** A relay on this machine, from its own source, taking part in nothing outside it: its address, or null. */
  async relay(from) {
    if (!(await this.must("the relay's dart pub get", 'dart', ['pub', 'get'], resolve(from)))) return null;
    const port = 18787;
    const p = spawn('dart', ['run', 'bin/relay.dart', '--host', '127.0.0.1', '--port', `${port}`, '--data', join(temp, 'relay')], {
      cwd: resolve(from),
      env: { ...process.env, GHOST_HUB_NAMES: `127.0.0.1:${port}`, GHOST_FED: 'off', GHOST_USAGE: 'off', GHOST_CHAIN: 'off' },
      stdio: ['ignore', 'pipe', 'pipe'],
    });
    process.on('exit', () => p.kill());
    let said = '';
    for (const s of [p.stdout, p.stderr]) s.on('data', (d) => (said += d));
    for (let i = 0; i < 120 && !said.includes('listening') && p.exitCode === null; i++) await new Promise((r) => setTimeout(r, 500));
    if (said.includes('listening')) return `ws://127.0.0.1:${port}/hub`;
    this.failed(`the relay did not start:\n${said}`);
    return null;
  }
}

// --- Reading what they said ------------------------------------------------------------------------------------------

const lines = (text) => text.split(/\r?\n/);

/** `dart test` and `flutter test`'s JSON log: a line for each event. A file that would not load is a failure by name. */
export function readDart(file) {
  const said = { passed: 0, skipped: 0, failures: [] }, names = new Map();
  if (!existsSync(file)) return said;
  for (const line of lines(readFileSync(file, 'utf8'))) {
    let e;
    try { e = JSON.parse(line); } catch { continue; }
    if (e.type === 'testStart') names.set(e.test.id, e.test.name);
    if (e.type !== 'testDone' || e.hidden) continue;
    if (e.skipped) said.skipped++;
    else if (e.result === 'success') said.passed++;
    else said.failures.push(names.get(e.testID) ?? '?');
  }
  return said;
}

export function readCargo(out) {
  const said = { passed: 0, skipped: 0, failures: [] };
  for (const line of lines(out)) {
    const sum = /^test result: \w+\. (\d+) passed; \d+ failed; (\d+) ignored/.exec(line);
    if (sum) { said.passed += +sum[1]; said.skipped += +sum[2]; }
    // A test's own words can come between its name and how it ended, so the failures are read from the list at the end.
    const name = /^ {4}(\S+(?: - .+)?)$/.exec(line);
    if (name && said.listing) said.failures.push(name[1]);
    if (/^failures:$/.test(line)) said.listing = true;
    else if (line && !name) said.listing = false;
  }
  delete said.listing;
  said.failures = [...new Set(said.failures)];
  return said;
}

/** `go test -json`: the tests themselves, not their subtests; and the words of the packages and of what failed. */
export function readGo(out, where = '') {
  const said = { passed: 0, skipped: 0, failures: [], words: '' }, words = new Map();
  const at = (e) => `${e.Package}/${e.Test ?? ''}`;
  for (const line of lines(out)) {
    let e;
    try { e = JSON.parse(line); } catch { if (line.trim()) said.words += `${line}\n`; continue; }
    if (e.Action === 'output') {
      if (e.Test) words.set(at(e), (words.get(at(e)) ?? '') + e.Output);
      else said.words += e.Output;
    } else if (e.Action === 'build-output') said.words += e.Output;
    if (!e.Test) continue;
    if (e.Action === 'fail') said.words += words.get(at(e)) ?? '';
    if (e.Test.includes('/')) continue;
    if (e.Action === 'pass') said.passed++;
    if (e.Action === 'skip') said.skipped++;
    if (e.Action === 'fail') said.failures.push(where ? `${where}: ${e.Test}` : e.Test);
  }
  return said;
}

export function readVitest(file) {
  const said = { passed: 0, skipped: 0, failures: [] };
  if (!existsSync(file)) return said;
  for (const f of JSON.parse(readFileSync(file, 'utf8')).testResults ?? []) {
    if (f.status === 'failed' && !f.assertionResults.length) said.failures.push(f.name);
    for (const t of f.assertionResults) {
      if (t.status === 'passed') said.passed++;
      else if (t.status === 'failed') said.failures.push(t.fullName);
      else said.skipped++;
    }
  }
  return said;
}

/** node --test's TAP: its tests, and not the steps inside one (which are indented). One stopped halfway counts too. */
export function readTap(out) {
  const said = { passed: 0, skipped: 0, failures: [] };
  for (const [, not, name, why] of out.matchAll(/^(not )?ok \d+ - (.*?)(?: # (SKIP|TODO).*)?$/gm)) {
    if (why) said.skipped++;
    else if (not) said.failures.push(name);
    else said.passed++;
  }
  return said;
}

export function readChecks(out) {
  const said = { passed: 0, skipped: 0, failures: [] };
  for (const line of lines(out)) {
    if (/^(ok: |PASS$|the Mac's own FLAC decoder read it)/.test(line)) said.passed++;
    else if (line.startsWith('FAIL: ')) said.failures.push(line.slice(6));
  }
  return said;
}

// --- Saying it -------------------------------------------------------------------------------------------------------

const n = (x) => x.toLocaleString('en-US');

/** What a trial comes to, in the status files' words. */
export function verdict(repo, { passed, skipped, failures, broke, notes = [] }, { tests = true, says } = {}) {
  const state = failures.length || broke.length ? 'failed' : 'passed';
  let words;
  if (failures.length) words = `${n(failures.length)} failed, ${n(passed)} passed`;
  else if (!tests) words = broke.length ? 'does not build' : says ?? 'builds, no tests';
  else if (broke.length) words = passed ? `${n(passed)} passed, a build failed` : 'did not run';
  else words = `${n(passed)} passed`;
  const note = [...(skipped ? [`${n(skipped)} skipped`] : []), ...notes].join('; ');
  return { repo, check: 'tests', state, says: words, ...(tests ? {} : { tests: false }), ...(note ? { note } : {}) };
}

async function run(repo, at, to) {
  const part = PARTS[repo];
  if (!part) throw new Error(`No such repository here: ${repo}. There are ${REPOS.join(', ')}.`);
  const trial = new Trial(at);
  try { await part.run(trial); } catch (e) { trial.failed(`${e?.stack ?? e}`); }
  const said = { ...verdict(repo, trial, part), commit: process.env.COMMIT ?? '', at: now(), run: process.env.RUN ?? '' };
  mkdirSync(dirname(resolve(to)), { recursive: true });
  writeFileSync(to, `${JSON.stringify(said)}\n`);
  const all = [...trial.broke, ...trial.failures];
  const words = [`### ${repo}: ${said.says}`, '', ...(said.note ? [`${said.note}.`, ''] : []), ...all.slice(0, 100).map((f) => `- ${f.replaceAll('\n', ' ')}`)].join('\n');
  console.log(`\n${words}`);
  if (process.env.GITHUB_STEP_SUMMARY) appendFileSync(process.env.GITHUB_STEP_SUMMARY, `${words}\n`);
  return said.state === 'passed' ? 0 : 1;
}

const now = () => new Date().toISOString().replace(/\.\d+Z$/, 'Z');

export function gather(from, to, { run = process.env.RUN ?? '', at = now() } = {}) {
  const found = new Map();
  for (const f of existsSync(from) ? readdirSync(from, { recursive: true }) : []) {
    if (!f.endsWith('.json')) continue;
    try { const r = JSON.parse(readFileSync(join(from, f), 'utf8')); found.set(r.repo, r); } catch { /* as if it never came */ }
  }
  for (const repo of REPOS) {
    const said = found.get(repo) ?? { repo, check: 'tests', state: 'unknown', says: 'did not finish', commit: '', at, run };
    mkdirSync(join(to, repo), { recursive: true });
    writeFileSync(join(to, repo, 'tests.json'), `${JSON.stringify(said)}\n`);
    console.log(`${repo}: ${said.state}, ${said.says}`);
  }
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? '').href) {
  const [what, ...a] = process.argv.slice(2);
  if (what === 'run' && a.length === 3) process.exit(await run(...a));
  else if (what === 'gather' && a.length === 2) gather(...a);
  else {
    console.error('node tool/ci/parts.mjs run <repo> <folder> <result.json> | gather <results> <status folder>');
    process.exit(64);
  }
}
