/**
 * The relays on a map of the world (Matt, 2026-12-06: "the map on the website is very low poly and looks terrible ...
 * use something like mapbox tiles", choosing tiles served from our own box; then "I want them on a flat map, not a
 * globe"): the world drawn by MapLibre GL (site/map/maplibre-gl.mjs, BSD) from OpenStreetMap's map tiles cut to zoom 5
 * (Protomaps' build, /map/world.pmtiles, read a piece at a time with pmtiles.js; tool/map-tiles.mjs makes it), flat,
 * from Alaska east and from the Arctic to Cape Horn as the app's is, with each relay where lib/net/official_relays.dart
 * puts it and every pair linked along the shortest way round the world where that stays on the map.
 *
 * Nothing is fetched from anyone else: the tiles, the library and its worker are all this site's. The only other
 * addresses asked are our own relays', each relay's /mesh timed from the visitor's browser for its ping (Matt,
 * 2026-12-06: "add real ping to each relay on the map on the website", "unless it would DDoS them"): /mesh is answered
 * from the relay's memory (1.7 KB, no disk), and a visit asks each at most three times, four relays at a time, only once
 * the map is on screen, the answers kept for five minutes in the tab, so a visit costs a relay less than the app does. The page's own
 * colours paint it (dark and light, following html[data-theme]); no names come from the tiles, so no fonts are needed.
 * The pointer moves nothing (no tilt, no drag, no zoom): the map stands still.
 * index.html loads this once the section is near and the browser has WebGL; until then, and wherever it fails, the
 * flat map tool/site-relay-map.mjs drew is what shows.
 */
import * as maplibregl from './maplibre-gl.mjs';

const el = document.getElementById('rm-tiles');
const frame = el.closest('.rm-frame');
const relays = JSON.parse(el.dataset.relays);

/** pmtiles.js is a plain script; it is loaded beside the module and read from the window. */
function script(src) {
  return new Promise((ok, fail) => {
    const s = document.createElement('script');
    s.src = src;
    s.onload = ok;
    s.onerror = fail;
    document.head.append(s);
  });
}

/** Any CSS colour as [r, g, b, a]: the browser reads it. */
const probe = document.createElement('canvas').getContext('2d', { willReadFrequently: true });
function rgba(css) {
  probe.clearRect(0, 0, 1, 1);
  probe.fillStyle = '#000';
  probe.fillStyle = css;
  probe.fillRect(0, 0, 1, 1);
  const [r, g, b, a] = probe.getImageData(0, 0, 1, 1).data;
  return [r, g, b, a / 255];
}
const mix = (a, b, t) => `rgb(${a.slice(0, 3).map((v, i) => Math.round(v + (b[i] - v) * t)).join(',')})`;

/** The page's colours, as the flat map had them: land a faint wash of ink on the paper, the sea the paper itself. */
function palette() {
  const cs = getComputedStyle(document.documentElement);
  const ink = rgba(cs.getPropertyValue('--u-ink').trim() || '#fff');
  const paper = rgba(cs.getPropertyValue('--u-paper').trim() || '#000');
  return {
    sea: mix(paper, ink, 0.035),
    land: mix(paper, ink, 0.16),
    border: mix(paper, ink, 0.3),
    // Very faint, as the app's (Matt, 2026-12-06: "make the connection lines between relays very faint, they are
    // overwhelming right now"): seventeen relays are 136 links.
    link: mix(paper, ink, 0.3),
  };
}

/** The shortest way round the world from [a] to [b], as points, longitudes kept running on across the date line. */
function greatCircle(a, b, steps = 64) {
  const rad = Math.PI / 180;
  const v = ([lon, lat]) => [Math.cos(lat * rad) * Math.cos(lon * rad), Math.cos(lat * rad) * Math.sin(lon * rad), Math.sin(lat * rad)];
  const p = v(a), q = v(b);
  const w = Math.acos(Math.min(1, Math.max(-1, p[0] * q[0] + p[1] * q[1] + p[2] * q[2])));
  const out = [];
  let last = null;
  for (let i = 0; i <= steps; i++) {
    const t = i / steps;
    const s = Math.sin(w) || 1;
    const k1 = Math.sin((1 - t) * w) / s, k2 = Math.sin(t * w) / s;
    const x = k1 * p[0] + k2 * q[0], y = k1 * p[1] + k2 * q[1], z = k1 * p[2] + k2 * q[2];
    let lon = Math.atan2(y, x) / rad;
    const lat = Math.atan2(z, Math.hypot(x, y)) / rad;
    if (last != null) while (lon - last > 180) lon -= 360;
    if (last != null) while (lon - last < -180) lon += 360;
    out.push([lon, lat]);
    last = lon;
  }
  return out;
}

/** The map's edges, as the app's (lib/ui/relay_web.dart's _world): Alaska east, the Arctic shores to Cape Horn. */
const WEST = -168, EAST = 180, NORTH = 74, SOUTH = -50;

/** A gentle arc from [a] to [b] across the map, its middle lifted by 0.15 of its length, as the app draws a link. */
function lifted(a, b, steps = 48) {
  const mid = [(a[0] + b[0]) / 2, (a[1] + b[1]) / 2];
  const len = Math.hypot(b[0] - a[0], b[1] - a[1]);
  const c = [mid[0], Math.min(mid[1] + len * 0.15, NORTH)];
  const out = [];
  for (let i = 0; i <= steps; i++) {
    const t = i / steps, u = 1 - t;
    out.push([u * u * a[0] + 2 * u * t * c[0] + t * t * b[0], u * u * a[1] + 2 * u * t * c[1] + t * t * b[1]]);
  }
  return out;
}

const links = [];
for (let i = 0; i < relays.length; i++) {
  for (let j = i + 1; j < relays.length; j++) {
    const a = [relays[i].lon, relays[i].lat], b = [relays[j].lon, relays[j].lat];
    let line = greatCircle(a, b);
    // Where the shortest way would leave the map (across the Pacific, over the pole, under Cape Horn): a gentle arc over
    // the map instead, as the app draws every link.
    if (line.some(([lon, lat]) => lon < WEST || lon > EAST || lat > NORTH - 2 || lat < SOUTH + 2)) line = lifted(a, b);
    links.push({ type: 'Feature', properties: {}, geometry: { type: 'LineString', coordinates: line } });
  }
}

const bounds = [[WEST, SOUTH], [EAST, NORTH]];

async function start() {
  frame.classList.add('is-tiled');
  if (!document.querySelector('link[href="/map/maplibre-gl.css"]')) {
    const css = document.createElement('link');
    css.rel = 'stylesheet';
    css.href = '/map/maplibre-gl.css';
    document.head.append(css);
  }
  await script('/map/pmtiles.js');
  const protocol = new window.pmtiles.Protocol();
  maplibregl.addProtocol('pmtiles', protocol.tile);

  const c = palette();
  const map = new maplibregl.Map({
    container: el,
    interactive: false,
    attributionControl: false,
    fadeDuration: 0,
    bounds,
    renderWorldCopies: false,
    style: {
      version: 8,
      sources: {
        world: { type: 'vector', url: `pmtiles://${location.origin}/map/world.pmtiles` },
        links: { type: 'geojson', data: { type: 'FeatureCollection', features: links } },
      },
      layers: [
        { id: 'sea', type: 'background', paint: { 'background-color': c.sea } },
        { id: 'land', type: 'fill', source: 'world', 'source-layer': 'earth', paint: { 'fill-color': c.land, 'fill-antialias': true } },
        { id: 'lakes', type: 'fill', source: 'world', 'source-layer': 'water', paint: { 'fill-color': c.sea } },
        { id: 'borders', type: 'line', source: 'world', 'source-layer': 'boundaries', filter: ['==', ['get', 'kind'], 'country'], paint: { 'line-color': c.border, 'line-width': 0.6 } },
        { id: 'links', type: 'line', source: 'links', layout: { 'line-cap': 'round' }, paint: { 'line-color': c.link, 'line-width': 0.9, 'line-opacity': 0.8 } },
      ],
    },
  });

  // Each relay a white dot that breathes, its name above or below as the app places it.
  // The names are markers of their own, laid after every dot, so a name always reads over a neighbour's dot.
  const pins = [], names = [];
  relays.forEach((r, i) => {
    const pin = document.createElement('div');
    pin.className = 'rm-pin';
    pin.style.setProperty('--i', i);
    pin.dataset.code = r.code;
    pin.innerHTML = '<i class="rm-pin-halo"></i><i class="rm-pin-dot"></i>';
    new maplibregl.Marker({ element: pin, anchor: 'center' }).setLngLat([r.lon, r.lat]).addTo(map);
    const name = document.createElement('div');
    name.className = `rm-pin rm-pin--${r.side || 'above'}`;
    name.dataset.code = r.code;
    name.innerHTML = '<span><b></b><small></small></span>';
    name.querySelector('b').textContent = r.city;
    pins.push(pin);
    names.push(name);
  });
  relays.forEach((r, i) => {
    new maplibregl.Marker({ element: names[i], anchor: 'center' }).setLngLat([r.lon, r.lat]).addTo(map);
  });

  // The page's colours again when the theme is switched.
  new MutationObserver(() => {
    const k = palette();
    map.setPaintProperty('sea', 'background-color', k.sea);
    map.setPaintProperty('land', 'fill-color', k.land);
    map.setPaintProperty('lakes', 'fill-color', k.sea);
    map.setPaintProperty('borders', 'line-color', k.border);
    map.setPaintProperty('links', 'line-color', k.link);
  }).observe(document.documentElement, { attributes: true, attributeFilter: ['data-theme'] });

  new ResizeObserver(() => {
    map.resize();
    map.fitBounds(bounds, { animate: false, padding: 0 });
  }).observe(el);

  // A name is left off where it would cover a name already placed or another relay's dot, as the app does, so Europe
  // shows the names that fit; the dot stays. In the list's order, west to east.
  // Two boxes meet where they cross by more than 5 px each way: a name grazing a dot's edge still reads (names lie over
  // the dots).
  const give = 5;
  const overlap = (a, b) => a.left + give < b.right && b.left + give < a.right && a.top + give < b.bottom && b.top + give < a.bottom;
  const tidy = () => {
    const dots = pins.map((p) => p.querySelector('.rm-pin-dot').getBoundingClientRect());
    const kept = [];
    names.forEach((p, i) => {
      const name = p.querySelector('span');
      name.style.visibility = '';
      const box = name.getBoundingClientRect();
      const hit = kept.some((k) => overlap(k, box)) || dots.some((d, j) => j !== i && overlap(d, box));
      name.style.visibility = hit ? 'hidden' : '';
      if (!hit) kept.push(box);
    });
  };
  map.on('resize', tidy);
  map.once('load', () => {
    tidy();
    frame.classList.add('is-tiled-ready');
  });

  // Each relay's ping from here, under its name, once the map is seen.
  const seen = new IntersectionObserver(([e]) => {
    if (!e.isIntersecting) return;
    seen.disconnect();
    pings(relays, (code, ms) => {
      const i = relays.findIndex((r) => r.code === code);
      if (i < 0) return;
      names[i].querySelector('small').textContent = ms == null ? 'No answer' : `${ms} ms`;
      pins[i].classList.toggle('rm-pin--down', ms == null);
      tidy();
    });
  });
  seen.observe(el);
  map.on('error', (e) => console.warn('relay map', e.error || e));

}

/** How long [host]'s /mesh takes to answer from this browser: asked once to open the connection (its name looked up, its
 * TLS made), then twice more, each timed to its answer's head, the lesser kept, as the app times it. Null where it
 * doesn't answer within four seconds. */
async function ping(host) {
  const ask = async () => {
    const stop = new AbortController();
    const timer = setTimeout(() => stop.abort(), 4000);
    try {
      const t0 = performance.now();
      const res = await fetch(`https://${host}/mesh`, { cache: 'no-store', credentials: 'omit', referrerPolicy: 'no-referrer', signal: stop.signal });
      const took = performance.now() - t0;
      await res.arrayBuffer();
      return res.ok ? took : null;
    } catch (_) {
      return null;
    } finally {
      clearTimeout(timer);
    }
  };
  if ((await ask()) == null) return null;
  const a = await ask(), b = await ask();
  const best = [a, b].filter((v) => v != null);
  return best.length ? Math.round(Math.min(...best)) : null;
}

/** Every relay's ping, four at a time, each said to [said] as it comes; kept five minutes in the tab. */
async function pings(list, said) {
  const KEY = 'rm-pings', KEEP = 5 * 60 * 1000;
  let kept = null;
  try { kept = JSON.parse(sessionStorage.getItem(KEY) || 'null'); } catch (_) {}
  if (kept && Date.now() - kept.at < KEEP) {
    for (const r of list) if (r.code in kept.ms) said(r.code, kept.ms[r.code]);
    return;
  }
  const ms = {};
  const queue = [...list];
  const worker = async () => {
    for (let r = queue.shift(); r; r = queue.shift()) {
      ms[r.code] = await ping(r.host);
      said(r.code, ms[r.code]);
    }
  };
  await Promise.all([worker(), worker(), worker(), worker()]);
  try { sessionStorage.setItem(KEY, JSON.stringify({ at: Date.now(), ms })); } catch (_) {}
}

start().catch((e) => {
  console.warn('relay map', e);
  frame.classList.remove('is-tiled', 'is-tiled-ready');
});
