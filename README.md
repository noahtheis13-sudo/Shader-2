# RustPerf — pure-Rust Minecraft 26.3 mod

A Minecraft **26.3** mod whose logic is **100 % Rust**. It ships as a
**Fabric Loader**-compatible jar (`bridge/`): the only Java in the repo is one
minimal entrypoint class (`RustPerfBridge`, ~60 lines) that extracts the bundled
Rust `cdylib` from the jar and `System.load`s it. The bridge uses **no Minecraft
APIs**, only `net.fabricmc:fabric-loader`, so it is version-agnostic and works with
MC 26.3 (which runs on Java 25; `fabric.mod.json` requires `java >= 25`).

The Rust core additionally exposes a plain C ABI for native loaders:

```c
extern int  rustperf_init();                 // returns ABI version
const char *rustperf_mod_id();               // "rustperf"
const char *rustperf_minecraft_version();    // "26.3"
```

## Modules (all native Rust, rayon-parallel where useful)

| Module | Feature | Inspiration |
|---|---|---|
| `cull::cull_chunks` | Frustum culling: AABB-vs-6-planes bitmask for up to 64 chunks | Sodium |
| `cull::occlusion_cull` | Terrain-horizon occlusion culling over a heightmap | Sodium / software occlusion |
| `cull::diff_masks` | Visibility delta between runs (dirty-chunk logic) | Sodium |
| `heightmap::compute_heightmap` | Per-column top-block scan, parallelized with **rayon** | C2ME |
| `palette::pack_palette` / `unpack_palette` | Bit-packed block-state palette (e.g. 4 bits/state) | FerriteCore |
| `rle::rle_encode` / `rle_decode` | Run-length encoding of block-state columns | FerriteCore-style compression |
| `bench::bench_core` | Deterministic checksum kernel for native benchmarks | — |
| `frustum::build_frustum_planes` | Builds the 6 frustum planes from camera/yaw/pitch/FOV | — |
| `cull::cull_chunks_par` | Parallel frustum culling (rayon), identical result to serial | C2ME |
| `cull::count_visible` | Popcount of a visibility mask | — |
| `config` | Pure-Rust `key=value` config parser with clamping + defaults | — |

## Additional mods (`mods/`)

| Mod | Crate | Function |
|---|---|---|
| **FastLight** | `mods/fastlight` | sky + block light flood fill combined (max of both) |
| **ChunkPack** | `mods/chunkpack` | whole-chunk compression via the rustperf codec |

Each is a pure-Rust `cdylib` with its own C ABI entrypoint (`fastlight_init`, `chunkpack_init`)
and depends on the root crate via path dependency. The Fabric bridge loads every bundled
native from `natives/<rid>/` (rustperf + optional mods).

## Build

```bash
cargo build --release        # -> target/release/librustperf.so (Rust core)
cd bridge && ./gradlew build   # -> bridge/build/libs/rustperf-bridge-<version>.jar (Fabric mod, embeds the .so)
cargo test --release         # 14 unit tests
```

Requires a Rust toolchain (`rustup`) and a JDK (17+ to build the bridge, 25+ at runtime).

## CI

`.github/workflows/ci.yml` runs `cargo test --release` and `cargo build --release`
on every pull request and push to `vibe/*` branches (source fetched via codeload
tarball because this repository uses the sha256 git object format).
