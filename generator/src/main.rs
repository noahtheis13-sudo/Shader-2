//! vibe-gen: 4K-Pass fürs Vibe Texturepack.
//! Skaliert jedes PNG in assets/ um Faktor 4 hoch (Lanczos3) und legt bei
//! Block/Item-RGB-Texturen feines Detail-Noise drauf (2 Oktaven Value-Noise),
//! damit 1024er nicht „plastisch" wirken. _n/_s/GUI/Entity bleiben glatt.
//! Nutzung: vibe-gen 4k <assets_dir>
use image::{GenericImageView, ImageBuffer, Rgba};
use std::collections::HashSet;
use std::fs;
use std::path::{Path, PathBuf};

fn hash_u32(x: u32, y: u32, seed: u32) -> u32 {
    let mut h = seed ^ x.wrapping_mul(0x9E37_79B1) ^ y.wrapping_mul(0x85EB_CA77);
    h ^= h >> 13;
    h = h.wrapping_mul(0xC2B2_AE35);
    h ^= h >> 16;
    h
}

/// Value-Noise (bilinear geglaettet) in 0..1
fn vnoise(x: f32, y: f32, seed: u32, cells: u32) -> f32 {
    let fx = x * cells as f32;
    let fy = y * cells as f32;
    let ix = (fx as u32) % cells;
    let iy = (fy as u32) % cells;
    let tx = fx - fx.floor();
    let ty = fy - fy.floor();
    let s = |a: f32| a * a * (3.0 - 2.0 * a);
    let (tx, ty) = (s(tx), s(ty));
    let h = |dx: u32, dy: u32| (hash_u32(ix + dx, iy + dy, seed) & 0xFFFF) as f32 / 65535.0;
    let a = h(0, 0);
    let b = h(1, 0);
    let c = h(0, 1);
    let d = h(1, 1);
    (a * (1.0 - tx) + b * tx) * (1.0 - ty) + (c * (1.0 - tx) + d * tx) * ty
}

fn detailize(img: &mut ImageBuffer<Rgba<u8>, Vec<u8>>, seed: u32) {
    let (w, h) = img.dimensions();
    let data = img.as_mut();
    for y in 0..h {
        for x in 0..w {
            let i = ((y * w + x) * 4) as usize;
            if data[i + 3] == 0 {
                continue;
            }
            let nx = x as f32 / w as f32;
            let ny = y as f32 / h as f32;
            // VIBE_NOISE: 0=kein Noise, 1=eine grobe Oktave, 2=zwei Oktaven
            let mode = std::env::var("VIBE_NOISE").unwrap_or_else(|_| "2".into());
            let (n, amp) = match mode.as_str() {
                "0" => (0.5, 0.0),
                "1" => (vnoise(nx, ny, seed, (w / 16).max(1)), 10.0),
                _ => (
                    0.65 * vnoise(nx, ny, seed, (w / 16).max(1)).max(0.0)
                        + 0.35 * vnoise(nx, ny, seed ^ 0x5f3759df, (w / 48).max(1)).max(0.0),
                    16.0,
                ),
            };
            let add = (n - 0.5) * 2.0 * amp;
            for c in 0..3 {
                let v = data[i + c] as i32 + add as i32;
                data[i + c] = v.clamp(0, 255) as u8;
            }
        }
    }
}

/// PNG speichern mit maximaler Kompression (Beste Gr\u00f6\u00dfenreduktion f\u00fcr GitHub-Limit)
fn save_png_best(img: &ImageBuffer<Rgba<u8>, Vec<u8>>, path: &Path) -> std::io::Result<()> {
    fn enc_err(e: png::EncodingError) -> std::io::Error {
        std::io::Error::new(std::io::ErrorKind::Other, e)
    }
    let file = fs::File::create(path)?;
    let mut enc = png::Encoder::new(file, img.width(), img.height());
    enc.set_color(png::ColorType::Rgba);
    enc.set_depth(png::BitDepth::Eight);
    enc.set_compression(png::Compression::Best);
    enc.set_filter(png::FilterType::Paeth);
    let mut writer = enc.write_header().map_err(enc_err)?;
    writer.write_image_data(img.as_raw()).map_err(enc_err)?;
    Ok(())
}

fn process_png(path: &Path, factor: u32) -> image::ImageResult<()> {
    let img = image::open(path)?.to_rgba8();
    let (w, h) = img.dimensions();
    let up = image::imageops::resize(&img, w * factor, h * factor, image::imageops::FilterType::Lanczos3);
    let mut out: ImageBuffer<Rgba<u8>, Vec<u8>> = up;
    let s = path.to_string_lossy().to_string();
    let is_rgb_tex = (s.contains("/block/") || s.contains("/item/"))
        && !s.ends_with("_n.png")
        && !s.ends_with("_s.png");
    if is_rgb_tex {
        let seed = hash_u32(w, h, 0xBEEFu32 ^ 0xABCD);
        detailize(&mut out, seed);
    }
    let tmp = path.with_extension("png.tmp");
    save_png_best(&out, &tmp)?;
    fs::rename(&tmp, path)?;
    Ok(())
}

/// Animierte Texturen (Frame-Streifen mit .png.mcmeta) duerfen NICHT weiter hochskaliert werden.
fn is_animated_strip(path: &Path) -> bool {
    let mc = PathBuf::from(format!("{}.mcmeta", path.display()));
    match fs::read_to_string(&mc) {
        Ok(s) => s.contains("\"animation\""),
        Err(_) => false,
    }
}

fn walk(dir: &Path, factor: u32, count: &mut usize, skipped: &mut usize) {
    if let Ok(rd) = fs::read_dir(dir) {
        for e in rd.flatten() {
            let p: PathBuf = e.path();
            if p.is_dir() {
                walk(&p, factor, count, skipped);
            } else if p.extension().map(|e| e == "png").unwrap_or(false) {
                if is_animated_strip(&p) {
                    *skipped += 1;
                    continue;
                }
                if let Err(e) = process_png(&p, factor) {
                    eprintln!("ERR {}: {}", p.display(), e);
                } else {
                    *count += 1;
                    if *count % 100 == 0 {
                        println!("  {} pngs...", count);
                    }
                }
            }
        }
    }
}

/// Prioritaetsliste laden: eine Basis-Namen pro Zeile (ohne .png/_n/_s), # = Kommentar.
fn load_priority(path: &Path) -> HashSet<String> {
    let mut set = HashSet::new();
    if let Ok(s) = fs::read_to_string(path) {
        for line in s.lines() {
            for tok in line.split_whitespace() {
                if !tok.starts_with('#') {
                    set.insert(tok.to_string());
                }
            }
        }
    }
    set
}

/// "hd"-Modus: alles in block/ und item/, das NICHT in der Prioritaetsliste steht und
/// kein animierter Streifen ist, wird von 1024 auf 256 (HD) runterskaliert.
fn walk_hd(dir: &Path, prio: &HashSet<String>, done: &mut usize, kept: &mut usize, saved: &mut u64) {
    if let Ok(rd) = fs::read_dir(dir) {
        for e in rd.flatten() {
            let p: PathBuf = e.path();
            if p.is_dir() {
                walk_hd(&p, prio, done, kept, saved);
            } else if p.extension().map(|e| e == "png").unwrap_or(false) {
                let s = p.to_string_lossy().to_string();
                if !(s.contains("/block/") || s.contains("/item/")) {
                    continue; // entity/gui/armor/hud bleiben unangetastet
                }
                if is_animated_strip(&p) {
                    continue; // Animationen bleiben 4K
                }
                let stem = p.file_stem().unwrap().to_string_lossy().to_string();
                let base = stem.strip_suffix("_n").or_else(|| stem.strip_suffix("_s")).unwrap_or(&stem).to_string();
                if prio.contains(&base) {
                    *kept += 1;
                    continue; // meistbenutzt -> bleibt 4K
                }
                if let Ok(img) = image::open(&p) {
                    let (w, h) = img.dimensions();
                    if w == 1024 && h == 1024 {
                        let old = fs::metadata(&p).map(|m| m.len()).unwrap_or(0);
                        let small = image::imageops::resize(&img.to_rgba8(), 256, 256, image::imageops::FilterType::Lanczos3);
                        let tmp = p.with_extension("png.tmp");
                        if save_png_best(&small, &tmp).is_ok() && fs::rename(&tmp, &p).is_ok() {
                            let new = fs::metadata(&p).map(|m| m.len()).unwrap_or(0);
                            *saved += old.saturating_sub(new);
                            *done += 1;
                        }
                    }
                }
            }
        }
    }
}

fn main() {
    let args: Vec<String> = std::env::args().collect();
    if args.len() < 3 {
        eprintln!("Nutzung: vibe-gen 4k <assets_dir>            (alle PNGs x4 hoch, Animationen bleiben)");
        eprintln!("        vibe-gen hd <assets_dir> <prio_file>  (block/item ohne Prioritaet -> HD 256)");
        std::process::exit(1);
    }
    let dir = PathBuf::from(&args[2]);
    let t = std::time::Instant::now();
    if args[1] == "4k" {
        let mut count = 0usize;
        let mut skipped = 0usize;
        walk(&dir, 4, &mut count, &mut skipped);
        println!("DONE 4k: {} PNGs auf 4K (x4), {} animierte Streifen uebersprungen, in {:?}", count, skipped, t.elapsed());
    } else if args[1] == "hd" {
        if args.len() < 4 {
            eprintln!("Nutzung: vibe-gen hd <assets_dir> <priority_file>");
            std::process::exit(1);
        }
        let prio = load_priority(Path::new(&args[3]));
        let mut done = 0usize;
        let mut kept = 0usize;
        let mut saved = 0u64;
        walk_hd(&dir, &prio, &mut done, &mut kept, &mut saved);
        println!("DONE hd: {} PNGs auf HD (256) runterskaliert, {} in 4K behalten (Priority), ~{:.1} MB gespart, in {:?}", done, kept, saved as f64 / 1e6, t.elapsed());
    } else {
        eprintln!("unbekannter Modus '{}' (erwartet: 4k oder hd)", args[1]);
        std::process::exit(1);
    }
}
