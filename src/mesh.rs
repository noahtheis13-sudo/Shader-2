pub const SECTION_SIZE: usize = 16;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Quad {
    pub x: usize,
    pub y: usize,
    pub w: usize,
    pub h: usize,
}

pub fn greedy_mesh(face: &[bool; SECTION_SIZE * SECTION_SIZE]) -> Vec<Quad> {
    let mut visited = [false; SECTION_SIZE * SECTION_SIZE];
    let mut quads = Vec::new();
    for y in 0..SECTION_SIZE {
        for x in 0..SECTION_SIZE {
            let i = x + y * SECTION_SIZE;
            if !face[i] || visited[i] {
                continue;
            }
            let mut w = 1;
            while x + w < SECTION_SIZE && face[i + w] && !visited[i + w] {
                w += 1;
            }
            let mut h = 1;
            'outer: while y + h < SECTION_SIZE {
                for dx in 0..w {
                    let j = (x + dx) + (y + h) * SECTION_SIZE;
                    if !face[j] || visited[j] {
                        break 'outer;
                    }
                }
                h += 1;
            }
            for dy in 0..h {
                for dx in 0..w {
                    visited[(x + dx) + (y + dy) * SECTION_SIZE] = true;
                }
            }
            quads.push(Quad { x, y, w, h });
        }
    }
    quads
}

pub fn quad_area(quads: &[Quad]) -> usize {
    quads.iter().map(|q| q.w * q.h).sum()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn full_face_is_one_quad() {
        let face = [true; 256];
        let quads = greedy_mesh(&face);
        assert_eq!(
            quads,
            vec![Quad {
                x: 0,
                y: 0,
                w: 16,
                h: 16
            }]
        );
    }

    #[test]
    fn empty_face_is_no_quads() {
        let face = [false; 256];
        assert!(greedy_mesh(&face).is_empty());
    }

    #[test]
    fn two_strips_merge_into_two_quads() {
        let mut face = [false; 256];
        for x in 0..16 {
            face[x] = true;
            face[x + 5 * 16] = true;
        }
        let quads = greedy_mesh(&face);
        assert_eq!(quads.len(), 2);
        assert_eq!(quad_area(&quads), 32);
    }

    #[test]
    fn checkerboard_is_128_quads() {
        let mut face = [false; 256];
        for y in 0..16 {
            for x in 0..16 {
                face[x + y * 16] = (x + y) % 2 == 0;
            }
        }
        let quads = greedy_mesh(&face);
        assert_eq!(quads.len(), 128);
        assert_eq!(quad_area(&quads), 128);
    }

    #[test]
    fn quads_cover_exactly_the_face() {
        let mut face = [false; 256];
        face[3 + 4 * 16] = true;
        face[4 + 4 * 16] = true;
        face[3 + 5 * 16] = true;
        face[10 + 10 * 16] = true;
        let quads = greedy_mesh(&face);
        assert_eq!(quad_area(&quads), 4);
    }
}
