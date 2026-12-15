#version 120

#include "/lib/settings.glsl"
#include "/lib/common.glsl"
#include "/lib/lava_fog.glsl"
#include "/lib/clouds.glsl"
#include "/lib/sky.glsl"

uniform mat4 gbufferModelViewInverse;
uniform vec3 sunPosition;
uniform vec3 skyColor;
uniform int isEyeInWater;
uniform vec3 cameraPosition;
uniform float sunAngle;
uniform float rainStrength;
uniform float thunderStrength;
uniform float wetness;
uniform float frameTimeCounter;
uniform int moonPhase;
uniform int frameCounter;

varying vec4 glcolor;
varying vec3 viewPos;
varying float stage;

void main() {
#ifdef REALISTIC_SKY
    // Direction of this pixel, and how big one pixel is (for the star size). Before any branching: derivatives.
    vec3 dir = normalize(mat3(gbufferModelViewInverse) * viewPos);
    float pix = max(length(dFdx(dir)), length(dFdy(dir)));

    // What is being drawn? The render stage tells us when the game offers it, otherwise guess from the colour:
    // stars are grey with alpha = brightness, the sunrise glow has an alpha fade, the void disc lies below the horizon.
    bool grey = abs(glcolor.r - glcolor.g) < 0.002 && abs(glcolor.g - glcolor.b) < 0.002 && glcolor.r > 0.0;
    bool isStar = (stage > 0.5) ? (stage < 1.5) : (grey && glcolor.a < 0.99);
    bool isFan = (stage > 0.5) ? (stage > 1.5 && stage < 2.5) : (!isStar && glcolor.a < 0.999);
    bool isVoid = (stage > 0.5) ? (stage > 2.5 && stage < 3.5) : (dir.y < 0.0 && glcolor.a > 0.999);

    if (isStar) discard;                                        // the stars are drawn procedurally below
    // The void disc lies below the horizon and is drawn by the game when the eye is below sea level (y 63). It shows wherever
    // nothing else is drawn - behind the far edge of the loaded world. With the game's own dark colour it is a hard dark band
    // (at dusk dark red) right behind terrain that fades into the haze. So it takes the colour of the horizon sky instead,
    // and only turns dark like the game's disc when the camera is well below sea level (deep caves, ravines).
    vec3 dirSky = dir;
    float voidDark = 0.0;
    if (isVoid) {
        dirSky = normalize(vec3(dir.x, 0.0, dir.z) + vec3(1.0e-4, 0.0, 0.0));      // (the epsilon: straight down has no horizontal direction)
        voidDark = smoothstep(0.0, 24.0, 63.0 - cameraPosition.y);
    }

    vec3 sunDir = normalize(mat3(gbufferModelViewInverse) * sunPosition);
    float mp = float(moonPhase);
    float moonLight = 1.0 - min(mp, 8.0 - mp) / 4.0;            // 1 = full moon, 0 = new moon
#ifdef MILKY_WAY
    float milky = 1.0;
#else
    float milky = 0.0;
#endif
    // Cloud Upscaling (and the temporal anti-aliasing, which smooths it out): the steps through the clouds start at a
    // different place in every pixel and every frame - no visible layers.
#if defined(CLOUD_UPSCALING) || defined(TAA)
    float dither = zIGN(gl_FragCoord.xy, float(frameCounter));
#else
    float dither = 0.5;
#endif
    vec3 sky = skyWithClouds(dirSky, sunDir, skyColor, gl_Fog.color.rgb, rainStrength, moonLight, sunAngle,
                             frameTimeCounter, pix, STAR_DENSITY, milky, wetness, cameraPosition, dither, thunderStrength);
    if (isVoid) sky = mix(sky, glcolor.rgb, voidDark);
    sky += (skyHash(gl_FragCoord.xy) - 0.5) / 255.0;            // dither: no banding in the dark sky
    gl_FragData[0] = vec4(sky, isFan ? glcolor.a : 1.0);
#else
    // Vanilla look: the dome fades into the fog colour, everything else is drawn as it comes.
    vec4 c = glcolor;
    float fog = zNoLavaFog(clamp((gl_Fog.end - gl_FogFragCoord) / max(gl_Fog.end - gl_Fog.start, 0.001), 0.0, 1.0), isEyeInWater);
    c.rgb = mix(gl_Fog.color.rgb, c.rgb, fog);
    gl_FragData[0] = c;
#endif
}
