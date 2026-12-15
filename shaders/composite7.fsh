#version 120

#include "/lib/common.glsl"

uniform sampler2D composite;
uniform sampler2D colortex6;

varying vec2 texCoord;

void main() {
    gl_FragData[0] = vec4(texture2D(composite, texCoord).rgb, 1.0);
    gl_FragData[5] = texture2D(colortex6, texCoord);
}
