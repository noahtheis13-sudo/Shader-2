#version 120

// Safety net for the End: the same sky for the basic sky program. The End sky box: a dark void with faint nebulae and lots of stars, made on the fly (the box texture is not used).

#include "/lib/settings.glsl"
#include "/lib/common.glsl"
#include "/lib/clouds.glsl"
#include "/lib/sky.glsl"

uniform sampler2D texture;
uniform mat4 gbufferModelViewInverse;
uniform float frameTimeCounter;

varying vec2 texcoord;
varying vec4 glcolor;
varying vec3 viewPos;

void main() {
#ifdef REALISTIC_SKY
    vec3 dir = normalize(mat3(gbufferModelViewInverse) * viewPos);
    float pix = max(length(dFdx(dir)), length(dFdy(dir)));
#ifdef END_NEBULA
    float nebula = 1.0;
#else
    float nebula = 0.0;
#endif
    vec3 col = skyEnd(dir, frameTimeCounter, pix, STAR_DENSITY, nebula);
    col += (skyHash(gl_FragCoord.xy) - 0.5) / 255.0;            // dither: no banding in the dark sky
    gl_FragData[0] = vec4(col, 1.0);
#else
    gl_FragData[0] = texture2D(texture, texcoord) * glcolor;
#endif
}
