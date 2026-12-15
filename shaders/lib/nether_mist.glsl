// Zen240 - Nether mist (NETHER_MIST). Thick banks of fog that drift through the air of the Nether, followed along the view ray in a
// few steps: dense and glowing near the lava sea, thinning out upwards, with clear gaps between the banks. It comes on top of the
// distance fog and the ground fog of dim_fog.glsl, so the Nether feels thick and heavy and you see the banks roll past lava and ruins.
// Needs only zNoise3 (common.glsl).
//
// zNetherMist(c, camPos, dirW, sceneDist, t, baseCol, jit): c = the colour so far, camPos = the camera in the world, dirW = view
// direction, sceneDist = distance of what is visible, t = time (s), baseCol = the fog colour of the Nether, jit = 0..1 offset of the
// first step (a different value for every pixel hides the steps).
#ifndef ZEN_NETHER_MIST_GLSL
#define ZEN_NETHER_MIST_GLSL

#ifdef NETHER_MIST

vec3 zNetherMist(vec3 c, vec3 camPos, vec3 dirW, float sceneDist, float t, vec3 baseCol, float jit) {
    const int STEPS = 14;
    float maxD = min(sceneDist, 100.0);
    float dt = maxD / float(STEPS);
    float T = 1.0;
    vec3 L = vec3(0.0);
    for (int i = 0; i < STEPS; i++) {
        float s = (float(i) + jit) * dt;
        vec3 p = camPos + dirW * s;
        float n1 = zNoise3(p * vec3(0.040, 0.060, 0.040) + vec3(t * 0.05, 0.0, -t * 0.035));          // big drifting banks
        float n2 = zNoise3(p * 0.110 + vec3(-t * 0.07, t * 0.02, 0.0) + 17.0);                        // finer swirls inside them
        float bank = smoothstep(0.48, 0.70, n1) * (0.55 + 0.90 * n2);
        float h = p.y;
        float prof = smoothstep(24.0, 34.0, h) * exp(-max(h - 36.0, 0.0) * 0.032) + 0.22 * smoothstep(90.0, 118.0, h);   // thick over the lava, thin higher up, a little under the ceiling
        float sigma = bank * prof * 0.060 * NETHER_MIST_STRENGTH;
        float a = 1.0 - exp(-sigma * dt);
        float glow = exp(-abs(h - 31.0) * 0.05);
        vec3 col = baseCol * 1.10 + vec3(1.00, 0.34, 0.07) * glow * 0.28;                              // lit from below by the lava
        L += T * a * col;
        T *= 1.0 - a;
    }
    return c * T + L;
}

#endif
#endif
