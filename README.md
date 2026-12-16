# Vibe Texturepack — 4K/2K/HD + 3D-Blöcke

Prozedural generiertes Texturpaket für Minecraft Java (26.3, `pack_format 97`).
Auflösungs-Stufen (wegen **Atlas-Limit**: ein Atlas ist max 16384×16384 = 268 Mpx, sonst „lädt nicht fertig“):
**Top-100 meistgenutzte Blöcke in 4K (1024²)**, nächste **140 in 2K (512²)**, alle übrigen Blöcke **HD (256²)** — per Atlas-Budget automatisch gekappt,
Items/GUI/Mobs/HUD bis 4K, Animations-Streifen 256². `_n`/`_s`-Maps liegen dank eigenem
`atlases/blocks.json`/`items.json` **nicht** im Farbatlas (spart 2/3 Atlasfläche; Shaders lesen sie direkt per Pfad).
Es gibt **nur noch dieses eine Pack** — kein Basis-Pack, kein Overlay mehr nötig.

## Inhalt
- **Alle Vanilla-Blöcke abgedeckt**, gestuft: Top-100 (siehe `priority-4k.txt`: stone, cobblestone, dirt, grass, Erze, planks …) in **1024² (4K)**, nächste 140 (`priority-2k.txt`) in **512² (2K)**, Rest in **256² (HD)** — inkl. aller 16 Terracotta-/Wolle-/Beton-Farben: Stein-Familie, Erze (Stone+Deepslate), Erdböcke, Holz (alle 9 Arten), obsidian, bedrock, glowstone, snow, ice, terracotta, wool, glass, leaves …
- **Normal-Maps (`_n.png`) + Specular-Maps (`_s.png`)** für jeden dieser Blöcke → echter Relief-/Tiefeneffekt mit PBR-fähigen Shadern (OptiFine liest sie von Haus aus; Iris-Packs, die Normal/Specular lesen, z. B. BSL).
- **3D-Block-Modelle — ALLE vollen Würfel sind 3D (3px-Bevel):** `models/block/cube.json` + `cube_bottom_top.json` + die 7 standalone-Wurzeln (`cube_column_horizontal`, `cube_directional`, `cube_mirrored`, `cube_north_west_mirrored`, `cube_column_uv_locked_x/y/z`) werden mit dem **abgeschrägten Rahmen (Bevel)** überschrieben: erhabener Rand + zurückgesetztes Zentrum pro Fläche (31 Elemente pro Würfel). Per Parent-Ketten-Analyse erben damit **alle 512 cube-basierten Vanilla-Blockmodelle** das 3D-Bevel (alles, was cube/cube_all/cube_column/cube_bottom_top/… nutzt — Stein, Erze, dirt, planks, logs, grass, Mineralblöcke, Wolle …). Treppen/Slabs/Zäune/Pflanzen etc. sind keine vollen Würfel und behalten die Vanilla-Form, bekommen den 3D-Look aber über das **in die Texturen eingebackene Bevel** (Lichtkante oben/links, Schattenkante unten/rechts). Erzeugt mit `make_models3d.py`.

## Generiert in Rust (schnell)
- Der Generator liegt in **`generator/`** (Rust-Crate `vibe-gen`): skaliert jedes PNG in `assets/` per **Lanczos3 ×4** auf 4K hoch und legt bei Block/Item-RGB-Texturen feines **Detail-Noise** (2 Oktaven Value-Noise, ±10) drauf, damit 1024er nicht „plastisch" wirken. `_n`/`_s`/GUI/Entity bleiben glatt.
- Bauen & ausführen:
  ```bash
  cd generator && cargo build --release
  ./target/release/vibe-gen 4k ../assets      # alle PNGs in assets/ ×4 hochskalieren
  ```
- **Wichtig:** Ein Texturpaket ist im Spiel **reine Daten** (PNG-Dateien) — ob der Generator in Rust oder Python geschrieben ist, ändert **nichts** an der FPS im Spiel. Minecraft lädt die PNGs einmalig und zeichnet sie dann als Texturen; Rust macht hier nur die **Erzeugung** des Packs schneller (der komplette 4K-Pass über 1559 PNGs dauert damit ~100 Sekunden statt Minuten).
- Die Basis-Texturen (Rezepte, seeded → reproduzierbar) werden weiterhin mit den Python-Skripten erzeugt (`make_textures.py`, `make_items.py`, `make_entities.py`, `make_bossbars.py`, `make_gui.py`, `make_armor.py`, `make_hud.py`), der 4K-Hochskalier-Pass läuft in Rust.

## Bossbars (Wither & Enderdrache) — boss-passend gestaltet
- Shaderpacks können die Bossbar **nicht** ändern (HUD läuft nicht durch die Shader-Pipeline) — dafür ist dieses Resourcepack zuständig.
- Ab 1.20.2 liegen die Bars als Sprites in `assets/minecraft/textures/gui/sprites/boss_bar/` (alle **22** Vanilla-Dateien überschrieben, je **728×20** = 4× HD):
  - **Enderdrache = PINK**, **Wither = PURPLE** (Vanilla-Vorgabe) — beide „progress"-Stil.
    Weil die Plain-Sprites pro Farbe eigene Dateien sind (`pink_*`, `purple_*` …), bekommt der Drache
    eine **magenta-rosa Glanzleiste**, der Wither eine **düster-violette** mit dunkler Kante.
  - Alle 7 Farben (blue/green/pink/purple/red/white/yellow) + Notched-Varianten (6/10/12/20, weiß → vom Spiel getönt, z. B. Raid) neu gestaltet: dunkler abgeschrägter Track, glossige Füllung mit hellem Grat.
- Legacy ≤ 1.20.1: `assets/minecraft/textures/gui/bars.png` (Atlas, weiß → getönt) ebenfalls neu.
- Generiert mit `make_bossbars.py`.

> **Version:** `pack.mcmeta` ist auf **26.3** eingestellt (`pack_format 97` + `min/max_format 34–97`),
> auf 26.3 erscheint das Pack also **ohne Warnung**. Ältere Versionen (1.21.x–26.2) werden über den
> Format-Bereich ebenfalls akzeptiert; ≤ 1.20.1 nur mit Warnung (HUD-Sprites brauchen 1.20.2+, Bossbar-Legacy `bars.png` deckt ≤ 1.20.1 ab).

## Installation (Schritt für Schritt auch in `INSTALL.txt` im Repo)
⚠️ **Resourcepack, nicht Shaderpack!** → im Spiel **Optionen → Ressourcenpakete** (nicht „Shader-Packs“). Zips **unverändert** nach `.minecraft/resourcepacks/` legen (nicht `shaderpacks/`, nicht entpacken, nicht in Unterordner!).
- **Schritt 0 — Ordner-Test:** kleines **`Vibe4K-Testpaket.zip`** laden (Link in `INSTALL.txt`) und in den resourcepacks-Ordner legen. Erscheint es im Spiel als „Vibe TESTPaket“, ist der Ordner richtig. Am sichersten: im Spiel unter Ressourcenpakete auf **„Pakete-Ordner öffnen“** klicken.
- **Variante A (fertige Zips — ALLE Teile aktivieren):** Das Pack liegt als **viele kleine Teile** im Repo: **`Vibe4K-Teil1.zip` … `Vibe4K-TeilN.zip`** (je ~15 MB; jede Zip ist ein eigenes Pack mit Beschreibung „Teil x/N“, damit fehlende Teile in der Liste sofort sichtbar sind). **Am einfachsten: Auto-Downloader** — `download.ps1` (Windows PowerShell) bzw. `download.sh` (Mac/Linux) laden alle Teile **mit Multi-Host-Ausweichroute** (raw.githubusercontent, github.com/raw, githack, jsDelivr, statically) + Retry + SHA256 + Zip-Check direkt in den richtigen Ordner. **Wichtig:** Skript selbst von githack oder `github.com/.../raw/` holen (raw.githubusercontent.com kann blockiert sein), alte `%TEMP%\dl.ps1` vorher löschen, und die Befehle **direkt ins offene PowerShell-Fenster** kopieren — NICHT verschachtelt als `powershell -Command "..."` (die äußere Shell frisst sonst die `$Variablen`) — genaue Zeilen in **`INSTALL.txt`**. Manuell: Links + exakte Byte-Größen + SHA256 + alle 5 Mirror-Hosts in **`DOWNLOAD.txt`** / **`SHA256SUMS.txt`**; nach jedem Download Größe prüfen (zu klein = abgeschnitten → neu laden; Minecraft zeigt kaputte Zips kommentarlos nicht an!). Alle Teile unentpackt nach `resourcepacks/` → im Spiel **alle „Vibe Texturepack 4K – Teil x/N“ einschalten** (oben in die linke Spalte) → Fertig → F3+T.
- **Variante B (ein Ordner, ohne git):** auf der Repo-Seite grüner **„Code → Download ZIP“** → entpacken → der Ordner `Shader-2-main` IST das fertige Pack (`pack.mcmeta` + `assets/` an der Wurzel) → als Ordner nach `.minecraft/resourcepacks/` verschieben → aktivieren → F3+T. (Mit git: `git clone https://github.com/noahtheis13-sudo/Shader-2.git`.)
- `pack.mcmeta`: `pack_format 97`, `min_format 34`, `max_format 97`, `supported_formats 34–97` (alles **Ints** — die bare Zahl 97 deckt 26.3s Format 97.1 ab; Arrays wie `[97,1]` würden auf 1.20.2–1.21.8 die pack.mcmeta unparsbar machen und das Pack komplett ausblenden!) → auf **26.3 ohne Inkompatibel-Warnung**; Bereich deckt 1.21.x–26.2 ab.
- **Fehlerbehebung „wird nicht angezeigt“:** Checkliste in `INSTALL.txt` (Ordner = `resourcepacks` direkt via „Pakete-Ordner öffnen“, Datei endet auf `.zip`, jeder Download vollständig — Byte-Größe gegen `DOWNLOAD.txt` prüfen!, ALLE Teile drin + aktiv, Liste neu geladen via F3+T, Java Edition).

## Items (4K)
- **194 Items** als **1024×1024**-Sprites (+ `_n`/`_s`): alle 6 Werkzeug-/Rüstungs-Tiers (Holz/Stein/Eisen/Gold/Diamant/Netherite × Schwert/Spitzhacke/Axt/Schaufel/Hoe + Helm/Rüstung/Hose/Stiefel), Materialien (Erze, Ingots, Edelsteine, Redstone, Stäbe, Federn, Knochen …), Food (Apfel, Goldapfel, Brot, Steak, Keks …), Fernkampf/Misc (Bogen, Pfeil, Eimer, Schneeball, Enderauge …)
- prozedural gezeichnet + 45°-Vanilla-Diagonale, generiert mit `make_items.py`
- Item-Modelle nicht nötig: Vanilla referenziert ohnehin `item/<name>`

## Mobs / Entities (4K)
- **31 Mobs** als 4K (**1024×512** bzw. **1024×1024**; Vanilla 64×32 → 256×128 …) unter `textures/entity/` (flach + Gruppen-Unterordner, doppelt schadet nicht):
  Pig, Cow, Sheep, Chicken, Creeper, Zombie, Husk, Drowned, Skeleton, Stray, Wither-Skeleton, Spider, Cave-Spider, Enderman, Endermite, Silverfish, Slime, Magma-Cube, Blaze, Ghast, Witch, Villager, Wolf, Ocelot, Cat, Parrot, Bee, Bat, Phantom, Guardian, Wither
- Strategie: Grundfarbe + Noise auf der ganzen Sheet (UV-sicher), Gesicht in die Vanilla-Kopf-Front-Region — `make_entities.py`

## HUD (Herzen / Rüstung / Essen / Hotbar) — 4K, nur 1.20.2+
- `textures/gui/sprites/hud/heart/*.png` — **alle Herz-Varianten** als **144×144** (16× HD; Vanilla 9×9):
  normal/hardcore/vergiftet/withered/gefroren/absorbierend/vehicle × voll/halb/container × blinken
- `sprites/hud/armor_{empty,half,full}(_hunger).png`, `sprites/hud/food_{empty,half,full}(_hunger).png` — 144×144
- Bonus: `hotbar.png` (2912×352), `hotbar_selection.png` (384×384), `experience_bar_{background,progress}.png` (2912×80), `crosshair.png` (240×240), `air_bubble*.png` (144×144)
- `make_hud.py`. Hinweis: ≤ 1.20.1 liegt der HUD im `icons.png`-Atlas — dort bleibt er Vanilla.

## Rüstungs-Layer (getragene Rüstung, 4K)
- `textures/models/armor/<material>_layer_1.png` + `_layer_2.png` in **1024×512** (Vanilla 64×32 → 16× HD)
  für leather, chainmail, iron, golden, diamond, netherite — `make_armor.py`

## GUI (Inventar & Truhe, 4K)
- `textures/gui/container/inventory.png` (**1024×1024**) — dunkles Panel + Inset-Slots, Vanilla-Slot-Layout beibehalten
- `generic_54.png` (Doppeltruhe), `dispenser.png`, `crafting_table.png`, `furnace.png` (mit Flamme/Pfeil), `hopper.png` — alles im selben dunklen Stil
- generiert via `make_gui.py`

## Erweiterungsrunde (`make_more.py`) — viele neue Blöcke, Items, GUIs, Animationen
- **~195 neue Blöcke** (je + `_n`/`_s`): Mineralblöcke (Diamant/Emrald/Gold/Eisen/Lapis/Kohle/Rohmetalle/Redstone/Netherite), Nether-Erze, Ancient Debris, **Glasierte Terracotta ×16**, Prismarine-Familie, **Shulker-Boxen ×17**, 5 Korallenblöcke, Maschinen (Ofen/Hochofen/Smoker/Dispenser/Dropper/Observer/Piston/Hopper/Verzauberungstisch/Beacon/Amboss/Kessel/Braustand/Lectern/Kartographie/Fletching/Schmiedetisch/Schleifstein/Webstuhl/Steinmetz/Campfire), Redstone (Redstone-Block, Torches, Hebel, Repeater, Komparator, alle Schienen), End-Portal-Rahmen, Zielblock, Drachenei, Spawner, Honigblock, Leitern, Cobweb, Chiseled-*, Resin/Sulfur/Cinnabar (26.x), uvm.
- **+41 animierte Streifen:** Ofen-Fronten „an“ glühen animiert (`furnace_front_on`, `blast_furnace_front_on`, `smoker_front_on`), Campfire-Fire/Log, **Redstone-Dust** (line0/line1/overlay/dot pulsiert), und **30 swayende Pflanzen/Blumen** (Löwenzahn, Mohn, Tulpen, Gräser, Farne, …) als 8-Frame-Wind-Sway in 4K.
- **~86 neue Items** (+ `_n`/`_s`): Rohmetalle, Nuggets, Glowstone Dust, Zucker, Weizen, Samen, Kupfer-Werkzeuge/Rüstung/Speer, alle Speere (Holz→Netherite), Schere, Spyglass, Bürste, 16 Farbstoffe uvm.
- **17 neue GUI-Screens** (4K, dunkles Panel wie Inventar): Verzauberung, Amboss, Beacon, Braustand, Villager-Handel, Shulker-Box, Blast Furnace, Smoker, Kartographie, Schleifstein, Webstuhl, Steinmetz, Crafter, Gamemode-Switcher, Pferd, Nautilus.
- Alles prozedural via `make_more.py` (seeded); neue Priority-Namen automatisch in `priority-4k.txt`.

## Voll-Abdeckung (`make_all.py` + `validate_pack.py`)
- **Jeder Vanilla-26.3-Block und jede Vanilla-GUI-Datei ist abgedeckt** (Quelle: offizieller 26.3-Asset-Mirror). Fehlende Blöcke wurden aus der Vanilla-Textur ×16 auf **HD 256²** hochskaliert (+ Detail-Noise + `_n`/`_s`); Vanilla-Animations-Streifen bleiben als HD-Streifen animiert (mcmeta übernommen). Fehlende GUI/Sprite-Dateien ×4.
- **Validierung ohne Fehler:** `python3 validate_pack.py` prüft ALLE PNGs (Signatur/Göße), alle 128 mcmeta (valides JSON + saubere Streifen-Geometrie), alle JSONs, **Voll-Abdeckung gegen Vanilla 26.3**, Auflösungs-Regeln (priority-4k.txt → 1024, sonst 256; Streifen 256/1024) und die Zips (integer, pack.mcmeta drin, alle Dateien abgedeckt, mcmeta nie ohne PNG). Ergebnis: **ALL CHECKS PASSED**.

## PvP-„Low“-Features (Low Fire / Low Totem + Totem-Pop / Low Mace / Low Shield)
- **Low Fire:** `fire_0`/`fire_1` (neu auch `soul_fire_0`/`soul_fire_1`) sind animierte 4K-Streifen, bei denen die Flammen nur die **unteren ~55 %** des Frames füllen (oben transparent) — gilt für Block-Feuer UND den „brennt“-Bildschirm-Overlay. Soul Fire in Cyan, ebenfalls low.
- **Low Totem:** `models/item/totem_of_undying.json` skaliert das Totem-Icon im Inventar/Hotbar auf 72 %.
- **Totem-Pop klein:** `particles/totem_of_undying.json` zeigt auf eigene `particle/totem_pop_0..7.png` (kleiner gold-grüner Funke, 256²) — der Endstab-Partikel (vanilla `glitter_*`) bleibt unangetastet.
- **Low Mace:** neue 4K-Textur `item/mace.png` (+ `_n`/`_s`, in `priority-4k.txt`) + `models/item/mace.json` mit kleinerem GUI-/Hand-Display (Parent bleibt `item/handheld_mace`, Animationen bleiben erhalten).
- **Low Shield:** `models/item/shield.json` + `shield_blocking.json` — Vanilla-Display übernommen, aber **Erste-Person tiefer und kleiner** (weniger Sicht-blockade beim Blocken). Schild-Textur war bereits 4K.
- Erzeugt mit `make_pvp_low.py` (Low Fire/Soul Fire in `make_animations.py` via `low_h`).

## Auflösungs-Stufen: 4K für die Meistbenutzten, HD (256²) für den Rest
- **4K (1024×1024):** alle Texturen, deren Name in **`priority-4k.txt`** steht (Stein/Erde, alle Erze, Holz, Wolle/Terracotta/Beton/Glas-Farben, Quarz, Lichtquellen, wichtigste Items wie Werkzeuge/Rüstungen/Essen/Rohstoffe) — plus **alle Animationen** (Streifen bleiben immer 4K) und Entities/GUI/HUD/Rüstung.
- **HD (256×256):** der Rest in `block/`/`item/` (z. B. TNT, Composter, Spawn-Eggs, Boote, Musik-Discs, seltene Deko-Blöcke) — Spart ~37 MB und VRAM, sieht bei den seltenen Sachen niemand.
- Umschalten selbst gemacht mit dem Rust-Generator: `./generator/target/release/vibe-gen hd assets priority-4k.txt` (Runter auf HD) bzw. `... 4k assets` (wieder hoch — animierte Streifen werden dabei automatisch übersprungen). Namen in `priority-4k.txt` einfach ergänzen/löschen, um die Stufe zu wechseln.

## Animationen (alles außer Entities — `textures/entity/` bleibt unangetastet)
Animiert über vertikale Frame-Streifen (`X.png` = N Frames à 1024²/256² übereinander) + `X.png.mcmeta` (`{"animation":{"frametime":N,"interpolate":true}}`). Erzeugt mit `make_animations.py` (seeded, reproduzierbar). **55 animierte Texturen + 229 nummerierte Partikel-Frames:**
- **Flüssigkeiten:** `water_still`/`water_flow` (8 Frames, kachelbares Noise scrollt nahtlos, helle Kaustiken), `lava_still`/`lava_flow` (10 Frames, dunkle Kruste + glühende Adern, pulsierend)
- **Feuer & Portal:** `fire_0`/`fire_1` (16 Frames Flimmern), `nether_portal` (12 Frames lila Swirl)
- **Glüh-/Puls-Blöcke:** glowstone, sea_lantern (neu), shroomlight, soul_lantern, alle 3 Froglights, jack_o_lantern (Flicker), redstone_lamp_on (neu; `redstone_lamp` statisch dazu), magma_block (Risse glühen additiv), crying_obsidian (lila Tropfen pulsieren), ganze Amethyst-Familie (Twinkle-Sparkle)
- **Pflanzen-Sway:** kelp, kelp_plant, seagrass, tall_seagrass_bottom/top (8 Frames, Wellenbewegung, `interpolate`)
- **Partikel (textures/particle/):** Einzel-Streifen+mcmeta für flame, soul_fire_flame, copper_fire_flame, lava, bubble, bubble_white, flash, glow, heart, note, vibration, enchanted_hit, critical_hit, damage, angry, infested, firefly, nautilus, shriek, raid_omen, trial_omen, ominous_spawning, vault_connection, sulfur_cube_goo, drip_fall/hang/land; nummerierte Vanilla-Frames (vom Spiel per JSON animiert) als eigene 4K-Frames: explosion_0–15, big_smoke_0–11, cherry, leaf, pale_oak, poplars, sculk_*, geyser_*, noxious_gas, sonic_boom, spark, spell, splash, sweep, effect, generic, gust, glitter, goldheart, bubble_pop, trial_spawner_detection*
- **Items in der Hand/GUI animiert:** `ender_pearl` (8 Frames, drehender grün-lila Swirl in der Perle) und `wind_charge` (12 Frames, rotierender Windwirbel) als 4K-Streifen + mcmeta — animiert in Hotbar, Inventar UND in der Hand (Vanilla-`item/generated` rendert den aktuellen Frame). Beide in `priority-4k.txt` (4K).
- Der Rust-Generator `vibe-gen` **überspringt animierte Streifen automatisch** (erkennt `.png.mcmeta`), damit ein erneuter 4K-Lauf die Animationen nicht zerstört.

## Tech
- Texturen: 1024×1024 RGBA PNG. Prozedurale Rezepte (Value-Noise/fBm, Risse, Adern, Ziegelmuster, Jahresringe, Erz-Adern) + eingebackenes Bevel (Lichtkante oben/links, Schattenkante unten/rechts), Basis bei 256×256 gezeichnet und dann per Rust-Generator (Lanczos3 ×4 + Detail-Noise) auf 4K gebracht.
- Normal-Maps per Sobel aus der Höhenkarte, Specular-Maps (Erze/glänzend heller).
- Modelle: 31 Elemente pro Würfel (1 innerer Kern + 6 Flächen × (4 Rahmenbalken + 1 zurückgesetzte Platte)), komplett innerhalb 0..16 → kein Z-Fighting mit Nachbarblöcken; `cullface` bleibt gesetzt, angrenzende feste Blöcke verdecken die Seitenflächen korrekt.
- Pack-Größe: ~5600 Dateien in assets/ (~477 MB — atlas-optimiert!): **alle** Vanilla-Blöcke abgedeckt (Top-60 in 4K, 280 in 2K, Rest HD 256²), alle GUI-Dateien, 745 Items (bis 4K), 128 Animations-Streifen + mcmeta (256² breit), 229+ Partikel-Frames, Mobs/Armor/HUD (4K). `_n`/`_s` liegen per `atlases/blocks.json`/`items.json` NICHT im Farbatlas → blocks-Atlas ~214M px < 268M Limit → **lädt zuverlässig fertig**. Fertige Zips: **`Vibe4K-Teil1.zip` … `Vibe4K-TeilN.zip`** (je ~15 MB, ALLE aktivieren — Links/Mirror-Hosts/Prüfsummen in `DOWNLOAD.txt`/`SHA256SUMS.txt`) — oder das ganze Repo als ein Pack (siehe Installation).
