//! Entity render culling (inspired by Cull Anything / EntityCulling mods):
//! entities are skipped when their AABB is outside the frustum, farther than
//! the render distance, or when they ride an entity that is itself culled.

/// Number of frustum planes.
pub const PLANE_COUNT: usize = 6;
/// Floats per plane (a, b, c, d).
pub const PLANE_FLOATS: usize = 4;

#[derive(Debug, Clone, Copy, PartialEq)]
pub struct Entity {
    pub id: u32,
    pub min: (f64, f64, f64),
    pub max: (f64, f64, f64),
    /// Id of the entity this one is riding (vehicle), if any.
    pub vehicle: Option<u32>,
}

/// 3D AABB-vs-frustum test: returns false only when the box is fully outside
/// at least one plane.
pub fn aabb_visible_3d(planes: &[f64], min: (f64, f64, f64), max: (f64, f64, f64)) -> bool {
    for p in planes.as_chunks::<PLANE_FLOATS>().0 {
        let (a, b, c, d) = (p[0], p[1], p[2], p[3]);
        // Positive vertex (p-vertex) of the AABB for this plane.
        let px = if a >= 0.0 { max.0 } else { min.0 };
        let py = if b >= 0.0 { max.1 } else { min.1 };
        let pz = if c >= 0.0 { max.2 } else { min.2 };
        if a * px + b * py + c * pz + d < 0.0 {
            return false;
        }
    }
    true
}

fn center(e: &Entity) -> (f64, f64, f64) {
    (
        (e.min.0 + e.max.0) * 0.5,
        (e.min.1 + e.max.1) * 0.5,
        (e.min.2 + e.max.2) * 0.5,
    )
}

/// Distance squared from the camera to the entity AABB (0 when inside).
fn distance_sq_to_aabb(cam: (f64, f64, f64), min: (f64, f64, f64), max: (f64, f64, f64)) -> f64 {
    let dx = if cam.0 < min.0 {
        min.0 - cam.0
    } else if cam.0 > max.0 {
        cam.0 - max.0
    } else {
        0.0
    };
    let dy = if cam.1 < min.1 {
        min.1 - cam.1
    } else if cam.1 > max.1 {
        cam.1 - max.1
    } else {
        0.0
    };
    let dz = if cam.2 < min.2 {
        min.2 - cam.2
    } else if cam.2 > max.2 {
        cam.2 - max.2
    } else {
        0.0
    };
    dx * dx + dy * dy + dz * dz
}

/// Computes the visibility mask for a batch of entities.
///
/// An entity is culled when:
/// - its AABB is fully outside the frustum, or
/// - its AABB is farther than `render_distance` from the camera, or
/// - it rides a vehicle that is itself culled (transitive, resolved via the
///   id lookup passed as `id_of`).
///
/// `id_of` maps list index -> entity id, so vehicle chains can be resolved.
pub fn cull_entities(
    planes: &[f64],
    cam: (f64, f64, f64),
    render_distance: f64,
    entities: &[Entity],
) -> Vec<bool> {
    let rd_sq = render_distance * render_distance;
    let mut visible = vec![true; entities.len()];
    for (i, e) in entities.iter().enumerate() {
        if !aabb_visible_3d(planes, e.min, e.max) {
            visible[i] = false;
            continue;
        }
        if distance_sq_to_aabb(cam, e.min, e.max) > rd_sq {
            visible[i] = false;
        }
    }
    hide_passengers(entities, &mut visible);
    visible
}

/// Passengers of hidden vehicles are hidden as well. Resolves id->index once,
/// then iterates to a fixpoint (chains are short, but a loop is safer than
/// a single pass). O(n) instead of O(n^2) position scans.
fn hide_passengers(entities: &[Entity], visible: &mut [bool]) {
    use std::collections::HashMap;
    let index: HashMap<u32, usize> = entities
        .iter()
        .enumerate()
        .map(|(i, e)| (e.id, i))
        .collect();
    for _ in 0..entities.len().min(8) {
        let mut changed = false;
        for (i, e) in entities.iter().enumerate() {
            if visible[i] {
                if let Some(v) = e.vehicle {
                    if let Some(&j) = index.get(&v) {
                        if !visible[j] {
                            visible[i] = false;
                            changed = true;
                        }
                    }
                }
            }
        }
        if !changed {
            break;
        }
    }
}

/// LOD variant of [`cull_entities`]: entities beyond `lod_distance` are
/// thinned out deterministically (every 2nd by id parity), halving the far
/// entity render load while keeping nearby entities fully dense.
pub fn cull_entities_lod(
    planes: &[f64],
    cam: (f64, f64, f64),
    render_distance: f64,
    lod_distance: f64,
    entities: &[Entity],
) -> Vec<bool> {
    let mut visible = cull_entities(planes, cam, render_distance, entities);
    let lod_sq = lod_distance * lod_distance;
    for (i, e) in entities.iter().enumerate() {
        if visible[i] && distance_sq_to_aabb(cam, e.min, e.max) > lod_sq && e.id % 2 == 1 {
            visible[i] = false;
        }
    }
    visible
}

/// Parallel variant (rayon), identical results to [`cull_entities`].
pub fn cull_entities_par(
    planes: &[f64],
    cam: (f64, f64, f64),
    render_distance: f64,
    entities: &[Entity],
) -> Vec<bool> {
    use rayon::prelude::*;
    let rd_sq = render_distance * render_distance;
    let base: Vec<bool> = entities
        .par_iter()
        .map(|e| {
            aabb_visible_3d(planes, e.min, e.max) && distance_sq_to_aabb(cam, e.min, e.max) <= rd_sq
        })
        .collect();
    let mut visible = base;
    hide_passengers(entities, &mut visible);
    visible
}

/// Center of an entity, exposed for tests and for distance-based systems.
pub fn entity_center(e: &Entity) -> (f64, f64, f64) {
    center(e)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn all_planes() -> Vec<f64> {
        // A simple box frustum around the origin looking down -Z is overkill;
        // use permissive planes (everything visible) plus one far plane.
        let mut p = Vec::new();
        // plane with normal (0,0,1), d = +1000 -> everything with z > -1000 visible
        p.extend_from_slice(&[0.0, 0.0, 1.0, 1000.0]);
        // remaining planes permissive
        for _ in 1..PLANE_COUNT {
            p.extend_from_slice(&[0.0, 0.0, 0.0, 1.0]);
        }
        p
    }

    fn ent(id: u32, x: f64, z: f64, vehicle: Option<u32>) -> Entity {
        Entity {
            id,
            min: (x - 0.5, 0.0, z - 0.5),
            max: (x + 0.5, 2.0, z + 0.5),
            vehicle,
        }
    }

    #[test]
    fn frustum_culls_behind_camera() {
        let planes = all_planes();
        let v = cull_entities(
            &planes,
            (0.0, 1.0, 0.0),
            64.0,
            &[ent(1, 0.0, -5000.0, None)],
        );
        assert_eq!(v, vec![false]);
    }

    #[test]
    fn distance_culls_far_entities() {
        let planes = all_planes();
        let ents = vec![ent(1, 10.0, 0.0, None), ent(2, 100.0, 0.0, None)];
        let v = cull_entities(&planes, (0.0, 1.0, 0.0), 32.0, &ents);
        assert_eq!(v, vec![true, false]);
    }

    #[test]
    fn passenger_of_hidden_vehicle_is_hidden() {
        let planes = all_planes();
        // vehicle far away -> culled; passenger near camera but riding it -> culled too
        let ents = vec![
            ent(1, 500.0, 0.0, None),
            ent(2, 5.0, 0.0, Some(1)),
            ent(3, 6.0, 0.0, None),
        ];
        let v = cull_entities(&planes, (0.0, 1.0, 0.0), 32.0, &ents);
        assert_eq!(v, vec![false, false, true]);
    }

    #[test]
    fn parallel_matches_serial() {
        let planes = all_planes();
        let ents: Vec<Entity> = (0..200)
            .map(|i| {
                ent(
                    i,
                    (i as f64 * 3.7) % 80.0 - 40.0,
                    (i as f64 * 1.3) % 80.0 - 40.0,
                    if i % 7 == 0 { Some(i - 1) } else { None },
                )
            })
            .collect();
        let a = cull_entities(&planes, (0.0, 1.0, 0.0), 24.0, &ents);
        let b = cull_entities_par(&planes, (0.0, 1.0, 0.0), 24.0, &ents);
        assert_eq!(a, b);
    }

    #[test]
    fn lod_thins_far_entities_by_parity() {
        let planes = all_planes();
        let ents = vec![
            ent(1, 0.0, 30.0, None), // far, odd id -> culled by LOD
            ent(2, 0.0, 31.0, None), // far, even id -> kept
            ent(3, 0.0, 5.0, None),  // near -> kept
        ];
        let v = cull_entities_lod(&planes, (0.0, 1.0, 0.0), 64.0, 16.0, &ents);
        assert_eq!(v, vec![false, true, true]);
    }

    #[test]
    fn aabb_3d_positive_vertex() {
        // plane z + 10 >= 0 keeps boxes whose max z >= -10
        let planes = vec![0.0, 0.0, 1.0, 10.0];
        assert!(aabb_visible_3d(
            &planes,
            (-1.0, -1.0, -5.0),
            (1.0, 1.0, -1.0)
        ));
        // box fully behind plane
        assert!(!aabb_visible_3d(
            &planes,
            (-1.0, -1.0, -20.0),
            (1.0, 1.0, -15.0)
        ));
    }
}
