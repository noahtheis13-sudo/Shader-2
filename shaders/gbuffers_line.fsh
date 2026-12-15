#version 330 compatibility
// Zen240 - lines: the frame around the block you look at (Block Outlines menu).
#include "/lib/settings.glsl"
#include "/lib/outline.glsl"

uniform float frameTimeCounter;

varying vec4 glcolor;
varying float flat2D;

/* DRAWBUFFERS:01 */
void main() {
    vec4 c = glcolor;
#if SELECTION_STYLE > 0
    // The game draws the frame of the selected block black and see-through. Other lines (hitboxes, fishing line, ...) keep their colour.
    bool isSelection = c.a < 0.95 && max(c.r, max(c.g, c.b)) < 0.05;
#ifdef MAP_MOD_COMPAT
    if (flat2D > 0.5) isSelection = false;           // lines of a screen keep the colour the mod gave them
#endif
    if (isSelection) c = vec4(zSelectionColor(frameTimeCounter), SELECTION_OPACITY);
#endif
    gl_FragData[0] = c;
    gl_FragData[1] = vec4(0.0);        // alpha 0: leaves the mask of what is behind untouched
}
