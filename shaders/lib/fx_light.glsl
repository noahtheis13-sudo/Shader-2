// Zen240 - light effects of the final pass: volumetric light, sun rays, ambient occlusion, far shadows.
// Include after final_uniforms, common, fx_common, shadow.glsl.

// Position of the sun on the screen (0..1) and whether it is in front of the camera.
vec2 zSunScreen() {
    vec4 sp = gbufferProjection * vec4(sunPosition, 1.0);
    return sp.xy / sp.w * 0.5 + 0.5;
}

vec3 zSunColor() {
    vec3 sunW = normalize(mat3(gbufferModelViewInverse) * sunPosition);
    float lowSun = 1.0 - smoothstep(0.0, 0.45, abs(sunW.y));
    return mix(vec3(1.0, 0.95, 0.82), vec3(1.0, 0.55, 0.25), lowSun);
}

#ifdef ZEN_VOLUMETRIC
// Light beams: the view ray is followed through the shadow map; where the sun reaches, air scatters light towards the eye.
#if VOLUMETRIC_QUALITY == 0
#define ZEN_VL_STEPS 8
#elif VOLUMETRIC_QUALITY == 1
#define ZEN_VL_STEPS 12
#else
#define ZEN_VL_STEPS 20
#endif
vec3 applyVolumetric(vec3 c, vec3 feet, float dist) {
    float strength = sunShadowStrength(sunAngle, rainStrength);
    if (strength < 0.02) return c;
    vec3 sunW = normalize(mat3(gbufferModelViewInverse) * sunPosition);
    vec3 dirW = feet / max(length(feet), 0.001);
    float maxD = min(dist, shadowDistance * 0.85);
    // The shadow transform is affine (before the distortion), so the shadow space position can be interpolated along the ray.
    vec3 s0 = (shadowProjection * (shadowModelView * vec4(0.0, 0.0, 0.0, 1.0))).xyz;
    vec3 s1 = (shadowProjection * (shadowModelView * vec4(dirW * maxD, 1.0))).xyz;
    float jitter = zIGN(gl_FragCoord.xy, float(frameCounter));
    float lit = 0.0;
    for (int i = 0; i < ZEN_VL_STEPS; i++) {
        float u = (float(i) + jitter) / float(ZEN_VL_STEPS);
        vec3 sc = mix(s0, s1, u);
        sc.xy = sc.xy / shadowDistortFactor(sc.xy);
        sc.z *= SHADOW_DEPTH_SCALE;
        vec3 sp = sc * 0.5 + 0.5;
        float l = 1.0;
        if (sp.x > 0.0 && sp.x < 1.0 && sp.y > 0.0 && sp.y < 1.0) {
            l = step(sp.z - 0.0008 * SHADOW_DEPTH_SCALE, texture2D(shadowtex1, sp.xy).r);
        }
        lit += l;
    }
    lit /= float(ZEN_VL_STEPS);
    float cosS = dot(dirW, sunW);
    float phase = 0.30 + 0.70 * pow(max(cosS * 0.5 + 0.5, 0.0), 5.0);   // light scatters mostly forwards
    float scatter = (1.0 - exp(-maxD * 0.010 * VOLUMETRIC_DENSITY)) * lit * phase * strength;
    return c + zSunColor() * scatter * 0.55 * SHAFT_GLOW;
}
#endif

#ifdef SUN_RAYS
// Rays of light that fan out from the sun: every pixel looks towards the sun and collects the bright sky it sees on the way.
vec3 applySunRays(vec3 c, vec2 uv, vec2 sunUV) {
    if (sunPosition.z > 0.0) return c;                                   // the sun is behind the camera
    float sunUp = smoothstep(0.0, 0.2, zSunElevation()) * (1.0 - rainStrength);
    if (sunUp < 0.01) return c;
    vec2 aspect = vec2(viewWidth / viewHeight, 1.0);
    vec2 delta = sunUV - uv;
    float len = length(delta * aspect);
    if (len > 1.5) return c;
    float jit = zIGN(gl_FragCoord.xy, float(frameCounter));
    float acc = 0.0;
    for (int i = 0; i < 48; i++) {
        if (i >= SUN_RAY_QUALITY) break;
        vec2 p = uv + delta * ((float(i) + jit) / float(SUN_RAY_QUALITY)) * 0.92;
        if (p.x > 0.0 && p.x < 1.0 && p.y > 0.0 && p.y < 1.0 && texture2D(depthtex0, p).r > 0.999999) {
            acc += smoothstep(0.55, 1.0, zLuma(zScene(p)));
        }
    }
    acc /= float(SUN_RAY_QUALITY);
    // steady sun (SUN_STEADY): no wash of light right at the sun (the rays would add the bright sun and its halo to itself), and the rays fade out sooner
    float rayOld = exp(-len * 1.6) * 0.8;
    float rayNew = smoothstep(0.02, 0.14, len) * exp(-len * 2.4) * 0.55;
    return c + zSunColor() * acc * mix(rayOld, rayNew, SUN_STEADY) * sunUp * SHAFT_GLOW;
}
#endif

#ifdef AMBIENT_OCCLUSION
// Ambient occlusion from the depth buffer: nearby surfaces that are closer to the camera than this pixel darken it.
#if AO_QUALITY == 0
#define ZEN_AO_N 4
#elif AO_QUALITY == 1
#define ZEN_AO_N 8
#else
#define ZEN_AO_N 12
#endif
vec3 applyAO(vec3 c, vec2 uv, float depth) {
    float zc = zLinDepth(depth);
    float fadeD = 1.0 - smoothstep(30.0, 90.0, zc);
    if (fadeD <= 0.0) return c;
    float rpx = clamp(0.6 * gbufferProjection[1][1] * 0.5 * viewHeight / zc, 2.0, 24.0);
    float jit = zIGN(gl_FragCoord.xy, float(frameCounter)) * 6.2831853;
    float occ = 0.0;
    for (int i = 0; i < ZEN_AO_N; i++) {
        float fi = (float(i) + 0.5) / float(ZEN_AO_N);
        float ang = float(i) * 2.399963 + jit;                           // golden angle spiral
        vec2 off = vec2(cos(ang), sin(ang)) * rpx * sqrt(fi) / vec2(viewWidth, viewHeight);
        float zs = zLinDepth(texture2D(depthtex1, uv + off).r);
        float dz = zc - zs;
        occ += step(0.04, dz) * (1.0 - smoothstep(0.4, 1.6, dz));
    }
    float ao = 1.0 - occ / float(ZEN_AO_N) * 0.9 * AO_STRENGTH;
    return c * mix(1.0, clamp(ao, 0.0, 1.0), fadeD * 0.8);
}
#endif

#if defined(DISTANT_SHADOWS) && defined(SHADOWS)
// Terrain beyond the shadow map: a ray towards the sun through the depth buffer finds hills and mountains in the way.
vec3 applyDistantShadows(vec3 c, vec2 uv, vec3 viewPos) {
    float strength = sunShadowStrength(sunAngle, rainStrength);
    if (strength < 0.02) return c;
    float dist = length(viewPos);
    float fadeIn = smoothstep(shadowDistance * 0.75, shadowDistance * 1.05, dist);
    if (fadeIn <= 0.0) return c;
    vec3 L = normalize(shadowLightPosition);
    float stepLen = 2.0 + dist * 0.02;
    float jit = zIGN(gl_FragCoord.xy, float(frameCounter));
    vec3 p = viewPos + L * (stepLen * jit);
    float occ = 0.0;
    for (int i = 0; i < 32; i++) {
        if (i >= DISTANT_SHADOW_STEPS) break;
        p += L * stepLen;
        stepLen *= 1.18;
        if (p.z > -0.1) break;
        vec2 sp = zScreenPos(p);
        if (sp.x < 0.0 || sp.x > 1.0 || sp.y < 0.0 || sp.y > 1.0) break;
        float raw = texture2D(depthtex0, sp).r;
        if (raw < 0.56) continue;
        float sceneZ = zLinDepth(raw);
        float dz = -p.z - sceneZ;                                         // > 0: the ray is behind the visible surface
        if (dz > 0.15 && dz < 14.0) { occ = 1.0; break; }
    }
    return c * (1.0 - occ * fadeIn * strength * 0.38);
}
#endif
