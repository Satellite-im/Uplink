// The phone the computer section shows where its model is there to be shown: /model/phone.bin, which
// tool/calls3d-model.py packs from a model that is not in this repository (see that script for why; Matt,
// 2026-11-28: "I put a model of "nothing phone 2" on the desktop for you to use on the QR scanning section").
// Without the file the section draws a plain phone of our own (makeHandset, below), which is no maker's product: a
// slab with round corners, a glass, a lens on its back.
//
// The file holds a phone standing, 400 high, its middle at the origin, its glass facing the camera, in parts by
// material, each material as the model's maker set it (its back wears a photograph of that phone's back, with the
// maker's name smoothed out of it); where its glass is and how round its corners are; where the little camera in
// the glass is; and where the lenses on its back are. Two things here are not its maker's: the glass is dark and
// bare, for the app's page to lie on, and the upper lens is where the picture's own camera looks from (the phone's
// camera shows what it is pointed at: ./pair.js).
//
// What it answers to: group, anchors.screen (where a page PAGE across lies), screens.screen (that page's size),
// corner (how round the page's corners are, in its pixels), hole (the camera in the glass, in the page's pixels, or
// null), lens (the upper lens on the back: where it is, in the phone's own lengths), and size.
import { BoxGeometry, BufferAttribute, BufferGeometry, CylinderGeometry, ExtrudeGeometry, Group, Mesh, MeshPhysicalMaterial, Object3D, Shape, SRGBColorSpace, TextureLoader, Vector3 } from 'three';

/** How wide the phone's page is written: the phone the app's own pictures were taken on (test/shots). */
export const PAGE = 412;

const bytes = (b64) => {
  const s = atob(b64), out = new Uint8Array(s.length);
  for (let i = 0; i < s.length; i++) out[i] = s.charCodeAt(i);
  return out;
};

function answer(group, glass, hole, lens, size) {
  const page = [PAGE, Math.round((PAGE * glass.h) / glass.w)], per = glass.w / PAGE;
  const anchors = { screen: new Object3D() };
  anchors.screen.position.set(glass.x, glass.y, glass.z + 0.5);
  anchors.screen.scale.setScalar(per);
  group.add(anchors.screen);
  return {
    group, anchors,
    screens: { screen: page },
    corner: glass.r / per,
    hole: hole ? { x: page[0] / 2 + (hole.x - glass.x) / per, y: page[1] / 2 - (hole.y - glass.y) / per, r: hole.r / per } : null,
    lens: new Vector3(lens.x, lens.y, lens.z),
    size,
  };
}

// A slab with round corners, standing: `w` by `h`, `t` through, its corners `r` round.
function slab(w, h, t, r) {
  const s = new Shape();
  const x = -w / 2, y = -h / 2;
  s.moveTo(x + r, y);
  s.lineTo(x + w - r, y); s.quadraticCurveTo(x + w, y, x + w, y + r);
  s.lineTo(x + w, y + h - r); s.quadraticCurveTo(x + w, y + h, x + w - r, y + h);
  s.lineTo(x + r, y + h); s.quadraticCurveTo(x, y + h, x, y + h - r);
  s.lineTo(x, y + r); s.quadraticCurveTo(x, y, x + r, y);
  const g = new ExtrudeGeometry(s, { depth: t, bevelEnabled: true, bevelThickness: 1.6, bevelSize: 1.6, bevelSegments: 3, curveSegments: 10 });
  g.translate(0, 0, -t / 2);
  return g;
}

/** Our own plain phone, the size the model is: 400 high, its middle at the origin, its glass toward the camera. */
export function makeHandset() {
  const W = 190, H = 400, T = 17.8;
  const group = new Group();
  const frame = new MeshPhysicalMaterial({ color: 0x1a1b1f, metalness: 0.6, roughness: 0.4, envMapIntensity: 1.7 });
  const dark = new MeshPhysicalMaterial({ color: 0x040405, metalness: 0, roughness: 0.25, envMapIntensity: 0.6 });
  group.add(new Mesh(slab(W, H, T, 24), frame));
  const glass = new Mesh(slab(W - 12, H - 12, 0.6, 19), dark);
  glass.position.z = T / 2 + 1.5;
  group.add(glass);
  const lens = new Mesh(new CylinderGeometry(15, 15, 5, 32), dark);
  lens.rotation.x = Math.PI / 2;
  lens.position.set(54, 150, -T / 2 - 3.5);
  group.add(lens);
  const button = new Mesh(new BoxGeometry(2.4, 40, 6), frame);
  button.position.set(W / 2 + 1, 40, 0);
  group.add(button);
  return answer(group, { x: 0, y: 0, z: T / 2 + 2, w: W - 12, h: H - 12, r: 19 }, null, { x: 54, y: 150, z: -T / 2 - 6 }, { W, H, T });
}

export async function loadHandset(url) {
  // Gzipped by the script that packs it (the server sends such a file as it is): unpacked here.
  const got = await fetch(url);
  if (!got.ok || !got.body || typeof DecompressionStream === 'undefined') throw new Error('no model at ' + url);
  const doc = JSON.parse(await new Response(got.body.pipeThrough(new DecompressionStream('gzip'))).text());
  if (!doc || doc.what !== 'uplink pair phone' || !doc.screen || !doc.lens || !doc.lens.length) throw new Error('not the phone tool/calls3d-model.py packs');

  // Each material as the file says it is. The colours are the model's own numbers, which are already the light's
  // (not a screen's), so they are taken as they are; its picture is a screen's.
  const pictures = [], made = {};
  const material = (name) => {
    if (made[name]) return made[name];
    const is = (doc.look && doc.look[name]) || { color: [0.05, 0.05, 0.05], roughness: 0.4, metallic: 0.3 };
    const m = new MeshPhysicalMaterial({ roughness: Math.max(0.04, is.roughness), metalness: is.metallic });
    m.color.setRGB(is.color[0], is.color[1], is.color[2]);
    m.name = name;
    // What is black in it is seen on a dark page: it takes the studio's light a little more strongly, or it is a hole.
    if (is.color[0] < 0.1) m.envMapIntensity = 1.9;
    if (name === 'screen') {
      // The glass: dark, and matte enough that the page on it is not read through a lamp's reflection.
      m.color.setRGB(0.004, 0.004, 0.005);
      m.roughness = 0.3;
      m.metalness = 0;
      m.envMapIntensity = 0.45;
    } else if (is.picture) {
      pictures.push(new Promise((done) => {
        new TextureLoader().load(is.picture, (tex) => {
          tex.colorSpace = SRGBColorSpace;
          tex.anisotropy = 8;
          m.map = tex;
          m.color.setRGB(1, 1, 1); // the picture is the colour
          m.needsUpdate = true;
          done();
        }, undefined, () => done());
      }));
    }
    return (made[name] = m);
  };

  const group = new Group();
  for (const part of doc.parts) {
    const q16 = new Int16Array(bytes(part.pos).buffer), pos = new Float32Array(q16.length);
    for (let i = 0; i < q16.length; i++) pos[i] = q16[i] * doc.q;
    const geo = new BufferGeometry();
    geo.setAttribute('position', new BufferAttribute(pos, 3));
    geo.setAttribute('normal', new BufferAttribute(new Int8Array(bytes(part.nor).buffer), 3, true));
    if (part.uv) geo.setAttribute('uv', new BufferAttribute(new Uint16Array(bytes(part.uv).buffer), 2, true));
    const tri = bytes(part.tri).buffer;
    geo.setIndex(new BufferAttribute(part.wide ? new Uint32Array(tri) : new Uint16Array(tri), 1));
    group.add(new Mesh(geo, material(part.mat)));
  }
  await Promise.all(pictures);
  const out = answer(group, doc.screen, doc.hole || null, doc.lens[0], doc.size);
  out.materials = made;
  return out;
}
