#!/usr/bin/env node
/**
 * Uplink's security and dependency checks, for the app and for each repository it is made of (.gitmodules). Matt,
 * 2026-12-11, of Uplink's CI: "code quality reports, unit tests, e2e tests, and more".
 *
 *   node tool/ci/security.mjs                     scans this checkout's last commit (each part at the commit the app
 *                                                 pins) and writes what it found to build/security/report.md
 *   node tool/ci/security.mjs --self-test         plants one of each thing in a scratch folder and checks each is found
 *
 *   --tree <folder>       scan this folder as it is, rather than the last commit (CI: glyph's messaging/)
 *   --workflows <folder>  glyph's .github/workflows, whose messaging-* are the ones that run for Uplink (CI: its own
 *                         checkout's; said where nothing is: fetched from glyph's main)
 *   --out <folder>        where the report and the scanners go (build/security, which git ignores)
 *   --counts <file>       the public half alone, as JSON: for each repository passed or failed, and how many to fix
 *   --history <how>       parts (said where nothing is: every commit of the 14 parts), all (the app's published history
 *                         as well, half a gigabyte to fetch), none
 *
 * WHAT IT LOOKS FOR, each by a free scanner held to a version and a SHA-256 ([TOOLS]):
 *   secrets     gitleaks, over every file and every commit (tool/ci/security/gitleaks.toml), and files that should
 *               never be in git by their names alone.
 *   packages    osv-scanner, over every lock file: known vulnerabilities, and in Go whether our code reaches them. What
 *               no lock file shows is asked of OSV here: the app's Android libraries, and the libraries that come
 *               already built (tool/ci/security/native.json).
 *   licences    the licence of each package, against that of the folder it is used in: nothing copyleft under MIT.
 *               uplink-bridges is AGPL and may use what it is built on (its README).
 *   workflows   zizmor: actions not held to a commit, permissions wider than needed, text from outside run as a script.
 *   old         packages given up by their makers, withdrawn, or a year and more behind. Told, never failed for.
 *
 * WHAT IS PUBLIC. CI runs in a public repository, so its log, its summary and its files may say one thing for each
 * repository: passed, or failed and how many to fix. Never what, where, or even of which kind. This program prints
 * nothing more wherever it runs, and writes what it found to a file only its owner can read; the workflow neither
 * prints nor keeps that file. To read it, run this on your own computer: the same commit gives the same findings.
 *
 * WHAT IS LEFT OUT. A finding somebody has looked into and found not to matter is named in
 * tool/ci/security/accepted.json by the id the report gives it, until a date, when it is looked at again. The file is
 * public and an id says nothing by itself: why it was accepted is kept with the private reports, not there.
 *
 * Node alone, nothing to install. Go is used where it is there (osv-scanner's own reading of Go code).
 */
import { spawnSync } from 'node:child_process';
import { createHash, randomBytes } from 'node:crypto';
import { chmodSync, copyFileSync, existsSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, realpathSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { basename, dirname, join, relative, resolve, sep } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const ROOT = resolve(HERE, '../..');
const DAY = 86400000;

const args = process.argv.slice(2);
const flag = (name) => {
  const at = args.indexOf(`--${name}`);
  return at < 0 ? undefined : args[at + 1];
};
const has = (name) => args.includes(`--${name}`);

const OUT = resolve(flag('out') ?? join(ROOT, 'build/security'));
/** The log no one but its owner reads: the scanners' own words, and why a step went wrong. */
const LOG = join(OUT, 'log.txt');
const log = (text) => writeFileSync(LOG, `${text}\n`, { flag: 'a', mode: 0o600 });
const say = (text) => console.log(text);

// --- the scanners -----------------------------------------------------------------------------------------------------

/** Each scanner's release and its file's SHA-256, as its maker's checksums give it. Moving one on: both together. */
const TOOLS = {
  gitleaks: {
    from: 'https://github.com/gitleaks/gitleaks/releases/download/v8.30.1/',
    files: {
      'linux-x64': ['gitleaks_8.30.1_linux_x64.tar.gz', '551f6fc83ea457d62a0d98237cbad105af8d557003051f41f3e7ca7b3f2470eb'],
      'darwin-arm64': ['gitleaks_8.30.1_darwin_arm64.tar.gz', 'b40ab0ae55c505963e365f271a8d3846efbc170aa17f2607f13df610a9aeb6a5'],
    },
  },
  'osv-scanner': {
    from: 'https://github.com/google/osv-scanner/releases/download/v2.7.1/',
    files: {
      'linux-x64': ['osv-scanner_linux_amd64', 'fb7dab19a8bd9bbe5c3189f09d4b7ee1820c9553a23bac202648a56efd2f6ee8'],
      'darwin-arm64': ['osv-scanner_darwin_arm64', 'b22c02877a811c8f78956e8643efa554932b7378f590d13f8e97d4e9448a29f3'],
    },
  },
  zizmor: {
    from: 'https://github.com/zizmorcore/zizmor/releases/download/v1.33.1/',
    files: {
      'linux-x64': ['zizmor-x86_64-unknown-linux-gnu.tar.gz', '3e6a301c7a820a2501915f5a9de8c0486da82bdec7965f068477538a98743d43'],
      'darwin-arm64': ['zizmor-aarch64-apple-darwin.tar.gz', '68516d45723aac36e9c87c47d56e8418009fcb919c6ceb44514d85b9d0c1c011'],
    },
  },
};

const sha256 = (data) => createHash('sha256').update(data).digest('hex');

/** [name]'s program, fetched once: opened only where the file is the one its maker released. */
async function tool(name) {
  const here = `${process.platform}-${process.arch}`;
  const [file, sum] = TOOLS[name].files[here] ?? [];
  if (!file) throw new Error(`${name} is not pinned for ${here}`);
  const dir = join(OUT, 'bin', sum.slice(0, 16));
  const program = join(dir, name);
  if (existsSync(program)) return program;
  mkdirSync(dir, { recursive: true });
  const data = Buffer.from(await (await ask(`${TOOLS[name].from}${file}`)).arrayBuffer());
  if (sha256(data) !== sum) throw new Error(`${name} is not the file its maker released`);
  const fetched = join(dir, file);
  writeFileSync(fetched, data);
  if (file.endsWith('.tar.gz')) {
    const opened = join(dir, 'opened');
    mkdirSync(opened, { recursive: true });
    if (spawnSync('tar', ['-xzf', fetched, '-C', opened]).status !== 0) throw new Error(`${name} could not be opened`);
    const inside = walk(opened).find((path) => basename(path) === name);
    if (!inside) throw new Error(`${name} is not in its own file`);
    copyFileSync(join(opened, inside), program);
  } else {
    copyFileSync(fetched, program);
  }
  chmodSync(program, 0o700);
  return program;
}

/** Runs [cmd], its words to the private log. [fine] are the codes it may end with; any other is a step that failed. */
function run(cmd, cmdArgs, { fine = [0], ...options } = {}) {
  const result = spawnSync(cmd, cmdArgs, { encoding: 'utf8', maxBuffer: 512 * 1024 * 1024, ...options });
  log(`$ ${basename(cmd)} ${cmdArgs.join(' ')}\n${result.stderr ?? ''}`);
  if (result.error) throw result.error;
  if (!fine.includes(result.status)) throw new Error(`${basename(cmd)} ended with ${result.status}`);
  return result.stdout;
}

/** [url], asked again twice where the network or the server fails. A 404 is an answer: null. */
async function ask(url, body) {
  for (let attempt = 1; ; attempt++) {
    let why;
    try {
      const reply = await fetch(url, {
        signal: AbortSignal.timeout(120000),
        ...(body ? { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(body) } : {}),
      });
      if (reply.ok) return reply;
      if (reply.status === 404) return null;
      why = `${url}: ${reply.status}`;
    } catch (error) {
      why = `${url}: ${error.message}`;
    }
    log(why);
    if (attempt === 3) throw new Error(why);
    await new Promise((done) => setTimeout(done, attempt * 3000));
  }
}
const askJson = async (url, body) => (await ask(url, body))?.json() ?? null;

/** [work] done for each of [list], eight at a time. */
async function each(list, work) {
  const left = [...list];
  await Promise.all(Array.from({ length: 8 }, async () => { while (left.length) await work(left.shift()); }));
}

// --- the tree, and whose each file is ---------------------------------------------------------------------------------

/** Every file under [dir], by its path from there. */
function walk(dir, under = '') {
  const found = [];
  for (const entry of readdirSync(join(dir, under), { withFileTypes: true })) {
    const path = under ? `${under}/${entry.name}` : entry.name;
    if (entry.isDirectory()) {
      if (entry.name !== '.git') found.push(...walk(dir, path));
    } else if (entry.isFile()) found.push(path);
  }
  return found;
}

/** The parts, as .gitmodules has them: `{ path, repo, url }`, the repository by its name on GitHub. */
function partsOf(tree) {
  const file = join(tree, '.gitmodules');
  if (!existsSync(file)) return [];
  const parts = [];
  for (const line of readFileSync(file, 'utf8').split('\n')) {
    const said = /^\s*(path|url)\s*=\s*(\S+)/.exec(line);
    if (line.startsWith('[')) parts.push({});
    else if (said) parts.at(-1)[said[1]] = said[2];
  }
  for (const part of parts) part.repo = basename(part.url, '.git');
  return parts;
}

/** A new folder for this run alone, by its real path (a Mac's own is a link), which is how the scanners name files. */
const scratch = (kind) => realpathSync(mkdtempSync(join(tmpdir(), `uplink-security-${kind}`)));

/** A copy of the last commit, each part at the commit the app pins: what git holds, and nothing else on this computer. */
function exportTree() {
  const tree = scratch('');
  const unpack = (repo, commit, to) => {
    mkdirSync(to, { recursive: true });
    const packed = spawnSync('git', ['-C', repo, 'archive', commit], { maxBuffer: 2 ** 31 });
    if (packed.status !== 0 || spawnSync('tar', ['-x', '-C', to], { input: packed.stdout, maxBuffer: 2 ** 31 }).status !== 0) {
      throw new Error(`${repo} could not be copied at ${commit}: git submodule update --init`);
    }
  };
  unpack(ROOT, 'HEAD', tree);
  for (const part of partsOf(tree)) {
    part.commit = run('git', ['-C', ROOT, 'rev-parse', `HEAD:${part.path}`]).trim();
    unpack(join(ROOT, part.path), part.commit, join(tree, part.path));
  }
  return tree;
}

/** glyph's workflows as its main has them: Uplink's builds and checks run there (tool/lib/runners.mjs). */
function glyphWorkflows(dir) {
  const clone = join(dir, 'glyph');
  run('git', ['clone', '-q', '--depth', '1', '--filter=blob:none', '--no-checkout', 'https://github.com/InfamousVague/glyph.git', clone]);
  run('git', ['-C', clone, 'checkout', '-q', 'HEAD', '--', '.github/workflows']);
  return join(clone, '.github/workflows');
}

/** The commit each repository is at, for the status files. In glyph the parts are plain files, but a folder's tree is
 * the same object as that of the commit it came from, so the part's own history says which one that was. */
function commitsOf(tree, parts, clones) {
  const commits = {};
  const git = (repo, ...rest) => {
    const result = spawnSync('git', ['-C', repo, ...rest], { encoding: 'utf8', maxBuffer: 64 * 1024 * 1024 });
    return result.status === 0 ? result.stdout.trim() : '';
  };
  for (const part of parts) {
    const pinned = git(ROOT, 'rev-parse', `HEAD:./${part.path}`);
    if (git(ROOT, 'cat-file', '-t', pinned) !== 'tree') {
      commits[part.repo] = pinned; // the app's own repository: the pin is the commit
      continue;
    }
    const line = git(clones[part.repo] ?? '/', 'log', '--all', '--format=%H %T').split('\n').find((l) => l.endsWith(` ${pinned}`));
    commits[part.repo] = line?.split(' ')[0] ?? '';
  }
  // The app's, as glyph's message gives it ("Uplink 0.13.61 (UplinkMessenger/Uplink 99908a2a…)"), or as git has it.
  const said = /\bUplink [0-9.]+ \((?:UplinkMessenger\/Uplink )?([0-9a-f]{8,40})\)/.exec(git(ROOT, 'log', '-1', '--format=%B'));
  commits.Uplink = said?.[1] ?? (existsSync(join(ROOT, '.git')) ? git(ROOT, 'rev-parse', 'HEAD') : '');
  return commits;
}

// --- secrets ----------------------------------------------------------------------------------------------------------

const RULES = join(HERE, 'security/gitleaks.toml');

/** Files that hold keys whatever is in them. An example or a sample of one may be there. */
const KEEPS_KEYS = /(?:^|\/)(?:\.env(?:\.[\w-]+)?|relay\.env|key\.properties|local\.properties|id_(?:rsa|dsa|ecdsa|ed25519)|google-services\.json|GoogleService-Info\.plist|\.npmrc|\.netrc|credentials(?:\.json)?)$|\.(?:pem|p8|p12|pfx|jks|keystore|mobileprovision|provisionprofile)$/;

async function secrets(tree, files, findings, whose) {
  const gitleaks = await tool('gitleaks');
  const out = join(OUT, 'raw/secrets.json');
  // --redact: the report says which file and what kind, never the thing itself, not even to its owner.
  run(gitleaks, ['dir', '.', '-c', RULES, '--redact=100', '--no-banner', '--exit-code', '0', '--report-format', 'json', '--report-path', out], { cwd: tree });
  for (const hit of readJson(out)) {
    findings.push({ repo: whose(hit.File), check: 'secret', what: hit.RuleID, where: `${hit.File}:${hit.StartLine}`, why: hit.Description, key: [hit.File, hit.RuleID, hit.StartLine], severity: 'critical', unit: hit.File });
  }
  for (const file of files.filter((f) => KEEPS_KEYS.test(f))) {
    findings.push({ repo: whose(file), check: 'secret', what: 'a file that keeps keys', where: file, why: 'A file of this name has no business in git, whatever is in it now.', key: [file], severity: 'critical', unit: file });
  }
}

/** Every commit of the repositories' public histories: a secret taken out again is still there for anyone to read. */
async function history(parts, how, findings, clones) {
  if (how === 'none') return;
  const gitleaks = await tool('gitleaks');
  const all = [...parts, ...(how === 'all' ? [{ repo: 'Uplink', url: 'https://github.com/UplinkMessenger/Uplink.git' }] : [])];
  for (const { repo, url } of all) {
    const clone = join(clones.dir, `${repo}.git`);
    run('git', ['clone', '-q', '--bare', `https://github.com/UplinkMessenger/${basename(url)}`, clone]);
    clones[repo] = clone;
    const out = join(OUT, `raw/history-${repo}.json`);
    run(gitleaks, ['git', clone, '--log-opts=--all', '-c', RULES, '--redact=100', '--no-banner', '--exit-code', '0', '--report-format', 'json', '--report-path', out]);
    const seen = new Set();
    for (const hit of readJson(out)) {
      const what = `${hit.RuleID} ${hit.File}`;
      if (seen.has(what)) continue; // one file's line, moved from commit to commit
      seen.add(what);
      findings.push({ repo, check: 'secret', what: hit.RuleID, where: `${hit.File}:${hit.StartLine} in commit ${hit.Commit.slice(0, 12)}`, why: `${hit.Description}. In the public history, whatever the files are now.`, key: ['history', hit.File, hit.RuleID], severity: 'critical', unit: hit.File });
    }
  }
}

// --- packages ---------------------------------------------------------------------------------------------------------

const LOCKS = /(?:^|\/)(?:pubspec\.lock|Cargo\.lock|go\.mod|package-lock\.json)$/;
const LEVELS = [[9, 'critical'], [7, 'high'], [4, 'medium'], [0, 'low']];
const levelOf = (score) => LEVELS.find(([least]) => Number(score || 0) >= least)[1];

/** A CVSS 3 vector's base score, by FIRST's own formula; 0 for a vector of another kind (the finding says "low" then). */
function scoreOf(vector) {
  const m = Object.fromEntries((/^CVSS:3\.\d\/(.*)$/.exec(vector ?? '')?.[1] ?? '').split('/').map((part) => part.split(':')));
  if (!m.AV) return 0;
  const weigh = { H: 0.56, L: 0.22, N: 0 };
  const changed = m.S === 'C';
  const lost = 1 - (1 - weigh[m.C]) * (1 - weigh[m.I]) * (1 - weigh[m.A]);
  const impact = changed ? 7.52 * (lost - 0.029) - 3.25 * (lost - 0.02) ** 15 : 6.42 * lost;
  const ease = 8.22 * { N: 0.85, A: 0.62, L: 0.55, P: 0.2 }[m.AV] * { L: 0.77, H: 0.44 }[m.AC]
    * (changed ? { N: 0.85, L: 0.68, H: 0.5 } : { N: 0.85, L: 0.62, H: 0.27 })[m.PR] * { N: 0.85, R: 0.62 }[m.UI];
  if (impact <= 0) return 0;
  return Math.ceil(Math.min((changed ? 1.08 : 1) * (impact + ease), 10) * 10 - 1e-6) / 10;
}

async function packages(tree, files, findings, whose) {
  const osv = await tool('osv-scanner');
  const out = join(OUT, 'raw/packages.json');
  // Ends with 1 where it found anything. goolm: the tag the Matrix helper is built with (tool/build-matrixsidecar.sh),
  // without which its code can't be read.
  run(osv, ['scan', 'source', '-r', '--no-ignore', '--all-packages', '--licenses', '--x-flag-deprecated-packages', '--format', 'json', '--output-file', out, '.'],
    { cwd: tree, fine: [0, 1], env: { ...process.env, GOFLAGS: '-tags=goolm' } });
  const { results } = readJson(out);

  // Every lock file was read: one the scanner passes over would count as having nothing wrong with it.
  const read = new Set(results.map((r) => fromTree(tree, r.source.path)));
  for (const lock of files.filter((f) => LOCKS.test(f))) {
    const empty = /go\.mod$/.test(lock) ? !/^\s*(?:require|\t\S+ v)/m.test(readFileSync(join(tree, lock), 'utf8')) : false;
    if (!read.has(lock) && !empty) throw new Error(`${lock} was not read`);
  }

  for (const result of results) {
    const lock = fromTree(tree, result.source.path);
    // The app's own packages and the SDK's are not pub.dev's of the same name ("glacier" is another's there).
    if (lock.endsWith('pubspec.lock')) {
      const hosted = versionsIn(readFileSync(join(tree, lock), 'utf8'));
      result.packages = result.packages.filter(({ package: pack }) => hosted[pack.name]);
    }
    for (const { package: pack, groups = [], vulnerabilities = [], dependency_groups: used = [] } of result.packages) {
      const repo = whose(lock);
      // What only builds or tests the code reaches nobody: in the report, and not counted.
      const tools = used.length > 0 && used.every((group) => group === 'dev');
      for (const group of groups) {
        const known = vulnerabilities.filter((v) => group.ids.includes(v.id));
        const analysis = Object.values(group.experimentalAnalysis ?? group.experimental_analysis ?? {});
        const reached = analysis.length === 0 || analysis.some((a) => a.called);
        const given = known.some((v) => v.affected?.some((a) => a.database_specific?.informational === 'unmaintained'));
        const about = known.map((v) => v.summary || v.details || '').sort((a, b) => b.length - a.length)[0]?.split('\n')[0].slice(0, 200) ?? '';
        const fixed = [...new Set(known.flatMap((v) => (v.affected ?? []).filter((a) => a.package?.name === pack.name)
          .flatMap((a) => (a.ranges ?? []).flatMap((range) => range.events.map((e) => e.fixed).filter(Boolean)))))];
        findings.push({
          repo, check: given ? 'old' : 'package', what: `${pack.name} ${pack.version}`, where: lock, unit: `${lock} ${pack.name}`,
          why: `${group.ids.join(', ')}: ${about}${fixed.length ? ` (put right in ${fixed.join(', ')})` : ''}`,
          key: [lock, pack.name, [...group.ids].sort()[0]], severity: given ? 'low' : levelOf(group.max_severity),
          aside: tools ? 'builds or tests the code, and goes out with nothing' : reached ? undefined : 'our code never reaches it',
        });
      }
      if (pack.deprecated) findings.push({ repo, check: 'old', what: `${pack.name} ${pack.version}`, where: lock, why: 'withdrawn or given up by its makers', key: [lock, pack.name, 'deprecated'], severity: 'low' });
    }
  }
  return results;
}

/** The app's Android libraries, which Gradle keeps in no lock file: the ones build.gradle.kts names outright. */
async function android(tree, files, findings, whose) {
  for (const file of files.filter((f) => /\.gradle(?:\.kts)?$/.test(f))) {
    for (const [, how, name, version] of readFileSync(join(tree, file), 'utf8').matchAll(/^\s*(\w+)\("([\w.-]+:[\w.-]+):([\w.-]+)"\)/gm)) {
      const { vulns = [] } = await askJson('https://api.osv.dev/v1/query', { version, package: { name, ecosystem: 'Maven' } });
      for (const v of vulns) {
        const score = v.severity?.map((s) => scoreOf(s.score)).sort().at(-1);
        findings.push({ repo: whose(file), check: 'package', what: `${name} ${version}`, where: file, unit: `${file} ${name}`, why: `${v.id}: ${v.summary ?? ''}`, key: [file, name, v.id], severity: levelOf(score), aside: how.startsWith('test') ? 'tests the code, and goes out with nothing' : undefined });
      }
    }
  }
}

/** The libraries that come already built inside a package (native.json), by the commit each was released at. */
async function native(tree, findings) {
  const { repo, libraries } = readJson(join(HERE, 'security/native.json'));
  const lock = existsSync(join(tree, 'pubspec.lock')) ? versionsIn(readFileSync(join(tree, 'pubspec.lock'), 'utf8')) : {};
  const moved = new Set();
  await each(libraries, async (library) => {
    const within = library.in.filter((carrier) => {
      const [name, version] = carrier.split(' ');
      if (lock[name] === version) return true;
      moved.add(`${name} ${lock[name] ?? 'gone'}`);
      return false;
    });
    if (!within.length) return;
    const { vulns = [] } = await askJson('https://api.osv.dev/v1/query', { commit: library.commit });
    for (const v of vulns) for (const carrier of within) {
      const score = v.severity?.map((s) => scoreOf(s.score)).sort().at(-1);
      findings.push({ repo, check: 'package', what: `${library.name} ${library.version}`, where: `already built, in ${carrier}`, unit: carrier, why: `${v.id}: ${(v.summary ?? v.details ?? '').split('\n')[0].slice(0, 200)}`, key: [carrier, library.name, v.id], severity: levelOf(score) });
    }
  });
  for (const carrier of moved) findings.push({ repo, check: 'package', what: carrier, where: 'tool/ci/security/native.json', unit: carrier.split(' ')[0], why: 'The package has moved on from the version its libraries were read from: read them again (native.json says how).', key: ['native', carrier], severity: 'medium' });
}

/** A pubspec.lock's packages from pub.dev, by name. */
function versionsIn(lock) {
  const versions = {};
  for (const [, name, body] of lock.matchAll(/^ {2}(\w+):\n((?: {4}.*\n?)+)/gm)) if (/source: hosted/.test(body)) versions[name] = /version: "([^"]+)"/.exec(body)?.[1];
  return versions;
}

// --- licences ---------------------------------------------------------------------------------------------------------

const COPYLEFT = /^(?:A?GPL|LGPL|SSPL|OSL|EUPL|CC-BY-(?:NC|ND|SA)|BUSL|RPL|CPAL|Elastic|Sleepycat)/i;

/** Whether [expression] (SPDX) leaves a way to use the package under a licence that isn't copyleft. */
function permits(expression) {
  const words = expression.match(/\(|\)|[^\s()]+/g) ?? [];
  let at = 0;
  const one = () => {
    if (words[at] === '(') {
      at++;
      const inside = any();
      at++;
      return inside;
    }
    const fine = !COPYLEFT.test(words[at++] ?? '');
    if (words[at]?.toUpperCase() === 'WITH') at += 2;
    return fine;
  };
  const both = () => {
    let fine = one();
    while (words[at]?.toUpperCase() === 'AND') { at++; fine = one() && fine; }
    return fine;
  };
  function any() {
    let fine = both();
    while (words[at]?.toUpperCase() === 'OR') { at++; fine = both() || fine; }
    return fine;
  }
  return any();
}

async function licences(tree, results, findings, whose) {
  /** The licence a folder's own files are under: the nearest LICENSE above it. */
  const own = (path) => {
    for (let dir = dirname(path); ; dir = dirname(dir)) {
      if (existsSync(join(tree, dir, 'LICENSE'))) return readFileSync(join(tree, dir, 'LICENSE'), 'utf8');
      if (dir === '.') return '';
    }
  };
  /** Whether [name] is the crate the lock file is of: it has no source there but this folder. */
  const ours = (lock, name) => new RegExp(`name = "${name}"\\nversion = "[^"]+"\\n(?!source)`).test(readFileSync(join(tree, lock), 'utf8'));
  const pub = new Map(); // pub.dev is asked itself: the scanner doesn't know its licences
  for (const result of results) for (const { package: pack } of result.packages) if (pack.ecosystem === 'Pub') pub.set(pack.name, []);
  await each(pub.keys(), async (name) => {
    const score = await askJson(`https://pub.dev/api/packages/${name}/score`);
    pub.set(name, (score?.tags ?? []).filter((t) => /^license:(?!fsf-libre|osi-approved)/.test(t)).map((t) => t.slice(8)));
  });
  for (const result of results) {
    const lock = fromTree(tree, result.source.path);
    if (/GNU AFFERO GENERAL PUBLIC LICENSE/.test(own(lock))) continue;
    for (const { package: pack, licenses = [], dependency_groups: used = [] } of result.packages) {
      if (used.length && used.every((group) => group === 'dev')) continue;
      const said = (pack.ecosystem === 'Pub' ? pub.get(pack.name) : licenses).filter((l) => l !== 'UNKNOWN' && l !== 'unknown');
      const where = { repo: whose(lock), check: 'licence', what: `${pack.name} ${pack.version}`, where: lock, unit: `${lock} licence ${pack.name}`, key: [lock, pack.name, 'licence'] };
      if (said.some((l) => !permits(l))) findings.push({ ...where, why: `${said.join(' and ')}, in a folder that says it is under a licence that is not copyleft`, severity: 'medium' });
      else if (!said.length && !(lock.endsWith('Cargo.lock') && ours(lock, pack.name))) findings.push({ ...where, check: 'old', why: 'no licence that could be read: look at its own files', severity: 'low' });
    }
  }
}

// --- packages far behind, or given up -----------------------------------------------------------------------------------

/** The packages our own files name, against the newest there is: what those bring in moves when they do. */
async function behind(tree, files, findings, whose) {
  const wanted = [];
  for (const file of files.filter((f) => LOCKS.test(f))) {
    const text = readFileSync(join(tree, file), 'utf8');
    const add = (system, name, version) => version && wanted.push({ system, name, version, file });
    if (file.endsWith('pubspec.lock')) {
      for (const [, name, body] of text.matchAll(/^ {2}(\w+):\n((?: {4}.*\n?)+)/gm)) if (/source: hosted/.test(body) && /dependency: "?direct/.test(body)) add('pub', name, /version: "([^"]+)"/.exec(body)?.[1]);
    } else if (file.endsWith('go.mod')) {
      for (const [, name, version, aside] of text.matchAll(/^(?:require )?\s*(\S+\.\S+) (v\S+)(.*)$/gm)) if (!aside.includes('indirect') && !aside.includes('=>')) add('go', name, version);
    } else if (file.endsWith('Cargo.lock')) {
      const manifest = join(tree, dirname(file), 'Cargo.toml');
      if (!existsSync(manifest)) continue;
      const names = [...readFileSync(manifest, 'utf8').matchAll(/^\[(?:[^\]]*\.)?(?:dev-|build-)?dependencies\]\n((?:(?!\[).*\n?)*)/gm)].flatMap(([, body]) => [...body.matchAll(/^([\w-]+)\s*=/gm)].map((m) => m[1]));
      for (const name of new Set(names)) add('cargo', name, [...text.matchAll(new RegExp(`name = "${name}"\\nversion = "([^"]+)"\\nsource = "registry`, 'g'))].at(-1)?.[1]);
    } else {
      const lock = JSON.parse(text);
      const root = lock.packages?.[''] ?? {};
      for (const name of Object.keys({ ...root.dependencies, ...root.devDependencies })) if (!lock.packages[`node_modules/${name}`]?.link) add('npm', name, lock.packages[`node_modules/${name}`]?.version);
    }
  }
  const asked = new Map();
  await each(wanted, async ({ system, name, version, file }) => {
    const key = `${system} ${name}`;
    if (!asked.has(key)) asked.set(key, system === 'pub' ? askJson(`https://pub.dev/api/packages/${name}`) : askJson(`https://api.deps.dev/v3/systems/${system}/packages/${encodeURIComponent(name)}`));
    const about = await asked.get(key);
    if (!about) return;
    const releases = about.versions.map((v) => (system === 'pub' ? { version: v.version, at: v.published, gone: v.retracted } : { version: v.versionKey.version, at: v.publishedAt, gone: v.isDeprecated, newest: v.isDefault }));
    const mine = releases.find((r) => r.version === version);
    const newest = system === 'pub' ? releases.find((r) => r.version === about.latest.version) : releases.find((r) => r.newest) ?? releases.at(-1);
    const tell = (why) => findings.push({ repo: whose(file), check: 'old', what: `${name} ${version}`, where: file, why, key: [file, name, 'old'], severity: 'low' });
    if (about.isDiscontinued || mine?.gone) tell(`given up or withdrawn by its makers${about.replacedBy ? `, for ${about.replacedBy}` : ''}`);
    if (!mine?.at || !newest?.at) return;
    const late = Math.round((new Date(newest.at) - new Date(mine.at)) / DAY);
    const quiet = Math.round((Date.now() - new Date(newest.at)) / DAY);
    if (late > 365) tell(`${late} days behind: ${newest.version} came out ${newest.at.slice(0, 10)}`);
    if (quiet > 900) tell(`no release since ${newest.at.slice(0, 10)}`);
  });
}

// --- workflows --------------------------------------------------------------------------------------------------------

async function workflows(tree, files, beside, findings, whose) {
  const zizmor = await tool('zizmor');
  const list = files.filter((f) => /(?:^|\/)\.github\/workflows\/[^/]+\.ya?ml$/.test(f) || /^tool\/ci\/[^/]+\.ya?ml$/.test(f)).map((f) => ({ path: join(tree, f), name: f, repo: whose(f) }));
  if (beside) for (const f of readdirSync(beside).filter((f) => /^messaging-.*\.ya?ml$/.test(f))) list.push({ path: join(beside, f), name: `glyph's .github/workflows/${f}`, repo: 'Uplink' });
  if (!list.length) return;
  // 11 to 14: what the worst of what it found came to.
  const found = JSON.parse(run(zizmor, ['--offline', '--no-progress', '--no-config', '--format', 'json', ...list.map((w) => w.path)], { fine: [0, 11, 12, 13, 14] }));
  for (const hit of found) {
    const at = hit.locations.find((l) => l.symbolic.kind === 'Primary') ?? hit.locations[0];
    const path = at.symbolic.key.Local?.verbatim_path;
    const file = list.find((w) => w.path === path);
    if (!file) throw new Error('a workflow was named that was not asked about');
    const { severity, confidence } = hit.determinations;
    const text = (at.concrete?.feature ?? '').split('\n')[0].trim().slice(0, 120);
    findings.push({ repo: file.repo, check: 'workflow', what: hit.ident, where: `${file.name}:${(at.concrete?.location.start_point.row ?? 0) + 1}`, why: `${hit.desc}: ${text}`, key: [file.name, hit.ident, text], severity: severity.toLowerCase(), unit: file.name, aside: severity === 'High' ? undefined : `${severity.toLowerCase()}, ${confidence.toLowerCase()} confidence` });
  }
}

// --- all of it --------------------------------------------------------------------------------------------------------

const readJson = (path) => JSON.parse(readFileSync(path, 'utf8'));
const fromTree = (tree, path) => (path.startsWith(sep) ? relative(tree, path) : path.replace(/^\.\//, '')).split(sep).join('/');

/** What was found, and the steps that could not finish. */
async function scan(tree, { beside, how, clones }) {
  const files = walk(tree);
  const parts = partsOf(tree);
  const whose = (path) => parts.find((p) => path.startsWith(`${p.path}/`))?.repo ?? 'Uplink';
  const findings = [];
  const broken = [];
  const step = async (name, work) => {
    try {
      return await work();
    } catch (error) {
      log(`x ${name}: ${error.stack}`);
      broken.push(name);
      return undefined;
    }
  };
  await step('secrets', () => secrets(tree, files, findings, whose));
  await step('history', () => history(parts, how, findings, clones));
  const results = await step('packages', () => packages(tree, files, findings, whose));
  if (results) await step('licences', () => licences(tree, results, findings, whose));
  await step('android', () => android(tree, files, findings, whose));
  await step('native', () => native(tree, findings));
  await step('workflows', () => workflows(tree, files, beside?.(), findings, whose));
  await step('old packages', () => behind(tree, files, findings, whose));

  const accepted = new Map(readJson(join(HERE, 'security/accepted.json')).accepted.map((a) => [a.id, a.until]));
  for (const finding of findings) {
    finding.id = sha256([finding.repo, finding.check, ...finding.key].join('|')).slice(0, 16);
    const until = accepted.get(finding.id);
    if (until && new Date(until) > Date.now()) finding.aside ??= `looked into, accepted until ${until}`;
    finding.counts = finding.check !== 'old' && !finding.aside;
  }
  return { parts, findings, broken };
}

/** The public half: for each repository whether it passed, and how many things there are to fix. Not what, nor what kind. */
function publicly(parts, { findings, broken }, commits) {
  const repos = ['Uplink', ...parts.map((p) => p.repo).sort()];
  return repos.map((repo) => {
    const count = new Set(findings.filter((f) => f.repo === repo && f.counts).map((f) => `${f.check} ${f.unit}`)).size;
    const state = count ? 'failed' : broken.some((b) => b !== 'old packages') ? 'unknown' : 'passed';
    return { repo, state, says: count ? `${count} to fix` : state === 'passed' ? 'passed' : 'not finished', commit: commits[repo] ?? '' };
  });
}

/** The private half, the worst first. */
function report({ findings, broken }, lines) {
  const order = ['critical', 'high', 'medium', 'low', 'informational'];
  const by = (a, b) => order.indexOf(a.severity) - order.indexOf(b.severity) || a.repo.localeCompare(b.repo) || a.where.localeCompare(b.where) || a.what.localeCompare(b.what);
  const row = (f) => `- **${f.severity}** ${f.repo}: ${f.what} (${f.where})\n  ${f.why}${f.aside ? `\n  _${f.aside}_` : ''}\n  id ${f.id}`;
  const part = (title, list) => `## ${title} (${list.length})\n\n${list.sort(by).map(row).join('\n') || 'None.'}\n`;
  return [
    `# Uplink: security and dependencies, ${new Date().toISOString().slice(0, 16)}Z\n`,
    'PRIVATE. What is not fixed yet stays out of every public place: glyph, a pull request, a commit message, the site.\n',
    broken.length ? `NOT FINISHED: ${broken.join(', ')} (log.txt, beside this).\n` : '',
    `| Repository | | Commit |\n|---|---|---|\n${lines.map((l) => `| ${l.repo} | ${l.says} | ${l.commit.slice(0, 12)} |`).join('\n')}\n`,
    part('To fix', findings.filter((f) => f.counts)),
    part('Old packages, or no licence that could be read', findings.filter((f) => f.check === 'old' && !f.aside)),
    part('Left out, and why', findings.filter((f) => f.aside)),
  ].filter(Boolean).join('\n');
}

async function main() {
  mkdirSync(join(OUT, 'raw'), { recursive: true, mode: 0o700 });
  chmodSync(OUT, 0o700);
  writeFileSync(LOG, '', { mode: 0o600 });
  if (has('self-test')) return selfTest();

  const given = flag('tree');
  const tree = given ? realpathSync(given) : exportTree();
  const clones = { dir: scratch('history-') };
  try {
    const scanned = await scan(tree, { beside: () => (flag('workflows') ? resolve(flag('workflows')) : glyphWorkflows(clones.dir)), how: flag('history') ?? 'parts', clones });
    const lines = publicly(scanned.parts, scanned, commitsOf(tree, scanned.parts, clones));
    writeFileSync(join(OUT, 'report.md'), report(scanned, lines), { mode: 0o600 });
    writeFileSync(join(OUT, 'report.json'), JSON.stringify(scanned.findings, null, 1), { mode: 0o600 });
    if (flag('counts')) writeFileSync(flag('counts'), JSON.stringify(lines));
    for (const line of lines) say(`${line.state === 'passed' ? 'ok' : line.state === 'failed' ? 'x ' : '? '} ${line.repo.padEnd(24)} ${line.says}`);
    // Where to read the rest, on a computer of one's own; on a runner the file goes with the machine.
    if (!process.env.CI) say(`\n${relative(process.cwd(), join(OUT, 'report.md'))}`);
  } finally {
    if (!given) rmSync(tree, { recursive: true, force: true });
    rmSync(clones.dir, { recursive: true, force: true });
  }
}

/**
 * One of each thing planted, and each found: a scanner that has stopped finding anything would otherwise pass everyone.
 * The secret is made here, so no file of ours holds anything that looks like one.
 */
async function selfTest() {
  const tree = scratch('test-');
  const put = (path, text) => {
    mkdirSync(join(tree, dirname(path)), { recursive: true });
    writeFileSync(join(tree, path), text);
  };
  try {
    put('LICENSE', 'MIT License\n');
    put('.gitmodules', '[submodule "part"]\n\tpath = part\n\turl = https://github.com/UplinkMessenger/uplink-part.git\n');
    put('lib/a.dart', `const pass = '${'gh'}${'p_'}${randomBytes(48).toString('base64').replace(/[^A-Za-z0-9]/g, '').slice(0, 36).padEnd(36, 'x')}';\n`);
    put('lib/b.dart', `const signerKey = '${randomBytes(32).toString('hex')}';\n`);
    put('ios/AuthKey.p8', '');
    put('part/package-lock.json', JSON.stringify({ name: 'part', version: '1.0.0', lockfileVersion: 3, packages: { '': { dependencies: { lodash: '4.17.15' } }, 'node_modules/lodash': { version: '4.17.15' } } }));
    put('part/LICENSE', 'MIT License\n');
    put('helper/go.mod', 'module helper\n\ngo 1.26\n\nrequire go.mau.fi/libsignal v0.2.3\n');
    put('agpl/LICENSE', 'GNU AFFERO GENERAL PUBLIC LICENSE\n');
    put('agpl/go.mod', 'module agpl\n\ngo 1.26\n\nrequire go.mau.fi/libsignal v0.2.3\n');
    put('.github/workflows/a.yml', 'on: pull_request_target\njobs:\n  a:\n    runs-on: ubuntu-latest\n    steps:\n      - uses: actions/checkout@v4\n      - run: echo ${{ github.event.pull_request.title }}\n');
    put('android/app/build.gradle.kts', 'dependencies {\n    implementation("org.json:json:20230227")\n}\n');
    const carriers = new Set(readJson(join(HERE, 'security/native.json')).libraries.flatMap((l) => l.in));
    put('pubspec.lock', `packages:\n${[...carriers].map((c) => `  ${c.split(' ')[0]}:\n    dependency: "direct main"\n    source: hosted\n    version: "${c.split(' ')[1]}"\n`).join('')}sdks:\n  dart: ">=3.0.0"\n`);

    const { findings, broken } = await scan(tree, { how: 'none', clones: {} });
    const found = (check, where, repo = 'Uplink') => findings.some((f) => f.check === check && f.repo === repo && f.where.startsWith(where) && f.counts !== false);
    const wanted = {
      'every step finished': broken.length === 0,
      'a token in the code': found('secret', 'lib/a.dart'),
      'a private key in hex': found('secret', 'lib/b.dart'),
      'a key file by its name': found('secret', 'ios/AuthKey.p8'),
      'a vulnerable package, in the part it is in': found('package', 'part/package-lock.json', 'uplink-part'),
      'a vulnerable Android library': found('package', 'android/app/build.gradle.kts'),
      'a copyleft package under MIT': found('licence', 'helper/go.mod'),
      'none where the folder is AGPL': !found('licence', 'agpl/go.mod'),
      'text from outside run as a script': findings.some((f) => f.what === 'template-injection' && f.counts),
      'an action held to no commit': findings.some((f) => f.what === 'unpinned-uses' && f.counts),
      'a licence with a way out of copyleft': permits('MIT OR GPL-3.0-only') && permits('(Apache-2.0 OR LGPL-2.1) AND MIT') && !permits('MIT AND GPL-3.0-only'),
      'a score, by its vector': scoreOf('CVSS:3.1/AV:N/AC:L/PR:N/UI:N/S:U/C:H/I:H/A:H') === 9.8 && scoreOf('CVSS:3.1/AV:N/AC:L/PR:N/UI:R/S:C/C:L/I:L/A:N') === 6.1,
      'only how many, in public': (() => {
        const lines = publicly(partsOf(tree), { findings, broken }, {});
        return lines.length === 2 && lines.every((l) => l.state === 'failed' && /^\d+ to fix$/.test(l.says));
      })(),
    };
    for (const [what, so] of Object.entries(wanted)) say(`${so ? 'ok' : 'x '} ${what}`);
    if (Object.values(wanted).includes(false)) process.exitCode = 1;
  } finally {
    rmSync(tree, { recursive: true, force: true });
  }
}

try {
  await main();
} catch (error) {
  // Why goes to the private log: an error can name a file, and this may be a public log.
  log(error.stack);
  console.error('x The checks could not be run.');
  if (!process.env.CI) console.error(`  ${relative(process.cwd(), LOG)}`);
  process.exitCode = 2;
}
