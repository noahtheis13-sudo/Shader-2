#!/usr/bin/env python3
"""Vibe Texturepack - HD HUD-Sprites (1.20.2+ sprite system).

Vanilla icons 9x9 -> hier 36x36 (4x, wird im Spiel in 9x9 skaliert = schaerfer).
Abgedeckt: ALLE Herz-Varianten (Effekte x hardcore x full/half/container/container_half
x blinking + vehicle), Armor (empty/half/full + hunger), Food (empty/half/full +
hunger), plus Hotbar, Auswahlrahmen, XP-Bar, Fadenkreuz, Luftblasen.
Nur 1.20.2+ (sprites); <=1.20.1 liegt alles im icons.png-Atlas und bleibt Vanilla.
Ueberfluessige Dateinamen sind harmlos (werden nicht referenziert).
"""
import math, os, struct, zlib

ROOT = os.path.dirname(os.path.abspath(__file__))
HUD = os.path.join(ROOT, "assets", "minecraft", "textures", "gui", "sprites", "hud")
os.makedirs(os.path.join(HUD, "heart"), exist_ok=True)

def write_png(path, w, h, rows):
    raw = b"".join(b"\x00" + b"".join(struct.pack("4B", *p) for p in row) for row in rows)
    def chunk(t, d):
        return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xFFFFFFFF)
    data = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
    data += chunk(b"IDAT", zlib.compress(raw, 6)) + chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(data)

def clamp(v):
    return max(0, min(255, int(round(v))))

def shade(c, f, a=None):
    return (clamp(c[0] * f), clamp(c[1] * f), clamp(c[2] * f), clamp(c[3] * f) if a is None else clamp(a))

def canvas(w, h):
    return [[(0, 0, 0, 0)] * w for _ in range(h)]

def px(img, x, y, c):
    if len(c) == 3:
        c = (c[0], c[1], c[2], 255)
    x, y = int(round(x)), int(round(y))
    if 0 <= x < len(img[0]) and 0 <= y < len(img):
        img[y][x] = c

def rect(img, x0, y0, x1, y1, c):
    for y in range(int(y0), int(y1)):
        for x in range(int(x0), int(x1)):
            px(img, x, y, c)

def ellipse(img, cx, cy, rx, ry, c):
    for y in range(int(cy - ry), int(cy + ry) + 1):
        for x in range(int(cx - rx), int(cx + rx) + 1):
            if ((x - cx) / max(rx, 0.1)) ** 2 + ((y - cy) / max(ry, 0.1)) ** 2 <= 1.0:
                px(img, x, y, c)

def poly(img, pts, c):
    ys = [p[1] for p in pts]
    for y in range(int(min(ys)), int(max(ys)) + 1):
        xs = []
        for i in range(len(pts)):
            x0, y0 = pts[i]
            x1, y1 = pts[(i + 1) % len(pts)]
            if (y0 <= y < y1) or (y1 <= y < y0):
                xs.append(x0 + (y - y0) / (y1 - y0) * (x1 - x0))
        xs.sort()
        for i in range(0, len(xs) - 1, 2):
            for x in range(int(xs[i]), int(xs[i + 1]) + 1):
                px(img, x, y, c)

S = 4  # HD scale factor for 9x9 icons
SZ = 9 * S  # 36

def heart_img(fill_c, half=False, outline_only=False):
    """36x36 Herz. half=True -> rechte Haelfte leer (Container-Farbe)."""
    img = canvas(SZ, SZ)
    edge = (38, 40, 48, 255) if outline_only else shade(fill_c, 0.55)
    body = (0, 0, 0, 0) if outline_only else fill_c
    # Herz-Form: 2 Kreise + Dreieck (auf 36er Raster)
    for (cx, cy) in ((12, 12), (24, 12)):
        ellipse(img, cx, cy, 8.5, 8.5, edge)
        ellipse(img, cx, cy, 7, 7, body)
    poly(img, [(4, 14), (32, 14), (18, 32)], edge)
    poly(img, [(6, 15), (30, 15), (18, 30)], body)
    if not outline_only:
        # Glanz
        ellipse(img, 11, 10, 3, 2.4, shade(fill_c, 1.45))
        px(img, 9, 8, shade(fill_c, 1.6))
    if half and not outline_only:
        # rechte Haelfte leeren -> Container-Look
        for y in range(SZ):
            for x in range(SZ // 2, SZ):
                if img[y][x][3] != 0:
                    img[y][x] = (60, 63, 72, 255)
        # Kante mittig
        rect(img, SZ // 2 - 1, 6, SZ // 2 + 1, 31, (30, 32, 38, 255))
    return img

HEART_COLORS = {
    "": (232, 59, 62, 255),            # normal rot
    "hardcore_": (140, 22, 28, 255),    # hardcore dunkelrot
    "poisoned_": (110, 165, 60, 255),
    "withered_": (38, 34, 40, 255),
    "frozen_": (140, 210, 240, 255),
    "absorbing_": (250, 215, 90, 255),
    "vehicle_": (168, 62, 70, 255),
}
BLINK = (242, 244, 248, 255)

n = 0
# alle Kombinationen (Superset; unbenutzte Namen ignoriert das Spiel)
for eff, col in HEART_COLORS.items():
    if eff == "vehicle_":
        continue
    for hc in ("", "hardcore_"):
        for state in ("full", "half", "container", "container_half"):
            for blink in ("", "_blinking"):
                if blink and state.startswith("container"):
                    continue  # vanilla blinkt nur full/half
                name = f"{eff}{hc}{state}{blink}.png"
                c = BLINK if blink else col
                img = heart_img(c, half=(state in ("half", "container_half")),
                                outline_only=state.startswith("container"))
                if blink:
                    img = heart_img(BLINK, half=(state == "half"), outline_only=False)
                write_png(os.path.join(HUD, "heart", name), SZ, SZ, img)
                n += 1
# vehicle (Mount-Herzen)
for state in ("full", "half", "container", "container_half"):
    for blink in ("", "_blinking"):
        if blink and state.startswith("container"):
            continue
        c = BLINK if blink else HEART_COLORS["vehicle_"]
        img = heart_img(c, half=(state in ("half", "container_half")), outline_only=state.startswith("container"))
        write_png(os.path.join(HUD, "heart", f"vehicle_{state}{blink}.png"), SZ, SZ, img)
        n += 1
print(f"hearts: {n} sprites @ {SZ}x{SZ}")

# ---------------- Armor ----------------
def armor_img(state, hunger=False):
    img = canvas(SZ, SZ)
    dark = (52, 55, 64, 255)
    col = (188, 196, 208, 255)
    if hunger:
        col = shade(col, 0.72)
    if state == "empty":
        # Umriss einer Brustplatte
        poly(img, [(8, 8), (28, 8), (28, 26), (8, 26)], dark)
        poly(img, [(11, 11), (25, 11), (25, 23), (11, 23)], (0, 0, 0, 0))
        return img
    body = col if state == "full" else col
    poly(img, [(8, 8), (28, 8), (28, 26), (8, 26)], shade(col, 0.6))
    poly(img, [(10, 10), (26, 10), (26, 24), (10, 24)], body)
    rect(img, 16, 10, 20, 24, shade(col, 0.8))   # mittiger Steg
    ellipse(img, 13, 13, 2, 2, shade(col, 1.4))
    if state == "half":
        for y in range(SZ):
            for x in range(SZ // 2, SZ):
                if img[y][x][3] != 0:
                    img[y][x] = dark
    return img

n = 0
for state in ("empty", "half", "full"):
    for suf in ("", "_hunger"):
        write_png(os.path.join(HUD, f"armor_{state}{suf}.png"), SZ, SZ, armor_img(state, suf == "_hunger"))
        n += 1
print(f"armor: {n} sprites @ {SZ}x{SZ}")

# ---------------- Food ----------------
def food_img(state, hunger=False):
    img = canvas(SZ, SZ)
    dark = (52, 55, 64, 255)
    meat = (150, 88, 52, 255)
    bone = (235, 232, 220, 255)
    if hunger:
        meat = shade(meat, 0.7)
    if state == "empty":
        ellipse(img, 16, 18, 9, 8, dark)
        rect(img, 22, 22, 30, 26, dark)
        return img
    ellipse(img, 15, 17, 10, 9, shade(meat, 0.65))
    ellipse(img, 15, 17, 8, 7, meat)
    ellipse(img, 11, 13, 3, 2.5, shade(meat, 1.35))     # Glanz
    rect(img, 21, 21, 28, 24, bone)                        # Knochen
    ellipse(img, 29, 20, 2.5, 2.5, bone)
    ellipse(img, 29, 25, 2.5, 2.5, bone)
    if state == "half":
        for y in range(SZ):
            for x in range(SZ // 2, SZ):
                if img[y][x][3] != 0:
                    img[y][x] = dark
    return img

n = 0
for state in ("empty", "half", "full"):
    for suf in ("", "_hunger"):
        write_png(os.path.join(HUD, f"food_{state}{suf}.png"), SZ, SZ, food_img(state, suf == "_hunger"))
        n += 1
print(f"food: {n} sprites @ {SZ}x{SZ}")

# ---------------- Hotbar / Auswahl / XP / Fadenkreuz / Luft ----------------
HW, HH = 182 * S, 22 * S     # 728x88
img = canvas(HW, HH)
rect(img, 0, 0, HW, HH, (16, 16, 22, 200))
for i in range(9):
    x0 = (3 + i * 20) * S
    y0 = 3 * S
    rect(img, x0, y0, x0 + 18 * S, y0 + 18 * S, (30, 30, 40, 255))
    rect(img, x0, y0, x0 + 18 * S, y0 + S, (8, 8, 12, 255))
    rect(img, x0, y0, x0 + S, y0 + 18 * S, (8, 8, 12, 255))
    rect(img, x0 + 18 * S - S, y0, x0 + 18 * S, y0 + 18 * S, (70, 70, 84, 255))
    rect(img, x0, y0 + 18 * S - S, x0 + 18 * S, y0 + 18 * S, (70, 70, 84, 255))
write_png(os.path.join(HUD, "hotbar.png"), HW, HH, img)
print(f"hotbar.png @ {HW}x{HH}")

SW = 24 * S  # 96
img = canvas(SW, SW)
b = 2 * S
rect(img, 0, 0, SW, b, (240, 240, 248, 255))
rect(img, 0, SW - b, SW, SW, (240, 240, 248, 255))
rect(img, 0, 0, b, SW, (240, 240, 248, 255))
rect(img, SW - b, 0, SW, SW, (240, 240, 248, 255))
rect(img, b, b, SW - b, SW - b, (240, 240, 248, 40))
write_png(os.path.join(HUD, "hotbar_selection.png"), SW, SW, img)
print(f"hotbar_selection.png @ {SW}x{SW}")

XW, XH = 182 * S, 5 * S      # 728x20
img = canvas(XW, XH)
rect(img, 0, 0, XW, XH, (14, 14, 20, 190))
rect(img, 0, 0, XW, S, (60, 60, 72, 160))
write_png(os.path.join(HUD, "experience_bar_background.png"), XW, XH, img)
img = canvas(XW, XH)
for x in range(XW):
    f = 1.0 if x < XW else 1.0
    for y in range(XH):
        g = 200 + (y / XH) * 40
        px(img, x, y, (110, int(g), 30, 255))
rect(img, 0, 0, XW, S, (190, 255, 120, 255))
write_png(os.path.join(HUD, "experience_bar_progress.png"), XW, XH, img)
print(f"xp bar @ {XW}x{XH}")

CW = 15 * S  # 60
img = canvas(CW, CW)
a = 5 * S; l = 8 * S; t = 2 * S
rect(img, CW // 2 - t // 2, a, CW // 2 + t // 2 + 1, a + l, (245, 245, 250, 255))
rect(img, CW // 2 - t // 2, CW - a - l, CW // 2 + t // 2 + 1, CW - a, (245, 245, 250, 255))
rect(img, a, CW // 2 - t // 2, a + l, CW // 2 + t // 2 + 1, (245, 245, 250, 255))
rect(img, CW - a - l, CW // 2 - t // 2, CW - a, CW // 2 + t // 2 + 1, (245, 245, 250, 255))
write_png(os.path.join(HUD, "crosshair.png"), CW, CW, img)
print(f"crosshair.png @ {CW}x{CW}")

img = canvas(SZ, SZ)
ellipse(img, 18, 18, 13, 13, (120, 200, 245, 255))
ellipse(img, 18, 18, 10, 10, (150, 220, 250, 255))
ellipse(img, 13, 13, 4, 3, (255, 255, 255, 255))
write_png(os.path.join(HUD, "air_bubble.png"), SZ, SZ, img)
img = canvas(SZ, SZ)
ellipse(img, 18, 18, 13, 13, (90, 160, 210, 255))
for i in range(8):
    a2 = i / 8.0 * 2 * math.pi
    px(img, 18 + 11 * math.cos(a2), 18 + 11 * math.sin(a2), (220, 240, 255, 255))
write_png(os.path.join(HUD, "air_bubble_bursting.png"), SZ, SZ, img)
print(f"air bubbles @ {SZ}x{SZ}")
print("DONE")
