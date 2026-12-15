#version 120

// The game's own (blocky) clouds. They are only shown with Cloud Style: Vanilla - the other styles are made by the sky.

#include "/lib/settings.glsl"
#include "/lib/common.glsl"
#include "/lib/taa.glsl"

varying vec2 texcoord;
varying vec4 glcolor;

uniform float viewWidth;
uniform float viewHeight;
uniform int frameCounter;

void main() {
    texcoord = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    glcolor = gl_Color;
    vec4 viewPos = gl_ModelViewMatrix * gl_Vertex;
    gl_Position = gl_ProjectionMatrix * viewPos;
#ifdef TAA
    gl_Position.xy += taaJitter(frameCounter, viewWidth, viewHeight) * gl_Position.w;
#endif
    gl_FogFragCoord = length(viewPos.xyz);
}
