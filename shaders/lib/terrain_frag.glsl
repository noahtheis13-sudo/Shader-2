// Zen240 - terrain fragment shader body. Shared by the Overworld (gbuffers_terrain.fsh), the Nether (world-1/) and the End (world1/).

#ifdef ZEN_GEOM
// The geometry shader (gbuffers_terrain.gsh) reads the vertex shader's names, so its outputs have other names: rename them here.
#define texcoord fTexcoord
#define lmcoord fLmcoord
#define glcolor fGlcolor
#define viewNormal fViewNormal
#define feetPos fFeetPos
#define blockId fBlockId
#define tileMid fTileMid
#define tileHalf fTileHalf
varying float fBlade;                                  // -1 = a normal terrain triangle, 0 .. 1 = a blade of grass (0 at the root, 1 at the tip)
#endif
#include "/lib/settings.glsl"
#include "/lib/common.glsl"
#include "/lib/dim_game_fog.glsl"
#include "/lib/lava_fog.glsl"
#include "/lib/world_uniforms.glsl"
#include "/lib/shadow.glsl"
#include "/lib/clouds.glsl"
#include "/lib/lighting.glsl"
#include "/lib/material.glsl"
#include "/lib/end_portal.glsl"
#include "/lib/spark_frag.glsl"
#include "/lib/lava_look.glsl"
#include "/lib/light_blocks.glsl"

uniform sampler2D texture;
#ifdef ZEN_BLOCK_ENTITY
uniform int blockEntityId;                 // block ID (block.properties) of the block entity that is drawn
#endif
#ifdef RESOURCE_PACK_PBR
uniform sampler2D normals;
uniform sampler2D specular;
#endif
#ifdef PPT_SNOW
uniform int biome_precipitation;
#endif

varying vec2 texcoord;
varying vec2 lmcoord;
varying vec4 glcolor;
varying vec3 viewNormal;
varying vec3 feetPos;
varying float blockId;
varying vec2 tileMid;
varying vec2 tileHalf;

// colortex0 = the picture, colortex1 = mask for the reflections (read in final.fsh):
// r = sky light, g = how clear the air is (1 = no fog), b = gloss on upward facing surfaces, a = 0.5 on shiny blocks.

#ifdef PARALLAX
// 3D blocks (relief mapping): the texture's brightness, compared with its surroundings, is a height map, and the lookup is shifted along the line of sight
// until it meets the surface. Two parts: a search with PARALLAX_QUALITY layers, then a few halvings between the last two layers, so the hit lies where
// the surface really is and the layers do not show as steps.
// Height of the texture at p: 0.5 = as bright as the tile around it (lAvg), brighter = higher. (The mean makes dark and bright textures work alike.)
float parallaxDepth(vec2 p, float lAvg) {
    float h = clamp(0.5 + (zLuma(texture2D(texture, p).rgb) - lAvg) * 2.2, 0.0, 1.0);
    return 1.0 - h;                                                    // depth below the top of the block: 0 = at the top, 1 = deepest
}

// Returns the displaced texture coordinate. depthHit: how deep the hit is (0 = at the top .. 1), selfShadow: 1 = lit, 0 = in the shadow of the raised parts.
vec2 parallaxUV(vec2 uv, vec3 feet, vec3 wN, vec3 Lw, out float depthHit, out float selfShadow) {
    depthHit = 0.0;
    selfShadow = 1.0;
    float fade = 1.0;                                                  // always 3D: no distance cutoff, no fade with distance
    mat3 TBN = zCotangentFrame(wN, feet, uv);
    vec3 V = normalize(-feet);
    vec3 vTS = vec3(dot(V, TBN[0]), dot(V, TBN[1]), dot(V, TBN[2]));
    // No cutoff when looking along the surface: the shift below is already capped at max(vTS.z, 0.25), so the depth cannot smear.
    vec2 tileSize = max(tileHalf * 2.0, vec2(1.0e-5));
    vec2 lo = tileMid - tileHalf + 0.0004;
    vec2 hi = tileMid + tileHalf - 0.0004;
    float lAvg = zLuma(texture2D(texture, uv, 3.5).rgb);               // brightness of the tile around the pixel
    float depthScale = PARALLAX_DEPTH * 0.20 * fade;                   // of a tile, at a straight look, from the top to the deepest layer
    vec2 total = (vTS.xy / max(vTS.z, 0.25)) * tileSize * depthScale;  // shift of the lookup from the top to the deepest layer (at most 4 times the straight-look shift)

    // 1. search: go down layer by layer until the layer is below the surface
    float layerStep = 1.0 / float(PARALLAX_QUALITY);
    float layer = 0.0;
    float prevLayer = 0.0;
    vec2 cur = uv;
    vec2 prev = uv;
    float surf = parallaxDepth(cur, lAvg);
    for (int i = 0; i < 48; i++) {
        if (i >= PARALLAX_QUALITY) break;
        if (layer >= surf) break;
        prev = cur;
        prevLayer = layer;
        layer += layerStep;
        cur = clamp(uv - total * layer, lo, hi);
        surf = parallaxDepth(cur, lAvg);
    }
    // 2. refine: halve the distance between the last layer above and the first below the surface
    for (int j = 0; j < 4; j++) {
        vec2 m = 0.5 * (prev + cur);
        float mL = 0.5 * (prevLayer + layer);
        if (mL >= parallaxDepth(m, lAvg)) { cur = m; layer = mL; }
        else { prev = m; prevLayer = mL; }
    }
    depthHit = layer * fade;

#ifdef PARALLAX_SHADOW
    // 3. shadow: from the hit towards the sun, up to the top of the block; a raised part on the way throws its shadow here
    vec3 lTS = vec3(dot(Lw, TBN[0]), dot(Lw, TBN[1]), dot(Lw, TBN[2]));
    if (lTS.z > 0.05 && layer > 0.02) {
        vec2 toSun = (lTS.xy / lTS.z) * tileSize * depthScale;         // shift of the lookup per unit of height
        float occ = 0.0;
        for (int k = 1; k <= 5; k++) {
            float f = float(k) / 5.0;
            float rayLayer = layer * (1.0 - f);                        // the ray climbs: its depth falls from the hit to the top
            vec2 pk = clamp(cur + toSun * (layer * f), lo, hi);
            occ = max(occ, rayLayer - parallaxDepth(pk, lAvg));        // > 0: the surface is above the ray there
        }
        selfShadow = 1.0 - smoothstep(0.0, 0.18, occ) * fade;
    }
#endif
    return cur;
}
#endif

void main() {
    vec3 N = normalize(viewNormal);
    vec3 wN = mat3(gbufferModelViewInverse) * N;                       // world space normal
    vec3 Lw = normalize(mat3(gbufferModelViewInverse) * shadowLightPosition);   // world space direction to the sun / moon
    vec3 world = feetPos + cameraPosition;
    float t = frameTimeCounter;

    float isPlant = zIsId(blockId, 10002.0) + zIsId(blockId, 10004.0) + zIsId(blockId, 10005.0);
    float isLeaf = zIsId(blockId, 10001.0);

    vec2 uv = texcoord;
    float pomDepth = 0.0;                                              // how deep the pixel lies in a 3D block (0 = at the top)
    float pomShadow = 1.0;                                             // 1 = lit, 0 = in the shadow of the raised parts of a 3D block
#ifdef PARALLAX
    // not for plants and leaves (flat sprites), lava (its look does not use the texture) and flames
    if (isPlant + isLeaf + zIsId(blockId, 10007.0) + zIsId(blockId, 10022.0) < 0.5) uv = parallaxUV(uv, feetPos, wN, Lw, pomDepth, pomShadow);
#endif

    vec4 tex = texture2D(texture, uv, ZEN_TEX_BIAS);
#ifdef ZEN_GEOM
    if (fBlade >= 1.5) {
        // A star that rose from an End portal (fBlade - 2 = its life, texcoord = the corner of its square, glcolor = colour and a random number
        // in its alpha, lmcoord.y = sky light). The shape (star, dot or shard) is in spark_frag.glsl; outside of it the pixel is not drawn.
        float lx = lmcoord.x;
        int fxType = int(floor(lx));                                  // lmcoord.x = type + 0.25 + 0.5 * age
        float fxAge = clamp((lx - floor(lx) - 0.25) * 2.0, 0.0, 1.0);
        vec4 sp = zEndFxLook(fxType, texcoord, fBlade - 2.0, fxAge, glcolor.a, glcolor.rgb, frameTimeCounter, gl_FragCoord.xy);
        if (sp.a < 0.5) discard;
        gl_FragData[0] = vec4(sp.rgb * END_PORTAL_EMIT_GLOW, 1.0);
        gl_FragData[1] = vec4(lmcoord.y, 1.0, 0.0, 0.0);
        return;
    }
    bool isBlade = fBlade >= 0.0;
    if (isBlade) tex = vec4(vec3(mix(0.40, 1.0, fBlade)), 1.0);       // a blade: the biome colour, dark at the root and bright at the tip
#else
    const bool isBlade = false;
#endif
    vec4 color = tex * glcolor;
#if LAVA_LOOK > 0
    // Lava (block ID 10007): molten look made from the world position instead of the game's texture.
    if (zIsId(blockId, 10007.0) > 0.5) {
        color.rgb = zLavaLook(world, wN, tex.rgb, t) * glcolor.rgb;
        tex.rgb = color.rgb;
    }
#endif
#ifdef LIGHT_BLOCK_LOOK
    // Light blocks that look alive: the flame of torches, lanterns, campfires and candles (ID 10022), the glow of lamps (ID 10011).
    if (zIsId(blockId, 10022.0) > 0.5) {
        color.rgb = zFlameLook(tex.rgb, world, t) * glcolor.rgb;
        tex.rgb = color.rgb;
    } else if (zIsId(blockId, 10011.0) > 0.5) {
        color.rgb = zLampLook(tex.rgb, world, wN, t) * glcolor.rgb;
        tex.rgb = color.rgb;
    }
#endif
    float lum = zLuma(tex.rgb);

    // Pixel relief / resource pack normal map: tilt the shading normal. (Derivatives: before any discard.)
    vec3 Nb = wN;
    float pbrGloss = 0.0;
    float pbrEmission = 0.0;
    if (isPlant + isLeaf < 0.5 && ZEN_RELIEF > 0.001) {
        Nb = zBumpNormal(wN, feetPos, lum, 0.12 * ZEN_RELIEF);
    }
#ifdef RESOURCE_PACK_PBR
    {
        vec4 nrm = texture2D(normals, uv);
        vec4 spc = texture2D(specular, uv);
        if (PBR_FORMAT == 0 || spc.r + spc.g + spc.b > 0.01) {
            vec3 nt = vec3(nrm.rg * 2.0 - 1.0, 0.0);
            nt.z = sqrt(max(1.0 - dot(nt.xy, nt.xy), 0.0));
            mat3 TBN = zCotangentFrame(wN, feetPos, uv);
            Nb = normalize(TBN * nt);
            pbrGloss = spc.r * spc.r;
            pbrEmission = (spc.a < 0.996) ? spc.a * 1.0039 : 0.0;
        }
    }
#endif

    if (color.a < 0.1) discard;

    // Vanilla light map + sun shadows + cloud shadows.
    vec3 light = pixelLight(lmcoord, viewNormal, feetPos);
    vec3 lit = color.rgb * light;

    // Pixel relief shading: bumps that face the sun are brighter, the others darker.
    float bump = clamp(dot(Nb, Lw) - dot(wN, Lw), -0.4, 0.4);
    lit *= 1.0 + bump * 0.6 * mix(0.35, 1.0, zSunVis);

    float sunStrength = sunShadowStrength(sunAngle, rainStrength);
    vec3 V = normalize(feetPos);                                       // world space, from the eye to this pixel
#ifdef PARALLAX
    // 3D blocks: deep gaps are darker, and the sun does not reach into them behind the raised parts.
    lit *= 1.0 - PARALLAX_AO * 0.6 * pomDepth;
    lit *= 1.0 - (1.0 - pomShadow) * 0.55 * zSunVis * sunStrength * smoothstep(0.0, 0.3, dot(wN, Lw));
#endif

    // Wet band along the shore: stone and sand just above the waterline are dark.
    float damp = zDampness(blockId, world.y, lmcoord.y);
    lit *= mix(1.0, 0.72, damp);

    // Back-lit leaves and plants glow where the sun shines through them.
    {
        float back = pow(max(dot(V, Lw), 0.0), 2.0);
        lit += color.rgb * (isLeaf + isPlant) * back * zSunVis * sunStrength * SUBSURFACE_STRENGTH * 0.55 * vec3(1.0, 0.95, 0.6);
    }

#ifdef GRASS_3D
    if (isPlant > 0.5 && !isBlade) {
        vec2 tileSize = max(tileHalf * 2.0, vec2(1.0e-5));
        vec2 rel = (uv - (tileMid - tileHalf)) / tileSize;
        float v = clamp(1.0 - rel.y, 0.0, 1.0);
        float hFrac = v * (1.0 - zIsId(blockId, 10004.0) * 0.5 - zIsId(blockId, 10005.0) * 0.5)
                    + zIsId(blockId, 10005.0) * 0.5;
        float rangeF = 1.0 - smoothstep(0.6 * GRASS_RANGE, GRASS_RANGE, length(feetPos));
        lit = mix(lit, zGrassShade(lit, hFrac, rel.x), rangeF);
    }
#endif

    // Snow: upward facing surfaces turn white while it snows (only where the game says this biome has snow).
    float upF = smoothstep(0.85, 0.98, wN.y);
    float exposed = smoothstep(0.7, 0.95, lmcoord.y);
    float snowCover = 0.0;
#if defined(SNOW_COVER) && defined(PPT_SNOW)
    if (biome_precipitation == PPT_SNOW) {
        float sn = zNoise2(world.xz * 0.9);
        snowCover = smoothstep(0.30, 0.50, wetness * 1.2 + (sn - 0.5) * 0.5) * upF * exposed * (1.0 - isPlant);
        lit = mix(lit, vec3(0.90, 0.93, 1.00) * light, snowCover);
#ifdef SNOW_SPARKLE
        float sp = step(0.985, zHash21(floor(world.xz * 14.0) + floor(t * 3.0)));
        lit += vec3(1.0) * sp * snowCover * zSunVis * 0.6 * SPARKLE_GLOW;
#endif
    }
#endif

    // Glowing blocks ignore the light level.
    float emi = zEmission(blockId, lum);
    emi = max(emi, pbrEmission);
    float emiMul = GLOW_BLOCK_BRIGHTNESS;
#ifdef LAVA_PULSE
    emiMul *= 1.0 + 0.10 * zIsId(blockId, 10007.0) * sin(t * 1.7 + world.x * 0.3 + world.z * 0.4);
#endif
    emiMul *= mix(1.0, LAVA_GLOW, zIsId(blockId, 10007.0));
    lit = mix(lit, color.rgb * emiMul, emi);

    // Gloss: material table, damp stone, wet ground in rain, puddles.
    float rainB = zRainBreaks(t);
    float wet = wetness * rainB * exposed;
    float puddle = 0.0;
#ifdef PUDDLES
    {
        float pn = zFbm2(world.xz * 0.30, 3);
        puddle = smoothstep(0.50, 0.58, pn) * smoothstep(0.30, 0.70, wetness * rainB) * upF * exposed;
        lit *= mix(1.0, 0.72, puddle);
    }
#endif
    float gloss = 0.0;
#ifdef SHINY_SURFACES
    gloss = zMaterialGloss(blockId);
    gloss = max(gloss, pbrGloss * MATERIAL_GLOSS);
    gloss = max(gloss, damp * 0.45);
    gloss = max(gloss, wet * 0.30 * WET_SHEEN);
    gloss = max(gloss, puddle);
#ifdef END_SKY_REFLECTIONS
    gloss = max(gloss, 0.45 * zIsId(blockId, 10019.0) * END_GLOSS);
#endif
    gloss = clamp(gloss, 0.0, 1.0) * (1.0 - snowCover);
#endif

#ifdef SHINY_SURFACES
    if (gloss > 0.02) {
        float fres = 0.04 + 0.96 * pow(1.0 - clamp(dot(-V, Nb), 0.0, 1.0), 5.0);
        vec3 R = reflect(V, Nb);
        vec3 skyRef = mix(zDimFogColor(gl_Fog.color.rgb), skyColor, clamp(R.y * 1.6 + 0.2, 0.0, 1.0));
#ifdef END_SKY_REFLECTIONS
        skyRef = mix(skyRef, vec3(0.20, 0.10, 0.34) * (0.7 + 0.3 * R.y), zIsId(blockId, 10019.0));
#endif
        float skyAmt = 1.0;
#ifdef ACCURATE_REFLECTION_BRIGHTNESS
        skyAmt = smoothstep(0.1, 0.9, lmcoord.y);
#endif
        float refAmt = clamp((0.12 + fres) * gloss, 0.0, 1.0) * BLOCK_REFLECTION_STRENGTH;
        lit = mix(lit, skyRef * skyAmt, clamp(refAmt * 0.45, 0.0, 1.0));
        // sun glint
        float spec = pow(max(dot(R, Lw), 0.0), mix(30.0, 260.0, gloss)) * zSunVis * sunStrength;
        lit += vec3(1.0, 0.92, 0.78) * min(spec * gloss * 0.9 * SPARKLE_GLOW, 1.5);
#if BLOCK_LIGHT_REFLECTIONS >= 1
        // warm glints from nearby block light
        float reach = 1.0 - smoothstep(0.5 * LIGHT_REFLECTION_REACH, LIGHT_REFLECTION_REACH, length(feetPos));
        lit += vec3(1.0, 0.62, 0.30) * smoothstep(0.5, 1.0, lmcoord.x) * (0.25 + fres) * gloss * LIGHT_REFLECTION_STRENGTH * 0.25 * reach;
#endif
    }
#endif

#if defined(ZEN_BLOCK_ENTITY) && END_PORTAL_LOOK > 0
    // End portal and End gateway (block entity, ID 10021): drawn as a window into deep space.
    if (blockEntityId == 10021) lit = zEndPortalLook(feetPos, feetPos + cameraPosition, frameTimeCounter);
#endif

    // Vanilla fog.
    float fog = zNoLavaFog(zDimFog(clamp((gl_Fog.end - gl_FogFragCoord) / max(gl_Fog.end - gl_Fog.start, 0.001), 0.0, 1.0)), isEyeInWater);
    color.rgb = mix(zDimFogColor(gl_Fog.color.rgb), lit, fog);

#if DEBUG_VIEW == 3
    color.rgb = vec3(zSunVis);
#elif DEBUG_VIEW == 4
    color.rgb = vec3(lmcoord, 0.0);
#endif

    float maskB = 0.0;
    float maskA = 0.0;
#ifdef ZEN_BLOCK_REFLECTIONS
    maskB = gloss * upF;
    maskA = (maskB > 0.03) ? 0.5 : 0.0;
#endif
    gl_FragData[0] = color;
    gl_FragData[1] = vec4(lmcoord.y, fog, maskB, maskA);
}
