// Zen240 - effects that fly out of portals (see PORTAL_EMIT and END_PORTAL_EMIT). Helpers for the geometry shaders. Include after settings.glsl and common.glsl.
// Every portal triangle lets a few effects fly out of its surface. What kind of effect each one is (its TYPE) is picked by chance from a mix, and the mix
// follows the look of the portal (PORTAL_LOOK / END_PORTAL_LOOK) or the sliders of the custom mix. An effect lives a few seconds: it leaves the portal,
// moves on its own path, and fades. Everything follows from the time and a few random numbers, so no memory from frame to frame is needed.
// What each type looks like (the fragment side) is in spark_frag.glsl.
//
// Nether types: 0 Spark, 1 Comet, 2 Orb, 3 Ember, 4 Wisp, 5 Rune, 6 Firefly, 7 Ring.
// End types:    0 Star, 1 Dot, 2 Shard, 3 Shooting star, 4 Nebula, 5 Ring, 6 Eye.
#ifndef ZEN_SPARK_COMMON_GLSL
#define ZEN_SPARK_COMMON_GLSL

// A comet / shooting star is a quad that is this many times longer than it is wide (half length / half width). The fragment shader knows it too.
#define ZEN_COMET_STRETCH 6.0

// The colours of the Nether effects: the setting, or (0) the colours that go with the portal look.
#if PORTAL_EMIT_COLOR == 0
#if PORTAL_LOOK == 3
#define ZEN_NETHER_PALETTE 2
#elif PORTAL_LOOK == 4
#define ZEN_NETHER_PALETTE 3
#else
#define ZEN_NETHER_PALETTE 1
#endif
#else
#define ZEN_NETHER_PALETTE PORTAL_EMIT_COLOR
#endif
// The colours of the End effects: the setting, or (0) the colours that go with the End look (10 = pale cyan and violet, 11 = nebula, 12 = crystal).
#if END_PORTAL_EMIT_COLOR == 0
#if END_PORTAL_LOOK == 2
#define ZEN_END_PALETTE 11
#elif END_PORTAL_LOOK == 3
#define ZEN_END_PALETTE 12
#else
#define ZEN_END_PALETTE 10
#endif
#else
#define ZEN_END_PALETTE END_PORTAL_EMIT_COLOR
#endif

vec3 zHue(float h) {
    return clamp(abs(fract(h + vec3(0.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0) - 1.0, 0.0, 1.0);
}

// ---------------- the mix: how often each type comes (relative to the others) ----------------
float zNetherWeight(int t) {
#if PORTAL_FX_THEME == 0
#if PORTAL_LOOK == 4
    // Inferno: cracked rock over magma - embers rise, ash drifts, a few sparks fly
    if (t == 0) return 0.8;
    if (t == 1) return 0.3;
    if (t == 3) return 1.6;
    if (t == 4) return 0.7;
    return 0.0;
#elif PORTAL_LOOK == 3
    // Aurora: northern lights - mist ribbons and lights that drift
    if (t == 1) return 0.35;
    if (t == 2) return 0.6;
    if (t == 4) return 1.0;
    if (t == 6) return 1.0;
    if (t == 7) return 0.12;
    return 0.0;
#elif PORTAL_LOOK == 0
    // Vanilla: a few quiet violet sparks and lights, like the game's own
    if (t == 0) return 1.0;
    if (t == 2) return 0.25;
    if (t == 6) return 0.6;
    return 0.0;
#else
    // Swirl: flowing violet energy - comets, runes and pulses
    if (t == 0) return 0.6;
    if (t == 1) return 1.0;
    if (t == 2) return 0.2;
    if (t == 4) return 0.35;
    if (t == 5) return 0.55;
    if (t == 7) return 0.25;
    return 0.0;
#endif
#else
    if (t == 0) return PORTAL_FX_SPARKS;
    if (t == 1) return PORTAL_FX_COMETS;
    if (t == 2) return PORTAL_FX_ORBS;
    if (t == 3) return PORTAL_FX_EMBERS;
    if (t == 4) return PORTAL_FX_WISPS;
    if (t == 5) return PORTAL_FX_RUNES;
    if (t == 6) return PORTAL_FX_FIREFLIES;
    return PORTAL_FX_RINGS;
#endif
}

float zEndWeight(int t) {
#if END_PORTAL_FX_THEME == 0
#if END_PORTAL_LOOK == 1
    // Starfield: many stars, shooting stars
    if (t == 0) return 1.0;
    if (t == 1) return 0.9;
    if (t == 2) return 0.2;
    if (t == 3) return 0.55;
    return 0.0;
#elif END_PORTAL_LOOK == 2
    // Nebula: gas clouds, a few stars, ripples
    if (t == 0) return 0.4;
    if (t == 1) return 0.6;
    if (t == 3) return 0.2;
    if (t == 4) return 1.0;
    if (t == 5) return 0.35;
    return 0.0;
#elif END_PORTAL_LOOK == 3
    // Crystal: shards and glints
    if (t == 0) return 0.6;
    if (t == 1) return 0.3;
    if (t == 2) return 1.0;
    if (t == 3) return 0.25;
    if (t == 5) return 0.25;
    return 0.0;
#else
    // Vanilla: quiet motes, a few stars and eyes
    if (t == 0) return 0.5;
    if (t == 1) return 1.0;
    if (t == 6) return 0.35;
    return 0.0;
#endif
#else
    if (t == 0) return END_PORTAL_FX_STARS;
    if (t == 1) return END_PORTAL_FX_DOTS;
    if (t == 2) return END_PORTAL_FX_SHARDS;
    if (t == 3) return END_PORTAL_FX_SHOOTERS;
    if (t == 4) return END_PORTAL_FX_NEBULAE;
    if (t == 5) return END_PORTAL_FX_RINGS;
    return END_PORTAL_FX_EYES;
#endif
}

// u: a random number 0 .. 1. Returns the type, or -1 when every type is set to 0 (nothing comes out).
int zPickNetherType(float u) {
    float total = 0.0;
    for (int t = 0; t < 8; t++) total += zNetherWeight(t);
    if (total < 0.001) return -1;
    float x = u * total;
    float acc = 0.0;
    int last = 0;
    for (int t = 0; t < 8; t++) {
        float w = zNetherWeight(t);
        acc += w;
        if (w > 0.0) last = t;
        if (x < acc) return t;
    }
    return last;
}

int zPickEndType(float u) {
    float total = 0.0;
    for (int t = 0; t < 7; t++) total += zEndWeight(t);
    if (total < 0.001) return -1;
    float x = u * total;
    float acc = 0.0;
    int last = 0;
    for (int t = 0; t < 7; t++) {
        float w = zEndWeight(t);
        acc += w;
        if (w > 0.0) last = t;
        if (x < acc) return t;
    }
    return last;
}

// ---------------- the paths ----------------
// Nether: base = where it starts (feet space), away = unit vector away from the surface, r = three random numbers (x: speed, y: start of its life, z: size).
// Outputs: position, half size of its square (blocks), age 0 .. 1, life 0 .. 1 (0 = invisible).
void zNetherState(int type, vec3 base, vec3 away, vec3 r, float time, out vec3 pos, out float size, out float age, out float life) {
    vec3 up = vec3(0.0, 1.0, 0.0);
    vec3 side = normalize(cross(away, up) + vec3(0.0001, 0.0, 0.0));
    float reach = PORTAL_EMIT_REACH;
    float sp = PORTAL_EMIT_SPEED;
    float fadeIn = 0.10;
    float fadeOut = 0.55;
    if (type == 3) {
        // Ember: rises fast, wobbles, small
        age = fract(time * (0.22 + 0.12 * r.x) * sp + r.y);
        float ph = age * 11.0 + r.z * 6.2832;
        pos = base + away * (0.05 + 0.9 * reach * age + 0.08 * cos(age * 7.0 + r.x * 6.0))
                   + side * (0.12 * sin(ph) * age)
                   + up * (0.20 + 1.8 * age);
        size = (0.018 + 0.022 * r.z) * (0.5 + 0.5 * (1.0 - age));
        fadeIn = 0.06; fadeOut = 0.60;
    } else if (type == 4) {
        // Wisp: a big soft curl that rises slowly, spreads and thins out
        age = fract(time * (0.07 + 0.05 * r.x) * sp + r.y);
        pos = base + away * (0.10 + 1.1 * reach * age)
                   + side * (0.35 * sin(age * 5.0 + r.z * 6.2832) * age)
                   + up * (0.15 + 0.9 * age);
        size = (0.16 + 0.18 * r.z) * (0.6 + 0.9 * age);
        fadeIn = 0.25; fadeOut = 0.45;
    } else if (type == 5) {
        // Rune: a small glyph that floats up and away
        age = fract(time * (0.08 + 0.05 * r.x) * sp + r.y);
        pos = base + away * (0.20 + 1.0 * reach * age)
                   + side * (0.20 * sin(age * 4.0 + r.z * 6.2832))
                   + up * (0.10 + 0.5 * age);
        size = 0.07 + 0.05 * r.z;
        fadeIn = 0.15; fadeOut = 0.55;
    } else if (type == 6) {
        // Firefly: wanders slowly in a wide area and blinks
        age = fract(time * (0.05 + 0.03 * r.x) * sp + r.y);
        pos = base + away * (0.25 + 1.2 * reach * age)
                   + side * (0.70 * reach * sin(age * 7.0 + r.z * 6.2832))
                   + up * (0.50 * sin(age * 5.0 + r.x * 6.2832) + 0.25 * age);
        size = 0.03 + 0.025 * r.z;
        fadeIn = 0.12; fadeOut = 0.70;
    } else if (type == 7) {
        // Ring: a ring on the surface of the portal that spreads outwards (its square lies in the plane of the portal)
        age = fract(time * 0.22 * sp + r.y);
        pos = base + away * 0.05;
        size = 0.10 + 0.70 * age * reach;
        fadeIn = 0.08; fadeOut = 0.35;
    } else {
        // Spark, comet, orb: leave the surface, curve away and rise
        float speed = (0.15 + 0.10 * r.x) * sp;
        if (type == 1) speed *= 1.25;
        if (type == 2) speed *= 0.55;
        age = fract(time * speed + r.y);
        float ph = age * 9.0 + r.z * 6.2832;
        pos = base + away * (0.10 + 1.8 * reach * age + 0.10 * age * cos(ph))
                   + side * (0.40 * reach * age * sin(ph))
                   + up * (0.30 * age + 0.80 * age * age);
        size = (0.030 + 0.035 * r.z) * (0.4 + 0.6 * (1.0 - age));
        if (type == 1) size *= 0.85;
        if (type == 2) size *= 2.2;
    }
    size *= PORTAL_EMIT_SIZE;
    life = smoothstep(0.0, fadeIn, age) * (1.0 - smoothstep(fadeOut, 1.0, age));
}

// End: the same, for the End portal (its surface is flat and horizontal, base lies on it). h = the setting END_PORTAL_EMIT_HEIGHT.
void zEndState(int type, vec3 base, vec3 r, float time, out vec3 pos, out float size, out float age, out float life) {
    vec3 up = vec3(0.0, 1.0, 0.0);
    float sp = END_PORTAL_EMIT_SPEED;
    float hgt = END_PORTAL_EMIT_HEIGHT;
    float fadeIn = 0.10;
    float fadeOut = 0.55;
    if (type == 3) {
        // Shooting star: leaves fast in an arc, outwards and up
        age = fract(time * (0.30 + 0.15 * r.x) * sp + r.y);
        float a = r.z * 6.2832;
        pos = base + vec3(cos(a), 0.0, sin(a)) * (0.10 + 1.6 * age)
                   + up * (0.10 + (2.6 * age - 1.0 * age * age) * hgt);
        size = 0.03 + 0.02 * r.z;
        fadeIn = 0.05; fadeOut = 0.50;
    } else if (type == 4) {
        // Nebula: a big soft cloud that rises slowly and spreads
        age = fract(time * (0.04 + 0.03 * r.x) * sp + r.y);
        pos = base + up * (0.20 + 1.8 * hgt * age)
                   + vec3(sin(age * 5.0 + r.y * 6.0), 0.0, cos(age * 4.0 + r.x * 6.0)) * 0.25 * age;
        size = (0.22 + 0.25 * r.z) * (0.5 + 0.9 * age);
        fadeIn = 0.30; fadeOut = 0.50;
    } else if (type == 5) {
        // Ring: spreads over the surface of the portal (its square lies flat)
        age = fract(time * 0.20 * sp + r.y);
        pos = base + up * 0.03;
        size = 0.10 + 0.70 * age;
        fadeIn = 0.08; fadeOut = 0.35;
    } else if (type == 6) {
        // Eye: floats up slowly, looking around
        age = fract(time * (0.06 + 0.03 * r.x) * sp + r.y);
        pos = base + up * (0.30 + 1.6 * hgt * age)
                   + vec3(sin(age * 6.0 + r.z * 6.0), 0.0, cos(age * 5.0 + r.x * 6.0)) * 0.15 * age;
        size = 0.07 + 0.04 * r.z;
        fadeIn = 0.20; fadeOut = 0.55;
    } else {
        // Star, dot, shard: rise in a circle
        age = fract(time * (0.10 + 0.07 * r.x) * sp + r.y);
        float a = r.z * 6.2832 + age * 4.0;
        float ring = 0.12 + 0.30 * r.x;
        pos = base + up * (0.10 + 2.8 * hgt * age)
                   + vec3(cos(a), 0.0, sin(a)) * ring * (0.4 + age)
                   + vec3(sin(age * 7.0 + r.y * 6.0), 0.0, cos(age * 5.0 + r.x * 6.0)) * 0.06 * age;
        size = (0.025 + 0.030 * r.z) * (0.4 + 0.6 * (1.0 - age));
        if (type == 0) size *= 1.6;                                                  // the thin points of a star need room
        if (type == 1) size *= 0.7;
        if (type == 2) size *= 1.2;
    }
    size *= END_PORTAL_EMIT_SIZE;
    life = smoothstep(0.0, fadeIn, age) * (1.0 - smoothstep(fadeOut, 1.0, age));
}

// ---------------- the colours ----------------
// kind: 0 = Nether, 1 = End. x: a random number 0 .. 1.
vec3 zSparkColor(float kind, float x) {
    vec3 A;
    vec3 B;
    if (kind > 0.5) {
#if ZEN_END_PALETTE == 1
        A = vec3(0.35, 0.85, 1.00); B = vec3(0.70, 1.00, 1.00);                     // cyan
#elif ZEN_END_PALETTE == 2
        A = vec3(0.65, 0.35, 1.00); B = vec3(0.95, 0.65, 1.00);                     // violet
#elif ZEN_END_PALETTE == 3
        A = vec3(1.00, 0.75, 0.25); B = vec3(1.00, 0.95, 0.60);                     // gold
#elif ZEN_END_PALETTE == 4
        A = vec3(0.85, 0.90, 1.00); B = vec3(1.00, 1.00, 1.00);                     // white
#elif ZEN_END_PALETTE == 5
        return mix(zHue(x), vec3(1.0), 0.25);                                        // rainbow
#elif ZEN_END_PALETTE == 11
        A = vec3(0.95, 0.40, 1.00); B = vec3(0.30, 0.90, 0.95);                     // nebula: magenta and teal
#elif ZEN_END_PALETTE == 12
        A = vec3(0.55, 0.95, 1.00); B = vec3(0.95, 0.75, 1.00);                     // crystal: ice and rose
#else
        A = vec3(0.55, 0.95, 1.00); B = vec3(0.85, 0.55, 1.00);                     // pale cyan and violet
#endif
    } else {
#if ZEN_NETHER_PALETTE == 2
        A = vec3(0.35, 1.00, 0.75); B = vec3(0.70, 0.45, 1.00);                     // Aurora: green and violet
#elif ZEN_NETHER_PALETTE == 3
        A = vec3(1.00, 0.45, 0.10); B = vec3(1.00, 0.80, 0.30);                     // Inferno: embers
#elif ZEN_NETHER_PALETTE == 4
        A = vec3(0.45, 0.80, 1.00); B = vec3(0.85, 0.95, 1.00);                     // ice
#elif ZEN_NETHER_PALETTE == 5
        return mix(zHue(x), vec3(1.0), 0.25);                                        // rainbow
#else
        A = vec3(0.70, 0.30, 1.00); B = vec3(0.95, 0.60, 1.00);                     // violet
#endif
    }
    return mix(A, B, x);
}

#endif
