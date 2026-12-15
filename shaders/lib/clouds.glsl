// Zen240 - procedural clouds. Pure functions (no uniforms): the callers pass everything in.
// Include after lib/settings.glsl and lib/common.glsl. Everything here only exists while ZEN_PROC_CLOUDS is set.
#ifndef ZEN_CLOUDS_GLSL
#define ZEN_CLOUDS_GLSL
#ifdef ZEN_PROC_CLOUDS

// Cloud Resolution = how many noise layers shape the clouds; Cloud Quality = steps through the cloud layer.
#if CLOUD_RESOLUTION == 25
#define CLD_OCT 2
#elif CLOUD_RESOLUTION == 50
#define CLD_OCT 3
#elif CLOUD_RESOLUTION == 75
#define CLD_OCT 4
#else
#define CLD_OCT 5
#endif

#if CLOUD_QUALITY == 0
#define CLD_STEPS 2
#elif CLOUD_QUALITY == 1
#define CLD_STEPS 3
#else
#define CLD_STEPS 5
#endif

#if defined(CLOUDS_3D) && CLOUD_STYLE == 2
#define CLD_VOLUME
#endif

// Effective coverage now: the slider, plus (Dynamic Weather) overcast skies in rain and a slow drift.
float cloudCoverNow(float t, float rain) {
    float c = CLOUD_COVERAGE;
#ifdef DYNAMIC_WEATHER
    c += 1.25 * rain + 0.22 * sin(t * 0.021 + 1.3) + 0.12 * sin(t * 0.0113 + 4.0);
#endif
    return c;
}

#ifdef CLOUD_LIGHTNING
// Small flashes inside the clouds while it thunders. p: world x / z over the cloud layer, thunder: 0 .. 1.
// x = a soft glow that lights the cloud from the inside, y = a thin jagged bolt with one branch. The sky is split into cells; every cell gets
// a chance now and then (more often the stronger the storm) to flash for a moment at a spot of its own: a quick pulse and a weaker one after it.
vec2 cloudLightning(vec2 p, float t, float thunder) {
    const float CELL = 240.0;
    vec2 cell = floor(p / CELL);
    float h0 = zHash21(cell + 0.5);
    float period = 7.0 + 6.0 * h0;                                      // seconds between two chances
    float ph = t / period + h0 * 17.0;
    float epoch = floor(ph);
    float local = (ph - epoch) * period;                                // seconds into this chance
    vec2 seed = cell + vec2(epoch * 1.37, epoch * 2.11);
    if (zHash21(seed + 3.7) > thunder * 0.55) return vec2(0.0);         // most chances stay dark
    float u = local - zHash21(seed + 9.1) * (period - 1.0);             // seconds since the flash began
    if (u < 0.0 || u > 0.7) return vec2(0.0);
    float pulse = smoothstep(0.0, 0.015, u) * exp(-u * 9.0) + 0.7 * exp(-pow((u - 0.24) * 16.0, 2.0));
    vec2 centre = (cell + 0.5 + (zHash22(seed + 5.3) - 0.5) * 0.35) * CELL;
    vec2 dp = p - centre;
    float glow = exp(-dot(dp, dp) / 1600.0);
    float a = zHash21(seed + 7.9) * 6.2832;
    vec2 dir = vec2(cos(a), sin(a));
    float along = dot(dp, dir);
    float perp = dot(dp, vec2(-dir.y, dir.x));
    float jag = (zNoise2(vec2(along * 0.20, seed.x * 0.37 + seed.y)) - 0.5) * 16.0;
    float bolt = (1.0 - smoothstep(0.6, 1.8, abs(perp - jag))) * (1.0 - smoothstep(20.0, 26.0, abs(along)));
    float a2 = a + 0.9 + zHash21(seed + 1.3) * 0.5;                     // one branch, from the middle
    vec2 dir2 = vec2(cos(a2), sin(a2));
    float along2 = dot(dp, dir2);
    float perp2 = dot(dp, vec2(-dir2.y, dir2.x));
    float jag2 = (zNoise2(vec2(along2 * 0.25 + 31.0, seed.y * 0.53)) - 0.5) * 10.0;
    float bolt2 = (1.0 - smoothstep(0.5, 1.5, abs(perp2 - jag2))) * smoothstep(0.0, 3.0, along2) * (1.0 - smoothstep(10.0, 14.0, along2));
    return vec2(glow, max(bolt, 0.8 * bolt2)) * pulse;
}
#endif

// How tall the cloud is above this spot of the ground plane (0 = no cloud, 1 = full height). p: world x / z in blocks.
float cloudShape(vec2 p, float t, float cov) {
    vec2 q = p * 0.0075 + vec2(t * 0.030, t * 0.0125) * CLOUD_SPEED;
    // normalise the fractal noise (mean 0.5 whatever the number of layers) and give it more contrast
    float n = zFbm2(q, CLD_OCT) / (1.0 - exp2(-float(CLD_OCT)));
    n = 0.5 + (n - 0.5) * 1.7;
    float thr = 0.80 - 0.22 * cov;
    return smoothstep(thr, thr + 0.22, n);
}

// The main cloud layer seen along the world space direction d from the world space position cam.
// Returns premultiplied colour + alpha. lightDir / lightCol: the sun (or moon), amb: sky light that fills the clouds.
vec4 cloudMain(vec3 d, vec3 cam, vec3 lightDir, vec3 lightCol, vec3 amb, float t, float cov, float dither, float thunder) {
    if (d.y < 0.012) return vec4(0.0);
    float y0 = CLOUD_HEIGHT;
    float thick = CLOUD_THICKNESS;
    float y1 = y0 + thick;
    if (cam.y > y1) return vec4(0.0);
    float tA = max((y0 - cam.y) / d.y, 0.0);
    float tB = (y1 - cam.y) / d.y;
    float horizonFade = smoothstep(0.04, 0.26, d.y);
    float cosS = max(dot(d, lightDir), 0.0);
#ifdef CLD_VOLUME
    float phase = 1.0 + CLOUD_SILVER_LINING * (pow(cosS, 6.0) * 0.9 + pow(cosS, 40.0) * 2.0);
    vec3 acc = vec3(0.0);
    float T = 1.0;
    float dt = (tB - tA) / float(CLD_STEPS);
    for (int i = 0; i < CLD_STEPS; i++) {
        float tt = tA + (float(i) + dither) * dt;
        vec3 p = cam + d * tt;
        float h = clamp((p.y - y0) / thick, 0.0, 1.0);
        float s = cloudShape(p.xz, t, cov);
#ifdef CLOUD_BILLOWS
        s *= 0.65 + 0.7 * zNoise2(p.xz * 0.038 + vec2(t * 0.045, -t * 0.03));
#endif
        float inside = (1.0 - smoothstep(s * 0.8, s, h)) * smoothstep(0.0, 0.1, h) * step(0.03, s);
        if (inside > 0.001) {
            // how much cloud stands between this point and the light
            float sunS = cloudShape(p.xz + lightDir.xz * (thick * 0.55 / max(lightDir.y, 0.25)), t, cov);
            float lightT = 1.0 - clamp(sunS - h * 0.55, 0.0, 1.0) * 0.8;
            vec3 col = amb * (0.50 + 0.40 * h) + lightCol * lightT * (0.25 + 0.75 * h) * phase;
#ifdef CLOUD_LIGHTNING
            if (thunder > 0.01) {
                vec2 lg = cloudLightning(p.xz, t, thunder);
                col += (vec3(0.55, 0.65, 1.00) * lg.x * 1.6 + vec3(0.85, 0.90, 1.00) * lg.y * 3.5 * (0.5 + 0.5 * h)) * CLOUD_LIGHTNING_STRENGTH;
            }
#endif
            float a = 1.0 - exp(-inside * CLOUD_DENSITY * dt * 0.034);
            acc += T * a * col;
            T *= 1.0 - a;
            if (T < 0.02) break;
        }
    }
    return vec4(acc, 1.0 - T) * horizonFade;
#else
    // flat layer: one sample in the middle of the slab
    vec3 p = cam + d * ((tA + tB) * 0.5);
    float s = cloudShape(p.xz, t, cov);
    float phase = 1.0 + CLOUD_SILVER_LINING * (pow(cosS, 6.0) * 0.6 + pow(cosS, 40.0) * 1.2);
    vec3 col = amb * 0.85 + lightCol * (0.45 + 0.35 * (1.0 - s)) * phase * (1.0 - 0.35 * s);
#ifdef CLOUD_LIGHTNING
    if (thunder > 0.01) {
        vec2 lg = cloudLightning(p.xz, t, thunder);
        col += (vec3(0.55, 0.65, 1.00) * lg.x * 1.2 + vec3(0.85, 0.90, 1.00) * lg.y * 2.6) * CLOUD_LIGHTNING_STRENGTH;
    }
#endif
    float a = s * min(CLOUD_DENSITY, 1.0) * 0.92;
    return vec4(col * a, a) * horizonFade;
#endif
}

// A thin, streaky second layer far above the main one.
vec4 cloudHigh(vec3 d, vec3 cam, vec3 lightDir, vec3 lightCol, vec3 amb, float t) {
    if (d.y < 0.02) return vec4(0.0);
    float hy = 700.0;
    if (cam.y > hy) return vec4(0.0);
    vec2 p = cam.xz + d.xz * ((hy - cam.y) / d.y);
    vec2 q = p * vec2(0.0007, 0.0030) + vec2(t * 0.0045, t * 0.0008) * CLOUD_SPEED;
    float c = smoothstep(0.50, 0.82, zFbm2(q, 3)) * 0.55;
    float cosS = max(dot(d, lightDir), 0.0);
    vec3 col = amb * 0.9 + lightCol * (0.35 + 0.5 * pow(cosS, 8.0));
    c *= smoothstep(0.02, 0.22, d.y);
    return vec4(col * c, c);
}

// Light colours for the clouds from the sun position and the sky colours.
void cloudLights(vec3 sunDir, vec3 zenith, vec3 horizon, float rain, float thunder, float moonLight, out vec3 lightDir, out vec3 lightCol, out vec3 amb) {
    float sunE = sunDir.y;
    float dayF = smoothstep(-0.10, 0.10, sunE);
    lightDir = (sunE > -0.04) ? sunDir : -sunDir;
    float lowSun = 1.0 - smoothstep(0.0, 0.45, abs(sunE));
    vec3 sunCol = mix(vec3(1.0, 0.95, 0.82), vec3(1.0, 0.52, 0.24), lowSun) * 1.15;
    vec3 moonCol = vec3(0.45, 0.58, 0.90) * (0.10 + 0.25 * moonLight);
    float dk = clamp((rain + 0.25 * thunder) * RAIN_CLOUD_DARKEN, 0.0, 1.6);       // extra darkening of rain clouds (0 = none)
    lightCol = mix(moonCol, sunCol, dayF) * (1.0 - 0.55 * rain) * (1.0 - 0.40 * dk);
    amb = mix(horizon, zenith, 0.35) * (0.65 + 0.35 * dayF) * (1.0 - 0.30 * rain) * (1.0 - 0.40 * dk);
    amb = mix(amb, vec3(zLuma(amb)) * vec3(0.82, 0.88, 1.00), 0.5 * min(dk, 1.0));    // and a slate grey
}

// Puts the clouds over a finished sky colour.
vec3 cloudsOverSky(vec3 sky, vec3 d, vec3 cam, vec3 sunDir, vec3 zenith, vec3 horizon, float rain, float t, float moonLight, float dither, float thunder) {
    if (d.y < 0.012) return sky;
    vec3 lightDir;
    vec3 lightCol;
    vec3 amb;
    cloudLights(sunDir, zenith, horizon, rain, thunder, moonLight, lightDir, lightCol, amb);
    vec3 col = sky;
#ifdef HIGH_CLOUDS
    vec4 hc = cloudHigh(d, cam, lightDir, lightCol, amb, t);
    col = col * (1.0 - hc.a) + hc.rgb;
#endif
    vec4 mc = cloudMain(d, cam, lightDir, lightCol, amb, t, cloudCoverNow(t, rain), dither, thunder);
    col = col * (1.0 - mc.a) + mc.rgb;
    return col;
}

// How much of the light from direction d gets through the clouds (used to hide the sun and the moon behind clouds).
float cloudTransmit(vec3 d, vec3 cam, float rain, float t) {
    if (d.y < 0.012) return 1.0;
    float a = cloudMain(d, cam, d, vec3(0.0), vec3(0.0), t, cloudCoverNow(t, rain), 0.5, 0.0).a;
#ifdef HIGH_CLOUDS
    a = 1.0 - (1.0 - a) * (1.0 - cloudHigh(d, cam, d, vec3(0.0), vec3(0.0), t).a);
#endif
    return 1.0 - a;
}

#ifdef ZEN_CLOUD_SHADOWS
// Sun light that reaches a world position through the clouds (1 = full sun). dist: distance from the player in blocks.
float cloudSunVisAt(vec3 worldPos, vec3 sunDirW, float t, float rain, float dist) {
    if (sunDirW.y < 0.08) return 1.0;
    float tt = (CLOUD_HEIGHT + CLOUD_THICKNESS * 0.4 - worldPos.y) / sunDirW.y;
    if (tt < 0.0) return 1.0;
    vec2 q = worldPos.xz + sunDirW.xz * tt;
    float cov = cloudCoverNow(t, rain);
    float s = cloudShape(q, t, cov);
#if CLOUD_SHADOW_SOFTNESS == 0
    s = smoothstep(0.40, 0.50, s);
#elif CLOUD_SHADOW_SOFTNESS == 2
    s = 0.5 * (s + cloudShape(q + vec2(70.0, 45.0), t, cov));
#endif
    float range = float(DISTANT_CLOUD_SHADOWS) * 1000.0;
    float fade = 1.0 - smoothstep(0.7 * range, range, dist);
    return 1.0 - CLOUD_SHADOW_STRENGTH * min(s * CLOUD_DENSITY, 1.0) * 0.85 * fade;
}
#endif

#endif
#endif
