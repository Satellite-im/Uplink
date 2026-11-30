// Run inside the Figma file (use_figma), stored there by tool/figma/push.mjs and called with
//   new AsyncFunction('figma', 'args', source)(figma, args)
// args.op is one of:
//   vars   {id}            the token variables, from an uploaded payload (kind "vars")
//   icons  {id}            the icon components, from an uploaded payload (kind "icons")
//   build  {ids}           screens, from uploaded payloads (kind "screen"), each built into a frame on its page
// Every payload arrives as an imported SVG frame whose "spec:NNNN" texts hold its JSON in base64 and whose
// "img:<hash>" rectangles hold its pictures. The imported frame is removed once read.
// ASCII only: the source is carried in base64 and read back with atob.

const COLLECTION = 'Uplink';
const REGISTRY = '_registry';

function utf8(bin) {
  let out = '';
  let i = 0;
  while (i < bin.length) {
    const c = bin.charCodeAt(i++);
    if (c < 0x80) out += String.fromCharCode(c);
    else if (c < 0xe0) out += String.fromCharCode(((c & 31) << 6) | (bin.charCodeAt(i++) & 63));
    else if (c < 0xf0) {
      const c2 = bin.charCodeAt(i++);
      const c3 = bin.charCodeAt(i++);
      out += String.fromCharCode(((c & 15) << 12) | ((c2 & 63) << 6) | (c3 & 63));
    } else {
      const c2 = bin.charCodeAt(i++);
      const c3 = bin.charCodeAt(i++);
      const c4 = bin.charCodeAt(i++);
      let cp = ((c & 7) << 18) | ((c2 & 63) << 12) | ((c3 & 63) << 6) | (c4 & 63);
      cp -= 0x10000;
      out += String.fromCharCode(0xd800 + (cp >> 10), 0xdc00 + (cp & 1023));
    }
  }
  return out;
}

function payloadsOf(frame) {
  // "spec:NNNN" (one payload) or "spec:SSS:NNNN" (a bundle: payload SSS, chunk NNNN).
  const groups = {};
  for (const t of frame.findAll((n) => n.type === 'TEXT' && n.name.indexOf('spec:') === 0)) {
    const parts = t.name.split(':');
    const k = parts.length === 3 ? parts[1] : '000';
    (groups[k] = groups[k] || []).push(t);
  }
  const payloads = Object.keys(groups)
    .sort()
    .map((k) => {
      const texts = groups[k].sort((a, b) => (a.name < b.name ? -1 : 1));
      return JSON.parse(utf8(atob(texts.map((t) => t.characters).join(''))));
    });
  const images = {};
  for (const n of frame.findAll((n) => n.name.indexOf('img:') === 0)) {
    const f = 'fills' in n && Array.isArray(n.fills) ? n.fills[0] : null;
    if (f && f.type === 'IMAGE') images[n.name.slice(4)] = f.imageHash;
  }
  return { payloads, images };
}

function payloadOf(frame) {
  const r = payloadsOf(frame);
  return { payload: r.payloads[0], images: r.images };
}

async function toolsPage() {
  let page = figma.root.children.find((p) => p.name === '_tools');
  if (!page) {
    page = figma.createPage();
    page.name = '_tools';
  }
  await page.loadAsync();
  return page;
}

async function registry() {
  const page = await toolsPage();
  let node = page.children.find((n) => n.name === REGISTRY && n.type === 'TEXT');
  if (!node) {
    await figma.loadFontAsync({ family: 'Inter', style: 'Regular' });
    node = figma.createText();
    node.name = REGISTRY;
    node.characters = '{}';
    node.x = -2000;
    page.appendChild(node);
  }
  return { node, data: JSON.parse(node.characters || '{}') };
}

async function saveRegistry(reg) {
  await figma.loadFontAsync({ family: 'Inter', style: 'Regular' });
  reg.node.characters = JSON.stringify(reg.data);
}

// ---- paints ----

let VARS = {};
async function loadVars() {
  VARS = {};
  for (const v of await figma.variables.getLocalVariablesAsync('COLOR')) VARS[v.name] = v;
}

function rgb(hex) {
  const n = parseInt(hex, 16);
  return { r: ((n >> 16) & 255) / 255, g: ((n >> 8) & 255) / 255, b: (n & 255) / 255 };
}

function solid(p) {
  const opacity = p.a == null ? 1 : p.a;
  let paint = { type: 'SOLID', color: rgb(p.c), opacity };
  // A paint bound to a variable takes the variable's alpha and no opacity of its own, so a colour seen through (a
  // tint of a token at a share of it) is written as the colour it is, and only a whole one is bound.
  const v = p.v && opacity >= 0.999 ? VARS[p.v] : null;
  if (v) paint = figma.variables.setBoundVariableForPaint(paint, 'color', v);
  return paint;
}

function invert(m) {
  const a = m[0][0], b = m[0][1], c = m[0][2], d = m[1][0], e = m[1][1], f = m[1][2];
  const det = a * e - b * d || 1e-9;
  return [
    [e / det, -b / det, (b * f - c * e) / det],
    [-d / det, a / det, (c * d - a * f) / det],
  ];
}

function gradient(g, w, h) {
  const stops = g.colors.map((p, i) => {
    const c = rgb(p.c);
    return { position: Math.max(0, Math.min(1, g.stops[i])), color: { r: c.r, g: c.g, b: c.b, a: p.ta != null ? p.ta : p.a == null ? 1 : p.a } };
  });
  if (g.k === 'linear') {
    const p1 = [(g.from[0] + 1) / 2, (g.from[1] + 1) / 2];
    const p2 = [(g.to[0] + 1) / 2, (g.to[1] + 1) / 2];
    const dx = p2[0] - p1[0], dy = p2[1] - p1[1];
    const px = (-dy * h) / (w || 1), py = (dx * w) / (h || 1);
    const m = [
      [dx, px, p1[0] - 0.5 * px],
      [dy, py, p1[1] - 0.5 * py],
    ];
    return { type: 'GRADIENT_LINEAR', gradientStops: stops, gradientTransform: invert(m) };
  }
  const c = g.center || [0, 0];
  const cx = (c[0] + 1) / 2, cy = (c[1] + 1) / 2;
  const r = (g.radius || 0.5) * Math.min(w, h);
  const rx = r / (w || 1), ry = r / (h || 1);
  const m = [
    [2 * rx, 0, cx - rx],
    [0, 2 * ry, cy - ry],
  ];
  return { type: g.k === 'sweep' ? 'GRADIENT_ANGULAR' : 'GRADIENT_RADIAL', gradientStops: stops, gradientTransform: invert(m) };
}

function effects(s) {
  const out = [];
  for (const f of s.fx || []) {
    const c = rgb(f.c.c);
    out.push({ type: 'DROP_SHADOW', color: { r: c.r, g: c.g, b: c.b, a: f.c.ta != null ? f.c.ta : f.c.a == null ? 1 : f.c.a }, offset: { x: f.x || 0, y: f.y || 0 }, radius: f.blur || 0, spread: f.spread || 0, visible: true, blendMode: 'NORMAL', showShadowBehindNode: false });
  }
  if (s.blur) out.push({ type: 'LAYER_BLUR', radius: s.blur, visible: true });
  if (s.bg) out.push({ type: 'BACKGROUND_BLUR', radius: s.bg, visible: true });
  return out;
}

function shapeProps(node, s) {
  if ('fills' in node) {
    if (s.fill && (s.fill.a > 0 || s.fill.ta > 0)) node.fills = [solid(s.fill)];
    else if (s.grad) node.fills = [gradient(s.grad, s.w, s.h)];
    else node.fills = [];
  }
  if (!s.stroke && 'strokes' in node) node.strokes = [];
  if (s.stroke && 'strokes' in node) {
    node.strokes = [solid(s.stroke)];
    node.strokeAlign = s.align === 'in' ? 'INSIDE' : s.align === 'out' ? 'OUTSIDE' : 'CENTER';
    if (Array.isArray(s.sw)) {
      if ('strokeTopWeight' in node) {
        node.strokeTopWeight = s.sw[0];
        node.strokeRightWeight = s.sw[1];
        node.strokeBottomWeight = s.sw[2];
        node.strokeLeftWeight = s.sw[3];
      } else node.strokeWeight = Math.max.apply(null, s.sw);
    } else node.strokeWeight = s.sw || 1;
    if (s.cap === 'round' && 'strokeCap' in node) node.strokeCap = 'ROUND';
    if (s.join === 'round' && 'strokeJoin' in node) node.strokeJoin = 'ROUND';
  }
  if (s.r != null && 'cornerRadius' in node) {
    if (Array.isArray(s.r)) {
      node.topLeftRadius = s.r[0];
      node.topRightRadius = s.r[1];
      node.bottomRightRadius = s.r[2];
      node.bottomLeftRadius = s.r[3];
    } else node.cornerRadius = s.r;
    if (s.smooth) node.cornerSmoothing = s.smooth;
  }
  if (s.oval && node.type === 'FRAME') node.cornerRadius = Math.min(s.w, s.h) / 2;
  const fx = effects(s);
  if (fx.length && 'effects' in node) node.effects = fx;
  if (s.o != null) node.opacity = s.o;
}

// ---- text ----

const LOADED = {};
async function font(family, style) {
  const key = family + '|' + style;
  if (LOADED[key] !== undefined) return LOADED[key];
  try {
    await figma.loadFontAsync({ family, style });
    LOADED[key] = { family, style };
  } catch (e) {
    const fallback = { family: 'Inter', style: style.indexOf('Bold') >= 0 ? 'Bold' : 'Regular' };
    await figma.loadFontAsync(fallback);
    LOADED[key] = fallback;
  }
  return LOADED[key];
}

async function text(s) {
  if (!s.s) return null;
  const t = figma.createText();
  const first = await font(s.st[0].f, s.st[0].s);
  for (const st of s.st) st.font = await font(st.f, st.s);
  t.fontName = first;
  t.characters = s.s;
  for (const run of s.runs) {
    const a = run[0], b = run[1], st = s.st[run[2]];
    if (b <= a) continue;
    let fn = st.font;
    // A weight between the named ones (Glacier's 450, 550) is the variable font's own axis.
    if (st.wt && st.wt % 100 !== 0 && fn.family === 'Inter') {
      try {
        const v = { family: fn.family, style: fn.style, variationSettings: { wght: st.wt } };
        await figma.loadFontAsync(v);
        fn = v;
      } catch (e) {}
    }
    t.setRangeFontName(a, b, fn);
    t.setRangeFontSize(a, b, st.z);
    t.setRangeFills(a, b, [solid(st.c)]);
    t.setRangeLetterSpacing(a, b, { unit: 'PIXELS', value: st.ls || 0 });
    t.setRangeLineHeight(a, b, st.lh ? { unit: 'PIXELS', value: st.lh } : { unit: 'AUTO' });
    if (st.d) t.setRangeTextDecoration(a, b, st.d === 's' ? 'STRIKETHROUGH' : 'UNDERLINE');
  }
  t.textAlignHorizontal = { l: 'LEFT', c: 'CENTER', r: 'RIGHT', j: 'JUSTIFIED' }[s.al] || 'LEFT';
  t.name = s.n || s.s.slice(0, 48);
  return t;
}

function placeText(t, s) {
  if (s.hard) {
    // The app's own line breaks are in the text: it never wraps of itself, and stands where the app aligned it.
    t.textAutoResize = 'WIDTH_AND_HEIGHT';
    const w = t.width;
    t.x = s.al === 'c' ? s.x + (s.w - w) / 2 : s.al === 'r' ? s.x + s.w - w : s.x;
    t.y = s.y;
    return;
  }
  // Figma's Inter (3.x) sets letters up to a percent wider than the app's Inter 4, and figures about 3.5% wider (its
  // default figures are the tabular ones). A line the app laid out as one stays one line, as wide as Figma needs,
  // anchored where the app aligned it; a paragraph keeps the app's width and a little more, so it breaks where the
  // app's does; a line the app cut short with an ellipsis keeps its width and is cut the same way.
  const oneLine = (s.lines || 1) <= 1;
  if (oneLine && !s.el) {
    t.textAutoResize = 'WIDTH_AND_HEIGHT';
    const w = t.width;
    t.x = s.al === 'c' ? s.x + (s.w - w) / 2 : s.al === 'r' ? s.x + s.w - w : s.x;
    t.y = s.y;
    return;
  }
  const slack = Math.max(2, s.w * 0.015);
  t.textAutoResize = 'HEIGHT';
  t.resize(Math.max(1, s.w + slack), Math.max(1, s.h));
  t.textAutoResize = 'HEIGHT';
  if (s.el) {
    t.maxLines = s.ml || 1;
    t.textTruncation = 'ENDING';
  }
  t.x = s.x - (s.al === 'c' ? slack / 2 : s.al === 'r' ? slack : 0);
  t.y = s.y;
}

// ---- icons ----

let ICONS = {};

function iconSvg(def) {
  const vb = def.vb || 24;
  const parts = ['<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 ' + vb + ' ' + vb + '">'];
  for (const d of def.washed || []) parts.push('<path id="wash" d="' + d + '" fill="#000000" fill-opacity="' + (def.washA == null ? 0.33 : def.washA) + '"' + (def.evenOdd ? ' fill-rule="evenodd"' : '') + '/>');
  for (const d of def.fills || []) parts.push('<path id="fill" d="' + d + '" fill="#000000"/>');
  for (const d of def.strokes || []) parts.push('<path id="stroke" d="' + d + '" fill="none" stroke="#000000" stroke-width="' + (2 * vb) / 24 + '" stroke-linecap="round" stroke-linejoin="round"/>');
  parts.push('</svg>');
  return parts.join('');
}

function recolor(inst, s) {
  // The component's layers are named for what they are (iconSvg): the outline's stroke, a filled outline, and the
  // wash inside, a share of the colour.
  const paint = solid(s.color);
  const base = s.color.ta != null ? s.color.ta : paint.opacity == null ? 1 : paint.opacity;
  for (const v of inst.findAll((n) => n.type === 'VECTOR' || n.type === 'BOOLEAN_OPERATION')) {
    if (v.name === 'stroke') {
      v.strokes = [paint];
      v.strokeWeight = s.sw;
    } else if (v.name === 'wash') {
      v.fills = [solid({ c: s.color.c, a: base * (s.washA == null ? 0.33 : s.washA) })];
    } else {
      v.fills = [paint];
    }
  }
}

const COMPS = {};
async function icon(s) {
  const id = ICONS[s.key];
  if (id && COMPS[id] === undefined) COMPS[id] = await figma.getNodeByIdAsync(id);
  const comp = id ? COMPS[id] : null;
  let node;
  if (comp && comp.type === 'COMPONENT') {
    node = comp.createInstance();
    node.resize(Math.max(0.01, s.w), Math.max(0.01, s.h));
  } else {
    node = figma.createFrame();
    node.fills = [];
    node.resize(Math.max(0.01, s.w), Math.max(0.01, s.h));
  }
  recolor(node, s);
  node.name = 'icon/' + s.name;
  return node;
}

// ---- screens ----

let IMAGES = {};
const ERRORS = [];

async function build(s, parent) {
  let node = null;
  try {
    if (s.t === 'g') {
      node = figma.createFrame();
      node.fills = [];
      parent.appendChild(node);
      node.resize(Math.max(0.01, s.w), Math.max(0.01, s.h));
      node.clipsContent = !!s.clip;
    } else if (s.t === 'r') {
      node = s.oval ? figma.createEllipse() : figma.createRectangle();
      parent.appendChild(node);
      node.resize(Math.max(0.01, s.w), Math.max(0.01, s.h));
    } else if (s.t === 'x') {
      node = await text(s);
      if (!node) return null;
      parent.appendChild(node);
      placeText(node, s);
    } else if (s.t === 'icon') {
      node = await icon(s);
      parent.appendChild(node);
    } else if (s.t === 'p') {
      node = figma.createVector();
      parent.appendChild(node);
      node.vectorPaths = [{ windingRule: s.evenOdd ? 'EVENODD' : 'NONZERO', data: s.d }];
    } else if (s.t === 'img') {
      node = figma.createRectangle();
      parent.appendChild(node);
      node.resize(Math.max(0.01, s.w), Math.max(0.01, s.h));
      const hash = IMAGES[s.img];
      node.fills = hash ? [{ type: 'IMAGE', imageHash: hash, scaleMode: 'FILL' }] : [];
      node.name = 'image';
    } else return null;
    if (s.t !== 'x') {
      node.x = s.x;
      node.y = s.y;
    }
    if (s.t !== 'x' && s.t !== 'icon' && s.t !== 'img') shapeProps(node, s);
    if (s.t === 'icon' && s.o != null) node.opacity = s.o;
    if (s.n && s.t !== 'x' && s.t !== 'icon') node.name = s.n;
    else if (!s.n && s.t === 'r') node.name = s.oval ? 'circle' : 'box';
    else if (!s.n && s.t === 'p') node.name = 'shape';
    if (s.c) for (const k of s.c) await build(k, node);
  } catch (e) {
    ERRORS.push((s.n || s.t) + ': ' + String(e).slice(0, 160));
  }
  return node;
}

const BANDS = ['phone', 'unfolded', 'desktop'];
const BAND_LABEL = { phone: 'Phone', unfolded: 'Unfolded', desktop: 'Desktop' };

async function bandTop(page, size) {
  const label = '\u00a7 ' + BAND_LABEL[size];
  let node = page.children.find((n) => n.type === 'TEXT' && n.name === label);
  if (node) return node.y + 120;
  let bottom = -200;
  for (const n of page.children) bottom = Math.max(bottom, n.y + n.height);
  await figma.loadFontAsync({ family: 'Inter', style: 'Bold' });
  node = figma.createText();
  node.fontName = { family: 'Inter', style: 'Bold' };
  node.fontSize = 64;
  node.characters = BAND_LABEL[size];
  node.name = label;
  node.x = 0;
  node.y = bottom + 400;
  page.appendChild(node);
  return node.y + 120;
}

const ROW = { phone: 8200, unfolded: 9000, desktop: 14500 };

async function placeScreen(page, frame, p) {
  const top = await bandTop(page, p.size);
  const end = nextBand(page, top);
  const inBand = page.children.filter((n) => n.id !== frame.id && n.type === 'FRAME' && n.y >= top - 1 && n.y < end);
  const twin = inBand.find((n) => n.name === p.name + ' \u00b7 ' + (p.theme === 'light' ? 'dark' : 'light'));
  if (twin) {
    frame.x = twin.x;
    if (p.theme === 'dark') frame.y = twin.y + twin.height + 120;
    else {
      frame.y = twin.y;
      twin.y = frame.y + frame.height + 120;
    }
    return;
  }
  if (!inBand.length) {
    frame.x = 0;
    frame.y = top;
    return;
  }
  // The row last begun: the frames whose tops are the highest-placed row's lowest top.
  const rowTop = Math.max.apply(null, inBand.map((n) => n.y).filter((y) => inBand.some((m) => Math.abs(m.y - y) < 1 && m.name.slice(-6) === '\u00b7 light') || true));
  const lightTops = inBand.filter((n) => n.name.slice(-5) === 'light').map((n) => n.y);
  const lastTop = lightTops.length ? Math.max.apply(null, lightTops) : rowTop;
  const row = inBand.filter((n) => n.y >= lastTop - 1);
  const right = Math.max.apply(null, row.map((n) => n.x + n.width)) + 120;
  if (right + frame.width <= (args.row || ROW[p.size])) {
    frame.x = right;
    frame.y = lastTop;
  } else {
    frame.x = 0;
    frame.y = Math.max.apply(null, inBand.map((n) => n.y + n.height)) + 280;
  }
}

function nextBand(page, top) {
  let end = Infinity;
  for (const l of page.children) if (l.type === 'TEXT' && l.name.indexOf('\u00a7 ') === 0 && l.y > top) end = Math.min(end, l.y);
  return end;
}

async function setMode(frame, theme) {
  const cols = await figma.variables.getLocalVariableCollectionsAsync();
  const col = cols.find((c) => c.name === COLLECTION);
  if (!col) return;
  const mode = col.modes.find((m) => m.name.toLowerCase() === theme);
  if (mode) frame.setExplicitVariableModeForCollection(col, mode.modeId);
}

async function importedIds(names) {
  // Uploads found by their file's name on the import page: for one whose upload answered too late to say its id.
  const page = figma.root.children.find((p) => p.name === '_import');
  if (!page) return [];
  await page.loadAsync();
  return page.children.filter((n) => names.indexOf(n.name) >= 0).map((n) => n.id);
}

async function opBuild(ids) {
  await loadVars();
  const reg = await registry();
  ICONS = reg.data.icons || {};
  const built = [];
  const loaded = [];
  for (const id of ids) {
    const imported = await figma.getNodeByIdAsync(id);
    if (!imported) {
      ERRORS.push('missing ' + id);
      continue;
    }
    loaded.push(Object.assign({ imported }, payloadsOf(imported)));
  }
  if (!loaded.length || !loaded[0].payloads.length) return { built, errors: ERRORS };
  const pageName = loaded[0].payloads[0].page;
  let page = figma.root.children.find((p) => p.name === pageName);
  if (!page) {
    page = figma.createPage();
    page.name = pageName;
  }
  await figma.setCurrentPageAsync(page);
  for (const l of loaded) {
    IMAGES = l.images;
    for (const p of l.payloads) {
      if (p.page !== pageName) {
        ERRORS.push(p.key + ' belongs on ' + p.page);
        continue;
      }
      const title = p.name + ' \u00b7 ' + p.theme;
      const old = page.children.find((n) => n.name === title && n.type === 'FRAME' && n.y >= 0 && sizeAt(page, n) === p.size);
      let frame;
      if (old) {
        // Built again into the same frame, so a link to it stays good.
        for (const k of old.children.slice()) k.remove();
        old.resize(p.root.w, p.root.h);
        for (const k of p.root.c || []) await build(k, old);
        frame = old;
      } else {
        frame = await build(p.root, page);
        if (!frame) continue;
        if (frame.type !== 'FRAME') {
          // A screen that is one thing alone (a picture, a box) still gets a frame of its own.
          const wrap = figma.createFrame();
          wrap.resize(p.root.w, p.root.h);
          page.appendChild(wrap);
          wrap.appendChild(frame);
          frame = wrap;
        }
        await placeScreen(page, frame, p);
      }
      frame.name = title;
      frame.clipsContent = true;
      frame.fills = p.root.fill ? [solid(p.root.fill)] : [solid({ c: p.theme === 'dark' ? '040404' : 'FDFDFD', a: 1, v: 'App/paper' })];
      await setMode(frame, p.theme);
      built.push({ key: p.key, size: p.size, id: frame.id });
    }
    l.imported.remove();
  }
  // Links to the frames, a line a screen, for whoever is waiting on them.
  const url = (id) => 'https://www.figma.com/design/' + (args.file || '') + '/Uplink-App-Screens-Kit?node-id=' + id.replace(':', '-');
  const byName = {};
  for (const b of built) {
    const m = b.key.match(/^(.*)-(light|dark)$/);
    (byName[m[1]] = byName[m[1]] || {})[m[2]] = b.id;
  }
  const md = Object.keys(byName).map((n) => '- ' + n + ': ' + ['light', 'dark'].filter((t) => byName[n][t]).map((t) => '[' + t + '](' + url(byName[n][t]) + ')').join(' \u00b7 '));
  return { page: page.name, size: built.length ? built[0].size : null, count: built.length, md: md.join('\n'), errors: ERRORS.slice(0, 30), errorCount: ERRORS.length };
}

function sizeAt(page, n) {
  let best = null;
  for (const l of page.children) {
    if (l.type !== 'TEXT' || l.name.indexOf('\u00a7 ') !== 0) continue;
    if (l.y <= n.y && (!best || l.y > best.y)) best = l;
  }
  return best ? best.name.slice(2).toLowerCase() : 'phone';
}

async function opVars(id) {
  const imported = await figma.getNodeByIdAsync(id);
  const p = payloadOf(imported).payload;
  const cols = await figma.variables.getLocalVariableCollectionsAsync();
  let col = cols.find((c) => c.name === COLLECTION);
  if (!col) col = figma.variables.createVariableCollection(COLLECTION);
  let light = col.modes.find((m) => m.name === 'Light');
  if (!light) {
    col.renameMode(col.modes[0].modeId, 'Light');
    light = col.modes[0];
  }
  let dark = col.modes.find((m) => m.name === 'Dark');
  if (!dark) dark = { modeId: col.addMode('Dark') };
  const existing = {};
  for (const v of await figma.variables.getLocalVariablesAsync('COLOR')) if (v.variableCollectionId === col.id) existing[v.name] = v;
  const rgba = (hex) => {
    const a = parseInt(hex.slice(1, 3), 16) / 255;
    const c = rgb(hex.slice(3));
    return { r: c.r, g: c.g, b: c.b, a };
  };
  let made = 0;
  for (const name of Object.keys(p.colors)) {
    const t = p.colors[name];
    let v = existing[name];
    if (!v) {
      v = figma.variables.createVariable(name, col, 'COLOR');
      made++;
    }
    v.scopes = ['FRAME_FILL', 'SHAPE_FILL', 'TEXT_FILL', 'STROKE_COLOR', 'EFFECT_COLOR'];
    v.setValueForMode(light.modeId, rgba(t.light));
    v.setValueForMode(dark.modeId, rgba(t.dark));
    if (t.css) v.setVariableCodeSyntax('WEB', 'var(--' + t.css + ')');
  }
  let numbers = 0;
  for (const name of Object.keys(p.lengths || {})) {
    const t = p.lengths[name];
    let v = (await figma.variables.getLocalVariablesAsync('FLOAT')).find((x) => x.name === name && x.variableCollectionId === col.id);
    if (!v) {
      v = figma.variables.createVariable(name, col, 'FLOAT');
      numbers++;
    }
    v.scopes = t.scopes;
    v.setValueForMode(light.modeId, t.v);
    v.setValueForMode(dark.modeId, t.v);
    if (t.css) v.setVariableCodeSyntax('WEB', 'var(--' + t.css + ')');
  }
  imported.remove();
  return { collection: col.id, modes: col.modes.map((m) => m.name), made, numbers, total: Object.keys(p.colors).length };
}

async function opIcons(id) {
  await loadVars();
  const imported = await figma.getNodeByIdAsync(id);
  const p = payloadOf(imported).payload;
  imported.remove();
  const reg = await registry();
  const icons = reg.data.icons || {};
  let page = figma.root.children.find((x) => x.name === 'Icons');
  if (!page) {
    page = figma.createPage();
    page.name = 'Icons';
  }
  await figma.setCurrentPageAsync(page);
  const keys = Object.keys(p.icons).sort();
  let made = 0;
  let col = 0;
  let row = 0;
  if (!args.force) for (const n of page.children) row = Math.max(row, Math.ceil((n.y + n.height) / 72));
  for (const key of keys) {
    const had = icons[key] ? await figma.getNodeByIdAsync(icons[key]) : null;
    if (had && !args.force) continue;
    if (had) had.remove();
    const def = p.icons[key];
    const frame = figma.createNodeFromSvg(iconSvg(def));
    for (const k of frame.findAll(() => true)) if ('constraints' in k) k.constraints = { horizontal: 'SCALE', vertical: 'SCALE' };
    const comp = figma.createComponentFromNode(frame);
    comp.name = 'Icon/' + key.replace(':plain', ' (outline)');
    comp.fills = [];
    comp.clipsContent = false;
    comp.description = 'Lucide "' + def.name + '" as the app draws it: an outline at 2/24 of its size, round ends and joins, and inside it the wash, a third of the colour.';
    comp.x = col * 72;
    comp.y = row * 72;
    col++;
    if (col >= 24) {
      col = 0;
      row++;
    }
    icons[key] = comp.id;
    made++;
  }
  reg.data.icons = icons;
  await saveRegistry(reg);
  return { made, total: keys.length };
}

// ---- the Foundations page: every colour token as a swatch, in a light board and a dark one, and the lengths ----

async function opFoundations() {
  await loadVars();
  let page = figma.root.children.find((x) => x.name === 'Foundations');
  if (!page) {
    page = figma.createPage();
    page.name = 'Foundations';
  }
  await figma.setCurrentPageAsync(page);
  for (const k of page.children.slice()) k.remove();
  await figma.loadFontAsync({ family: 'Inter', style: 'Regular' });
  await figma.loadFontAsync({ family: 'Inter', style: 'Semi Bold' });
  await figma.loadFontAsync({ family: 'Inter', style: 'Bold' });
  const cols = await figma.variables.getLocalVariableCollectionsAsync();
  const col = cols.find((c) => c.name === COLLECTION);
  const label = (parent, chars, size, style, colorVar) => {
    const t = figma.createText();
    t.fontName = { family: 'Inter', style: style };
    t.fontSize = size;
    t.characters = chars;
    t.fills = [solid({ c: '0D0D0D', a: 1, v: colorVar || 'App/ink' })];
    parent.appendChild(t);
    return t;
  };
  const title = label(page, 'Foundations', 72, 'Bold');
  title.x = 0;
  title.y = -260;
  const sub = label(page, 'The app\'s design tokens (packages/glacier/assets/css/tokens.css, assets/css/app.css) as variables in the "' + COLLECTION + '" collection, Light and Dark. Every frame in this file is bound to them.', 20, 'Regular', 'App/ink-3');
  sub.x = 0;
  sub.y = -160;
  const groups = {};
  for (const name of Object.keys(VARS).sort((a, b) => a.localeCompare(b, 'en', { numeric: true }))) {
    const parts = name.split('/');
    const g = parts.length === 3 ? parts[0] + ' / ' + parts[1] : parts[0];
    (groups[g] = groups[g] || []).push(name);
  }
  const order = Object.keys(groups).sort((a, b) => (a.indexOf(' / ') >= 0) - (b.indexOf(' / ') >= 0) || a.localeCompare(b));
  const made = [];
  for (const [mi, mode] of ['Light', 'Dark'].entries()) {
    const board = figma.createAutoLayout('VERTICAL', { name: 'Colour \u00b7 ' + mode, itemSpacing: 40 });
    board.paddingTop = board.paddingBottom = board.paddingLeft = board.paddingRight = 64;
    board.fills = [solid({ c: 'FDFDFD', a: 1, v: 'App/paper' })];
    board.cornerRadius = 32;
    page.appendChild(board);
    const m = col.modes.find((x) => x.name === mode);
    if (m) board.setExplicitVariableModeForCollection(col, m.modeId);
    label(board, 'Colour \u00b7 ' + mode, 40, 'Bold');
    for (const g of order) {
      const sec = figma.createAutoLayout('VERTICAL', { name: g, itemSpacing: 16 });
      sec.fills = [];
      board.appendChild(sec);
      label(sec, g, 22, 'Semi Bold');
      const grid = figma.createAutoLayout('HORIZONTAL', { name: 'swatches', itemSpacing: 16, counterAxisSpacing: 16 });
      grid.layoutWrap = 'WRAP';
      grid.fills = [];
      sec.appendChild(grid);
      grid.resize(1180, 10);
      grid.primaryAxisSizingMode = 'FIXED';
      grid.counterAxisSizingMode = 'AUTO';
      for (const name of groups[g]) {
        const card = figma.createAutoLayout('VERTICAL', { name: name, itemSpacing: 8 });
        card.fills = [];
        grid.appendChild(card);
        const sw = figma.createRectangle();
        sw.resize(130, 72);
        sw.cornerRadius = 12;
        sw.fills = [solid({ c: '000000', a: 1, v: name })];
        sw.strokes = [solid({ c: 'E6E6E6', a: 1, v: 'App/rule' })];
        sw.strokeWeight = 1;
        card.appendChild(sw);
        const n = label(card, name.split('/').slice(-1)[0], 13, 'Semi Bold');
        n.resize(130, n.height);
        n.textAutoResize = 'HEIGHT';
        const css = VARS[name].codeSyntax && VARS[name].codeSyntax.WEB;
        if (css) {
          const c = label(card, css.replace('var(', '').replace(')', ''), 10, 'Regular', 'App/ink-3');
          c.resize(130, c.height);
          c.textAutoResize = 'HEIGHT';
        }
      }
    }
    board.x = mi * 1400;
    board.y = 0;
    made.push(board.id);
  }
  // Lengths: spacing and radius, as the phone has them.
  const nums = (await figma.variables.getLocalVariablesAsync('FLOAT')).sort((a, b) => a.name.localeCompare(b.name, 'en', { numeric: true }));
  const lens = figma.createAutoLayout('VERTICAL', { name: 'Spacing & radius', itemSpacing: 20 });
  lens.paddingTop = lens.paddingBottom = lens.paddingLeft = lens.paddingRight = 64;
  lens.fills = [solid({ c: 'FDFDFD', a: 1, v: 'App/paper' })];
  lens.cornerRadius = 32;
  page.appendChild(lens);
  label(lens, 'Spacing & radius', 40, 'Bold');
  const modeId = col.modes[0].modeId;
  for (const v of nums) {
    const value = v.valuesByMode[modeId];
    const row = figma.createAutoLayout('HORIZONTAL', { name: v.name, itemSpacing: 24, counterAxisAlignItems: 'CENTER' });
    row.fills = [];
    lens.appendChild(row);
    const n = label(row, v.name + '  ' + Math.round(value * 100) / 100, 14, 'Semi Bold');
    n.resize(220, n.height);
    n.textAutoResize = 'HEIGHT';
    const shape = figma.createRectangle();
    if (v.name.indexOf('Radius') === 0) {
      shape.resize(72, 72);
      shape.cornerRadius = Math.min(36, value);
      shape.setBoundVariable('topLeftRadius', v);
      shape.setBoundVariable('topRightRadius', v);
      shape.setBoundVariable('bottomLeftRadius', v);
      shape.setBoundVariable('bottomRightRadius', v);
      shape.fills = [solid({ c: 'F0F0F0', a: 1, v: 'App/paper-3' })];
    } else {
      shape.resize(Math.max(1, value), 24);
      shape.setBoundVariable('width', v);
      shape.fills = [solid({ c: '0D0D0D', a: 1, v: 'App/accent' })];
    }
    row.appendChild(shape);
  }
  lens.x = 2800;
  lens.y = 0;
  made.push(lens.id);
  return { page: page.id, made };
}

// ---- the Components page: each of the app's recurring widgets a component set, grouped, with a dark preview ----

async function opKit(ids) {
  await loadVars();
  const reg = await registry();
  ICONS = reg.data.icons || {};
  let page = figma.root.children.find((x) => x.name === 'Components');
  if (!page) {
    page = figma.createPage();
    page.name = 'Components';
  }
  await figma.setCurrentPageAsync(page);
  await figma.loadFontAsync({ family: 'Inter', style: 'Bold' });
  await figma.loadFontAsync({ family: 'Inter', style: 'Regular' });
  const cols = await figma.variables.getLocalVariableCollectionsAsync();
  const col = cols.find((c) => c.name === COLLECTION);
  const darkMode = col && col.modes.find((m) => m.name === 'Dark');
  const made = [];
  for (const id of ids) {
    const imported = await figma.getNodeByIdAsync(id);
    if (!imported) continue;
    const got = payloadsOf(imported);
    IMAGES = got.images;
    for (const p of got.payloads) {
      const title = p.group + ' / ' + p.name;
      const old = page.children.find((n) => n.type === 'SECTION' && n.name === title);
      const at = old ? { x: old.x, y: old.y } : null;
      if (old) old.remove();
      const comps = [];
      for (const v of p.variants) {
        let node = await build(v.root, page);
        if (!node) continue;
        if (node.type !== 'FRAME') {
          const wrap = figma.createFrame();
          wrap.fills = [];
          wrap.clipsContent = false;
          wrap.resize(Math.max(1, v.root.w), Math.max(1, v.root.h));
          page.appendChild(wrap);
          wrap.appendChild(node);
          node.x = 0;
          node.y = 0;
          node = wrap;
        }
        const comp = figma.createComponentFromNode(node);
        comp.name = 'Variant=' + v.label;
        comp.description = 'The app\'s ' + p.name + ', as drawn in the screen "' + v.src + '" (' + v.uses + ' like it across the screens).';
        comps.push(comp);
      }
      if (!comps.length) continue;
      const set = figma.combineAsVariants(comps, page);
      set.name = p.name;
      set.description = 'The app\'s ' + p.name + ' widget, as the screens draw it: each variant a look it takes somewhere (tool/figma/README.md). Bound to the token variables, so it follows Light and Dark.';
      // Variants side by side, wrapping into rows.
      let x = 40, y = 40, rowH = 0;
      const maxW = Math.max(1200, Math.max.apply(null, comps.map((c) => c.width)) + 80);
      for (const c of comps) {
        if (x > 40 && x + c.width > maxW) {
          x = 40;
          y += rowH + 40;
          rowH = 0;
        }
        c.x = x;
        c.y = y;
        x += c.width + 40;
        rowH = Math.max(rowH, c.height);
      }
      set.resizeWithoutConstraints(Math.max.apply(null, comps.map((c) => c.x + c.width)) + 40, y + rowH + 40);
      set.fills = [solid({ c: 'FDFDFD', a: 1, v: 'App/paper' })];
      set.strokes = [{ type: 'SOLID', color: { r: 0.59, g: 0.27, b: 1 } }];
      set.dashPattern = [6, 4];
      set.cornerRadius = 16;
      // The same variants in the dark.
      const dark = figma.createFrame();
      dark.name = p.name + ' \u00b7 dark';
      dark.fills = [solid({ c: '040404', a: 1, v: 'App/paper' })];
      dark.cornerRadius = 16;
      dark.resize(set.width, set.height);
      for (const c of comps) {
        const inst = c.createInstance();
        dark.appendChild(inst);
        inst.x = c.x;
        inst.y = c.y;
      }
      if (darkMode) dark.setExplicitVariableModeForCollection(col, darkMode.modeId);
      const section = figma.createSection();
      section.name = title;
      page.appendChild(section);
      section.appendChild(set);
      section.appendChild(dark);
      set.x = 60;
      set.y = 100;
      dark.x = set.x + set.width + 60;
      dark.y = 100;
      section.resizeWithoutConstraints(dark.x + dark.width + 60, set.height + 160);
      if (at) {
        section.x = at.x;
        section.y = at.y;
      } else {
        let bottom = 0;
        for (const n of page.children) if (n.id !== section.id) bottom = Math.max(bottom, n.y + n.height + 120);
        section.x = 0;
        section.y = bottom;
      }
      made.push({ name: p.name, set: set.id, section: section.id, variants: comps.length });
    }
    imported.remove();
  }
  return { page: page.id, made, errors: ERRORS.slice(0, 20), errorCount: ERRORS.length };
}

// ---- the Cover: what the file is, and every screen frame by page and size, each name a link to its frame ----

async function opIndex(pages) {
  const cover = figma.root.children[0];
  await figma.setCurrentPageAsync(cover);
  for (const k of cover.children.slice()) k.remove();
  await figma.loadFontAsync({ family: 'Inter', style: 'Regular' });
  await figma.loadFontAsync({ family: 'Inter', style: 'Bold' });
  await figma.loadFontAsync({ family: 'Inter', style: 'Semi Bold' });
  const board = figma.createAutoLayout('VERTICAL', { name: 'Index', itemSpacing: 32 });
  board.paddingTop = board.paddingBottom = board.paddingLeft = board.paddingRight = 80;
  board.fills = [solid({ c: 'FDFDFD', a: 1, v: 'App/paper' })];
  cover.appendChild(board);
  const text = (parent, chars, size, style) => {
    const t = figma.createText();
    t.fontName = { family: 'Inter', style };
    t.fontSize = size;
    t.characters = chars;
    t.fills = [solid({ c: '0D0D0D', a: 1, v: 'App/ink' })];
    parent.appendChild(t);
    return t;
  };
  text(board, 'Uplink \u2014 App Screens & Kit', 72, 'Bold');
  const about = text(board, 'Every screen the app\'s tests draw, rebuilt from what the app paints (tool/figma/README.md): phone, unfolded (750 \u00d7 832) and desktop (1280 \u00d7 800), light and dark, bound to the token variables on Foundations, with the icons on Icons. Each name below opens its frame.', 22, 'Regular');
  about.resize(1600, about.height);
  about.textAutoResize = 'HEIGHT';
  let count = 0;
  for (const p of pages) {
    const page = figma.root.children.find((x) => x.id === p.id);
    if (!page) continue;
    const sec = figma.createAutoLayout('VERTICAL', { name: page.name, itemSpacing: 12 });
    sec.fills = [];
    board.appendChild(sec);
    text(sec, page.name, 36, 'Bold');
    for (const size of ['phone', 'unfolded', 'desktop']) {
      const frames = p.frames.filter((f) => f[2] === size);
      if (!frames.length) continue;
      text(sec, size === 'phone' ? 'Phone' : size === 'unfolded' ? 'Unfolded' : 'Desktop', 20, 'Semi Bold');
      const byName = {};
      for (const f of frames) (byName[f[0]] = byName[f[0]] || {})[f[1]] = f[3];
      const names = Object.keys(byName).sort((a, b) => a.localeCompare(b, 'en', { numeric: true }));
      let line = '';
      const links = [];
      for (const n of names) {
        for (const theme of ['light', 'dark']) {
          const id = byName[n][theme];
          if (!id) continue;
          const label = theme === 'light' ? n : 'dark';
          const start = line.length;
          line += label;
          links.push([start, line.length, id]);
          line += theme === 'light' && byName[n].dark ? ' / ' : '    ';
        }
      }
      const t = text(sec, line.trim(), 15, 'Regular');
      t.resize(1600, t.height);
      t.textAutoResize = 'HEIGHT';
      t.lineHeight = { unit: 'PIXELS', value: 26 };
      for (const l of links) {
        if (l[1] > t.characters.length) continue;
        t.setRangeHyperlink(l[0], l[1], { type: 'NODE', value: l[2] });
        t.setRangeTextDecoration(l[0], l[1], 'UNDERLINE');
        count++;
      }
    }
  }
  return { board: board.id, links: count };
}

async function opList() {
  // Every screen frame of every page: [name, theme, size, id], for the index.
  const out = [];
  for (const page of figma.root.children) {
    if (['Cover', 'Foundations', 'Icons', 'Components', '_tools', '_import'].indexOf(page.name) >= 0) continue;
    await page.loadAsync();
    const frames = [];
    for (const n of page.children) {
      if (n.type !== 'FRAME') continue;
      const m = n.name.match(/^(.*) \u00b7 (light|dark)$/);
      if (m) frames.push([m[1], m[2], sizeAt(page, n), n.id]);
    }
    out.push({ id: page.id, name: page.name, frames });
  }
  return out;
}

const op = args.op;
if (op === 'index') return await opIndex(await opList());
if (op === 'foundations') return await opFoundations();
if (op === 'kit') return await opKit((args.ids || []).concat(args.names ? await importedIds(args.names) : []));
if (op === 'build') return await opBuild((args.ids || []).concat(args.names ? await importedIds(args.names) : []));
if (op === 'clear') {
  const page = figma.root.children.find((p) => p.name === '_import');
  await page.loadAsync();
  const n = page.children.length;
  for (const k of page.children.slice()) k.remove();
  return { removed: n };
}
if (op === 'vars') return await opVars(args.id);
if (op === 'icons') return await opIcons(args.id);
return { error: 'unknown op ' + op };
