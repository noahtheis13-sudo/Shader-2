#version 120
#extension GL_ARB_shader_texture_lod : enable

// Path tracing in screen space (PATH_TRACING): for every pixel a few rays are sent out over its hemisphere and marched through
// the depth buffer. Where a ray meets a visible surface, that surface's lit colour is the light that bounces back onto the
// pixel (colour bleeding, light from visible lava, torches and lamps, soft shade next to bright walls). A ray that reaches the
// open sky (a sky pixel) brings the sky's colour back (PT_SKY_LIGHT): that is the main light in the Overworld by day. Only what is on the
// screen can be hit. One bounce, a few rays per pixel, so the result is noisy and is smoothed over time: colortex4 keeps the
// bounced light of the previous frames (rgb) and the depth it was for (a). Runs after the temporal anti-aliasing.

#include "/lib/settings.glsl"

// colortex4 is the history of the bounced light: it must not be cleared and needs the extra precision.
const int colortex4Format = RGBA16F;
const bool colortex4Clear = false;

uniform sampler2D colortex0;
uniform sampler2D colortex4;
uniform sampler2D depthtex0;
uniform mat4 gbufferProjection;
uniform mat4 gbufferProjectionInverse;
uniform mat4 gbufferModelViewInverse;
uniform mat4 gbufferPreviousProjection;
uniform mat4 gbufferPreviousModelView;
uniform vec3 cameraPosition;
uniform vec3 previousCameraPosition;
uniform float viewWidth;
uniform float viewHeight;
uniform int frameCounter;

varying vec2 texcoord;

/* DRAWBUFFERS:04 */

#ifdef PATH_TRACING
vec3 ptViewPos(vec2 uv, float d) {
    vec4 h = gbufferProjectionInverse * vec4(uv * 2.0 - 1.0, d * 2.0 - 1.0, 1.0);
    return h.xyz / h.w;
}

float ptDepth(vec2 uv) {
    return texture2DLod(depthtex0, uv, 0.0).r;
}

// Interleaved gradient noise, shifted every frame so that the frames add up to a smooth picture.
float ptNoise(vec2 p, float f) {
    p += 5.588238 * f;
    return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715))));
}
#endif

void main() {
    vec3 col = texture2DLod(colortex0, texcoord, 0.0).rgb;
    vec3 bounce = vec3(0.0);
    float histDepth = 0.0;

#ifdef PATH_TRACING
    float depth = ptDepth(texcoord);
    if (depth < 1.0 && depth > 0.56) {                                  // not sky, not the held item
        vec2 px = 1.0 / vec2(viewWidth, viewHeight);
        vec2 ux = vec2(px.x, 0.0);
        vec2 uy = vec2(0.0, px.y);
        vec3 P = ptViewPos(texcoord, depth);

        // Which way does the surface face? From the positions of the pixels next to it (the nearer neighbour on each axis).
        vec3 pxp = ptViewPos(texcoord + ux, ptDepth(texcoord + ux));
        vec3 pxm = ptViewPos(texcoord - ux, ptDepth(texcoord - ux));
        vec3 pyp = ptViewPos(texcoord + uy, ptDepth(texcoord + uy));
        vec3 pym = ptViewPos(texcoord - uy, ptDepth(texcoord - uy));
        vec3 dx = (abs(pxp.z - P.z) < abs(P.z - pxm.z)) ? (pxp - P) : (P - pxm);
        vec3 dy = (abs(pyp.z - P.z) < abs(P.z - pym.z)) ? (pyp - P) : (P - pym);
        vec3 cr = cross(dx, dy);

        if (dot(cr, cr) > 1.0e-14) {
            vec3 N = normalize(cr);
            if (dot(N, P) > 0.0) N = -N;                                // face the camera
            vec3 T = normalize((abs(N.y) < 0.99) ? cross(N, vec3(0.0, 1.0, 0.0)) : cross(N, vec3(1.0, 0.0, 0.0)));
            vec3 B = cross(N, T);
            float f = mod(float(frameCounter), 64.0);
            float n1 = ptNoise(gl_FragCoord.xy, f);
            vec3 origin = P + N * (0.03 + 0.01 * (-P.z));              // lift the ray a little off its own surface

            vec3 sum = vec3(0.0);
            for (int r = 0; r < PT_RAYS; r++) {
                float fr = float(r);
                float u1 = fract(n1 + fr * 0.7548776662);
                float u2 = fract(ptNoise(gl_FragCoord.xy + vec2(37.0, 17.0) * (fr + 1.0), f) + fr * 0.5698402910);
                float phi = 6.2831853 * u1;
                float sinT = sqrt(1.0 - u2);                            // cosine weighted: more rays near the normal
                vec3 L = normalize(T * (cos(phi) * sinT) + B * (sin(phi) * sinT) + N * sqrt(u2));
                float jit = ptNoise(gl_FragCoord.xy * 1.7 + vec2(11.0, 3.0) * fr, f + 7.0);

                for (int s = 0; s < PT_STEPS; s++) {
                    float t = (float(s) + jit) / float(PT_STEPS);
                    float dist = (t * t + 0.004) * PT_RANGE;            // small steps near the pixel, larger further out
                    vec3 Q = origin + L * dist;
                    if (Q.z > -0.05) break;                             // behind the camera
                    vec4 qp = gbufferProjection * vec4(Q, 1.0);
                    vec2 quv = qp.xy / qp.w * 0.5 + 0.5;
                    if (quv.x < 0.0 || quv.x > 1.0 || quv.y < 0.0 || quv.y > 1.0) break;   // left the screen
                    float sd = ptDepth(quv);
                    if (sd < 0.56) continue;                            // held item
                    if (sd > 0.999999) {
                        // Nothing is drawn at this spot of the picture: the ray has found the open sky. It brings back the colour
                        // of the sky (a sky pixel of the picture, sun disc and all). In the Overworld by day the sky is the main
                        // light, so this is what makes path tracing work there; in a cave the ray is blocked before it gets here.
                        if (PT_SKY_LIGHT > 0.001) sum += min(texture2DLod(colortex0, quv, 0.0).rgb, vec3(1.0)) * (0.5 * PT_SKY_LIGHT);
                        break;
                    }
                    float diff = ptViewPos(quv, sd).z - Q.z;            // > 0: the picture is nearer than the ray
                    if (diff > 0.0 && diff < 0.25 + 0.15 * dist) {
                        float edge = smoothstep(0.0, 0.08, min(min(quv.x, 1.0 - quv.x), min(quv.y, 1.0 - quv.y)));
                        float w = 1.0 / (1.0 + dist * dist * (4.0 / (PT_RANGE * PT_RANGE)));   // near hits count more
                        sum += texture2DLod(colortex0, quv, 0.0).rgb * w * edge;
                        break;
                    }
                }
            }
            sum /= float(PT_RAYS);

            // The light that comes back takes the colour of the surface it lands on (taken from its own lit colour).
            float lum = dot(col, vec3(0.299, 0.587, 0.114));
            vec3 tint = clamp(col / (lum + 0.08), 0.0, 2.0);
            vec3 gi = min(sum * tint * 0.5 * PT_STRENGTH, vec3(1.5));

            // Mix with the previous frames: where was this point last frame?
            vec3 feet = (gbufferModelViewInverse * vec4(P, 1.0)).xyz;
            vec3 prevFeet = feet + (cameraPosition - previousCameraPosition);
            vec4 pp = gbufferPreviousProjection * (gbufferPreviousModelView * vec4(prevFeet, 1.0));
            vec2 prevUV = pp.xy / pp.w * 0.5 + 0.5;
            float curLin = -P.z;
            vec4 hist = texture2DLod(colortex4, prevUV, 0.0);
            bool valid = pp.w > 0.0 && prevUV.x > 0.0 && prevUV.x < 1.0 && prevUV.y > 0.0 && prevUV.y < 1.0
                         && abs(hist.a - curLin) < 0.04 * curLin + 0.15;
            float vel = length((prevUV - texcoord) * vec2(viewWidth, viewHeight));     // pixels moved since the last frame
            float blend = valid ? clamp(0.12 + vel * 0.01, 0.12, 0.40) : 1.0;           // weight of this frame
            bounce = mix(hist.rgb, gi, blend);
            histDepth = curLin;
        }
    }
#endif

    gl_FragData[0] = vec4(col + bounce, 1.0);
    gl_FragData[1] = vec4(bounce, histDepth);
}
