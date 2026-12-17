package com.noahtheis13.rustperf.perf;

import net.fabricmc.fabric.api.client.event.lifecycle.v1.ClientChunkEvents;

import java.util.concurrent.atomic.AtomicInteger;

public final class ChunkTracker {
    private static final AtomicInteger loaded = new AtomicInteger();

    private ChunkTracker() {
    }

    public static void register() {
        ClientChunkEvents.CHUNK_LOAD.register((world, chunk) -> loaded.incrementAndGet());
        ClientChunkEvents.CHUNK_UNLOAD.register((world, chunk) -> loaded.decrementAndGet());
    }

    public static int loadedCount() {
        return loaded.get();
    }
}
