#version 120

// Rain and snow. Rain Angle: wind-blown rain is slanted (every vertex is moved sideways in proportion to its height).

#include "/lib/settings.glsl"

varying vec2 texcoord;
varying vec2 lmcoord;
varying vec4 glcolor;

uniform mat4 gbufferModelView;
uniform mat4 gbufferModelViewInverse;
uniform float rainStrength;
uniform float thunderStrength;

void main() {
    texcoord = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    lmcoord  = (gl_TextureMatrix[1] * gl_MultiTexCoord1).xy;
    glcolor  = gl_Color;

    vec4 viewPos = gl_ModelViewMatrix * gl_Vertex;
#if RAIN_ANGLE == 1 && !defined(AMBIENT_ENV_COMPAT)
    vec3 feet = (gbufferModelViewInverse * viewPos).xyz;
    feet.xz += vec2(0.82, 0.57) * feet.y * 0.25 * (0.6 + 0.6 * rainStrength + thunderStrength);
    viewPos = gbufferModelView * vec4(feet, 1.0);
#endif
    gl_Position = gl_ProjectionMatrix * viewPos;
    gl_FogFragCoord = length(viewPos.xyz);
}
