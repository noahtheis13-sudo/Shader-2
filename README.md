# RustPerf (Shader-2)

Client-side Minecraft performance mod (Fabric, **Minecraft 1.21.11 / Java 26**) whose
performance-critical core is written in **Rust** and loaded into the JVM via **JNI**.

## Features (ideas from Sodium / C2ME / FerriteCore, implemented natively)

| Feature | Inspiration | Implementation |
|---|---|---|
| Frustum culling of chunks | Sodium | `cullChunks` — AABB-vs-frustum test in Rust, returns a visibility bitmask; runs periodically around the player |
| Occlusion culling via terrain horizon | Sodium / classic software occlusion | `occlusionCull` — per-chunk horizon-angle test over a real world heightmap in Rust |
| Multithreaded heightmap computation | C2ME (parallel chunk work) | `computeHeightmap` — per-column top-block scan parallelized with **rayon** |
| Packed block-state palette | FerriteCore (memory reduction) | `packPalette` / `unpackPalette` — bit-packed palette storage (e.g. 4 bits/state instead of 4 bytes) |
| Native-vs-Java benchmarks + HUD | — | `nativeBench` checksum loop, `/rustperf bench` suite, FPS/render-time/cull overlay via `HudRenderCallback` |
| Visibility delta tracking | Sodium (dirty-chunk logic) | `diffMasks` — which chunks entered/left the visible set since last run |
| Frame render timing | — | Mixin into `MinecraftClient.render` → rolling avg render ms in HUD |
| RLE compression of block columns | FerriteCore-style compression | `rleCompress` / `rleDecompress` native run-length encoding |
| Loaded-chunk tracking | — | `ClientChunkEvents.CHUNK_LOAD/UNLOAD` → counter shown in HUD |
| Skip invisible mesh rebuilds | Sodium (skip work for culled chunks) | Mixin into `ChunkBuilder.rebuild` — cancelled when the native cull marks the chunk invisible (`skipInvisibleRebuilds`) |

## Configuration

`config/rustperf.properties` (created on first start with defaults):

```properties
cullEnabled=true
occlusionEnabled=true
hudEnabled=true
skipInvisibleRebuilds=true
cullRadius=2
logIntervalTicks=100
```

## Architecture

```
src/main/java   Fabric mod (Java 26, Minecraft 1.21.11)
  └─ RustPerfMod.java                     client entrypoint
  └─ nativebridge/NativeBridge.java        JNI declarations
  └─ nativebridge/NativeLibraryLoader.java extracts the bundled native lib per OS/arch and System.load()s it
  └─ perf/ChunkCuller.java                 per-tick frustum culling via the native core
  └─ perf/FrustumUtil.java                 builds the 6 frustum planes on the Java side
  └─ commands/RustPerfCommands.java        /rustperf status | culltest | heightmaptest | palettebench | bench
  └─ hud/RustPerfHud.java                   in-game overlay: FPS + native status + cull stats
  └─ perf/Benchmarks.java                    native-vs-Java benchmark suite
  └─ config/RustPerfConfig.java              config/rustperf.properties
  └─ mixin/MinecraftClientMixin.java          measures frame render time
  └─ perf/FrameStats.java                   rolling render-time stats
rust/             Native core (cdylib, `jni` + `rayon` crates)
```

The native library is bundled inside the mod jar under
`natives/<os>-<arch>/` (`linux-x64/librustperf_native.so`,
`windows-x64/rustperf_native.dll`, `macos-aarch64/librustperf_native.dylib`).

## In-game commands

- `/rustperf status` — native core state (ABI version) and active config
- `/rustperf culltest` — frustum + occlusion culling of the chunk area around you via the Rust core, reports visible/total for both
- `/rustperf heightmaptest` — computes a synthetic 16x16x320 heightmap natively (rayon) vs. a Java loop and compares time + result
- `/rustperf palettebench <size>` — benchmarks native bit-packed palette vs. Java HashMap palette (time + memory)
- `/rustperf rlebench <size>` — native RLE compress/decompress benchmark (ratio + roundtrip check)
- `/rustperf bench` — runs the full suite (heightmap + palette + rle + native-vs-Java loop) and prints a summary

## Build

Prerequisites: **JDK 26**, Rust toolchain (`rustup`), Gradle (the committed `./gradlew` wrapper uses Gradle 9.9.4).

```bash
./rust/build-native.sh   # cargo build --release + install native lib into resources/natives/<rid>/
./gradlew build           # builds build/libs/rustperf-<version>.jar
```

Drop the jar into `mods/` together with Fabric API.

## CI

`.github/workflows/ci.yml` runs `cargo test --release` / `cargo build --release`
and `./gradlew build` on every pull request and push to `vibe/*` branches.
