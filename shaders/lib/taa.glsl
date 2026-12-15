// Zen240 - sub-pixel jitter for the temporal anti-aliasing (Halton 2,3 over 8 frames).
#ifndef ZEN_TAA_GLSL
#define ZEN_TAA_GLSL

float zHalton(int index, int base) {
    float f = 1.0;
    float r = 0.0;
    int i = index;
    for (int k = 0; k < 4; k++) {
        if (i <= 0) break;
        f /= float(base);
        int q = i / base;
        r += f * float(i - q * base);
        i = q;
    }
    return r;
}

// Offset in clip space (add it times w to gl_Position.xy). At most half a pixel in each direction.
vec2 taaJitter(int frame, float w, float h) {
    int idx = frame - (frame / 8) * 8 + 1;
    return (vec2(zHalton(idx, 2), zHalton(idx, 3)) - 0.5) * 2.0 / vec2(w, h);
}

#endif
