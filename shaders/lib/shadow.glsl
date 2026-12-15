// Shadow map distortion: more resolution near the player, less far away.
#ifndef ZEN_SHADOW_GLSL
#define ZEN_SHADOW_GLSL

// Near/Far Shadows and Cascaded Shadows choose how strongly the map is squeezed towards the player.
#ifdef CASCADED_SHADOWS
const float SHADOW_DISTORT = 0.92;
#elif SHADOW_NEARFAR == 0
const float SHADOW_DISTORT = 0.88;
#elif SHADOW_NEARFAR == 2
const float SHADOW_DISTORT = 0.60;
#else
const float SHADOW_DISTORT = 0.80;
#endif

// Shadows From Beyond: the depth range of the shadow map is stretched by this factor, so tall or far casters
// along the sun direction are not clipped. The shadow pass and every lookup use the same factor.
const float SHADOW_DEPTH_SCALE = 1.0 / float(SHADOW_BEYOND);

float shadowDistortFactor(vec2 xy) {
    return length(xy) * SHADOW_DISTORT + (1.0 - SHADOW_DISTORT);
}

// How strongly sun shadows are used right now: 0 at night, at low sun and in rain.
// Used by the shadow pass (to skip all work) and by the terrain shader - one function, so they always agree.
// sin(sunAngle * 2 pi) * cos(tilt) is the height of the sun above the horizon.
float sunShadowStrength(float sunAngleIn, float rain) {
    float elev = sin(6.2831853 * sunAngleIn) * cos(radians(sunPathRotation));
    return smoothstep(0.08, 0.30, elev) * (1.0 - rain);
}

#endif
