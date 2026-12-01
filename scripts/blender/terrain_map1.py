"""Karte 1 "Amazonas-Konzession" - reproduzierbarer Gelaende-Generator (CC0, eigene Arbeit).

Erzeugt Hoehenkarte, Masken, Biome, Nebel, Feuchte, Fliessrichtung, Umgebungsverdeckung und
Manifest nach assets/terrain/map1/ sowie Vorschau-Renders nach docs/art/preview_map1_*.png.

Aufruf (alles, mit Blender 4.x/5.x headless):
    blender -b -P scripts/blender/terrain_map1.py -- --stages all
Einzelne Stufen:  --stages gen,export,check      (gen = Hoehe+Masken, export = Dateien schreiben)
                  --stages scene,preview,blend   (nur in Blender: Vorschau-Szene, Renders, .blend)
Schnelle Entwurfs-Iteration ohne Blender (numpy reicht):
    python scripts/blender/terrain_map1.py --stages gen,quick --res 2049

Koordinaten (verbindlich, siehe manifest.json):
    Welt x = Osten, Welt z = Sueden (Godot), Hoehe y. Ursprung = Mitte Basislager, 1 Einheit = 1 m.
    Blender: X = Welt x, Y = -Welt z, Z = Hoehe.
    Bild: Spalte i -> x = -4096 + i * Zelle, Zeile j -> z = -4096 + j * Zelle (Zeile 0 = Norden).

Alle gestalterischen Parameter stehen in diesem Kopfteil.
"""
import os
import sys
import json
import math
import zlib
import struct
import time
import hashlib

import numpy as np

try:
    import bpy  # noqa: F401
    HAS_BPY = True
except ImportError:
    HAS_BPY = False

# =============================================================================================
# PARAMETER
# =============================================================================================
SEED = 20261201
MAP_HALF = 4096.0                 # Karte -4096 .. +4096 m
N_HEIGHT = 4097                   # 2 m je Pixel
N_MASK = 2049                     # 4 m je Pixel
N_LOW = 1025                      # 8 m je Pixel
WATER_LEVEL = -2.5
ENC_MIN, ENC_MAX = -20.0, 1480.0  # Hoehe <-> 16-bit-Grauwert
EDGE_BAND = 300.0                 # aeussere 300 m laufen auf das Randplateau aus
EDGE_PLATEAU = 250.0

# Kessel (Konzession) und Bergkranz
RING_RADIUS = 1360.0
RING_WOBBLE = ((3, 0.07, 1.3), (5, 0.045, 4.1), (9, 0.025, 0.7))

# Hauptfluss: Stuetzpunkte (Welt x, z) von flussauf (Osten) nach flussab (Westen)
RIVER_POINTS = [
    (4600, -1050), (3600, -820), (2700, -640), (2050, -610), (1600, -470), (1350, -650),
    (1080, -720), (860, -590), (760, -360), (600, -170), (380, -100), (180, -82), (0, -88),
    (-200, -100), (-420, -60), (-590, 60), (-700, 230), (-880, 340), (-1120, 310),
    (-1350, 160), (-1650, 60), (-2000, 120), (-2600, 320), (-3300, 230), (-4000, 420),
    (-4700, 380),
]
RIVER_HALF_W = (25.0, 35.0)       # halbe Breite 22..34 m (44..68 m breit)
RIVER_DEPTH = (4.5, 8.0)          # Tiefe unter dem Wasserspiegel
BAR_MAX = 120.0                   # Sandbank-Breite an engen Kurven (m)
BAR_KAPPA = (0.0008, 0.0042)      # Kruemmung, ab der Sandbaenke wachsen (1/m)
VALLEY_W_IN = 130.0               # Aue im Kessel (m neben dem Ufer)
VALLEY_W_OUT = 520.0              # Durchbruchstal ausserhalb des Kessels

# Feste Spielflaechen (Welt x/z)
CAMP_RECT = (-35.0, -25.0, 35.0, 25.0)            # Basislager-Lichtung 70 x 50 m, Hoehe 0
RESERVE_RADIUS = 260.0                            # Reservefläche (bewaldet, eben)
BAULAND_RECT = (80.0, 30.0, 240.0, 190.0)         # Werksgelaende X 80..240, Z 30..190
RUNWAY_RECT = (-320.0, 200.0, 80.0, 220.0)        # Piste 400 m West-Ost (verschoben, s. Manifest)
FLAT_MARGIN = 70.0
VILLAGE_S_OFFSET = 760.0          # Dorf: so weit flussab vom Lager (m entlang des Flusses)
VILLAGE_SIZE = (180.0, 120.0)     # entlang Ufer x landeinwaerts
VILLAGE_TERRACE = (3.0, 8.0)
ISLAND_S_OFFSET = 330.0           # Insel mit Furt: flussab vom Lager

# Tafelberge (Tepui): Mitte, Radius, Seitenverhaeltnis, Drehung, Hoehe ueber Grund, Wandhoehe,
# Hangfuss-Breite, Rampenrichtung (Grad, Welt-atan2(z, x)), Rampenbreite (Grad)
TEPUI = [
    dict(name="tepui_main", c=(1020.0, 330.0), R=300.0, aspect=1.45, rot=-20.0, top=345.0,
         wall=260.0, talus=160.0, ramp=48.0, ramp_w=14.0, seed=11),
    dict(name="tepui_far", c=(1900.0, 1750.0), R=260.0, aspect=1.2, rot=35.0, top=300.0,
         wall=190.0, talus=160.0, ramp=None, ramp_w=0.0, seed=12),
]
# Wasserfaelle am Haupt-Tepui (Richtung in Grad, Welt-atan2(z, x))
TEPUI_FALLS = [dict(name="waterfall_tepui_main", angle=-158.0, width=20.0),
               dict(name="waterfall_tepui_west", angle=172.0, width=7.0)]

# Felsnadeln (x, z, Radius, Hoehe)
SPIRES = [
    ("spire_north_a", -540.0, -640.0, 26.0, 70.0), ("spire_north_b", -480.0, -700.0, 20.0, 55.0),
    ("spire_north_c", -610.0, -715.0, 16.0, 42.0), ("spire_southwest_a", -400.0, 540.0, 24.0, 64.0),
    ("spire_southwest_b", -340.0, 600.0, 16.0, 44.0), ("spire_east", 520.0, 560.0, 22.0, 58.0),
]

# Nebenfluss (von der Quelle nach Sueden bis zum Hauptfluss)
TRIB_POINTS = [(-40.0, -1850.0), (-150.0, -1560.0), (-80.0, -1300.0), (-210.0, -1060.0),
               (-160.0, -850.0), (-250.0, -640.0), (-230.0, -430.0)]
TRIB_FALLS = [(300.0, 11.0), (480.0, 16.0), (660.0, 21.0)]   # (m ab Muendung, Fallhoehe)
TRIB_GORGE = (230.0, 760.0)

# Altarm (Bogen): Mitte, Radius, Winkel von/bis (Grad)
OXBOW = dict(c=(190.0, -440.0), r=150.0, a0=195.0, a1=345.0, half=20.0, depth=3.5)
SWAMPS = [((-950.0, 640.0), 130.0), ((240.0, -620.0), 140.0), ((-1050.0, -330.0), 160.0)]
LOOKOUT_HILL = ((-180.0, 860.0), 70.0, 210.0)               # Mitte, Hoehe, Radius

# Anden (Hintergrund): x, z, Hoehe ueber Hochland, Radius
ANDES = [(-2700.0, -2350.0, 560.0, 700.0), (-2050.0, -2900.0, 470.0, 600.0),
         (-3050.0, -1300.0, 400.0, 560.0), (-1100.0, -3000.0, 350.0, 560.0),
         (2600.0, -2700.0, 340.0, 600.0), (-2900.0, 1600.0, 260.0, 600.0)]

# Strassen-Reserven (bleiben bewaldet, max. 6 %), Polylinien Welt x/z
ROAD_RESERVE = {
    "road_south": [(0.0, 25.0), (20.0, 300.0), (70.0, 650.0), (120.0, 1050.0)],
    "road_east_tepui": [(35.0, 5.0), (300.0, 50.0), (480.0, 140.0), (560.0, 230.0)],
    "road_west_village": [(-35.0, 15.0), (-280.0, 120.0), (-560.0, 120.0)],
    "road_southwest": [(-160.0, 180.0), (-300.0, 420.0), (-330.0, 520.0)],
}

# Wald-Instanzen fuer die Vorschau
TREE_SPACING_IN = 7.5
TREE_SPACING_OUT = 16.0

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT_DIR = os.path.join(ROOT, "assets", "terrain", "map1")
ART_DIR = os.path.join(ROOT, "docs", "art")
CACHE_DIR = os.path.join(ROOT, "build", "terrain_map1")

BIOMES = ["lowland_forest", "flooded_forest", "palm_swamp", "cloud_forest", "rock", "snow",
          "sandbar", "village", "base_camp", "water"]
BIOME_STEP = 25


def log(*a):
    print("[terrain_map1 %6.1fs]" % (time.time() - T0), *a, flush=True)


T0 = time.time()


# =============================================================================================
# Grundlagen: Raster, Rauschen, Filter
# =============================================================================================
class Grid:
    def __init__(self, n):
        self.n = n
        self.cell = 2.0 * MAP_HALF / (n - 1)
        self.x = -MAP_HALF + self.cell * np.arange(n)
        self.z = -MAP_HALF + self.cell * np.arange(n)

    @property
    def X(self):
        return self.x[None, :]

    @property
    def Z(self):
        return self.z[:, None]


def sm(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def _hash(ix, iz, seed):
    h = (ix * 374761393 + iz * 668265263 + seed * 1442695041) & 0xFFFFFFFF
    h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
    return h ^ (h >> 16)


def gnoise(x, z, seed):
    """Gradientenrauschen, Gitterabstand 1, Wertebereich etwa -1..1."""
    fx0 = np.floor(x)
    fz0 = np.floor(z)
    fx = x - fx0
    fz = z - fz0
    ix = fx0.astype(np.int64)
    iz = fz0.astype(np.int64)

    def g(dx, dz):
        a = (_hash(ix + dx, iz + dz, seed) & 1023).astype(np.float64) * (2.0 * math.pi / 1024.0)
        return np.cos(a) * (fx - dx) + np.sin(a) * (fz - dz)

    u = fx * fx * fx * (fx * (fx * 6 - 15) + 10)
    v = fz * fz * fz * (fz * (fz * 6 - 15) + 10)
    a = g(0, 0) + u * (g(1, 0) - g(0, 0))
    b = g(0, 1) + u * (g(1, 1) - g(0, 1))
    return (a + v * (b - a)) * 1.45


def fbm(x, z, wl, octaves, seed, gain=0.5):
    tot = 0.0
    amp = 1.0
    norm = 0.0
    f = 1.0 / wl
    for o in range(octaves):
        tot = tot + amp * gnoise(x * f, z * f, seed * 31 + o)
        norm += amp
        amp *= gain
        f *= 2.03
    return tot / norm


def ridged(x, z, wl, octaves, seed, gain=0.5):
    tot = 0.0
    amp = 1.0
    norm = 0.0
    f = 1.0 / wl
    prev = 1.0
    for o in range(octaves):
        gv = gnoise(x * f, z * f, seed * 37 + o)
        n = (1.0 - np.sqrt(gv * gv + 0.015)) / (1.0 - math.sqrt(0.015))
        n = n * n
        tot = tot + amp * n * (0.5 + 0.5 * prev)
        prev = n
        norm += amp
        amp *= gain
        f *= 2.07
    return tot / norm


def up2(a):
    """n -> 2n-1 bilinear (Rasterpunkte bleiben exakt)."""
    n = a.shape[0]
    m = 2 * n - 1
    out = np.empty((m, m), a.dtype)
    out[::2, ::2] = a
    out[1::2, ::2] = 0.5 * (a[:-1] + a[1:])
    out[:, 1::2] = 0.5 * (out[:, :-2:2] + out[:, 2::2])
    return out


def blur1(a, r, axis):
    if r < 1:
        return a
    pad = [(0, 0), (0, 0)]
    pad[axis] = (r + 1, r)
    p = np.pad(a, pad, mode="edge")
    c = np.cumsum(p, axis=axis, dtype=np.float64)
    if axis == 0:
        return ((c[2 * r + 1:] - c[:-2 * r - 1]) / (2 * r + 1)).astype(a.dtype)
    return ((c[:, 2 * r + 1:] - c[:, :-2 * r - 1]) / (2 * r + 1)).astype(a.dtype)


def blur(a, r, passes=2):
    for _ in range(passes):
        a = blur1(blur1(a, r, 0), r, 1)
    return a


def bilinear(a, g, wx, wz):
    fx = np.clip((np.asarray(wx, np.float64) + MAP_HALF) / g.cell, 0, g.n - 1.000001)
    fz = np.clip((np.asarray(wz, np.float64) + MAP_HALF) / g.cell, 0, g.n - 1.000001)
    i = np.floor(fx).astype(np.int64)
    j = np.floor(fz).astype(np.int64)
    tx = fx - i
    tz = fz - j
    a00 = a[j, i]
    a10 = a[j, i + 1]
    a01 = a[j + 1, i]
    a11 = a[j + 1, i + 1]
    return (a00 * (1 - tx) + a10 * tx) * (1 - tz) + (a01 * (1 - tx) + a11 * tx) * tz


def shift(a, dj, di, fill=None):
    """Verschiebt so, dass out[j, i] = a[j + dj, i + di] (Rand geklemmt)."""
    n0, n1 = a.shape
    jj = np.clip(np.arange(n0) + dj, 0, n0 - 1)
    ii = np.clip(np.arange(n1) + di, 0, n1 - 1)
    return a[jj][:, ii]


# =============================================================================================
# Polylinien
# =============================================================================================
def catmull(points, step=4.0):
    p = np.asarray(points, np.float64)
    p = np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]])
    out = []
    for k in range(1, len(p) - 2):
        p0, p1, p2, p3 = p[k - 1], p[k], p[k + 1], p[k + 2]
        seg = np.linalg.norm(p2 - p1)
        m = max(2, int(seg / step))
        for t in np.linspace(0, 1, m, endpoint=False):
            t2 = t * t
            t3 = t2 * t
            out.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2
                              + (-p0 + 3 * p1 - 3 * p2 + p3) * t3))
    out.append(p[-2])
    return np.array(out)


def cumlen(p):
    d = np.linalg.norm(np.diff(p, axis=0), axis=1)
    return np.concatenate([[0.0], np.cumsum(d)])


def resample(p, step):
    c = cumlen(p)
    s = np.arange(0.0, c[-1], step)
    s = np.append(s, c[-1])
    return np.stack([np.interp(s, c, p[:, 0]), np.interp(s, c, p[:, 1])], 1)


def smooth_line(p, r, passes=3):
    q = p.copy()
    for _ in range(passes):
        a = np.pad(q, ((r, r), (0, 0)), mode="edge")
        c = np.cumsum(np.vstack([np.zeros((1, 2)), a]), axis=0)
        q2 = (c[2 * r + 1:] - c[:-2 * r - 1]) / (2 * r + 1)
        q2[0] = p[0]
        q2[-1] = p[-1]
        q = q2
    return q


def smooth1(v, r, passes=3):
    for _ in range(passes):
        a = np.pad(v, r, mode="edge")
        c = np.concatenate([[0.0], np.cumsum(a)])
        v = (c[2 * r + 1:] - c[:-2 * r - 1]) / (2 * r + 1)
    return v


def poly_field(g, pts, maxd):
    """Abstandsfeld zu einer Polylinie: signierter Abstand (+ = links der Laufrichtung, Seite
    des Kruemmungsmittelpunkts bei Linkskurve), Bogenlaenge s, Tangente."""
    n = g.n
    c = g.cell
    d2 = np.full((n, n), maxd * maxd, np.float64)
    S = np.full((n, n), -1.0)
    SIDE = np.zeros((n, n), np.float32)
    TX = np.zeros((n, n), np.float32)
    TZ = np.zeros((n, n), np.float32)
    cum = cumlen(pts)
    for k in range(len(pts) - 1):
        a = pts[k]
        b = pts[k + 1]
        i0 = max(0, int(math.floor((min(a[0], b[0]) - maxd + MAP_HALF) / c)))
        i1 = min(n, int(math.ceil((max(a[0], b[0]) + maxd + MAP_HALF) / c)) + 1)
        j0 = max(0, int(math.floor((min(a[1], b[1]) - maxd + MAP_HALF) / c)))
        j1 = min(n, int(math.ceil((max(a[1], b[1]) + maxd + MAP_HALF) / c)) + 1)
        if i0 >= i1 or j0 >= j1:
            continue
        xs = g.x[i0:i1][None, :] - a[0]
        zs = g.z[j0:j1][:, None] - a[1]
        abx = b[0] - a[0]
        abz = b[1] - a[1]
        L2 = abx * abx + abz * abz
        if L2 < 1e-9:
            continue
        L = math.sqrt(L2)
        t = np.clip((xs * abx + zs * abz) / L2, 0.0, 1.0)
        dx = xs - t * abx
        dz = zs - t * abz
        dd = dx * dx + dz * dz
        sub = d2[j0:j1, i0:i1]
        m = dd < sub
        if not m.any():
            continue
        sub[m] = dd[m]
        S[j0:j1, i0:i1][m] = (cum[k] + t * L)[m]
        cr = abx * zs - abz * xs
        SIDE[j0:j1, i0:i1][m] = np.where(cr >= 0, 1.0, -1.0)[m]
        TX[j0:j1, i0:i1][m] = abx / L
        TZ[j0:j1, i0:i1][m] = abz / L
    dist = np.sqrt(d2)
    return dict(dist=dist, d=SIDE * dist, s=S, tx=TX, tz=TZ, length=cum[-1])


def field_up(f, times):
    out = {}
    for k in ("dist", "d", "s", "tx", "tz"):
        a = f[k]
        for _ in range(times):
            a = up2(a)
        out[k] = a
    out["length"] = f["length"]
    return out


def line_curvature(p, win):
    t = np.gradient(p, axis=0)
    ang = np.unwrap(np.arctan2(t[:, 1], t[:, 0]))
    ds = np.maximum(np.linalg.norm(t, axis=1), 1e-6)
    k = np.gradient(ang) / ds
    return smooth1(k, win, 3)


# =============================================================================================
# PNG / EXR schreiben (verlustfrei, ohne Zusatzbibliotheken)
# =============================================================================================
def write_png(path, arr, bits=8):
    """arr: (h, w) oder (h, w, c) mit c in 1..4, Werte bereits ganzzahlig im Bereich."""
    a = np.asarray(arr)
    if a.ndim == 2:
        a = a[:, :, None]
    h, w, c = a.shape
    ctype = {1: 0, 2: 4, 3: 2, 4: 6}[c]
    if bits == 16:
        raw = a.astype(">u2")
    else:
        raw = a.astype(np.uint8)
    rows = raw.reshape(h, -1).view(np.uint8).reshape(h, -1)
    data = np.hstack([np.zeros((h, 1), np.uint8), rows]).tobytes()

    def chunk(tag, payload):
        return (struct.pack(">I", len(payload)) + tag + payload
                + struct.pack(">I", zlib.crc32(tag + payload) & 0xFFFFFFFF))

    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n")
        f.write(chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, bits, ctype, 0, 0, 0)))
        f.write(chunk(b"IDAT", zlib.compress(data, 7)))
        f.write(chunk(b"IEND", b""))


def read_png(path):
    """Minimaler Leser fuer die eigenen PNGs (Filter 0) - fuer die Selbstkontrolle."""
    with open(path, "rb") as f:
        b = f.read()
    pos = 8
    idat = b""
    while pos < len(b):
        ln = struct.unpack(">I", b[pos:pos + 4])[0]
        tag = b[pos + 4:pos + 8]
        pl = b[pos + 8:pos + 8 + ln]
        if tag == b"IHDR":
            w, h, bits, ctype = struct.unpack(">IIBB", pl[:10])
        elif tag == b"IDAT":
            idat += pl
        pos += 12 + ln
    c = {0: 1, 4: 2, 2: 3, 6: 4}[ctype]
    raw = np.frombuffer(zlib.decompress(idat), np.uint8).reshape(h, -1)[:, 1:]
    if bits == 16:
        return raw.copy().view(">u2").reshape(h, w, c).astype(np.uint16)
    return raw.reshape(h, w, c).copy()


def q8(a):
    return np.clip(np.round(np.asarray(a) * 255.0), 0, 255).astype(np.uint8)


# =============================================================================================
# Gelaende
# =============================================================================================
def ring_q(X, Z):
    r = np.hypot(X, Z)
    th = np.arctan2(Z, X)
    w = 1.0
    for k, a, ph in RING_WOBBLE:
        w = w + a * np.sin(k * th + ph)
    return r / (RING_RADIUS * w)


def edge_dist(X, Z):
    return MAP_HALF - np.maximum(np.abs(X), np.abs(Z))


def macro_height(X, Z):
    """Grossform: Huegel im Kessel, Vorberge, Hochland, Anden, Randplateau."""
    q = ring_q(X, Z)
    wx = X + 140.0 * fbm(X, Z, 1100.0, 3, SEED + 1)
    wz = Z + 140.0 * fbm(X, Z, 1100.0, 3, SEED + 2)
    # Kessel: sanfte Wellen und Huegelketten 20..60 m
    n_low = fbm(wx, wz, 620.0, 5, SEED + 3)
    rid = ridged(wx, wz, 520.0, 4, SEED + 4)
    k_relief = 0.3 + 0.7 * sm(0.12, 0.8, q)
    kessel = 6.0 + 17.0 * n_low * k_relief + 62.0 * rid ** 1.5 * sm(0.14, 0.75, q)
    # Vorberge 300..700 m, runde Grate
    rid2 = ridged(wx * 1.0, wz * 1.0, 1500.0, 5, SEED + 5, gain=0.45)
    roll = 0.5 + 0.5 * fbm(wx, wz, 2600.0, 2, SEED + 6)
    fh = sm(0.88, 1.5, q)
    foot = fh * (170.0 + 430.0 * rid2 * (0.55 + 0.45 * roll))
    # Hochland dahinter
    hi = sm(1.5, 2.4, q) * (110.0 + 200.0 * ridged(wx, wz, 1700.0, 4, SEED + 7))
    # Anden: einzelne Massive mit Graten
    an = 0.0
    rid3 = ridged(wx, wz, 760.0, 6, SEED + 8)
    for (ax, az, ah, ar) in ANDES:
        d = np.hypot(X - ax, Z - az) / ar
        an = an + ah * np.exp(-d ** 1.7) * (0.55 + 0.75 * rid3)
    h = kessel + foot + hi + an
    # Aussichtshuegel
    (lx, lz), lh, lr = LOOKOUT_HILL
    d = np.hypot(X - lx, Z - lz) / lr
    h = h + lh * np.exp(-(d ** 2) * 2.2)
    # Randplateau
    e = edge_dist(X, Z)
    far = sm(0.0, 1100.0, e)
    h = EDGE_PLATEAU + (h - EDGE_PLATEAU) * (0.25 + 0.75 * far)
    h = EDGE_PLATEAU + (h - EDGE_PLATEAU) * sm(0.0, EDGE_BAND, e)
    return h


def macro_cached(g):
    import inspect
    key = hashlib.md5((inspect.getsource(macro_height) + inspect.getsource(ring_q) + repr(
        (SEED, RING_RADIUS, RING_WOBBLE, ANDES, LOOKOUT_HILL, EDGE_BAND, EDGE_PLATEAU, g.n))
                       ).encode()).hexdigest()[:12]
    path = os.path.join(CACHE_DIR, "macro_%d_%s.npy" % (g.n, key))
    if os.path.exists(path):
        return np.load(path)
    a = chunked(macro_height, g)
    np.save(path, a)
    return a


def chunked(fn, g, rows=256, dtype=np.float32):
    out = np.empty((g.n, g.n), dtype)
    for j in range(0, g.n, rows):
        out[j:j + rows] = fn(g.X, g.z[j:j + rows][:, None])
    return out


# --- Erosion (8 m-Raster) -------------------------------------------------------------------
NB = [(-1, -1), (-1, 0), (-1, 1), (0, -1), (0, 1), (1, -1), (1, 0), (1, 1)]


def d8(h, cell):
    n = h.shape[0]
    best = np.zeros_like(h)
    rec = np.arange(n * n).reshape(n, n)
    dist = np.full(h.shape, cell)
    J, I = np.mgrid[0:n, 0:n]
    for dj, di in NB:
        L = cell * math.hypot(dj, di)
        nh = shift(h, dj, di)
        sl = (h - nh) / L
        m = sl > best
        best = np.where(m, sl, best)
        jj = np.clip(J + dj, 0, n - 1)
        ii = np.clip(I + di, 0, n - 1)
        rec = np.where(m, jj * n + ii, rec)
        dist = np.where(m, L, dist)
    # Rand = Abfluss
    rec[0, :] = np.arange(n)
    rec[-1, :] = (n - 1) * n + np.arange(n)
    rec[:, 0] = np.arange(n) * n
    rec[:, -1] = np.arange(n) * n + n - 1
    return rec.ravel(), dist.ravel(), best


def erode(h, cell, iters, K, kmask, thermal_iters=14):
    n = h.shape[0]
    h = h.astype(np.float64).copy()
    A = None
    for it in range(iters):
        jit = gnoise(np.arange(n)[None, :] * 0.37 + it * 17.0, np.arange(n)[:, None] * 0.37, SEED + 500 + it)
        hj = h + 0.8 * jit
        rec, dist, _ = d8(hj, cell)
        order = np.argsort(hj.ravel(), kind="stable")
        acc = [1.0] * (n * n)
        recl = rec.tolist()
        for i in order[::-1].tolist():
            r = recl[i]
            if r != i:
                acc[r] += acc[i]
        A = np.array(acc) * cell * cell
        F = (K * kmask.ravel() * np.sqrt(A) / dist).tolist()
        hl = h.ravel().tolist()
        for i in order.tolist():
            r = recl[i]
            if r != i:
                hr = hl[r]
                if hl[i] > hr + 0.05:
                    f = F[i]
                    hl[i] = (hl[i] + f * hr) / (1.0 + f)
        h = np.array(hl).reshape(n, n)
        h = thermal(h, cell, math.tan(math.radians(33.0)), thermal_iters)
        log("Erosion", it + 1, "/", iters)
    return h, A.reshape(n, n)


def thermal(h, cell, talus, iters):
    for _ in range(iters):
        delta = np.zeros_like(h)
        for dj, di in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            nh = shift(h, dj, di)
            ex = (h - nh) - talus * cell
            mv = np.where(ex > 0, ex * 0.12, 0.0)
            delta -= mv
            delta += shift(mv, -dj, -di)
        h = h + delta
    return h


# --- Fluesse ----------------------------------------------------------------------------------
def build_river():
    p = catmull(RIVER_POINTS, 4.0)
    p = resample(p, 4.0)
    p = smooth_line(p, 12, 3)
    p = resample(p, 4.0)
    s = cumlen(p)
    kap = line_curvature(p, 25)
    # Breite: glatt schwankend, an Kurven etwas breiter
    rng = np.random.default_rng(SEED + 40)
    ph = rng.uniform(0, 6.283, 3)
    wv = 0.5 + 0.25 * np.sin(s / 900.0 + ph[0]) + 0.15 * np.sin(s / 340.0 + ph[1])
    wv = np.clip(wv + 0.25 * sm(0.001, 0.005, np.abs(kap)), 0, 1)
    half = RIVER_HALF_W[0] + (RIVER_HALF_W[1] - RIVER_HALF_W[0]) * wv
    bar = BAR_MAX * sm(BAR_KAPPA[0], BAR_KAPPA[1], np.abs(kap))
    bar = smooth1(bar, 20, 2)
    depth = RIVER_DEPTH[0] + (RIVER_DEPTH[1] - RIVER_DEPTH[0]) * sm(0.0005, 0.005, np.abs(kap))
    # Lager-Bezug
    i_camp = int(np.argmin(np.hypot(p[:, 0] - 0.0, p[:, 1] + 85.0)))
    s_camp = s[i_camp]
    # Insel: lokal breiter
    s_isl = s_camp + ISLAND_S_OFFSET
    half = half + 34.0 * np.exp(-((s - s_isl) / 110.0) ** 2)
    bar = bar * (1.0 - np.exp(-((s - s_isl) / 160.0) ** 2))
    # am Lager: flache Uferboeschung, Ufer ca. 50 m noerdlich des Ursprungs
    return dict(p=p, s=s, kap=kap, half=half, bar=bar, depth=depth, s_camp=s_camp, s_isl=s_isl)


def river_point(rv, s):
    return np.array([np.interp(s, rv["s"], rv["p"][:, 0]), np.interp(s, rv["s"], rv["p"][:, 1])])


def river_tangent(rv, s):
    a = river_point(rv, s - 4)
    b = river_point(rv, s + 4)
    t = b - a
    return t / np.linalg.norm(t)


def stream_levels_from_terrain(H, g, pts, start_level, end_level=WATER_LEVEL, drop=1.2):
    hs = bilinear(H, g, pts[:, 0], pts[:, 1])
    hs = smooth1(hs, 6, 2)
    lv = np.empty_like(hs)
    cur = start_level
    for i in range(len(hs)):
        cur = min(cur, hs[i] - drop)
        cur = max(cur, end_level)
        lv[i] = cur
    lv[-12:] = np.minimum(lv[-12:], np.linspace(lv[-12], end_level, 12))
    return np.minimum.accumulate(lv)


def carve_channel(H, F, level_s, s_arr, half, depth, bank_slope, maxd, levee=True):
    """Kerbt eine Rinne mit Wasserspiegel level(s) ein: Bett unter dem Spiegel, Ufer mit
    bank_slope darueber (V-Tal/Schlucht, wo das Gelaende hoeher liegt)."""
    m = (F["s"] >= 0) & (F["dist"] < maxd)
    S = F["s"][m]
    lat = F["dist"][m]
    lv = np.interp(S, s_arr, level_s)
    hw = np.interp(S, s_arr, half) if np.ndim(half) else half
    dp = np.interp(S, s_arr, depth) if np.ndim(depth) else depth
    bs = np.interp(S, s_arr, bank_slope) if np.ndim(bank_slope) else bank_slope
    inside = lat <= hw
    u = np.clip(lat / hw, 0, 1)
    bed = lv - dp * (1.0 - u * u) - 0.25
    lvb = np.interp(S, s_arr, np.maximum(level_s, smooth1(np.asarray(level_s, np.float64), 12, 3)))
    bank = lvb + 0.35 + (lat - hw) * bs
    prof = np.where(inside, bed, bank)
    h = H[m]
    h = np.minimum(h, prof)
    if levee:
        lev = (lat > hw) & (lat < hw + 4.0) & (h > WATER_LEVEL + 0.2)
        h = np.where(lev, np.maximum(h, lv + 0.3), h)
    H[m] = h
    return lv, hw, m


# --- Tepui und Felsnadeln ---------------------------------------------------------------------
def tepui_profile(X, Z, t, gref):
    cx, cz = t["c"]
    rot = math.radians(t["rot"])
    dx = X - cx
    dz = Z - cz
    u = dx * math.cos(rot) + dz * math.sin(rot)
    v = -dx * math.sin(rot) + dz * math.cos(rot)
    th = np.arctan2(dz, dx)
    rng = np.random.default_rng(SEED + t["seed"])
    wob = 1.0
    for k in range(2, 10):
        ph = rng.uniform(0, 6.283)
        wob = wob + (0.15 / k ** 1.1) * rng.uniform(0.5, 1.0) * np.sin(k * th + ph)
    e = np.hypot(u / t["aspect"], v)
    rho0 = e - t["R"] * wob
    # Pfeiler und Buchten: Rauschen entlang der Kante (unregelmaessig, nicht periodisch)
    rx = cx + t["R"] * np.cos(th)
    rz = cz + t["R"] * np.sin(th)
    flute = 11.0 * fbm(rx, rz, 70.0, 3, SEED + t["seed"] * 13) + 4.0 * fbm(rx, rz, 18.0, 2, SEED + t["seed"] * 17)
    rho = rho0 - flute * sm(60.0, 0.0, np.abs(rho0))
    tilt = 0.035 * (dx * math.cos(rot + 0.6) + dz * math.sin(rot + 0.6))
    top = gref + t["top"] + tilt + 9.0 * fbm(X, Z, 160.0, 3, SEED + t["seed"] * 7) - 4.0 * sm(-60, 0, rho)
    foot = top - t["wall"]
    wallw = 7.0
    x = np.clip((rho - wallw) / t["talus"], 0, 1)
    talus = foot - (foot - gref + 12.0) * (x ** 0.8)
    # Wand mit zwei unregelmaessigen Simsen (bewachsene Baender wie am Konzeptbild)
    hw_ = top - foot
    wall = top + (foot - top) * sm(0.0, wallw, rho)
    for frac, lw, ph in ((0.38, 11.0, 1.1), (0.68, 8.0, 2.7)):
        lvl = top - hw_ * frac
        ledge = lw * (0.4 + 0.6 * (0.5 + 0.5 * np.sin(3.0 * th + ph + 2.0 * np.sin(7.0 * th))))
        # zwischen Kante und Sims steht die Wand ueber dem Sims-Niveau
        wall = np.where((rho > 0.0) & (rho < ledge) & (wall < lvl), lvl, wall)
        wall = np.where((rho >= ledge) & (rho < ledge + wallw), np.minimum(wall, lvl + (foot - lvl) * sm(ledge, ledge + wallw, rho)), wall)
    wall_end = wallw + 9.0 + wallw
    prof = np.where(rho < 0, top, np.where(rho < wall_end, np.maximum(wall, talus), talus))
    prof = np.where(rho > wallw + t["talus"], -1e4, prof)
    if t["ramp"] is not None:
        d_ang = np.angle(np.exp(1j * (th - math.radians(t["ramp"])))) * 180.0 / math.pi
        wr = sm(t["ramp_w"], t["ramp_w"] * 0.55, np.abs(d_ang))
        ramp = top - np.maximum(rho, 0.0) * 0.58 + 4.0 * fbm(X, Z, 60.0, 2, SEED + 99)
        prof = np.maximum(prof, np.where(wr > 0.01, ramp - (1.0 - wr) * 400.0, -1e4))
    return prof, rho, top


def spire_profile(X, Z, sp, gref):
    name, sx, sz, R, Hs = sp
    dx = X - sx
    dz = Z - sz
    th = np.arctan2(dz, dx)
    rng = np.random.default_rng(zlib.crc32(name.encode()) % 100000 + SEED)
    wob = 1.0
    for k in range(2, 14):
        wob = wob + (0.16 / k) * np.sin(k * th + rng.uniform(0, 6.283))
    r = np.hypot(dx, dz) / wob
    rtop = R * 0.42
    core = sm(R, rtop, r)
    cap = 1.0 - 0.08 * sm(rtop, 0.0, r)
    prof = gref + Hs * core * cap + 3.0 * sm(R * 1.8, R, r)
    return prof


# =============================================================================================
# Hauptgenerator
# =============================================================================================
def generate(n_hi=N_HEIGHT):
    os.makedirs(CACHE_DIR, exist_ok=True)
    g = Grid(n_hi)
    gm = Grid((n_hi - 1) // 2 + 1)
    gl = Grid((n_hi - 1) // 4 + 1)
    ups = int(round(math.log2((n_hi - 1) / (gm.n - 1))))
    log("Raster", g.n, "Zelle", g.cell)

    rv = build_river()
    rp16 = resample(rv["p"], 16.0)
    # --- Grossform auf dem 8-m-Raster, Aue, Erosion ---
    Fl = poly_field(gl, rp16, 1600.0)
    macro_l = macro_cached(gl).astype(np.float64)
    valley_l = valley_blend(macro_l, gl, Fl, rv)
    ckey = hashlib.md5(valley_l.astype(np.float32).tobytes()).hexdigest()[:12]
    cpath = os.path.join(CACHE_DIR, "erosion_%d_%s.npz" % (gl.n, ckey))
    if os.path.exists(cpath):
        z = np.load(cpath)
        er, acc = z["er"], z["acc"]
        log("Erosion aus Zwischenspeicher")
    else:
        q = ring_q(gl.X, gl.Z)
        kmask = 0.35 + 0.65 * sm(0.8, 1.3, q)
        kmask = kmask * sm(0.0, 6.0, valley_l)
        er, acc = erode(valley_l, gl.cell, 16 if gl.n > 600 else 8, 0.009, kmask)
        np.savez_compressed(cpath, er=er, acc=acc)
    delta_l = blur((er - valley_l).astype(np.float32), 1, 2)

    # --- volle Aufloesung ---
    log("Grossform volle Aufloesung")
    H = macro_cached(g).astype(np.float64)
    Fm = poly_field(gm, rp16, 1600.0)
    F = field_up(Fm, ups)
    H = valley_blend(H, g, F, rv)
    d = delta_l
    for _ in range(int(round(math.log2((g.n - 1) / (gl.n - 1))))):
        d = up2(d)
    edge_w = sm(0.0, EDGE_BAND, edge_dist(g.X, g.Z))
    H = H + d * edge_w
    # Feinstruktur (Hang-Detail, nicht in der Aue)
    det = chunked(lambda X, Z: fbm(X, Z, 46.0, 4, SEED + 20), g)
    slope_w = sm(5.0, 60.0, H)
    H = H + det * (0.6 + 2.6 * slope_w) * edge_w
    del det, edge_w

    feats = {}
    # --- Tepuis ---
    masks_rock = np.zeros(H.shape, np.float32)
    for t in TEPUI:
        cx, cz = t["c"]
        rr = t["R"] * t["aspect"] * 1.4 + t["talus"] + 40
        i0, i1, j0, j1 = window(g, cx, cz, rr)
        Xs = g.x[i0:i1][None, :]
        Zs = g.z[j0:j1][:, None]
        sub = H[j0:j1, i0:i1]
        gref = float(np.median(sub))
        prof, rho, top = tepui_profile(Xs, Zs, t, gref)
        H[j0:j1, i0:i1] = np.maximum(sub, prof)
        feats[t["name"]] = dict(gref=gref, top=float(np.median(top[rho < -30])) if (rho < -30).any() else gref + t["top"])
        log("Tepui", t["name"], "Grund", round(gref, 1), "Plateau", round(feats[t["name"]]["top"], 1))
    # --- Felsnadeln ---
    for sp in SPIRES:
        name, sx, sz, R, Hs = sp
        i0, i1, j0, j1 = window(g, sx, sz, R * 2.2)
        Xs = g.x[i0:i1][None, :]
        Zs = g.z[j0:j1][:, None]
        sub = H[j0:j1, i0:i1]
        gref = float(np.percentile(sub, 30))
        H[j0:j1, i0:i1] = np.maximum(sub, spire_profile(Xs, Zs, sp, gref))
        feats[name] = dict(gref=gref, top=gref + Hs)

    # --- Spielflaechen einebnen ---
    log("Spielflaechen")
    side_camp = 1.0 if bilinear(F["d"], g, 0.0, 0.0) > 0 else -1.0
    south = F["d"] * side_camp  # > 0 auf der Lagerseite
    hw_pix = np.interp(np.maximum(F["s"], 0), rv["s"], rv["half"])
    on_camp_side = sm(-5.0, 25.0, south - hw_pix)
    X = g.X
    Z = g.Z
    r0 = np.hypot(X, Z)
    w_res = 1.0 - sm(RESERVE_RADIUS, RESERVE_RADIUS + FLAT_MARGIN, r0)
    w_res = np.maximum(w_res, rect_w(X, Z, BAULAND_RECT, FLAT_MARGIN))
    w_res = np.maximum(w_res, rect_w(X, Z, RUNWAY_RECT, FLAT_MARGIN * 0.7))
    w_res = w_res * on_camp_side
    H = H * (1.0 - w_res)
    # Dorf-Terrasse
    vil = village_frame(rv)
    feats["village"] = vil
    u, v = village_uv(X, Z, vil)
    vw = rect_uv_w(u, v, vil, 45.0)
    vterr = VILLAGE_TERRACE[0] + (VILLAGE_TERRACE[1] - VILLAGE_TERRACE[0]) * sm(-5.0, VILLAGE_SIZE[1], v) \
        + 0.6 * np.sin(u / 37.0) * sm(10, 60, v)
    del u, v

    # --- Hauptfluss einschneiden ---
    log("Hauptfluss")
    H, river_info = carve_main_river(H, g, F, rv)
    feats.update(river_info)
    # Dorf-Terrasse nach dem Einschneiden: Wasser bleibt Wasser, das Ufer wird zur Kaimauer-Boeschung
    hwp = np.interp(np.maximum(F["s"], 0), rv["s"], rv["half"])
    keep_land = sm(hwp + 3.0, hwp + 12.0, F["dist"])
    vwk = vw * keep_land
    H = H * (1.0 - vwk) + vterr * vwk
    feats["sand_main"] = feats["sand_main"] & ~(vwk > 0.2)
    del hwp, keep_land, vwk
    # Altarm
    oxp = np.array([(OXBOW["c"][0] + OXBOW["r"] * math.cos(math.radians(a)),
                     OXBOW["c"][1] + OXBOW["r"] * math.sin(math.radians(a)))
                    for a in np.linspace(OXBOW["a0"], OXBOW["a1"], 60)])
    oxp = resample(catmull(oxp, 4.0), 8.0)
    Fo = field_up(poly_field(gm, oxp, 200.0), ups)
    sarr = cumlen(oxp)
    half_ox = OXBOW["half"] * (0.55 + 0.45 * np.sin(np.linspace(0, math.pi, len(sarr))))
    carve_channel(H, Fo, np.full(len(sarr), WATER_LEVEL), sarr, half_ox, OXBOW["depth"], 0.12, 200.0, levee=False)
    feats["oxbow"] = dict(points=oxp)
    # Suempfe
    swamp = np.zeros(H.shape, np.float32)
    for (sx, sz), sr in SWAMPS:
        i0, i1, j0, j1 = window(g, sx, sz, sr * 1.6)
        Xs = g.x[i0:i1][None, :]
        Zs = g.z[j0:j1][:, None]
        nn = fbm(Xs, Zs, 70.0, 3, SEED + 60)
        w = sm(sr * 1.5, sr * 0.6, np.hypot(Xs - sx, Zs - sz) * (1.0 + 0.25 * nn))
        tgt = -2.15 + 0.7 * fbm(Xs, Zs, 40.0, 3, SEED + 61)
        sub = H[j0:j1, i0:i1]
        H[j0:j1, i0:i1] = np.where(sub > tgt, sub * (1 - w) + tgt * w, sub)
        swamp[j0:j1, i0:i1] = np.maximum(swamp[j0:j1, i0:i1], w)

    # --- Nebenfluss mit Schlucht ---
    log("Nebenfluss")
    trib = build_tributary(H, g, gm, ups, rv)
    feats["tributary"] = trib
    # --- Tepui-Baeche ---
    log("Tepui-Baeche")
    tstreams = build_tepui_streams(H, g, gm, ups, rv, feats)
    feats["tepui_streams"] = tstreams

    # --- Wege ---
    log("Wege")
    paths = build_paths(H, g, gm, ups, rv, vil, w_res)
    feats["paths"] = paths

    # Flaechen exakt nachziehen (Lager, Reserve)
    camp = rect_w(X, Z, CAMP_RECT, 0.0) > 0.999
    H = np.where(camp, 0.0, H)

    # Steg am Lager und Anleger am Dorf
    zz = np.arange(0.0, -150.0, -1.0)
    hz = bilinear(H, g, np.zeros_like(zz), zz)
    k_bank = int(np.argmax(hz < WATER_LEVEL))
    feats["jetty"] = dict(a=np.array([0.0, zz[max(k_bank - 8, 0)]]), b=np.array([0.0, zz[k_bank] - 22.0]))
    feats["village_landing"] = dict(a=village_world(vil, 0.0, -2.0), b=village_world(vil, 0.0, -26.0))
    t0 = TEPUI[0]
    pool0 = feats["tepui_streams"]["falls"][0]["pool"]["c"]
    trp = feats["tributary"]
    fm = trp["L"] - trp["s"]
    g_rim = trp["p"][int(np.argmin(np.abs(fm - 520.0)))]
    feats["viewpoints"] = {
        "viewpoint_lookout_hill": tuple(LOOKOUT_HILL[0]),
        "viewpoint_tepui_plateau": (t0["c"][0] - 110.0, t0["c"][1] - 30.0),
        "viewpoint_waterfall_basin": (float(pool0[0]) - 60.0, float(pool0[1]) - 20.0),
        "viewpoint_gorge_rim": (float(g_rim[0]) + 45.0, float(g_rim[1])),
    }
    H = np.nan_to_num(H, nan=0.0).astype(np.float32)
    return dict(g=g, gm=gm, gl=gl, ups=ups, H=H, rv=rv, F=F, feats=feats, swamp=swamp,
                acc_low=acc, w_res=w_res.astype(np.float32), vw=vw.astype(np.float32))


def window(g, cx, cz, rr):
    i0 = max(0, int((cx - rr + MAP_HALF) / g.cell))
    i1 = min(g.n, int((cx + rr + MAP_HALF) / g.cell) + 2)
    j0 = max(0, int((cz - rr + MAP_HALF) / g.cell))
    j1 = min(g.n, int((cz + rr + MAP_HALF) / g.cell) + 2)
    return i0, i1, j0, j1


def rect_w(X, Z, rect, margin):
    x0, z0, x1, z1 = rect
    qx = np.maximum(np.maximum(x0 - X, X - x1), 0.0)
    qz = np.maximum(np.maximum(z0 - Z, Z - z1), 0.0)
    dd = np.hypot(qx, qz)
    if margin <= 0:
        return (dd <= 0).astype(np.float64)
    return 1.0 - sm(0.0, margin, dd)


def valley_blend(H, g, F, rv):
    q = ring_q(g.X, g.Z)
    S = np.maximum(F["s"], 0)
    hw = np.interp(S, rv["s"], rv["half"]) + np.interp(S, rv["s"], rv["bar"]) * 0.5
    vw = VALLEY_W_IN + (VALLEY_W_OUT - VALLEY_W_IN) * sm(0.95, 1.6, q)
    fp = 0.9 + 1.1 * fbm(g.X, g.Z, 260.0, 3, SEED + 30)
    v = 1.0 - sm(hw + 25.0, hw + 25.0 + vw, F["dist"])
    return H * (1.0 - v) + fp * v


def village_frame(rv):
    s_v = rv["s_camp"] + VILLAGE_S_OFFSET
    c = river_point(rv, s_v)
    t = river_tangent(rv, s_v)
    nrm = np.array([-t[1], t[0]])
    # Lagerseite bestimmen: Ursprung relativ zum Fluss am Lager
    pc = river_point(rv, rv["s_camp"])
    tc = river_tangent(rv, rv["s_camp"])
    nc = np.array([-tc[1], tc[0]])
    side = 1.0 if np.dot(np.array([0.0, 0.0]) - pc, nc) > 0 else -1.0
    inl = nrm * side
    half = float(np.interp(s_v, rv["s"], rv["half"]))
    bar = float(np.interp(s_v, rv["s"], rv["bar"]))
    base = c + inl * (half + 0.5 * bar + 14.0)
    return dict(s=float(s_v), origin=base, along=-t, inland=inl, river_side_edge=half)


def village_uv(X, Z, vil):
    o = vil["origin"]
    a = vil["along"]
    n = vil["inland"]
    dx = X - o[0]
    dz = Z - o[1]
    return dx * a[0] + dz * a[1], dx * n[0] + dz * n[1]


def village_world(vil, u, v):
    o = vil["origin"]
    return o + vil["along"] * u + vil["inland"] * v


def rect_uv_w(u, v, vil, margin):
    hu = VILLAGE_SIZE[0] * 0.5
    qx = np.maximum(np.abs(u) - hu, 0.0)
    qz = np.maximum(np.maximum(-v, v - VILLAGE_SIZE[1]), 0.0)
    if margin <= 0:
        return (np.hypot(qx, qz) <= 0).astype(np.float64)
    return 1.0 - sm(0.0, margin, np.hypot(qx, qz))


def carve_main_river(H, g, F, rv):
    S = np.maximum(F["s"], 0.0)
    kap = np.interp(S, rv["s"], rv["kap"])
    hw = np.interp(S, rv["s"], rv["half"])
    B = np.interp(S, rv["s"], rv["bar"])
    D = np.interp(S, rv["s"], rv["depth"])
    sgn = np.where(kap >= 0, 1.0, -1.0)
    t = F["d"] * sgn  # + = Innenseite
    outer = -hw
    inner = hw - np.minimum(0.55 * B, 0.8 * hw)
    cen = 0.5 * (outer + inner)
    half = 0.5 * (inner - outer)
    u = (t - cen) / half
    bed = WATER_LEVEL - D * np.clip(1.0 - u * u, 0, 1) * (1.0 - 0.35 * np.clip(u, -1, 1)) - 0.05
    kf = sm(0.0006, 0.004, np.abs(kap))
    s_out = 0.32 + 0.55 * kf
    s_in = 0.30 - 0.27 * sm(5.0, 40.0, B)
    zin = np.maximum(t - inner, 0.0)
    bar_len = np.maximum(B * 0.8, 6.0)
    up_in = WATER_LEVEL + 0.12 + np.minimum(zin, bar_len) * s_in + np.maximum(zin - bar_len, 0.0) * 0.35
    prof = np.where(t < outer, WATER_LEVEL + (outer - t) * s_out, np.where(t > inner, up_in, bed))
    # Lager: flache Boeschung Richtung Sueden
    near = np.exp(-((S - rv["s_camp"]) / 260.0) ** 2) * (np.hypot(g.X, g.Z) < 500)
    prof = np.where(near > 0.01, np.minimum(prof, prof * (1 - near) + near * (WATER_LEVEL + 0.12 + np.maximum(np.abs(F["d"]) - hw, 0) * 0.1)), prof)
    del zin
    sand = (t > inner - 2.0) & (t < inner + B * 0.75 + 4.0) & (B > 8.0)
    reach = hw + B + 60.0
    wcut = (1.0 - sm(reach, reach + 80.0, F["dist"])) * (F["s"] >= 0)
    H = H * (1.0 - wcut) + np.minimum(H, prof) * wcut
    # Insel
    pi = river_point(rv, rv["s_isl"])
    ti = river_tangent(rv, rv["s_isl"])
    du = (g.X - pi[0]) * ti[0] + (g.Z - pi[1]) * ti[1]
    dv = -(g.X - pi[0]) * ti[1] + (g.Z - pi[1]) * ti[0]
    e = np.hypot(du / 80.0, dv / 21.0)
    isl = -4.5 + 6.2 * sm(1.3, 0.55, e) + 0.6 * fbm(g.X, g.Z, 30.0, 2, SEED + 70) * sm(1.0, 0.5, e)
    H = np.maximum(H, np.where(e < 1.6, isl, -1e4))
    isl_sand = (e > 0.72) & (e < 1.18)
    # Furt quer ueber die Insel
    ford = (np.abs(du) < 7.0) & (np.abs(dv) < 120.0)
    H = np.where(ford & (H < WATER_LEVEL - 0.45), WATER_LEVEL - 0.45, H)
    info = dict(sand_main=sand | isl_sand,
                island=dict(c=pi, t=ti),
                ford=dict(a=pi + np.array([-ti[1], ti[0]]) * 110.0, b=pi - np.array([-ti[1], ti[0]]) * 110.0,
                          depth=0.45))
    return H, info


def build_tributary(H, g, gm, ups, rv):
    p = np.array(TRIB_POINTS, np.float64)
    # bis zur Flussmitte verlaengern
    last = p[-1]
    dd = np.hypot(rv["p"][:, 0] - last[0], rv["p"][:, 1] - last[1])
    k = int(np.argmin(dd))
    p = np.vstack([p, rv["p"][k]])
    p = resample(catmull(p, 4.0), 4.0)
    p = smooth_line(p, 6, 2)
    p = resample(p, 4.0)
    s = cumlen(p)
    L = s[-1]
    sm_ = L - s  # m ab Muendung
    lv = np.empty_like(s)
    for i, x in enumerate(sm_):
        lv[i] = trib_level(x)
    half = np.where((sm_ > TRIB_GORGE[0]) & (sm_ < TRIB_GORGE[1]), 7.0, 9.5)
    half = np.where(sm_ > 1100, 6.0, half)
    half = smooth1(half, 5, 2)
    depth = np.where(sm_ < 200, 2.0, 1.4)
    gorge = sm(TRIB_GORGE[0], TRIB_GORGE[0] + 60, sm_) * sm(TRIB_GORGE[1], TRIB_GORGE[1] - 60, sm_)
    gd = 13.0 + 22.0 * np.sin(np.clip((sm_ - TRIB_GORGE[0]) / (TRIB_GORGE[1] - TRIB_GORGE[0]), 0, 1) * math.pi) ** 0.8
    bank_slope = 0.75 + 4.5 * gorge
    F = field_up(poly_field(gm, resample(p, 12.0), 400.0), ups)
    # Hoehenruecken ueber der Schlucht
    m = (F["s"] >= 0) & (F["dist"] < 400)
    S = F["s"][m]
    lat = F["dist"][m]
    sm_pix = L - S
    gw = np.interp(S, s, gorge)
    lv_s = smooth1(lv, 25, 3)
    top = np.interp(S, s, lv_s) + np.interp(S, s, gd)
    rid = top - np.maximum(lat - 45.0, 0.0) * 0.42
    h = H[m]
    H[m] = np.where(gw > 0.01, np.maximum(h, rid * gw + h * (1 - gw)), h)
    # keine Kerbe in den Hauptfluss hinein
    carve_channel(H, F, lv, s, half, depth, bank_slope, 400.0)
    del sm_pix
    falls = []
    for (sf, hf) in TRIB_FALLS:
        si = L - sf
        pt = np.array([np.interp(si, s, p[:, 0]), np.interp(si, s, p[:, 1])])
        tg = np.array([np.interp(si + 4, s, p[:, 0]), np.interp(si + 4, s, p[:, 1])]) - \
            np.array([np.interp(si - 4, s, p[:, 0]), np.interp(si - 4, s, p[:, 1])])
        tg /= np.linalg.norm(tg)
        falls.append(dict(p=pt, t=tg, top=trib_level(sf + 1.0), bottom=trib_level(sf - 1.0),
                          width=2.0 * float(np.interp(si, s, half))))
    return dict(p=p, s=s, level=lv, half=half, F=F, falls=falls, gorge=gorge, L=L)


def trib_level(x):
    """Wasserspiegel des Nebenflusses (m) bei x m ab der Muendung (stufig, monoton)."""
    if x <= 280.0:
        return WATER_LEVEL + (1.0 - WATER_LEVEL) * (x / 280.0)
    # Stufen: unterhalb der Kante sanft, oberhalb plus Fallhoehe
    cur = 1.0
    last = 280.0
    for (sf, hf) in TRIB_FALLS:
        if x < sf:
            return cur + (x - last) * 0.025
        cur = cur + (sf - last) * 0.025 + hf
        last = sf
    if x < 1000.0:
        return cur + (x - last) * 0.05
    cur = cur + (1000.0 - last) * 0.05
    return cur + (x - 1000.0) * 0.075


def build_tepui_streams(H, g, gm, ups, rv, feats):
    t = TEPUI[0]
    cx, cz = t["c"]
    top = feats[t["name"]]["top"]
    out = []
    pool_main = None
    for fi, fall in enumerate(TEPUI_FALLS):
        a = math.radians(fall["angle"])
        dirv = np.array([math.cos(a), math.sin(a)])
        # Kante entlang des Strahls suchen
        rr = np.arange(0.0, 600.0, 2.0)
        pts = np.array([cx, cz]) + rr[:, None] * dirv
        hh = bilinear(H, g, pts[:, 0], pts[:, 1])
        k_edge = int(np.argmax(hh < top - 30.0))
        rim = pts[max(k_edge - 2, 0)]
        foot = pts[min(k_edge + 6, len(pts) - 1)]
        pool_c = np.array([cx, cz]) + (rr[k_edge] + 26.0 + 8.0 * fi) * dirv
        pool_r = 30.0 if fi == 0 else 16.0
        talus_h = float(bilinear(H, g, pool_c[0], pool_c[1]))
        pool_level = talus_h - (7.0 if fi == 0 else 4.0)
        # Becken
        i0, i1, j0, j1 = window(g, pool_c[0], pool_c[1], pool_r * 4)
        Xs = g.x[i0:i1][None, :]
        Zs = g.z[j0:j1][:, None]
        dp = np.hypot(Xs - pool_c[0], Zs - pool_c[1])
        prof = np.where(dp < pool_r, pool_level - 4.0 * (1 - (dp / pool_r) ** 2) - 0.3,
                        pool_level + 0.4 + (dp - pool_r) * 0.85)
        H[j0:j1, i0:i1] = np.minimum(H[j0:j1, i0:i1], prof)
        # Plateau-Bach zur Kante
        inner = np.array([cx, cz]) + max(rr[k_edge] - 170.0, 20.0) * dirv + np.array([-dirv[1], dirv[0]]) * 40.0
        plat = resample(catmull([inner, (inner + rim) * 0.5 + np.array([-dirv[1], dirv[0]]) * 18.0, rim], 2.0), 3.0)
        lvp = np.linspace(top - 1.2, top - 2.4, len(plat))
        Fp = field_up(poly_field(gm, plat, 80.0), ups)
        carve_channel(H, Fp, lvp, cumlen(plat), 3.0 if fi == 0 else 2.0, 1.0, 0.5, 80.0)
        fall_info = dict(name=fall["name"], top_p=rim, bottom_p=pool_c - dirv * pool_r * 0.4,
                         top=float(lvp[-1]), bottom=float(pool_level), width=fall["width"],
                         pool=dict(c=pool_c, r=pool_r, level=float(pool_level)),
                         plateau_stream=dict(p=plat, level=lvp))
        out.append(fall_info)
        if fi == 0:
            pool_main = (pool_c, pool_level)
    # Abfluss vom Hauptbecken zum Fluss (Richtung Norden/Nordwesten)
    pc, pl = pool_main
    tgt_s = rv["s_camp"] - 520.0
    tgt = river_point(rv, tgt_s)
    ctrl = [pc, pc + (tgt - pc) * 0.33 + np.array([-60.0, 0.0]), pc + (tgt - pc) * 0.7 + np.array([40.0, 0.0]), tgt]
    sp = resample(catmull(ctrl, 3.0), 3.0)
    sp = smooth_line(sp, 4, 2)
    sp = resample(sp, 3.0)
    lv = stream_levels_from_terrain(H, g, sp, pl - 0.2)
    Fs = field_up(poly_field(gm, resample(sp, 8.0), 160.0), ups)
    carve_channel(H, Fs, lv, cumlen(sp), 5.5, 1.3, 0.55, 160.0)
    # Nebenbecken -> in den Abfluss
    pc2, pl2 = out[1]["pool"]["c"], out[1]["pool"]["level"]
    jidx = int(len(sp) * 0.25)
    ctrl2 = [pc2, (pc2 + sp[jidx]) * 0.5 + np.array([0.0, -30.0]), sp[jidx]]
    sp2 = resample(catmull(ctrl2, 3.0), 3.0)
    lv2 = stream_levels_from_terrain(H, g, sp2, pl2 - 0.2, end_level=float(lv[jidx]))
    Fs2 = field_up(poly_field(gm, resample(sp2, 8.0), 120.0), ups)
    carve_channel(H, Fs2, lv2, cumlen(sp2), 3.0, 0.9, 0.55, 120.0)
    return dict(falls=out, outflow=dict(p=sp, level=lv), branch=dict(p=sp2, level=lv2))


def grade_profile(H, g, pts, max_grade, smooth_r=8, fixed=None, fix_ends=False, fix_start=False):
    """Hoehenprofil entlang einer Linie: geglaettet und auf max_grade begrenzt. fixed: Maske
    der Punkte mit Hoehe 0 (ebene Spielflaechen); fix_ends: Enden behalten die Gelaendehoehe."""
    raw = bilinear(H, g, pts[:, 0], pts[:, 1])
    hs = smooth1(raw.copy(), smooth_r, 3)
    keep = np.zeros(len(hs), bool)
    if fixed is not None:
        hs[fixed] = 0.0
        keep |= fixed
    if fix_ends:
        hs[0], hs[-1] = raw[0], raw[-1]
        keep[0] = keep[-1] = True
    if fix_start:
        hs[0] = raw[0]
        keep[0] = True
    ds = np.diff(cumlen(pts))
    for _ in range(6):
        for i in range(1, len(hs)):
            if keep[i]:
                continue
            lim = max_grade * ds[i - 1]
            hs[i] = min(max(hs[i], hs[i - 1] - lim), hs[i - 1] + lim)
        for i in range(len(hs) - 2, -1, -1):
            if keep[i]:
                continue
            lim = max_grade * ds[i]
            hs[i] = min(max(hs[i], hs[i + 1] - lim), hs[i + 1] + lim)
    return hs


def apply_corridor(H, F, s_arr, prof, half, blend):
    m = (F["s"] >= 0) & (F["dist"] < half + blend)
    tgt = np.interp(F["s"][m], s_arr, prof)
    w = 1.0 - sm(half, half + blend, F["dist"][m])
    H[m] = H[m] * (1 - w) + tgt * w


def build_paths(H, g, gm, ups, rv, vil, w_res):
    out = {}

    def flat_at(pts):
        return bilinear(w_res, g, pts[:, 0], pts[:, 1]) > 0.999

    # Gassen + Promenade im Dorf
    lanes = {
        "lane_promenade": [(-85.0, 6.0), (-40.0, 7.0), (0.0, 5.5), (45.0, 7.0), (85.0, 6.0)],
        "lane_west": [(-58.0, 6.3), (-48.0, 38.0), (-30.0, 72.0), (-38.0, 112.0)],
        "lane_middle": [(8.0, 5.6), (20.0, 34.0), (4.0, 62.0), (16.0, 108.0)],
        "lane_east": [(62.0, 6.5), (50.0, 44.0), (66.0, 84.0)],
    }
    for name, uv in lanes.items():
        wpts = np.array([village_world(vil, u, v) for (u, v) in uv])
        lp = resample(catmull(wpts, 2.0), 2.0)
        prof = grade_profile(H, g, lp, 0.048, smooth_r=4, fix_start=(name != "lane_promenade"))
        Fl = poly_field(g, resample(lp, 4.0), 25.0)
        apply_corridor(H, Fl, cumlen(lp), prof, 2.2 if name != "lane_promenade" else 4.0, 5.0)
        out[name] = dict(p=lp, width=4.0 if name != "lane_promenade" else 8.0, F=Fl)
    # Uferpfad Lager -> Dorf (Suedufer), endet am lagerseitigen Ende der Promenade
    pc = river_point(rv, rv["s_camp"])
    tc = river_tangent(rv, rv["s_camp"])
    nc = np.array([-tc[1], tc[0]])
    side = 1.0 if np.dot(-pc, nc) > 0 else -1.0
    ss = np.linspace(rv["s_camp"] + 60.0, vil["s"] - 130.0, 36)
    pts = [np.array([-30.0, -12.0])]
    for s_ in ss:
        p = river_point(rv, s_)
        t = river_tangent(rv, s_)
        n = np.array([-t[1], t[0]]) * side
        hw = float(np.interp(s_, rv["s"], rv["half"]))
        b = float(np.interp(s_, rv["s"], rv["bar"]))
        k = float(np.interp(s_, rv["s"], rv["kap"]))
        inner_here = (k * side) > 0
        off = hw + (0.45 * b if inner_here else 0.0) + 24.0
        pts.append(p + n * off)
    pts.append(village_world(vil, VILLAGE_SIZE[0] * 0.5 + 22.0, 8.0))
    pts.append(village_world(vil, 85.0, 6.0))
    pp = resample(catmull(smooth_line(np.array(pts), 2, 2), 3.0), 2.0)
    pp = smooth_line(pp, 5, 3)
    pp = resample(pp, 2.0)
    pp[-1] = village_world(vil, 85.0, 6.0)
    fx = flat_at(pp)
    prof = grade_profile(H, g, pp, 0.045, fixed=fx, fix_ends=True)
    prof = np.where(fx, 0.0, np.maximum(prof, WATER_LEVEL + 1.6))
    Fp = poly_field(g, resample(pp, 4.0), 30.0)
    apply_corridor(H, Fp, cumlen(pp), prof, 2.5, 7.0)
    out["path_camp_village"] = dict(p=pp, width=3.0, F=Fp)
    # Strassen-Reserven
    for name, pts in ROAD_RESERVE.items():
        pts = [tuple(q) for q in pts]
        to_village = name == "road_west_village"
        if to_village:
            pts[-1] = tuple(village_world(vil, VILLAGE_SIZE[0] * 0.5 + 6.0, 45.0))
        lp = resample(catmull(np.array(pts), 3.0), 3.0)
        fx = flat_at(lp)
        if to_village:
            fx[-1] = False
        prof = grade_profile(H, g, lp, 0.045, smooth_r=10, fixed=fx, fix_ends=to_village)
        if to_village:
            prof[0] = 0.0
        Fr = poly_field(g, resample(lp, 6.0), 40.0)
        apply_corridor(H, Fr, cumlen(lp), prof, 4.0, 12.0)
        out[name] = dict(p=lp, width=8.0, F=Fr, reserve=True)
    return out


# =============================================================================================
# Masken
# =============================================================================================
def slope_deg(H, cell):
    gz, gx = np.gradient(H.astype(np.float64), cell)
    return np.degrees(np.arctan(np.hypot(gx, gz)))


def water_surface(G):
    """Wasserspiegel je Pixel (NaN = kein Wasser) auf dem vollen Raster."""
    H = G["H"]
    WL = np.full(H.shape, np.nan, np.float32)
    WL[H < WATER_LEVEL] = WATER_LEVEL
    flow_mask = np.zeros(H.shape, bool)
    f = G["feats"]
    tr = f["tributary"]
    F = tr["F"]
    m = (F["s"] >= 0) & (F["dist"] < np.interp(np.maximum(F["s"], 0), tr["s"], tr["half"]) + 1.0)
    lv = np.interp(F["s"], tr["s"], tr["level"])
    sel = m & (H < lv)
    WL[sel] = np.maximum(np.nan_to_num(WL[sel], nan=-1e9), lv[sel])
    flow_mask |= sel
    ts = f["tepui_streams"]
    for st in (ts["outflow"], ts["branch"]):
        pass
    for fall in ts["falls"]:
        pc = fall["pool"]["c"]
        r = fall["pool"]["r"]
        i0, i1, j0, j1 = window(G["g"], pc[0], pc[1], r + 4)
        Xs = G["g"].x[i0:i1][None, :]
        Zs = G["g"].z[j0:j1][:, None]
        inside = np.hypot(Xs - pc[0], Zs - pc[1]) < r + 2
        sub = H[j0:j1, i0:i1]
        sel = inside & (sub < fall["pool"]["level"])
        WL[j0:j1, i0:i1][sel] = fall["pool"]["level"]
    return WL, flow_mask


def finish(G):
    """Wasser, Masken, Biome, Nebel, Feuchte, Fliessrichtung, Umgebungsverdeckung."""
    H = G["H"]
    f = G["feats"]
    log("Wasser")
    WL, flow_mask = water_surface(G)
    ts = f["tepui_streams"]
    for st, hw in ((ts["outflow"], 5.5), (ts["branch"], 3.0)):
        Fs = field_up(poly_field(G["gm"], resample(st["p"], 8.0), 30.0), G["ups"])
        st["F"] = Fs
        st["half"] = hw
        sarr = cumlen(st["p"])
        m = (Fs["s"] >= 0) & (Fs["dist"] < hw + 1.0)
        lv = np.interp(Fs["s"], sarr, st["level"])
        sel = m & (H < lv)
        WL[sel] = np.fmax(WL[sel], lv[sel])
        flow_mask |= sel
    for fall in ts["falls"]:
        st = fall["plateau_stream"]
        Fs = field_up(poly_field(G["gm"], st["p"], 20.0), G["ups"])
        st["F"] = Fs
        sarr = cumlen(st["p"])
        m = (Fs["s"] >= 0) & (Fs["dist"] < 4.0)
        lv = np.interp(Fs["s"], sarr, st["level"])
        sel = m & (H < lv)
        WL[sel] = np.fmax(WL[sel], lv[sel])
        flow_mask |= sel
    depth = np.where(np.isnan(WL), 0.0, np.maximum(WL - H, 0.0)).astype(np.float32)
    rvF = G["F"]
    hw_main = np.interp(np.maximum(rvF["s"], 0), G["rv"]["s"], G["rv"]["half"])
    main_flow = (depth > 0) & (rvF["dist"] < hw_main + 40.0) & (np.abs(np.nan_to_num(WL) - WATER_LEVEL) < 0.01)
    flow_mask |= main_flow
    G["WL"] = WL
    G["depth"] = depth
    G["flow_mask"] = flow_mask
    G["main_flow"] = main_flow
    build_masks(G)
    return G


def _sub(G):
    k = (G["g"].n - 1) // (N_MASK - 1) if G["g"].n > N_MASK else 1
    return k


def build_masks(G):
    log("Masken")
    g, gm = G["g"], G["gm"]
    f = G["feats"]
    k = _sub(G)

    def sub(a):
        return a[::k, ::k] if k > 1 else a

    cell = g.cell * k
    Hm = sub(G["H"]).astype(np.float64)
    dep = sub(G["depth"])
    wet = dep > 0.0
    sl = slope_deg(Hm, cell)
    n = Hm.shape[0]
    Xm = (-MAP_HALF + cell * np.arange(n))[None, :]
    Zm = (-MAP_HALF + cell * np.arange(n))[:, None]
    nz = fbm(Xm, Zm, 90.0, 3, SEED + 300)
    rock = sm(40.0, 50.0, sl)
    rock = np.maximum(rock, sm(1060.0, 1110.0, Hm + 40 * nz))
    for sp in SPIRES:
        dsp = np.hypot(Xm - sp[1], Zm - sp[2])
        rock = np.maximum(rock, 1.0 - sm(sp[3] * 0.9, sp[3] * 1.15, dsp))
    rock = np.where(wet, 0.0, rock)
    nearw = blur(wet.astype(np.float32), 2, 2)
    swamp = sub(G["swamp"])
    sand = sub(f["sand_main"]).astype(np.float32)
    sand = np.where((Hm > WATER_LEVEL - 0.2) & (Hm < WATER_LEVEL + 2.2), sand, 0.0)
    shore = (nearw > 0.03) & ~wet & (Hm < WATER_LEVEL + 2.0)
    sand = np.maximum(sand, np.where(shore & (swamp < 0.3) & (sl < 12), 0.55, 0.0))
    sand = np.maximum(sand, np.where(wet & sub(G["flow_mask"]) & ~sub(G["main_flow"]), 0.6, 0.0))
    mud = np.where(shore, 0.8, 0.0) * (1.0 - sand)
    mud = np.maximum(mud, swamp * 0.75)
    # Wege
    path = np.zeros(Hm.shape, np.float32)
    reserve = np.zeros(Hm.shape, np.float32)
    for name, pth in f["paths"].items():
        F = pth["F"]
        dd = sub(F["dist"])
        ss = sub(F["s"])
        hw = pth["width"] * 0.5
        v = np.where(ss >= 0, 1.0 - sm(hw - 0.5, hw + 1.5, dd), 0.0)
        if pth.get("reserve"):
            reserve = np.maximum(reserve, v)
        else:
            path = np.maximum(path, v)
    vil = f["village"]
    u, v = village_uv(Xm, Zm, vil)
    plaza = 1.0 - sm(13.0, 16.0, np.hypot(u - 10.0, v - 56.0))
    path = np.maximum(path, plaza)
    rock = np.where(path > 0.5, 0.0, rock)
    G["mask_rock"], G["mask_mud"], G["mask_path"], G["mask_sand"] = rock, mud, path, sand
    G["mask_reserve"] = reserve
    G["slope_m"] = sl
    G["Hm"] = Hm
    G["dep_m"] = dep
    G["cell_m"] = cell
    G["XZm"] = (Xm, Zm)
    G["vil_uv"] = (u, v)
    build_biome(G)
    build_water_tex(G)
    build_atmos(G)


def build_biome(G):
    log("Biome")
    f = G["feats"]
    Hm, dep = G["Hm"], G["dep_m"]
    Xm, Zm = G["XZm"]
    k = _sub(G)
    nz = fbm(Xm, Zm, 140.0, 3, SEED + 310)
    b = np.zeros(Hm.shape, np.uint8)
    nearw = blur((dep > 0).astype(np.float32), 25, 2)
    dist_r = G["F"]["dist"][::k, ::k]
    flooded = (Hm < 2.4 + 1.2 * nz) & ((dist_r < 260.0) | (nearw > 0.05))
    b[flooded] = 1
    b[Hm > 355.0 + 45.0 * nz] = 3
    for t in TEPUI:
        top = f[t["name"]]["top"]
        cx, cz = t["c"]
        near = np.hypot(Xm - cx, Zm - cz) < t["R"] * t["aspect"] * 1.3
        b[near & (Hm > top - 45.0)] = 3
    sw = G["swamp"][::k, ::k]
    b[(sw > 0.45) & (Hm < 1.0)] = 2
    b[G["mask_rock"] > 0.5] = 4
    b[Hm > 1120.0 + 60.0 * nz] = 5
    b[G["mask_sand"] > 0.7] = 6
    u, v = G["vil_uv"]
    b[rect_uv_w(u, v, f["village"], 0.0) > 0.999] = 7
    # Uferstreifen vor dem Dorf (Promenade, Anleger) baumfrei
    b[(np.abs(u) <= VILLAGE_SIZE[0] * 0.5) & (v < 0.0) & (v > -60.0) & (dep <= 0.3) & (G["mask_sand"] < 0.7)] = 7
    b[rect_w(Xm, Zm, CAMP_RECT, 0.0) > 0.999] = 8
    # Lichtung reicht bis ans Ufer (Steg, flache Boeschung)
    shore = (np.abs(Xm) <= 28.0) & (Zm < CAMP_RECT[1]) & (Zm > CAMP_RECT[1] - 60.0) & (dep <= 0.3)
    b[shore & (G["mask_sand"] < 0.7)] = 8
    b[dep > 0.3] = 9
    G["biome_m"] = b


def build_water_tex(G):
    log("Wasser-Texturen")
    f = G["feats"]
    Xm, Zm = G["XZm"]
    dep = G["dep_m"]
    k = _sub(G)
    flow_m = G["flow_mask"][::k, ::k]
    fall = np.zeros(dep.shape, np.float32)
    spray = np.zeros(dep.shape, np.float32)
    falls = []
    for fa in f["tepui_streams"]["falls"]:
        falls.append((np.asarray(fa["top_p"]), np.asarray(fa["bottom_p"]), fa["width"],
                      75.0 if fa["width"] > 10 else 40.0, 1.0))
    for fa in f["tributary"]["falls"]:
        falls.append((fa["p"] - fa["t"] * 3.0, fa["p"] + fa["t"] * 5.0, fa["width"], 30.0, 0.8))
    for (a, bpt, w, rs, amp) in falls:
        ab = bpt - a
        L2 = float(ab @ ab) + 1e-9
        t = np.clip(((Xm - a[0]) * ab[0] + (Zm - a[1]) * ab[1]) / L2, 0, 1)
        dd = np.hypot(Xm - (a[0] + t * ab[0]), Zm - (a[1] + t * ab[1]))
        fall = np.maximum(fall, 1.0 - sm(w * 0.5, w * 0.5 + 3.0, dd))
        spray = np.maximum(spray, amp * (1.0 - sm(0.0, rs, np.hypot(Xm - bpt[0], Zm - bpt[1]))) ** 1.5)
    tr = f["tributary"]
    F = tr["F"]
    ss = F["s"][::k, ::k]
    dd = F["dist"][::k, ::k]
    grad = smooth1(np.abs(np.gradient(tr["level"])) / 4.0, 3, 1)
    gpix = np.interp(ss, tr["s"], grad)
    rap = np.where((ss >= 0) & (dep > 0) & (dd < 12), sm(0.01, 0.04, gpix) * 0.35, 0.0)
    spray = np.maximum(spray, rap)
    G["water_rgba"] = (np.clip(dep / 12.0, 0, 1), flow_m.astype(np.float32), fall, spray)
    G["falls_list"] = falls


def build_atmos(G):
    log("Nebel, Feuchte, Fliessrichtung")
    Hm = G["Hm"]
    dep = G["dep_m"]
    H8 = Hm[::2, ::2]
    d8_ = dep[::2, ::2]
    n8 = H8.shape[0]
    cell8 = G["cell_m"] * 2
    X8 = (-MAP_HALF + cell8 * np.arange(n8))[None, :]
    Z8 = (-MAP_HALF + cell8 * np.arange(n8))[:, None]
    wet = (d8_ > 0).astype(np.float32)
    nearw = np.clip(blur(wet, 6, 2) * 3.0, 0, 1)
    low = np.clip((blur(H8.astype(np.float32), 30, 2) - H8) / 45.0, 0, 1)
    cloud = sm(280.0, 420.0, H8) * sm(1050.0, 850.0, H8) * (0.55 + 0.45 * fbm(X8, Z8, 600.0, 3, SEED + 320))
    spray = G["water_rgba"][3][::2, ::2]
    lowland = sm(25.0, 2.0, H8) * 0.35
    fog = np.clip(0.55 * nearw + 0.55 * low + 0.6 * cloud + lowland + 0.9 * blur(spray, 2, 1), 0, 1)
    fog = blur(fog.astype(np.float32), 2, 2)
    acc = G["acc_low"]
    while acc.shape[0] < n8:
        acc = up2(acc)
    if acc.shape[0] != n8:
        r = (acc.shape[0] - 1) // (n8 - 1)
        acc = acc[::r, ::r]
    sl = np.radians(np.maximum(slope_deg(H8, cell8), 0.5))
    twi = np.log(acc / cell8 / np.tan(sl))
    twi = np.clip((twi - 4.0) / 8.0, 0, 1)
    k8 = (G["g"].n - 1) // (n8 - 1)
    sw = G["swamp"][::k8, ::k8]
    hum = np.clip(0.45 * twi + 0.5 * nearw + 0.7 * sw + 0.25 * low + 0.3 * sm(40.0, 0.0, H8), 0, 1)
    hum = blur(hum.astype(np.float32), 1, 2)
    vx = np.zeros(H8.shape, np.float32)
    vz = np.zeros(H8.shape, np.float32)
    spd = np.zeros(H8.shape, np.float32)

    def put(F, mask, speed):
        tx = F["tx"][::k8, ::k8]
        tz = F["tz"][::k8, ::k8]
        sp = np.broadcast_to(np.asarray(speed, np.float32), tx.shape)
        vx[mask] = (tx * sp)[mask]
        vz[mask] = (tz * sp)[mask]
        spd[mask] = sp[mask]

    f = G["feats"]
    put(G["F"], G["main_flow"][::k8, ::k8], 0.35)
    tr = f["tributary"]
    trm = (tr["F"]["s"][::k8, ::k8] >= 0) & (tr["F"]["dist"][::k8, ::k8] < 14) & (d8_ > 0)
    gl_ = smooth1(np.abs(np.gradient(tr["level"])) / 4.0, 3, 1)
    sp_tr = np.clip(0.45 + 12.0 * np.interp(tr["F"]["s"][::k8, ::k8], tr["s"], gl_), 0.45, 1.0)
    put(tr["F"], trm, sp_tr)
    for st in (f["tepui_streams"]["outflow"], f["tepui_streams"]["branch"]):
        F = st["F"]
        m = (F["s"][::k8, ::k8] >= 0) & (F["dist"][::k8, ::k8] < st["half"] + 4) & (d8_ > 0)
        put(F, m, 0.7)
    G["fog"] = fog
    G["humidity"] = hum
    G["flow"] = (vx, vz, spd)
    log("Umgebungsverdeckung")
    G["ao"] = terrain_ao(Hm, G["cell_m"])


def terrain_ao(H, cell, dirs=16):
    H = H.astype(np.float32)
    dists = [4, 8, 12, 18, 26, 38, 54, 76, 108, 150, 210, 300, 420]
    occ = np.zeros(H.shape, np.float32)
    for k in range(dirs):
        a = 2 * math.pi * k / dirs
        best = np.zeros(H.shape, np.float32)
        for d in dists:
            di = int(round(math.cos(a) * d / cell))
            dj = int(round(math.sin(a) * d / cell))
            if di == 0 and dj == 0:
                continue
            real = math.hypot(di, dj) * cell
            tanv = (shift(H, dj, di) - H) / real
            np.maximum(best, tanv, out=best)
        occ += best / np.sqrt(1.0 + best * best)
    return np.clip(1.0 - occ / dirs, 0.0, 1.0)


# =============================================================================================
# Export, Manifest
# =============================================================================================
BIOME_COLORS = np.array([
    [0.22, 0.45, 0.17], [0.30, 0.50, 0.30], [0.45, 0.55, 0.20], [0.16, 0.35, 0.24], [0.50, 0.47, 0.42],
    [0.96, 0.97, 0.99], [0.90, 0.82, 0.58], [0.80, 0.45, 0.30], [0.75, 0.62, 0.40], [0.20, 0.45, 0.80]])


def enc16(H):
    return np.clip(np.round((H - ENC_MIN) / (ENC_MAX - ENC_MIN) * 65535.0), 0, 65535).astype(np.uint16)


def to_list(p, nd=1):
    return [[round(float(a), nd), round(float(b), nd)] for a, b in np.asarray(p)]


def export(G):
    os.makedirs(OUT_DIR, exist_ok=True)
    H = G["H"]
    log("Export nach", OUT_DIR)
    write_png(os.path.join(OUT_DIR, "heightmap_16.png"), enc16(H), bits=16)
    if HAS_BPY:
        write_exr_bpy(os.path.join(OUT_DIR, "heightmap.exr"), H)
    else:
        log("WARNUNG: heightmap.exr nur mit Blender (bpy) - uebersprungen")
    m = np.stack([G["mask_rock"], G["mask_mud"], G["mask_path"], G["mask_sand"]], -1)
    write_png(os.path.join(OUT_DIR, "masks.png"), q8(m))
    write_png(os.path.join(OUT_DIR, "road_reserve.png"), q8(G["mask_reserve"]))
    write_png(os.path.join(OUT_DIR, "water.png"), q8(np.stack(G["water_rgba"], -1)))
    vx, vz, spd = G["flow"]
    write_png(os.path.join(OUT_DIR, "flow.png"), q8(np.stack([0.5 + 0.5 * vx, 0.5 + 0.5 * vz, spd], -1)))
    b = G["biome_m"][::2, ::2]
    write_png(os.path.join(OUT_DIR, "biome.png"), (b.astype(np.uint16) * BIOME_STEP).astype(np.uint8))
    write_png(os.path.join(OUT_DIR, "fog.png"), q8(G["fog"]))
    write_png(os.path.join(OUT_DIR, "humidity.png"), q8(G["humidity"]))
    write_png(os.path.join(OUT_DIR, "ao.png"), q8(G["ao"]))
    with open(os.path.join(OUT_DIR, "manifest.json"), "w", encoding="utf8") as fh:
        json.dump(manifest(G), fh, indent=1, ensure_ascii=False)
    write_png(os.path.join(CACHE_DIR, "biome_preview.png"), q8(BIOME_COLORS[b]))
    log("Export fertig")


def write_exr_bpy(path, H):
    import bpy
    n = H.shape[0]
    name = "__hm_export"
    if name in bpy.data.images:
        bpy.data.images.remove(bpy.data.images[name])
    img = bpy.data.images.new(name, n, n, alpha=False, float_buffer=True, is_data=True)
    px = np.zeros((n, n, 4), np.float32)
    px[..., 0] = H[::-1]
    px[..., 1] = H[::-1]
    px[..., 2] = H[::-1]
    px[..., 3] = 1.0
    img.pixels.foreach_set(px.ravel())
    sc = bpy.context.scene
    st = sc.render.image_settings
    st.file_format = "OPEN_EXR"
    st.color_depth = "32"
    st.color_mode = "BW"
    st.exr_codec = "ZIP"
    img.save_render(path, scene=sc)
    bpy.data.images.remove(img)
    chk = bpy.data.images.load(path, check_existing=False)
    a = np.empty(n * n * 4, np.float32)
    chk.pixels.foreach_get(a)
    a = a.reshape(n, n, 4)[::-1, :, 0]
    err = float(np.abs(a - H).max())
    bpy.data.images.remove(chk)
    log("EXR Gegenprobe max. Abweichung", err)
    if err > 1e-3:
        raise RuntimeError("EXR-Export weicht ab: %g" % err)


def world_h(G, x, z):
    return float(bilinear(G["H"], G["g"], x, z))


def manifest(G):
    f = G["feats"]
    rv = G["rv"]
    vil = f["village"]
    pts = {}

    def P(name, x, z, **kw):
        d = dict(x=round(float(x), 1), z=round(float(z), 1), y=round(world_h(G, x, z), 2))
        d.update(kw)
        pts[name] = d

    def pt3(p, y):
        return dict(x=round(float(p[0]), 1), z=round(float(p[1]), 1), y=round(float(y), 2))

    P("spawn", 0.0, 8.0, note="Spieler-Start in der Lager-Lichtung")
    P("base_camp", 0.0, 0.0, rect_xz=list(CAMP_RECT), height=0.0)
    jet = f["jetty"]
    P("jetty_base", jet["a"][0], jet["a"][1], end=to_list([jet["b"]])[0],
      note="Steg/Bootsanleger: vom Ufer nach Norden ins Wasser")
    P("factory_site", 0.5 * (BAULAND_RECT[0] + BAULAND_RECT[2]), 0.5 * (BAULAND_RECT[1] + BAULAND_RECT[3]),
      rect_xz=list(BAULAND_RECT), note="Bauland/Werksgelaende, eben 0..+2 m, zu Beginn bewaldet")
    P("reserve_area", 0.0, 0.0, radius=RESERVE_RADIUS, note="Reserveflaeche suedlich des Flusses, eben, bewaldet")
    P("runway_reserve", 0.5 * (RUNWAY_RECT[0] + RUNWAY_RECT[2]), 0.5 * (RUNWAY_RECT[1] + RUNWAY_RECT[3]),
      rect_xz=list(RUNWAY_RECT), note="Piste 400 m West-Ost (verlegt, siehe deviations)")
    vc = village_world(vil, 0.0, VILLAGE_SIZE[1] * 0.5)
    corners = [village_world(vil, u, v) for (u, v) in
               ((-90, 0), (90, 0), (90, VILLAGE_SIZE[1]), (-90, VILLAGE_SIZE[1]))]
    P("village", vc[0], vc[1], corners_xz=to_list(corners), terrace=list(VILLAGE_TERRACE),
      along=[round(float(a), 4) for a in vil["along"]], inland=[round(float(a), 4) for a in vil["inland"]])
    pl = village_world(vil, 10.0, 56.0)
    P("village_square", pl[0], pl[1], radius=14.0)
    lan = f["village_landing"]
    P("village_landing", lan["a"][0], lan["a"][1], end=to_list([lan["b"]])[0])
    ox = f["oxbow"]["points"]
    oc = ox[len(ox) // 2]
    P("lagoon_center", oc[0], oc[1], water_level=WATER_LEVEL, note="Altarm (Lagune), Ersatz fuer den See")
    for t in TEPUI:
        P(t["name"], t["c"][0], t["c"][1], plateau=round(f[t["name"]]["top"], 1),
          ground=round(f[t["name"]]["gref"], 1), radius=t["R"])
    t0 = TEPUI[0]
    a = math.radians(t0["ramp"])
    rp = np.array(t0["c"]) + np.array([math.cos(a), math.sin(a)]) * (t0["R"] * 1.75)
    P("tepui_ascent", rp[0], rp[1], note="Felssturz-Rampe auf das Plateau (<= 30 Grad)")
    falls = []
    for fa in f["tepui_streams"]["falls"]:
        falls.append(dict(name=fa["name"], top=pt3(fa["top_p"], fa["top"]), bottom=pt3(fa["bottom_p"], fa["bottom"]),
                          width=fa["width"], drop=round(fa["top"] - fa["bottom"], 1),
                          pool=dict(x=round(float(fa["pool"]["c"][0]), 1), z=round(float(fa["pool"]["c"][1]), 1),
                                    radius=fa["pool"]["r"], level=round(fa["pool"]["level"], 2))))
    tr = f["tributary"]
    for i, fa in enumerate(tr["falls"]):
        falls.append(dict(name="waterfall_gorge_%d" % (i + 1), top=pt3(fa["p"], fa["top"]), bottom=pt3(fa["p"], fa["bottom"]),
                          width=round(fa["width"], 1), drop=round(fa["top"] - fa["bottom"], 1),
                          direction=[round(float(fa["t"][0]), 3), round(float(fa["t"][1]), 3)]))
    from_mouth = tr["L"] - tr["s"]
    gsel = (from_mouth >= TRIB_GORGE[0]) & (from_mouth <= TRIB_GORGE[1])
    gpts = tr["p"][gsel]
    gmid = gpts[len(gpts) // 2]
    P("gorge", gmid[0], gmid[1], polyline=to_list(gpts[::10]), depth_m=[13, 35],
      note="Schlucht des Nebenflusses mit drei Faellen")
    for sp in SPIRES:
        P(sp[0], sp[1], sp[2], top=round(f[sp[0]]["top"], 1), height=sp[4], radius=sp[3])
    fo = f["ford"]
    mid = 0.5 * (fo["a"] + fo["b"])
    P("ford_island", mid[0], mid[1], a=to_list([fo["a"]])[0], b=to_list([fo["b"]])[0], water_depth=fo["depth"],
      note="Furt ueber die Insel (Wassertiefe ca. 0,45 m)")
    gi = int(np.argmin(np.abs(from_mouth - 120.0)))
    P("ford_tributary", tr["p"][gi][0], tr["p"][gi][1], note="Steinfurt kurz vor der Muendung")
    gb = int(np.argmin(np.abs(from_mouth - 560.0)))
    P("bridge_site_gorge", tr["p"][gb][0], tr["p"][gb][1], span=round(2 * float(tr["half"][gb]) + 10, 1),
      note="Stelle fuer eine Baumstamm-Bruecke ueber die Schlucht")
    for name, (x, z) in f["viewpoints"].items():
        P(name, x, z)
    P("watchtower", 14.0, -26.0, note="Aussichtsturm im Lager (Spiel)")
    roads = {}
    for name, pth in f["paths"].items():
        roads[name] = dict(width=pth["width"], reserve=bool(pth.get("reserve", False)),
                           max_grade=0.06, polyline=to_list(pth["p"][::5]))
    trails = {k: to_list(v) for k, v in f.get("trails", {}).items()}
    rivers = dict(
        main=dict(level=WATER_LEVEL, flow="Osten -> Westen (Polylinie flussab)", polyline=to_list(rv["p"][::10]),
                  width_m=[round(2 * float(rv["half"].min()), 1), round(2 * float(rv["half"].max()), 1)]),
        tributary=dict(flow="Norden -> Sueden (Polylinie flussab)", polyline=to_list(tr["p"][::5]),
                       levels=[round(float(x), 2) for x in tr["level"][::5]]),
        tepui_outflow=dict(polyline=to_list(f["tepui_streams"]["outflow"]["p"][::5]),
                           levels=[round(float(x), 2) for x in f["tepui_streams"]["outflow"]["level"][::5]]))
    return {
        "name": "map1_amazonas_konzession",
        "generator": "scripts/blender/terrain_map1.py",
        "seed": SEED,
        "license": "CC0 (eigene Arbeit)",
        "units": "1 Einheit = 1 m",
        "size_m": [2 * MAP_HALF, 2 * MAP_HALF],
        "world_min_xz": [-MAP_HALF, -MAP_HALF],
        "world_max_xz": [MAP_HALF, MAP_HALF],
        "origin": "Welt (0, 0) = Mitte des Basislagers, Hoehe 0 = Lagerboden",
        "axes": {
            "world": "x = Osten, z = Sueden (Godot), y = Hoehe",
            "blender": "Blender X = Welt x, Blender Y = -Welt z, Blender Z = Welt y",
            "image": "Spalte i -> x = -4096 + i * pixel_m, Zeile j -> z = -4096 + j * pixel_m (Zeile 0 = Norden, Spalte 0 = Westen); Pixelmitten liegen auf Gitterpunkten, die Kartenecken sind Pixel (0,0) und (n-1,n-1).",
        },
        "water_level": WATER_LEVEL,
        "height_range_m": [round(float(G["H"].min()), 2), round(float(G["H"].max()), 2)],
        "files": {
            "heightmap.exr": dict(size=[N_HEIGHT, N_HEIGHT], pixel_m=2.0, format="OpenEXR 32-bit float (ZIP), Kanal Y bzw. R=G=B = Hoehe in m"),
            "heightmap_16.png": dict(size=[N_HEIGHT, N_HEIGHT], pixel_m=2.0, format="PNG 16-bit Graustufen",
                                     decode="hoehe_m = %.1f + grau / 65535 * %.1f" % (ENC_MIN, ENC_MAX - ENC_MIN),
                                     encode_min=ENC_MIN, encode_max=ENC_MAX),
            "masks.png": dict(size=[N_MASK, N_MASK], pixel_m=4.0, channels=dict(R="Fels/Steilwand", G="Schlamm/Sumpf/Ufer", B="Weg/Pfad/Gasse/Platz (zu Spielbeginn baumfrei)", A="Sand/Kies")),
            "road_reserve.png": dict(size=[N_MASK, N_MASK], pixel_m=4.0, format="8-bit Graustufen", meaning="spaetere Hauptstrassen-Korridore (max. 6 %), zu Spielbeginn bewaldet"),
            "water.png": dict(size=[N_MASK, N_MASK], pixel_m=4.0, channels=dict(R="Wassertiefe 0..1 = 0..12 m", G="Fliessgewaesser-Maske", B="Wasserfall-Maske (Grundriss)", A="Gischt")),
            "flow.png": dict(size=[N_LOW, N_LOW], pixel_m=8.0, channels=dict(R="0.5 + 0.5 * vx (Welt x)", G="0.5 + 0.5 * vz (Welt z)", B="Geschwindigkeit 0..1"), note="v = Richtung * Geschwindigkeit; R=G=0.5 = still"),
            "biome.png": dict(size=[N_LOW, N_LOW], pixel_m=8.0, format="8-bit Graustufen", decode="id = round(grau / %d)" % BIOME_STEP,
                              ids={str(i): n for i, n in enumerate(BIOMES)}),
            "fog.png": dict(size=[N_LOW, N_LOW], pixel_m=8.0, meaning="Wahrscheinlichkeit Bodennebel/Dunst 0..1"),
            "humidity.png": dict(size=[N_LOW, N_LOW], pixel_m=8.0, meaning="Feuchte 0..1 (Senken, Ufer, Sumpf)"),
            "ao.png": dict(size=[N_MASK, N_MASK], pixel_m=4.0, meaning="Umgebungsverdeckung nur aus dem Gelaende (1 = offen)"),
        },
        "rules": {
            "trees": "Baeume auf biome 0..3, nicht wo masks.B > 0.5, nicht in Wasser tiefer als 0,3 m, nicht steiler als 40 Grad",
            "snow": "nur biome 5 (Hintergrund-Gipfel)",
            "edge": "aeussere 300 m laufen auf das Randplateau 250 m aus; Ausnahme: Durchbruchstal des Hauptflusses an der Ost- und Westkante (die Fernwelt setzt den Fluss fort)",
        },
        "play_areas": {
            "base_camp": dict(rect_xz=list(CAMP_RECT), height=0.0, tolerance=0.3),
            "reserve": dict(center=[0, 0], radius=RESERVE_RADIUS, height=0.0, tolerance=0.3, note="nur suedlich des Flusses; Uferboeschung ausgenommen"),
            "factory_site": dict(rect_xz=list(BAULAND_RECT), height=[0.0, 2.0], max_slope_deg=1.5),
            "runway_reserve": dict(rect_xz=list(RUNWAY_RECT), height=0.0, tolerance=0.3),
            "village": dict(corners_xz=pts["village"]["corners_xz"], terrace=list(VILLAGE_TERRACE)),
        },
        "points": pts,
        "waterfalls": falls,
        "rivers": rivers,
        "lagoons": {"oxbow": dict(polyline=to_list(f["oxbow"]["points"]), level=WATER_LEVEL)},
        "roads": roads,
        "trails": trails,
        "checks": G.get("check_results", {}),
        "deviations": [
            "Piste: Z -60..-40 liegt im Hauptfluss (Ufer 40..60 m noerdlich des Ursprungs). Piste auf X -320..80, Z 200..220 verlegt; die ebene Reserveflaeche umfasst diesen Streifen.",
            "Hoechster Gipfel %.0f m (Anden-Hintergrund nach Abschnitt 3); Schnee nur oberhalb ca. 1.120 m." % float(G["H"].max()),
            "Dorf liegt am Lager-Ufer (Suedufer) flussab, damit der 3-m-Uferpfad ohne Flussquerung auskommt; der Hauptfluss ist ueber die Insel-Furt querbar.",
            "map1.blend liegt in source/ mit .gdignore, damit Godot die .blend-Datei nicht importiert.",
            "Kein See mehr: die Lagune (Altarm) noerdlich des Flusses ersetzt ihn (lagoon_center).",
            "Felsnadeln 42..70 m statt 15..40 m ueber Grund: das Kronendach steht 25..30 m hoch, erst so ragen die Nadeln als Landmarken ueber den Wald.",
        ],
    }


# =============================================================================================
# Selbstkontrolle
# =============================================================================================
def path_grade(G, pts):
    hs = bilinear(G["H"], G["g"], pts[:, 0], pts[:, 1])
    ds = np.maximum(np.diff(cumlen(pts)), 1e-6)
    gr = smooth1(np.abs(np.diff(hs)) / ds, 1, 1)
    i = int(np.argmax(gr))
    G.setdefault("_worst", {})[id(pts)] = pts[i]
    return float(gr.max()), float(np.abs(np.diff(hs)).max())


def reach_map(H8, dep8, cell, start_ij, max_deg=35.0, max_depth=0.7):
    walk = dep8 <= max_depth
    tmax = math.tan(math.radians(max_deg))
    reach = np.zeros(H8.shape, bool)
    reach[start_ij] = True
    step = np.full(H8.shape, 1 << 30, np.int32)
    step[start_ij] = 0
    oks = []
    for dj, di in NB:
        L = cell * math.hypot(dj, di)
        nh = shift(H8, dj, di)
        nw = shift(walk, dj, di)
        oks.append(((dj, di), walk & nw & (np.abs(nh - H8) / L <= tmax)))
    for it in range(5000):
        new = reach.copy()
        for (dj, di), ok in oks:
            new |= shift(reach, dj, di) & ok
        if (new == reach).all():
            break
        step[new & ~reach] = it + 1
        reach = new
    return reach, step, oks


def trace_trail(step, oks, ij, H8):
    """Folgt dem Schrittfeld vom Ziel zurueck zum Lager (begehbare Route)."""
    j, i = ij
    if step[j, i] >= (1 << 30):
        return None
    pts = [(j, i)]
    n0, n1 = step.shape
    for _ in range(20000):
        if step[j, i] == 0:
            break
        best = None
        for (dj, di), ok in oks:
            # Kante (j-dj, i-di) -> (j, i) ist in ok[j, i] kodiert: Nachbar (j+dj, i+di) -> (j, i)
            jj, ii = j + dj, i + di
            if 0 <= jj < n0 and 0 <= ii < n1 and ok[j, i] and step[jj, ii] < step[j, i]:
                cand = (step[jj, ii], abs(H8[jj, ii] - H8[j, i]), jj, ii)
                if best is None or cand < best:
                    best = cand
        if best is None:
            return None
        j, i = best[2], best[3]
        pts.append((j, i))
    return pts[::-1]


def check(G):
    log("Selbstkontrolle")
    g = G["g"]
    H = G["H"]
    f = G["feats"]
    res = {}

    def rec(name, ok, value):
        res[name] = dict(ok=bool(ok), value=value)
        log("  %-34s %s  %s" % (name, "OK  " if ok else "FEHLER", value))

    X, Z = g.X, g.Z
    rec("keine_nan", np.isfinite(H).all(), "min %.2f max %.2f" % (float(H.min()), float(H.max())))
    camp = np.broadcast_to(rect_w(X, Z, CAMP_RECT, 0.0) > 0.999, H.shape)
    v = float(np.abs(H[camp]).max())
    rec("basislager_eben_0.3", v <= 0.3, "max |h| = %.3f m" % v)
    # Reserve: Lagerseite, mehr als 35 m vom Wasser
    wet = G["depth"] > 0
    k = 4
    wet8 = wet[::k, ::k]
    near = blur(wet8.astype(np.float32), int(math.ceil(35.0 / (g.cell * k))), 1) > 0
    near = up2(up2(near.astype(np.float32))) > 0 if k == 4 else near
    resv = (G["w_res"] > 0.999) & (np.hypot(X, Z) <= RESERVE_RADIUS) & ~near
    v = float(np.abs(H[resv]).max())
    rec("reserve_eben_0.3", v <= 0.3, "max |h| = %.3f m auf %.0f m2" % (v, resv.sum() * g.cell ** 2))
    bl = np.broadcast_to(rect_w(X, Z, BAULAND_RECT, 0.0) > 0.999, H.shape)
    hb = H[bl]
    j0, j1 = int((BAULAND_RECT[1] + MAP_HALF) / g.cell), int((BAULAND_RECT[3] + MAP_HALF) / g.cell)
    i0, i1 = int((BAULAND_RECT[0] + MAP_HALF) / g.cell), int((BAULAND_RECT[2] + MAP_HALF) / g.cell)
    slb = float(slope_deg(H[j0:j1 + 1, i0:i1 + 1], g.cell).max())
    rec("bauland_0_bis_2m_1.5grad", hb.min() >= -0.3 and hb.max() <= 2.3 and slb <= 1.5,
        "h %.2f..%.2f m, Neigung max %.2f Grad" % (float(hb.min()), float(hb.max()), slb))
    rw = np.broadcast_to(rect_w(X, Z, RUNWAY_RECT, 0.0) > 0.999, H.shape)
    v = float(np.abs(H[rw]).max())
    rec("piste_eben_0.3", v <= 0.3, "max |h| = %.3f m" % v)
    # trocken
    u, vv = village_uv(X, Z, f["village"])
    vil = rect_uv_w(u, vv, f["village"], 0.0) > 0.999
    dry_min = min(float(H[camp].min()), float(H[resv].min()), float(H[vil].min()))
    rec("spielflaechen_trocken_1.5m", dry_min >= WATER_LEVEL + 1.5, "min h = %.2f m (Wasser %.1f)" % (dry_min, WATER_LEVEL))
    hv = H[vil]
    rec("dorf_terrasse_3_8m", hv.min() >= VILLAGE_TERRACE[0] - 0.6 and hv.max() <= VILLAGE_TERRACE[1] + 0.6,
        "h %.2f..%.2f m" % (float(hv.min()), float(hv.max())))
    # Wege
    worst = 0.0
    worst_step = 0.0
    for name, pth in f["paths"].items():
        gr, st = path_grade(G, pth["p"])
        ok = gr <= 0.06 and (pth.get("reserve") or st <= 0.3)
        worst = max(worst, gr)
        worst_step = max(worst_step, st if not pth.get("reserve") else 0.0)
        wp = G["_worst"][id(pth["p"])]
        rec("steigung_" + name, ok, "max %.1f %%, Kante %.2f m (bei x %.0f z %.0f)" % (gr * 100, st, wp[0], wp[1]))
    # Wald
    b = G["biome_m"]
    Xm, Zm = G["XZm"]
    land = (G["dep_m"] <= 0.3) & (np.hypot(Xm, Zm) < 1300.0)
    forest = land & (b <= 3) & (G["mask_path"] < 0.5)
    cov = float(forest.sum()) / float(land.sum())
    rec("waldbedeckung_kessel_85", cov >= 0.85, "%.1f %% der Landflaeche" % (cov * 100))
    # Wasser: monoton bergab, Bett unter dem Spiegel
    tr = f["tributary"]
    mono = bool(np.all(np.diff(tr["level"]) <= 1e-6))
    for st in (f["tepui_streams"]["outflow"], f["tepui_streams"]["branch"]):
        mono &= bool(np.all(np.diff(st["level"]) <= 1e-6))
    for fa in f["tepui_streams"]["falls"]:
        mono &= bool(np.all(np.diff(fa["plateau_stream"]["level"]) <= 1e-6)) and fa["plateau_stream"]["level"][-1] > fa["bottom"]
    hb_tr = bilinear(H, g, tr["p"][:, 0], tr["p"][:, 1])
    fm = tr["L"] - tr["s"]
    near_fall = np.zeros(len(fm), bool)
    for (sf, _hf) in TRIB_FALLS:
        near_fall |= np.abs(fm - sf) < 6.0
    dtr = np.where(near_fall, -99.0, hb_tr - tr["level"])
    bed_ok = float(dtr.max())
    wtr = tr["p"][int(np.argmax(dtr))]
    rp = G["rv"]["p"]
    isl = f["island"]
    du = (rp[:, 0] - isl["c"][0]) * isl["t"][0] + (rp[:, 1] - isl["c"][1]) * isl["t"][1]
    inside_map = (np.abs(rp[:, 0]) < MAP_HALF - 2) & (np.abs(rp[:, 1]) < MAP_HALF - 2) & (np.abs(du) > 110.0)
    hb_main = bilinear(H, g, rp[inside_map, 0], rp[inside_map, 1])
    bed_main = float((hb_main - WATER_LEVEL).max())
    wmn = rp[inside_map][int(np.argmax(hb_main - WATER_LEVEL))]
    rec("wasser_monoton_bergab", mono and bed_ok < 0 and bed_main < 0,
        "Bett mind. %.2f m (Nebenfluss, x %.0f z %.0f) / %.2f m (Hauptfluss, x %.0f z %.0f) unter Spiegel"
        % (-bed_ok, wtr[0], wtr[1], -bed_main, wmn[0], wmn[1]))
    # Rand
    e = edge_dist(X, Z)
    band = (e < 1.0)
    far_river = G["F"]["dist"] > 600.0
    edge_dev = float(np.abs(H[band & far_river] - EDGE_PLATEAU).max())
    rec("rand_plateau_250", edge_dev < 1.0, "Abweichung am Rand %.2f m (ohne Flusstal)" % edge_dev)
    # Erreichbarkeit
    s8 = 4
    c0 = int((MAP_HALF - 2300.0) / g.cell)
    c1 = int((MAP_HALF + 2300.0) / g.cell)
    H8 = H[c0:c1:s8, c0:c1:s8].astype(np.float64)
    D8 = G["depth"][c0:c1:s8, c0:c1:s8]
    cell8 = g.cell * s8
    x0 = -MAP_HALF + c0 * g.cell

    def ij(x, z):
        return int(round((z - x0) / cell8)), int(round((x - x0) / cell8))

    R, STEP, OKS = reach_map(H8, D8, cell8, ij(0.0, 0.0))
    targets = {"village": f["village"]["origin"] + f["village"]["inland"] * 60.0}
    for name, (x, z) in f["viewpoints"].items():
        targets[name] = (x, z)
    for sp in SPIRES:
        targets[sp[0]] = (sp[1], sp[2])
    targets["tepui_main_foot"] = f["tepui_streams"]["falls"][0]["pool"]["c"]
    targets["gorge_fall_1"] = tr["falls"][0]["p"]
    targets["lagoon"] = f["oxbow"]["points"][len(f["oxbow"]["points"]) // 2]
    unreachable = []
    jj, ii = np.mgrid[0:H8.shape[0], 0:H8.shape[1]]
    for name, (x, z) in targets.items():
        rad = 45.0 if name.startswith("spire") or name.startswith("gorge") or name == "lagoon" else 30.0
        j, i = ij(x, z)
        r = int(rad / cell8) + 1
        j0w, i0w = max(j - r, 0), max(i - r, 0)
        win = R[j0w:j + r + 1, i0w:i + r + 1]
        if not win.any():
            unreachable.append(name)
            continue
        sw = np.where(win, STEP[j0w:j + r + 1, i0w:i + r + 1], 1 << 30)
        wj, wi = np.unravel_index(int(np.argmin(sw)), sw.shape)
        tr_ = trace_trail(STEP, OKS, (j0w + wj, i0w + wi), H8)
        if tr_ is not None:
            arr = np.array([(x0 + ii_ * cell8, x0 + jj_ * cell8) for jj_, ii_ in tr_])
            arr = smooth_line(arr, 2, 2) if len(arr) > 6 else arr
            f.setdefault("trails", {})["trail_" + name] = arr[::2] if len(arr) > 4 else arr
    rec("landmarken_erreichbar_35grad", not unreachable, "nicht erreichbar: %s" % (unreachable or "-"))
    G["reach8"] = (R, x0, cell8)
    G["check_results"] = res
    return res


# =============================================================================================
# Schnellansicht (Entwurf)
# =============================================================================================
def hillshade(H, cell, az=315.0, alt=40.0):
    gz, gx = np.gradient(H.astype(np.float64), cell)
    a = math.radians(az)
    b = math.radians(alt)
    lx, lz, ly = math.cos(a) * math.cos(b), math.sin(a) * math.cos(b), math.sin(b)
    nx, nz, ny = -gx, -gz, np.ones_like(gx)
    ln = np.sqrt(nx * nx + nz * nz + 1)
    return np.clip((nx * lx + nz * lz + ny * ly) / ln, 0, 1)


def quicklook(G, path, step=2, crop=None):
    H = G["H"][::step, ::step]
    dep = G["depth"][::step, ::step]
    cell = G["g"].cell * step
    hs = hillshade(H, cell)
    col = np.zeros(H.shape + (3,))
    green = np.array([0.24, 0.42, 0.17])
    col[:] = green
    hi = sm(350, 900, H)[..., None]
    col = col * (1 - hi) + np.array([0.20, 0.33, 0.20]) * hi
    sl = slope_deg(H, cell)
    rock = sm(38, 50, sl)[..., None]
    col = col * (1 - rock) + np.array([0.48, 0.44, 0.38]) * rock
    snow = sm(1060, 1120, H)[..., None]
    col = col * (1 - snow) + np.array([0.95, 0.96, 0.98]) * snow
    sandlike = ((H > WATER_LEVEL) & (H < WATER_LEVEL + 1.6))[..., None]
    col = np.where(sandlike, np.array([0.86, 0.78, 0.55]), col)
    shade = 0.35 + 0.75 * hs[..., None]
    col = col * shade
    w = sm(0.0, 0.3, dep)[..., None]
    wc = np.array([0.35, 0.65, 0.85]) * (1 - sm(0, 6, dep)[..., None]) + np.array([0.10, 0.35, 0.62]) * sm(0, 6, dep)[..., None]
    col = col * (1 - w) + wc * w
    ov = G.get("overlay")
    if ov is not None:
        o = ov[::step, ::step]
        col = np.where((o == 1)[..., None], np.array([1.0, 0.2, 0.2]), col)
        col = np.where((o == 2)[..., None], np.array([1.0, 1.0, 1.0]), col)
        col = np.where((o == 3)[..., None], np.array([1.0, 0.85, 0.1]), col)
    if crop:
        n = H.shape[0]
        c0 = int((crop[0] + MAP_HALF) / cell)
        c1 = int((crop[1] + MAP_HALF) / cell)
        col = col[c0:c1, c0:c1]
    write_png(path, q8(col))


def outline(w):
    b = w > 0.5
    e = b & ~(shift(b, 1, 0) & shift(b, -1, 0) & shift(b, 0, 1) & shift(b, 0, -1))
    return e


def make_overlay(G):
    g = G["g"]
    ov = np.zeros(G["H"].shape, np.uint8)
    X, Z = g.X, g.Z
    for rect in (CAMP_RECT, BAULAND_RECT, RUNWAY_RECT):
        ov[outline(np.broadcast_to(rect_w(X, Z, rect, 0.0), ov.shape))] = 1
    ov[outline(np.broadcast_to((np.hypot(X, Z) < RESERVE_RADIUS).astype(float), ov.shape))] = 1
    ov[outline(G["vw"] > 0.999)] = 1
    for name, pth in G["feats"]["paths"].items():
        F = pth["F"]
        m = (F["s"] >= 0) & (F["dist"] < max(pth["width"] * 0.5, g.cell * 0.6))
        ov[m] = 3 if pth.get("reserve") else 2
    return ov


# =============================================================================================
# Ablauf
# =============================================================================================
def main(argv):
    stages = ["all"]
    res = N_HEIGHT
    for i, a in enumerate(argv):
        if a == "--stages":
            stages = argv[i + 1].split(",")
        if a == "--res":
            res = int(argv[i + 1])
    if "all" in stages:
        stages = ["gen", "check", "export", "scene", "preview", "blend"]
    G = generate(res)
    G = finish(G)
    results = check(G) if ("check" in stages or "export" in stages) else {}
    if "quick" in stages:
        G["overlay"] = make_overlay(G)
        quicklook(G, os.path.join(CACHE_DIR, "quick_full.png"), step=max(1, (G["g"].n - 1) // 1024))
        quicklook(G, os.path.join(CACHE_DIR, "quick_kessel.png"), step=max(1, (G["g"].n - 1) // 2048), crop=(-1600, 1600))
        log("Schnellansicht geschrieben")
    if "export" in stages:
        export(G)
    if HAS_BPY and any(st in stages for st in ("scene", "preview", "blend")):
        import importlib
        sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
        import terrain_map1_scene as SC
        importlib.reload(SC)
        SC.run(G, stages)
    failed = [k for k, v in results.items() if not v["ok"]]
    if failed:
        log("SELBSTKONTROLLE FEHLGESCHLAGEN:", failed)
    log("fertig")
    return 1 if failed else 0


if __name__ == "__main__":
    argv = sys.argv
    if "--" in argv:
        argv = argv[argv.index("--") + 1:]
    else:
        argv = argv[1:]
    rc = main(argv)
    if not HAS_BPY:
        sys.exit(rc)
