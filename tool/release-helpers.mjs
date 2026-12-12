#!/usr/bin/env node
/**
 * Publishes the helpers of the other networks apart from the app, so a computer fetches one when its network is first
 * switched on rather than every copy of the app carrying all of them (Matt, 2026-12-11: "I wonder if we can make it so
 * plugins get loaded from external sources so they don't bloat the app?"; "go ahead and break out plugins and
 * integrations as well and make them download into the app"). The nine helpers were 164 MB of a 523 MB Mac app, and
 * TDLib (Telegram) 28 MB more.
 *
 *   node tool/release-helpers.mjs                       builds and signs this Mac's, into build/release-helpers
 *   node tool/release-helpers.mjs --notarize            ...and has Apple notarise the Mac's
 *   node tool/release-helpers.mjs --notarize --publish  ...puts them on the box, checks each is served, and only then
 *                                                       pins them in lib/inbox/helper_pins.g.dart
 *   node tool/release-helpers.mjs --publish --built     publishes the files the last run left, as they are: build and
 *                                                       notarise, run them (flutter test test/helper_release_test.dart),
 *                                                       and only then send the very files that were run
 *   --only signal,whatsapp        these helpers alone (gm, signal, whatsapp, matrix, messenger, instagram, discord,
 *                                 twitter, slack, tdjson)
 *   --platform mac-arm64,linux-x64  these kinds of computer alone (mac-arm64, mac-x64, linux-x64)
 *   --take windows-x64=<folder>   pins files built and signed elsewhere, as they are: Windows' come from its
 *                                 workflow (.github/workflows/windows.yml keeps the signed helpers as an artifact),
 *                                 since only that can sign them and Windows refuses a program nobody signed. Each is
 *                                 taken only where the build says, in built-from.json beside them, that it made that
 *                                 very file from the source checked out here (tool/lib/helper_pins.mjs, notBuiltFrom)
 *   --again                       a helper whose source has not changed since its pin is built and published again
 *
 * WHAT A COPY OF THE APP BELIEVES is the SHA-256 and size written into it (lib/inbox/helper_pins.g.dart), never the
 * server: lib/inbox/helper_store.dart. So a pin goes into the app's source only after its file is on the box and
 * answers at the address the app will ask (deepspaceshipping.co/helpers/<name>/<sha256>/<file>: the backend's name,
 * lib/site.dart's backendUrl, on the same box as the site), and a file once published is
 * never taken down or replaced: copies of the app already out ask for it by that SHA-256.
 *
 * ONCE A HELPER IS PINNED for a kind of computer, the release scripts leave it out of the app for that kind
 * (tool/release-mac.mjs; the Windows workflow). The phone keeps its own inside the APK: Android runs no program from
 * an app's own folder, and Google Play and the App Store allow no code fetched from elsewhere (lib/store_build.dart).
 *
 * EACH HELPER'S LICENCE and where its source is go beside the file (LICENSE.txt, SOURCE.txt), as they went beside it
 * in the app: the AGPL asks that of every copy given out.
 *
 * A helper is built once for each version of its source (what its folder in sidecar/ holds, as git names it; TDLib's
 * is sidecar/telegram, which pins the commit of Telegram's source). The release scripts hold a pin to that version too:
 * once the bridges move on, a pinned helper is carried in the app again until it is published anew
 * (tool/release-mac.mjs; the Windows workflow): a signature's timestamp makes every build a different file, and a different file is a new download for
 * everyone who has the helper.
 */
import { spawnSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { copyFileSync, existsSync, mkdirSync, readFileSync, rmSync, statSync, writeFileSync } from 'node:fs';
import { homedir } from 'node:os';
import { basename, dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { BUILT_FROM, PINS_FILE, notBuiltFrom, readPins, sourceOf, sourceVersion, writePins } from './lib/helper_pins.mjs';

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '..');
// Where a copy of the app asks (lib/inbox/helper_store.dart: lib/site.dart's backendUrl), read from the app's own source
// so the two cannot differ.
const HOST_URL = `https://${/const backendHost = '([a-z0-9.-]+)';/.exec(readFileSync(join(ROOT, 'lib/site.dart'), 'utf8'))?.[1]}`;
const RELEASE = '/opt/ghost-sms-release';
const TEAM = 'F6ZAL7ANAD';
const IDENTITY = process.env.GHOST_MAC_IDENTITY ?? `Developer ID Application: Matt Wisniewski (${TEAM})`;
const OUT = join(ROOT, 'build/release-helpers');

const args = process.argv.slice(2);
const flag = (name) => {
  const at = args.indexOf(`--${name}`);
  return at < 0 ? undefined : args[at + 1];
};
const has = (name) => args.includes(`--${name}`);
const say = (line) => console.log(line);
const fail = (why) => {
  console.error(`x ${why}`);
  process.exit(1);
};
if (HOST_URL.endsWith('undefined')) fail('lib/site.dart names no backendHost.');
const run = (cmd, cmdArgs, options = {}) => {
  const result = spawnSync(cmd, cmdArgs, { stdio: 'inherit', ...options });
  if (result.error) fail(`${cmd} could not run: ${result.error.message}`);
  if (result.status !== 0) fail(`${cmd} ${cmdArgs.join(' ')} failed (${result.status}).`);
  return result;
};
const read = (cmd, cmdArgs, options = {}) => {
  const result = spawnSync(cmd, cmdArgs, { encoding: 'utf8', maxBuffer: 64 * 1024 * 1024, ...options });
  return result.status === 0 ? `${result.stdout}${result.stderr}` : '';
};

// --- the helpers ----------------------------------------------------------------------------------------------------

/** An account helper (sidecar/<name>; tool/build-accountsidecar.sh): Go alone, so built here for Linux as well. */
const account = (name) => ({
  source: `sidecar/${name}`,
  builds: {
    'mac-arm64': { file: `${name}-sidecar`, make: ['sh', ['tool/build-accountsidecar.sh', name, 'mac']], built: `build/${name}-sidecar/mac/${name}-sidecar` },
    'linux-x64': { file: `${name}-sidecar`, make: ['sh', ['tool/build-accountsidecar.sh', name, 'linux']], built: `build/${name}-sidecar/linux/${name}-sidecar` },
  },
});

/**
 * Each helper by the name the app asks for it (HelperStore.locate): where its source is, and for each kind of
 * computer it is built for here, the file's name as the app keeps it, how it is made and where the build leaves it.
 * `thin` takes one half of a file built for both kinds of Mac.
 */
const HELPERS = {
  gm: {
    source: 'sidecar/gmessages',
    builds: {
      'mac-arm64': { file: 'gmsidecar', make: ['sh', ['tool/build-gmsidecar.sh', 'mac']], built: 'build/gmsidecar/mac/gmsidecar', thin: 'arm64' },
      'mac-x64': { file: 'gmsidecar', make: ['sh', ['tool/build-gmsidecar.sh', 'mac']], built: 'build/gmsidecar/mac/gmsidecar', thin: 'x86_64' },
      'linux-x64': { file: 'gmsidecar', make: ['sh', ['tool/build-gmsidecar.sh', 'linux']], built: 'build/gmsidecar/linux/gmsidecar' },
    },
  },
  signal: { source: 'sidecar/signal', builds: { 'mac-arm64': { file: 'signal-sidecar', make: ['sh', ['tool/build-signalsidecar.sh', 'mac']], built: 'build/signal-sidecar/mac/signal-sidecar' } } },
  whatsapp: { source: 'sidecar/whatsapp', builds: { 'mac-arm64': { file: 'whatsapp-sidecar', make: ['sh', ['tool/build-whatsappsidecar.sh', 'mac']], built: 'build/whatsapp-sidecar/mac/whatsapp-sidecar' } } },
  matrix: { source: 'sidecar/matrix', builds: { 'mac-arm64': { file: 'matrix-sidecar', make: ['sh', ['tool/build-matrixsidecar.sh', 'mac']], built: 'build/matrix-sidecar/mac/matrix-sidecar' } } },
  messenger: account('messenger'),
  instagram: account('instagram'),
  discord: account('discord'),
  twitter: account('twitter'),
  slack: account('slack'),
  // TDLib, Telegram's own library (Boost Software License, with OpenSSL linked in), opened by the app itself rather
  // than run beside it (lib/inbox/td_json_io.dart): signed by the app's own team, or a Mac's hardened runtime refuses
  // to load it. How it is built is with the bridges (sidecar/telegram), as Signal's helper is.
  tdjson: { source: 'sidecar/telegram', builds: { 'mac-arm64': { file: 'libtdjson.dylib', make: ['sh', ['tool/build-tdlib.sh', 'mac']], built: 'build/tdlib/mac/libtdjson.dylib' } } },
};
const PLATFORMS = ['mac-arm64', 'mac-x64', 'linux-x64', 'windows-x64'];

const only = flag('only')?.split(',').map((s) => s.trim()).filter(Boolean) ?? Object.keys(HELPERS);
for (const name of only) if (!HELPERS[name]) fail(`No helper called ${name}: ${Object.keys(HELPERS).join(', ')}.`);
const platforms = flag('platform')?.split(',').map((s) => s.trim()).filter(Boolean) ?? ['mac-arm64', 'mac-x64', 'linux-x64'];
for (const p of platforms) if (!PLATFORMS.includes(p)) fail(`No kind of computer called ${p}: ${PLATFORMS.join(', ')}.`);
// --take <platform>=<folder>, as many times as given.
const taken = args.flatMap((a, i) => (a === '--take' ? [args[i + 1] ?? ''] : [])).map((spec) => {
  const [platform, ...rest] = spec.split('=');
  const folder = resolve(rest.join('='));
  if (!PLATFORMS.includes(platform) || !existsSync(folder)) fail(`--take ${spec}: give <${PLATFORMS.join('|')}>=<a folder that is there>.`);
  return { platform, folder };
});

/** The version of a helper's source: what its folder holds, as git names it (tool/lib/helper_pins.mjs, sourceVersion). */
function versionOf(name) {
  const helper = HELPERS[name];
  const dir = join(ROOT, helper.source);
  if (!existsSync(join(dir, 'SOURCE_URL'))) fail(`${helper.source} is not here, or names no source: the sidecar submodule is not checked out.`);
  // Changes not yet committed there would be built under the last commit's name.
  if (read('git', ['-C', dir, 'status', '--porcelain', '--', '.']).trim()) fail(`${helper.source} has changes that are not committed: a helper is published from a commit.`);
  if (helper.source !== sourceOf(name)) fail(`${name}'s source is ${helper.source} here and ${sourceOf(name)} in tool/lib/helper_pins.mjs: the two must agree.`);
  const version = sourceVersion(ROOT, name);
  if (!version) fail(`${helper.source} has no commit to name its version by.`);
  return version;
}

/** The bridges' commit a helper is built from, as its papers name it. */
function commitOf(name) {
  const commit = read('git', ['-C', join(ROOT, HELPERS[name].source), 'rev-parse', 'HEAD']).trim();
  if (!/^[0-9a-f]{40}$/.test(commit)) fail(`${HELPERS[name].source} has no commit to name.`);
  return commit.slice(0, 12);
}

/** The licence and where the source is, as they go beside the file. */
function papers(name) {
  const helper = HELPERS[name];
  const licence = join(ROOT, helper.source, 'LICENSE');
  const source = join(ROOT, helper.source, 'SOURCE_URL');
  // As in the app: a helper goes out only once its source is public and says where.
  if (!existsSync(licence) || !existsSync(source)) fail(`${helper.source} has no LICENSE or no SOURCE_URL: a helper is given out only with both.`);
  return { licence: readFileSync(licence), source: `${readFileSync(source, 'utf8').trim()}\n(this file was built from commit ${commitOf(name)})\n` };
}

const sha256 = (path) => createHash('sha256').update(readFileSync(path)).digest('hex');

// --- building -------------------------------------------------------------------------------------------------------

const pins = readPins(ROOT);
/** What this run made: `{ key, name, platform, file, version, sha256, bytes, dir }` each. */
const made = [];
const onMac = process.platform === 'darwin';
const macWanted = platforms.some((p) => p.startsWith('mac-'));
if (macWanted && !onMac) fail('A Mac\'s helpers are built and signed on a Mac: --platform linux-x64 for the rest.');
if (macWanted && !read('security', ['find-identity', '-v', '-p', 'codesigning']).includes(`"${IDENTITY}"`)) {
  fail(`No signing identity "${IDENTITY}" in this Mac's keychain: the app loads and runs only what its own team signed.`);
}

// What the last run left (--built): the same files, by the SHA-256 they were given then, and whether Apple notarised
// them. Building again would make other files (a signature's timestamp), which nothing has run.
const BUILT = join(OUT, 'built.json');
const fromBuilt = has('built');
let builtBefore = null;
if (fromBuilt) {
  if (!existsSync(BUILT)) fail('No build to publish in build/release-helpers: run this without --built first.');
  builtBefore = JSON.parse(readFileSync(BUILT, 'utf8'));
  for (const m of builtBefore.made) {
    m.dir = join(OUT, 'helpers', m.name, m.sha256);
    if (!existsSync(join(m.dir, m.file)) || sha256(join(m.dir, m.file)) !== m.sha256) fail(`${m.key} in build/release-helpers is not the file that was built: build again.`);
    if (pins[m.key]?.sha256 === m.sha256) continue;
    made.push(m);
  }
} else {
rmSync(OUT, { recursive: true, force: true });
mkdirSync(OUT, { recursive: true });
const builtOnce = new Set();
for (const name of only) {
  const version = versionOf(name);
  for (const platform of platforms) {
    const build = HELPERS[name].builds[platform];
    if (!build) continue;
    const key = `${platform}/${name}`;
    if (pins[key]?.version === version && !has('again')) {
      say(`  ${key} is pinned at ${version} already: not built again`);
      continue;
    }
    const [cmd, cmdArgs] = build.make;
    const id = `${cmd} ${cmdArgs.join(' ')}`;
    if (!builtOnce.has(id)) {
      say(`> Building ${name} (${id})`);
      run(cmd, cmdArgs, { cwd: ROOT });
      builtOnce.add(id);
    }
    const from = join(ROOT, build.built);
    if (!existsSync(from)) fail(`${id} left nothing at ${build.built}.`);
    const stage = join(OUT, 'stage', platform, name);
    mkdirSync(stage, { recursive: true });
    const file = join(stage, build.file);
    if (build.thin) run('lipo', [from, '-thin', build.thin, '-output', file]);
    else copyFileSync(from, file);
    if (platform.startsWith('mac-')) {
      const want = platform === 'mac-arm64' ? 'arm64' : 'x86_64';
      const is = read('lipo', ['-archs', file]).trim();
      if (is !== want) fail(`${build.built} is built for ${is || 'nothing'}, not ${want}.`);
      // Developer ID, a secure timestamp and the hardened runtime, as every piece of the app is signed.
      run('codesign', ['--force', '--timestamp', '--options', 'runtime', '--sign', IDENTITY, file], { stdio: ['ignore', 'ignore', 'inherit'] });
      const asked = spawnSync('codesign', ['--verify', '--strict', `-R=anchor apple generic and certificate leaf[subject.OU] = "${TEAM}"`, file], { encoding: 'utf8' });
      if (asked.status !== 0) fail(`${key} is not signed by team ${TEAM}:\n${asked.stderr}`);
    }
    made.push({ key, name, platform, file: build.file, version, stage: file });
  }
}

// Files built and signed elsewhere (--take): each taken as it is, under the name the app asks for it.
for (const { platform, folder } of taken) {
  for (const name of only) {
    const exe = platform === 'windows-x64' ? '.exe' : '';
    const fileName = name === 'gm' ? `gmsidecar${exe}` : name === 'tdjson' ? null : `${name}-sidecar${exe}`;
    if (!fileName || !existsSync(join(folder, fileName))) continue;
    const version = versionOf(name);
    const key = `${platform}/${name}`;
    if (pins[key]?.version === version && !has('again')) {
      say(`  ${key} is pinned at ${version} already: not taken again`);
      continue;
    }
    // Its pin names the version of the source here: a file of an earlier build would be given out as today's.
    const why = notBuiltFrom(folder, fileName, version);
    if (why) fail(`${key} is not taken: ${why}. Nothing was sent.`);
    const stage = join(OUT, 'stage', platform, name);
    mkdirSync(stage, { recursive: true });
    copyFileSync(join(folder, fileName), join(stage, fileName));
    say(`  ${key} taken from ${join(folder, fileName)} as it is: built from ${version}, says ${BUILT_FROM} (its signature is not checked here)`);
    made.push({ key, name, platform, file: fileName, version, stage: join(stage, fileName) });
  }
}
}
if (made.length === 0) {
  say('ok nothing to publish: every helper asked for is pinned at its source\'s version.');
  process.exit(0);
}

// --- notarising the Mac's, when asked -------------------------------------------------------------------------------

/** As tool/release-mac.mjs: the App Store Connect API key notarytool signs in with. */
function notaryCredentials() {
  let issuer = process.env.APPLE_API_ISSUER;
  let keyId = process.env.APPLE_API_KEY;
  let keyPath = process.env.APPLE_API_KEY_PATH;
  const shared = join(homedir(), '.config/mattssoftware/signing/asc-api.env');
  if (!(issuer && keyId && keyPath) && existsSync(shared)) {
    const kept = Object.fromEntries(
      readFileSync(shared, 'utf8')
        .split('\n')
        .map((line) => /^\s*(?:export\s+)?([A-Z_]+)\s*=\s*"?([^"\n]*?)"?\s*$/.exec(line))
        .filter(Boolean)
        .map((match) => [match[1], match[2]]),
    );
    issuer ||= kept.ASC_ISSUER_ID;
    keyId ||= kept.ASC_KEY_ID;
    keyPath ||= kept.ASC_KEY_PATH?.replace(/^\$\{?HOME\}?(?=\/)|^~(?=\/)/, homedir());
  }
  return issuer && keyId && keyPath && existsSync(keyPath) ? { issuer, keyId, keyPath } : null;
}

const macMade = made.filter((m) => m.platform.startsWith('mac-'));
let notarised = builtBefore?.notarised === true;
if (!fromBuilt && has('notarize') && macMade.length) {
  const notary = notaryCredentials();
  if (!notary) fail('No notarisation key: set APPLE_API_ISSUER, APPLE_API_KEY and APPLE_API_KEY_PATH, or keep the shared one in ~/.config/mattssoftware/signing/asc-api.env.');
  // One zip of them all. A bare program cannot carry a stapled ticket: Apple keeps it, and a Mac asks Apple.
  say(`> Notarising ${macMade.length} Mac helper${macMade.length === 1 ? '' : 's'} (Apple reads them; a few minutes)`);
  const sent = join(OUT, 'for-apple.zip');
  run('ditto', ['-c', '-k', '--norsrc', '--noextattr', join(OUT, 'stage'), sent]);
  run('xcrun', ['notarytool', 'submit', sent, '--key', notary.keyPath, '--key-id', notary.keyId, '--issuer', notary.issuer, '--wait']);
  rmSync(sent);
  notarised = true;
  say('ok notarised');
}

// --- as they are published: <name>/<sha256>/<file>, its licence and its source's address beside it ------------------

for (const m of fromBuilt ? [] : made) {
  m.sha256 = sha256(m.stage);
  m.bytes = statSync(m.stage).size;
  m.dir = join(OUT, 'helpers', m.name, m.sha256);
  mkdirSync(m.dir, { recursive: true });
  copyFileSync(m.stage, join(m.dir, m.file));
  const { licence, source } = papers(m.name);
  writeFileSync(join(m.dir, 'LICENSE.txt'), licence);
  writeFileSync(join(m.dir, 'SOURCE.txt'), source);
  say(`ok ${m.key}: ${m.file}, ${(m.bytes / 1048576).toFixed(1)} MB, ${m.version}, ${m.sha256.slice(0, 12)}…`);
}
rmSync(join(OUT, 'stage'), { recursive: true, force: true });
if (!fromBuilt) writeFileSync(BUILT, `${JSON.stringify({ notarised, made: made.map(({ key, name, platform, file, version, sha256: sum, bytes }) => ({ key, name, platform, file, version, sha256: sum, bytes })) }, null, 2)}\n`);
const next = { ...pins, ...Object.fromEntries(made.map((m) => [m.key, { file: m.file, version: m.version, sha256: m.sha256, bytes: m.bytes }])) };
writeFileSync(join(OUT, 'pins.json'), `${JSON.stringify(next, null, 2)}\n`);

if (!has('publish')) {
  say(`ok ${made.length} helper file${made.length === 1 ? '' : 's'} in build/release-helpers/helpers${notarised ? ', notarised' : ''}. Nothing was sent, and ${PINS_FILE} is as it was: flutter test test/helper_release_test.dart runs them, then --publish --built sends these very files.`);
  process.exit(0);
}

// --- publishing, to the box -----------------------------------------------------------------------------------------

if (macMade.length && !notarised) fail('The Mac\'s helpers are not notarised: --notarize with --publish. Nothing was sent.');
const { BOX_ENV_KEYS, boxSshOptions, loadEnv, openBox } = await import('./lib/box.mjs');
const box = openBox(loadEnv(BOX_ENV_KEYS), boxSshOptions({ connectTimeout: 20 }));
say('> Logging in to the box');
box.logIn();
const STAGE = '/tmp/uplink-helpers-stage';
box.ssh(`rm -rf ${STAGE} && mkdir -p ${STAGE}`);
say(`> Uploading ${made.length} (${(made.reduce((n, m) => n + m.bytes, 0) / 1e6).toFixed(1)} MB)`);
box.rsync(['-r', '--progress'], `${join(OUT, 'helpers')}/`, `${STAGE}/`);
say('> Publishing');
// Each file whole, by rename, into a folder named by its own SHA-256: nothing that is there is changed or removed.
box.ssh(`set -e
SUDO=; [ "$(id -u)" -eq 0 ] || SUDO=sudo
${made
  .map(
    (m) => `[ "$(sha256sum ${STAGE}/${m.name}/${m.sha256}/${m.file} | cut -d' ' -f1)" = "${m.sha256}" ] || { echo "x ${m.key} arrived changed"; exit 1; }
$SUDO mkdir -p ${RELEASE}/helpers/${m.name}/${m.sha256}
for f in LICENSE.txt SOURCE.txt ${m.file}; do
  $SUDO install -m 644 -o root -g root ${STAGE}/${m.name}/${m.sha256}/$f ${RELEASE}/helpers/${m.name}/${m.sha256}/.$f.new
  $SUDO mv -f ${RELEASE}/helpers/${m.name}/${m.sha256}/.$f.new ${RELEASE}/helpers/${m.name}/${m.sha256}/$f
done`,
  )
  .join('\n')}
$SUDO chmod 755 ${RELEASE} ${RELEASE}/helpers
rm -rf ${STAGE}
echo "ok placed in ${RELEASE}/helpers"`);
box.close?.();

// Is each served, whole, at the address a copy of the app will ask? Only then is it pinned: a pin with no file behind
// it is a network that cannot be switched on. The backend's block serves /helpers/* (tool/deploy-release-paths.mjs
// added it to the box's own; tool/deploy-site.mjs --caddy writes it with the whole block).
for (const m of made) {
  const url = `${HOST_URL}/helpers/${m.name}/${m.sha256}/${m.file}`;
  let got = null;
  let why = 'not asked';
  for (let i = 0; i < 4 && !got; i++) {
    try {
      const res = await fetch(url, { cache: 'no-store' });
      if (res.ok) got = Buffer.from(await res.arrayBuffer());
      else why = `answered ${res.status}`;
    } catch (e) {
      why = e.message;
    }
    if (!got) await new Promise((r) => setTimeout(r, 3000));
  }
  if (!got) fail(`${url} ${why}. The files are on the box, but ${PINS_FILE} is as it was: if the site does not serve /helpers/ yet, node tool/deploy-release-paths.mjs, then this again with --built.`);
  if (createHash('sha256').update(got).digest('hex') !== m.sha256) fail(`${url} is served changed. ${PINS_FILE} is as it was.`);
}
writePins(ROOT, next);
say(`ok ${made.length} helper file${made.length === 1 ? '' : 's'} published and served; pinned in ${PINS_FILE} (${basename(PINS_FILE)} goes in the next commit, and the next release of the app leaves them out).`);
