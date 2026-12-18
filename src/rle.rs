pub fn rle_encode(data: &[i32]) -> Vec<i32> {
    let mut out = Vec::with_capacity(data.len() / 2 + 2);
    let mut i = 0;
    while i < data.len() {
        let v = data[i];
        let mut run = 1usize;
        while i + run < data.len() && data[i + run] == v && run < i32::MAX as usize {
            run += 1;
        }
        out.push(run as i32);
        out.push(v);
        i += run;
    }
    out
}

pub fn rle_decode(encoded: &[i32]) -> Vec<i32> {
    // pre-compute exact output size once: no realloc during expansion
    let total: usize = encoded
        .as_chunks::<2>()
        .0
        .iter()
        .map(|p| p[0].max(0) as usize)
        .sum();
    let mut out = Vec::with_capacity(total);
    let mut i = 0;
    while i + 1 < encoded.len() {
        let run = encoded[i].max(0) as usize;
        let v = encoded[i + 1];
        for _ in 0..run {
            out.push(v);
        }
        i += 2;
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn rle_roundtrip() {
        let mut data = Vec::new();
        for v in 0..50i32 {
            let run = 1 + (v % 7) as usize;
            for _ in 0..run {
                data.push(v);
            }
        }
        let enc = rle_encode(&data);
        assert!(enc.len() < data.len());
        assert_eq!(rle_decode(&enc), data);
    }

    #[test]
    fn rle_worst_case_is_constant_data() {
        let data = vec![42i32; 10_000];
        let enc = rle_encode(&data);
        assert_eq!(enc.len(), 2);
        assert_eq!(rle_decode(&enc), data);
    }
}

/// Compression ratio of RLE vs. raw i32 array (1.0 = no savings, < 1 = smaller).
pub fn rle_ratio(data: &[i32]) -> f64 {
    if data.is_empty() {
        return 1.0;
    }
    let enc = rle_encode(data).len() * 4;
    enc as f64 / (data.len() * 4) as f64
}

#[cfg(test)]
mod ratio_tests {
    use super::*;

    #[test]
    fn constant_compresses_well() {
        let data = vec![7i32; 4096];
        assert!(rle_ratio(&data) < 0.01);
        let noisy: Vec<i32> = (0..4096).map(|i| i * 31 % 97).collect();
        assert!(rle_ratio(&noisy) >= 1.0);
    }
}

#[cfg(test)]
mod quickcheck_tests {
    use super::*;
    use quickcheck::quickcheck;

    quickcheck! {
        fn rle_roundtrip_random(data: Vec<i32>) -> bool {
            rle_decode(&rle_encode(&data)) == data
        }

        fn rle_ratio_bounds(data: Vec<i32>) -> bool {
            let r = rle_ratio(&data);
            r > 0.0 && r.is_finite()
        }
    }
}
