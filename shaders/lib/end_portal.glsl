// Zen240 - the End portal (and the End gateway): a window into deep space. Layers of stars, gas or crystals lie at different
// depths below the surface and are looked at along the view direction, so they shift against each other when you move
// (parallax), like the game's own portal. Used by the terrain code for block entities (program gbuffers_block).
// Looks: 1 Starfield, 2 Nebula, 3 Crystal. Include after settings and common.
#ifndef ZEN_END_PORTAL_GLSL
#define ZEN_END_PORTAL_GLSL

#if END_PORTAL_LOOK > 0

// feet: vector from the camera to the surface point, world: the surface point in world coordinates, t: time in seconds.
vec3 zEndPortalLook(vec3 feet, vec3 world, float t) {
    vec3 rd = normalize(feet);
    float k = 1.0 / max(-rd.y, 0.12);                  // how far along the view ray one block of depth is (looking down)
    vec3 col = vec3(0.006, 0.016, 0.026);
#if END_PORTAL_LOOK == 1
    // ---- Starfield: many layers of stars (teal, violet, white) in the dark, with a faint haze ----
    for (int i = 0; i < 6; i++) {
        float fi = float(i);
        float d = 0.12 + 0.55 * fi;
        vec2 p = (world.xz + rd.xz * (d * k)) + vec2(t * 0.012 * (1.0 + 0.4 * fi), 0.0);
        float sc = 4.5 + 2.6 * fi;
        vec2 cell = floor(p * sc);
        vec2 f = fract(p * sc) - 0.5;
        float h = zHash21(cell + fi * 17.0);
        float h2 = zHash21(cell + 91.7 + fi * 5.0);
        float star = step(0.86 - 0.015 * fi, h) * exp(-dot(f, f) * (26.0 + 5.0 * fi)) * (0.6 + 0.4 * sin(t * zSn(1.7) + h * 50.0));
        vec3 sc3 = mix(vec3(0.25, 1.00, 0.80), vec3(0.65, 0.50, 1.00), h2);
        sc3 = mix(sc3, vec3(1.0), 0.35 * step(0.85, h2));
        col += sc3 * star * (1.25 - 0.14 * fi);
    }
    vec2 hp = world.xz + rd.xz * (3.2 * k);
    float haze = zFbm2(hp * 0.8 + vec2(t * 0.03, 0.0), 3);
    col += mix(vec3(0.02, 0.10, 0.12), vec3(0.10, 0.04, 0.20), haze) * (0.5 + haze);
#elif END_PORTAL_LOOK == 2
    // ---- Nebula: layers of glowing gas in magenta, blue, teal and gold, with a few stars ----
    for (int i = 0; i < 4; i++) {
        float fi = float(i);
        float d = 0.25 + 0.9 * fi;
        vec2 p = (world.xz + rd.xz * (d * k)) * (0.55 + 0.25 * fi) + vec2(t * 0.02 * (fi + 1.0), -t * 0.012);
        vec2 w = vec2(zFbm2(p + 3.0 * fi, 3), zFbm2(p + 7.1 + 3.0 * fi, 3));
        float n = zFbm2(p + 1.8 * (w - 0.5), 4) / 0.97;
        float gas = smoothstep(0.35, 0.85, n);
        vec3 gc = (i == 0) ? vec3(0.85, 0.15, 0.80) : ((i == 1) ? vec3(0.15, 0.35, 1.00) : ((i == 2) ? vec3(0.10, 0.85, 0.80) : vec3(1.00, 0.65, 0.20)));
        col += gc * gas * (0.62 - 0.08 * fi);
    }
    for (int i = 0; i < 2; i++) {
        float fi = float(i);
        vec2 p = world.xz + rd.xz * ((0.4 + 1.2 * fi) * k);
        float sc = 6.0 + 4.0 * fi;
        vec2 cell = floor(p * sc);
        vec2 f = fract(p * sc) - 0.5;
        float h = zHash21(cell + fi * 23.0);
        col += vec3(1.0, 0.95, 1.0) * step(0.90, h) * exp(-dot(f, f) * 30.0) * (0.6 + 0.4 * sin(t * zSn(2.1) + h * 40.0));
    }
#else
    // ---- Crystal: glowing facets of a geode, three layers of cells with bright cyan and violet edges ----
    for (int l = 0; l < 3; l++) {
        float fl = float(l);
        float d = 0.15 + 0.7 * fl;
        vec2 p = (world.xz + rd.xz * (d * k)) * (1.7 + 0.9 * fl) + vec2(t * 0.015 * (fl + 1.0), 0.0);
        vec2 ip = floor(p);
        vec2 fp = fract(p);
        float d1 = 8.0;
        float d2 = 8.0;
        float cellId = 0.0;
        for (int j = -1; j <= 1; j++) {
            for (int i = -1; i <= 1; i++) {
                vec2 g = vec2(float(i), float(j));
                vec2 o = zHash22(ip + g + fl * 13.0);
                float dd = length(g + o - fp);
                if (dd < d1) { d2 = d1; d1 = dd; cellId = zHash21(ip + g + fl * 13.0); }
                else if (dd < d2) { d2 = dd; }
            }
        }
        float edge = 1.0 - smoothstep(0.0, 0.16, d2 - d1);
        vec3 facet = mix(vec3(0.02, 0.07, 0.16), vec3(0.14, 0.05, 0.30), cellId) * (0.6 + 0.4 * sin(t * zSn(0.6) + cellId * 20.0));
        vec3 ec = mix(vec3(0.25, 0.95, 1.00), vec3(0.75, 0.40, 1.00), cellId);
        col += (facet + ec * edge * 0.95) * (0.95 - 0.22 * fl);
    }
#endif
    return col * END_PORTAL_GLOW;
}

#endif
#endif
