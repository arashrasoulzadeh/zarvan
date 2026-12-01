#include <flutter/runtime_effect.glsl>

uniform vec2 uOrigin;
uniform vec2 uSize;
uniform float uTime;
uniform vec3 uPic;
uniform vec4 uRim;
uniform vec4 uArm;
uniform vec4 uCore;
uniform vec4 uParams;

out vec4 fragColor;
vec2 lightPosition;

float sdRoundBox(vec2 p, vec2 b, float r) {
  vec2 q = abs(p) - b + r;
  return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

float sdSegment(vec2 p, vec2 a, vec2 b) {
  vec2 v = b - a;
  float h = clamp(dot(p - a, v) / dot(v, v), 0.0, 1.0);
  return length(p - a - v * h);
}

float sdEllipse(vec2 p, vec2 r) {
  float k0 = length(p / r);
  float k1 = length(p / (r * r));
  return k0 * (k0 - 1.0) / max(k1, 0.0001);
}

float sdQuad(vec2 p, vec2 a, vec2 b, vec2 c, vec2 d) {
  float edge = min(min(sdSegment(p, a, b), sdSegment(p, b, c)),
                   min(sdSegment(p, c, d), sdSegment(p, d, a)));
  vec2 ab = b - a;
  vec2 bc = c - b;
  vec2 cd = d - c;
  vec2 da = a - d;
  bool inside = (ab.x * (p.y-a.y) - ab.y * (p.x-a.x) >= 0.0 &&
                 bc.x * (p.y-b.y) - bc.y * (p.x-b.x) >= 0.0 &&
                 cd.x * (p.y-c.y) - cd.y * (p.x-c.x) >= 0.0 &&
                 da.x * (p.y-d.y) - da.y * (p.x-d.x) >= 0.0) ||
                (ab.x * (p.y-a.y) - ab.y * (p.x-a.x) <= 0.0 &&
                 bc.x * (p.y-b.y) - bc.y * (p.x-b.x) <= 0.0 &&
                 cd.x * (p.y-c.y) - cd.y * (p.x-c.x) <= 0.0 &&
                 da.x * (p.y-d.y) - da.y * (p.x-d.x) <= 0.0);
  return inside ? -edge : edge;
}

float capsule(vec2 p, vec2 a, vec2 b, float r) {
  return sdSegment(p, a, b) - r;
}

float diamond(vec2 p, vec2 c, vec2 r) {
  return (abs(p.x - c.x) / r.x + abs(p.y - c.y) / r.y - 1.0) * min(r.x, r.y);
}

float leaf(vec2 p, vec2 c, float angle, vec2 r) {
  float cs = cos(angle), sn = sin(angle);
  vec2 q = p - c;
  q = mat2(cs, -sn, sn, cs) * q;
  return sdEllipse(q, r);
}

float crown(vec2 p) {
  float d = sdQuad(p,
    vec2(-0.42, 0.47), vec2(-0.52, 0.78), vec2(-0.21, 0.63),
    vec2(0.0, 0.91));
  d = min(d, sdQuad(p,
    vec2(0.0, 0.91), vec2(0.21, 0.63), vec2(0.52, 0.78),
    vec2(0.42, 0.47)));
  d = min(d, sdRoundBox(p - vec2(0.0, 0.50), vec2(0.43, 0.12), 0.09));
  d = min(d, length(p - vec2(-0.52, 0.78)) - 0.075);
  d = min(d, length(p - vec2(0.0, 0.91)) - 0.085);
  d = min(d, length(p - vec2(0.52, 0.78)) - 0.075);
  return d;
}

float trophy(vec2 p) {
  vec2 q = p - vec2(0.0, 0.14);
  float bowl = sdQuad(q,
    vec2(-0.33, 0.28), vec2(0.33, 0.28),
    vec2(0.22, -0.22), vec2(-0.22, -0.22));
  bowl = max(bowl, -sdRoundBox(q - vec2(0.0, -0.20), vec2(0.17, 0.025), 0.02));
  float handles = 1e3;
  float leftOuter = sdEllipse(p - vec2(-0.37, 0.06), vec2(0.25, 0.27));
  float leftInner = sdEllipse(p - vec2(-0.37, 0.06), vec2(0.15, 0.18));
  float rightOuter = sdEllipse(p - vec2(0.37, 0.06), vec2(0.25, 0.27));
  float rightInner = sdEllipse(p - vec2(0.37, 0.06), vec2(0.15, 0.18));
  handles = min(max(leftOuter, -leftInner), max(rightOuter, -rightInner));
  handles = max(handles, sdRoundBox(p - vec2(0.0, 0.0), vec2(0.62, 0.42), 0.08));
  float stem = sdRoundBox(p - vec2(0.0, -0.22), vec2(0.105, 0.12), 0.06);
  float foot = sdRoundBox(p - vec2(0.0, -0.34), vec2(0.26, 0.065), 0.06);
  return min(min(bowl, handles), min(stem, foot));
}

float questionMark(vec2 p) {
  float d = capsule(p, vec2(-0.10, 0.28), vec2(-0.07, 0.38), 0.065);
  d = min(d, capsule(p, vec2(-0.07, 0.38), vec2(0.05, 0.41), 0.065));
  d = min(d, capsule(p, vec2(0.05, 0.41), vec2(0.13, 0.34), 0.065));
  d = min(d, capsule(p, vec2(0.13, 0.34), vec2(0.09, 0.25), 0.062));
  d = min(d, capsule(p, vec2(0.09, 0.25), vec2(0.0, 0.17), 0.06));
  d = min(d, capsule(p, vec2(0.0, 0.17), vec2(0.0, 0.09), 0.06));
  d = min(d, length(p - vec2(0.0, -0.03)) - 0.065);
  return d;
}

float book(vec2 p) {
  vec2 q = p - vec2(0.0, -0.49);
  float left = sdQuad(q,
    vec2(-0.02, -0.16), vec2(-0.52, -0.12),
    vec2(-0.40, 0.10), vec2(-0.02, 0.06));
  float right = sdQuad(q,
    vec2(0.02, -0.16), vec2(0.52, -0.12),
    vec2(0.40, 0.10), vec2(0.02, 0.06));
  return min(left, right);
}

float wordmark(vec2 p) {
  vec2 q = p - vec2(0.0, -0.69);
  float d = 1e3;
  // Hand-built rounded calligraphic strokes keep the wordmark as shader
  // geometry; the loops and bowls are deliberately broad at small sizes.
  d = min(d, capsule(q, vec2(0.63, 0.12), vec2(0.39, 0.12), 0.075));
  d = min(d, capsule(q, vec2(0.63, 0.12), vec2(0.51, -0.08), 0.078));
  d = min(d, capsule(q, vec2(0.51, -0.08), vec2(0.25, -0.08), 0.078));
  d = min(d, capsule(q, vec2(0.33, 0.02), vec2(0.18, -0.08), 0.08));
  d = min(d, capsule(q, vec2(0.18, -0.08), vec2(0.02, -0.08), 0.08));
  d = min(d, sdEllipse(q - vec2(-0.13, 0.005), vec2(0.17, 0.12)));
  d = max(d, -sdEllipse(q - vec2(-0.13, 0.005), vec2(0.052, 0.038)));
  d = min(d, capsule(q, vec2(-0.02, -0.07), vec2(-0.30, -0.07), 0.075));
  d = min(d, capsule(q, vec2(-0.29, -0.07), vec2(-0.42, 0.09), 0.075));
  d = min(d, capsule(q, vec2(-0.42, 0.09), vec2(-0.48, 0.04), 0.075));
  d = min(d, sdRoundBox(q - vec2(-0.57, 0.0), vec2(0.055, 0.22), 0.05));
  d = min(d, length(q - vec2(0.31, -0.23)) - 0.047);
  d = min(d, length(q - vec2(0.14, -0.23)) - 0.047);
  d = min(d, length(q - vec2(-0.27, -0.23)) - 0.047);
  d = min(d, length(q - vec2(-0.43, -0.23)) - 0.047);
  return d;
}

void over(inout vec4 dst, float d, vec3 color, float aa, float bevel) {
  float a = 1.0 - smoothstep(-aa, aa, d);
  float edge = exp(-abs(d) * bevel * 0.62);
  float upper = clamp(0.66 + lightPosition.y * 0.22, 0.42, 0.9);
  vec3 shaded = color * (0.58 + 0.39 * upper) + vec3(0.24, 0.16, 0.035) * edge * 0.14;
  shaded += vec3(1.0, 0.82, 0.30) * edge * (1.0 - upper) * 0.24;
  vec4 src = vec4(shaded * a, a);
  dst = src + dst * (1.0 - a);
}

void main() {
  vec2 uv = (FlutterFragCoord().xy - uOrigin) / uSize;
  vec2 p = vec2((uv.x - 0.5) * 2.0, (0.5 - uv.y) * 2.0);
  lightPosition = p;
  float aa = 1.6 / max(uSize.x, uSize.y);
  float pulse = 0.5 + 0.5 * sin(uTime * max(uParams.y, 0.01));
  vec3 gold = uRim.rgb;
  vec3 purple = uArm.rgb;
  vec3 ivory = uCore.rgb;
  vec4 col = vec4(0.0);

  // Circular purple medallion and its double gold rim.
  over(col, length(p - vec2(0.0, 0.00)) - 0.79, gold * 0.88, aa, 8.0);
  over(col, length(p - vec2(0.0, 0.00)) - 0.75, vec3(0.38, 0.13, 0.015), aa, 5.0);
  over(col, length(p - vec2(0.0, 0.00)) - 0.72,
       mix(vec3(0.075, 0.008, 0.18), purple * 0.48, 0.45), aa, 4.0);

  // Purple radial rays behind the cup and book.
  for (int i = 0; i < 7; i++) {
    float fi = float(i) - 3.0;
    float x = fi * 0.16;
    float ray = sdQuad(p,
      vec2(x * 0.18, -0.14), vec2(x - 0.035, -0.60),
      vec2(x + 0.035, -0.60), vec2(x * 0.18 + 0.015, -0.14));
    over(col, ray, purple * 0.45, aa, 3.0);
  }

  // Curved laurel branches, leaves and four-point stars.
  over(col, capsule(p, vec2(-0.54, -0.48), vec2(-0.61, 0.35), 0.012), gold * 0.95, aa, 5.0);
  over(col, capsule(p, vec2(0.54, -0.48), vec2(0.61, 0.35), 0.012), gold * 0.95, aa, 5.0);
  for (int i = 0; i < 5; i++) {
    float t = float(i);
    float y = -0.40 + t * 0.17;
    over(col, leaf(p, vec2(-0.59 + 0.07 * t, y), 0.65, vec2(0.09, 0.035)), gold, aa, 7.0);
    over(col, leaf(p, vec2(0.59 - 0.07 * t, y), -0.65, vec2(0.09, 0.035)), gold, aa, 7.0);
  }
  for (int i = 0; i < 2; i++) {
    float x = i == 0 ? -0.40 : 0.40;
    float star = abs(p.x - x) + abs(p.y + 0.24) - 0.10;
    over(col, star, ivory, aa, 8.0);
  }

  // Crown sits behind the trophy; three pearl tips and a violet cut gem.
  over(col, crown(p), vec3(0.43, 0.13, 0.015), aa, 9.0);
  over(col, crown(p - vec2(0.0, 0.018)),
       mix(gold, vec3(1.0, 0.63, 0.035), 0.34 + pulse * 0.08), aa, 11.0);
  for (int i = 0; i < 3; i++) {
    float x = (float(i) - 1.0) * 0.52;
    over(col, length(p - vec2(x, i == 1 ? 0.91 : 0.78)) - 0.061,
         vec3(1.0, 0.74, 0.08), aa, 8.0);
    over(col, length(p - vec2(x - 0.018, (i == 1 ? 0.93 : 0.80))) - 0.018,
         ivory, aa, 12.0);
  }
  over(col, diamond(p, vec2(0.0, 0.64), vec2(0.12, 0.17)), vec3(0.25, 0.01, 0.56), aa, 8.0);
  over(col, diamond(p, vec2(0.0, 0.64), vec2(0.085, 0.13)), vec3(0.68, 0.08, 1.0), aa, 10.0);

  // Gold trophy with curled handles, question-mark cutout and turned base.
  over(col, trophy(p + vec2(0.0, -0.012)), vec3(0.36, 0.10, 0.012), aa, 10.0);
  over(col, trophy(p), mix(vec3(1.0, 0.62, 0.015), vec3(1.0, 0.86, 0.12), pulse * 0.18), aa, 11.0);
  over(col, questionMark(p), vec3(0.20, 0.01, 0.42), aa, 10.0);

  // Open ivory book with violet binding and page fold.
  float bd = book(p);
  over(col, bd + 0.045, vec3(0.20, 0.015, 0.36), aa, 6.0);
  over(col, bd, ivory, aa, 7.0);
  over(col, capsule(p, vec2(0.0, -0.61), vec2(-0.46, -0.58), 0.025), vec3(0.72, 0.31, 0.04), aa, 8.0);
  over(col, capsule(p, vec2(0.0, -0.61), vec2(0.46, -0.58), 0.025), vec3(0.72, 0.31, 0.04), aa, 8.0);

  // Raised purple name cartouche, double gold bevel and bottom-cut jewel.
  float plaque = sdRoundBox(p - vec2(0.0, -0.70), vec2(0.78, 0.27), 0.18);
  over(col, plaque - 0.085, vec3(0.35, 0.10, 0.015), aa, 10.0);
  over(col, plaque - 0.052, gold, aa, 12.0);
  over(col, plaque - 0.018, vec3(0.32, 0.045, 0.014), aa, 8.0);
  over(col, plaque + 0.008, mix(vec3(0.11, 0.005, 0.27), purple * 0.62, 0.65), aa, 8.0);
  over(col, diamond(p, vec2(0.0, -0.91), vec2(0.12, 0.11)), gold, aa, 10.0);
  over(col, diamond(p, vec2(0.0, -0.91), vec2(0.075, 0.07)), purple, aa, 9.0);

  // Extruded, rounded Persian-style gold calligraphy inside the plaque.
  float wd = wordmark(p);
  over(col, wd - 0.028, vec3(0.30, 0.075, 0.012), aa, 9.0);
  over(col, wd, vec3(1.0, 0.70, 0.055), aa, 12.0);

  // A narrow gold glint sweeps across the metal surfaces without changing
  // their silhouette, ready to be driven by a future logo animation.
  float sweep = fract(uTime * max(uParams.x, 0.01)) * 2.2 - 1.1;
  float glint = exp(-pow((p.x + p.y * 0.35 - sweep) * 13.0, 2.0));
  col.rgb += vec3(1.0, 0.66, 0.16) * glint * col.a * 0.16;
  fragColor = col;
}
