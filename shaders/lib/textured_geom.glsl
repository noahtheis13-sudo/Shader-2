// Zen240 - geometry shader for particles (smoke, flames, explosions ...). Shared by the Overworld, the Nether and the End; the dimension files start with
// "#version 150 compatibility" (and define ZEN_NETHER or ZEN_END).
// Every triangle is passed on unchanged, only marked: fExplosion = 1 for the triangles of an explosion puff. The game draws an explosion as big grey squares and
// tells the shader nothing else, so a puff is recognised by its size (wider than EXPLOSION_DETECT blocks) and its grey colour (a particle of the explosion is
// white-grey, the sweep of a sword is smaller, smoke and flames have other colours). The fragment shader (lib/textured_frag.glsl) gives such puffs the look
// of EXPLOSION_LOOK. With EXPLOSION_SPARKS the geometry shader also lets sparks fly out of each puff: fExplosion = 2 marks a spark, glcolor = its colour and life,
// texcoord = the corner of its square (-1 .. 1), lmcoord.x = a random number, lmcoord.y = its age.
// The names of the outputs differ from the vertex shader's names (the geometry shader reads those); the fragment shader renames them back.
#include "/lib/settings.glsl"
#include "/lib/common.glsl"
#include "/lib/taa.glsl"

layout(triangles) in;
layout(triangle_strip, max_vertices = 51) out;                  // the triangle itself (3) + up to 12 sparks (4 each)

uniform mat4 gbufferModelView;
uniform float frameTimeCounter;
uniform float viewWidth;
uniform float viewHeight;
uniform int frameCounter;

in vec2 texcoord[];
in vec2 lmcoord[];
in vec4 glcolor[];
in float flat2D[];
in vec3 viewPosV[];

out vec2 fTexcoord;
out vec2 fLmcoord;
out vec4 fGlcolor;
out float fFlat2D;
out float fExplosion;

void put(vec4 clip, float fogDist, vec2 uv, vec2 lm, vec4 col, float flat2, float ex) {
    gl_Position = clip;
    gl_FogFragCoord = fogDist;
    fTexcoord = uv;
    fLmcoord = lm;
    fGlcolor = col;
    fFlat2D = flat2;
    fExplosion = ex;
    EmitVertex();
}

void main() {
    vec3 P0 = viewPosV[0];
    vec3 P1 = viewPosV[1];
    vec3 P2 = viewPosV[2];
    float e01 = length(P1 - P0);
    float e12 = length(P2 - P1);
    float e20 = length(P0 - P2);
    float side = min(e01, min(e12, e20));                                           // the width of the square of the particle
    vec4 gc = glcolor[0];
    float cmax = max(gc.r, max(gc.g, gc.b));
    float cmin = min(gc.r, min(gc.g, gc.b));
    float ex = 0.0;
#ifdef EXPLOSION_FX
    if (flat2D[0] < 0.5 && side > EXPLOSION_DETECT && cmax - cmin < 0.10 && cmax > 0.30) ex = 1.0;
#endif
    for (int i = 0; i < 3; i++) {
        put(gl_in[i].gl_Position, length(viewPosV[i]), texcoord[i], lmcoord[i], glcolor[i], flat2D[i], ex);
    }
    EndPrimitive();

#if defined(EXPLOSION_FX) && defined(EXPLOSION_SPARKS)
    // Sparks: only once for each puff (a square is two triangles, take the first), from the middle of the square (the middle of its longest edge).
    if (ex < 0.5 || (gl_PrimitiveIDIn % 2) != 0) return;
    vec3 C;
    if (e01 >= e12 && e01 >= e20) C = 0.5 * (P0 + P1);
    else if (e12 >= e20) C = 0.5 * (P1 + P2);
    else C = 0.5 * (P2 + P0);
    vec2 jit = vec2(0.0);
#ifdef TAA
    jit = taaJitter(frameCounter, viewWidth, viewHeight);
#endif
    // The seed comes from the grey of the particle and its size: both are fixed for the life of the particle (a position would change a little with every
    // frame while the camera moves, and the hash would turn that into jumping sparks).
    vec2 seed = vec2(floor(gc.r * 255.0 + 0.5) * 0.1731, floor(side * 16.0 + 0.5) * 0.0913);
    mat3 M = mat3(gbufferModelView);
    int count = 3 * EXPLOSION_SPARK_AMOUNT;
    float lifeSec = 0.53;                                                           // how long one spark flies
    for (int i = 0; i < 12; i++) {
        if (i >= count) break;
        vec2 h = zHash22(seed + float(i) * vec2(1.73, 2.29));
        float h3 = zHash21(seed.yx + float(i) * vec2(3.11, 0.79) + 13.0);
        // direction: all around, a little more upwards
        float ang = h.x * 6.2832;
        float yy = h.y * 1.4 - 0.4;
        float rr = sqrt(max(1.0 - yy * yy, 0.0));
        vec3 dirW = vec3(cos(ang) * rr, yy, sin(ang) * rr);
        float speed = (4.0 + 4.0 * h3) * EXPLOSION_SPARK_REACH;
        float age = fract(frameTimeCounter * (1.0 / lifeSec) + h.y * 3.7 + h3 * 5.3);
        float life = smoothstep(0.0, 0.08, age) * (1.0 - smoothstep(0.5, 1.0, age));
        if (life < 0.02) continue;
        // world space: the way out, and gravity pulling down. View space: turned with the camera (a square facing the camera is flat in view space).
        vec3 offW = dirW * (speed * lifeSec * age) + vec3(0.0, -0.69 * age * age, 0.0);
        vec3 velW = dirW * (speed * lifeSec) + vec3(0.0, -1.38 * age, 0.0);
        vec3 pos = C + M * offW;
        vec2 ax = (M * velW).xy;
        float axl = length(ax);
        ax = (axl > 0.0001) ? ax / axl : vec2(0.0, 1.0);
        vec3 axis = vec3(ax, 0.0);
        vec3 across = vec3(-ax.y, ax.x, 0.0);
        float size = (0.07 + 0.05 * h3) * (0.6 + 0.4 * (1.0 - age));
        float hl = size * 6.0;                                                      // a streak: 6 times longer than wide, the head at the front
        vec3 cc = pos - axis * (hl - size);
        vec3 c3;
#if EXPLOSION_LOOK == 2
        c3 = mix(vec3(0.40, 0.80, 1.00), vec3(0.90, 0.97, 1.00), h3);
#elif EXPLOSION_LOOK == 3
        c3 = mix(vec3(0.75, 0.35, 1.00), vec3(1.00, 0.70, 1.00), h3);
#else
        c3 = mix(vec3(1.00, 0.45, 0.12), vec3(1.00, 0.85, 0.40), h3);
#endif
        vec4 col = vec4(c3, life);
        vec2 slm = vec2(h3, age);
        float fd = length(pos);
        vec3 q0 = cc - across * size - axis * hl;
        vec3 q1 = cc + across * size - axis * hl;
        vec3 q2 = cc - across * size + axis * hl;
        vec3 q3 = cc + across * size + axis * hl;
        vec4 k0 = gl_ProjectionMatrix * vec4(q0, 1.0);
        vec4 k1 = gl_ProjectionMatrix * vec4(q1, 1.0);
        vec4 k2 = gl_ProjectionMatrix * vec4(q2, 1.0);
        vec4 k3 = gl_ProjectionMatrix * vec4(q3, 1.0);
        k0.xy += jit * k0.w; k1.xy += jit * k1.w; k2.xy += jit * k2.w; k3.xy += jit * k3.w;
        put(k0, fd, vec2(-1.0, -1.0), slm, col, 0.0, 2.0);
        put(k1, fd, vec2( 1.0, -1.0), slm, col, 0.0, 2.0);
        put(k2, fd, vec2(-1.0,  1.0), slm, col, 0.0, 2.0);
        put(k3, fd, vec2( 1.0,  1.0), slm, col, 0.0, 2.0);
        EndPrimitive();
    }
#endif
}
