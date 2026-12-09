#include <flutter/runtime_effect.glsl>

uniform float uWidth;
uniform float uHeight;
uniform float uTargetX;
uniform float uTargetZ;
uniform float uZoom;
uniform float uYaw;
uniform float uPitchRatio;
uniform float uTime;

out vec4 fragColor;

float hash21(vec2 p) {
  p = fract(p * vec2(127.1, 311.7));
  p += dot(p, p + 34.23);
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

float fbm(vec2 p) {
  float v = 0.0;
  float a = 0.55;
  for (int i = 0; i < 4; i++) {
    v += valueNoise(p) * a;
    p = p * 2.03 + vec2(11.3, 7.1);
    a *= 0.48;
  }
  return v;
}

void main() {
  vec2 frag = FlutterFragCoord().xy;
  vec2 center = vec2(uWidth, uHeight) * 0.5;
  float rx = (frag.x - center.x) / max(uZoom, 0.01);
  float rz = -(frag.y - center.y) / max(uZoom * uPitchRatio, 0.01);
  float cy = cos(uYaw);
  float sy = sin(uYaw);
  vec2 worldXZ = vec2(
    uTargetX + rx * cy + rz * sy,
    uTargetZ - rx * sy + rz * cy
  );

  // Two slow drifting watercolor washes aligned toward the harbor outflow
  vec2 flowA = worldXZ * 0.024 + vec2(-uTime * 0.06, -uTime * 0.045);
  vec2 flowB = worldXZ * 0.048 + vec2(uTime * 0.038, -uTime * 0.052);
  float wash = fbm(flowA) * 0.65 + fbm(flowB) * 0.35;

  // Gentle wind-driven sea-chart swell & engraved trough lines
  float swellPhase = worldXZ.x * 0.082 + worldXZ.y * 0.056 +
      wash * 4.2 - uTime * 1.15;
  float crossPhase = worldXZ.x * 0.052 - worldXZ.y * 0.094 +
      fbm(worldXZ * 0.031) * 3.1 - uTime * 0.78;
  float ridgeA = 1.0 - abs(sin(swellPhase));
  float ridgeB = 1.0 - abs(sin(crossPhase));
  float glint = smoothstep(0.84, 0.99, ridgeA * 0.68 + ridgeB * 0.32);
  float trough = smoothstep(0.18, 0.02, abs(sin(swellPhase * 0.5 + 0.6)));

  vec3 celadon = vec3(0.66, 0.78, 0.83);
  vec3 slateWater = vec3(0.54, 0.68, 0.75);
  vec3 deepTeal = vec3(0.45, 0.59, 0.67);

  vec3 col = mix(deepTeal, slateWater, smoothstep(0.24, 0.68, wash));
  col = mix(col, celadon, smoothstep(0.58, 0.90, wash));

  // Subtle sunlit highlight crests and darker engraved sea-chart wave troughs
  col += vec3(0.065, 0.075, 0.070) * glint;
  col -= vec3(0.055, 0.055, 0.045) * trough * 0.75;

  // Fine cotton paper tooth in world + screen coordinates
  float tooth = (valueNoise(frag * 0.38) - 0.5) * 0.028;
  col += vec3(tooth * 0.95, tooth, tooth * 0.9);

  fragColor = vec4(clamp(col, 0.0, 1.0), 1.0);
}
