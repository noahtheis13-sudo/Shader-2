float hash12(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

float optOr(float value, float fallback) {
    return value > 0.001 ? value : fallback;
}

vec3 acesTonemap(vec3 x) {
    const float a = 2.51;
    const float b = 0.03;
    const float c = 2.43;
    const float d = 0.59;
    const float e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), 0.0, 1.0);
}

vec3 blur9(sampler2D tex, vec2 uv, vec2 dir) {
    vec3 sum = texture2D(tex, uv).rgb * 0.2270270270;
    vec2 o1 = dir * 1.3846153846;
    vec2 o2 = dir * 3.2307692308;
    sum += texture2D(tex, uv + o1).rgb * 0.3162162162;
    sum += texture2D(tex, uv - o1).rgb * 0.3162162162;
    sum += texture2D(tex, uv + o2).rgb * 0.0702702703;
    sum += texture2D(tex, uv - o2).rgb * 0.0702702703;
    return sum;
}

float linearizeDepth(float d, float nearP, float farP) {
    return (nearP * farP) / (farP - d * (farP - nearP));
}

vec3 skyColor(vec3 dir) {
    float h = clamp(dir.y * 0.5 + 0.5, 0.0, 1.0);
    return mix(vec3(0.62, 0.55, 0.45), vec3(0.22, 0.42, 0.85), h) * 0.55;
}

vec3 hemisphereDir(vec3 n, vec2 rnd) {
    float phi = rnd.x * 6.2831853;
    float z = clamp(rnd.y, 0.0, 1.0);
    float sinT = sqrt(max(0.0, 1.0 - z * z));
    vec3 local = vec3(sinT * cos(phi), sinT * sin(phi), z);
    vec3 up = abs(n.y) < 0.999 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
    vec3 t = normalize(cross(up, n));
    vec3 b = cross(n, t);
    return normalize(t * local.x + b * local.y + n * local.z);
}

float valueNoise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    float a = hash12(i);
    float b = hash12(i + vec2(1.0, 0.0));
    float c = hash12(i + vec2(0.0, 1.0));
    float d = hash12(i + vec2(1.0, 1.0));
    return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
    float v = 0.0;
    float amp = 0.5;
    for (int i = 0; i < 4; i++) {
        v += amp * valueNoise(p);
        p = p * 2.03 + vec2(17.3, 9.1);
        amp *= 0.5;
    }
    return v;
}
