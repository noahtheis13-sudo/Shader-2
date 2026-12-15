import math
import struct
import zlib

W = H = 256


def lerp(a, b, t):
    return a + (b - a) * t


def pixel(x, y):
    t = y / (H - 1.0)
    # night-sky gradient: deep blue -> violet
    r = lerp(8, 46, t)
    g = lerp(12, 24, t)
    b = lerp(38, 84, t)

    # stars in the upper 60%
    if y < H * 0.6:
        h = math.sin(x * 12.9898 + y * 78.233) * 43758.5453
        frac = h - math.floor(h)
        if frac > 0.992:
            s = (frac - 0.992) / 0.008
            r += 220 * s
            g += 220 * s
            b += 255 * s

    # glowing sun / moon, upper right
    dx = x - 176
    dy = y - 74
    d = math.sqrt(dx * dx + dy * dy)
    glow = math.exp(-d / 34.0)
    r += 255 * glow * 0.9
    g += 214 * glow * 0.9
    b += 140 * glow * 0.9
    if d < 26:
        k = 1.0 - d / 26.0
        r = lerp(r, 255, k)
        g = lerp(g, 246, k)
        b = lerp(b, 225, k)

    # mountain silhouette at the bottom
    ridge = H - 46 - 22 * math.sin(x * 0.045) - 12 * math.sin(x * 0.11 + 2.0)
    if y > ridge:
        f = min(1.0, (y - ridge) / 18.0)
        r = lerp(r, 4, f)
        g = lerp(g, 6, f)
        b = lerp(b, 16, f)

    return (int(min(255, max(0, r))), int(min(255, max(0, g))), int(min(255, max(0, b))))


def chunk(tag, data):
    c = struct.pack(">I", len(data)) + tag + data
    c += struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)
    return c


raw = bytearray()
for y in range(H):
    raw.append(0)
    for x in range(W):
        raw.extend(bytes(pixel(x, y)))

ihdr = struct.pack(">IIBBBBB", W, H, 8, 2, 0, 0, 0)
png = (
    b"\x89PNG\r\n\x1a\n"
    + chunk(b"IHDR", ihdr)
    + chunk(b"IDAT", zlib.compress(bytes(raw), 9))
    + chunk(b"IEND", b"")
)

with open("/workspace/vibe-shaderpack/pack.png", "wb") as f:
    f.write(png)

print("pack.png written:", len(png), "bytes")
