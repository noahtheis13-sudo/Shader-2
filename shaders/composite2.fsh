#version 120

#include "/lib/common.glsl"

uniform sampler2D composite;
uniform sampler2D colortex2;
uniform vec2 texelSize;

varying vec2 texCoord;

void main() {
    vec3 color = texture2D(composite, texCoord).rgb;
    vec3 bloomCol = blur9(colortex2, texCoord, vec2(0.0, texelSize.y));

    gl_FragData[0] = vec4(color, 1.0);
    gl_FragData[1] = vec4(bloomCol, 1.0);
}
