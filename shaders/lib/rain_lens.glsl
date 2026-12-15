// Zen240 - rain on the lens. Drops that run down the screen in fits and starts and leave a thin wet trail, and small drops that sit on
// the glass, swell and fade. Every drop is a little lens: it shows the picture upside down, with a bright highlight and a dark rim.
// Needs only the hash functions of common.glsl (and the LENS_* settings of settings.glsl). All sizes are in units of the screen height,
// so the drops look the same at every resolution.
// Settings: LENS_DROP_SIZE (size), LENS_RUN_AMOUNT (big running drops), LENS_STILL_AMOUNT (small drops that sit), LENS_RUN_SPEED,
// LENS_TRAIL_LENGTH (0 = no trail) and LENS_REFRACTION (how much a drop bends the picture). Highlight and rim are scaled in the final pass.
//
// zRainLens(uv, aspect, amt, t): amt 0..1+ is how wet the lens is (0 = dry). Returns:
//   xy = how far the picture is looked up from, in uv units (add it to the uv of the picture),
//   z  = highlight (add light), w = dark rim and wet film (darken a little).
#ifndef ZEN_RAIN_LENS_GLSL
#define ZEN_RAIN_LENS_GLSL

// One drop. d: from the centre of the drop to the pixel, R: radius. Returns (offset.xy, highlight, rim).
vec4 zLensDrop(vec2 d, float R) {
    vec2 dn = vec2(d.x / (R * 0.85), d.y / (R * 1.10));              // a little taller than wide, like a real drop
    float rr = length(dn);
    float body = 1.0 - smoothstep(0.72, 1.0, rr);
    if (body <= 0.0) return vec4(0.0);
    vec2 off = -d * body * 1.5;                                        // a drop shows the picture upside down
    float gloss = (1.0 - smoothstep(0.0, 0.45, length(dn - vec2(-0.30, 0.38)))) * 0.85
                + (1.0 - smoothstep(0.0, 0.30, length(dn - vec2(0.32, -0.40)))) * 0.25;
    float rim = smoothstep(0.45, 0.92, rr) * body;
    return vec4(off, gloss * body, rim);
}

vec4 zRainLens(vec2 uv, float aspect, float amt, float t) {
    vec2 P = vec2(uv.x * aspect, uv.y);
    vec4 acc = vec4(0.0);
    float dropSize = LENS_DROP_SIZE;
    float colScale = max(dropSize, 1.0);                               // bigger drops need wider columns and cells, else their sides are cut off

    // ---- drops that run down, in columns; two per column, each starts again and again at the top ----
    float cw = 0.11 * colScale;
    float colId = floor(P.x / cw);
    for (int s = 0; s < 2; s++) {
        float fs = float(s);
        vec2 cs = vec2(colId, fs * 7.3);
        float h = zHash21(cs);
        float period = mix(5.5, 10.5, zHash21(cs + 3.3));
        float tc = t * LENS_RUN_SPEED / period + h * 5.0;
        float ci = floor(tc);
        float ct = fract(tc);
        vec3 r = vec3(zHash21(vec2(colId * 1.7 + fs * 11.0, ci)),
                      zHash21(vec2(colId * 2.9 + fs * 5.0, ci + 17.0)),
                      zHash21(vec2(colId * 4.1 + fs * 3.0, ci + 31.0)));
        if (r.x < amt * 0.80 * LENS_RUN_AMOUNT) {
            float R = mix(0.014, 0.032, r.y * r.y) * dropSize;
            // run: faster with time, slowing down now and then (never going back)
            float f = pow(ct, 1.25) - 0.016 * sin(ct * 58.0 + r.z * 9.0);
            float y = 1.08 - f * 1.25;
            float wig = 0.0035 * sin(y * 45.0 + r.z * 20.0);
            vec2 C = vec2((colId + 0.5) * cw + (r.z - 0.5) * cw * 0.6 + wig, y);
            vec2 d = P - C;
            acc += zLensDrop(d, R);

            // the trail: thin and tapering, above the drop (where it has come from)
            float dy = d.y;
            float trailLen = 0.45 * LENS_TRAIL_LENGTH;
            if (trailLen > 0.001 && dy > 0.0 && dy < trailLen) {
                float taper = 1.0 - dy / trailLen;
                float w = R * 0.42 * (0.35 + 0.65 * taper);
                float tr = (1.0 - smoothstep(w * 0.4, w, abs(d.x - wig * 0.4))) * taper;
                acc.x += -d.x * tr * 0.9;                          // a thin lens: bends sideways a little
                acc.w += tr * 0.55;
                acc.z += tr * 0.22;
                // small beads left behind in the trail
                float k = dy * 15.0;
                float kid = floor(k);
                float hb = zHash21(vec2(kid, colId + fs * 13.0 + ci * 0.37));
                if (hb > 0.72) {
                    vec2 bd = vec2(d.x - (hb - 0.8) * R * 0.5, (fract(k) - 0.5) / 15.0);
                    acc += zLensDrop(bd, R * 0.30 * (0.5 + hb)) * taper;
                }
            }
        }
    }

    // ---- small drops that sit on the glass: they swell, stay a while and fade ----
    float cs2 = 0.075 * colScale;
    vec2 cell = floor(P / cs2);
    float hc = zHash21(cell + 91.0);
    if (hc < amt * 0.70 * LENS_STILL_AMOUNT) {
        float life = fract(t / mix(9.0, 17.0, zHash21(cell + 5.5)) + zHash21(cell + 8.8));
        float a = smoothstep(0.0, 0.14, life) * (1.0 - smoothstep(0.75, 1.0, life));
        vec2 ctr = (cell + 0.5 + (zHash22(cell + 3.0) - 0.5) * 0.5) * cs2;
        float R = mix(0.0045, 0.0125, zHash21(cell + 13.0)) * dropSize * (0.4 + 0.6 * a);
        acc += zLensDrop(P - ctr, R) * a;
    }

    return vec4(acc.xy * LENS_REFRACTION / vec2(aspect, 1.0), clamp(acc.z, 0.0, 1.0), clamp(acc.w, 0.0, 1.0));
}

#endif
