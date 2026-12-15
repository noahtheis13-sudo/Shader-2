// Zen240 - uniforms that the fragment shaders of the gbuffer programs share. Declared once here (a uniform may not be declared twice).
#ifndef ZEN_WORLD_UNIFORMS_GLSL
#define ZEN_WORLD_UNIFORMS_GLSL

uniform mat4 gbufferModelView;
uniform mat4 gbufferModelViewInverse;
uniform vec3 cameraPosition;
uniform float frameTimeCounter;
uniform float rainStrength;
uniform float wetness;
uniform float thunderStrength;
uniform float sunAngle;
uniform vec3 sunPosition;
uniform vec3 shadowLightPosition;
uniform vec3 skyColor;
uniform ivec2 eyeBrightnessSmooth;
uniform int heldBlockLightValue;
uniform int isEyeInWater;
uniform float viewWidth;
uniform float viewHeight;
uniform int moonPhase;

#endif
