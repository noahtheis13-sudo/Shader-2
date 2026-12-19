package com.noahtheis13.rustperf.bridge.mixin;

import com.noahtheis13.rustperf.bridge.RustPerfBridge;
import net.minecraft.client.Minecraft;
import net.minecraft.client.gui.GuiGraphicsExtractor;
import net.minecraft.client.gui.components.DebugScreenOverlay;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfo;

/**
 * Draws the RustPerf F3 section (lines produced by the Rust core via JNI)
 * onto the debug screen in MC 26.3, which renders through
 * {@code DebugScreenOverlay.extractRenderState(GuiGraphicsExtractor)}.
 * Left column below the vanilla block, right column = one summary line.
 */
@Mixin(DebugScreenOverlay.class)
public class RustPerfDebugMixin {

    @Inject(method = "extractRenderState", at = @At("TAIL"))
    private void rustperf$overlay(GuiGraphicsExtractor graphics, CallbackInfo ci) {
        DebugScreenOverlay self = (DebugScreenOverlay) (Object) this;
        if (!self.showDebugScreen()) {
            return;
        }
        Minecraft mc = Minecraft.getInstance();
        if (mc.player == null || mc.level == null) {
            return;
        }
        try {
            float fps = mc.getFps();
            if (fps > 0.0f) {
                RustPerfBridge.nativeRecordFrame(1000.0f / fps);
            }
        } catch (UnsatisfiedLinkError ignored) {
            // native core not loaded
        }
        int guiHeight = mc.getWindow().getGuiScaledHeight();
        int guiWidth = mc.getWindow().getGuiScaledWidth();
        try {
            String rust = RustPerfBridge.nativeDebugLines();
            if (rust != null && !rust.isEmpty()) {
                String[] lines = rust.split("\n");
                int y = guiHeight - 4 - lines.length * 9;
                for (String line : lines) {
                    graphics.text(mc.font, line, 2, y, 0xFF55FFFF, true);
                    y += 9;
                }
            }
            String right = RustPerfBridge.nativeDebugRight();
            if (right != null && !right.isEmpty()) {
                int x = guiWidth - mc.font.width(right) - 2;
                graphics.text(mc.font, right, x, guiHeight - 13, 0xFFFFAA00, true);
            }
        } catch (UnsatisfiedLinkError ignored) {
            // native core not loaded: no overlay lines
        }
    }
}
