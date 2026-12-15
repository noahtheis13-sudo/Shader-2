// Zen240 - reflections (screen space), water depth effects and glass refraction. Included by the final pass.
// Needs settings, common, final_uniforms, fx_common, water.glsl, clouds.glsl and (REALISTIC_SKY) sky.glsl before it.
//
// Masks (colortex1): gbuffers_water marks the top surface of water (a = 1, b = biome of the water: dirt + warmth packed in a byte below 0.5, r = sky light, g = 1 - fog);
// gbuffers_terrain marks shiny blocks (a = 0.5, b = gloss on upward facing surfaces).
// For every marked pixel the view ray is mirrored on the flat surface and followed through the depth buffer (opaque
// things only), so everything on screen shows up in the water or the puddle: terrain, trees, mobs and your own character
// - as long as the game draws it (third person; there is no body in first person).

#if defined(WATER_REFLECTION) || defined(ZEN_BLOCK_REFLECTIONS)
#define ZEN_TRACE
#endif

#ifdef ZEN_TRACE
// Distance (in blocks, along the view direction) of the visible opaque surface at a screen position.
float reflectionSceneDepth(vec2 uv) {
    float raw = texture2D(depthtex1, uv).r;
    if (raw < 0.56) return 1.0e6;                   // held item / arm: drawn with a squashed depth, never mirrored
    float d = raw * 2.0 - 1.0;
    return gbufferProjection[3][2] / (d + gbufferProjection[2][2]);
}

// Follows a ray through the depth buffer. Returns (hit x, hit y, status): 1 = hit something, 2 = left the screen
// (hit = the last point on screen), 0 = nothing. Every step is longer than the one before, so few steps reach far.
vec3 traceReflection(vec3 viewPos, vec3 ray, int maxSteps, float growth, int refine, float reach) {
    vec2 hitPos = vec2(0.0);
    float status = 0.0;
    vec3 pos = viewPos;
    float stepLen = 0.3;
    float prevScene = 1.0e6;                                            // surface that was visible at the previous sample
    for (int i = 0; i < 32; i++) {
        if (i >= maxSteps) break;
        vec3 prev = pos;
        pos += ray * stepLen;
        if (pos.z > -0.1) break;                                        // reached the camera
        if (length(pos - viewPos) > reach) break;                       // too far
        vec2 p = zScreenPos(pos);
        if (p.x < 0.0 || p.x > 1.0 || p.y < 0.0 || p.y > 1.0) {         // left the screen
            hitPos = clamp(p, 0.001, 0.999);
            status = 2.0;
            break;
        }
        float scene = reflectionSceneDepth(p);
        float rayZ = -pos.z;
        float diff = rayZ - scene;                                       // > 0: ray is behind the visible surface
        if (diff > 0.0 && diff < stepLen * 1.5 + 0.1) {
            // Crossed a surface: narrow down where.
            vec3 lo = prev;
            vec3 hi = pos;
            for (int k = 0; k < 8; k++) {
                if (k >= refine) break;
                vec3 mid = (lo + hi) * 0.5;
                if (-mid.z > reflectionSceneDepth(zScreenPos(mid))) hi = mid; else lo = mid;
            }
            hitPos = zScreenPos(hi);
            status = 1.0;
            break;
        }
        // The ray may also have slipped past the edge of the surface it was in front of (silhouettes, thin things):
        // it went behind that surface's depth during this step, but its new pixel shows something else.
        float prevZ = -prev.z;
        if (prevZ < prevScene && rayZ >= prevScene) {
            vec3 q = mix(prev, pos, (prevScene - prevZ) / (rayZ - prevZ));
            vec2 pq = zScreenPos(q);
            if (abs(-q.z - reflectionSceneDepth(pq)) < stepLen * 0.25 + 0.1) {
                hitPos = pq;
                status = 1.0;
                break;
            }
        }
        prevScene = scene;
        stepLen *= growth;
    }
    return vec3(hitPos, status);
}

// What the sky looks like in the direction of a view space ray. worldPos: where the ray starts (for the clouds).
vec3 reflectedSky(vec3 viewRay, vec3 up, vec3 worldPos) {
#ifdef REALISTIC_SKY
    vec3 worldRay = mat3(gbufferModelViewInverse) * viewRay;
    vec3 sunDir = normalize(mat3(gbufferModelViewInverse) * sunPosition);
    float mp = float(moonPhase);
#ifdef MILKY_WAY
    float milky = 1.0;
#else
    float milky = 0.0;
#endif
#if defined(CLOUD_UPSCALING) || defined(TAA)
    float dither = zIGN(gl_FragCoord.xy, float(frameCounter));
#else
    float dither = 0.5;
#endif
    vec3 reflected = skyWithClouds(worldRay, sunDir, skyColor, fogColor, rainStrength, 1.0 - min(mp, 8.0 - mp) / 4.0, sunAngle,
                                   frameTimeCounter, 2.0 / (gbufferProjection[1][1] * viewHeight), STAR_DENSITY, milky, wetness, worldPos, dither, thunderStrength);
    vec4 sunBody = skySun(worldRay, sunDir, 0.045 * SUN_SIZE);
    vec4 moonBody = skyMoon(worldRay, -sunDir, 0.045 * SUN_SIZE * MOON_SIZE, mp);
    float seen = 1.0;
#ifdef ZEN_PROC_CLOUDS
    seen = cloudTransmit(worldRay, worldPos, rainStrength, frameTimeCounter);
#endif
    return min(reflected + (sunBody.rgb * sunBody.a * (1.0 - 0.9 * rainStrength) + moonBody.rgb * moonBody.a) * seen, vec3(1.0));
#else
    return mix(fogColor, skyColor, clamp(dot(viewRay, up) * 2.0, 0.0, 1.0));
#endif
}

// Step growth for a number of steps: fewer steps = longer steps.
float reflectionGrowth(int steps) {
    if (steps <= 8) return 1.55;
    if (steps <= 12) return 1.38;
    if (steps <= 16) return 1.28;
    if (steps <= 24) return 1.19;
    return 1.14;
}

// How the hit is shaded and blended into the reflection.
vec3 reflectionHitColor(vec3 trace, vec3 skyRef, inout float weight) {
    vec2 hitPos = trace.xy;
    if (trace.z > 0.5 && trace.z < 1.5) {
        vec2 edge = min(hitPos, 1.0 - hitPos);
        float fade = smoothstep(0.0, 0.1, min(edge.x, edge.y));          // fade out at the screen border
        vec3 hc = zScene(hitPos);
#if BLOCK_LIGHT_REFLECTIONS == 2
        hc *= 1.0 + LIGHT_REFLECTION_STRENGTH * smoothstep(0.8, 1.0, zLuma(hc)) * 1.2;   // lights shine in the mirror image
#endif
        weight = mix(weight, 1.0, fade);
        return mix(skyRef, hc, fade);
    }
#ifdef OFFSCREEN_REFLECTIONS
    if (trace.z > 1.5) {
        // left the screen: carry on with the colour of the picture's edge
        weight = mix(weight, 1.0, 0.6);
        return mix(skyRef, zScene(hitPos), 0.6);
    }
#endif
    return skyRef;
}
#endif

#ifdef WATER_REFLECTION
// Water surface: mirror image, with the real wave normal.
vec3 applyWaterReflection(vec3 color, vec4 mask, vec3 viewPos, vec3 world) {
    vec3 flatUp = gbufferModelView[1].xyz;              // world "up" as seen from the camera = normal of flat water
    vec3 up = flatUp;
#ifdef WATER_WAVES
    up = normalize(mat3(gbufferModelView) * waterNormal(world.xz, frameTimeCounter, wetness, thunderStrength));
#endif
    vec3 incident = normalize(viewPos);
    vec3 ray = reflect(incident, up);
    if (dot(ray, flatUp) < 0.02) ray = reflect(incident, flatUp);        // a steep wave must not mirror into the water itself
    float facing = clamp(dot(-incident, flatUp), 0.0, 1.0);

    vec3 trace = vec3(0.0);
#if WATER_REFLECTION_MODE >= 1
    int refine = 2 + 2 * REFLECTION_QUALITY + ((WATER_REFLECTION_MODE == 2) ? 2 : 0);
    trace = traceReflection(viewPos, ray, WATER_REFLECTION_STEPS, reflectionGrowth(WATER_REFLECTION_STEPS), refine, LIGHT_REFLECTION_REACH);
#endif

    // Nothing hit: mirror the sky (but not in caves / under roofs).
    vec3 reflected = reflectedSky(ray, flatUp, world);
#ifdef ACCURATE_REFLECTION_BRIGHTNESS
    float weight = smoothstep(0.4, 0.95, mask.r);
#else
    float weight = 1.0;
#endif
    reflected = reflectionHitColor(trace, reflected, weight);

    // Water reflects more at flat viewing angles. Far water in fog stays foggy (mask.g).
    float fresnel = 1.0 - facing;
    float amount = (0.30 + 0.70 * fresnel * fresnel * fresnel) * WATER_REFLECTION_STRENGTH * (0.8 + 0.2 * GLASSY_WATER);
#ifdef BIOME_WATER
    amount *= 1.0 - 0.35 * zBiomeWaterUnpack(mask.b).x;                  // dirty water mirrors a little less
#endif
    return mix(color, reflected, clamp(amount, 0.0, 1.0) * weight * mask.g);
}
#endif

#ifdef ZEN_BLOCK_REFLECTIONS
// Shiny blocks (puddles, wet ground, metal, ice, polished stone): the same mirror trick on flat upward facing surfaces.
vec3 applyBlockReflection(vec3 color, vec4 mask, vec3 viewPos, vec3 world) {
    float gloss = mask.b;
    vec3 up = gbufferModelView[1].xyz;
    vec3 incident = normalize(viewPos);
    vec3 ray = reflect(incident, up);
    float facing = clamp(dot(-incident, up), 0.0, 1.0);
    int steps = 6 + 4 * REFLECTION_QUALITY + ((REFLECTION_QUALITY == 2) ? 2 : 0);
    int refine = 2 + 2 * REFLECTION_QUALITY;
    vec3 trace = traceReflection(viewPos, ray, steps, reflectionGrowth(steps), refine, LIGHT_REFLECTION_REACH);

    vec3 reflected = reflectedSky(ray, up, world);
#ifdef ACCURATE_REFLECTION_BRIGHTNESS
    float weight = smoothstep(0.5, 0.95, mask.r);
#else
    float weight = 1.0;
#endif
    // Rough surfaces: the mirror image is blurred (a few taps around the hit).
#if ROUGH_BLUR > 0
    if (trace.z > 0.5 && trace.z < 1.5) {
        float rad = float(ROUGH_BLUR) * 0.004 * (1.2 - gloss);
        vec3 hs = (zScene(trace.xy + vec2(rad, 0.0)) + zScene(trace.xy - vec2(rad, 0.0)) + zScene(trace.xy + vec2(0.0, rad)) + zScene(trace.xy - vec2(0.0, rad))) * 0.25;
        reflected = reflectionHitColor(vec3(trace.xy, 1.0), reflected, weight);
        reflected = mix(reflected, hs, 0.5);
    } else {
        reflected = reflectionHitColor(trace, reflected, weight);
    }
#else
    reflected = reflectionHitColor(trace, reflected, weight);
#endif
    float fresnel = 1.0 - facing;
    float amount = gloss * (0.25 + 0.75 * fresnel * fresnel * fresnel) * BLOCK_REFLECTION_STRENGTH;
    return mix(color, reflected, clamp(amount * weight * mask.g, 0.0, 0.95));
}
#endif

// ---------------- water depth effects ----------------

// How fast the water swallows the light (per block of water between the surface and what is below).
#if WATER_CLARITY == 0
const float ZEN_WATER_K = 0.035;
#elif WATER_CLARITY == 1
const float ZEN_WATER_K = 0.075;
#elif WATER_CLARITY == 2
const float ZEN_WATER_K = 0.17;
#else
const float ZEN_WATER_K = 0.38;
#endif

vec3 waterDeepColor() {
#if WATER_COLOR == 0
    return vec3(0.025, 0.115, 0.170);
#elif WATER_COLOR == 1
    return vec3(0.050, 0.140, 0.320);
#elif WATER_COLOR == 2
    return vec3(0.020, 0.300, 0.340);
#elif WATER_COLOR == 3
    return vec3(0.100, 0.160, 0.080);
#else
    return vec3(0.010, 0.050, 0.180);
#endif
}

// UV offset for the picture seen through the water surface (refraction by the waves).
vec2 waterRefractionOffset(vec3 world) {
#ifdef WATER_REFRACTION
    vec3 vn = mat3(gbufferModelView) * waterNormal(world.xz, frameTimeCounter, wetness, thunderStrength);
    vec3 vf = gbufferModelView[1].xyz;
    return (vn - vf).xy * 0.045;
#else
    return vec2(0.0);
#endif
}

// Depth tint, caustics on the seabed and foam. c: picture seen through the water, uv: this pixel (not the refracted one).
vec3 waterDepthEffects(vec3 c, vec2 uv, vec4 mask, float depth0, float depth1, vec3 viewPos, vec3 world) {
    float t = frameTimeCounter;
    float dist0 = length(viewPos);
    float dist1 = (depth1 > 0.999999) ? dist0 + 64.0 : length(zViewPos(uv, depth1));
    float wd = clamp(dist1 - dist0, 0.0, 64.0);                         // water between the surface and what is below it
    float dayL = clamp(zLuma(skyColor) * 3.5, 0.06, 1.0);
    float sunUp = smoothstep(0.0, 0.2, zSunElevation()) * (1.0 - rainStrength);

    vec2 bwc = vec2(0.0, 0.335);                                        // biome of this water: x = dirt, y = warmth
#if defined(BIOME_WATER) || defined(CLARITY_BIOME)
    bwc = zBiomeWaterUnpack(mask.b);
#endif
    float dirtLook = 0.0;                                               // dirt that changes the look (Biome Water only)
    float k = ZEN_WATER_K;
#ifdef CLARITY_BIOME
    k *= 1.0 + 2.0 * bwc.x * BIOME_CLARITY_DIFF;
#endif
    vec3 deepBase = waterDeepColor();
#ifdef BIOME_WATER
    dirtLook = bwc.x;
    k *= 1.0 + 1.5 * bwc.x;                                             // dirty water swallows the light faster ...
    deepBase *= pow(zBiomeTint(bwc.y, vec3(0.55, 0.45, 1.20), vec3(0.80, 2.30, 1.90)), vec3(BIOME_WATER_STRENGTH * (1.0 - bwc.x)));
    deepBase = mix(deepBase, vec3(0.040, 0.052, 0.022), bwc.x);         // ... and its depth is a dark olive instead of blue
#endif
    float a = 1.0 - exp(-wd * k);
    vec3 deep = deepBase * dayL * (0.3 + 0.7 * mask.r);

#ifdef WATER_CAUSTICS
    // Light patterns on the seabed.
    if (depth1 < 0.999999) {
        vec3 vb = zViewPos(uv, depth1);
        vec3 wb = cameraPosition + (gbufferModelViewInverse * vec4(vb, 1.0)).xyz;
        c *= 1.0 + zCaustic(wb.xz, t) * 1.4 * exp(-wd * 0.10) * sunUp * mask.r * (1.0 - 0.6 * dirtLook);
    }
#endif
    c = mix(c, deep, a * 0.92);

#ifdef WATER_FOAM
    // Foam in the shallows along the shore and on the crests of the waves.
    float shore = 1.0 - smoothstep(0.05, 0.9, wd);
    float fn = zNoise2(world.xz * 2.2 + vec2(t * 0.3, -t * 0.2));
    float crestH = waterWaveHeight(world.xz, t, wetness, thunderStrength) / (WV_AMP * 2.2 * max(WAVE_HEIGHT, 0.1));
    float crest = smoothstep(0.55, 0.90, crestH) * smoothstep(0.35, 0.65, fn);
    float foam = clamp(shore * smoothstep(0.35, 0.75, fn) * 0.9 + crest * 0.7, 0.0, 1.0);
    c = mix(c, vec3(0.92, 0.96, 1.00) * (0.35 + 0.65 * dayL), foam * 0.75 * (1.0 - 0.5 * dirtLook));
#endif
    return c;
}

// ---------------- being under water ----------------
// The game adds its own underwater fog; this adds caustics, brightness and (UW_FOG_DENSITY above 1) more fog.
vec3 applyUnderwater(vec3 c, vec3 viewPos, vec3 world, bool sky) {
    float dist = length(viewPos);
    float dayL = clamp(zLuma(skyColor) * 3.5, 0.15, 1.0);
#ifdef UW_CAUSTICS
    if (!sky) c *= 1.0 + zCaustic(world.xz, frameTimeCounter) * 0.9 * exp(-dist * 0.04) * clamp(zEyeSky() + 0.2, 0.0, 1.0);
#endif
    float extra = max(UW_FOG_DENSITY - 1.0, 0.0);
    c = mix(c, vec3(0.03, 0.20, 0.28) * dayL, (sky ? 1.0 : 1.0 - exp(-dist * 0.045 * extra)) * step(0.001, extra));
#if defined(BIOME_WATER) && defined(BIOME_SWAMP)
    {
        // In a swamp the water around you is murky as well (the biome you stand in; needs the game to report it).
        bool swampW = (biome == BIOME_SWAMP);
#ifdef BIOME_MANGROVE_SWAMP
        swampW = swampW || (biome == BIOME_MANGROVE_SWAMP);
#endif
        if (swampW) c = mix(c, vec3(0.045, 0.060, 0.025) * dayL, (sky ? 0.6 : 1.0 - exp(-dist * 0.06)) * min(BIOME_WATER_DIRT, 1.0) * 0.8);
    }
#endif
    return c * UW_BRIGHTNESS;
}
