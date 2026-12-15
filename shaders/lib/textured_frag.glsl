// Zen240 - textured fragment shader body. Shared by the Overworld (gbuffers_textured.fsh), the Nether (world-1/) and the End (world1/).

#include "/lib/settings.glsl"
#include "/lib/common.glsl"
#include "/lib/dim_game_fog.glsl"
#include "/lib/lava_fog.glsl"
#include "/lib/potion_fx.glsl"
#include "/lib/explosion_fx.glsl"
#include "/lib/spark_frag.glsl"

uniform sampler2D texture;
uniform int isEyeInWater;
uniform sampler2D lightmap;
uniform float frameTimeCounter;
#ifdef SOFT_PARTICLES
uniform sampler2D depthtex1;
uniform float near;
uniform float far;
uniform float viewWidth;
uniform float viewHeight;
#endif

#ifdef ZEN_GEOM
// The geometry shader (lib/textured_geom.glsl) has its own output names; they are renamed back to the names of the vertex shader here.
#define texcoord fTexcoord
#define lmcoord fLmcoord
#define glcolor fGlcolor
#define flat2D fFlat2D
varying float fExplosion;         // 0 = an ordinary particle, 1 = a puff of an explosion, 2 = a spark of an explosion
#endif
varying vec2 texcoord;
varying vec2 lmcoord;
varying vec4 glcolor;
varying float flat2D;

// colortex1 is the reflection mask: particles must not inherit the mask of what is behind them.

#ifdef SOFT_PARTICLES
float softLinearDepth(float d) {
    return 2.0 * near * far / (far + near - (d * 2.0 - 1.0) * (far - near));
}
#endif

void main() {
#if defined(ZEN_GEOM) && defined(EXPLOSION_FX) && defined(EXPLOSION_SPARKS)
    if (fExplosion > 1.5) {
        // A spark of an explosion: a streak with a bright head (the comet of spark_frag.glsl). glcolor = colour and life, lmcoord = random number and age.
        vec4 sp = zNetherFxLook(1, texcoord, glcolor.a, lmcoord.y, lmcoord.x, glcolor.rgb, frameTimeCounter);
        if (sp.a < 0.01) discard;
        gl_FragData[0] = vec4(sp.rgb * EXPLOSION_GLOW, sp.a);
        gl_FragData[1] = vec4(0.0);
        return;
    }
#endif
    vec4 tex = texture2D(texture, texcoord);
    vec4 color = tex * glcolor;
    if (color.a < 0.02) discard;
    // Swirls of potion effects (recognised by their colour): glow by themselves and are more colourful, or hidden when the effect is set to 0.
    int fx = 0;
#ifdef POTION_FX
    fx = zPotionEffect(glcolor.rgb);
    if (fx > 0) {
        float fxAmount = zPotionAmount(fx);
        if (fxAmount < 0.01) discard;
        color = zPotionLook(tex, glcolor, fxAmount, gl_FragCoord.xy, frameTimeCounter, fx);
        if (color.a < 0.02) discard;
    }
#endif
#if defined(ZEN_GEOM) && defined(EXPLOSION_FX)
    // A puff of an explosion (recognised by the geometry shader): fireball, plasma or void, glowing.
    if (fExplosion > 0.5 && fExplosion < 1.5 && EXPLOSION_LOOK > 0) {
        color = zExplosionLook(tex, glcolor);
        if (color.a < 0.02) discard;
        fx = 9;
    }
#endif
#ifdef MAP_MOD_COMPAT
    // A quad without light data (lmcoord = 0), or one drawn with a flat projection (a menu or map screen), is not a particle:
    // a mod draws it (waypoints and markers of map mods).
    // It is shown as the mod draws it - no lightmap, no soft fade, no fog.
    if (lmcoord.x + lmcoord.y < 0.01 || flat2D > 0.5) {
        gl_FragData[0] = color;
        gl_FragData[1] = vec4(0.0);
        return;
    }
#endif
#ifndef FULLBRIGHT
    // effect swirls glow by themselves: they keep most of their light in the dark
    color.rgb *= (fx > 0) ? mix(texture2D(lightmap, lmcoord).rgb, vec3(1.0), 0.8) : texture2D(lightmap, lmcoord).rgb;
#endif

#ifdef SOFT_PARTICLES
    // Fade out where the particle touches a block (the scene depth is read from the depth before translucent things).
    {
        vec2 sc = gl_FragCoord.xy / vec2(viewWidth, viewHeight);
        float sceneD = softLinearDepth(texture2D(depthtex1, sc).r);
        float partD = softLinearDepth(gl_FragCoord.z);
        float soft = clamp((sceneD - partD) / SOFT_PARTICLE_DEPTH, 0.0, 1.0);
        color.a *= mix(0.15, 1.0, soft);
    }
#endif

    float fog = zNoLavaFog(zDimFog(clamp((gl_Fog.end - gl_FogFragCoord) / max(gl_Fog.end - gl_Fog.start, 0.001), 0.0, 1.0)), isEyeInWater);
    color.rgb = mix(zDimFogColor(gl_Fog.color.rgb), color.rgb, fog);

    gl_FragData[0] = color;
    gl_FragData[1] = vec4(0.0);
}
