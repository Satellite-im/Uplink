// The microphone the calls section shows where its model is there to be shown: /model/mic.bin, which
// tool/calls3d-model.py packs from a model that is not in this repository (see that script for why). Without the
// file the section draws a plain one of our own (makeMic, below), which is no maker's product: a ball, a ring, a
// handle. It stands where the hero has its phone (Matt, 2026-11-28: "use the microphone instead of the phone on the
// section as well and face it mostly upright and make it larger like the phone's size").
//
// The file holds a singer's microphone standing on its handle, the middle of its ball at the origin, 400 high, in
// parts by material; and how large the ball is. The ball's grille is not in it (it was a hundred times the rest of
// the model): it is drawn here, a pattern of wire on a ball of that size, with the model's own dark foam seen
// through it. Nor is its maker's name, which the model had as a picture on its label: the label is plain metal.
import { BufferAttribute, BufferGeometry, CanvasTexture, CylinderGeometry, DoubleSide, Group, Mesh, MeshPhysicalMaterial, RepeatWrapping, SphereGeometry, TorusGeometry } from 'three';

const bytes = (b64) => {
  const s = atob(b64), out = new Uint8Array(s.length);
  for (let i = 0; i < s.length; i++) out[i] = s.charCodeAt(i);
  return out;
};

// The grille: wires crossing on the slant, white where there is wire and black where there is none.
function wires() {
  const c = document.createElement('canvas');
  c.width = c.height = 64;
  const g = c.getContext('2d');
  g.fillStyle = '#000';
  g.fillRect(0, 0, 64, 64);
  g.strokeStyle = '#fff';
  g.lineWidth = 9;
  g.lineCap = 'square';
  for (let i = -64; i <= 128; i += 32) {
    g.beginPath(); g.moveTo(i, 0); g.lineTo(i + 64, 64); g.stroke();
    g.beginPath(); g.moveTo(i + 64, 0); g.lineTo(i, 64); g.stroke();
  }
  const tex = new CanvasTexture(c);
  tex.wrapS = tex.wrapT = RepeatWrapping;
  tex.repeat.set(26, 13);
  tex.anisotropy = 8;
  return tex;
}

// What it is made of, the model's and our own alike: the handle die-cast and dark; the ring round the ball and the
// collar under it bright (the ring lights when the microphone goes out as it is); dark foam in the ball; and the
// grille, wire where the pattern has wire and nothing where it has none.
function finishes() {
  return {
    body: new MeshPhysicalMaterial({ color: 0x53555b, metalness: 1, roughness: 0.46, envMapIntensity: 1.7 }),
    band: new MeshPhysicalMaterial({ color: 0xd4d5d9, metalness: 1, roughness: 0.2, envMapIntensity: 1.8, emissive: 0xffb43a, emissiveIntensity: 0 }),
    foam: new MeshPhysicalMaterial({ color: 0x050506, metalness: 0, roughness: 1 }),
    collar: new MeshPhysicalMaterial({ color: 0xb9babf, metalness: 1, roughness: 0.3, envMapIntensity: 1.8 }),
    wire: new MeshPhysicalMaterial({ color: 0xd0d1d5, metalness: 1, roughness: 0.3, envMapIntensity: 2, alphaMap: wires(), alphaTest: 0.4, alphaToCoverage: true, side: DoubleSide }),
  };
}

// The plug at the foot of the handle, the model's and our own alike: a metal collar and a rubber boot under it, out
// of which the cable comes (./cable.js). Answers with how far down it ends, in the microphone's own lengths.
function plug(group, foot, m) {
  const add = (geo, mat, y) => { const o = new Mesh(geo, mat); o.position.y = y; group.add(o); };
  add(new CylinderGeometry(21, 21, 26, 32), m.collar, foot - 13);
  // The boot narrows to the cable's own thickness, and the cable begins a little inside its end.
  add(new CylinderGeometry(17, 4.4, 58, 28), m.foam, foot - 26 - 29);
  return foot - 26 - 52;
}

/** Our own plain microphone, the size the model is: 400 high, the middle of its ball at the origin. */
export function makeMic() {
  const m = finishes(), ball = 65.6, foot = -334.6;
  const group = new Group();
  const add = (geo, mat, y = 0) => { const o = new Mesh(geo, mat); o.position.y = y; group.add(o); return o; };
  add(new SphereGeometry(ball * 0.88, 40, 28), m.foam);
  add(new SphereGeometry(ball * 0.992, 48, 32), m.wire);
  add(new TorusGeometry(ball, 4.6, 12, 64), m.band).rotation.x = Math.PI / 2;
  add(new CylinderGeometry(50, 37, 14, 40), m.band, -52);
  add(new CylinderGeometry(36, 24, -foot - 59, 40), m.body, (foot - 59) / 2);
  const tail = plug(group, foot, m);
  return { group, materials: m, ball, tail, size: { H: 400, top: ball, foot }, glow(v) { m.band.emissiveIntensity = v * 1.6; } };
}

export async function loadMic(url) {
  const got = await fetch(url);
  if (!got.ok || !got.body || typeof DecompressionStream === 'undefined') throw new Error('no model at ' + url);
  const doc = JSON.parse(await new Response(got.body.pipeThrough(new DecompressionStream('gzip'))).text());
  if (!doc || doc.what !== 'uplink calls mic' || !doc.ball) throw new Error('not the microphone tool/calls3d-model.py packs');

  const m = finishes();
  const look = { steel_gray: m.body, shure_label: m.body, steel_base: m.band, black_micro: m.foam };

  const group = new Group();
  for (const part of doc.parts) {
    const q16 = new Int16Array(bytes(part.pos).buffer), pos = new Float32Array(q16.length);
    for (let i = 0; i < q16.length; i++) pos[i] = q16[i] * doc.q;
    const geo = new BufferGeometry();
    geo.setAttribute('position', new BufferAttribute(pos, 3));
    geo.setAttribute('normal', new BufferAttribute(new Int8Array(bytes(part.nor).buffer), 3, true));
    const tri = bytes(part.tri).buffer;
    geo.setIndex(new BufferAttribute(part.wide ? new Uint32Array(tri) : new Uint16Array(tri), 1));
    group.add(new Mesh(geo, look[part.mat] || m.body));
  }
  group.add(new Mesh(new SphereGeometry(doc.ball * 0.992, 48, 32), m.wire));

  const tail = plug(group, doc.size.foot, m);
  return {
    group, materials: m,
    /** The ball's radius, the microphone's height, and how far down its plug ends (where the cable begins). */
    ball: doc.ball, size: doc.size, tail,
    /** The ring round the ball, lit (0 to 1): the microphone going out as it is. */
    glow(v) { m.band.emissiveIntensity = v * 1.6; },
  };
}
