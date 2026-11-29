// The computer section's picture: a laptop showing the code that pairs it with a phone, the code lifted off its
// glass, and a phone that scans it: the phone's screen shows what its camera is pointed at, and then the two are
// linked a step at a time, each page's pieces lifted off the glass (Matt, 2026-11-28: "use a floating QR code and a
// physical 3d phone with a camera that shows the view it's pointed at that scans the QR code on the laptop and
// shows the linking process in a break out view"; and of the phone, "I put a model of "nothing phone 2" on the
// desktop for you to use on the QR scanning section").
//
// It stands on a stage (./stage.js, which says how one is made). The laptop and the phone are WebGL: each its model
// where the site has one (/model/laptop.bin and /model/phone.bin, read by ./thin.js and ./handset.js) and a plain
// one of our own where it has not. On their screens is the app in HTML: every page of pairing, one on at a time.
// What happens when is ./link.js.
//
// WHAT THE PHONE'S CAMERA SEES is a second picture of the same scene, taken through the upper lens on the phone's
// back and shown on its glass: the laptop as it stands there, its keys, on its screen the page it is showing with
// the code off the glass in front of it, and behind it the section's own picture (Matt: "show the background in
// the phone camera"). The page in that picture is drawn on a canvas from the page in the HTML (where each piece
// lies, in what type and colour), since HTML is not something a second camera can be pointed at; the section's
// picture is a wall behind the stage, where the page has it. Both are in the scene on a layer only the lens sees.
//
// THE PHONE IS IN FRONT OF THE LAPTOP, all of it, whatever of the two is HTML: it is on the stage's second deck
// (./stage.js says what a deck is), drawn by that deck's own renderer, which also takes the lens's picture.
//
// Everything is a function of one clock, so any moment can be drawn by itself: `?p3t=8` on the page's address
// holds it at that second, and window.__p3 has seek(t) and play() for the console.
import { CanvasTexture, Euler, Group, HalfFloatType, Matrix4, Mesh, MeshBasicMaterial, MirroredRepeatWrapping, Object3D, PerspectiveCamera, PlaneGeometry, Quaternion, Shape, ShapeGeometry, SRGBColorSpace, TextureLoader, Vector3, WebGLRenderTarget } from 'three';
import { makeStage, RAD, GAP, lifted } from './stage.js';
import story, { T } from './link.js';

const TAU = Math.PI * 2;
/** How wide the computer's page is written: the window the app's own pictures of it were taken in (test/shots/mac-*). */
const DESK = 1100;
/** How much of the scene the phone's camera takes in, top to bottom, in degrees. */
const LENS = 56;
/** The stage's lamps as the lens has them: turned over, in degrees. The stage's wide lamp stands behind and above
 *  it, where a laptop's deck mirrors it toward the page's own camera; the lens looks along the deck from in front
 *  and lower, and saw every key's top as that lamp (pale keys in dark gaps; Matt, 2026-11-28: "the keyboard in the
 *  phone's camera has the inverted look problem"). Turned to stand overhead, it lights the deck and is mirrored
 *  nowhere the lens looks. */
const LENS_LAMPS = 55;
/** The section's picture as the lens sees it, a wall behind the stage: how far behind, how wide the picture is on
 *  it, and how high its middle hangs, in the stage's lengths. The lens looks up over the laptop's lid, so what it
 *  has of the wall is well above the stage: the picture hangs there, so that over the lid is the planet's edge and
 *  its sun (which the page has behind the laptop), with the stars above them. */
const WALL = { far: 1500, wide: 2500, high: 1120 };

export function startPair(stageEl, host, laptop, phone) {
  const st = makeStage({ stage: stageEl, host, hold: 'p3t', flat: 'p3flat', handle: '__p3' });
  const { world, rig, api, scene } = st;
  // The phone's deck: its renderer, which also takes the lens's picture, and its light.
  const gl = st.gls[1] || null, light = st.lights[1] || null;

  // --- the two -----------------------------------------------------------------------------------------------------
  laptop.setFinish(true);
  const laptopNode = new Group(), phoneNode = new Group();
  laptopNode.add(laptop.group);
  phoneNode.add(phone.group);
  world.add(laptopNode, phoneNode);

  // --- their screens -----------------------------------------------------------------------------------------------
  // The laptop's glass takes a page 960 across in the calls section; here the same glass takes one 1100 across.
  const glass = laptop.anchors.screen, per = laptop.screens.screen[0] / DESK;
  const deskAnchor = new Object3D();
  deskAnchor.position.copy(glass.position);
  deskAnchor.scale.setScalar(glass.scale.x * per);
  glass.parent.add(deskAnchor);
  const deskEl = host.querySelector('.c3-screen[data-screen="desk"]'), phoneEl = host.querySelector('.c3-screen[data-screen="phone"]');
  const desk = st.screen('desk', deskEl, deskAnchor, DESK, Math.round(laptop.screens.screen[1] / per));
  const hand = st.screen('phone', phoneEl, phone.anchors.screen, phone.screens.screen[0], phone.screens.screen[1]);
  phoneEl.style.setProperty('--p3-round', phone.corner.toFixed(1) + 'px');
  if (phone.hole) {
    // The little camera in the phone's glass: the page lies over the model's, so the page has one of its own.
    const dot = document.createElement('i');
    dot.className = 'p3-hole';
    Object.assign(dot.style, { left: (phone.hole.x - phone.hole.r).toFixed(1) + 'px', top: (phone.hole.y - phone.hole.r).toFixed(1) + 'px', width: (phone.hole.r * 2).toFixed(1) + 'px', height: (phone.hole.r * 2).toFixed(1) + 'px' });
    phoneEl.querySelector('.c3-pane').append(dot);
  }

  // Each screen's pages: what of a page comes and goes with it (.p3-bit, each `data-at` seconds after its page),
  // and what of it lifts off the glass.
  const pagesOf = (screen) => {
    const out = {};
    for (const el of screen.el.querySelectorAll('.c3-page')) {
      out[el.dataset.page] = {
        el, on: null,
        // (The phone's "They match" and what is said in its place when it is pressed are seen to on their own.)
        bits: [...el.querySelectorAll('.p3-bit')].map((b) => ({ el: b, at: parseFloat(b.dataset.at) || 0, in: null, hold: screen === hand && (b.classList.contains('js-match') || b.classList.contains('js-then')) })),
        layers: st.layers(el, screen.w, screen.h),
      };
    }
    return out;
  };
  const pages = { desk: pagesOf(desk), phone: pagesOf(hand) };
  // What is written on the computer once the two are paired comes to each screen when the story says.
  for (const [screen, page] of [['desk', 'app'], ['phone', 'chat']]) for (const bit of pages[screen][page].bits) if (bit.el.classList.contains('js-said')) bit.at = story.said[screen];
  const layerOf = (screen, page, sel) => pages[screen][page].layers.find((l) => l.el.matches(sel));
  const code = layerOf('desk', 'code', '.js-qr');
  const digits = { desk: layerOf('desk', 'digits', '.js-digits'), phone: layerOf('phone', 'digits', '.js-digits') };
  const taps = story.taps.map((tap) => ({ ...tap, el: pages[tap.screen][tap.page].el.querySelector(tap.sel), down: null }));
  const then = pages.phone.digits.el.querySelector('.js-then'), match = pages.phone.digits.el.querySelector('.js-match');

  // --- what the phone's camera sees --------------------------------------------------------------------------------
  // The phone is on the second deck (layer 1); what is drawn for the lens alone is on layer 2, and the lens sees
  // that and the first deck (the laptop).
  phone.group.traverse((o) => o.layers.set(1));
  const lens = new PerspectiveCamera(LENS, hand.w / hand.h, 8, 12000);
  lens.layers.enable(2);
  scene.add(lens);
  let view = null, seen = null, paintedFor = '';
  const deskPaper = document.createElement('canvas'), codePaper = document.createElement('canvas');
  deskPaper.width = desk.w; deskPaper.height = desk.h;
  const deskTex = new CanvasTexture(deskPaper), codeTex = new CanvasTexture(codePaper);
  deskTex.colorSpace = codeTex.colorSpace = SRGBColorSpace;
  deskTex.anisotropy = codeTex.anisotropy = 8;
  // The computer's page, and its code off the glass: each on the glass's own anchor, in the page's pixels.
  const deskSheet = new Mesh(new PlaneGeometry(desk.w, desk.h), new MeshBasicMaterial({ map: deskTex }));
  deskSheet.position.z = 0.4;
  const codeSheet = new Mesh(new PlaneGeometry(1, 1), new MeshBasicMaterial({ map: codeTex, transparent: true }));
  deskSheet.layers.set(2);
  codeSheet.layers.set(2);
  deskAnchor.add(deskSheet, codeSheet);
  // The section's picture, a wall behind the stage, and on beyond its edges the other way round (so that the lens,
  // which looks past them as the phone is turned, finds no edge). The page shows it mirrored, its sun at the left;
  // so does the wall.
  const wall = new Mesh(new PlaneGeometry(1, 1), new MeshBasicMaterial({ color: 0x000000 }));
  wall.layers.set(2);
  wall.visible = false;
  scene.add(wall);
  const hang = (shape) => { wall.scale.set(WALL.wide * 3, (WALL.wide / shape) * 3, 1); wall.position.set(0, WALL.high, -WALL.far); wall.updateMatrixWorld(true); };
  hang(16 / 9);
  const slot = host.parentElement.querySelector('.u-slot-img');
  if (gl && slot) {
    new TextureLoader().load(slot.currentSrc || slot.src, (tex) => {
      tex.colorSpace = SRGBColorSpace;
      tex.wrapS = tex.wrapT = MirroredRepeatWrapping;
      tex.repeat.set(3, 3);
      tex.offset.set(0, 1); // the middle one of three across is the mirrored one; of three up, the upright one
      hang(tex.image.width / tex.image.height);
      wall.material.map = tex;
      wall.material.color.setScalar(0.7); // as the page has it under its scrim, a little dimmed
      wall.material.needsUpdate = true;
      wall.visible = true;
    });
  }
  if (gl) {
    // Twice the page's own dots across, so that it is sharp where the glass is large on the page; and holding
    // light finely (not a screen's 256 steps of it), since most of what the lens sees is dark.
    seen = new WebGLRenderTarget(hand.w * 2, hand.h * 2, { samples: 4, type: HalfFloatType });
    // On the phone's glass: a sheet the size of its page, its corners round as the glass's are.
    const g = phone.anchors.screen, w = hand.w, h = hand.h, r = phone.corner, s = new Shape();
    s.moveTo(-w / 2 + r, -h / 2);
    s.lineTo(w / 2 - r, -h / 2); s.quadraticCurveTo(w / 2, -h / 2, w / 2, -h / 2 + r);
    s.lineTo(w / 2, h / 2 - r); s.quadraticCurveTo(w / 2, h / 2, w / 2 - r, h / 2);
    s.lineTo(-w / 2 + r, h / 2); s.quadraticCurveTo(-w / 2, h / 2, -w / 2, h / 2 - r);
    s.lineTo(-w / 2, -h / 2 + r); s.quadraticCurveTo(-w / 2, -h / 2, -w / 2 + r, -h / 2);
    const geo = new ShapeGeometry(s, 10), pos = geo.attributes.position, uv = geo.attributes.uv;
    for (let i = 0; i < pos.count; i++) uv.setXY(i, pos.getX(i) / w + 0.5, pos.getY(i) / h + 0.5);
    view = new Mesh(geo, new MeshBasicMaterial({ map: seen.texture, transparent: true, opacity: 0, depthWrite: false }));
    view.position.z = -0.25; // just under where the page lies
    view.visible = false;
    view.layers.set(1);
    g.add(view);
  }

  // The computer's first page as the lens sees it: drawn from the page itself (where each piece lies, in what type
  // and colour), without its code, which is off the glass. Drawn again when the page's colours change (the site's
  // light and dark).
  const pageOne = pages.desk.code.el;
  const lies = (el) => { let x = 0, y = 0; for (let n = el; n && n !== pageOne; n = n.offsetParent) { x += n.offsetLeft; y += n.offsetTop; } return { x, y, w: el.offsetWidth, h: el.offsetHeight }; };
  function paint() {
    const paper = getComputedStyle(deskEl.querySelector('.c3-paper')).backgroundColor, ink = getComputedStyle(deskEl).color;
    if (paper + ink === paintedFor) return;
    paintedFor = paper + ink;
    const g = deskPaper.getContext('2d');
    g.fillStyle = paper;
    g.fillRect(0, 0, desk.w, desk.h);
    const words = (el) => {
      const s = getComputedStyle(el), b = lies(el), size = parseFloat(s.fontSize), lh = parseFloat(s.lineHeight) || size * 1.4;
      g.font = `${s.fontWeight} ${size}px ${s.fontFamily}`;
      g.fillStyle = s.color;
      g.textBaseline = 'alphabetic';
      let line = '', y = b.y + (lh - size) / 2 + size * 0.84;
      const put = () => { if (line) { g.fillText(line, b.x, y); y += lh; line = ''; } };
      for (const word of el.textContent.trim().split(/\s+/)) {
        const next = line ? line + ' ' + word : word;
        if (line && g.measureText(next).width > b.w + 1) { put(); line = word; } else line = next;
      }
      put();
    };
    const edge = (el, dashed) => {
      const s = getComputedStyle(el), b = lies(el);
      g.strokeStyle = dashed ? ink : s.borderTopColor;
      g.globalAlpha = dashed ? 0.26 : 1;
      g.lineWidth = 1;
      g.setLineDash(dashed ? [4, 4] : []);
      g.beginPath();
      g.roundRect(b.x + 0.5, b.y + 0.5, b.w - 1, b.h - 1, parseFloat(s.borderTopLeftRadius) || 14);
      g.stroke();
      g.globalAlpha = 1;
      g.setLineDash([]);
    };
    for (const el of pageOne.querySelectorAll('.p3-say h3, .p3-say p, .p3-wait span, .p3-btn span')) words(el);
    for (const el of pageOne.querySelectorAll('.p3-btn')) edge(el, false);
    edge(code.el, true);
    deskTex.needsUpdate = true;
  }
  // The code itself, as large as it is on the page: white, its corners round, its squares from the page's own.
  (function paintCode() {
    const rows = (code.el.dataset.rows || '').split('|').filter(Boolean), n = rows.length || 1, quiet = 4, cell = 8, size = (n + quiet * 2) * cell;
    codePaper.width = codePaper.height = size;
    const g = codePaper.getContext('2d');
    g.fillStyle = '#fff';
    g.beginPath();
    g.roundRect(0, 0, size, size, (parseFloat(getComputedStyle(code.el).borderTopLeftRadius) || 14) * (size / code.w));
    g.fill();
    g.fillStyle = '#000';
    rows.forEach((row, y) => { for (let x = 0; x < n; x++) if (row[x] === '1') g.fillRect((x + quiet) * cell, (y + quiet) * cell, cell, cell); });
    codeTex.needsUpdate = true;
    codeSheet.scale.set(code.w, code.h, 1);
  })();

  // --- the lines over them, and the label ---------------------------------------------------------------------------
  const shapes = {
    // The light from the lens to the code is behind the phone: the lens is on its back.
    cone: api.shape('path', 'p3-cone', true),
    rays: api.shape('path', 'p3-ray', true),
    lock: api.shape('path', 'p3-lock', true),
    link: api.shape('path', 'p3-link'),
    glow: api.shape('path', 'p3-link p3-link--sealed'),
    same: api.shape('path', 'p3-same'),
  };
  const label = api.one('.c3-tag[data-tag="step"]'), labelWords = label.querySelector('.js-words'), labelIcon = label.querySelector('.js-icon use');
  let step = -1;

  // --- where things are, a moment at a time ------------------------------------------------------------------------
  let plan = null;
  const v = new Vector3(), a = new Vector3(), b = new Vector3(), target = new Vector3(), eye = new Vector3(), up = new Vector3();
  const qRest = new Quaternion(), qAim = new Quaternion(), qOff = new Quaternion(), e = new Euler(), m = new Matrix4();
  const corners = [new Vector3(), new Vector3(), new Vector3(), new Vector3()], seenAt = [{}, {}, {}, {}], at = {}, p0 = {}, p1 = {};
  /** How far a piece is off its glass at `t`, in its page's pixels. */
  const off = (l) => l.o * l.z * GAP;
  /** The middle of a piece as it is now, in the scene. */
  const middle = (screen, l, out) => api.on(screen, l.x + l.w / 2 + l.o * l.dx, l.y + l.h / 2 + l.o * l.dy, out, off(l));

  st.start({
    place(small) {
      plan = story.place(small);
      const q = plan.laptop;
      laptopNode.position.set(q.p[0], q.p[1], q.p[2]);
      laptopNode.rotation.set(q.r[0] * RAD, q.r[1] * RAD, q.r[2] * RAD, 'YXZ');
      laptop.setLid(q.lid || 100);
      phoneNode.scale.setScalar(plan.phone.s || 1);
      return plan;
    },
    frame(t, env) {
      const small = env.small, drift = small ? 0.5 : 1, w = TAU / story.length, far = story.far(t);
      // The stage turns a little, slowly, and comes round with the loop; further while the pages are apart.
      rig.rotation.set((plan.tilt + 0.9 * Math.sin(2 * w * t + 0.6) * drift + 1.5 * far) * RAD, (plan.yaw + 2 * Math.sin(w * t) * drift + plan.turn * far) * RAD, 0, 'YXZ');
      const q = plan.laptop;
      laptopNode.position.set(q.p[0], q.p[1] + 4 * Math.sin(w * t + 3) * drift, q.p[2]);

      // The code, off the glass: where its middle is, in the stage's own space.
      const sc = story.lift.desk.code;
      code.o = lifted(sc, t, 1, 0) + (t > sc.held && t < sc.back ? 0.035 * Math.sin(TAU * (t * 0.31 + 0.2)) : 0);
      rig.updateMatrixWorld(true);
      middle('desk', code, target);
      world.worldToLocal(target);

      // The phone: held to be read, or brought to the code, its lens on it. A hand holds it: it rides a little.
      const k = plan.phone, aim = story.aim(t), ride = 1 - 0.5 * aim, s = k.s || 1;
      phoneNode.position.set(
        k.rest.p[0] + (k.scan.p[0] - k.rest.p[0]) * aim + 7 * Math.sin(2 * w * t + 1.1) * drift * ride,
        k.rest.p[1] + (k.scan.p[1] - k.rest.p[1]) * aim + 9 * Math.sin(2 * w * t + 2.4) * drift * ride,
        k.rest.p[2] + (k.scan.p[2] - k.rest.p[2]) * aim + 8 * Math.sin(w * t + 0.7) * drift * ride);
      qRest.setFromEuler(e.set((k.rest.r[0] + 1.6 * Math.sin(2 * w * t + 0.3) * drift) * RAD, (k.rest.r[1] + 3 * Math.sin(w * t + 1.7) * drift) * RAD, (k.rest.r[2] + 1.2 * Math.sin(2 * w * t + 2.9) * drift) * RAD, 'YXZ'));
      if (aim > 0.0005) {
        // Its back toward the code: turned until the lens, which is off to one side of it, looks straight at the
        // code's middle (a few goes: turning the phone moves the lens). Then off it by what it has yet to find.
        up.set(Math.sin(2.5 * RAD), Math.cos(2.5 * RAD), 0);
        eye.copy(phoneNode.position);
        for (let i = 0; i < 4; i++) {
          qAim.setFromRotationMatrix(m.lookAt(eye, target, up));
          eye.copy(phone.lens).multiplyScalar(s).applyQuaternion(qAim).add(phoneNode.position);
        }
        const miss = story.off(t);
        qOff.setFromEuler(e.set((-5.5 * miss + 0.5 * Math.sin(TAU * t * 0.7)) * RAD, (10 * miss + 0.6 * Math.sin(TAU * t * 0.53 + 1)) * RAD, -2 * miss * RAD, 'YXZ'));
        qAim.multiply(qOff);
        phoneNode.quaternion.copy(qRest).slerp(qAim, aim);
      } else phoneNode.quaternion.copy(qRest);
    },
    before(t) {
      // What the lens sees, drawn into its own picture and shown on the phone's glass.
      const showing = story.seeing(t);
      if (!view) return;
      view.visible = showing > 0.002;
      if (!view.visible) return;
      view.material.opacity = showing;
      paint();
      codeSheet.position.set(code.x + code.w / 2 - desk.w / 2, desk.h / 2 - (code.y + code.h / 2), off(code));
      phoneNode.matrixWorld.decompose(lens.position, lens.quaternion, v);
      lens.position.copy(phone.lens).applyMatrix4(phoneNode.matrixWorld);
      lens.updateMatrixWorld(true);
      scene.environment = light;
      scene.environmentRotation.set(LENS_LAMPS * RAD, 0, 0);
      gl.setRenderTarget(seen);
      gl.setClearColor(0x04050a, 1);
      gl.clear();
      gl.render(scene, lens);
      gl.setRenderTarget(null);
      gl.setClearColor(0x000000, 0);
      scene.environmentRotation.set(0, 0, 0);
    },
    after(t) {
      // --- the pages: which is on, what of it has come, what of it is off the glass --------------------------------
      const now = story.pages(t);
      for (const screen of ['desk', 'phone']) {
        for (const [name, page] of Object.entries(pages[screen])) {
          const on = now[screen] === name;
          if (on !== page.on) { page.on = on; page.el.classList.toggle('is-on', on); }
          const age = on ? t - story.since(name, t) : -1;
          for (const bit of page.bits) {
            if (bit.hold) continue; // the phone's "They match" and what takes its place: below
            const inn = on && age >= bit.at;
            if (inn !== bit.in) { bit.in = inn; bit.el.classList.toggle('is-in', inn); }
          }
          const sc = story.lift[screen][name], hold = on && t > sc.held && t < sc.back;
          for (const l of page.layers) {
            if (l === code) { st.put(l, l.o); continue; } // worked out before the phone was turned to it
            // Of the computer's first page only the code leaves the glass.
            let o = !on || (screen === 'desk' && name === 'code') ? 0 : lifted(sc, t, l.r, l.j);
            if (hold && o > 0) o += 0.03 * Math.sin(TAU * (t * 0.22 + l.ph)); // held, each rides a little on its own
            // The six digits are made larger off the glass, to be read from here.
            st.put(l, o, l === digits.desk ? 0.1 : l === digits.phone ? 0.5 : 0);
          }
        }
      }
      // The phone's "They match": pressed, it gives way to what is said next.
      const said = t >= T.tapPhone + 0.3 && now.phone === 'digits', onDigits = now.phone === 'digits' && t - T.digits >= 0.15;
      match.classList.toggle('is-in', onDigits && !said);
      then.classList.toggle('is-in', said);
      for (const tap of taps) {
        const down = t >= tap.at && t < tap.at + 0.22;
        if (down !== tap.down) { tap.down = down; tap.el.classList.toggle('is-pressed', down); }
      }
      // The camera on: the phone's page is clear, for what it sees to show through. And "Pair a computer" is
      // over the pages of pairing only.
      phoneEl.classList.toggle('is-seeing', now.phone === 'scan');
      phoneEl.classList.toggle('is-bare', now.phone === 'scan' || now.phone === 'chat');
      code.el.classList.toggle('is-read', t >= T.read && t < T.find + 0.4);
      const same = story.same(t) > 0.5;
      digits.desk.el.classList.toggle('is-same', same);
      digits.phone.el.classList.toggle('is-same', same);

      // --- the light from the lens to the code ----------------------------------------------------------------------
      const rays = story.rays(t), held = story.held(t);
      if (rays > 0.004 || held > 0.004) {
        const lift = off(code);
        api.on('desk', code.x, code.y, corners[0], lift);
        api.on('desk', code.x + code.w, code.y, corners[1], lift);
        api.on('desk', code.x + code.w, code.y + code.h, corners[2], lift);
        api.on('desk', code.x, code.y + code.h, corners[3], lift);
        for (let i = 0; i < 4; i++) api.see(corners[i], seenAt[i]);
        api.see(v.copy(phone.lens).applyMatrix4(phoneNode.matrixWorld), at);
        const c = seenAt, f = (n) => n.toFixed(1);
        shapes.rays.setAttribute('d', c.map((p) => `M${f(at.x)} ${f(at.y)}L${f(p.x)} ${f(p.y)}`).join(''));
        shapes.cone.setAttribute('d', [0, 1, 2, 3].map((i) => `M${f(at.x)} ${f(at.y)}L${f(c[i].x)} ${f(c[i].y)}L${f(c[(i + 1) % 4].x)} ${f(c[(i + 1) % 4].y)}Z`).join(''));
        // Its corners marked: a short stroke along each side from each corner.
        let d = '';
        for (let i = 0; i < 4; i++) {
          const p = c[i], n = c[(i + 1) % 4], q = c[(i + 3) % 4], grow = 1.07, cx = (c[0].x + c[2].x) / 2, cy = (c[0].y + c[2].y) / 2;
          const x = cx + (p.x - cx) * grow, y = cy + (p.y - cy) * grow;
          d += `M${f(x + (n.x - p.x) * 0.2)} ${f(y + (n.y - p.y) * 0.2)}L${f(x)} ${f(y)}L${f(x + (q.x - p.x) * 0.2)} ${f(y + (q.y - p.y) * 0.2)}`;
        }
        shapes.lock.setAttribute('d', d);
      }
      shapes.rays.style.opacity = (rays * 0.9).toFixed(3);
      shapes.cone.style.opacity = (rays * (0.5 + 0.5 * held)).toFixed(3);
      shapes.lock.style.opacity = held.toFixed(3);

      // --- the line between the two -----------------------------------------------------------------------------------
      const linked = story.linked(t), sealed = story.sealed(t);
      // From the phone's top to the laptop's near edge, beside its page and not across it (across, the line lay
      // over what the page shows).
      v.set(phone.size.W * 0.2, phone.size.H / 2 + 12, 0).applyMatrix4(phoneNode.matrixWorld);
      api.on('desk', desk.w + 26, desk.h * 0.34, b, 6);
      const rise = api.small ? 36 : 48;
      api.arc(shapes.link, v, b, rise, 48, null, at);
      api.arc(shapes.glow, v, b, rise, 48, null);
      shapes.link.style.opacity = (linked * (1 - 0.75 * sealed)).toFixed(3);
      shapes.link.style.strokeDashoffset = (-t * 46).toFixed(1);
      shapes.glow.style.opacity = (linked * sealed).toFixed(3);

      // --- the digits, the same on both ---------------------------------------------------------------------------------
      const alike = story.same(t);
      if (alike > 0.004) {
        api.see(middle('desk', digits.desk, a), p0);
        api.see(middle('phone', digits.phone, b), p1);
        shapes.same.setAttribute('d', `M${p0.x.toFixed(1)} ${p0.y.toFixed(1)}L${p1.x.toFixed(1)} ${p1.y.toFixed(1)}`);
      }
      shapes.same.style.opacity = alike.toFixed(3);

      // --- the label, over the laptop's lid ----------------------------------------------------------------------------
      const n = story.step(t);
      if (n !== step) {
        step = n;
        labelWords.textContent = story.steps[n].words;
        labelIcon.setAttribute('href', '/mock/icons.svg#' + story.steps[n].icon);
        label.classList.toggle('is-gold', !!story.steps[n].gold);
        api.retag('step');
      }
      api.see(api.on('desk', desk.w / 2, api.small ? -78 : -64, a, 0), p0);
      api.tag('step', p0.x, p0.y, 1);
    },
  }, { loop: story.length, still: story.rest, things: { laptop, phone, lens, pages, gl, seen: () => seen, wall } });
}
