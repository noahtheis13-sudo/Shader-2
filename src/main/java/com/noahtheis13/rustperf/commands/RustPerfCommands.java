package com.noahtheis13.rustperf.commands;

import com.mojang.brigadier.CommandDispatcher;
import com.mojang.brigadier.arguments.IntegerArgumentType;
import com.mojang.brigadier.context.CommandContext;
import com.noahtheis13.rustperf.config.RustPerfConfig;
import com.noahtheis13.rustperf.nativebridge.NativeBridge;
import com.noahtheis13.rustperf.perf.Benchmarks;
import com.noahtheis13.rustperf.perf.ChunkCuller;
import com.noahtheis13.rustperf.perf.ChunkTracker;
import com.noahtheis13.rustperf.perf.RebuildStats;
import net.fabricmc.fabric.api.client.command.v2.ClientCommandManager;
import net.fabricmc.fabric.api.client.command.v2.FabricClientCommandSource;
import net.minecraft.text.Text;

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
                .executes(ctx -> runBench(ctx, Benchmarks.heightmapBench())))
            .then(ClientCommandManager.literal("palettebench")
                .then(ClientCommandManager.argument("size", IntegerArgumentType.integer(1024, 100_000_000))
                    .executes(ctx -> runBench(ctx, Benchmarks.paletteBench(IntegerArgumentType.getInteger(ctx, "size"))))))
            .then(ClientCommandManager.literal("rlebench")
                .then(ClientCommandManager.argument("size", IntegerArgumentType.integer(1024, 100_000_000))
                    .executes(ctx -> runBench(ctx, Benchmarks.rleBench(IntegerArgumentType.getInteger(ctx, "size"))))))
            .then(ClientCommandManager.literal("bench")
                .executes(RustPerfCommands::benchAll)));
    }

    private static int runBench(CommandContext<FabricClientCommandSource> ctx, String line) {
        if (!NativeBridge.isLoaded()) {
            ctx.getSource().sendError(Text.literal("Native Rust core is not loaded."));
            return 0;
        }
        ctx.getSource().sendFeedback(Text.literal(line));
        return 1;
    }

    private static int status(CommandContext<FabricClientCommandSource> ctx) {
        FabricClientCommandSource source = ctx.getSource();
        int abi = NativeBridge.isLoaded() ? NativeBridge.nativeVersion() : -1;
        source.sendFeedback(Text.literal(String.format(
            "RustPerf status: native loaded=%s (ABI %d) | frustum cull=%s | occlusion cull=%s | hud=%s | skipInvisibleRebuilds=%s | cullRadius=%d | logInterval=%d ticks | loaded chunks=%d | rebuilds=%d skipped=%d",
            NativeBridge.isLoaded(), abi,
            RustPerfConfig.cullEnabled(), RustPerfConfig.occlusionEnabled(), RustPerfConfig.hudEnabled(),
            RustPerfConfig.skipInvisibleRebuilds(),
            RustPerfConfig.cullRadius(), RustPerfConfig.logIntervalTicks(), ChunkTracker.loadedCount(),
            RebuildStats.rebuilds(), RebuildStats.skipped())));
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

    private static int benchAll(CommandContext<FabricClientCommandSource> ctx) {
        FabricClientCommandSource source = ctx.getSource();
        if (!NativeBridge.isLoaded()) {
            source.sendError(Text.literal("Native Rust core is not loaded."));
            return 0;
        }
        source.sendFeedback(Text.literal("RustPerf benchmark suite (native Rust vs Java):"));
        source.sendFeedback(Text.literal(Benchmarks.heightmapBench()));
        source.sendFeedback(Text.literal(Benchmarks.paletteBench(1_000_000)));
        source.sendFeedback(Text.literal(Benchmarks.rleBench(1_000_000)));
        source.sendFeedback(Text.literal(Benchmarks.loopBench(1_000_000, 20)));
        return 1;
    }
}
