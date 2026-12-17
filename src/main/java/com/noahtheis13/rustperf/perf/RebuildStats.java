package com.noahtheis13.rustperf.perf;

import java.util.concurrent.atomic.AtomicLong;

public final class RebuildStats {
    private static final AtomicLong rebuilds = new AtomicLong();
    private static final AtomicLong skipped = new AtomicLong();

    private RebuildStats() {
    }

    public static void recordRebuild() {
        rebuilds.incrementAndGet();
    }

    public static void recordSkipped() {
        skipped.incrementAndGet();
    }

    public static long rebuilds() {
        return rebuilds.get();
    }

    public static long skipped() {
        return skipped.get();
    }
}
