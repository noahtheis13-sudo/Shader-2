pub const MOD_ID: &str = "fastlight";
pub const ABI_VERSION: i32 = 1;

#[no_mangle]
pub extern "C" fn fastlight_init() -> i32 {
    ABI_VERSION
}

#[no_mangle]
pub extern "C" fn fastlight_mod_id() -> *const u8 {
    MOD_ID.as_ptr()
}

pub fn light_levels(
    blocks: &[i32], width: usize, height: usize, depth: usize,
    torch_seeds: &[(usize, usize, usize)],
) -> Vec<u8> {
    let sky = rustperf::light::flood_sky_light(blocks, width, height, depth);
    let block = rustperf::light::flood_block_light(blocks, torch_seeds, width, height, depth);
    sky.iter().zip(block.iter()).map(|(&a, &b)| a.max(b)).collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn torch_lights_dark_cavity() {
        let (w, h, d) = (5usize, 5usize, 5usize);
        let mut blocks = vec![0i32; w * h * d];
        let idx = |x: usize, y: usize, z: usize| x + w * (z + d * y);
        for x in 0..w {
            for y in 0..h {
                for z in 0..d {
                    if x == 0 || y == 0 || z == 0 || x == w - 1 || y == h - 1 || z == d - 1 {
                        blocks[idx(x, y, z)] = 1;
                    }
                }
            }
        }
        let light = light_levels(&blocks, w, h, d, &[(2, 2, 2)]);
        assert_eq!(light[idx(2, 2, 2)], 15);
        assert!(light[idx(2, 2, 1)] < 15);
    }
}
