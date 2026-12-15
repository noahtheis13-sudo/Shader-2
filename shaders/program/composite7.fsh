#version 150

#define texture2D texture

#include "/lib/common.glsl"

uniform sampler2D colortex0;
uniform sampler2D colortex6;

in vec2 texCoord;

layout(location = 0) out vec4 fragColor;
layout(location = 5) out vec4 histOut;

void main() {
    fragColor = vec4(texture(colortex0, texCoord).rgb, 1.0);
    histOut = texture(colortex6, texCoord);
}
