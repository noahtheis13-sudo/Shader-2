// Zen240 - every uniform the final pass needs, declared once (a uniform may not be declared twice).
// ZEN_NETHER / ZEN_END are set by the final.fsh in the dimension folders world-1/ and world1/.
#if defined(DIM_FOG) && (defined(ZEN_NETHER) || defined(ZEN_END))
#define ZEN_FOG_ACTIVE
#endif

uniform sampler2D colortex0;      // the picture
uniform sampler2D colortex1;      // mask: reflections / water (see gbuffers_water.fsh and gbuffers_terrain.fsh)
#ifdef WATER_CONTACT
uniform sampler2D colortex5;      // where something touches the water (composite2.fsh), with mip maps
const bool colortex5MipmapEnabled = true;
#endif
uniform sampler2D colortex3;      // item mask: colour of dropped items, black where another entity covers them
uniform sampler2D depthtex0;      // depth of everything
uniform sampler2D depthtex1;      // depth without water and glass

uniform mat4 gbufferProjection;
uniform mat4 gbufferProjectionInverse;
uniform mat4 gbufferModelView;
uniform mat4 gbufferModelViewInverse;
uniform mat4 gbufferPreviousProjection;
uniform mat4 gbufferPreviousModelView;

uniform vec3 cameraPosition;
uniform vec3 previousCameraPosition;
uniform vec3 fogColor;
uniform vec3 skyColor;
uniform vec3 sunPosition;
uniform vec3 shadowLightPosition;

uniform float frameTimeCounter;
uniform float frameTime;
uniform float rainStrength;
uniform float wetness;
uniform float thunderStrength;
uniform float sunAngle;
uniform float viewWidth;
uniform float viewHeight;
uniform float near;
uniform float far;
uniform float centerDepthSmooth;

uniform int isEyeInWater;
uniform int moonPhase;
uniform int frameCounter;
uniform ivec2 eyeBrightnessSmooth;

// Only declared while the shadow map is really used (volumetric light, far shadows) - otherwise it would force the shadow pass.
#ifdef SHADOWS
#if defined(ZEN_VOLUMETRIC)
uniform sampler2D shadowtex1;
uniform mat4 shadowModelView;
uniform mat4 shadowProjection;
#endif
#endif

#ifdef PPT_SNOW
uniform int biome_precipitation;
#endif
#ifdef BIOME_SWAMP
uniform int biome;
#endif
