// Zen240 - water and other translucent blocks (glass, Nether portal): fragment shader body. Shared by the Overworld, the Nether (world-1/) and the End (world1/).

#ifdef ZEN_GEOM
// The geometry shader (gbuffers_water.gsh) reads the vertex shader's names, so its outputs have other names: rename them here.
#define texcoord fTexcoord
#define lmcoord fLmcoord
#define glcolor fGlcolor
#define viewNormal fViewNormal
#define feetPos fFeetPos
#define waterFlag fWaterFlag
#define glassFlag fGlassFlag
#define portalFlag fPortalFlag
#endif
#include "/lib/settings.glsl"
#include "/lib/common.glsl"
#include "/lib/dim_game_fog.glsl"
#include "/lib/lava_fog.glsl"
#include "/lib/portal.glsl"
#include "/lib/spark_frag.glsl"
#include "/lib/world_uniforms.glsl"
#include "/lib/shadow.glsl"
#include "/lib/clouds.glsl"
#include "/lib/lighting.glsl"
#include "/lib/water.glsl"

uniform sampler2D texture;

varying vec2 texcoord;
varying vec2 lmcoord;
varying vec4 glcolor;
varying vec3 viewNormal;
varying vec3 feetPos;
varying float waterFlag;
varying float glassFlag;
varying float portalFlag;

// colortex0 = the picture, colortex1 = mask for the reflections / water effects (read in final.fsh).

// How clear the water is (alpha of the surface itself; the final pass adds the depth tint).
#if WATER_CLARITY == 0
const float WATER_ALPHA = 0.22;
#elif WATER_CLARITY == 1
const float WATER_ALPHA = 0.38;
#elif WATER_CLARITY == 2
const float WATER_ALPHA = 0.62;
#else
const float WATER_ALPHA = 0.88;
#endif

// Rings that spread where rain drops hit the water.
float zRipple(vec2 p, float t) {
    float sum = 0.0;
    for (int i = 0; i < 2; i++) {
        vec2 q = p * (1.3 + 0.7 * float(i)) + float(i) * 17.0;
        vec2 cell = floor(q);
        vec2 f = fract(q) - 0.5;
        float h = zHash21(cell);
        float ph = fract(t * (0.6 + 0.3 * h) + h * 7.0);
        float r = length(f);
        float ring = exp(-pow((r - ph * 0.5) / 0.045, 2.0)) * (1.0 - ph);
        sum += ring * step(0.4, zHash21(cell + 3.7));
    }
    return sum;
}

void main() {
    vec3 N = normalize(viewNormal);
    vec3 wN = mat3(gbufferModelViewInverse) * N;
    vec3 world = feetPos + cameraPosition;
    vec3 V = normalize(feetPos);
    float t = frameTimeCounter;
    bool isWater = waterFlag > 0.5;

    // Is this pixel on the (nearly) flat top surface of water? Flowing water up to about 40 degrees of slope counts.
    // The slope is measured from the screen-space change of the position, so it does not depend on vertex normals.
    vec3 slope = cross(dFdx(feetPos), dFdy(feetPos));
    float flatness = abs(slope.y) / max(length(slope), 1.0e-6);
    float waterTop = (isWater && flatness > 0.75) ? 1.0 : 0.0;

    vec4 tex = texture2D(texture, texcoord);
#ifdef ZEN_GEOM
    if (portalFlag > 1.5) {
        // An effect that flew out of a Nether portal (texcoord = the corner of its square, glcolor = colour and life, lmcoord = type and a random number, age).
        // The look of each type is in spark_frag.glsl.
        float lx = lmcoord.x;
        int fxType = int(floor(lx));                                  // lmcoord.x = type + 0.25 + 0.5 * a random number
        float fxRnd = (lx - floor(lx) - 0.25) * 2.0;
        vec4 sp = zNetherFxLook(fxType, texcoord, glcolor.a, lmcoord.y, fxRnd, glcolor.rgb, t);
        if (sp.a < 0.01) discard;
        gl_FragData[0] = vec4(sp.rgb * PORTAL_EMIT_GLOW, sp.a);
        gl_FragData[1] = vec4(0.0);                                   // alpha 0: the mask stays as it is
        return;
    }
#endif
    vec4 color = tex * glcolor;
    if (color.a < 0.1) discard;

#if PORTAL_LOOK > 0
    // Nether portal: flowing energy instead of the animated texture.
    vec2 portalP = zPortalPlane(world, wN);
    if (portalFlag > 0.5) color = zPortalLook(portalP, tex.rgb, t);
#endif

    float murk = 0.0;
    float biomeDirt = 0.0;            // how dirty the water of this biome is (swamp = 1)
    float biomeWarm = 0.335;          // 0 = frozen, 0.335 = plains, 1 = tropical
    float biomeHue = 1.0;             // how much the biome colours the water (dirty water gets the dirt look instead)
    if (isWater) {
#if defined(BIOME_WATER) || defined(CLARITY_BIOME)
        {
            vec2 bc = zBiomeWaterClass(glcolor.rgb);
            biomeWarm = bc.y;
            biomeHue = 1.0 - bc.x;
#ifdef BIOME_WATER
            biomeDirt = clamp(bc.x * BIOME_WATER_DIRT, 0.0, 1.0);
#else
            biomeDirt = bc.x;
#endif
        }
#endif
        // Body colour of the water.
#if WATER_COLOR != 1
#ifdef VANILLA_WATER_TEXTURE
        vec3 base = tex.rgb;
#else
        vec3 base = vec3(0.90 + 0.16 * zNoise2(world.xz * 1.3 + vec2(t * 0.15, t * 0.10)));
#endif
#if WATER_COLOR == 0
        vec3 preset = vec3(0.10, 0.34, 0.46);
#elif WATER_COLOR == 2
        vec3 preset = vec3(0.05, 0.55, 0.60);
#elif WATER_COLOR == 3
        vec3 preset = vec3(0.22, 0.34, 0.20);
#else
        vec3 preset = vec3(0.03, 0.14, 0.42);
#endif
#ifdef BIOME_WATER
        // Warm seas turn turquoise, cold and frozen water a steel blue; plains water stays as it was.
        preset *= pow(zBiomeTint(biomeWarm, vec3(0.70, 0.62, 1.10), vec3(0.60, 1.35, 1.12)), vec3(BIOME_WATER_STRENGTH * biomeHue));
#endif
        color.rgb = base * mix(glcolor.rgb, preset, 0.65);
        color.a = clamp(WATER_ALPHA / (0.6 + 0.4 * GLASSY_WATER), 0.05, 0.98);
#endif
#ifdef CLARITY_BIOME
        murk = biomeDirt;
        color.a = clamp(color.a * (1.0 + 0.8 * murk * BIOME_CLARITY_DIFF), 0.05, 0.98);
#endif
#ifdef BIOME_WATER
        // Dirty water (swamps): slow silt clouds, a green-brown cast, floating algae and more opacity. The final pass adds the murky depth (mask).
        if (biomeDirt > 0.003) {
            vec2 sp = world.xz + vec2(world.y * 0.6, world.y * 0.4);       // the height shifts the pattern, so it does not stretch on vertical faces
            float silt = 0.55 * zNoise2(sp * 0.30 + vec2(t * 0.020, -t * 0.015)) + 0.45 * zNoise2(sp * 1.10 - vec2(t * 0.030, t * 0.020));
            float algae = smoothstep(0.60, 0.78, zNoise2(sp * 3.1 + vec2(t * 0.045, t * 0.030)));
            vec3 mud = mix(vec3(0.13, 0.17, 0.07), vec3(0.22, 0.17, 0.09), smoothstep(0.35, 0.65, silt));
            color.rgb = mix(color.rgb, mud, biomeDirt * (0.42 + 0.30 * silt));
            color.rgb = mix(color.rgb, vec3(0.26, 0.36, 0.10), algae * biomeDirt * 0.40);
            color.a = clamp(color.a + biomeDirt * (0.20 + 0.16 * silt) + algae * biomeDirt * 0.10, 0.05, 0.98);
        }
#endif

#if RIVER_CURRENT > 0
        // Flowing water: streaks run downhill.
        if (waterTop < 0.5 && abs(wN.y) > 0.3) {
            vec3 sn = slope / max(length(slope), 1.0e-6);
            if (sn.y < 0.0) sn = -sn;
            vec2 dir = sn.xz / max(length(sn.xz), 1.0e-4);
            float s = 0.5 + 0.5 * sin(dot(world.xz, dir) * 6.0 - t * zSn(3.0 + 2.0 * float(RIVER_CURRENT)) + zNoise2(world.xz * 2.0) * 6.0);
            color.rgb += vec3(0.07, 0.09, 0.10) * s * float(RIVER_CURRENT);
        }
#endif

#ifdef REALISTIC_WATERFALLS
        // Falling water (a vertical face): white streaks that run down.
        if (abs(wN.y) < 0.25) {
            float across = dot(world.xz, vec2(abs(wN.z), abs(wN.x)));
            float arcOff = WATERFALL_ARC * 1.2 * sin(world.y * 0.45 + across * 0.3);
            float streak = smoothstep(0.35, 0.80, zNoise2(vec2(across * 3.5 + arcOff, world.y * 0.9 + t * 3.2)));
#if WATERFALL_LOOK == 0
            color.rgb += vec3(0.22) * streak;
            color.a = max(color.a, 0.55 + 0.25 * streak);
#elif WATERFALL_LOOK == 1
            color.rgb = mix(color.rgb, vec3(0.92, 0.96, 1.00), 0.35 + 0.45 * streak);
            color.a = 0.90;
#else
            color.rgb = mix(color.rgb, vec3(0.80, 0.88, 0.95), 0.40 + 0.30 * streak);
            color.a = max(color.a, 0.45 + 0.25 * streak);
#endif
        }
#endif

#ifdef RAIN_RIPPLES
        if (waterTop > 0.5) {
            float rp = zRainBreaks(t) * max(rainStrength, wetness * 0.4);
            float ring = zRipple(world.xz, t) * rp;
            color.rgb += vec3(0.20) * ring;
            color.a = min(color.a + 0.2 * ring, 1.0);
        }
#endif
    }

    // Vanilla light map (+ sun shadows, if the water should get them).
#ifdef SHADOWS_ON_WATER
    vec3 light = pixelLight(lmcoord, viewNormal, feetPos);
#else
    vec3 light = pixelLightEx(lmcoord, viewNormal, feetPos, true, glassFlag > 0.5);
#endif
#if PORTAL_LOOK > 0
    // the portal glows: it is hardly darkened by the light level
    color.rgb *= mix(light, vec3(1.0), portalFlag * 0.9);
#else
    color.rgb *= light;
#endif

#ifdef SUN_GLITTER
    // Sparkling sun glints on the waves.
    if (waterTop > 0.5) {
        vec3 wn = waterNormal(world.xz, t, wetness, thunderStrength);
        vec3 R = reflect(V, wn);
        vec3 sunW = normalize(mat3(gbufferModelViewInverse) * sunPosition);
        float dayF = smoothstep(-0.02, 0.18, sunW.y) * (1.0 - rainStrength);
        float c = max(dot(R, sunW), 0.0);
        float g = pow(c, 450.0) * 6.0 + pow(c, 60.0) * 0.25;
        g *= 0.6 + 0.8 * zNoise2(world.xz * 7.0 + vec2(t * 2.0, -t * 1.3));
        vec3 gl = vec3(1.0, 0.93, 0.80) * g * dayF * zSunVis * SUN_GLITTER_STRENGTH * SPARKLE_GLOW;
        color.rgb += gl;
        color.a = max(color.a, clamp(max(gl.r, max(gl.g, gl.b)), 0.0, 1.0));
    }
#endif

    // Vanilla fog.
    float fog = zNoLavaFog(zDimFog(clamp((gl_Fog.end - gl_FogFragCoord) / max(gl_Fog.end - gl_Fog.start, 0.001), 0.0, 1.0)), isEyeInWater);
    color.rgb = mix(zDimFogColor(gl_Fog.color.rgb), color.rgb, fog);

#if DEBUG_VIEW == 3
    color.rgb = vec3(zSunVis);
#endif
    gl_FragData[0] = color;

    // Mask for the final pass: r = sky light, g = how clear the air is (1 = no fog), b = the biome of the water (dirt and warmth packed
    // into one byte, below 0.5; see zBiomeWaterPack), a = 1 on the water surface. Glass (with Glass Refraction): rg = its normal, b = 1, a = 1.
    // Alpha 0 leaves the old mask value untouched (this pass is alpha blended).
#if defined(BIOME_WATER) || defined(CLARITY_BIOME)
    vec4 mask = vec4(lmcoord.y, fog, zBiomeWaterPack(biomeDirt, biomeWarm), waterTop);
#else
    vec4 mask = vec4(lmcoord.y, fog, 0.0, waterTop);
#endif
#ifdef GLASS_REFRACTION
    if (glassFlag > 0.5) mask = vec4(N.xy * 0.5 + 0.5, 1.0, 1.0);
#endif
#if PORTAL_LOOK > 0 && defined(PORTAL_DISTORT)
    // the picture behind the portal wobbles (the final pass shifts it by this vector, like behind glass)
    if (portalFlag > 0.5) mask = vec4(zPortalWobble(portalP, t) * 0.5 + 0.5, 1.0, 1.0);
#endif
    gl_FragData[1] = mask;
}
