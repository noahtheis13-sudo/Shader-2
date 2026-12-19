pub const SECTION_SIZE: usize = 16;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Quad {
    pub x: usize,
    pub y: usize,
    pub w: usize,
    pub h: usize,
}

pub fn greedy_mesh(face: &[bool; SECTION_SIZE * SECTION_SIZE]) -> Vec<Quad> {
    greedy_mesh_bits(face)
}

/// Bitmask fast path: each row is a u16; runs are found with bit tricks
/// instead of per-cell scans.
fn greedy_mesh_bits(face: &[bool; SECTION_SIZE * SECTION_SIZE]) -> Vec<Quad> {
    // u32 masks so a full-width quad (1 << 16) does not overflow
    let mut rows = [0u32; SECTION_SIZE];
    for y in 0..SECTION_SIZE {
        let mut m = 0u32;
        for x in 0..SECTION_SIZE {
            if face[x + y * SECTION_SIZE] {
                m |= 1 << x;
            }
        }
        rows[y] = m;
    }
    let mut visited = [0u32; SECTION_SIZE];
    let mut quads = Vec::new();
    for y in 0..SECTION_SIZE {
        let mut x = 0;
        while x < SECTION_SIZE {
            if rows[y] & (1 << x) != 0 && visited[y] & (1 << x) == 0 {
                // extend width
                let mut w = 1;
                while x + w < SECTION_SIZE
                    && rows[y] & (1 << (x + w)) != 0
                    && visited[y] & (1 << (x + w)) == 0
                {
                    w += 1;
                }
                // extend height
                let mut h = 1;
                'outer: while y + h < SECTION_SIZE {
                    let need = ((1u32 << w) - 1) << x;
                    let row = rows[y + h] & !visited[y + h];
                    if (row & need) == need {
                        h += 1;
                    } else {
                        break 'outer;
                    }
                }
                for dy in 0..h {
                    visited[y + dy] |= ((1u32 << w) - 1) << x;
                }
                quads.push(Quad { x, y, w, h });
            }
            x += 1;
        }
    }
    quads
}

#[allow(dead_code)]
fn greedy_mesh_slow(face: &[bool; SECTION_SIZE * SECTION_SIZE]) -> Vec<Quad> {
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

/// 3D vertex positions (x,y,z) of a quad on the given face of a 16³ section.
/// Face order matches face_mask: 0=-z, 1=+z, 2=-y, 3=+y, 4=-x, 5=+x.
pub fn quad_vertices_3d(face: usize, q: Quad) -> [(f32, f32, f32); 4] {
    let (x, y, w, h) = (q.x as f32, q.y as f32, q.w as f32, q.h as f32);
    match face {
        0 => [
            (x, y, 0.0),
            (x + w, y, 0.0),
            (x + w, y + h, 0.0),
            (x, y + h, 0.0),
        ],
        1 => [
            (x, y, 16.0),
            (x + w, y, 16.0),
            (x + w, y + h, 16.0),
            (x, y + h, 16.0),
        ],
        2 => [
            (x, 0.0, y),
            (x + w, 0.0, y),
            (x + w, 0.0, y + h),
            (x, 0.0, y + h),
        ],
        3 => [
            (x, 16.0, y),
            (x + w, 16.0, y),
            (x + w, 16.0, y + h),
            (x, 16.0, y + h),
        ],
        4 => [
            (0.0, y, x),
            (0.0, y, x + w),
            (0.0, y + h, x + w),
            (0.0, y + h, x),
        ],
        _ => [
            (16.0, y, x),
            (16.0, y, x + w),
            (16.0, y + h, x + w),
            (16.0, y + h, x),
        ],
    }
}

/// Aggregate mesh stats of a section: [quad_count, total_area, min_face, max_face].
pub fn mesh_stats(section: &[Vec<Quad>; FACES]) -> [usize; 4] {
    let counts = face_quad_counts(section);
    let total_quads: usize = counts.iter().sum();
    let area: usize = section.iter().map(|f| quad_area(f)).sum();
    let min_face = counts.iter().min().copied().unwrap_or(0);
    let max_face = counts.iter().max().copied().unwrap_or(0);
    [total_quads, area, min_face, max_face]
}

/// Per-face quad counts of a meshed section — for stats/debug.
pub fn face_quad_counts(section: &[Vec<Quad>; FACES]) -> [usize; FACES] {
    let mut out = [0usize; FACES];
    for (i, f) in section.iter().enumerate() {
        out[i] = f.len();
    }
    out
}

pub fn quad_area(quads: &[Quad]) -> usize {
    quads.iter().map(|q| q.w * q.h).sum()
}

pub const FACES: usize = 6;

fn face_mask(blocks: &[i32], face: usize) -> [bool; SECTION_SIZE * SECTION_SIZE] {
    face_mask_neighbors(blocks, face, [None; 6])
}

/// Neighbor-aware face mask: at section borders, the adjacent section's
/// blocks count as solid, so internal faces between two solid sections are
/// culled (Sodium-style cross-section face culling).
///
/// `neighbors`: [neg_z, pos_z, neg_y, pos_y, neg_x, pos_x], each a full
/// 16³ section or None (treated as air).
#[allow(clippy::too_many_arguments)]
pub fn face_mask_neighbors(
    blocks: &[i32],
    face: usize,
    neighbors: [Option<&[i32]>; 6],
) -> [bool; SECTION_SIZE * SECTION_SIZE] {
    let mut mask = [false; SECTION_SIZE * SECTION_SIZE];
    let solid_at = |x: isize, y: isize, z: isize| -> bool {
        if x >= 0 && y >= 0 && z >= 0 && x < 16 && y < 16 && z < 16 {
            return blocks[x as usize + SECTION_SIZE * (z as usize + SECTION_SIZE * y as usize)]
                != 0;
        }
        // outside: consult the neighbor section for this face direction
        let n = match face {
            0 => neighbors[0], // -z
            1 => neighbors[1], // +z
            2 => neighbors[2], // -y
            3 => neighbors[3], // +y
            4 => neighbors[4], // -x
            _ => neighbors[5], // +x
        };
        let Some(nb) = n else { return false };
        // map the out-of-bounds coord into the neighbor section
        let (nx, ny, nz) = match face {
            0 => (x, y, 15),
            1 => (x, y, 0),
            2 => (x, 15, z),
            3 => (x, 0, z),
            4 => (15, y, z),
            _ => (0, y, z),
        };
        if nx < 0 || ny < 0 || nz < 0 || nx >= 16 || ny >= 16 || nz >= 16 {
            return false;
        }
        nb[nx as usize + SECTION_SIZE * (nz as usize + SECTION_SIZE * ny as usize)] != 0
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

/// Mesh a whole section with neighbor sections for cross-border face
/// culling. `neighbors` order: [-z, +z, -y, +y, -x, +x].
pub fn greedy_mesh_section_neighbors(
    blocks: &[i32],
    neighbors: [Option<&[i32]>; 6],
) -> [Vec<Quad>; FACES] {
    assert_eq!(blocks.len(), SECTION_SIZE * SECTION_SIZE * SECTION_SIZE);
    let mut out: [Vec<Quad>; FACES] = Default::default();
    for (f, slot) in out.iter_mut().enumerate() {
        *slot = greedy_mesh(&face_mask_neighbors(blocks, f, neighbors));
    }
    out
}

/// Which faces changed between two section versions (as face masks).
/// Returns face indices whose masks differ — only those need re-meshing.
pub fn diff_face_masks(prev: &[i32], curr: &[i32]) -> Vec<usize> {
    assert_eq!(prev.len(), SECTION_SIZE * SECTION_SIZE * SECTION_SIZE);
    assert_eq!(curr.len(), SECTION_SIZE * SECTION_SIZE * SECTION_SIZE);
    let mut changed = Vec::new();
    for f in 0..FACES {
        let a = face_mask(prev, f);
        let b = face_mask(curr, f);
        if a != b {
            changed.push(f);
        }
    }
    changed
}

pub fn section_quad_count(blocks: &[i32]) -> usize {
    greedy_mesh_section(blocks).iter().map(|q| q.len()).sum()
}

/// Parallel variant: the 6 faces are independent, so mesh them on rayon.
/// Identical output to [`greedy_mesh_section`].
pub fn greedy_mesh_section_par(blocks: &[i32]) -> [Vec<Quad>; FACES] {
    use rayon::prelude::*;
    assert_eq!(blocks.len(), SECTION_SIZE * SECTION_SIZE * SECTION_SIZE);
    let masks: Vec<[bool; SECTION_SIZE * SECTION_SIZE]> =
        (0..FACES).map(|f| face_mask(blocks, f)).collect();
    let quads: Vec<Vec<Quad>> = masks.into_par_iter().map(|m| greedy_mesh(&m)).collect();
    let mut out: [Vec<Quad>; FACES] = Default::default();
    for (i, q) in quads.into_iter().enumerate() {
        out[i] = q;
    }
    out
}

pub fn section_quad_count_par(blocks: &[i32]) -> usize {
    greedy_mesh_section_par(blocks)
        .iter()
        .map(|q| q.len())
        .sum()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parallel_section_matches_serial() {
        // mixed solid/air section
        let mut blocks = [0i32; 4096];
        for (i, v) in blocks.iter_mut().enumerate() {
            *v = if i.wrapping_mul(2654435761).is_multiple_of(7) {
                1
            } else {
                0
            };
        }
        assert_eq!(
            greedy_mesh_section_par(&blocks),
            greedy_mesh_section(&blocks)
        );
        assert_eq!(section_quad_count_par(&blocks), section_quad_count(&blocks));
    }

    #[test]
    fn neighbor_culls_shared_face() {
        // two fully solid sections side by side: touching faces must vanish
        let solid = [1i32; 4096];
        let none: [Option<&[i32]>; 6] = [None; 6];
        let without = greedy_mesh_section_neighbors(&solid, none);
        let with = greedy_mesh_section_neighbors(&solid, {
            let mut n = none;
            n[1] = Some(&solid); // +z neighbor solid
            n
        });
        assert_eq!(without[1].len(), 1, "without neighbor, +z face is emitted");
        assert!(
            with[1].is_empty(),
            "with solid +z neighbor, +z face is culled"
        );
        // other faces unchanged
        assert_eq!(with[0].len(), 1);
    }

    #[test]
    fn diff_face_masks_detects_change() {
        let a = [0i32; 4096];
        let mut b = [0i32; 4096];
        assert!(diff_face_masks(&a, &b).is_empty());
        b[0] = 1; // solid block at corner (0,0,0): all 6 face masks change
        let d = diff_face_masks(&a, &b);
        assert_eq!(d.len(), 6);
    }

    #[test]
    fn mesh_stats_solid_section() {
        let solid = [1i32; 4096];
        let m = greedy_mesh_section(&solid);
        assert_eq!(mesh_stats(&m), [6, 6 * 256, 1, 1]);
    }

    #[test]
    fn face_quad_counts_solid_section() {
        let solid = [1i32; 4096];
        let m = greedy_mesh_section(&solid);
        assert_eq!(face_quad_counts(&m), [1; FACES]);
    }

    #[test]
    fn quad_vertices_3d_per_face() {
        let q = Quad {
            x: 1,
            y: 2,
            w: 3,
            h: 4,
        };
        assert_eq!(quad_vertices_3d(0, q)[0], (1.0, 2.0, 0.0));
        assert_eq!(quad_vertices_3d(1, q)[2], (4.0, 6.0, 16.0));
        assert_eq!(quad_vertices_3d(3, q)[1], (4.0, 16.0, 2.0));
        assert_eq!(quad_vertices_3d(5, q)[3], (16.0, 6.0, 1.0));
    }

    #[test]
    fn bitmask_matches_slow_path() {
        // pseudo-random face patterns
        for seed in 0..50u32 {
            let mut face = [false; 256];
            let mut st = seed.wrapping_mul(2654435761).max(1);
            for cell in face.iter_mut() {
                st = st.wrapping_mul(1103515245).wrapping_add(12345);
                *cell = (st >> 16) % 3 == 0;
            }
            assert_eq!(
                greedy_mesh_bits(&face),
                greedy_mesh_slow(&face),
                "seed {seed}"
            );
        }
    }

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

use crate::cache::LruCache;

/// Default max cached face meshes (bounded so long sessions do not leak).
pub const SECTION_CACHE_CAP: usize = 4096;

pub struct SectionCache {
    map: LruCache<u64, Vec<Quad>>,
    pub builds: usize,
}

/// Streaming FNV over the face bools — no intermediate Vec allocation.
fn fnv_face(face: &[bool]) -> u64 {
    let mut h = 0xcbf29ce484222325u64;
    for &b in face {
        h ^= b as u64;
        h = h.wrapping_mul(0x100000001b3);
    }
    h
}

impl Default for SectionCache {
    fn default() -> Self {
        Self::new()
    }
}

impl SectionCache {
    pub fn new() -> Self {
        SectionCache {
            map: LruCache::new(SECTION_CACHE_CAP),
            builds: 0,
        }
    }

    pub fn with_capacity(cap: usize) -> Self {
        SectionCache {
            map: LruCache::new(cap),
            builds: 0,
        }
    }

    pub fn hits(&self) -> u64 {
        self.map.hits()
    }

    pub fn misses(&self) -> u64 {
        self.map.misses()
    }

    pub fn hit_ratio(&self) -> f64 {
        self.map.hit_ratio()
    }

    pub fn len(&self) -> usize {
        self.map.len()
    }

    pub fn is_empty(&self) -> bool {
        self.map.is_empty()
    }

    pub fn face_quads(&mut self, face: &[bool; SECTION_SIZE * SECTION_SIZE]) -> &[Quad] {
        let key = fnv_face(face);
        let face_arr: [bool; SECTION_SIZE * SECTION_SIZE] = *face;
        let cached = self.map.get(&key);
        if cached.is_none() {
            self.builds += 1;
        }
        self.map.get_or_insert_with(key, || greedy_mesh(&face_arr))
    }
}

#[cfg(test)]
mod cache_tests {
    use super::*;

    #[test]
    fn cache_hits_on_identical_face() {
        let mut c = SectionCache::new();
        let face = [true; 256];
        let q1 = c.face_quads(&face).len();
        let q2 = c.face_quads(&face).len();
        assert_eq!(q1, q2);
        assert_eq!(c.builds, 1, "second call must be a cache hit");
    }

    #[test]
    fn cache_misses_on_different_face() {
        let mut c = SectionCache::new();
        let a = [true; 256];
        let mut b = [false; 256];
        b[0] = true;
        c.face_quads(&a);
        c.face_quads(&b);
        assert_eq!(c.builds, 2);
    }
}
