pub fn bench_core(data: &[i32], iterations: i32) -> i64 {
    let mut acc: i64 = 0;
    for _ in 0..iterations.max(0) {
        for &v in data {
            acc = acc.wrapping_add(v as i64);
        }
    }
    acc
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn bench_core_checksum_is_deterministic() {
        let data: Vec<i32> = (0..1000).map(|i| (i * 31) % 97).collect();
        assert_eq!(bench_core(&data, 10), bench_core(&data, 10));
        assert_ne!(bench_core(&data, 10), bench_core(&data, 11));
    }
}
