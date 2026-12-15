#version 120

// Temporal anti-aliasing: the picture of this frame (drawn with a tiny sub-pixel shift) is blended with the picture of the
// previous frames, moved to where things were. The history is clamped to the colours around the pixel, so things that
// changed (moving mobs, new surfaces) do not leave a trail. colortex2 is the history; it is written every frame.

#include "/lib/settings.glsl"
#include "/lib/common.glsl"

uniform sampler2D colortex0;
uniform sampler2D colortex2;
uniform sampler2D depthtex0;
uniform mat4 gbufferProjectionInverse;
uniform mat4 gbufferModelViewInverse;
uniform mat4 gbufferPreviousProjection;
uniform mat4 gbufferPreviousModelView;
uniform vec3 cameraPosition;
uniform vec3 previousCameraPosition;
uniform float viewWidth;
uniform float viewHeight;

varying vec2 texcoord;

/* DRAWBUFFERS:02 */

void main() {
    vec3 cur = texture2D(colortex0, texcoord).rgb;
    vec3 res = cur;
#ifdef TAA
    vec2 px = 1.0 / vec2(viewWidth, viewHeight);
    float depth = texture2D(depthtex0, texcoord).r;

    // Range of the colours around this pixel (3 x 3).
    vec3 mn = cur;
    vec3 mx = cur;
    for (int i = -1; i <= 1; i++) {
        for (int j = -1; j <= 1; j++) {
            vec3 s = texture2D(colortex0, texcoord + vec2(float(i), float(j)) * px).rgb;
            mn = min(mn, s);
            mx = max(mx, s);
        }
    }

    // Where was this point in the previous frame? (Sky has no position: only the turning of the camera counts.)
    vec4 h = gbufferProjectionInverse * vec4(texcoord * 2.0 - 1.0, depth * 2.0 - 1.0, 1.0);
    vec3 feet = (gbufferModelViewInverse * vec4(h.xyz / h.w, 1.0)).xyz;
    vec3 prevFeet = feet + ((depth < 0.999999) ? (cameraPosition - previousCameraPosition) : vec3(0.0));
    vec4 pp = gbufferPreviousProjection * (gbufferPreviousModelView * vec4(prevFeet, 1.0));
    vec2 prevUV = pp.xy / pp.w * 0.5 + 0.5;

    bool hand = depth < 0.56;
    bool valid = !hand && pp.w > 0.0 && prevUV.x > 0.0 && prevUV.x < 1.0 && prevUV.y > 0.0 && prevUV.y < 1.0;
    vec3 hist = clamp(texture2D(colortex2, prevUV).rgb, mn, mx);
    float vel = length((prevUV - texcoord) * vec2(viewWidth, viewHeight));     // pixels moved since the last frame
    float blend = valid ? clamp(0.10 + vel * 0.04, 0.10, 0.45) : 1.0;           // weight of this frame
    res = mix(hist, cur, blend);
#endif
    gl_FragData[0] = vec4(res, 1.0);
    gl_FragData[1] = vec4(res, 1.0);
}
