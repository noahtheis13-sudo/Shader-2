#version 120

// Your own first-person arm and held item. Always screen-locked, so (unlike gbuffers_entities) it does not
// get our sun shadows - there is no sensible world position to look up in the shadow map for it.

#include "/lib/settings.glsl"

varying vec2 texcoord;
varying vec2 lmcoord;
varying vec4 glcolor;
varying vec3 viewPosV;
varying vec3 normalV;

uniform int currentRenderedItemId;   // the item that is just being drawn (item.properties)

void main() {
    texcoord = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    lmcoord  = (gl_TextureMatrix[1] * gl_MultiTexCoord1).xy;
    glcolor  = gl_Color;

    vec3 n = gl_NormalMatrix * gl_Normal;
    normalV = n / max(length(n), 0.0001);

    vec4 viewPos = gl_ModelViewMatrix * gl_Vertex;
#if defined(ZEN_LOW_SHIELD) || defined(ZEN_LOW_TOTEM)
    // An item in the hand is placed about (+-0.56, -0.52, -0.72) in front of the eye (+ for the right hand, - for the left), and the model reaches about 0.3 around that.
    vec3 handAnchor = vec3((viewPos.x < 0.0) ? -0.56 : 0.56, -0.52, -0.72);
#endif
#ifdef ZEN_LOW_SHIELD
    if (currentRenderedItemId == 10101) viewPos.y -= LOW_SHIELD_AMOUNT;                                   // the shield sits lower
#endif
#ifdef ZEN_LOW_TOTEM
    if (currentRenderedItemId == 10102) viewPos.xyz = handAnchor + (viewPos.xyz - handAnchor) * LOW_TOTEM_SCALE;   // the totem is smaller, around where the hand holds it
#endif
    viewPosV = viewPos.xyz;
    gl_Position = gl_ProjectionMatrix * viewPos;
    gl_FogFragCoord = length(viewPos.xyz);
}
