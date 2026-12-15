// Zen240 - the look of explosion puffs (EXPLOSION_LOOK). Include after settings.glsl and common.glsl (zLuma).
// The game's explosion is a grey, animated puff: early pictures are bright, later ones darker and smokier. That brightness is used as a "heat" and turned
// into colours: bright = hot core, medium = flame, dark = smoke. The colours are brighter than 1 where it glows, so that bloom picks them up.
#ifndef ZEN_EXPLOSION_FX_GLSL
#define ZEN_EXPLOSION_FX_GLSL
#ifdef EXPLOSION_FX

// L: heat 0 .. 1
vec3 zExplosionColor(float L) {
#if EXPLOSION_LOOK == 2
    vec3 smoke = vec3(0.04, 0.05, 0.11);      // plasma: white-blue core, cyan, violet, dark blue smoke
    vec3 c1 = vec3(0.22, 0.12, 0.70);
    vec3 c2 = vec3(0.15, 0.70, 1.00);
    vec3 c3 = vec3(0.85, 0.97, 1.00);
#elif EXPLOSION_LOOK == 3
    vec3 smoke = vec3(0.04, 0.02, 0.06);      // void: white-violet core, magenta, purple, black smoke
    vec3 c1 = vec3(0.35, 0.05, 0.55);
    vec3 c2 = vec3(0.85, 0.20, 0.95);
    vec3 c3 = vec3(0.97, 0.88, 1.00);
#else
    vec3 smoke = vec3(0.10, 0.085, 0.075);    // fireball: white-yellow core, orange, dark red, black smoke
    vec3 c1 = vec3(0.45, 0.07, 0.02);
    vec3 c2 = vec3(1.00, 0.42, 0.08);
    vec3 c3 = vec3(1.00, 0.92, 0.62);
#endif
    vec3 c = mix(smoke, c1, smoothstep(0.12, 0.32, L));
    c = mix(c, c2, smoothstep(0.32, 0.58, L));
    c = mix(c, c3, smoothstep(0.58, 0.90, L));
    return c;
}

// tex: the sprite of the puff, glc: the vertex colour (a random grey and the alpha). Returns colour and alpha.
vec4 zExplosionLook(vec4 tex, vec4 glc) {
    float L = clamp(zLuma(tex.rgb) * (0.6 + 0.8 * glc.r), 0.0, 1.0);
    vec3 c = zExplosionColor(L);
    float hdr = 0.35 + 2.6 * smoothstep(0.25, 1.0, L);                               // the hot parts glow, the smoke does not
    return vec4(c * hdr * EXPLOSION_GLOW, tex.a * glc.a);
}

#endif
#endif
