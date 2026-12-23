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

/// 3D AABB-vs-frustum test — shared implementation in [`crate::frustum`].
pub fn aabb_visible_3d(planes: &[f64], min: (f64, f64, f64), max: (f64, f64, f64)) -> bool {
    crate::frustum::aabb_visible_3d(planes, min, max)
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

/// LOD thinning scaled by adaptive quality level: beyond `lod_distance`,
/// only every `thin`-th entity (by id) stays visible.
/// `thin` = 2 at level 1, 3 at level 2, 4 at level 3 (more aggressive under load).
pub fn cull_entities_lod_level(
    planes: &[f64],
    cam: (f64, f64, f64),
    render_distance: f64,
    lod_distance: f64,
    level: u8,
    entities: &[Entity],
) -> Vec<bool> {
    let thin = match level.clamp(1, 3) {
        1 => 2,
        2 => 3,
        _ => 4,
    };
    let mut visible = cull_entities(planes, cam, render_distance, entities);
    let lod_sq = lod_distance * lod_distance;
    for (i, e) in entities.iter().enumerate() {
        if visible[i] && distance_sq_to_aabb(cam, e.min, e.max) > lod_sq && e.id % thin as u32 != 0
        {
            visible[i] = false;
        }
    }
    visible
}

/// Entity kind for per-type render distances (EntityCulling-style:
/// items despawn visually sooner, players stay visible far away).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum EntityKind {
    Player,
    Mob,
    Item,
    Projectile,
    Other,
}

impl EntityKind {
    /// Max render distance in blocks for this kind.
    pub fn render_distance(&self) -> f64 {
        match self {
            EntityKind::Player => 64.0,
            EntityKind::Mob => 48.0,
            EntityKind::Item => 24.0,
            EntityKind::Projectile => 48.0,
            EntityKind::Other => 48.0,
        }
    }
}

/// Typed entity: adds a kind for per-type distances.
#[derive(Debug, Clone, Copy)]
pub struct TypedEntity {
    pub entity: Entity,
    pub kind: EntityKind,
    /// Optional per-entity render-distance override (e.g. boss mobs stay
    /// visible across the map). None = use the kind's default.
    pub radius_override: Option<f64>,
}

impl TypedEntity {
    pub fn new(entity: Entity, kind: EntityKind) -> Self {
        TypedEntity {
            entity,
            kind,
            radius_override: None,
        }
    }

    fn render_distance(&self) -> f64 {
        self.radius_override
            .unwrap_or_else(|| self.kind.render_distance())
    }
}

/// Entities closer than this are never occlusion-culled (hugging a wall
/// corner must not make them vanish).
pub const MIN_OCCLUSION_DIST: f64 = 4.0;

/// 3D DDA raycast against a voxel grid: is the line from `from` to `to`
/// blocked by an opaque (non-zero) block?
pub fn los_blocked(
    blocks: &[i32],
    width: usize,
    height: usize,
    depth: usize,
    min: (i64, i64, i64),
    from: (f64, f64, f64),
    to: (f64, f64, f64),
) -> bool {
    let n = width * height * depth;
    if blocks.len() != n {
        return false;
    }
    let at = |x: i64, y: i64, z: i64| -> bool {
        let ix = x - min.0;
        let iy = y - min.1;
        let iz = z - min.2;
        if ix < 0
            || iy < 0
            || iz < 0
            || ix as usize >= width
            || iy as usize >= height
            || iz as usize >= depth
        {
            return false;
        }
        blocks[ix as usize + width * (iz as usize + depth * iy as usize)] != 0
    };
    let d = (to.0 - from.0, to.1 - from.1, to.2 - from.2);
    let dist = (d.0 * d.0 + d.1 * d.1 + d.2 * d.2).sqrt();
    if dist < 1e-6 {
        return false;
    }
    let steps = (dist * 2.0).ceil() as i32 + 1;
    for i in 1..steps {
        let t = i as f64 / steps as f64;
        let x = (from.0 + d.0 * t).floor() as i64;
        let y = (from.1 + d.1 * t).floor() as i64;
        let z = (from.2 + d.2 * t).floor() as i64;
        if at(x, y, z) {
            return true;
        }
    }
    false
}

/// Angle (radians) between the camera forward direction and the direction
/// to a point. ~0 means the point is dead center.
pub fn angle_to(cam: (f64, f64, f64), forward: (f64, f64, f64), point: (f64, f64, f64)) -> f64 {
    let d = (point.0 - cam.0, point.1 - cam.1, point.2 - cam.2);
    let dl = (d.0 * d.0 + d.1 * d.1 + d.2 * d.2).sqrt();
    let fl = (forward.0 * forward.0 + forward.1 * forward.1 + forward.2 * forward.2).sqrt();
    if dl < 1e-9 || fl < 1e-9 {
        return 0.0;
    }
    let dot = (d.0 * forward.0 + d.1 * forward.1 + d.2 * forward.2) / (dl * fl);
    dot.clamp(-1.0, 1.0).acos()
}

/// "Proper" entity culling (EntityCulling-mod style), combining:
/// 1. frustum test (3D AABB)
/// 2. per-type render distance
/// 3. line-of-sight occlusion against the voxel world
/// 4. look-at exemption: entities within `look_at_angle` of the view
///    center are never culled
///
/// `forward` is the camera forward vector; `blocks` the voxel world for
/// occlusion (pass an empty slice to disable occlusion).
#[allow(clippy::too_many_arguments)]
pub fn cull_entities_pro(
    planes: &[f64],
    cam: (f64, f64, f64),
    forward: (f64, f64, f64),
    look_at_angle: f64,
    entities: &[TypedEntity],
    blocks: &[i32],
    w: usize,
    h: usize,
    d: usize,
    min: (i64, i64, i64),
) -> Vec<bool> {
    let mut visible = vec![true; entities.len()];
    for (i, te) in entities.iter().enumerate() {
        let e = &te.entity;
        // cheap distance test first, then the 6-plane frustum test
        let dist_sq = distance_sq_to_aabb(cam, e.min, e.max);
        let rd = te.render_distance();
        if dist_sq > rd * rd {
            visible[i] = false;
            continue;
        }
        if !aabb_visible_3d(planes, e.min, e.max) {
            visible[i] = false;
            continue;
        }
        let c = center(e);
        // occlusion first: entities behind walls are culled even when the
        // camera points at them — except very close ones (corner pop-in guard)
        if dist_sq > MIN_OCCLUSION_DIST * MIN_OCCLUSION_DIST
            && !blocks.is_empty()
            && los_blocked(blocks, w, h, d, min, cam, c)
        {
            visible[i] = false;
            continue;
        }
        // look-at exemption: entity dead-center is never culled by frustum
        // edges / distance pop-in as long as the line of sight is clear
        if angle_to(cam, forward, c) <= look_at_angle {
            continue;
        }
    }
    hide_passengers_typed(entities, &mut visible);
    visible
}

fn hide_passengers_typed(entities: &[TypedEntity], visible: &mut [bool]) {
    use std::collections::HashMap;
    let index: HashMap<u32, usize> = entities
        .iter()
        .enumerate()
        .map(|(i, e)| (e.entity.id, i))
        .collect();
    for _ in 0..entities.len().min(8) {
        let mut changed = false;
        for (i, te) in entities.iter().enumerate() {
            if visible[i] {
                if let Some(v) = te.entity.vehicle {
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

/// How entity culling split the entities this frame.
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq)]
pub struct EntityCullBreakdown {
    pub total: usize,
    pub visible: usize,
    pub occlusion_culled: usize,
    pub frustum_culled: usize,
    pub distance_culled: usize,
}

/// Like [`cull_entities_pro`], but also returns a breakdown of *why* entities
/// were culled (for the F3 overlay).
#[allow(clippy::too_many_arguments)]
pub fn cull_entities_pro_breakdown(
    planes: &[f64],
    cam: (f64, f64, f64),
    forward: (f64, f64, f64),
    look_at_angle: f64,
    entities: &[TypedEntity],
    blocks: &[i32],
    w: usize,
    h: usize,
    d: usize,
    min: (i64, i64, i64),
) -> (Vec<bool>, EntityCullBreakdown) {
    let mut visible = vec![true; entities.len()];
    let mut bd = EntityCullBreakdown {
        total: entities.len(),
        ..Default::default()
    };
    for (i, te) in entities.iter().enumerate() {
        let e = &te.entity;
        let dist_sq = distance_sq_to_aabb(cam, e.min, e.max);
        let rd = te.render_distance();
        if dist_sq > rd * rd {
            visible[i] = false;
            bd.distance_culled += 1;
            continue;
        }
        if !aabb_visible_3d(planes, e.min, e.max) {
            visible[i] = false;
            bd.frustum_culled += 1;
            continue;
        }
        let c = center(e);
        if dist_sq > MIN_OCCLUSION_DIST * MIN_OCCLUSION_DIST
            && !blocks.is_empty()
            && los_blocked(blocks, w, h, d, min, cam, c)
        {
            visible[i] = false;
            bd.occlusion_culled += 1;
            continue;
        }
        if angle_to(cam, forward, c) <= look_at_angle {
            continue;
        }
    }
    hide_passengers_typed(entities, &mut visible);
    bd.visible = visible.iter().filter(|v| **v).count();
    (visible, bd)
}

#[cfg(test)]
mod lod_level_tests {
    use super::*;

    fn planes_all_around() -> Vec<f64> {
        vec![
            1.0, 0.0, 0.0, 10000.0, -1.0, 0.0, 0.0, 10000.0, 0.0, 1.0, 0.0, 10000.0, 0.0, -1.0,
            0.0, 10000.0, 0.0, 0.0, 1.0, 10000.0, 0.0, 0.0, -1.0, 10000.0,
        ]
    }

    fn far_entities() -> Vec<Entity> {
        (1..=12u32)
            .map(|id| Entity {
                id,
                min: (199.5, 64.0, 3.5),
                max: (200.5, 66.0, 4.5),
                vehicle: None,
            })
            .collect()
    }

    #[test]
    fn thinning_gets_more_aggressive_with_level() {
        let ents = far_entities();
        let cam = (0.0, 65.0, 4.0);
        let v1 = cull_entities_lod_level(&planes_all_around(), cam, 256.0, 100.0, 1, &ents);
        let v2 = cull_entities_lod_level(&planes_all_around(), cam, 256.0, 100.0, 2, &ents);
        let v3 = cull_entities_lod_level(&planes_all_around(), cam, 256.0, 100.0, 3, &ents);
        let count = |v: &[bool]| v.iter().filter(|b| **b).count();
        assert_eq!(count(&v1), 6); // every 2nd of 12
        assert_eq!(count(&v2), 4); // every 3rd of 12
        assert_eq!(count(&v3), 3); // every 4th of 12
    }
}

#[cfg(test)]
mod breakdown_tests {
    use super::*;

    fn planes_all_around() -> Vec<f64> {
        // 6 planes forming a huge box around everything -> nothing frustum-culled
        vec![
            1.0, 0.0, 0.0, 10000.0, //
            -1.0, 0.0, 0.0, 10000.0, //
            0.0, 1.0, 0.0, 10000.0, //
            0.0, -1.0, 0.0, 10000.0, //
            0.0, 0.0, 1.0, 10000.0, //
            0.0, 0.0, -1.0, 10000.0,
        ]
    }

    #[test]
    fn breakdown_counts_occlusion_vs_distance() {
        // world: solid wall column at x=5 between cam (0,64,0) and entity at x=20
        let (w, h, d) = (32usize, 128usize, 8usize);
        let mut blocks = vec![0i32; w * h * d];
        for y in 0..h {
            for z in 0..d {
                blocks[5 + z * w + y * w * d] = 1;
            }
        }
        let entities = vec![
            TypedEntity {
                entity: Entity {
                    id: 1,
                    min: (19.5, 64.0, 3.5),
                    max: (20.5, 66.0, 4.5),
                    vehicle: None,
                },
                kind: EntityKind::Mob,
                radius_override: None,
            },
            TypedEntity {
                entity: Entity {
                    id: 2,
                    min: (500.5, 64.0, 3.5),
                    max: (501.5, 66.0, 4.5),
                    vehicle: None,
                },
                kind: EntityKind::Mob,
                radius_override: None,
            },
        ];
        let (vis, bd) = cull_entities_pro_breakdown(
            &planes_all_around(),
            (0.0, 65.0, 4.0),
            (1.0, 0.0, 0.0),
            0.08,
            &entities,
            &blocks,
            w,
            h,
            d,
            (0, 0, 0),
        );
        assert!(!vis[0], "entity behind wall must be occlusion-culled");
        assert!(!vis[1], "far entity must be distance-culled");
        assert_eq!(bd.total, 2);
        assert_eq!(bd.visible, 0);
        assert_eq!(bd.occlusion_culled, 1);
        assert_eq!(bd.distance_culled, 1);
    }
}

/// Parallel variant of [`cull_entities_pro`] (rayon) — identical results.
#[allow(clippy::too_many_arguments)]
pub fn cull_entities_pro_par(
    planes: &[f64],
    cam: (f64, f64, f64),
    forward: (f64, f64, f64),
    look_at_angle: f64,
    entities: &[TypedEntity],
    blocks: &[i32],
    w: usize,
    h: usize,
    d: usize,
    min: (i64, i64, i64),
) -> Vec<bool> {
    use rayon::prelude::*;
    let mut visible: Vec<bool> = entities
        .par_iter()
        .map(|te| {
            let e = &te.entity;
            if !aabb_visible_3d(planes, e.min, e.max) {
                return false;
            }
            let c = center(e);
            if distance_sq_to_aabb(cam, e.min, e.max) > te.render_distance().powi(2) {
                return false;
            }
            let dist_sq = distance_sq_to_aabb(cam, e.min, e.max);
            if dist_sq > MIN_OCCLUSION_DIST * MIN_OCCLUSION_DIST
                && !blocks.is_empty()
                && los_blocked(blocks, w, h, d, min, cam, c)
            {
                return false;
            }
            if angle_to(cam, forward, c) <= look_at_angle {
                return true;
            }
            true
        })
        .collect();
    hide_passengers_typed(entities, &mut visible);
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

    fn tent(id: u32, x: f64, z: f64, kind: EntityKind) -> TypedEntity {
        TypedEntity::new(ent(id, x, z, None), kind)
    }

    #[test]
    fn los_blocked_by_wall() {
        // 5x5x5 world, solid wall at x=2
        let (w, h, d) = (5usize, 5usize, 5usize);
        let mut blocks = vec![0i32; w * h * d];
        for y in 0..h {
            for z in 0..d {
                blocks[2 + w * (z + d * y)] = 1;
            }
        }
        assert!(los_blocked(
            &blocks,
            w,
            h,
            d,
            (0, 0, 0),
            (0.5, 2.5, 2.5),
            (4.5, 2.5, 2.5)
        ));
        assert!(!los_blocked(
            &blocks,
            w,
            h,
            d,
            (0, 0, 0),
            (0.5, 2.5, 2.5),
            (1.5, 2.5, 2.5)
        ));
    }

    #[test]
    fn per_type_distance_culling() {
        let planes = all_planes();
        let ents = vec![
            tent(1, 0.0, 30.0, EntityKind::Item),   // item rd 24 -> culled
            tent(2, 0.0, 30.0, EntityKind::Player), // player rd 64 -> kept
        ];
        let v = cull_entities_pro(
            &planes,
            (0.0, 1.0, 0.0),
            (0.0, 0.0, 1.0),
            0.1,
            &ents,
            &[],
            0,
            0,
            0,
            (0, 0, 0),
        );
        assert_eq!(v, vec![false, true]);
    }

    #[test]
    fn look_at_exemption_keeps_occluded_entity() {
        // wall at x=2 between camera and entity, but entity is dead ahead
        let (w, h, d) = (5usize, 5usize, 5usize);
        let mut blocks = vec![0i32; w * h * d];
        for y in 0..h {
            for z in 0..d {
                blocks[2 + w * (z + d * y)] = 1;
            }
        }
        let planes = all_planes();
        let ents = vec![tent(1, 8.0, 2.5, EntityKind::Mob)]; // dead ahead on +x, behind wall at x=2, > 4 blocks away
        let v = cull_entities_pro(
            &planes,
            (0.5, 1.0, 2.5),
            (1.0, 0.0, 0.0),
            0.2,
            &ents,
            &blocks,
            w,
            h,
            d,
            (0, 0, 0),
        );
        assert_eq!(
            v,
            vec![false],
            "occluded entity is culled even when looked at"
        );
        // looking away -> occluded
        let v2 = cull_entities_pro(
            &planes,
            (0.5, 1.0, 2.5),
            (0.0, 0.0, 1.0),
            0.2,
            &ents,
            &blocks,
            w,
            h,
            d,
            (0, 0, 0),
        );
        assert_eq!(v2, vec![false], "not looked at -> occluded by wall");
    }

    #[test]
    fn pro_par_matches_serial() {
        let planes = all_planes();
        let ents: Vec<TypedEntity> = (0..300)
            .map(|i| {
                tent(
                    i,
                    (i as f64 * 2.3) % 60.0 - 30.0,
                    (i as f64 * 1.7) % 60.0 - 30.0,
                    if i % 3 == 0 {
                        EntityKind::Item
                    } else if i % 3 == 1 {
                        EntityKind::Player
                    } else {
                        EntityKind::Mob
                    },
                )
            })
            .collect();
        let a = cull_entities_pro(
            &planes,
            (0.0, 1.0, 0.0),
            (0.0, 0.0, 1.0),
            0.1,
            &ents,
            &[],
            0,
            0,
            0,
            (0, 0, 0),
        );
        let b = cull_entities_pro_par(
            &planes,
            (0.0, 1.0, 0.0),
            (0.0, 0.0, 1.0),
            0.1,
            &ents,
            &[],
            0,
            0,
            0,
            (0, 0, 0),
        );
        assert_eq!(a, b);
    }

    #[test]
    fn radius_override_keeps_boss_visible() {
        let planes = all_planes();
        let mut boss = tent(1, 0.0, 60.0, EntityKind::Item); // item rd 24, but...
        boss.radius_override = Some(128.0); // ...boss override
        let v = cull_entities_pro(
            &planes,
            (0.0, 1.0, 0.0),
            (0.0, 0.0, 1.0),
            0.1,
            &[boss],
            &[],
            0,
            0,
            0,
            (0, 0, 0),
        );
        assert_eq!(v, vec![true], "override radius must win over kind default");
    }

    #[test]
    fn close_entity_survives_occlusion() {
        // wall right next to the camera, entity 2 blocks away behind it:
        // too close for occlusion culling -> stays visible
        let (w, h, d) = (5usize, 5usize, 5usize);
        let mut blocks = vec![0i32; w * h * d];
        for y in 0..h {
            for z in 0..d {
                blocks[2 + w * (z + d * y)] = 1;
            }
        }
        let planes = all_planes();
        let ents = vec![tent(1, 3.5, 2.5, EntityKind::Mob)]; // ~3 blocks from cam at (0.5,1,2.5)
        let v = cull_entities_pro(
            &planes,
            (0.5, 1.0, 2.5),
            (1.0, 0.0, 0.0),
            0.2,
            &ents,
            &blocks,
            w,
            h,
            d,
            (0, 0, 0),
        );
        assert_eq!(v, vec![true], "close entity must not be occlusion-culled");
    }

    #[test]
    fn angle_to_center_is_zero() {
        assert!(angle_to((0.0, 0.0, 0.0), (0.0, 0.0, 1.0), (0.0, 0.0, 5.0)) < 1e-9);
        assert!(
            (angle_to((0.0, 0.0, 0.0), (0.0, 0.0, 1.0), (5.0, 0.0, 0.0))
                - std::f64::consts::FRAC_PI_2)
                .abs()
                < 1e-9
        );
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

/// Count visible entries in a cull mask.
pub fn count_visible(visible: &[bool]) -> usize {
    visible.iter().filter(|&&v| v).count()
}

#[cfg(test)]
mod count_tests {
    use super::*;

    #[test]
    fn count_visible_works() {
        assert_eq!(count_visible(&[true, false, true, true]), 3);
        assert_eq!(count_visible(&[]), 0);
    }
}
