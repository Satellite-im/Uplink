#!/usr/bin/env node
/**
 * The Mac app put together as tool/release-mac.mjs puts it together, with nobody's signature: what `flutter build macos`
 * made, the direct network's core in Contents/Frameworks, and whatever helpers a release of this source would still
 * carry. Then its downloads, as a release makes them: one for both kinds of Mac, and (--thin) one for each.
 *
 *   node tool/ci/builds/assemble-mac.mjs        into build/ci-mac: Uplink.app, uplink-mac.zip, -arm64.zip, -x64.zip
 *
 * The helpers: a release leaves out each one the app fetches for itself, pinned for this very source (tool/lib/
 * helper_pins.mjs). With every pin in step there are none to build, and the app is 160 MB smaller than it was. One whose
 * pin is behind its source is built and carried, here as there, so the size is the one people would download; and it is
 * said, because the cure is to publish that helper again, not to ship it.
 */
import { spawnSync } from 'node:child_process';
import { appendFileSync, existsSync, mkdirSync, readdirSync, rmSync, statSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { macFetches, readPins, sourceVersion } from '../../lib/helper_pins.mjs';

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '../../..');
const OUT = join(ROOT, 'build/ci-mac');
const APP = 'Uplink.app';
const fail = (why) => {
  console.error(`x ${why}`);
  process.exit(1);
};
const run = (cmd, args) => {
  const r = spawnSync(cmd, args, { stdio: 'inherit', cwd: ROOT });
  if (r.error || r.status !== 0) fail(`${cmd} ${args.join(' ')} failed (${r.error?.message ?? r.status})`);
};
const read = (cmd, args) => {
  const r = spawnSync(cmd, args, { encoding: 'utf8', cwd: ROOT });
  return r.status === 0 ? r.stdout : '';
};
const walk = (dir) => readdirSync(dir, { withFileTypes: true }).flatMap((e) => (e.isSymbolicLink() ? [] : e.isDirectory() ? walk(join(dir, e.name)) : [join(dir, e.name)]));

rmSync(OUT, { recursive: true, force: true });
mkdirSync(OUT, { recursive: true });
const app = join(OUT, APP);
run('ditto', [join(ROOT, 'build/macos/Build/Products/Release', APP), app]);
run('ditto', [join(ROOT, 'build/p2p/mac/libghost_p2p.dylib'), join(app, 'Contents/Frameworks/libghost_p2p.dylib')]);

// How each helper is built, and where the app looks for it (tool/release-mac.mjs, the same for each).
const account = (name) => ({ build: ['tool/build-accountsidecar.sh', name, 'mac'], from: `build/${name}-sidecar/mac/${name}-sidecar`, to: `Contents/Helpers/${name}-sidecar` });
const HELPERS = {
  gm: { build: ['tool/build-gmsidecar.sh', 'mac'], from: 'build/gmsidecar/mac/gmsidecar', to: 'Contents/Helpers/gmsidecar' },
  signal: { build: ['tool/build-signalsidecar.sh', 'mac'], from: 'build/signal-sidecar/mac/signal-sidecar', to: 'Contents/Helpers/signal-sidecar' },
  whatsapp: { build: ['tool/build-whatsappsidecar.sh', 'mac'], from: 'build/whatsapp-sidecar/mac/whatsapp-sidecar', to: 'Contents/Helpers/whatsapp-sidecar' },
  messenger: account('messenger'),
  instagram: account('instagram'),
  discord: account('discord'),
  twitter: account('twitter'),
  slack: account('slack'),
  matrix: { build: ['tool/build-matrixsidecar.sh', 'mac'], from: 'build/matrix-sidecar/mac/matrix-sidecar', to: 'Contents/Helpers/matrix-sidecar' },
  tdjson: { build: ['tool/build-tdlib.sh', 'mac'], from: 'build/tdlib/mac/libtdjson.dylib', to: 'Contents/Frameworks/libtdjson.dylib' },
};
const pins = readPins(ROOT);
const carried = Object.keys(HELPERS).filter((name) => !macFetches(pins, name, sourceVersion(ROOT, name)));
for (const name of carried) {
  const h = HELPERS[name];
  run('sh', h.build);
  mkdirSync(dirname(join(app, h.to)), { recursive: true });
  run('ditto', [join(ROOT, h.from), join(app, h.to)]);
}
if (carried.length) {
  const said = `The Mac app carries ${carried.join(', ')}: pinned for other source than sidecar/ holds, or not pinned. Publishing them again (tool/release-helpers.mjs) makes it smaller.`;
  console.log(`::warning title=Helpers in the Mac app::${said}`);
  if (process.env.GITHUB_STEP_SUMMARY) appendFileSync(process.env.GITHUB_STEP_SUMMARY, `${said}\n`);
} else {
  console.log('No helper carried: the app fetches each one.');
}

// Each kind's own app, as a release's --thin makes it: one processor's half of every program, and nothing of the other's.
const apps = [['uplink-mac', app]];
for (const [arch, name] of [['arm64', 'arm64'], ['x86_64', 'x64']]) {
  const thin = join(OUT, name, APP);
  mkdirSync(dirname(thin), { recursive: true });
  run('ditto', ['--arch', arch, app, thin]);
  let thinned = 0;
  const left = [];
  for (const at of walk(thin)) {
    const sides = read('lipo', ['-archs', at]).trim().split(/\s+/).filter(Boolean);
    if (sides.length && !sides.includes(arch)) rmSync(at);
    else if (sides.length > 1) {
      // What ditto left whole: every file, on a runner's macOS 27.0.1 (2026-12-12), and none on 27.0. Taken apart by lipo,
      // so there is a size to say; and said, because a release's --thin stops at the first of these.
      left.push(at.slice(thin.length + 1));
      run('lipo', ['-thin', arch, at, '-output', at]);
    } else if (sides.length) thinned++;
  }
  if (left.length && arch === 'arm64') {
    const os = read('sw_vers', ['-productVersion']).trim();
    console.log(`::warning title=The Mac's two downloads::ditto --arch thinned ${thinned} of ${thinned + left.length} files on macOS ${os}: tool/release-mac.mjs --thin would stop at the first, ${left[0]}. Thinned here by lipo.`);
  }
  apps.push([`uplink-mac-${name}`, thin]);
}
for (const [name, at] of apps) {
  if (!existsSync(join(at, 'Contents/MacOS'))) fail(`no app at ${at}`);
  // Signed by nobody in particular, so this Mac will run it: a release signs with the Developer ID in its place.
  run('codesign', ['--force', '--deep', '--sign', '-', at]);
  run('ditto', ['-c', '-k', '--keepParent', at, join(OUT, `${name}.zip`)]);
  console.log(`${name}.zip: ${(statSync(join(OUT, `${name}.zip`)).size / 1048576).toFixed(1)} MB`);
}
