package com.noahtheis13.rustperf.perf;

import com.noahtheis13.rustperf.RustPerfMod;
import com.noahtheis13.rustperf.nativebridge.NativeBridge;
import net.minecraft.client.MinecraftClient;
import net.minecraft.client.render.GameRenderer;
import net.minecraft.util.math.ChunkPos;
import net.minecraft.util.math.Vec3d;

import java.util.ArrayList;
import java.util.List;

public final class ChunkCuller {
    private static final int RADIUS = 2;
    private static final int MAX_CHUNKS = (2 * RADIUS + 1) * (2 * RADIUS + 1);
    private static final double NEAR = 0.05;
    private static final double FAR = 512.0;

    private ChunkCuller() {
    }

    public static void onClientTick(MinecraftClient client) {
        if (!NativeBridge.isLoaded() || client.world == null || client.player == null) {
            return;
        }
        if (client.age % 100 != 0) {
            return;
        }

        ChunkPos center = client.player.getChunkPos();
        List<ChunkPos> chunks = new ArrayList<>(MAX_CHUNKS);
        for (int dx = -RADIUS; dx <= RADIUS; dx++) {
            for (int dz = -RADIUS; dz <= RADIUS; dz++) {
                chunks.add(new ChunkPos(center.x + dx, center.z + dz));
            }
        }

        Vec3d cam = client.gameRenderer.getCamera().getPos();
        float yaw = client.player.getYaw();
        float pitch = client.player.getPitch();
        GameRenderer renderer = client.gameRenderer;
        double fovDeg = renderer.getFov(client.gameRenderer.getCamera(), 0.0f, true);
        double aspect = (double) client.getWindow().getWidth() / client.getWindow().getHeight();
        double tanHalfV = Math.tan(Math.toRadians(fovDeg) / 2.0);
        double tanHalfH = tanHalfV * aspect;

        double[] planes = FrustumUtil.buildPlanes(
            cam.x, cam.y, cam.z,
            Math.toRadians(yaw), Math.toRadians(pitch),
            tanHalfH, tanHalfV, NEAR, FAR);

        int[] xs = new int[chunks.size()];
        int[] zs = new int[chunks.size()];
        for (int i = 0; i < chunks.size(); i++) {
            xs[i] = chunks.get(i).x;
            zs[i] = chunks.get(i).z;
        }

        long visibleMask = NativeBridge.cullChunks(planes, xs, zs);
        int visible = Long.bitCount(visibleMask);
        RustPerfMod.LOGGER.debug("Native cull: {}/{} chunks visible around ({}, {})",
            visible, chunks.size(), center.x, center.z);
    }
}
