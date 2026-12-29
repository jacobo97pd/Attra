#version 460 core
#include <flutter/runtime_effect.glsl>

// Metal líquido: hasta 6 cápsulas que se funden (una gota es una cápsula sin
// largo). Viene de Ranged It, con la paleta perla de Attra. Todo sale de una sola distancia
// con su gradiente exacto, así que la normal no necesita raymarching.
uniform vec2 uSize;
uniform float uTime;
uniform vec4 uLook; // ondulación, fusión, relieve, tamaño del relieve
uniform vec3 uMood; // calma bajo el texto, resplandor, margen en que se apaga
uniform vec3 uA;
uniform vec3 uB;
uniform vec3 uC;
uniform vec4 uCap[6]; // extremos
uniform vec4 uCol[6]; // color propio (rojo negativo: el del tema) y radio

out vec4 fragColor;

vec3 hue(vec3 c, float a) {
  const vec3 k = vec3(0.57735);
  return clamp(c * cos(a) + cross(k, c) * sin(a) + k * dot(k, c) * (1.0 - cos(a)), 0.0, 1.0);
}

// Ventana de estudio reflejada: borde duro, que es lo que hace que parezca metal.
float window(vec2 r, vec2 at, vec2 half_, float a, float soft) {
  vec2 d = r - at;
  d = vec2(d.x * cos(a) + d.y * sin(a), d.y * cos(a) - d.x * sin(a));
  vec2 q = abs(d) - half_;
  return 1.0 - smoothstep(-soft, soft, length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - 0.11);
}

void main() {
  vec2 frag = FlutterFragCoord().xy;
  float t = uTime;
  vec2 p = frag;
  float w = uLook.x, s = max(w * 6.0, 26.0);
  p += w * vec2(sin(p.y / s + t * 0.9) + 0.5 * sin(p.y / (s * 0.55) - t * 0.7),
                cos(p.x / (s * 0.93) - t * 0.8) + 0.5 * sin(p.x / (s * 0.6) + t * 0.6));

  float k = uLook.y, sum = 0.0, rr = 0.0, own = 0.0;
  vec2 g = vec2(0.0);
  vec3 tint = vec3(0.0);
  for (int i = 0; i < 6; i++) {
    float r = uCol[i].w;
    if (r <= 0.0) continue;
    vec2 a = uCap[i].xy, ab = uCap[i].zw - a;
    vec2 v = p - a - ab * clamp(dot(p - a, ab) / max(dot(ab, ab), 0.0001), 0.0, 1.0);
    float len = max(length(v), 0.0001);
    float e = exp(clamp((r - len) / k, -80.0, 80.0));
    sum += e;
    rr += r * e;
    g += v / len * e;
    if (uCol[i].x >= 0.0) {
      tint += uCol[i].rgb * e;
      own += e;
    }
  }
  if (sum < 1e-30) {
    fragColor = vec4(0.0);
    return;
  }
  rr /= sum;
  g /= sum;
  tint /= max(own, 1e-30);
  own /= sum;
  float d = -k * log(sum);
  float a = 1.0 - smoothstep(-0.9, 0.6, d);

  // 0 en el corazón de la gota, 1 en el borde.
  float u = clamp(1.0 + d / max(rr, 1.0), 0.0, 1.0);
  vec2 q = frag / max(uLook.w, 1.0);
  vec2 roll = vec2(cos(q.x + sin(q.y * 0.7 + t * 0.5) + t * 0.45), cos(q.y * 1.1 + sin(q.x * 0.8 - t * 0.4)));
  vec2 m = q * 1.35 + vec2(t * 0.16, -t * 0.12) + 0.6 * sin(q.yx * 0.6 + t * 0.3);
  float peak = sin(m.x) * sin(m.y);
  roll += 1.9 * vec2(cos(m.x) * sin(m.y), sin(m.x) * cos(m.y)) * smoothstep(0.25, 0.75, peak);
  vec2 n = g * u + roll * uLook.z * 0.5 * (1.0 - u * u * u);
  // Lejos del contorno los bultos no llegan a ponerse de canto.
  float ln = length(n), top = mix(0.8, 0.999, u * u * u);
  n *= top * tanh(ln / top) / max(ln, 0.0001) * mix(1.0, 1.313, u * u * u * u);
  n *= min(1.0, 0.999 / max(length(n), 0.0001));
  float z = sqrt(max(0.0, 1.0 - dot(n, n)));
  vec3 refl = vec3(2.0 * z * n, 2.0 * z * z - 1.0);

  vec3 A = mix(uA, hue(tint, tint.g > 0.4 && tint.b < 0.2 ? 0.05 : 0.24) * 1.25, own);
  vec3 B = mix(uB, tint * 1.12, own);
  vec3 C = mix(uC, hue(tint, -0.75) * 1.1, own);

  // Entorno: cielo cálido arriba, color puro en medio, horizonte oscuro y rebote abajo.
  float sway = 0.22 * sin(n.x * 3.1 + t * 0.5) + 0.12 * sin(q.x * 0.5 + q.y * 0.35 + t * 0.35);
  float e = -refl.y + refl.x * -0.25 + sway;
  vec3 col = mix(B, A, smoothstep(0.18, 0.78, e));
  col = mix(col, B * B * 0.42 + C * 0.06, smoothstep(0.02, -0.5, e) * 0.85);
  col = mix(col, mix(A, vec3(1.0), 0.1), smoothstep(-0.66, -0.98, e) * 0.62);
  // El borde cambia de tono: es lo que lo separa del negro.
  float rim = pow(1.0 - z, 1.25);
  col = mix(col, C, clamp(rim * 1.4, 0.0, 0.94));
  col += C * pow(1.0 - z, 5.0) * 0.45;
  // Sitio tranquilo donde se lee el texto: oscuro para letra blanca, claro (negativo) para letra negra.
  float quiet = smoothstep(0.35, 0.9, z);
  col = uMood.x < 0.0 ? mix(col, vec3(1.0), -uMood.x * quiet) : col * (1.0 - uMood.x * quiet);

  // Reflejos con una pizca de dispersión: el borde sale amarillo y rosa.
  vec2 r2 = refl.xy;
  vec3 hot;
  hot.r = window(r2, vec2(-0.44, -0.62), vec2(0.12, 0.02), -0.6, 0.04);
  hot.g = window(r2, vec2(-0.445, -0.635), vec2(0.11, 0.012), -0.6, 0.04);
  hot.b = window(r2, vec2(-0.45, -0.65), vec2(0.1, 0.004), -0.6, 0.04);
  hot += window(r2, vec2(0.0, -0.76), vec2(0.0), 0.0, 0.06) * 0.85;
  hot += window(r2, vec2(0.55, 0.62), vec2(0.12, 0.0), -0.7, 0.14) * 0.28;
  hot *= smoothstep(-0.05, 0.25, refl.z); // detrás de la gota no hay ventanas
  col = mix(col, vec3(1.0), clamp(hot, 0.0, 1.0) * (1.0 - min(0.85, 1.25 * abs(uMood.x))));

  float glow = exp(-max(d, 0.0) / (4.0 + rr * 0.1)) * uMood.y * (1.0 - a);
  if (uMood.z > 0.0) {
    vec2 b = min(frag, uSize - frag);
    glow *= smoothstep(0.0, uMood.z, min(b.x, b.y));
  }
  fragColor = vec4(clamp(col, 0.0, 1.0) * a + mix(C, B, 0.25) * glow, clamp(a + glow * 0.6, 0.0, 1.0));
}
