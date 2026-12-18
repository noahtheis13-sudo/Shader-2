//! Translucent sorting (Sodium-style): translucent quads must be drawn
//! back-to-front (painter's algorithm) or they render wrong. Sorting by
//! squared distance to the camera, descending (farthest first), stable so
//! equal-distance quads keep insertion order.

#[derive(Debug, Clone, Copy, PartialEq)]
pub struct TranslucentQuad {
    pub id: u32,
    pub center: (f64, f64, f64),
}

/// Sort indices of `quads` back-to-front relative to `cam`.
/// Returns a permutation of 0..quads.len().
pub fn sort_back_to_front(cam: (f64, f64, f64), quads: &[TranslucentQuad]) -> Vec<usize> {
    let mut order: Vec<usize> = (0..quads.len()).collect();
    order.sort_by(|&a, &b| {
        let da = dist_sq(cam, quads[a].center);
        let db = dist_sq(cam, quads[b].center);
        // descending distance = farthest first; stable via sort_by (stable sort)
        db.partial_cmp(&da).unwrap_or(std::cmp::Ordering::Equal)
    });
    order
}

fn dist_sq(cam: (f64, f64, f64), p: (f64, f64, f64)) -> f64 {
    let dx = p.0 - cam.0;
    let dy = p.1 - cam.1;
    let dz = p.2 - cam.2;
    dx * dx + dy * dy + dz * dz
}

/// Reorder the quads themselves (convenience wrapper).
pub fn sort_quads_back_to_front<T: Copy>(
    cam: (f64, f64, f64),
    quads: &mut [T],
    centers: &[(f64, f64, f64)],
) {
    assert_eq!(quads.len(), centers.len());
    let order = sort_back_to_front(
        cam,
        &centers
            .iter()
            .enumerate()
            .map(|(i, &c)| TranslucentQuad {
                id: i as u32,
                center: c,
            })
            .collect::<Vec<_>>(),
    );
    let original = quads.to_vec();
    for (new_i, &old_i) in order.iter().enumerate() {
        quads[new_i] = original[old_i];
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn farthest_first() {
        let cam = (0.0, 0.0, 0.0);
        let quads = vec![
            TranslucentQuad {
                id: 0,
                center: (1.0, 0.0, 0.0),
            }, // near
            TranslucentQuad {
                id: 1,
                center: (9.0, 0.0, 0.0),
            }, // far
            TranslucentQuad {
                id: 2,
                center: (5.0, 0.0, 0.0),
            }, // mid
        ];
        let order = sort_back_to_front(cam, &quads);
        assert_eq!(order, vec![1, 2, 0]);
    }

    #[test]
    fn stable_for_equal_distance() {
        let cam = (0.0, 0.0, 0.0);
        let quads = vec![
            TranslucentQuad {
                id: 0,
                center: (5.0, 0.0, 0.0),
            },
            TranslucentQuad {
                id: 1,
                center: (0.0, 5.0, 0.0),
            }, // same dist
            TranslucentQuad {
                id: 2,
                center: (0.0, 0.0, 5.0),
            }, // same dist
        ];
        let order = sort_back_to_front(cam, &quads);
        assert_eq!(order, vec![0, 1, 2], "equal distances keep insertion order");
    }

    #[test]
    fn reorder_matches_permutation() {
        let cam = (0.0, 0.0, 0.0);
        let mut values = [10, 20, 30];
        let centers = [(1.0, 0.0, 0.0), (9.0, 0.0, 0.0), (5.0, 0.0, 0.0)];
        sort_quads_back_to_front(cam, &mut values, &centers);
        assert_eq!(values, [20, 30, 10]); // far, mid, near
    }

    #[test]
    fn empty_input() {
        assert!(sort_back_to_front((0.0, 0.0, 0.0), &[]).is_empty());
    }
}

/// Sort translucent quads *within* one section (chunk) back-to-front.
/// Returns a permutation local to the slice.
pub fn sort_section_quads(cam: (f64, f64, f64), centers: &[(f64, f64, f64)]) -> Vec<usize> {
    sort_back_to_front(
        cam,
        &centers
            .iter()
            .enumerate()
            .map(|(i, &c)| TranslucentQuad {
                id: i as u32,
                center: c,
            })
            .collect::<Vec<_>>(),
    )
}

/// Order whole sections (chunks) back-to-front by their center distance —
/// render far chunks first so near translucent geometry draws on top.
pub fn sort_sections_by_distance(
    cam: (f64, f64, f64),
    section_centers: &[(i32, f64, f64)],
) -> Vec<usize> {
    let quads: Vec<TranslucentQuad> = section_centers
        .iter()
        .enumerate()
        .map(|(i, &(_, x, z))| TranslucentQuad {
            id: i as u32,
            center: (x, 0.0, z),
        })
        .collect();
    sort_back_to_front(cam, &quads)
}

#[cfg(test)]
mod section_sort_tests {
    use super::*;

    #[test]
    fn sections_farthest_first() {
        let order = sort_sections_by_distance(
            (0.0, 0.0, 0.0),
            &[(0, 5.0, 5.0), (1, 100.0, 0.0), (2, 20.0, 0.0)],
        );
        assert_eq!(order, vec![1, 2, 0]);
    }

    #[test]
    fn within_section_sorted() {
        let centers = [(0.0, 0.0, 1.0), (0.0, 0.0, 9.0), (0.0, 0.0, 5.0)];
        assert_eq!(sort_section_quads((0.0, 0.0, 0.0), &centers), vec![1, 2, 0]);
    }
}
