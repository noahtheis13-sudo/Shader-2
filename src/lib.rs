pub mod bench;
pub mod config;
pub mod cull;
pub mod frustum;
pub mod heightmap;
pub mod light;
pub mod mesh;
pub mod palette;
pub mod proto;
pub mod rle;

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
