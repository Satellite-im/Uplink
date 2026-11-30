// Turns the screens' dumps (test/support/figma_dump.dart) into what Figma is sent: for each screen an SVG that
// carries its tidied layout as text and its pictures as images, which tool/figma/rebuild.js, run in the Figma file,
// builds into frames bound to the token variables.
//
//   node tool/figma/pack.mjs build/figma/phone            # every dump there
//   node tool/figma/pack.mjs build/figma/phone blocked     # names that start with "blocked"
//
// Writes build/figma/<size>/svg/<name>-<theme>.svg and build/figma/<size>/manifest.json (what each is, where it goes).
import fs from 'node:fs';
import path from 'node:path';
import { place, varName } from './shared.mjs';

const dir = process.argv[2];
const only = process.argv[3];
if (!dir) throw new Error('usage: pack.mjs <dump folder> [name prefix]');

const tokens = JSON.parse(fs.readFileSync(path.join(dir, 'tokens.json'), 'utf8'));

// ---- tokens: a colour's name in Figma, and which token a colour on the screen is ----

/** Which tokens to prefer when several hold the same colour: the app's words over the kit's, words over scales. */
function rank(token) {
  const scale = /-\d+$/.test(token);
  if (token.startsWith('app-')) return scale ? 2 : 0;
  if (token.startsWith('glacier-')) return scale ? 3 : 1;
  return 4;
}

const parse = (hex) => ({ a: parseInt(hex.slice(1, 3), 16) / 255, rgb: hex.slice(3).toUpperCase() });
const byRgb = { light: new Map(), dark: new Map() };
for (const theme of ['light', 'dark']) {
  for (const [name, hex] of Object.entries(tokens[theme].colors)) {
    const { rgb, a } = parse(hex);
    if (!byRgb[theme].has(rgb)) byRgb[theme].set(rgb, []);
    byRgb[theme].get(rgb).push({ name, a });
  }
  for (const list of byRgb[theme].values()) list.sort((x, y) => rank(x.name) - rank(y.name) || x.name.length - y.name.length);
}

/** A paint for [hex] in [theme]: its colour and alpha, and the token it is (with [other], its twin in the other
 * theme, to tell apart tokens that are alike in one theme only). */
function paint(hex, theme, other) {
  const { rgb, a } = parse(hex);
  const out = { c: rgb, a: round(a, 3) };
  // A token is the colour only if its alpha is the colour's too: a paint bound to a variable takes the variable's
  // alpha, so black bound to a see-through black scrim would be drawn grey.
  const list = (byRgb[theme].get(rgb) ?? []).filter((t) => Math.abs(t.a - a) < 0.004);
  let pick = null;
  if (other) {
    const twin = parse(other);
    const otherTheme = theme === 'light' ? 'dark' : 'light';
    pick = list.find((t) => {
      const o = tokens[otherTheme].colors[t.name];
      return o && parse(o).rgb === twin.rgb && Math.abs(parse(o).a - twin.a) < 0.004;
    });
  }
  pick ??= list[0];
  if (pick && a > 0) {
    out.v = varName(pick.name);
    if (a < 0.999) {
      out.ta = out.a;
      out.a = 1;
    }
  }
  return out;
}

const round = (v, d = 2) => Math.round(v * 10 ** d) / 10 ** d;

// ---- tidying the tree ----

const empty = (n) => n.t === 'none' || (n.t === 'r' && !n.fill && !n.stroke && !n.fx && !n.grad) || n.b[2] <= 0 || n.b[3] <= 0;
const near = (a, b, e = 0.6) => Math.abs(a - b) <= e;
const same = (a, b) => near(a[0], b[0]) && near(a[1], b[1]) && near(a[2], b[2]) && near(a[3], b[3]);
const union = (boxes) => {
  const l = Math.min(...boxes.map((b) => b[0])), t = Math.min(...boxes.map((b) => b[1]));
  const r = Math.max(...boxes.map((b) => b[0] + b[2])), btm = Math.max(...boxes.map((b) => b[1] + b[3]));
  return [l, t, r - l, btm - t];
};
const overlaps = (a, b) => a[0] < b[0] + b[2] && b[0] < a[0] + a[2] && a[1] < b[1] + b[3] && b[1] < a[1] + a[3];

// Widgets that only wrap others (a press, a focus ring, a scope): a group is named for the widget inside it.
const GENERIC = new Set(['OnBackground', 'HapticTarget', 'GlacierPressable', 'GlacierFocusRing', 'Poof', 'UndoHistory', 'PasteImages', 'LinkedText',
  'SettingsFindableMark', 'GlacierScope', 'TokensScope', 'ToastScope', 'AppScope', 'ShortcutRegistrar', 'GlacierOverrides', 'WindowDragArea',
  'HeaderEnd', 'NameEffectText', 'TextSelectionGestureDetector', 'ShownWords', 'FieldSlot', 'SettingsPaneScope', 'GlacierInsetShadows',
  'EffectLayer', 'GlacierBackdrop', 'Tr', 'HoverTip', 'ReactionStickers', 'CallFloatLayer', 'AppTextScale', 'InkOverrides']);
// ---- the kit: the app's widgets that recur, each made a component, its different looks its variants ----

const KIT = {
  Controls: ['GlacierSwitch', 'GlacierSegmentedControl', 'GlacierSearchField', 'GlacierInput', 'IconTap', 'HoverTip', 'FilterButton', 'AddFriendButton', 'TitleBarButton', 'SectionTabs'],
  'Settings rows': ['SettingRow', 'SettingRowBox', 'PaneSection', 'SettingsSectionRow', 'SettingsIcon', 'SettingsCallout', 'SettingsFootnote', 'SettingsEmpty'],
  People: ['Avatar', 'SpaceFace', 'ProfileFace', 'VerifiedBadge', 'NetworkMark', 'RoleChip', 'RoleDot', 'SoulsChip'],
  Lists: ['ConversationRow', 'InboxChatRow', 'QuickRow', 'UnreadBadge', 'DevicePill', 'ConnectingPill', 'ConnectingBanner', 'UpdateCard', 'CallBanner'],
  Chat: ['Bubble', 'Notice', 'DayHeading', 'DayTurn', 'Picture', 'ReactionRow', 'ReactionChips', 'SmartReplyChips', 'ReplyChips', 'ActionChips', 'VoiceBubble', 'VideoBubble', 'EmbedCard', 'PollCard', 'NewMessagesDivider', 'JumpToLatest', 'ScheduledStrip', 'ComposerBox'],
  Navigation: ['NavPill', 'NavRail', 'NavRing', 'TitleBar', 'DrawerHead'],
  Surfaces: ['GlacierMenu', 'GlacierToast', 'StickerSheet', 'EmojiSheet', 'InvitePeopleSheet', 'MembersDrawer', 'CosmeticBanner', 'GhostSpinner', 'SkeletonChat'],
};
const KITNAMES = new Set(Object.values(KIT).flat());
/** The name a designer would look for among those a group was made by: a widget of the kit first, then the outermost
 * that is not only a wrapper. */
function bestName(names) {
  const list = names.filter((x) => x && !['clip', 'opacity'].includes(x));
  return list.find((x) => KITNAMES.has(x)) ?? list.find((x) => !GENERIC.has(x)) ?? list[0];
}

function tidy(n, screen) {
  if (n.t === 'g' && n.ns) {
    n.n = bestName(n.ns);
    delete n.ns;
  }
  if (n.c) {
    let kids = n.c.map((k) => tidy(k, screen)).filter(Boolean);
    // A shadow the canvas drew for the shape after it (a physical model's) is that shape's effect.
    const out = [];
    for (let i = 0; i < kids.length; i++) {
      const k = kids[i];
      if (k.t === 'shadow') {
        const next = kids[i + 1];
        if (next && next.t === 'r' && same(next.b, k.b)) {
          next.fx = [...(next.fx ?? []), { c: k.c, x: 0, y: round(k.elev * 0.5), blur: round(k.elev * 1.5), spread: 0 }];
        }
        continue;
      }
      out.push(k);
    }
    n.c = out;
  }
  if (n.t !== 'g') return empty(n) || !overlaps(n.b, screen) ? null : n;
  if (!n.c || n.c.length === 0) return null;
  // A group with nothing of its own and one thing in it is that thing.
  // A group with nothing of its own: no clip, no see-through, no blur, no background or border it took in.
  const plain = (g) => !g.clip && !g.o && !g.bg && !g.blur && !g.fill && !g.stroke && !g.grad && !g.fx;
  while (n.c.length === 1 && n.c[0].t === 'g' && plain(n.c[0]) && (same(n.c[0].b, n.b) || n.auto)) {
    const kid = n.c[0];
    n.c = kid.c;
    if (n.auto) n.b = kid.b;
    n.n = bestName([n.n, kid.n]);
  }
  if (n.c.length === 1 && plain(n) && n.c[0].t !== 'g') {
    const kid = n.c[0];
    if (n.n && !['clip', 'opacity', 'screen'].includes(n.n) && !kid.n) kid.n = n.n;
    return kid;
  }
  if (n.c.length === 1 && n.c[0].t === 'g' && plain(n) && n.n !== 'screen') {
    // The outer widget's name is the one a designer looks for (a switch, not the pressable inside it).
    const kid = n.c[0];
    kid.n = bestName([n.n, kid.n]);
    return kid;
  }
  // The box the group's first shape fills is the group's own background.
  const first = n.c[0];
  if (first.t === 'r' && !first.blur && same(first.b, n.b) && !first.oval) {
    n.fill = first.fill;
    n.grad = first.grad;
    n.stroke = first.stroke;
    n.sw = first.sw;
    n.align = first.align;
    n.fx = first.fx;
    if (first.r && !n.r) n.r = first.r;
    if (first.smooth) n.smooth = first.smooth;
    n.c = n.c.slice(1);
    if (n.c.length === 0) {
      delete n.c;
      n.t = 'r';
      n.b = first.b;
      return n;
    }
  }
  if (n.auto || !n.b || (n.b[2] === 0 && n.b[3] === 0)) n.b = union(n.c.map((k) => k.b));
  delete n.auto;
  return n;
}

// ---- the spec Figma is sent: positions within the parent, paints with their tokens ----

const fonts = {
  'Inter Variable': 'Inter',
  'JetBrains Mono Variable': 'JetBrains Mono',
  'Atkinson Hyperlegible Next': 'Atkinson Hyperlegible Next',
  Arimo: 'Arimo',
};
function fontStyle(family, weight, italic) {
  const w = Math.max(100, Math.min(900, Math.round(weight / 100) * 100));
  if (family === 'JetBrains Mono') {
    const names = { 100: 'Thin', 200: 'ExtraLight', 300: 'Light', 400: 'Regular', 500: 'Medium', 600: 'Bold', 700: 'Bold', 800: 'ExtraBold', 900: 'ExtraBold' };
    const s = names[w];
    return italic ? (s === 'Regular' ? 'Italic' : `${s} Italic`) : s;
  }
  const names = { 100: 'Thin', 200: 'Extra Light', 300: 'Light', 400: 'Regular', 500: 'Medium', 600: 'Semi Bold', 700: 'Bold', 800: 'Extra Bold', 900: 'Black' };
  const s = names[w];
  return italic ? (s === 'Regular' ? 'Italic' : `${s} Italic`) : s;
}

function spec(n, parent, theme, twin) {
  const o = { t: n.t };
  o.x = round(n.b[0] - parent[0]);
  o.y = round(n.b[1] - parent[1]);
  o.w = round(n.b[2]);
  o.h = round(n.b[3]);
  if (n.n) o.n = n.n;
  const p = (key) => (n[key] ? paint(n[key], theme, twin?.[key]) : undefined);
  if (n.fill) o.fill = p('fill');
  if (n.stroke) {
    o.stroke = p('stroke');
    o.sw = n.sw;
    o.align = n.align;
    if (n.cap) o.cap = n.cap;
    if (n.join) o.join = n.join;
  }
  if (n.grad) o.grad = { ...n.grad, colors: n.grad.colors.map((c, i) => paint(c, theme, twin?.grad?.colors?.[i])) };
  if (n.r) o.r = n.r.every((v) => v === n.r[0]) ? n.r[0] : n.r;
  if (n.smooth) o.smooth = n.smooth;
  if (n.oval) o.oval = true;
  if (n.clip) o.clip = true;
  if (n.o != null && n.o < 1) o.o = n.o;
  if (n.blur) o.blur = round(n.blur * 2);
  if (n.bg) o.bg = round(n.bg * 2);
  if (n.fx) o.fx = n.fx.map((f) => ({ ...f, c: paint(f.c, theme) }));
  if (n.t === 'x') {
    const laid = layLines(n);
    o.s = laid.s.replace(/\uFFFC/g, '\u2003');
    o.runs = laid.runs;
    if (laid.hard) o.hard = true;
    o.st = n.st.map((s, i) => {
      const family = fonts[s.f] ?? (s.f.startsWith('Ghost Emoji') ? 'Inter' : 'Inter');
      return {
        f: family,
        s: fontStyle(family, s.w, s.i),
        z: s.z,
        ...(s.w % 100 ? { wt: s.w } : {}),
        c: paint(s.c, theme, twin?.st?.[i]?.c),
        ...(s.ls ? { ls: s.ls } : {}),
        ...(s.lh ? { lh: s.lh } : {}),
        ...(s.d ? { d: s.d } : {}),
      };
    });
    o.al = n.al;
    // How many lines the app laid it out in: its height over its line's.
    const big = Math.max(...n.st.map((s) => s.lh ?? s.z * 1.21));
    o.lines = Math.max(1, Math.round(n.b[3] / big));
    if (n.ml) o.ml = n.ml;
    if (n.el) o.el = true;
    if (n.nowrap) o.nowrap = true;
    if (n.field) o.field = true;
  }
  if (n.t === 'icon') {
    o.name = n.name ?? 'custom';
    o.color = paint(n.color, theme, twin?.color);
    o.sw = round((n.sw * n.b[2]) / n.vb, 3);
    o.vb = n.vb;
    o.key = iconKey(n);
    o.washA = n.washA;
    icons.set(o.key, { name: o.name, vb: n.vb, strokes: n.strokes, washed: n.washed, fills: n.fills, cut: n.cut, washA: n.washA, evenOdd: n.evenOdd });
    if (n.flip) o.flip = true;
  }
  if (n.t === 'p') {
    o.d = relPath(n.d, n.b);
    if (n.evenOdd) o.evenOdd = true;
  }
  if (n.t === 'img') o.img = n.img;
  if (n.c) o.c = n.c.map((k, i) => spec(k, n.b, theme, twin?.c?.[i]?.t === k.t ? twin.c[i] : undefined));
  return o;
}

/** The text as the app laid it out: its lines as the app broke them, joined by line breaks, and an ellipsis where the
 * app cut the last one short; the runs moved to match. Without the app's lines, as it is. */
function layLines(n) {
  if (!n.lines || !n.lines.length) return { s: n.s, runs: n.runs, hard: false };
  let s = '';
  const map = []; // [newStart, oldStart, oldEnd]
  n.lines.forEach(([a, b], i) => {
    let end = b;
    while (end > a && /\s/.test(n.s[end - 1])) end--;
    if (i) s += '\n';
    map.push([s.length, a, end]);
    s += n.s.slice(a, end);
  });
  if (n.trunc) s += '\u2026';
  const runs = [];
  for (const [a, b, st] of n.runs) {
    for (const [ns, os, oe] of map) {
      const x = Math.max(a, os), y = Math.min(b, oe);
      if (y > x) runs.push([ns + x - os, ns + y - os, st]);
    }
  }
  // Line breaks and the ellipsis take the style of what is before them.
  runs.sort((p, q) => p[0] - q[0]);
  const full = runs.map((r) => [...r]);
  for (let k = 0; k + 1 < full.length; k++) if (full[k + 1][0] > full[k][1]) full[k][1] = full[k + 1][0];
  if (full.length) {
    full[0][0] = 0;
    full[full.length - 1][1] = s.length;
  }
  return { s, runs: full, hard: true };
}

function relPath(d, b) {
  return d.replace(/([ML])([-\d.]+) ([-\d.]+)/g, (_, cmd, x, y) => ` ${cmd} ${round(+x - b[0])} ${round(+y - b[1])}`).replace(/Z/g, ' Z').trim();
}

const icons = new Map();
function iconKey(n) {
  const base = n.name ?? 'custom';
  if (n.name) return n.name + (n.washed ? '' : ':plain');
  // An icon of the app's own (no Lucide name): told apart by its paths.
  let h = 0;
  for (const ch of JSON.stringify([n.strokes, n.washed, n.fills])) h = (h * 31 + ch.charCodeAt(0)) | 0;
  return `${base}:${(h >>> 0).toString(36)}`;
}

// ---- the SVGs Figma is sent: a dozen screens of one page each ----

const esc = (s) => s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');

function bundleSvg(payloads) {
  const parts = [`<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="100" height="100" viewBox="0 0 100 100">`];
  const images = {};
  payloads.forEach((p, k) => {
    const b64 = Buffer.from(JSON.stringify(p.payload), 'utf8').toString('base64');
    (b64.match(/.{1,4000}/g) ?? []).forEach((c, i) =>
      parts.push(`<text id="spec:${String(k).padStart(3, '0')}:${String(i).padStart(4, '0')}" x="0" y="${10 + i}" font-family="Inter" font-size="1">${c}</text>`),
    );
    Object.assign(images, p.images);
  });
  for (const [hash, file] of Object.entries(images)) {
    const data = fs.readFileSync(path.join(dir, file)).toString('base64');
    parts.push(`<image id="img:${hash}" x="0" y="0" width="1" height="1" xlink:href="data:image/png;base64,${data}"/>`);
  }
  parts.push('</svg>');
  return parts.join('\n');
}

// ---- main ----

const files = fs.readdirSync(dir).filter((f) => f.endsWith('.json') && f !== 'tokens.json' && f !== 'manifest.json' && f !== 'icons.json');
const shots = new Map();
for (const f of files) {
  const m = f.match(/^(.*)-(light|dark)\.json$/);
  if (!m) continue;
  if (only && !m[1].startsWith(only)) continue;
  // The app's own look only: shots of the other looks are left out.
  if (/dialup|runestone|mist|lamplight|sharp/.test(m[1])) continue;
  if (!shots.has(m[1])) shots.set(m[1], {});
  shots.get(m[1])[m[2]] = path.join(dir, f);
}
fs.rmSync(path.join(dir, 'bundles'), { recursive: true, force: true });
fs.mkdirSync(path.join(dir, 'bundles'), { recursive: true });
const payloads = [];
const manifestPath = path.join(dir, 'manifest.json');
const manifest = fs.existsSync(manifestPath) ? JSON.parse(fs.readFileSync(manifestPath, 'utf8')) : {};
let total = 0;
for (const [name, themes] of [...shots].sort()) {
  const dumps = Object.fromEntries(Object.entries(themes).map(([t, f]) => [t, JSON.parse(fs.readFileSync(f, 'utf8'))]));
  const tidied = Object.fromEntries(Object.entries(dumps).map(([t, d]) => [t, tidy(structuredClone(d.root), [0, 0, d.w, d.h]) ?? { t: 'g', b: [0, 0, d.w, d.h], c: [] }]));
  for (const [theme, d] of Object.entries(dumps)) {
    const other = theme === 'light' ? 'dark' : 'light';
    if (tidied[theme].t !== 'g') tidied[theme] = { t: 'g', b: [0, 0, d.w, d.h], c: [tidied[theme]] };
    const root = tidied[theme];
    const twin = tidied[other];
    root.n = name;
    const s = spec(root, [0, 0], theme, twin && JSON.stringify(shape(twin)) === JSON.stringify(shape(root)) ? twin : undefined);
    s.x = 0;
    s.y = 0;
    s.w = d.w;
    s.h = d.h;
    s.clip = true;
    const used = {};
    const collect = (n) => {
      if (n.img) used[n.img] = d.images[n.img];
      n.c?.forEach(collect);
    };
    collect(s);
    const key = `${name}-${theme}`;
    const payload = { key, name, theme, size: path.basename(dir), page: place(name), root: s };
    const bytes = JSON.stringify(payload).length + Object.values(used).reduce((n, f) => n + fs.statSync(path.join(dir, f)).size * 1.4, 0);
    payloads.push({ key, page: payload.page, name, theme, payload, images: used, bytes });
    manifest[key] = { name, theme, page: place(name), w: d.w, h: d.h };
    total++;
  }
}
// Bundles: the screens of one page, in name order, light before dark, a dozen or 6 MB to a file.
const natural = (a, b) => a.localeCompare(b, 'en', { numeric: true });
payloads.sort((a, b) => natural(a.page, b.page) || natural(a.name, b.name) || (a.theme === 'light' ? -1 : 1));
const bundles = [];
let cur = null;
for (const p of payloads) {
  if (!cur || cur.page !== p.page || cur.items.length >= 30 || cur.bytes + p.bytes > 4e6) {
    cur = { page: p.page, items: [], bytes: 0 };
    bundles.push(cur);
  }
  cur.items.push(p);
  cur.bytes += p.bytes;
}
const slug = (s) => s.toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '');
const list = bundles.map((b, i) => {
  const file = path.join(dir, 'bundles', `${String(i).padStart(3, '0')}-${slug(b.page)}.svg`);
  fs.writeFileSync(file, bundleSvg(b.items));
  return { file, page: b.page, keys: b.items.map((p) => p.key) };
});
fs.writeFileSync(path.join(dir, 'bundles.json'), JSON.stringify(list, null, 1));
console.log(`${list.length} bundles`);
// ---- the kit: the app's widgets that recur, each made a component, its different looks its variants ----

if (process.env.KIT) {
  const wanted = new Map(Object.entries(KIT).flatMap(([group, names]) => names.map((n) => [n, group])));
  const found = new Map();
  const sig = (n) => [n.t, Math.round(n.b[2] / 6), Math.round(n.b[3] / 6), (n.c ?? []).map(sig)];
  const textOf = (n) => (n.t === 'x' ? n.s : (n.c ?? []).map(textOf).find(Boolean) ?? '');
  for (const [name, themes] of [...shots].sort()) {
    if (!themes.light) continue;
    const light = JSON.parse(fs.readFileSync(themes.light, 'utf8'));
    const dark = themes.dark ? JSON.parse(fs.readFileSync(themes.dark, 'utf8')) : null;
    const lt = tidy(structuredClone(light.root), [0, 0, light.w, light.h]);
    const dt = dark ? tidy(structuredClone(dark.root), [0, 0, dark.w, dark.h]) : null;
    const walk = (n, twin) => {
      if (n.n && wanted.has(n.n) && n.b[2] > 2 && n.b[3] > 2) {
        const key = JSON.stringify(sig(n));
        const list = found.get(n.n) ?? new Map();
        found.set(n.n, list);
        const had = list.get(key);
        if (had) had.count++;
        else list.set(key, { count: 1, node: n, twin: twin && JSON.stringify(sig(twin)) === key ? twin : null, src: name });
      }
      (n.c ?? []).forEach((k, i) => walk(k, twin?.c?.[i]));
    };
    if (lt) walk(lt, dt);
  }
  const kits = [];
  for (const [comp, list] of found) {
    const variants = [...list.values()].sort((a, b) => b.count - a.count).slice(0, 8);
    kits.push({
      payload: {
        kind: 'kit',
        group: wanted.get(comp),
        name: comp,
        size: path.basename(dir),
        variants: variants.map((v, i) => {
          const root = spec(v.node, [v.node.b[0], v.node.b[1]], 'light', v.twin ?? undefined);
          root.x = 0;
          root.y = 0;
          const hint = textOf(v.node).replace(/\s+/g, ' ').slice(0, 22).trim();
          return { label: `${i + 1}${hint ? ' \u00b7 ' + hint : ''}`.replace(/[=,]/g, ' '), src: v.src, uses: v.count, root };
        }),
      },
      images: {},
    });
  }
  for (const k of kits) {
    const collect = (n) => {
      if (n.img) {
        const d = JSON.parse(fs.readFileSync(shots.get(k.payload.variants.find((v) => JSON.stringify(v.root).includes(n.img)).src).light, 'utf8'));
        if (d.images[n.img]) k.images[n.img] = d.images[n.img];
      }
      n.c?.forEach(collect);
    };
    k.payload.variants.forEach((v) => collect(v.root));
  }
  kits.sort((a, b) => a.payload.group.localeCompare(b.payload.group) || a.payload.name.localeCompare(b.payload.name));
  const files = [];
  for (let i = 0; i < kits.length; i += 8) {
    const file = path.join(dir, 'bundles', `kit-${String(i / 8).padStart(2, '0')}.svg`);
    fs.writeFileSync(file, bundleSvg(kits.slice(i, i + 8)));
    files.push({ file, page: 'Components', keys: kits.slice(i, i + 8).map((k) => k.payload.name) });
  }
  fs.writeFileSync(path.join(dir, 'kit.json'), JSON.stringify(files, null, 1));
  console.log(`kit: ${kits.length} components, ${kits.reduce((n, k) => n + k.payload.variants.length, 0)} variants, ${files.length} bundles`);
}

// The icons every screen uses, made once as components (tool/figma/rebuild.js, icons()).
const iconsPath = path.join(dir, 'icons.json');
const allIcons = fs.existsSync(iconsPath) ? JSON.parse(fs.readFileSync(iconsPath, 'utf8')) : {};
for (const [k, v] of icons) allIcons[k] = v;
fs.writeFileSync(iconsPath, JSON.stringify(allIcons));
fs.writeFileSync(manifestPath, JSON.stringify(manifest, null, 1));
console.log(`${total} screens packed, ${icons.size} icons (${Object.keys(allIcons).length} in all)`);

function shape(n) {
  return [n.t, (n.c ?? []).map(shape)];
}
