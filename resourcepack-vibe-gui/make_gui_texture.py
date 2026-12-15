import math
import struct
import zlib

W = H = 256
img = [[(0, 0, 0, 0) for _ in range(W)] for _ in range(H)]


def px(x, y, c):
    if 0 <= x < W and 0 <= y < H:
        img[y][x] = c


def rect(x0, y0, x1, y1, c):
    for y in range(y0, y1):
        for x in range(x0, x1):
            px(x, y, c)


def rrect(x0, y0, x1, y1, r, c):
    for y in range(y0, y1):
        for x in range(x0, x1):
            dx = max(x0 + r - x, 0, x - (x1 - r - 1))
            dy = max(y0 + r - y, 0, y - (y1 - r - 1))
            if dx * dx + dy * dy <= r * r:
                px(x, y, c)


def slot(x, y, s=18):
    # inset slot: dark fill, bright top/left edge, dark bottom/right edge
    rect(x, y, x + s, y + s, (10, 11, 18, 255))
    for i in range(s):
        px(x + i, y, (70, 76, 100, 255))
        px(x, y + i, (70, 76, 100, 255))
        px(x + i, y + s - 1, (0, 0, 0, 255))
        px(x + s - 1, y + i, (0, 0, 0, 255))


# --- panel 176x166 (vanilla inventory.png layout) ---
rrect(0, 0, 176, 166, 5, (24, 27, 40, 235))
# subtle vertical gradient overlay
for y in range(0, 166):
    a = 235 - int(30 * y / 166.0)
    for x in range(0, 176):
        r, g, b, _ = img[y][x]
        if (r, g, b, 235 - int(30 * y / 166.0)) != (0, 0, 0, 0):
            img[y][x] = (r, g, b, a)
# border glow
for i in range(176):
    px(i, 0, (96, 110, 160, 255))
    px(i, 165, (10, 12, 20, 255))
for j in range(166):
    px(0, j, (96, 110, 160, 255))
    px(175, j, (10, 12, 20, 255))

# --- player preview area (8,8)-(43,79) ---
rrect(8, 8, 44, 80, 3, (16, 18, 28, 255))
for i in range(8, 44):
    px(i, 8, (60, 68, 95, 255))
for j in range(8, 80):
    px(8, j, (60, 68, 95, 255))

# --- crafting 2x2 grid at (79,17) + arrow + result slot ---
for j in range(2):
    for i in range(2):
        slot(79 + 18 * i, 17 + 18 * j)
# arrow (135,26)-(151,32)
for i in range(14):
    px(135 + i, 28, (120, 128, 150, 255))
    px(135 + i, 29, (120, 128, 150, 255))
    if i > 9:
        px(135 + i, 27, (120, 128, 150, 255))
        px(135 + i, 30, (120, 128, 150, 255))
# result slot bigger (152,25) 26x26
slot(152, 25, 26)

# --- main inventory 9x3 at (7,83) ---
for j in range(3):
    for i in range(9):
        slot(7 + 18 * i, 83 + 18 * j)

# --- hotbar 9x1 at (7,141) ---
for i in range(9):
    slot(7 + 18 * i, 141)


def chunk(tag, data):
    c = struct.pack(">I", len(data)) + tag + data
    c += struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)
    return c


raw = bytearray()
for y in range(H):
    raw.append(0)
    for x in range(W):
        raw.extend(bytes(img[y][x]))

ihdr = struct.pack(">IIBBBBB", W, H, 8, 6, 0, 0, 0)  # RGBA
png = (
    b"\x89PNG\r\n\x1a\n"
    + chunk(b"IHDR", ihdr)
    + chunk(b"IDAT", zlib.compress(bytes(raw), 9))
    + chunk(b"IEND", b"")
)

out = "/workspace/vibe-shaderpack/resourcepack-vibe-gui/assets/minecraft/textures/gui/container/inventory.png"
import os
os.makedirs(os.path.dirname(out), exist_ok=True)
with open(out, "wb") as f:
    f.write(png)
print("written", out, len(png), "bytes")
