#!/usr/bin/env node
/**
 * Uplink Relay as people download it from the site (Matt, 2026-12-06: "offer the download for the relay on the main
 * header on the website", then "deploy the latest version of the relay to the site ... make it available to run from in
 * the app via the Relay section in the settings"): the circle relay of docs/CIRCLE_RELAYS.md, which keeps running with
 * Uplink closed.
 *
 *   node tool/release-relay-apps.mjs [--no-notarize] [--publish]
 *
 * Writes build/relay-apps/:
 *   uplink-relay-mac.dmg                    Uplink Relay, the window in the menu bar (apps/relay), signed with the
 *                                           Developer ID, notarised and stapled, as the Mac app is (tool/release-mac.mjs)
 *   uplink-relay-server-macos-arm64.zip     the same relay with no window (apps/relay/headless), for a Mac server
 *   uplink-relay-server-linux-x64.tar.gz    and for Linux, cross-compiled here
 *   uplink-relay-server-linux-arm64.tar.gz
 *   relay-apps.json                         the version, and each file's size and SHA-256
 * Each server one has a README.txt. Windows: Uplink Relay isn't built for it yet (apps/relay/README.md).
 *
 * --publish puts them beside the app's own downloads on the box (/opt/ghost-sms-release, as tool/release-linux.mjs
 * does), served at satellite.im/<name> once the site's Caddy block names them (node tool/deploy-site.mjs --caddy).
 *
 * Linux: `dart build cli`, which the headless relay needs on the Mac (objective_c's build hook makes the dylib
 * path_provider_foundation loads there), can't cross-compile, and `dart compile exe` refuses a package with a hook. On
 * Linux that code is never loaded, so the Linux programs are compiled against objective_c's Dart without its hook.
 */
import { spawnSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { chmodSync, cpSync, existsSync, mkdirSync, readdirSync, readFileSync, rmSync, statSync, writeFileSync } from 'node:fs';
import { homedir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const APP_DIR = join(ROOT, 'apps/relay');
const HEADLESS = join(APP_DIR, 'headless');
const OUT = join(ROOT, 'build/relay-apps');
const TEAM = 'F6ZAL7ANAD';
const IDENTITY = process.env.GHOST_MAC_IDENTITY ?? `Developer ID Application: Matt Wisniewski (${TEAM})`;
const RELEASE = '/opt/ghost-sms-release';
const FEED = 'relay-apps.json';
const DMG = 'uplink-relay-mac.dmg';
const args = process.argv.slice(2);
const notarize = !args.includes('--no-notarize');
const publish = args.includes('--publish');

const say = (s) => console.log(s);
const fail = (s) => {
  console.error(`release-relay-apps: ${s}`);
  process.exit(1);
};
const run = (cmd, a, opts = {}) => {
  const r = spawnSync(cmd, a, { stdio: 'inherit', maxBuffer: 256 * 1048576, ...opts });
  if (r.status !== 0) fail(`${cmd} ${a.slice(0, 4).join(' ')} … failed`);
  return r;
};
const read = (cmd, a) => {
  const r = spawnSync(cmd, a, { encoding: 'utf8' });
  return r.status === 0 ? `${r.stdout}${r.stderr}` : '';
};

// Flutter's own Dart (3.13 here): an older one can't build some of the app's packages (apps/relay/README.md).
const flutter = read('which', ['flutter']).trim();
if (!flutter) fail('no flutter on PATH');
const DART = join(dirname(read('readlink', ['-f', flutter]).trim() || flutter), 'cache/dart-sdk/bin/dart');
if (!existsSync(DART)) fail(`no Dart beside Flutter at ${DART}`);

const version = /^version:\s*([0-9][^\s+]*)/m.exec(readFileSync(join(APP_DIR, 'pubspec.yaml'), 'utf8'))?.[1];
if (!version) fail('no version in apps/relay/pubspec.yaml');
if (!existsSync(join(ROOT, 'relay/bin/relay.dart'))) fail('relay/ is empty: run `git submodule update --init relay`');
if (notarize && !read('security', ['find-identity', '-v', '-p', 'codesigning']).includes(`"${IDENTITY}"`)) fail(`no "${IDENTITY}" in the keychain; --no-notarize builds it signed ad hoc`);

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
        .map((m) => [m[1], m[2]]),
    );
    issuer ||= kept.ASC_ISSUER_ID;
    keyId ||= kept.ASC_KEY_ID;
    keyPath ||= kept.ASC_KEY_PATH?.replace(/^\$\{?HOME\}?(?=\/)|^~(?=\/)/, homedir());
  }
  return issuer && keyId && keyPath && existsSync(keyPath) ? { issuer, keyId, keyPath } : null;
}
const notary = notarize ? notaryCredentials() : null;
if (notarize && !notary) fail('no App Store Connect key for notarytool (APPLE_API_* or ~/.config/mattssoftware/signing/asc-api.env); --no-notarize builds it unnotarised');
const notarise = (path) => {
  say(`  notarising ${path.slice(OUT.length + 1)} (a few minutes)`);
  run('xcrun', ['notarytool', 'submit', path, '--key', notary.keyPath, '--key-id', notary.keyId, '--issuer', notary.issuer, '--wait']);
};
// Developer ID, a secure timestamp and the hardened runtime: what notarisation asks of every piece of code.
const sign = (target, more = []) => run('codesign', ['--force', '--timestamp', '--options', 'runtime', '--sign', notarize ? IDENTITY : '-', ...more, target], { stdio: ['ignore', 'ignore', 'inherit'] });
const walk = (dir) => {
  const found = [];
  for (const e of readdirSync(dir, { withFileTypes: true })) {
    const at = join(dir, e.name);
    if (e.isSymbolicLink()) continue;
    if (e.isDirectory()) found.push(...walk(at), at);
    else found.push(at);
  }
  return found;
};

rmSync(OUT, { recursive: true, force: true });
mkdirSync(OUT, { recursive: true });
const made = [];

// --- Uplink Relay for the Mac, the window ------------------------------------------------------------------------------

say('> Uplink Relay for the Mac');
run('flutter', ['build', 'macos', '--release'], { cwd: APP_DIR });
const products = join(APP_DIR, 'build/macos/Build/Products/Release');
const built = readdirSync(products).find((n) => n.endsWith('.app'));
if (!built) fail(`no .app in ${products}`);
const app = join(OUT, 'Uplink Relay.app');
run('ditto', ['--norsrc', '--noextattr', '--noqtn', '--noacl', join(products, built), app]);
const frameworks = join(app, 'Contents/Frameworks');
if (existsSync(frameworks)) {
  for (const at of walk(frameworks)) {
    const isBundle = /\.(framework|bundle|xpc|app)$/.test(at) && statSync(at).isDirectory();
    const isCode = !isBundle && statSync(at).isFile() && (/\.dylib$/.test(at) || /Mach-O/.test(read('file', ['-b', at])));
    if (isBundle || isCode) sign(at);
  }
}
sign(app, ['--entitlements', join(APP_DIR, 'macos/Runner/Release.entitlements')]);
if (spawnSync('codesign', ['--verify', '--deep', '--strict', app]).status !== 0) fail('codesign does not verify Uplink Relay.app');
if (notarize) {
  const sent = join(OUT, 'for-apple.zip');
  run('ditto', ['-c', '-k', '--keepParent', app, sent]);
  notarise(sent);
  rmSync(sent);
  run('xcrun', ['stapler', 'staple', app]);
}
const stage = join(OUT, 'dmg-stage');
mkdirSync(stage);
run('ditto', ['--norsrc', '--noextattr', '--noqtn', '--noacl', app, join(stage, 'Uplink Relay.app')]);
run('ln', ['-s', '/Applications', join(stage, 'Applications')]);
const dmg = join(OUT, DMG);
run('hdiutil', ['create', '-volname', 'Uplink Relay', '-srcfolder', stage, '-fs', 'HFS+', '-format', 'UDZO', '-imagekey', 'zlib-level=9', '-ov', dmg], { stdio: ['ignore', 'ignore', 'inherit'] });
rmSync(stage, { recursive: true });
rmSync(app, { recursive: true });
if (notarize) {
  run('codesign', ['--sign', IDENTITY, '--timestamp', dmg]);
  notarise(dmg);
  run('xcrun', ['stapler', 'staple', dmg]);
  const gate = spawnSync('spctl', ['-a', '-t', 'open', '--context', 'context:primary-signature', '-vv', dmg], { encoding: 'utf8' });
  if (gate.status !== 0 || !/source=Notarized Developer ID/.test(gate.stderr)) fail(`Gatekeeper would not open the disk image:\n${gate.stderr}`);
}
made.push({ os: 'mac', kind: 'window', file: DMG });

// --- the relay with no window, for servers -----------------------------------------------------------------------------

const readme = (exe) => `Uplink Relay ${version}, for a server

The relay a circle's members give space and traffic to (https://satellite.im/docs/), with no window: run it on a computer
that stays on, behind a home router or CGNAT too. Nothing listens; it keeps a link to one of Uplink's relays, and your
circles and your phone reach it through that.

  ${exe} run          runs it here; the first time it prints a pairing code and its QR code
  ${exe} install      runs it as a service from now on (systemd on Linux, a LaunchAgent on a Mac)
  ${exe} pair         a new pairing code
  ${exe} status       whether it runs, its name and its limits
  ${exe} help         everything else

Pair it from Uplink: Settings > Host Relay > A relay on another device, and type the code.
`;

say('> Uplink Relay for servers');
run(DART, ['pub', 'get'], { cwd: HEADLESS, stdio: ['ignore', 'ignore', 'inherit'] });
// The Mac: dart build cli, the dylib beside the program.
{
  const name = 'uplink-relay-server-macos-arm64';
  const tmp = join(OUT, 'cli-mac');
  run(DART, ['build', 'cli', '-t', 'bin/uplink_relay.dart', '-o', tmp], { cwd: HEADLESS, stdio: ['ignore', 'ignore', 'inherit'] });
  const dir = join(OUT, name);
  cpSync(join(tmp, 'bundle'), dir, { recursive: true });
  rmSync(tmp, { recursive: true });
  // Dart's runtime maps the program's own AOT snapshot as code, which the hardened runtime kills at launch (137) unless
  // it is allowed unsigned executable memory: that one entitlement, on the program alone.
  const entitlements = join(OUT, 'server.entitlements');
  writeFileSync(entitlements, '<?xml version="1.0" encoding="UTF-8"?>\n<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">\n<plist version="1.0"><dict><key>com.apple.security.cs.allow-unsigned-executable-memory</key><true/></dict></plist>\n');
  for (const at of existsSync(join(dir, 'lib')) ? walk(join(dir, 'lib')) : []) {
    if (statSync(at).isFile()) sign(at);
  }
  const program = join(dir, 'bin/uplink_relay');
  sign(program, ['--entitlements', entitlements]);
  rmSync(entitlements);
  // Run once here, as a person would first: a program the system kills would otherwise ship.
  const tried = spawnSync(program, ['help'], { encoding: 'utf8' });
  if (tried.status !== 0 || !tried.stdout.includes('Uplink Relay')) fail(`the signed Mac server program doesn't run (exit ${tried.status ?? tried.signal})`);
  writeFileSync(join(dir, 'README.txt'), readme('bin/uplink_relay'));
  const zip = join(OUT, `${name}.zip`);
  run('ditto', ['-c', '-k', '--norsrc', '--noextattr', '--noqtn', '--noacl', '--keepParent', dir, zip]);
  if (notarize) notarise(zip); // a bare program can't be stapled: Gatekeeper asks Apple the first time it runs
  rmSync(dir, { recursive: true });
  made.push({ os: 'macos-arm64', kind: 'server', file: `${name}.zip` });
}
// Linux: compiled here against objective_c without its hook, in a copy of the headless package's pubspec.
{
  const pubDir = join(homedir(), '.pub-cache/hosted/pub.dev');
  const lock = readFileSync(join(HEADLESS, 'pubspec.lock'), 'utf8');
  const objcVersion = /\n {2}objective_c:\n(?:.*\n)*? {4}version: "([^"]+)"/.exec(lock)?.[1];
  if (!objcVersion || !existsSync(join(pubDir, `objective_c-${objcVersion}`))) fail(`objective_c ${objcVersion ?? '?'} isn't in the pub cache`);
  const stub = join(OUT, 'objective_c-nohook');
  mkdirSync(stub);
  cpSync(join(pubDir, `objective_c-${objcVersion}`, 'lib'), join(stub, 'lib'), { recursive: true });
  cpSync(join(pubDir, `objective_c-${objcVersion}`, 'LICENSE'), join(stub, 'LICENSE'));
  writeFileSync(join(stub, 'pubspec.yaml'), `name: objective_c\nversion: ${objcVersion}\nenvironment:\n  sdk: '>=3.10.0 <4.0.0'\ndependencies:\n  collection: ^1.19.1\n  ffi: ^2.1.0\n  logging: ^1.3.0\n  meta: ^1.15.0\n  pub_semver: ^2.1.4\n`);
  const pubspec = readFileSync(join(HEADLESS, 'pubspec.yaml'), 'utf8');
  if (!pubspec.includes('\ndependency_overrides:\n')) fail('apps/relay/headless/pubspec.yaml has no dependency_overrides to add to');
  const lockKept = lock;
  try {
    writeFileSync(join(HEADLESS, 'pubspec.yaml'), pubspec.replace('\ndependency_overrides:\n', `\ndependency_overrides:\n  objective_c:\n    path: ${stub}\n`));
    run(DART, ['pub', 'get'], { cwd: HEADLESS, stdio: ['ignore', 'ignore', 'inherit'] });
    for (const arch of ['x64', 'arm64']) {
      const name = `uplink-relay-server-linux-${arch}`;
      const dir = join(OUT, name);
      mkdirSync(join(dir, 'bin'), { recursive: true });
      const exe = join(dir, 'bin/uplink_relay');
      run(DART, ['compile', 'exe', '--target-os', 'linux', '--target-arch', arch, 'bin/uplink_relay.dart', '-o', exe], { cwd: HEADLESS, stdio: ['ignore', 'ignore', 'inherit'] });
      if (!read('file', ['-b', exe]).includes('ELF 64-bit')) fail(`${name} isn't a Linux program`);
      chmodSync(exe, 0o755);
      writeFileSync(join(dir, 'README.txt'), readme('bin/uplink_relay'));
      run('tar', ['-czf', join(OUT, `${name}.tar.gz`), '--no-xattrs', '--no-mac-metadata', '-C', OUT, name]);
      rmSync(dir, { recursive: true });
      made.push({ os: `linux-${arch}`, kind: 'server', file: `${name}.tar.gz` });
    }
  } finally {
    writeFileSync(join(HEADLESS, 'pubspec.yaml'), pubspec);
    writeFileSync(join(HEADLESS, 'pubspec.lock'), lockKept);
    spawnSync(DART, ['pub', 'get'], { cwd: HEADLESS, stdio: 'ignore' });
    rmSync(stub, { recursive: true, force: true });
  }
}

for (const m of made) {
  const bytes = readFileSync(join(OUT, m.file));
  m.bytes = bytes.length;
  m.sha256 = createHash('sha256').update(bytes).digest('hex');
}
writeFileSync(join(OUT, FEED), `${JSON.stringify({ version, build: new Date().toISOString(), notarised: notarize, files: made }, null, 2)}\n`);
say(`ok Uplink Relay ${version}${notarize ? '' : ' (not notarised)'}:`);
for (const m of made) say(`  ${m.file}  ${(m.bytes / 1048576).toFixed(1)} MB  ${m.sha256}`);

if (!publish) process.exit(0);
if (!notarize) fail('--publish ships only a notarised build');

// --- beside the app's downloads on the box ------------------------------------------------------------------------------

const { BOX_ENV_KEYS, boxSshOptions, openBox, loadEnv } = await import('./lib/box.mjs');
const box = openBox(loadEnv(BOX_ENV_KEYS), boxSshOptions({ connectTimeout: 20 }));
say('> Logging in to the box');
box.logIn();
const STAGE = '/tmp/uplink-relay-apps-stage';
box.ssh(`rm -rf ${STAGE} && mkdir -p ${STAGE}`);
for (const m of made) box.rsync(['--progress'], join(OUT, m.file), `${STAGE}/${m.file}`);
box.rsync([], join(OUT, FEED), `${STAGE}/${FEED}`);
const names = [...made.map((m) => m.file), FEED];
// Each arrived whole, then put in place by rename, the feed last.
box.ssh(`set -e
SUDO=; [ "$(id -u)" -eq 0 ] || SUDO=sudo
${made.map((m) => `[ "$(sha256sum ${STAGE}/${m.file} | cut -d' ' -f1)" = "${m.sha256}" ] || { echo "x ${m.file} arrived changed"; exit 1; }`).join('\n')}
$SUDO mkdir -p ${RELEASE}
for f in ${names.join(' ')}; do
  $SUDO install -m 644 -o root -g root ${STAGE}/$f ${RELEASE}/.$f.new
  $SUDO mv -f ${RELEASE}/.$f.new ${RELEASE}/$f
done
rm -rf ${STAGE}
echo "ok placed in ${RELEASE}"`);
box.close();
const live = spawnSync('curl', ['-s', '--max-time', '15', `https://satellite.im/${FEED}`], { encoding: 'utf8' }).stdout;
say(live.includes(made[0].sha256) ? `ok https://satellite.im/${FEED} is this build` : `! https://satellite.im/${FEED} isn't this build yet: the site's Caddy block must name the relay's files (node tool/deploy-site.mjs --caddy)`);
