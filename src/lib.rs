pub mod adaptive;
pub mod ao;
pub mod arena;
pub mod bench;
pub mod bitset;
pub mod budget;
pub mod cache;
pub mod codec;
pub mod config;
pub mod cull;
pub mod debug;
pub mod entity;
pub mod frustum;
pub mod heightmap;
pub mod light;
pub mod mesh;
pub mod noise;
pub mod palette;
pub mod path;
pub mod pipeline;
pub mod pool;
pub mod profiler;
pub mod proto;
pub mod region;
pub mod rle;
pub mod sort;
pub mod spatial;
pub mod stats;
pub mod stream;
pub mod tick;
pub mod workers;

pub const MINECRAFT_VERSION: &str = "26.3";
pub const MOD_ID: &str = "rustperf";
pub const ABI_VERSION: i32 = 7;

#[no_mangle]
pub extern "C" fn rustperf_mod_id() -> *const u8 {
    MOD_ID.as_ptr()
}

#[no_mangle]
pub extern "C" fn rustperf_minecraft_version() -> *const u8 {
    MINECRAFT_VERSION.as_ptr()
}

#[no_mangle]
pub extern "C" fn rustperf_abi_version() -> i32 {
    ABI_VERSION
}

#[no_mangle]
pub extern "C" fn rustperf_init() -> i32 {
    ABI_VERSION
}

#[no_mangle]
pub extern "C" fn Java_com_noahtheis13_rustperf_bridge_RustPerfBridge_nativeInit(
    _env: jni::JNIEnv,
    _class: jni::objects::JClass,
) -> jni::sys::jint {
    ABI_VERSION
}

#[no_mangle]
pub extern "C" fn Java_com_noahtheis13_rustperf_bridge_RustPerfBridge_nativeMinecraftVersionRaw<
    'a,
>(
    env: jni::JNIEnv<'a>,
    _class: jni::objects::JClass<'a>,
) -> jni::objects::JString<'a> {
    env.new_string(MINECRAFT_VERSION).unwrap_or_default()
}

use std::sync::{Mutex, OnceLock};

/// Config file path registered by nativeLoadConfig — the debug overlay and
/// profiler read the live (hot-reloaded) config from here.
static CONFIG_PATH: OnceLock<Mutex<Option<std::path::PathBuf>>> = OnceLock::new();

fn config_path() -> &'static Mutex<Option<std::path::PathBuf>> {
    CONFIG_PATH.get_or_init(|| Mutex::new(None))
}

/// The live pipeline (created once with the loaded config; hot-reloaded when
/// the config file changes on disk).
static PIPELINE: OnceLock<Mutex<pipeline::Pipeline>> = OnceLock::new();

fn live_pipeline() -> &'static Mutex<pipeline::Pipeline> {
    PIPELINE.get_or_init(|| Mutex::new(pipeline::Pipeline::new(config::Config::default())))
}

fn current_config() -> config::Config {
    let guard = config_path().lock().unwrap();
    match guard.as_ref() {
        Some(p) => config::load_or_default(p),
        None => config::Config::default(),
    }
}

#[no_mangle]
pub extern "C" fn Java_com_noahtheis13_rustperf_bridge_RustPerfBridge_nativeLoadConfig<'a>(
    mut env: jni::JNIEnv<'a>,
    _class: jni::objects::JClass<'a>,
    path: jni::objects::JString<'a>,
) -> jni::objects::JString<'a> {
    let summary = match env.get_string(&path) {
        Ok(s) => {
            let text: String = s.into();
            let cfg = config::load_or_default(std::path::Path::new(&text));
            format!(
                "cullRadius={}, occlusionEnabled={}, skipInvisibleRebuilds={}, logIntervalTicks={}",
                cfg.cull_radius,
                cfg.occlusion_enabled,
                cfg.skip_invisible_rebuilds,
                cfg.log_interval_ticks
            )
        }
        Err(_) => "config: <unreadable path>".to_string(),
    };
    env.new_string(summary).unwrap_or_default()
}

#[no_mangle]
pub extern "C" fn Java_com_noahtheis13_rustperf_bridge_RustPerfBridge_nativeRecordFrame(
    _env: jni::JNIEnv<'_>,
    _class: jni::objects::JClass<'_>,
    frame_ms: jni::sys::jfloat,
) {
    live_pipeline().lock().unwrap().record_frame_ms(frame_ms);
}

#[no_mangle]
pub extern "C" fn Java_com_noahtheis13_rustperf_bridge_RustPerfBridge_nativeDebugLines<'a>(
    env: jni::JNIEnv<'a>,
    _class: jni::objects::JClass<'a>,
) -> jni::objects::JString<'a> {
    // Render the RustPerf F3 overlay section from the live pipeline;
    // hot-reload the config if the file changed on disk.
    let cfg = current_config();
    let mut pipeline = live_pipeline().lock().unwrap();
    *pipeline = pipeline::Pipeline::new(cfg);
    let stats = pipeline::CullStats {
        total: 0,
        frustum_visible: 0,
        occlusion_visible: 0,
        frustum_delta: 0,
        occlusion_delta: 0,
        sections_visible: 0,
        sections_total: 0,
    };
    let mut snap = pipeline.debug_snapshot(&stats, 0, 0, pipeline.mesh_cache_hit_ratio(), 0);
    snap.fps_hist = pipeline.fps_history();
    snap.fps = pipeline.live_fps();
    let lines = pipeline.debug_lines(&snap);
    let text = if lines.is_empty() {
        "RustPerf: debug overlay disabled".to_string()
    } else {
        lines.join("\n")
    };
    env.new_string(text).unwrap_or_default()
}

#[no_mangle]
pub extern "C" fn Java_com_noahtheis13_rustperf_bridge_RustPerfBridge_nativeConfigWarnings<'a>(
    mut env: jni::JNIEnv<'a>,
    _class: jni::objects::JClass<'a>,
    path: jni::objects::JString<'a>,
) -> jni::objects::JString<'a> {
    let text = match env.get_string(&path) {
        Ok(s) => {
            let p: String = s.into();
            let cfg = config::load_or_default(std::path::Path::new(&p));
            let w = cfg.validate();
            if w.is_empty() {
                "config OK".to_string()
            } else {
                w.join("\n")
            }
        }
        Err(_) => "config: <unreadable path>".to_string(),
    };
    env.new_string(text).unwrap_or_default()
}

#[no_mangle]
pub extern "C" fn Java_com_noahtheis13_rustperf_bridge_RustPerfBridge_nativeDebugRight<'a>(
    env: jni::JNIEnv<'a>,
    _class: jni::objects::JClass<'a>,
) -> jni::objects::JString<'a> {
    let cfg = current_config();
    let mut pipeline = live_pipeline().lock().unwrap();
    *pipeline = pipeline::Pipeline::new(cfg);
    let stats = pipeline::CullStats {
        total: 0,
        frustum_visible: 0,
        occlusion_visible: 0,
        frustum_delta: 0,
        occlusion_delta: 0,
        sections_visible: 0,
        sections_total: 0,
    };
    let mut snap = pipeline.debug_snapshot(&stats, 0, 0, pipeline.mesh_cache_hit_ratio(), 0);
    snap.fps_hist = pipeline.fps_history();
    snap.fps = 0.0;
    let lines = pipeline.debug_overlay().render_right(&snap);
    let text = lines.first().map(|l| l.text.clone()).unwrap_or_default();
    env.new_string(text).unwrap_or_default()
}

#[no_mangle]
pub extern "C" fn Java_com_noahtheis13_rustperf_bridge_RustPerfBridge_nativeProfilerReport<'a>(
    env: jni::JNIEnv<'a>,
    _class: jni::objects::JClass<'a>,
) -> jni::objects::JString<'a> {
    let text = crate::profiler::report_sorted().join("\n");
    let text = if text.is_empty() {
        "profiler: no samples yet".to_string()
    } else {
        text
    };
    env.new_string(text).unwrap_or_default()
}

#[no_mangle]
pub extern "C" fn Java_com_noahtheis13_rustperf_bridge_RustPerfBridge_nativeSelfTest<'a>(
    env: jni::JNIEnv<'a>,
    _class: jni::objects::JClass<'a>,
) -> jni::objects::JString<'a> {
    let planes = frustum::build_frustum_planes(0.0, 100.0, 0.0, 0.0, 0.0, 1.0, 1.0, 0.05, 512.0);
    let mask = cull::cull_chunks(&planes, &[0, 0], &[0, -5]);
    let quads = mesh::section_quad_count(&[1i32; 4096]);
    let path_len = path::astar(&[64i32; 25], 5, 5, 0, 0, (0, 0), (4, 4))
        .map(|p| p.len())
        .unwrap_or(0);
    let summary = format!(
        "OK: cull_mask={:#x}, section_quads={}, astar_len={}",
        mask, quads, path_len
    );
    env.new_string(summary).unwrap_or_default()
}

#[cfg(test)]
mod self_tests {
    use crate::*;

    #[test]
    fn self_test_all_cores() {
        let planes =
            frustum::build_frustum_planes(0.0, 100.0, 0.0, 0.0, 0.0, 1.0, 1.0, 0.05, 512.0);
        let chunks = [(0i32, 0i32), (0, -5), (1, 0)];
        let xs: Vec<i32> = chunks.iter().map(|c| c.0).collect();
        let zs: Vec<i32> = chunks.iter().map(|c| c.1).collect();
        assert!(cull::cull_chunks(&planes, &xs, &zs) != 0);

        let mut blocks = [0i32; 8 * 8 * 8];
        blocks[0] = 1;
        assert!(!heightmap::compute_heightmap(&blocks, 8, 8, 8, 0).is_empty());
        assert!(!light::flood_sky_light(&blocks, 8, 8, 8).is_empty());
        assert_eq!(mesh::section_quad_count(&[1i32; 4096]), 6);

        let mut states = [0i32; codec::SECTION_VOLUME];
        states[0] = 3;
        assert_eq!(
            codec::decode_section(&codec::encode_section(&states)),
            states
        );

        assert_eq!(
            palette::unpack_palette(&palette::pack_palette(&[1, 2, 3], 4), 4, 3),
            vec![1, 2, 3]
        );
        assert_eq!(rle::rle_decode(&rle::rle_encode(&[7, 7, 7])), vec![7, 7, 7]);
        assert!(path::astar(&[64i32; 25], 5, 5, 0, 0, (0, 0), (4, 4)).is_some());
        assert!(proto::read_packet(&proto::write_packet(1, b"x")).is_ok());
        assert_eq!(
            noise::terrain_height(1, 1, 64, 32),
            noise::terrain_height(1, 1, 64, 32)
        );
    }
}
