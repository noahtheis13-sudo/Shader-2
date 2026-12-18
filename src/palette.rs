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
    for (chunk_idx, chunk) in values.chunks(per_long).enumerate() {
        let mut word = 0u64;
        let mut shift = 0usize;
        for &v in chunk {
            word |= ((v as u32 as u64) & mask) << shift;
            shift += bits;
        }
        out[chunk_idx] = word;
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
    for (word_idx, &word) in packed.iter().enumerate() {
        let mut shift = 0usize;
        for slot in 0..per_long {
            let i = word_idx * per_long + slot;
            if i >= count {
                return out;
            }
            out.push(((word >> shift) & mask) as u32 as i32);
            shift += bits;
        }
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
    fn palette_handles_non_multiple_of_per_long() {
        let values: Vec<i32> = (0..7).collect();
        let packed = pack_palette(&values, 4);
        assert_eq!(packed.len(), 1);
        assert_eq!(unpack_palette(&packed, 4, 7), values);
    }

    #[test]
    fn palette_packed_size_is_smaller_than_int_array() {
        let values = vec![5i32; 4096];
        let packed = pack_palette(&values, 4);
        assert!(packed.len() * 8 < values.len() * 4);
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Palette {
    Single(i32),
    Linear { bits: usize, values: Vec<i32> },
    Global,
}

pub fn encode_with_palette(states: &[i32], global_max: i32) -> (Palette, Vec<u64>) {
    let mut distinct: Vec<i32> = states.to_vec();
    distinct.sort_unstable();
    distinct.dedup();
    if distinct.len() == 1 {
        return (Palette::Single(distinct[0]), Vec::new());
    }
    let max = distinct.last().copied().unwrap_or(0).max(0);
    if max >= global_max {
        return (Palette::Global, pack_palette(states, 32));
    }
    let bits = if max < (1 << 4) {
        4
    } else if max < (1 << 8) {
        8
    } else {
        16
    };
    (
        Palette::Linear {
            bits,
            values: distinct,
        },
        pack_palette(states, bits),
    )
}

pub fn decode_with_palette(palette: &Palette, packed: &[u64], count: usize) -> Vec<i32> {
    match palette {
        Palette::Single(v) => vec![*v; count],
        Palette::Linear { bits, .. } => unpack_palette(packed, *bits, count),
        Palette::Global => unpack_palette(packed, 32, count),
    }
}

#[cfg(test)]
mod mc_palette_tests {
    use super::*;

    #[test]
    fn single_value_palette() {
        let states = vec![7i32; 4096];
        let (pal, packed) = encode_with_palette(&states, 1 << 16);
        assert_eq!(pal, Palette::Single(7));
        assert!(packed.is_empty());
        assert_eq!(decode_with_palette(&pal, &packed, 4096), states);
    }

    #[test]
    fn linear_palette_roundtrip() {
        let states: Vec<i32> = (0..4096).map(|i| i % 5).collect();
        let (pal, packed) = encode_with_palette(&states, 1 << 16);
        assert!(matches!(pal, Palette::Linear { bits: 4, .. }));
        assert_eq!(decode_with_palette(&pal, &packed, 4096), states);
    }

    #[test]
    fn global_palette_fallback() {
        let states: Vec<i32> = (0..100).map(|i| i * 1000).collect();
        let (pal, packed) = encode_with_palette(&states, 1 << 16);
        assert_eq!(pal, Palette::Global);
        assert_eq!(decode_with_palette(&pal, &packed, 100), states);
    }
}

#[cfg(test)]
mod two_value_tests {
    use super::*;

    #[test]
    fn two_values_pack_into_1_bit() {
        let values = vec![0i32, 1, 1, 0, 1, 0, 0, 1];
        let packed = pack_palette(&values, 1);
        assert_eq!(packed.len(), 1);
        assert_eq!(unpack_palette(&packed, 1, values.len()), values);
    }
}
