// Zen240 - picture effects of the final pass: bloom, glare, lens flare, sharpening, lens droplets, depth of field,
// motion blur, colour grading. Include after final_uniforms, common, fx_common and fx_light.

// How much of the sun is not hidden behind terrain (0..1); fades out when the sun leaves the screen.
float zSunVisibility(vec2 sunUV) {
    if (sunPosition.z > 0.0) return 0.0;
    float v = 0.0;
    v += step(0.999999, texture2D(depthtex0, clamp(sunUV, 0.001, 0.999)).r);
    v += step(0.999999, texture2D(depthtex0, clamp(sunUV + vec2(0.012, 0.0), 0.001, 0.999)).r);
    v += step(0.999999, texture2D(depthtex0, clamp(sunUV - vec2(0.012, 0.0), 0.001, 0.999)).r);
    v += step(0.999999, texture2D(depthtex0, clamp(sunUV + vec2(0.0, 0.018), 0.001, 0.999)).r);
    v += step(0.999999, texture2D(depthtex0, clamp(sunUV - vec2(0.0, 0.018), 0.001, 0.999)).r);
    vec2 e = min(sunUV, 1.0 - sunUV);
    return v * 0.2 * smoothstep(-0.15, 0.05, min(e.x, e.y));
}

// ---------------- bloom ----------------
vec3 zBrightPart(vec3 s) {
#ifdef ZEN_END
    return s * smoothstep(0.90, 1.15, zLuma(s));          // End stone is very bright: only really bright things glow
#else
    return s * smoothstep(0.78, 1.05, zLuma(s));
#endif
}
vec3 zBloomTap(vec2 p, float lod) {
    return zBrightPart(texture2D(colortex0, p, lod).rgb);
}
// Soft glow from the mip maps of the picture: only the bright parts spill over.
vec3 zBloomColor(vec2 uv) {
    vec2 px = 1.0 / vec2(viewWidth, viewHeight);
    float glowL = GLOW_LIGHTS * mix(GLOW_LIGHTS_CAVES, 1.0, zEyeSky());
    vec3 b = zBloomTap(uv, 2.0) * 0.30;
    vec2 o3 = px * 8.0;
    b += (zBloomTap(uv + vec2(o3.x, 0.0), 3.5) + zBloomTap(uv - vec2(o3.x, 0.0), 3.5)
        + zBloomTap(uv + vec2(0.0, o3.y), 3.5) + zBloomTap(uv - vec2(0.0, o3.y), 3.5)) * 0.0625;
    vec2 o5 = px * 28.0;
    b += (zBloomTap(uv + vec2(o5.x, 0.0), 5.0) + zBloomTap(uv - vec2(o5.x, 0.0), 5.0)
        + zBloomTap(uv + vec2(0.0, o5.y), 5.0) + zBloomTap(uv - vec2(0.0, o5.y), 5.0)) * 0.0625 * glowL;
    b += zBloomTap(uv, 6.5) * 0.20 * glowL;
#ifdef ZEN_END
    b *= END_BLOOM;
#endif
    return b * BLOOM_STRENGTH * 0.9;
}

// ---------------- sun glare and lens flare ----------------
vec3 zSunGlare(vec2 uv, vec2 sunUV, float vis) {
    vec2 asp = vec2(viewWidth / viewHeight, 1.0);
    float r = length((uv - sunUV) * asp);
    float day = smoothstep(0.0, 0.2, zSunElevation()) * (1.0 - rainStrength);
    // steady sun (SUN_STEADY): a small soft glow right around the sun instead of a wide white halo that makes the sun look bigger; the setting mixes the two
    float wide = exp(-pow(r / 0.22, 2.0)) * 0.30 + exp(-r * 5.0) * 0.12;
    float tight = exp(-pow(r / 0.075, 2.0)) * 0.16 + exp(-r * 12.0) * 0.04;
    return zSunColor() * mix(wide, tight, SUN_STEADY) * vis * day * SUN_GLARE;
}

vec3 zLensFlare(vec2 uv, vec2 sunUV, float vis) {
    vec2 asp = vec2(viewWidth / viewHeight, 1.0);
    vec2 sv = (sunUV - 0.5) * asp;
    vec2 pv = (uv - 0.5) * asp;
    float fade = vis * (1.0 - smoothstep(0.55, 1.1, length(sv))) * smoothstep(0.0, 0.2, zSunElevation()) * (1.0 - rainStrength);
    if (fade <= 0.0) return vec3(0.0);
    vec3 f = vec3(0.0);
    // The ghosts lie on the line through the sun and the middle of the screen. With the sun in the middle they would all fall onto the sun and swallow it in
    // a big bright blob (the sun looked bigger and brighter when you looked at it), so they fade out when the sun comes near the middle.
    float ghostFade = smoothstep(0.10, 0.45, length(sv));
    // ghosts on the line through the sun and the middle of the screen
    f += vec3(0.90, 0.60, 0.35) * exp(-pow(length(pv + sv * 0.45) / 0.07, 2.0)) * 0.50 * ghostFade;
    f += vec3(0.40, 0.70, 1.00) * exp(-pow(length(pv + sv * 0.90) / 0.045, 2.0)) * 0.45 * ghostFade;
    f += vec3(0.50, 1.00, 0.60) * exp(-pow(length(pv + sv * 1.50) / 0.11, 2.0)) * 0.25 * ghostFade;
    f += vec3(1.00, 0.50, 0.50) * exp(-pow(length(pv - sv * 0.55) / 0.05, 2.0)) * 0.35 * ghostFade;
    // The ring around the sun makes it look bigger (it fades out with SUN_STEADY), and the streak gets fainter and shorter.
    float ringW = 1.0 - SUN_STEADY;
    f += vec3(1.00, 0.85, 0.70) * exp(-pow((length(pv - sv) - 0.16) / 0.015, 2.0)) * 0.35 * ringW;
    float streakOld = exp(-abs(pv.x - sv.x) * 2.5) * 0.40;
    float streakNew = exp(-abs(pv.x - sv.x) * 4.0) * 0.12;
    f += vec3(0.70, 0.80, 1.00) * exp(-pow((pv.y - sv.y) / 0.004, 2.0)) * mix(streakOld, streakNew, SUN_STEADY);
    return f * fade * LENS_FLARE_STRENGTH;
}

// ---------------- sharpening ----------------
vec3 zSharpen(vec3 c, vec3 raw, vec2 uv) {
#if SHARPENING > 0
    vec2 px = 1.0 / vec2(viewWidth, viewHeight);
    vec3 blur = (zScene(uv + vec2(px.x, 0.0)) + zScene(uv - vec2(px.x, 0.0)) + zScene(uv + vec2(0.0, px.y)) + zScene(uv - vec2(0.0, px.y))) * 0.25;
    float amt = (SHARPENING == 1) ? 0.25 : ((SHARPENING == 2) ? 0.45 : 0.80);
    return c + clamp(raw - blur, -0.2, 0.2) * amt;
#else
    return c;
#endif
}

// ---------------- rain drops on the lens ----------------
// zRainLens() is in rain_lens.glsl: drops that run down the screen with trails, drops that sit on it.
#include "/lib/rain_lens.glsl"

// ---------------- depth of field ----------------
#ifdef DOF
vec3 zDepthOfField(vec2 uv, float depth0) {
    vec3 c0 = zScene(uv);
    if (depth0 < 0.56) return c0;
    float focus = zLinDepth(centerDepthSmooth);
    float d = zLinDepth(depth0);
    float coc = clamp(abs(1.0 / d - 1.0 / focus) * focus * 0.45 * DOF_STRENGTH, 0.0, 1.0);
    if (coc < 0.02) return c0;
    float rad = coc * 0.012;
    float jit = zIGN(gl_FragCoord.xy, float(frameCounter)) * 6.2831853;
    vec3 sum = c0;
    float w = 1.0;
    for (int i = 0; i < 8; i++) {
        float a = float(i) * 2.399963 + jit;
        float r = sqrt((float(i) + 0.5) / 8.0) * rad;
        vec2 p = clamp(uv + vec2(cos(a) * viewHeight / viewWidth, sin(a)) * r, 0.002, 0.998);
        sum += zScene(p);
        w += 1.0;
    }
    return sum / w;
}
#endif

// ---------------- motion blur ----------------
#ifdef MOTION_BLUR
vec3 zMotionBlur(vec2 uv, float depth0, vec3 feet) {
    vec3 c0 = zScene(uv);
    if (depth0 < 0.56) return c0;
    vec3 prevFeet = feet + ((depth0 < 0.999999) ? (cameraPosition - previousCameraPosition) : vec3(0.0));
    vec4 pp = gbufferPreviousProjection * (gbufferPreviousModelView * vec4(prevFeet, 1.0));
    if (pp.w <= 0.0) return c0;
    // the blur length follows the speed, not the frame rate: about a sixtieth of a second of movement
    vec2 vel = (uv - (pp.xy / pp.w * 0.5 + 0.5)) * MOTION_BLUR_STRENGTH * 0.5 * clamp(0.0166 / max(frameTime, 0.001), 0.5, 6.0);
    float l = length(vel);
    if (l < 0.0005) return c0;
    if (l > 0.04) vel *= 0.04 / l;
    float jit = zIGN(gl_FragCoord.xy, float(frameCounter));
    vec3 sum = vec3(0.0);
    float n = (MOTION_BLUR_QUALITY == 0) ? 4.0 : ((MOTION_BLUR_QUALITY == 1) ? 8.0 : 12.0);
    for (int i = 0; i < 12; i++) {
        if (float(i) >= n) break;
        sum += zScene(clamp(uv + vel * ((float(i) + jit) / n - 0.5), 0.002, 0.998));
    }
    return sum / n;
}
#endif

// ---------------- colour grading ----------------
vec3 zFilmLook(vec3 c) {
    float l = zLuma(c);
#if FILM_LOOK == 1
    c = mix(vec3(l), c, 1.25);
    c = mix(c, c * c * (3.0 - 2.0 * c), 0.25);
#elif FILM_LOOK == 2
    // teal in the shadows, orange in the highlights, a little more contrast
    c *= mix(vec3(0.92, 1.00, 1.06), vec3(1.07, 1.00, 0.90), smoothstep(0.25, 0.75, l));
    c = mix(c, c * c * (3.0 - 2.0 * c), 0.20);
#elif FILM_LOOK == 3
    c *= vec3(1.06, 1.00, 0.90);
#elif FILM_LOOK == 4
    c *= vec3(0.92, 0.99, 1.08);
#elif FILM_LOOK == 5
    c = mix(c, vec3(l), 0.25);
    c = c * 0.88 + 0.07;
#elif FILM_LOOK == 6
    c = mix(vec3(l), vec3(l) * vec3(l) * (3.0 - 2.0 * vec3(l)), 0.35);
#endif
    return c;
}

// Boosts dull colours more than colours that are already strong.
vec3 zVibrance(vec3 c) {
    float l = zLuma(c);
    float sat = max(c.r, max(c.g, c.b)) - min(c.r, min(c.g, c.b));
    return mix(vec3(l), c, 1.0 + (VIBRANCE - 1.0) * (1.0 - sat) * 2.0);
}
