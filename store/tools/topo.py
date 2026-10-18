"""The guide's map field: Pumori (7161 m) and the Khumbu, from the real elevation grid in
pumori-dem.bin (AWS Terrain Tiles / SRTM, built by make-dem.py). One height function, its
contour lines as SVG (100 m interval, index every 500 m), shared by make-guide.py (contours)
and make-relief.py (shaded relief)."""
import math, pathlib, struct, zlib

_raw = pathlib.Path(__file__).with_name("pumori-dem.bin").read_bytes()
COLS, ROWS = struct.unpack(">HH", _raw[:4])
_dem = struct.unpack(f">{COLS * ROWS}H", zlib.decompress(_raw[4:]))
ASPECT = ROWS / COLS          # the sheet is 16:9
SHEET_KM = 17.3               # width of the field on the ground (4 tiles at zoom 13, 28° N)

def height(x, y):
    """Elevation in metres at sheet point x 0..1, y 0..ASPECT (bilinear on the grid)."""
    gx = min(max(x, 0), 1) * (COLS - 1); gy = min(max(y / ASPECT, 0), 1) * (ROWS - 1)
    i, j = min(int(gx), COLS - 2), min(int(gy), ROWS - 2); fx, fy = gx - i, gy - j
    a, b = _dem[j * COLS + i], _dem[j * COLS + i + 1]
    c, d = _dem[(j + 1) * COLS + i], _dem[(j + 1) * COLS + i + 1]
    return a + (b - a) * fx + (c - a) * fy + (a - b - c + d) * fx * fy

def _simplify(pts, tol):
    """Ramer-Douglas-Peucker: drop points closer than tol to the line between their neighbours."""
    if len(pts) < 3: return pts
    (x1, y1), (x2, y2) = pts[0], pts[-1]
    dx, dy = x2 - x1, y2 - y1; n = math.hypot(dx, dy) or 1
    k, far = 0, -1.0
    for i in range(1, len(pts) - 1):
        dist = abs(dy * (pts[i][0] - x1) - dx * (pts[i][1] - y1)) / n
        if dist > far: k, far = i, dist
    if far <= tol: return [pts[0], pts[-1]]
    return _simplify(pts[:k + 1], tol)[:-1] + _simplify(pts[k:], tol)

def contours(W, H, cols, rows, levels):
    xs = [W * i / cols for i in range(cols + 1)]; ys = [H * j / rows for j in range(rows + 1)]
    v = [[height(i / cols, j / rows * ASPECT) for i in range(cols + 1)] for j in range(rows + 1)]
    out = []
    for lev in levels:
        segs = []
        for j in range(rows):
            for i in range(cols):
                c = [v[j][i], v[j][i+1], v[j+1][i+1], v[j+1][i]]
                p = [(xs[i], ys[j]), (xs[i+1], ys[j]), (xs[i+1], ys[j+1]), (xs[i], ys[j+1])]
                pts = []
                for e in range(4):
                    a, b = c[e], c[(e+1) % 4]
                    if (a < lev) != (b < lev):
                        t = (lev - a) / (b - a); (x1, y1), (x2, y2) = p[e], p[(e+1) % 4]
                        pts.append((round(x1 + t*(x2-x1)), round(y1 + t*(y2-y1))))
                if len(pts) == 2: segs.append(tuple(pts))
                elif len(pts) == 4: segs += [(pts[0], pts[1]), (pts[2], pts[3])]
        ends = {}
        for s in segs:
            for q in s: ends.setdefault(q, []).append(s)
        used, lines = set(), []
        for s in segs:
            if s in used: continue
            used.add(s); line = [s[0], s[1]]
            for d in (1, 0):
                while True:
                    tip = line[-1] if d else line[0]
                    nxt = next((o for o in ends.get(tip, []) if o not in used), None)
                    if not nxt: break
                    used.add(nxt); q = nxt[1] if nxt[0] == tip else nxt[0]
                    line.append(q) if d else line.insert(0, q)
            lines.append(line)
        d = ''.join('M' + f'{ln[0][0]},{ln[0][1]}' + 'L' + ' '.join(f'{x},{y}' for x, y in ln[1:]) for ln in (_simplify(l, 1.2) for l in lines if len(l) > 4) if len(ln) > 2)
        out.append((lev, d))
    return out

def svg(W=1600, H=900):
    cs = contours(W, H, 256, 144, range(5100, 8700, 100))
    paths = ''.join(f'<path class="{"ix" if lev % 500 == 0 else "ct"}" d="{d}"/>' for lev, d in cs if d)
    return f'<svg class="topo" viewBox="0 0 {W} {H}" preserveAspectRatio="xMidYMid slice" aria-hidden="true">{paths}</svg>'
