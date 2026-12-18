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
    private boolean debugOverlayEnabled = true;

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
        p.setProperty("debugOverlayEnabled", Boolean.toString(debugOverlayEnabled));
        try (OutputStream out = Files.newOutputStream(configFile())) {
            p.store(out, "RustPerf configuration (hot-reloaded by the native core)");
        } catch (IOException e) {
            RustPerfBridge.LOGGER.error("Failed to save rustperf.properties", e);
        }
    }

    @Override
    protected void init() {
        load();
        int centerX = this.width / 2;
        int y = 60;
        this.addRenderableWidget(Button.builder(
                Component.literal("Occlusion Culling: " + (occlusionEnabled ? "ON" : "OFF")),
                b -> {
                    occlusionEnabled = !occlusionEnabled;
                    b.setMessage(Component.literal("Occlusion Culling: " + (occlusionEnabled ? "ON" : "OFF")));
                }).bounds(centerX - 150, y, 300, 20).build());
        y += 26;
        this.addRenderableWidget(Button.builder(
                Component.literal("Skip Invisible Rebuilds: " + (skipInvisibleRebuilds ? "ON" : "OFF")),
                b -> {
                    skipInvisibleRebuilds = !skipInvisibleRebuilds;
                    b.setMessage(Component.literal("Skip Invisible Rebuilds: " + (skipInvisibleRebuilds ? "ON" : "OFF")));
                }).bounds(centerX - 150, y, 300, 20).build());
        y += 26;
        this.addRenderableWidget(Button.builder(
                Component.literal("Cull Radius: " + cullRadius + " (1-3)"),
                b -> {
                    cullRadius = cullRadius % 3 + 1;
                    b.setMessage(Component.literal("Cull Radius: " + cullRadius + " (1-3)"));
                }).bounds(centerX - 150, y, 300, 20).build());
        y += 26;
        this.addRenderableWidget(Button.builder(
                Component.literal("Log Interval: " + logIntervalTicks + " ticks"),
                b -> {
                    logIntervalTicks = logIntervalTicks == 100 ? 200 : logIntervalTicks == 200 ? 400 : 100;
                    b.setMessage(Component.literal("Log Interval: " + logIntervalTicks + " ticks"));
                }).bounds(centerX - 150, y, 300, 20).build());
        y += 26;
        this.addRenderableWidget(Button.builder(
                Component.literal("Adaptive Quality: " + (adaptiveEnabled ? "ON" : "OFF")),
                b -> {
                    adaptiveEnabled = !adaptiveEnabled;
                    b.setMessage(Component.literal("Adaptive Quality: " + (adaptiveEnabled ? "ON" : "OFF")));
                }).bounds(centerX - 150, y, 300, 20).build());
        y += 26;
        this.addRenderableWidget(Button.builder(
                Component.literal("Target FPS: " + targetFps),
                b -> {
                    targetFps = targetFps >= 240 ? 30 : targetFps + 30;
                    b.setMessage(Component.literal("Target FPS: " + targetFps));
                }).bounds(centerX - 150, y, 300, 20).build());
        y += 26;
        this.addRenderableWidget(Button.builder(
                Component.literal("Block-Entity Ticks/Tick: " + maxBlockEntityTicks),
                b -> {
                    maxBlockEntityTicks = maxBlockEntityTicks >= 512 ? 32 : maxBlockEntityTicks * 2;
                    b.setMessage(Component.literal("Block-Entity Ticks/Tick: " + maxBlockEntityTicks));
                }).bounds(centerX - 150, y, 300, 20).build());
        y += 26;
        this.addRenderableWidget(Button.builder(
                Component.literal("Entity Cull Distance: " + entityCullDistance + " blocks"),
                b -> {
                    entityCullDistance = entityCullDistance >= 64 ? 16 : entityCullDistance + 8;
                    b.setMessage(Component.literal("Entity Cull Distance: " + entityCullDistance + " blocks"));
                }).bounds(centerX - 150, y, 300, 20).build());
        y += 26;
        this.addRenderableWidget(Button.builder(
                Component.literal("Frame Budget: " + frameBudgetMs + " ms (1% low Schutz)"),
                b -> {
                    frameBudgetMs = frameBudgetMs >= 16 ? 2 : frameBudgetMs * 2;
                    b.setMessage(Component.literal("Frame Budget: " + frameBudgetMs + " ms (1% low Schutz)"));
                }).bounds(centerX - 150, y, 300, 20).build());
        y += 26;
        this.addRenderableWidget(Button.builder(
                Component.literal("Ambient Occlusion (Smooth AO): " + (aoEnabled ? "ON" : "OFF")),
                b -> {
                    aoEnabled = !aoEnabled;
                    b.setMessage(Component.literal("Ambient Occlusion (Smooth AO): " + (aoEnabled ? "ON" : "OFF")));
                }).bounds(centerX - 150, y, 300, 20).build());
        y += 26;
        this.addRenderableWidget(Button.builder(
                Component.literal("Chunk Prefetch: " + (prefetchEnabled ? "ON" : "OFF")),
                b -> {
                    prefetchEnabled = !prefetchEnabled;
                    b.setMessage(Component.literal("Chunk Prefetch: " + (prefetchEnabled ? "ON" : "OFF")));
                }).bounds(centerX - 150, y, 300, 20).build());
        y += 26;
        this.addRenderableWidget(Button.builder(
                Component.literal("Prefetch Distance: " + prefetchDistance + " chunks"),
                b -> {
                    prefetchDistance = prefetchDistance >= 8 ? 1 : prefetchDistance + 1;
                    b.setMessage(Component.literal("Prefetch Distance: " + prefetchDistance + " chunks"));
                }).bounds(centerX - 150, y, 300, 20).build());
        y += 26;
        this.addRenderableWidget(Button.builder(
                Component.literal("F3 Debug Overlay: " + (debugOverlayEnabled ? "ON" : "OFF")),
                b -> {
                    debugOverlayEnabled = !debugOverlayEnabled;
                    b.setMessage(Component.literal("F3 Debug Overlay: " + (debugOverlayEnabled ? "ON" : "OFF")));
                }).bounds(centerX - 150, y, 300, 20).build());
        y += 40;
        this.addRenderableWidget(Button.builder(Component.literal("Done"), b -> onClose())
                .bounds(centerX - 150, y, 145, 20).build());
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
            save();
            this.rebuildWidgets();
        }).bounds(centerX + 5, y, 145, 20).build());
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
    }
}
