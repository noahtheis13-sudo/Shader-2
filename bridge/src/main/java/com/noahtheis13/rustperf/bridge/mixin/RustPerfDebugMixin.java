package com.noahtheis13.rustperf.bridge.mixin;

import com.noahtheis13.rustperf.bridge.RustPerfBridge;
import java.util.ArrayList;
import java.util.List;
import net.minecraft.ChatFormatting;
import net.minecraft.client.gui.components.DebugScreenOverlay;
import net.minecraft.network.chat.Component;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfoReturnable;

/**
 * Appends the RustPerf section (rendered by the Rust core) to the LEFT column
 * of the F3 debug screen, and a one-line summary to the RIGHT column.
 */
@Mixin(DebugScreenOverlay.class)
public class RustPerfDebugMixin {

    @Inject(method = "getGameInformation", at = @At("RETURN"))
    private void rustperf$left(CallbackInfoReturnable<List<Component>> cir) {
        List<Component> lines = new ArrayList<>(cir.getReturnValue());
        try {
            String rust = RustPerfBridge.nativeDebugLines();
            if (rust != null && !rust.isEmpty()) {
                for (String line : rust.split("\n")) {
                    lines.add(Component.literal(line).withStyle(ChatFormatting.AQUA));
                }
            }
        } catch (UnsatisfiedLinkError ignored) {
            // native core not loaded: no overlay lines
        }
        cir.setReturnValue(lines);
    }

    @Inject(method = "getSystemInformation", at = @At("RETURN"))
    private void rustperf$right(CallbackInfoReturnable<List<Component>> cir) {
        List<Component> lines = new ArrayList<>(cir.getReturnValue());
        try {
            String right = RustPerfBridge.nativeDebugRight();
            if (right != null && !right.isEmpty()) {
                lines.add(Component.literal(right).withStyle(ChatFormatting.GOLD));
            }
        } catch (UnsatisfiedLinkError ignored) {
            // native core not loaded
        }
        cir.setReturnValue(lines);
    }
}
