fn hash2(x: i64, z: i64) -> u64 {
    let mut h =
        (x as u64).wrapping_mul(0x9E3779B97F4A7C15) ^ (z as u64).wrapping_mul(0xC2B2AE3D27D4EB4F);
    h ^= h >> 33;
    h = h.wrapping_mul(0xFF51AFD7ED558CCD);
    h ^= h >> 33;
    h
}

fn value_noise(x: f64, z: f64) -> f64 {
    let x0 = x.floor() as i64;
    let z0 = z.floor() as i64;
    let fx = x - x0 as f64;
    let fz = z - z0 as f64;
    let smooth = |t: f64| t * t * (3.0 - 2.0 * t);
    let v00 = (hash2(x0, z0) % 1000) as f64 / 1000.0;
    let v10 = (hash2(x0 + 1, z0) % 1000) as f64 / 1000.0;
    let v01 = (hash2(x0, z0 + 1) % 1000) as f64 / 1000.0;
    let v11 = (hash2(x0 + 1, z0 + 1) % 1000) as f64 / 1000.0;
    let a = v00 + (v10 - v00) * smooth(fx);
    let b = v01 + (v11 - v01) * smooth(fx);
    a + (b - a) * smooth(fz)
}

pub fn terrain_height(x: i64, z: i64, base: i32, amplitude: i32) -> i32 {
    let n = value_noise(x as f64 / 24.0, z as f64 / 24.0);
    let n2 = value_noise(x as f64 / 7.0 + 1000.0, z as f64 / 7.0 + 1000.0);
    let h = base as f64 + (n * 0.75 + n2 * 0.25 - 0.5) * 2.0 * amplitude as f64;
    h.round() as i32
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn deterministic() {
        for (x, z) in [(0, 0), (123, -456), (-9999, 42)] {
            assert_eq!(terrain_height(x, z, 64, 32), terrain_height(x, z, 64, 32));
        }
    }

    #[test]
    fn within_amplitude_range() {
        for x in -500..500i64 {
            for z in -500..500i64 {
                let h = terrain_height(x, z, 64, 32);
                assert!(
                    (32..=96).contains(&h),
                    "out of range: {} at ({},{})",
                    h,
                    x,
                    z
                );
            }
        }
    }
}
