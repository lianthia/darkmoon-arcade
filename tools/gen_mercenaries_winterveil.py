"""The Winter Veil tree for the Mercenaries camp (media/mercs/winterveil_tree.tga, 256 x 320): a snowy
fir with garlands, baubles and a gold star, gifts at its foot, in the camp's painted look.

    python tools/gen_mercenaries_winterveil.py
"""
import math
import pathlib

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / "DarkmoonArcade" / "media" / "mercs"
S = 4  # drawn at 4x, then scaled down for smooth edges


def star(d, cx, cy, r, fill, outline):
    pts = []
    for i in range(10):
        rr = r if i % 2 == 0 else r * 0.45
        a = -math.pi / 2 + i * math.pi / 5
        pts.append((cx + rr * math.cos(a), cy + rr * math.sin(a)))
    d.polygon(pts, fill=fill, outline=outline, width=3 * S)


def main():
    w, h = 256 * S, 320 * S
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    cx = w / 2
    rng = np.random.default_rng(4)
    # Shadow on the ground.
    d.ellipse([cx - 110 * S, 282 * S, cx + 110 * S, 312 * S], fill=(40, 20, 10, 110))
    # Trunk.
    d.rectangle([cx - 14 * S, 238 * S, cx + 14 * S, 290 * S], fill=(96, 58, 30, 255), outline=(50, 28, 12, 255), width=3 * S)
    # Four tiers of branches, dark outline, lighter top edge, snow on the tips.
    tiers = [(44, 120, 66), (92, 172, 92), (140, 220, 112), (186, 262, 126)]
    for top, bottom, half in tiers:
        top, bottom, half = top * S, bottom * S, half * S
        poly = [(cx, top)]
        n = 6
        for i in range(n + 1):
            x = cx - half + 2 * half * i / n
            y = bottom - (10 * S if i % 2 else 0)
            poly.append((x, y))
        poly.append((cx, top))
        d.polygon(poly, fill=(34, 104, 56, 255), outline=(14, 50, 26, 255), width=4 * S)
        d.polygon([(cx, top + 6 * S), (cx - half * 0.55, bottom - 22 * S), (cx - half * 0.2, bottom - 26 * S)], fill=(54, 140, 74, 255))
        for i in range(n + 1):
            x = cx - half + 2 * half * i / n
            y = bottom - (10 * S if i % 2 else 0)
            d.ellipse([x - 9 * S, y - 7 * S, x + 9 * S, y + 4 * S], fill=(240, 246, 255, 255))
        d.ellipse([cx - 12 * S, top - 2 * S, cx + 12 * S, top + 10 * S], fill=(240, 246, 255, 255))
    # Garlands: gold beads in sagging arcs.
    for top, bottom, half in tiers:
        y0 = (top + bottom) / 2 * S + 8 * S
        hw = half * S * 0.62
        for k in range(15):
            t = k / 14
            x = cx - hw + 2 * hw * t
            y = y0 + math.sin(t * math.pi) * 14 * S - t * 18 * S
            d.ellipse([x - 3 * S, y - 3 * S, x + 3 * S, y + 3 * S], fill=(250, 210, 90, 255))
    # Baubles.
    colours = [(220, 50, 50), (60, 120, 230), (240, 190, 60), (180, 70, 200), (230, 230, 240)]
    spots = [(-34, 108), (28, 100), (-56, 158), (8, 150), (52, 162), (-70, 206), (-18, 198), (36, 208), (74, 214),
             (-88, 250), (-40, 246), (16, 252), (64, 250), (100, 256)]
    for i, (dx, y) in enumerate(spots):
        c = colours[i % len(colours)]
        x, y = cx + dx * S, y * S
        r = 8 * S
        d.ellipse([x - r, y - r, x + r, y + r], fill=c + (255,), outline=tuple(int(v * 0.5) for v in c) + (255,), width=2 * S)
        d.ellipse([x - r * 0.55, y - r * 0.6, x - r * 0.1, y - r * 0.15], fill=(255, 255, 255, 200))
    # Star on top.
    star(d, cx, 38 * S, 22 * S, (255, 214, 80, 255), (140, 90, 20, 255))
    # Gifts at the foot.
    gifts = [(-86, 262, 46, 34, (200, 40, 50), (240, 200, 70)), (-30, 270, 40, 28, (50, 110, 200), (240, 240, 240)),
             (40, 266, 50, 32, (60, 150, 80), (210, 40, 50)), (92, 272, 36, 26, (240, 190, 60), (160, 50, 180))]
    for dx, y, gw, gh, box, ribbon in gifts:
        x0, y0 = cx + dx * S - gw * S / 2, y * S
        x1, y1 = x0 + gw * S, y0 + gh * S
        d.rectangle([x0, y0, x1, y1], fill=box + (255,), outline=tuple(int(v * 0.45) for v in box) + (255,), width=3 * S)
        mx = (x0 + x1) / 2
        d.rectangle([mx - 4 * S, y0, mx + 4 * S, y1], fill=ribbon + (255,))
        d.rectangle([x0, (y0 + y1) / 2 - 3 * S, x1, (y0 + y1) / 2 + 3 * S], fill=ribbon + (255,))
        d.ellipse([mx - 12 * S, y0 - 10 * S, mx - 1 * S, y0 + 2 * S], outline=ribbon + (255,), width=4 * S)
        d.ellipse([mx + 1 * S, y0 - 10 * S, mx + 12 * S, y0 + 2 * S], outline=ribbon + (255,), width=4 * S)
    # A warm glow round the tree (soft, behind it in the composite).
    glow = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    gd.ellipse([cx - 120 * S, 30 * S, cx + 120 * S, 300 * S], fill=(255, 210, 120, 60))
    glow = glow.filter(ImageFilter.GaussianBlur(30 * S))
    glow.alpha_composite(img)
    out = glow.resize((256, 320), Image.LANCZOS)
    # Power-of-two canvas for the client: 256 x 512, tree at the top.
    canvas = Image.new("RGBA", (256, 512), (0, 0, 0, 0))
    canvas.paste(out, (0, 0))
    OUT.mkdir(parents=True, exist_ok=True)
    canvas.save(OUT / "winterveil_tree.tga")
    print("ok")


if __name__ == "__main__":
    main()
