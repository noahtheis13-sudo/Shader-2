pub mod arena;
pub mod bench;
pub mod codec;
pub mod config;
pub mod cull;
pub mod frustum;
pub mod heightmap;
pub mod light;
pub mod mesh;
pub mod noise;
pub mod palette;
pub mod pipeline;
pub mod proto;
pub mod rle;
pub mod spatial;
pub mod stats;
pub mod stream;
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
