// Zen240 - Item Outlines: a soft, slightly glowing outline around items that lie on the ground.
// The entities program writes an item mask into colortex3 (dropped items: their colour at full brightness; every other
// entity: black). The mip maps of that mask are blurred copies of it, so a few reads at different mip levels give the
// glow around the items. Include after final_uniforms.
#ifdef ITEM_OUTLINE

float zItemness(vec3 m) {
    return max(m.r, max(m.g, m.b));
}

vec3 zItemGlowColor(vec3 itemHue) {
#if ITEM_OUTLINE_COLOR == 1
    return vec3(1.00, 1.00, 1.00);
#elif ITEM_OUTLINE_COLOR == 2
    return vec3(1.00, 0.78, 0.25);
#elif ITEM_OUTLINE_COLOR == 3
    return vec3(0.30, 0.95, 1.00);
#elif ITEM_OUTLINE_COLOR == 4
    return vec3(0.35, 1.00, 0.45);
#elif ITEM_OUTLINE_COLOR == 5
    return vec3(0.75, 0.40, 1.00);
#elif ITEM_OUTLINE_COLOR == 6
    return vec3(1.00, 0.50, 0.85);
#else
    // the item's own colour at full brightness, a little towards white
    return mix(itemHue / max(zItemness(itemHue), 0.01), vec3(1.0), 0.25);
#endif
}

vec3 applyItemOutline(vec3 c, vec2 uv, float t) {
    if (zItemness(texture2D(colortex3, uv).rgb) > 0.5) return c;          // on the item itself: nothing
    float w = float(ITEM_OUTLINE_WIDTH) * max(viewHeight / 1080.0, 1.0);
    vec3 m1 = texture2D(colortex3, uv, log2(0.5 * w + 1.0)).rgb;
    vec3 m2 = texture2D(colortex3, uv, log2(w + 1.0)).rgb;
    vec3 m3 = texture2D(colortex3, uv, log2(2.0 * w + 1.0)).rgb;
    float h = 0.45 * zItemness(m1) + 0.35 * zItemness(m2) + 0.20 * zItemness(m3);
    if (h < 0.004) return c;
    float glow = smoothstep(0.0, 0.34, h);                                // 0 far from the item, 1 right at its edge
    vec3 gc = zItemGlowColor(m1 * 0.45 + m2 * 0.35 + m3 * 0.20);
    float pulse = 1.0;
#ifdef ITEM_OUTLINE_PULSE
    pulse = 1.0 + 0.2 * sin(6.2831853 * t / 3.0);                         // 3 s period: repeats a whole number of times per hour
#endif
    vec3 g = clamp(gc * glow * 0.85 * ITEM_OUTLINE_STRENGTH * pulse, 0.0, 1.0);
    return c + g - c * g;                                                 // screen blend: never brighter than white
}

#endif
