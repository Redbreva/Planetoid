// What Planetoid looks like: its own Metal shaders (Shaders.swift), translated. BBCGameKit/Web/page/render.js has the rest.
// Metal's also have a city and a fortress, which Planetoid never draws, so they are left out.
export const bloom = { threshold: 0.9, knee: 0.5, gain: 0.85 };

export const backdrop = `
// How far w is from the ground: less than 0 is underground.
float ground(vec2 w) { return textureLod(field, vec2(w.x / level.x, (w.y - level.z) / level.y), 0.0).r; }
float ridge(vec2 p) {
  float n = vnoise(p) * 0.6 + vnoise(p * 2.1 + 3.7) * 0.4;
  return 1.0 - abs(n * 2.0 - 1.0);
}
float stars(vec2 p, float density, float t) {
  vec2 cell = floor(p), f = fract(p);
  float h = hash21(cell);
  if (h > density) return 0.0;
  vec2 c = vec2(hash21(cell + 7.1), hash21(cell + 3.3)) * 0.8 + 0.1;
  float tw = 0.65 + 0.35 * sin(t * (1.0 + h * 4.0) + h * 40.0);
  return mstep(0.09, 0.0, length(f - c)) * tw * (0.6 + 1.6 * h / density);
}

vec3 sky(vec2 w, float t) {
  float sy = clamp(w.y / 760.0, 0.0, 1.0);
  vec3 col = mix(skyBottom.rgb, skyTop.rgb, pow(sy, 0.7));
  // Stars, fading towards the glow at the horizon.
  col += vec3(0.9, 0.92, 1.0) * stars(vec2(w.x - cam.x * 0.92, w.y) / 22.0, 0.06, t) * smoothstep(0.25, 0.8, sy) * 1.4;
  // The moon.
  vec2 mp = w - (cam.xy + vec2(cam.z * 0.3, cam.w * 0.28));
  float mr = cam.w * 0.07, md = length(mp);
  if (md < mr * 6.0) {
    vec2 q = mp / mr;
    float moon = mstep(mr + 1.0, mr - 1.0, md), craters = fbm(q * 3.0 + 4.0);
    vec3 n = vec3(q, sqrt(max(0.0, 1.0 - dot(q, q))));
    float lit = clamp(dot(n, normalize(vec3(-0.5, 0.4, 0.75))), 0.0, 1.0);
    col = mix(col, planet.rgb * (0.55 + 0.45 * craters) * (0.05 + lit), moon);
    col += planet.rgb * 0.12 * exp(-max(md - mr, 0.0) / (mr * 0.6)) * (1.0 - moon);
  }
  // The far range, then the near hills.
  float x1 = w.x - cam.x * 0.75, x2 = w.x - cam.x * 0.5;
  vec3 haze = mix(skyBottom.rgb, skyTop.rgb, 0.2);
  float h1 = 110.0 + 200.0 * fbm(vec2(x1 * 0.0016, 1.3 + params.w));
  if (w.y < h1) {
    col = mix(haze, rockA.rgb * 0.5, 0.45) * (0.8 + 0.2 * fbm(vec2(x1, w.y) * 0.01));
    col += edge.rgb * 0.04 * smoothstep(h1 - 6.0, h1, w.y);
  }
  float h2 = 50.0 + 120.0 * fbm(vec2(x2 * 0.0028, 7.7 + params.w));
  if (w.y < h2) {
    col = mix(haze * 0.6, rockA.rgb * 0.35, 0.7) * (0.75 + 0.25 * fbm(vec2(x2, w.y) * 0.02));
    col += edge.rgb * 0.05 * smoothstep(h2 - 4.0, h2, w.y);
  }
  return col;
}

// The BBC picture: black space, a few one-pixel stars and an orange ridge.
vec3 bbc(vec2 w, float t) {
  vec2 wq = floor(w / 2.5) * 2.5 + 1.25;
  vec3 col = vec3(0.0);
  if (wq.y < 535.0) {
    vec2 at = vec2(wq.x - cam.x * 0.92, wq.y) / 14.0, off = abs(fract(at) - 0.5);
    float h = hash21(floor(at) + 9.3);
    if (h < 0.0045 && off.x < 0.14 && off.y < 0.14)
      col = (h < 0.0014 ? vec3(0.25, 0.92, 1.0) : h < 0.0030 ? vec3(1.0, 0.92, 0.35) : vec3(1.0))
        * step(0.15, sin(t * (1.8 + h * 40.0) + h * 80.0) * 0.5 + 0.65);
  }
  if (level.w > 0.5) {                // the planet has gone: drifting rubble
    bool rubble = hash21(floor(wq / 6.0 + vec2(t * 2.0, 0.0)) + 2.7) > 0.985 && wq.y < 320.0;
    return rubble ? vec3(1.0, 0.52, 0.08) : col;
  }
  float d = ground(wq);
  return d > 0.0 ? col : d > -4.5 ? vec3(1.0, 0.56, 0.08) : vec3(0.0);
}

void main() {
  vec2 w = vec2(cam.x + (uv.x - 0.5) * cam.z, cam.y + (0.5 - uv.y) * cam.w);
  float t = params.x, px = params.z;
  if (cave.w > 0.5) { colour = vec4(bbc(w, t), 1.0); return; }
  vec3 bg = sky(w, t);
  if (level.w > 0.5) {                // the planet has gone: drifting rubble
    vec2 rp = w / 18.0 + vec2(t * 0.4, 0.0);
    float rubble = step(0.93, hash21(floor(rp))) * mstep(0.45, 0.1, length(fract(rp) - 0.5));
    colour = vec4(bg + edge.rgb * rubble * mstep(320.0, 40.0, w.y) * 0.9, 1.0);
    return;
  }

  float d = ground(w), inside = -d, e = 2.0;
  vec2 g = vec2(ground(w + vec2(e, 0)) - ground(w - vec2(e, 0)), ground(w + vec2(0, e)) - ground(w - vec2(0, e)));
  float gl = length(g);
  vec2 nrm = gl > 1e-4 ? g / gl : vec2(0, 1);

  // Rock in layers, with cracks, and soil along the tops.
  float warp = fbm(w * 0.003 + params.w), strata = sin(w.y * 0.05 + warp * 5.0) * 0.5 + 0.5;
  float broad = fbm(w * 0.012), fine = fbm(w * 0.09);
  vec3 base = mix(rockA.rgb, rockB.rgb, smoothstep(0.2, 0.8, strata));
  base = mix(base, rockC.rgb, smoothstep(0.62, 0.82, broad) * 0.35);
  base *= 0.72 + 0.42 * broad + 0.14 * (fine - 0.5);
  base *= 1.0 - smoothstep(0.982, 0.998, ridge(w * 0.01 + warp * 1.5)) * 0.3;
  float top = smoothstep(0.3, 0.9, nrm.y) * (1.0 - smoothstep(3.0, 12.0, inside));
  base = mix(base, rockC.rgb * 1.1, top * 0.55);

  float bevel = 1.0 - smoothstep(0.0, 10.0, inside);
  vec3 N = normalize(vec3(nrm * bevel * 1.6, 1.0));
  float diffuse = clamp(dot(N, normalize(vec3(-0.4, 0.8, 0.5))), 0.0, 1.0), deep = smoothstep(10.0, 140.0, inside);
  vec3 lit = base * (0.35 + 0.85 * diffuse) * (1.0 - 0.55 * deep) * params.y;

  // Lights. The first two, from the ship, cast shadows.
  vec3 dyn = vec3(0.0);
  for (int i = 0; i < 6; i++) {
    vec4 lp = lightPos(i);
    if (lp.w <= 0.0) continue;
    vec2 toL = lp.xy - w;
    float dist = length(toL);
    if (dist > lp.z) continue;
    float att = 1.0 - dist / lp.z;
    att *= att;
    float nl = clamp(dot(N, normalize(vec3(toL, 40.0))), 0.0, 1.0), shadow = 1.0;
    if (i < 2) {
      vec2 dir = toL / max(dist, 1e-3);
      float along = 12.0;
      for (int k = 0; k < 8; k++) {
        if (along >= dist - 6.0) break;
        float there = ground(w + dir * along);
        shadow = min(shadow, clamp((there + 3.0) / 8.0, 0.0, 1.0));
        along += max(6.0, abs(there) * 0.8);
      }
    }
    dyn += lp.w * lightCol(i).rgb * att * (0.3 + nl) * exp(-inside / 40.0) * shadow;
  }
  lit += base * dyn * 1.6;

  float rim = smoothstep(-3.0, -0.8, d) * mstep(0.6, -0.6, d), cover = mstep(px, -px, d);
  vec3 col = mix(bg, lit, cover) + edge.rgb * rim * 2.0 * (1.0 + length(dyn) * 0.6);
  col += edge.rgb * exp(-max(d, 0.0) / 9.0) * (1.0 - cover) * 0.14;
  colour = vec4(col, 1.0);
}`;

export const composite = `void main() {
  if (int(a.x + 0.5) == 2) {          // BBC Micro
    colour = vec4(aces((drawn(scene, uv).rgb + flash.rgb) * 1.05) * a.w, 1.0);
    return;
  }
  vec2 dir = uv - 0.5;
  float ca = 0.0005 * dot(dir, dir) * 4.0;
  vec3 col = vec3(drawn(scene, uv - dir * ca).r, drawn(scene, uv).g, drawn(scene, uv + dir * ca).b);
  col += drawn(bloom, uv).rgb * a.y + flash.rgb;
  col = aces(col * 1.05);
  col *= 1.0 - dot(dir, dir) * 0.55;
  col += (hash21(gl_FragCoord.xy + fract(a.z) * 91.0) - 0.5) * 0.018;
  colour = vec4(col * a.w, 1.0);
}`;
