#version 120

#include "/lib/settings.glsl"
#include "/lib/common.glsl"
#include "/lib/wave.glsl"
#include "/lib/taa.glsl"

attribute vec4 mc_Entity;
attribute vec4 mc_midTexCoord;

uniform mat4 gbufferModelView;
uniform mat4 gbufferModelViewInverse;
uniform vec3 cameraPosition;
uniform vec3 previousCameraPosition;
uniform float frameTimeCounter;
uniform float frameTime;
uniform float rainStrength;
uniform float thunderStrength;
uniform float viewWidth;
uniform float viewHeight;
uniform int frameCounter;

varying vec2 texcoord;
varying vec2 lmcoord;
varying vec4 glcolor;
varying vec3 viewNormal;
varying vec3 feetPos;
varying float blockId;
varying vec2 tileMid;
varying vec2 tileHalf;

void main() {
    texcoord = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    lmcoord  = (gl_TextureMatrix[1] * gl_MultiTexCoord1).xy;
    glcolor  = gl_Color;
    blockId  = mc_Entity.x;
    tileMid  = mc_midTexCoord.st;
    tileHalf = abs(texcoord - mc_midTexCoord.st);

    vec3 n = gl_NormalMatrix * gl_Normal;
    viewNormal = n / max(length(n), 0.0001);

    // Plants (small ones and both halves of tall ones): treat the normal as "up" so they are not shaded by their quad direction.
    if (mc_Entity.x > 10001.5 && mc_Entity.x < 10002.5 || mc_Entity.x > 10003.5 && mc_Entity.x < 10005.5) {
        viewNormal = normalize(gl_NormalMatrix * vec3(0.0, 1.0, 0.0));
    }

    vec4 viewPos = gl_ModelViewMatrix * gl_Vertex;
    vec3 feet = (gbufferModelViewInverse * viewPos).xyz;

#ifdef WAVING
    // The wind maths only runs for leaves and plants.
    float top = (gl_MultiTexCoord0.t < mc_midTexCoord.t) ? 1.0 : 0.0;
    float amp = windAmplitude(mc_Entity.x, top, rainStrength, thunderStrength);
    if (amp > 0.0) {
        vec3 off = windOffset(feet + cameraPosition, amp, frameTimeCounter);
#if defined(PLANTS_BEND) || defined(INTERACTIVE_LEAVES)
        float speed = min(length(cameraPosition - previousCameraPosition) / max(frameTime, 0.0005), 8.0);
        off += playerPush(feet, mc_Entity.x, top, speed, frameTimeCounter);
#endif
        feet += off;
        viewPos.xyz += mat3(gbufferModelView) * off;
    }
#endif

    feetPos = feet;
    gl_Position = gl_ProjectionMatrix * viewPos;
#ifdef TAA
    gl_Position.xy += taaJitter(frameCounter, viewWidth, viewHeight) * gl_Position.w;
#endif
    gl_FogFragCoord = length(viewPos.xyz);
}
