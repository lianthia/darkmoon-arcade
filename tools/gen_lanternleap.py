"""Textures of Lantern Leap (media/lantern): night skies, stars, the hills and the ground of both
themes (the Moonglade all year, a snowy valley for the Feast of Winter Veil), the lantern, the
ornament, the rocket and the gift, plus the launcher tile and the navigation thumb.

    python tools/gen_lanternleap.py
"""
import math
import pathlib
import subprocess
import tempfile
import wave

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = pathlib.Path(__file__).resolve().parent.parent
MEDIA = ROOT / "DarkmoonArcade" / "media"
OUT = MEDIA / "lantern"
RNG = np.random.default_rng(31)


def save(img, name, folder=OUT):
    folder.mkdir(parents=True, exist_ok=True)
    img.save(folder / f"{name}.tga")


def arr_img(a):
    return Image.fromarray(np.clip(a * 255, 0, 255).astype(np.uint8), "RGBA")


def smooth(x, a, b):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def sky(name, top, mid, bottom):
    """A vertical gradient, 64 x 512 (stretched over the field): top colour, a middle band, the horizon."""
    w, h = 64, 512
    t = (np.arange(h) + 0.5) / h
    col = np.zeros((h, 3))
    for i, v in enumerate(t):
        if v < 0.6:
            k = v / 0.6
            col[i] = np.array(top) * (1 - k) + np.array(mid) * k
        else:
            k = (v - 0.6) / 0.4
            col[i] = np.array(mid) * (1 - k) + np.array(bottom) * k
    a = np.ones((h, w, 4))
    a[..., :3] = col[:, None, :]
    save(arr_img(a), name)


def stars():
    """Tiling stars, 256 x 256, white (drawn added)."""
    s = 256
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    for _ in range(90):
        x, y = RNG.integers(0, s, 2)
        b = int(RNG.integers(80, 255))
        r = 1 if RNG.random() < 0.85 else 2
        d.ellipse([x - r, y - r, x + r, y + r], fill=(b, b, min(255, b + 25), 255))
    save(img, "stars")


def ridge(rng, w, base, amp, step, jag=0.0):
    pts = []
    y = base
    for x in range(0, w + step, step):
        y = base - amp * (0.5 + 0.5 * math.sin(x * 0.011 + rng.uniform(-0.2, 0.2))) - rng.uniform(0, jag)
        pts.append((x, y))
    return pts


def hills_moon():
    """Moonglade at night, 512 x 160, tiling sideways: rolling hills and round druid trees in two shades."""
    w, h = 512, 160
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    rng = np.random.default_rng(5)
    far = [(x, 92 - 22 * math.sin(x / w * 2 * math.pi * 2) - 8 * math.sin(x / w * 2 * math.pi * 5)) for x in range(0, w + 1, 4)]
    d.polygon(far + [(w, h), (0, h)], fill=(38, 46, 92, 255))
    for _ in range(14):
        x = rng.uniform(0, w)
        y = 92 - 22 * math.sin(x / w * 2 * math.pi * 2) - 8 * math.sin(x / w * 2 * math.pi * 5)
        r = rng.uniform(10, 18)
        for dx in (-w, 0, w):
            d.line([(x + dx, y), (x + dx, y - r)], fill=(30, 36, 76, 255), width=3)
            d.ellipse([x + dx - r, y - r * 2.1, x + dx + r, y - r * 0.4], fill=(34, 42, 86, 255))
    near = [(x, 128 - 14 * math.sin(x / w * 2 * math.pi * 3 + 1) - 6 * math.sin(x / w * 2 * math.pi * 7)) for x in range(0, w + 1, 4)]
    d.polygon(near + [(w, h), (0, h)], fill=(22, 26, 58, 255))
    for _ in range(9):
        x = rng.uniform(0, w)
        y = 128 - 14 * math.sin(x / w * 2 * math.pi * 3 + 1) - 6 * math.sin(x / w * 2 * math.pi * 7)
        r = rng.uniform(14, 24)
        for dx in (-w, 0, w):
            d.line([(x + dx, y + 4), (x + dx, y - r)], fill=(16, 18, 44, 255), width=4)
            d.ellipse([x + dx - r, y - r * 2.2, x + dx + r, y - r * 0.3], fill=(20, 24, 54, 255))
    save(img.filter(ImageFilter.SMOOTH), "hills_moon")


def hills_winter():
    """A snowy valley, 512 x 160, tiling sideways: white peaks and dark pines with snow on them."""
    w, h = 512, 160
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    rng = np.random.default_rng(9)
    peaks = []
    for x in range(0, w + 1, 4):
        y = 70 + 30 * abs(math.sin(x / w * 2 * math.pi * 1.5)) + 10 * math.sin(x / w * 2 * math.pi * 6)
        peaks.append((x, y))
    d.polygon(peaks + [(w, h), (0, h)], fill=(120, 134, 176, 255))
    for x, y in peaks[::3]:
        d.polygon([(x - 10, y + 12), (x, y), (x + 10, y + 12)], fill=(214, 224, 244, 255))
    near = [(x, 126 - 10 * math.sin(x / w * 2 * math.pi * 2 + 2)) for x in range(0, w + 1, 4)]
    d.polygon(near + [(w, h), (0, h)], fill=(196, 208, 232, 255))
    for _ in range(16):
        x = rng.uniform(0, w)
        y = 126 - 10 * math.sin(x / w * 2 * math.pi * 2 + 2) + 4
        s = rng.uniform(14, 26)
        for dx in (-w, 0, w):
            cx = x + dx
            for k in range(3):
                top = y - s * (1.2 + k * 0.55)
                d.polygon([(cx - s * (0.55 - k * 0.12), top + s * 0.75), (cx, top), (cx + s * (0.55 - k * 0.12), top + s * 0.75)],
                          fill=(24, 52, 46, 255))
                d.polygon([(cx - s * 0.18, top + s * 0.22), (cx, top), (cx + s * 0.18, top + s * 0.22)], fill=(232, 240, 252, 255))
            d.rectangle([cx - 2, y - s * 0.5, cx + 2, y], fill=(40, 30, 24, 255))
    save(img.filter(ImageFilter.SMOOTH), "hills_winter")


def ground(name, fill, top_fill, dots):
    """The ground strip, 512 x 64, tiling sideways: a soft wavy top edge and a few lights on it."""
    w, h = 512, 64
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    edge = [(x, 10 + 4 * math.sin(x / w * 2 * math.pi * 4) + 2 * math.sin(x / w * 2 * math.pi * 11)) for x in range(0, w + 1, 2)]
    d.polygon(edge + [(w, h), (0, h)], fill=fill)
    d.line(edge, fill=top_fill, width=4)
    rng = np.random.default_rng(3)
    for _ in range(dots[0]):
        x = rng.uniform(4, w - 4)
        y = 10 + 4 * math.sin(x / w * 2 * math.pi * 4) + rng.uniform(4, 30)
        r = rng.uniform(1.5, 3)
        d.ellipse([x - r, y - r, x + r, y + r], fill=dots[1])
    save(img.filter(ImageFilter.SMOOTH), name)


def lantern():
    """A paper lantern of the Lunar Festival, 64 x 64: red body with ribs, gold caps, a warm light inside."""
    s = 256
    ys, xs = np.mgrid[0:s, 0:s].astype(np.float64)
    cx, cy = s / 2, s / 2 + 8
    rx, ry = 78, 92
    e = ((xs - cx) / rx) ** 2 + ((ys - cy) / ry) ** 2
    body = 1 - smooth(e, 0.92, 1.0)
    shade = 0.55 + 0.45 * (1 - np.clip(e, 0, 1)) ** 0.6
    ribs = 1 - 0.25 * (np.abs(np.sin((xs - cx) / rx * math.pi * 2.5)) < 0.08) * (e < 1)
    a = np.zeros((s, s, 4))
    a[..., 0] = (0.95 * shade + 0.25 * (1 - np.clip(e, 0, 1)) ** 2) * ribs
    a[..., 1] = (0.22 * shade + 0.55 * (1 - np.clip(e, 0, 1)) ** 3) * ribs
    a[..., 2] = 0.12 * shade * ribs
    a[..., 3] = body
    img = arr_img(a)
    d = ImageDraw.Draw(img)
    gold, dark = (232, 178, 64, 255), (120, 80, 24, 255)
    d.rounded_rectangle([cx - 38, cy - ry - 14, cx + 38, cy - ry + 10], radius=6, fill=gold, outline=dark, width=4)
    d.rounded_rectangle([cx - 38, cy + ry - 10, cx + 38, cy + ry + 14], radius=6, fill=gold, outline=dark, width=4)
    d.line([(cx, cy - ry - 14), (cx, 4)], fill=dark, width=6)
    for k in (-1, 0, 1):
        d.line([(cx + k * 14, cy + ry + 14), (cx + k * 16, cy + ry + 44)], fill=(214, 60, 40, 255), width=6)
    save(img.resize((64, 64), Image.LANCZOS), "lantern")


def ornament():
    """A glass ornament, 64 x 64, white and shaded (tinted in the game), with a silver cap and loop."""
    s = 256
    ys, xs = np.mgrid[0:s, 0:s].astype(np.float64)
    cx, cy, r = s / 2, s / 2 + 18, 96
    d2 = np.hypot(xs - cx, ys - cy) / r
    body = 1 - smooth(d2, 0.97, 1.0)
    light = 0.45 + 0.55 * (1 - np.clip(d2, 0, 1)) ** 0.5
    spec = (1 - smooth(np.hypot(xs - cx + 34, ys - cy + 38), 6, 30)) * 0.9
    band = 1 - 0.18 * (np.abs(ys - cy) < 10)
    a = np.zeros((s, s, 4))
    v = np.clip(light * band + spec, 0, 1)
    a[..., 0], a[..., 1], a[..., 2], a[..., 3] = v, v, v, body
    img = arr_img(a)
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([cx - 24, cy - r - 22, cx + 24, cy - r + 8], radius=5, fill=(206, 210, 220, 255), outline=(90, 94, 110, 255), width=4)
    d.ellipse([cx - 14, cy - r - 46, cx + 14, cy - r - 18], outline=(206, 210, 220, 255), width=6)
    save(img.resize((64, 64), Image.LANCZOS), "ornament")


def rocket():
    """A Darkmoon firework rocket, 64 x 64: a striped red and gold tube, a cone, a short stick, a spark."""
    s = 256
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    cx = s / 2
    d.line([(cx, 200), (cx, 250)], fill=(140, 96, 52, 255), width=10)
    d.rounded_rectangle([cx - 34, 70, cx + 34, 205], radius=10, fill=(200, 40, 40, 255), outline=(90, 16, 16, 255), width=5)
    for y in (100, 140, 180):
        d.rectangle([cx - 32, y, cx + 32, y + 12], fill=(240, 196, 70, 255))
    d.polygon([(cx - 40, 74), (cx, 8), (cx + 40, 74)], fill=(240, 196, 70, 255), outline=(120, 80, 20, 255))
    d.ellipse([cx - 6, 2, cx + 6, 14], fill=(255, 250, 220, 255))
    save(img.resize((64, 64), Image.LANCZOS), "rocket")


def gift():
    """A Winter Veil gift, 64 x 64: a green box with a red ribbon and bow."""
    s = 256
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([40, 96, 216, 240], radius=10, fill=(40, 140, 70, 255), outline=(14, 60, 30, 255), width=6)
    d.rounded_rectangle([30, 74, 226, 110], radius=8, fill=(52, 168, 86, 255), outline=(14, 60, 30, 255), width=6)
    d.rectangle([114, 74, 142, 240], fill=(210, 36, 40, 255))
    d.ellipse([70, 30, 128, 82], outline=(210, 36, 40, 255), width=14)
    d.ellipse([128, 30, 186, 82], outline=(210, 36, 40, 255), width=14)
    d.ellipse([116, 62, 140, 86], fill=(232, 60, 60, 255))
    save(img.resize((64, 64), Image.LANCZOS), "gift")


def wings():
    """A soft feather puff for the jump, 32 x 32, white."""
    s = 32
    ys, xs = np.mgrid[0:s, 0:s].astype(np.float64)
    r = np.hypot((xs - s / 2 + 0.5) * 1.6, ys - s / 2 + 0.5)
    a = np.ones((s, s, 4))
    a[..., 3] = (1 - smooth(r, 2, 14)) ** 1.5
    save(arr_img(a), "puff")


def logo():
    """The title, 512 x 256: "Lantern Leap" in Friz Quadrata, gold with a dark rim and a warm glow."""
    from PIL import ImageFont
    font_path = ROOT / "tools" / ".cache" / "font_frizqt__.ttf"
    w, h = 512, 256
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    font = ImageFont.truetype(str(font_path), 92)
    lines = ["Lantern", "Leap"]
    glow = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    d = ImageDraw.Draw(img)
    ys = [28, 128]
    for text, y in zip(lines, ys):
        tw = gd.textlength(text, font=font)
        x = (w - tw) / 2
        gd.text((x, y), text, font=font, fill=(255, 150, 60, 200), stroke_width=14, stroke_fill=(255, 150, 60, 200))
    img.alpha_composite(glow.filter(ImageFilter.GaussianBlur(10)))
    for text, y in zip(lines, ys):
        tw = d.textlength(text, font=font)
        x = (w - tw) / 2
        d.text((x, y), text, font=font, fill=(255, 214, 110, 255), stroke_width=6, stroke_fill=(70, 32, 10, 255))
    save(img, "logo")


def tile():
    """Launcher tile, 512 x 256: the Moonglade night, a trail of lanterns rising to the moon."""
    w, h = 512, 256
    t = (np.arange(h) + 0.5) / h
    a = np.ones((h, w, 4))
    top, bottom = np.array([0.05, 0.06, 0.18]), np.array([0.22, 0.2, 0.42])
    a[..., :3] = (top * (1 - t[:, None]) + bottom * t[:, None])[:, None, :]
    img = arr_img(a)
    d = ImageDraw.Draw(img)
    rng = np.random.default_rng(2)
    for _ in range(70):
        x, y = rng.uniform(0, w), rng.uniform(0, h * 0.7)
        b = int(rng.uniform(120, 255))
        d.ellipse([x - 1, y - 1, x + 1, y + 1], fill=(b, b, 255, 255))
    moon = Image.open(OUT / "hills_moon.tga")
    img.alpha_composite(moon.resize((w, 160)), (0, h - 160))
    glow = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    gd.ellipse([400, 22, 470, 92], fill=(255, 250, 220, 255))
    glow = glow.filter(ImageFilter.GaussianBlur(3))
    img.alpha_composite(glow)
    lan = Image.open(OUT / "lantern.tga")
    halo = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    hd = ImageDraw.Draw(halo)
    pts = [(120, 200), (170, 160), (150, 118), (210, 86), (258, 60), (330, 40)]
    for i, (x, y) in enumerate(pts):
        r = 26 - i * 2
        hd.ellipse([x - r, y - r, x + r, y + r], fill=(255, 170, 80, 110))
    halo = halo.filter(ImageFilter.GaussianBlur(8))
    img.alpha_composite(halo)
    for i, (x, y) in enumerate(pts):
        size = 40 - i * 4
        img.alpha_composite(lan.resize((size, size), Image.LANCZOS), (int(x - size / 2), int(y - size / 2)))
    save(img, "lanternleap", MEDIA / "tiles")
    thumb = img.crop((96, 20, 352, 276 - 20)).resize((64, 64), Image.LANCZOS)
    save(thumb, "thumb_lanternleap", MEDIA / "launcher")


RATE = 44100


def env(n, attack, decay):
    t = np.arange(n) / RATE
    return np.minimum(1, t / max(attack, 1e-4)) * np.exp(-t / decay)


def write_ogg(sig, name, gain=0.7):
    sig = sig / (np.abs(sig).max() + 1e-9) * gain
    pcm = (sig * 32767).astype(np.int16)
    OUT.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        wav_path = pathlib.Path(tmp) / "x.wav"
        with wave.open(str(wav_path), "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(RATE)
            w.writeframes(pcm.tobytes())
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", str(wav_path), "-c:a", "libvorbis", "-q:a", "5",
                        str(OUT / f"{name}.ogg")], check=True)


def chime(freq, dur=0.7):
    """A soft glassy chime: a sine with a quiet fifth and octave, quick attack, long fade."""
    n = int(RATE * dur)
    t = np.arange(n) / RATE
    s = np.sin(2 * np.pi * freq * t) + 0.3 * np.sin(2 * np.pi * freq * 2 * t) + 0.12 * np.sin(2 * np.pi * freq * 3.01 * t)
    return s * env(n, 0.004, dur / 3.5)


def sounds():
    # Eight rising notes of a pentatonic scale: the lanterns of a run climb through them and start over.
    base = 523.25
    steps = [0, 2, 4, 7, 9, 12, 14, 16]
    for i, st in enumerate(steps, start=1):
        write_ogg(chime(base * 2 ** (st / 12)), f"chime{i}", 0.55)
    # Jump: a short soft upward whoosh.
    n = int(RATE * 0.22)
    t = np.arange(n) / RATE
    f = 220 + 500 * (t / t[-1]) ** 1.5
    whoosh = np.sin(2 * np.pi * np.cumsum(f) / RATE) * env(n, 0.01, 0.08)
    write_ogg(whoosh, "jump", 0.4)
    # Bonus: a quick sparkling arpeggio.
    total = int(RATE * 0.9)
    sig = np.zeros(total)
    for k, st in enumerate([0, 4, 7, 12, 16, 19]):
        c = chime(base * 2 * 2 ** (st / 12), 0.5)
        start = int(k * 0.06 * RATE)
        sig[start:start + len(c)] += c[: total - start]
    write_ogg(sig, "bonus", 0.6)
    # Over: two falling notes.
    sig = np.zeros(int(RATE * 1.0))
    for k, fr in enumerate([392.0, 261.6]):
        c = chime(fr, 0.8)
        start = int(k * 0.22 * RATE)
        sig[start:start + len(c)] += c[: len(sig) - start]
    write_ogg(sig, "over", 0.55)


def main():
    sky("sky_moon", (0.03, 0.04, 0.13), (0.12, 0.12, 0.32), (0.3, 0.26, 0.5))
    sky("sky_winter", (0.04, 0.06, 0.16), (0.14, 0.2, 0.38), (0.42, 0.5, 0.7))
    stars()
    hills_moon()
    hills_winter()
    ground("ground_moon", (26, 44, 40, 255), (70, 130, 96, 255), (26, (150, 230, 200, 255)))
    ground("ground_winter", (226, 234, 248, 255), (250, 252, 255, 255), (20, (190, 205, 235, 255)))
    lantern()
    ornament()
    rocket()
    gift()
    wings()
    tile()
    logo()
    sounds()
    print("ok")


if __name__ == "__main__":
    main()
