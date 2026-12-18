use std::collections::{BinaryHeap, HashMap};

#[derive(Clone, Copy, PartialEq, Eq, Hash)]
struct Node {
    x: i32,
    z: i32,
}

#[derive(PartialEq, Eq)]
struct QueueEntry {
    cost: i64,
    node: Node,
}

impl Ord for QueueEntry {
    fn cmp(&self, other: &Self) -> std::cmp::Ordering {
        other.cost.cmp(&self.cost)
    }
}

impl PartialOrd for QueueEntry {
    fn partial_cmp(&self, other: &Self) -> Option<std::cmp::Ordering> {
        Some(self.cmp(other))
    }
}

fn h(a: Node, b: Node) -> i64 {
    let dx = (a.x - b.x).abs() as i64;
    let dz = (a.z - b.z).abs() as i64;
    dx + dz
}

pub fn astar(
    heightmap: &[i32],
    width: usize,
    depth: usize,
    min_x: i64,
    min_z: i64,
    start: (i32, i32),
    goal: (i32, i32),
) -> Option<Vec<(i32, i32)>> {
    astar_bounded(
        heightmap,
        width,
        depth,
        min_x,
        min_z,
        start,
        goal,
        usize::MAX,
    )
}

/// A* with a hard cap on expanded nodes. Returns None when the cap is hit —
/// better to skip one path than to spike a frame on a huge search.
#[allow(clippy::too_many_arguments)]
pub fn astar_bounded(
    heightmap: &[i32],
    width: usize,
    depth: usize,
    min_x: i64,
    min_z: i64,
    start: (i32, i32),
    goal: (i32, i32),
    max_expansions: usize,
) -> Option<Vec<(i32, i32)>> {
    let at = |x: i32, z: i32| -> Option<i32> {
        let ix = x - min_x as i32;
        let iz = z - min_z as i32;
        if ix < 0 || iz < 0 || ix as usize >= width || iz as usize >= depth {
            return None;
        }
        Some(heightmap[ix as usize + iz as usize * width])
    };
    if at(start.0, start.1).is_none() || at(goal.0, goal.1).is_none() {
        return None;
    }
    let start_n = Node {
        x: start.0,
        z: start.1,
    };
    let goal_n = Node {
        x: goal.0,
        z: goal.1,
    };
    let mut open = BinaryHeap::new();
    let mut came: HashMap<Node, Node> = HashMap::new();
    let mut g: HashMap<Node, i64> = HashMap::new();
    g.insert(start_n, 0);
    open.push(QueueEntry {
        cost: h(start_n, goal_n),
        node: start_n,
    });

    let mut expansions = 0usize;
    while let Some(QueueEntry { node, .. }) = open.pop() {
        expansions += 1;
        if expansions > max_expansions {
            return None;
        }
        if node == goal_n {
            let mut path = vec![(goal.0, goal.1)];
            let mut cur = goal_n;
            while cur != start_n {
                cur = came[&cur];
                path.push((cur.x, cur.z));
            }
            path.reverse();
            return Some(path);
        }
        let g_cur = g[&node];
        for (dx, dz) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
            let nx = Node {
                x: node.x + dx,
                z: node.z + dz,
            };
            let (Some(h_cur), Some(h_next)) = (at(node.x, node.z), at(nx.x, nx.z)) else {
                continue;
            };
            if (h_next - h_cur).abs() > 1 {
                continue;
            }
            let ng = g_cur + 1;
            if ng < *g.get(&nx).unwrap_or(&i64::MAX) {
                g.insert(nx, ng);
                came.insert(nx, node);
                open.push(QueueEntry {
                    cost: ng + h(nx, goal_n),
                    node: nx,
                });
            }
        }
    }
    None
}

/// A* + line-of-sight smoothing ("string pulling"): the A* path is
/// shortened by removing intermediate nodes whenever the straight line
/// between two waypoints is walkable. Same optimal length, far fewer
/// waypoints to follow.
pub fn find_path_smooth(
    heightmap: &[i32],
    width: usize,
    depth: usize,
    min_x: i64,
    min_z: i64,
    start: (i32, i32),
    goal: (i32, i32),
) -> Option<Vec<(i32, i32)>> {
    let raw = astar(heightmap, width, depth, min_x, min_z, start, goal)?;
    let walkable = |x: i32, z: i32| -> bool {
        let ix = x - min_x as i32;
        let iz = z - min_z as i32;
        if ix < 0 || iz < 0 || ix as usize >= width || iz as usize >= depth {
            return false;
        }
        let a = heightmap[ix as usize + iz as usize * width];
        let b = heightmap
            [(start.0 - min_x as i32) as usize + (start.1 - min_z as i32) as usize * width];
        (a - b).abs() <= 1
    };
    // Bresenham line between grid nodes; all cells must be walkable
    let los = |a: (i32, i32), b: (i32, i32)| -> bool {
        let (mut x0, mut z0) = (a.0, a.1);
        let (x1, z1) = (b.0, b.1);
        let dx = (x1 - x0).abs();
        let dz = (z1 - z0).abs();
        let sx = if x0 < x1 { 1 } else { -1 };
        let sz = if z0 < z1 { 1 } else { -1 };
        let mut err = dx - dz;
        loop {
            if !walkable(x0, z0) {
                return false;
            }
            if (x0, z0) == (x1, z1) {
                return true;
            }
            let e2 = 2 * err;
            if e2 > -dz {
                err -= dz;
                x0 += sx;
            }
            if e2 < dx {
                err += dx;
                z0 += sz;
            }
        }
    };
    let mut out = vec![raw[0]];
    let mut i = 0;
    while i < raw.len() - 1 {
        let mut j = raw.len() - 1;
        while j > i + 1 && !los(raw[i], raw[j]) {
            j -= 1;
        }
        out.push(raw[j]);
        i = j;
    }
    Some(out)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn flat(w: usize, d: usize, h: i32) -> Vec<i32> {
        vec![h; w * d]
    }

    #[test]
    fn straight_line_on_flat() {
        let hm = flat(10, 10, 64);
        let path = astar(&hm, 10, 10, 0, 0, (0, 0), (4, 0)).unwrap();
        assert_eq!(path.len(), 5);
        assert_eq!(path[0], (0, 0));
        assert_eq!(path[4], (4, 0));
    }

    #[test]
    fn routes_around_wall() {
        let w = 9usize;
        let d = 9usize;
        let mut hm = flat(w, d, 64);
        for z in 0..7 {
            hm[4 + z * w] = 70;
        }
        let path = astar(&hm, w, d, 0, 0, (2, 0), (6, 0)).unwrap();
        assert!(
            path.iter().all(|&(x, z)| !(x == 4 && z < 7)),
            "path must not cross the wall"
        );
        assert_eq!(path.first(), Some(&(2, 0)));
        assert_eq!(path.last(), Some(&(6, 0)));
    }

    #[test]
    fn smooth_path_shortens_open_field() {
        let a = astar(&[64i32; 2500], 50, 50, 0, 0, (0, 0), (10, 7)).unwrap();
        let sp = find_path_smooth(&[64i32; 2500], 50, 50, 0, 0, (0, 0), (10, 7)).unwrap();
        assert_eq!(sp.len(), 2, "straight line on open field = 2 waypoints");
        assert_eq!(sp[0], (0, 0));
        assert_eq!(sp.last(), Some(&(10, 7)));
        assert!(sp.len() <= a.len());
    }

    #[test]
    fn smooth_path_keeps_corner_around_wall() {
        let mut hm = vec![64i32; 100];
        for i in 0..8 {
            hm[5 + i * 10] = 100; // wall at x=5, gap at z=8..9
        }
        let sp = find_path_smooth(&hm, 10, 10, 0, 0, (0, 0), (9, 0)).unwrap();
        assert!(sp.len() >= 3, "must go around the wall");
        assert_eq!(sp.last(), Some(&(9, 0)));
    }

    #[test]
    fn bounded_astar_caps_expansions() {
        // open field 50x50, far goal: cap of 10 must abort before finding it
        let res = astar_bounded(&[64i32; 2500], 50, 50, 0, 0, (0, 0), (49, 49), 10);
        assert_eq!(res, None);
        // generous cap still finds the path
        let res = astar_bounded(&[64i32; 2500], 50, 50, 0, 0, (0, 0), (49, 49), 10000);
        assert!(res.is_some());
    }

    #[test]
    fn unreachable_returns_none() {
        let w = 5usize;
        let d = 5usize;
        let mut hm = flat(w, d, 64);
        for z in 0..d {
            hm[2 + z * w] = 100;
        }
        assert!(astar(&hm, w, d, 0, 0, (0, 0), (4, 0)).is_none());
    }
}
