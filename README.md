# RustPerf — pure-Rust Minecraft 26.3 mod

**RustPerf** by **Noah13** is a performance mod for Minecraft **26.3** (Fabric) whose entire logic is
written in **pure Rust** — a tiny Java bridge only loads the bundled native library via JNI.

**What it does:** frustum + terrain-occlusion chunk culling, parallel heightmaps, greedy meshing
with a bounded LRU cache, smooth ambient occlusion, entity culling (frustum + distance +
passengers of hidden vehicles), predictive chunk prefetching in your movement direction, block-entity
tick budgeting, frame-budget work spreading against 1% lows, FPS-adaptive quality levels, compact
zigzag-varint packet diffs, buffer pooling and a hierarchical profiler. All settings are editable
live in the **ModMenu** config screen (with the mod's own icon, grouped options and a
reset-to-defaults button) and hot-reloaded from
`config/rustperf.properties` — no restart needed. Pressing **F3** shows the RustPerf section (FPS, 1% low, p99, culled %, quality level) rendered on the debug screen.

A Minecraft **26.3** mod whose logic is **100 % Rust**. It ships as a
**Fabric Loader**-compatible jar (`bridge/`) with its own **profile icon**
(`icon.png`, shown in ModMenu and the mod list). The only Java in the repo is a
minimal bridge that extracts the bundled Rust `cdylib` from the jar and
`System.load`s it, plus a small **ModMenu settings screen**
(`RustPerfConfigScreen`): with [ModMenu](https://modrinth.com/mod/modmenu)
installed, the mod gets a **"Config" button** in the mod menu where occlusion
culling, invisible-rebuild skipping, cull radius and the log interval can be
toggled live — occlusion culling, invisible-rebuild skipping, cull radius,
log interval, **adaptive quality** (auto quality level from FPS), target FPS,
block-entity tick budget, entity cull distance and the **frame budget** (work spreading against 1% lows). Changes are written to
`config/rustperf.properties` and hot-reloaded by the native Rust core. MC 26.3 runs on Java 25
(`fabric.mod.json` requires `java >= 25`).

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
| `config` | Pure-Rust `key=value` config parser with clamping + defaults + hot-reload | — |
| `entity` | **Pro Entity-Culling** (EntityCulling-mod style): 3D frustum AABB + per-type render distance (Player 64 / Mob 48 / Item 24) + line-of-sight occlusion via 3D DDA raycast + look-at exemption + passengers of hidden vehicles; rayon-parallel + LOD thinning variants | EntityCulling |
| `tick` | Block-entity tick scheduler: per-tick budget, nearest-first, far entities throttled to 1/N ticks (deterministic phase) | SparklyPaper / Carpet |
| `adaptive` | Adaptive quality: quality level (0–3) with hysteresis, driven by **1% low FPS / p99 frame time** (not just average FPS), adjusts cull radius / entity distance / tick budget | Dynamic FPS |
| `budget` | Frame-budget work spreading: pending chunk work is split across frames (unused budget carries over, capped) so a heavy burst never becomes one hitchy frame | — |
| `stats` | RollingStats + FpsCounter + FrameTimeStats with **p99 frame time and 1% low FPS** percentiles | — |
| `ao` | Per-vertex ambient occlusion (Sodium-style side/corner rule) + bilinear smooth-AO + AO×light combine | Sodium |
| `cache` | Bounded LRU cache with hit/miss stats; SectionCache now uses it (cap 4096) so long sessions do not leak memory | — |
| `profiler` | Hierarchical scope profiler (`scope("chunk", …)`) with indented tree report (n/avg/max per path) | — |
| `pool` | Object + byte-buffer pooling (capacity kept across frames) — kills allocator churn in mesh building | — |
| `stream` | Chunk streamer with distance-ordered queue + **predictive prefetch** in movement direction + stale-request dropping | C2ME / Bobby-style prefetch |
| `spatial` | Spatial hash with AABB + radius queries, remove/update by id | — |
| `codec` | Palette sections + deflate chunks + zigzag-varint **compact block-change diffs** for network packets | Krypton / packet compression |
| `light` | Sky/block light flood fill (BFS), rayon-parallel smooth lighting, **FullBright** (`apply_fullbright`, 1–15, ModMenu toggle), incremental `LightEngine` with dirty-column queue, smooth-lighting toggle | — |
| `proto` | Varint protocol + **packet batching** (many packets in one buffer) + deflate payload compression | — |
| `path` | A\* pathfinding with optional expansion cap (`astar_bounded`) — skips a path instead of spiking a frame | — |
| `region` | Sodium-style render regions (4³ sections) with per-section dirty flags + world RegionSet | Sodium |
| `sort` | Translucent quads sorted back-to-front (painter's algorithm, stable) | Sodium |
| `pipeline` | **Rebuild queue**: dirty sections rebuilt nearest-first under the frame budget | Sodium |
| `debug` | F3 debug overlay section (rendered in-game via Fabric HUD element): FPS / 1% low / p99, culled chunk+entity %, quality level, cache hit ratio, budgets | — |
| `pipeline` | Orchestrator wiring culling + entity culling + tick scheduling + adaptive quality + stats | — |

## Build

```bash
cargo build --release        # -> target/release/librustperf.so (Rust core)
cd bridge && ./gradlew build   # -> bridge/build/libs/rustperf-bridge-1.0.0.jar (Fabric mod, embeds the .so)
cargo test --release         # 169 unit tests + quickcheck
```

Requires a Rust toolchain (`rustup`) and a JDK (25 to build the bridge, 25+ at runtime).
The bridge is a plain Gradle `java` project: MC 26.x ships its client jar already
in official Mojang mappings and has no intermediary mappings, so the bridge
compiles directly against the official 26.3 client jar (downloaded automatically
from `piston-meta.mojang.com`) — no remapping step needed.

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
`cargo test` (169 tests + quickcheck), `cargo doc`, native builds for linux-x64 + windows-x64 (PE32+ check),
and the Fabric bridge jar (uploaded as CI artifact `rustperf-mod-jar`).

`.github/workflows/ci.yml` runs `cargo test --release` and `cargo build --release`
on every pull request and push to `vibe/*` branches (source fetched via codeload
tarball because this repository uses the sha256 git object format).
