#!/usr/bin/env node
/**
 * Uplink Admin (apps/admin) for the Mac: signs the built app with the Developer ID under the hardened runtime, as
 * tool/release-mac.mjs signs Uplink, and (when asked) installs it on this Mac, or notarises it into a disk image and
 * publishes that as the site's download. Matt, 2026-12-11: "install it on my mac when it's done", then "also list a
 * download for the admin dashboard under the download arrow on the website".
 *
 *   node tool/release-admin-mac.mjs                 # sign the build in apps/admin/build into build/release-admin-mac
 *   node tool/release-admin-mac.mjs --build         # ...building it first (flutter build macos --release)
 *   node tool/release-admin-mac.mjs --install       # ...and put it in /Applications, in place of a copy there
 *   node tool/release-admin-mac.mjs --notarize      # ...and make the notarised disk image a browser can open
 *
 * The disk image, build/release-admin-mac/uplink-admin-mac.dmg, is published with the Windows and Linux ones by
 * tool/release-admin.mjs, at satellite.im/docs/uplink-admin/#download.
 *
 * Unlike Uplink, Uplink Admin does not update itself yet: a new version is downloaded again. So there is no zip and no
 * version number an installed copy compares; the disk image is all there is.
 */
import { spawnSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { existsSync, mkdirSync, readdirSync, readFileSync, renameSync, rmSync, statSync, writeFileSync } from 'node:fs';
import { homedir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const ADMIN = join(ROOT, 'apps/admin');
const DMG = 'uplink-admin-mac.dmg';
const APP = 'Uplink Admin.app';
const TEAM = 'F6ZAL7ANAD';
const IDENTITY = process.env.GHOST_MAC_IDENTITY ?? `Developer ID Application: Matt Wisniewski (${TEAM})`;
const OUT = join(ROOT, 'build/release-admin-mac');

const args = process.argv.slice(2);
const has = (name) => args.includes(`--${name}`);
const say = (line) => console.log(line);
const fail = (why) => {
  console.error(`x ${why}`);
  process.exit(1);
};
const run = (cmd, cmdArgs, options = {}) => {
  const result = spawnSync(cmd, cmdArgs, { stdio: 'inherit', ...options });
  if (result.error) fail(`${cmd} could not run: ${result.error.message}`);
  if (result.status !== 0) fail(`${cmd} ${cmdArgs.join(' ')} failed (${result.status}).`);
  return result;
};
const read = (cmd, cmdArgs) => {
  const r = spawnSync(cmd, cmdArgs, { encoding: 'utf8' });
  return r.status === 0 ? `${r.stdout ?? ''}${r.stderr ?? ''}` : '';
};
function walk(dir) {
  const found = [];
  for (const name of readdirSync(dir, { withFileTypes: true })) {
    const at = join(dir, name.name);
    if (name.isSymbolicLink()) continue;
    if (name.isDirectory()) found.push(...walk(at), at);
    else found.push(at);
  }
  return found;
}

if (!read('security', ['find-identity', '-v', '-p', 'codesigning']).includes(`"${IDENTITY}"`)) fail(`No signing identity "${IDENTITY}" in this Mac's keychain.`);
const version = /^version:\s*([0-9][^\s+]*)/m.exec(readFileSync(join(ADMIN, 'pubspec.yaml'), 'utf8'))?.[1];
if (!version) fail('apps/admin/pubspec.yaml names no version.');

if (has('build')) {
  say('> Building Uplink Admin for the Mac');
  run('flutter', ['build', 'macos', '--release'], { cwd: ADMIN });
}
const built = join(ADMIN, 'build/macos/Build/Products/Release', APP);
if (!existsSync(built)) fail(`No ${APP} in apps/admin/build: build it first (--build).`);

say('> Copying and signing the app, inside out');
rmSync(OUT, { recursive: true, force: true });
mkdirSync(OUT, { recursive: true });
const app = join(OUT, APP);
run('ditto', ['--norsrc', '--noextattr', '--noqtn', '--noacl', built, app]);
const sign = (target, more = []) => run('codesign', ['--force', '--timestamp', '--options', 'runtime', '--sign', IDENTITY, ...more, target], { stdio: ['ignore', 'ignore', 'inherit'] });
const frameworks = join(app, 'Contents/Frameworks');
if (existsSync(frameworks)) {
  for (const at of walk(frameworks)) {
    const isBundle = /\.(framework|bundle|xpc|app)$/.test(at) && statSync(at).isDirectory();
    const isCode = !isBundle && statSync(at).isFile() && (/\.dylib$/.test(at) || /Mach-O/.test(read('file', ['-b', at])));
    if (isBundle || isCode) sign(at);
  }
}
sign(app, ['--entitlements', join(ADMIN, 'macos/Runner/Release.entitlements')]);
if (spawnSync('codesign', ['--verify', '--deep', '--strict', app]).status !== 0) fail('codesign does not verify the signed app.');
const signing = read('codesign', ['-dv', '--verbose=2', app]);
if (/TeamIdentifier=(\S+)/.exec(signing)?.[1] !== TEAM) fail(`The app is not signed by team ${TEAM}.`);
if (!/flags=\S*\(.*runtime.*\)/.test(signing)) fail('The app is not signed with the hardened runtime.');
say(`ok ${APP} ${version}, signed by team ${TEAM} (Developer ID, hardened runtime)`);

if (has('install')) {
  const dest = join('/Applications', APP);
  let aside = null;
  if (existsSync(dest)) {
    if (read('pgrep', ['-f', join(dest, 'Contents/MacOS')]).trim()) fail(`${dest} is running. Quit it first.`);
    aside = join('/Applications', `.${APP}-replaced-${Date.now()}`);
    renameSync(dest, aside);
  }
  run('ditto', [app, dest]);
  if (spawnSync('codesign', ['--verify', '--deep', '--strict', dest]).status !== 0) {
    rmSync(dest, { recursive: true, force: true });
    if (aside) renameSync(aside, dest);
    fail(`The copy in /Applications does not verify; ${aside ? 'the one before is back' : 'nothing is installed'}.`);
  }
  if (aside) rmSync(aside, { recursive: true, force: true });
  say(`ok installed: ${dest}`);
}

/** The App Store Connect key notarytool signs in with: from the environment, or the file the other apps share. */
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

if (!has('notarize')) {
  process.exit(0);
}
const notary = notaryCredentials();
if (!notary) fail('No notarisation key: set APPLE_API_ISSUER, APPLE_API_KEY and APPLE_API_KEY_PATH, or keep the shared one in ~/.config/mattssoftware/signing/asc-api.env.');
const notarise = (path) => run('xcrun', ['notarytool', 'submit', path, '--key', notary.keyPath, '--key-id', notary.keyId, '--issuer', notary.issuer, '--wait']);

say('> Notarising the app (a few minutes)');
const sent = join(OUT, 'for-apple.zip');
run('ditto', ['-c', '-k', '--keepParent', app, sent]);
notarise(sent);
rmSync(sent);
run('xcrun', ['stapler', 'staple', app]);

say('> Making the disk image');
const stage = join(OUT, 'dmg-stage');
mkdirSync(stage, { recursive: true });
run('ditto', ['--norsrc', '--noextattr', '--noqtn', '--noacl', app, join(stage, APP)]);
run('ln', ['-s', '/Applications', join(stage, 'Applications')]);
const dmgPath = join(OUT, DMG);
run('hdiutil', ['create', '-volname', 'Uplink Admin', '-srcfolder', stage, '-fs', 'HFS+', '-format', 'UDZO', '-imagekey', 'zlib-level=9', '-ov', dmgPath]);
rmSync(stage, { recursive: true, force: true });
run('codesign', ['--sign', IDENTITY, '--timestamp', dmgPath]);
say('> Notarising the disk image (a few minutes)');
notarise(dmgPath);
run('xcrun', ['stapler', 'staple', dmgPath]);
const gate = spawnSync('spctl', ['-a', '-t', 'open', '--context', 'context:primary-signature', '-vv', dmgPath], { encoding: 'utf8' });
if (gate.status !== 0 || !/source=Notarized Developer ID/.test(gate.stderr)) fail(`Gatekeeper would not open the disk image:\n${gate.stderr}`);
const image = readFileSync(dmgPath);
const info = {
  version,
  build: new Date().toISOString().replace(/\D/g, '').slice(0, 14),
  bytes: image.length,
  sha256: createHash('sha256').update(image).digest('hex'),
  url: DMG,
};
writeFileSync(join(OUT, 'admin-mac.json'), `${JSON.stringify(info, null, 2)}\n`);
say(`ok ${DMG}: ${(image.length / 1048576).toFixed(1)} MB, signed, notarised and stapled`);

say('  publish it with the Windows and Linux ones: node tool/release-admin.mjs --run <glyph run id> --publish');
