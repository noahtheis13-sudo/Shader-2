#version 120

// Your own first-person arm and held item. Always screen-locked, so (unlike gbuffers_entities) it does not
// get our sun shadows - there is no sensible world position to look up in the shadow map for it.

varying vec2 texcoord;
varying vec2 lmcoord;
varying vec4 glcolor;
varying vec3 viewPosV;
varying vec3 normalV;

void main() {
    texcoord = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    lmcoord  = (gl_TextureMatrix[1] * gl_MultiTexCoord1).xy;
    glcolor  = gl_Color;

    vec3 n = gl_NormalMatrix * gl_Normal;
    normalV = n / max(length(n), 0.0001);

    vec4 viewPos = gl_ModelViewMatrix * gl_Vertex;
    viewPosV = viewPos.xyz;
    gl_Position = gl_ProjectionMatrix * viewPos;
    gl_FogFragCoord = length(viewPos.xyz);
}
