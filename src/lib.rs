pub mod bench;
pub mod cull;
pub mod heightmap;
pub mod palette;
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
