pub fn pack_palette(values: &[i32], bits: usize) -> Vec<u64> {
    let bits = bits.clamp(1, 32);
    let per_long = 64 / bits;
    let longs = values.len().div_ceil(per_long);
    let mask: u64 = if bits >= 32 {
        u64::from(u32::MAX)
    } else {
        (1u64 << bits) - 1
    };
    let mut out = vec![0u64; longs];
    for (i, &v) in values.iter().enumerate() {
        let slot = (i % per_long) * bits;
        out[i / per_long] |= ((v as u32 as u64) & mask) << slot;
    }
    out
}

pub fn unpack_palette(packed: &[u64], bits: usize, count: usize) -> Vec<i32> {
    let bits = bits.clamp(1, 32);
    let per_long = 64 / bits;
    let mask: u64 = if bits >= 32 {
        u64::from(u32::MAX)
    } else {
        (1u64 << bits) - 1
    };
    let mut out = Vec::with_capacity(count);
    for i in 0..count {
        let slot = (i % per_long) * bits;
        let v = (packed[i / per_long] >> slot) & mask;
        out.push(v as u32 as i32);
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn palette_roundtrip() {
        let values: Vec<i32> = (0..1000).map(|i| (i * 7 + 3) % 16).collect();
        for bits in [1usize, 4, 5, 8, 16, 32] {
            let max_val = if bits >= 32 {
                i32::MAX
            } else {
                (1i32 << bits) - 1
            };
            let clipped: Vec<i32> = values.iter().map(|v| (*v).min(max_val)).collect();
            let packed = pack_palette(&clipped, bits);
            let back = unpack_palette(&packed, bits, clipped.len());
            assert_eq!(back, clipped, "roundtrip failed for bits={}", bits);
        }
    }

    #[test]
    fn palette_packed_size_is_smaller_than_int_array() {
        let values = vec![5i32; 4096];
        let packed = pack_palette(&values, 4);
        assert!(packed.len() * 8 < values.len() * 4);
    }
}
