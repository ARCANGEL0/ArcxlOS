#!/usr/bin/env python3
"""The snowline over a survey sheet (survey/<id>.json), measured: NASA's daily MODIS snow cover (Terra and Aqua, 500 m,
from GIBS: public, no account) over the last DAYS days, each pixel's newest cloud-free look kept, set against the
sheet's terrain heights; the snowline is the altitude that best splits snow above from bare ground below. Prints
one JSON line for Survey.qml:

    {"line": 2950, "source": "MODIS", "day": "2026-11-25", "clear": 0.71}

`line` is metres, or null when there's no snow on the sheet at all. When clouds or polar night hide too much, the
last measured line (up to STALE days old) is printed, else the region's climatic snowline (CLIMATE, also what
tools/pointcloud.py bakes the deep snow from). Tiles and the last result are cached in ~/.cache/kasasagi/snowline.
Standard library only.

    python3 tools/snowline.py ID
"""
import base64
import datetime
import json
import os
import sys
import time
import urllib.request
import zlib

HERE = os.path.dirname(os.path.abspath(__file__))
CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME", os.path.expanduser("~/.cache")), "kasasagi", "snowline")

# the permanent snowline per site, metres: roughly the glaciers' equilibrium-line altitude (the regional climatic
# figure, not one year's). None: no permanent snow, so nothing is fetched and the sheet stays bare
CLIMATE = {
    "khumbu": 5600, "baltoro": 5200, "khan-tengri": 4400, "denali": 2000, "st-elias": 1000,
    "fitz-roy": 1200, "klyuchevskaya": 2500, "aletsch": 3000, "elbrus": 3800, "chaparrastique": None,
}

LAYERS = ["MODIS_Terra_NDSI_Snow_Cover", "MODIS_Aqua_NDSI_Snow_Cover"]
TILE = "https://gibs.earthdata.nasa.gov/wmts/epsg4326/best/{layer}/default/{day}/500m/7/{row}/{col}.png"
RES = 0.5625 / 2 ** 7   # degrees per pixel at the 500 m level, 512-pixel tiles
DAYS = 10
ENOUGH = 0.6            # stop looking further back once this share of the sheet is seen clear
MIN_PIXELS = 40         # fewer clear pixels than this and the measurement isn't trusted
STALE = 30              # days a measured line stands in for a hidden one
NDSI_SNOW = 40          # NDSI snow cover from 40 counts as snow, under 20 as bare; between is left out
NDSI_BARE = 20


def png_indexed(data):
    """an 8-bit palette PNG to (width, rows of palette indices, palette as [(r, g, b)])"""
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        raise ValueError("not a PNG")
    pos, idat, w, h, pal = 8, b"", 0, 0, []
    while pos < len(data):
        n = int.from_bytes(data[pos:pos + 4], "big")
        kind, body = data[pos + 4:pos + 8], data[pos + 8:pos + 8 + n]
        if kind == b"IHDR":
            w, h = int.from_bytes(body[0:4], "big"), int.from_bytes(body[4:8], "big")
            if body[8] != 8 or body[9] != 3 or body[12] != 0:
                raise ValueError("not an 8-bit palette PNG")
        elif kind == b"PLTE":
            pal = [tuple(body[i:i + 3]) for i in range(0, len(body), 3)]
        elif kind == b"IDAT":
            idat += body
        elif kind == b"IEND":
            break
        pos += 12 + n
    raw, rows, prev, stride = zlib.decompress(idat), [], bytearray(w), w + 1
    for y in range(h):
        f, line = raw[y * stride], bytearray(raw[y * stride + 1:(y + 1) * stride])
        if f == 1:
            for x in range(1, w):
                line[x] = (line[x] + line[x - 1]) & 255
        elif f == 2:
            for x in range(w):
                line[x] = (line[x] + prev[x]) & 255
        elif f == 3:
            for x in range(w):
                line[x] = (line[x] + ((line[x - 1] if x else 0) + prev[x]) // 2) & 255
        elif f == 4:
            for x in range(w):
                a, b, c = (line[x - 1] if x else 0), prev[x], (prev[x - 1] if x else 0)
                p = a + b - c
                pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
                line[x] = (line[x] + (a if pa <= pb and pa <= pc else b if pb <= pc else c)) & 255
        rows.append(line)
        prev = line
    return w, rows, pal


def tile(layer, day, row, col):
    """a tile's bytes, cached; None when GIBS has nothing for it. Days older than two are final, newer ones are
    fetched again after three hours (the day's swaths keep landing)"""
    path = os.path.join(CACHE, "tiles", layer, day, f"{row}-{col}.png")
    final = (datetime.date.today() - datetime.date.fromisoformat(day)).days > 2
    if os.path.exists(path) and (final or time.time() - os.path.getmtime(path) < 3 * 3600):
        data = open(path, "rb").read()
        return data or None
    try:
        req = urllib.request.Request(TILE.format(layer=layer, day=day, row=row, col=col),
                                     headers={"User-Agent": "kasasagi-snowline"})
        data = urllib.request.urlopen(req, timeout=20).read()
    except urllib.error.HTTPError as e:
        data = b"" if e.code in (400, 404) else None
    except Exception:
        return None
    if data is None:
        return None
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(data)
    return data or None


def classes(data):
    """palette index -> True snow, False bare, None unseen (cloud, night, water, no data)"""
    _, rows, pal = png_indexed(data)
    out = []
    for i, rgb in enumerate(pal):
        if rgb == (0, 255, 0):
            out.append(False)
        elif rgb[0] == 240 or rgb == (255, 0, 0):   # NDSI 1..100, which is also the index
            out.append(True if i >= NDSI_SNOW else False if i < NDSI_BARE else None)
        else:
            out.append(None)
    return rows, out


def measure(sid):
    d = json.load(open(os.path.join(HERE, "..", "survey", sid + ".json")))
    hts = memoryview(base64.b64decode(d["heights"])).cast("h")
    gw, gh = d["w"], d["h"]
    r0, r1 = int((90 - d["north"]) / RES), int((90 - d["south"]) / RES)
    c0, c1 = int((d["west"] + 180) / RES), int((d["east"] + 180) / RES)
    # each 500 m pixel's height off the sheet's grid
    elev = {}
    for r in range(r0, r1 + 1):
        lat = 90 - (r + 0.5) * RES
        gy = min(gh - 1, max(0, int((d["north"] - lat) / (d["north"] - d["south"]) * gh)))
        for c in range(c0, c1 + 1):
            lon = (c + 0.5) * RES - 180
            gx = min(gw - 1, max(0, int((lon - d["west"]) / (d["east"] - d["west"]) * gw)))
            elev[(r, c)] = hts[gy * gw + gx]
    seen, newest = {}, None
    today = datetime.date.today()
    for back in range(DAYS):
        day = (today - datetime.timedelta(days=back)).isoformat()
        for layer in LAYERS:
            for tr in range(r0 // 512, r1 // 512 + 1):
                for tc in range(c0 // 512, c1 // 512 + 1):
                    data = tile(layer, day, tr, tc)
                    if not data:
                        continue
                    rows, cls = classes(data)
                    for r in range(max(r0, tr * 512), min(r1, tr * 512 + 511) + 1):
                        line = rows[r - tr * 512]
                        for c in range(max(c0, tc * 512), min(c1, tc * 512 + 511) + 1):
                            if (r, c) in seen:
                                continue
                            k = cls[line[c - tc * 512]] if line[c - tc * 512] < len(cls) else None
                            if k is not None:
                                seen[(r, c)] = k
                                newest = newest or day
        if len(seen) >= ENOUGH * len(elev):
            break
    if len(seen) < MIN_PIXELS:
        return None
    snow = sorted(elev[p] for p, s in seen.items() if s)
    bare = sorted(elev[p] for p, s in seen.items() if not s)
    clear = round(len(seen) / len(elev), 2)
    if not snow:
        return {"line": None, "source": "MODIS", "day": newest, "clear": clear}
    if not bare:
        return {"line": d["min"], "source": "MODIS", "day": newest, "clear": clear}
    # the height that misclassifies fewest: snow below it plus bare above it
    best, err_best = None, None
    lo, hi = min(snow[0], bare[0]), max(snow[-1], bare[-1])
    si = bi = 0
    for h in range(lo - lo % 25, hi + 25, 25):
        while si < len(snow) and snow[si] < h:
            si += 1
        while bi < len(bare) and bare[bi] < h:
            bi += 1
        err = si + (len(bare) - bi)
        if err_best is None or err < err_best:
            best, err_best = h, err
    return {"line": best, "source": "MODIS", "day": newest, "clear": clear}


def prune():
    """tiles older than the window go"""
    root = os.path.join(CACHE, "tiles")
    cut = (datetime.date.today() - datetime.timedelta(days=DAYS + 2)).isoformat()
    for layer in os.listdir(root) if os.path.isdir(root) else []:
        for day in os.listdir(os.path.join(root, layer)):
            if day < cut:
                for f in os.listdir(os.path.join(root, layer, day)):
                    os.remove(os.path.join(root, layer, day, f))
                os.rmdir(os.path.join(root, layer, day))


def main():
    sid = sys.argv[1] if len(sys.argv) > 1 else ""
    if sid not in CLIMATE:
        sys.exit("unknown sheet: " + sid)
    climate = {"line": CLIMATE[sid], "source": "CLIMATE", "day": None, "clear": 0}
    if CLIMATE[sid] is None:
        print(json.dumps(climate))
        return
    last = os.path.join(CACHE, sid + ".json")
    try:
        prune()
        got = measure(sid)
    except Exception:
        got = None
    if got:
        os.makedirs(CACHE, exist_ok=True)
        with open(last, "w") as f:
            json.dump(got, f)
        print(json.dumps(got))
        return
    try:
        prev = json.load(open(last))
        if (datetime.date.today() - datetime.date.fromisoformat(prev["day"])).days <= STALE:
            print(json.dumps(prev))
            return
    except Exception:
        pass
    print(json.dumps(climate))


if __name__ == "__main__":
    main()
