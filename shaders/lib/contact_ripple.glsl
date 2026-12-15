// Zen240 - rings that spread from where something touches the water (WATER_CONTACT). composite2.fsh keeps the contact in colortex5
// (red channel, with mip maps). Here that picture, blurred by a mip level, is turned into a distance: the blurred contact is bright
// next to the contact and fades with the distance like a bell curve, so -log(blur) grows with the distance squared. Rings are put on
// that distance, in blocks (not pixels), and they run outward with time. The slope of the rings bends the picture seen through the
// water and the crests catch the light.
//
// zContactRipple(uv, dist, t): uv = this pixel, dist = distance to the water here (blocks), t = time (s).
// Returns xy = how far to look up the picture from (uv units), z = light (+ at a crest, - in a trough).
#ifndef ZEN_CONTACT_RIPPLE_GLSL
#define ZEN_CONTACT_RIPPLE_GLSL

#ifdef WATER_CONTACT

// A smooth (cubic B-spline) look-up in one mip level of the contact picture. A plain bilinear look-up in a coarse mip level has
// square-ish contour lines, which would make square rings; this one is smooth. Four bilinear fetches do the work of sixteen.
float zContactMip(vec2 uv, float lod) {
    vec2 size = max(floor(vec2(viewWidth, viewHeight) / exp2(lod)), vec2(1.0));
    vec2 coord = uv * size - 0.5;
    vec2 i = floor(coord);
    vec2 f = coord - i;
    vec2 f2 = f * f;
    vec2 f3 = f2 * f;
    vec2 w0 = (1.0 - 3.0 * f + 3.0 * f2 - f3) / 6.0;
    vec2 w1 = (4.0 - 6.0 * f2 + 3.0 * f3) / 6.0;
    vec2 w2 = (1.0 + 3.0 * f + 3.0 * f2 - 3.0 * f3) / 6.0;
    vec2 w3 = f3 / 6.0;
    vec2 g0 = w0 + w1;
    vec2 g1 = w2 + w3;
    vec2 h0 = (i - 0.5 + w1 / g0) / size;                // the two bilinear fetches per axis sit between the texels so that their
    vec2 h1 = (i + 1.5 + w3 / g1) / size;                // weights add up to the cubic weights
    float a = texture2DLod(colortex5, vec2(h0.x, h0.y), lod).r;
    float b = texture2DLod(colortex5, vec2(h1.x, h0.y), lod).r;
    float c = texture2DLod(colortex5, vec2(h0.x, h1.y), lod).r;
    float d = texture2DLod(colortex5, vec2(h1.x, h1.y), lod).r;
    return mix(mix(a, b, g1.x), mix(c, d, g1.x), g1.y);
}

// The height of the rings at uv (-1..1), and the distance to the contact in blocks.
// Two mip levels of the contact picture, L and L+1 (the second twice as wide), give the distance without knowing how big the
// contact is: for a small contact both are bell curves around it, m = A exp(-d^2 / 2 s^2), the second one with twice the s and a
// quarter of the height, so ln(4 m2 / m1) = (3/8) d^2 / s^2 and A drops out. A block of the mip level is B = 2^L pixels wide and
// the cubic look-up makes the effective s about 0.65 B, so d = 1.05 B sqrt(ln(4 m2 / m1)).
float zContactHeight(vec2 uv, float pxPerBlock, float t) {
    float lod = floor(clamp(log2(pxPerBlock * 2.0), 3.0, 7.0) + 0.5);       // whole mip levels only (the cubic look-up needs the exact size of the level)
    float m1 = zContactMip(uv, lod);
    float m2 = zContactMip(uv, lod + 1.0);
    float l = log(max(4.0 * m2, 1.0e-6) / max(m1, 1.0e-6));
    float dBlocks = 1.05 * exp2(lod) * sqrt(max(l, 0.0)) / pxPerBlock;
    float env = smoothstep(0.0002, 0.0012, m2) * (1.0 - smoothstep(0.7, 3.2, dBlocks)) * exp(-dBlocks * 0.25);   // the rings die out after about three blocks
    return sin(6.2832 * (dBlocks / 0.60 - t * 1.25)) * env;
}

vec3 zContactRipple(vec2 uv, float dist, float t) {
    float pxPerBlock = viewHeight * 0.5 * gbufferProjection[1][1] / max(dist, 0.5);
    float mFar = texture2DLod(colortex5, uv, clamp(log2(pxPerBlock * 4.0), 4.0, 8.0)).r;
    if (!(mFar >= 0.0002)) return vec3(0.0);                           // nothing touches the water anywhere near this pixel (also catches NaN)
    vec2 px = 1.0 / vec2(viewWidth, viewHeight);
    float e = 2.0;
    float h0 = zContactHeight(uv, pxPerBlock, t);
    float hx = zContactHeight(uv + vec2(e * px.x, 0.0), pxPerBlock, t);
    float hy = zContactHeight(uv + vec2(0.0, e * px.y), pxPerBlock, t);
    vec2 g = vec2(hx - h0, hy - h0) / e;                                // slope per pixel
    float k = WATER_CONTACT_STRENGTH;
    // slope per block (not per pixel), so the bend of the picture looks the same near and far
    vec3 res = vec3(-g * pxPerBlock * 0.00200 * k, h0 * k);
    if (!(abs(res.x) < 1.0 && abs(res.y) < 1.0 && abs(res.z) < 4.0)) return vec3(0.0);   // never let a bad value reach the picture
    return res;
}

#endif
#endif
