#version 460 core
// The Ion Thruster name effect (lib/ui/ion_name.dart; Matt, 2026-11-30: "ion bare looks best ... add the sparks like
// plasma has ... the color of the blue flame shines on the tail end of the name"): in one pass over a box the width of
// the name and its plume, the name (a picture drawn once, already lit blue towards its end) seen through a heat haze,
// and the plume off its last letter with its hot point, shock diamonds and sparks, all from the time.
//
// Units are the box's pixels. Every size and speed is a share of the font's, so the effect looks the same at any
// resolution and on any size of name (it was tuned on a 46-point one). Output is premultiplied.
#include <flutter/runtime_effect.glsl>

// Full precision: on a phone's GPU "medium" is half precision, about three digits, which turned the time, the
// pixel positions and the sparks' hashes to noise (a white block where the end of the name was, and no plume:
// 0.12.80 on a Galaxy Fold). The desktop and the tests treat medium as full, which hid it.
precision highp float;

uniform vec2 uSize;     // the box, in pixels
uniform float uTime;    // seconds
uniform vec4 uName;     // where the name's picture is drawn: left, top, right, bottom, in pixels
uniform float uFont;    // the name's font size, in pixels
uniform float uMotion;  // 1 moving, 0 still (reduced motion)
uniform sampler2D uTex; // the name, lit, premultiplied

out vec4 fragColor;

// A hash that stays in small numbers (Dave Hoskins' hash11): the usual fract(sin(n) * 43758.5) overflows half
// precision into an invalid number, which drew a solid white block on a phone.
float hash(float n) {
  n = fract(n * 0.1031);
  n *= n + 33.33;
  n *= n + n;
  return fract(n);
}

// One layer of the plume: [len] long and [w] wide at its widest, from a point at [ex], in colour [c] at [al].
vec4 layer(vec2 q, float len, float w, vec3 c, float al) {
  if (q.x < 0.0 || q.x > len) return vec4(0.0);
  float u = q.x / len;
  // From a third of its width at the letter, swelling to all of it a third of the way along, then tapering to nothing.
  float hw = 0.5 * w * mix(0.35, 1.0, smoothstep(0.0, 0.35, u)) * pow(1.0 - smoothstep(0.3, 1.0, u), 0.7);
  float edge = 1.0 - smoothstep(hw * 0.55, hw, abs(q.y));
  float a = al * (1.0 - u) * edge;
  return vec4(c * a, a);
}

void main() {
  vec2 p = FlutterFragCoord().xy;
  float fs = uFont;
  float ex = uName.z + fs * 0.1;            // where the flame starts: just past the last letter
  float cy = (uName.y + uName.w) * 0.5 + fs * 0.04;
  float t = uTime;

  // The heat haze: faint over the whole name, rising through its right half to the strongest by the flame; past it,
  // in the plume, the full haze.
  float xs = uName.x - fs * 0.2, x0 = (uName.x + uName.z) * 0.5, x1 = ex - fs * 0.1;
  float span = step(xs, p.x) * (1.0 - smoothstep(x1, x1 + uSize.x * 0.02, p.x));
  float onName = span * (0.18 + 0.82 * smoothstep(x0, x1, p.x));
  float inPlume = smoothstep(x1, x1 + uSize.x * 0.1, p.x);
  float k = (onName * 0.36 + inPlume) * uMotion;
  float unit = fs / 46.0;
  vec2 pn = p / unit;
  vec2 d = vec2(
    sin(pn.y * 0.075 + t * 12.0 + sin(pn.x * 0.03 + t * 3.0) * 1.6),
    cos(pn.x * 0.05 - t * 9.0 + pn.y * 0.05) * 0.5) * unit * 3.2 * k;
  vec2 hp = p + d;

  // The name.
  vec2 uv = (hp - uName.xy) / (uName.zw - uName.xy);
  vec4 col = vec4(0.0);
  if (uv.x >= 0.0 && uv.x <= 1.0 && uv.y >= 0.0 && uv.y <= 1.0) col = texture(uTex, uv);

  // Left of the flame there is only the name: the plume and the sparks are not worked out there (most of the box).
  if (hp.x < ex - fs * 0.8) { fragColor = col; return; }

  // The plume, flickering.
  float flick = mix(0.85, 0.86 + 0.14 * sin(t * 23.0) + 0.07 * sin(t * 61.0) + 0.05 * sin(t * 7.0), uMotion);
  float len = fs * 3.2 * flick, th = fs * 0.5;
  vec2 q = vec2(hp.x - ex, hp.y - cy);
  vec4 f = layer(q, len, th * 1.7, vec3(0.47, 0.31, 1.0), 0.3);
  f += layer(q, len * 0.85, th * 1.15, vec3(0.27, 0.67, 1.0), 0.6);
  f += layer(q, len * 0.6, th * 0.62, vec3(0.78, 0.94, 1.0), 0.95);
  f += layer(q, len * 0.28, th * 0.3, vec3(1.0), 1.0);
  // Shock diamonds down the core.
  for (int i = 1; i <= 3; i++) {
    float fi = float(i);
    float r = th * max(0.05, 0.2 - fi * 0.03);
    vec2 e = (q - vec2(len * (0.1 + 0.1 * fi), 0.0)) / vec2(r * 1.7, r);
    float a = (0.55 - fi * 0.08) * (1.0 - smoothstep(0.6, 1.0, length(e)));
    f += vec4(vec3(a), a);
  }
  // The white-hot point it bursts from.
  float hr = length(q) / (th * 0.7);
  float hot = (1.0 - smoothstep(0.0, 1.0, hr));
  f += vec4(mix(vec3(0.27, 0.67, 1.0), vec3(1.0), 1.0 - smoothstep(0.0, 0.35, hr)) * hot * 0.8, hot * 0.8);

  // Sparks: eight at a time, each born at a place along the plume's first part, streaking off and fading in half a second.
  for (int i = 0; i < 8; i++) {
    float fi = float(i);
    float life = 0.5;
    float phase = fract(t / life + fi / 8.0);
    float cycle = floor(t / life + fi / 8.0);
    float s = cycle * 13.0 + fi * 7.0;
    vec2 v = vec2(60.0 + 90.0 * hash(s + 1.0), (hash(s + 2.0) - 0.5) * 40.0) * unit;
    vec2 a0 = vec2(ex + hash(s) * len * 0.4, cy) + v * phase * life;
    vec2 a1 = a0 - v / 60.0;
    vec2 pa = p - a1, ba = a0 - a1;
    float h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-4), 0.0, 1.0);
    float dist = length(pa - ba * h);
    float a = (1.0 - phase) * (1.0 - smoothstep(0.4, 1.2, dist / max(1.0, unit))) * uMotion;
    f += vec4(vec3(0.73, 0.88, 1.0) * a, a);
  }

  f = clamp(f, 0.0, 1.0);
  // The plume over the name: it is beside it, so where they meet it simply adds.
  fragColor = clamp(col + f * (1.0 - col.a * 0.5), 0.0, 1.0);
}
