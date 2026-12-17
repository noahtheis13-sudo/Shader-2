pub const MOD_ID: &str = "chunkpack";
pub const ABI_VERSION: i32 = 1;

#[no_mangle]
pub extern "C" fn chunkpack_init() -> i32 {
    ABI_VERSION
}

#[no_mangle]
pub extern "C" fn chunkpack_mod_id() -> *const u8 {
    MOD_ID.as_ptr()
}

pub fn compress_chunk(states: &[i32]) -> Vec<u8> {
    rustperf::codec::encode_chunk(states)
}

pub fn decompress_chunk(bytes: &[u8]) -> Vec<i32> {
    rustperf::codec::decode_chunk(bytes)
}

#[cfg(test)]
mod tests {
    use super::*;
    use rustperf::codec::{SECTIONS_PER_CHUNK, SECTION_VOLUME};

    #[test]
    fn chunk_roundtrip_via_mod() {
        let mut chunk = vec![0i32; SECTIONS_PER_CHUNK * SECTION_VOLUME];
        for i in (0..chunk.len()).step_by(1009) {
            chunk[i] = 5;
        }
        let enc = compress_chunk(&chunk);
        assert!(enc.len() * 2 < chunk.len() * 4, "expected >2x byte compression, got {} bytes", enc.len());
        assert_eq!(decompress_chunk(&enc), chunk);
    }
}
