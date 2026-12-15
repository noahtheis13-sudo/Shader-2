// Zen240 - entities fragment shader body. Shared by the Overworld (gbuffers_entities.fsh), the Nether (world-1/) and the End (world1/).

#include "/lib/settings.glsl"
#include "/lib/common.glsl"
#include "/lib/dim_game_fog.glsl"
#include "/lib/lava_fog.glsl"
#include "/lib/world_uniforms.glsl"
#include "/lib/shadow.glsl"
#include "/lib/clouds.glsl"
#include "/lib/lighting.glsl"
#include "/lib/material.glsl"
#include "/lib/end_crystal.glsl"
#include "/lib/projectile_fx.glsl"

uniform int entityId;

uniform sampler2D texture;
// The current hurt-flash / highlight tint (alpha 0 = no tint). Vanilla, not something this pack adds.
uniform vec4 entityColor;

varying vec2 texcoord;
varying vec2 lmcoord;
varying vec4 glcolor;
varying vec3 viewNormal;
varying vec3 feetPos;
varying float flat2D;
varying vec3 localPos;            // the position relative to the middle of the entity (view space), for the wind charge

// colortex1 is the reflection mask: mobs are not shiny and must not inherit the mask of what is behind them.

void main() {
    // Does the geometry carry texture coordinates at all? Lightning bolts and the rays of the Ender Dragon's death are drawn
    // from vertex colours only: every corner has the same (empty) texture coordinate, so it does not change over the face.
    // Derivatives: before any discard.
    vec2 uvStep = fwidth(texcoord);
    bool noUV = (uvStep.x + uvStep.y) < 2.0e-6;
    bool dragon = (entityId == 10002);
#ifdef INVIS_OUTLINE
    // An invisible entity that the game still draws (for spectators and team mates) is drawn as a ghost: vertex alpha about 0.15 (38 of 255).
    // Where the normal changes quickly from pixel to pixel there is an edge of the model. Derivatives: before any discard.
    float nDer = length(fwidth(viewNormal));
    bool ghost = !noUV && glcolor.a > 0.12 && glcolor.a < 0.18;
#endif

    vec4 tex = texture2D(texture, texcoord, ZEN_TEX_BIAS);
    vec4 color = tex * glcolor;

    // Ender Dragon, plain coloured geometry = the rays of light of its death (also lightning bolts anywhere). The game draws them
    // with no light and no texture, and with additive blending: the colour of the vertex is the light. Lit like a mob (the old
    // way) they came out dark or dull; with fog mixed in they turned violet. So: the vertex colour as it is, nothing else.
    if (noUV && (dragon || (lmcoord.x + lmcoord.y) < 0.2)) {
        if (glcolor.a < 0.004) discard;
        gl_FragData[0] = glcolor;
        gl_FragData[1] = vec4(0.0);
        gl_FragData[2] = vec4(0.0);
        return;
    }

    // Ender Dragon, death animation. The game draws the dragon once with a noise texture and keeps only the pixels whose
    // texture alpha is above the progress (the alpha of the vertex colour: 0 at the start, 1 at the end), then paints the real
    // texture over those pixels. The general rule below (alpha = texture x vertex alpha, discard below 0.1) turned this around:
    // at the start of the death nearly every pixel was thrown away and the dragon vanished. Here the game's own rule is used,
    // and the alpha that comes out is the plain texture alpha (that is what the game compares with the progress).
    if (dragon && glcolor.a < 0.999) {
        if (tex.a <= glcolor.a) discard;
        gl_FragData[0] = vec4(tex.rgb * glcolor.rgb, tex.a);
        gl_FragData[1] = vec4(0.0);
        gl_FragData[2] = vec4(0.0, 0.0, 0.0, 1.0);
        return;
    }

#if END_CRYSTAL_LOOK > 0
    // End Crystal: the pattern of the glass tilts the normal (facets) and two deeper layers of the glass are looked up with a
    // parallax shift. Derivatives and texture lookups: before the discard. (entityId is the same for the whole draw call.)
    vec3 crystalN = vec3(0.0, 1.0, 0.0);
    vec3 crystalDeep = vec3(0.0);
    if (entityId == 10003 && END_CRYSTAL_DEPTH > 0.001) {
        vec3 wNc0 = mat3(gbufferModelViewInverse) * normalize(viewNormal);
        crystalN = zBumpNormal(wNc0, feetPos, zLuma(tex.rgb), 0.16 * END_CRYSTAL_DEPTH);
        mat3 TBNc = zCotangentFrame(wNc0, feetPos, texcoord);
        vec3 Vc = normalize(-feetPos);
        vec3 vTSc = vec3(dot(Vc, TBNc[0]), dot(Vc, TBNc[1]), dot(Vc, TBNc[2]));
        vec2 offc = (vTSc.xy / max(vTSc.z, 0.25)) * vec2(0.125, 0.25);        // one face of the crystal's texture is 8 x 8 of 64 x 32 texels
        crystalDeep = zEndCrystalDeep(texture2D(texture, texcoord - offc * 0.10).rgb, texture2D(texture, texcoord - offc * 0.22).rgb);
    }
#endif

    // Pixel relief on mobs and items (Item Materials + 3D Item Relief). Derivatives: before the discard.
    float bump = 0.0;
#if defined(ITEM_MATERIALS) && defined(ITEM_RELIEF)
    if (ZEN_RELIEF > 0.001) {
        vec3 wN = mat3(gbufferModelViewInverse) * normalize(viewNormal);
        vec3 Lw = normalize(mat3(gbufferModelViewInverse) * shadowLightPosition);
        vec3 Nb = zBumpNormal(wN, feetPos, zLuma(tex.rgb), 0.12 * ZEN_RELIEF);
        bump = clamp(dot(Nb, Lw) - dot(wN, Lw), -0.4, 0.4);
    }
#endif
    if (color.a < 0.1) discard;

#ifdef MAP_MOD_COMPAT
    // Drawn with a flat projection: text or icons of a screen (for example the names on a map mod's world map), not the
    // world. Shown as the game draws them: no lighting, fog, shadows or entity mask.
    if (flat2D > 0.5) {
        gl_FragData[0] = color;
        gl_FragData[1] = vec4(0.0);
        gl_FragData[2] = vec4(0.0);
        return;
    }
#endif

#ifdef INVIS_OUTLINE
    // Ghost (invisible entity that is shown): a faint body and glowing white edges, from the creases between the parts of the model and from the
    // rim where a surface turns away from the eye. Without this the game's 15 % ghost is very hard to see.
    if (ghost) {
        vec3 wNg = mat3(gbufferModelViewInverse) * normalize(viewNormal);
        float rim = pow(1.0 - abs(dot(wNg, normalize(-feetPos))), 2.5);
        float crease = smoothstep(0.03, 0.25, nDer);
        float edge = clamp(max(rim, crease) * INVIS_OUTLINE_STRENGTH, 0.0, 1.0);
        vec3 gcol = mix(vec3(0.70, 0.78, 0.90) * (0.35 + 0.65 * zLuma(tex.rgb)), vec3(1.0) * (1.0 + 1.2 * INVIS_OUTLINE_STRENGTH), edge);
        float gfog = zNoLavaFog(zDimFog(clamp((gl_Fog.end - gl_FogFragCoord) / max(gl_Fog.end - gl_Fog.start, 0.001), 0.0, 1.0)), isEyeInWater);
        gcol = mix(zDimFogColor(gl_Fog.color.rgb), gcol, gfog);
        gl_FragData[0] = vec4(gcol, max(INVIS_BODY, edge));
        gl_FragData[1] = vec4(0.0);
        gl_FragData[2] = vec4(0.0, 0.0, 0.0, 1.0);
        return;
    }
#endif

    // Hurt flash / highlight tint, before lighting (matches vanilla: the tint itself still gets shaded).
    color.rgb = mix(color.rgb, entityColor.rgb, entityColor.a);

    // Vanilla light map, plus our sun shadows unless ENTITY_SHADOWS is off (a separate switch from the
    // terrain/water SHADOWS toggle, since lots of mobs sampling the shadow map costs more than terrain does).
#if defined(SHADOWS) && defined(ENTITY_SHADOWS)
#ifdef CREATURE_SELF_SHADOWS
    color.rgb *= pixelLightEx(lmcoord, viewNormal, feetPos, true, true);
#else
    color.rgb *= pixelLightEx(lmcoord, viewNormal, feetPos, false, true);
#endif
#elif !defined(FULLBRIGHT)
    color.rgb *= pixelLightEx(lmcoord, viewNormal, feetPos, true, false);
#endif
    color.rgb *= 1.0 + bump * 0.6 * mix(0.35, 1.0, zSunVis);
#ifdef EXPLOSION_FUSE_GLOW
    // The white flash of a primed TNT and of a swelling creeper (the game tints the entity white): it glows, so that bloom catches it.
    // The red flash of a hit has a low minimum channel and stays as it is.
    float fuse = entityColor.a * smoothstep(0.75, 0.95, min(entityColor.r, min(entityColor.g, entityColor.b)));
    color.rgb += vec3(1.0, 0.95, 0.85) * (fuse * EXPLOSION_FUSE_STRENGTH * 1.5);
#endif

#if END_CRYSTAL_LOOK > 0
    // End Crystal (entity ID 10003): the glass, the core and the beam to the dragon glow by themselves.
    if (entityId == 10003) {
        vec3 wNc = mat3(gbufferModelViewInverse) * normalize(viewNormal);
        color.rgb = zEndCrystalLook(tex.rgb, color.rgb, wNc, crystalN, normalize(feetPos), feetPos + cameraPosition, texcoord, frameTimeCounter, crystalDeep);
    }
#endif

#ifdef PEARL_FX
    // Ender pearl (entity ID 10004): glowing pulses, colours that shift between teal and violet, glints.
    if (entityId == 10004 && !noUV) color.rgb = zPearlLook(color.rgb, texcoord, frameTimeCounter);
#endif
#ifdef WIND_FX
    // Wind charge (entity ID 10005): bands of wind run around it, it glows.
    if (entityId == 10005) color.rgb = zWindChargeLook(color.rgb, localPos, frameTimeCounter);
#endif

    // Vanilla fog.
    float fog = zNoLavaFog(zDimFog(clamp((gl_Fog.end - gl_FogFragCoord) / max(gl_Fog.end - gl_Fog.start, 0.001), 0.0, 1.0)), isEyeInWater);
    color.rgb = mix(zDimFogColor(gl_Fog.color.rgb), color.rgb, fog);

    gl_FragData[0] = color;
    gl_FragData[1] = vec4(0.0);
    // Entity mask (colortex3). alpha: an entity (mob, player, item ...) covers this pixel; the Block Outlines use it to see
    // that the crosshair points at an entity and not at a block. rgb: dropped items write their colour at full brightness
    // (the brightest channel is 1, so the average over a few pixels says how much of the area is item) for the item
    // outlines; every other entity writes black, so that it hides the glow of an item behind it.
    vec4 itemMask = vec4(0.0, 0.0, 0.0, color.a);
#ifdef ITEM_OUTLINE
    if (entityId == 10001) {
        float top = max(color.r, max(color.g, color.b));
        itemMask.rgb = (top < 0.02) ? vec3(1.0) : color.rgb / top;
    }
#endif
    gl_FragData[2] = itemMask;
}
