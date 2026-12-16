package com.noahtheis13.rustperf.nativebridge;

import java.io.IOException;
import java.io.InputStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardCopyOption;

public final class NativeLibraryLoader {
    private NativeLibraryLoader() {
    }

    public static void load(String baseName) {
        String resource = "/natives/" + runtimeId() + "/" + System.mapLibraryName(baseName);
        try (InputStream in = NativeLibraryLoader.class.getResourceAsStream(resource)) {
            if (in == null) {
                throw new UnsatisfiedLinkError("Native library not bundled in jar: " + resource);
            }
            Path tmp = Files.createTempFile(baseName + "-", "-" + System.mapLibraryName(baseName));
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
