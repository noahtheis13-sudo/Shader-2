#version 150

#define texture2D texture

#include "/lib/common.glsl"

uniform sampler2D colortex0;
uniform sampler2D depthtex0;
uniform float near;
uniform float far;
uniform vec3 fogColor;
uniform int isEyeInWater;
uniform float bloomThreshold;
uniform float noLavaFog;
uniform mat4 gbufferProjectionInverse;
uniform mat4 gbufferModelViewInverse;
uniform vec3 cameraPosition;
uniform vec3 sunPosition;
uniform float frameTimeCounter;
uniform int worldTime;
uniform int worldDay;
uniform float cloudEnabled;
uniform float cloudDensity;
uniform float skyEnabled;
uniform float portalEnabled;
uniform float fogEnd;
uniform float fogStart;
uniform float netherFogEnabled;
uniform float fogEnabled;
uniform float steamEnabled;
uniform float windEnabled;
uniform float windStrength;
uniform float lightFxEnabled;
uniform float lightGlowStrength;
uniform float lightFlicker;
uniform vec2 texelSize;
uniform float viewWidth;
uniform float viewHeight;

const float CLOUD_H = 192.0;

in vec2 texCoord;

layout(location = 0) out vec4 fragColor;
layout(location = 1) out vec4 brightPass;

void main() {
    vec3 scene = texture(colortex0, texCoord).rgb;

    bool inNether = isEyeInWater != 2 && fogColor.r > 0.12 && fogColor.r > fogColor.g * 3.0 && fogColor.r > fogColor.b * 3.0;

    if (noLavaFog > 0.5) {
        bool inLava = (isEyeInWater == 2) || (fogColor.r > 0.45 && fogColor.g < 0.35 && fogColor.b < 0.12);
        float depth = texture(depthtex0, texCoord).r;
        if (inLava && depth < 0.9999) {
            float d = linearizeDepth(depth, near, far);
            float f = clamp(d / 3.0, 0.0, 1.0);
            scene = clamp((scene - fogColor * f) / max(1.0 - f, 0.05), 0.0, 1.0);
        }
    }

    if (fogEnabled > 0.5 && !inNether && isEyeInWater != 2) {
        float fDepth = texture(depthtex0, texCoord).r;
        if (fDepth < 0.9999) {
            float dist = linearizeDepth(fDepth, near, far);
            float fEnd = fogEnd > 1.0 ? fogEnd : far;
            float fv = clamp((dist - fogStart) / max(fEnd - fogStart, 1.0), 0.0, 1.0);
            vec3 unfogged = clamp((scene - fogColor * fv) / max(1.0 - fv, 0.05), 0.0, 1.0);
            float density = 0.030;
            float f = 1.0 - exp(-pow(dist * density, 2.0));
            scene = mix(unfogged, fogColor, clamp(f, 0.0, 1.0));
        }
    }

    if (skyEnabled > 0.5 && !inNether) {
        float sDepth = texture(depthtex0, texCoord).r;
        if (sDepth >= 0.9999) {
            vec4 clip = vec4(texCoord * 2.0 - 1.0, 1.0, 1.0);
            vec4 vd4 = gbufferProjectionInverse * clip;
            vec3 rayDirW = normalize(mat3(gbufferModelViewInverse) * (vd4.xyz / vd4.w));
            vec3 sunDirW = normalize(mat3(gbufferModelViewInverse) * sunPosition);

            float isEnd = (fogColor.g < fogColor.r * 0.5 && fogColor.b > fogColor.r && dot(fogColor, fogColor) < 0.15) ? 1.0 : 0.0;

            float dayT = fract(float(worldTime) / 24000.0);
            float sunAng = dayT * 6.2831853;
            float tiltS = 0.41;
            vec3 sunDirC = normalize(vec3(cos(sunAng), sin(sunAng) * cos(tiltS), sin(sunAng) * sin(tiltS)));
            float moonAng = sunAng + 3.6415926;
            float tiltM = 0.9;
            vec3 moonDirC = normalize(vec3(cos(moonAng), sin(moonAng) * cos(tiltM), sin(moonAng) * sin(tiltM)));
            float dayF = smoothstep(-0.08, 0.25, sunDirC.y);

            vec3 sky;
            if (isEnd > 0.5) {
                float h01e = clamp(rayDirW.y, 0.0, 1.0);
                sky = mix(vec3(0.045, 0.015, 0.085), vec3(0.003, 0.0, 0.015), pow(h01e, 0.5));
                vec2 sp = rayDirW.xz / max(rayDirW.y, 0.03) * 12.0;
                float star = step(0.994, hash12(floor(sp * 20.0)));
                float twE = 0.5 + 0.5 * sin(frameTimeCounter * 2.2 + hash12(floor(sp * 20.0) + 3.0) * 6.2831853);
                sky += vec3(0.8, 0.8, 1.0) * star * twE * 0.9 * smoothstep(0.0, 0.15, rayDirW.y);
                sky += vec3(0.15, 0.05, 0.28) * fbm(rayDirW.xz / max(rayDirW.y, 0.1) * 3.0 + 3.7) * 0.35;
                sky += vec3(0.10, 0.16, 0.38) * fbm(rayDirW.xz / max(rayDirW.y, 0.08) * 1.4 + 31.7) * 0.5 * smoothstep(0.0, 0.3, rayDirW.y);
                sky = mix(sky, fogColor, smoothstep(0.0, -0.15, rayDirW.y));
            } else {
                float h01 = clamp(rayDirW.y, 0.0, 1.0);
                vec3 zen = mix(vec3(0.008, 0.012, 0.035), vec3(0.18, 0.42, 0.90), dayF);
                vec3 mid = mix(vec3(0.03, 0.04, 0.10), vec3(0.45, 0.62, 0.95), dayF);
                vec3 hor = mix(vec3(0.05, 0.06, 0.13), vec3(0.68, 0.79, 1.0), dayF);
                sky = mix(hor, mid, smoothstep(0.0, 0.22, h01));
                sky = mix(sky, zen, smoothstep(0.18, 0.85, h01));
                float sunset = exp(-abs(sunDirC.y) * 9.0);
                vec2 sunAz = normalize(vec2(sunDirC.x, sunDirC.z) + vec2(1e-4));
                vec2 rayAz = normalize(vec2(rayDirW.x, rayDirW.z) + vec2(1e-4));
                sky += vec3(1.0, 0.42, 0.14) * pow(max(dot(rayAz, sunAz), 0.0), 4.0) * sunset * 0.55;
                sky += vec3(1.0, 0.65, 0.30) * pow(max(dot(rayAz, sunAz), 0.0), 16.0) * sunset * 0.30;
                float sunD = max(dot(rayDirW, sunDirC), 0.0);
                vec3 sunCol = mix(vec3(1.0, 0.45, 0.2), vec3(1.0, 0.96, 0.88), clamp(sunDirC.y * 3.0, 0.0, 1.0));
                sky += sunCol * pow(sunD, 350.0) * 3.0 * dayF;
                sky += sunCol * pow(sunD, 6.0) * 0.35 * dayF;
                sky += vec3(1.0, 0.55, 0.25) * pow(sunD, 3.0) * exp(-abs(sunDirC.y) * 7.0) * 0.35;
                float moonD = max(dot(rayDirW, moonDirC), 0.0);
                float phase = fract((float(worldDay) - floor(float(worldDay) / 8.0) * 8.0) / 8.0);
                vec3 moonPerp = normalize(cross(moonDirC, vec3(0.0, 1.0, 0.0)) + vec3(0.001));
                float bite = dot(rayDirW, normalize(moonDirC + moonPerp * (phase * 2.0 - 1.0) * 0.85));
                float moonDisk = smoothstep(0.99930, 0.99965, moonD);
                float moonBite = smoothstep(0.99930, 0.99965, bite);
                sky += vec3(0.92, 0.95, 1.0) * (moonDisk - moonBite) * 1.6 * (1.0 - dayF * 0.7);
                sky += vec3(0.55, 0.65, 0.9) * pow(moonD, 5.0) * 0.10 * (1.0 - dayF * 0.7);
                vec2 starUV = rayDirW.xz / max(rayDirW.y, 0.05) * 24.0;
                float starN = step(0.9975, hash12(floor(starUV)));
                float tw = 0.55 + 0.45 * sin(frameTimeCounter * 3.0 + hash12(floor(starUV) + 7.0) * 6.2831853);
                sky += vec3(0.9, 0.95, 1.0) * starN * tw * (1.0 - dayF) * 0.9 * smoothstep(0.0, 0.2, rayDirW.y);
                float mw = fbm(rayDirW.xz / max(rayDirW.y, 0.06) * 1.6 + 11.3);
                sky += vec3(0.45, 0.55, 0.85) * smoothstep(0.52, 0.85, mw) * (1.0 - dayF) * 0.18 * smoothstep(0.0, 0.25, rayDirW.y);
                sky = mix(sky, fogColor, smoothstep(0.0, -0.2, rayDirW.y));
            }
            scene = sky;
        }
    }

    if (cloudEnabled > 0.5 && !inNether) {
        vec4 clip = vec4(texCoord * 2.0 - 1.0, 1.0, 1.0);
        vec4 vd4 = gbufferProjectionInverse * clip;
        vec3 rayDirW = normalize(mat3(gbufferModelViewInverse) * (vd4.xyz / vd4.w));
        if (rayDirW.y > 0.005) {
            float tC = (CLOUD_H - cameraPosition.y) / rayDirW.y;
            if (tC > 0.0) {
                float cDepth = texture(depthtex0, texCoord).r;
                float pixDist = linearizeDepth(cDepth, near, far);
                bool isCloudPix = cDepth >= 0.9999 || abs(pixDist - tC) < 3.0;
                if (isCloudPix) {
                    vec3 p = cameraPosition + rayDirW * tC;
                    vec2 cuv = p.xz * 0.045 + vec2(frameTimeCounter * 0.35, 0.0);
                    float n = fbm(cuv);
                    float n2 = fbm(cuv * 2.0 + 7.7);
                    float dens = smoothstep(0.45, 0.75, n * 0.75 + n2 * 0.35) * cloudDensity;
                    vec3 sunDirW = normalize(mat3(gbufferModelViewInverse) * sunPosition);
                    float selfSh = fbm(cuv + sunDirW.xz * 0.08);
                    vec3 cloudCol = vec3(1.0) * (0.55 + 0.45 * selfSh)
                                  + vec3(1.0, 0.85, 0.6) * pow(max(dot(rayDirW, sunDirW), 0.0), 8.0) * 0.5;
                    scene = mix(scene, cloudCol, clamp(dens, 0.0, 1.0));
                }
            }
        }
    }

    if (netherFogEnabled > 0.5 && inNether) {
        float nDepth = texture(depthtex0, texCoord).r;
        vec3 customFog = mix(vec3(0.16, 0.015, 0.02), vec3(0.38, 0.06, 0.03), hash12(floor(texCoord * vec2(viewWidth, viewHeight) * 0.25)));
        if (nDepth >= 0.9999) {
            scene = customFog;
        } else {
            float dist = linearizeDepth(nDepth, near, far);
            float fEnd = fogEnd > 1.0 ? fogEnd : 48.0;
            float f = clamp(dist / fEnd, 0.0, 1.0);
            scene += (customFog - fogColor) * f / max(1.0 - f, 0.08);
            float ember = pow(hash12(floor(texCoord * vec2(viewWidth, viewHeight)) + floor(frameTimeCounter * 6.0)), 30.0);
            scene += vec3(1.0, 0.35, 0.08) * ember * f * 0.6;
        }
    }

    if (steamEnabled > 0.5 && inNether) {
        float ownLava = smoothstep(0.45, 0.85, scene.r) * smoothstep(0.12, 0.3, scene.g) * (1.0 - smoothstep(0.04, 0.18, scene.b));
        float above = 0.0;
        for (int k = 1; k <= 6; k++) {
            vec3 up = texture(colortex0, texCoord + vec2(0.0, float(k)) * texelSize.y).rgb;
            float lm = smoothstep(0.45, 0.85, up.r) * smoothstep(0.12, 0.3, up.g) * (1.0 - smoothstep(0.04, 0.18, up.b));
            above = max(above, lm * (1.0 - float(k) / 7.0));
        }
        float steamZone = clamp(ownLava + above * 0.8, 0.0, 1.0);
        if (steamZone > 0.01) {
            vec2 suv = texCoord * vec2(viewWidth, viewHeight) * 0.02;
            suv.y -= frameTimeCounter * 0.25;
            float steam = fbm(suv * 3.0 + vec2(0.0, frameTimeCounter * 0.6));
            float alpha = steamZone * smoothstep(0.45, 0.75, steam) * 0.55;
            vec3 steamCol = vec3(0.42, 0.36, 0.33) * (0.6 + 0.6 * ownLava);
            scene = mix(scene, steamCol, clamp(alpha, 0.0, 1.0));
            scene += vec3(1.0, 0.5, 0.15) * steamZone * pow(steam, 3.0) * 0.15;
        }
    }

    if (portalEnabled > 0.5) {
        float lumP = dot(scene, vec3(0.2126, 0.7152, 0.0722));
        float purple = clamp(max(scene.r, scene.b) - scene.g, 0.0, 1.0);
        float netherMask = purple * smoothstep(0.2, 0.45, purple) * smoothstep(0.12, 0.3, lumP);
        float endDark = (1.0 - smoothstep(0.03, 0.2, lumP)) * step(0.02, scene.b);
        float endBright = smoothstep(0.45, 0.75, lumP) * clamp(scene.b - scene.r + 0.25, 0.0, 1.0);
        float endMask = clamp(endDark + endBright, 0.0, 1.0) * (1.0 - netherMask);

        float pt = frameTimeCounter * 2.0;
        if (netherMask > 0.001) {
            vec2 nOff = vec2(sin(dot(texCoord, vec2(34.0, 21.0)) + pt), cos(dot(texCoord, vec2(-27.0, 39.0)) - pt * 1.3)) * 0.004;
            vec3 nCol = texture(colortex0, texCoord + nOff).rgb;
            nCol = nCol * vec3(1.35, 0.55, 1.7) + vec3(0.06, 0.0, 0.14);
            nCol += vec3(0.7, 0.2, 1.0) * pow(hash12(floor(texCoord * vec2(viewWidth, viewHeight)) + floor(pt * 4.0)), 24.0) * 0.9;
            scene = mix(scene, nCol, netherMask);
        }
        if (endMask > 0.001) {
            vec2 eOff = vec2(sin(dot(texCoord, vec2(51.0, 37.0)) + pt * 1.2), cos(dot(texCoord, vec2(-43.0, 49.0)) - pt)) * 0.003;
            vec3 eCol = texture(colortex0, texCoord + eOff).rgb;
            float pulse = 0.5 + 0.5 * sin(dot(texCoord, vec2(90.0, 70.0)) * 3.0 + pt * 3.0);
            eCol = eCol * vec3(0.5, 1.25, 1.35) + vec3(0.04, 0.22, 0.28) * pulse;
            scene = mix(scene, eCol, endMask);
        }
    }

    if (windEnabled > 0.5) {
        float lumS = dot(scene, vec3(0.2126, 0.7152, 0.0722));
        float green = clamp(scene.g - max(scene.r, scene.b), 0.0, 1.0);
        float plantMask = green * smoothstep(0.05, 0.22, green) * smoothstep(0.03, 0.12, lumS);
        if (plantMask > 0.01) {
            float gust = 0.5 + 0.5 * sin(frameTimeCounter * 0.9) * sin(frameTimeCounter * 0.23 + 1.7);
            vec2 wOff = vec2(sin(frameTimeCounter * 2.2 + texCoord.y * 14.0 + texCoord.x * 5.0) * (0.0015 + 0.003 * gust) * windStrength, 0.0);
            scene = mix(scene, texture(colortex0, texCoord + wOff * plantMask).rgb, plantMask);
        }
    }

    float lum = dot(scene, vec3(0.2126, 0.7152, 0.0722));
    float threshold = optOr(bloomThreshold, 0.70);
    float weight = smoothstep(threshold, threshold + 0.5, lum);
    float warm = clamp(dot(scene, vec3(1.0, 0.5, 0.15)) - lum * 1.2, 0.0, 1.0);
    float cool = clamp(scene.b - max(scene.r, scene.g) + 0.15, 0.0, 1.0);
    weight = max(weight, warm * 0.8);
    weight = max(weight, cool * 0.9);

    vec3 bright = scene * weight;

    // Lichtblock-Effekte: farbiger Glow + Flackern fuer helle/emissive Pixel (Fackeln, Lampen, Seelaternen, ...)
    if (optOr(lightFxEnabled, 1.0) > 0.5) {
        float lMask = smoothstep(0.40, 0.85, lum);
        if (lMask > 0.01) {
            float rD = scene.r - max(scene.g, scene.b);
            float gD = scene.g - max(scene.r, scene.b);
            float bD = scene.b - max(scene.r, scene.g);
            vec3 glowCol;
            if (rD > 0.06 && rD >= gD && rD >= bD) {
                glowCol = (scene.b > 0.45 && scene.r > 0.6) ? vec3(1.0, 0.30, 0.75) : vec3(1.0, 0.52, 0.16); // magenta (Redstone/End) vs warm orange (Fackel/Feuer)
            } else if (bD > 0.06 && bD >= gD) {
                glowCol = vec3(0.45, 0.75, 1.0);   // Seelaterne / Prismarine: kuehl blau
            } else if (gD > 0.06) {
                glowCol = vec3(0.55, 1.0, 0.45);   // gruenlich
            } else {
                glowCol = vec3(1.0, 0.95, 0.80);   // Glowstone: warm neutral
            }
            float flick = 1.0;
            if (optOr(lightFlicker, 1.0) > 0.5 && rD > 0.06) {
                float h = hash12(floor(texCoord * vec2(viewWidth, viewHeight)) + floor(frameTimeCounter * 9.0) * 17.0);
                flick = 1.0 + (h - 0.5) * 0.55;
            }
            bright += glowCol * (lMask * optOr(lightGlowStrength, 1.0) * 0.55 * flick * max(lum, 0.35));
        }
    }

    fragColor = vec4(scene, 1.0);
    brightPass = vec4(bright, 1.0);
}
