// Zen240 - End Crystal look. The glass and the core of the crystal (and the beam it sends to the Ender Dragon) glow by themselves:
// a slow shimmer between magenta and cyan that drifts with time, height and viewing angle, a brighter rim, a gentle pulse and a few
// tiny glints. With End Crystal Depth it also gets volume: the faces are shaded by a light from above, the pattern of the glass bends
// the light like facets (relief) and gives sharp highlights, and two deeper layers of the glass show through with a parallax shift,
// like a gem with a core inside. The bedrock base is not touched (it is grey; the glowing parts are the saturated or bright texels of the texture).
// Include after settings and common.
#ifndef ZEN_END_CRYSTAL_GLSL
#define ZEN_END_CRYSTAL_GLSL

#if END_CRYSTAL_LOOK > 0

// The two deeper layers of the glass: t1 and t2 are the game's texture looked up a little further in (shifted along the view
// direction, see entities_frag.glsl). Only their glowing (coloured or bright) texels count, and they get cooler and fainter.
vec3 zEndCrystalDeep(vec3 t1, vec3 t2) {
    float s1 = max(max(t1.r, t1.g), t1.b) - min(min(t1.r, t1.g), t1.b);
    float s2 = max(max(t2.r, t2.g), t2.b) - min(min(t2.r, t2.g), t2.b);
    float m1 = smoothstep(0.05, 0.15, s1);
    float m2 = smoothstep(0.05, 0.15, s2);
    return t1 * m1 * vec3(0.95, 0.80, 1.00) * 0.30 + t2 * m2 * vec3(0.70, 0.85, 1.00) * 0.20;
}

// tex: the game's texel, lit: the colour after the normal lighting, wN: world space normal, Nb: the normal tilted by the pattern of the
// glass, V: world space direction from the eye to the pixel, world: the pixel in world coordinates, uv: the texture coordinate,
// t: time (s), deep: the two deeper layers (zEndCrystalDeep).
vec3 zEndCrystalLook(vec3 tex, vec3 lit, vec3 wN, vec3 Nb, vec3 V, vec3 world, vec2 uv, float t, vec3 deep) {
    float lum = dot(tex, vec3(0.299, 0.587, 0.114));
    float sat = max(max(tex.r, tex.g), tex.b) - min(min(tex.r, tex.g), tex.b);
    float glassMask = max(smoothstep(0.05, 0.15, sat), smoothstep(0.50, 0.80, lum));

    float ndv = clamp(dot(-V, wN), 0.0, 1.0);
    float rim = pow(1.0 - ndv, 2.5);
    float core = pow(ndv, 3.0);                                        // the middle of the crystal glows from within
    float k = 0.5 + 0.5 * sin(t * 0.7 + world.y * 1.3 + world.x * 0.4 + rim * 3.5);
    vec3 irid = mix(vec3(1.00, 0.30, 0.95), vec3(0.35, 0.85, 1.00), k);
    float pulse = 0.88 + 0.12 * sin(t * 2.2 + world.x * 0.5 + world.z * 0.5);

    vec3 glow = tex * 1.22 + irid * (0.20 + 0.60 * rim) * (0.4 + lum) + vec3(1.00, 0.72, 0.95) * core * 0.16;

    // tiny glints, one texel big, that come and go
    vec2 cell = floor(uv * 64.0);
    float step_ = floor(t * 5.0 + zHash21(cell) * 9.0);
    float glint = step(0.985, zHash21(cell + step_));
    glow += vec3(1.00, 0.90, 1.00) * glint * 0.8 * smoothstep(0.35, 0.70, lum);

    if (END_CRYSTAL_DEPTH > 0.001) {
    // volume: light from above and the left shades the faces, so the cube reads as a cube; the facets of the glass catch it
    vec3 Lk = normalize(vec3(-0.45, 0.75, 0.50));
    float diff = 0.5 + 0.5 * dot(Nb, Lk);
    glow *= mix(1.0, 0.58 + 0.66 * diff, min(END_CRYSTAL_DEPTH, 1.0));
    vec3 R = reflect(V, Nb);
    float spec = pow(max(dot(R, Lk), 0.0), 36.0);
    float spec2 = pow(max(dot(R, normalize(vec3(0.50, -0.30, -0.60))), 0.0), 24.0);    // a second, cooler reflection from the other side
    glow += deep * END_CRYSTAL_DEPTH;
    glow += (vec3(1.00, 0.92, 1.00) * spec * 0.85 + vec3(0.50, 0.85, 1.00) * spec2 * 0.45) * END_CRYSTAL_DEPTH;
    }

    glow *= pulse * END_CRYSTAL_GLOW;
    return mix(lit, clamp(glow, 0.0, 1.0), glassMask * 0.9);
}

#endif
#endif
