#version 120

#include "/lib/settings.glsl"
#include "/lib/common.glsl"
#include "/lib/shadow.glsl"
#include "/lib/wave.glsl"

attribute vec4 mc_Entity;
attribute vec4 mc_midTexCoord;

uniform mat4 shadowModelView;
uniform mat4 shadowModelViewInverse;
uniform vec3 cameraPosition;
uniform float frameTimeCounter;
uniform float rainStrength;
uniform float thunderStrength;
uniform float sunAngle;

varying vec2 texcoord;
varying vec4 glcolor;
varying float casterKind;   // 0 = opaque, 1 = leaves, 2 = water / glass / ice

void main() {
    texcoord = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    glcolor = gl_Color;

    casterKind = 0.0;
#ifdef ZEN_SHADOW_COLOR
    casterKind = zIsId(mc_Entity.x, 10001.0) + 2.0 * (zIsId(mc_Entity.x, 10003.0) + zIsId(mc_Entity.x, 10008.0) + zIsId(mc_Entity.x, 10009.0));
#endif

#ifdef SHADOWS
    bool shadowsInUse = sunShadowStrength(sunAngle, rainStrength) > 0.001;
#else
    bool shadowsInUse = false;
#endif

    // Shadows are not used right now (night, low sun, rain or switched off):
    // push all geometry outside the clip volume so the GPU does no rasterization work.
    if (!shadowsInUse) {
        gl_Position = vec4(2.0, 2.0, 2.0, 1.0);
        return;
    }

    vec4 viewPos = gl_ModelViewMatrix * gl_Vertex;

#if SHADOW_CULLING > 0
    // Small plants far away are not worth a shadow (the shadow map is coarse there anyway).
    {
        float isSmall = zIsId(mc_Entity.x, 10002.0) + zIsId(mc_Entity.x, 10004.0) + zIsId(mc_Entity.x, 10005.0);
        float cullDist = shadowDistance * ((SHADOW_CULLING == 1) ? 0.5 : 0.25);
        if (isSmall > 0.5 && length(viewPos.xyz) > cullDist) {
            gl_Position = vec4(2.0, 2.0, 2.0, 1.0);
            return;
        }
    }
#endif

#ifdef WAVING
    float top = (gl_MultiTexCoord0.t < mc_midTexCoord.t) ? 1.0 : 0.0;
    float amp = windAmplitude(mc_Entity.x, top, rainStrength, thunderStrength);
    if (amp > 0.0) {
        vec3 world = (shadowModelViewInverse * viewPos).xyz + cameraPosition;
        viewPos.xyz += mat3(shadowModelView) * windOffset(world, amp, frameTimeCounter);
    }
#endif

    gl_Position = gl_ProjectionMatrix * viewPos;
    gl_Position.xy = gl_Position.xy / shadowDistortFactor(gl_Position.xy);
    gl_Position.z *= SHADOW_DEPTH_SCALE;
}
