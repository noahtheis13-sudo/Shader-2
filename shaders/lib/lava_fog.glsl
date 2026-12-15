// Zen240 - No Lava Fog. Inside lava the game's fog hides everything beyond about one block. With the option on, the
// game's fog is switched off while the camera is in lava (isEyeInWater: 0 = air, 1 = water, 2 = lava).
// Call with the fog factor (1 = clear, 0 = fully fogged) and isEyeInWater.
#ifndef ZEN_LAVA_FOG_GLSL
#define ZEN_LAVA_FOG_GLSL

float zNoLavaFog(float fog, int eye) {
#ifdef NO_LAVA_FOG
    return (eye == 2) ? 1.0 : fog;
#else
    return fog;
#endif
}

#endif
