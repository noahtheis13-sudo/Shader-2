#version 120

#include "/lib/common.glsl"

uniform sampler2D composite;
uniform sampler2D colortex1;
uniform vec2 texelSize;

varying vec2 texCoord;

void main() {
    vec3 color = texture2D(composite, texCoord).rgb;
    vec3 bloomCol = blur9(colortex1, texCoord, vec2(texelSize.x, 0.0));

    gl_FragData[0] = vec4(color, 1.0);
    gl_FragData[2] = vec4(bloomCol, 1.0);
}
