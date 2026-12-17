use crate::palette::{pack_palette, unpack_palette};

pub const SECTION_VOLUME: usize = 16 * 16 * 16;

pub fn choose_bits(states: &[i32]) -> usize {
    let max = states.iter().map(|&v| v.max(0) as u64).max().unwrap_or(0);
    if max < (1 << 4) {
        4
    } else if max < (1 << 8) {
        8
    } else if max < (1 << 16) {
        16
    } else {
        32
    }
}

pub fn encode_section(states: &[i32]) -> Vec<u8> {
    assert_eq!(states.len(), SECTION_VOLUME);
    let bits = choose_bits(states);
    let packed = pack_palette(states, bits);
    let mut out = Vec::with_capacity(1 + packed.len() * 8);
    out.push(bits as u8);
    for word in packed {
        out.extend_from_slice(&word.to_le_bytes());
    }
    out
}

pub fn decode_section(bytes: &[u8]) -> Vec<i32> {
    if bytes.is_empty() {
        return Vec::new();
    }
    let bits = bytes[0] as usize;
    let (words_slice, _) = bytes[1..].as_chunks::<8>();
    let words: Vec<u64> = words_slice.iter().map(|c| u64::from_le_bytes(*c)).collect();
    unpack_palette(&words, bits, SECTION_VOLUME)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn section_roundtrip() {
        let mut states = vec![0i32; SECTION_VOLUME];
        for (i, slot) in states.iter_mut().enumerate() {
            *slot = ((i * 31) % 7) as i32;
        }
        let enc = encode_section(&states);
        assert_eq!(decode_section(&enc), states);
    }

    #[test]
    fn mostly_air_section_compresses_well() {
        let mut states = vec![0i32; SECTION_VOLUME];
        for slot in states.iter_mut().step_by(97) {
            *slot = 1;
        }
        let enc = encode_section(&states);
        assert!(
            enc.len() < SECTION_VOLUME,
            "expected compression, got {} bytes",
            enc.len()
        );
        assert_eq!(decode_section(&enc), states);
    }

    #[test]
    fn bits_selection() {
        assert_eq!(choose_bits(&[0, 15]), 4);
        assert_eq!(choose_bits(&[0, 200]), 8);
        assert_eq!(choose_bits(&[0, 70000]), 32);
    }
}
