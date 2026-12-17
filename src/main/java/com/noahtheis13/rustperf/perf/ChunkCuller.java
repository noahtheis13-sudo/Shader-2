package com.noahtheis13.rustperf.perf;

import com.noahtheis13.rustperf.RustPerfMod;
import com.noahtheis13.rustperf.config.RustPerfConfig;
import com.noahtheis13.rustperf.nativebridge.NativeBridge;
import net.minecraft.client.MinecraftClient;
import net.minecraft.util.math.ChunkPos;
import net.minecraft.util.math.Vec3d;
import net.minecraft.world.Heightmap;

import java.util.ArrayList;
import java.util.List;

public final class ChunkCuller {
    private static final double NEAR = 0.05;
    private static final double FAR = 512.0;

    private static int tickCounter;
    private static volatile int[] lastResult;
    private static long prevFrustumMask;
    private static long prevOcclusionMask;
    private static volatile int lastFrustumDelta;
    private static volatile int lastOcclusionDelta;
    private static volatile long lastFrustumMask;
    private static volatile long lastOcclusionMask;
    private static volatile int lastCenterX;
    private static volatile int lastCenterZ;
    private static volatile int lastRadius;

    private ChunkCuller() {
    }

    public static boolean isChunkVisible(int chunkX, int chunkZ) {
        int cx = lastCenterX;
        int cz = lastCenterZ;
        int r = lastRadius;
        if (Math.abs(chunkX - cx) > r || Math.abs(chunkZ - cz) > r) {
            return true;
        }
        int idx = (chunkX - (cx - r)) * (2 * r + 1) + (chunkZ - (cz - r));
        boolean frustumVisible = (lastFrustumMask & (1L << idx)) != 0;
        if (!RustPerfConfig.occlusionEnabled()) {
            return frustumVisible;
        }
        boolean occlusionVisible = (lastOcclusionMask & (1L << idx)) != 0;
        return frustumVisible && occlusionVisible;
    }

    public static int[] lastResult() {
        return lastResult;
    }

    public static int lastFrustumDelta() {
        return lastFrustumDelta;
    }

    public static int lastOcclusionDelta() {
        return lastOcclusionDelta;
    }

    public static void onClientTick(MinecraftClient client) {
        tickCounter++;
        if (tickCounter % RustPerfConfig.logIntervalTicks() != 0) {
            return;
        }
        int[] result = runCull(client);
        if (result != null) {
            RustPerfMod.LOGGER.debug(
                "Native cull around ({}, {}): frustum {}/{} | occlusion {}/{}",
                result[3], result[4], result[1], result[0], result[2], result[0]);
        }
    }

    public static int[] runCull(MinecraftClient client) {
        if (!NativeBridge.isLoaded() || client.world == null || client.player == null) {
            return null;
        }

        int radius = RustPerfConfig.cullRadius();
        int side = 2 * radius + 1;
        int maxChunks = side * side;
        ChunkPos center = client.player.getChunkPos();
        List<ChunkPos> chunks = new ArrayList<>(maxChunks);
        for (int dx = -radius; dx <= radius; dx++) {
            for (int dz = -radius; dz <= radius; dz++) {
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

        long frustumMask = 0;
        int frustumVisible = 0;
        if (RustPerfConfig.cullEnabled()) {
            frustumMask = NativeBridge.cullChunks(planes, xs, zs);
            frustumVisible = Long.bitCount(frustumMask);
        }

        long occlusionMask = 0;
        int occlusionVisible = 0;
        if (RustPerfConfig.occlusionEnabled()) {
            int[] heightmap = buildHeightmap(client, center, radius);
            if (heightmap != null) {
                int w = side * 16;
                occlusionMask = NativeBridge.occlusionCull(
                    heightmap, w, w,
                    (center.x - radius) * 16, (center.z - radius) * 16,
                    cam.x, cam.y, cam.z, xs, zs);
                occlusionVisible = Long.bitCount(occlusionMask);
            }
        }

        lastFrustumDelta = Long.bitCount(NativeBridge.diffMasks(prevFrustumMask, frustumMask));
        lastOcclusionDelta = Long.bitCount(NativeBridge.diffMasks(prevOcclusionMask, occlusionMask));
        prevFrustumMask = frustumMask;
        prevOcclusionMask = occlusionMask;
        lastFrustumMask = frustumMask;
        lastOcclusionMask = occlusionMask;
        lastCenterX = center.x;
        lastCenterZ = center.z;
        lastRadius = radius;

        int[] result = {chunks.size(), frustumVisible, occlusionVisible, center.x, center.z};
        lastResult = result;
        return result;
    }

    private static int[] buildHeightmap(MinecraftClient client, ChunkPos center, int radius) {
        int side = 2 * radius + 1;
        int w = side * 16;
        int minX = (center.x - radius) * 16;
        int minZ = (center.z - radius) * 16;
        int[] heightmap = new int[w * w];
        for (int x = 0; x < w; x++) {
            for (int z = 0; z < w; z++) {
                heightmap[x + z * w] = client.world.getTopY(Heightmap.Type.MOTION_BLOCKING, minX + x, minZ + z);
            }
        }
        return heightmap;
    }
}
