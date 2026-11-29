// The microphone's cable (Matt, 2026-11-28: "add a rigged cable that comes from the bottom of the micrphone and has
// slight physics so it looks plugged in"): from the plug at the microphone's foot, down and across to the plug in
// the laptop's side, hanging slack between the two and swinging a little as they ride.
//
// It is a rope of a few points, each drawn on by its weight and held to its neighbours (Verlet's way: a point goes
// on as it was going, then every link is pulled back to its length, a few times over). Its two ends are where the
// stage puts them each frame, and the point next to each end is held too, straight out of its plug.
//
// And it is STIFF where it leaves a plug, as a cable is in its boot: each of the first few points out of one is
// drawn toward the line of the two before it, less the further out it is. Without that it hung from the laptop's
// plug at a right angle (Matt, the same day: "it needs to be more stiff near the laptop side", "it should go out
// then droop down but right now it's a right angle down"; and of the other end, "there's also a small kink near
// where the microphone plugs in"). Nor may it be a rod: "it's just still a little stiff near the laptop boot", of
// a go that held it level too far. So it comes out of each plug in a curve: level out of the laptop's side, carrying
// itself out before it falls, and straight down out of the microphone's foot before it turns.
//
// Held at one moment (a picture of the stage at a given second) it is let hang until it is still.
//
// ITS TIME IS ITS OWN. The rope is always worked out in steps of one length (STEP), however long a frame was, and
// what is drawn is a point between its last two steps: where it would be one step before now. Matt, 2026-11-28:
// "the cord wiggles fast sometimes". It did so for its timing, twice over. Stepped a frame at a time, by the frame's
// own length, it shook wherever frames came unevenly (a point goes on by what it moved last frame, which is wrong
// when the last frame was twice as long as this one). Stepped evenly but drawn as stepped, it stuttered on a screen
// that draws as often as it steps or oftener: some frames no step and some two. Measured by itself over the stage's
// own loop (how quickly a point's speed changes, in the stage's lengths a second squared): about 60 at an even 60
// frames a second either way, which is the microphone's own riding; at 144 frames a second 3,800, and with frames of
// 8 to 40 ms 1,300, before; and 60 to 70 at every rate after. The plugs' ends are taken the same way, a step at a
// time across the frame, not all of a frame's move at its first step.
import { CatmullRomCurve3, Mesh, MeshPhysicalMaterial, TubeGeometry, Vector3 } from 'three';

/** How many links, how far the rope falls in a second squared (the stage's lengths), how much of its going it keeps. */
const LINKS = 26, FALL = 2600, KEEP = 0.9;
/** How strongly each point out of a plug keeps the line of the two before it, nearest the plug first: at the
 *  microphone's end, and at the laptop's. Each is a little at a time (it is done over and over, with the links):
 *  much more and the cable is a rod out of each plug with a hairpin between, which a first go was. */
const STIFF_A = [0.3, 0.17, 0.09, 0.045, 0.02], STIFF_B = [0.2, 0.08, 0.025];
/** And along all of it it does not fold: two links in a row may not close up past a wide angle, which is kept by
 *  holding the points either side of a point at least this many links apart. (Drawing each point toward the middle
 *  of its neighbours, a first way of it, shortened the cable against its own links and it rippled; with nothing it
 *  hung in a V under the microphone.) */
const UNFOLDED = 1.9;
/** How many times a step the links and the stiffness are settled against each other; and how long a step is: a
 *  frame is taken in steps of this, however long the frame was, so the cable swings the same on a slow screen as
 *  on a quick one (taken a frame at a time it shook, "the cord wiggles fast sometimes", where frames came unevenly). */
const TIMES = 8, STEP = 1 / 120;
/** The most steps one frame is given: a tenth of a second's, which is the longest frame the stage counts. */
const MOST = 12;
/** How thick it is drawn, and how finely. */
export const THICK = 5.4;
const ALONG = 96, ROUND = 9;

export function makeCable() {
  // The rope's points as last stepped (pts), where each was going from (was), all of them one step before (before),
  // and what is drawn (drawn): between the last two.
  const pts = Array.from({ length: LINKS + 1 }, () => new Vector3());
  const was = pts.map(() => new Vector3());
  const before = pts.map(() => new Vector3());
  const drawn = pts.map(() => new Vector3());
  const curve = new CatmullRomCurve3(drawn, false, 'centripetal');
  const material = new MeshPhysicalMaterial({ color: 0x0c0c0e, metalness: 0, roughness: 0.5, clearcoat: 0.35, clearcoatRoughness: 0.4, envMapIntensity: 1.8 });
  const mesh = new Mesh(new TubeGeometry(curve, ALONG, THICK, ROUND, false), material);
  mesh.frustumCulled = false; // its shape changes every frame; it is always on the stage
  const d = new Vector3();
  let hung = false, owed = 0;
  // The plugs as they were at the last frame, and as they are taken to be at a step between that frame and this.
  const a0 = new Vector3(), outA0 = new Vector3(), b0 = new Vector3(), outB0 = new Vector3();
  const a1 = new Vector3(), outA1 = new Vector3(), b1 = new Vector3(), outB1 = new Vector3();
  let length0 = 0, rested = false;
  /** What a point keeps of its going over one step: KEEP is what it keeps over a sixtieth of a second. */
  const KEEP_STEP = Math.pow(KEEP, STEP * 60);
  /** The two points at each end are where they are put; the rest are the rope's own. */
  const held = (i) => i <= 1 || i >= LINKS - 1;

  // The ends put where they belong, every link pulled back to its length, and the cable kept straight out of each
  // plug: `times` over, each pass undoing a little of what the others did.
  function hold(a, outA, b, outB, link, times) {
    const reach = link * UNFOLDED;
    for (let k = 0; k < times; k++) {
      pts[0].copy(a);
      pts[1].copy(a).addScaledVector(outA, link);
      pts[LINKS].copy(b);
      pts[LINKS - 1].copy(b).addScaledVector(outB, link * 0.5);
      for (let i = 1; i < LINKS - 1; i++) {
        const p = pts[i], q = pts[i + 1], pHeld = held(i), qHeld = held(i + 1);
        if (pHeld && qHeld) continue;
        d.subVectors(q, p);
        const len = d.length() || 1, off = (len - link) / len;
        if (pHeld) q.addScaledVector(d, -off);
        else if (qHeld) p.addScaledVector(d, off);
        else { p.addScaledVector(d, off * 0.5); q.addScaledVector(d, -off * 0.5); }
      }
      for (let i = 0; i < LINKS - 1; i++) {
        const p = pts[i], q = pts[i + 2], pHeld = held(i), qHeld = held(i + 2);
        if (pHeld && qHeld) continue;
        d.subVectors(q, p);
        const len = d.length() || 1;
        if (len >= reach) continue; // not folded: left alone
        const off = (len - reach) / len;
        if (pHeld) q.addScaledVector(d, -off);
        else if (qHeld) p.addScaledVector(d, off);
        else { p.addScaledVector(d, off * 0.5); q.addScaledVector(d, -off * 0.5); }
      }
      for (let s = 0; s < STIFF_A.length; s++) {
        const i = 2 + s;
        d.copy(pts[i - 1]).multiplyScalar(2).sub(pts[i - 2]); // straight on from the two nearer the plug
        pts[i].lerp(d, STIFF_A[s]);
      }
      for (let s = 0; s < STIFF_B.length; s++) {
        const i = LINKS - 2 - s;
        d.copy(pts[i + 1]).multiplyScalar(2).sub(pts[i + 2]);
        pts[i].lerp(d, STIFF_B[s]);
      }
    }
  }

  // One step of `step` seconds: each of the rope's own points goes on as it was going (keeping `keep` of that) and
  // falls; then the links and the plugs have their say.
  function swing(a, outA, b, outB, link, step, keep) {
    const fall = FALL * step * step;
    for (let i = 2; i < LINKS - 1; i++) {
      const p = pts[i], w = was[i];
      d.subVectors(p, w).multiplyScalar(keep);
      w.copy(p);
      p.add(d);
      p.y -= fall;
    }
    hold(a, outA, b, outB, link, TIMES);
  }

  function shape() {
    // The curve keeps what it measured of its own length: it is told its points have moved.
    curve.needsUpdate = true;
    mesh.geometry.dispose();
    mesh.geometry = new TubeGeometry(curve, ALONG, THICK, ROUND, false);
  }

  return {
    mesh,
    /** Its points as they are drawn. */
    points: drawn,
    /** One frame. `a` is the microphone's plug's end and `outA` the way that plug points; `b` and `outB` the same
     *  of the laptop's; `length` how long the cable is: all in the space the mesh is in. `dt` is the seconds since
     *  the last frame (none: nothing is stepped, and it stays as it was). `rest` asks for it hanging still, as it
     *  comes to hang where the plugs are: a held moment, and how it begins. */
    step(a, outA, b, outB, length, dt, rest = false) {
      const link = length / LINKS;
      if (!hung || rest) {
        // Hanging still where it already hangs still: nothing to do.
        if (hung && rested && length === length0 && a.equals(a0) && b.equals(b0) && outA.equals(outA0) && outB.equals(outB0)) return;
        // Laid from end to end with a sag in it, then run on by itself for a few seconds, the way it runs when the
        // stage is moving (so it hangs the same held as it does live), losing its swing quickly.
        for (let i = 0; i <= LINKS; i++) {
          const s = i / LINKS;
          pts[i].lerpVectors(a, b, s);
          pts[i].y -= Math.sin(Math.PI * s) * length * 0.3;
          was[i].copy(pts[i]);
        }
        for (let k = 0; k < 600; k++) swing(a, outA, b, outB, link, STEP, 0.85);
        owed = 0;
        for (let i = 0; i <= LINKS; i++) { was[i].copy(pts[i]); before[i].copy(pts[i]); drawn[i].copy(pts[i]); }
        hung = true;
        rested = true;
      } else {
        if (dt <= 0) return; // the first frame after a pause: as it was
        rested = false;
        // In even steps: what is left of a frame after the last whole step is kept for the next frame.
        owed = Math.min(owed + dt, MOST * STEP);
        while (owed >= STEP) {
          owed -= STEP;
          // Where the plugs were at this step's moment: between the last frame and this one.
          const u = Math.max(0, Math.min(1, 1 - owed / dt));
          a1.lerpVectors(a0, a, u); b1.lerpVectors(b0, b, u);
          outA1.lerpVectors(outA0, outA, u).normalize(); outB1.lerpVectors(outB0, outB, u).normalize();
          for (let i = 0; i <= LINKS; i++) before[i].copy(pts[i]);
          swing(a1, outA1, b1, outB1, link, STEP, KEEP_STEP);
        }
        // Drawn between the last two steps; but its ends where the plugs are now, since it is seen to be in them.
        const f = owed / STEP;
        for (let i = 2; i < LINKS - 1; i++) drawn[i].lerpVectors(before[i], pts[i], f);
        drawn[0].copy(a);
        drawn[1].copy(a).addScaledVector(outA, link);
        drawn[LINKS].copy(b);
        drawn[LINKS - 1].copy(b).addScaledVector(outB, link * 0.5);
      }
      a0.copy(a); outA0.copy(outA); b0.copy(b); outB0.copy(outB); length0 = length;
      shape();
    },
  };
}
