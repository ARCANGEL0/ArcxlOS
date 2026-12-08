#!/usr/bin/env python3
"""Writes the two logos the alternate backdrops show on a plain ground (Backdrop.qml): ONO-SENDAI (bartmoss), in pale
phosphor green with a red blossom, and PENROSE (Replika), the monochrome Field Manual logo (a 113 x 114 pixel ring and
Penrose triangle, held in RING below, one pixel a block) in Replika's off-white with the caption PENROSE-512 in the same
pixel face. Both go to logos/ as transparent PNGs, cropped to the drawing: Ono-Sendai is flat vector shapes,
supersampled, its lettering set in fonts, at a size that holds on a 4K screen; Penrose stays at its own pixels, which
Backdrop.qml scales by whole blocks. The CRT look (scanlines, bloom, convergence, tube warm-up) is the backdrop's shader
(shaders/crt.frag). The Ono-Sendai tagline says CYBERSPACE 7, as in the herdr theme's note. Needs Pillow, and fc-match
for the fonts (IBM Plex Sans JP Bold; RubikMonoOne.ttf is in fonts/).

    python3 tools/logos.py [OUTDIR]        # default: ../logos
"""
import math
import os
import subprocess
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, "..", "logos")


def font_file(pattern):
    path = subprocess.run(["fc-match", "-f", "%{file}", pattern], capture_output=True, text=True).stdout.strip()
    if not path:
        sys.exit("no font for " + pattern)
    return path


def trim(img, margin=0.04):
    """cropped to what is drawn, with a margin (a fraction of the larger side) the shader's halo can use"""
    box = img.getchannel("A").getbbox()
    m = int(max(box[2] - box[0], box[3] - box[1]) * margin)
    return img.crop((max(0, box[0] - m), max(0, box[1] - m), min(img.width, box[2] + m), min(img.height, box[3] + m)))


def ink_mask(text, path, px, tracking=0):
    """the text as a white-on-black mask, cropped to its ink"""
    f = ImageFont.truetype(path, px)
    w = int(sum(f.getlength(c) + tracking for c in text)) + px
    m = Image.new("L", (w, int(px * 1.6)), 0)
    d = ImageDraw.Draw(m)
    x = px // 2
    for c in text:
        d.text((x, px // 4), c, font=f, fill=255)
        x += f.getlength(c) + tracking
    return m.crop(m.getbbox())


def fit(mask, w, h, shear=0.0):
    """the mask stretched to exactly w x h, then leaned by `shear` (x per y)"""
    m = mask.resize((int(w), int(h)), Image.LANCZOS)
    if shear:
        pad = int(abs(shear) * h) + 2
        big = Image.new("L", (m.width + pad, m.height), 0)
        big.paste(m, (pad if shear < 0 else 0, 0))
        m = big.transform(big.size, Image.AFFINE, (1, shear, -shear * h / 2 + (0 if shear < 0 else 0), 0, 1, 0), Image.BICUBIC)
    return m


# ---------------------------------------------------------------- ONO-SENDAI
# measurements in the photo's pixels, from the logo's top-left (99, 93)
def ono_sendai(path, S=3.2):
    ox, oy, W, H = 99, 93, 426, 590
    pad = 24
    cw, ch = int((W + 2 * pad) * S), int((H + 2 * pad) * S)
    ink = (154, 208, 172)
    red = (255, 59, 92)
    mask = Image.new("L", (cw, ch), 0)
    d = ImageDraw.Draw(mask)
    bloom = Image.new("L", (cw, ch), 0)
    db = ImageDraw.Draw(bloom)

    def P(x, y):
        return ((x - ox + pad) * S, (y - oy + pad) * S)

    def stripes(box, pitch, duty, poly=None):
        """horizontal bars through a box (x0, y0, x1, y1), optionally clipped by a polygon"""
        x0, y0, x1, y1 = box
        layer = Image.new("L", (cw, ch), 0)
        ld = ImageDraw.Draw(layer)
        n = round((y1 - y0) / pitch)
        p = (y1 - y0) / n
        for i in range(n):
            ya = y0 + i * p + p * (1 - duty) / 2
            ld.rectangle([*P(x0 - 2, ya), *P(x1 + 2, ya + p * duty)], fill=255)
        if poly:
            clip = Image.new("L", (cw, ch), 0)
            ImageDraw.Draw(clip).polygon([P(*q) for q in poly], fill=255)
            layer = ImageChops.multiply(layer, clip)
        return layer

    acc = Image.new("L", (cw, ch), 0)
    # the slanted bar, the low block, the three-bar block and the framed emblem
    para = [(255, 93), (357, 93), (208, 398), (104, 398)]
    acc = ImageChops.lighter(acc, stripes((100, 93, 360, 398), 13.7, 0.62, para))
    acc = ImageChops.lighter(acc, stripes((296, 260, 400, 396), 13.9, 0.62))
    acc = ImageChops.lighter(acc, stripes((413, 258, 522, 397), 18.0, 0.58))
    d.rectangle([*P(412, 96), *P(522, 238)], fill=255)
    d.rectangle([*P(421, 105), *P(513, 229)], fill=0)
    # the blossom, in red: five petals round a hole
    cx, cy = 467, 167
    for k in range(5):
        a = -math.pi / 2 + k * 2 * math.pi / 5
        px, py = cx + 20 * math.cos(a), cy + 20 * math.sin(a)
        db.ellipse([*P(px - 15, py - 15), *P(px + 15, py + 15)], fill=255)
    db.ellipse([*P(cx - 7, cy - 7), *P(cx + 7, cy + 7)], fill=0)
    # the lettering
    kana = ink_mask("オノセンダイ", font_file("IBM Plex Sans JP:bold"), 200)
    latin = ink_mask("ONO-SENDAI", os.path.join(HERE, "..", "fonts", "RubikMonoOne.ttf"), 200, tracking=40)
    tag = ink_mask("サイバースペース 7", font_file("IBM Plex Sans JP:bold"), 120, tracking=10)
    for m, (x0, y0, x1, y1), sh in ((kana, (105, 427, 517, 520), -0.16), (latin, (102, 543, 517, 585), 0.0), (tag, (108, 650, 520, 678), 0.0)):
        t = fit(m, (x1 - x0) * S, (y1 - y0) * S, sh)
        mask.paste(ImageChops.lighter(mask.crop((int(P(x0, y0)[0]), int(P(x0, y0)[1]), int(P(x0, y0)[0]) + t.width, int(P(x0, y0)[1]) + t.height)), t),
                   (int(P(x0, y0)[0]), int(P(x0, y0)[1])))
    # the double rule
    for y in (610, 618):
        d.rectangle([*P(106, y), *P(519, y + 3)], fill=255)
    mask = ImageChops.lighter(mask, acc)
    img = Image.new("RGBA", (cw, ch), ink + (0,))
    img.paste(Image.new("RGBA", (cw, ch), ink + (255,)), (0, 0), mask)
    img.paste(Image.new("RGBA", (cw, ch), red + (255,)), (0, 0), bloom)
    img = trim(img)
    img.save(path, optimize=True)
    print("wrote", path, img.size)


# ---------------------------------------------------------------- PENROSE
PHOSPHOR = (232, 228, 218)       # Replika's off-white
# the logo's pixel face (5 rows): the letters are the source's own, the digits and the hyphen drawn to match
GLYPHS = {
    "P": ["#####", "#...#", "#####", "#....", "#...."],
    "E": ["#####", "#....", "###..", "#....", "#####"],
    "N": ["#####", "#...#", "#...#", "#...#", "#...#"],
    "R": ["#####", "#...#", "#####", "#..#.", "#...#"],
    "O": ["#####", "#...#", "#...#", "#...#", "#####"],
    "S": ["####", "#...", "####", "...#", "####"],
    "-": ["...", "...", "###", "...", "..."],
    "5": ["#####", "#....", "#####", "....#", "#####"],
    "1": [".#.", "##.", ".#.", ".#.", "###"],
    "2": ["#####", "....#", "#####", "#....", "#####"],
}
# the Field Manual logo, ring and Penrose triangle: 113 x 114 pixels, one row an integer, the leftmost pixel its top bit
RING_W, CANVAS_H = 113, 123
RING = [
    0x00000000000000000000000000000, 0x0000000000000fffe000000000000, 0x000000000001ffffff00000000000, 0x00000000001ff8003ff0000000000,
    0x0000000000ff000001fe000000000, 0x0000000003f00000001f800000000, 0x000000001f8000000003f00000000, 0x000000007e0000000000fc0000000,
    0x00000000f000000000001e0000000, 0x00000003c00000000000078000000, 0x0000000f80000000000003e000000, 0x0000001e00000000000000f000000,
    0x00000038000000000000003800000, 0x000000f0000000000000001e00000, 0x000001e000007fffffe0000f00000, 0x000003800000400ffff0000380000,
    0x000007000000800ffff00001c0000, 0x00000e000000801ffff80000e0000, 0x00001c000001001ffff8000070000, 0x000038000001003ffffc000038000,
    0x000070000002003ffffc00001c000, 0x0000e0000002007ffffe00000e000, 0x0000c0000004007ffffe000006000, 0x0001c000000400ffffff000007000,
    0x00038000000800ffffff000003800, 0x00070000000801ffffff800001c00, 0x00060000001001ffffff800000c00, 0x000e0000001003ffffffc00000e00,
    0x000c0000002003ffffffc00000600, 0x001c0000002007ffffffe00000700, 0x00380000004007ffffffe00000380, 0x0030000000400fffeffff00000180,
    0x0070000000800fffeffff000001c0, 0x0060000000801fffc7fff800000c0, 0x0060000001001fffaffff800000c0, 0x00e0000001003fff83fffc00000e0,
    0x00c0000002003fff2bfffc0000060, 0x01c0000002007fff01fffe0000070, 0x0180000002007ffeabfffe0000030, 0x018000000400fffe00ffff0000030,
    0x038000000400fffeaaffff0000038, 0x030000000801fffd007fff8000018, 0x030000000801fff9aaffff8000018, 0x030000001003fff8803fffc000018,
    0x070000001003fff0aabfffc00001c, 0x060000002007fff0401fffe00000c, 0x060000002007ffe06abfffe00000c, 0x06000000400fffe0200ffff00000c,
    0x06000000400fffc02aaffff00000c, 0x0e000000801fffc01007fff80000e, 0x0c000000801fff801aaffff800006, 0x0c000001003fff800803fffc00006,
    0x0c000001003fff000aabfffc00006, 0x0c000002007fff000401fffe00006, 0x0c000002007ffe0006abfffe00006, 0x0c00000400fffe000200ffff00006,
    0x0c00000400fffc0002aaffff00006, 0x0c00000801fffc0001007fff80006, 0x0c00000801fff80001aaffff80006, 0x0c00000803fff80000803fffc0006,
    0x0c00001003fff00000aabfffc0006, 0x0c00001007fff00000401fffe0006, 0x0c00002007ffe000006abfffe0006, 0x0e0000200fffe00000400ffff000e,
    0x060000400fffc000002aaffff000c, 0x060000401fffc000002007fff800c, 0x060000801fff8000001aaffff800c, 0x060000803fff8000001003fffc00c,
    0x070001003fff0000000aabfffc01c, 0x030001007fff0000000801fffe018, 0x030002007ffe00000006abfffe018, 0x03000200fffe0000000400ffff018,
    0x03800400fffffffffffaaaffff038, 0x01800400000000000002007fff830, 0x01800800000000000001aaffff830, 0x01c00800000000000001003fff870,
    0x00c01000000000000000aabfff860, 0x00e01000000000000000801fff0e0, 0x006020000000000000006abfff0c0, 0x00602000000000000000400ffe0c0,
    0x007040000000000000002aaffc1c0, 0x003040000000000000002007f8180, 0x003820000000000000001aaff0380, 0x001c1ffffffffffffffff003e0700,
    0x000c0aaaaaaaaaaaaaaaaaabc0600, 0x000e0400000000000000000180e00, 0x000602aaaaaaaaaaaaaaaaab00c00, 0x00070100000000000000000201c00,
    0x000380aaaaaaaaaaaaaaaaac03800, 0x0001c040000000000000000807000, 0x0000c02aaaaaaaaaaaaaaab006000, 0x0000e01fffffffffffffffe00e000,
    0x0000700000000000000000001c000, 0x00003800000000000000000038000, 0x00001c00000000000000000070000, 0x00000e000000000000000000e0000,
    0x000007000000000000000001c0000, 0x00000380000000000000000380000, 0x000001e0000000000000000f00000, 0x000000f0000000000000001e00000,
    0x00000038000000000000003800000, 0x0000001e00000000000000f000000, 0x0000000f80000000000003e000000, 0x00000003c00000000000078000000,
    0x00000000f000000000001e0000000, 0x000000007e0000000000fc0000000, 0x000000001f8000000003f00000000, 0x0000000003f00000001f800000000,
    0x0000000000ff000001fe000000000, 0x00000000001ff8003ff0000000000, 0x000000000001ffffff00000000000, 0x0000000000000fffe000000000000,
    0x00000000000000000000000000000, 0x00000000000000000000000000000,
]
CAPTION, GAP, CAPTION_TOP = "PENROSE-512", 2, 117


def penrose(path):
    # the ring and triangle as pixels; the caption goes under them, centred on the ring's middle column
    out = Image.new("L", (RING_W, CANVAS_H), 0)
    for y, bits in enumerate(RING):
        for x in range(RING_W):
            if bits >> (RING_W - 1 - x) & 1:
                out.putpixel((x, y), 255)
    box = out.getbbox()
    cx = (box[0] + box[2] - 1) / 2
    w = sum(len(GLYPHS[c][0]) for c in CAPTION) + GAP * (len(CAPTION) - 1)
    x = round(cx - (w - 1) / 2)
    for c in CAPTION:
        for r, row in enumerate(GLYPHS[c]):
            for i, ch in enumerate(row):
                if ch == "#":
                    out.putpixel((x + i, CAPTION_TOP + r), 255)
        x += len(GLYPHS[c][0]) + GAP
    img = Image.new("RGBA", out.size, PHOSPHOR + (0,))
    img.paste(Image.new("RGBA", out.size, PHOSPHOR + (255,)), (0, 0), out)
    box = out.getbbox()
    img = img.crop((box[0] - 2, box[1] - 2, box[2] + 2, box[3] + 2))
    img.save(path, optimize=True)
    print("wrote", path, img.size)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    ono_sendai(os.path.join(OUT, "ono-sendai.png"))
    penrose(os.path.join(OUT, "penrose.png"))
