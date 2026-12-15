// Zen240 - geometry shader for water, glass and the Nether portal. Shared by the Overworld, the Nether and the End; the dimension files start
// with "#version 150 compatibility" (and define ZEN_NETHER or ZEN_END).
// Every triangle is passed on unchanged. With "Nether Portal Sparks" on, the Nether portal (flag ID 10020) also lets small sparks fly out of
// both sides: camera-facing squares that leave the surface, curve away and rise. The fragment shader (lib/water_frag.glsl, with ZEN_GEOM)
// draws them (lib/spark_frag.glsl): portalFlag >= 2 marks a spark, glcolor = its colour and life, texcoord = the corner of its square (-1 .. 1),
// lmcoord.x = its type + 0.25 + 0.5 * a random number, lmcoord.y = its age. The type (spark, comet, orb, ember, wisp, rune, firefly, ring) is picked by chance from a
// mix that follows PORTAL_LOOK (spark_common.glsl).
// The names of the outputs differ from the vertex shader's names (the geometry shader reads those); the fragment shader renames them back.
#include "/lib/settings.glsl"
#include "/lib/common.glsl"
#include "/lib/taa.glsl"
#include "/lib/spark_common.glsl"

layout(triangles) in;
layout(triangle_strip, max_vertices = 43) out;                  // the triangle itself (3) + up to 10 sparks (4 each)

uniform mat4 gbufferModelView;
uniform mat4 gbufferModelViewInverse;
uniform vec3 cameraPosition;
uniform float frameTimeCounter;
uniform float viewWidth;
uniform float viewHeight;
uniform int frameCounter;

in vec2 texcoord[];
in vec2 lmcoord[];
in vec4 glcolor[];
in vec3 viewNormal[];
in vec3 feetPos[];
in float waterFlag[];
in float glassFlag[];
in float portalFlag[];

out vec2 fTexcoord;
out vec2 fLmcoord;
out vec4 fGlcolor;
out vec3 fViewNormal;
out vec3 fFeetPos;
out float fWaterFlag;
out float fGlassFlag;
out float fPortalFlag;

vec2 taaJit = vec2(0.0);

void put(vec4 clip, vec3 feet, vec2 uv, vec2 lm, vec4 col, vec3 nrm, float water, float glass, float portal) {
    gl_Position = clip;
    gl_FogFragCoord = length(feet);
    fTexcoord = uv;
    fLmcoord = lm;
    fGlcolor = col;
    fViewNormal = nrm;
    fFeetPos = feet;
    fWaterFlag = water;
    fGlassFlag = glass;
    fPortalFlag = portal;
    EmitVertex();
}

vec4 shifted(vec4 clip, vec3 off) {
    vec4 d = gl_ProjectionMatrix * vec4(mat3(gbufferModelView) * off, 0.0);
#ifdef TAA
    d.xy += taaJit * d.w;
#endif
    return clip + d;
}

void main() {
    for (int i = 0; i < 3; i++) {
        put(gl_in[i].gl_Position, feetPos[i], texcoord[i], lmcoord[i], glcolor[i], viewNormal[i], waterFlag[i], glassFlag[i], portalFlag[i]);
    }
    EndPrimitive();

#ifdef PORTAL_EMIT
    if (portalFlag[0] < 0.5) return;
    vec3 F0 = feetPos[0];
    vec3 F1 = feetPos[1];
    vec3 F2 = feetPos[2];
    vec3 cen = (F0 + F1 + F2) * (1.0 / 3.0);
    float dist = length(cen);
    if (dist > 48.0) return;
    vec3 away = normalize(mat3(gbufferModelViewInverse) * viewNormal[0]);
#ifdef TAA
    taaJit = taaJitter(frameCounter, viewWidth, viewHeight);
#endif
    // The seed must stay the same while the camera moves. cen + cameraPosition is only correct up to a tiny rounding error that is different in every
    // frame, and the hash turns even the smallest error into a completely different number (the sparks would jump). So the world position is rounded to
    // 1/16 of a block first: the centres of the triangles of the blocks are far away from the rounding edges, and the error is far below them.
    vec3 seedP = floor((cen + cameraPosition) * 16.0 + 0.5) * (1.0 / 16.0);
    vec3 awayQ = floor(away * 4.0 + 0.5) * 0.25;                                    // the same for the direction: the portal faces along an axis
    vec2 seed = seedP.xz * 3.17 + vec2(seedP.y * 1.93, seedP.y * 0.61) + vec2(dot(awayQ, vec3(1.7, 2.3, 3.1)));
    int count = 2 * PORTAL_EMIT_AMOUNT + 1;
    float fade = 1.0 - smoothstep(32.0, 48.0, dist);
    for (int i = 0; i < 10; i++) {
        if (i >= count) break;
        vec2 h = zHash22(seed + float(i) * vec2(1.37, 2.11));
        float h3 = zHash21(seed.yx + float(i) * vec2(3.07, 0.73) + 11.0);
        float h4 = zHash21(seed * 1.31 + float(i) * vec2(5.17, 1.93) + 23.0);
        int type = zPickNetherType(h4);                                             // which kind of effect this one is (the mix follows the portal look)
        if (type < 0) break;                                                        // every type is set to 0
        float a = h.x;
        float b = h.y;
        if (a + b > 1.0) { a = 1.0 - a; b = 1.0 - b; }
        vec3 w = vec3(1.0 - a - b, a, b);
        vec3 base = F0 * w.x + F1 * w.y + F2 * w.z;
        vec4 baseClip = gl_in[0].gl_Position * w.x + gl_in[1].gl_Position * w.y + gl_in[2].gl_Position * w.z;
        vec3 pos;
        float size;
        float age;
        float life;
        zNetherState(type, base, away, vec3(h, h3), frameTimeCounter, pos, size, age, life);
        life *= fade;
        if (life < 0.02) continue;
        vec3 v = normalize(pos);                                                    // the camera is at the origin of feet space
        vec3 right = normalize(cross(v, vec3(0.0, 1.0, 0.0)) + vec3(0.0001, 0.0, 0.0));
        vec3 upc = cross(right, v);
        vec3 c3 = zSparkColor(0.0, h3);
        if (type == 3) {
            // an ember is white-yellow when it is young, then orange, and dark red when it dies
            c3 = mix(vec3(1.0, 0.88, 0.50), c3, smoothstep(0.0, 0.45, age));
            c3 = mix(c3, c3 * vec3(0.55, 0.28, 0.18), smoothstep(0.45, 1.0, age));
        }
#if ZEN_NETHER_PALETTE == 3
        if (type == 4) c3 = mix(c3, vec3(0.30, 0.20, 0.16), 0.80);                  // with embers the wisps are ash and smoke
#endif
        vec4 col = vec4(c3, life);
        vec3 off = pos - base;
        // for the fragment shader: lmcoord.x = type + 0.25 + 0.5 * a random number, lmcoord.y = the age
        vec2 slm = vec2(float(type) + 0.25 + 0.5 * h3, age);
        if (type == 1) {
            // Comet: a long square that points the way the effect flies (seen from the camera). The head is at the front end.
            vec3 pos2;
            float size2;
            float age2;
            float life2;
            zNetherState(type, base, away, vec3(h, h3), frameTimeCounter + 0.07, pos2, size2, age2, life2);
            vec3 vd = pos2 - pos;
            vd -= v * dot(vd, v);
            float vl = length(vd);
            vec3 axis = (vl > 0.00001) ? vd / vl : upc;
            vec3 across = cross(v, axis);
            float hl = size * ZEN_COMET_STRETCH;                                    // half length of the square
            vec3 cc = off - axis * (hl - size);                                     // its middle: the head is one radius behind the front end
            put(shifted(baseClip, cc - across * size - axis * hl), pos, vec2(-1.0, -1.0), slm, col, viewNormal[0], 0.0, 0.0, 2.0);
            put(shifted(baseClip, cc + across * size - axis * hl), pos, vec2( 1.0, -1.0), slm, col, viewNormal[0], 0.0, 0.0, 2.0);
            put(shifted(baseClip, cc - across * size + axis * hl), pos, vec2(-1.0,  1.0), slm, col, viewNormal[0], 0.0, 0.0, 2.0);
            put(shifted(baseClip, cc + across * size + axis * hl), pos, vec2( 1.0,  1.0), slm, col, viewNormal[0], 0.0, 0.0, 2.0);
        } else if (type == 7) {
            // Ring: a square in the plane of the portal (sideways and up)
            vec3 sd = normalize(cross(away, vec3(0.0, 1.0, 0.0)) + vec3(0.0001, 0.0, 0.0));
            vec3 pu = vec3(0.0, 1.0, 0.0);
            put(shifted(baseClip, off - (sd + pu) * size), pos, vec2(-1.0, -1.0), slm, col, viewNormal[0], 0.0, 0.0, 2.0);
            put(shifted(baseClip, off + (sd - pu) * size), pos, vec2( 1.0, -1.0), slm, col, viewNormal[0], 0.0, 0.0, 2.0);
            put(shifted(baseClip, off + (pu - sd) * size), pos, vec2(-1.0,  1.0), slm, col, viewNormal[0], 0.0, 0.0, 2.0);
            put(shifted(baseClip, off + (sd + pu) * size), pos, vec2( 1.0,  1.0), slm, col, viewNormal[0], 0.0, 0.0, 2.0);
        } else {
            // facing the camera; wisps turn slowly, runes sway a little
            float ang = 0.0;
            if (type == 4) ang = h3 * 6.2832 + frameTimeCounter * (h.x - 0.5) * 0.6;
            if (type == 5) ang = 0.35 * sin(frameTimeCounter * 0.8 + h3 * 9.0);
            vec3 r2 = right * cos(ang) + upc * sin(ang);
            vec3 u2 = upc * cos(ang) - right * sin(ang);
            put(shifted(baseClip, off - (r2 + u2) * size), pos, vec2(-1.0, -1.0), slm, col, viewNormal[0], 0.0, 0.0, 2.0);
            put(shifted(baseClip, off + (r2 - u2) * size), pos, vec2( 1.0, -1.0), slm, col, viewNormal[0], 0.0, 0.0, 2.0);
            put(shifted(baseClip, off + (u2 - r2) * size), pos, vec2(-1.0,  1.0), slm, col, viewNormal[0], 0.0, 0.0, 2.0);
            put(shifted(baseClip, off + (r2 + u2) * size), pos, vec2( 1.0,  1.0), slm, col, viewNormal[0], 0.0, 0.0, 2.0);
        }
        EndPrimitive();
    }
#endif
}
