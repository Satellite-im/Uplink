#version 460 core
// A profile effect (lib/ui/shader_cosmetics.dart; Matt, 2026-12-01, chosen from the "Decorations and Profile Effects" page).
// Fireworks: Fireworks bursting across the card in coloured sparks.
// It plays, winds down in its own way (fewer go up, and the last ones burst and fall away), rests, and comes back the same way: life() says how
// far along, from uC, the seconds into its cycle. Lengths are in the page's units: uv is 0 to 1 across the card, y up.
#include <flutter/runtime_effect.glsl>

precision highp float;

uniform vec2 uSize;   // the box drawn in, in the canvas's units
uniform vec2 uOrigin; // its top left
uniform float uT;     // seconds, kept small
uniform float uC;     // seconds into its cycle; below 0, held at its fullest (motion turned down)

out vec4 fragColor;

#define PI 3.14159265
#define TAU 6.2831853
#define uRes uSize
float hash(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float h1(float n) { n = fract(n * .1031); n *= n + 33.33; n *= n + n; return fract(n); }
float noise(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3. - 2. * f);
  return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y); }
float fbm(vec2 p) { float v = 0., a = .5; for (int i = 0; i < 5; i++) { v += a * noise(p); p *= 2.03; a *= .5; } return v; }
vec3 hsv(float h, float s, float v) { vec3 k = clamp(abs(mod(h * 6. + vec3(0., 4., 2.), 6.) - 3.) - 1., 0., 1.); return v * mix(vec3(1.), k, s); }
vec4 glow(vec3 c) { c = clamp(c, 0., 1.); return vec4(c, max(c.r, max(c.g, c.b))); }
float ring(float r, float r0, float w) { return smoothstep(w, 0., abs(r - r0)); }
// The picture's circle: .30 of the box's half-width out from its middle. A decoration lives outside it.
const float RA = .30;
float outside(float r) { return smoothstep(RA - .004, RA + .01, r); }
// The cycle, as ShaderCycle has it: played, wound down, at rest, wound up.
const float PLAY = 7., DOWN = 2.2, REST = 7., UP = 1.8, PERIOD = 18.;
float life(float c) {
  if (uC < 0.) return 1.;
  c = mod(c, PERIOD);
  if (c < PLAY) return 1.;
  c -= PLAY;
  if (c < DOWN) return 1. - smoothstep(0., 1., c / DOWN);
  c -= DOWN;
  if (c < REST) return 0.;
  return smoothstep(0., 1., (c - REST) / UP);
}

vec4 fx(vec2 uv, vec2 p, float t) { vec3 c = vec3(0.); vec2 asp = vec2(1., uRes.y / uRes.x);
  for (int k = 0; k < 5; k++) { float fk = float(k); float tt = t * .35 + fk * .2; float ph = fract(tt); float id = floor(tt);
    float on = step(h1(id + fk * 11. + .3) * .9, life(uC - ph / .35) - .05);
    vec2 o = vec2(.2 + h1(id + fk * 5.) * .6, .5 + h1(id + fk * 5. + 1.) * .35); vec3 col = hsv(h1(id + fk * 5. + 2.), .65, 1.);
    vec3 b = vec3(0.);
    for (int i = 0; i < 30; i++) { float f = float(i); float a = f / 30. * TAU + h1(f + id) * .1; float sp = .8 + .2 * h1(f * 3. + id);
      vec2 s = o + vec2(cos(a), sin(a)) / asp * sqrt(ph) * .2 * sp - vec2(0., ph * ph * .08); float d = length((uv - s) * asp);
      b += col * (smoothstep(.008, .003, d) + .004 / (d + .004) * .12) * (1. - ph) * (1. - ph) * 1.6; }
    b += col * .03 / (length((uv - o) * asp) + .03) * .4 * exp(-ph * 8.);
    c += b * on; }
  return glow(c); }

void main() { vec2 f = FlutterFragCoord().xy - uOrigin; vec2 fc = vec2(f.x, uSize.y - f.y);
  vec2 uv = fc / uSize; vec2 p = (fc - .5 * uSize) / min(uSize.x, uSize.y);
  fragColor = clamp(fx(uv, p, uT), 0., 1.); }
