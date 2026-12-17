package com.noahtheis13.rustperf.hud;

import com.noahtheis13.rustperf.config.RustPerfConfig;
import com.noahtheis13.rustperf.nativebridge.NativeBridge;
import com.noahtheis13.rustperf.perf.ChunkCuller;
import com.noahtheis13.rustperf.perf.ChunkTracker;
import com.noahtheis13.rustperf.perf.FrameStats;
import com.noahtheis13.rustperf.perf.RebuildStats;
import net.fabricmc.fabric.api.client.rendering.v1.HudRenderCallback;
import net.minecraft.client.MinecraftClient;
import net.minecraft.client.gui.DrawContext;
import net.minecraft.client.render.RenderTickCounter;
import net.minecraft.text.Text;

public final class RustPerfHud implements HudRenderCallback {
    private static final int COLOR = 0xFF55FF55;

    private int frameCount;
    private long windowStart = System.currentTimeMillis();
    private int fps;

    @Override
    public void onHudRender(DrawContext drawContext, RenderTickCounter tickCounter) {
        frameCount++;
        long now = System.currentTimeMillis();
        if (now - windowStart >= 1000) {
            fps = (int) (frameCount * 1000L / (now - windowStart));
            frameCount = 0;
            windowStart = now;
        }

        MinecraftClient client = MinecraftClient.getInstance();
        int y = 5;
        y = line(drawContext, client, "RustPerf (native Rust core)", y);
        y = line(drawContext, client, "FPS: " + fps + String.format(" | render avg %.2f ms", FrameStats.avgRenderMs()), y);
        y = line(drawContext, client, "Native: " + (NativeBridge.isLoaded() ? "loaded, ABI " + NativeBridge.nativeVersion() : "NOT loaded"), y);
        y = line(drawContext, client, "Loaded chunks: " + ChunkTracker.loadedCount(), y);
        y = line(drawContext, client, String.format("Mesh rebuilds: %d (skipped invisible: %d)",
            RebuildStats.rebuilds(), RebuildStats.skipped()), y);
        int[] last = ChunkCuller.lastResult();
        if (last != null) {
            y = line(drawContext, client, String.format("Cull @(%d,%d): frustum %d/%d | occlusion %d/%d",
                last[3], last[4], last[1], last[0], last[2], last[0]), y);
            y = line(drawContext, client, String.format("Newly visible since last run: frustum %d | occlusion %d",
                ChunkCuller.lastFrustumDelta(), ChunkCuller.lastOcclusionDelta()), y);
        }
        if (!RustPerfConfig.cullEnabled() || !RustPerfConfig.occlusionEnabled()) {
            y = line(drawContext, client, "(some culling disabled in config)", y);
        }
    }

    private static int line(DrawContext ctx, MinecraftClient client, String text, int y) {
        ctx.drawTextWithShadow(client.textRenderer, Text.literal(text), 5, y, COLOR);
        return y + 10;
    }
}
