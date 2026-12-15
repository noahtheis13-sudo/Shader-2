// Zen240 - Potion Effect Particles: the swirls around a player or mob with a potion effect glow by themselves, are more colourful and twinkle.
// Include after settings.glsl and common.glsl (zLuma, zHash21).
//
// The game does not tell a shader which effects an entity has. But every swirl is tinted with the colour of its effect (a little darker or brighter from
// particle to particle), so the effect can be told from that colour. Brightness changes neither hue nor saturation: the colour is divided by its brightest
// channel before it is compared with the colours of the effects (also divided by their brightest channel). Effects that are mixed (two effects at once) have
// a mixed colour that matches none of them: those swirls stay as the game draws them.
#ifndef ZEN_POTION_FX_GLSL
#define ZEN_POTION_FX_GLSL
#ifdef POTION_FX

bool zPotionIs(vec3 c, vec3 ref) {
    return length(c - ref) < 0.04;
}

// 0 = not one of the known effects, else: 1 Strength, 2 Speed, 3 Regeneration, 4 Poison, 5 Fire Resistance, 6 Night Vision, 7 Invisibility, 8 Jump Boost,
// 9 Resistance, 10 Haste, 11 Water Breathing, 12 Absorption.
int zPotionEffect(vec3 tint) {
    float m = max(tint.r, max(tint.g, tint.b));
    if (m < 0.08) return 0;
    vec3 c = tint / m;
    if (zPotionIs(c, vec3(1.000, 0.245, 0.238))) return 1;     // #932423
    if (zPotionIs(c, vec3(0.200, 0.922, 1.000))) return 2;     // #33EBFF
    if (zPotionIs(c, vec3(1.000, 0.449, 0.834))) return 3;     // #CD5CAB
    if (zPotionIs(c, vec3(0.531, 1.000, 0.333))) return 4;     // #4E9331
    if (zPotionIs(c, vec3(1.000, 0.675, 0.254))) return 5;     // #E49A3A
    if (zPotionIs(c, vec3(0.193, 0.193, 1.000))) return 6;     // #1F1FA1
    if (zPotionIs(c, vec3(0.870, 0.897, 1.000))) return 7;     // #7F8392
    if (zPotionIs(c, vec3(0.992, 1.000, 0.518))) return 8;     // #FDFF84
    if (zPotionIs(c, vec3(1.000, 0.451, 0.379))) return 9;     // #99453A
    if (zPotionIs(c, vec3(1.000, 0.885, 0.309))) return 10;    // #D9C043
    if (zPotionIs(c, vec3(0.301, 0.536, 1.000))) return 11;    // #2E5299
    if (zPotionIs(c, vec3(0.224, 0.497, 1.000))) return 12;    // #2552A5
    return 0;
}

// The brightness chosen for the effect in the menu (0 = hide its particles).
float zPotionAmount(int e) {
    if (e == 1) return POTION_STRENGTH;
    if (e == 2) return POTION_SPEED;
    if (e == 3) return POTION_REGEN;
    if (e == 4) return POTION_POISON;
    if (e == 5) return POTION_FIRE_RES;
    if (e == 6) return POTION_NIGHT_VISION;
    if (e == 7) return POTION_INVISIBILITY;
    if (e == 8) return POTION_JUMP;
    if (e == 9) return POTION_RESISTANCE;
    if (e == 10) return POTION_HASTE;
    if (e == 11) return POTION_WATER_BREATHING;
    return POTION_ABSORPTION;
}

// tex: the sprite of the particle on its own (grey swirl), glc: the vertex colour (the tint and the alpha), amount: from zPotionAmount, pix: gl_FragCoord.xy,
// t: time in seconds, e: the effect. Returns colour (brighter than 1 where it glows, so that bloom picks it up) and alpha.
vec4 zPotionLook(vec4 tex, vec4 glc, float amount, vec2 pix, float t, int e) {
    float lum = clamp(zLuma(tex.rgb), 0.0, 1.0);                                   // how bright the sprite is here
    float m = max(glc.r, max(glc.g, glc.b));
    vec3 chroma = glc.rgb / max(m, 0.001);                                         // the colour of the effect at full brightness
    chroma = max(mix(vec3(zLuma(chroma)), chroma, POTION_RICH), 0.0);
    vec3 col = chroma * (0.40 + 1.20 * lum);                                       // coloured everywhere, brighter where the swirl is thick
    col = mix(col, vec3(1.0), pow(lum, 3.0) * 0.35);                               // a white-hot heart
    float glow = POTION_GLOW * amount * 1.3;
    if (e == 7) glow *= 1.5;                                                       // invisibility: strong, so that the invisible one can be seen
    col *= glow;
#ifdef POTION_SPARKLE
    float g = zHash21(floor(pix * 0.5) + floor(t * 9.0) * 17.0);
    col += step(0.992, g) * 1.5 * amount * lum;                                    // glints
#endif
    return vec4(col, clamp(tex.a * glc.a * 1.15, 0.0, 1.0));
}

#endif
#endif
