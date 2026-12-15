#version 150

#define texture2D texture

#include "/lib/common.glsl"

uniform sampler2D colortex0;
uniform sampler2D colortex1;
uniform vec2 texelSize;

in vec2 texCoord;

layout(location = 0) out vec4 fragColor;
layout(location = 2) out vec4 blurOut;

void main() {
    vec3 color = texture(colortex0, texCoord).rgb;
    vec3 bloomCol = blur9(colortex1, texCoord, vec2(texelSize.x, 0.0));

    fragColor = vec4(color, 1.0);
    blurOut = vec4(bloomCol, 1.0);
}
