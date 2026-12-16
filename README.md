# RustPerf (Shader-2)

Client-side Minecraft performance mod (Fabric) whose performance-critical core is
written in **Rust** and loaded into the JVM via **JNI**.

## Features (ideas from Sodium / C2ME / FerriteCore, implemented natively)

| Feature | Inspiration | Implementation |
|---|---|---|
| Frustum culling of chunks | Sodium | `cullChunks` — AABB-vs-frustum test in Rust, returns a visibility bitmask; runs every 100 ticks around the player |
| Multithreaded heightmap computation | C2ME (parallel chunk work) | `computeHeightmap` — per-column top-block scan parallelized with **rayon** |
| Packed block-state palette | FerriteCore (memory reduction) | `packPalette` / `unpackPalette` — bit-packed palette storage (e.g. 4 bits/state instead of 4 bytes) |

## Architecture

```
src/main/java   Fabric mod (Java 21, Minecraft 1.21.1)
  └─ RustPerfMod.java                     client entrypoint
  └─ nativebridge/NativeBridge.java        JNI declarations
  └─ nativebridge/NativeLibraryLoader.java extracts the bundled native lib per OS/arch and System.load()s it
  └─ perf/ChunkCuller.java                 per-tick frustum culling via the native core
  └─ perf/FrustumUtil.java                 builds the 6 frustum planes on the Java side
  └─ commands/RustPerfCommands.java        /rustperf culltest | heightmaptest | palettebench <size>
rust/             Native core (cdylib, `jni` + `rayon` crates)
```

The native library is bundled inside the mod jar under
`natives/<os>-<arch>/` (`linux-x64/librustperf_native.so`,
`windows-x64/rustperf_native.dll`, `macos-aarch64/librustperf_native.dylib`).

## In-game commands

- `/rustperf culltest` — frustum-culls the 5x5 chunk area around you via the Rust core and reports visible/total
- `/rustperf heightmaptest` — computes a synthetic 16x16x320 heightmap natively (rayon) vs. a Java loop and compares time + result
- `/rustperf palettebench <size>` — benchmarks native bit-packed palette vs. Java HashMap palette (time + memory)

## Build

Prerequisites: JDK 21, Rust toolchain (`rustup`), Gradle (or `./gradlew` from the committed wrapper).

```bash
./rust/build-native.sh   # cargo build --release + install native lib into resources/natives/<rid>/
./gradlew build           # builds build/libs/rustperf-<version>.jar
```

Drop the jar into `mods/` together with Fabric API.

## CI

`.github/workflows/ci.yml` runs `cargo test --release` / `cargo build --release`
and `./gradlew build` on every pull request and push to `vibe/*` branches.
