#!/usr/bin/env python3
"""Renders covert mode's wallpaper: Prague's Old Town and Malá Strana at dusk, from OpenStreetMap, the buildings raised
and drawn as dark faces with gold edges that melt into a warm haze, over a faint hex grid (Mankind Divided's colours:
black and gold). Needs numpy and Pillow. Covert's desktop and lock screen show the newest image in Wallpapers in the pictures folder
(Wallpaper.qml), so write it there.

    python3 tools/prague.py --fetch prague.json          # download the buildings and streets (Overpass), once
    python3 tools/prague.py prague.json ~/Pictures/Wallpapers/prague.jpg [--size 2560x1440] [--seed N]

Map data (c) OpenStreetMap contributors, ODbL.
"""
import argparse
import json
import math
import urllib.parse
import urllib.request

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

BOX = (50.0795, 14.3950, 50.0925, 14.4320)  # S, W, N, E: Malá Strana across the river to the Old Town
LAT0, LON0 = 50.0860, 14.4130
GOLD = np.array([236, 182, 72], float)
HAZE = np.array([58, 40, 18], float)
STREETS = {"motorway", "trunk", "primary", "secondary", "tertiary", "residential", "unclassified", "living_street",
           "pedestrian", "footway", "service"}


def fetch(out):
    s, w, n, e = BOX
    q = f'[out:json][timeout:120];(way["building"]({s},{w},{n},{e});way["highway"]({s},{w},{n},{e}););out geom;'
    req = urllib.request.Request("https://overpass-api.de/api/interpreter", data=urllib.parse.urlencode({"data": q}).encode(),
                                 headers={"User-Agent": "covert-wallpaper-builder"})
    with urllib.request.urlopen(req, timeout=180) as r:
        open(out, "wb").write(r.read())
    print("wrote", out)


def local(geom):
    """lat/lon points to metres east, north of the map's centre"""
    k = 111320 * math.cos(math.radians(LAT0))
    return [((p["lon"] - LON0) * k, (p["lat"] - LAT0) * 110574) for p in geom]


def load(path, rng):
    data = json.load(open(path))
    buildings, streets = [], []
    for el in data["elements"]:
        tags, geom = el.get("tags", {}), el.get("geometry")
        if not geom or len(geom) < 3 and "building" in tags:
            continue
        pts = local(geom)
        if "building" in tags:
            if pts[0] == pts[-1]:
                pts = pts[:-1]
            if len(pts) < 3:
                continue
            area = sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(pts, pts[1:] + pts[:1])) / 2
            if abs(area) < 25:
                continue
            if area < 0:
                pts.reverse()  # counter-clockwise, so each wall's outward normal is (dy, -dx)
            try:
                h = float(str(tags.get("height", "x")).split()[0])
            except ValueError:
                try:
                    h = float(tags["building:levels"]) * 3.2 + 2
                except (KeyError, ValueError):
                    h = rng.uniform(15, 25)
            buildings.append((pts, min(h, 90)))
        elif tags.get("highway") in STREETS:
            streets.append(pts)
    return buildings, streets


class Camera:
    def __init__(self, pos, target, W, H, fov):
        self.pos = np.array(pos, float)
        f = np.array(target, float) - self.pos
        self.f = f / np.linalg.norm(f)
        self.r = np.cross(self.f, [0, 0, 1])
        self.r /= np.linalg.norm(self.r)
        self.u = np.cross(self.r, self.f)
        self.W, self.H = W, H
        self.px = (W / 2) / math.tan(math.radians(fov) / 2)

    def project(self, p):
        d = np.asarray(p, float) - self.pos
        z = d @ self.f
        if z < 3:
            return None
        return (self.W / 2 + self.px * (d @ self.r) / z, self.H / 2 - self.px * (d @ self.u) / z, z)

    def dist(self, p):
        return float(np.linalg.norm(np.asarray(p, float) - self.pos))


def fog(dist, far):
    return min(1.0, (dist / far) ** 0.85)


def mix(a, b, t):
    return a + (b - a) * t


def render(path, W, H, seed):
    rng = np.random.default_rng(seed)
    buildings, streets = load(path, rng)
    S = 2  # supersample
    w, h = W * S, H * S
    cam = Camera((-1150, -330, 150), (380, 30, 0), w, h, 58)
    far = 2300.0

    # sky and haze: black at the top, a warm glow on the horizon
    horizon = h / 2 - cam.px * math.tan(math.asin(cam.f[2]))
    t = np.clip((np.arange(h)[:, None] - horizon * 0.15) / (horizon * 0.85 + 1), 0, 1) ** 1.6
    sky = mix(np.array([3, 4, 8], float), HAZE * 1.25, t)
    below = np.clip((np.arange(h)[:, None] - horizon) / (h - horizon + 1), 0, 1)
    ground = mix(HAZE * 0.8, np.array([5, 4, 3], float), below ** 0.5)
    bg = np.where(np.arange(h)[:, None] < horizon, sky, ground)
    img = Image.fromarray(np.broadcast_to(bg[:, None, :], (h, w, 3)).astype(np.uint8))
    dr = ImageDraw.Draw(img)

    def line(a, b, col, width):
        pa, pb = cam.project(a), cam.project(b)
        if pa and pb:
            dr.line([pa[:2], pb[:2]], fill=tuple(int(c) for c in col), width=width)

    def tone(dist, bright):
        t = fog(dist, far)
        return mix(GOLD * bright, HAZE, t)

    # ground: a few wide, faint concentric rings around the focal point (a quiet survey mark)
    fx, fy = 380.0, 30.0
    for R in (250, 500, 800, 1150):
        pts_ring = [cam.project((fx + R * math.cos(k * math.tau / 360), fy + R * math.sin(k * math.tau / 360), 0)) for k in range(361)]
        for k in range(360):
            p, q = pts_ring[k], pts_ring[k + 1]
            if p and q:
                d = cam.dist((fx + R * math.cos(k * math.tau / 360), fy + R * math.sin(k * math.tau / 360), 0))
                dr.line([p[:2], q[:2]], fill=tuple(int(c) for c in tone(d, 0.28)), width=1)
    for pts in streets:
        for a, b in zip(pts, pts[1:]):
            line((*a, 0), (*b, 0), tone(cam.dist((*a, 0)), 0.2), 1)

    # buildings, far to near, each wall dark with a gold edge, roofs outlined brighter
    order = sorted(buildings, key=lambda b: -cam.dist((*np.mean(b[0], axis=0), 0)))
    for pts, ht in order:
        cx, cy = np.mean(pts, axis=0)
        dist = cam.dist((cx, cy, ht / 2))
        if dist > far or cam.project((cx, cy, ht / 2)) is None:
            continue
        t = fog(dist, far)
        walls = []
        for a, b in zip(pts, pts[1:] + pts[:1]):
            n = np.array([b[1] - a[1], a[0] - b[0]])
            mid = np.array([(a[0] + b[0]) / 2, (a[1] + b[1]) / 2])
            if n @ (cam.pos[:2] - mid) <= 0:
                continue
            walls.append((np.linalg.norm(mid - cam.pos[:2]), a, b, n / (np.linalg.norm(n) + 1e-9)))
        for _, a, b, n in sorted(walls, key=lambda x: -x[0]):
            quad = [cam.project(p) for p in ((*a, 0), (*b, 0), (*b, ht), (*a, ht))]
            if not all(quad):
                continue
            face = 0.5 + 0.5 * float(n @ np.array([0.6, 0.8]))  # lit from the north-east
            fill = mix(np.array([9, 7, 5], float) + GOLD * 0.05 * face, HAZE * 0.9, t)
            dr.polygon([p[:2] for p in quad], fill=tuple(int(c) for c in fill))
            edge = tone(dist, 0.55 + 0.35 * face)
            line((*a, 0), (*a, ht), edge, 1)
            line((*b, 0), (*b, ht), edge, 1)
            line((*a, ht), (*b, ht), tone(dist, 0.85), 2)
        if cam.pos[2] > ht:
            roof = [cam.project((*p, ht)) for p in pts]
            if all(roof):
                dr.polygon([p[:2] for p in roof], fill=tuple(int(c) for c in mix(np.array([6, 5, 4], float), HAZE * 0.8, t)))
                for i in range(len(pts)):
                    line((*pts[i], ht), (*pts[(i + 1) % len(pts)], ht), tone(dist, 1.0), 2)

    img = img.resize((W, H), Image.LANCZOS)
    a = np.asarray(img, float)
    # bloom on the gold, vignette, a little grain
    glow = np.asarray(img.filter(ImageFilter.GaussianBlur(H / 90)), float)
    glow2 = np.asarray(img.filter(ImageFilter.GaussianBlur(H / 22)), float)
    a = 255 - (255 - a) * (255 - glow * 0.55) / 255
    a = 255 - (255 - a) * (255 - glow2 * 0.5) / 255
    yy, xx = np.mgrid[0:H, 0:W]
    v = 1 - 0.6 * (((xx - W / 2) / (W / 2)) ** 2 + ((yy - H / 2) / (H / 2)) ** 2) ** 1.1
    a *= np.clip(v, 0.25, 1)[..., None]
    a += rng.normal(0, 2.4, (H, W, 1))
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("src", help="the OSM json (with --fetch, where to write it)")
    ap.add_argument("out", nargs="?")
    ap.add_argument("--fetch", action="store_true")
    ap.add_argument("--size", default="2560x1440")
    ap.add_argument("--seed", type=int, default=7)
    a = ap.parse_args()
    if a.fetch:
        fetch(a.src)
    else:
        w, h = map(int, a.size.split("x"))
        render(a.src, w, h, a.seed).save(a.out, quality=94, subsampling=0)
        print("wrote", a.out)
