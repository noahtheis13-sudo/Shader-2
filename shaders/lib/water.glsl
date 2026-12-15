// Zen240 - water waves. Pure functions of the world position, so the vertex shader (moving the surface)
// and the final pass (reflections, foam, refraction) always agree.
#ifndef ZEN_WATER_GLSL
#define ZEN_WATER_GLSL

#if WAVE_STYLE == 0
const float WV_AMP = 0.012;
const float WV_K = 1.20;
const float WV_SPEED = 1.1;
#elif WAVE_STYLE == 2
const float WV_AMP = 0.070;
const float WV_K = 0.22;
const float WV_SPEED = 0.9;
#elif WAVE_STYLE == 3
const float WV_AMP = 0.055;
const float WV_K = 0.95;
const float WV_SPEED = 2.2;
#else
const float WV_AMP = 0.035;
const float WV_K = 0.55;
const float WV_SPEED = 1.4;
#endif

// How much the weather stirs the water (1 = calm). rain: pass the smoothed wetness, not rainStrength - on servers the weather
// can change from one moment to the next, and the waves would jump with it. Thunder only counts while it is wet.
float waterStir(float rain, float thunder) {
#if WATER_PHYSICS == 0
    return 1.0;
#elif WATER_PHYSICS == 1
    return 1.0 + rain * 0.7 * WATER_PHYSICS_STRENGTH;
#else
    return 1.0 + (rain * 0.7 + thunder * clamp(rain * 2.0, 0.0, 1.0) * 0.6) * WATER_PHYSICS_STRENGTH;
#endif
}

// Height of the water surface above its still level (blocks, about -0.1 .. 0.1). p: world x / z.
float waterWaveHeight(vec2 p, float t, float rain, float thunder) {
#ifdef WATER_WAVES
    float ang = 0.55;
#ifdef NATURAL_WATER_MOTION
    ang += 0.35 * sin(t * zSn(0.037)) + 0.20 * sin(t * zSn(0.011) + 1.0);
#endif
    vec2 dir = vec2(cos(ang), sin(ang));
    vec2 dir2 = vec2(-dir.y, dir.x);
    float h = WV_AMP * sin(dot(p, dir) * WV_K + t * zSn(WV_SPEED));
    h += WV_AMP * 0.6 * sin(dot(p, dir * 0.8 + dir2 * 0.6) * WV_K * 1.7 + t * zSn(WV_SPEED * 1.3) + 1.7);
    h += WV_AMP * 0.35 * sin(dot(p, dir2 * 0.5 + dir * 0.9) * WV_K * 2.9 + t * zSn(WV_SPEED * 1.9) + 4.1);
#if WATER_PHYSICS == 2
    // a second, crossing swell
    h += WV_AMP * 0.45 * sin(dot(p, dir2) * WV_K * 0.6 - t * zSn(WV_SPEED * 0.7));
#endif
    return h * WAVE_HEIGHT * waterStir(rain, thunder);
#else
    return 0.0;
#endif
}

// Normal of the water surface: the big waves plus fine ripples that are too small for the geometry.
vec3 waterNormal(vec2 p, float t, float rain, float thunder) {
#ifdef WATER_WAVES
    float e = 0.15;
    float h0 = waterWaveHeight(p, t, rain, thunder);
    float hx = waterWaveHeight(p + vec2(e, 0.0), t, rain, thunder);
    float hz = waterWaveHeight(p + vec2(0.0, e), t, rain, thunder);
    vec2 g = vec2(hx - h0, hz - h0) / e;
    // fine ripples
    float fr = (0.6 + rain * 1.2) * WAVE_HEIGHT;
    vec2 ripple = vec2(cos(dot(p, vec2(2.1, 1.3)) * 2.3 + t * zSn(2.1)) * 0.040 + cos(dot(p, vec2(-1.2, 2.6)) * 3.1 - t * zSn(2.7)) * 0.030,
                       cos(dot(p, vec2(1.7, -2.2)) * 2.7 - t * zSn(1.9)) * 0.035 + cos(dot(p, vec2(2.9, 0.8)) * 3.7 + t * zSn(2.4)) * 0.025);
    g += ripple * fr;
    return normalize(vec3(-g.x, 1.0, -g.y));
#else
    return vec3(0.0, 1.0, 0.0);
#endif
}

// ---------------- biome water ----------------
// The game tints water per biome through the vertex colour: plains blue, swamp grey-green, warm ocean turquoise, cold and frozen
// ocean deep blue ... How bright that colour is depends on the face (top / side), so only its proportions are used here.
// Result: x = dirt 0 .. 1 (swamp-like: a greyish green; white or plain blue is clean), y = warmth 0 .. 1 (0 = frozen, 0.335 = plains, 1 = tropical).
vec2 zBiomeWaterClass(vec3 tint) {
    vec3 bw = tint / max(max(tint.r, max(tint.g, tint.b)), 0.001);
    float sat = 1.0 - min(bw.r, min(bw.g, bw.b));
    float gb = bw.g / max(bw.b, 0.05);
    float dirt = smoothstep(1.04, 1.14, gb) * (1.0 - smoothstep(0.30, 0.70, sat));
    float warm = clamp((gb - 0.30) / 0.65, 0.0, 1.0);
    warm = mix(0.335, warm, smoothstep(0.06, 0.18, sat));              // no real tint (white, grey, a resource pack without biome colours): plains
    return vec2(dirt, warm);
}

// A colour multiplier for the water: 1 for plains, towards "cold" for lower warmth and towards "hot" for higher warmth.
vec3 zBiomeTint(float warm, vec3 cold, vec3 hot) {
    const float W0 = 0.335;
    return (warm < W0) ? mix(cold, vec3(1.0), warm / W0) : mix(vec3(1.0), hot, (warm - W0) / (1.0 - W0));
}

// Mask for the final pass (colortex1.b of a water surface): dirt (3 bits) and warmth (4 bits) in one byte, value 0 .. 127.
// Stays below 0.5 on purpose: the final pass tells the water surface (b < 0.5) from glass and portals (b = 1) by that.
float zBiomeWaterPack(float dirt, float warm) {
    return (floor(clamp(dirt, 0.0, 1.0) * 7.0 + 0.5) * 16.0 + floor(clamp(warm, 0.0, 1.0) * 15.0 + 0.5)) / 255.0;
}

// x = dirt, y = warmth (see zBiomeWaterPack)
vec2 zBiomeWaterUnpack(float b) {
    float v = floor(b * 255.0 + 0.5);
    float d = floor(v / 16.0);
    return vec2(d / 7.0, (v - d * 16.0) / 15.0);
}

#endif
