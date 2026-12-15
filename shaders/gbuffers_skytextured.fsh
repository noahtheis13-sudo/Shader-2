#version 120

#include "/lib/settings.glsl"
#include "/lib/common.glsl"
#include "/lib/clouds.glsl"
#include "/lib/sky.glsl"

uniform sampler2D texture;
uniform mat4 gbufferModelViewInverse;
uniform vec3 sunPosition;
uniform vec3 cameraPosition;
uniform float rainStrength;
uniform float frameTimeCounter;
uniform int moonPhase;

varying vec2 texcoord;
varying vec4 glcolor;
varying vec3 viewPos;
varying float stage;

void main() {
#ifdef REALISTIC_SKY
#ifdef SKY_MOD_COMPAT
    // Sky objects drawn by other mods (not the sun or the moon) are shown as the mod draws them.
    if (stage > 2.5) {
        gl_FragData[0] = texture2D(texture, texcoord) * glcolor;
        return;
    }
#endif
    // Sun and moon are drawn procedurally as round discs inside the quads the game draws for them.
    // Output: colour + coverage (the game blends this additively / with alpha like the vanilla textures).
    vec3 dir = normalize(mat3(gbufferModelViewInverse) * viewPos);
    vec3 sunDir = normalize(mat3(gbufferModelViewInverse) * sunPosition);
    float radius = 0.045 * SUN_SIZE;                            // angular radius of sun and moon in radians
    vec4 disc = (dot(dir, sunDir) > 0.0) ? skySun(dir, sunDir, radius) : skyMoon(dir, -sunDir, radius * MOON_SIZE, float(moonPhase));
#ifdef ZEN_PROC_CLOUDS
    // Clouds in front of the sun or the moon hide it.
    disc *= cloudTransmit(dir, cameraPosition, rainStrength, frameTimeCounter);
#endif
    gl_FragData[0] = disc;
#else
    gl_FragData[0] = texture2D(texture, texcoord) * glcolor;
#endif
}
