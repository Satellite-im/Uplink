#!/usr/bin/env node
/**
 * Builds the landing page's 3D pictures after the hero into the one file the page fetches as the first of them comes
 * near, site/calls3d.js: site-src/calls3d/main.js and what it imports, with three.js. Two pictures share it, each on
 * a stage of the same making (site-src/calls3d/stage.js): the calls section's (calls.js: a microphone, a laptop, a
 * cable, the sound between them) and the computer section's (pair.js: a laptop's code scanned by a phone, and the
 * two linked). The folder and the file have the name of the first of them.
 *
 *   node tool/build-calls3d.mjs            build
 *   node tool/build-calls3d.mjs --check    fail if site/calls3d.js is not what the source builds to
 *
 * three.js (MIT) and esbuild are the hero's own (tool/build-hero3d.mjs): the same versions, in the same folder,
 * build/hero3d/ (which git ignores), fetched from npm the first time and whenever a version changes. Nothing else is
 * fetched, and the page loads nothing from anywhere but the site itself.
 *
 * It carries three.js a second time, beside the hero's: the two files are to be built as one.
 */
import { execFileSync } from 'node:child_process';
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

// As tool/build-hero3d.mjs has them.
const THREE = '0.187.0', ESBUILD = '0.25.10';
const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const work = join(root, 'build', 'hero3d');
const out = join(root, 'site', 'calls3d.js');

mkdirSync(work, { recursive: true });
const have = (name, version) => {
  try { return JSON.parse(readFileSync(join(work, 'node_modules', name, 'package.json'), 'utf8')).version === version; } catch { return false; }
};
if (!have('three', THREE) || !have('esbuild', ESBUILD)) {
  if (!existsSync(join(work, 'package.json'))) writeFileSync(join(work, 'package.json'), '{"private":true,"name":"hero3d-build","type":"module"}\n');
  execFileSync('npm', ['install', '--no-audit', '--no-fund', '--save-exact', `three@${THREE}`, `esbuild@${ESBUILD}`], { cwd: work, stdio: 'inherit' });
}

const esbuild = await import(pathToFileURL(join(work, 'node_modules', 'esbuild', 'lib', 'main.js')).href);
const result = await esbuild.build({
  entryPoints: [join(root, 'site-src', 'calls3d', 'main.js')],
  bundle: true,
  format: 'esm',
  minify: true,
  target: ['es2020'],
  legalComments: 'none',
  nodePaths: [join(work, 'node_modules')],
  write: false,
  banner: { js: `/* Uplink's calls picture. Built by tool/build-calls3d.mjs from site-src/calls3d; edit that, not this. Includes three.js r${THREE.split('.')[1]} (https://threejs.org), MIT licence: /hero3d.licence.txt */` },
});
const built = result.outputFiles[0].text;

if (process.argv.includes('--check')) {
  const now = existsSync(out) ? readFileSync(out, 'utf8') : '';
  if (now !== built) { console.error('site/calls3d.js is not what site-src/calls3d builds to: run node tool/build-calls3d.mjs'); process.exit(1); }
  console.log('site/calls3d.js is current');
} else {
  writeFileSync(out, built);
  console.log(`site/calls3d.js: ${(built.length / 1024).toFixed(0)} KB`);
}
