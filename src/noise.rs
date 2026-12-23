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

/// Fractal Brownian motion: sum of value-noise octaves with halving
/// amplitude and doubling frequency — richer terrain than 2 fixed octaves.
pub fn fbm(x: f64, z: f64, octaves: u32) -> f64 {
    let mut sum = 0.0;
    let mut amp = 1.0;
    let mut freq = 1.0;
    let mut norm = 0.0;
    for _ in 0..octaves.max(1) {
        sum += value_noise(x * freq, z * freq) * amp;
        norm += amp;
        amp *= 0.5;
        freq *= 2.0;
    }
    sum / norm
}

/// Ridged multifractal: sharp crests (1 - |noise|)² — classic for mountains.
pub fn ridged_fbm(x: f64, z: f64, octaves: u32) -> f64 {
    let mut sum = 0.0;
    let mut amp = 1.0;
    let mut freq = 1.0;
    let mut norm = 0.0;
    for _ in 0..octaves.max(1) {
        let n = value_noise(x * freq, z * freq);
        let r = 1.0 - (2.0 * n - 1.0).abs();
        sum += r * r * amp;
        norm += amp;
        amp *= 0.5;
        freq *= 2.0;
    }
    sum / norm
}

/// Ridged terrain height: mountains with sharp ridges, clamped to range.
pub fn ridged_terrain_height(x: i64, z: i64, base: i32, amplitude: i32) -> i32 {
    let r = ridged_fbm(x as f64 / 48.0, z as f64 / 48.0, 4);
    let h = base as f64 + (r - 0.35) * 2.2 * amplitude as f64;
    h.round()
        .clamp((base - amplitude) as f64, (base + amplitude) as f64) as i32
}

pub fn terrain_height(x: i64, z: i64, base: i32, amplitude: i32) -> i32 {
    let n = value_noise(x as f64 / 24.0, z as f64 / 24.0);
    let detail = fbm(x as f64 / 7.0 + 1000.0, z as f64 / 7.0 + 1000.0, 4);
    let h = base as f64 + (n * 0.75 + detail * 0.25 - 0.5) * 2.0 * amplitude as f64;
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
    fn ridged_terrain_stays_in_range_and_has_crests() {
        let mut max_v = 0.0f64;
        for i in -300..300i64 {
            let h = ridged_terrain_height(i, i * 3, 64, 48);
            assert!((16..=112).contains(&h), "out of range: {h}");
            max_v = max_v.max(ridged_fbm(i as f64, 0.0, 4));
        }
        assert!(
            max_v > 0.5,
            "ridged noise should produce crests, max={max_v}"
        );
    }

    #[test]
    fn fbm_stays_in_unit_range() {
        for i in -200..200i64 {
            let v = fbm(i as f64 * 0.37, i as f64 * 1.91, 4);
            assert!((0.0..=1.0).contains(&v), "fbm out of range: {v}");
        }
    }

    #[test]
    fn fbm_more_octaves_smoother_variance() {
        // more octaves -> value closer to 0.5 on average (less extreme)
        let avg = |oct: u32| (0..400i64).map(|i| fbm(i as f64, 0.0, oct)).sum::<f64>() / 400.0;
        let a1 = (avg(1) - 0.5).abs();
        let a4 = (avg(4) - 0.5).abs();
        assert!(a4 <= a1 + 0.05, "a1={a1} a4={a4}");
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
