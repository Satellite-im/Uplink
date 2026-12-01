#version 460 core
// A profile effect (lib/ui/shader_cosmetics.dart; Matt, 2026-12-01, chosen from the "Decorations and Profile Effects" page).
// Thunderstorm: Dark clouds at the top, with lightning flashing through them every few seconds.
// It plays, winds down in its own way (the lightning stops and the clouds break up from below), rests, and comes back the same way: life() says how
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

vec4 fx(vec2 uv, vec2 p, float t) { float L = life(uC - (1. - uv.y) * .4 - fbm(uv * 4.) * .8);
  float n = fbm(vec2(uv.x * 3. + t * .05, uv.y * 2.));
  float cloud = smoothstep(.35 + .5 * (1. - L), .7 + .3 * (1. - L), n) * smoothstep(.45, .95, uv.y);
  float tt = floor(t * .8); float ft = fract(t * .8);
  float flash = step(.35, h1(tt)) * (smoothstep(0., .02, ft) * smoothstep(.15, .02, ft) + smoothstep(.2, .22, ft) * smoothstep(.3, .22, ft) * .6) * step(.85, life(uC));
  float x = h1(tt + 1.) * .6 + .2; float bolt = 0.; float px = x;
  for (int i = 0; i < 8; i++) { float y0 = 1. - float(i) * .09; float y1 = y0 - .09; float nx = px + (h1(tt + float(i)) - .5) * .08;
    vec2 a = vec2(px, y0), b = vec2(nx, y1); vec2 pa = uv - a, ba = b - a; float hh = clamp(dot(pa, ba) / dot(ba, ba), 0., 1.);
    bolt += .0015 / (length(pa - ba * hh) + .0015); px = nx; }
  vec3 c = vec3(.42, .45, .55) * cloud * (.65 + flash) + vec3(.7, .8, 1.) * bolt * flash * .5 + vec3(.5, .55, .7) * flash * .15;
  return vec4(c, max(cloud * .85, max(bolt * flash * .5, flash * .15))); }

void main() { vec2 f = FlutterFragCoord().xy - uOrigin; vec2 fc = vec2(f.x, uSize.y - f.y);
  vec2 uv = fc / uSize; vec2 p = (fc - .5 * uSize) / min(uSize.x, uSize.y);
  fragColor = clamp(fx(uv, p, uT), 0., 1.); }
