// Zen240 - small helpers for the final pass. Include after final_uniforms.glsl and common.glsl.

// View space position of a screen position with a depth value.
vec3 zViewPos(vec2 uv, float depth) {
    vec4 h = gbufferProjectionInverse * vec4(uv * 2.0 - 1.0, depth * 2.0 - 1.0, 1.0);
    return h.xyz / h.w;
}

// Distance along the view axis in blocks.
float zLinDepth(float d) {
    return 2.0 * near * far / (far + near - (d * 2.0 - 1.0) * (far - near));
}

// Screen position (0..1) of a view space position.
vec2 zScreenPos(vec3 viewPos) {
    vec4 clip = gbufferProjection * vec4(viewPos, 1.0);
    return clip.xy / clip.w * 0.5 + 0.5;
}

// The finished picture at a screen position, always at full sharpness (the mip maps are only for blur effects).
vec3 zScene(vec2 uv) {
    return texture2D(colortex0, uv, -8.0).rgb;
}

// Height of the sun above the horizon (-1 .. 1) and how much it is day.
float zSunElevation() {
    return sin(6.2831853 * sunAngle) * cos(radians(sunPathRotation));
}

// Daylight 0..1 from the sun height.
float zDayFactor() {
    return smoothstep(-0.10, 0.12, zSunElevation());
}

// Sky light at the camera, 0 (cave) .. 1 (open sky), smoothed by the game.
float zEyeSky() {
    return float(eyeBrightnessSmooth.y) / 240.0;
}

// Caustic light pattern (0..1, mostly dark with bright lines). p: world x / z.
float zCaustic(vec2 p, float t) {
    vec2 q = p * 0.9;
    float a = sin(q.x * 2.1 + t * zSn(1.1) + sin(q.y * 1.7 + t * zSn(0.8)) * 1.3);
    float b = sin(q.y * 2.3 - t * zSn(0.9) + sin(q.x * 1.9 - t * zSn(1.2)) * 1.2);
    float c = sin((q.x + q.y) * 1.6 + t * zSn(0.7) + sin((q.x - q.y) * 1.4 + t * zSn(0.5)) * 1.4);
    float v = (a + b + c) * 0.3333;
    return pow(clamp(1.0 - abs(v) * 1.5, 0.0, 1.0), 3.0);
}
