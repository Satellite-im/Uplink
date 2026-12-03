#version 460 core
// The panels of the nameplates that move (lib/ui/name_tag_inline.dart; Matt, 2026-12-02: "I want more advanced
// nameplates and ones with GPU shader effects"): one shader, many effects, chosen by uMode. It fills the plate's panel,
// which the app has already cut to the plate's shape; the name is drawn over it. Every length is in plate heights, so
// an effect looks the same on a small plate and a large one.
#include <flutter/runtime_effect.glsl>

precision highp float;

uniform vec2 uBox;    // the panel, in canvas units
uniform vec2 uOrigin; // its top left
uniform float uT;     // seconds
uniform float uMode;  // which effect
uniform vec3 uA;      // the plate's colours: its first, second and third
uniform vec3 uB;
uniform vec3 uC;
uniform float uSeed;  // a number of the plate's own, so two plates of one effect differ

out vec4 fragColor;

#define TAU 6.2831853

float hash(vec2 p) { p = fract(p * vec2(123.34, 456.21) + uSeed * .137); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float noise(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3. - 2. * f);
  return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y); }
float fbm(vec2 p) { float v = 0., a = .5; for (int i = 0; i < 5; i++) { v += a * noise(p); p = p * 2.03 + vec2(1.7, 9.2); a *= .5; } return v; }
vec3 hue(float h) { return clamp(abs(fract(h + vec3(0., 2. / 3., 1. / 3.)) * 6. - 3.) - 1., 0., 1.); }
vec3 three(float t) { t = clamp(t, 0., 1.); return t < .5 ? mix(uA, uB, t * 2.) : mix(uB, uC, t * 2. - 1.); }

void main() {
  vec2 f = FlutterFragCoord().xy - uOrigin;
  // p: x along the plate from its left end, y down, both in plate heights; w: how long the plate is.
  vec2 p = f / uBox.y;
  float w = uBox.x / uBox.y;
  float t = uT;
  int m = int(uMode + .5);
  vec3 c = uA;

  if (m == 0) {
    // Plasma: the plate's three colours folding into each other.
    float v = sin(p.x * 3. + t) + sin((p.y * 4. + t * .7) * 1.3) + sin((p.x * 2. + p.y * 3. + t * 1.3) * .9) + sin(length(p - vec2(w * .5 + sin(t * .4) * w * .3, .5)) * 5. - t * 1.6);
    c = three(.5 + .25 * v);
  }
  if (m == 1) {
    // Aurora: curtains of light drifting across a night sky.
    vec3 sky = mix(uA * .35, uA * .15, p.y);
    float x = p.x * 1.4 + fbm(vec2(p.x * .8, t * .15)) * 1.5;
    float band = pow(.5 + .5 * sin(x * 3.2 + t * .6), 3.) * smoothstep(1.1, .1, p.y) * (.6 + .6 * fbm(vec2(p.x * 3., p.y * 6. - t * .5)));
    c = sky + mix(uB, uC, smoothstep(.2, .9, p.y + .2 * sin(x))) * band * 1.4;
  }
  if (m == 2) {
    // Holo foil: rainbow sheen sliding with the light, over a pale plate.
    float h = p.x * .35 + p.y * .25 + t * .12 + .15 * fbm(p * 4.);
    vec3 foil = hue(h) * .55 + .45;
    float sweep = smoothstep(.25, 0., abs(fract((p.x - p.y * .6) / 3. - t * .25) - .5) * 3.);
    c = mix(uA, foil, .75) + sweep * .45;
  }
  if (m == 3) {
    // Fire: flames rising from the plate's foot.
    vec2 q = vec2(p.x * 2.2, p.y * 1.6 + t * 1.4);
    float n = fbm(q) * 1.1 + fbm(q * 2. + 3.) * .4;
    float heat = clamp(n * (1.25 - (1. - p.y)) * 1.4 + (p.y - .45) * .9, 0., 1.);
    c = mix(uA * .25, mix(uB, uC, smoothstep(.55, 1., heat)), smoothstep(.15, .7, heat));
  }
  if (m == 4) {
    // Lightning: bolts running along a dark plate, flickering.
    c = uA * .22;
    for (int i = 0; i < 3; i++) {
      float fi = float(i);
      float y = .5 + .32 * (fbm(vec2(p.x * 2.5 + fi * 7., t * 2.3 + fi * 3.)) - .5) * 2.;
      float flick = step(.35, noise(vec2(t * 6. + fi * 11., fi)));
      float d = abs(p.y - y);
      c += uB * (.012 / (d + .012)) * .6 * flick + uC * smoothstep(.02, 0., d) * flick;
    }
  }
  if (m == 5) {
    // Warp: stars streaking past.
    c = mix(uA * .3, uA * .12, abs(p.y - .5) * 2.);
    for (int i = 0; i < 3; i++) {
      float fi = float(i);
      float speed = 1.5 + fi * 1.4;
      vec2 g = vec2((p.x + t * speed) * (1.5 + fi), p.y * (6. + fi * 3.));
      vec2 cell = floor(g);
      float r = hash(cell + fi * 17.);
      vec2 local = fract(g) - vec2(.5);
      float streak = smoothstep(.5, 0., abs(local.x) * .6) * smoothstep(.12, 0., abs(local.y)) * step(.82, r);
      c += mix(uB, uC, r) * streak * (.5 + fi * .3);
    }
  }
  if (m == 6) {
    // Liquid chrome: bright and dark bands of a polished metal, rippling.
    float v = p.y * 2.4 + .55 * sin(p.x * 2.2 + t * 1.2) + .35 * fbm(vec2(p.x * 1.5 - t * .4, p.y * 2.));
    float b = .5 + .5 * sin(v * 3.6);
    c = mix(uA * .35, mix(uB, vec3(1.), .55), pow(b, 1.6)) + uC * pow(max(0., sin(v * 3.6 + 1.)), 18.) * .6;
  }
  if (m == 7) {
    // Lava lamp: soft blobs rising and sinking.
    float v = 0.;
    for (int i = 0; i < 5; i++) {
      float fi = float(i);
      vec2 o = vec2(mod(fi * 1.7 + hash(vec2(fi, 2.)) * w, w + .6) - .3, .5 + .55 * sin(t * (.4 + fi * .13) + fi * 2.));
      v += .07 / dot(p - o, p - o);
    }
    c = mix(uA, mix(uB, uC, smoothstep(1.5, 3., v)), smoothstep(.8, 1.2, v));
  }
  if (m == 8) {
    // Code rain: columns of glyphs falling and fading.
    vec2 g = vec2(p.x * 6., p.y * 5.);
    float col = floor(g.x);
    float speed = 1.5 + hash(vec2(col, 1.)) * 2.5;
    float y = g.y - t * speed - hash(vec2(col, 3.)) * 20.;
    float row = floor(y);
    float tail = fract(-y / 8.);
    float glyph = step(.35, hash(vec2(col, row) + floor(t * 6. + col)));
    vec2 inner = fract(g);
    float box = step(.15, inner.x) * step(inner.x, .85) * step(.1, inner.y) * step(inner.y, .9);
    c = uA * .18 + uB * glyph * box * pow(tail, 2.5) + uC * glyph * box * step(.95, tail);
  }
  if (m == 9) {
    // Caustics: light through moving water.
    vec2 q = p * 3.;
    float v = 0.;
    for (int i = 0; i < 3; i++) {
      float fi = float(i);
      q += vec2(sin(q.y * 1.3 + t * (.8 + fi * .2)), cos(q.x * 1.1 - t * (.7 + fi * .3))) * .5;
      v += abs(sin(q.x + q.y));
    }
    v = pow(1. - v / 3., 4.);
    c = mix(uA, uB, p.y) + uC * v * 1.6;
  }
  if (m == 10) {
    // Galaxy: a slow spiral of dust and stars, the dust swirling and the stars twinkling. Each motion turns a whole
    // number of times in ten seconds (plateLoop, lib/ui/name_tags.dart), so the galaxy comes round without a jump.
    float spin = t * TAU / 10.;
    vec2 o = vec2(w * .5, .5);
    vec2 d = (p - o) * vec2(.55, 1.);
    float a = atan(d.y, d.x), r = length(d);
    float arm = .5 + .5 * sin(a * 2. - log(r + .02) * 4. + spin);
    float dust = fbm(vec2(a * 2., r * 6.) + .45 * vec2(cos(spin), sin(spin))) * arm;
    vec2 cell = floor(p * 40.);
    float twinkle = .35 + .65 * (.5 + .5 * sin(spin * (2. + floor(hash(cell + 3.) * 4.)) + hash(cell + 7.) * TAU));
    c = mix(uA * .2, uB, dust * 1.4) + uC * smoothstep(.25, 0., r) * .6 + step(.985, hash(cell)) * .8 * twinkle;
  }
  if (m == 11) {
    // Glitch: a calm plate, broken now and then into shifted slices with the colours split.
    float burst = step(.7, noise(vec2(t * 3., 1.)));
    float slice = floor(p.y * 7.);
    float shift = (hash(vec2(slice, floor(t * 12.))) - .5) * .5 * burst;
    vec2 q = vec2(p.x + shift, p.y);
    float stripes = .5 + .5 * sin(q.x * 9. + t * 2.);
    vec3 base = mix(uA, uA * 1.4, stripes * .3);
    c = base + vec3(uB.r, 0., 0.) * burst * step(.5, hash(vec2(slice, 3.))) + vec3(0., uC.g, uC.b) * burst * step(.5, hash(vec2(slice, 5.))) * .7;
  }
  if (m == 12) {
    // Rainbow: colour flowing along the plate.
    c = mix(hue(p.x * .18 - t * .15 + p.y * .1), vec3(1.), .12) * mix(1., .78, p.y);
  }
  if (m == 13) {
    // Nebula: coloured cloud drifting, a few stars in it.
    float n = fbm(p * 2.2 + vec2(t * .08, -t * .05));
    float n2 = fbm(p * 4. - vec2(t * .1, 0.) + n * 2.);
    c = mix(uA * .3, mix(uB, uC, n2), smoothstep(.3, .85, n)) + step(.99, hash(floor(p * 50.))) * .9;
  }
  if (m == 14) {
    // Glitter: a fine sparkle twinkling over the plate's colour.
    vec2 g = floor(p * 26.);
    float r = hash(g);
    float tw = pow(max(0., sin(t * (2. + r * 4.) + r * TAU)), 12.);
    c = mix(uA, uB, p.x / w) * (.85 + .15 * r) + uC * tw * step(.55, r) * 1.2;
  }
  if (m == 15) {
    // CRT: a glowing screen, its lines and a roll bar passing down it.
    float lines = .82 + .18 * sin(f.y * 1.6);
    float roll = smoothstep(.12, 0., abs(fract(p.y * .5 - t * .3) - .5)) * .25;
    float flick = .96 + .04 * noise(vec2(t * 30., 0.));
    c = mix(uA, uB, smoothstep(0., 1., p.x / w)) * lines * flick + uC * roll;
  }
  if (m == 16) {
    // Ripples: rings spreading from the plate's left end.
    float r = length((p - vec2(0., .5)) * vec2(.6, 1.));
    float ring = .5 + .5 * sin(r * 14. - t * 4.);
    c = mix(uA, uB, ring * smoothstep(w * .9, 0., r)) + uC * pow(ring, 12.) * .35;
  }
  if (m == 17) {
    // Crystal: cells of a cut stone, each catching the light in turn.
    vec2 g = p * vec2(3.5, 3.5);
    vec2 i = floor(g), fr = fract(g);
    float d = 9., id = 0.;
    for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
      vec2 o = vec2(float(x), float(y));
      vec2 pt = o + vec2(hash(i + o), hash(i + o + 7.)) - fr;
      float dd = dot(pt, pt);
      if (dd < d) { d = dd; id = hash(i + o + 3.); }
    }
    float glint = pow(.5 + .5 * sin(t * 1.8 + id * TAU), 8.);
    c = mix(uA, uB, id) + uC * glint * .8 + sqrt(d) * .12;
  }
  if (m == 18) {
    // Sunburst: rays turning slowly about the plate's left end.
    vec2 d = p - vec2(-.2, .5);
    float a = atan(d.y, d.x);
    float ray = step(.5, fract(a * 4. / TAU * 3. + t * .15));
    c = mix(uA, uB, ray * .6) + uC * smoothstep(1.5, 0., length(d)) * .45;
  }
  if (m == 19) {
    // Sheen: a rich gradient with a band of light sweeping along it every few seconds.
    float sweep = smoothstep(.22, 0., abs(p.x - p.y * .5 - mod(t * 1.6, w + 4.) + 1.5));
    c = mix(mix(uA, uB, p.x / w), uA * .6, p.y * .6) + uC * sweep * .9;
  }
  if (m == 20) {
    // Snowfall: flakes drifting down past a cold plate.
    c = mix(uA, uB, p.y);
    for (int i = 0; i < 3; i++) {
      float fi = float(i);
      vec2 g = vec2(p.x * (4. + fi * 3.) + sin(t * .5 + fi + p.y * 3.) * .3, p.y * (4. + fi * 3.) - t * (.6 + fi * .4));
      vec2 cell = floor(g), fr = fract(g) - .5;
      float r = hash(cell + fi * 13.);
      c += uC * smoothstep(.12 - fi * .03, 0., length(fr - vec2(r - .5, 0.) * .5)) * step(.5, r) * (.8 - fi * .2);
    }
  }
  if (m >= 21) {
    // Prism: bands of split light leaning across the plate, drifting.
    float v = p.x * .9 - p.y * .7 + t * .4;
    vec3 bands = hue(fract(v * .5)) * smoothstep(.5, 0., abs(fract(v) - .5)) * .6;
    c = mix(uA, uB, p.x / w) * .9 + bands + uC * .1;
  }

  fragColor = vec4(clamp(c, 0., 1.), 1.);
}
