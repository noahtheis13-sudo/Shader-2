#version 120

// Sun and moon (the End sky box in the End). stage tells the sun and the moon from sky objects that other mods draw.

#if defined(MC_RENDER_STAGE_SUN) && defined(MC_RENDER_STAGE_MOON)
#define HAS_RENDER_STAGE
uniform int renderStage;
#endif

varying vec2 texcoord;
varying vec4 glcolor;
varying vec3 viewPos;
varying float stage;            // 0 = unknown, 1 = sun, 2 = moon, 3 = something else (a mod's sky object)

void main() {
    texcoord = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    glcolor = gl_Color;
    vec4 vp = gl_ModelViewMatrix * gl_Vertex;
    viewPos = vp.xyz;
    gl_Position = gl_ProjectionMatrix * vp;

    stage = 0.0;
#ifdef HAS_RENDER_STAGE
    stage = 3.0;
    if (renderStage == MC_RENDER_STAGE_SUN) stage = 1.0;
    else if (renderStage == MC_RENDER_STAGE_MOON) stage = 2.0;
#endif
}
