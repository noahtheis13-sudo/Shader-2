#version 120

#include "/lib/settings.glsl"

uniform sampler2D texture;
uniform sampler2D lightmap;

varying vec2 texcoord;
varying vec2 lmcoord;
varying vec4 glcolor;

void main() {
    vec4 color = texture2D(texture, texcoord) * glcolor;
    if (color.a < 0.02) discard;
    color.rgb *= texture2D(lightmap, lmcoord).rgb;
#if RAIN_STREAKS == 1 && !defined(AMBIENT_ENV_COMPAT)
    // Zen240 streaks: thinner and brighter, with a cool tint.
    color.rgb = mix(color.rgb, vec3(0.78, 0.86, 1.0) * (0.35 + 0.65 * lmcoord.y), 0.45);
    color.a *= 0.8;
#endif
    gl_FragData[0] = color;
}
