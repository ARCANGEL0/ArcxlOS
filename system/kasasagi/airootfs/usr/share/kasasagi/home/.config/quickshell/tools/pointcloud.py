#!/usr/bin/env python3
"""Renders a lidar-style point cloud wallpaper from one of the survey sheets (survey/<id>.json, tools/survey.py):
the terrain as light grey scan dots on charcoal, with dropouts where the scan failed. Nothing is drawn on it: no marks,
no labels. Beside each render goes OUT.json for the backdrop (Backdrop.qml): the horizon's height (a fraction of the
picture); OUT-masks.png: the ground snow can hold (red: gentle slopes and crests), the far crests the wind strips
(green) and how far the terrain is on each pixel (blue); and OUT-elev.png: the real height of the nearest terrain on
each pixel, the sheet's min .. max as 0 .. 255. The snow itself isn't baked in: the backdrop's shader lays it above
the live snowline (tools/snowline.py); only the deep-snow rounding follows the climatic one. --meta writes only OUT.json. Needs numpy and Pillow.

    python3 tools/pointcloud.py [ID] [OUT.png] [--size 2560x1440] [--seed N] [--meta] [--see-through]
    python3 tools/pointcloud.py --all pointcloud --size 2560x1440   # every sheet, for the backdrop (Backdrop.qml)
"""
import argparse
import base64
import json
import os
import sys

import numpy as np
from PIL import Image, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from snowline import CLIMATE  # noqa: E402
# the scan's warm light grey on Replika's charcoal (#151515)
CLOUD = (200, 198, 192)
BASE = (24, 24, 24)  # its scanlines and vignette bring it down to about #151515
# metres the permanent snow (CLIMATE) fades in over, for the deep-snow rounding and the denser returns
SNOW_BAND = 400
# nearer terrain hides what's behind it (see render); OCCLUDE_TOL: how much deeper than the nearest return on a pixel a
# return may lie and still show, as a factor
OCCLUDE = True
OCCLUDE_TOL = 1.12
BAYER = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]) / 16.0

def load(sid):
    d = json.load(open(os.path.join(HERE, "..", "survey", sid + ".json")))
    h = np.frombuffer(base64.b64decode(d["heights"]), dtype="<i2").reshape(d["h"], d["w"]).astype(float)
    return d, h

def blur(a, sigma):
    """a separable gaussian blur of a 2D array, edges held"""
    r = int(sigma * 3) + 1
    k = np.exp(-np.arange(-r, r + 1) ** 2 / (2 * sigma * sigma))
    k /= k.sum()
    a = np.pad(a, r, mode="edge")
    a = np.apply_along_axis(lambda v: np.convolve(v, k, mode="same"), 0, a)
    a = np.apply_along_axis(lambda v: np.convolve(v, k, mode="same"), 1, a)
    return a[r:-r, r:-r]

def render(sid, W, H, seed):
    rng = np.random.default_rng(seed)
    d, h = load(sid)
    # smooth upsample so the cloud is dense but still irregular
    up = 3
    img = Image.fromarray(h.astype(np.float32), mode="F").resize((d["w"] * up, d["h"] * up), Image.BICUBIC)
    z = np.asarray(img, float)
    metres = z.copy()
    # how far above the permanent snowline each point is, 0 bare .. 1 snowbound
    line = CLIMATE.get(sid)
    above = np.zeros_like(z) if line is None else np.clip((z - line) / SNOW_BAND + 0.5, 0, 1)
    # deep snow: detail filled in and rounded, most in the hollows, so ridges keep their edge; only above the snowline
    soft = blur(z, 2.5)
    hi = np.clip((z - np.percentile(z, 30)) / max(1.0, np.percentile(z, 90) - np.percentile(z, 30)), 0, 1)
    z = soft + (z - soft) * (1 - 0.75 * (1 - hi) * above)
    # relief exaggerated 10x but capped at 0.35 of the width, so mountains don't become needles
    width_m = max(1.0, d["widthKm"] * 1000)
    span = max(1.0, float(np.percentile(z, 99) - np.percentile(z, 1)))
    z = (z - z.mean()) / width_m * min(10.0, 0.35 / (span / width_m))
    # mirrored 3 across and 2 deep so the cloud runs off both sides and to the horizon
    row = np.hstack([z[:, ::-1], z, z[:, ::-1]])
    z = np.vstack([row, row[::-1]])
    row = np.hstack([above[:, ::-1], above, above[:, ::-1]])
    above = np.vstack([row, row[::-1]])
    row = np.hstack([metres[:, ::-1], metres, metres[:, ::-1]])
    metres = np.vstack([row, row[::-1]])
    gh, gw = z.shape
    sh = gh // 2  # one sheet's rows

    # jittered grid, like scan returns rather than a lattice
    ys, xs = np.mgrid[0:gh, 0:gw].astype(float)
    xs += rng.uniform(-0.45, 0.45, xs.shape)
    ys += rng.uniform(-0.45, 0.45, ys.shape)
    gi, gj = np.clip(ys.round().astype(int), 0, gh - 1), np.clip(xs.round().astype(int), 0, gw - 1)
    zz = z[gi, gj]
    snowbound = above[gi, gj]
    mm = metres[gi, gj]
    X = (xs / gw - 0.5) * 6.0
    D = ys / sh  # 0 near, 2 far

    # camera above the near edge, looking out to a low horizon
    cam = 0.42
    depth = 0.3 + D * 2.4
    horizon = H * 0.22
    f = H * 0.62
    px = W * 0.5 + X * W * 0.34 / depth * 1.6
    py = horizon + (cam - zz) * f / depth

    # shade by slope toward a low light: lit slopes brighter, shadow slopes dim
    gy, gx = np.gradient(z)
    lit = np.clip(0.55 + (-gx * 0.7 + gy * 0.3) * 120, 0.15, 1.0)
    fade = np.clip(1.25 - D * 0.5, 0.2, 1)  # distance fades into the dark
    inten = lit * fade
    # snow holds on gentle ground; steep rock stays dark. Rendered bare: the shader brightens it where it lies
    slope = np.hypot(gx, gy)
    hold = np.clip(1.4 - slope / max(1e-9, np.percentile(slope, 75)), 0, 1)
    inten = inten * 0.5
    # convex high crests get a rim so ridgelines read sharp: bright where the snow is permanent, a faint edge on bare
    # rock (bright there, a lone cone read as a snowcap)
    lap = np.gradient(gy, axis=0) + np.gradient(gx, axis=1)
    crest = np.clip(-lap / max(1e-9, np.percentile(-lap, 97)), 0, 1) ** 1.5
    crest *= np.clip((z - np.percentile(z, 40)) / max(1e-9, np.percentile(z, 85) - np.percentile(z, 40)), 0, 1)
    inten = inten * (1 + (0.25 + 0.65 * snowbound) * crest)
    hold = np.maximum(hold, crest)

    # scan failure: thinning with distance, dead rows and a banded glitch strip; the permanent snow returns denser
    keep = rng.random(inten.shape) < (0.35 + 0.65 * fade + 0.2 * hold * snowbound)
    for _ in range(10):
        y0 = rng.uniform(0, gh)
        keep &= ~((ys > y0) & (ys < y0 + rng.uniform(0.6, 2.2)))
    band = rng.uniform(0.25, 0.5) * sh
    shift = (np.abs(ys - band) < sh * 0.018)
    px = px + shift * rng.uniform(25, 60)

    canvas = np.zeros((H, W), float)
    ix, iy = px.round().astype(int), py.round().astype(int)
    ok = keep & (ix >= 1) & (ix < W - 1) & (iy >= 1) & (iy < H - 1)
    # occlusion: nearer terrain hides the ranges behind it. Each pixel keeps only the returns within OCCLUDE_TOL of
    # the nearest one there; the nearest depth spreads 2 px first, so a near slope's sparse dots also cover the gaps
    # between them. OCCLUDE = False draws every return (see-through).
    if OCCLUDE:
        near = np.full((H, W), np.inf)
        np.minimum.at(near, (iy[ok], ix[ok]), depth[ok])
        for _ in range(2):
            p_ = np.pad(near, 1, mode="constant", constant_values=np.inf)
            near = np.min([p_[1 + dy:H + 1 + dy, 1 + dx:W + 1 + dx] for dy in (-1, 0, 1) for dx in (-1, 0, 1)], axis=0)
        ok &= depth <= near[np.clip(iy, 0, H - 1), np.clip(ix, 0, W - 1)] * OCCLUDE_TOL
    w = inten[ok] * 1.5 / depth[ok] ** 1.2
    np.add.at(canvas, (iy[ok], ix[ok]), w)
    # OUT-masks.png for the backdrop: red = ground that holds snow, green = far crests (spindrift)
    snowc, crestc = np.zeros((H, W)), np.zeros((H, W))
    np.add.at(snowc, (iy[ok], ix[ok]), w * hold[ok])
    # OUT-elev.png: the nearest terrain's real height, the nearest points weighing far the most
    we = 1 / depth[ok] ** 6
    esum, ewt = np.zeros((H, W)), np.zeros((H, W))
    np.add.at(esum, (iy[ok], ix[ok]), we * mm[ok])
    np.add.at(ewt, (iy[ok], ix[ok]), we)
    np.add.at(crestc, (iy[ok], ix[ok]), w * crest[ok] * np.clip(D[ok] - 0.7, 0, 1))
    # blue = nearest terrain depth per pixel (0 at depth 0.3 .. 1 at 5.1 and sky), gaps closed so ridges hide
    # what's behind; the backdrop's snowfall uses it
    zb = np.full((H, W), np.inf)
    np.minimum.at(zb, (iy[ok], ix[ok]), depth[ok])
    for _ in range(3):
        p_ = np.pad(zb, 1, mode="constant", constant_values=np.inf)
        zb = np.min([p_[1 + dy:H + 1 + dy, 1 + dx:W + 1 + dx] for dy in (-1, 0, 1) for dx in (-1, 0, 1)], axis=0)
    # below the skyline everything is ground: gaps take the depth just below (slightly nearer)
    has = np.isfinite(zb)
    top = np.where(has.any(0), np.argmax(has, 0), H)
    rows = np.arange(H)[:, None]
    idx = np.where(has, rows, H)
    below = np.minimum.accumulate(idx[::-1], axis=0)[::-1]
    filled = np.where(below < H, zb[np.minimum(below, H - 1), np.arange(W)[None, :]], 0.3)
    zb = np.where(rows >= top[None, :], np.where(has, zb, filled), np.inf)
    mask_b = np.clip((np.where(np.isfinite(zb), zb, 5.1) - 0.3) / 4.8, 0, 1)
    seen = blur(canvas, 2.0)
    mask_r = np.clip(blur(snowc, 2.0) / np.maximum(seen, 1e-3), 0, 1) * np.clip(seen * 8, 0, 1)
    mask_g = np.clip(blur(crestc, 2.0) / np.maximum(seen, 1e-3), 0, 1) * np.clip(seen * 8, 0, 1)
    masks = Image.fromarray((np.dstack([mask_r, mask_g, mask_b]) * 255).astype(np.uint8)).resize((W // 2, H // 2), Image.BILINEAR)
    em = blur(esum, 2.0) / np.maximum(blur(ewt, 2.0), 1e-12)
    en = np.where(blur(ewt, 2.0) > 1e-9, (em - d["min"]) / max(1, d["max"] - d["min"]), 0)
    elev = Image.fromarray((np.clip(en, 0, 1) * 255).astype(np.uint8), mode="L").resize((W // 2, H // 2), Image.BILINEAR)

    # glow + bloom
    g = Image.fromarray(np.clip(canvas, 0, 1).__mul__(255).astype(np.uint8))
    bloom = np.asarray(g.filter(ImageFilter.GaussianBlur(3)), float) / 255
    c = np.clip(canvas, 0, 1) * 0.85 + bloom * 1.3
    c = np.clip(c, 0, 1)

    # ordered dither to a few levels
    lv = 5
    c = np.floor(c * (lv - 1) + BAYER[np.arange(H)[:, None] % 4, np.arange(W)[None, :] % 4]) / (lv - 1)

    INK = np.array(CLOUD, float)
    COLD = INK * 0.7
    base = np.array(BASE, float)
    rgb = base + c[..., None] * (INK - base)
    # the bloom carries a little of the cloud's colour
    rgb += np.clip(bloom, 0, 0.3)[..., None] * COLD * 0.15

    # scanlines, vignette, grain, faint horizontal jitter
    rows = np.arange(H)
    rgb *= (1 - 0.22 * (rows % 3 == 0))[:, None, None]
    yy, xx = np.mgrid[0:H, 0:W]
    v = 1 - 0.55 * (((xx - W / 2) / (W / 2)) ** 2 + ((yy - H / 2) / (H / 2)) ** 2) ** 1.2
    # the vignette darkens the returns hard and the charcoal barely
    v = np.clip(v, 0.2, 1)[..., None]
    rgb = base * (0.8 + 0.2 * v) + (rgb - base) * v
    rgb += rng.normal(0, 3.2, (H, W, 1))
    out = Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8))

    return out, {"horizon": round(horizon / H, 5)}, masks, elev

META_ONLY = False

def save(img, meta, masks, elev, path, **kw):
    if not META_ONLY:
        img.save(path, **kw)
        masks.save(os.path.splitext(path)[0] + "-masks.png", optimize=True)
        elev.save(os.path.splitext(path)[0] + "-elev.png", optimize=True)
    with open(os.path.splitext(path)[0] + ".json", "w") as f:
        json.dump(meta, f)

if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("id", nargs="?", default="gale")
    ap.add_argument("out", nargs="?", default="pointcloud.png")
    ap.add_argument("--all", metavar="DIR", help="render every sheet in survey/ into DIR as <id>.jpg instead")
    ap.add_argument("--size", default="2560x1440")
    ap.add_argument("--seed", type=int, default=7)
    ap.add_argument("--meta", action="store_true", help="write only the .json beside the picture, not the picture")
    ap.add_argument("--see-through", action="store_true", help="see-through: every return shows, nothing hidden")
    a = ap.parse_args()
    w, h = map(int, a.size.split("x"))
    META_ONLY = a.meta
    if a.see_through:
        OCCLUDE = False
    if a.all:
        os.makedirs(a.all, exist_ok=True)
        for sid in json.load(open(os.path.join(HERE, "..", "survey", "index.json"))):
            save(*render(sid, w, h, a.seed), os.path.join(a.all, sid + ".jpg"), quality=92, subsampling=0)
            print("wrote", sid)
    else:
        save(*render(a.id, w, h, a.seed), a.out)
        print("wrote", a.out)
