// The sound the calls section draws: nobody's voice, only shapes that move as a voice and as music do, each a
// function of the clock so that any moment can be drawn by itself (as the hero's is: site-src/hero3d/main.js).

export const TAU = Math.PI * 2;
export const clamp01 = (x) => (x < 0 ? 0 : x > 1 ? 1 : x);
/** 0 before `a`, 1 after `b`, eased between. */
export const smooth = (a, b, x) => { const t = clamp01((x - a) / (b - a)); return t * t * (3 - 2 * t); };
/** 1 from `a` to `b`, eased over `f` seconds at each end. */
export const during = (t, a, b, f = 0.3) => smooth(a, a + f, t) * (1 - smooth(b - f, b, t));

/** How loud a voice is at second `t`, 0 to 1: syllables in runs, with breaths between, no two voices alike (`seed`). */
export function speech(t, seed = 0) {
  const syllable = 0.5 + 0.5 * Math.sin(TAU * (2.9 * t + seed * 0.37));
  const phrase = 0.5 + 0.5 * Math.sin(TAU * (0.83 * t + seed * 0.61) + 1.3 * Math.sin(TAU * 0.21 * t + seed));
  const grain = 0.5 + 0.5 * Math.sin(TAU * (6.7 * t + seed * 0.13));
  return clamp01(0.16 + 0.84 * Math.pow(syllable, 1.5) * (0.3 + 0.7 * phrase)) * (0.86 + 0.14 * grain);
}

/** How loud music is at `t`: full, with a beat in it, and never falling away as a voice does between words. */
export function music(t) {
  return 0.74 + 0.16 * Math.sin(TAU * 1.9 * t) * Math.sin(TAU * 0.5 * t) + 0.08 * Math.sin(TAU * 7.3 * t);
}

/** The wave itself at `x` along its way (0 to 1) at second `t`, -1 to 1. A voice is a few slow turns; music is many
 *  close ones; `ch` tells the left channel from the right, which in music are not the same wave. */
export function carrier(x, t, kind, ch = 0) {
  if (kind === 'music') {
    return 0.5 * Math.sin(TAU * (9 * x - 3.1 * t) + ch * 2.1) + 0.3 * Math.sin(TAU * (17 * x - 5.3 * t) + 1 + ch * 3.3) + 0.2 * Math.sin(TAU * (29 * x - 8.9 * t) + ch * 4.7);
  }
  return 0.62 * Math.sin(TAU * (5 * x - 2.4 * t) + ch * 0.5) + 0.38 * Math.sin(TAU * (11 * x - 4.3 * t) + 1.1 + ch * 0.8);
}
