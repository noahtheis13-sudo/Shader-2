package com.noahtheis13.rustperf.bridge;

import net.minecraft.client.gui.GuiGraphicsExtractor;
import net.minecraft.client.gui.components.Button;
import net.minecraft.client.gui.screens.Screen;
import net.minecraft.network.chat.Component;
import net.fabricmc.loader.api.FabricLoader;

import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Properties;
import java.util.function.BooleanSupplier;
import java.util.function.Consumer;
import java.util.function.IntSupplier;
import java.util.function.IntUnaryOperator;
import java.util.ArrayList;
import java.util.List;

public class RustPerfConfigScreen extends Screen {
    private final Screen parent;
    private boolean occlusionEnabled = true;
    private boolean skipInvisibleRebuilds = true;
    private int cullRadius = 2;
    private int logIntervalTicks = 100;
    private boolean adaptiveEnabled = true;
    private int targetFps = 60;
    private int maxBlockEntityTicks = 128;
    private int entityCullDistance = 48;
    private int frameBudgetMs = 8;
    private boolean aoEnabled = true;
    private boolean prefetchEnabled = true;
    private int prefetchDistance = 3;
    private int farEntityPeriod = 8;
    private boolean debugOverlayEnabled = true;
    private boolean fullbrightEnabled = false;
    private int fullbrightLevel = 15;
    private boolean smoothLightingEnabled = true;
    private int presetIndex = 0; // Medium, Low, High, Ultra
    private boolean fpsBoost = false;
    private static final String[] PRESETS = {"Medium", "Low", "High", "Ultra"};
    private final List<int[]> sectionHeaders = new ArrayList<>(); // {x, y}
    private final List<String> sectionTitles = new ArrayList<>();

    public RustPerfConfigScreen(Screen parent) {
        super(Component.literal("RustPerf Settings"));
        this.parent = parent;
    }

    private Path configFile() {
        return FabricLoader.getInstance().getConfigDir().resolve("rustperf.properties");
    }

    private void load() {
        Properties p = new Properties();
        try (InputStream in = Files.newInputStream(configFile())) {
            p.load(in);
        } catch (IOException ignored) {
        }
        occlusionEnabled = Boolean.parseBoolean(p.getProperty("occlusionEnabled", "true"));
        skipInvisibleRebuilds = Boolean.parseBoolean(p.getProperty("skipInvisibleRebuilds", "true"));
        cullRadius = Integer.parseInt(p.getProperty("cullRadius", "2"));
        logIntervalTicks = Integer.parseInt(p.getProperty("logIntervalTicks", "100"));
        adaptiveEnabled = Boolean.parseBoolean(p.getProperty("adaptiveEnabled", "true"));
        targetFps = Integer.parseInt(p.getProperty("targetFps", "60"));
        maxBlockEntityTicks = Integer.parseInt(p.getProperty("maxBlockEntityTicks", "128"));
        entityCullDistance = Integer.parseInt(p.getProperty("entityCullDistance", "48"));
        frameBudgetMs = Integer.parseInt(p.getProperty("frameBudgetMs", "8"));
        aoEnabled = Boolean.parseBoolean(p.getProperty("aoEnabled", "true"));
        prefetchEnabled = Boolean.parseBoolean(p.getProperty("prefetchEnabled", "true"));
        prefetchDistance = Integer.parseInt(p.getProperty("prefetchDistance", "3"));
        debugOverlayEnabled = Boolean.parseBoolean(p.getProperty("debugOverlayEnabled", "true"));
        fullbrightEnabled = Boolean.parseBoolean(p.getProperty("fullbrightEnabled", "false"));
        fullbrightLevel = Integer.parseInt(p.getProperty("fullbrightLevel", "15"));
        smoothLightingEnabled = Boolean.parseBoolean(p.getProperty("smoothLightingEnabled", "true"));
    }

    private void save() {
        Properties p = new Properties();
        p.setProperty("occlusionEnabled", Boolean.toString(occlusionEnabled));
        p.setProperty("skipInvisibleRebuilds", Boolean.toString(skipInvisibleRebuilds));
        p.setProperty("cullRadius", Integer.toString(cullRadius));
        p.setProperty("logIntervalTicks", Integer.toString(logIntervalTicks));
        p.setProperty("adaptiveEnabled", Boolean.toString(adaptiveEnabled));
        p.setProperty("targetFps", Integer.toString(targetFps));
        p.setProperty("maxBlockEntityTicks", Integer.toString(maxBlockEntityTicks));
        p.setProperty("entityCullDistance", Integer.toString(entityCullDistance));
        p.setProperty("frameBudgetMs", Integer.toString(frameBudgetMs));
        p.setProperty("aoEnabled", Boolean.toString(aoEnabled));
        p.setProperty("prefetchEnabled", Boolean.toString(prefetchEnabled));
        p.setProperty("prefetchDistance", Integer.toString(prefetchDistance));
        p.setProperty("farEntityPeriod", Integer.toString(farEntityPeriod));
        p.setProperty("debugOverlayEnabled", Boolean.toString(debugOverlayEnabled));
        p.setProperty("fullbrightEnabled", Boolean.toString(fullbrightEnabled));
        p.setProperty("fullbrightLevel", Integer.toString(fullbrightLevel));
        p.setProperty("smoothLightingEnabled", Boolean.toString(smoothLightingEnabled));
        try (OutputStream out = Files.newOutputStream(configFile())) {
            p.store(out, "RustPerf configuration (hot-reloaded by the native core)");
        } catch (IOException e) {
            RustPerfBridge.LOGGER.error("Failed to save rustperf.properties", e);
        }
    }

    @Override
    protected void init() {
        load();
        sectionHeaders.clear();
        sectionTitles.clear();
        int leftX = this.width / 2 - 158;
        int rightX = this.width / 2 + 8;
        int colW = 150;
        int top = 78;
        int yLeft = top;
        int yRight = top;

        // --- Left column: Rendering ---
        yLeft = section(leftX, yLeft, colW, "Rendering", "\u00A7b");
        yLeft = toggle(leftX, yLeft, colW, "Occlusion Culling", () -> occlusionEnabled, v -> occlusionEnabled = v);
        yLeft = toggle(leftX, yLeft, colW, "Skip Invisible Rebuilds", () -> skipInvisibleRebuilds, v -> skipInvisibleRebuilds = v);
        yLeft = cycle(leftX, yLeft, colW, "Cull Radius", () -> cullRadius, v -> v % 3 + 1, " (1-3)");
        yLeft = toggle(leftX, yLeft, colW, "Smooth AO", () -> aoEnabled, v -> aoEnabled = v);
        yLeft = toggle(leftX, yLeft, colW, "FullBright", () -> fullbrightEnabled, v -> fullbrightEnabled = v);
        yLeft = cycle(leftX, yLeft, colW, "FullBright Level", () -> fullbrightLevel, v -> v >= 15 ? 1 : v + 1, "/15");
        yLeft = toggle(leftX, yLeft, colW, "Smooth Lighting", () -> smoothLightingEnabled, v -> smoothLightingEnabled = v);

        // --- Left column: Entities & Streaming ---
        yLeft = section(leftX, yLeft + 6, colW, "Entities & Streaming", "\u00A7d");
        yLeft = cycle(leftX, yLeft, colW, "Entity Cull Distance", () -> entityCullDistance, v -> v >= 64 ? 16 : v + 8, " blocks");
        yLeft = toggle(leftX, yLeft, colW, "Chunk Prefetch", () -> prefetchEnabled, v -> prefetchEnabled = v);
        yLeft = cycle(leftX, yLeft, colW, "Prefetch Distance", () -> prefetchDistance, v -> v >= 8 ? 1 : v + 1, " chunks");
        yLeft = cycle(leftX, yLeft, colW, "Far Entity Period", () -> farEntityPeriod, v -> v >= 64 ? 2 : v * 2, " ticks");

        // --- Right column: Performance ---
        yRight = section(rightX, yRight, colW, "Performance", "\u00A7a");
        yRight = toggle(rightX, yRight, colW, "Adaptive Quality", () -> adaptiveEnabled, v -> adaptiveEnabled = v);
        yRight = cycle(rightX, yRight, colW, "Target FPS", () -> targetFps, v -> v >= 240 ? 30 : v + 30, "");
        yRight = cycle(rightX, yRight, colW, "Block-Entity Ticks", () -> maxBlockEntityTicks, v -> v >= 512 ? 32 : v * 2, "/tick");
        yRight = cycle(rightX, yRight, colW, "Frame Budget", () -> frameBudgetMs, v -> v >= 16 ? 2 : v * 2, " ms");
        yRight = cycle(rightX, yRight, colW, "Log Interval", () -> logIntervalTicks, v -> v == 100 ? 200 : v == 200 ? 400 : 100, " ticks");
        this.addRenderableWidget(Button.builder(
                Component.literal("Preset: " + PRESETS[presetIndex]),
                b -> {
                    presetIndex = (presetIndex + 1) % PRESETS.length;
                    applyPreset(PRESETS[presetIndex]);
                    b.setMessage(Component.literal("Preset: " + PRESETS[presetIndex]));
                }).bounds(rightX, yRight, colW, 20).build());
        yRight += 24;

        // --- Right column: Debug ---
        yRight = toggle(rightX, yRight, colW, "FPS Boost", () -> fpsBoost, v -> {
            fpsBoost = v;
            if (v) applyFpsBoost();
        });
        yRight = section(rightX, yRight + 6, colW, "Debug", "\u00A7e");
        yRight = toggle(rightX, yRight, colW, "F3 Debug Overlay", () -> debugOverlayEnabled, v -> debugOverlayEnabled = v);

        int bottom = Math.max(yLeft, yRight) + 10;
        this.addRenderableWidget(Button.builder(Component.literal("Done"), b -> onClose())
                .bounds(this.width / 2 - 158, bottom, 150, 20).build());
        this.addRenderableWidget(Button.builder(Component.literal("Reset to defaults"), b -> {
            occlusionEnabled = true;
            skipInvisibleRebuilds = true;
            cullRadius = 2;
            logIntervalTicks = 100;
            adaptiveEnabled = true;
            targetFps = 60;
            maxBlockEntityTicks = 128;
            entityCullDistance = 48;
            frameBudgetMs = 8;
            aoEnabled = true;
            prefetchEnabled = true;
            prefetchDistance = 3;
            debugOverlayEnabled = true;
            fullbrightEnabled = false;
            fullbrightLevel = 15;
            smoothLightingEnabled = true;
            save();
            this.rebuildWidgets();
        }).bounds(this.width / 2 + 8, bottom, 150, 20).build());
    }

    private void applyFpsBoost() {
        occlusionEnabled = true;
        skipInvisibleRebuilds = true;
        cullRadius = 3;
        logIntervalTicks = 200;
        adaptiveEnabled = true;
        targetFps = 90;
        maxBlockEntityTicks = 96;
        entityCullDistance = 32;
        frameBudgetMs = 6;
        aoEnabled = false;
        prefetchEnabled = true;
        prefetchDistance = 4;
        farEntityPeriod = 16;
        smoothLightingEnabled = false;
        save();
        this.rebuildWidgets();
    }

    private void applyPreset(String name) {
        switch (name) {
            case "Low" -> {
                adaptiveEnabled = false; occlusionEnabled = false; cullRadius = 1;
                entityCullDistance = 24; frameBudgetMs = 4; maxBlockEntityTicks = 64;
                prefetchDistance = 2;
            }
            case "High" -> {
                cullRadius = 3; entityCullDistance = 64; frameBudgetMs = 12;
                maxBlockEntityTicks = 256; prefetchDistance = 4;
            }
            case "Ultra" -> {
                cullRadius = 3; entityCullDistance = 96; frameBudgetMs = 16;
                maxBlockEntityTicks = 512; prefetchDistance = 8; aoEnabled = true;
            }
            default -> { // Medium = defaults
                occlusionEnabled = true; skipInvisibleRebuilds = true; cullRadius = 2;
                logIntervalTicks = 100; adaptiveEnabled = true; targetFps = 60;
                maxBlockEntityTicks = 128; entityCullDistance = 48; frameBudgetMs = 8;
                aoEnabled = true; prefetchEnabled = true; prefetchDistance = 3;
                debugOverlayEnabled = true; fullbrightEnabled = false; fullbrightLevel = 15;
                smoothLightingEnabled = true;
            }
        }
        save();
        this.rebuildWidgets();
    }

    private int section(int x, int y, int w, String title, String color) {
        sectionHeaders.add(new int[]{x, y - 12});
        sectionTitles.add(color + title);
        return y;
    }

    private int toggle(int x, int y, int w, String name, BooleanSupplier get, Consumer<Boolean> set) {
        this.addRenderableWidget(Button.builder(
                Component.literal(name + ": " + (get.getAsBoolean() ? "ON" : "OFF")),
                b -> {
                    set.accept(!get.getAsBoolean());
                    b.setMessage(Component.literal(name + ": " + (get.getAsBoolean() ? "ON" : "OFF")));
                }).bounds(x, y, w, 20).build());
        return y + 24;
    }

    private int cycle(int x, int y, int w, String name, IntSupplier get, IntUnaryOperator next, String suffix) {
        this.addRenderableWidget(Button.builder(
                Component.literal(name + ": " + get.getAsInt() + suffix),
                b -> {
                    int v = next.applyAsInt(get.getAsInt());
                    b.setMessage(Component.literal(name + ": " + v + suffix));
                    setCycleValue(name, v);
                }).bounds(x, y, w, 20).build());
        return y + 24;
    }

    private void setCycleValue(String name, int v) {
        switch (name) {
            case "Cull Radius" -> cullRadius = v;
            case "Entity Cull Distance" -> entityCullDistance = v;
            case "Prefetch Distance" -> prefetchDistance = v;
            case "Far Entity Period" -> farEntityPeriod = v;
            case "Target FPS" -> targetFps = v;
            case "Block-Entity Ticks" -> maxBlockEntityTicks = v;
            case "Frame Budget" -> frameBudgetMs = v;
            case "Log Interval" -> logIntervalTicks = v;
            case "FullBright Level" -> fullbrightLevel = v;
            default -> { }
        }
    }

    @Override
    public void onClose() {
        save();
        this.minecraft.setScreenAndShow(parent);
    }

    @Override
    public void extractRenderState(GuiGraphicsExtractor graphics, int mouseX, int mouseY, float delta) {
        super.extractRenderState(graphics, mouseX, mouseY, delta);
        graphics.centeredText(this.font, this.title, this.width / 2, 24, 0xFFFFFF);
        graphics.centeredText(this.font,
                Component.literal("Native Rust core — changes are hot-reloaded"), this.width / 2, 40, 0xAAAAAA);
        for (int i = 0; i < sectionHeaders.size(); i++) {
            int[] pos = sectionHeaders.get(i);
            graphics.text(this.font, sectionTitles.get(i), pos[0], pos[1], 0xFFFFFFFF, true);
        }
        // Config validation warnings from the Rust core (Config::validate)
        try {
            String warnings = RustPerfBridge.nativeConfigWarnings(configFile().toString());
            if (warnings != null && !warnings.isEmpty() && !warnings.equals("config OK")) {
                int wy = 52;
                for (String w : warnings.split("\n")) {
                    graphics.centeredText(this.font, Component.literal(w), this.width / 2, wy, 0xFFFFAA00);
                    wy += 9;
                }
            }
        } catch (UnsatisfiedLinkError ignored) {
            // native core not loaded: skip warnings
        }
        // Live RustPerf stats (same data as the F3 overlay), bottom of the screen
        try {
            String live = RustPerfBridge.nativeDebugLines();
            if (live != null && !live.isEmpty()) {
                int ly = this.height - 8 - 9 * 6;
                for (String line : live.split("\n")) {
                    graphics.text(this.font, line, 4, ly, 0xFF55FFFF, true);
                    ly += 9;
                }
            }
        } catch (UnsatisfiedLinkError ignored) {
            // native core not loaded: skip live stats
        }
        // Profiler hotspots (sorted by total time) above the live stats
        try {
            String report = RustPerfBridge.nativeProfilerReport();
            if (report != null && !report.isEmpty()) {
                int py = this.height - 8 - 9 * 9;
                for (String line : report.split("\n").length > 4 ? java.util.Arrays.copyOf(report.split("\n"), 4) : report.split("\n")) {
                    graphics.text(this.font, line, 4, py, 0xFFAA55FF, true);
                    py += 9;
                }
            }
        } catch (UnsatisfiedLinkError ignored) {
            // native core not loaded: skip profiler
        }
    }
}
