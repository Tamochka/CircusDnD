"""Procedural warm circus parquet: 4 seamless 192x192 cell variants (Pillow only).
Run from the project root: python3 art_sources/floor/gen_floor.py
Writes assets/world/floor_wood_0..3.png
"""
import random
from PIL import Image, ImageChops, ImageDraw, ImageFilter

S = 192
PLANKS = 4
# Each species is its own parquet set; the board picks a set per floor zone.
SPECIES = {
    "warm":   [(112, 72, 48), (106, 68, 46), (118, 77, 51), (102, 65, 44)],  # default
    "oak":    [(168, 124, 78), (160, 116, 72), (172, 128, 82)],
    "ash":    [(186, 152, 108), (176, 142, 100), (190, 158, 114)],
    "cherry": [(140, 78, 52), (132, 72, 48), (146, 84, 56)],
    "walnut": [(84, 54, 38), (78, 50, 36), (90, 58, 40)],
    "wenge":  [(58, 40, 30), (54, 38, 28), (62, 43, 32)],
}
BASE = SPECIES["warm"]


def grain(rng, w, h):
    """Long horizontal streaks: tiny noise stretched along the plank."""
    small = Image.effect_noise((max(2, w // 40), max(2, h // 3)), 70).point(lambda v: max(0, min(255, v)))
    streaks = small.resize((w, h), Image.BICUBIC)
    fine = Image.effect_noise((w, h), 18)
    return ImageChops.add(streaks, fine, scale=2.0)


def plank(rng, w, h, palette):
    tone = tuple(int(c * rng.uniform(0.97, 1.03)) for c in rng.choice(palette))
    base = Image.new("RGB", (w, h), tone)
    g = grain(rng, w, h)  # ~128 mean
    dark = Image.new("RGB", (w, h), tuple(int(c * 0.72) for c in tone))
    light = Image.new("RGB", (w, h), tuple(min(255, int(c * 1.12)) for c in tone))
    img = Image.composite(light, dark, g)
    img = Image.blend(base, img, 0.7)
    d = ImageDraw.Draw(img)
    # soft bevel: highlight on top, shadow at the bottom
    d.line([(0, 0), (w, 0)], fill=tuple(min(255, int(c * 1.2)) for c in tone), width=2)
    d.rectangle([(0, h - 3), (w, h)], fill=tuple(int(c * 0.7) for c in tone))
    return img


def make(seed, palette=BASE):
    rng = random.Random(seed)
    out = Image.new("RGB", (S, S))
    ph = S // PLANKS
    for p in range(PLANKS):
        y0 = p * ph
        cut = rng.randint(S // 4, 3 * S // 4)
        for x0, x1 in ((0, cut), (cut, S)):
            out.paste(plank(rng, x1 - x0, ph, palette), (x0, y0))
        d = ImageDraw.Draw(out)
        d.line([(0, y0), (S, y0)], fill=(48, 28, 20), width=2)
        d.line([(cut, y0), (cut, y0 + ph)], fill=(58, 34, 24), width=2)
    d = ImageDraw.Draw(out)
    d.line([(0, 0), (0, S)], fill=(60, 36, 26), width=2)  # cell seam keeps the grid readable
    return out.filter(ImageFilter.SMOOTH)


if __name__ == "__main__":
    import os
    for i in range(4):  # default set used everywhere without a floor zone
        make(1000 + i).save(f"assets/world/floor_wood_{i}.png")
    os.makedirs("assets/world/floors", exist_ok=True)
    for name, palette in SPECIES.items():
        for i in range(4):
            make(2000 + i, palette).save(f"assets/world/floors/{name}_{i}.png")
    print("ok")
