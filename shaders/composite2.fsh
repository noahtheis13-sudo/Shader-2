#version 120

// Contact with the water (WATER_CONTACT): finds where something touches the water surface (a dropped item, a mob or the player in
// the water, a boat, an arrow) and keeps it for a short while in colortex5 (the red channel, 0..1). The final pass turns that into
// rings that spread from there (see lib/contact_ripple.glsl). Two cases, both found in the picture:
//  - water in front of an entity, where the entity is right under the surface: something is in the water here;
//  - an entity pixel with water next to it at about the same height and distance: its waterline.
// Nothing is remembered about where the object was before: the picture's own history (reprojected like the path tracing history)
// lets a contact fade out over about half a second, which makes the rings run out instead of stopping at once.

#include "/lib/settings.glsl"

// colortex5: the contact and its short history. It must not be cleared.
const int colortex5Format = R16F;
const bool colortex5Clear = false;
const bool colortex5MipmapEnabled = true;

uniform sampler2D colortex1;
uniform sampler2D colortex3;
uniform sampler2D colortex5;
uniform sampler2D depthtex0;
uniform sampler2D depthtex1;
uniform mat4 gbufferProjectionInverse;
uniform mat4 gbufferModelViewInverse;
uniform mat4 gbufferPreviousProjection;
uniform mat4 gbufferPreviousModelView;
uniform vec3 cameraPosition;
uniform vec3 previousCameraPosition;
uniform float viewWidth;
uniform float viewHeight;
uniform float frameTime;

varying vec2 texcoord;

/* DRAWBUFFERS:5 */

vec3 ctViewPos(vec2 uv, float d) {
    vec4 h = gbufferProjectionInverse * vec4(uv * 2.0 - 1.0, d * 2.0 - 1.0, 1.0);
    return h.xyz / h.w;
}

float ctWorldY(vec3 viewPos) {
    return (gbufferModelViewInverse * vec4(viewPos, 1.0)).y + cameraPosition.y;
}

bool ctWater(vec4 m) {
    return m.a > 0.75 && m.b < 0.5;                                     // the water surface (as in the final pass)
}

void main() {
    vec2 uv = texcoord;
    vec2 px = 1.0 / vec2(viewWidth, viewHeight);
    float d0 = texture2D(depthtex0, uv).r;
    float d1 = texture2D(depthtex1, uv).r;
    vec4 m = texture2D(colortex1, uv);
    float ent = texture2D(colortex3, uv).a;                             // an entity was drawn here (any mob, item, player, boat)
    float contact = 0.0;

    if (d0 > 0.56 && d0 < 1.0 && ent > 0.5) {
        if (ctWater(m)) {
            // water in front of an entity: is the entity right under the surface?
            if (d1 < 1.0) {
                float yW = ctWorldY(ctViewPos(uv, d0));
                float yE = ctWorldY(ctViewPos(uv, d1));
                contact = 1.0 - smoothstep(0.15, 0.55, yW - yE);
            }
        } else {
            // an entity in front: water next to it at about the same height and distance = its waterline
            vec3 vp = ctViewPos(uv, d0);
            float yE = ctWorldY(vp);
            float dE = length(vp);
            float r = 7.0;
            for (int i = 0; i < 4; i++) {
                vec2 o = (i == 0) ? vec2(r, 0.0) : ((i == 1) ? vec2(-r, 0.0) : ((i == 2) ? vec2(0.0, r) : vec2(0.0, -r)));
                vec2 un = clamp(uv + o * px, 0.002, 0.998);
                if (ctWater(texture2D(colortex1, un))) {
                    vec3 vn = ctViewPos(un, texture2D(depthtex0, un).r);
                    if (abs(ctWorldY(vn) - yE) < 0.5 && abs(length(vn) - dE) < 1.5) contact = 1.0;
                }
            }
        }
    }

    // the history: this pixel, one frame ago
    float hist = 0.0;
    float dd = (d0 < 0.999999) ? d0 : 0.9999;
    vec3 feet = (gbufferModelViewInverse * vec4(ctViewPos(uv, dd), 1.0)).xyz;
    vec3 prevFeet = feet + (cameraPosition - previousCameraPosition);
    vec4 pp = gbufferPreviousProjection * (gbufferPreviousModelView * vec4(prevFeet, 1.0));
    if (pp.w > 0.0) {
        vec2 puv = pp.xy / pp.w * 0.5 + 0.5;
        if (puv.x > 0.0 && puv.x < 1.0 && puv.y > 0.0 && puv.y < 1.0) hist = texture2D(colortex5, puv).r;
    }
    float decay = exp(-frameTime / 0.55);                               // gone after about half a second, at every frame rate
    gl_FragData[0] = vec4(max(contact, hist * decay), 0.0, 0.0, 1.0);
}
