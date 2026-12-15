// Zen240 - pixel lighting shared by gbuffers_terrain, gbuffers_water and gbuffers_entities:
// vanilla light map + held light + sun shadows (coloured, through leaves) + cloud shadows.
// Include after settings, common, world_uniforms, shadow and clouds.

uniform sampler2D lightmap;

// Sun visibility of the last pixelLight call (1 = in the sun, 0 = in shade). Read by the shine code and the debug views.
float zSunVis = 1.0;

// Everything shadow related only exists while SHADOWS is on. With shadows off no shader reads the
// shadow map any more, so Iris/OptiFine do not render the shadow pass at all.
#ifdef SHADOWS
uniform sampler2D shadowtex1;
#ifdef ZEN_COLORED_SHADOWS
uniform sampler2D shadowtex0;
#endif
#ifdef ZEN_SHADOW_COLOR
uniform sampler2D shadowcolor0;
#endif
uniform mat4 shadowModelView;
uniform mat4 shadowProjection;

// Returns 1.0 = fully lit, 0.0 = fully shadowed. tint: colour of the sun light that falls through glass / water / leaves.
float shadowVisibility(vec3 feet, vec3 worldNormal, float NdotL, out vec3 tint) {
    tint = vec3(1.0);
    // Faces turned away from the light are always in shade - no shadow map lookup needed.
    float facing = smoothstep(0.0, 0.12, NdotL);
    if (facing <= 0.0) return 0.0;

    // Shadow space position; the distortion factor tells us how big one shadow texel is here.
    vec4 sc = shadowProjection * (shadowModelView * vec4(feet, 1.0));
    float f = shadowDistortFactor(sc.xy);
    float texelWorld = (2.0 * shadowDistance / float(shadowMapResolution)) * f * f / (1.0 - SHADOW_DISTORT);

    // Normal offset against acne. The shadow transform is affine, so the offset can simply be
    // added in shadow space instead of transforming the position a second time.
    sc.xyz += mat3(shadowProjection) * (mat3(shadowModelView) * (worldNormal * (texelWorld * NORMAL_OFFSET)));
    sc.xy = sc.xy / shadowDistortFactor(sc.xy);
    sc.z *= SHADOW_DEPTH_SCALE;
    vec3 sp = sc.xyz * 0.5 + 0.5;

    // Fade out towards the edge of the shadow map / the shadow distance - and skip the lookups there.
    float edge = max(abs(sc.x), abs(sc.y));
    float fade = (1.0 - smoothstep(0.85, 1.0, edge)) * (1.0 - smoothstep(0.80, 1.0, length(feet) / shadowDistance));
    if (fade <= 0.0) return facing;

    float z = sp.z - SHADOW_BIAS * SHADOW_DEPTH_SCALE;
    float texel = SHADOW_SOFTNESS / float(shadowMapResolution);

#if SHADOW_FILTER == 0
    float vis = step(z, texture2D(shadowtex1, sp.xy).r);
#else
    mat2 rot = mat2(1.0, 0.0, 0.0, 1.0);
#if SHADOW_EDGE_QUALITY >= 1
    // the sample pattern is turned a different amount in every pixel: no visible grid
    float ang = zIGN(gl_FragCoord.xy, 0.0) * 6.2831853;
    rot = mat2(cos(ang), sin(ang), -sin(ang), cos(ang));
#endif
#define ZEN_SH(o) step(z, texture2D(shadowtex1, sp.xy + rot * (o)).r)
#if SHADOW_FILTER == 1
    float vis = ZEN_SH(vec2(0.0));
    vis += ZEN_SH(vec2( texel, 0.0));
    vis += ZEN_SH(vec2(-texel, 0.0));
    vis += ZEN_SH(vec2(0.0,  texel));
    vis += ZEN_SH(vec2(0.0, -texel));
#if SHADOW_EDGE_QUALITY == 2
    vis += ZEN_SH(vec2( texel,  texel) * 0.7071);
    vis += ZEN_SH(vec2(-texel,  texel) * 0.7071);
    vis += ZEN_SH(vec2( texel, -texel) * 0.7071);
    vis += ZEN_SH(vec2(-texel, -texel) * 0.7071);
    vis *= (1.0 / 9.0);
#else
    vis *= 0.2;
#endif
#else
    float vis = 0.0;
    for (int i = -1; i <= 1; i++) {
        for (int j = -1; j <= 1; j++) {
            vis += ZEN_SH(vec2(float(i), float(j)) * texel);
        }
    }
    vis *= (1.0 / 9.0);
#endif
#undef ZEN_SH
#endif

#ifdef LIGHT_THROUGH_LEAVES
    // The shadow colour map marks leaves (alpha 0.5): sun light shines through them, tinted green.
    if (vis < 0.99) {
        vec4 lc = texture2D(shadowcolor0, sp.xy);
        if (lc.a > 0.47 && lc.a < 0.53) {
            vec3 lt = lc.rgb / max(max(lc.r, max(lc.g, lc.b)), 0.05);
            tint *= mix(vec3(1.0), lt * 0.85 + 0.15, 0.85);
            vis = max(vis, 0.62);
        }
    }
#endif

#ifdef ZEN_COLORED_SHADOWS
    // Glass and water are in the full shadow map but not in the opaque one: the light is tinted, not blocked.
    if (vis > 0.01) {
        float d0 = texture2D(shadowtex0, sp.xy).r;
        if (d0 < z) {
            vec4 cc = texture2D(shadowcolor0, sp.xy);
            if (cc.a < 0.47) {
                float opa = clamp(cc.a / 0.45, 0.0, 1.0) * GLASS_SHADOW_OPACITY;
                tint *= mix(vec3(1.0), cc.rgb * 0.85, opa);
            }
        }
    }
#endif

    vis = mix(1.0, vis, fade);
    tint = mix(vec3(1.0), tint, fade);
    return min(vis, facing);
}
#endif

// The light that falls on one pixel (multiply it onto the texture colour).
// selfShade: faces that turn away from the sun are in shade (off for mobs when Creature Self-Shadows is off).
// sunOn: false = no sun / cloud shadows at all (water when Shadows On Water is off).
vec3 pixelLightEx(vec2 lmIn, vec3 viewNormal, vec3 feetPos, bool selfShade, bool sunOn) {
#ifdef FULLBRIGHT
    // Fullbright: everything is lit as if in full light - no dark caves, no shade. (The faces' own vertex
    // shading and ambient occlusion are not part of this, so blocks keep their shape.)
    zSunVis = 1.0;
    return vec3(1.0);
#else
    vec2 lm = lmIn;
    vec3 N = normalize(viewNormal);
    float t = frameTimeCounter;

#ifdef HELD_LIGHT
    // A light source in your hand: block light falls off one level per block, like a placed one.
    if (heldBlockLightValue > 0) {
        float lvl = max(float(heldBlockLightValue) - length(feetPos) * 0.9, 0.0) / 15.0;
        lm.x = max(lm.x, 0.03125 + lvl * 0.9375);
    }
#endif
#ifdef TORCH_FLICKER
    {
        vec3 wN = mat3(gbufferModelViewInverse) * N;
        float cell = zHash31(floor((feetPos + cameraPosition - wN * 0.02) / 3.0));
        lm.x *= 1.0 + 0.05 * smoothstep(0.35, 1.0, lm.x) * sin(t * (8.0 + 5.0 * cell) + cell * 40.0);
        lm.x = clamp(lm.x, 0.03125, 0.96875);
    }
#endif

    // Vanilla light map (block light + sky light).
    vec3 light = texture2D(lightmap, lm).rgb;

    // Block light: brightness and colour.
    float blockAmt = smoothstep(0.30, 1.0, lm.x) * (1.0 - 0.8 * lm.y);
    light *= 1.0 + (TORCH_BRIGHTNESS - 1.0) * blockAmt;
    light *= vec3(1.0) + vec3(0.10, -0.08, -0.28) * (TORCH_WARMTH - 1.0) * blockAmt;

    // Outdoor light: night, ambient, thunderstorm.
    float elev = sin(6.2831853 * sunAngle) * cos(radians(sunPathRotation));
    float night = 1.0 - smoothstep(-0.12, 0.10, elev);
    light *= max(1.0 + (NIGHT_BRIGHTNESS - 1.0) * night * lm.y * 0.8, 0.0);
    light *= max(1.0 + (AMBIENT_LIGHT - 1.0) * 0.35 * lm.y, 0.0);
    light *= max(1.0 - 0.30 * thunderStrength * THUNDER_DARKEN * lm.y, 0.0);

    // Caves: how dark the darkest places are.
    float dark = (1.0 - lm.x) * (1.0 - lm.y);
    dark *= dark;
    if (CAVE_BASE_LIGHT < 1.0) light *= mix(1.0, CAVE_BASE_LIGHT, dark);
    light = max(light, vec3(0.045, 0.050, 0.070) * max(CAVE_BASE_LIGHT - 1.0, 0.0) * dark);

    zSunVis = 1.0;
#if defined(SHADOWS) || defined(ZEN_CLOUD_SHADOWS)
    // No sun shadows at night, at low sun or in rain; and none where there is no sky light (caves, rooms).
    float strength = sunShadowStrength(sunAngle, rainStrength);
    if (sunOn && strength > 0.001 && lm.y > 0.05) {
        vec3 tint = vec3(1.0);
        float vis = 1.0;
#ifdef SHADOWS
        float NdotL = selfShade ? dot(N, normalize(shadowLightPosition)) : 1.0;
        vis = shadowVisibility(feetPos, mat3(gbufferModelViewInverse) * N, NdotL, tint);
#endif
#ifdef ZEN_CLOUD_SHADOWS
        vec3 sunW = normalize(mat3(gbufferModelViewInverse) * shadowLightPosition);
        vis *= cloudSunVisAt(feetPos + cameraPosition, sunW, t, rainStrength, length(feetPos));
#endif
        zSunVis = mix(1.0, vis, strength);
        // Fully lit pixels keep the plain vanilla light - only shaded ones need a second light map lookup.
        if (vis < 0.995 || tint.r + tint.g + tint.b < 2.99) {
            // Shaded areas: same vanilla light map, just with less sky light and a colour cast.
            vec3 shaded = texture2D(lightmap, vec2(lm.x, max(lm.y * (1.0 - SHADOW_STRENGTH), 0.03125))).rgb;
#if SHADOW_LOOK == 1
            shaded *= mix(vec3(1.0), vec3(0.93, 0.97, 1.04), lm.y);
#elif SHADOW_LOOK == 2
            shaded *= mix(vec3(1.0), vec3(1.04, 1.00, 0.93), lm.y);
#endif
            shaded = mix(shaded, vec3(dot(shaded, vec3(0.3333))), SHADE_DESAT * 0.4);
            shaded *= AMBIENT_LIGHT;
            light = mix(light, mix(shaded, light * tint, vis), strength);
        }
    }
#endif
    return light;
#endif
}

vec3 pixelLight(vec2 lmcoord, vec3 viewNormal, vec3 feetPos) {
    return pixelLightEx(lmcoord, viewNormal, feetPos, true, true);
}
