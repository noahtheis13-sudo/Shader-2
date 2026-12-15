// Zen240 - material helpers for the terrain shader: gloss table, emission, pixel relief, resource pack PBR, parallax,
// damp shores, snow and grass shading. Include after settings.glsl and common.glsl. ASCII only.
#ifndef ZEN_MATERIAL_GLSL
#define ZEN_MATERIAL_GLSL

// HD Texture Sharpness: texture lod bias.
#if HD_TEXTURE_SHARPNESS == 0
const float ZEN_TEX_BIAS = 0.5;
#elif HD_TEXTURE_SHARPNESS == 1
const float ZEN_TEX_BIAS = 0.0;
#else
const float ZEN_TEX_BIAS = -0.25;
#endif

// Relief strength: Pixel Relief for 16x textures, HD Texture Relief for bigger ones.
#if RESOURCE_PACK_RES == 16
const float ZEN_RELIEF = PIXEL_RELIEF;
#elif HD_TEXTURE_RELIEF == 0
const float ZEN_RELIEF = 0.0;
#elif HD_TEXTURE_RELIEF == 1
const float ZEN_RELIEF = 0.6 * PIXEL_RELIEF;
#else
const float ZEN_RELIEF = 1.2 * PIXEL_RELIEF;
#endif

// Gloss (0..1) of a dry block from the material table.
float zMaterialGloss(float id) {
    float g = 0.0;
#if defined(SHINY_SURFACES) && defined(VANILLA_MATERIAL_TABLE)
#if MATERIAL_TABLE >= 1
    g = max(g, 0.80 * zIsId(id, 10010.0) * METAL_SHEEN);
#endif
#if MATERIAL_TABLE >= 2
    g = max(g, 0.55 * zIsId(id, 10009.0));
    g = max(g, 0.40 * zIsId(id, 10016.0));
#endif
#if MATERIAL_TABLE >= 3
    g = max(g, 0.90 * zIsId(id, 10017.0));
#endif
    g *= MATERIAL_GLOSS;
#endif
    return clamp(g, 0.0, 1.0);
}

// Emission (0..1): how much of this pixel glows by itself. lum: brightness of the texel.
float zEmission(float id, float lum) {
    float lamp = 0.0;
#ifdef GLOW_LAMPS
    lamp += zIsId(id, 10011.0) + zIsId(id, 10022.0);
#endif
#ifdef GLOW_LAVA
    lamp += zIsId(id, 10012.0) + zIsId(id, 10007.0) * 2.0;
#endif
#ifdef GLOW_REDSTONE
    lamp += zIsId(id, 10013.0);
#endif
#ifdef GLOW_MAGIC
    lamp += zIsId(id, 10014.0);
#endif
    // lava is glowing everywhere, the others only in their bright pixels (the flame, not the stick)
    float lava = clamp(zIsId(id, 10007.0), 0.0, 1.0);
    return min(lamp, 1.0) * mix(smoothstep(0.30, 0.58, lum), 1.0, lava);
}

// Bump mapping from a brightness value (Mikkelsen's method, works with screen derivatives only).
// N and p must be in the same space. h: the brightness whose gradient tilts the normal. Call in uniform control flow.
vec3 zBumpNormal(vec3 N, vec3 p, float h, float strength) {
    vec3 dpx = dFdx(p);
    vec3 dpy = dFdy(p);
    float dhx = dFdx(h);
    float dhy = dFdy(h);
    vec3 r1 = cross(dpy, N);
    vec3 r2 = cross(N, dpx);
    float det = dot(dpx, r1);
    vec3 grad = sign(det) * (dhx * r1 + dhy * r2);
    return normalize(abs(det) * N - grad * strength);
}

// Tangent frame from screen derivatives (no tangent attribute needed).
mat3 zCotangentFrame(vec3 N, vec3 p, vec2 uv) {
    vec3 dp1 = dFdx(p);
    vec3 dp2 = dFdy(p);
    vec2 duv1 = dFdx(uv);
    vec2 duv2 = dFdy(uv);
    vec3 dp2perp = cross(dp2, N);
    vec3 dp1perp = cross(N, dp1);
    vec3 T = dp2perp * duv1.x + dp1perp * duv2.x;
    vec3 B = dp2perp * duv1.y + dp1perp * duv2.y;
    float invmax = inversesqrt(max(max(dot(T, T), dot(B, B)), 1.0e-12));
    return mat3(T * invmax, B * invmax, N);
}

// Wet band around sea level: stone (10006) and sand / gravel (10018) turn dark and a little glossy.
// Returns the wetness 0..1 for this block. y: world height, skyLight: lightmap sky value.
float zDampness(float id, float y, float skyLight) {
    float w = 0.0;
#ifdef DAMP_STONE
    w += zIsId(id, 10006.0);
#endif
#ifdef WET_SHORES
    w += zIsId(id, 10018.0);
#endif
    float reach = DAMP_STONE_REACH;
    float band = (1.0 - smoothstep(63.0, 63.0 + reach, y)) * smoothstep(52.0, 59.0, y);
    return clamp(w, 0.0, 1.0) * band * smoothstep(0.55, 0.85, skyLight);
}

// Grass shading: dark roots, bright tips, a little variation from blade to blade. v: 0 at the root, 1 at the tip.
vec3 zGrassShade(vec3 rgb, float v, float bladeCoord) {
    float root = mix(1.0, 0.45 + 0.55 * smoothstep(0.0, 0.7, v), clamp(GRASS_ROOT_SHADE, 0.0, 1.5) * 0.9);
    float blade = floor(bladeCoord * 8.0 * float(GRASS_DENSITY));
    float var = 0.90 + 0.20 * zHash11(blade * 1.7 + 3.0);
    return rgb * root * var * (0.95 + 0.12 * v);
}

#endif
