// Zen240 - what the effects that fly out of portals look like (the fragment side; the geometry side is spark_common.glsl).
// Include after settings.glsl. Only maths, no uniforms, so it can be tried out on its own.
//
// The Nether portal is drawn in the translucent pass, so its effects can be soft and blended: zNetherFxLook() returns colour (rgb, brighter than 1 so that
// bloom picks it up) and opacity (a).
// The End portal is a block entity drawn without blending, so its effects have a hard edge: zEndFxLook() returns colour (rgb) and a mask (a: 1 = draw,
// 0 = discard the pixel). Soft things (the nebula clouds) are drawn with a dither pattern: the pixels are drawn or not in a fine pattern, and with the
// anti-aliasing (TAA) that looks soft. With bloom and TAA the hard edge of the others is hardly seen.
//
// Types. Nether: 0 Spark, 1 Comet, 2 Orb, 3 Ember, 4 Wisp, 5 Rune, 6 Firefly, 7 Ring.  End: 0 Star, 1 Dot, 2 Shard, 3 Shooting star, 4 Nebula, 5 Ring, 6 Eye.
#ifndef ZEN_SPARK_FRAG_GLSL
#define ZEN_SPARK_FRAG_GLSL

float zSHash(vec2 p) {
    p = fract(p * vec2(0.1031, 0.1030));
    p += dot(p, p.yx + 33.33);
    return fract((p.x + p.y) * p.x);
}

float zSNoise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(zSHash(i), zSHash(i + vec2(1.0, 0.0)), f.x), mix(zSHash(i + vec2(0.0, 1.0)), zSHash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// distance of p to the line piece a - b
float zSeg(vec2 p, vec2 a, vec2 b) {
    vec2 pa = p - a;
    vec2 ba = b - a;
    float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
    return length(pa - ba * h);
}

// A fine pattern for "half transparent" without blending: a pixel is drawn where the opacity is above this number.
float zDither(vec2 p) {
    return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715))));
}

// A rune: some of ten line pieces on a 3 x 3 grid, which ones depends on rnd. Returns the distance to the nearest piece.
float zRuneDist(vec2 q, float rnd) {
    float d = 1.0e3;
    if (fract(rnd * 7.31 + 0.11) > 0.5) d = min(d, zSeg(q, vec2(-0.5, 0.5), vec2(0.5, 0.5)));
    if (fract(rnd * 5.17 + 0.37) > 0.5) d = min(d, zSeg(q, vec2(-0.5, -0.5), vec2(0.5, -0.5)));
    if (fract(rnd * 3.77 + 0.59) > 0.5) d = min(d, zSeg(q, vec2(-0.5, 0.5), vec2(-0.5, -0.5)));
    if (fract(rnd * 9.13 + 0.83) > 0.5) d = min(d, zSeg(q, vec2(0.5, 0.5), vec2(0.5, -0.5)));
    if (fract(rnd * 6.29 + 0.23) > 0.45) d = min(d, zSeg(q, vec2(-0.5, 0.0), vec2(0.5, 0.0)));
    if (fract(rnd * 4.43 + 0.71) > 0.45) d = min(d, zSeg(q, vec2(0.0, 0.5), vec2(0.0, -0.5)));
    if (fract(rnd * 8.51 + 0.47) > 0.6) d = min(d, zSeg(q, vec2(-0.5, 0.5), vec2(0.5, -0.5)));
    if (fract(rnd * 2.89 + 0.91) > 0.6) d = min(d, zSeg(q, vec2(0.5, 0.5), vec2(-0.5, -0.5)));
    if (fract(rnd * 1.97 + 0.67) > 0.55) d = min(d, zSeg(q, vec2(-0.5, 0.0), vec2(0.0, 0.5)));
    if (fract(rnd * 3.31 + 0.19) > 0.55) d = min(d, zSeg(q, vec2(0.0, 0.5), vec2(0.5, 0.0)));
    if (d > 900.0) d = zSeg(q, vec2(-0.5, 0.0), vec2(0.5, 0.0));                  // never empty
    return d;
}

// type: see above. q: the corner of the square of the effect (-1 .. 1). For a comet q.y = +1 is the front end and the square is ZEN_COMET_STRETCH times
// longer than wide; for a ring the square lies in the plane of the portal. life: 0 .. 1 (fades in and out), age: 0 .. 1 (young ones are hotter),
// rnd: 0 .. 1 (differs from one to the next), col: the colour.
vec4 zNetherFxLook(int type, vec2 q, float life, float age, float rnd, vec3 col, float time) {
    float tw = 0.80 + 0.20 * sin(time * (6.0 + 5.0 * rnd) + rnd * 40.0);          // a slow flicker, different for every one
    float heat = 1.0 - age;
    float d = length(q);
    float core = 0.0;
    float I = 0.0;                                                                   // how much light, 0 .. 1
    float aMul = 1.2;
    if (type == 1) {
        // Comet: a bright head at the front and a tail that gets thinner and fainter.
        float cometStretch = 6.0;                                                    // = ZEN_COMET_STRETCH (spark_common.glsl is not included here)
        float yHead = 1.0 - 1.0 / cometStretch;
        vec2 u = vec2(q.x, (q.y - yHead) * cometStretch);                            // in head radii, the head is at (0, 0)
        float tailLen = 2.0 * cometStretch - 1.0;
        float s = clamp(-u.y / tailLen, 0.0, 1.0);                                   // 0 at the head .. 1 at the end of the tail
        float w = mix(0.46, 0.07, s);
        float tx = u.x / w;
        float tail = exp(-tx * tx * 1.6) * pow(1.0 - s, 1.8) * step(u.y, 0.0);
        float head = exp(-dot(u, u) * 3.4);
        float winX = 1.0 - smoothstep(0.55, 1.0, abs(u.x));
        float winF = 1.0 - smoothstep(0.55, 1.0, u.y);
        float winE = 1.0 - smoothstep(0.70, 1.0, s);
        core = head * winX * winF;
        I = max(head, tail * 0.8) * winX * winF * winE;
    } else if (type == 2) {
        // Orb: a big soft light with a bright heart and a faint ring.
        float body = 1.0 - smoothstep(0.0, 1.0, d);
        float ring = exp(-pow((d - 0.62) * 7.0, 2.0)) * 0.22 * (1.0 - smoothstep(0.70, 1.0, d));
        core = exp(-d * d * 9.0) * 0.85;
        I = clamp(body * body * 0.80 + ring + core, 0.0, 1.0);
    } else if (type == 3) {
        // Ember: a tiny hot core in a small halo, it flickers fast.
        core = exp(-d * d * 22.0);
        float halo = exp(-d * d * 5.0) * 0.45 * (1.0 - smoothstep(0.55, 1.0, d));
        I = max(core, halo);
        tw = 0.60 + 0.40 * sin(time * (14.0 + 9.0 * rnd) + rnd * 50.0);
    } else if (type == 4) {
        // Wisp: a big soft curl, thickness from noise that drifts, so that it looks like a wisp of mist or smoke.
        vec2 p = q * 2.0 + vec2(rnd * 17.0 + time * 0.10 * (rnd - 0.5), time * 0.08);
        float n = zSNoise(p) * 0.65 + zSNoise(p * 2.1 + 7.3) * 0.35;
        float body = 1.0 - smoothstep(0.15, 1.0, d);
        I = clamp(body * body * (0.25 + 1.15 * n), 0.0, 1.0);
        aMul = 0.70;
        tw = 0.88 + 0.12 * sin(time * 1.3 + rnd * 20.0);
    } else if (type == 5) {
        // Rune: a small glyph made of lines, glowing, with a little halo.
        float gd = zRuneDist(q, rnd);
        float line = 1.0 - smoothstep(0.045, 0.10, gd);
        float halo = exp(-gd * gd * 40.0) * 0.35;
        I = clamp(line + halo, 0.0, 1.0) * (1.0 - smoothstep(0.80, 1.0, d));
        core = line * 0.6;
        tw = 0.70 + 0.30 * sin(time * 3.0 + rnd * 20.0);
    } else if (type == 6) {
        // Firefly: a small soft light that blinks.
        float blink = pow(0.5 + 0.5 * sin(time * (2.0 + 3.0 * rnd) + rnd * 30.0), 3.0);
        core = exp(-d * d * 14.0);
        float halo = exp(-d * d * 3.0) * 0.5 * (1.0 - smoothstep(0.55, 1.0, d));
        I = max(core, halo) * (0.15 + 0.85 * blink);
        tw = 1.0;
    } else if (type == 7) {
        // Ring: a thin glowing ring that spreads over the portal.
        float ring = exp(-pow((d - 0.80) * 14.0, 2.0));
        I = (ring + 0.04 * (1.0 - smoothstep(0.0, 0.8, d))) * (1.0 - smoothstep(0.88, 1.0, d));
        core = ring * 0.2;
        aMul = 0.60;
        tw = 1.0;
    } else {
        // Spark: a hot, small core in a soft halo.
        core = exp(-d * d * 16.0);
        float halo = exp(-d * d * 3.5) * 0.5 * (1.0 - smoothstep(0.55, 1.0, d));
        I = max(core, halo);
    }
    vec3 hot = mix(col, vec3(1.0, 0.96, 0.90), 0.50 + 0.30 * heat);                  // the core is nearly white, the edge has the colour
    vec3 rgb = mix(col, hot, core) * (0.8 + 2.2 * I) * tw;
    if (type == 4) rgb = col * (0.45 + 1.0 * I) * tw;                                // mist does not glow white
    return vec4(rgb, clamp(I * aMul * life, 0.0, 1.0));
}

// type: see above. q: the corner of the square of the effect (-1 .. 1, for the stars, shards and nebula already turned by the geometry shader),
// life: 0 .. 1, age: 0 .. 1, rnd: 0 .. 1, col: colour, pix: gl_FragCoord.xy (for the dither pattern).
vec4 zEndFxLook(int type, vec2 q, float life, float age, float rnd, vec3 col, float time, vec2 pix) {
    float tw = 0.5 + 0.5 * sin(time * (4.0 + 4.0 * rnd) + rnd * 30.0);               // twinkle, 0 .. 1
    float d = length(q);
    if (type == 3) {
        // Shooting star: a hard-edged streak, round head in front and a tail that narrows.
        float cometStretch = 6.0;                                                    // = ZEN_COMET_STRETCH
        float yHead = 1.0 - 1.0 / cometStretch;
        vec2 u = vec2(q.x, (q.y - yHead) * cometStretch);
        float tailLen = 2.0 * cometStretch - 1.0;
        float s = clamp(-u.y / tailLen, 0.0, 1.0);
        float w = mix(0.50, 0.05, s);
        bool inHead = length(u) < 0.62 * (0.4 + 0.6 * life);
        bool inTail = (u.y <= 0.0) && abs(u.x) < w * life && s < 1.0;
        if (!(inHead || inTail)) return vec4(0.0);
        float bright = inHead ? 1.0 : (1.0 - s);
        vec3 rgb = mix(col, vec3(1.0), bright * bright * 0.45) * (0.9 + 2.0 * bright);
        return vec4(rgb, 1.0);
    }
    if (type == 4) {
        // Nebula: a big soft cloud (thickness from noise), drawn with the dither pattern.
        vec2 p = q * 2.0 + vec2(rnd * 13.0 + time * 0.04 * (rnd - 0.5), time * 0.05);
        float n = zSNoise(p) * 0.65 + zSNoise(p * 2.1 + 5.1) * 0.35;
        float body = 1.0 - smoothstep(0.10, 1.0, d);
        float al = body * body * (0.30 + 1.10 * n) * 0.85 * life;
        if (al <= zDither(pix)) return vec4(0.0);
        return vec4(col * (0.45 + 0.9 * n) * (0.85 + 0.30 * tw), 1.0);
    }
    if (type == 5) {
        // Ring: a thin ring that spreads over the portal.
        float e = abs(d - 0.80);
        if (e > 0.05 || d > 0.95) return vec4(0.0);
        float edge = 1.0 - e / 0.05;
        return vec4(col * (0.9 + 1.2 * edge) * (0.6 + 0.4 * life), 1.0);
    }
    if (type == 6) {
        // Eye: an almond with a bright outline, an iris that looks around, and a dark pupil. It blinks now and then.
        float blink = 0.15 + 0.85 * smoothstep(0.0, 0.25, abs(sin(time * 0.6 + rnd * 20.0)));
        vec2 e = vec2(q.x / 0.95, q.y / (0.55 * blink));
        float ee = dot(e, e);
        if (ee >= 1.0) return vec4(0.0);
        vec2 look = vec2(sin(time * 0.7 + rnd * 9.0) * 0.18, 0.0);
        float di = length(q - look);
        vec3 rgb = col * 0.35;
        if (ee > 0.68) rgb = col * 2.4;
        else if (di < 0.13) rgb = vec3(0.02, 0.0, 0.04);
        else if (di < 0.30) rgb = mix(vec3(1.0), col * 1.8, 0.55);
        return vec4(rgb * (0.7 + 0.3 * life), 1.0);
    }
    float R = (0.30 + 0.70 * life) * (0.85 + 0.15 * tw);                              // the spark gets smaller as it fades
    float s;
    if (type == 0) {
        // Star: four points with curved sides.
        vec2 a = pow(abs(q) + vec2(0.0001), vec2(0.6));
        s = pow(a.x + a.y, 1.0 / 0.6);
    } else if (type == 2) {
        // Shard: a thin diamond that flips over now and then (it gets narrow when it is seen edge-on).
        float flip = 0.30 + 0.70 * abs(cos(time * 1.3 + rnd * 20.0));
        s = abs(q.x) * 2.0 / flip + abs(q.y);
    } else {
        // Dot: round.
        s = d;
    }
    if (s >= R) return vec4(0.0);
    float inner = 1.0 - s / R;                                                       // 1 in the middle, 0 at the edge
    float facet = 1.0;
    if (type == 2) facet = 0.75 + 0.25 * step(0.0, q.x * q.y);                       // the two halves of the diamond catch the light differently
    vec3 rgb = mix(col, vec3(1.0), smoothstep(0.55, 1.0, inner) * 0.7) * (0.9 + 2.4 * inner * inner) * facet * (0.85 + 0.35 * tw);
    return vec4(rgb, 1.0);
}

#endif
