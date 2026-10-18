#!/usr/bin/env python3
"""Builds store/tools/pumori-dem.bin, the elevation grid of the guide's map field: Pumori (7161 m)
and the Khumbu around it, from AWS Terrain Tiles (terrarium, zoom 13; SRTM and other public DEMs,
https://registry.opendata.aws/terrain-tiles/). Usage: make-dem.py <folder with t_<x>_<y>.png tiles>
Tiles: https://s3.amazonaws.com/elevation-tiles-prod/terrarium/13/<x>/<y>.png, x 6070-6073, y 3430-3432."""
import pathlib, struct, sys, zlib

X0, Y0, NX, NY = 6070, 3430, 4, 3
CROP_TOP, ROWS, COLS = 90, 576, 1024    # 16:9 around Pumori (pixel 466, 378 of the mosaic)
OUT_COLS, OUT_ROWS = 1024, 576

def read_png_rgb(path):
    data = pathlib.Path(path).read_bytes()
    assert data[:8] == b"\x89PNG\r\n\x1a\n"
    pos, idat, w = 8, b"", 0
    while pos < len(data):
        n, kind = struct.unpack(">I4s", data[pos:pos + 8]); body = data[pos + 8:pos + 8 + n]; pos += 12 + n
        if kind == b"IHDR":
            w, h, depth, color = struct.unpack(">IIBB", body[:10]); assert depth == 8 and color == 2
        elif kind == b"IDAT": idat += body
    raw, stride, rows, prev = zlib.decompress(idat), w * 3, [], bytearray(w * 3)
    for r in range(len(raw) // (stride + 1)):
        f, line = raw[r * (stride + 1)], bytearray(raw[r * (stride + 1) + 1:(r + 1) * (stride + 1)])
        for i in range(stride):
            a = line[i - 3] if i >= 3 else 0; b = prev[i]; c = prev[i - 3] if i >= 3 else 0
            if f == 1: line[i] = (line[i] + a) & 255
            elif f == 2: line[i] = (line[i] + b) & 255
            elif f == 3: line[i] = (line[i] + (a + b) // 2) & 255
            elif f == 4:
                p = a + b - c; pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
                line[i] = (line[i] + (a if pa <= pb and pa <= pc else b if pb <= pc else c)) & 255
        rows.append(line); prev = line
    return rows

folder = pathlib.Path(sys.argv[1])
mosaic = [[0.0] * (NX * 256) for _ in range(NY * 256)]
for tx in range(NX):
    for ty in range(NY):
        for r, line in enumerate(read_png_rgb(folder / f"t_{X0 + tx}_{Y0 + ty}.png")):
            row = mosaic[ty * 256 + r]
            for c in range(256):
                R, G, B = line[3 * c:3 * c + 3]
                row[tx * 256 + c] = R * 256 + G + B / 256 - 32768
sx, sy = COLS / OUT_COLS, ROWS / OUT_ROWS
grid = [[mosaic[CROP_TOP + int((j + .5) * sy)][int((i + .5) * sx)] for i in range(OUT_COLS)] for j in range(OUT_ROWS)]
flat = [max(0, min(65535, round(v))) for row in grid for v in row]
out = pathlib.Path(__file__).with_name("pumori-dem.bin")
out.write_bytes(struct.pack(">HH", OUT_COLS, OUT_ROWS) + zlib.compress(struct.pack(f">{len(flat)}H", *flat), 9))
print(out, out.stat().st_size, "bytes; elevation", min(flat), "-", max(flat), "m")
