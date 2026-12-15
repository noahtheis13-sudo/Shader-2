#version 120

#include "/lib/settings.glsl"
#include "/lib/lava_fog.glsl"

uniform sampler2D texture;
uniform int isEyeInWater;

varying vec2 texcoord;
varying vec4 glcolor;

void main() {
#if !defined(CLOUDS) || defined(ZEN_PROC_CLOUDS)
    // Clouds off, or the sky draws better ones: no vanilla clouds.
    discard;
#else
    vec4 color = texture2D(texture, texcoord) * glcolor;
    if (color.a < 0.05) discard;
    float fog = zNoLavaFog(clamp((gl_Fog.end - gl_FogFragCoord) / max(gl_Fog.end - gl_Fog.start, 0.001), 0.0, 1.0), isEyeInWater);
    color.rgb = mix(gl_Fog.color.rgb, color.rgb, fog);
    gl_FragData[0] = color;
#endif
}
