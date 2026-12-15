// Wind animation. Block IDs come from block.properties:
//   10001 = leaves (the whole block sways a little)
//   10002 = small plants and crops (the top sways, the root stays put)
//   10004 / 10005 = lower / upper half of two-block-tall plants (tall grass, large fern, sunflower ...):
//                   the sway grows from the root to the tip across both halves, so the two halves stay joined.
// windAmplitude() is 0 for every other block, so callers can skip the rest of the work.

// Foliage Motion: how big and how quick the sway is.
#if FOLIAGE_MOTION == 0
const float WIND_STYLE_AMP = 0.6;
const float WIND_STYLE_SPEED = 0.7;
#elif FOLIAGE_MOTION == 2
const float WIND_STYLE_AMP = 1.7;
const float WIND_STYLE_SPEED = 1.5;
#elif FOLIAGE_MOTION == 3
const float WIND_STYLE_AMP = 1.25;
const float WIND_STYLE_SPEED = 1.9;
#else
const float WIND_STYLE_AMP = 1.0;
const float WIND_STYLE_SPEED = 1.0;
#endif

// id: block id. top: 1.0 for the upper vertices of a plant sprite, 0.0 for the lower ones.
// Returns how far (in blocks) this vertex may sway at most. thunder: 0..1 (storms blow harder).
float windAmplitude(float id, float top, float rain, float thunder) {
    float isLeaf  = step(10000.5, id) * (1.0 - step(10001.5, id));
    float isPlant = step(10001.5, id) * (1.0 - step(10002.5, id));
    float isLower = step(10003.5, id) * (1.0 - step(10004.5, id));
    float isUpper = step(10004.5, id) * (1.0 - step(10005.5, id));
    // how far up the plant this vertex sits: 0 at the root, 1 at the tip (a tall plant spans both halves)
    float h = isPlant * top + isLower * 0.5 * top + isUpper * (0.5 + 0.5 * top);
    float bend = h * h;                                           // plants bend more towards the tip
    float size = isPlant * 0.13 + (isLower + isUpper) * 0.22;     // sway of the tip in blocks
    return (isLeaf * 0.05 + (isPlant + isLower + isUpper) * bend * size) * WIND_STRENGTH * (1.0 + rain)
         * WIND_STYLE_AMP * mix(1.0, STORM_WIND, thunder);
}

// Gusts roll over the land in the wind direction, with a quicker flutter on top.
// p: world position of the vertex (so the halves of a tall plant get the same push where they meet).
vec3 windOffset(vec3 p, float amp, float time) {
    time *= WIND_STYLE_SPEED;
    float along  = dot(p.xz, vec2(0.82, 0.57));
    float across = dot(p.xz, vec2(-0.57, 0.82));
#ifdef WIND_GUSTS
    float gust = 0.6 + 0.4 * sin(along * 0.12 - time * 0.85 + 1.6 * sin(across * 0.06 + time * 0.17));
#else
    float gust = 0.8;
#endif
    float fl1 = sin(time * 2.9 + p.x * 1.1 + p.z * 0.8 + p.y * 0.6);
    float fl2 = sin(time * 4.3 + p.z * 1.7 - p.x * 0.5 + p.y * 0.9);
    vec2 sway = vec2(0.82, 0.57) * (gust + 0.25 * fl1) + vec2(-0.57, 0.82) * (0.35 * fl2 * gust);
    return vec3(sway.x, 0.0, sway.y) * amp;
}

// Plants lean away from you; leaves near you shiver while you move. Only used for the picture, not for the shadow map.
// feet: vertex position relative to the camera, speed: how fast the camera moves (blocks per second).
vec3 playerPush(vec3 feet, float id, float top, float speed, float time) {
    vec3 rel = feet + vec3(0.0, 1.62, 0.0);                       // relative to the player's feet
    float isLeaf  = zIsId(id, 10001.0);
    float isPlant = zIsId(id, 10002.0) + zIsId(id, 10004.0) + zIsId(id, 10005.0);
    vec3 off = vec3(0.0);
#ifdef PLANTS_BEND
    float near = (1.0 - smoothstep(0.35, 1.7, length(rel.xz))) * (1.0 - smoothstep(0.6, 2.4, abs(rel.y - 0.5)));
    vec2 away = rel.xz / max(length(rel.xz), 0.05);
    off.xz += away * near * isPlant * top * 0.45;
#endif
#ifdef INTERACTIVE_LEAVES
    float shake = smoothstep(0.5, 5.0, speed) * (1.0 - smoothstep(1.5, 5.0, length(rel)));
    off += isLeaf * shake * 0.045 * vec3(sin(time * 15.0 + feet.x * 3.1 + feet.y * 2.3), 0.4 * sin(time * 19.0 + feet.z * 2.7), sin(time * 13.0 + feet.z * 3.7 + feet.y * 1.9));
#endif
    return off;
}
