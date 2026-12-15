// Zen240 - Block Outlines, edge lines: thin lines where the surface bends (block edges, steps) or where something near
// stands in front of something far (silhouettes). Found in the final pass from the depth buffer, no extra render pass.
// Include after final_uniforms, common, outline.
#ifdef EDGE_OUTLINE

// how strongly the surface has to bend before a line shows (soft edge between the two)
#define EDGE_T0 0.25
#define EDGE_T1 0.80

// 1 / distance along the view axis. For a flat surface this is a straight line over the screen, so its second
// difference is zero everywhere on a flat face and large at edges.
float zInvDepth(float d) {
    return (far + near - (d * 2.0 - 1.0) * (far - near)) / (2.0 * near * far);
}

float zEdgeSample(vec2 p, float wc) {
    float d = texture2D(depthtex0, p).r;
    return (d < 0.56) ? wc : zInvDepth(d);        // the held item has its own depth: ignore it
}

#ifdef EDGE_TARGET_ONLY
// The block under the crosshair: the point in the middle of the screen, nudged a little into the surface, rounded down to a
// block. Returns false when nothing is targeted: the middle of the screen shows the sky, the hand, an entity, or something
// farther away than the reach.
bool zTargetCell(out vec3 cell) {
    cell = vec3(0.0);
    vec2 mid = vec2(0.5);
    float dm = texture2D(depthtex1, mid).r;                         // without water and glass: the game does not select water either
    if (dm > 0.99999 || dm < 0.56) return false;
    if (texture2D(colortex3, mid).a > 0.5) return false;           // an entity is in front of the crosshair
    vec3 feetM = (gbufferModelViewInverse * vec4(zViewPos(mid, dm), 1.0)).xyz;
    float reach = length(feetM);
    if (reach > EDGE_TARGET_REACH) return false;
    cell = floor(cameraPosition + feetM + feetM / max(reach, 0.001) * 0.03);
    return true;
}
#endif

vec3 applyEdgeOutline(vec3 c, vec2 uv, float depth0, float dist, vec3 world) {
    float scale = max(viewHeight / 1080.0, 1.0);
#ifdef EDGE_TARGET_ONLY
    // Only the block you look at: its twelve edges are drawn from its position. (Depth edges would miss the edges between
    // blocks in a flat wall, because there the surface does not bend.)
    vec3 cell;
    if (!zTargetCell(cell)) return c;
    vec3 rel = world - cell;
    float eps = 0.03 + 0.004 * dist;                                // how far from the block's surface a point may be (depth precision)
    if (any(lessThan(rel, vec3(-eps))) || any(greaterThan(rel, vec3(1.0 + eps)))) return c;
    vec3 dEdge = min(abs(rel), abs(1.0 - rel));                     // per axis: distance to the nearest of the two block planes
    float m1 = min(dEdge.x, min(dEdge.y, dEdge.z));
    float m3 = max(dEdge.x, max(dEdge.y, dEdge.z));
    float m2 = dEdge.x + dEdge.y + dEdge.z - m1 - m3;
    if (m1 > eps) return c;                                         // not on a face of the block
    // m2 = distance to the nearest edge of that face; the line is as wide as EDGE_WIDTH pixels at this distance
    float wWorld = float(EDGE_WIDTH) * scale * dist / (0.5 * viewHeight * gbufferProjection[1][1]);
    float amt = (1.0 - smoothstep(0.35 * wWorld, 1.25 * wWorld, m2)) * EDGE_STRENGTH;
    if (amt < 0.002) return c;
#else
    float fade = 1.0 - smoothstep(0.5 * float(EDGE_DISTANCE), float(EDGE_DISTANCE), dist);
    if (fade <= 0.001) return c;
    vec2 px = (float(EDGE_WIDTH) * scale) / vec2(viewWidth, viewHeight);
    float wc = zInvDepth(depth0);
    float wl = zEdgeSample(uv - vec2(px.x, 0.0), wc);
    float wr = zEdgeSample(uv + vec2(px.x, 0.0), wc);
    float wd = zEdgeSample(uv - vec2(0.0, px.y), wc);
    float wu = zEdgeSample(uv + vec2(0.0, px.y), wc);
    // relative bend of the surface; scaled so the result does not depend on resolution, field of view or line width
    float e = max(abs(wl + wr - 2.0 * wc), abs(wd + wu - 2.0 * wc)) / wc;
    e *= 0.5 * viewHeight * gbufferProjection[1][1] / (float(EDGE_WIDTH) * scale);
    // only the nearer side of a silhouette gets the line (one line instead of two)
    float nearer = step(0.5 * (wl + wr), wc * 1.0001) * step(0.5 * (wd + wu), wc * 1.0001);
    float amt = smoothstep(EDGE_T0, EDGE_T1, e) * fade * EDGE_STRENGTH;
    amt = max(amt * mix(0.55, 1.0, nearer), 0.0);
#endif
#if EDGE_STYLE == 0
    return mix(c, c * 0.12, amt);
#elif EDGE_STYLE == 1
    return mix(c, vec3(1.0), amt * 0.85);
#else
    return mix(c, zOutlinePalette(), amt);
#endif
}

#endif
