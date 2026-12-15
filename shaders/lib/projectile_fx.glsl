// Zen240 - animated projectiles: the thrown ender pearl (entity ID 10004) and the wind charge (entity ID 10005). Include after settings.glsl and common.glsl (zLuma, zHash21).
// The motion (pulsing in size, turning) is done by the vertex shader (gbuffers_entities.vsh); the colours here. Both functions get the colour after the lighting and
// return the colour that is drawn (brighter than 1 where it glows, so that bloom picks it up).
#ifndef ZEN_PROJECTILE_FX_GLSL
#define ZEN_PROJECTILE_FX_GLSL

#ifdef PEARL_FX
// lit: the colour of the pearl, uv: its texture coordinate (the picture of the item in the atlas), t: time in seconds.
vec3 zPearlLook(vec3 lit, vec2 uv, float t) {
    float pulse = 0.5 + 0.5 * sin(t * 7.0);
    // bands of colour move over the picture of the pearl (the atlas coordinate of a 16 pixel picture changes by a hundredth, so it is scaled up)
    float band = 0.5 + 0.5 * sin(t * 2.2 + uv.x * 420.0 + uv.y * 330.0);
    vec3 tint = mix(vec3(0.15, 1.00, 0.80), vec3(0.75, 0.30, 1.00), band);
    float lum = clamp(zLuma(lit) * 1.8, 0.0, 1.0);
    vec3 c = mix(lit, tint * (0.45 + 0.9 * lum), 0.55);
    c *= 1.0 + 0.9 * PEARL_GLOW * pulse;
#ifdef PEARL_SPARKLE
    float g = zHash21(floor(uv * 2048.0) + floor(t * 10.0) * 13.0);
    c += vec3(0.8, 1.0, 1.0) * (step(0.985, g) * 1.5 * PEARL_GLOW);
#endif
    return c;
}
#endif

#ifdef WIND_FX
// lit: the colour of the wind charge, local: the position of the pixel relative to the middle of the entity (view space), t: time in seconds.
vec3 zWindChargeLook(vec3 lit, vec3 local, float t) {
    float ang = atan(local.x, local.z + 0.00001);
    float band = 0.5 + 0.5 * sin(ang * 4.0 + local.y * 40.0 - t * 10.0);
    band = pow(band, 3.0) * WIND_SWIRL;                                              // thin bright bands of wind
    vec3 wind = vec3(0.80, 0.97, 1.00);
    vec3 c = mix(lit, wind, clamp(0.25 + 0.55 * band, 0.0, 1.0));
    c *= 1.0 + 1.1 * WIND_GLOW * (0.4 + 0.6 * band);
    return c;
}
#endif

#endif
