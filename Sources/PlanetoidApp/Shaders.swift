// Metal shader source, compiled at launch.
let shaderSource = #"""
#include <metal_stdlib>
using namespace metal;

struct FSOut {
    float4 position [[position]];
    float2 uv;
};

vertex FSOut fullscreenVertex(uint vid [[vertex_id]]) {
    float2 p = float2((vid << 1) & 2, vid & 2);
    FSOut o;
    o.position = float4(p * 2.0 - 1.0, 0.0, 1.0);
    o.uv = float2(p.x, 1.0 - p.y);
    return o;
}

// ---------------------------------------------------------------- noise

float hash21(float2 p) {
    p = fract(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

float vnoise(float2 p) {
    float2 i = floor(p);
    float2 f = fract(p);
    float a = hash21(i);
    float b = hash21(i + float2(1, 0));
    float c = hash21(i + float2(0, 1));
    float d = hash21(i + float2(1, 1));
    float2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(float2 p) {
    float v = 0.0;
    float a = 0.5;
    for (int i = 0; i < 5; i++) {
        v += a * vnoise(p);
        p = p * 2.03 + float2(17.1, 9.7);
        a *= 0.5;
    }
    return v;
}

float ridge(float2 p) {
    float n = vnoise(p) * 0.6 + vnoise(p * 2.1 + 3.7) * 0.4;
    return 1.0 - abs(n * 2.0 - 1.0);
}

// ---------------------------------------------------------------- terrain + backdrop (side view)

struct TerrainU {
    float4 cam;        // xy centre, zw view size in world units
    float4 params;     // x time, y ambient, z world units per pixel, w seed
    float4 level;      // x field width, y field height, z field origin y, w unused
    float4 rockA;
    float4 rockB;
    float4 rockC;
    float4 edge;
    float4 skyTop;
    float4 skyBottom;
    float4 cave;
    float4 planet;     // rgb moon tint
    float4 lightPos[6];
    float4 lightCol[6];
};

float2 fieldUV(float2 w, constant TerrainU& u) {
    return float2(w.x / u.level.x, (w.y - u.level.z) / u.level.y);
}

float sdfAt(texture2d<float> t, sampler s, float2 w, constant TerrainU& u) {
    return t.sample(s, fieldUV(w, u)).r;
}

float stars(float2 p, float density, float t) {
    float2 cell = floor(p);
    float2 f = fract(p);
    float h = hash21(cell);
    if (h > density) { return 0.0; }
    float2 c = float2(hash21(cell + 7.1), hash21(cell + 3.3)) * 0.8 + 0.1;
    float d = length(f - c);
    float tw = 0.65 + 0.35 * sin(t * (1.0 + h * 4.0) + h * 40.0);
    return smoothstep(0.09, 0.0, d) * tw * (0.6 + 1.6 * h / density);
}

float ridgeLine(float x, float seed) {
    return fbm(float2(x, seed)) ;
}

float3 backdrop(float2 w, constant TerrainU& u, int material, float enclosed) {
    float t = u.params.x;
    float2 cam = u.cam.xy;
    float sy = clamp(w.y / 760.0, 0.0, 1.0);
    float3 sky = mix(u.skyBottom.rgb, u.skyTop.rgb, pow(sy, 0.7));
    // Stars, fading towards the horizon glow
    float2 sp = float2(w.x - cam.x * 0.92, w.y) / 22.0;
    sky += float3(0.9, 0.92, 1.0) * stars(sp, 0.06, t) * smoothstep(0.25, 0.8, sy) * 1.4;
    // Moon
    float2 mc = cam + float2(u.cam.z * 0.3, u.cam.w * 0.28);
    float mr = u.cam.w * 0.07;
    float2 mp = w - mc;
    float md = length(mp);
    float moon = smoothstep(mr + 1.0, mr - 1.0, md);
    if (md < mr * 6.0) {  // wide enough that the halo has faded to nothing at the edge
        float2 q = mp / mr;
        float craters = fbm(q * 3.0 + 4.0);
        float3 n = float3(q, sqrt(max(0.0, 1.0 - dot(q, q))));
        float lit = clamp(dot(n, normalize(float3(-0.5, 0.4, 0.75))), 0.0, 1.0);
        float3 mcol = u.planet.rgb * (0.55 + 0.45 * craters) * (0.05 + lit);
        sky = mix(sky, mcol, moon);
        sky += u.planet.rgb * 0.12 * exp(-max(md - mr, 0.0) / (mr * 0.6)) * (1.0 - moon);
    }

    // Far range and near hills (or a skyline over the city)
    float x1 = w.x - cam.x * 0.75;
    float x2 = w.x - cam.x * 0.5;
    float3 haze = mix(u.skyBottom.rgb, u.skyTop.rgb, 0.2);
    if (material == 1) {
        float bw = 46.0;
        float bi = floor(x1 / bw);
        float bh = 160.0 + 260.0 * hash21(float2(bi, 3.0));
        if (w.y < bh) {
            float3 b = mix(haze, float3(0.02, 0.03, 0.06), 0.75);
            float2 wc = float2(fract(x1 / 9.0), fract(w.y / 13.0));
            float lit = step(0.62, hash21(floor(float2(x1 / 9.0, w.y / 13.0)) + bi));
            b += float3(1.0, 0.75, 0.4) * lit * step(0.3, wc.x) * step(wc.x, 0.7) * step(0.3, wc.y) * step(wc.y, 0.75) * 0.6;
            sky = b;
        }
    } else {
        float h1 = 110.0 + 200.0 * ridgeLine(x1 * 0.0016, 1.3 + u.params.w);
        if (w.y < h1) {
            float3 m = mix(haze, u.rockA.rgb * 0.5, 0.45);
            m *= 0.8 + 0.2 * fbm(float2(x1, w.y) * 0.01);
            m += u.edge.rgb * 0.04 * smoothstep(h1 - 6.0, h1, w.y);
            sky = m;
        }
    }
    float h2 = 50.0 + 120.0 * ridgeLine(x2 * 0.0028, 7.7 + u.params.w);
    if (w.y < h2 && material != 1) {
        float3 m = mix(haze * 0.6, u.rockA.rgb * 0.35, 0.7);
        m *= 0.75 + 0.25 * fbm(float2(x2, w.y) * 0.02);
        m += u.edge.rgb * 0.05 * smoothstep(h2 - 4.0, h2, w.y);
        sky = m;
    }

    // Inside caverns and the fortress: a dark rock back wall
    float2 bp = float2(w.x - cam.x * 0.4, w.y);
    float back = fbm(bp * 0.006) * 0.7 + ridge(bp * 0.014) * 0.3;
    float3 wall = u.cave.rgb * (0.4 + 0.9 * back);
    if (material == 2) {
        float2 g = fract(bp / float2(64.0, 40.0));
        wall *= 0.85 + 0.15 * step(0.04, g.x) * step(0.05, g.y);
    }
    return mix(sky, wall, enclosed);
}

fragment float4 terrainFragment(FSOut in [[stage_in]],
                                constant TerrainU& u [[buffer(0)]],
                                texture2d<float> sdfTex [[texture(0)]],
                                sampler s [[sampler(0)]]) {
    float2 w = float2(u.cam.x + (in.uv.x - 0.5) * u.cam.z, u.cam.y + (0.5 - in.uv.y) * u.cam.w);
    if (u.cave.w > 0.5) {
        // Authentic 1982 BBC Micro / arcade Planetoid: jet-black space, calm sparse 1-pixel stars, bright orange ridgeline.
        float2 wq = floor(w / 2.5) * 2.5 + 1.25;
        float t = u.params.x;
        float3 col = float3(0.0);
        if (wq.y < 535.0) {
            float2 starCoord = float2(wq.x - u.cam.x * 0.92, wq.y) / 14.0;
            float2 sp = floor(starCoord);
            float2 sf = fract(starCoord);
            float sh = hash21(sp + 9.3);
            if (sh < 0.0045 && abs(sf.x - 0.5) < 0.14 && abs(sf.y - 0.5) < 0.14) {
                float tw = step(0.15, sin(t * (1.8 + sh * 40.0) + sh * 80.0) * 0.5 + 0.65);
                float3 scol = sh < 0.0014 ? float3(0.25, 0.92, 1.0)
                            : (sh < 0.0030 ? float3(1.0, 0.92, 0.35) : float3(1.0));
                col = scol * tw;
            }
        }
        if (u.level.w > 0.5) {
            float2 rp = floor(wq / 6.0 + float2(t * 2.0, 0.0));
            if (hash21(rp + 2.7) > 0.985 && wq.y < 320.0) {
                col = float3(1.0, 0.52, 0.08);
            }
            return float4(col, 1.0);
        }
        float dRetro = sdfAt(sdfTex, s, wq, u);
        if (dRetro <= 0.0) {
            col = dRetro > -4.5 ? float3(1.0, 0.56, 0.08) : float3(0.0);
        }
        return float4(col, 1.0);
    }
    float4 f = sdfTex.sample(s, fieldUV(w, u));
    float d = f.r;
    float enclosed = 0.0;
    int material = 0;
    // A destroyed planet leaves only drifting rubble where the ground was.
    if (u.level.w > 0.5) {
        float2 rp = w / 18.0 + float2(u.params.x * 0.4, 0.0);
        float rubble = step(0.93, hash21(floor(rp))) * smoothstep(0.45, 0.1, length(fract(rp) - 0.5));
        d = 1000.0;
        float3 bgd = backdrop(w, u, 0, 0.0);
        bgd += u.edge.rgb * rubble * smoothstep(320.0, 40.0, w.y) * 0.9;
        return float4(bgd, 1.0);
    }
    float px = u.params.z;
    float t = u.params.x;

    float3 bg = backdrop(w, u, material, enclosed);

    // Normal from the distance field
    float e = 2.0;
    float2 g = float2(sdfAt(sdfTex, s, w + float2(e, 0), u) - sdfAt(sdfTex, s, w - float2(e, 0), u),
                      sdfAt(sdfTex, s, w + float2(0, e), u) - sdfAt(sdfTex, s, w - float2(0, e), u));
    float gl = length(g);
    float2 nrm = gl > 1e-4 ? g / gl : float2(0, 1);
    float inside = -d;

    float3 base;
    float3 emissive = float3(0);
    if (material == 1) {
        // City: concrete and glass towers with lit windows
        float2 cell = float2(16.0, 20.0);
        float2 wc = fract(w / cell);
        float2 wi = floor(w / cell);
        float win = step(0.22, wc.x) * step(wc.x, 0.78) * step(0.25, wc.y) * step(wc.y, 0.8);
        float lit = step(0.68, hash21(wi + 17.0));
        float warm = hash21(wi + 3.0);
        base = mix(float3(0.025, 0.03, 0.045), float3(0.05, 0.06, 0.08), fbm(w * 0.02));
        base *= 0.85 + 0.15 * step(0.08, fract(w.x / 48.0));
        float3 wcol = mix(float3(1.0, 0.72, 0.38), float3(0.45, 0.85, 1.0), step(0.7, warm));
        float flick = 0.85 + 0.15 * sin(t * 3.0 + warm * 50.0);
        emissive = wcol * win * lit * 1.0 * flick * smoothstep(6.0, 12.0, inside) * (1.0 - 0.6 * smoothstep(60.0, 220.0, inside));
        base = mix(base, float3(0.02, 0.03, 0.05), win * (1.0 - lit));
    } else if (material == 2) {
        // Fortress: riveted armour plate with hazard banding near the edge
        float2 pl = fract(w / float2(48.0, 32.0));
        float seam = step(0.03, pl.x) * step(0.05, pl.y);
        base = mix(float3(0.035, 0.04, 0.05), float3(0.075, 0.08, 0.095), fbm(w * 0.015)) * (0.6 + 0.4 * seam);
        float2 rv = fract(w / float2(12.0, 32.0)) - float2(0.5, 0.15);
        base += 0.05 * smoothstep(0.12, 0.0, length(rv * float2(1.0, 2.5)));
        float band = step(4.0, inside) * step(inside, 11.0);
        float stripe = step(0.5, fract((w.x + w.y) / 14.0));
        base = mix(base, mix(float3(0.7, 0.4, 0.03), float3(0.01), stripe), band);
    } else {
        // Natural rock (and cratered regolith)
        float warp = fbm(w * 0.003 + u.params.w);
        float strata = sin(w.y * 0.05 + warp * 5.0) * 0.5 + 0.5;
        float broad = fbm(w * 0.012);
        float fine = fbm(w * 0.09);
        base = mix(u.rockA.rgb, u.rockB.rgb, smoothstep(0.2, 0.8, strata));
        base = mix(base, u.rockC.rgb, smoothstep(0.62, 0.82, broad) * 0.35);
        base *= 0.72 + 0.42 * broad + 0.14 * (fine - 0.5);
        float cr = ridge(w * 0.01 + warp * 1.5);
        base *= 1.0 - smoothstep(0.982, 0.998, cr) * 0.3;
        if (material == 3) {
            float pock = vnoise(w * 0.12);
            base *= 0.85 + 0.25 * smoothstep(0.6, 0.85, pock);
        }
        // Topsoil band along upward-facing surfaces
        float top = smoothstep(0.3, 0.9, nrm.y) * (1.0 - smoothstep(3.0, 12.0, inside));
        base = mix(base, u.rockC.rgb * 1.1, top * 0.55);
    }

    float bevel = 1.0 - smoothstep(0.0, 10.0, inside);
    float3 N = normalize(float3(nrm * bevel * 1.6, 1.0));
    float3 L = normalize(float3(-0.4, 0.8, 0.5));
    float diffuse = clamp(dot(N, L), 0.0, 1.0);
    float deep = smoothstep(10.0, 140.0, inside);
    float3 lit = base * (0.35 + 0.85 * diffuse) * (1.0 - 0.55 * deep) * u.params.y;

    float3 dyn = float3(0);
    for (int i = 0; i < 6; i++) {
        float4 lp = u.lightPos[i];
        if (lp.w <= 0.0) { continue; }
        float2 toL = lp.xy - w;
        float dist = length(toL);
        if (dist > lp.z) { continue; }
        float att = 1.0 - dist / lp.z;
        att *= att;
        float3 Ld = normalize(float3(toL, 40.0));
        float nl = clamp(dot(N, Ld), 0.0, 1.0);
        float shadow = 1.0;
        if (i < 2) {
            float2 dir = toL / max(dist, 1e-3);
            float tt = 12.0;
            for (int k = 0; k < 8; k++) {
                if (tt >= dist - 6.0) { break; }
                float sdv = sdfAt(sdfTex, s, w + dir * tt, u);
                shadow = min(shadow, clamp((sdv + 3.0) / 8.0, 0.0, 1.0));
                tt += max(6.0, abs(sdv) * 0.8);
            }
        }
        dyn += lp.w * u.lightCol[i].rgb * att * (0.3 + nl) * exp(-inside / 40.0) * shadow;
    }
    lit += base * dyn * 1.6 + emissive;

    float rim = smoothstep(-3.0, -0.8, d) * smoothstep(0.6, -0.6, d);
    float3 rimCol = u.edge.rgb * rim * 2.0 * (1.0 + length(dyn) * 0.6);
    float coverage = smoothstep(px, -px, d);
    float3 col = mix(bg, lit, coverage) + rimCol;
    col += u.edge.rgb * exp(-max(d, 0.0) / 9.0) * (1.0 - coverage) * 0.14;
    return float4(col, 1.0);
}

// ---------------------------------------------------------------- sprites

struct SpriteInst {
    float4 posSize;   // centre xy, size zw
    float4 uv;        // u0 vTop u1 vBottom
    float4 color;     // premultiplied; alpha 0 = additive
    float4 extra;     // x rotation
};

struct SpriteU {
    float4 xform;     // xy camera, zw scale to NDC
};

struct SVOut {
    float4 position [[position]];
    float2 uv;
    float4 color;
};

vertex SVOut spriteVertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                          const device SpriteInst* inst [[buffer(0)]],
                          constant SpriteU& u [[buffer(1)]]) {
    SpriteInst s = inst[iid];
    float2 corner = float2(vid & 1, vid >> 1);
    float2 local = (corner - 0.5) * s.posSize.zw;
    float c = cos(s.extra.x), sn = sin(s.extra.x);
    float2 p = float2(local.x * c - local.y * sn, local.x * sn + local.y * c) + s.posSize.xy;
    SVOut o;
    o.position = float4((p.x - u.xform.x) * u.xform.z, (p.y - u.xform.y) * u.xform.w, 0.0, 1.0);
    o.uv = float2(mix(s.uv.x, s.uv.z, corner.x), mix(s.uv.w, s.uv.y, corner.y));
    o.color = s.color;
    return o;
}

fragment float4 spriteFragment(SVOut in [[stage_in]], texture2d<float> tex [[texture(0)]], sampler s [[sampler(0)]]) {
    return tex.sample(s, in.uv) * in.color;
}

// ---------------------------------------------------------------- bloom

fragment float4 bloomPrefilter(FSOut in [[stage_in]], texture2d<float> src [[texture(0)]],
                               sampler s [[sampler(0)]], constant float4& p [[buffer(0)]]) {
    float2 t = p.zw;
    float3 c = src.sample(s, in.uv + t * float2(-0.5, -0.5)).rgb
             + src.sample(s, in.uv + t * float2(0.5, -0.5)).rgb
             + src.sample(s, in.uv + t * float2(-0.5, 0.5)).rgb
             + src.sample(s, in.uv + t * float2(0.5, 0.5)).rgb;
    c *= 0.25;
    float br = max(c.r, max(c.g, c.b));
    float knee = p.y;
    float soft = clamp(br - p.x + knee, 0.0, 2.0 * knee);
    soft = soft * soft / (4.0 * knee + 1e-4);
    float contrib = max(soft, br - p.x) / max(br, 1e-4);
    return float4(min(c * contrib, float3(60.0)), 1.0);
}

fragment float4 bloomDown(FSOut in [[stage_in]], texture2d<float> src [[texture(0)]],
                          sampler s [[sampler(0)]], constant float4& p [[buffer(0)]]) {
    float2 t = p.zw;
    float3 a = src.sample(s, in.uv + t * float2(-1, -1)).rgb;
    float3 b = src.sample(s, in.uv + t * float2(1, -1)).rgb;
    float3 c = src.sample(s, in.uv + t * float2(-1, 1)).rgb;
    float3 d = src.sample(s, in.uv + t * float2(1, 1)).rgb;
    float3 e = src.sample(s, in.uv).rgb;
    return float4((a + b + c + d) * 0.125 + e * 0.5, 1.0);
}

fragment float4 bloomUp(FSOut in [[stage_in]], texture2d<float> src [[texture(0)]],
                        sampler s [[sampler(0)]], constant float4& p [[buffer(0)]]) {
    float2 t = p.zw * p.x;
    float3 c = src.sample(s, in.uv).rgb * 4.0;
    c += (src.sample(s, in.uv + t * float2(-1, 0)).rgb + src.sample(s, in.uv + t * float2(1, 0)).rgb
        + src.sample(s, in.uv + t * float2(0, -1)).rgb + src.sample(s, in.uv + t * float2(0, 1)).rgb) * 2.0;
    c += src.sample(s, in.uv + t * float2(-1, -1)).rgb + src.sample(s, in.uv + t * float2(1, -1)).rgb
       + src.sample(s, in.uv + t * float2(-1, 1)).rgb + src.sample(s, in.uv + t * float2(1, 1)).rgb;
    return float4(c / 16.0 * p.y, 1.0);
}

// ---------------------------------------------------------------- composite

struct CompU {
    float4 a;      // x mode, y bloom strength, z time, w fade (0 = black)
    float4 res;    // xy output pixels, zw unused
    float4 flash;  // rgb flash colour * amount
    float4 shake;  // xy uv offset
};

float3 aces(float3 x) {
    const float a = 2.51, b = 0.03, c = 2.43, d = 0.59, e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), 0.0, 1.0);
}

fragment float4 compositeFragment(FSOut in [[stage_in]],
                                  texture2d<float> scene [[texture(0)]],
                                  texture2d<float> bloom [[texture(1)]],
                                  sampler s [[sampler(0)]],
                                  constant CompU& u [[buffer(0)]]) {
    int mode = int(u.a.x + 0.5);
    float2 uv = in.uv;
    float2 res = u.res.xy;
    float t = u.a.z;

    if (mode == 1) {
        // Arcade CRT: barrel curve
        float2 cc = uv * 2.0 - 1.0;
        cc *= 1.0 + dot(cc, cc) * float2(0.035, 0.05);
        uv = cc * 0.5 + 0.5;
        if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) { return float4(0, 0, 0, 1); }
    }

    float2 suv = uv;

    float3 col;
    if (mode == 0) {
        float2 dir = (uv - 0.5);
        float ca = 0.0005 * dot(dir, dir) * 4.0;
        col.r = scene.sample(s, uv - dir * ca).r;
        col.g = scene.sample(s, uv).g;
        col.b = scene.sample(s, uv + dir * ca).b;
    } else {
        col = scene.sample(s, suv).rgb;
    }
    if (mode != 2) {
        float3 bl = bloom.sample(s, suv).rgb;
        col += bl * u.a.y;
    }
    col += u.flash.rgb;

    if (mode == 2) {
        col = aces(col * 1.05) * u.a.w;
        return float4(col, 1.0);
    }

    col = aces(col * 1.05);
    // Vignette
    float2 v = uv - 0.5;
    col *= 1.0 - dot(v, v) * (mode == 1 ? 0.9 : 0.55);

    if (mode == 1) {
        float line = sin(uv.y * res.y * 3.14159 / 3.0) * 0.5 + 0.5;
        col *= 0.72 + 0.28 * line;
        int m = int(floor(in.position.x)) % 3;
        float3 mask = m == 0 ? float3(1.0, 0.82, 0.82) : (m == 1 ? float3(0.82, 1.0, 0.82) : float3(0.82, 0.82, 1.0));
        col *= mask * 1.12;
    } else {
        // Fine film grain
        float gr = hash21(in.position.xy + fract(t) * 91.0) - 0.5;
        col += gr * 0.018;
    }
    col *= u.a.w;
    return float4(col, 1.0);
}
"""#
