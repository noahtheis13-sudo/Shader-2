#version 150

#define texture2D texture

#include "/lib/common.glsl"

uniform sampler2D colortex0;
uniform sampler2D colortex4;
uniform sampler2D colortex5;
uniform vec2 texelSize;
uniform int frameCounter;

in vec2 texCoord;

layout(location = 0) out vec4 fragColor;
layout(location = 6) out vec4 accOut;

void main() {
    vec3 scene = texture(colortex0, texCoord).rgb;
    vec4 s = texture(colortex4, texCoord);
    vec4 h = texture(colortex5, texCoord);

    vec3 mn = s.rgb;
    vec3 mx = s.rgb;
    float mna = s.a;
    float mxa = s.a;
    for (int x = -1; x <= 1; x++) {
        for (int y = -1; y <= 1; y++) {
            vec4 nb = texture(colortex4, texCoord + vec2(float(x), float(y)) * texelSize);
            mn = min(mn, nb.rgb);
            mx = max(mx, nb.rgb);
            mna = min(mna, nb.a);
            mxa = max(mxa, nb.a);
        }
    }
    vec3 hc = clamp(h.rgb, mn, mx);
    float ha = clamp(h.a, mna, mxa);
    float w = 1.0 / min(float(max(frameCounter, 1)), 16.0);

    accOut = vec4(mix(hc, s.rgb, w), mix(ha, s.a, w));
    fragColor = vec4(scene, 1.0);
}
