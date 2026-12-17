package com.noahtheis13.rustperf.nativebridge;

public final class NativeBridge {
    private static volatile boolean loaded;

    private NativeBridge() {
    }

    public static synchronized void init() {
        if (loaded) {
            return;
        }
        NativeLibraryLoader.load("rustperf_native");
        loaded = true;
    }

    public static boolean isLoaded() {
        return loaded;
    }

    public static native int nativeVersion();

    public static native long cullChunks(double[] planes, int[] chunkX, int[] chunkZ);

    public static native long occlusionCull(int[] heightmap, int width, int depth, int minX, int minZ,
                                             double camX, double camY, double camZ,
                                             int[] chunkX, int[] chunkZ);

    public static native int[] computeHeightmap(int[] blocks, int width, int depth, int height, int minY);

    public static native long[] packPalette(int[] states, int bitsPerEntry);

    public static native int[] unpackPalette(long[] packed, int bitsPerEntry, int count);

    public static native long nativeBench(int[] data, int iterations);

    public static native long diffMasks(long prev, long curr);

    public static native int[] rleCompress(int[] data);

    public static native int[] rleDecompress(int[] encoded);
}
