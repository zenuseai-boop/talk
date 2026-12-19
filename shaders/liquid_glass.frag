#include <flutter/runtime_effect.glsl>

// ============================================================================
// V48 DUAL-STYLE LIQUID GLASS & SOFT FLUID SHADER FOR FLUTTER (IMPELLER)
// - uMode < 10.0  : Classic Liquid Glass (Crisp Top/Bottom Light Rim + Side Dark Rim)
// - uMode >= 10.0 : Soft Fluid Glass
//     * Full-Panel Optical Light Response: Dark backdrop stays deep obsidian crystal,
//       bright colorful backdrop areas bloom vividly right through the whole glass panel!
//     * Top & Bottom: EXACT crisp Liquid Glass thin light rim (NOT softened)
//     * Left & Right: Tight, sleek ~4px soft feathered side light rim (reduced feather!)
// ============================================================================

uniform vec2 uSize;        // Widget size in logical pixels
uniform float uRadius;     // Corner radius
uniform float uBevel;      // Edge micro-refraction width
uniform float uDark;       // 0.0 = Light, 1.0 = Dark
uniform float uLift;       // 0.0 = Rest, 1.0 = Pressed / Sliding lift
uniform float uMode;       // < 10.0 = Classic Liquid Glass, >= 10.0 = Soft Fluid (+10.0)
uniform sampler2D uTexture;// Backdrop texture supplied automatically by ImageFilter.shader

out vec4 fragColor;

float sdRoundedBox(vec2 p, vec2 b, float r) {
  vec2 q = abs(p) - b + vec2(r);
  return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r;
}

vec2 sdGrad(vec2 p, vec2 b, float r) {
  vec2 e = vec2(0.55, 0.0);
  return normalize(vec2(
    sdRoundedBox(p + e.xy, b, r) - sdRoundedBox(p - e.xy, b, r),
    sdRoundedBox(p + e.yx, b, r) - sdRoundedBox(p - e.yx, b, r)
  ) + vec2(1e-5));
}

vec3 sampleFrosted(vec2 uv, float blurPx) {
  vec2 px = blurPx / max(uSize, vec2(1.0));
  vec3 c = texture(uTexture, clamp(uv, 0.002, 0.998)).rgb * 0.24;
  c += texture(uTexture, clamp(uv + vec2( px.x * 0.50, 0.0), 0.002, 0.998)).rgb * 0.10;
  c += texture(uTexture, clamp(uv + vec2(-px.x * 0.50, 0.0), 0.002, 0.998)).rgb * 0.10;
  c += texture(uTexture, clamp(uv + vec2(0.0,  px.y * 0.50), 0.002, 0.998)).rgb * 0.10;
  c += texture(uTexture, clamp(uv + vec2(0.0, -px.y * 0.50), 0.002, 0.998)).rgb * 0.10;
  c += texture(uTexture, clamp(uv + vec2( px.x * 0.82,  px.y * 0.82), 0.002, 0.998)).rgb * 0.09;
  c += texture(uTexture, clamp(uv + vec2(-px.x * 0.82,  px.y * 0.82), 0.002, 0.998)).rgb * 0.09;
  c += texture(uTexture, clamp(uv + vec2( px.x * 0.82, -px.y * 0.82), 0.002, 0.998)).rgb * 0.09;
  c += texture(uTexture, clamp(uv + vec2(-px.x * 0.82, -px.y * 0.82), 0.002, 0.998)).rgb * 0.09;
  return c;
}

void main() {
  vec2 fragCoord = FlutterFragCoord().xy;
  vec2 uv = fragCoord / max(uSize, vec2(1.0));
  vec2 halfSize = uSize * 0.5;
  vec2 p = fragCoord - halfSize;
  float rad = min(uRadius, min(halfSize.x, halfSize.y));

  bool isSoftFluid = (uMode >= 9.5);
  float baseMode = isSoftFluid ? (uMode - 10.0) : uMode;

  float d = sdRoundedBox(p, halfSize, rad);
  float depth = max(-d, 0.0);
  vec2 grad = sdGrad(p, halfSize, rad);

  float bevelW = isSoftFluid ? max(uBevel * 1.4, 4.0) : max(uBevel, 2.5);
  float edgeBand = clamp(1.0 - depth / bevelW, 0.0, 1.0);
  float refrStrength = isSoftFluid ? (2.6 + 1.0 * uLift) : (2.0 + 1.0 * uLift);
  vec2 microRefr = grad * (edgeBand * edgeBand * refrStrength) / max(uSize, vec2(1.0));

  float blurPx = (baseMode > 3.5) ? 5.5 : ((baseMode > 1.5) ? 8.0 : 12.0);
  vec3 bgCol = sampleFrosted(uv - microRefr, blurPx);
  float luma = dot(bgCol, vec3(0.299, 0.587, 0.114));

  if (isSoftFluid) {
    // 1. Full-Panel Background Light Response (Matches Reference Images!):
    //    - High contrast keeps dark backdrop deep obsidian glass
    //    - High saturation + luminance bloom makes bright colorful areas glow richly across the entire panel!
    vec3 satBg = mix(vec3(luma), bgCol, uDark > 0.5 ? 2.10 : 1.75);
    vec3 contrastBg = clamp((satBg - vec3(0.48)) * (uDark > 0.5 ? 1.34 : 1.16) + vec3(0.48), 0.0, 1.0);
    vec3 hiBloom = pow(clamp(satBg, 0.0, 1.0), vec3(1.75)) * (uDark > 0.5 ? 0.24 : 0.12);
    vec3 reactiveBody = clamp(contrastBg * (uDark > 0.5 ? 1.08 : 1.04) + hiBloom, 0.0, 1.0);

    vec3 glassCol = reactiveBody;
    if (baseMode > 3.5) {
      // Input Dock: ultra-translucent reactive glass
      glassCol = uDark > 0.5
        ? mix(reactiveBody, vec3(0.045, 0.032, 0.095), 0.15)
        : mix(reactiveBody, vec3(1.0, 1.0, 1.0), 0.20);
    } else if (baseMode > 0.5 && baseMode < 1.5) {
      // Outgoing Violet-Cyan Bubble: reactive backdrop shines smoothly through
      float gx = clamp((p.x / max(1.0, halfSize.x)) * 0.5 + 0.5, 0.0, 1.0);
      vec3 crystalTint = mix(vec3(0.56, 0.34, 0.99), vec3(0.28, 0.72, 1.00), gx);
      glassCol = mix(reactiveBody, crystalTint, uDark > 0.5 ? 0.48 : 0.56);
    } else if (baseMode > 2.5) {
      float gy = clamp((p.y / max(1.0, halfSize.y)) * 0.5 + 0.5, 0.0, 1.0);
      vec3 orbTint = mix(vec3(0.62, 0.44, 1.00), vec3(0.40, 0.64, 1.00), gy);
      glassCol = mix(reactiveBody, orbTint, 0.64);
    } else if (uDark > 0.5) {
      // Dark Glass Panel: very low 16% obsidian tint so background light drives the whole panel!
      glassCol = mix(reactiveBody, vec3(0.045, 0.032, 0.095), 0.16);
    } else {
      // Light Glass Panel: crisp 24% luminous frost so pastel background glows right through!
      glassCol = mix(reactiveBody, vec3(1.0, 1.0, 1.0), 0.24);
    }

    // 2. Top & Bottom: EXACT Crisp Liquid Glass Light Rim (NOT softened!)
    float vRim = pow(abs(grad.y), 1.85);
    float lightCore = (1.0 - smoothstep(0.90, 1.95, depth)) * smoothstep(-0.35, 0.35, depth);
    float tbBalance = grad.y < 0.0 ? 1.0 : 0.82;
    float tbAmt = clamp(vRim * lightCore * (0.46 + 0.08 * uLift) * tbBalance, 0.0, 0.58);

    // 3. Left & Right ONLY: Tight, Sleek ~4.2px Soft Feathered Side Light Rim (Reduced Feather!)
    float hRim = pow(abs(grad.x), 1.75);
    float sideFeather = pow(clamp(1.0 - depth / 4.2, 0.0, 1.0), 1.90) * smoothstep(-0.20, 0.55, depth);
    float sideStrength = (uDark > 0.5 ? 0.24 : 0.30) + 0.08 * uLift;
    float sideAmt = clamp(hRim * sideFeather * sideStrength, 0.0, 0.34);

    // Light-tinted rim catches the exact color glow of the background beneath
    vec3 rimTint = mix(vec3(1.0), clamp(reactiveBody * 1.30 + vec3(0.35), 0.0, 1.0), uDark > 0.5 ? 0.42 : 0.14);
    glassCol = mix(glassCol, rimTint, sideAmt);
    glassCol = mix(glassCol, rimTint, tbAmt);

    fragColor = vec4(glassCol, 1.0);
    return;
  }

  // ===== CLASSIC LIQUID GLASS (EXISTING DESIGN PRESERVED 100%) =====
  bgCol = mix(vec3(luma), bgCol, 1.06);

  vec3 glassCol = bgCol;
  if (baseMode > 3.5) {
    glassCol = uDark > 0.5
      ? mix(bgCol, vec3(0.035, 0.038, 0.068), 0.46)
      : mix(bgCol, vec3(1.0, 1.0, 1.0), 0.34);
  } else if (baseMode > 0.5 && baseMode < 1.5) {
    float gx = clamp((p.x / max(1.0, halfSize.x)) * 0.5 + 0.5, 0.0, 1.0);
    vec3 crystalTint = mix(vec3(0.56, 0.34, 0.99), vec3(0.32, 0.68, 1.00), gx);
    vec3 modeTint = uDark > 0.5 ? mix(crystalTint, vec3(0.05, 0.04, 0.10), 0.18) : mix(crystalTint, vec3(1.0), 0.10);
    glassCol = mix(bgCol, modeTint, uDark > 0.5 ? 0.58 : 0.64);
  } else if (baseMode > 2.5) {
    float gy = clamp((p.y / max(1.0, halfSize.y)) * 0.5 + 0.5, 0.0, 1.0);
    vec3 orbTint = mix(vec3(0.64, 0.46, 1.00), vec3(0.49, 0.29, 0.97), gy);
    glassCol = mix(bgCol, orbTint, 0.86);
  } else if (uDark > 0.5) {
    glassCol = mix(bgCol, vec3(0.035, 0.038, 0.068), 0.60);
  } else {
    glassCol = mix(bgCol, vec3(1.0, 1.0, 1.0), 0.48);
  }

  float vRim = pow(abs(grad.y), 1.75);
  float hRim = pow(abs(grad.x), 1.45);

  float lightCore = (1.0 - smoothstep(0.90, 1.95, depth)) * smoothstep(-0.35, 0.35, depth);
  float innerSheen = (1.0 - smoothstep(0.50, 2.80, depth)) * smoothstep(0.0, 0.45, depth);
  float tbBalance = grad.y < 0.0 ? 1.0 : 0.84;
  float lightStrength = 0.45 + 0.08 * uLift;
  float lightAmt = clamp(vRim * (lightCore * lightStrength + innerSheen * 0.06) * tbBalance, 0.0, 0.58);

  float darkCore = 1.0 - smoothstep(0.50, 1.75, depth);
  float darkStrength = (uDark > 0.5) ? 0.34 : 0.08;
  if (baseMode > 0.5 && baseMode < 1.5) darkStrength = (uDark > 0.5) ? 0.26 : 0.05;
  float darkAmt = clamp(hRim * darkCore * darkStrength, 0.0, 0.46);

  float botContact = pow(max(0.0, grad.y), 2.2) * (1.0 - smoothstep(0.0, 0.70, depth)) * (uDark > 0.5 ? 0.22 : 0.04);

  vec3 darkRimCol = (uDark > 0.5) ? vec3(0.01, 0.015, 0.035) : vec3(0.10, 0.09, 0.22);
  glassCol = mix(glassCol, darkRimCol, darkAmt);
  glassCol = mix(glassCol, darkRimCol, botContact);
  glassCol = mix(glassCol, vec3(1.0), lightAmt);

  fragColor = vec4(glassCol, 1.0);
}
