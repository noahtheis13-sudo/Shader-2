// Zen240 - geometry shader for the terrain (Grass 3D pack). Shared by the Overworld, the Nether and the End; the dimension files
// only define ZEN_NETHER or ZEN_END (no grass there) and start with "#version 150 compatibility".
//
// Every terrain triangle is passed on unchanged. With "Real 3D Grass" on, grass blocks (block ID 10023, top face) and small grass
// (ID 10002, tinted like grass) additionally grow real blades: thin triangles that stand up from the ground, lean, sway in the wind
// and always show their front side to you (so they need no second triangle for the back).
// The names of the outputs differ from the names the vertex shader uses (the geometry shader reads the vertex shader's names);
// lib/terrain_frag.glsl renames them back when ZEN_GEOM is defined.
#include "/lib/settings.glsl"
#include "/lib/common.glsl"
#include "/lib/wave.glsl"
#include "/lib/taa.glsl"
#include "/lib/spark_common.glsl"

layout(triangles) in;
layout(triangle_strip, max_vertices = 39) out;                  // the triangle itself (3) + up to 12 blades (3 each)

uniform mat4 gbufferModelView;
uniform mat4 gbufferModelViewInverse;
uniform vec3 cameraPosition;
uniform float frameTimeCounter;
uniform float rainStrength;
uniform float thunderStrength;
uniform float viewWidth;
uniform float viewHeight;
uniform int frameCounter;
#ifdef ZEN_GS_BLOCK
uniform int blockEntityId;                                     // block ID (block.properties) of the block entity that is drawn
#endif

// from the vertex shader (the same names as there)
in vec2 texcoord[];
in vec2 lmcoord[];
in vec4 glcolor[];
in vec3 viewNormal[];
in vec3 feetPos[];
in float blockId[];
in vec2 tileMid[];
in vec2 tileHalf[];

// to the fragment shader
out vec2 fTexcoord;
out vec2 fLmcoord;
out vec4 fGlcolor;
out vec3 fViewNormal;
out vec3 fFeetPos;
out float fBlockId;
out vec2 fTileMid;
out vec2 fTileHalf;
out float fBlade;                                              // -1 = a normal terrain triangle, 0 .. 1 = a blade (0 at the root, 1 at the tip)

vec2 taaJit = vec2(0.0);

void put(vec4 clip, vec3 feet, vec2 uv, vec2 lm, vec4 col, vec3 nrm, float id, vec2 mid, vec2 hlf, float blade) {
    gl_Position = clip;
    gl_FogFragCoord = length(feet);
    fTexcoord = uv;
    fLmcoord = lm;
    fGlcolor = col;
    fViewNormal = nrm;
    fFeetPos = feet;
    fBlockId = id;
    fTileMid = mid;
    fTileHalf = hlf;
    fBlade = blade;
    EmitVertex();
}

// The clip space position of a point that sits off (feet space, a shift) away from a point whose clip position is known.
vec4 shifted(vec4 clip, vec3 off) {
    vec4 d = gl_ProjectionMatrix * vec4(mat3(gbufferModelView) * off, 0.0);
#ifdef TAA
    d.xy += taaJit * d.w;
#endif
    return clip + d;
}

void main() {
    for (int i = 0; i < 3; i++) {
        put(gl_in[i].gl_Position, feetPos[i], texcoord[i], lmcoord[i], glcolor[i], viewNormal[i], blockId[i], tileMid[i], tileHalf[i], -1.0);
    }
    EndPrimitive();

#ifdef ZEN_GS_BLOCK
    // Block entities: the End portal (ID 10021) lets stars rise from its surface (END_PORTAL_EMIT_*). The surface is a flat quad at 3/4 of the block height.
#ifdef END_PORTAL_EMIT
    if (blockEntityId != 10021) return;
    vec3 E0 = feetPos[0];
    vec3 E1 = feetPos[1];
    vec3 E2 = feetPos[2];
    vec3 en = cross(E1 - E0, E2 - E0);
    if (abs(en.y) < 0.9 * length(en)) return;                                      // only flat, horizontal triangles
    vec3 ecen = (E0 + E1 + E2) * (1.0 / 3.0);
    float edist = length(ecen);
    if (edist > 48.0) return;
    float efy = fract(ecen.y + cameraPosition.y + 0.0025);
    if (abs(efy - 0.75) > 0.04) return;                                            // the top of the portal, not its underside
#ifdef TAA
    taaJit = taaJitter(frameCounter, viewWidth, viewHeight);
#endif
    // The seed must stay the same while the camera moves. cen + cameraPosition is only correct up to a tiny rounding error that is different in every
    // frame, and the hash turns even the smallest error into a completely different number (the stars would jump). So the world position is rounded to
    // 1/16 of a block first: the centres of the triangles of the blocks are far away from the rounding edges, and the error is far below them.
    vec3 eseedP = floor((ecen + cameraPosition) * 16.0 + 0.5) * (1.0 / 16.0);
    vec2 eseed = eseedP.xz * 3.17 + vec2(eseedP.y * 1.93, eseedP.y * 0.61);
    int ecount = 2 * END_PORTAL_EMIT_AMOUNT + 1;
    float efade = 1.0 - smoothstep(32.0, 48.0, edist);
    for (int i = 0; i < 9; i++) {
        if (i >= ecount) break;
        vec2 h = zHash22(eseed + float(i) * vec2(1.37, 2.11));
        float h3 = zHash21(eseed.yx + float(i) * vec2(3.07, 0.73) + 11.0);
        float h4 = zHash21(eseed * 1.31 + float(i) * vec2(5.17, 1.93) + 23.0);
        int type = zPickEndType(h4);                                                // which kind of effect this one is (the mix follows the End look)
        if (type < 0) break;                                                        // every type is set to 0
        float a = h.x;
        float b = h.y;
        if (a + b > 1.0) { a = 1.0 - a; b = 1.0 - b; }
        vec3 w = vec3(1.0 - a - b, a, b);
        vec3 base = E0 * w.x + E1 * w.y + E2 * w.z;
        vec4 baseClip = gl_in[0].gl_Position * w.x + gl_in[1].gl_Position * w.y + gl_in[2].gl_Position * w.z;
        vec2 lm = lmcoord[0] * w.x + lmcoord[1] * w.y + lmcoord[2] * w.z;
        vec3 pos;
        float size;
        float age;
        float life;
        zEndState(type, base, vec3(h, h3), frameTimeCounter, pos, size, age, life);
        life *= efade;
        if (life < 0.02) continue;
        vec3 v = normalize(pos);
        vec3 right = normalize(cross(v, vec3(0.0, 1.0, 0.0)) + vec3(0.0001, 0.0, 0.0));
        vec3 upc = cross(right, v);
        vec4 col = vec4(zSparkColor(1.0, h3), h3);                                  // alpha = a random number for the fragment shader
        // for the fragment shader: lmcoord.x = type + 0.25 + 0.5 * age, lmcoord.y = sky light
        vec2 slm = vec2(float(type) + 0.25 + 0.5 * age, lm.y);
        vec3 off = pos - base;
        float sp = 2.0 + life;                                                      // >= 2: an effect (its life is the part above 2)
        if (type == 3) {
            // Shooting star: a long square that points the way it flies (seen from the camera). The head is at the front end.
            vec3 pos2;
            float size2;
            float age2;
            float life2;
            zEndState(type, base, vec3(h, h3), frameTimeCounter + 0.07, pos2, size2, age2, life2);
            vec3 vd = pos2 - pos;
            vd -= v * dot(vd, v);
            float vl = length(vd);
            vec3 axis = (vl > 0.00001) ? vd / vl : upc;
            vec3 across = cross(v, axis);
            float hl = size * ZEN_COMET_STRETCH;
            vec3 cc = off - axis * (hl - size);
            put(shifted(baseClip, cc - across * size - axis * hl), pos, vec2(-1.0, -1.0), slm, col, viewNormal[0], 0.0, vec2(0.0), vec2(0.0), sp);
            put(shifted(baseClip, cc + across * size - axis * hl), pos, vec2( 1.0, -1.0), slm, col, viewNormal[0], 0.0, vec2(0.0), vec2(0.0), sp);
            put(shifted(baseClip, cc - across * size + axis * hl), pos, vec2(-1.0,  1.0), slm, col, viewNormal[0], 0.0, vec2(0.0), vec2(0.0), sp);
            put(shifted(baseClip, cc + across * size + axis * hl), pos, vec2( 1.0,  1.0), slm, col, viewNormal[0], 0.0, vec2(0.0), vec2(0.0), sp);
        } else if (type == 5) {
            // Ring: a flat square on the surface of the portal
            vec3 rx = vec3(1.0, 0.0, 0.0);
            vec3 rz = vec3(0.0, 0.0, 1.0);
            put(shifted(baseClip, off - (rx + rz) * size), pos, vec2(-1.0, -1.0), slm, col, viewNormal[0], 0.0, vec2(0.0), vec2(0.0), sp);
            put(shifted(baseClip, off + (rx - rz) * size), pos, vec2( 1.0, -1.0), slm, col, viewNormal[0], 0.0, vec2(0.0), vec2(0.0), sp);
            put(shifted(baseClip, off + (rz - rx) * size), pos, vec2(-1.0,  1.0), slm, col, viewNormal[0], 0.0, vec2(0.0), vec2(0.0), sp);
            put(shifted(baseClip, off + (rx + rz) * size), pos, vec2( 1.0,  1.0), slm, col, viewNormal[0], 0.0, vec2(0.0), vec2(0.0), sp);
        } else {
            // facing the camera; stars and shards spin slowly (each its own way), the nebula turns very slowly, dots and eyes stay upright
            float ang = 0.0;
            if (type == 0 || type == 2) ang = h3 * 6.2832 + frameTimeCounter * (h.x - 0.5) * 1.6;
            if (type == 4) ang = h3 * 6.2832 + frameTimeCounter * (h.x - 0.5) * 0.3;
            vec3 right2 = right * cos(ang) + upc * sin(ang);
            vec3 up2 = upc * cos(ang) - right * sin(ang);
            put(shifted(baseClip, off - (right2 + up2) * size), pos, vec2(-1.0, -1.0), slm, col, viewNormal[0], 0.0, vec2(0.0), vec2(0.0), sp);
            put(shifted(baseClip, off + (right2 - up2) * size), pos, vec2( 1.0, -1.0), slm, col, viewNormal[0], 0.0, vec2(0.0), vec2(0.0), sp);
            put(shifted(baseClip, off + (up2 - right2) * size), pos, vec2(-1.0,  1.0), slm, col, viewNormal[0], 0.0, vec2(0.0), vec2(0.0), sp);
            put(shifted(baseClip, off + (right2 + up2) * size), pos, vec2( 1.0,  1.0), slm, col, viewNormal[0], 0.0, vec2(0.0), vec2(0.0), sp);
        }
        EndPrimitive();
    }
#endif
    return;
#endif

#if defined(GRASS_REAL) && !defined(ZEN_NETHER) && !defined(ZEN_END)
    float id = blockId[0];
    vec4 gc = glcolor[0];
    float chroma = max(gc.r, max(gc.g, gc.b)) - min(gc.r, min(gc.g, gc.b));
    bool isTop = abs(id - 10023.0) < 0.5;                                          // grass block (its top face is a flat triangle)
    bool isTuft = abs(id - 10002.0) < 0.5 && chroma > 0.12;                        // small plants tinted like grass (not flowers or crops)
    if (!isTop && !isTuft) return;

    vec3 F[3];
    vec4 C[3];
    vec2 UV[3];
    vec2 LM[3];
    for (int i = 0; i < 3; i++) {
        F[i] = feetPos[i];
        C[i] = gl_in[i].gl_Position;
        UV[i] = texcoord[i];
        LM[i] = lmcoord[i];
    }
    vec3 cen = (F[0] + F[1] + F[2]) * (1.0 / 3.0);
    float dist = length(cen);
    if (dist > GRASS_GEOM_RANGE) return;

    int ia = 0;
    int ib = 1;
    if (isTop) {
        vec3 wn = mat3(gbufferModelViewInverse) * viewNormal[0];
        if (wn.y < 0.9) return;                                                      // sides and undersides of the block: no blades
    } else {
        // A plant quad is two triangles; blades grow along the bottom edge, which belongs to the triangle with two low corners.
        float ymin = min(F[0].y, min(F[1].y, F[2].y));
        float ymax = max(F[0].y, max(F[1].y, F[2].y));
        if (ymax - ymin < 0.4) return;
        float lo = ymin + 0.05;
        int low = (F[0].y < lo ? 1 : 0) + (F[1].y < lo ? 1 : 0) + (F[2].y < lo ? 1 : 0);
        if (low != 2) return;
        if (F[0].y >= lo) { ia = 1; ib = 2; }
        else if (F[1].y >= lo) { ia = 0; ib = 2; }
        else { ia = 0; ib = 1; }
    }

#ifdef TAA
    taaJit = taaJitter(frameCounter, viewWidth, viewHeight);
#endif

    // The same blades every frame: the seed comes from the world position (the bottom edge of a plant does not sway).
    // Rounded to 1/16 of a block: cen + cameraPosition has a tiny rounding error that is different in every frame, and the hash turns it into a completely
    // different number, so the blades would jump while the camera moves.
    vec3 seedP = floor(((isTop ? cen : 0.5 * (F[ia] + F[ib])) + cameraPosition) * 16.0 + 0.5) * (1.0 / 16.0);
    vec2 seed = seedP.xz * 3.17 + vec2(seedP.y * 1.93, seedP.y * 0.61);

    int maxCount = 3 * GRASS_GEOM_DENSITY;
    int count = int(float(maxCount) * (1.0 - 0.6 * smoothstep(0.3 * GRASS_GEOM_RANGE, GRASS_GEOM_RANGE, dist)) + 0.5);
    float fade = 1.0 - smoothstep(0.6 * GRASS_GEOM_RANGE, GRASS_GEOM_RANGE, dist);
    float windAmp = windAmplitude(10002.0, 1.0, rainStrength, thunderStrength);
    vec3 up = vec3(0.0, 1.0, 0.0);

    for (int i = 0; i < 12; i++) {
        if (i >= count) break;
        vec2 r = zHash22(seed + float(i) * vec2(1.37, 2.11));
        vec2 r2 = zHash22(seed.yx + float(i) * vec2(3.07, 0.73) + 11.0);

        // where the blade grows: weights of the three corners
        vec3 wgt = vec3(0.0);
        vec3 lat = vec3(0.0);
        if (isTop) {
            float a = r.x;
            float b = r.y;
            if (a + b > 1.0) { a = 1.0 - a; b = 1.0 - b; }
            wgt = vec3(1.0 - a - b, a, b);
        } else {
            wgt[ia] = 1.0 - r.x;
            wgt[ib] = r.x;
            lat = normalize(cross(up, F[ib] - F[ia])) * (r.y - 0.5) * 0.5;           // a little sideways, so it is a clump and not a line
        }
        vec3 base = F[0] * wgt.x + F[1] * wgt.y + F[2] * wgt.z + lat;
        vec4 baseClip = shifted(C[0] * wgt.x + C[1] * wgt.y + C[2] * wgt.z, lat);
        vec2 uv = UV[0] * wgt.x + UV[1] * wgt.y + UV[2] * wgt.z;
        vec2 lm = LM[0] * wgt.x + LM[1] * wgt.y + LM[2] * wgt.z;

        float tall = (isTop ? 0.16 + 0.20 * r2.x : 0.28 + 0.36 * r2.x) * GRASS_GEOM_HEIGHT * fade;
        float ang = r2.y * 6.2832;
        vec3 wax = vec3(-sin(ang), 0.0, cos(ang));                                   // across the blade
        vec3 lean = vec3(cos(ang), 0.0, sin(ang)) * (0.03 + 0.10 * r.y) * (tall / 0.3);
        vec3 sway = vec3(0.0);
#ifdef WAVING
        sway = windOffset(base + cameraPosition, windAmp * (tall / 0.5), frameTimeCounter);
#endif
        float wd = 0.05 + 0.03 * r2.x;

        vec3 oL = -wax * (0.5 * wd);
        vec3 oR = wax * (0.5 * wd);
        vec3 oT = up * tall + lean + sway;
        // show the front side to the viewer (the camera is at the origin of feet space)
        if (dot(cross(oR - oL, oT - oL), base) > 0.0) {
            vec3 tmp = oL;
            oL = oR;
            oR = tmp;
        }
        vec4 col = vec4(gc.rgb * (0.85 + 0.30 * r2.y), 1.0);
        vec3 nrm = viewNormal[0];
        put(shifted(baseClip, oL), base + oL, uv, lm, col, nrm, 10002.0, tileMid[0], tileHalf[0], 0.0);
        put(shifted(baseClip, oR), base + oR, uv, lm, col, nrm, 10002.0, tileMid[0], tileHalf[0], 0.0);
        put(shifted(baseClip, oT), base + oT, uv, lm, col, nrm, 10002.0, tileMid[0], tileHalf[0], 1.0);
        EndPrimitive();
    }
#endif
}
