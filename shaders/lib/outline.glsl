// Zen240 - Block Outlines: colours shared by the selection frame (gbuffers_line) and the edge lines (final pass).
// Include after settings.
#ifndef ZEN_OUTLINE_GLSL
#define ZEN_OUTLINE_GLSL

// The colour picked in the menu.
vec3 zOutlinePalette() {
#if OUTLINE_COLOR == 0
    return vec3(1.00, 1.00, 1.00);
#elif OUTLINE_COLOR == 1
    return vec3(1.00, 0.18, 0.18);
#elif OUTLINE_COLOR == 2
    return vec3(1.00, 0.52, 0.10);
#elif OUTLINE_COLOR == 3
    return vec3(1.00, 0.90, 0.20);
#elif OUTLINE_COLOR == 4
    return vec3(0.25, 1.00, 0.35);
#elif OUTLINE_COLOR == 5
    return vec3(0.20, 0.95, 1.00);
#elif OUTLINE_COLOR == 6
    return vec3(0.25, 0.40, 1.00);
#elif OUTLINE_COLOR == 7
    return vec3(0.70, 0.30, 1.00);
#elif OUTLINE_COLOR == 8
    return vec3(1.00, 0.45, 0.80);
#else
    return vec3(0.02, 0.02, 0.02);
#endif
}

// Colour of the selection frame at time t (seconds). The pulse and the rainbow both repeat a whole number of times per
// hour, so they do not jump when the game's time counter starts again.
vec3 zSelectionColor(float t) {
    vec3 col = zOutlinePalette();
#if SELECTION_STYLE == 2
    col = mix(col * 0.55, col, 0.5 + 0.5 * sin(6.2831853 * t * 0.5));
#elif SELECTION_STYLE == 3
    col = 0.55 + 0.45 * cos(6.2831853 * (t * 0.125 + vec3(0.0, 0.3333, 0.6667)));
#endif
    return col;
}

#endif
