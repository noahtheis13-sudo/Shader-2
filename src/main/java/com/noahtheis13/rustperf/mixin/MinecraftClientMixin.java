package com.noahtheis13.rustperf.mixin;

import com.noahtheis13.rustperf.perf.FrameStats;
import net.minecraft.client.MinecraftClient;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfo;

@Mixin(MinecraftClient.class)
public abstract class MinecraftClientMixin {
    private long rustperf$renderStartNanos;

    @Inject(method = "render(Z)V", at = @At("HEAD"))
    private void rustperf$renderStart(boolean tick, CallbackInfo ci) {
        rustperf$renderStartNanos = System.nanoTime();
    }

    @Inject(method = "render(Z)V", at = @At("RETURN"))
    private void rustperf$renderEnd(boolean tick, CallbackInfo ci) {
        FrameStats.recordRender(System.nanoTime() - rustperf$renderStartNanos);
    }
}
