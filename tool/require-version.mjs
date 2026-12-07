#!/usr/bin/env node
/**
 * The oldest version of Uplink still let on (Matt, 2026-12-07: "Is there a way to force update all users"):
 *
 *     node tool/require-version.mjs              says what each feed asks for now
 *     node tool/require-version.mjs 0.13.36      every copy older than 0.13.36 updates before it goes on
 *     node tool/require-version.mjs --clear      asks for nothing again
 *
 * Writes `minVersion` into the four live update feeds on the box (/opt/ghost-sms-release: apk.json, mac.json,
 * windows.json, linux.json), each in place by rename, nothing else in them changed, the one before kept in
 * /opt/ghost-sms-releases. Each release after carries it on (tool/release*.mjs).
 *
 * What the app does with it (lib/net/required_version.dart): a copy that reads a feed asking for a newer version than
 * it is covers itself (lib/ui/required_version_gate.dart) and fetches the update; a computer restarts into it as soon
 * as it is in place. A feed whose own release is older than the minimum is not taken by the app, so a platform whose
 * release has not gone out yet is never asked for what it can't have; it is said here, and is taken once that release
 * is out. Copies from before 0.13.37 never read the field: they only update as they always have.
 */
import { join } from 'node:path';

const HOST_URL = 'https://satellite.im';
const RELEASE = '/opt/ghost-sms-release';
const BACKUPS = '/opt/ghost-sms-releases';
const FEEDS = ['apk.json', 'mac.json', 'windows.json', 'linux.json'];
const VERSION = /^\d+\.\d+\.\d+$/;

const say = (s) => console.log(s);
const fail = (s) => {
  console.error(`x ${s}`);
  process.exit(1);
};

const args = process.argv.slice(2);
const clear = args.includes('--clear');
const wanted = args.find((a) => !a.startsWith('--'));
if (wanted && !VERSION.test(wanted)) fail(`${wanted} is not a version (as 0.13.36).`);
if (wanted && clear) fail('Give a version or --clear, not both.');

/** [a] older than [b], part by part as numbers. */
function older(a, b) {
  const x = a.split('.').map(Number), y = b.split('.').map(Number);
  for (let i = 0; i < 3; i++) if (x[i] !== y[i]) return x[i] < y[i];
  return false;
}

const live = {};
for (const feed of FEEDS) {
  const res = await fetch(`${HOST_URL}/${feed}?t=${Date.now()}`, { cache: 'no-store' }).catch((e) => fail(`${feed} could not be read: ${e.message}`));
  if (!res.ok) fail(`${HOST_URL}/${feed} answered ${res.status}.`);
  live[feed] = await res.json();
  const d = live[feed];
  say(`  ${feed.padEnd(13)} ${d.version}${d.minVersion ? `, asks for ${d.minVersion} or newer` : ', asks for nothing'}`);
}
if (!wanted && !clear) process.exit(0);

const changed = [];
for (const feed of FEEDS) {
  const d = { ...live[feed] };
  if (clear) {
    if (!d.minVersion) continue;
    delete d.minVersion;
  } else {
    if (d.minVersion === wanted) continue;
    d.minVersion = wanted;
    if (older(d.version, wanted)) say(`! ${feed} offers ${d.version}, older than ${wanted}: copies there are not asked until ${wanted} is released for them.`);
  }
  changed.push([feed, d]);
}
if (!changed.length) {
  say('ok nothing to change');
  process.exit(0);
}

const { BOX_ENV_KEYS, boxSshOptions, loadEnv, openBox } = await import('./lib/box.mjs');
const box = openBox(loadEnv(BOX_ENV_KEYS), boxSshOptions({ connectTimeout: 20 }));
box.logIn();
const stamp = new Date().toISOString().replace(/\D/g, '').slice(0, 14);
for (const [feed, d] of changed) {
  // Written only where the box's copy is still the one read: a release that went out meanwhile is not undone.
  const body = `${JSON.stringify(d, null, 2)}\n`;
  const r = box.exec(
    `set -e
SUDO=; [ "$(id -u)" -eq 0 ] || SUDO=sudo
grep -q '"versionCode": ${Number(d.versionCode)}' ${RELEASE}/${feed} || { echo "x ${feed} changed on the box since it was read: run this again"; exit 3; }
$SUDO mkdir -p ${BACKUPS}/minversion-before-${stamp}
$SUDO cp -p ${RELEASE}/${feed} ${BACKUPS}/minversion-before-${stamp}/
tmp=$(mktemp)
cat > "$tmp"
$SUDO install -m 644 -o root -g root "$tmp" ${RELEASE}/.${feed}.new
rm -f "$tmp"
$SUDO mv -f ${RELEASE}/.${feed}.new ${RELEASE}/${feed}`,
    { input: body },
  );
  if (r.status !== 0) fail(`${feed} was not written (ssh ended with ${r.status}).`);
  const now = await (await fetch(`${HOST_URL}/${feed}?t=${Date.now()}`, { cache: 'no-store' })).json();
  if ((now.minVersion ?? null) !== (d.minVersion ?? null) || now.versionCode !== d.versionCode) fail(`${feed} on the site doesn't say what was written: ${JSON.stringify(now)}`);
  say(`ok ${feed} ${d.minVersion ? `asks for ${d.minVersion} or newer` : 'asks for nothing'} (the one before kept in ${join(BACKUPS, `minversion-before-${stamp}`)})`);
}
box.close();
