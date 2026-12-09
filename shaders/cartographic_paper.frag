#include <flutter/runtime_effect.glsl>

uniform float uWidth;
uniform float uHeight;
uniform float uCameraX;
uniform float uCameraY;
uniform float uZoom;

out vec4 fragColor;

float hash21(vec2 p) {
  p = fract(p * vec2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}

float valueNoise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  vec2 u = f * f * (3.0 - 2.0 * f);
  float a = hash21(i);
  float b = hash21(i + vec2(1.0, 0.0));
  float c = hash21(i + vec2(0.0, 1.0));
  float d = hash21(i + vec2(1.0, 1.0));
  return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

void main() {
  vec2 frag = FlutterFragCoord().xy;
  vec2 uv = frag / max(vec2(uWidth, uHeight), vec2(1.0));

  // Fine physical cotton-rag paper tooth in screen space + gentle world grain.
  float tooth = valueNoise(frag * 0.42);
  float fiber = valueNoise(vec2(frag.x * 0.14 + uCameraX * 0.03, frag.y * 0.55 + uCameraY * 0.03));
  float grain = (tooth * 0.65 + fiber * 0.35 - 0.5) * 0.048;

  // Subtle warm parchment edge vignette matching antique sea charts.
  vec2 centered = uv - 0.5;
  float dist = length(centered * vec2(1.05, 1.15));
  float vignette = smoothstep(0.36, 0.78, dist);

  vec3 baseWash = vec3(0.985 + grain, 0.972 + grain * 0.9, 0.935 + grain * 0.7);
  vec3 edgeTint = vec3(0.84, 0.78, 0.66);
  vec3 paper = mix(baseWash, edgeTint, vignette * 0.28);

  // Multiplicative/soft wash over the scene.
  fragColor = vec4(paper, 1.0);
}
