package com.noahtheis13.rustperf.mixin;

import com.noahtheis13.rustperf.config.RustPerfConfig;
import com.noahtheis13.rustperf.perf.ChunkCuller;
import com.noahtheis13.rustperf.perf.RebuildStats;
import net.minecraft.client.render.chunk.ChunkBuilder;
import net.minecraft.client.render.chunk.ChunkRendererRegionBuilder;
import net.minecraft.util.math.BlockPos;
import org.spongepowered.asm.mixin.Final;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.Shadow;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfo;

@Mixin(ChunkBuilder.class)
public abstract class ChunkBuilderMixin {
    @Shadow
    @Final
    private BlockPos origin;

    @Inject(method = "rebuild", at = @At("HEAD"), cancellable = true)
    private void rustperf$skipInvisibleRebuild(ChunkBuilder.BuiltChunk chunk, ChunkRendererRegionBuilder region, CallbackInfo ci) {
        if (!RustPerfConfig.skipInvisibleRebuilds()) {
            return;
        }
        int chunkX = origin.getX() >> 4;
        int chunkZ = origin.getZ() >> 4;
        RebuildStats.recordRebuild();
        if (!ChunkCuller.isChunkVisible(chunkX, chunkZ)) {
            RebuildStats.recordSkipped();
            ci.cancel();
        }
    }
}
