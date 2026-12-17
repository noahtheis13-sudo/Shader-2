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

pub const FACES: usize = 6;

fn face_mask(blocks: &[i32], face: usize) -> [bool; SECTION_SIZE * SECTION_SIZE] {
    let mut mask = [false; SECTION_SIZE * SECTION_SIZE];
    let solid_at = |x: isize, y: isize, z: isize| -> bool {
        if x < 0 || y < 0 || z < 0 || x >= 16 || y >= 16 || z >= 16 {
            return false;
        }
        blocks[x as usize + SECTION_SIZE * (z as usize + SECTION_SIZE * y as usize)] != 0
    };
    for x in 0..SECTION_SIZE {
        for y in 0..SECTION_SIZE {
            for z in 0..SECTION_SIZE {
                let (dx, dy, dz): (isize, isize, isize) = match face {
                    0 => (0, 0, -1),
                    1 => (0, 0, 1),
                    2 => (0, -1, 0),
                    3 => (0, 1, 0),
                    4 => (-1, 0, 0),
                    _ => (1, 0, 0),
                };
                if !solid_at(x as isize, y as isize, z as isize)
                    || solid_at(x as isize + dx, y as isize + dy, z as isize + dz)
                {
                    continue;
                }
                let (a, b) = match face {
                    0 | 1 => (x, y),
                    2 | 3 => (x, z),
                    _ => (y, z),
                };
                mask[a + b * SECTION_SIZE] = true;
            }
        }
    }
    mask
}

pub fn greedy_mesh_section(blocks: &[i32]) -> [Vec<Quad>; FACES] {
    assert_eq!(blocks.len(), SECTION_SIZE * SECTION_SIZE * SECTION_SIZE);
    let mut out = [
        Vec::new(),
        Vec::new(),
        Vec::new(),
        Vec::new(),
        Vec::new(),
        Vec::new(),
    ];
    for (f, slot) in out.iter_mut().enumerate() {
        *slot = greedy_mesh(&face_mask(blocks, f));
    }
    out
}

pub fn section_quad_count(blocks: &[i32]) -> usize {
    greedy_mesh_section(blocks).iter().map(|q| q.len()).sum()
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
    fn solid_section_has_six_full_faces() {
        let blocks = vec![1i32; 16 * 16 * 16];
        let faces = greedy_mesh_section(&blocks);
        for (f, face_quads) in faces.iter().enumerate() {
            assert_eq!(face_quads.len(), 1, "face {} should be one quad", f);
            assert_eq!(face_quads[0].w * face_quads[0].h, 256);
        }
        assert_eq!(section_quad_count(&blocks), 6);
    }

    #[test]
    fn empty_section_has_no_quads() {
        let blocks = vec![0i32; 16 * 16 * 16];
        assert_eq!(section_quad_count(&blocks), 0);
    }

    #[test]
    fn single_block_has_six_unit_quads() {
        let mut blocks = vec![0i32; 16 * 16 * 16];
        blocks[5 + 16 * (6 + 16 * 7)] = 1;
        assert_eq!(section_quad_count(&blocks), 6);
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
