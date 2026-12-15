#version 150

#define texture2D texture

#include "/lib/common.glsl"

uniform sampler2D colortex0;
uniform sampler2D colortex3;
uniform sampler2D depthtex0;
uniform mat4 gbufferProjection;
uniform mat4 gbufferProjectionInverse;
uniform mat4 gbufferModelView;
uniform mat4 gbufferModelViewInverse;
uniform vec3 cameraPosition;
uniform float near;
uniform float far;
uniform float viewWidth;
uniform float viewHeight;
uniform int frameCounter;
uniform float rtEnabled;
uniform float reflStrength;
uniform vec3 sunPosition;
uniform float godraysEnabled;
uniform float godrayStrength;

in vec2 texCoord;

layout(location = 0) out vec4 fragColor;
layout(location = 4) out vec4 rtOut;
layout(location = 7) out vec4 shaftOut;

const int RAYS = 4;
const int STEPS = 24;
const float MAX_DIST = 8.0;
const float REFL_DIST = 24.0;

bool marchRay(vec3 roV, vec3 rdV, float maxDist, out vec2 hitUV, out float hitT) {
    float t = 0.08;
    hitUV = vec2(0.0);
    hitT = maxDist;
    for (int i = 0; i < STEPS; i++) {
        vec3 p = roV + rdV * t;
        vec4 c = gbufferProjection * vec4(p, 1.0);
        vec2 uv = c.xy / c.w * 0.5 + 0.5;
        if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0 || c.w <= 0.0) return false;
        float sceneD = linearizeDepth(texture(depthtex0, uv).r, near, far);
        if (sceneD < -p.z - 0.03) {
            hitUV = uv;
            hitT = t;
            return true;
        }
        t += maxDist / float(STEPS);
    }
    return false;
}

void main() {
    vec3 scene = texture(colortex0, texCoord).rgb;
    fragColor = vec4(scene, 1.0);

    vec3 gi = vec3(0.0);
    float ao = 1.0;

    if (rtEnabled > 0.5) {
        float depth = texture(depthtex0, texCoord).r;
        if (depth < 0.9999) {
            vec4 nTex = texture(colortex3, texCoord);
            vec3 normal = nTex.rgb * 2.0 - 1.0;
            float nl = dot(normal, normal);
            if (nl > 1.75 || nl < 0.01) normal = nTex.rgb;
            normal = normalize(normal);

            vec4 clip = vec4(texCoord * 2.0 - 1.0, depth, 1.0);
            vec4 viewPos4 = gbufferProjectionInverse * clip;
            vec3 viewPos = viewPos4.xyz / viewPos4.w;

            vec3 nW = normalize(mat3(gbufferModelViewInverse) * normal);
            vec4 worldPos4 = gbufferModelViewInverse * vec4(viewPos, 1.0);
            vec3 worldPos = worldPos4.xyz / worldPos4.w;
            vec3 viewDirW = normalize(worldPos - cameraPosition);

            float waterMask = clamp(nW.y, 0.0, 1.0);
            waterMask *= clamp((scene.b - scene.r) * 2.0 + 0.25, 0.0, 1.0);
            waterMask *= step(0.12, scene.b);

            vec3 acc = vec3(0.0);
            float occ = 0.0;
            for (int r = 0; r < RAYS; r++) {
                vec2 rnd = vec2(
                    hash12(texCoord * vec2(viewWidth, viewHeight) + float(frameCounter * 131 + r * 17)),
                    hash12(texCoord * vec2(viewHeight, viewWidth) + float(frameCounter * 57 + r * 29)));
                vec3 dirW = hemisphereDir(nW, rnd);
                float cosT = max(dot(nW, dirW), 0.0);
                vec3 rdV = normalize(mat3(gbufferModelView) * dirW);
                vec2 hUV;
                float hT;
                if (marchRay(viewPos, rdV, MAX_DIST, hUV, hT)) {
                    acc += texture(colortex0, hUV).rgb * cosT;
                    occ += clamp(1.0 - hT / MAX_DIST, 0.0, 1.0);
                } else {
                    acc += skyColor(dirW) * cosT;
                }
            }
            gi = acc / float(RAYS);

            vec3 reflW = reflect(viewDirW, nW);
            float fres = 0.02 + 0.98 * pow(1.0 - max(dot(-viewDirW, nW), 0.0), 5.0);
            fres = max(fres, waterMask * 0.45);
            vec3 rdV = normalize(mat3(gbufferModelView) * reflW);
            vec2 hUV;
            float hT;
            vec3 reflCol;
            if (marchRay(viewPos, rdV, REFL_DIST, hUV, hT)) {
                reflCol = texture(colortex0, hUV).rgb;
            } else {
                reflCol = skyColor(reflW);
            }
            gi += reflCol * fres * reflStrength;

            ao = clamp(1.0 - occ / float(RAYS), 0.0, 1.0);
        }
    }
    float shaft = 0.0;
    if (godraysEnabled > 0.5) {
        vec3 sunDirW = normalize(mat3(gbufferModelViewInverse) * sunPosition);
        if (sunDirW.y > 0.02) {
            vec4 sc = gbufferProjection * vec4(normalize(sunPosition) * 100.0, 1.0);
            vec2 sunUV = sc.xy / sc.w * 0.5 + 0.5;
            vec2 dir = sunUV - texCoord;
            float len = max(length(dir), 1e-4);
            vec2 stepv = dir / 24.0;
            vec2 p = texCoord + stepv * hash12(texCoord * vec2(viewWidth, viewHeight) + float(frameCounter));
            float depthAll = texture(depthtex0, texCoord).r;
            float pixD = linearizeDepth(depthAll, near, far);
            float accum = 0.0;
            for (int i = 0; i < 24; i++) {
                p += stepv;
                if (p.x < 0.0 || p.x > 1.0 || p.y < 0.0 || p.y > 1.0) break;
                float sd = texture(depthtex0, p).r;
                float t = clamp(length(p - texCoord) / len, 0.0, 1.0);
                float rayD = mix(pixD, far, t);
                accum += (linearizeDepth(sd, near, far) >= rayD - 0.4) ? 1.0 : 0.0;
            }
            shaft = accum / 24.0 * smoothstep(0.02, 0.3, sunDirW.y) * godrayStrength;
        }
    }

    rtOut = vec4(gi, ao);
    shaftOut = vec4(vec3(shaft), 1.0);
}
