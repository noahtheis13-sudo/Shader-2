#version 330 compatibility
// Zen240 - lines: the frame around the block you look at (and other lines such as hitboxes).
// The game draws every line as a thin quad that its own vertex shader expands on the screen. A shader pack that has a
// line program has to do this itself, so this is the same expansion with an adjustable width.
#include "/lib/settings.glsl"

uniform float viewWidth;
uniform float viewHeight;

varying vec4 glcolor;
varying float flat2D;             // 1 = drawn with a flat (orthographic) projection: lines of a screen, not the world

void main() {
    glcolor = gl_Color;
    flat2D = (gl_ProjectionMatrix[3][3] > 0.5) ? 1.0 : 0.0;

    const float VIEW_SHRINK = 1.0 - (1.0 / 256.0);     // pulls the line a little towards the camera so it is not cut by the block
    const mat4 VIEW_SCALE = mat4(
        VIEW_SHRINK, 0.0, 0.0, 0.0,
        0.0, VIEW_SHRINK, 0.0, 0.0,
        0.0, 0.0, VIEW_SHRINK, 0.0,
        0.0, 0.0, 0.0, 1.0);

    vec2 screen = vec2(viewWidth, viewHeight);
    float width = SELECTION_WIDTH * max(viewHeight / 1080.0, 1.0);
#ifdef MAP_MOD_COMPAT
    if (flat2D > 0.5) width = 2.0;                    // lines of a screen: the game's own width
#endif

    vec4 linePosStart = gl_ProjectionMatrix * VIEW_SCALE * gl_ModelViewMatrix * gl_Vertex;
    vec4 linePosEnd = gl_ProjectionMatrix * VIEW_SCALE * gl_ModelViewMatrix * (gl_Vertex + vec4(gl_Normal, 0.0));

    vec3 ndc1 = linePosStart.xyz / linePosStart.w;
    vec3 ndc2 = linePosEnd.xyz / linePosEnd.w;

    // A line without a direction (zero normal) would give NaN and make the line vanish or smear across the screen.
    vec2 lineDelta = (ndc2.xy - ndc1.xy) * screen;
    float lineLen = length(lineDelta);
    vec2 lineScreenDirection = (lineLen > 1.0e-6) ? (lineDelta / lineLen) : vec2(1.0, 0.0);
    vec2 lineOffset = vec2(-lineScreenDirection.y, lineScreenDirection.x) * width / screen;
    if (lineOffset.x < 0.0) lineOffset *= -1.0;

    if (gl_VertexID % 2 == 0) {
        gl_Position = vec4((ndc1 + vec3(lineOffset, 0.0)) * linePosStart.w, linePosStart.w);
    } else {
        gl_Position = vec4((ndc1 - vec3(lineOffset, 0.0)) * linePosStart.w, linePosStart.w);
    }
}
