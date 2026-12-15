// Zen240 - final pass. Shared by the Overworld (final.fsh), the Nether (world-1/final.fsh) and the End (world1/final.fsh);
// the dimension files only define ZEN_NETHER or ZEN_END before including this.
//
// Order: distortions (heat, rain drops, water, glass) -> picture (with blur effects) -> water / reflections ->
// occlusion and far shadows -> air (fog, haze) -> light beams and rays -> bloom, glare, flare, sharpening -> colour grading.

#include "/lib/settings.glsl"
#include "/lib/common.glsl"
#include "/lib/shadow.glsl"
#include "/lib/final_uniforms.glsl"
#include "/lib/water.glsl"
#include "/lib/clouds.glsl"
#ifdef REALISTIC_SKY
#include "/lib/sky.glsl"
#endif
#include "/lib/fx_common.glsl"
#include "/lib/outline.glsl"
#include "/lib/fx_outline.glsl"
#include "/lib/fx_item.glsl"
#include "/lib/water_reflection.glsl"
#include "/lib/fx_atmo.glsl"
#include "/lib/fx_light.glsl"
#include "/lib/fx_post.glsl"
#include "/lib/contact_ripple.glsl"
#include "/lib/dim_game_fog.glsl"
#include "/lib/dim_fog.glsl"
#include "/lib/colorblind.glsl"

varying vec2 texcoord;

void main() {
    vec2 uv = texcoord;
    float depth0 = texture2D(depthtex0, uv).r;
    float depth1 = texture2D(depthtex1, uv).r;
    vec4 mask = texture2D(colortex1, uv);
    bool hand = depth0 < 0.56;                                   // held item / arm
    bool isSky = depth0 > 0.999999;                              // nothing drawn here: the far end of the view
    bool waterTop = mask.a > 0.75 && mask.b < 0.5 && !hand;
    bool glassPix = mask.a > 0.75 && mask.b > 0.5 && !hand;
    bool shiny = mask.a > 0.25 && mask.a < 0.75 && !hand && !isSky;
    bool inWater = isEyeInWater == 1;

    vec3 viewPos = zViewPos(uv, depth0);
    float dist = length(viewPos);
    vec3 feet = (gbufferModelViewInverse * vec4(viewPos, 1.0)).xyz;      // from the camera to this pixel, world orientation
    vec3 world = cameraPosition + feet;
    vec3 dirW = feet / max(length(feet), 0.001);
    float t = frameTimeCounter;

    // ---------------- 1. distortions: where is the picture looked up? ----------------
    vec2 uvS = uv;
    vec4 rainLens = vec4(0.0);                                        // rain on the lens: xy = look-up offset, z = highlight, w = dark rim
#ifdef ZEN_NETHER
    if (!hand) uvS += netherShimmerOffset(uv, world, dist);
#endif
#if defined(LENS_DROPLETS) && !defined(ZEN_NETHER) && !defined(ZEN_END)
    {
        // wet while it rains and for a while after (wetness), only with open sky above you, and only for rain (not snow)
        float amt = max(rainStrength * zRainBreaks(t), wetness * 0.35 * LENS_WET_AFTER) * smoothstep(0.4, 0.8, zEyeSky()) * LENS_DROPLETS_AMOUNT;
#ifdef PPT_SNOW
        if (biome_precipitation == PPT_SNOW) amt = 0.0;
#endif
        if (amt > 0.02 && !inWater) {
            rainLens = zRainLens(uv, viewWidth / viewHeight, min(amt, 1.3), t);
            uvS += rainLens.xy;
        }
    }
#endif
#ifdef UW_WOBBLE
    if (inWater) uvS += vec2(sin(uv.y * 18.0 + t * 1.3), cos(uv.x * 14.0 + t * 1.1)) * 0.0022;
#endif
    vec3 contactRip = vec3(0.0);                                      // rings from things that touch the water: xy = look-up offset, z = light
#ifdef WATER_CONTACT
    if (waterTop && !inWater) contactRip = zContactRipple(uv, dist, t);
#endif
    if (waterTop && !inWater) {
        // The picture seen through the waves is shifted - but only if the shifted spot is still water at a similar distance.
        vec2 uvR = uvS + waterRefractionOffset(world) + contactRip.xy;
        if (uvR.x > 0.002 && uvR.x < 0.998 && uvR.y > 0.002 && uvR.y < 0.998) {
            vec4 mR = texture2D(colortex1, uvR);
            float dR = texture2D(depthtex0, uvR).r;
            if (mR.a > 0.75 && mR.b < 0.5 && dR > 0.56 && abs(zLinDepth(dR) - zLinDepth(depth0)) < 0.15 * zLinDepth(depth0) + 0.5) uvS = uvR;
        }
    }
    if (glassPix) uvS += (mask.rg * 2.0 - 1.0) * 0.01;             // glass bends the view a little
    uvS = clamp(uvS, 0.001, 0.999);

    // ---------------- 2. the picture ----------------
#if defined(DOF) && defined(MOTION_BLUR)
    vec3 c = 0.5 * (zDepthOfField(uvS, depth0) + zMotionBlur(uvS, depth0, feet));
#elif defined(DOF)
    vec3 c = zDepthOfField(uvS, depth0);
#elif defined(MOTION_BLUR)
    vec3 c = zMotionBlur(uvS, depth0, feet);
#else
    vec3 c = zScene(uvS);
#endif

#if defined(ZEN_END) && defined(END_SKY_FIX) && defined(REALISTIC_SKY)
    // The End sky is drawn here once more, straight from the view direction: it is dark and starry no matter what the
    // game's own sky and fog colour are doing.
    if (isSky && !hand && !inWater) {
        float pixAng = 2.0 / (gbufferProjection[1][1] * viewHeight);      // angle of one pixel
#ifdef END_NEBULA
        float nebulaAmt = 1.0;
#else
        float nebulaAmt = 0.0;
#endif
        c = skyEnd(dirW, t, pixAng, STAR_DENSITY, nebulaAmt);
    }
#endif

#if !defined(ZEN_NETHER) && !defined(ZEN_END) && defined(SKY_SAFETY) && defined(REALISTIC_SKY)
    // Safety net: a sky pixel that is nearly black while the sun is up (a lit sky never is, even in rain) was not drawn by the sky pass.
    // It is drawn here from the view direction (without the clouds, which are costly). The check is cheap; the sky itself is only worked out for such a pixel.
    // Not below sea level: there the dark disc under the horizon is meant (deep caves, ravines).
    if (isSky && !hand && !inWater && zLuma(c) < 0.06 && zSunElevation() > 0.02 && (cameraPosition.y > 63.0 || dirW.y > 0.02)) {
        vec3 sunDirW = normalize(mat3(gbufferModelViewInverse) * sunPosition);
        float mpS = float(moonPhase);
        float moonLightS = 1.0 - min(mpS, 8.0 - mpS) / 4.0;
#ifdef MILKY_WAY
        float milkyS = 1.0;
#else
        float milkyS = 0.0;
#endif
        float pixS = 2.0 / (gbufferProjection[1][1] * viewHeight);
        c = skyOverworld(dirW, sunDirW, skyColor, fogColor, rainStrength, moonLightS, sunAngle, t, pixS, STAR_DENSITY, milkyS, wetness);
    }
#endif

    // ---------------- 3. water and reflections ----------------
    if (inWater) c = applyUnderwater(c, viewPos, world, isSky);
    if (waterTop && !inWater) {
        c = waterDepthEffects(c, uv, mask, depth0, depth1, viewPos, world);
#ifdef WATER_REFLECTION
        c = applyWaterReflection(c, mask, viewPos, world);
#endif
    }
#ifdef ZEN_BLOCK_REFLECTIONS
    if (shiny && !inWater) c = applyBlockReflection(c, mask, viewPos, world);
#endif

#ifdef WATER_CONTACT
    // the crests of the rings catch the light, the troughs are a little darker
    if (waterTop && !inWater) c = c * (1.0 + min(contactRip.z, 0.0) * 0.25) + vec3(0.80, 0.90, 1.00) * max(contactRip.z, 0.0) * (0.05 + 0.20 * zLuma(c));
#endif

    // ---------------- 4. occlusion and far shadows (solid surfaces only) ----------------
    bool solid = !isSky && !hand && !waterTop && !inWater;
#ifdef AMBIENT_OCCLUSION
    if (solid) c = applyAO(c, uv, depth0);
#endif
#ifdef EDGE_OUTLINE
    if (solid && !glassPix) c = applyEdgeOutline(c, uv, depth0, dist, world);
#endif
#if !defined(ZEN_NETHER) && !defined(ZEN_END)
#if defined(DISTANT_SHADOWS) && defined(SHADOWS)
    if (solid) c = applyDistantShadows(c, uv, viewPos);
#endif
    // ---------------- 5. the air ----------------
    c = applyAtmosphere(c, viewPos, feet, world, isSky);
#endif
#ifdef ZEN_FOG_ACTIVE
    c = applyDimensionFog(c, uv);
#endif
#if defined(ZEN_NETHER) || defined(ZEN_END)
    c = applyDimensionExtras(c, dirW, isSky ? 1.0e4 : dist);
    c = applyDimensionLift(c);
#endif

    // ---------------- 6. light beams, rays, glow ----------------
#if !defined(ZEN_NETHER) && !defined(ZEN_END)
#ifdef ZEN_VOLUMETRIC
    if (!inWater && !hand) c = applyVolumetric(c, feet, dist);
#endif
    vec2 sunUV = zSunScreen();
#ifdef SUN_RAYS
    if (!inWater && !hand) c = applySunRays(c, uv, sunUV);
#endif
    float sunVis = zSunVisibility(sunUV);
#endif
    vec3 raw = zScene(uv);
    c = zSharpen(c, raw, uv);
#ifdef BLOOM
    vec3 bloomAdd = zBloomColor(uv);
#if !defined(ZEN_NETHER) && !defined(ZEN_END)
    // steady sun: the bloom of the bright sky next to the sun would make the sun look bigger, so there it is toned down
    float nearSun = exp(-pow(length((uv - sunUV) * vec2(viewWidth / viewHeight, 1.0)) / 0.30, 2.0)) * ((sunPosition.z < 0.0) ? 1.0 : 0.0);
    bloomAdd *= 1.0 - 0.6 * SUN_STEADY * nearSun * step(0.999999, texture2D(depthtex0, uv).r);
#endif
    c += bloomAdd;
#endif
    if (DREAMY_GLOW > 0.001) {
        vec3 blur = texture2D(colortex0, uv, 4.5).rgb;
        c = mix(c, c + blur * 0.6, DREAMY_GLOW);
    }
#ifdef ITEM_OUTLINE
    c = applyItemOutline(c, uv, t);
#endif
#if !defined(ZEN_NETHER) && !defined(ZEN_END)
    c += zSunGlare(uv, sunUV, sunVis);
#ifdef LENS_FLARE
    c += zLensFlare(uv, sunUV, sunVis);
#endif
#endif

    // rain on the lens: the highlights and the dark rims of the drops, on top of the finished picture
    c = c * (1.0 - min(rainLens.w * 0.35 * LENS_RIM, 0.9)) + vec3(0.95, 0.97, 1.00) * rainLens.z * LENS_GLOSS * (0.12 + 0.35 * zLuma(c));

    // ---------------- 7. colour grading ----------------
#if defined(EYE_ADAPTATION) && !defined(ZEN_END)
    c *= mix(1.12, 1.0, smoothstep(0.1, 0.9, zEyeSky()));           // dark places look a little brighter (not in the End: it is bright already)
#endif
    c *= exp2(BRIGHTNESS * 1.2);
    c = zFilmLook(c);
    c = zVibrance(c);
    float luma = zLuma(c);
    c = mix(vec3(luma), c, SATURATION);
    c = clamp(c, 0.0, 1.0);
    c = mix(c, c * c * (3.0 - 2.0 * c), TONE_CURVE);
#ifdef VIGNETTE
    {
        vec2 asp = vec2(viewWidth / viewHeight, 1.0);
        c *= 1.0 - smoothstep(0.35, 1.05, length((uv - 0.5) * asp)) * VIGNETTE_STRENGTH * 1.2;
    }
#endif

#ifdef COLORBLIND_MODE
    c = colorblindCorrect(c);
#endif

    // ---------------- debug views ----------------
#if DEBUG_VIEW == 1
    c = vec3(pow(clamp(zLinDepth(depth0) / 200.0, 0.0, 1.0), 0.5));
#elif DEBUG_VIEW == 2
    c = vec3(mask.rg, mask.b) * ((mask.a > 0.01) ? 1.0 : 0.15);
#endif

    gl_FragColor = vec4(c, 1.0);
}
