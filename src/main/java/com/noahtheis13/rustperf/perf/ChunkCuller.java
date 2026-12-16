package com.noahtheis13.rustperf.perf;

import com.noahtheis13.rustperf.RustPerfMod;
import com.noahtheis13.rustperf.nativebridge.NativeBridge;
import net.minecraft.client.MinecraftClient;
import net.minecraft.util.math.ChunkPos;
import net.minecraft.util.math.Vec3d;

import java.util.ArrayList;
import java.util.List;

public final class ChunkCuller {
    private static final int RADIUS = 2;
    private static final int MAX_CHUNKS = (2 * RADIUS + 1) * (2 * RADIUS + 1);
    private static final double NEAR = 0.05;
    private static final double FAR = 512.0;

    private static int tickCounter;

    private ChunkCuller() {
    }

    public static void onClientTick(MinecraftClient client) {
        tickCounter++;
        if (tickCounter % 100 != 0) {
            return;
        }
        int[] result = runCull(client);
        if (result != null) {
            RustPerfMod.LOGGER.debug("Native cull: {}/{} chunks visible around ({}, {})",
                result[1], result[0], result[2], result[3]);
        }
    }

    public static int[] runCull(MinecraftClient client) {
        if (!NativeBridge.isLoaded() || client.world == null || client.player == null) {
            return null;
        }

        ChunkPos center = client.player.getChunkPos();
        List<ChunkPos> chunks = new ArrayList<>(MAX_CHUNKS);
        for (int dx = -RADIUS; dx <= RADIUS; dx++) {
            for (int dz = -RADIUS; dz <= RADIUS; dz++) {
                chunks.add(new ChunkPos(center.x + dx, center.z + dz));
            }
        }

        Vec3d cam = client.gameRenderer.getCamera().getPos();
        double yawRad = Math.toRadians(client.player.getYaw());
        double pitchRad = Math.toRadians(client.player.getPitch());
        double fovDeg = client.options.getFov().getValue();
        double aspect = (double) client.getWindow().getWidth() / client.getWindow().getHeight();
        double tanHalfV = Math.tan(Math.toRadians(fovDeg) / 2.0);
        double tanHalfH = tanHalfV * aspect;

        double[] planes = FrustumUtil.buildPlanes(
            cam.x, cam.y, cam.z, yawRad, pitchRad, tanHalfH, tanHalfV, NEAR, FAR);

        int[] xs = new int[chunks.size()];
        int[] zs = new int[chunks.size()];
        for (int i = 0; i < chunks.size(); i++) {
            xs[i] = chunks.get(i).x;
            zs[i] = chunks.get(i).z;
        }

        long visibleMask = NativeBridge.cullChunks(planes, xs, zs);
        return new int[]{chunks.size(), Long.bitCount(visibleMask), center.x, center.z};
    }
}
