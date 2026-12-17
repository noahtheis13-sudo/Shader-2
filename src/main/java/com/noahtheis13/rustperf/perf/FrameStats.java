package com.noahtheis13.rustperf.perf;

public final class FrameStats {
    private static final int WINDOW = 90;

    private static final long[] samples = new long[WINDOW];
    private static int index;
    private static int count;

    private FrameStats() {
    }

    public static synchronized void recordRender(long nanos) {
        samples[index] = nanos;
        index = (index + 1) % WINDOW;
        count = Math.min(count + 1, WINDOW);
    }

    public static synchronized double avgRenderMs() {
        if (count == 0) {
            return 0.0;
        }
        long sum = 0;
        for (int i = 0; i < count; i++) {
            sum += samples[i];
        }
        return sum / 1e6 / count;
    }
}
