# RustPerf (Shader-2)

Client-side Minecraft performance mod (Fabric) whose performance-critical core is
written in **Rust** and loaded into the JVM via **JNI**.

## Architecture

```
src/main/java   Fabric mod (Java 21, Minecraft 1.21.1)
  └─ nativebridge/NativeBridge.java        JNI declarations
  └─ nativebridge/NativeLibraryLoader.java extracts the bundled native lib and System.load()s it
  └─ perf/ChunkCuller.java                  per-tick frustum culling of nearby chunks via the native core
  └─ perf/FrustumUtil.java                  builds the 6 frustum planes on the Java side
rust/             Native core (cdylib, `jni` crate)
  └─ cullChunks    AABB-vs-frustum test for up to 64 chunks, returns a visibility bitmask
```

The native library is bundled inside the mod jar under
`assets/../natives/<os>-<arch>/` (i.e. `natives/linux-x64/librustperf_native.so`,
`natives/windows-x64/rustperf_native.dll`, `natives/macos-aarch64/librustperf_native.dylib`).

## Build

Prerequisites: JDK 21, Rust toolchain (`rustup`), Gradle (or run `gradle wrapper` once
to generate `./gradlew`).

```bash
# 1. Build and install the native Rust core into the mod resources
./rust/build-native.sh

# 2. Build the mod jar
gradle build        # or ./gradlew build
```

The finished jar is in `build/libs/rustperf-<version>.jar`. Drop it into `mods/`
together with Fabric API.

## What it does

Every 100 ticks the mod collects the 5x5 chunk area around the player, builds the
camera frustum planes and asks the Rust core which chunk AABBs are visible. The
result is logged at debug level (`Native cull: x/25 chunks visible`).
