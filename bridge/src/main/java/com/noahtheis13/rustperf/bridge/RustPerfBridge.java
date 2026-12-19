package com.noahtheis13.rustperf.bridge;

import net.fabricmc.api.ModInitializer;
import net.fabricmc.fabric.api.client.rendering.v1.hud.HudElementRegistry;
import net.minecraft.client.Minecraft;
import net.minecraft.resources.Identifier;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

import java.io.IOException;
import java.io.InputStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardCopyOption;

public class RustPerfBridge implements ModInitializer {
    public static final String MOD_ID = "rustperf";
    public static final Logger LOGGER = LoggerFactory.getLogger(MOD_ID);

    @Override
    public void onInitialize() {
        try {
            loadNative("rustperf");
            LOGGER.info("RustPerf native core loaded (ABI {}, MC {}) | self-test: {}", nativeInit(), nativeMinecraftVersion(), nativeSelfTest());
        } catch (UnsatisfiedLinkError e) {
            LOGGER.error("RustPerf native core could not be loaded; continuing without native acceleration", e);
        }
        java.nio.file.Path cfg = net.fabricmc.loader.api.FabricLoader.getInstance()
            .getConfigDir().resolve("rustperf.properties");
        LOGGER.info("RustPerf config: {}", nativeLoadConfig(cfg.toString()));
        registerDebugOverlay();
    }

    /**
     * Renders the RustPerf section on the F3 debug screen: whenever the
     * vanilla debug HUD is visible, the Rust core's debug lines are pulled
     * via JNI and drawn below the vanilla text (left side).
     */
    private static void registerDebugOverlay() {
        HudElementRegistry.addLast(
            Identifier.fromNamespaceAndPath(MOD_ID, "debug_overlay"),
            (graphics, deltaTracker) -> {
                Minecraft mc = Minecraft.getInstance();
                if (mc.player == null || mc.level == null || !mc.getDebugOverlay().showDebugScreen()) {
                    return;
                }
                String lines;
                try {
                    lines = nativeDebugLines();
                } catch (UnsatisfiedLinkError e) {
                    return;
                }
                if (lines == null || lines.isEmpty()) {
                    return;
                }
                int y = 2 + 9 * 12; // below the vanilla left debug block
                for (String line : lines.split("\n")) {
                    graphics.text(mc.font, line, 2, y, 0xFFFFFFFF, true);
                    y += 9;
                }
            });
    }

    private static native int nativeInit();

    private static native String nativeMinecraftVersionRaw();

    private static native String nativeLoadConfig(String path);

    private static native String nativeSelfTest();

    public static native String nativeDebugLines();

    public static native String nativeDebugRight();

    public static native String nativeConfigWarnings(String path);

    public static native String nativeProfilerReport();

    private static String nativeMinecraftVersion() {
        return nativeMinecraftVersionRaw();
    }

    private static void loadNative(String name) {
        String lib = System.mapLibraryName(name);
        String resource = "/natives/" + runtimeId() + "/" + lib;
        try (InputStream in = RustPerfBridge.class.getResourceAsStream(resource)) {
            if (in == null) {
                throw new UnsatisfiedLinkError("Native library not bundled in jar: " + resource);
            }
            Path tmp = Files.createTempFile(name + "-", "-" + lib);
            tmp.toFile().deleteOnExit();
            Files.copy(in, tmp, StandardCopyOption.REPLACE_EXISTING);
            System.load(tmp.toAbsolutePath().toString());
        } catch (IOException e) {
            throw new UnsatisfiedLinkError("Failed to extract native library: " + e.getMessage());
        }
    }

    private static String runtimeId() {
        String os = System.getProperty("os.name").toLowerCase();
        String arch = System.getProperty("os.arch").toLowerCase();
        String osPart;
        if (os.contains("win")) {
            osPart = "windows";
        } else if (os.contains("mac") || os.contains("darwin")) {
            osPart = "macos";
        } else {
            osPart = "linux";
        }
        String archPart = (arch.equals("aarch64") || arch.equals("arm64")) ? "aarch64" : "x64";
        return osPart + "-" + archPart;
    }
}
