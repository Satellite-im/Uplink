// A stage: what the page's 3D pictures after the hero are both drawn on (the calls section's, ./calls.js, and the
// computer section's, ./pair.js). It is made as the hero's phone is (site-src/hero3d/main.js, which says how in
// full): two pictures share one camera. The things themselves are WebGL; what is on a screen of theirs is the app's
// own HTML, drawn by the kit in site/mock: a `.c3-screen` given its glass's matrix as a CSS transform. Over them,
// lines in an SVG, each through the stage's own space as the same camera sees it, and labels on the page.
//
// THE BOX the things are drawn in (.c3) is all of the section, behind its words, so that nothing of them is cut off
// where the words' column ends (Matt, 2026-11-28, of the calls section: "make it so the 3d goes behind the text on
// the left instead of getting clipped"). The stage (.c3-stage) is only where in that box they stand: the camera
// looks at its middle.
//
// A picture gives the stage three things (start): `place(small)`, which stands its things where they begin and
// answers with what the camera looks at and how much room it all takes; `frame(t, env)`, which moves them for the
// moment `t` before they are drawn; and `after(t, env)`, which draws what goes over them (lines, labels, the pieces
// of a page lifted off its glass) once the camera has them. Everything is a function of one clock, so any moment
// can be drawn by itself: the page's address holds it at a second (`?c3t=6.5` for the calls section), and a handle
// on window has seek(t) and play() for the console.
//
// ONE THING IN FRONT OF ANOTHER. HTML is always painted over the WebGL under it, so a thing that stands in front of
// another thing's screen would have that screen's page drawn across it (Matt, 2026-11-28, of the phone before the
// laptop in the computer section: "the laptops screen seems to overlap the phone"). So a stage may have more than
// one deck: each deck is a canvas and, over it, the screens of the things drawn on that canvas (.c3-gl and
// .c3-space, as many of each as there are decks, in the order they are painted: canvas, its screens, the next
// canvas, its screens). A thing is put on a deck by its three.js layer (the deck's number), and the decks are
// painted back to front: what is on a later deck is in front of everything on an earlier one, whatever of it is
// HTML. One scene, one camera; a renderer for each deck.
import { ACESFilmicToneMapping, Color, DoubleSide, Group, Mesh, MeshBasicMaterial, PerspectiveCamera, PlaneGeometry, PMREMGenerator, Scene, SRGBColorSpace, Vector3, WebGLRenderer } from 'three';
import { makeStudio } from '../hero3d/studio.js';

export const RAD = Math.PI / 180;
export const clamp01 = (x) => (x < 0 ? 0 : x > 1 ? 1 : x);
export const io = (x) => (x < 0.5 ? 4 * x * x * x : 1 - Math.pow(-2 * x + 2, 3) / 2);
export const outBack = (t, s = 1.25) => 1 + (s + 1) * Math.pow(t - 1, 3) + s * Math.pow(t - 1, 2);
export const inBack = (t, s = 1.15) => (s + 1) * t * t * t - s * t * t;
/** How far a lifted piece of data-z 1 stands off the glass, in the page's own pixels. */
export const GAP = 84;

/** How far out a piece is at `t`: 0 on the glass, 1 lifted. `sc` says when (out, held, back, home, in seconds);
 *  `r` is the piece's rank (1 the highest) and `j` its own small lag. The hero's (site-src/hero3d/main.js). */
export function lifted(sc, t, r, j) {
  if (t <= sc.out || t >= sc.home) return 0;
  if (t < sc.back) {
    // Leaving: the highest first, each past its place and back to it.
    const u = clamp01((t - sc.out - (1 - r) * 0.32 - j * 0.08) / (0.9 + 0.3 * r));
    return u <= 0 ? 0 : outBack(u);
  }
  // Drawn back in: a breath further out, then all of it at once, quickening, the nearest landing last.
  const u = clamp01((t - sc.back - (1 - r) * 0.14 - j * 0.04) / (0.42 + 0.26 * r));
  return u >= 1 ? 0 : 1 - inBack(u);
}

// --- matrices for CSS, as three's CSS3DRenderer writes them ------------------------------------------------------
const eps = (v) => (Math.abs(v) < 1e-10 ? 0 : v);
const camCSS = (m) => { const e = m.elements; return `matrix3d(${eps(e[0])},${eps(-e[1])},${eps(e[2])},${eps(e[3])},${eps(e[4])},${eps(-e[5])},${eps(e[6])},${eps(e[7])},${eps(e[8])},${eps(-e[9])},${eps(e[10])},${eps(e[11])},${eps(e[12])},${eps(-e[13])},${eps(e[14])},${eps(e[15])})`; };
const objCSS = (m) => { const e = m.elements; return `translate(-50%,-50%) matrix3d(${eps(e[0])},${eps(e[1])},${eps(e[2])},${eps(e[3])},${eps(-e[4])},${eps(-e[5])},${eps(-e[6])},${eps(-e[7])},${eps(e[8])},${eps(e[9])},${eps(e[10])},${eps(e[11])},${eps(e[12])},${eps(e[13])},${eps(e[14])},${eps(e[15])})`; };

const SVG = 'http://www.w3.org/2000/svg';

/** A stage in `host` (a .c3 box), its things standing where `stage` (a .c3-stage) is. `hold` names what in the
 *  page's address holds it at a moment, `flat` what there asks for it without WebGL, and `handle` what on window
 *  answers for it. */
export function makeStage({ stage, host, hold, flat, handle, fov = 22 }) {
  const canvases = [...host.querySelectorAll('.c3-gl')], cams = [...host.querySelectorAll('.c3-cam')];
  // The lines drawn over everything; and, where the stage has them, lines under its last deck (behind what is in front).
  const lines = host.querySelector('.c3-lines:not(.c3-lines--under)'), under = host.querySelector('.c3-lines--under');
  const still = matchMedia('(prefers-reduced-motion: reduce)');
  const query = new URLSearchParams(location.search);
  const held = query.get(hold);

  // --- the things, and a camera looking at them ------------------------------------------------------------------
  const scene = new Scene();
  const rig = new Group(); // turned before the camera
  const world = new Group(); // everything in it, moved so that what the camera looks at is the rig's middle
  rig.add(world);
  scene.add(rig);
  const camera = new PerspectiveCamera(fov, 1, 200, 40000);
  // A renderer for each deck, and the light each sees its things by (a renderer's own: it cannot be another's).
  const gls = [], lights = [];
  try {
    if (query.has(flat)) throw new Error('asked to go without WebGL');
    // The hero's studio, and one lamp more: its lamps are set for a phone standing up, and leave what lies flat
    // dark. A laptop's deck is black, with black keys; seen as low as this it mirrors what is behind and a little
    // above the stage, so a wide soft lamp stands there, and the deck and each key's top catch it.
    const studio = makeStudio();
    const back = new Mesh(new PlaneGeometry(16, 6.5), new MeshBasicMaterial({ color: new Color(0xdfe6ff).multiplyScalar(2.6), side: DoubleSide }));
    back.position.set(0.5, 5, -11.5);
    back.lookAt(0, 0, 0);
    studio.add(back);
    for (const canvas of canvases) {
      const gl = new WebGLRenderer({ canvas, alpha: true, antialias: true, powerPreference: 'high-performance' });
      gls.push(gl);
      gl.setClearColor(0x000000, 0);
      gl.outputColorSpace = SRGBColorSpace;
      gl.toneMapping = ACESFilmicToneMapping;
      gl.toneMappingExposure = 1.15;
      const pmrem = new PMREMGenerator(gl);
      lights.push(pmrem.fromScene(studio, 0.03).texture);
      pmrem.dispose();
    }
  } catch (_) {
    for (const gl of gls) gl.dispose();
    gls.length = lights.length = 0;
    host.classList.add('c3-flat'); // no WebGL: a screen stands in the air with a plain edge
  }
  const gl = gls[0] || null;
  host.classList.add('c3-live');

  // --- sizes, and where the things stand -------------------------------------------------------------------------
  const screens = {};
  let W = 1, H = 1, fovPx = 1, zoom = 1, stageW = 1, stageH = 1, cx = 0, cy = 0, small = false;
  let plan = null, camLast = '', run = null;
  const tags = {};
  for (const el of host.querySelectorAll('.c3-tag')) tags[el.dataset.tag] = { el, w: 0, h: 0, last: '', shown: -1 };
  function size() {
    W = host.clientWidth; H = host.clientHeight;
    const box = host.getBoundingClientRect(), on = stage.getBoundingClientRect();
    stageW = on.width; stageH = on.height;
    cx = on.left - box.left + on.width / 2;
    cy = on.top - box.top + on.height / 2;
    small = stageW < 520;
    // The camera looks at the stage's middle, which is not the box's: the box is all of the section and the stage
    // is at one side of it. So the box is drawn as a window on a wider view whose own middle that is (a view moved
    // across, not a camera turned: nothing leans for being off to the side), and the HTML is given the same.
    const fullW = 2 * Math.max(cx, W - cx), fullH = 2 * Math.max(cy, H - cy);
    camera.aspect = fullW / fullH;
    camera.setViewOffset(fullW, fullH, fullW / 2 - cx, fullH / 2 - cy, W, H);
    fovPx = fullH / 2 / Math.tan((camera.fov * RAD) / 2);
    for (const cam of cams) cam.style.transformOrigin = `${cx}px ${cy}px`;
    camLast = '';
    // No more dots than a wide section needs: the box is far larger than what is drawn in it.
    for (const g of gls) { g.setPixelRatio(Math.min(devicePixelRatio || 1, 2, Math.sqrt(6e6 / Math.max(1, W * H * gls.length)))); g.setSize(W, H, false); }
    lines.setAttribute('viewBox', `0 0 ${W} ${H}`);
    if (under) under.setAttribute('viewBox', `0 0 ${W} ${H}`);
    for (const t of Object.values(tags)) t.w = 0; // measured again when next placed
    plan = run.place(small);
    world.position.set(-plan.look[0], -plan.look[1], -plan.look[2]);
    zoom = Math.min(stageW / plan.span[0], stageH / plan.span[1]);
  }

  // --- what a picture is given to draw with ------------------------------------------------------------------------
  const v0 = new Vector3(), mid = new Vector3();
  const px = new Float32Array(160), py = new Float32Array(160);
  const api = {
    host, stage, lines, screens,
    get small() { return small; },
    get zoom() { return zoom; },
    get plan() { return plan; },
    /** How the box lies: its size, where in it the stage's middle is, and the camera's own numbers. */
    get view() { return { W, H, cx, cy, fovPx, zoom }; },
    one: (sel) => host.querySelector(sel),
    /** A shape among the lines: over everything, or (`behind`) under the stage's last deck, where it has such lines. */
    shape(tag, cls, behind = false) {
      const el = document.createElementNS(SVG, tag);
      if (cls) el.setAttribute('class', cls);
      (behind && under ? under : lines).append(el);
      return el;
    },
    /** Where a point of the stage's space (as the scene has it: `world` true where it is in the things' own) is on
     *  the page, in the box's pixels: written into `out` (x, y). */
    see(p, out = {}) {
      v0.copy(p).project(camera);
      out.x = (v0.x * 0.5 + 0.5) * W;
      out.y = (-v0.y * 0.5 + 0.5) * H;
      return out;
    },
    /** The scene's point for (x, y) of a screen's page, in its pixels from its top left; `lift` of them off the glass. */
    on(key, x, y, out, lift = 0) {
      const s = screens[key];
      return out.set(x - s.w / 2, s.h / 2 - y, lift).applyMatrix4(s.anchor.matrixWorld);
    },
    /** A line through the air from `a` to `b` (points of the scene), arched `rise` up at its middle, as `path`'s
     *  d: `n` points of it, each moved across the line by wave(s) pixels on the page (s is 0 at `a`, 1 at `b`).
     *  Answers with where its middle is on the page. */
    arc(path, a, b, rise, n, wave, out = {}) {
      mid.addVectors(a, b).multiplyScalar(0.5);
      mid.y += rise;
      for (let i = 0; i < n; i++) {
        const s = i / (n - 1), k = 1 - s;
        v0.set(k * k * a.x + 2 * k * s * mid.x + s * s * b.x, k * k * a.y + 2 * k * s * mid.y + s * s * b.y, k * k * a.z + 2 * k * s * mid.z + s * s * b.z).project(camera);
        px[i] = (v0.x * 0.5 + 0.5) * W;
        py[i] = (-v0.y * 0.5 + 0.5) * H;
      }
      let d = '';
      for (let i = 0; i < n; i++) {
        let x = px[i], y = py[i];
        if (wave) {
          const i0 = i ? i - 1 : 0, i1 = i < n - 1 ? i + 1 : i;
          const tx = px[i1] - px[i0], ty = py[i1] - py[i0], len = Math.hypot(tx, ty) || 1, o = wave(i / (n - 1));
          x += (-ty / len) * o;
          y += (tx / len) * o;
        }
        d += (i ? 'L' : 'M') + x.toFixed(1) + ' ' + y.toFixed(1);
      }
      path.setAttribute('d', d);
      const h = n >> 1;
      out.x = px[h]; out.y = py[h];
      return out;
    },
    /** Puts a label at (x, y) on the page, its middle there, `a` see-through (0 not there at all). */
    tag(name, x, y, a) {
      const t = tags[name];
      if (!t) return;
      if (a <= 0.004) { if (t.shown !== 0) { t.shown = 0; t.el.style.opacity = '0'; } return; }
      if (!t.w) { t.w = t.el.offsetWidth; t.h = t.el.offsetHeight; }
      const tx = Math.max(4, Math.min(W - t.w - 4, x - t.w / 2)), ty = Math.max(4, Math.min(H - t.h - 4, y - t.h / 2));
      const m = `translate(${tx.toFixed(1)}px,${ty.toFixed(1)}px)`;
      if (m !== t.last) t.el.style.transform = t.last = m;
      t.shown = 1;
      t.el.style.opacity = a.toFixed(3);
    },
    /** A label's words changed: it is measured again. */
    retag(name) { const t = tags[name]; if (t) t.w = 0; },
    /** A level, 0 to 1, on the rings round a face (the kit's `data-level`), written only as it changes. */
    level(el, v) {
      const s = v < 0.012 ? '0' : v.toFixed(2);
      if (el.__lv === s) return;
      el.__lv = s;
      el.setAttribute('data-level', s);
    },
  };

  // --- one moment ------------------------------------------------------------------------------------------------
  // (The pointer has no say in where the stage faces. It leaned it a little, anywhere over the section; Matt,
  // 2026-11-28: "remove the mouse controlling the positioning of the elements like panning them around ... don't
  // make it move their perspective around and rotate them".)
  let clock = 0, prev = 0, raf = 0, seen = true, frozen = held != null, length = 1, rest = 0;
  const env = {
    dt: 0,
    get small() { return small; },
    /** Held at a moment, or asked to keep still: nothing swings on by itself. */
    get still() { return frozen || still.matches; },
  };
  function draw(t) {
    // A stage with no room (its section not laid out yet, or its stylesheet not come) has nothing to be fitted to:
    // nothing is drawn until it has. (Drawn anyway, the camera stood nowhere and every line's place was no number.)
    if (!(stageW > 1 && stageH > 1 && zoom > 0)) return;
    run.frame(t, env);
    camera.position.set(0, 0, fovPx / zoom);
    scene.updateMatrixWorld();
    camera.updateMatrixWorld();
    if (run.before) run.before(t, env); // what is drawn into a picture of its own first (a camera's view)
    // Each deck's things, on its own canvas, by its own light.
    for (let i = 0; i < gls.length; i++) {
      camera.layers.set(i);
      scene.environment = lights[i];
      gls[i].render(scene, camera);
    }
    const c = `perspective(${fovPx}px) translateZ(${fovPx}px) ${camCSS(camera.matrixWorldInverse)} translate(${cx}px,${cy}px)`;
    if (c !== camLast) { camLast = c; for (const cam of cams) cam.style.transform = c; }
    for (const s of Object.values(screens)) { const m = objCSS(s.anchor.matrixWorld); if (m !== s.last) s.el.style.transform = s.last = m; }
    run.after(t, env);
  }

  // --- running ---------------------------------------------------------------------------------------------------
  function tick(now) {
    raf = 0;
    const dt = prev ? Math.min(0.1, (now - prev) / 1000) : 0;
    prev = now;
    const moving = !frozen && !still.matches;
    env.dt = dt;
    if (moving) clock = (clock + dt) % length;
    draw(clock);
    if (seen && !document.hidden && moving) wake();
    else prev = 0;
  }
  const wake = () => { if (!raf) raf = requestAnimationFrame(tick); };

  return {
    scene, rig, world, camera, gl, gls, lights, screens, api, host, stage, lines,
    /** A screen: `el` (a .c3-screen, `w` by `h` of its own pixels) lies on `anchor` from now on. */
    screen(key, el, anchor, w, h) {
      el.style.width = w + 'px';
      el.style.height = h + 'px';
      return (screens[key] = { el, anchor, w, h, last: '' });
    },
    /** The pieces of a page that lift off its glass (`.c3-lift` in `pane`, a page `w` by `h`): each with where it
     *  lies, how far it lifts (data-z, in steps of the gap) and how it moves as it does. As the hero's layers:
     *  lifted, a piece also moves a little away from the page's middle and leans as a card thrown up does, and it
     *  leaves a faint outline on the glass where it lay (not where `ghosts` is false). `plain` pieces (data-plain)
     *  only rise: they neither move aside nor lean. */
    layers(pane, w, h, { sel = '.c3-lift', ghosts = true } = {}) {
      const list = [...pane.querySelectorAll(sel)].map((el, i) => {
        const z = parseFloat(el.dataset.z) || 1, zn = Math.min(1, z / 2.4), plain = el.dataset.plain != null;
        let x = 0, y = 0;
        for (let n = el; n && n !== pane; n = n.offsetParent) { x += n.offsetLeft; y += n.offsetTop; }
        const ew = el.offsetWidth, eh = el.offsetHeight, mx = x + ew / 2 - w / 2, my = y + eh / 2 - h / 2;
        let ghost = null;
        if (ghosts && el.dataset.ghost !== 'none') {
          ghost = document.createElement('i');
          ghost.className = 'c3-ghost';
          const round = parseFloat(getComputedStyle(el).borderTopLeftRadius) > 0 ? getComputedStyle(el).borderRadius : '14px';
          Object.assign(ghost.style, { left: x + 'px', top: y + 'px', width: ew + 'px', height: eh + 'px', borderRadius: round });
          (el.closest('.c3-page') || pane).prepend(ghost);
        }
        return { el, ghost, z, x, y, w: ew, h: eh, dx: plain ? 0 : mx * 0.12 * zn, dy: plain ? 0 : my * 0.1 * zn, rx: plain ? 0 : (-my / h) * 7 * zn, ry: plain ? 0 : (mx / w) * 7 * zn, j: ((i * 7919) % 13) / 13, ph: ((i * 104729) % 17) / 17, r: 1, last: '', o: 0 };
      });
      if (list.length) {
        const zs = list.map((l) => l.z), lo = Math.min(...zs), hi = Math.max(...zs);
        for (const l of list) l.r = hi > lo ? (l.z - lo) / (hi - lo) : 1;
      }
      return list;
    },
    /** Puts a piece `o` of its way out (0 on the glass, 1 lifted); `grow` makes it that much larger out than in. */
    put(l, o, grow = 0) {
      l.o = o;
      const m = o === 0 ? '' : `translate3d(${(o * l.dx).toFixed(2)}px,${(o * l.dy).toFixed(2)}px,${(o * l.z * GAP).toFixed(2)}px) rotateX(${(o * l.rx).toFixed(2)}deg) rotateY(${(o * l.ry).toFixed(2)}deg)${grow ? ` scale(${(1 + o * grow).toFixed(4)})` : ''}`;
      if (m !== l.last) l.el.style.transform = l.last = m;
      // Off the glass it has an edge of light and a shadow, and its outline is left where it lay.
      const up = o > 0.02;
      if (up !== l.up) {
        l.up = up;
        l.el.classList.toggle('is-up', up);
        if (l.ghost) l.ghost.classList.toggle('is-on', up);
      }
    },
    /** Begins: `picture` has place, frame and after (and may have before); `loop` is how long it runs before it
     *  comes round, and `still` the moment shown where motion is asked to be reduced. */
    start(picture, { loop, still: at = 0, things = {} }) {
      run = picture;
      length = loop;
      rest = at;
      size();
      if (picture.setup) picture.setup();
      clock = held != null ? parseFloat(held) || 0 : still.matches ? rest : 0;
      if ('ResizeObserver' in window) { const ro = new ResizeObserver(() => { size(); wake(); }); ro.observe(host); ro.observe(stage); }
      // The stage can move in its box without either changing its size (the words beside it wrapping another way).
      addEventListener('resize', () => { size(); wake(); });
      if ('IntersectionObserver' in window) new IntersectionObserver((es) => { seen = es[es.length - 1].isIntersecting; if (seen) wake(); }, { rootMargin: '120px' }).observe(stage);
      document.addEventListener('visibilitychange', wake);
      still.addEventListener?.('change', () => { if (still.matches) clock = rest; wake(); });
      window[handle] = {
        seek(t) { frozen = true; clock = ((t % length) + length) % length; wake(); },
        play() { frozen = false; wake(); },
        get time() { return clock; },
        length,
        // For looking closely at them from the console: the things themselves.
        things: { rig, plan: () => plan, ...things },
      };
      draw(clock);
      wake();
    },
  };
}
