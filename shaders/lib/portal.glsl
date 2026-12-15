// Zen240 - the Nether portal. Looks: 1 Swirl (flowing violet energy), 2 Swirl + the game's texture, 3 Aurora (northern lights),
// 4 Inferno (cracked rock over magma). All with rising sparks and a wobble of the picture behind the portal.
// Only used by the water program (the portal is a translucent block, ID 10020 in block.properties). Include after settings and common.

#ifndef ZEN_PORTAL_GLSL
#define ZEN_PORTAL_GLSL

#if PORTAL_LOOK > 0

// Position in the plane of the portal (horizontal along the portal, vertical = height). wN: world normal of the face.
vec2 zPortalPlane(vec3 world, vec3 wN) {
    return (abs(wN.x) > abs(wN.z)) ? vec2(world.z, world.y) : vec2(world.x, world.y);
}

// Look 1 and 2: flowing violet energy. Returns colour (rgb) and opacity (a). tex: the game's portal texture colour at this pixel.
vec4 zPortalSwirl(vec2 p, vec3 tex, float t) {
    float tt = t * 0.30;
    vec2 q = p * 1.5;
    // two slow noise fields bend the lookup: the energy swirls and drifts upward
    vec2 w = vec2(zFbm2(q + vec2(tt, -tt * 0.7), 3), zFbm2(q * 1.3 + vec2(-tt * 0.6, tt) + 5.2, 3));
    float n = zFbm2(q + 2.4 * (w - 0.5) + vec2(0.0, -tt * 1.6), 4) / 0.97;
    // thin bright ridges where the noise crosses its middle value
    float vein = pow(clamp(1.0 - abs(2.0 * n - 1.0), 0.0, 1.0), 5.0);
    float slow = 0.5 + 0.5 * sin(t * 1.3 + n * 6.0);

    vec3 deep  = vec3(0.16, 0.02, 0.38);
    vec3 mid   = vec3(0.50, 0.10, 0.80);
    vec3 light = vec3(0.86, 0.46, 1.00);
    vec3 col = mix(deep, mid, smoothstep(0.20, 0.70, n));
    col = mix(col, light, smoothstep(0.62, 0.95, n) * 0.6);
    col += vec3(0.80, 0.62, 1.00) * vein * (0.7 + 0.5 * slow);

    // sparks that rise through the portal
    float sparks = 0.0;
    if (PORTAL_SPARKS > 0.001) {
    for (int i = 0; i < 2; i++) {
        vec2 sp = p * (4.0 + 3.0 * float(i)) + vec2(float(i) * 9.1, -t * (0.55 + 0.35 * float(i)));
        vec2 cell = floor(sp);
        vec2 f = fract(sp) - 0.5;
        float h = zHash21(cell + float(i) * 31.0);
        sparks += step(0.93 - 0.05 * PORTAL_SPARKS, h) * exp(-dot(f, f) * 38.0) * (0.55 + 0.45 * sin(t * 5.0 + h * 50.0));
    }
    col += vec3(1.0, 0.90, 1.00) * sparks * 1.1;
    }

    float alpha = clamp(0.50 + 0.28 * n + 0.22 * vein + 0.35 * sparks, 0.0, 0.93);
#if PORTAL_LOOK == 2
    // the game's own texture shows through a little
    col = mix(col, tex * vec3(1.10, 0.80, 1.35), 0.35);
#endif
    return vec4(col * PORTAL_GLOW, alpha);
}

// Look 3, Aurora: curtains of green, blue and violet light that sway sideways and rise like northern lights, with faint stars.
vec4 zPortalAurora(vec2 p, float t) {
    float wob = zFbm2(vec2(p.x * 0.7 + t * 0.05, p.y * 0.30 - t * 0.12), 3);
    vec3 col = mix(vec3(0.05, 0.10, 0.30), vec3(0.20, 0.06, 0.42), wob);          // night sky behind the curtains
    float lum = 0.0;
    for (int i = 0; i < 3; i++) {
        float fi = float(i);
        float f = 1.6 + 1.25 * fi;
        float s = sin(p.x * f + wob * (4.0 + 1.4 * fi) + t * zSn(0.55 + 0.22 * fi) + fi * 2.1);
        float ray = pow(0.5 + 0.5 * s, 1.5 + 0.6 * fi);                             // soft vertical ribbons
        float rise = 0.55 + 0.45 * sin(p.y * (0.9 + 0.3 * fi) - t * zSn(0.9 + 0.2 * fi) + wob * 3.0 + fi);
        float a = ray * rise;
        vec3 lc = (i == 0) ? vec3(0.10, 1.00, 0.55) : ((i == 1) ? vec3(0.20, 0.60, 1.00) : vec3(0.85, 0.30, 1.00));
        col += lc * a * (1.15 - 0.20 * fi);
        lum += a;
    }
    float stars = 0.0;
    if (PORTAL_SPARKS > 0.001) {
        vec2 sp = p * 7.0;
        vec2 cell = floor(sp);
        vec2 f = fract(sp) - 0.5;
        float h = zHash21(cell + 3.7);
        stars = step(0.94 - 0.05 * PORTAL_SPARKS, h) * exp(-dot(f, f) * 40.0) * (0.5 + 0.5 * sin(t * 3.0 + h * 60.0));
        col += vec3(0.9, 1.0, 1.0) * stars;
    }
    float alpha = clamp(0.60 + 0.25 * lum + 0.30 * stars, 0.0, 0.93);
    return vec4(col * PORTAL_GLOW, alpha);
}

// Look 4, Inferno: a crust of dark rock over glowing magma. The magma shows through cracks that flow upward, and embers rise.
vec4 zPortalInferno(vec2 p, float t) {
    vec2 q = p * 2.1;
    float tt = t * 0.30;
    vec2 w = vec2(zFbm2(q * 0.6 + vec2(tt, 0.0), 3), zFbm2(q * 0.6 + vec2(0.0, -tt) + 4.1, 3));
    q += 1.6 * (w - 0.5) + vec2(0.0, -tt * 1.1);                                    // the whole crust drifts and bends
    // cellular pattern: the distance to the nearest and second nearest cell point; their difference is small at the cracks
    vec2 ip = floor(q);
    vec2 fp = fract(q);
    float d1 = 8.0;
    float d2 = 8.0;
    for (int j = -1; j <= 1; j++) {
        for (int i = -1; i <= 1; i++) {
            vec2 g = vec2(float(i), float(j));
            vec2 o = zHash22(ip + g);
            o = 0.5 + 0.5 * sin(t * zSn(0.7) + 6.2831853 * o);                      // the cell points slowly move
            float d = length(g + o - fp);
            if (d < d1) { d2 = d1; d1 = d; } else if (d < d2) { d2 = d; }
        }
    }
    float crack = 1.0 - smoothstep(0.0, 0.22, d2 - d1);                              // 1 right on a crack
    float heat = 0.5 + 0.5 * sin(t * zSn(1.3) + w.x * 8.0);
    vec3 rock = vec3(0.10, 0.015, 0.01) + vec3(0.18, 0.03, 0.01) * zNoise2(q * 2.3);
    vec3 magma = mix(vec3(1.00, 0.28, 0.02), vec3(1.00, 0.80, 0.30), crack * crack * (0.5 + 0.5 * heat));
    vec3 col = mix(rock, magma, clamp(crack * 1.15, 0.0, 1.0));
    col += vec3(0.55, 0.10, 0.0) * (1.0 - crack) * 0.35 * (0.5 + 0.5 * heat);       // the rock glows a little from below
    float embers = 0.0;
    if (PORTAL_SPARKS > 0.001) {
        for (int i = 0; i < 2; i++) {
            vec2 sp = p * (4.5 + 2.5 * float(i)) + vec2(float(i) * 5.3, -t * (0.7 + 0.4 * float(i)));
            vec2 cell = floor(sp);
            vec2 f = fract(sp) - 0.5;
            float h = zHash21(cell + float(i) * 19.0);
            embers += step(0.93 - 0.05 * PORTAL_SPARKS, h) * exp(-dot(f, f) * 36.0) * (0.55 + 0.45 * sin(t * 5.0 + h * 40.0));
        }
        col += vec3(1.0, 0.65, 0.15) * embers * 1.2;
    }
    float alpha = clamp(0.58 + 0.30 * crack + 0.30 * embers, 0.0, 0.94);
    return vec4(col * PORTAL_GLOW, alpha);
}

// Colour (rgb) and opacity (a) of the portal at this point of its plane.
vec4 zPortalLook(vec2 p, vec3 tex, float t) {
#if PORTAL_LOOK == 3
    return zPortalAurora(p, t);
#elif PORTAL_LOOK == 4
    return zPortalInferno(p, t);
#else
    return zPortalSwirl(p, tex, t);
#endif
}

// How much the picture behind the portal is shifted (-1 .. 1 on both axes, see the glass mask in the final pass).
vec2 zPortalWobble(vec2 p, float t) {
    return (vec2(zNoise2(p * 3.0 + vec2(t * 0.8, 0.0)), zNoise2(p * 3.0 + vec2(0.0, t * 0.7) + 7.0)) - 0.5) * 1.4;
}

#endif
#endif
