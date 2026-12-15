# Vibe Shaderpack

Ein Post-Processing-Shaderpack für Minecraft mit **Hybrid Path Tracing**: Screen-Space-
Raymarching (GI + AO aus dem Depth-Buffer) plus **temporale Akkumulation** über Frames.
Die vanilla Beleuchtung bleibt erhalten — das Pack hängt sich nur in die Composite-Pipeline ein.

Unterstützt **Iris** (MC 1.17+, GLSL 150) und als Legacy-Variante **OptiFine ≤ 1.16.5**
(GLSL 120).

## Features

- **Path Tracing (hybrid)**: pro Pixel 4 Strahlen in die Hemisphäre um die Normale,
  Screen-Space-Marching gegen `depthtex0`; Treffer liefern One-Bounce-GI aus `colortex0`,
  Fehlschüsse eine Sky-Ambient. Akkumulation über bis zu 16 Frames (`1/frameCounter`)
  mit 3×3-Neighborhood-Clamp gegen Ghosting. Ergebnis liegt in `colortex4/5/6` (RGBA16F,
  `colortex5Clear=false` für die History).
- **SSAO** aus den gleichen Strahlen (nähere Treffer = mehr Okklusion)
- **Wasser-Reflexionen (SSR)**: gespiegelter Strahl pro Pixel (Reichweite 24 Blöcke),
  Schlick-Fresnel an allen Oberflächen + Wasser-Boost (Heuristik: nach oben zeigende
  Normale + blauer Farbton → Fresnel min. 0.45). Reflexion landet im akkumulierten
  Indirect-Buffer und konvergiert mit dem GI (Slider `Reflections`)
- **Bloom**: Helligkeitsschwelle + zwei Iterationen separabler 9-Tap-Gauß-Weichzeichnung.
  Emissive-Verstärkung: neben reiner Helligkeit werden **warme** Signaturen (Fackeln,
  Lava, Glut) und **kühle/blaue** Signaturen (Endkristalle, Seelaternen) extra in den
  Bloom aufgenommen
- **Sparkle/Twinkle**: funkelnde, leicht pulsierende Highlights auf den hellsten Pixeln
  (Endkristalle, Fackelflammen, Glowstone) — Slider `Sparkle`
- **Lichtblock-Effekte**: helle/emissive Pixel (Fackeln, Lampen, Seelaternen, Glowstone,
  Redstone-Lampen …) bekommen im Bright-Pass einen **farbigen Glow nach Hue**
  (warm-orange Fackel/Feuer, kühl-blau Seelaterne, magenta Redstone/End, grün, neutral-warm Glowstone)
  + **Flackern** bei warmen Lichtquellen (nur der Glow flackert, nie das Basisbild — Bloom macht daraus den Halo).
  Slider `Lichtblock-Effekte`, `Licht-Glow-Stärke`, `Flackern` (VIBE → WORLD)
- **Schönere Schatten**: statt flacher AO-Multiplikation eine **steilere AO-Kurve** (tiefere, konturierte
  Schatten) + **kühler blau-lila Ambient-Tint** + leicht angehobener Schwarzwert (nie tiefschwarz).
  Slider `Schönere Schatten`, `Schatten-Tiefe` (VIBE → WORLD)
- **ACES-Tonemapping**, Color-Grading (Exposure, Saturation, Contrast, Vignette), Dithering
- **Fullbright**: Gamma-Lift hebt Schatten/Nächte stark an; AO wird dabei automatisch
  abgeschaltet (Slider `Fullbright`, 0/1)
- **No Lava Fog**: erkennt Lava (via `isEyeInWater == 2` bzw. Fog-Farb-Signatur) und
  rechnet den orangenen Nebel per Depth zurück (`(color - fogColor*f)/(1-f)`), direkt im
  ersten Pass, damit Bloom/RT auf dem entfogten Bild arbeiten (Slider `No Lava Fog`, default an)
- **Volumetrische Wolken (2.5D)**: eigene Wolkenschicht im ersten Pass — Ray/Plane-Schnitt
  auf die Wolkebene (`CLOUD_H`: 192 Iris/1.18+, 128 Legacy), prozedurales FBM-Rauschen mit
  Wind, Selbstschattierung Richtung Sonne + warmem Glow. Ersetzt die flachen Vanilla-Wolken
  (Erkennung über Depth-Abstand zur Wolkebene). Slider `Clouds`, `Cloud Density` (VIBE → WORLD)
- **Neuer Sonne-Mond-Cyclus**: eigene geneigte Umlaufbahnen aus `worldTime` (Phasen-Mapping
  bleibt mit der Vanilla-Beleuchtung synchron: 0 = Aufgang, 6000 = Mittag, 12000 = Untergang).
  Große Sonne mit Höhen-Farbverlauf (orange → weiß), Korona + warmem Horizont-Glow bei
  Auf-/Untergang; Mond auf eigener Bahn mit **8-Tage-Phasen** (`worldDay`: Sichel → Vollmond)
- **Eigenener Himmel (Overworld + End)**: Sky-Pixel (`depth = far`) bekommen einen
  prozeduralen Hintergrund — Overworld: 3-Stufen-Tag/Nacht-Verlauf, **Sonnenuntergangs-Band**
  um die Sonnen-Azimut, funkelnde Sterne + Milchstraße nachts, Sonne/Mond aus dem eigenen
  Cyclus; End (dunkle lila `fogColor`-Signatur): dichtes funkelndes Sternenfeld + zweilagiger
  lila/blauer Nebel. Vanilla-Himmel wird ersetzt, Wolken liegen darüber.
  Slider `Hintergrund` (VIBE → WORLD)
- **Neue Portal-Designs**: Nether-Portal (lila Signatur) bekommt animated Swirl-Remap +
  Magenta-Boost + Sparkles; End-Portal (dunkel/cyan) bekommt animated Teal-Energie mit Pulse.
  Läuft vor dem Bloom, damit Portale leuchten. Erkennung ist bildbasiert (Farb-Signatur),
  Slider `Portals` (VIBE → WORLD)
- **Richtiger Fog**: Vanilla-Nebel wird per Depth/`fogStart`/`fogEnd` rausgerechnet und ein
  sauberer **exp2-Fog** mit `fogColor` neu aufgetragen (Overworld + End; Nether/Lava haben
  eigene Fog). Slider `Richtiger Fog` (VIBE → WORLD)
- **Eigenener Nether-Nebel**: Nether wird an roter `fogColor`-Signatur erkannt (und in Lava
  ignoriert); Vanilla-Nebel wird per Depth zurückgerechnet und ein **blutroter Custom-Fog**
  mit Farbverlauf + animated glühenden Embers aufgetragen. Sky/Wolken-Himmel werden im Nether
  automatisch deaktiviert. Slider `Nether Fog` (VIBE → WORLD)
- **Lava-Dampf im Nether**: Lava-Pixel (orange Signatur) nur wenn `inNether`; 6px-Hochschauen
  in Screen-Space, damit Dampf über der Oberfläche steht; animated FBM-Dampf, der nach oben
  driftet, warm-grau + orange Glühen. Slider `Lava Dampf` (VIBE → WORLD)
- **Pflanzen-Wind**: grüne Pixel (Gras, Blumen, Blätter) bekommen einen zeitlich
  oszillierenden Screen-Space-X-Offset mit Windböen (zwei überlagerte Sinus-Frequenzen) —
  2D-Sway-Illusion. Slider `Pflanzen bewegen (Wind)`, `Windstärke` (VIBE → WORLD)
- **Outlines (Blöcke & Items)**: Kanten-Erkennung im Final-Pass über Depth-Sprünge +
  Normalen-Knicke (4-Nachbarn-Sampling) — zeichnet dunkle Outlines um alle Blöcke/Items im
  Bild (gehaltene Items inklusive; Inventar-HUD/Sky bleiben außen vor). Slider `Outlines`,
  `Outline Stärke` (VIBE → COLOR)
- **Potion-Effekte als Screen-Overlays** (Player-State-Uniforms): `isHurt` → pulsierende rote
  Vignette, `isOnFire` → flackernder orange Rand, `isWet` → bläulicher Tint; **`isInvisible`
  → Outlines werden weiß und 1.5× stärker** (Entity-Kanten via Depth, die unsichtbare Entities
  trotzdem in den Depth-Buffer schreiben). Slider `Potion-Effekte` (VIBE → WORLD)
- **In-Game-Slider**: Bloom, Grading, Sparkle, Outlines, Path Tracing (an/aus, GI-Stärke, AO-Stärke,
  Reflections), Fullbright, No Lava Fog, Clouds, Cloud Density, Hintergrund, Portals,
  Nether Fog, Lava Dampf, Wind (VIBE → WORLD)

## Pipeline

| Pass | Aufgabe | RT-Ausgabe |
|---|---|---|
| `composite` | Lava-Fog entfernen (falls aktiv), Szene durchreichen, Bright-Pass → `colortex1` | — |
| `composite1–4` | Bloom-Blur (H/V, 2 Iterationen), Ping-Pong `colortex1`↔`colortex2` | — |
| `composite5` | **Raymarch-Pass**: GI + SSR-Reflexion + AO → `colortex4`, Szene → `colortex0` | `colortex4 = (gi+refl, ao)` |
| `composite6` | **Akkumulation** mit History `colortex5` + 3×3-Clamp → `colortex6` | `colortex6 = acc` |
| `composite7` | History speichern: `colortex6` → `colortex5` (nächstes Frame) | `colortex5` |
| `composite8` | Final: Bloom + GI addieren, ACES, Grading, AO, Vignette, Dither | — |

Iris-Variante (GLSL 150): `shaders/program/composite{,1..8}.{json,vsh,fsh}`
Legacy OptiFine (GLSL 120): `shaders/composite{,1..8}.{vsh,fsh}`
Gemeinsame Helfer: `shaders/lib/common.glsl` (GLSL 150 nutzt `#define texture2D texture`).

## Installation (Iris / OptiFine)

**Wichtig:** `shaders/` muss an der **Wurzel** des Shaderpacks liegen. Der „Download ZIP"-Button
von GitHub packt alles in einen Extra-Ordner (`Shader-2-main/`) — das erkennt Minecraft/Iris **nicht**.

1. [Iris Shaders](https://irisshaders.dev/) installieren (Fabric/Quilt/NeoForge) — oder OptiFine ≤ 1.16.5.
2. **Einfachste Variante:** oben im Repo die fertige **`vibe-shaderpack.zip`** anklicken und als Raw-Datei
   herunterladen (`shaders/` liegt an der Zip-Wurzel) → zip **unverändert** nach `.minecraft/shaderpacks/` verschieben.
   **Alternative:** „Code → Download ZIP" entpacken → den inneren Ordner (`Shader-2-main`) nach
   `.minecraft/shaderpacks/` legen (Ordner-Form geht auch) und z. B. in `VibeShaderpack` umbenennen.
   Niemals doppelt entpacken — `shaderpacks/X/X/shaders` wird nicht erkannt.
3. Im Spiel: **Optionen → Video-Einstellungen → Shader Packs → „Vibe Shaderpack"** auswählen (Apply/Done).
4. Anpassen: **Shaderpack-Einstellungen** → Profil-Button oben links (Sehr niedrig … Ultra) oder einzeln
   unter **VIBE → BLOOM / COLOR / RAYTRACE / WORLD / FX** (47 Slider).

### Troubleshooting („lädt nicht")
- Pack erscheint **nicht in der Liste** → falscher Ordner (`shaderpacks/`, nicht `mods/` oder `resourcepacks/`)
  oder Zip-Struktur falsch (siehe oben: `shaders/` an der Wurzel).
- Pack erscheint, aber **Fehler beim Auswählen** → Iris schreibt die Shader-Fehler nach `logs/latest.log`
  (bzw. `logs/debug.log`) — die Fehlerzeilen bitte schicken, dann wird gefixt.
- Iris nutzt `shaders/program/` (GLSL 150 + JSON), Legacy-OptiFine ≤ 1.16.5 die GLSL-120-Dateien direkt in `shaders/`.

## Presets (Profile): Very Low bis Ultra

Sechs fertige Presets liegen in `shaders/shaders.properties` (`profile.*`). Im Spiel:
**Shaderpack-Einstellungen** → oben links der **Profil-Button** (zeigt z. B. „Mittel").
Jedes Preset setzt **alle 47 Slider** — es bleiben nie alte Werte hängen; eigene
Anpassungen danach zeigen „Custom" an. Beschriftungen kommen aus `shaders/lang/de_de.lang`
und `en_us.lang`.

| Preset | Idee |
| --- | --- |
| **Sehr niedrig (VERY_LOW)** | läuft auf jedem PC: Path Tracing, Godrays, Wolken, 3D-Blöcke **aus**, alle Stärken reduziert |
| **Niedrig (LOW)** | leichtgewichtig: RT & Godrays aus, dezente Effekte |
| **Mittel (MEDIUM)** | = die mitgelieferten Standardwerte (Default beim ersten Start) |
| **Hoch (HIGH)** | stärkere GI/Reflektionen/Godrays, DoF an |
| **Sehr hoch (VERYHIGH)** | max. Qualität, starke GPU nötig |
| **Ultra (ULTRA)** | alles auf Maximum — High-End-PC / Screenshots |

Hinweis: Die Presets schalten nur Slider — die 9 Pipeline-Pässe (`composite` … `composite8`)
laufen immer (die teuren Rechnungen werden intern per Slider abgewählt), damit die
Buffer-Kette nie bricht.

## Hinweise

- Path Tracing ist screen-space: Verdecktes bleibt dunkel, die Reichweite ist auf
  `MAX_DIST = 8` Blöcke begrenzt (`composite5.fsh`), Strahlen/Schritte als `const`
  änderbar (`RAYS`, `STEPS`).
- Normalen werden aus `colortex3`/`gnormal` gelesen (view-space, `*2-1` mit Fallback auf
  Raw-Encoding). Sky-Pixel (Depth = far) bekommen kein GI.
- Erstes Frame nach Laden/Teleport kann leicht rauschen — konvergiert nach ≤16 Frames.

- **Enchant-Aura am Item**: erkennt den lila Enchant-Glint des gehaltenen Items
  (unterer Screen-Bereich) und malt eine **Element-Aura + driftende Funken** ums Item.
  Element per Slider wählbar: 0=Wind (z. B. Windbrust-Mace), 1=Feuer, 2=Eis, 3=Void, 4=Gold —
  if/else-Kette, dadurch immer nur **eine** Aura, nie überschneidend.
  **Limitation**: Shader sehen keine Enchantment-IDs (kein solches Uniform — verifiziert),
  daher kann nicht automatisch pro Enchantment unterschieden werden; pro-Enchant-Looks
  bräuchten ein Mod. Slider `Enchant-Aura`, `Enchant-Element`, `Enchant Stärke` (VIBE → FX)
- **Enderdrachen-Look** (einzigartig, nur im End): dunkle Entity-Pixel (der schwarze
  Drache gegen den End-Sky) bekommen per Kanten-Erkennung ein **pulsierendes Magenta-Glow**
  + lila Rim-Light. Slider `Enderdrachen-Look`, `Drachen-Glühen` (VIBE → WORLD)
- **Boss-Aura (Drachen-Look)**: Bossbars selbst sind HUD und laufen nicht durch die
  Shader-Pipeline (kann kein Pack umstylen). Stattdessen malt der Final-Pass im **End**
  (per `fogColor`-Signatur erkannt) oben mittig eine animierte **Magenta/Pink-Leiste**
  im Vanilla-Drachen-Bossbar-Stil + lila Aura am Bildrand. Slider `Boss-Aura` (VIBE → WORLD)

## Was ein „bestes" Shaderpack ausmacht — und was dieses Pack davon liefert

Top-Packs bestehen aus: echten **Sonnen-Schatten** (braucht Shadow-Pass/GBuffers),
**GI**, **Volumetrics**, Temporal-Stabilität (Akkumulation), Performance-Budget und
Konfigurierbarkeit. Dieses Pack ist Composite-only (kein GBuffer-Eingriff → maximale
Mod-Kompatibilität) und liefert davon: akkumuliertes **Hybrid-GI + SSR + SSAO**,
**Godrays** (volumetrische Lichtschächte per Screen-Space-March zur Sonne → `colortex7`),
**DoF** (tiefenbasiertes CoC + 8-Tap-Poisson), **Chromatic Aberration + Lens Distortion**,
Bloom, ACES, eigener Himmel/Sonne-Mond-Cyclus, Wolken, Nether-Fog/Dampf, Portale, Wind,
Outlines, Potion-FX. Echte Schatten/emissive GI wären der nächste Schritt via GBuffers.

Slider **VIBE → FX**: `Godrays` + Stärke, `Focus Blur (DoF)` (default aus, **Auto-Fokus auf
Fadenkreuz**: CoC relativ zur Depth in Bildschirmmitte) + Stärke,
`Chromatic Aberration`, `Lens Distortion`, `Elytra Windspuren` — beim **Sturzflug**
(Kamera steil nach unten geneigt) erscheinen an den Seiten (Flügel-Position) animated
Windstreifen, die nach oben rauschen, skaliert mit der Sturzflug-Stärke. `Blöcke 3D` +
`3D Stärke`: Parallax (Luminanz als Fake-Heightmap, UV-Shift entlang Blickrichtung) +
Sobel-Emboss — Blockflächen wirken plastisch (Sky ausgenommen; echtes POM bräuchte
GBuffer-Höhenmaps).

## Auflösung / „4K"

Ein Shaderpack kann die **Render-Auflösung des Spiels nicht ändern** — dafür 4K-Monitor
nutzen und in Iris/OptiFine „Render Scale"/„Resolution Scale" sowie GUI-Scale einstellen.
Was das Pack für den 4K-Look beiträgt: **CAS/RCAS-Schärfung** im Final-Pass (Unsharp-Mask mit
min/max-Clamp, kantenbewahrend), damit 4K knackscharf aussieht. Slider `4K-Schärfe` +
`Schärfe-Stärke` (VIBE → FX).

## Inventar / GUI

Das Inventar selbst ist **HUD** — Shaderpacks laufen nicht durch den GUI-Pass und können
die Inventar-Oberfläche daher nicht umstylen (ebenso wenig wie Bossbars; siehe dort).
Was das Pack *beeinflusst*, ist der **Hintergrund hinter dem Inventar**: der läuft durch
die komplette Pipeline (inkl. Vanilla-Menü-Blur über dem post-geprozesseden Weltbild).

Für ein schöneres Inventar selbst liegt diesem Repo ein Companion-**Resourcepack** bei:
`resourcepack-vibe-gui/` (pack.mcmeta + prozedural generierte `inventory.png` im
Vanilla-Slot-Layout — dunkles Panel, dezenter Rahmen, eingelassene Slots). zip nach
`.minecraft/resourcepacks/` und aktivieren. (`pack_format` in `pack.mcmeta` an deine
MC-Version anpassen, falls als inkompatibel markiert.)

## Kompatibilität: Minimap & World Map (Xaero's, JourneyMap, VoxelMap, …)

Dieses Pack ist **by construction kompatibel**, weil es ausschließlich Composite-Pässe
(`composite…composite8`) benutzt und **keine** `gbuffers_*`, `shadow*`, `deferred*` oder
`final`-Programme überschreibt:

- Minimap/World-Map rendern im **HUD/GUI-Pass**, der bei Iris/OptiFine gar nicht durch die
  Shader-Pipeline läuft — Tonemapping, Sky, Fog, Bloom etc. greifen dort nicht.
- Gehaltene Karten (Map-Item in der Hand) laufen über `gbuffers_hand` — ebenfalls unberührt.
- Die Programm-JSONs setzen kein `alphaTest` und kein Blending auf GBuffer-Programmen
  (bekannte Iris/Minimap-Störquelle, siehe XaeroLib-Changelog „locking alpha tests“).
- Es gibt keine Programm-Namen, die mit denen von Xaero's World Map kollidieren.

Falls Minimap/World Map trotzdem glitchen, liegt es an der Mod-Seite, nicht am Pack:
- **Xaero's**: XaeroLib/Minimap/World Map aktuell halten (Iris-Kompatibilität wird dort
  laufend gefixt).
- **ImmediatelyFast**: `hud_batching=false`, falls Shader-Einstellungsmenü/Minimap
  unsichtbar rendert.
- **Voxy** ist mit neueren Iris-Versionen inkompatibel (verursacht Shader-Glitches).

## Lizenz

MIT — siehe `LICENSE`.
