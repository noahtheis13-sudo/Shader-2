#version 120

// Particles (smoke, flames, rain splashes, block break pieces ...).

#include "/lib/settings.glsl"
#include "/lib/common.glsl"
#include "/lib/taa.glsl"

varying vec2 texcoord;
varying vec2 lmcoord;
varying vec4 glcolor;
varying float flat2D;             // 1 = drawn with a flat (orthographic) projection: a menu or map screen, not the world
varying vec3 viewPosV;            // for the geometry shader: it measures the size of a particle with it (explosions are big)

uniform float viewWidth;
uniform float viewHeight;
uniform int frameCounter;

void main() {
    texcoord = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    lmcoord  = (gl_TextureMatrix[1] * gl_MultiTexCoord1).xy;
    glcolor  = gl_Color;
    flat2D   = (gl_ProjectionMatrix[3][3] > 0.5) ? 1.0 : 0.0;

    vec4 viewPos = gl_ModelViewMatrix * gl_Vertex;
#ifdef ZEN_LOW_FIRE
    // The fire on your screen: a square of about 1 x 1 blocks without light data, drawn 0.5 blocks in front of the eye (a little to the left or right).
    // The overlay of a suffocating head is bigger (2 x 2) and stays where it is.
    if (lmcoord.x + lmcoord.y < 0.01 && flat2D < 0.5 && abs(viewPos.z + 0.5) < 0.15 && abs(viewPos.x) < 0.85 && abs(viewPos.y) < 0.9) viewPos.y -= LOW_FIRE_AMOUNT;
#endif
    viewPosV = viewPos.xyz;
    gl_Position = gl_ProjectionMatrix * viewPos;
#ifdef TAA
    bool jitter = true;
#ifdef MAP_MOD_COMPAT
    jitter = (lmcoord.x + lmcoord.y) >= 0.01 && flat2D < 0.5;   // no light data or flat projection: drawn by a mod or a screen, keep it still
#endif
    if (jitter) gl_Position.xy += taaJitter(frameCounter, viewWidth, viewHeight) * gl_Position.w;
#endif
    gl_FogFragCoord = length(viewPos.xyz);
}
