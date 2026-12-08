#!/usr/bin/env python3
"""Builds the survey sheets for the backdrop (Backdrop.qml): real elevation around one of the Earth's great glaciated
ranges, resampled to a 256x144 grid of heights in metres, written to survey/<id>.json, from the AWS Terrain Tiles
(Mapzen's "terrarium" PNG tiles, public, no account: SRTM, NED, GMTED, ETOPO1 and others merged): only the tiles over
the sheet, decoded here with the standard library. Run it once (or after adding a site); the backdrop never touches
the network for the terrain (only for the site's weather, Survey.qml).

    python3 tools/survey.py                # every site
    python3 tools/survey.py khumbu denali  # just these
"""
import array
import base64
import json
import math
import os
import sys
import urllib.request
import zlib

OUT_W, OUT_H = 256, 144
HERE = os.path.dirname(os.path.abspath(__file__))
OUT_DIR = os.path.join(HERE, "..", "survey")

EARTH_KM = 6371.0
TERRARIUM = "https://s3.amazonaws.com/elevation-tiles-prod/terrarium/{z}/{x}/{y}.png"

# id, name, centre lat, lon (east +), sheet width km, tile zoom. Glaciated ranges where the tiles have 30 m
# detail (SRTM south of 60 N, NED in the US)
SITES = [
    ("khumbu", "KHUMBU", 27.99, 86.90, 40, 12),
    ("baltoro", "BALTORO", 35.78, 76.45, 50, 12),
    ("khan-tengri", "KHAN TENGRI", 42.21, 80.15, 50, 12),
    ("denali", "DENALI", 63.07, -151.0, 55, 11),
    ("st-elias", "MOUNT SAINT ELIAS", 60.29, -140.93, 70, 11),
    ("fitz-roy", "CERRO FITZ ROY", -49.27, -73.05, 45, 12),
    ("klyuchevskaya", "KLYUCHEVSKAYA SOPKA", 56.06, 160.64, 60, 11),
    ("aletsch", "ALETSCHGLETSCHER", 46.50, 8.02, 35, 12),
    ("elbrus", "ELBRUS", 43.35, 42.44, 40, 12),
    # the one not snowed in: San Miguel's volcano, El Salvador, on a tighter sheet
    ("chaparrastique", "CHAPARRASTIQUE", 13.434, -88.269, 24, 12),
]

def png_rgb(data):
    """an 8-bit RGB / RGBA PNG to (width, height, rows of [r, g, b, ...] bytes), standard library only"""
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        raise ValueError("not a PNG")
    pos, idat, w = 8, b"", 0
    while pos < len(data):
        n = int.from_bytes(data[pos:pos + 4], "big")
        kind, body = data[pos + 4:pos + 8], data[pos + 8:pos + 8 + n]
        if kind == b"IHDR":
            w, h, depth, ctype = body[0:4], body[4:8], body[8], body[9]
            w, h = int.from_bytes(w, "big"), int.from_bytes(h, "big")
            if depth != 8 or ctype not in (2, 6) or body[12] != 0:
                raise ValueError("unsupported PNG")
            bpp = 3 if ctype == 2 else 4
        elif kind == b"IDAT":
            idat += body
        elif kind == b"IEND":
            break
        pos += 12 + n
    raw, stride, rows, prev = zlib.decompress(idat), w * bpp, [], bytearray(w * bpp)
    for y in range(h):
        f, line = raw[y * (stride + 1)], bytearray(raw[y * (stride + 1) + 1:(y + 1) * (stride + 1)])
        for i in range(stride):
            a = line[i - bpp] if i >= bpp else 0
            b, c = prev[i], prev[i - bpp] if i >= bpp else 0
            if f == 1:
                line[i] = (line[i] + a) & 255
            elif f == 2:
                line[i] = (line[i] + b) & 255
            elif f == 3:
                line[i] = (line[i] + (a + b) // 2) & 255
            elif f == 4:
                pa, pb, pc = abs(b - c), abs(a - c), abs(a + b - 2 * c)
                line[i] = (line[i] + (a if pa <= pb and pa <= pc else b if pb <= pc else c)) & 255
        rows.append(bytes(line) if bpp == 3 else bytes(v for k, v in enumerate(line) if k % 4 != 3))
        prev = line
    return w, h, rows

def terrarium(z):
    """a sampler of the Earth's terrain tiles at zoom z: height in metres at (lat, lon), bilinear, tiles fetched once"""
    tiles, n = {}, 2 ** z

    def tile(x, y):
        key = (x % n, y)
        if key not in tiles:
            url = TERRARIUM.format(z=z, x=key[0], y=y)
            req = urllib.request.Request(url, headers={"User-Agent": "survey-sheet-builder"})
            with urllib.request.urlopen(req, timeout=60) as r:
                _, _, rows = png_rgb(r.read())
            # terrarium: (R * 256 + G + B / 256) - 32768 metres
            tiles[key] = [[r_[3 * i] * 256 + r_[3 * i + 1] + r_[3 * i + 2] / 256 - 32768 for i in range(256)] for r_ in rows]
        return tiles[key]

    def px(gx, gy):
        x, y = int(gx), min(n * 256 - 1, max(0, int(gy)))
        return tile(x // 256, y // 256)[y % 256][x % 256]

    def sample(lat, lon):
        lon = (lon + 180) % 360 - 180
        s = math.sin(math.radians(lat))
        gx = (lon + 180) / 360 * n * 256 - 0.5
        gy = (0.5 - math.log((1 + s) / (1 - s)) / (4 * math.pi)) * n * 256 - 0.5
        x0, y0 = math.floor(gx), math.floor(gy)
        u, v = gx - x0, gy - y0
        a = px(x0, y0) + (px(x0 + 1, y0) - px(x0, y0)) * u
        b = px(x0, y0 + 1) + (px(x0 + 1, y0 + 1) - px(x0, y0 + 1)) * u
        return a + (b - a) * v

    return sample, tiles

def build(site):
    sid, name, lat0, lon0, width_km, zoom = site
    deg_km = 2 * math.pi * EARTH_KM / 360
    height_km = width_km * OUT_H / OUT_W
    lon_span = width_km / (deg_km * math.cos(math.radians(lat0)))
    lat_span = height_km / deg_km
    north, south = lat0 + lat_span / 2, lat0 - lat_span / 2
    west, east = lon0 - lon_span / 2, lon0 + lon_span / 2
    sample, tiles = terrarium(zoom)
    print(f"{sid}: terrain tiles at zoom {zoom}", flush=True)

    # each cell averages a 3x3 spread of samples so detail doesn't alias
    out = array.array("h")
    for j in range(OUT_H):
        for i in range(OUT_W):
            acc = 0.0
            for dj in (-1 / 3, 0, 1 / 3):
                for di in (-1 / 3, 0, 1 / 3):
                    lat = north - (j + 0.5 + dj) / OUT_H * lat_span
                    lon = west + (i + 0.5 + di) / OUT_W * lon_span
                    acc += sample(lat, lon)
            out.append(max(-32768, min(32767, round(acc / 9))))
    if sys.byteorder == "big":
        out.byteswap()
    print(f"  {len(tiles)} tiles", flush=True)

    lo, hi = min(out), max(out)
    sheet = {
        "id": sid, "name": name,
        "north": round(north, 4), "south": round(south, 4), "west": round(west, 4), "east": round(east, 4),
        "widthKm": width_km, "heightKm": round(height_km, 1),
        "w": OUT_W, "h": OUT_H, "min": lo, "max": hi,
        "heights": base64.b64encode(out.tobytes()).decode(),
    }
    os.makedirs(OUT_DIR, exist_ok=True)
    with open(os.path.join(OUT_DIR, sid + ".json"), "w") as f:
        json.dump(sheet, f, separators=(",", ":"))
    print(f"  -> {sid}.json  {lo} .. {hi} m", flush=True)

if __name__ == "__main__":
    want = set(sys.argv[1:])
    for s in SITES:
        if not want or s[0] in want:
            build(s)
    # the index the backdrop rotates through
    ids = sorted(f[:-5] for f in os.listdir(OUT_DIR) if f.endswith(".json") and f != "index.json")
    order = [s[0] for s in SITES if s[0] in ids]
    with open(os.path.join(OUT_DIR, "index.json"), "w") as f:
        json.dump(order, f)
