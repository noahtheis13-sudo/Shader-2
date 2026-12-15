#version 120

#include "/lib/common.glsl"

uniform sampler2D composite;
uniform sampler2D colortex4;
uniform sampler2D colortex5;
uniform vec2 texelSize;
uniform int frameCounter;

varying vec2 texCoord;

void main() {
    vec3 scene = texture2D(composite, texCoord).rgb;
    vec4 s = texture2D(colortex4, texCoord);
    vec4 h = texture2D(colortex5, texCoord);

    vec3 mn = s.rgb;
    vec3 mx = s.rgb;
    float mna = s.a;
    float mxa = s.a;
    for (int x = -1; x <= 1; x++) {
        for (int y = -1; y <= 1; y++) {
            vec4 nb = texture2D(colortex4, texCoord + vec2(float(x), float(y)) * texelSize);
            mn = min(mn, nb.rgb);
            mx = max(mx, nb.rgb);
            mna = min(mna, nb.a);
            mxa = max(mxa, nb.a);
        }
    }
    vec3 hc = clamp(h.rgb, mn, mx);
    float ha = clamp(h.a, mna, mxa);
    float w = 1.0 / min(float(max(frameCounter, 1)), 16.0);

    gl_FragData[6] = vec4(mix(hc, s.rgb, w), mix(ha, s.a, w));
    gl_FragData[0] = vec4(scene, 1.0);
}
