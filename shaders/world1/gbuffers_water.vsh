#version 120

// Water and other translucent blocks. Same as gbuffers_terrain, minus the wind animation, plus waves on the water surface
// and flags that tell the fragment shader whether this vertex belongs to water (ID 10003), glass (ID 10008) or the Nether portal (ID 10020) in block.properties.

#include "/lib/settings.glsl"
#include "/lib/common.glsl"
#include "/lib/water.glsl"
#include "/lib/taa.glsl"

attribute vec4 mc_Entity;

uniform mat4 gbufferModelView;
uniform mat4 gbufferModelViewInverse;
uniform vec3 cameraPosition;
uniform float frameTimeCounter;
uniform float rainStrength;
uniform float wetness;
uniform float thunderStrength;
uniform float viewWidth;
uniform float viewHeight;
uniform int frameCounter;

varying vec2 texcoord;
varying vec2 lmcoord;
varying vec4 glcolor;
varying vec3 viewNormal;
varying vec3 feetPos;
varying float waterFlag;
varying float glassFlag;
varying float portalFlag;

void main() {
    texcoord = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    lmcoord  = (gl_TextureMatrix[1] * gl_MultiTexCoord1).xy;
    glcolor  = gl_Color;

    vec3 n = gl_NormalMatrix * gl_Normal;
    viewNormal = n / max(length(n), 0.0001);

    waterFlag = (abs(mc_Entity.x - 10003.0) < 0.5) ? 1.0 : 0.0;
    glassFlag = (abs(mc_Entity.x - 10008.0) < 0.5) ? 1.0 : 0.0;
    portalFlag = (abs(mc_Entity.x - 10020.0) < 0.5) ? 1.0 : 0.0;

    vec4 viewPos = gl_ModelViewMatrix * gl_Vertex;
    vec3 feet = (gbufferModelViewInverse * viewPos).xyz;

#ifdef WATER_WAVES
    // The whole water surface moves up and down; every vertex only depends on its world position, so neighbours stay joined.
    if (waterFlag > 0.5) {
        float amp = 1.0;
#ifdef SIMPLIFY_DISTANT_WAVES
        amp = 1.0 - smoothstep(48.0, 96.0, length(feet.xz));
#endif
        if (amp > 0.001) {
            float dy = waterWaveHeight(feet.xz + cameraPosition.xz, frameTimeCounter, wetness, thunderStrength) * amp;
            feet.y += dy;
            viewPos.xyz += mat3(gbufferModelView) * vec3(0.0, dy, 0.0);
        }
    }
#endif

    feetPos = feet;
    gl_Position = gl_ProjectionMatrix * viewPos;
#ifdef TAA
    gl_Position.xy += taaJitter(frameCounter, viewWidth, viewHeight) * gl_Position.w;
#endif
    gl_FogFragCoord = length(viewPos.xyz);
}
