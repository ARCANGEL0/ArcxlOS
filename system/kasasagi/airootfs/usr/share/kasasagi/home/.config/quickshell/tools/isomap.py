#!/usr/bin/env python3
"""Builds bartmoss's net map (netmap/*-iso.json, drawn by Backdrop.qml): one city district's buildings with their
heights, and its streets, from OpenStreetMap data, raised into towers and drawn isometric. Replika's survey sheets
map real terrain (tools/survey.py); this maps a real city seen from the net.

  tools/isomap.py OSM.json ID PLACE DISTRICT S,W,N,E [--guess LO,HI] [--streets STREETS.json]

OSM.json is an Overpass answer (`out geom;`) for the box's buildings and streets, e.g.
  [out:json];(way["building"](S,W,N,E);way["highway"](S,W,N,E););out geom;
(--streets: the streets from another file instead). It writes netmap/ID-iso.json; list it in netmap/index.json for
the backdrop to rotate it in (one district a day, like Replika's survey sheets). PLACE and DISTRICT are the sheet's
STANDORT and BEZIRK rows. Heights: the `height` tag, else `building:levels` x 3.1 m,
else a guess from the type (small sheds and houses low, the rest between --guess LO and HI metres, varied per
building: Kowloon's blocks 35-85, Tokyo's 12-45, an old European centre 10-22); and where it starts (min_height or building:min_level: a tower on a podium, a hotel over a station). Each
building is [height, base, x0, y0, x1, y1, ...]. Footprints are simplified (1 m), slivers under 20 m2 dropped, and the buildings written in the order to draw
them (in_order: back to front, a tower always after the podium it stands in, anything hidden inside dropped). Map data (c) OpenStreetMap contributors, ODbL.
"""
import json
import math
import re
import sys

LOW = {"house", "hut", "shed", "roof", "garage", "garages", "kiosk", "toilets", "carport", "service", "bunker"}
STREETS = {"motorway", "trunk", "primary", "secondary", "tertiary", "residential", "unclassified", "living_street",
           "motorway_link", "trunk_link", "primary_link", "secondary_link", "tertiary_link"}

def rdp(pts, eps):
    if len(pts) < 3:
        return pts
    (x1, y1), (x2, y2) = pts[0], pts[-1]
    dx, dy = x2 - x1, y2 - y1
    norm = math.hypot(dx, dy) or 1e-9
    best, idx = 0.0, 0
    for i in range(1, len(pts) - 1):
        x, y = pts[i]
        d = abs(dy * x - dx * y + x2 * y1 - y2 * x1) / norm
        if d > best:
            best, idx = d, i
    if best <= eps:
        return [pts[0], pts[-1]]
    return rdp(pts[: idx + 1], eps)[:-1] + rdp(pts[idx:], eps)

def area(pts):
    return 0.5 * sum(pts[i][0] * pts[i - 1][1] - pts[i - 1][0] * pts[i][1] for i in range(len(pts)))

GUESS = (35.0, 85.0)

def height(tags, wid):
    for key in ("height", "building:height"):
        m = re.match(r"\s*([\d.]+)", tags.get(key, ""))
        if m:
            return float(m.group(1))
    m = re.match(r"\s*(\d+)", tags.get("building:levels", ""))
    if m:
        return int(m.group(1)) * 3.1 + 2.0
    if tags.get("building") in LOW:
        return 4.0
    r = ((wid * 2654435761) % 1000) / 1000
    return GUESS[0] + (GUESS[1] - GUESS[0]) * r

def inside(p, poly):
    x, y = p
    c = False
    for i in range(len(poly)):
        (x1, y1), (x2, y2) = poly[i - 1], poly[i]
        if (y1 > y) != (y2 > y) and x < (x2 - x1) * (y - y1) / (y2 - y1) + x1:
            c = not c
    return c

def in_order(buildings):
    """The buildings in the order to draw them, back to front for the isometric view (by their footprint's middle,
    x + y). OpenStreetMap often maps a tower and the podium it stands on (or a rooftop plant room) as two overlapping
    outlines: one inside a bigger one and no taller is hidden anyway, so it's dropped; one taller (the tower) is drawn
    straight after the building it stands in, never before."""
    polys = [[(b[i], b[i + 1]) for i in range(2, len(b), 2)] for b in buildings]
    cents = [(sum(x for x, _ in p) / len(p), sum(y for _, y in p) / len(p)) for p in polys]
    areas = [abs(area(p)) for p in polys]
    grid = {}
    for i, p in enumerate(polys):
        xs, ys = [x for x, _ in p], [y for _, y in p]
        for gx in range(int(min(xs) // 50), int(max(xs) // 50) + 1):
            for gy in range(int(min(ys) // 50), int(max(ys) // 50) + 1):
                grid.setdefault((gx, gy), []).append(i)
    key = [c[0] + c[1] for c in cents]
    drop = set()
    host = {}
    for i, c in enumerate(cents):
        best = None
        for j in grid.get((int(c[0] // 50), int(c[1] // 50)), []):
            if j != i and areas[j] > areas[i] and inside(c, polys[j]) and (best is None or areas[j] < areas[best]):
                best = j
        # a raised building (hotel over a station) stands on what's under its middle, drawn after it
        if buildings[i][1] > 0:
            under = [j for j in grid.get((int(c[0] // 50), int(c[1] // 50)), [])
                     if j != i and buildings[j][0] <= buildings[i][1] + 1 and inside(c, polys[j])]
            if under:
                host[i] = max(under, key=lambda j: buildings[j][0])
                continue
        if best is None:
            continue
        if buildings[i][0] <= buildings[best][0]:
            drop.add(i)
        else:
            host[i] = best
    # a building on top goes just after its host (hosts settled first, so a tower on a podium on a plinth still works)
    def settle(i, depth=0):
        if i in host and depth < 8:
            key[i] = max(key[i], settle(host[i], depth + 1) + 1e-3)
        return key[i]
    for i in host:
        settle(i)
    keep = [i for i in range(len(buildings)) if i not in drop]
    keep.sort(key=lambda i: key[i])
    return [buildings[i] for i in keep]

def base(tags):
    """Where a building starts above the ground: OpenStreetMap's min_height, else building:min_level x 3.1 m (a tower
    standing on a podium, a hotel over a station), else 0."""
    m = re.match(r"\s*([\d.]+)", tags.get("min_height", ""))
    if m:
        return float(m.group(1))
    m = re.match(r"\s*(\d+)", tags.get("building:min_level", ""))
    return int(m.group(1)) * 3.1 if m else 0.0

def main():
    global GUESS
    import argparse
    ap = argparse.ArgumentParser()
    ap.add_argument("osm")
    ap.add_argument("id")
    ap.add_argument("place")
    ap.add_argument("district")
    ap.add_argument("box")
    ap.add_argument("--guess", default="35,85")
    ap.add_argument("--streets")
    a = ap.parse_args()
    GUESS = tuple(map(float, a.guess.split(",")))
    out = f"netmap/{a.id}-iso.json"
    s, w, n, e = map(float, a.box.split(","))
    lat0, lon0 = (s + n) / 2, (w + e) / 2
    kx, ky = 111320 * math.cos(math.radians(lat0)), 110540
    W, H = (e - w) * kx, (n - s) * ky

    def proj(p):
        return ((p["lon"] - w) * kx, (n - p["lat"]) * ky)

    buildings = []
    osm = json.load(open(a.osm))["elements"]
    for el in osm:
        if el.get("type") != "way" or not el.get("geometry") or "building" not in el.get("tags", {}):
            continue
        pts = [proj(p) for p in el["geometry"]]
        if pts[0] == pts[-1]:
            pts = pts[:-1]
        if len(pts) < 3:
            continue
        # a ring has no length to measure against: split at the farthest point and simplify both halves
        far = max(range(len(pts)), key=lambda i: math.hypot(pts[i][0] - pts[0][0], pts[i][1] - pts[0][1]))
        pts = rdp(pts[: far + 1], 1.0)[:-1] + rdp(pts[far:] + [pts[0]], 1.0)[:-1]
        if len(pts) < 3 or abs(area(pts)) < 20:
            continue
        if area(pts) < 0:              # one winding for all: counter-clockwise on screen (y down)
            pts.reverse()
        tags = el.get("tags", {})
        h, z0 = height(tags, el["id"]), base(tags)
        if z0 >= h - 1:
            z0 = 0.0
        buildings.append([round(h, 1), round(z0, 1)] + [round(v, 1) for xy in pts for v in xy])

    buildings = in_order(buildings)

    streets = []
    for el in (json.load(open(a.streets))["elements"] if a.streets else osm):
        if el.get("type") != "way" or el.get("tags", {}).get("highway") not in STREETS or not el.get("geometry"):
            continue
        pts = [proj(p) for p in el["geometry"] if s <= p["lat"] <= n and w <= p["lon"] <= e]
        pts = rdp(pts, 1.5)
        if len(pts) >= 2:
            streets.append([round(v, 1) for xy in pts for v in xy])

    result = {"place": a.place, "name": a.district, "w": round(W, 1), "h": round(H, 1), "credit": "(c) OpenStreetMap contributors, ODbL",
              "buildings": buildings, "streets": streets}
    json.dump(result, open(out, "w"), separators=(",", ":"))
    tall = sum(1 for b in buildings if b[0] >= 30)
    print(out, f"{W:.0f} x {H:.0f} m", len(buildings), "buildings", tall, "towers", len(streets), "streets")

if __name__ == "__main__":
    main()
