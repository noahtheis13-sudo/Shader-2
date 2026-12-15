#version 120

// Sky dome, sunrise / sunset glow, stars and the void disc: vanilla draws all of these with this program.

#if defined(MC_RENDER_STAGE_STARS) && defined(MC_RENDER_STAGE_SUNSET) && defined(MC_RENDER_STAGE_VOID) && defined(MC_RENDER_STAGE_SKY)
#define HAS_RENDER_STAGE
uniform int renderStage;
#endif

varying vec4 glcolor;
varying vec3 viewPos;
varying float stage;            // 0 = unknown, 1 = stars, 2 = sunrise / sunset glow, 3 = void, 4 = sky dome

void main() {
    glcolor = gl_Color;
    vec4 vp = gl_ModelViewMatrix * gl_Vertex;
    viewPos = vp.xyz;
    gl_Position = gl_ProjectionMatrix * vp;
    gl_FogFragCoord = length(vp.xyz);

    stage = 0.0;
#ifdef HAS_RENDER_STAGE
    if (renderStage == MC_RENDER_STAGE_STARS) stage = 1.0;
    else if (renderStage == MC_RENDER_STAGE_SUNSET) stage = 2.0;
    else if (renderStage == MC_RENDER_STAGE_VOID) stage = 3.0;
    else if (renderStage == MC_RENDER_STAGE_SKY) stage = 4.0;
#endif
}
