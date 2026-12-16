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
}
