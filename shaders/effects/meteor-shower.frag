#version 460 core
// A profile effect (lib/ui/shader_cosmetics.dart; Matt, 2026-12-01, chosen from the "Decorations and Profile Effects" page).
// Meteor Shower: Meteors streaking diagonally across the card with burning tails.
// It plays, winds down in its own way (fewer and fewer set out, and those already falling finish), rests, and comes back the same way: life() says how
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

vec4 fx(vec2 uv, vec2 p, float t) { vec3 c = vec3(0.); vec2 dir = normalize(vec2(-1., -.6));
  for (int i = 0; i < 8; i++) { float f = float(i); float sp = .35 + h1(f) * .25; float k = t * sp + h1(f + 1.);
    float ph = fract(k); float id = floor(k);
    float on = step(h1(id * 1.7 + f * .37 + .5) * .9, life(uC - ph / sp) - .05);
    vec2 s = vec2(1.2 - ph * 1.8 + h1(f + 2.) * .6, 1.1 - ph * 1.1 + h1(f + 3.) * .5);
    vec2 d = uv - s; float al = dot(d, -dir); float ac = length(d + dir * al);
    float tail = smoothstep(.003, 0., ac) * smoothstep(.25, 0., al) * step(0., al);
    float head = smoothstep(.008, 0., length(d));
    c += mix(vec3(1., .5, .15), vec3(1., .95, .8), tail) * (tail * .9 + head * 1.5) * on; }
  return glow(c); }

void main() { vec2 f = FlutterFragCoord().xy - uOrigin; vec2 fc = vec2(f.x, uSize.y - f.y);
  vec2 uv = fc / uSize; vec2 p = (fc - .5 * uSize) / min(uSize.x, uSize.y);
  fragColor = clamp(fx(uv, p, uT), 0., 1.); }
