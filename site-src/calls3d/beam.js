// The beam: the microphone stands at the left, the laptop at the right, and what is said into the one crosses to
// the other as a wave on a line of light, the two channels side by side. Then Music mode goes on and the wave fills
// out: the microphone as it is, the left channel plainly not the right, and the ring round its ball lit.
//
// Both are yours. On the laptop is the space, as the app has it: your own row there talks when the wave has crossed.
import { Vector3 } from 'three';
import { carrier, during, music, speech } from './signal.js';
import { person, talk } from './space.js';

/** The loop, in seconds. */
const L = 12;
/** How long the sound takes to cross, as it is drawn. */
const CROSS = 0.8;

// What is heard when: you speaking, a breath, then Music mode and something played.
const you = (t) => during(t, 0.5, 5.2) * speech(t, 1);
const MUSIC = [6.3, 11.3];
const tuned = (t) => during(t, MUSIC[0], MUSIC[1], 0.4);
const played = (t) => tuned(t) * music(t);

const a = new Vector3(), b = new Vector3(), at = {};

export default {
  length: L,
  /** The moment shown where motion is asked to be reduced: you, mid-sentence, the page apart. */
  rest: 3.1,
  /** The laptop's page taken apart, in seconds: when its pieces leave the glass (out), when they are all out
   *  (held), when they are drawn back (back) and when the last has landed (home); and how much further the stage
   *  tilts and turns meanwhile, in degrees. They are out from just after you begin to speak until the loop is
   *  nearly round. */
  lift: { out: 1.1, held: 2.5, back: 10.2, home: 11.2, tilt: 3, yaw: -9 },
  /** Where the two stand, in the stage's own lengths (the laptop is 780 across): each one's place and its turn in
   *  degrees; the microphone's size; how far the lid is open; what the camera looks at; how much room it all takes
   *  (the stage is fitted to that); and the stage's own tilt and tur.
   *
   *  The microphone stands clear of the laptop, in front of its deck's near corner where the stage is small and the
   *  two are close (Matt, 2026-11-28: "on a small display the microphone clips the laptop": its handle went through
   *  the deck there, by 31 of these lengths at the worst of its ride). Measured through the loop, the least air
   *  between the two is 27 wide and 84 small. */
  place(small) {
    return small
      ? { mic: { p: [-340, 215, 380], r: [4, -24, -11], s: 1.25 }, laptop: { p: [105, -200, -240], r: [0, -16, 0], lid: 104 }, look: [5, 70, 0], span: [900, 940], tilt: 10, yaw: 0 }
      : { mic: { p: [-430, 240, 250], r: [4, -24, -11], s: 1.5 }, laptop: { p: [170, -200, -200], r: [0, -16, 0], lid: 104 }, look: [-10, 70, 0], span: [1000, 900], tilt: 10, yaw: 0 };
  },
  setup(api) {
    return {
      halo: api.shape('path', 'c3-halo'),
      way: api.shape('path', 'c3-way'),
      left: api.shape('path', 'c3-wave'),
      right: api.shape('path', 'c3-wave c3-wave--r'),
      you: person(api.one('.c3-screen[data-screen="laptop"] .c3-pane'), 'you'),
      rate: api.one('.c3-tag[data-tag="rate"]'),
      mode: null,
    };
  },
  draw(t, api, s) {
    const on = t >= MUSIC[0] && t < MUSIC[1], m = tuned(t);
    // --- the line, from the crown of the microphone's ball to the top of the laptop's lid -------------------------
    api.mic.top(a, 1.08);
    api.on('laptop', api.screens.laptop.w / 2, -24, b, 6);
    const reach = 17 * api.zoom + 6, apart = (1.5 + 8 * m) * (0.6 + api.zoom * 0.7);
    const wave = (ch) => (x) => {
      const then = t - x * CROSS;
      return ((you(then) * carrier(x, t, 'voice', ch) + played(then) * carrier(x, t, 'music', ch)) * reach + (ch ? apart : -apart)) * Math.sqrt(Math.sin(Math.PI * x));
    };
    // A tall arch (Matt, 2026-11-28: "make the arch a bit taller on the beam"); less tall on a phone, where what
    // is over the stage is the section's own list and the labels have to stand between the two.
    const rise = api.small ? 215 : 290;
    api.arc(s.way, a, b, rise, 60, null, at);
    api.arc(s.halo, a, b, rise, 40, null);
    api.arc(s.left, a, b, rise, 130, wave(0));
    api.arc(s.right, a, b, rise, 130, wave(1));
    const mid = t - CROSS / 2;
    s.halo.style.opacity = (0.06 + 0.22 * (you(mid) + played(mid))).toFixed(3);
    api.mic.glow(m);

    // --- the laptop has it: your row in the space talks once the wave has crossed -------------------------------
    talk(api, s.you, you(t - CROSS) + played(t - CROSS));
    if (on !== s.mode) {
      s.mode = on;
      s.rate.classList.toggle('is-gold', on);
      s.rate.querySelector('.js-words').textContent = on ? 'Music mode: the mic, untouched' : 'Stereo · 48 kHz · 510 kb/s';
      api.retag('rate');
    }
    // --- the labels: over the line's middle ------------------------------------------------------------------------
    const up = api.small ? 0.8 : 1;
    api.tag('rate', at.x, at.y - 28 * up - reach, 1);
    api.tag('seal', at.x, at.y - 74 * up - reach, 1);
  },
};
