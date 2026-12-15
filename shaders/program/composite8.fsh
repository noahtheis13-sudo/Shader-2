#version 150

#define texture2D texture

#include "/lib/common.glsl"

uniform sampler2D colortex0;
uniform sampler2D colortex1;
uniform sampler2D colortex6;
uniform sampler2D colortex7;
uniform sampler2D depthtex0;
uniform sampler2D colortex3;
uniform vec2 texelSize;
uniform float near;
uniform float far;
uniform float outlineEnabled;
uniform float outlineStrength;
uniform float godraysEnabled;
uniform float godrayStrength;
uniform float dofEnabled;
uniform float dofStrength;
uniform float chromaStrength;
uniform float lensStrength;
uniform float viewWidth;
uniform float viewHeight;
uniform int frameCounter;
uniform float bloomStrength;
uniform float exposure;
uniform float saturation;
uniform float contrast;
uniform float vignetteAmount;
uniform float rtStrength;
uniform float aoStrength;
uniform float shadowFxEnabled;
uniform float shadowStrength;
uniform float sparkleAmount;
uniform float fullbright;
uniform bool isHurt;
uniform bool isOnFire;
uniform bool isInvisible;
uniform bool isWet;
uniform float potionFxEnabled;
uniform vec3 fogColor;
uniform float bossFxEnabled;
uniform mat4 gbufferModelViewInverse;
uniform float elytraFxEnabled;
uniform float parallaxEnabled;
uniform float parallaxStrength;
uniform float sharpenEnabled;
uniform float sharpenStrength;
uniform float dragonFxEnabled;
uniform float dragonGlowStrength;
uniform float enchantFxEnabled;
uniform float enchantStyle;
uniform float enchantStrength;

in vec2 texCoord;

layout(location = 0) out vec4 fragColor;

void main() {
    vec2 cuv = texCoord - 0.5;
    float r2 = dot(cuv, cuv);
    vec2 duv = cuv * (1.0 + 0.05 * lensStrength * r2) + 0.5;
    float ca = 0.0018 * chromaStrength;
    vec3 color;
    color.r = texture(colortex0, duv + cuv * ca).r;
    color.g = texture(colortex0, duv).g;
    color.b = texture(colortex0, duv - cuv * ca).b;
    if (parallaxEnabled > 0.5 && texture(depthtex0, texCoord).r < 0.9999) {
        float lumC = dot(color, vec3(0.2126, 0.7152, 0.0722));
        vec2 pOff = normalize(cuv + vec2(1e-4)) * (lumC - 0.5) * 0.004 * parallaxStrength;
        color.r = texture(colortex0, duv + pOff + cuv * ca).r;
        color.g = texture(colortex0, duv + pOff).g;
        color.b = texture(colortex0, duv + pOff - cuv * ca).b;
        float lumR = dot(texture(colortex0, duv + vec2(texelSize.x, 0.0)).rgb, vec3(0.2126, 0.7152, 0.0722));
        float lumL = dot(texture(colortex0, duv - vec2(texelSize.x, 0.0)).rgb, vec3(0.2126, 0.7152, 0.0722));
        float lumU = dot(texture(colortex0, duv + vec2(0.0, texelSize.y)).rgb, vec3(0.2126, 0.7152, 0.0722));
        float lumD = dot(texture(colortex0, duv - vec2(0.0, texelSize.y)).rgb, vec3(0.2126, 0.7152, 0.0722));
        float emb = (lumL - lumR) + (lumD - lumU);
        color += vec3(emb) * 0.22 * parallaxStrength;
    }

    if (sharpenEnabled > 0.5) {
        vec3 cN = texture(colortex0, duv + vec2(0.0, texelSize.y)).rgb;
        vec3 cS = texture(colortex0, duv - vec2(0.0, texelSize.y)).rgb;
        vec3 cE = texture(colortex0, duv + vec2(texelSize.x, 0.0)).rgb;
        vec3 cW = texture(colortex0, duv - vec2(texelSize.x, 0.0)).rgb;
        vec3 mn = min(min(cN, cS), min(cE, cW));
        vec3 mx = max(max(cN, cS), max(cE, cW));
        vec3 amp = clamp((color - (cN + cS + cE + cW) * 0.25) * sharpenStrength * 2.0, mn - color, mx - color);
        color = clamp(color + amp, 0.0, 1.0);
    }

    vec3 bloomCol = texture(colortex1, texCoord).rgb;
    vec4 rt = texture(colortex6, texCoord);

    if (dofEnabled > 0.5) {
        float ld = linearizeDepth(texture(depthtex0, texCoord).r, near, far);
        float focusD = linearizeDepth(texture(depthtex0, vec2(0.5, 0.5)).r, near, far);
        float coc = clamp(abs(ld - focusD) / 16.0, 0.0, 1.0) * dofStrength;
        if (coc > 0.01) {
            vec3 acc = vec3(0.0);
            for (int i = 0; i < 8; i++) {
                float a = float(i) * 2.399963;
                vec2 off = vec2(cos(a), sin(a)) * coc * texelSize * 6.0;
                acc += texture(colortex0, texCoord + off).rgb;
            }
            color = mix(color, acc / 8.0, clamp(coc * 1.2, 0.0, 1.0));
        }
    }

    color += bloomCol * bloomStrength;
    color += rt.rgb * rtStrength;
    color += texture(colortex7, texCoord).rgb * vec3(1.0, 0.92, 0.75);

    float fb = clamp(fullbright, 0.0, 1.0);
    color = pow(color, vec3(1.0 / (1.0 + fb * 2.0)));

    color *= optOr(exposure, 1.0);
    color = acesTonemap(color);

    float lum = dot(color, vec3(0.2126, 0.7152, 0.0722));
    color = mix(vec3(lum), color, optOr(saturation, 1.0));
    color = (color - 0.5) * optOr(contrast, 1.0) + 0.5;

    float aoW = aoStrength * (1.0 - fb);
    if (optOr(shadowFxEnabled, 1.0) > 0.5) {
        // schoenere Schatten: steilere AO-Kurve + kuehler Ambient-Tint + leicht angehoben (nie tiefschwarz)
        float shS = optOr(shadowStrength, 1.0);
        float shaped = pow(clamp(rt.a, 0.0, 1.0), 1.0 + 0.9 * shS);
        vec3 shadowTint = vec3(0.42, 0.52, 0.88);
        vec3 shadowed = color * shadowTint + vec3(0.010, 0.014, 0.032) * (0.5 + 0.5 * shS);
        color = mix(color, shadowed, clamp((1.0 - shaped) * aoW * 1.5, 0.0, 1.0));
    } else {
        color *= mix(1.0, rt.a, aoW);
    }

    float lumRt = dot(color, vec3(0.2126, 0.7152, 0.0722));
    float emask = smoothstep(0.72, 0.95, lumRt);
    float tw = hash12(texCoord * vec2(viewWidth, viewHeight) * 0.5 + float(frameCounter) * 0.7);
    float pulse = 0.8 + 0.2 * sin(float(frameCounter) * 0.15);
    color += vec3(1.0, 0.97, 0.9) * pow(tw, 10.0) * emask * sparkleAmount * pulse;

    if (outlineEnabled > 0.5) {
        float dC = texture(depthtex0, texCoord).r;
        vec3 nC = texture(colortex3, texCoord).rgb * 2.0 - 1.0;
        float edge = 0.0;
        if (dC < 0.9999) {
            for (int k = 0; k < 4; k++) {
                vec2 off = vec2(0.0);
                if (k == 0) off = vec2(texelSize.x, 0.0);
                if (k == 1) off = vec2(-texelSize.x, 0.0);
                if (k == 2) off = vec2(0.0, texelSize.y);
                if (k == 3) off = vec2(0.0, -texelSize.y);
                float dN = texture(depthtex0, texCoord + off).r;
                vec3 nN = texture(colortex3, texCoord + off).rgb * 2.0 - 1.0;
                float dd = abs(linearizeDepth(dC, near, far) - linearizeDepth(dN, near, far));
                float dn = 1.0 - dot(normalize(nC + vec3(0.001)), normalize(nN + vec3(0.001)));
                edge = max(edge, clamp(dd * 2.0, 0.0, 1.0) + clamp(dn * 2.0, 0.0, 1.0));
            }
        }
        vec3 outCol = isInvisible ? vec3(1.0, 1.0, 1.0) : vec3(0.02, 0.02, 0.03);
        float outS = outlineStrength * (isInvisible ? 1.5 : 1.0);
        color = mix(color, outCol, clamp(edge, 0.0, 1.0) * outS);
    }

    vec2 centered = texCoord - 0.5;
    color *= 1.0 - vignetteAmount * dot(centered, centered) * 1.6;

    if (potionFxEnabled > 0.5) {
        vec2 pd = texCoord - 0.5;
        float pdist = length(pd) * 1.4142;
        if (isHurt) {
            float hp = 0.5 + 0.5 * sin(frameTimeCounter * 12.0);
            color += vec3(0.55, 0.03, 0.03) * pow(pdist, 2.0) * hp * 0.5;
        }
        if (isOnFire) {
            float fl = hash12(floor(texCoord * vec2(viewWidth, viewHeight)) + floor(frameTimeCounter * 20.0));
            color += vec3(1.0, 0.42, 0.06) * pow(pdist, 3.0) * (0.3 + 0.4 * fl) * 0.6;
        }
        if (isWet) {
            color = mix(color, color * vec3(0.65, 0.85, 1.1) + vec3(0.015, 0.04, 0.07), 0.3);
        }
    }

    if (bossFxEnabled > 0.5) {
        bool inEnd = fogColor.g < fogColor.r * 0.5 && fogColor.b > fogColor.r && dot(fogColor, fogColor) < 0.15;
        if (inEnd) {
            vec2 pd2 = texCoord - 0.5;
            float pdist2 = length(pd2) * 1.4142;
            color += vec3(0.30, 0.06, 0.42) * pow(pdist2, 3.0) * 0.35;
            vec2 bp = vec2(0.5, 0.982);
            vec2 half = vec2(0.19, 0.008);
            vec2 q = abs(texCoord - bp) - half;
            float edge = max(q.x, q.y);
            float fill = 1.0 - smoothstep(0.0, 0.002, edge);
            if (fill > 0.0) {
                float shimmer = 0.7 + 0.3 * sin(texCoord.x * 240.0 + frameTimeCounter * 5.0);
                float grad = clamp((texCoord.x - (bp.x - half.x)) / (2.0 * half.x), 0.0, 1.0);
                vec3 barCol = mix(vec3(0.45, 0.05, 0.65), vec3(1.0, 0.35, 0.85), grad) * shimmer;
                color = mix(color, barCol, fill * 0.92);
            }
        }
    }

    if (elytraFxEnabled > 0.5) {
        vec3 camFwd = normalize(mat3(gbufferModelViewInverse) * vec3(0.0, 0.0, -1.0));
        float dive = smoothstep(-0.35, -0.8, camFwd.y);
        if (dive > 0.01 && abs(cuv.x) > 0.5) {
            float streak = 0.0;
            for (int i = 0; i < 6; i++) {
                float fi = float(i);
                float lane = fract(texCoord.y * 6.0 - frameTimeCounter * (2.5 + fi * 0.21) + fi * 0.37);
                float xpos = 0.56 + 0.42 * fract(fi * 0.618034 + 0.13);
                float dist = abs(abs(cuv.x) - xpos);
                streak = max(streak, (1.0 - smoothstep(0.0, 0.018, dist)) * smoothstep(0.05, 0.3, lane) * (1.0 - smoothstep(0.7, 1.0, lane)));
            }
            color += vec3(0.75, 0.85, 1.0) * streak * dive * 0.4;
        }
    }

    if (dragonFxEnabled > 0.5) {
        bool inEndD = fogColor.g < fogColor.r * 0.5 && fogColor.b > fogColor.r && dot(fogColor, fogColor) < 0.15;
        if (inEndD && texture(depthtex0, texCoord).r < 0.9999) {
            float lumD = dot(color, vec3(0.2126, 0.7152, 0.0722));
            float dark = 1.0 - smoothstep(0.05, 0.16, lumD);
            float edgeD = 0.0;
            for (int k = 0; k < 4; k++) {
                vec2 off = vec2(0.0);
                if (k == 0) off = vec2(texelSize.x, 0.0);
                if (k == 1) off = vec2(-texelSize.x, 0.0);
                if (k == 2) off = vec2(0.0, texelSize.y);
                if (k == 3) off = vec2(0.0, -texelSize.y);
                float lN = dot(texture(colortex0, texCoord + off).rgb, vec3(0.2126, 0.7152, 0.0722));
                float darkN = 1.0 - smoothstep(0.05, 0.16, lN);
                edgeD = max(edgeD, abs(dark - darkN));
            }
            float dpulse = 0.7 + 0.3 * sin(frameTimeCounter * 3.0);
            color += vec3(0.85, 0.25, 1.0) * edgeD * dpulse * 0.8 * dragonGlowStrength;
            color = mix(color, color + vec3(0.20, 0.04, 0.35) * dpulse, dark * 0.45 * dragonGlowStrength);
        }
    }

    if (enchantFxEnabled > 0.5) {
        float glint = clamp((color.r + color.b) * 0.5 - color.g - 0.05, 0.0, 1.0)
                    * smoothstep(0.18, 0.4, color.r + color.b) * step(0.45, texCoord.y);
        float gEdge = 0.0;
        for (int k = 0; k < 4; k++) {
            vec2 off = vec2(0.0);
            if (k == 0) off = vec2(texelSize.x * 3.0, 0.0);
            if (k == 1) off = vec2(-texelSize.x * 3.0, 0.0);
            if (k == 2) off = vec2(0.0, texelSize.y * 3.0);
            if (k == 3) off = vec2(0.0, -texelSize.y * 3.0);
            vec3 nc = texture(colortex0, texCoord + off).rgb;
            float gN = clamp((nc.r + nc.b) * 0.5 - nc.g - 0.05, 0.0, 1.0)
                     * smoothstep(0.18, 0.4, nc.r + nc.b) * step(0.45, texCoord.y + off.y);
            gEdge = max(gEdge, gN);
        }
        float aura = clamp(glint + gEdge * 0.6, 0.0, 1.0);
        vec3 elCol;
        if (enchantStyle < 0.5) elCol = vec3(0.75, 0.9, 1.0);
        else if (enchantStyle < 1.5) elCol = vec3(1.0, 0.45, 0.1);
        else if (enchantStyle < 2.5) elCol = vec3(0.5, 0.85, 1.0);
        else if (enchantStyle < 3.5) elCol = vec3(0.6, 0.2, 1.0);
        else elCol = vec3(1.0, 0.9, 0.3);
        float swirl = 0.6 + 0.4 * sin(frameTimeCounter * 4.0 + texCoord.x * 40.0 + texCoord.y * 25.0);
        float spark = pow(hash12(floor(texCoord * vec2(viewWidth, viewHeight) * 0.5) + floor(frameTimeCounter * 8.0)), 18.0);
        color += elCol * (aura * 0.35 + spark * aura * 0.8) * swirl * enchantStrength;
    }

    float dither = hash12(texCoord * vec2(viewWidth, viewHeight) + float(frameCounter)) - 0.5;
    color += dither / 255.0;

    fragColor = vec4(clamp(color, 0.0, 1.0), 1.0);
}
