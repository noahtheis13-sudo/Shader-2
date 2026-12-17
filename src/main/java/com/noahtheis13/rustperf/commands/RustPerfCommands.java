package com.noahtheis13.rustperf.commands;

import com.mojang.brigadier.CommandDispatcher;
import com.mojang.brigadier.arguments.IntegerArgumentType;
import com.mojang.brigadier.context.CommandContext;
import com.noahtheis13.rustperf.config.RustPerfConfig;
import com.noahtheis13.rustperf.nativebridge.NativeBridge;
import com.noahtheis13.rustperf.perf.ChunkCuller;
import net.fabricmc.fabric.api.client.command.v2.ClientCommandManager;
import net.fabricmc.fabric.api.client.command.v2.FabricClientCommandSource;
import net.minecraft.client.MinecraftClient;
import net.minecraft.text.Text;

import java.util.Arrays;
import java.util.HashMap;
import java.util.Map;
import java.util.SplittableRandom;

public final class RustPerfCommands {
    private RustPerfCommands() {
    }

    public static void register(CommandDispatcher<FabricClientCommandSource> dispatcher) {
        dispatcher.register(ClientCommandManager.literal("rustperf")
            .then(ClientCommandManager.literal("status")
                .executes(RustPerfCommands::status))
            .then(ClientCommandManager.literal("culltest")
                .executes(RustPerfCommands::cullTest))
            .then(ClientCommandManager.literal("heightmaptest")
                .executes(RustPerfCommands::heightmapTest))
            .then(ClientCommandManager.literal("palettebench")
                .then(ClientCommandManager.argument("size", IntegerArgumentType.integer(1024, 100_000_000))
                    .executes(RustPerfCommands::paletteBench))));
    }

    private static int status(CommandContext<FabricClientCommandSource> ctx) {
        FabricClientCommandSource source = ctx.getSource();
        int abi = NativeBridge.isLoaded() ? NativeBridge.nativeVersion() : -1;
        source.sendFeedback(Text.literal(String.format(
            "RustPerf status: native loaded=%s (ABI %d) | frustum cull=%s | occlusion cull=%s | cullRadius=%d | logInterval=%d ticks",
            NativeBridge.isLoaded(), abi,
            RustPerfConfig.cullEnabled(), RustPerfConfig.occlusionEnabled(),
            RustPerfConfig.cullRadius(), RustPerfConfig.logIntervalTicks())));
        return 1;
    }

    private static int cullTest(CommandContext<FabricClientCommandSource> ctx) {
        FabricClientCommandSource source = ctx.getSource();
        if (!NativeBridge.isLoaded()) {
            source.sendError(Text.literal("Native Rust core is not loaded."));
            return 0;
        }
        int[] result = ChunkCuller.runCull(source.getClient());
        if (result == null) {
            source.sendError(Text.literal("Not in a world."));
            return 0;
        }
        source.sendFeedback(Text.literal(String.format(
            "Cull around chunk (%d, %d): frustum %d/%d visible | occlusion %d/%d visible (native Rust core).",
            result[3], result[4], result[1], result[0], result[2], result[0])));
        return 1;
    }

    private static int heightmapTest(CommandContext<FabricClientCommandSource> ctx) {
        FabricClientCommandSource source = ctx.getSource();
        if (!NativeBridge.isLoaded()) {
            source.sendError(Text.literal("Native Rust core is not loaded."));
            return 0;
        }
        int w = 16, d = 16, h = 320, minY = -64;
        int[] blocks = new int[w * d * h];
        SplittableRandom rnd = new SplittableRandom(42);
        for (int x = 0; x < w; x++) {
            for (int z = 0; z < d; z++) {
                int top = rnd.nextInt(h);
                for (int y = 0; y <= top; y++) {
                    blocks[x + z * w + y * w * d] = 1;
                }
            }
        }

        long t0 = System.nanoTime();
        int[] nativeHm = NativeBridge.computeHeightmap(blocks, w, d, h, minY);
        long t1 = System.nanoTime();
        int[] javaHm = javaHeightmap(blocks, w, d, h, minY);
        long t2 = System.nanoTime();

        boolean equal = Arrays.equals(nativeHm, javaHm);
        int max = 0;
        for (int v : nativeHm) {
            max = Math.max(max, v);
        }
        source.sendFeedback(Text.literal(String.format(
            "Heightmap 16x16x320: native %.3f ms (rayon, multithreaded) vs java %.3f ms | max height %d | results equal: %s",
            (t1 - t0) / 1e6, (t2 - t1) / 1e6, max, equal)));
        return equal ? 1 : 0;
    }

    private static int[] javaHeightmap(int[] blocks, int w, int d, int h, int minY) {
        int[] out = new int[w * d];
        for (int x = 0; x < w; x++) {
            for (int z = 0; z < d; z++) {
                int top = -1;
                for (int y = h - 1; y >= 0; y--) {
                    if (blocks[x + z * w + y * w * d] != 0) {
                        top = y;
                        break;
                    }
                }
                out[x + z * w] = minY + top;
            }
        }
        return out;
    }

    private static int paletteBench(CommandContext<FabricClientCommandSource> ctx) {
        FabricClientCommandSource source = ctx.getSource();
        if (!NativeBridge.isLoaded()) {
            source.sendError(Text.literal("Native Rust core is not loaded."));
            return 0;
        }
        int size = IntegerArgumentType.getInteger(ctx, "size");
        int bits = 4;
        SplittableRandom rnd = new SplittableRandom(7);
        int[] states = new int[size];
        for (int i = 0; i < size; i++) {
            states[i] = rnd.nextInt(1 << bits);
        }

        long t0 = System.nanoTime();
        long[] packed = NativeBridge.packPalette(states, bits);
        int[] roundtrip = NativeBridge.unpackPalette(packed, bits, size);
        long t1 = System.nanoTime();

        long t2 = System.nanoTime();
        Map<Integer, Integer> palette = new HashMap<>();
        int[] javaIndexed = new int[size];
        for (int i = 0; i < size; i++) {
            int id = palette.computeIfAbsent(states[i], k -> palette.size());
            javaIndexed[i] = id;
        }
        long t3 = System.nanoTime();

        boolean equal = Arrays.equals(states, roundtrip);
        double packedBytes = packed.length * 8.0;
        double rawBytes = size * 4.0;
        source.sendFeedback(Text.literal(String.format(
            "Palette bench size=%d bits=%d: native pack+unpack %.3f ms | java HashMap palette %.3f ms | packed %.0f B vs raw %.0f B (%.1fx smaller) | roundtrip ok: %s",
            size, bits, (t1 - t0) / 1e6, (t3 - t2) / 1e6, packedBytes, rawBytes,
            rawBytes / packedBytes, equal)));
        return equal ? 1 : 0;
    }
}
