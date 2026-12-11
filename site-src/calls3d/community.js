// The community section's picture: the hero's phone (the Duo, shut) standing in space with Uplink's chat on its
// outer screen as an app built on the SDK has it, a trading desk's channel as the example, its messages and events
// coming in as they would (Matt, 2026-12-10: "show the phone screen on the duo going by in real time with a loop of
// trader messages and events"; "show trading as the example on the phone").
//
// It stands on a stage (./stage.js, which says how one is made). The phone is WebGL: /model/duo.bin where the site
// has it (../hero3d/duo.js), the plain foldable of ../hero3d/phone.js where it has not. On its outer screen is the
// channel in HTML (.c3-screen[data-screen="cover"] in site/index.html, styled in site/mock/community3d.css): each
// message and event a `.cm-item` with the second it arrives at (data-at), shown from then on, so the feed fills and
// scrolls as a live one does and starts over with the loop.
//
// Everything is a function of one clock, so any moment can be drawn by itself: `?m3t=12` on the page's address holds
// it at that second, and window.__m3 has seek(t) and play() for the console. Nothing follows the pointer.
import { Group, Vector3 } from 'three';
import { makeStage, RAD, clamp01, io } from './stage.js';

const LOOP = 30;

export function startCommunity(stageEl, host, duo) {
  const st = makeStage({ stage: stageEl, host, hold: 'm3t', flat: 'm3flat', handle: '__m3' });
  const { world, rig } = st;

  duo.setFold(0); // shut: the outer screen, a phone's
  if (duo.setFinish) duo.setFinish(false);
  const node = new Group();
  node.add(duo.group);
  world.add(node);

  const [w, h] = duo.screens.cover;
  const page = st.screen('cover', host.querySelector('.c3-screen[data-screen="cover"]'), duo.anchors.cover, w, h);
  const feed = page.el.querySelector('.cm-feed');
  const items = [...page.el.querySelectorAll('.cm-item')].map((el) => ({ el, at: parseFloat(el.dataset.at) || 0, on: null }));

  const c = new Vector3();
  st.start({
    place(small) {
      duo.centre(0, c);
      const [sw, sh] = duo.span(0);
      return { look: [c.x, c.y, c.z], span: [sw * (small ? 1.25 : 1.45), sh * 1.18] };
    },
    frame(t, env) {
      const k = (2 * Math.PI) / LOOP, drift = env.small ? 0.5 : 1;
      // It turns a little, slowly, and comes round with the loop: toward the words, a touch from below.
      const yaw = -16 + 7 * Math.sin(k * t) * drift;
      const tilt = 5 + 2.5 * Math.sin(2 * k * t + 0.8) * drift;
      rig.rotation.set(tilt * RAD, yaw * RAD, -2 * RAD, 'YXZ');
      node.position.set(0, 10 * Math.sin(2 * k * t + 2) * drift, 0);
    },
    after(t) {
      // The feed: what has arrived by now, the newest at the foot; the whole of it fades and starts over as the
      // loop comes round.
      for (const it of items) {
        const on = t >= it.at;
        if (on !== it.on) { it.on = on; it.el.classList.toggle('is-in', on); }
      }
      const fade = 1 - io(clamp01((t - (LOOP - 0.8)) / 0.8));
      const o = fade.toFixed(3);
      if (feed.__o !== o) { feed.__o = o; feed.style.opacity = o; }
    },
  }, { loop: LOOP, still: 26, things: { duo } });
}
