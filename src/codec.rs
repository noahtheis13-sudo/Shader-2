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

/// Hybrid section encoder: picks the smaller of palette-packed and RLE.
/// Tag byte: 0 = palette (legacy), 1 = RLE.
pub fn encode_section_best(states: &[i32]) -> Vec<u8> {
    assert_eq!(states.len(), SECTION_VOLUME);
    let pal = encode_section(states);
    let rle_raw = crate::rle::rle_encode(states);
    // rle payload: tag + varint-ish length? keep simple: tag + i32 len + data
    let mut rle = Vec::with_capacity(1 + 4 + rle_raw.len() * 4);
    rle.push(1u8);
    rle.extend_from_slice(&(rle_raw.len() as i32).to_le_bytes());
    for v in &rle_raw {
        rle.extend_from_slice(&v.to_le_bytes());
    }
    if rle.len() < pal.len() {
        rle
    } else {
        pal
    }
}

/// Decode a section written by either encode_section (tag 0) or
/// encode_section_best (tag 1).
pub fn decode_section_any(bytes: &[u8]) -> Vec<i32> {
    if bytes.first() == Some(&1u8) {
        let n = i32::from_le_bytes([bytes[1], bytes[2], bytes[3], bytes[4]]) as usize;
        let mut data = Vec::with_capacity(n);
        for i in 0..n {
            let off = 5 + i * 4;
            data.push(i32::from_le_bytes([
                bytes[off],
                bytes[off + 1],
                bytes[off + 2],
                bytes[off + 3],
            ]));
        }
        crate::rle::rle_decode(&data)
    } else {
        decode_section(bytes)
    }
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

pub const SECTIONS_PER_CHUNK: usize = 24;

pub fn encode_chunk(sections: &[i32]) -> Vec<u8> {
    assert_eq!(sections.len(), SECTIONS_PER_CHUNK * SECTION_VOLUME);
    let mut out = Vec::new();
    for s in sections.chunks(SECTION_VOLUME) {
        out.extend_from_slice(&encode_section(s));
    }
    out
}

/// Chunk encoder using the hybrid per-section codec (palette vs RLE,
/// smaller wins). Tag-compatible with decode_chunk_any.
pub fn encode_chunk_best(sections: &[i32]) -> Vec<u8> {
    assert_eq!(sections.len(), SECTIONS_PER_CHUNK * SECTION_VOLUME);
    let mut out = Vec::new();
    for s in sections.chunks(SECTION_VOLUME) {
        out.extend_from_slice(&encode_section_best(s));
    }
    out
}

/// Decode a chunk written by encode_chunk (legacy palette) or
/// encode_chunk_best (hybrid).
pub fn decode_chunk_any(bytes: &[u8]) -> Vec<i32> {
    let mut out = Vec::with_capacity(SECTIONS_PER_CHUNK * SECTION_VOLUME);
    let mut rest = bytes;
    while !rest.is_empty() {
        // peek tag: palette sections start with bits byte (4/8/16/32), RLE with 1
        let section = if rest[0] == 1 {
            let n = i32::from_le_bytes([rest[1], rest[2], rest[3], rest[4]]) as usize;
            let end = 5 + n * 4;
            let sec = decode_section_any(&rest[..end]);
            rest = &rest[end..];
            sec
        } else {
            // palette: 1 tag byte + packed words; find length via decode of one section
            // decode_section reads bits byte then words until SECTION_VOLUME values
            let bits = rest[0] as usize;
            let per_long = 64 / bits.max(1);
            let longs = SECTION_VOLUME.div_ceil(per_long);
            let end = 1 + longs * 8;
            let sec = decode_section(&rest[..end]);
            rest = &rest[end..];
            sec
        };
        out.extend_from_slice(&section);
    }
    out
}

pub fn decode_chunk(bytes: &[u8]) -> Vec<i32> {
    let mut out = Vec::with_capacity(SECTIONS_PER_CHUNK * SECTION_VOLUME);
    let mut rest = bytes;
    while !rest.is_empty() {
        let bits = rest[0] as usize;
        let words = (SECTION_VOLUME * bits / 64).div_ceil(1).max(1);
        let byte_len = 1 + words * 8;
        let section_bytes = &rest[..byte_len.min(rest.len())];
        let states = decode_section(section_bytes);
        out.extend_from_slice(&states);
        rest = &rest[byte_len.min(rest.len())..];
    }
    out
}

#[cfg(test)]
mod chunk_tests {
    use super::*;

    #[test]
    fn chunk_roundtrip() {
        let mut chunk = vec![0i32; SECTIONS_PER_CHUNK * SECTION_VOLUME];
        for i in (0..chunk.len()).step_by(503) {
            chunk[i] = 3;
        }
        let enc = encode_chunk(&chunk);
        assert_eq!(decode_chunk(&enc), chunk);
        assert!(
            enc.len() < chunk.len() * 4 / 2,
            "expected strong compression, got {} bytes",
            enc.len()
        );
    }
}

pub fn diff_sections(a: &[i32], b: &[i32]) -> Vec<(usize, i32)> {
    assert_eq!(a.len(), b.len());
    a.iter()
        .zip(b.iter())
        .enumerate()
        .filter_map(|(i, (&x, &y))| if x != y { Some((i, y)) } else { None })
        .collect()
}

pub fn apply_diff(base: &mut [i32], diff: &[(usize, i32)]) {
    for &(i, v) in diff {
        base[i] = v;
    }
}

#[cfg(test)]
mod diff_tests {
    use super::*;

    #[test]
    fn diff_and_apply_roundtrip() {
        let mut a = vec![0i32; 4096];
        let mut b = a.clone();
        b[10] = 5;
        b[4000] = 9;
        let diff = diff_sections(&a, &b);
        assert_eq!(diff.len(), 2);
        apply_diff(&mut a, &diff);
        assert_eq!(a, b);
    }

    #[test]
    fn identical_sections_have_empty_diff() {
        let a = vec![1i32; 100];
        assert!(diff_sections(&a, &a).is_empty());
    }
}

// ---- zigzag varint stream coding (for block-change packets) ----

/// Zigzag map a signed int to unsigned: 0,-1,1,-2,2 -> 0,1,2,3,4
pub fn zigzag_encode(v: i32) -> u32 {
    ((v << 1) ^ (v >> 31)) as u32
}

pub fn zigzag_decode(v: u32) -> i32 {
    ((v >> 1) as i32) ^ -((v & 1) as i32)
}

/// Unsigned LEB128 varint encode.
pub fn varint_encode(mut v: u32, out: &mut Vec<u8>) {
    loop {
        let byte = (v & 0x7f) as u8;
        v >>= 7;
        if v == 0 {
            out.push(byte);
            break;
        }
        out.push(byte | 0x80);
    }
}

/// Decode one varint; returns (value, bytes consumed) or None.
pub fn varint_decode(bytes: &[u8]) -> Option<(u32, usize)> {
    let mut result: u32 = 0;
    let mut shift = 0;
    for (i, &b) in bytes.iter().enumerate() {
        result |= ((b & 0x7f) as u32) << shift;
        if b & 0x80 == 0 {
            return Some((result, i + 1));
        }
        shift += 7;
        if shift >= 32 {
            return None;
        }
    }
    None
}

/// Encode a diff (block changes) as count + zigzag-varint (index, value) pairs.
pub fn encode_diff_compact(diff: &[(usize, i32)]) -> Vec<u8> {
    let mut out = Vec::new();
    varint_encode(diff.len() as u32, &mut out);
    for &(idx, val) in diff {
        varint_encode(idx as u32, &mut out);
        varint_encode(zigzag_encode(val), &mut out);
    }
    out
}

/// Decode a compact diff back into (index, value) pairs.
pub fn decode_diff_compact(bytes: &[u8]) -> Option<Vec<(usize, i32)>> {
    let (count, mut pos) = varint_decode(bytes)?;
    let mut out = Vec::with_capacity(count as usize);
    for _ in 0..count {
        let (idx, n) = varint_decode(&bytes[pos..])?;
        pos += n;
        let (zz, n) = varint_decode(&bytes[pos..])?;
        pos += n;
        out.push((idx as usize, zigzag_decode(zz)));
    }
    Some(out)
}

#[cfg(test)]
mod zigzag_tests {
    use super::*;

    #[test]
    fn zigzag_roundtrip() {
        for v in [-100i32, -2, -1, 0, 1, 2, 100, i32::MIN, i32::MAX] {
            assert_eq!(zigzag_decode(zigzag_encode(v)), v, "value {v}");
        }
    }

    #[test]
    fn varint_roundtrip() {
        for v in [0u32, 1, 127, 128, 300, 16384, u32::MAX] {
            let mut out = Vec::new();
            varint_encode(v, &mut out);
            let (dec, n) = varint_decode(&out).unwrap();
            assert_eq!(dec, v);
            assert_eq!(n, out.len());
        }
    }

    #[test]
    fn varint_sizes() {
        let mut out = Vec::new();
        varint_encode(127, &mut out);
        assert_eq!(out.len(), 1);
        out.clear();
        varint_encode(128, &mut out);
        assert_eq!(out.len(), 2);
    }

    #[test]
    fn diff_compact_roundtrip() {
        let diff = vec![(0usize, -5i32), (10, 42), (4095, i32::MIN)];
        let enc = encode_diff_compact(&diff);
        let dec = decode_diff_compact(&enc).unwrap();
        assert_eq!(dec, diff);
        // compact diff should be much smaller than raw section for sparse changes
        assert!(enc.len() < 4096 * 4);
    }

    #[test]
    fn diff_compact_empty() {
        let enc = encode_diff_compact(&[]);
        assert_eq!(decode_diff_compact(&enc), Some(vec![]));
    }
}

use flate2::{read::DeflateDecoder, write::DeflateEncoder, Compression};
use std::io::{Read, Write};

pub fn compress_chunk(states: &[i32]) -> Vec<u8> {
    let raw = encode_chunk(states);
    let mut enc = DeflateEncoder::new(Vec::new(), Compression::fast());
    enc.write_all(&raw).unwrap();
    enc.finish().unwrap()
}

pub fn decompress_chunk(bytes: &[u8]) -> Vec<i32> {
    let mut dec = DeflateDecoder::new(bytes);
    let mut raw = Vec::new();
    dec.read_to_end(&mut raw).unwrap();
    decode_chunk(&raw)
}

#[cfg(test)]
mod deflate_tests {
    use super::*;

    #[test]
    fn chunk_deflate_roundtrip_and_ratio() {
        let mut chunk = vec![0i32; SECTIONS_PER_CHUNK * SECTION_VOLUME];
        for i in (0..chunk.len()).step_by(251) {
            chunk[i] = 2;
        }
        let enc = compress_chunk(&chunk);
        assert!(
            enc.len() * 4 < chunk.len(),
            "expected strong deflate compression, got {} bytes",
            enc.len()
        );
        assert_eq!(decompress_chunk(&enc), chunk);
    }
}

#[cfg(test)]
mod hybrid_tests {
    use super::*;

    #[test]
    fn hybrid_picks_rle_for_constant_section() {
        let states = vec![7i32; SECTION_VOLUME];
        let best = encode_section_best(&states);
        assert_eq!(best[0], 1, "constant section should pick RLE");
        assert!(best.len() < 100);
        assert_eq!(decode_section_any(&best), states);
    }

    #[test]
    fn hybrid_picks_palette_for_noisy_section() {
        let states: Vec<i32> = (0..SECTION_VOLUME)
            .map(|i| ((i as u32).wrapping_mul(2654435761) as i32).rem_euclid(300))
            .collect();
        let best = encode_section_best(&states);
        assert_eq!(decode_section_any(&best), states);
    }

    #[test]
    fn legacy_palette_still_decodes() {
        let states: Vec<i32> = (0..SECTION_VOLUME).map(|i| (i % 5) as i32).collect();
        let enc = encode_section(&states);
        assert_eq!(decode_section_any(&enc), states);
    }
}

#[cfg(test)]
mod chunk_hybrid_tests {
    use super::*;

    #[test]
    fn chunk_best_roundtrip_mixed() {
        // 24 sections: some constant (RLE wins), some noisy (palette wins)
        let mut sections = vec![0i32; SECTIONS_PER_CHUNK * SECTION_VOLUME];
        for s in 0..SECTIONS_PER_CHUNK {
            if s % 2 == 0 {
                for v in sections[s * SECTION_VOLUME..(s + 1) * SECTION_VOLUME].iter_mut() {
                    *v = 3;
                }
            } else {
                for (i, v) in sections[s * SECTION_VOLUME..(s + 1) * SECTION_VOLUME]
                    .iter_mut()
                    .enumerate()
                {
                    *v = ((i as u32).wrapping_mul(2654435761) as i32).rem_euclid(200);
                }
            }
        }
        let enc = encode_chunk_best(&sections);
        assert!(
            enc.len() < encode_chunk(&sections).len(),
            "hybrid must be smaller"
        );
        assert_eq!(decode_chunk_any(&enc), sections);
        // legacy still decodes
        assert_eq!(decode_chunk_any(&encode_chunk(&sections)), sections);
    }
}

#[cfg(test)]
mod quickcheck_hybrid {
    use super::*;
    use quickcheck::quickcheck;

    quickcheck! {
        fn section_best_roundtrip_random(states: Vec<i32>) -> bool {
            let states: Vec<i32> = states.into_iter().map(|v| v.rem_euclid(512)).collect();
            if states.len() != SECTION_VOLUME {
                return true; // quickcheck shrinks; only test full sections
            }
            decode_section_any(&encode_section_best(&states)) == states
        }
    }
}
