// Zen240 - the Nether and the End: fog, heat shimmer, embers, steam over the lava, dust in the void, brightness lift.
// The fog colours do not come from the game (they can be bright and hide everything): see dim_game_fog.glsl.
// A post process in the final pass, so it covers terrain, mobs, particles ...
// Only active in the dimension folders world-1/ (ZEN_NETHER) and world1/ (ZEN_END). Include after final_uniforms, common, fx_common.

#if defined(ZEN_NETHER) || defined(ZEN_END)

#include "/lib/nether_mist.glsl"

// Specks of dust or embers floating in the air: a few slices through the air in front of the camera, one speck per cell.
vec3 zFloatingSpecks(vec3 camPos, vec3 dirW, float sceneDist, float t, vec3 colA, vec3 colB, float rise, float strength) {
    vec3 sum = vec3(0.0);
    for (int s = 0; s < 3; s++) {
        float dsl = 5.0 + 9.0 * float(s);
        if (sceneDist < dsl) break;
        vec3 pos = camPos + dirW * dsl;
        pos += vec3(t * 0.15 * (1.0 + float(s)), -t * rise, t * 0.10);       // drifting
        vec3 cell = floor(pos / 1.6);
        float h = zHash31(cell);
        if (h < 0.78) continue;                                              // only some cells hold a speck
        vec3 centre = (cell + vec3(zHash31(cell + 3.1), zHash31(cell + 7.7), zHash31(cell + 5.3))) * 1.6;
        float radius = 0.05 + 0.07 * zHash31(cell + 1.7);
        float d = length(pos - centre);
        float tw = 0.6 + 0.4 * sin(t * 3.0 + h * 40.0);
        sum += mix(colA, colB, zHash31(cell + 9.9)) * exp(-d * d / (radius * radius)) * tw * strength;
    }
    return sum;
}

#ifdef ZEN_NETHER
// Hot air over the lava sea: the picture wobbles, more with distance.
vec2 netherShimmerOffset(vec2 uv, vec3 world, float dist) {
#ifdef HEAT_SHIMMER
    float t = frameTimeCounter;
    float heat = exp(-abs(world.y - 31.0) * 0.10) * smoothstep(6.0, 40.0, dist);
    vec2 n = vec2(zNoise2(world.xz * 0.7 + vec2(t * 1.2, 0.0)), zNoise2(world.xz * 0.7 + vec2(0.0, t * 1.1) + 9.0)) - 0.5;
    return n * 0.006 * heat;
#else
    return vec2(0.0);
#endif
}

// Steam rising from the lava sea: a layer above it, followed with a few steps.
vec3 applySteam(vec3 c, vec3 camPos, vec3 dirW, float sceneDist) {
#ifdef LAVA_STEAM
    float t = frameTimeCounter;
    const float y0 = 30.0;
    const float y1 = 52.0;
    float ta = 0.0;
    float tb = sceneDist;
    if (abs(dirW.y) < 1.0e-4) {
        if (camPos.y < y0 || camPos.y > y1) return c;
    } else {
        float t0 = (y0 - camPos.y) / dirW.y;
        float t1 = (y1 - camPos.y) / dirW.y;
        ta = max(min(t0, t1), 0.0);
        tb = min(max(t0, t1), sceneDist);
    }
    if (tb <= ta) return c;
    tb = min(tb, ta + 70.0);
    float n = float(STEAM_QUALITY / 8);
    float dens = 0.0;
    for (int i = 0; i < 8; i++) {
        if (float(i) >= n) break;
        vec3 pos = camPos + dirW * (ta + (tb - ta) * ((float(i) + 0.5) / n));
        float h = (pos.y - y0) / (y1 - y0);
        float band = (1.0 - smoothstep(0.0, 1.0, h)) * smoothstep(-0.05, 0.10, h);
        float nz = zNoise3(pos * vec3(0.07, 0.12, 0.07) + vec3(t * 0.03, -t * 0.06, t * 0.02));
        dens += band * smoothstep(0.35, 0.80, nz) * (tb - ta) / n;
    }
#if STEAM_LOOK == 0
    float look = 0.5;
#elif STEAM_LOOK == 2
    float look = 2.0;
#else
    float look = 1.0;
#endif
    float amt = 1.0 - exp(-dens * 0.035 * STEAM_DENSITY * look);
    vec3 steam = zDimFogColor(fogColor) * 1.2 + vec3(0.50, 0.28, 0.15) * STEAM_GLOW * exp(-abs(camPos.y + dirW.y * (ta + tb) * 0.5 - 31.0) * 0.05);
    return mix(c, clamp(steam, 0.0, 1.0), clamp(amt, 0.0, 0.55));
#else
    return c;
#endif
}
#endif

vec3 applyDimensionFog(vec3 color, vec2 uv) {
#ifdef ZEN_FOG_ACTIVE
    if (isEyeInWater != 0) return color;                       // the game handles fog in liquids
    float depth = texture2D(depthtex0, uv).r;
    if (depth < 0.56) return color;                            // held item
    bool sky = depth > 0.999999;                               // nothing there: the far end of the view (everything drawn is closer)
    vec4 h = gbufferProjectionInverse * vec4(uv * 2.0 - 1.0, depth * 2.0 - 1.0, 1.0);
    vec3 viewPos = h.xyz / h.w;
    float dist = length(viewPos);
    vec3 world = cameraPosition + (gbufferModelViewInverse * vec4(viewPos, 1.0)).xyz;

#ifdef ZEN_NETHER
    // Warm haze that is a little denser down by the lava sea and glows from below. It hides at most NETHER_FOG_MAX of
    // what is behind it, so far lava, ruins and fortresses stay readable. NETHER_FOG_DENSITY makes it thicker.
    float y = sky ? cameraPosition.y : world.y;
    float low = exp(-max(y - 30.0, 0.0) * 0.02);
    float n = zNoise3(world * 0.04 + vec3(frameTimeCounter * 0.04, 0.0, frameTimeCounter * 0.025));
    float k = 0.0030 * FOG_DENSITY * NETHER_FOG_DENSITY * (1.0 + 0.6 * low) * (0.70 + 0.60 * n);
    float amount = sky ? 1.0 : (1.0 - exp(-dist * k));
#ifdef NETHER_GROUND_FOG
    if (!sky) {
        // Banks of fog low over the lava sea: the air is thick near the lava level and thins out upwards. The average
        // density along the ray comes from the exact integral of exp(-b * height), so it needs no steps.
        const float gb = 0.055;
        float hc = max(cameraPosition.y - 32.0, 0.0);
        float he = max(world.y - 32.0, 0.0);
        float dh = he - hc;
        float avg = (abs(dh) > 0.5) ? (exp(-gb * hc) - exp(-gb * he)) / (gb * dh) : exp(-gb * hc);
        float bank = zNoise3(world * vec3(0.05, 0.09, 0.05) + vec3(frameTimeCounter * 0.05, 0.0, -frameTimeCounter * 0.03));
        float od = dist * 0.0040 * NETHER_GROUND_FOG_STRENGTH * avg * (0.45 + 1.10 * bank);
        amount = 1.0 - (1.0 - amount) * exp(-od);
    }
#endif
    amount = sky ? 1.0 : min(amount, NETHER_FOG_MAX);
    vec3 base = zDimFogColor(fogColor);
    vec3 col = base * 1.15 + vec3(0.02, 0.006, 0.0);
    float glow = exp(-abs(y - 31.0) * 0.05);
    vec3 hot = mix(vec3(1.0, 0.32, 0.06), base / max(max(base.r, base.g), max(base.b, 0.01)), 0.4);
    col += hot * glow * 0.20;
#else
    // The End: a faint violet haze that thickens with distance (never more than half of the picture; Distance Fog: up to
    // 85 %). The sky itself stays clear. The colour is fixed - the game's fog colour is not used.
    float n = zNoise3(world * 0.02 + vec3(frameTimeCounter * 0.01, 0.0, 0.0));
#ifdef END_DISTANCE_FOG
    float k = 0.0045 * FOG_DENSITY * (0.7 + 0.6 * n);
    float amount = sky ? 0.0 : min(1.0 - exp(-dist * k), 0.85);
#else
    float k = 0.0016 * FOG_DENSITY * (0.7 + 0.6 * n);
    float amount = sky ? 0.0 : min(1.0 - exp(-dist * k), 0.50);
#endif
    vec3 col = zDimFogColor(fogColor) * (0.80 + 0.40 * n);
#endif
    return mix(color, clamp(col, 0.0, 1.0), amount);
#else
    return color;
#endif
}

// Embers (Nether), steam (Nether), dust (End). dirW: view direction in the world, sceneDist: distance of what is visible.
vec3 applyDimensionExtras(vec3 c, vec3 dirW, float sceneDist) {
    if (isEyeInWater != 0) return c;
    vec3 camPos = cameraPosition;
#ifdef ZEN_NETHER
#ifdef NETHER_MIST
    c = zNetherMist(c, camPos, dirW, sceneDist, frameTimeCounter, zDimFogColor(fogColor), zHash21(gl_FragCoord.xy + mod(float(frameCounter), 64.0) * 1.618));
#endif
    c = applySteam(c, camPos, dirW, sceneDist);
#ifdef NETHER_EMBERS
    c += zFloatingSpecks(camPos, dirW, sceneDist, frameTimeCounter, vec3(1.0, 0.45, 0.10), vec3(1.0, 0.75, 0.30), -0.9, 1.6);
#endif
#endif
#ifdef ZEN_END
#ifdef VOID_DUST
    c += zFloatingSpecks(camPos, dirW, sceneDist, frameTimeCounter, vec3(0.55, 0.30, 0.85), vec3(0.45, 0.75, 0.90), 0.15, 1.1 * VOID_DUST_STRENGTH);
#endif
#endif
    return c;
}

// Lifts the dark and middle tones (the brightest parts - lava, stars, lamps - stay as they are).
vec3 applyDimensionLift(vec3 c) {
#ifdef ZEN_NETHER
    float lift = 0.45 * NETHER_BRIGHTNESS;
#else
    float lift = 0.45 * END_BRIGHTNESS;
#endif
    if (lift < 0.001) return c;
    return pow(max(c, vec3(0.0)), vec3(1.0 / (1.0 + lift)));
}

#endif
