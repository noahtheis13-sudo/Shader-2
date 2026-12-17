package com.noahtheis13.rustperf;

import com.noahtheis13.rustperf.commands.RustPerfCommands;
import com.noahtheis13.rustperf.config.RustPerfConfig;
import com.noahtheis13.rustperf.hud.RustPerfHud;
import com.noahtheis13.rustperf.nativebridge.NativeBridge;
import com.noahtheis13.rustperf.perf.ChunkCuller;
import com.noahtheis13.rustperf.perf.ChunkTracker;
import net.fabricmc.api.ClientModInitializer;
import net.fabricmc.fabric.api.client.command.v2.ClientCommandRegistrationCallback;
import net.fabricmc.fabric.api.client.event.lifecycle.v1.ClientTickEvents;
import net.fabricmc.fabric.api.client.rendering.v1.HudRenderCallback;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

public class RustPerfMod implements ClientModInitializer {
    public static final String MOD_ID = "rustperf";
    public static final Logger LOGGER = LoggerFactory.getLogger(MOD_ID);

    @Override
    public void onInitializeClient() {
        RustPerfConfig.load();
        try {
            NativeBridge.init();
            LOGGER.info("Native Rust core loaded (ABI version {})", NativeBridge.nativeVersion());
        } catch (UnsatisfiedLinkError e) {
            LOGGER.error("Native Rust core could not be loaded; mod runs without native acceleration", e);
        }
        ClientTickEvents.END_CLIENT_TICK.register(ChunkCuller::onClientTick);
        ChunkTracker.register();
        ClientCommandRegistrationCallback.EVENT.register((dispatcher, registryAccess) ->
            RustPerfCommands.register(dispatcher));
        if (RustPerfConfig.hudEnabled()) {
            HudRenderCallback.EVENT.register(new RustPerfHud());
        }
    }
}
