#version 460 core
// A gift name effect (lib/ui/shader_name.dart; Matt, 2026-11-30, chosen from the "Gift Name Effects" preview page).
// Gold Drip: Liquid gold letters with drops forming on their undersides and dripping down.
// Every length is in the preview's pixels (a name 80 of them tall), turned into the app's by uUnit, so it looks the
// same at any size.
#include <flutter/runtime_effect.glsl>

precision highp float;

uniform vec2 uBox;    // the box drawn in, in the canvas's units (the name and the room round it)
uniform vec2 uOrigin; // its top left
uniform float uUnit;  // canvas units to a preview pixel
uniform vec4 uName;   // where the name's picture is, in preview pixels, y up: left, bottom, right, top
uniform float uT;     // seconds, kept small
uniform float uLight; // 1 on a light look
uniform sampler2D uTex; // the name, white on clear

out vec4 fragColor;

#define uRes (uBox / uUnit)
#define INK mix(vec3(.96), vec3(.07), uLight)
#define SPAN ((uName.z - uName.x) * .5 / uRes.y)
vec2 FC() { vec2 f = FlutterFragCoord().xy - uOrigin; return vec2(f.x, uBox.y - f.y) / uUnit; }
float M(vec2 uv) { vec2 t = (uv * uRes - uName.xy) / (uName.zw - uName.xy); if (t.x < 0. || t.y < 0. || t.x > 1. || t.y > 1.) return 0.; return texture(uTex, vec2(t.x, 1. - t.y)).a; }
float B(vec2 uv, float r) { vec2 px = r / uRes; float s = M(uv) * .2;
  s += (M(uv + vec2(px.x, 0.)) + M(uv - vec2(px.x, 0.)) + M(uv + vec2(0., px.y)) + M(uv - vec2(0., px.y))) * .12;
  s += (M(uv + px) + M(uv - px) + M(uv + vec2(px.x, -px.y)) + M(uv + vec2(-px.x, px.y))) * .08; return s; }
float G(vec2 uv, float r) { return B(uv, r) * .55 + B(uv, r * 2.2) * .45; }
float hash(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float noise(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3. - 2. * f);
  return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y); }
float fbm(vec2 p) { float v = 0., a = .5; for (int i = 0; i < 5; i++) { v += a * noise(p); p = p * 2.02 + vec2(1.7, 9.2); a *= .5; } return v; }
vec3 pal(float t, vec3 a, vec3 b, vec3 c, vec3 d) { return a + b * cos(6.28318 * (c * t + d)); }
float vor(vec2 p, out vec2 id) { vec2 i = floor(p), f = fract(p); float d = 8.; id = i;
  for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) { vec2 g = vec2(float(x), float(y)); vec2 r = g + vec2(hash(i + g), hash(i + g + 19.19)) - f; float dd = dot(r, r); if (dd < d) { d = dd; id = i + g; } }
  return sqrt(d); }
vec4 fx(vec2 uv, vec2 p) { float m = M(uv); float col = floor(FC().x / 9.); float h = hash(vec2(col, 4.)); float cyc = fract(uT * (.25 + h * .3) + h);
  float narrow = smoothstep(.3, 0., abs(fract(FC().x / 9.) - .5)); float s = 0.;
  for (int i = 0; i < 5; i++) { s = max(s, M(uv + vec2(0., cyc * .3 * float(i) / 4.))); }
  float drip = s * (1. - m) * narrow * step(.65, h) * (1. - cyc * .6); vec3 gold = mix(vec3(.8, .55, .1), vec3(1., .9, .5), fbm(p * 10. + uT * .2));
  return vec4(gold * m + gold * drip, max(m, drip)); }

void main() { vec2 fc = FC(); vec2 uv = fc / uRes; vec2 p = (fc - .5 * uRes) / uRes.y; vec4 c = fx(uv, p);
  // Faded out towards the box's edges, so light that reaches them never stops in a hard line.
  c *= smoothstep(0., .08, uv.x) * smoothstep(1., .92, uv.x) * smoothstep(0., .16, uv.y) * smoothstep(1., .84, uv.y);
  fragColor = vec4(clamp(c.rgb, 0., 1.) * step(0.001, c.a), clamp(c.a, 0., 1.)); }
