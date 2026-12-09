#include <flutter/runtime_effect.glsl>

uniform float uOriginX;
uniform float uOriginY;
uniform float uWidth;
uniform float uHeight;
uniform float uCellU0;
uniform float uCellV0;
uniform float uCellUSize;
uniform float uCellVSize;
uniform float uTime;
uniform float uWindStrength;
uniform float uHeading;
uniform float uTintR;
uniform float uTintG;
uniform float uTintB;
uniform float uTintA;

uniform sampler2D uTex;

out vec4 fragColor;

void main() {
  vec2 localUv =
      (FlutterFragCoord().xy - vec2(uOriginX, uOriginY)) / vec2(uWidth, uHeight);

  vec4 result = vec4(0.0);
  if (localUv.x >= 0.0 &&
      localUv.x <= 1.0 &&
      localUv.y >= 0.0 &&
      localUv.y <= 1.0) {
    // Pinned near top yardarm/mast cap, billowing across middle/lower sail.
    float bellyMask = smoothstep(0.18, 0.72, localUv.y) *
                      (1.0 - smoothstep(0.88, 1.0, localUv.y) * 0.35);
    float phase =
        localUv.y * 5.2 - uTime * 3.1 + uHeading * 2.0 + localUv.x * 2.4;
    float wave = sin(phase);
    float slope = cos(phase);

    vec2 displaced = localUv + vec2(
      wave * 0.026 * uWindStrength * bellyMask,
      cos(phase * 0.8 + 0.7) * 0.010 * uWindStrength * bellyMask
    );

    vec2 clampedLocal = clamp(displaced, vec2(0.004), vec2(0.996));
    vec2 atlasUv = vec2(
      uCellU0 + clampedLocal.x * uCellUSize,
      uCellV0 + clampedLocal.y * uCellVSize
    );

    vec4 texSample = texture(uTex, atlasUv);
    if (texSample.a >= 0.02) {
      vec3 rgb = texSample.rgb / max(texSample.a, 0.001);
      float luma = dot(rgb, vec3(0.299, 0.587, 0.114));

      vec3 finalRgb;
      if (luma < 0.28) {
        finalRgb = rgb;
      } else {
        float foldLight = slope > 0.0 ? 1.06 : 0.88;
        vec3 tint = vec3(uTintR, uTintG, uTintB);
        finalRgb = clamp(rgb * tint * foldLight, 0.0, 1.0);
      }

      float outAlpha = texSample.a * uTintA;
      result = vec4(finalRgb * outAlpha, outAlpha);
    }
  }

  fragColor = result;
}
