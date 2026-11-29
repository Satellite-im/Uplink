// The laptop the calls section shows until there is a model of one to show (Matt, 2026-11-28: "it should just be an
// overlay with 3d models for a phone and laptop (i'll provide the models)"): a plain one of our own, made here from
// slabs, as the hero's plain phone is (site-src/hero3d/phone.js). It is NOT a model of anyone's product: a lid, a
// deck with its keys and a pad, a hinge, of no maker in particular.
//
// Lengths are the stage's: the app's pixels on the phone's outer screen (412 across it). The laptop is drawn smaller
// beside the phone than a real one is (a real one is four phones wide), or the phone would be a speck. Its screen is
// a page 960 by 600, laid on the glass smaller than it is written.
//
// The hinge's middle is the origin: the deck lies toward the camera (+z), its top at y = 0; the lid stands from the
// hinge, leaning back as far as it is open past upright.
import { BoxGeometry, CylinderGeometry, ExtrudeGeometry, Group, InstancedMesh, Mesh, MeshPhysicalMaterial, Object3D, Shape, ShapeGeometry } from 'three';

export const LAP = {
  W: 780, // across
  D: 520, // the deck, hinge to front edge
  H: 506, // the lid, hinge to top edge
  T: 17, // the deck's thickness
  LT: 10, // the lid's
  R: 30, // the corners
  page: [960, 600], // the screen's page, as it is written
  glass: 744, // how wide that page lies on the lid
};

function rrect(w, h, r) {
  const s = new Shape(), x0 = -w / 2, x1 = w / 2, y0 = -h / 2, y1 = h / 2;
  s.moveTo(x0 + r, y0);
  s.lineTo(x1 - r, y0);
  s.absarc(x1 - r, y0 + r, r, -Math.PI / 2, 0, false);
  s.lineTo(x1, y1 - r);
  s.absarc(x1 - r, y1 - r, r, 0, Math.PI / 2, false);
  s.lineTo(x0 + r, y1);
  s.absarc(x0 + r, y1 - r, r, Math.PI / 2, Math.PI, false);
  s.lineTo(x0, y0 + r);
  s.absarc(x0 + r, y0 + r, r, Math.PI, Math.PI * 1.5, false);
  return s;
}

// A slab `w` by `h`, `t` thick, its edges rounded over: in x and y about the origin, from z = -t to 0.
function slab(w, h, t, r) {
  const b = Math.min(2.4, t / 3);
  const geo = new ExtrudeGeometry(rrect(w - 2 * b, h - 2 * b, Math.max(r - b, 0.5)), { depth: t - 2 * b, bevelEnabled: true, bevelThickness: b, bevelSize: b, bevelSegments: 5, curveSegments: 24 });
  geo.translate(0, 0, -(t - b));
  return geo;
}

const FINISH = {
  pale: { shell: 0xcfd0d4, pad: 0xc3c4c9, hinge: 0x8d8e93 },
  dark: { shell: 0x3a3b40, pad: 0x33343a, hinge: 0x1f2024 },
};

export function makeLaptop() {
  const { W, D, H, T, LT, R, page, glass } = LAP;
  const m = {
    shell: new MeshPhysicalMaterial({ color: FINISH.pale.shell, metalness: 1, roughness: 0.4, envMapIntensity: 2.6 }),
    pad: new MeshPhysicalMaterial({ color: FINISH.pale.pad, metalness: 1, roughness: 0.26, envMapIntensity: 2.4 }),
    hinge: new MeshPhysicalMaterial({ color: FINISH.pale.hinge, metalness: 1, roughness: 0.4 }),
    well: new MeshPhysicalMaterial({ color: 0x0b0c0f, metalness: 0, roughness: 0.82 }),
    keys: new MeshPhysicalMaterial({ color: 0x17181c, metalness: 0, roughness: 0.5, clearcoat: 0.25, clearcoatRoughness: 0.5 }),
    glass: new MeshPhysicalMaterial({ color: 0x020203, metalness: 0, roughness: 0.08, clearcoat: 1, clearcoatRoughness: 0.05, envMapIntensity: 0.7 }),
  };
  const mesh = (geo, mat, parent, x = 0, y = 0, z = 0) => { const o = new Mesh(geo, mat); o.position.set(x, y, z); parent.add(o); return o; };
  // Laid flat: what was drawn facing the camera faces up, and what was up runs away from the camera.
  const flat = (geo) => { geo.rotateX(-Math.PI / 2); return geo; };

  const group = new Group();

  // --- the deck ------------------------------------------------------------------------------------------------
  const deck = new Group();
  group.add(deck);
  mesh(flat(slab(W, D, T, R)), m.shell, deck, 0, 0, D / 2);
  // The keys stand in a well, nearer the hinge; the pad is nearer the hand.
  const wellW = 664, wellD = 214, wellZ = 44 + wellD / 2;
  mesh(flat(new ShapeGeometry(rrect(wellW, wellD, 12), 12)), m.well, deck, 0, 0.2, wellZ);
  const cols = 14, rows = 5, pitchX = wellW / cols, pitchZ = wellD / rows;
  const keys = new InstancedMesh(new BoxGeometry(pitchX - 7, 3.2, pitchZ - 7), m.keys, cols * rows - 5);
  const at = new Object3D();
  let n = 0;
  for (let r = 0; r < rows; r++) {
    for (let c = 0; c < cols; c++) {
      // The row nearest the hand has one long key in its middle, where six would be.
      if (r === rows - 1 && c > 4 && c < 10) continue;
      at.position.set(-wellW / 2 + pitchX * (c + 0.5), 1.5, 44 + pitchZ * (r + 0.5));
      at.scale.set(1, 1, 1);
      at.updateMatrix();
      keys.setMatrixAt(n++, at.matrix);
    }
  }
  at.position.set(-wellW / 2 + pitchX * 7, 1.5, 44 + pitchZ * (rows - 0.5));
  at.scale.set((pitchX * 5 - 7) / (pitchX - 7), 1, 1);
  at.updateMatrix();
  keys.setMatrixAt(n++, at.matrix);
  keys.count = n;
  deck.add(keys);
  mesh(flat(new ShapeGeometry(rrect(262, 164, 12), 12)), m.pad, deck, 0, 0.2, 302 + 82);

  // --- the hinge -----------------------------------------------------------------------------------------------
  const barrel = mesh(new CylinderGeometry(7.5, 7.5, W - 190, 24), m.hinge, group, 0, 1, -1);
  barrel.rotation.z = Math.PI / 2;

  // --- the lid: it turns on the hinge ---------------------------------------------------------------------------
  const pivot = new Group();
  group.add(pivot);
  mesh(slab(W, H, LT, R), m.shell, pivot, 0, H / 2, 0);
  // Glass over all of its face but a thin edge; the page lies in the middle of the glass.
  mesh(new ShapeGeometry(rrect(W - 9, H - 9, R - 4), 16), m.glass, pivot, 0, H / 2, 0.15);
  const anchors = { screen: new Object3D() };
  anchors.screen.position.set(0, H / 2 + 5, 0.7);
  anchors.screen.scale.setScalar(glass / page[0]);
  pivot.add(anchors.screen);

  let open = -1;
  const laptop = {
    group, anchors, materials: m,
    screens: { screen: page },
    size: { W, D, H },
    /** How far the lid is open, in degrees: 0 shut on the deck, 90 upright. */
    setLid(deg) {
      if (deg === open) return;
      open = deg;
      pivot.rotation.x = ((90 - deg) * Math.PI) / 180;
    },
    /** The pale finish, or the dark one. */
    setFinish(pale) {
      const c = pale ? FINISH.pale : FINISH.dark;
      m.shell.color.setHex(c.shell); m.pad.color.setHex(c.pad); m.hinge.color.setHex(c.hinge);
    },
  };
  laptop.setLid(105);
  return laptop;
}
