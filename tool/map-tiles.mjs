#!/usr/bin/env node
/**
 * The world's map tiles for the relay maps, on the site (site/map/relay-map.js) and in the app (lib/ui/world_tiles.dart)
 * (Matt, 2026-12-06: "use something like mapbox tiles", choosing tiles served from our own box): OpenStreetMap as
 * Protomaps builds it each day, cut to zoom 5 (the whole world, about 15 MB), so nobody else is asked for the map.
 *
 * It is written to the site's private folder (~/.config/mattssoftware/uplink-site-private/map/world.pmtiles), which
 * tool/deploy-site.mjs lays over site/ as it ships, and to site/map/ for looking at the site on this computer (ignored
 * by git, as the models are). Needs the pmtiles command (brew install pmtiles).
 *
 *   node tool/map-tiles.mjs              the newest build
 *   node tool/map-tiles.mjs 20261206     that day's build
 */
import { execFileSync } from 'node:child_process';
import { copyFileSync, mkdirSync, statSync } from 'node:fs';
import { homedir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const PRIVATE = process.env.UPLINK_SITE_PRIVATE || join(homedir(), '.config', 'mattssoftware', 'uplink-site-private');
const MAX_ZOOM = 5;

let day = process.argv[2];
if (!day) {
  const builds = await (await fetch('https://build-metadata.protomaps.dev/builds.json')).json();
  day = builds.at(-1).key.replace('.pmtiles', '');
}
if (!/^\d{8}$/.test(day)) throw new Error(`not a build's day: ${day}`);

const out = join(PRIVATE, 'map', 'world.pmtiles');
mkdirSync(dirname(out), { recursive: true });
execFileSync('pmtiles', ['extract', `https://build.protomaps.com/${day}.pmtiles`, out, `--maxzoom=${MAX_ZOOM}`], { stdio: 'inherit' });
mkdirSync(join(ROOT, 'site', 'map'), { recursive: true });
copyFileSync(out, join(ROOT, 'site', 'map', 'world.pmtiles'));
console.log(`ok the world to zoom ${MAX_ZOOM} from Protomaps' ${day} build: ${(statSync(out).size / 1e6).toFixed(1)} MB in ${out} and site/map/`);
