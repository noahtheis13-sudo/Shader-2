// Zen240 - small helpers shared by many programs: hashes, noise, luma. ASCII only.
#ifndef ZEN_COMMON_GLSL
#define ZEN_COMMON_GLSL

float zLuma(vec3 c) {
    return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

float zHash11(float p) {
    p = fract(p * 0.1031);
    p *= p + 33.33;
    p *= p + p;
    return fract(p);
}

float zHash21(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

float zHash31(vec3 p3) {
    p3 = fract(p3 * 0.1031);
    p3 += dot(p3, p3.zyx + 31.32);
    return fract((p3.x + p3.y) * p3.z);
}

vec2 zHash22(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.xx + p3.yz) * p3.zy);
}

// smooth value noise, 0..1
float zNoise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    float a = zHash21(i);
    float b = zHash21(i + vec2(1.0, 0.0));
    float c = zHash21(i + vec2(0.0, 1.0));
    float d = zHash21(i + vec2(1.0, 1.0));
    return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float zNoise3(vec3 p) {
    vec3 i = floor(p);
    vec3 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    float a = zHash31(i);
    float b = zHash31(i + vec3(1.0, 0.0, 0.0));
    float c = zHash31(i + vec3(0.0, 1.0, 0.0));
    float d = zHash31(i + vec3(1.0, 1.0, 0.0));
    float e = zHash31(i + vec3(0.0, 0.0, 1.0));
    float g = zHash31(i + vec3(1.0, 0.0, 1.0));
    float h = zHash31(i + vec3(0.0, 1.0, 1.0));
    float k = zHash31(i + vec3(1.0, 1.0, 1.0));
    return mix(mix(mix(a, b, f.x), mix(c, d, f.x), f.y), mix(mix(e, g, f.x), mix(h, k, f.x), f.y), f.z);
}

// fractal noise with 1..5 octaves, roughly 0 .. 0.97
float zFbm2(vec2 p, int oct) {
    float amp = 0.5;
    float sum = 0.0;
    for (int i = 0; i < 5; i++) {
        if (i >= oct) break;
        sum += amp * zNoise2(p);
        p = p * 2.03 + vec2(17.1, 9.3);
        amp *= 0.5;
    }
    return sum;
}

// interleaved gradient noise: cheap per-pixel dither that changes every frame
float zIGN(vec2 fragCoord, float frame) {
    return fract(52.9829189 * fract(dot(fragCoord + frame * 5.588238, vec2(0.06711056, 0.00583715))));
}

// Seamless animation speed. The game's time counter (frameTimeCounter) starts again at 0 every hour (3600 s): anything that
// is moved with it jumps back at that moment (long sessions on servers). A sine that turns a whole number of times per hour
// continues without a jump, so a speed (radians per second) is rounded to such a value. The change is far below 1 %.
float zSn(float w) {
    return sign(w) * floor(abs(w) * 572.9578 + 0.5) / 572.9578;
}

// 1.0 where the block id matches
float zIsId(float id, float want) {
    return 1.0 - step(0.5, abs(id - want));
}

// Breaks in the Rain: 1 = full rain, lower = the rain eases off for a while (slow noise over time).
float zRainBreaks(float t) {
#if RAIN_BREAKS == 0
    return 1.0;
#else
    float amt = (RAIN_BREAKS == 1) ? 0.45 : 0.80;
    return 1.0 - amt * smoothstep(0.55, 0.80, zNoise2(vec2(t * 0.015, 3.0)));
#endif
}

#endif
