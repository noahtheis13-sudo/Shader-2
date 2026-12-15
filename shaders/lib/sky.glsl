// Zen240 - sky maths for the Overworld and the End. Pure functions: no uniforms in here, the callers pass everything in.
// ASCII only. Needs lib/settings.glsl (for sunPathRotation) to be included first.

// ---------------- hashes and noise ----------------
float skyHash(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

float skyHash3(vec3 p3) {
    p3 = fract(p3 * 0.1031);
    p3 += dot(p3, p3.zyx + 31.32);
    return fract((p3.x + p3.y) * p3.z);
}

float skyNoise(vec3 p) {
    vec3 i = floor(p);
    vec3 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    float a = skyHash3(i);
    float b = skyHash3(i + vec3(1.0, 0.0, 0.0));
    float c = skyHash3(i + vec3(0.0, 1.0, 0.0));
    float d = skyHash3(i + vec3(1.0, 1.0, 0.0));
    float e = skyHash3(i + vec3(0.0, 0.0, 1.0));
    float g = skyHash3(i + vec3(1.0, 0.0, 1.0));
    float h = skyHash3(i + vec3(0.0, 1.0, 1.0));
    float k = skyHash3(i + vec3(1.0, 1.0, 1.0));
    return mix(mix(mix(a, b, f.x), mix(c, d, f.x), f.y), mix(mix(e, g, f.x), mix(h, k, f.x), f.y), f.z);
}

// Four octaves of value noise, roughly 0..0.94.
float skyFbm(vec3 p) {
    float amp = 0.5;
    float sum = 0.0;
    for (int i = 0; i < 4; i++) {
        sum += amp * skyNoise(p);
        p = p * 2.03 + 11.7;
        amp *= 0.5;
    }
    return sum;
}

float skyLuma(vec3 c) {
    return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

// ---------------- sky rotation ----------------
// The stars turn with the sun and the moon. This gives the direction in "celestial" coordinates, where the
// sun always sits at (1, 0, 0). It works out the orbit from the sun's current direction (the orbit is a circle
// through the east-west axis, tilted by sunPathRotation), so it does not depend on sign conventions.
// If the sun is not where the model expects it, the sky simply does not turn (stars stay put).
vec3 skyCelestial(vec3 d, vec3 sunDir, float sunAngle) {
    float theta = 6.2831853 * sunAngle;
    float c = cos(theta);
    float s = sin(theta);
    float r = radians(sunPathRotation);
    vec3 e2a = vec3(0.0, cos(r), sin(r));
    vec3 e2b = vec3(0.0, cos(r), -sin(r));
    vec3 e1 = vec3(1.0, 0.0, 0.0);
    // try the four possible orientations, keep the one that puts the sun where it really is
    float best = -2.0;
    vec3 b1 = e1;
    vec3 b2 = e2a;
    for (int i = 0; i < 4; i++) {
        vec3 t1 = (i < 2) ? e1 : -e1;
        vec3 t2 = (i == 0 || i == 2) ? e2a : e2b;
        float score = dot(c * t1 + s * t2, sunDir);
        if (score > best) { best = score; b1 = t1; b2 = t2; }
    }
    if (best < 0.99) return d;                          // model does not fit: leave the sky as it is
    vec3 axis = cross(b1, b2);
    float d1 = dot(d, b1);
    float d2 = dot(d, b2);
    return vec3(d1 * c + d2 * s, -d1 * s + d2 * c, dot(d, axis));
}

// ---------------- stars ----------------
// One layer of stars on a latitude / longitude grid (one cell is about pi / rows radians wide).
// Every star lies fully inside its own cell, so a single lookup per pixel is enough.
// d: unit direction, pix: angle of one screen pixel (radians), density: chance that a cell holds a star,
// size: relative star size, seed: picks a different random pattern.
vec3 skyStarLayer(vec3 d, float rows, float density, float size, float pix, float seed, float time, float glow) {
    float lat = asin(clamp(d.y, -1.0, 1.0));
    float row = floor((lat + 1.5707963) * (rows / 3.1415927));
    float latC = (row + 0.5) * (3.1415927 / rows) - 1.5707963;
    float cols = max(floor(2.0 * rows * cos(latC) + 0.5), 1.0);
    float col = floor((atan(d.z, d.x) + 3.1415927) * (cols / 6.2831853));
    vec2 id = vec2(col, row) + seed;
    if (skyHash(id) > density) return vec3(0.0);

    // where the star sits inside the cell (away from the borders)
    float latS = (row + 0.3 + 0.4 * skyHash(id + 5.5)) * (3.1415927 / rows) - 1.5707963;
    float lonS = (col + 0.3 + 0.4 * skyHash(id + 9.1)) * (6.2831853 / cols) - 3.1415927;
    vec3 sdir = vec3(cos(latS) * cos(lonS), sin(latS), cos(latS) * sin(lonS));
    float dist = length(d - sdir);

    float m = skyHash(id + 2.2);
    float bright = m * m * m * m;                                       // many faint stars, a few bright ones
    float cellH = 3.1415927 / rows;
    float cellW = 6.2831853 / cols * cos(latS);
    float rad = min(pix * (0.75 + 1.3 * bright) * size, 0.26 * min(cellH, cellW));
    float shape = exp(-dist * dist / (rad * rad * 0.5));
    if (glow > 0.001) {
        // soft halo around the star (kept inside its own cell)
        float haloR = min(rad * 5.0, 0.45 * min(cellH, cellW));
        shape += exp(-dist * dist / (haloR * haloR * 0.5)) * 0.06 * glow * (0.3 + bright);
    }

    vec3 tint = mix(vec3(0.62, 0.76, 1.0), vec3(1.0, 0.84, 0.64), smoothstep(0.15, 0.95, skyHash(id + 7.7)));
    float twinkle = (1.0 - 0.18 * STAR_TWINKLE) + 0.18 * STAR_TWINKLE * sin(time * (1.3 + 2.7 * skyHash(id + 4.4)) + 40.0 * skyHash(id + 8.8));
    return tint * (0.22 + 1.5 * bright) * shape * twinkle;
}

// All stars. c: celestial direction, amount: star density slider (1 = default), band: 0..1 Milky Way strength here.
vec3 skyStars(vec3 c, float pix, float time, float amount, float band) {
    vec3 s = skyStarLayer(c, 230.0, 0.10 * amount * (1.0 + 3.0 * band), 1.0, pix, 0.0, time, 0.0) * 0.55;
    s += skyStarLayer(c, 85.0, 0.10 * amount, 1.5, pix, 31.0, time, 0.0);
    return s * STAR_BRIGHTNESS;
}

// ---------------- Milky Way ----------------
float skyMilkyBand(vec3 c) {
    vec3 gn = vec3(0.3640, 0.8260, 0.4300);                             // normal of the galactic plane (celestial coordinates)
    float d = dot(c, gn);
    return exp(-d * d * 26.0);
}

vec3 skyMilkyWay(vec3 c, float band) {
    if (band < 0.01) return vec3(0.0);
    vec3 core = normalize(vec3(0.80, -0.50, 0.33));                     // brighter towards the galactic centre
    float glow = pow(max(dot(c, core), 0.0), 3.0);
    float cloud = skyFbm(c * 3.2 + 3.1);
    float dust = smoothstep(0.42, 0.72, skyFbm(c * 7.0 + 19.0));
    float b = band * (0.30 + 0.70 * cloud) * (1.0 - 0.6 * dust);
    vec3 tint = mix(vec3(0.34, 0.42, 0.62), vec3(0.85, 0.66, 0.48), glow);
    return tint * b * (0.050 + 0.075 * glow);
}


// ---------------- rainbow, ice halo, shooting stars, aurora ----------------
// A rainbow opposite the sun, seen while it rains or just after rain. wet: smoothed rain (0..1), rain: current rain (0..1).
vec3 skyRainbow(vec3 d, vec3 sunDir, float wet, float rain) {
    float sunUp = smoothstep(0.03, 0.30, sunDir.y) * (1.0 - smoothstep(0.55, 0.85, sunDir.y));
    float amount = wet * (1.0 - 0.7 * rain) * sunUp * RAINBOW_STRENGTH;
    if (amount < 0.01) return vec3(0.0);
    float ang = acos(clamp(dot(d, -sunDir), -1.0, 1.0));            // angle from the point opposite the sun
    float x = (ang - 0.70) / 0.085;                                  // 0 .. 1 across the bow (red outside, violet inside)
    if (x < -0.1 || x > 1.1) return vec3(0.0);
    float band = smoothstep(0.0, 0.15, x) * (1.0 - smoothstep(0.85, 1.0, x));
    vec3 hue = clamp(abs(fract(vec3(0.0, 0.6667, 0.3333) + (1.0 - x) * 0.78) * 6.0 - 3.0) - 1.0, 0.0, 1.0);
    return hue * band * amount * 0.22 * smoothstep(-0.05, 0.15, d.y);
}

// A faint 22 degree ring around the sun with two bright sun dogs beside it.
vec3 skyIceHalo(vec3 d, vec3 sunDir, float rain, float time) {
    float sunUp = smoothstep(0.02, 0.25, sunDir.y);
    if (sunUp < 0.01 || rain > 0.9) return vec3(0.0);
    float c = clamp(dot(d, sunDir), -1.0, 1.0);
    if (c < 0.85) return vec3(0.0);
    float ang = acos(c);
    // slightly different radius for red, green and blue: a faint rainbow edge
    vec3 ring = vec3(exp(-pow((ang - 0.372) / 0.013, 2.0)), exp(-pow((ang - 0.384) / 0.013, 2.0)), exp(-pow((ang - 0.396) / 0.013, 2.0)));
    // sun dogs: left and right of the sun at the same height
    vec3 side = normalize(cross(sunDir, vec3(0.0, 1.0, 0.0)));
    vec3 dogA = normalize(sunDir + side * 0.42);
    vec3 dogB = normalize(sunDir - side * 0.42);
    float dogs = exp(-pow(length(d - dogA) / 0.028, 2.0)) + exp(-pow(length(d - dogB) / 0.028, 2.0));
    float patch = smoothstep(0.35, 0.75, skyNoise(d * 3.0 + vec3(time * 0.01, 0.0, 0.0)));
    return (ring * 0.18 + dogs * vec3(0.55, 0.50, 0.42) * 0.35) * patch * sunUp * (1.0 - rain) * ICE_HALO_STRENGTH;
}

// Every few seconds a shooting star: a short bright streak that fades along its trail.
vec3 skyShooting(vec3 d, float time, float pix) {
    float slot = floor(time / 7.0);
    float u = fract(time / 7.0) / 0.10;                              // 0 .. 1 while the star is visible (0.7 s)
    if (u > 1.0) return vec3(0.0);
    float h = skyHash(vec2(slot, 4.2));
    if (h < 0.45) return vec3(0.0);                                  // not every slot has one
    vec3 o = normalize(vec3(skyHash(vec2(slot, 1.1)) * 2.0 - 1.0, 0.45 + 0.45 * skyHash(vec2(slot, 2.2)), skyHash(vec2(slot, 3.3)) * 2.0 - 1.0));
    vec3 tang = normalize(cross(o, vec3(skyHash(vec2(slot, 5.5)) - 0.5, skyHash(vec2(slot, 6.6)) - 0.5, skyHash(vec2(slot, 7.7)) - 0.5) + vec3(0.0, 0.2, 0.0)));
    vec3 head = normalize(o + tang * u * 0.45);
    vec3 tail = normalize(o + tang * max(u - 0.30, 0.0) * 0.45);
    vec3 ab = head - tail;
    float len2 = max(dot(ab, ab), 1.0e-8);
    float tt = clamp(dot(d - tail, ab) / len2, 0.0, 1.0);
    float dist = length(d - (tail + ab * tt));
    float w = max(0.0016, pix * 0.9);
    float env = sin(u * 3.14159);
    return vec3(0.85, 0.92, 1.0) * exp(-dist * dist / (w * w)) * tt * tt * env * 1.4;
}

// Curtains of northern lights, low in the north.
vec3 skyAurora(vec3 d, float time) {
    if (d.y < 0.04) return vec3(0.0);
    float north = smoothstep(-0.2, 0.7, -d.z);                        // brighter towards the north
    vec2 q = d.xz / (d.y + 0.35);
    float wave = sin(q.x * 3.0 + skyNoise(vec3(q * 1.6, time * 0.05)) * 4.0 + time * 0.12);
    float curtain = exp(-pow((q.y + 0.9 + 0.25 * wave) / 0.45, 2.0));
    float rays = 0.55 + 0.45 * skyNoise(vec3(q.x * 9.0, q.y * 1.5, time * 0.2));
    vec3 col = mix(vec3(0.10, 0.90, 0.45), vec3(0.55, 0.20, 0.85), smoothstep(0.0, 0.8, d.y));
    return col * curtain * rays * north * 0.35 * AURORA_STRENGTH;
}

// ---------------- Overworld sky ----------------
// d: world space unit view direction, sunDir: world space unit vector to the sun,
// zenith / horizon: vanilla sky and fog colour (the horizon colour must stay the fog colour so distant terrain blends in),
// rain: 0..1, moonLight: 0 (new moon) .. 1 (full moon), sunAngle: 0 = sunrise, 0.25 = noon,
// pix: angle of one screen pixel, stars: star density slider (0 = no stars), milky: 1 = Milky Way on.
vec3 skyOverworld(vec3 d, vec3 sunDir, vec3 zenith, vec3 horizon, float rain, float moonLight, float sunAngle,
                  float time, float pix, float stars, float milky, float wet) {
    float h = max(d.y, 0.0);
    float sunE = sunDir.y;

    // Base gradient: deeper colour high up, pale haze towards the horizon.
    float haze = exp(-h * 5.0);
    vec3 col = mix(zenith * (1.0 - 0.15 * h), horizon, haze);

    // Night: a faint blue glow of the upper sky, so it is not pure black.
    float night = 1.0 - smoothstep(-0.18, 0.06, sunE);
    col += vec3(0.008, 0.015, 0.034) * (0.6 + 0.8 * moonLight) * night * (1.0 - haze);

    // Sun glow (Mie scattering): a halo around the sun, whiter high up and orange near the horizon.
    float cosS = max(dot(d, sunDir), 0.0);
    float sunUp = smoothstep(-0.10, 0.10, sunE) * smoothstep(0.02, 0.15, skyLuma(zenith));
    float lowSun = 1.0 - smoothstep(0.0, 0.45, abs(sunE));
    vec3 sunCol = mix(vec3(1.0, 0.92, 0.78), vec3(1.0, 0.52, 0.22), lowSun);
    // steady sun (SUN_STEADY): the wide parts of the halo are weaker, so that the sky does not light up around the sun when you look at it
    float mie = pow(cosS, 5.0) * mix(0.10, 0.07, SUN_STEADY) + pow(cosS, 28.0) * mix(0.28, 0.20, SUN_STEADY) + pow(cosS, 220.0) * 0.8;
    col += sunCol * mie * sunUp * (1.0 - 0.85 * rain) * SUN_BRIGHTNESS;

    // Sunrise / sunset: warm light along the horizon, strongest towards the sun, a rosy tint in the upper sky on that side.
    float twilight = lowSun * lowSun * smoothstep(-0.32, -0.04, sunE);
    vec2 dh = d.xz;
    vec2 sh = sunDir.xz;
    float az = max(dot(dh, sh) * inversesqrt(max(dot(dh, dh) * dot(sh, sh), 1.0e-6)), 0.0);
    float band = exp(-h * 4.2);
    vec3 warm = mix(vec3(0.80, 0.30, 0.45), vec3(1.0, 0.48, 0.16), az);
    float rain2 = 1.0 - 0.8 * rain;
    col += warm * band * (0.22 + 0.78 * az * az) * twilight * 1.05 * rain2;
    col += vec3(0.55, 0.22, 0.38) * pow(az, 3.0) * exp(-h * 1.8) * twilight * 0.20 * rain2;
    col = mix(col, col * vec3(1.06, 0.92, 1.12), twilight * (1.0 - haze) * 0.5);

    // Moon glow.
    float cosM = max(dot(d, -sunDir), 0.0);
    col += vec3(0.55, 0.66, 0.92) * (pow(cosM, 14.0) * 0.04 + pow(cosM, 140.0) * 0.14) * moonLight * night * (1.0 - rain) * MOON_BRIGHTNESS;

    // Sky Fantasy: dreamy violet and teal tones, strongest at dusk.
    if (SKY_FANTASY > 0.001) {
        vec3 fan = vec3(col.r * 1.05 + 0.02, col.g * 0.90, col.b * 1.20 + 0.02 * (1.0 - haze));
        fan += vec3(0.10, 0.02, 0.12) * twilight * band;
        col = mix(col, fan, SKY_FANTASY * 0.5);
    }

#ifdef SKY_DETAIL
    // Faint streaks of high haze, brightest in the day sky.
    {
        vec2 q = d.xz / (max(d.y, 0.0) + 0.25);
        float n = skyNoise(vec3(q * vec2(0.9, 3.5), time * 0.01)) * 0.65 + 0.35 * skyNoise(vec3(q * vec2(2.1, 8.0) + 4.0, time * 0.015));
        float streak = smoothstep(0.50, 0.80, n);
        col += mix(horizon, vec3(1.0), 0.4) * streak * 0.05 * smoothstep(0.1, 0.5, d.y) * smoothstep(-0.05, 0.2, sunE) * (1.0 - rain);
    }
#endif

#ifdef RAINBOWS
    col += skyRainbow(d, sunDir, wet, rain);
#endif
#ifdef ICE_HALO
    col += skyIceHalo(d, sunDir, rain, time);
#endif

    // Stars and Milky Way: only in a dark sky, not near the horizon haze, not in rain.
    float dark = 1.0 - smoothstep(-0.14, 0.0, sunE);
    float vis = dark * smoothstep(0.0, 0.22, d.y) * (1.0 - rain) * (1.0 - 0.35 * moonLight);
    if (vis > 0.002 && stars > 0.001) {
        vec3 c = skyCelestial(d, sunDir, sunAngle);
        float band2 = milky * skyMilkyBand(c);
        col += (skyStars(c, pix, time, stars, band2) * 1.15 + skyMilkyWay(c, band2) * milky) * vis;
    }
#ifdef SHOOTING_STARS
    col += skyShooting(d, time, pix) * dark * smoothstep(0.05, 0.3, d.y) * (1.0 - rain);
#endif
#ifdef AURORA
    col += skyAurora(d, time) * dark * (1.0 - rain);
#endif
    return clamp(col, 0.0, 1.0);
}

// The sky colour including the clouds. cam: world position of the camera, dither: 0..1 per pixel noise for the cloud steps.
vec3 skyWithClouds(vec3 d, vec3 sunDir, vec3 zenith, vec3 horizon, float rain, float moonLight, float sunAngle,
                   float time, float pix, float stars, float milky, float wet, vec3 cam, float dither, float thunder) {
    vec3 sky = skyOverworld(d, sunDir, zenith, horizon, rain, moonLight, sunAngle, time, pix, stars, milky, wet);
#ifdef ZEN_PROC_CLOUDS
    sky = cloudsOverSky(sky, d, cam, sunDir, zenith, horizon, rain, time, moonLight, dither, thunder);
#endif
    return sky;
}

// ---------------- sun and moon ----------------
// Round discs for the sun and the moon. Both return rgb and coverage: add rgb * coverage on top of the sky.
// d: unit view direction, radius: angular radius in radians.
vec4 skySun(vec3 d, vec3 sunDir, float radius) {
    float ang = length(d - sunDir);
    float r = ang / radius;
    float lowSun = 1.0 - smoothstep(0.0, 0.45, abs(sunDir.y));
    vec3 sunCol = mix(vec3(1.0, 0.96, 0.86), vec3(1.0, 0.62, 0.30), lowSun);
    float disc = 1.0 - smoothstep(0.90, 1.0, r);
    float limb = mix(0.88, 1.0, sqrt(max(1.0 - r * r, 0.0)));              // a little darker at the rim
    float halo = exp(-max(r - 1.0, 0.0) * 2.0) * 0.5 * (1.0 - smoothstep(0.10, 0.19, ang));
    return vec4(sunCol * mix(1.0, limb, disc) * SUN_BRIGHTNESS, clamp(disc + halo, 0.0, 1.0));
}

// Moon lit by the sun according to the moon phase (mp: 0 = full moon ... 4 = new moon ... 7), with dark maria.
vec4 skyMoon(vec3 d, vec3 moonDir, float radius, float mp) {
    if (dot(d, moonDir) < 0.9) return vec4(0.0);
    vec3 tx = normalize(cross(vec3(0.0, 1.0, 0.0), moonDir) + vec3(1.0e-4, 0.0, 0.0));
    vec3 ty = cross(moonDir, tx);
    vec3 off = d - moonDir * dot(d, moonDir);
    vec2 p = vec2(dot(off, tx), dot(off, ty)) / radius;
    float r2 = dot(p, p);
    float phaseAng = min(mp, 8.0 - mp) * 0.7853982;                        // 0 = full moon ... pi = new moon
    float side = (mp < 4.0) ? 1.0 : -1.0;                                  // waning: lit on the left, waxing: on the right
    vec3 lightDir = vec3(side * sin(phaseAng), 0.0, cos(phaseAng));
    vec3 n = vec3(p, sqrt(max(1.0 - r2, 0.0)));
    float lit = smoothstep(-0.04, 0.22, dot(n, lightDir));
    float maria = smoothstep(0.50, 0.62, skyFbm(n * 2.2 + 5.3));
    float crater = smoothstep(0.62, 0.72, skyNoise(n * 14.0 + 3.3));
    float albedo = mix(0.92, 0.36, maria) * (0.90 + 0.18 * skyNoise(n * 9.0 + 1.7)) * (1.0 - 0.14 * crater);
    float r = sqrt(r2);
    float disc = 1.0 - smoothstep(0.92, 1.0, r);
    float moonLight = 1.0 - min(mp, 8.0 - mp) / 4.0;
    float ang = length(d - moonDir);
    float halo = exp(-max(r - 1.0, 0.0) * 2.5) * 0.16 * moonLight * moonLight * (1.0 - smoothstep(0.08, 0.18, ang));
    vec3 moonCol = vec3(0.96, 0.95, 0.92) * albedo * (lit + 0.02) * 0.85 * MOON_BRIGHTNESS;
    vec3 col = mix(vec3(0.60, 0.70, 1.0), moonCol, disc);
    return vec4(col, clamp(disc * (0.12 + 0.88 * max(lit, moonLight)) + halo, 0.0, 1.0));   // a new moon is (almost) invisible
}

// ---------------- End sky ----------------
// The End sky is built from a background (void, nebulae, stars) and optional extras: black holes that bend the light,
// a ring world, a sea of gas clouds below, dust worlds, a shattered planet and close-up stars.

// Black hole: the ray is followed through the bent space around it (units: the horizon radius is 1), so the stars behind it
// are bent into rings, the disc shows its far side above the hole, and the middle is black.
// d: unit view direction (in / out: becomes the bent direction for whatever is behind), hdir: direction of the hole,
// scale: size factor, seed: tilt and colour variant. add: light of the disc and the photon ring, shadow: 0 where it is black.
void skyBlackHole(vec3 hdir, float scale, float seed, float time, inout vec3 d, inout vec3 add, inout float shadow) {
    float size = radians(BLACK_HOLE_SIZE * scale);                  // outer radius of the disc as seen from here
    if (dot(d, hdir) < cos(size * 3.0)) return;                     // far from the hole: nothing happens
    const float ROUT = 9.0;
    float dist = ROUT / tan(size);                                  // observer distance, so the disc looks 'size' wide
    vec3 wz = hdir;
    vec3 wx = normalize(cross(vec3(0.0, 1.0, 0.0), wz) + vec3(1.0e-4, 0.0, 0.0));
    vec3 wy = cross(wz, wx);
    float el = 0.20 + 0.28 * seed;                                  // how far above the disc plane the observer is
    float ce = cos(el);
    float se = sin(el);
    vec3 loc = vec3(dot(d, wx), dot(d, wy), dot(d, wz));
    vec3 rd = vec3(loc.x, loc.y * ce - loc.z * se, loc.y * se + loc.z * ce);       // ray direction in the disc frame (y = disc normal)
    vec3 ro = vec3(0.0, dist * se, -dist * ce);
    float b0 = length(cross(ro, rd));                               // closest distance of the straight ray to the hole
    if (b0 > 2.4 * ROUT) return;

    vec3 outDir;
    if (b0 > 1.5 * ROUT) {
        // far rays: only a small bend, fading out
        vec3 pc = ro - rd * dot(ro, rd);
        float alpha = 1.9 / b0 * smoothstep(2.4 * ROUT, 1.5 * ROUT, b0);
        outDir = normalize(rd - normalize(pc) * alpha);
    } else {
        vec3 p = ro + rd * (dist - 3.0 * ROUT);
        vec3 v = rd;
        float h2 = dot(cross(p, v), cross(p, v));
        float rmin = 1.0e9;
        float swallowed = 0.0;
        vec3 disc = vec3(0.0);
        for (int i = 0; i < 96; i++) {
            if (i >= BLACK_HOLE_QUALITY) break;
            float r2 = dot(p, p);
            float r = sqrt(r2);
            if (r < 1.0) { swallowed = 1.0; break; }
            if (r > 3.0 * ROUT && dot(p, v) > 0.0) break;
            rmin = min(rmin, r);
            float dt = 0.12 * r + 0.05;
            vec3 pn = p + v * dt;
#ifdef ACCRETION_DISC
            if (p.y * pn.y < 0.0) {
                vec3 q = mix(p, pn, p.y / (p.y - pn.y));
                float rr = length(q.xz);
                if (rr > 3.0 && rr < ROUT) {
                    float k = (rr - 3.0) / (ROUT - 3.0);
                    vec3 col = mix(vec3(1.0, 0.96, 0.88) * 1.8, vec3(1.0, 0.45, 0.12), smoothstep(0.0, 0.55, k));
                    col = mix(col, vec3(0.45, 0.10, 0.06), smoothstep(0.5, 1.0, k));
                    // the gas orbits: one side comes towards us (brighter), the other moves away
                    vec3 orbit = normalize(vec3(-q.z, 0.0, q.x));
                    float beam = clamp(1.0 + 0.55 * dot(orbit, -v), 0.2, 1.8);
                    // swirling clumps
                    float a = time * 0.9 / (rr * 0.6 + 0.3);
                    vec2 qr = vec2(q.x * cos(a) - q.z * sin(a), q.x * sin(a) + q.z * cos(a));
                    float clump = 0.65 + 0.7 * skyNoise(vec3(qr * 1.3, rr * 0.4));
                    float edge = smoothstep(3.0, 3.4, rr) * (1.0 - smoothstep(ROUT - 1.5, ROUT, rr));
                    disc += col * pow(1.0 - k, 1.4) * pow(beam, 2.5) * clump * edge * 0.9 * DISC_BRIGHTNESS;
                }
            }
#endif
            vec3 acc = -1.5 * h2 * p / (r2 * r2 * r);
            v = normalize(v + acc * dt);
            p = pn;
        }
        add += disc;
#ifdef BLACK_HOLE_GLOW
        add += vec3(1.0, 0.80, 0.55) * exp(-pow((rmin - 2.7) / 0.35, 2.0)) * 0.9 * (1.0 - swallowed);
#endif
        if (swallowed > 0.5) shadow = 0.0;
        outDir = v;
    }
    vec3 back = vec3(outDir.x, outDir.y * ce + outDir.z * se, -outDir.y * se + outDir.z * ce);
    d = normalize(wx * back.x + wy * back.y + wz * back.z);
}

// A huge ring with city lights. Returns colour + coverage.
vec4 skyRingWorld(vec3 d, float time) {
    vec3 n = normalize(vec3(0.35, 0.80, -0.50));
    float dd = dot(d, n);
    const float w = 0.045;
    if (abs(dd) > w) return vec4(0.0);
    vec3 u = normalize(cross(n, vec3(0.0, 1.0, 0.1)));
    vec3 vv = cross(n, u);
    float ang = atan(dot(d, vv), dot(d, u));
    float y = dd / w;                                                // -1 .. 1 across the ring
    float cov = smoothstep(1.0, 0.92, abs(y));
    float cell = floor(ang * 260.0);
    float row = floor(y * 5.0 + 5.0);
    float lights = step(0.86, skyHash(vec2(cell, row * 7.0))) * step(0.15, abs(y));
    vec3 col = vec3(0.09, 0.10, 0.15) * (0.7 + 0.3 * cos(y * 3.0));
    col += vec3(1.0, 0.78, 0.45) * lights * 0.9 * (0.8 + 0.2 * sin(time * 1.3 + cell));
    col += vec3(0.45, 0.55, 0.9) * smoothstep(0.07, 0.0, abs(abs(y) - 0.9)) * 0.5;
    return vec4(col * 0.85, cov);
}

// A glowing sea of gas far below the island. Returns colour + coverage.
vec4 skyCloudSea(vec3 d, float time) {
    if (d.y > -0.03) return vec4(0.0);
    float t = 1.0 / max(-d.y, 0.02);
    vec2 p = d.xz * t * 0.35 + vec2(time * 0.01, time * 0.006);
    float n = skyFbm(vec3(p, time * 0.02));
    float c = smoothstep(0.38, 0.75, n);
    vec3 col = mix(vec3(0.05, 0.02, 0.12), vec3(0.45, 0.15, 0.55), c) + vec3(0.10, 0.35, 0.50) * smoothstep(0.60, 0.90, n) * 0.5;
    return vec4(col * 0.55, smoothstep(-0.03, -0.20, d.y));
}

// Small far-away planets. Returns colour + coverage.
vec4 skyDustWorlds(vec3 d) {
    const float rows = 12.0;
    float lat = asin(clamp(d.y, -1.0, 1.0));
    float row = floor((lat + 1.5707963) * (rows / 3.1415927));
    float latC = (row + 0.5) * (3.1415927 / rows) - 1.5707963;
    float cols = max(floor(2.0 * rows * cos(latC) + 0.5), 1.0);
    float col = floor((atan(d.z, d.x) + 3.1415927) * (cols / 6.2831853));
    vec2 id = vec2(col, row) + 211.0;
    if (skyHash(id) > 0.16) return vec4(0.0);
    float latS = (row + 0.35 + 0.3 * skyHash(id + 5.5)) * (3.1415927 / rows) - 1.5707963;
    float lonS = (col + 0.35 + 0.3 * skyHash(id + 9.1)) * (6.2831853 / cols) - 3.1415927;
    vec3 pc = vec3(cos(latS) * cos(lonS), sin(latS), cos(latS) * sin(lonS));
    float rad = 0.018 + 0.040 * skyHash(id + 2.2);
    float cosA = dot(d, pc);
    if (cosA < 0.9) return vec4(0.0);
    vec3 off = d - pc * cosA;
    float r = length(off) / rad;
    if (r > 1.15) return vec4(0.0);
    vec3 n3 = off / rad + pc * sqrt(max(1.0 - r * r, 0.0));
    float lit = max(dot(n3, normalize(vec3(0.5, 0.6, 0.4))), 0.0) * 0.9 + 0.08;
    vec3 tint = mix(vec3(0.55, 0.30, 0.75), vec3(0.30, 0.65, 0.70), skyHash(id + 7.7));
    tint = mix(tint, vec3(0.80, 0.50, 0.35), step(0.8, skyHash(id + 1.3)));
    vec3 c = tint * lit * (0.75 + 0.5 * skyNoise(n3 * 4.0 + id.x));
    c += vec3(0.25, 0.30, 0.60) * pow(max(1.0 - sqrt(max(1.0 - r * r, 0.0)), 0.0), 3.0) * 0.5;
    return vec4(c, smoothstep(1.0, 0.90, r));
}

// A broken planet with glowing cracks and a few drifting pieces. Returns colour + coverage.
vec4 skyShatteredWorld(vec3 d, float time) {
    vec3 c = normalize(vec3(-0.30, 0.52, -0.80));
    const float rad = 0.16;
    float cosA = dot(d, c);
    if (cosA < cos(rad * 1.7)) return vec4(0.0);
    vec3 off = d - c * cosA;
    float r = length(off) / rad;
    vec3 n3 = off / rad + c * sqrt(max(1.0 - min(r, 1.0) * min(r, 1.0), 0.0));
    float body = smoothstep(1.0, 0.94, r);
    float rock = skyFbm(n3 * 3.0 + 1.3);
    float lit = 0.35 + 0.65 * max(dot(n3, normalize(vec3(0.4, 0.5, 0.3))), 0.0);
    float crackLine = smoothstep(0.045, 0.0, abs(skyFbm(n3 * 2.6 + 4.0) - 0.5));
    vec3 col = vec3(0.20, 0.15, 0.24) * (0.5 + rock) * lit;
    col += vec3(1.0, 0.42, 0.85) * crackLine * (0.9 + 0.2 * sin(time * 1.1 + n3.x * 6.0)) * 1.3;
    // drifting pieces around it
    vec2 g = (off / rad).xy;
    float piece = step(0.93, skyHash(floor(off.xz / rad * 9.0) + 31.0)) * smoothstep(1.0, 1.15, r) * (1.0 - smoothstep(1.4, 1.6, r));
    vec3 outc = col * body + vec3(0.25, 0.20, 0.30) * piece;
    return vec4(outc, max(body, piece));
}

// The background of the End sky: dark violet void, nebulae and stars. d: unit view direction, nebula: 0..1.
vec3 skyEndBase(vec3 d, float time, float pix, float stars, float nebula) {
    vec3 col = vec3(0.012, 0.008, 0.024) + vec3(0.010, 0.006, 0.016) * (0.5 + 0.5 * d.y);
    if (nebula > 0.001) {
#if END_SKY_QUALITY == 0
        float n1 = skyNoise(d * 2.1 + 1.7) * 1.2;
        float n2 = n1;
#else
        float n1 = skyFbm(d * 2.1 + 1.7);
        float n2 = skyFbm(d * 4.3 - n1 * 1.6 + 7.0);
#endif
        float cloud = smoothstep(0.30, 0.78, 0.65 * n1 + 0.55 * n2);
        vec3 neb = mix(vec3(0.34, 0.07, 0.52), vec3(0.05, 0.32, 0.44), smoothstep(0.30, 0.75, n2));
        col += neb * cloud * 0.40 * nebula;
        float rim = smoothstep(0.55, 0.9, n2) * cloud;
        col += vec3(0.55, 0.25, 0.65) * rim * 0.16 * nebula;
    }
    float band = nebula * exp(-pow(dot(d, normalize(vec3(0.2, 0.9, 0.4))), 2.0) * 14.0);
    vec3 st = skyStarLayer(d, 240.0, 0.12 * stars * (1.0 + 2.5 * band), 1.0, pix, 3.0, time, STAR_GLOW) * 0.7
            + skyStarLayer(d, 90.0, 0.11 * stars, 1.5, pix, 47.0, time, STAR_GLOW);
#if END_SKY_QUALITY >= 1
    st += skyStarLayer(d, 36.0, 0.10 * stars, 2.2, pix, 91.0, time, STAR_GLOW) * 1.1;
#endif
#if END_SKY_QUALITY >= 2
    st += skyStarLayer(d, 160.0, 0.10 * stars, 1.2, pix, 63.0, time, STAR_GLOW) * 0.6;
#endif
#ifdef STARRY_BACKGROUND
    st += skyStarLayer(d, 420.0, 0.35 * stars, 0.7, pix, 77.0, time, 0.0) * 0.35;
#endif
#ifdef CLOSEUP_STARS
    st += skyStarLayer(d, 26.0, 0.07 * stars, 6.0, pix, 133.0, time, 2.0 * STAR_GLOW + 1.0) * 3.0;
#endif
    col += st * 1.1;
    return col;
}

// The whole End sky. d: unit view direction.
vec3 skyEnd(vec3 d, float time, float pix, float stars, float nebula) {
    vec3 dBg = d;                         // direction used for everything behind the black holes
    vec3 hole = vec3(0.0);
    float shade = 1.0;
#ifdef BLACK_HOLE
    skyBlackHole(normalize(vec3(0.62, 0.30, -0.72)), 1.00, 0.0, time, dBg, hole, shade);
#if BLACK_HOLE_COUNT >= 2
    skyBlackHole(normalize(vec3(-0.74, 0.20, 0.64)), 0.75, 0.6, time, dBg, hole, shade);
#endif
#if BLACK_HOLE_COUNT >= 3
    skyBlackHole(normalize(vec3(0.10, 0.55, 0.83)), 0.60, 1.0, time, dBg, hole, shade);
#endif
#endif
    vec3 col = skyEndBase(dBg, time, pix, stars, nebula);
#ifdef DUST_WORLDS
    {
        vec4 w = skyDustWorlds(dBg);
        col = mix(col, w.rgb, w.a);
    }
#endif
#ifdef SHATTERED_WORLD
    {
        vec4 w = skyShatteredWorld(dBg, time);
        col = mix(col, w.rgb, w.a);
    }
#endif
#ifdef RING_WORLD
    {
        vec4 w = skyRingWorld(dBg, time);
        col = mix(col, w.rgb, w.a);
    }
#endif
#ifdef CLOUD_SEA
    {
        vec4 w = skyCloudSea(d, time);
        col = mix(col, w.rgb, w.a);
    }
#endif
    col = col * shade + hole;
    return clamp(col, 0.0, 1.0);
}
