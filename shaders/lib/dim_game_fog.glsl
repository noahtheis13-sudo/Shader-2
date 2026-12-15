// Zen240 - the game's own fog in the Nether and the End.
// In these two dimensions the shader draws the fog itself (see dim_fog.glsl). The game's fog colour is not trusted
// (it can be bright and wash everything out), and the game's fog distance is pushed back to the far edge of the view.
// ZEN_NETHER / ZEN_END are set by the wrapper files in the folders world-1/ and world1/. Include after settings and common.
#ifndef ZEN_DIM_GAME_FOG_GLSL
#define ZEN_DIM_GAME_FOG_GLSL

// Colour that far things fade into. End: a fixed dark violet. Nether: the game's colour, but never brighter than about 0.3.
vec3 zDimFogColor(vec3 gameFog) {
#ifdef ZEN_END
    return vec3(0.075, 0.040, 0.140);
#elif defined(ZEN_NETHER)
    float l = zLuma(gameFog);
    return gameFog * min(1.0, 0.30 / max(l, 0.001));
#else
    return gameFog;
#endif
}

// The game's fog factor (1 = clear, 0 = fully fogged). Game Fog = 0: none, 1: only near the far edge, 2: like the game.
float zDimFog(float fog) {
#if defined(ZEN_NETHER) || defined(ZEN_END)
#if DIM_VANILLA_FOG == 0
    return 1.0;
#elif DIM_VANILLA_FOG == 1
    float t = 1.0 - fog;
    t *= t;
    t *= t;
    return 1.0 - t;
#else
    return fog;
#endif
#else
    return fog;
#endif
}

#endif
