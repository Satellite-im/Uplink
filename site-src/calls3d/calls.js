// The calls section's picture: a microphone and a laptop in space, the app on the laptop's screen, a cable from the
// one to the other, and the sound crossing between them as a wave on a line of light (Matt, 2026-11-28: "redo the
// graphics with some better iconography and graphics of audio beaming between devices and such"; "i want 3d visuals
// with animations on the components we use so it should just be an overlay with 3d models for a phone and laptop
// (i'll provide the models)"; and, the models there, "use the microphone instead of the phone on the section as well
// and face it mostly upright and make it larger like the phone's size").
//
// It stands on a stage (./stage.js, which says how one is made). The microphone, the laptop and the cable are
// WebGL: each of the two its model where the site has one (/model/mic.bin and /model/laptop.bin, read by ./mic.js
// and ./thin.js) and a plain one of our own where it has not (./mic.js, ./laptop.js); the cable is a rope that
// hangs and swings (./cable.js). On the laptop's screen is the space, as the app has it. What the sound does, and
// when, is ./beam.js.
//
// There were three pictures here for a while, for Matt to choose one of (the beam, a chain of cards the sound passed
// through, the app's recording mixer lifted off the glass), and for a moment all three in turn. He kept this one:
// "I don't need the other modes go back to the waves beam".
//
// Everything but the cable's swing is a function of one clock, so any moment can be drawn by itself: `?c3t=6.5` on
// the page's address holds it at that second, and window.__c3 has seek(t) and play() for the console.
import { BoxGeometry, CylinderGeometry, Group, Mesh, MeshPhysicalMaterial, Vector3 } from 'three';
import { makeStage, RAD, clamp01, io, lifted } from './stage.js';
import { makeCable } from './cable.js';
import { TAU } from './signal.js';
import beam from './beam.js';

export function startCalls(stageEl, host, laptop, mic) {
  const st = makeStage({ stage: stageEl, host, hold: 'c3t', flat: 'c3flat', handle: '__c3' });
  const { world, rig, api } = st;

  // --- the two, and the cable ------------------------------------------------------------------------------------
  // The laptop, about the middle of its hinge; the microphone, about the middle of its ball.
  laptop.setFinish(true);
  const laptopNode = new Group(), micNode = new Group();
  laptopNode.add(laptop.group);
  micNode.add(mic.group);
  world.add(laptopNode, micNode);
  // The cable, from the plug at the microphone's foot to the laptop's left side, where a small plug of its own
  // stands out of the deck: the microphone is plugged in.
  const cable = makeCable();
  world.add(cable.mesh);
  // Its plug in the laptop's side: a small body standing out of the deck, and a boot that narrows to the cable.
  const side = -laptop.size.W / 2, PORT = [-3.5, 250], BODY = 24, BOOT = 34;
  const plugBody = new Mesh(new BoxGeometry(BODY, 9, 19), new MeshPhysicalMaterial({ color: 0x1b1c20, metalness: 0.2, roughness: 0.4, envMapIntensity: 1.6 }));
  plugBody.position.set(side - BODY / 2 + 1, PORT[0], PORT[1]);
  const plugBoot = new Mesh(new CylinderGeometry(5.6, 4.6, BOOT, 20), cable.mesh.material);
  plugBoot.rotation.z = -Math.PI / 2; // its narrow end away from the laptop
  plugBoot.position.set(side - BODY - BOOT / 2 + 2, PORT[0], PORT[1]);
  laptopNode.add(plugBody, plugBoot);
  const cableA = new Vector3(), cableOut = new Vector3(), cableB = new Vector3(), cableIn = new Vector3();
  // A cable is as long as it is: set once for where the two stand, with slack to hang by, and not stretched and
  // let out again as they ride.
  let cableLength = 0;

  // --- the laptop's screen, and its page a piece at a time ---------------------------------------------------------
  // (Matt, 2026-11-28: "on the Studio Sound screen do the break out view on the laptop".)
  const page = st.screen('laptop', host.querySelector('.c3-screen[data-screen="laptop"]'), laptop.anchors.screen, laptop.screens.screen[0], laptop.screens.screen[1]);
  const layers = st.layers(page.el.querySelector('.c3-pane'), page.w, page.h);

  // What ./beam.js draws with: the stage's own, and the microphone.
  const draws = Object.assign(Object.create(api), {
    /** The microphone: how large its ball is as it stands (`ball`), its ring lit or not (`glow`, 0 to 1), and the
     *  scene's point at the crown of its ball, a little off it, where its sound leaves (`top`). */
    mic: {
      get ball() { return mic.ball * micNode.scale.x; },
      glow: mic.glow,
      top: (out, off = 1.1) => out.set(0, mic.ball * off, 0).applyMatrix4(micNode.matrix).applyMatrix4(world.matrixWorld),
    },
  });

  let plan = null, state = null;
  st.start({
    place(small) {
      plan = beam.place(small);
      // The cable's length: from where the two stand before they begin to ride.
      const k = plan.mic, q = plan.laptop;
      micNode.position.set(k.p[0], k.p[1], k.p[2]);
      micNode.rotation.set(k.r[0] * RAD, k.r[1] * RAD, k.r[2] * RAD, 'YXZ');
      micNode.scale.setScalar(k.s || 1);
      micNode.updateMatrix();
      laptopNode.position.set(q.p[0], q.p[1], q.p[2]);
      laptopNode.rotation.set(q.r[0] * RAD, q.r[1] * RAD, q.r[2] * RAD, 'YXZ');
      laptopNode.updateMatrix();
      cableA.set(0, mic.tail, 0).applyMatrix4(micNode.matrix);
      cableB.set(side - BODY - BOOT + 8, PORT[0], PORT[1]).applyMatrix4(laptopNode.matrix);
      cableLength = cableA.distanceTo(cableB) * 1.5 + 150;
      laptop.setLid(q.lid || 105);
      return plan;
    },
    setup() { state = beam.setup(draws); },
    frame(t, env) {
      const L = beam.length, small = env.small, drift = small ? 0.5 : 1, w = TAU / L;
      // The stage turns a little, slowly, and comes round to where it began with the loop; and while the laptop's
      // page is apart it turns a little further, so the pieces are seen from their side and not head on.
      const sc = beam.lift;
      const far = io(clamp01((t - sc.out) / 1.5)) * (1 - io(clamp01((t - sc.back) / 0.9)));
      const tilt = plan.tilt + 1.1 * Math.sin(2 * w * t + 0.6) * drift + sc.tilt * far;
      // (On a phone the stage is as wide as its card: turned as far there, the laptop's far corner left the card.)
      const yaw = plan.yaw + 2.4 * Math.sin(w * t) * drift + sc.yaw * far * (small ? 0.4 : 1);
      rig.rotation.set(tilt * RAD, yaw * RAD, 0, 'YXZ');
      // Each of the two rides on its own. The microphone more than the laptop (Matt, 2026-11-28: "make the microphone
      // move more so it's more apparent the cable has physics"): it rises and sways, and turns about the middle of
      // its ball, so its foot swings well clear of where it was and the cable swings after it. Slowly, though: with
      // quicker turns laid over these the cable was whipped ("the cord wiggles fast sometimes"). Every turn of it
      // comes round with the loop.
      const k = plan.mic, q = plan.laptop;
      micNode.position.set(
        k.p[0] + 22 * Math.sin(2 * w * t + 0.4) * drift,
        k.p[1] + 26 * Math.sin(2 * w * t + 1.9) * drift,
        k.p[2] + 16 * Math.sin(w * t + 2.1) * drift);
      micNode.rotation.set(
        (k.r[0] + 5 * Math.sin(2 * w * t + 1.3) * drift) * RAD,
        (k.r[1] + 9 * Math.sin(w * t + 2) * drift) * RAD,
        (k.r[2] + 6.5 * Math.sin(2 * w * t + 0.2) * drift) * RAD, 'YXZ');
      micNode.scale.setScalar(k.s || 1);
      laptopNode.position.set(q.p[0], q.p[1] + 4 * Math.sin(w * t + 3) * drift, q.p[2]);
      laptopNode.rotation.set(q.r[0] * RAD, q.r[1] * RAD, q.r[2] * RAD, 'YXZ');
      // The cable's ends, in the stage's own space: out of the microphone's plug, and into the laptop's side.
      micNode.updateMatrix();
      laptopNode.updateMatrix();
      cableA.set(0, mic.tail, 0).applyMatrix4(micNode.matrix);
      cableOut.set(0, -1, 0).transformDirection(micNode.matrix);
      cableB.set(side - BODY - BOOT + 8, PORT[0], PORT[1]).applyMatrix4(laptopNode.matrix);
      cableIn.set(-1, 0, 0).transformDirection(laptopNode.matrix); // straight out of the laptop's side
      // Held at a moment, or where motion is asked to be reduced, it hangs still; else it swings on from where it was.
      cable.step(cableA, cableOut, cableB, cableIn, cableLength, env.dt, env.still);
    },
    after(t) {
      // The page's pieces: on the glass, or off it.
      const sc = beam.lift, hold = t > sc.held && t < sc.back;
      for (const l of layers) {
        let o = lifted(sc, t, l.r, l.j);
        if (hold) o += 0.03 * Math.sin(TAU * (t * 0.22 + l.ph)); // held, each rides a little on its own
        st.put(l, o);
      }
      beam.draw(t, draws, state);
    },
  }, { loop: beam.length, still: beam.rest, things: { laptop, mic, cable } });
}
