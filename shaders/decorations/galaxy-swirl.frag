#version 460 core
// A profile picture decoration (lib/ui/shader_cosmetics.dart; Matt, 2026-12-01, chosen from the "Decorations and Profile Effects" page).
// Galaxy Swirl: A spiral galaxy turning round the picture, its arms dusted with stars.
// It plays, winds down in its own way (its arms wind in tight and are drawn into the picture), rests, and comes back the same way: life() says how
// far along, from uC, the seconds into its cycle. Lengths are in the page's units: p is 1 across the box, which is the picture 0.6 across.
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

vec4 fx(vec2 uv, vec2 p, float t) { float r = length(p), a = atan(p.y, p.x);
  float L = life(uC);
  float arms = pow(.5 + .5 * sin(a * 2. - log(r + .01) * (7. + (1. - L) * 12.) + t * .6 + (1. - L) * 5.), 3.);
  float dust = fbm(vec2(a * 3. - t * .3, r * 9.));
  float fall = smoothstep(RA + .2 * L + .004, RA + .02 * L, r) * outside(r) * smoothstep(0., .2, L);
  vec3 c = mix(vec3(.25, .1, .6), vec3(.95, .7, 1.), arms) * arms * fall * (.6 + dust);
  float st = step(.985, hash(floor(p * 90.))) * (.5 + .5 * sin(t * 3. + hash(floor(p * 90.)) * 20.));
  return glow((c + vec3(st) * fall) * 1.2); }

void main() { vec2 f = FlutterFragCoord().xy - uOrigin; vec2 fc = vec2(f.x, uSize.y - f.y);
  vec2 uv = fc / uSize; vec2 p = (fc - .5 * uSize) / min(uSize.x, uSize.y);
  // Faded out before the box's edges, so a glow that reaches them never stops in a hard line.
  fragColor = clamp(fx(uv, p, uT), 0., 1.) * smoothstep(.5, .43, max(abs(p.x), abs(p.y))); }
