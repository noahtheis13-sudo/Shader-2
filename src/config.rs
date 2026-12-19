use std::collections::HashMap;
use std::fs;
use std::path::Path;

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Config {
    pub cull_radius: u32,
    pub occlusion_enabled: bool,
    pub skip_invisible_rebuilds: bool,
    pub log_interval_ticks: u32,
    pub adaptive_enabled: bool,
    pub target_fps: u32,
    pub max_block_entity_ticks: u32,
    pub entity_cull_distance: u32,
    pub frame_budget_ms: u32,
    pub ao_enabled: bool,
    pub prefetch_enabled: bool,
    pub prefetch_distance: u32,
    pub debug_overlay_enabled: bool,
    pub fullbright_enabled: bool,
    pub fullbright_level: u32,
    pub smooth_lighting_enabled: bool,
    pub far_entity_period: u32,
}

impl Default for Config {
    fn default() -> Self {
        Config {
            cull_radius: 2,
            occlusion_enabled: true,
            skip_invisible_rebuilds: true,
            log_interval_ticks: 100,
            adaptive_enabled: true,
            target_fps: 60,
            max_block_entity_ticks: 128,
            entity_cull_distance: 48,
            frame_budget_ms: 8,
            ao_enabled: true,
            prefetch_enabled: true,
            prefetch_distance: 3,
            debug_overlay_enabled: true,
            fullbright_enabled: false,
            fullbright_level: 15,
            smooth_lighting_enabled: true,
            far_entity_period: 8,
        }
    }
}

pub fn parse_properties(text: &str) -> HashMap<String, String> {
    let mut map = HashMap::new();
    for line in text.lines() {
        let line = line.trim();
        if line.is_empty() || line.starts_with('#') || line.starts_with('!') {
            continue;
        }
        if let Some(eq) = line.find('=') {
            map.insert(
                line[..eq].trim().to_string(),
                line[eq + 1..].trim().to_string(),
            );
        }
    }
    map
}

pub fn config_from_properties(text: &str) -> Config {
    let map = parse_properties(text);
    let get_bool = |key: &str, default: bool| map.get(key).map(|v| v == "true").unwrap_or(default);
    let get_u32 = |key: &str, default: u32, min: u32, max: u32| {
        map.get(key)
            .and_then(|v| v.parse::<u32>().ok())
            .map(|v| v.clamp(min, max))
            .unwrap_or(default)
    };
    let mut c = Config::default();
    c.cull_radius = get_u32("cullRadius", c.cull_radius, 1, 3);
    c.occlusion_enabled = get_bool("occlusionEnabled", c.occlusion_enabled);
    c.skip_invisible_rebuilds = get_bool("skipInvisibleRebuilds", c.skip_invisible_rebuilds);
    c.log_interval_ticks = get_u32("logIntervalTicks", c.log_interval_ticks, 20, 1200);
    c.adaptive_enabled = get_bool("adaptiveEnabled", c.adaptive_enabled);
    c.target_fps = get_u32("targetFps", c.target_fps, 20, 240);
    c.max_block_entity_ticks = get_u32("maxBlockEntityTicks", c.max_block_entity_ticks, 8, 512);
    c.entity_cull_distance = get_u32("entityCullDistance", c.entity_cull_distance, 8, 64);
    c.frame_budget_ms = get_u32("frameBudgetMs", c.frame_budget_ms, 1, 33);
    c.ao_enabled = get_bool("aoEnabled", c.ao_enabled);
    c.prefetch_enabled = get_bool("prefetchEnabled", c.prefetch_enabled);
    c.prefetch_distance = get_u32("prefetchDistance", c.prefetch_distance, 1, 8);
    c.debug_overlay_enabled = get_bool("debugOverlayEnabled", c.debug_overlay_enabled);
    c.fullbright_enabled = get_bool("fullbrightEnabled", c.fullbright_enabled);
    c.fullbright_level = get_u32("fullbrightLevel", c.fullbright_level, 1, 15);
    c.smooth_lighting_enabled = get_bool("smoothLightingEnabled", c.smooth_lighting_enabled);
    c.far_entity_period = get_u32("farEntityPeriod", c.far_entity_period, 2, 64);
    c
}

impl Config {
    /// Named quality presets — one call applies a coherent set of values.
    pub fn preset(name: &str) -> Config {
        let mut c = Config::default();
        match name.to_ascii_lowercase().as_str() {
            "low" => {
                c.adaptive_enabled = false;
                c.occlusion_enabled = false;
                c.cull_radius = 1;
                c.entity_cull_distance = 24;
                c.frame_budget_ms = 4;
                c.max_block_entity_ticks = 64;
                c.prefetch_distance = 2;
            }
            "high" => {
                c.cull_radius = 3;
                c.entity_cull_distance = 64;
                c.frame_budget_ms = 12;
                c.max_block_entity_ticks = 256;
                c.prefetch_distance = 4;
            }
            "ultra" => {
                c.cull_radius = 3;
                c.entity_cull_distance = 96;
                c.frame_budget_ms = 16;
                c.max_block_entity_ticks = 512;
                c.prefetch_distance = 8;
                c.ao_enabled = true;
            }
            _ => {} // "medium" = default
        }
        c
    }

    /// Aggressive performance profile for maximum FPS: hard culling, small
    /// budgets, adaptive quality ON (it backs off automatically if needed).
    pub fn fps_boost() -> Config {
        Config {
            occlusion_enabled: true,
            skip_invisible_rebuilds: true,
            cull_radius: 3,
            log_interval_ticks: 200,
            adaptive_enabled: true,
            target_fps: 90,
            max_block_entity_ticks: 96,
            entity_cull_distance: 32,
            frame_budget_ms: 6,
            ao_enabled: false,
            prefetch_enabled: true,
            prefetch_distance: 4,
            debug_overlay_enabled: true,
            fullbright_enabled: false,
            fullbright_level: 15,
            smooth_lighting_enabled: false,
            far_entity_period: 16,
        }
    }

    /// Sanity warnings for unusual combinations (shown in the settings GUI/log).
    pub fn validate(&self) -> Vec<String> {
        let mut w = Vec::new();
        if !self.adaptive_enabled && self.frame_budget_ms <= 2 {
            w.push("adaptive quality off + tiny frame budget: 1% lows may suffer".into());
        }
        if self.max_block_entity_ticks < 32 {
            w.push("very low block-entity tick budget: redstone may lag".into());
        }
        if self.entity_cull_distance <= 16 {
            w.push("entity cull distance very low: entities may pop in late".into());
        }
        if self.cull_radius == 3 && self.occlusion_enabled {
            w.push("max cull radius + occlusion: aggressive, watch for holes".into());
        }
        w
    }
}

pub fn load_or_default(path: &Path) -> Config {
    match fs::read_to_string(path) {
        Ok(text) => config_from_properties(&text),
        Err(_) => Config::default(),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_properties_with_comments() {
        let text = "# comment\ncullRadius=3\nocclusionEnabled=false\n!bang comment\nlogIntervalTicks=200\n";
        let c = config_from_properties(text);
        assert_eq!(c.cull_radius, 3);
        assert!(!c.occlusion_enabled);
        assert!(c.skip_invisible_rebuilds);
        assert_eq!(c.log_interval_ticks, 200);
    }

    #[test]
    fn defaults_when_empty() {
        assert_eq!(config_from_properties(""), Config::default());
    }

    #[test]
    fn clamps_out_of_range_values() {
        let c = config_from_properties("cullRadius=99\nlogIntervalTicks=1\n");
        assert_eq!(c.cull_radius, 3);
        assert_eq!(c.log_interval_ticks, 20);
    }

    #[test]
    fn parses_new_keys_with_clamping() {
        let c = config_from_properties(
            "adaptiveEnabled=false\ntargetFps=999\nmaxBlockEntityTicks=1\nentityCullDistance=500\nframeBudgetMs=999\n",
        );
        assert!(!c.adaptive_enabled);
        assert_eq!(c.target_fps, 240);
        assert_eq!(c.max_block_entity_ticks, 8);
        assert_eq!(c.entity_cull_distance, 64);
        assert_eq!(c.frame_budget_ms, 33);
    }

    #[test]
    fn new_keys_default_when_absent() {
        let c = config_from_properties("cullRadius=2\n");
        assert!(c.adaptive_enabled);
        assert_eq!(c.target_fps, 60);
        assert_eq!(c.max_block_entity_ticks, 128);
        assert_eq!(c.entity_cull_distance, 48);
        assert_eq!(c.frame_budget_ms, 8);
        assert!(c.ao_enabled);
        assert!(c.prefetch_enabled);
        assert_eq!(c.prefetch_distance, 3);
        assert!(c.debug_overlay_enabled);
        assert!(!c.fullbright_enabled);
        assert_eq!(c.fullbright_level, 15);
        assert!(c.smooth_lighting_enabled);
        assert_eq!(c.far_entity_period, 8);
    }

    #[test]
    fn fps_boost_is_aggressive_but_safe() {
        let b = Config::fps_boost();
        assert!(b.occlusion_enabled && b.adaptive_enabled);
        assert_eq!(b.cull_radius, 3);
        assert!(b.entity_cull_distance <= 32);
        assert!(b.frame_budget_ms <= 8);
        assert!(!b.ao_enabled, "AO off for max fps");
        assert!(b.prefetch_enabled);
    }

    #[test]
    fn presets_apply_coherent_values() {
        let low = Config::preset("low");
        assert!(!low.adaptive_enabled && low.cull_radius == 1);
        let ultra = Config::preset("ULTRA");
        assert_eq!(ultra.entity_cull_distance, 96);
        assert_eq!(ultra.max_block_entity_ticks, 512);
        let medium = Config::preset("medium");
        assert_eq!(medium, Config::default());
    }

    #[test]
    fn validate_warns_on_risky_combos() {
        let mut c = Config::default();
        assert!(c.validate().is_empty());
        c.max_block_entity_ticks = 8;
        c.entity_cull_distance = 8;
        assert_eq!(c.validate().len(), 2);
    }

    #[test]
    fn missing_file_uses_defaults() {
        assert_eq!(
            load_or_default(Path::new("/nonexistent/rustperf.properties")),
            Config::default()
        );
    }
}

pub fn save(path: &Path, config: &Config) -> std::io::Result<()> {
    let text = format!(
        "cullRadius={}\nocclusionEnabled={}\nskipInvisibleRebuilds={}\nlogIntervalTicks={}\nadaptiveEnabled={}\ntargetFps={}\nmaxBlockEntityTicks={}\nentityCullDistance={}\nframeBudgetMs={}\naoEnabled={}\nprefetchEnabled={}\nprefetchDistance={}\ndebugOverlayEnabled={}\nfullbrightEnabled={}\nfullbrightLevel={}\nsmoothLightingEnabled={}\nfarEntityPeriod={}\n",
        config.cull_radius,
        config.occlusion_enabled,
        config.skip_invisible_rebuilds,
        config.log_interval_ticks,
        config.adaptive_enabled,
        config.target_fps,
        config.max_block_entity_ticks,
        config.entity_cull_distance,
        config.frame_budget_ms,
        config.ao_enabled,
        config.prefetch_enabled,
        config.prefetch_distance,
        config.debug_overlay_enabled,
        config.fullbright_enabled,
        config.fullbright_level,
        config.smooth_lighting_enabled,
        config.far_entity_period
    );
    fs::write(path, text)
}

#[cfg(test)]
mod save_tests {
    use super::*;

    #[test]
    fn save_then_load_roundtrips() {
        let dir = std::env::temp_dir().join(format!("rustperf-test-{}", std::process::id()));
        fs::create_dir_all(&dir).unwrap();
        let file = dir.join("rustperf.properties");
        let c = Config {
            cull_radius: 3,
            occlusion_enabled: false,
            ..Default::default()
        };
        save(&file, &c).unwrap();
        let loaded = load_or_default(&file);
        assert_eq!(loaded, c);
        let _ = fs::remove_dir_all(&dir);
    }
}

use std::time::SystemTime;

pub fn reload_if_changed(
    path: &Path,
    last_mtime: &mut Option<(SystemTime, u64)>,
    current: &mut Config,
) -> bool {
    let Ok(meta) = fs::metadata(path) else {
        return false;
    };
    let Ok(mtime) = meta.modified() else {
        return false;
    };
    let len = meta.len();
    if *last_mtime == Some((mtime, len)) {
        return false;
    }
    *last_mtime = Some((mtime, len));
    *current = load_or_default(path);
    true
}

#[cfg(test)]
mod reload_tests {
    use super::*;

    #[test]
    fn reload_detects_changes() {
        let dir = std::env::temp_dir().join(format!("rustperf-reload-{}", std::process::id()));
        fs::create_dir_all(&dir).unwrap();
        let file = dir.join("rustperf.properties");
        fs::write(&file, "cullRadius=1\n").unwrap();
        let mut mtime: Option<(SystemTime, u64)> = None;
        let mut cfg = Config::default();
        assert!(reload_if_changed(&file, &mut mtime, &mut cfg));
        assert_eq!(cfg.cull_radius, 1);
        assert!(
            !reload_if_changed(&file, &mut mtime, &mut cfg),
            "no change expected"
        );
        fs::write(&file, "cullRadius=3\nlogIntervalTicks=200\n").unwrap();
        std::thread::sleep(std::time::Duration::from_millis(20));
        assert!(reload_if_changed(&file, &mut mtime, &mut cfg));
        assert_eq!(cfg.cull_radius, 3);
        let _ = fs::remove_dir_all(&dir);
    }
}
