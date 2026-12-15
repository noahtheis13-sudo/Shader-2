// Zen240 - hand / held item fragment shader body. Shared by the Overworld (gbuffers_hand.fsh), the Nether (world-1/) and the End (world1/).

#include "/lib/settings.glsl"
#include "/lib/common.glsl"
#include "/lib/lava_fog.glsl"
#include "/lib/material.glsl"

uniform sampler2D texture;
uniform int isEyeInWater;
uniform sampler2D lightmap;
uniform vec4 entityColor;
uniform vec3 shadowLightPosition;

varying vec2 texcoord;
varying vec2 lmcoord;
varying vec4 glcolor;
varying vec3 viewPosV;
varying vec3 normalV;

void main() {
    vec4 tex = texture2D(texture, texcoord, ZEN_TEX_BIAS);
    vec4 color = tex * glcolor;

    // Pixel relief on the held item (view space). Derivatives: before the discard.
    float bump = 0.0;
#if defined(ITEM_MATERIALS) && defined(ITEM_RELIEF)
    if (ZEN_RELIEF > 0.001) {
        vec3 N = normalize(normalV);
        vec3 Nb = zBumpNormal(N, viewPosV, zLuma(tex.rgb), 0.12 * ZEN_RELIEF);
        vec3 Lv = normalize(shadowLightPosition);
        bump = clamp(dot(Nb, Lv) - dot(N, Lv), -0.4, 0.4);
    }
#endif
    if (color.a < 0.1) discard;

    color.rgb = mix(color.rgb, entityColor.rgb, entityColor.a);
#ifndef FULLBRIGHT
    color.rgb *= texture2D(lightmap, lmcoord).rgb;
#endif
    color.rgb *= 1.0 + bump * 0.45;

#if defined(SOLID_HAND) && (defined(ZEN_NETHER) || defined(ZEN_END))
    // Nether and End: the game's fog (colour and distance) can wash the held item into the fog colour, so it looks
    // see-through. The hand is always within a block of the camera, so it is simply not fogged here.
#else
    float fog = zNoLavaFog(clamp((gl_Fog.end - gl_FogFragCoord) / max(gl_Fog.end - gl_Fog.start, 0.001), 0.0, 1.0), isEyeInWater);
    color.rgb = mix(gl_Fog.color.rgb, color.rgb, fog);
#endif

    gl_FragData[0] = color;
}
