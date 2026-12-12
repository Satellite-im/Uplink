#!/usr/bin/env node
/**
 * The map of Uplink's relays on the site (Matt, 2026-12-06: "Yes, update the site", of showing the nine relays that
 * work as one network): drawn from the app's own data, so the site's map is the app's (lib/ui/relay_web.dart). The
 * world's land and seas from lib/ui/world_land.dart, each relay where lib/net/official_relays.dart puts it, every link
 * between two as the same gentle arc, each name above or below its dot as the app places it. Colours are the page's
 * own (classes styled in site/uplink.css), so it follows the site's dark and light looks.
 *
 *   node tool/site-relay-map.mjs          writes the map into site/relays/index.html, between its relay-map markers
 *   node tool/site-relay-map.mjs --print  prints the SVG and writes nothing
 *
 * Beside the drawn SVG it writes the tiled map's place (#rm-tiles) with the relays as data: site/map/relay-map.js
 * draws them on a flat map of the world's own map tiles (Matt, 2026-12-06: "the map on the website is very low poly and
 * looks terrible ... use something like mapbox tiles", choosing tiles served from our own box, then "I want them on a
 * flat map, not a globe"), and the SVG is what a browser without WebGL or scripts still shows.
 */
import { readFileSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const land = readFileSync(join(ROOT, 'lib/ui/world_land.dart'), 'utf8');
const relaysDart = readFileSync(join(ROOT, 'lib/net/official_relays.dart'), 'utf8');
const webDart = readFileSync(join(ROOT, 'lib/ui/relay_web.dart'), 'utf8');

/** The coasts of a `const name = <List<double>>[ … ];` list: each `[lon, lat, …]` as numbers. */
function coasts(name) {
  const at = land.indexOf(`const ${name} =`);
  if (at < 0) throw new Error(`${name} not in world_land.dart`);
  const end = land.indexOf('];\n', at);
  const body = land.slice(land.indexOf('[', land.indexOf('>>[', at) + 2) + 1, end).replace(/\/\/[^\n]*/g, '');
  return [...body.matchAll(/\[([^\]]*)\]/g)].map((m) => m[1].split(',').map((s) => s.trim()).filter(Boolean).map(Number));
}

const relays = [...relaysDart.matchAll(/OfficialRelay\('(\w+)', '([^']+)', lon: (-?[\d.]+), lat: (-?[\d.]+)\)/g)].map((m) => ({ code: m[1], city: m[2], lon: +m[3], lat: +m[4] }));
if (relays.length < 2) throw new Error('no relays found in official_relays.dart');
const frame = /const _world = (?:MapFrame|WorldBox)\(west: (-?[\d.]+), east: (-?[\d.]+), north: (-?[\d.]+), south: (-?[\d.]+)\)/.exec(webDart);
const [west, east, north, south] = frame.slice(1).map(Number);
/** One of relay_web.dart's sets of relay codes (`const _nameBelow = {'sao', …};`); empty where it has none. */
const codes = (name) => new Set([...(new RegExp(`const ${name} = \\{([^}]*)\\}`).exec(webDart)?.[1] ?? '').matchAll(/'(\w+)'/g)].map((m) => m[1]));
const below = codes('_nameBelow'), left = codes('_nameLeft'), right = codes('_nameRight');
/** Where a relay's name goes beside its dot, as the app places it. */
const side = (code) => (left.has(code) ? 'left' : right.has(code) ? 'right' : below.has(code) ? 'below' : 'above');

// A unit of the drawing per tenth of a degree of longitude, so the map keeps the app's proportions.
const W = Math.round((east - west) * 4);
const H = Math.round((north - south) * 4);
const at = (lon, lat) => [((lon - west) / (east - west)) * W, ((north - lat) / (north - south)) * H];
const n = (v) => Math.round(v * 10) / 10;

const landPath = [...coasts('worldLand'), ...coasts('worldWater')]
  .map((c) => {
    const pts = [];
    for (let i = 0; i + 1 < c.length; i += 2) pts.push(at(c[i], c[i + 1]).map(n).join(','));
    return `M${pts.join('L')}Z`;
  })
  .join('');

// Every pair linked, as the relays keep each other (GHOST_FED_KEEP): the app's arc, its middle lifted by 0.15 of its length.
const links = [];
for (let i = 0; i < relays.length; i++) {
  for (let j = i + 1; j < relays.length; j++) {
    const [ax, ay] = at(relays[i].lon, relays[i].lat);
    const [bx, by] = at(relays[j].lon, relays[j].lat);
    const len = Math.hypot(bx - ax, by - ay);
    const cx = (ax + bx) / 2;
    const cy = (ay + by) / 2 - len * 0.15;
    links.push(`<path d="M${n(ax)},${n(ay)}Q${n(cx)},${n(cy)} ${n(bx)},${n(by)}"/>`);
  }
}

const esc = (s) => s.replace(/&/g, '&amp;').replace(/</g, '&lt;');
const dots = relays
  .map((r, i) => {
    const [x, y] = at(r.lon, r.lat).map(n);
    const place = side(r.code);
    const [tx, ty, anchor] = place === 'left' ? [x - 14, y + 6, 'end'] : place === 'right' ? [x + 14, y + 6, 'start'] : place === 'below' ? [x, y + 30, 'middle'] : [x, y - 18, 'middle'];
    return `<g class="rm-relay" style="--i:${i}"><circle class="rm-halo" cx="${x}" cy="${y}" r="14"/><circle class="rm-dot" cx="${x}" cy="${y}" r="6.5"/><text x="${n(tx)}" y="${n(ty)}"${anchor === 'middle' ? '' : ` style="text-anchor:${anchor}"`}>${esc(r.city)}</text></g>`;
  })
  .join('');

const svg = `<svg class="rm-map" viewBox="0 0 ${W} ${H}" role="img" aria-labelledby="rm-title"><title id="rm-title">Uplink's ${relays.length} relays on a map of the world: ${relays.map((r) => r.city).join(', ')}, each linked to every other</title><path class="rm-land" d="${landPath}" fill-rule="evenodd"/><g class="rm-links">${links.join('')}</g>${dots}</svg>`;

// The tiled map (site/map/relay-map.js) draws over the drawn one where the browser can: the relays it puts on the world,
// from the same list, and the flat map stays for a browser without WebGL or scripts.
// Each relay's own address, as OfficialRelay.host has it (the box at backendHost, the others at <code>.backendHost), for
// the page to time its /mesh from the visitor's browser.
const backend = /const backendHost = '([^']+)'/.exec(readFileSync(join(ROOT, 'lib/site.dart'), 'utf8'))[1];
const home = /const homeCode = '(\w+)'/.exec(relaysDart)[1];
const tiledRelays = relays.map((r) => ({ code: r.code, city: r.city, lon: r.lon, lat: r.lat, side: side(r.code), host: r.code === home ? backend : `${r.code}.${backend}` }));
const attr = (s) => s.replace(/&/g, '&amp;').replace(/'/g, '&#39;').replace(/</g, '&lt;');
const tiled = `<div class="rm-tiles" id="rm-tiles" aria-hidden="true" data-relays='${attr(JSON.stringify(tiledRelays))}'></div>`;
const out = svg + tiled;

if (process.argv.includes('--print')) {
  console.log(out);
} else {
  const page = join(ROOT, 'site/relays/index.html');
  const html = readFileSync(page, 'utf8');
  const start = '<!-- relay-map:start -->';
  const stop = '<!-- relay-map:end -->';
  const a = html.indexOf(start);
  const b = html.indexOf(stop);
  if (a < 0 || b < a) throw new Error(`site/relays/index.html has no ${start} … ${stop} markers`);
  writeFileSync(page, html.slice(0, a + start.length) + out + html.slice(b));
  console.log(`ok the map of ${relays.length} relays and ${links.length} links is in site/relays/index.html (${out.length} bytes)`);
}
