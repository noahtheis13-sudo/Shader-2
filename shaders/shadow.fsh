#version 120

#include "/lib/settings.glsl"

uniform sampler2D texture;

varying vec2 texcoord;
varying vec4 glcolor;
varying float casterKind;

void main() {
    vec4 tex = texture2D(texture, texcoord);
    // The alpha cut-out is what matters for the depth.
    if (tex.a < 0.1) discard;
#ifdef ZEN_SHADOW_COLOR
    // Colour map for coloured shadows and light through leaves: rgb = colour of the caster,
    // alpha = 1 opaque, 0.5 leaves, 0 .. 0.45 water / glass / ice (0.45 = fully opaque tint).
    float a = 1.0;
    if (casterKind > 1.5) a = min(tex.a, 0.95) * 0.45;
    else if (casterKind > 0.5) a = 0.5;
    gl_FragData[0] = vec4(tex.rgb * glcolor.rgb, a);
#else
    gl_FragData[0] = vec4(1.0);
#endif
}
