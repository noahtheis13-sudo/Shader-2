package com.noahtheis13.rustperf.bridge;

import net.fabricmc.api.ModInitializer;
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
        loadNative("rustperf");
        LOGGER.info("RustPerf native core loaded (ABI {}, MC {})", nativeInit(), nativeMinecraftVersion());
        for (String extra : new String[]{"fastlight", "chunkpack"}) {
            try {
                loadNative(extra);
                LOGGER.info("Additional native mod loaded: {}", extra);
            } catch (UnsatisfiedLinkError e) {
                LOGGER.info("Optional native mod not bundled: {}", extra);
            }
        }
        java.nio.file.Path cfg = net.fabricmc.loader.api.FabricLoader.getInstance()
            .getConfigDir().resolve("rustperf.properties");
        LOGGER.info("RustPerf config: {}", nativeLoadConfig(cfg.toString()));
    }

    private static native int nativeInit();

    private static native String nativeMinecraftVersionRaw();

    private static native String nativeLoadConfig(String path);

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
