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

## Build

```bash
cargo build --release        # -> target/release/librustperf.so (Rust core)
cd bridge && ./gradlew build   # -> bridge/build/libs/rustperf-bridge-1.0.0.jar (Fabric mod, embeds the .so)
cargo test --release         # 14 unit tests
```

Requires a Rust toolchain (`rustup`) and a JDK (17+ to build the bridge, 25+ at runtime).

## Releases

Push a tag `v*` (z. B. `git tag v1.0.0 && git push origin v1.0.0`) → `.github/workflows/release.yml`
baut natives (linux-x64 .so, windows-x64 .dll via cargo-xwin) + das Mod-Jar und veröffentlicht
alles als GitHub Release mit autogenerierten Release Notes. Beim Laden loggt die Bridge außerdem
einen Self-Test (`nativeSelfTest`: Culling/Meshing/A* gegen den Rust-Kern).

## Dev tooling (Python, not shipped in the jar — zero runtime cost)

```bash
python3 tools/bench_report.py   # runs cargo test/build/clippy, prints timings + test counts
```

The mod's hot paths stay in Rust (Python would be slower, not faster, due to interpreter overhead + GIL).

## CI

Runs on every PR/push: `cargo fmt --check`, `cargo clippy -D warnings`, `cargo audit` (dependency security),
`cargo test` (70 tests + quickcheck), `cargo doc`, native builds for linux-x64 + windows-x64 (PE32+ check),
and the Fabric bridge jar (uploaded as CI artifact `rustperf-mod-jar`).

`.github/workflows/ci.yml` runs `cargo test --release` and `cargo build --release`
on every pull request and push to `vibe/*` branches (source fetched via codeload
tarball because this repository uses the sha256 git object format).
