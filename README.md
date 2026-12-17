# RustPerf — pure-Rust Minecraft 26.3 mod

A Minecraft **26.3** mod written **entirely in Rust — no Java anywhere in this
repository**. The crate builds as a `cdylib` (`librustperf.so` / `rustperf.dll` /
`librustperf.dylib`) exposing a small C ABI entrypoint, so a native mod loader
for MC 26.3 can load it directly:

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

## Build

```bash
cargo build --release   # -> target/release/librustperf.so (cdylib)
cargo test --release    # 14 unit tests
```

Requires a Rust toolchain (`rustup`). No JDK, no Gradle, no Java sources.

## CI

`.github/workflows/ci.yml` runs `cargo test --release` and `cargo build --release`
on every pull request and push to `vibe/*` branches (source fetched via codeload
tarball because this repository uses the sha256 git object format).
