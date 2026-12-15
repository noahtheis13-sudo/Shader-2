// Zen240 - the air of the Overworld: haze, aerial perspective, rain / snow fog, dawn fog banks, valley and shore mist,
// swamp fog, night air, cave fog. A post process in the final pass, so it covers terrain, mobs, particles ...
// Include after final_uniforms, common and fx_common. Only for the Overworld (not ZEN_NETHER / ZEN_END).
#if !defined(ZEN_NETHER) && !defined(ZEN_END)
#define ZEN_OVERWORLD

// sky: nothing was drawn there (the far end of the view). The sky carries its own atmosphere, so it is left alone.
vec3 applyAtmosphere(vec3 c, vec3 viewPos, vec3 feet, vec3 world, bool sky) {
    if (sky || isEyeInWater != 0) return c;
    float dist = length(viewPos);
    vec3 dirW = feet / max(length(feet), 0.001);
    float t = frameTimeCounter;
    float elev = zSunElevation();
    float day = zDayFactor();
    vec3 sunW = normalize(mat3(gbufferModelViewInverse) * sunPosition);
    float lowSun = 1.0 - smoothstep(0.0, 0.45, abs(sunW.y));
    vec3 sunCol = mix(vec3(1.0, 0.95, 0.82), vec3(1.0, 0.55, 0.25), lowSun);
    float rainB = rainStrength * zRainBreaks(t);

    // The colour of the air: the biome's own fog colour (Biome Air Color), or a neutral sky blue with the same brightness.
    float fl = zLuma(fogColor);
    vec3 neutral = vec3(0.60, 0.72, 0.90) * (fl / 0.70);
    vec3 air = neutral;
#ifdef BIOME_AIR_COLOR
    air = mix(neutral, fogColor, clamp(BIOME_AIR_STRENGTH, 0.0, 1.0));
    air = mix(vec3(zLuma(air)), air, 1.0 + max(BIOME_AIR_STRENGTH - 1.0, 0.0));
#endif

    // Distance haze (with Distant Air: more of it for things very far away), glowing towards the sun.
    float k = 0.0009 * DISTANCE_HAZE * (1.0 + (DISTANT_AIR - 1.0) * smoothstep(150.0, 400.0, dist));
    vec3 hcol = air;
#ifdef HAZE_GLOW
    float sd = max(dot(dirW, sunW), 0.0);
    hcol += sunCol * (pow(sd, 5.0) * 0.30 + pow(sd, 24.0) * 0.35) * HAZE_GLOW_STRENGTH * day * (1.0 - rainStrength);
#endif
    c = mix(c, hcol, clamp(1.0 - exp(-dist * k), 0.0, 0.85));
#ifdef AERIAL_PERSPECTIVE
    // distant things lose contrast and turn bluish
    c = mix(c, vec3(zLuma(c)) * vec3(0.92, 0.98, 1.10), (1.0 - exp(-dist * 0.0012)) * 0.35 * day);
#endif
#if WORLD_EDGE_FOG > 0
    // the edge of the loaded world melts into the horizon
    float edgeF = smoothstep(0.40, 0.90, dist / min(far, 400.0));
    c = mix(c, air, edgeF * ((WORLD_EDGE_FOG == 2) ? 0.55 : 0.20));
#endif

    // Rain: grey fog and a mist close to the ground; snow: whiteout.
#ifndef ZEN_KEEP_WEATHER
    {
        float snowW = 0.0;
#ifdef PPT_SNOW
        if (biome_precipitation == PPT_SNOW) snowW = 1.0;
#endif
        vec3 rcol = mix(fogColor, vec3(zLuma(fogColor)), 0.5);
        c = mix(c, rcol, clamp(1.0 - exp(-dist * 0.012 * RAIN_FOG * rainB * (1.0 - snowW)), 0.0, 0.9));
        float lowF = exp(-max(world.y - (cameraPosition.y - 1.6), 0.0) * 0.15);
        c = mix(c, rcol * 1.05, (1.0 - exp(-dist * 0.02 * RAIN_MIST * rainB)) * lowF * 0.45);
        c = mix(c, vec3(0.85, 0.88, 0.93) * clamp(fl * 1.2, 0.2, 1.0), (1.0 - exp(-dist * 0.02 * SNOW_FOG * rainB * snowW)) * 0.85);
    }
#endif

    float morning = 0.0;
#ifdef DAWN_FOG
    {
        // fog banks lying in the low ground at sunrise, burning off during the morning
        float a = fract(sunAngle + 0.04);
        morning = smoothstep(0.0, 0.03, a) * (1.0 - smoothstep(0.04, 0.14, a));
        float bank = smoothstep(0.30, 0.75, zNoise2(world.xz * 0.012 + vec2(t * 0.004, 0.0)));
        float lowG = exp(-max(world.y - 62.0, 0.0) * 0.10);
        c = mix(c, mix(air, vec3(1.0), 0.35), (1.0 - exp(-dist * 0.018 * morning * bank * lowG)) * 0.75);
    }
#endif

    // Fog that pools in low ground below sea level, and a thin mist over the water at sunrise and sunset.
    float calm = 1.0 - rainStrength;
    c = mix(c, air * 0.9, (1.0 - exp(-dist * 0.004 * VALLEY_FOG * smoothstep(66.0, 48.0, world.y))) * 0.5 * day * calm);
    float shore = exp(-abs(world.y - 64.0) * 0.5);
    c = mix(c, mix(air, vec3(1.0), 0.4), (1.0 - exp(-dist * 0.012 * SHORE_MIST * shore * lowSun * step(-0.05, elev))) * 0.5 * calm);

#ifdef BIOME_SWAMP
    {
        bool swamp = (biome == BIOME_SWAMP);
#ifdef BIOME_MANGROVE_SWAMP
        swamp = swamp || (biome == BIOME_MANGROVE_SWAMP);
#endif
        if (swamp) c = mix(c, vec3(0.35, 0.42, 0.33) * clamp(fl * 1.3, 0.15, 1.0), 1.0 - exp(-dist * 0.012 * SWAMP_FOG));
    }
#endif

    // Night: a blue tint over everything and a dark blue haze.
    float night = 1.0 - day;
    c *= mix(vec3(1.0), vec3(0.80, 0.90, 1.15), night * 0.5 * NIGHT_AIR_TINT);
    c = mix(c, vec3(0.018, 0.030, 0.070), (1.0 - exp(-dist * 0.0018 * NIGHT_FOG)) * night * 0.55);

    // Caves: dark fog that hides the far end; far below the surface a teal-black fog (the Deep Dark).
    float cave = 1.0 - smoothstep(0.05, 0.40, zEyeSky());
    vec3 caveCol = vec3(0.010, 0.012, 0.016);
    float caveAmt = 1.0 - exp(-dist * 0.030 * CAVE_FOG);
#ifdef DEEP_DARK_FOG
    float deep = smoothstep(0.0, -20.0, cameraPosition.y);
    caveCol = mix(caveCol, vec3(0.000, 0.035, 0.040), deep);
    caveAmt = mix(caveAmt, 1.0 - exp(-dist * 0.05), deep);
#endif
    c = mix(c, caveCol, caveAmt * cave * 0.8);
    return c;
}
#endif
