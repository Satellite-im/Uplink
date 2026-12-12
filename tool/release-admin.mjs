#!/usr/bin/env node
/**
 * Uplink Admin's downloads on satellite.im, for every computer (Matt, 2026-12-11: "offer uplink admin through the docs
 * pages ... and offer downloads for all systems"): docs-src/pages/uplink-admin.html links them.
 *
 *   node tool/release-admin.mjs --run <id> [--repo InfamousVague/glyph] [--publish]
 *
 * Takes the Mac's disk image as tool/release-admin-mac.mjs --notarize left it (build/release-admin-mac), and the
 * Windows installer and the Linux .deb and .tar.gz from a finished run of the admin's workflow (.github/workflows/
 * admin.yml; glyph's messaging-admin.yml while Uplink's own runners are locked), and writes build/release-admin:
 *
 *   uplink-admin-mac.dmg            the notarised Mac app
 *   uplink-admin-setup.exe          the Windows installer, signed
 *   uplink-admin-linux.deb          for Ubuntu, Debian and their family
 *   uplink-admin-linux-x64.tar.gz   for any Linux
 *   admin-apps.json                 the version, and each file's size and SHA-256
 *
 * --publish puts them beside Uplink's own downloads on the box (/opt/ghost-sms-release), the files first and
 * admin-apps.json last. Each copy of the site links to them (tool/deploy-site.mjs ADMIN_APPS), so the first time, the
 * site is deployed after this; later ones show at once.
 */
import { spawnSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { copyFileSync, existsSync, mkdirSync, readFileSync, readdirSync, rmSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const OUT = join(ROOT, 'build/release-admin');
const MAC = join(ROOT, 'build/release-admin-mac/uplink-admin-mac.dmg');
const HOST_URL = 'https://satellite.im';
const RELEASE = '/opt/ghost-sms-release';
const BACKUPS = '/opt/ghost-sms-releases';
const FEED = 'admin-apps.json';

const args = process.argv.slice(2);
const flag = (name) => {
  const at = args.indexOf(`--${name}`);
  return at < 0 ? undefined : args[at + 1];
};
const say = (line) => console.log(line);
const fail = (why) => {
  console.error(`x ${why}`);
  process.exit(1);
};
const run = (cmd, cmdArgs, options = {}) => {
  const result = spawnSync(cmd, cmdArgs, { stdio: 'inherit', ...options });
  if (result.status !== 0) fail(`${cmd} ${cmdArgs.join(' ')} failed (${result.status}).`);
  return result;
};

const id = flag('run');
const repo = flag('repo') ?? 'InfamousVague/glyph';
if (!id) fail('Name the finished run of the admin\'s workflow: --run <id>.');
const version = /^version:\s*([0-9][^\s+]*)/m.exec(readFileSync(join(ROOT, 'apps/admin/pubspec.yaml'), 'utf8'))?.[1];
if (!existsSync(MAC)) fail('No Mac disk image: node tool/release-admin-mac.mjs --build --notarize first.');

const view = JSON.parse(spawnSync('gh', ['run', 'view', id, '--repo', repo, '--json', 'status,conclusion,headSha,workflowName'], { encoding: 'utf8' }).stdout || '{}');
if (view.status !== 'completed' || view.conclusion !== 'success') fail(`Run ${id} is ${view.status ?? 'not found'}${view.conclusion ? ` (${view.conclusion})` : ''}.`);
say(`> ${view.workflowName}, run ${id} at ${view.headSha?.slice(0, 10)}`);

rmSync(OUT, { recursive: true, force: true });
mkdirSync(OUT, { recursive: true });
const got = join(OUT, 'artifacts');
run('gh', ['run', 'download', id, '--repo', repo, '--dir', got]);
const find = (dir, test) => {
  for (const e of readdirSync(dir, { withFileTypes: true })) {
    const at = join(dir, e.name);
    if (e.isDirectory()) {
      const inner = find(at, test);
      if (inner) return inner;
    } else if (test(e.name)) return at;
  }
  return null;
};
const sources = {
  'uplink-admin-mac.dmg': MAC,
  'uplink-admin-setup.exe': find(got, (n) => n === 'uplink-admin-setup.exe'),
  'uplink-admin-linux.deb': find(got, (n) => /^uplink-admin_.*_amd64\.deb$/.test(n)),
  'uplink-admin-linux-x64.tar.gz': find(got, (n) => n === 'uplink-admin-linux-x64.tar.gz'),
};
const files = {};
for (const [name, from] of Object.entries(sources)) {
  if (!from) fail(`Run ${id} has no file for ${name}.`);
  copyFileSync(from, join(OUT, name));
  const bytes = readFileSync(join(OUT, name));
  files[name] = { bytes: bytes.length, sha256: createHash('sha256').update(bytes).digest('hex') };
  say(`  ${name}: ${(bytes.length / 1048576).toFixed(1)} MB`);
}
rmSync(got, { recursive: true, force: true });
const info = { version, build: new Date().toISOString().replace(/\D/g, '').slice(0, 14), run: Number(id), files };
writeFileSync(join(OUT, FEED), `${JSON.stringify(info, null, 2)}\n`);
say(`ok Uplink Admin ${version} for the Mac, Windows and Linux, in build/release-admin`);

if (!args.includes('--publish')) process.exit(0);

const { BOX_ENV_KEYS, boxSshOptions, openBox, loadEnv } = await import('./lib/box.mjs');
const box = openBox(loadEnv(BOX_ENV_KEYS), boxSshOptions({ connectTimeout: 20 }));
say('> Logging in to the box');
box.logIn();
const STAGE = '/tmp/uplink-admin-stage';
box.ssh(`rm -rf ${STAGE} && mkdir -p ${STAGE}`);
for (const name of [...Object.keys(files), FEED]) box.rsync(['--progress'], join(OUT, name), `${STAGE}/${name}`);
say('> Publishing');
const checks = Object.entries(files).map(([name, f]) => `[ "$(sha256sum ${STAGE}/${name} | cut -d' ' -f1)" = "${f.sha256}" ] || { echo "x ${name} arrived changed"; exit 1; }`).join('\n');
const places = [...Object.keys(files), FEED].map((name) => `$SUDO install -m 644 -o root -g root ${STAGE}/${name} ${RELEASE}/.${name}.new && $SUDO mv -f ${RELEASE}/.${name}.new ${RELEASE}/${name}`).join('\n');
box.ssh(`set -e
SUDO=; [ "$(id -u)" -eq 0 ] || SUDO=sudo
${checks}
stamp=$(date -u +%Y%m%d%H%M%S)
$SUDO mkdir -p ${RELEASE} ${BACKUPS}
if [ -f ${RELEASE}/${FEED} ]; then $SUDO mkdir -p ${BACKUPS}/admin-before-$stamp && $SUDO cp -p ${RELEASE}/${FEED} ${Object.keys(files).map((n) => `${RELEASE}/${n}`).join(' ')} ${BACKUPS}/admin-before-$stamp/ 2>/dev/null || true; fi
${places}
rm -rf ${STAGE}
echo "ok placed in ${RELEASE}"`);
box.close();

for (let tries = 0; tries < 4; tries++) {
  try {
    const res = await fetch(`${HOST_URL}/${FEED}`, { cache: 'no-store' });
    if (res.ok && (await res.json()).build === info.build) {
      say(`ok ${HOST_URL}/${FEED} names Uplink Admin ${info.version}`);
      process.exit(0);
    }
    say(`  ${HOST_URL}/${FEED} answers ${res.status}`);
  } catch (e) {
    say(`  ${HOST_URL}/${FEED}: ${e.message}`);
  }
  await new Promise((r) => setTimeout(r, 3000));
}
say(`! ${HOST_URL}/${FEED} isn't served yet: deploy the site (node tool/deploy-site.mjs), which links to the files.`);
