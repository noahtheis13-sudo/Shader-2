#version 120

// Mobs, players (yours and others), dropped items, item frames, paintings, boats, minecarts and similar entities.
// The model's pose (walking, head turning, swinging an arm, a slime's squish, ...) is computed by the game
// before this shader ever runs, so gl_Vertex already has the current pose baked in - nothing here needs to
// know about animation, and nothing here is allowed to move a vertex away from where the game put it.
// (Only the sub-pixel jitter for the temporal anti-aliasing is added to the final screen position.)
// The one exception: the thrown ender pearl and the wind charge (entity.properties) pulse in size and turn, around their own middle.

#include "/lib/settings.glsl"
#include "/lib/common.glsl"
#include "/lib/taa.glsl"

varying vec2 texcoord;
varying vec2 lmcoord;
varying vec4 glcolor;
varying vec3 viewNormal;
varying vec3 feetPos;
varying float flat2D;             // 1 = drawn with a flat (orthographic) projection: text or icons of a screen, not the world
varying vec3 localPos;            // the position relative to the middle of the entity (view space), for the wind charge

uniform mat4 gbufferModelViewInverse;
uniform mat4 gbufferModelView;
uniform int entityId;
uniform float frameTimeCounter;
uniform float viewWidth;
uniform float viewHeight;
uniform int frameCounter;

void main() {
    texcoord = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    lmcoord  = (gl_TextureMatrix[1] * gl_MultiTexCoord1).xy;
    glcolor  = gl_Color;
    flat2D   = (gl_ProjectionMatrix[3][3] > 0.5) ? 1.0 : 0.0;

    vec3 n = gl_NormalMatrix * gl_Normal;
    n = n / max(length(n), 0.0001);

    vec4 viewPos = gl_ModelViewMatrix * gl_Vertex;
    localPos = vec3(0.0);
#if defined(PEARL_FX) || defined(WIND_FX)
    vec3 mid = (gl_ModelViewMatrix * vec4(0.0, 0.0, 0.0, 1.0)).xyz;               // the entity's own origin in view space
    float tm = frameTimeCounter;
#ifdef PEARL_FX
    if (entityId == 10004 && flat2D < 0.5) {
        // The ender pearl is a flat picture that always faces the camera; its middle is about 0.125 blocks above the origin of the entity (up on the screen).
        vec3 pc = mid + vec3(0.0, 0.125, 0.0);
        float s = 1.0 + 0.10 * PEARL_PULSE * sin(tm * 7.0);
        float a = tm * 3.0 * PEARL_SPIN;
        vec3 d = (viewPos.xyz - pc) * s;
        viewPos.xyz = pc + vec3(d.x * cos(a) - d.y * sin(a), d.x * sin(a) + d.y * cos(a), d.z);     // turn in the plane of the picture
    }
#endif
#ifdef WIND_FX
    if (entityId == 10005 && flat2D < 0.5) {
        // The wind charge spins around the vertical axis through its middle and pulses in size.
        float s = 1.0 + 0.08 * WIND_PULSE * sin(tm * 9.0);
        vec3 k = normalize(mat3(gbufferModelView) * vec3(0.0, 1.0, 0.0));         // up in view space
        float a = tm * 6.0 * WIND_SPIN;
        float ca = cos(a);
        float sa = sin(a);
        vec3 d = (viewPos.xyz - mid) * s;
        d = d * ca + cross(k, d) * sa + k * (dot(k, d) * (1.0 - ca));
        viewPos.xyz = mid + d;
        n = n * ca + cross(k, n) * sa + k * (dot(k, n) * (1.0 - ca));              // the normals turn with it
        localPos = d;
    }
#endif
#endif
    viewNormal = n;
    feetPos = (gbufferModelViewInverse * viewPos).xyz;

    gl_Position = gl_ProjectionMatrix * viewPos;
#ifdef TAA
    bool jitter = true;
#ifdef MAP_MOD_COMPAT
    jitter = flat2D < 0.5;                                     // flat projection: a screen, keep it still
#endif
    if (jitter) gl_Position.xy += taaJitter(frameCounter, viewWidth, viewHeight) * gl_Position.w;
#endif
    gl_FogFragCoord = length(viewPos.xyz);
}
