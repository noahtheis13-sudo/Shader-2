// Zen240 - light blocks that look alive (LIGHT_BLOCK_LOOK).
//  - zFlameLook: torches, lanterns, campfires and lit candles (block ID 10022). The flame is found by its colour (bright and coloured, so
//    the stick and the frame are left alone; it works for soul fire as well, which is blue). The flame breathes: its rows flicker a
//    little out of step, the hot core turns whiter and the tips a little redder when the flame dips, and now and then a spark flies.
//    The hue of the game's texture is kept.
//  - zLampLook: glowstone, sea lanterns, shroomlights, jack o'lanterns, froglights and lit redstone lamps (block ID 10011). Soft swells of
//    light move slowly through the block, brighter shimmers drift over it and single texels sparkle now and then.
// Include after settings and common. LIGHT_BLOCK_ANIM scales all the movement (0 = the game's texture as it is).
#ifndef ZEN_LIGHT_BLOCKS_GLSL
#define ZEN_LIGHT_BLOCKS_GLSL

#ifdef LIGHT_BLOCK_LOOK

vec3 zFlameLook(vec3 tex, vec3 world, float t) {
    float a = LIGHT_BLOCK_ANIM;
    float lum = dot(tex, vec3(0.299, 0.587, 0.114));
    float sat = max(max(tex.r, tex.g), tex.b) - min(min(tex.r, tex.g), tex.b);
    float flame = smoothstep(0.30, 0.55, lum) * smoothstep(0.05, 0.22, sat);
    if (flame < 0.01 || a < 0.001) return tex;

    vec3 cellp = floor(world + 0.001);
    float ph = zHash21(cellp.xz + cellp.y * 7.3) * 6.2832;               // every light has its own rhythm
    float row = floor(world.y * 16.0);                                   // the pixel row of the texture
    float col = floor(world.x * 16.0) + floor(world.z * 16.0);           // and about its column
    float lick = 0.5 + 0.5 * sin(t * 10.0 + ph + row * 1.4 + col * 0.7); // rows and columns flicker out of step
    float slow = 0.5 + 0.5 * sin(t * 3.1 + ph * 1.7);
    float flick = 0.82 + a * (0.15 * lick + 0.12 * slow);

    vec3 c = tex;
    float core = smoothstep(0.62, 0.95, lum);                            // the hot core turns whiter and breathes
    c = mix(c, mix(tex, vec3(1.0), 0.65), core * clamp(0.30 + 0.45 * a * lick, 0.0, 1.0));
    float tip = 1.0 - smoothstep(0.45, 0.80, lum);                       // the tips turn a little redder when the flame dips
    c *= mix(vec3(1.0), vec3(1.00, 0.82, 0.62), tip * 0.8 * clamp(a, 0.0, 1.5) * (0.3 + 0.7 * (1.0 - lick)));
    c *= flick;
    float spark = step(0.975, zHash21(vec2(row + floor(t * 6.0), col + ph)));
    c += mix(tex, vec3(1.0), 0.5) * spark * 0.40 * a;
    return mix(tex, clamp(c, 0.0, 1.0), flame);
}

vec3 zLampLook(vec3 tex, vec3 world, vec3 wN, float t) {
    float a = LIGHT_BLOCK_ANIM;
    if (a < 0.001) return tex;
    float lum = dot(tex, vec3(0.299, 0.587, 0.114));
    float up = smoothstep(0.55, 0.85, abs(wN.y));
    vec2 p = mix(vec2(world.x * abs(wN.z) + world.z * abs(wN.x), world.y), world.xz, up);
    vec3 cellp = floor(world + 0.001);
    float ph = zHash21(cellp.xz + cellp.y * 5.1) * 6.2832;

    float swell = zFbm2(p * 1.3 + vec2(t * 0.11, -t * 0.08) + ph, 3);        // soft swells of light moving through the block
    float shimmer = smoothstep(0.60, 0.84, zFbm2(p * 3.1 + vec2(-t * 0.20, t * 0.14) + 7.0, 3));
    vec3 c = tex * (1.0 + a * 0.50 * (swell - 0.45));
    c += tex * shimmer * 0.40 * a;
    c = mix(c, vec3(1.0), shimmer * 0.14 * a);
    vec2 px = vec2(floor(p.x * 16.0), floor(p.y * 16.0));
    float spark = step(0.996, zHash21(px + floor(t * 2.5) * 3.7 + ph));       // single texels sparkle now and then
    c += mix(tex, vec3(1.0), 0.55) * spark * 0.30 * a * smoothstep(0.35, 0.65, lum);
    return clamp(c, 0.0, 1.0);
}

#endif
#endif
