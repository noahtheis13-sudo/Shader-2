// Zen240 - molten lava. A surface made of cooled dark crust plates that drift on glowing lava, with bright cracks along their
// edges, fine hot specks and bubbles that pop and send out a ring. Made on the fly from the world position, so it never repeats
// and never has the seams of the game's 16 x 16 texture. Top faces drift slowly, side faces run downward.
// LAVA_LOOK: 0 = the game's texture, 1 = molten, 2 = molten with the game's texture lighting up the heat,
// 3 = cracked basalt (dark plates with glowing seams), 4 = rivers (long bright streaks that flow),
// 5 = magma (bright orange and yellow like the game's lava, with a dark film that tears open and bubbles),
// 6 = Vanilla+ (the game's own lava texture, only a little livelier: soft swells, a few hot spots, cooler patches, rare bubbles).
// Include after settings and common. Returns the colour of the surface (0..1, it glows by itself).
#ifndef ZEN_LAVA_LOOK_GLSL
#define ZEN_LAVA_LOOK_GLSL

#if LAVA_LOOK > 0

// Colour of the heat: black-red crust, deep red, orange, yellow, nearly white in the hottest cracks.
vec3 zLavaRamp(float heat) {
    vec3 c = mix(vec3(0.060, 0.012, 0.008), vec3(0.50, 0.050, 0.010), smoothstep(0.00, 0.38, heat));
    c = mix(c, vec3(1.00, 0.280, 0.020), smoothstep(0.30, 0.78, heat));
    c = mix(c, vec3(1.00, 0.720, 0.200), smoothstep(0.78, 1.08, heat));
    c = mix(c, vec3(1.00, 0.950, 0.600), smoothstep(1.08, 1.25, heat));
    return c;
}

// Look 1 / 2: molten. world: the point in world coordinates, wN: world space normal, texLum: brightness of the game's lava
// texel, t: time (s).
vec3 zLavaMolten(vec3 world, vec3 wN, float texLum, float t) {
    float up = smoothstep(0.55, 0.85, wN.y);
    float tt = t * LAVA_SPEED;

    // Coordinates on the face: top = x / z, side = along the face and height (the pattern slides downward).
    vec2 pSide = vec2(world.x * abs(wN.z) + world.z * abs(wN.x), world.y + tt * 0.10);
    vec2 p = mix(pSide, world.xz, up);
    vec2 q = p * 0.60;
    vec2 flow = vec2(0.050, 0.032) * tt * up;          // the crust drifts across the top
    vec2 ev = vec2(tt * 0.030, -tt * 0.021);           // slow change of the pattern itself

    // Warped noise: where it is high there is crust, where it is low there is open lava.
    vec2 w = vec2(zFbm2(q * 0.9 + flow + vec2(3.1, 1.7) + ev, 3),
                  zFbm2(q * 0.9 - flow + vec2(7.7, 5.2) - ev, 3)) - 0.5;
    float n = zFbm2(q + w * 1.7 + flow * 0.7, 4);
    n -= (1.0 - LAVA_CRUST) * 0.30;                    // Lava Crust: less crust (<1) or more (>1)
    float molten = 1.0 - smoothstep(0.37, 0.60, n);
    float core = 1.0 - smoothstep(0.17, 0.40, n);                     // the deepest, hottest parts of the open lava
    float edge = 1.0 - smoothstep(0.0, 0.065, abs(n - 0.485));         // glowing cracks along the rim of the crust

    // Soft warm patches in the open lava, and faint variation in the crust.
    float n2 = zFbm2(q * 2.4 - w * 1.4 + flow * 1.4 + 11.0, 3);
    float warm = smoothstep(0.50, 0.74, n2);

    float heat = 0.07 + 0.30 * n2 * (1.0 - molten)                     // crust: nearly black, a little red where it is thin
               + molten * (0.50 + 0.28 * core + 0.12 * warm)
               + 0.55 * edge;

    // Bubbles: a few spots swell, pop and send out a thin bright ring.
    vec2 bp = p * 2.2;
    vec2 cell = floor(bp);
    float rnd = zHash21(cell);
    float ph = fract(tt * 0.22 + rnd * 7.0);
    vec2 f = fract(bp) - 0.5 + (zHash22(cell + 5.0) - 0.5) * 0.5;
    float ring = (1.0 - smoothstep(0.0, 0.05, abs(length(f) - ph * 0.42))) * (1.0 - ph) * step(0.55, rnd);
    heat += ring * 0.50 * molten;

#if LAVA_LOOK == 2
    heat *= mix(1.0, 0.55 + 0.90 * texLum, 0.55);      // the game's texture still shows through
#endif
    heat *= 1.0 + 0.06 * sin(t * 1.1 + n * 8.0);       // a slow breathing
    heat = clamp(heat, 0.0, 1.25);

    return zLavaRamp(heat);
}

// Look 3: cracked basalt. The crust is broken into dark plates (a Voronoi pattern whose points drift very slowly); lava glows
// in the seams between them and pulses along them. A few plates are hot from below and glow dull red.
vec3 zLavaCracked(vec3 world, vec3 wN, float t) {
    float up = smoothstep(0.55, 0.85, wN.y);
    float tt = t * LAVA_SPEED;
    vec2 pSide = vec2(world.x * abs(wN.z) + world.z * abs(wN.x), world.y + tt * 0.06);
    vec2 p = mix(pSide, world.xz, up) * 0.62;

    // nearest and second nearest point of the plate pattern
    vec2 ip = floor(p);
    vec2 fp = p - ip;
    float f1 = 8.0;
    float f2 = 8.0;
    float id = 0.0;
    for (int j = -1; j <= 1; j++) {
        for (int i = -1; i <= 1; i++) {
            vec2 g = vec2(float(i), float(j));
            vec2 h = zHash22(ip + g);
            vec2 o = 0.5 + 0.36 * sin(tt * 0.16 + 6.2831 * h);
            float d = length(g + o - fp);
            if (d < f1) { f2 = f1; f1 = d; id = h.x; }
            else if (d < f2) { f2 = d; }
        }
    }
    float gap = f2 - f1;                                               // 0 on a seam, grows towards the middle of a plate

    float nz = zFbm2(p * 3.1 + 7.0 + vec2(tt * 0.02, 0.0), 3);        // grain of the crust and uneven seam width
    float seamW = mix(0.40, 0.12, clamp(LAVA_CRUST / 1.5, 0.0, 1.0)) * (0.7 + 0.6 * nz);
    float seam = 1.0 - smoothstep(0.0, seamW, gap);
    float spill = exp(-gap * 6.0) * 0.38;                              // the seam lights up the rim of the plate a little

    // the glow runs along the seams in slow waves
    float wave = 0.80 + 0.20 * sin(tt * 1.4 + id * 40.0 + (p.x + p.y) * 2.0);
    float hotPlate = smoothstep(0.80, 0.95, id) * (0.55 + 0.45 * sin(tt * 0.9 + id * 17.0));

    float heat = 0.09 + 0.12 * nz                                      // dark basalt with a little grain
               + 0.20 * hotPlate * (1.0 - 0.5 * smoothstep(0.0, 0.5, gap))
               + spill * wave
               + seam * (0.80 + 0.35 * nz) * wave;
    return zLavaRamp(clamp(heat, 0.0, 1.25));
}

// Look 4: rivers. Long bright ribbons that flow in one direction over dark red lava (across a face, down a wall).
vec3 zLavaRivers(vec3 world, vec3 wN, float t) {
    float up = smoothstep(0.55, 0.85, wN.y);
    float tt = t * LAVA_SPEED;
    float along = mix(-world.y, world.x, up);                          // the direction of the flow
    float across = mix(world.x * abs(wN.z) + world.z * abs(wN.x), world.z, up);
    vec2 pr = vec2(along * 0.24 - tt * 0.28, across * 0.95);           // stretched: long along the flow, narrow across

    vec2 w = vec2(zFbm2(pr * 0.7 + vec2(5.0, 1.0), 3), zFbm2(pr * 0.7 + vec2(9.0, 4.0) + tt * 0.02, 3)) - 0.5;
    float n = zFbm2(pr + w * 1.3, 4);
    float ribbon = pow(1.0 - abs(2.0 * n - 1.0), 4.0);                 // thin bright lines where the noise crosses its middle
    float body = zFbm2(pr * 0.45 + vec2(20.0, 3.0), 3);                // broad dark and bright bands
    float fine = zFbm2(pr * vec2(1.6, 2.6) + vec2(-tt * 0.5, 11.0), 3);   // quick small ripples on the ribbons

    float heat = 0.20 + 0.46 * body + 0.70 * ribbon * (0.70 + 0.55 * fine);
    heat *= 1.0 + 0.05 * sin(t * 1.3 + body * 9.0);
    return zLavaRamp(clamp(heat, 0.0, 1.25));
}

// Look 5: magma. What lava looks like in the game, only deeper and alive: orange with yellow blotches and red gaps (the mottling
// of the game's texture), large slow swells under it, a dark red film that floats on top and tears open with a bright edge, and
// bubbles that swell, pop and send out a ring. Two layers drift at different speeds, which gives it depth.
vec3 zLavaMagma(vec3 world, vec3 wN, float t) {
    float up = smoothstep(0.55, 0.85, wN.y);
    float tt = t * LAVA_SPEED;
    vec2 pSide = vec2(world.x * abs(wN.z) + world.z * abs(wN.x), world.y + tt * 0.12);
    vec2 p = mix(pSide, world.xz, up);
    vec2 drift = vec2(0.040, 0.026) * tt * up;
    vec2 ev = vec2(tt * 0.028, -tt * 0.019);

    // large slow swells (the glow from deep down)
    vec2 w1 = vec2(zFbm2(p * 0.30 + drift + ev + vec2(2.0, 8.0), 3),
                   zFbm2(p * 0.30 - drift - ev + vec2(6.0, 1.0), 3)) - 0.5;
    float deep = zFbm2(p * 0.42 + w1 * 1.8 + drift * 0.6, 4);

    // mottling: blotches of yellow in the orange
    vec2 w2 = vec2(zFbm2(p * 0.9 + ev * 2.0 + vec2(4.0, 3.0), 3),
                   zFbm2(p * 0.9 - ev * 2.0 + vec2(9.0, 7.0), 3)) - 0.5;
    float mott = zFbm2(p * 1.10 + w2 * 1.3 - drift * 1.6 + 13.0, 4);

    // the film on top: dark, drifts the other way, tears open
    float skinN = zFbm2(p * 0.55 + vec2(-drift.y, drift.x) * 1.3 + w1 * 0.9 + 31.0, 4);
    skinN -= (1.0 - LAVA_CRUST) * 0.20;
    float skin = smoothstep(0.50, 0.64, skinN);                        // 1 = covered by the film
    float tear = 1.0 - smoothstep(0.0, 0.045, abs(skinN - 0.57));      // the bright edge where it is torn open

    float heat = 0.76 + 1.00 * (mott - 0.46) + 0.65 * (deep - 0.46);   // open lava
    heat = mix(heat, 0.30 + 0.30 * mott, skin * 0.88);                 // under the film: darker, redder
    heat += 0.36 * tear;

    // bubbles
    vec2 bp = p * 1.15;
    vec2 cell = floor(bp);
    float rnd = zHash21(cell);
    float ph = fract(tt * 0.20 + rnd * 7.0);
    vec2 f = fract(bp) - 0.5 + (zHash22(cell + 5.0) - 0.5) * 0.5;
    float r = length(f);
    float live = step(0.80, rnd) * (1.0 - ph);
    float ring = (1.0 - smoothstep(0.0, 0.05, abs(r - ph * 0.42))) * live;
    float swell = (1.0 - smoothstep(0.0, 0.34, r)) * smoothstep(0.0, 0.35, 1.0 - ph) * step(0.80, rnd) * 0.40;
    heat += (ring * 0.45 + swell) * (1.0 - skin);

    heat *= 1.0 + 0.05 * sin(t * 1.2 + deep * 9.0);                    // a slow breathing
    return zLavaRamp(clamp(heat, 0.0, 1.25));
}

// Look 6: Vanilla+. The game's own lava texture stays what you see; on top of it comes only a little: the brightness drifts in soft
// swells (about 10 %), a few spots glow a little more yellow, a few patches are a little cooler and redder, and now and then a
// small bubble swells and pops. Nothing else changes, so it looks like normal lava, just not quite so flat.
vec3 zLavaEnhanced(vec3 tex, vec3 world, vec3 wN, float t) {
    float up = smoothstep(0.55, 0.85, wN.y);
    float tt = t * LAVA_SPEED;
    vec2 pSide = vec2(world.x * abs(wN.z) + world.z * abs(wN.x), world.y + tt * 0.10);
    vec2 p = mix(pSide, world.xz, up);
    vec2 drift = vec2(0.030, 0.020) * tt * up;

    float swell = zFbm2(p * 0.45 + drift + vec2(3.0, 9.0), 4);                       // soft swells
    float spots = smoothstep(0.58, 0.82, zFbm2(p * 1.2 - drift * 1.8 + 17.0, 3));    // a few hot spots
    float cool = smoothstep(0.60, 0.80, zFbm2(p * 0.8 + vec2(-drift.y, drift.x) * 1.5 + 41.0, 3));   // a few cooler patches

    vec3 c = tex;
    c *= clamp(0.97 + 0.50 * (swell - 0.40), 0.95, 1.16);                         // brighter swells; darkening would turn yellow olive
    float cl = dot(c, vec3(0.299, 0.587, 0.114));
    c = mix(c, vec3(1.00, 0.27, 0.04) * (cl * 1.05), cool * 0.55);                   // cooler: deeper orange-red, never muddy
    c = mix(c, vec3(1.00, 0.78, 0.30), spots * 0.28 * smoothstep(0.35, 0.75, cl));   // hotter: a little yellow-white

    // rare small bubbles
    vec2 bp = p * 1.4;
    vec2 cell = floor(bp);
    float rnd = zHash21(cell);
    float ph = fract(tt * 0.18 + rnd * 7.0);
    vec2 f = fract(bp) - 0.5 + (zHash22(cell + 5.0) - 0.5) * 0.5;
    float r = length(f);
    float live = step(0.90, rnd) * (1.0 - ph);
    float ring = (1.0 - smoothstep(0.0, 0.06, abs(r - ph * 0.40))) * live;
    float swl = (1.0 - smoothstep(0.0, 0.30, r)) * smoothstep(0.0, 0.35, 1.0 - ph) * step(0.90, rnd);
    c += vec3(0.28, 0.15, 0.02) * (ring * 0.9 + swl * 0.5);

    return clamp(c, 0.0, 1.0);
}

// The lava colour for the chosen look. tex: the game's lava texel.
vec3 zLavaLook(vec3 world, vec3 wN, vec3 tex, float t) {
#if LAVA_LOOK == 3
    return zLavaCracked(world, wN, t);
#elif LAVA_LOOK == 4
    return zLavaRivers(world, wN, t);
#elif LAVA_LOOK == 5
    return zLavaMagma(world, wN, t);
#elif LAVA_LOOK == 6
    return zLavaEnhanced(tex, world, wN, t);
#else
    return zLavaMolten(world, wN, dot(tex, vec3(0.299, 0.587, 0.114)), t);
#endif
}

#endif
#endif
