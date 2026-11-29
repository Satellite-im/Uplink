// The laptop the calls section shows where its model is there to be shown: /model/laptop.bin, which
// tool/calls3d-model.py packs from a model that is not in this repository (see that script for why). Without the
// file the section draws the plain laptop of ./laptop.js instead.
//
// The file holds the laptop as the stage wants it: 780 across, the hinge's middle at the origin, the deck lying
// toward the camera, the lid standing upright; each of the two in parts by material, where the display's glass is,
// and what each material is as the model's maker set it (its colour, how rough, how much metal, the picture the
// keys wear). It is drawn as he made it (Matt, 2026-11-28, of a first go that had the parts in materials guessed
// here and no pictures: "the thin laptop looks very bad and the keys are inverted, is this the model with the
// textures I provided"). One thing is not his: the display is dark and bare, for the app's page to lie on.
// What it answers to is what ./laptop.js answers to (group, anchors, screens, size, setLid, setFinish).
import { BufferAttribute, BufferGeometry, Group, Mesh, MeshPhysicalMaterial, Object3D, SRGBColorSpace, TextureLoader } from 'three';

/** How wide the display's page is written; its height follows the glass's own shape. */
const PAGE = 960;
/** The display's material, as the model spells it. */
const DISPLAY = 'wallpeper';

const bytes = (b64) => {
  const s = atob(b64), out = new Uint8Array(s.length);
  for (let i = 0; i < s.length; i++) out[i] = s.charCodeAt(i);
  return out;
};

export async function loadThin(url) {
  // Gzipped by the script that packs it (the server sends such a file as it is): unpacked here.
  const got = await fetch(url);
  if (!got.ok || !got.body || typeof DecompressionStream === 'undefined') throw new Error('no model at ' + url);
  const doc = JSON.parse(await new Response(got.body.pipeThrough(new DecompressionStream('gzip'))).text());
  if (!doc || doc.what !== 'uplink calls laptop' || !doc.screen || !doc.look) throw new Error('not the laptop tool/calls3d-model.py packs');

  // Each material as the file says it is. The colours are the model's own numbers, which are already the light's
  // (not a screen's), so they are taken as they are; its pictures are a screen's.
  const pictures = [];
  const made = {};
  const material = (name) => {
    if (made[name]) return made[name];
    const is = doc.look[name] || { color: [0.8, 0.8, 0.8], roughness: 0.4, metallic: 0.3 };
    const m = new MeshPhysicalMaterial({ roughness: Math.max(0.04, is.roughness), metalness: is.metallic });
    m.color.setRGB(is.color[0], is.color[1], is.color[2]);
    m.name = name;
    // What is black in it (the deck, its keys, its pad) is seen on a dark page: it takes the studio's light a little
    // more strongly than the rest, or it is a hole.
    if (is.color[0] < 0.05 || is.picture) m.envMapIntensity = 1.9;
    if (name === DISPLAY) {
      // Dark, and matte enough that the page on it is not read through a lamp's reflection.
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

  const group = new Group(), deck = new Group(), pivot = new Group();
  group.add(deck, pivot);
  for (const part of doc.parts) {
    const q16 = new Int16Array(bytes(part.pos).buffer), pos = new Float32Array(q16.length);
    for (let i = 0; i < q16.length; i++) pos[i] = q16[i] * doc.q;
    const geo = new BufferGeometry();
    geo.setAttribute('position', new BufferAttribute(pos, 3));
    geo.setAttribute('normal', new BufferAttribute(new Int8Array(bytes(part.nor).buffer), 3, true));
    if (part.uv) geo.setAttribute('uv', new BufferAttribute(new Uint16Array(bytes(part.uv).buffer), 2, true));
    const tri = bytes(part.tri).buffer;
    geo.setIndex(new BufferAttribute(part.wide ? new Uint32Array(tri) : new Uint16Array(tri), 1));
    (part.node === 'lid' ? pivot : deck).add(new Mesh(geo, material(part.mat)));
  }
  await Promise.all(pictures);

  // Where the app's page lies: on the display's glass, a hair off it.
  const s = doc.screen, page = [PAGE, Math.round((PAGE * s.h) / s.w)];
  const anchors = { screen: new Object3D() };
  anchors.screen.position.set(s.x, s.y, s.z + 0.8);
  anchors.screen.scale.setScalar(s.w / PAGE);
  pivot.add(anchors.screen);

  let open = -1;
  const laptop = {
    group, anchors, materials: made,
    screens: { screen: page },
    size: doc.size,
    /** How far the lid is open, in degrees: 0 shut on the deck, 90 upright (as the model stands). */
    setLid(deg) {
      if (deg === open) return;
      open = deg;
      pivot.rotation.x = ((90 - deg) * Math.PI) / 180;
    },
    /** The model has one finish, its maker's: nothing to change. */
    setFinish() {},
  };
  laptop.setLid(105);
  return laptop;
}
