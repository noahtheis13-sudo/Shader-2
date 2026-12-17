package com.noahtheis13.rustperf.config;

import com.noahtheis13.rustperf.RustPerfMod;
import net.fabricmc.loader.api.FabricLoader;

import java.io.InputStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Properties;

public final class RustPerfConfig {
    private static boolean cullEnabled = true;
    private static boolean occlusionEnabled = true;
    private static boolean hudEnabled = true;
    private static boolean skipInvisibleRebuilds = true;
    private static int cullRadius = 2;
    private static int logIntervalTicks = 100;

    private RustPerfConfig() {
    }

    public static void load() {
        try {
            Path file = FabricLoader.getInstance().getConfigDir().resolve("rustperf.properties");
            Properties p = new Properties();
            if (Files.exists(file)) {
                try (InputStream in = Files.newInputStream(file)) {
                    p.load(in);
                }
            }
            cullEnabled = Boolean.parseBoolean(p.getProperty("cullEnabled", "true"));
            occlusionEnabled = Boolean.parseBoolean(p.getProperty("occlusionEnabled", "true"));
            hudEnabled = Boolean.parseBoolean(p.getProperty("hudEnabled", "true"));
            skipInvisibleRebuilds = Boolean.parseBoolean(p.getProperty("skipInvisibleRebuilds", "true"));
            cullRadius = clamp(Integer.parseInt(p.getProperty("cullRadius", "2")), 1, 3);
            logIntervalTicks = clamp(Integer.parseInt(p.getProperty("logIntervalTicks", "100")), 20, 1200);
        } catch (Exception e) {
            RustPerfMod.LOGGER.warn("Could not load config/rustperf.properties, using defaults", e);
        }
    }

    private static int clamp(int v, int min, int max) {
        return Math.max(min, Math.min(max, v));
    }

    public static boolean cullEnabled() {
        return cullEnabled;
    }

    public static boolean occlusionEnabled() {
        return occlusionEnabled;
    }

    public static boolean hudEnabled() {
        return hudEnabled;
    }

    public static boolean skipInvisibleRebuilds() {
        return skipInvisibleRebuilds;
    }

    public static int cullRadius() {
        return cullRadius;
    }

    public static int logIntervalTicks() {
        return logIntervalTicks;
    }
}
