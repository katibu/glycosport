#!/usr/bin/env python3
"""Renders docs/img/relleu.webp: the guide's map field, Pumori and the Khumbu, as a shaded relief
with elevation tints (moraine browns to snow, light from the north-west), from the same elevation
grid the contour lines are drawn from (store/tools/topo.py), so both line up. Run from the repository root."""
import math, pathlib, struct, subprocess, zlib, importlib.util

ROOT = pathlib.Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location("topo", ROOT / "store/tools/topo.py")
topo = importlib.util.module_from_spec(spec); spec.loader.exec_module(topo)

W, H = 2400, 1350
CELL = topo.SHEET_KM * 1000 / W          # metres per pixel
# metres -> colour: moraine and scree browns, glacier greys, snow white at the top
TINTS = [(5000, (176, 160, 132)), (5300, (196, 182, 154)), (5600, (214, 206, 186)), (5900, (226, 228, 222)),
         (6400, (236, 240, 240)), (7000, (245, 247, 247)), (8700, (252, 252, 252))]

def tint(e):
    for (a, ca), (b, cb) in zip(TINTS, TINTS[1:]):
        if e <= b:
            t = max(0.0, (e - a) / (b - a))
            return [ca[i] + (cb[i] - ca[i]) * t for i in range(3)]
    return list(TINTS[-1][1])

h = [[topo.height(x / W, y / W) for x in range(W + 1)] for y in range(H + 1)]
az, alt = math.radians(315), math.radians(40)   # light from the north-west, as on printed maps
L = (math.sin(az) * math.cos(alt), -math.cos(az) * math.cos(alt), math.sin(alt))
rows = []
for y in range(H):
    row = bytearray([0])
    for x in range(W):
        dzdx = (h[y][x + 1] - h[y][x]) / CELL; dzdy = (h[y + 1][x] - h[y][x]) / CELL
        n = math.sqrt(dzdx * dzdx + dzdy * dzdy + 1)
        shade = max(0.0, (-dzdx * L[0] - dzdy * L[1] + L[2]) / n)
        k = .45 + .68 * shade   # multiply the tint by the hillshade, never down to black
        row += bytes(max(0, min(255, int(c * k))) for c in tint(h[y][x]))
    rows.append(bytes(row))
png = b"\x89PNG\r\n\x1a\n"
def chunk(t, d): return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xffffffff)
png += chunk(b"IHDR", struct.pack(">IIBBBBB", W, H, 8, 2, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(b"".join(rows), 9)) + chunk(b"IEND", b"")
tmp = ROOT / "docs/img/relleu.png"; tmp.write_bytes(png)
subprocess.run(["cwebp", "-quiet", "-q", "78", str(tmp), "-o", str(ROOT / "docs/img/relleu.webp")], check=True)
tmp.unlink()
print(ROOT / "docs/img/relleu.webp")
