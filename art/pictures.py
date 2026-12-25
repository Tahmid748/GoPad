"""Draws the pictures of the 2D template, apart from the alligator.

Usage: python art/pictures.py <path to Chrome or another Chromium>

Each picture is an SVG that the browser turns into a PNG in app/objects/pictures. Needs Pillow.
"""

import math
import random
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from PIL import Image

OUT = Path(__file__).resolve().parent.parent / "app" / "objects" / "pictures"
TILE = 64

GRADIENTS = {
    "grass": ("#a8dd62", "#5fab45"),
    "soil": ("#a9744d", "#94613f"),
    "deep": ("#94613f", "#94613f"),
    "leaf": ("#a4d962", "#357f4c"),
    "leaf_back": ("#5fae55", "#2b6e47"),
    "bark": ("#a8744a", "#6b4329"),
    "plank": ("#e2b57c", "#c08a52"),
    "stone": ("#c9cad6", "#8d8fa3"),
    "gold": ("#ffdc66", "#f0a52a"),
    "slime": ("#cda6ff", "#7a4bcb"),
    "purple": ("#9c8cf0", "#6450c4"),
    "metal": ("#e6e9f2", "#9aa1b5"),
    "far": ("#a9cdea", "#cfe9f3"),
    "middle": ("#7fbfb4", "#b5dfd0"),
    "near": ("#5fae7a", "#93cf97"),
}
DEFS = "".join(
    f'<linearGradient id="{name}" x1="0" y1="0" x2="0" y2="1">'
    f'<stop offset="0" stop-color="{top}"/><stop offset="1" stop-color="{bottom}"/></linearGradient>'
    for name, (top, bottom) in GRADIENTS.items()
)


def group(x, y, art):
    return f'<g transform="translate({x} {y})">{art}</g>'


def pebbles(seed, top):
    r = random.Random(seed)
    out = ""
    for _ in range(3):
        x, y, w = r.randint(9, 44), r.randint(top, 50), r.randint(8, 15)
        color = r.choice(["#7d5038", "#b98459", "#85563b"])
        out += f'<rect x="{x}" y="{y}" width="{w}" height="{w * 0.6:.0f}" rx="{w * 0.3:.0f}" fill="{color}"/>'
    return out


def ground(column, seed, surface):
    """One tile of soil. column is 0 for the left edge, 1 for the middle and 2 for the right edge."""
    out = f'<rect width="64" height="64" fill="url(#{"soil" if surface else "deep"})"/>'
    out += pebbles(seed, 30 if surface else 6)
    if column != 1:
        x = 0 if column == 0 else 56
        out += f'<rect x="{x}" width="8" height="64" fill="#6b4a45" opacity=".55"/>'
    if surface:
        drops = [27, 21, 30, 23]
        edge = "".join(
            f"Q{64 - k * 16 - 8} {drop + 8} {64 - k * 16 - 16} 19" for k, drop in enumerate(drops)
        )
        out += f'<path d="M0 4H64V25{edge}V25Z" fill="#5b3c30" opacity=".35"/>'
        out += f'<path d="M0 0H64V19{edge}Z" fill="url(#grass)"/>'
        out += '<rect width="64" height="4" fill="#c4ee83"/>'
    return out


BRICKS = (
    '<rect width="64" height="64" fill="#777a90"/>'
    + "".join(
        f'<rect x="{x}" y="{y}" width="{w}" height="28" rx="5" fill="url(#stone)"/>'
        for x, y, w in ((2, 2, 28), (34, 2, 28), (2, 34, 12), (18, 34, 28), (50, 34, 12))
    )
    + '<path d="M5 5H27M37 5H59M21 37H43" stroke="#e4e5ee" stroke-width="3" stroke-linecap="round"/>'
)
LEDGE = (
    '<rect y="4" width="64" height="18" fill="#7a4f33"/>'
    + "".join(f'<rect x="{x}" width="30" height="19" rx="4" fill="url(#plank)"/>' for x in (1, 33))
    + '<path d="M5 3H27M37 3H59" stroke="#f3d3a4" stroke-width="2.500" stroke-linecap="round"/>'
    + '<circle cx="8" cy="11" r="1.800" fill="#7a4f33"/><circle cx="56" cy="11" r="1.800" fill="#7a4f33"/>'
)


def tiles():
    top = [ground(i % 3, i, i < 3) for i in range(6)] + [BRICKS, LEDGE]
    deep = [ground(1, 20 + i, False) for i in range(4)]
    row = "".join(group(i * TILE, 0, art) for i, art in enumerate(top))
    return row + "".join(group(i * TILE, TILE, art) for i, art in enumerate(deep))


def coin(frame):
    w = [27, 22, 12, 5, 12, 22][frame]
    k = w / 27
    cube = "".join(
        f'<path d="{path}" fill="{color}"/>'
        for path, color in (
            ("M0 -14L12 -7L0 0L-12 -7Z", "#fff3c0"),
            ("M-12 -7L0 0V14L-12 7Z", "#e8961c"),
            ("M12 -7L0 0V14L12 7Z", "#ffcf4a"),
        )
    )
    return group(
        32,
        32,
        f'<g transform="scale({k:.3f} 1)"><circle r="27" fill="#d98514"/>'
        f'<circle r="25" cy="-1" fill="url(#gold)"/><circle r="20" fill="#f3ae2f"/>{cube}</g>',
    )


def slime(frame):
    h, w = [34, 38, 43, 38][frame], [37, 34, 31, 34][frame]
    y = 61 - h
    body = (
        f"M{-w} 57C{-w} {y + 8} {-w * 0.6:.0f} {y} 0 {y}S{w} {y + 8} {w} 57"
        f"Q{w} 63 {w - 6} 63H{-w + 6}Q{-w} 63 {-w} 57Z"
    )
    eyes = "".join(
        f'<ellipse cx="{x}" cy="{y + 19}" rx="4.500" ry="6.500" fill="#241a3a"/>'
        f'<circle cx="{x + 1.5}" cy="{y + 16.5}" r="1.800" fill="#fff"/>'
        for x in (3, 19)
    )
    return group(
        40,
        0,
        f'<path d="{body}" fill="url(#slime)"/>'
        f'<ellipse cx="-12" cy="{y + 10}" rx="10" ry="4.500" fill="#f0e2ff" opacity=".8" transform="rotate(-18 -12 {y + 10})"/>'
        f'{eyes}<path d="M7 {y + 28}q4 4 8 0" fill="none" stroke="#241a3a" stroke-width="2.500" stroke-linecap="round"/>',
    )


def leaves(circles, back):
    shade = "leaf_back" if back else "leaf"
    return "".join(
        f'<circle cx="{x}" cy="{y}" r="{r}" fill="url(#{shade})"/>' for x, y, r in circles
    )


def highlights(spots):
    return "".join(
        f'<path d="M{x - r} {y}A{r} {r} 0 0 1 {x} {y - r}" fill="none" stroke="#d3f394" '
        f'stroke-width="5" stroke-linecap="round" opacity=".75"/>'
        for x, y, r in spots
    )


TREE = (
    '<path d="M76 228C84 200 82 170 82 118H100C99 170 100 200 112 228Q94 220 76 228Z" fill="url(#bark)"/>'
    '<path d="M95 172L128 132" stroke="#80532f" stroke-width="9" stroke-linecap="round"/>'
    + leaves([(48, 112, 38), (134, 110, 40), (92, 118, 36)], True)
    + leaves([(58, 82, 42), (124, 80, 42), (90, 50, 46)], False)
    + highlights([(90, 50, 34), (56, 82, 30), (126, 80, 30)])
)
BUSH = (
    leaves([(28, 40, 24), (102, 40, 24)], True)
    + leaves([(46, 36, 25), (84, 36, 25), (65, 27, 26)], False)
    + highlights([(65, 27, 18)])
    + "".join(
        f'<circle cx="{x}" cy="{y}" r="4.500" fill="#ff8f7a"/><circle cx="{x - 1}" cy="{y - 1.5}" r="1.500" fill="#ffd9d0"/>'
        for x, y in ((40, 40), (60, 48), (88, 34), (102, 46))
    )
    + '<rect y="59" width="130" height="1" fill="none"/>'
)
PETALS = "".join(
    f'<ellipse cx="0" cy="-9" rx="5.500" ry="7.500" fill="{color}" transform="translate(20 15) rotate({a * 72})"/>'
    for a, color in enumerate(["#fff", "#f4efff", "#fff", "#f4efff", "#fff"])
)
FLOWER = (
    '<path d="M20 50Q23 36 20 20" fill="none" stroke="#4d9a4b" stroke-width="3.500"/>'
    '<path d="M21 42q-13 0-15-12q14 0 15 12M21 46q12-1 13-11q-12 1-13 11" fill="#6fbb52"/>'
    f'{PETALS}<circle cx="20" cy="15" r="5.500" fill="url(#gold)"/>'
)
SIGN = (
    '<rect x="42" y="96" width="15" height="74" rx="3" fill="url(#bark)"/>'
    '<rect x="173" y="96" width="15" height="74" rx="3" fill="url(#bark)"/>'
    '<rect x="3" y="6" width="224" height="112" rx="12" fill="#80532f"/>'
    '<rect x="3" y="2" width="224" height="110" rx="12" fill="#a8744a"/>'
    '<rect x="11" y="10" width="208" height="94" rx="7" fill="url(#plank)"/>'
    '<path d="M18 38H92M140 38H212M18 72H60M110 72H212" stroke="#b07c48" stroke-width="2" opacity=".5"/>'
    + "".join(
        f'<circle cx="{x}" cy="{y}" r="3" fill="#80532f"/>' for x in (19, 211) for y in (18, 96)
    )
)
FLAG = (
    '<rect x="14" y="6" width="9" height="180" rx="4" fill="url(#metal)"/>'
    '<circle cx="18.500" cy="8" r="8" fill="url(#gold)"/>'
    '<path d="M23 18Q44 10 64 20T106 20V72Q84 80 64 72T23 72Z" fill="url(#purple)"/>'
    '<g transform="translate(64 46) scale(1.150)"><path d="M0 -14L12 -7L0 0L-12 -7Z" fill="#fff3c0"/>'
    '<path d="M-12 -7L0 0V14L-12 7Z" fill="#e8961c"/><path d="M12 -7L0 0V14L12 7Z" fill="#ffcf4a"/></g>'
    '<path d="M0 190Q2 178 18 178T38 190Z" fill="url(#stone)"/>'
)
PLATFORM = (
    '<rect y="4" width="192" height="32" rx="9" fill="#5a5d75"/>'
    '<rect width="192" height="31" rx="9" fill="url(#stone)"/>'
    '<rect width="34" height="31" rx="9" fill="url(#purple)"/>'
    '<rect x="158" width="34" height="31" rx="9" fill="url(#purple)"/>'
    '<path d="M96 6L112 15.500L96 25L80 15.500Z" fill="url(#gold)"/>'
    '<path d="M42 4H150" stroke="#eceef5" stroke-width="3" stroke-linecap="round"/>'
)
SPRING = (
    '<path d="M16 38L56 31L16 24L56 17" fill="none" stroke="#8088a0" stroke-width="6" stroke-linejoin="round" stroke-linecap="round"/>'
    '<rect y="6" width="72" height="13" rx="6" fill="#4d3aa6"/><rect y="3" width="72" height="12" rx="6" fill="url(#purple)"/>'
    '<rect x="4" y="36" width="64" height="8" rx="4" fill="url(#stone)"/>'
)
SPIKES = (
    "".join(
        group(
            k * 32,
            0,
            '<path d="M1 36L16 2L31 36Z" fill="url(#metal)"/><path d="M16 2L31 36H19Z" fill="#7f879d"/>',
        )
        for k in range(4)
    )
    + '<rect y="32" width="128" height="4" fill="#5a5d75"/>'
)
CLOUD = (
    '<linearGradient id="cloud" gradientUnits="userSpaceOnUse" x1="0" y1="40" x2="0" y2="106">'
    '<stop stop-color="#fff"/><stop offset="1" stop-color="#d6e5f8"/></linearGradient>'
    '<g fill="url(#cloud)"><circle cx="60" cy="70" r="34"/><circle cx="104" cy="50" r="42"/>'
    '<circle cx="154" cy="56" r="36"/><circle cx="198" cy="74" r="30"/>'
    '<rect x="28" y="66" width="200" height="40" rx="20"/></g>'
)


def ridge(shade, seed, w, h, low, high, waves, trees=0):
    """A band of hills that repeats without a seam."""
    r = random.Random(seed)
    parts = [(k, r.uniform(0.4, 1) / k**0.7, r.uniform(0, math.tau)) for k in range(1, waves + 1)]
    total = sum(size for _, size, _ in parts)

    def height(x):
        level = sum(size * math.sin(math.tau * k * x / w + turn) for k, size, turn in parts)
        return h - (low + high) / 2 - level / total * (high - low)

    line = "".join(f"L{x} {height(x):.1f}" for x in range(0, w + 1, 10))
    out = f'<path d="M0 {h}{line}L{w} {h}Z" fill="url(#{shade})"/>'
    wood = ""
    for _ in range(trees):
        x = r.randint(20, w - 20)
        size = r.uniform(26, 50)
        y = height(x) + 8
        wood += f'<path d="M{x} {y - size * 1.9:.0f}L{x + size * 0.55:.0f} {y:.0f}H{x - size * 0.55:.0f}Z" fill="{GRADIENTS[shade][0]}"/>'
    return wood + out


PICTURES = {
    "tiles": (512, 128, tiles()),
    "coin": (384, 64, "".join(group(i * 64, 0, coin(i)) for i in range(6))),
    "slime": (320, 64, "".join(group(i * 80, 0, slime(i)) for i in range(4))),
    "tree": (180, 230, TREE),
    "bush": (130, 60, BUSH),
    "flower": (40, 50, FLOWER),
    "sign": (230, 170, SIGN),
    "flag": (110, 190, FLAG),
    "platform": (192, 40, PLATFORM),
    "spring": (72, 44, SPRING),
    "spikes": (128, 36, SPIKES),
    "cloud": (260, 110, CLOUD),
    "mountains": (1600, 620, ridge("far", 4, 1600, 620, 260, 500, 9)),
    "hills_far": (1600, 460, ridge("middle", 12, 1600, 460, 170, 330, 5, 26)),
    "hills_near": (1600, 340, ridge("near", 9, 1600, 340, 90, 230, 4, 18)),
}


def draw(browser, folder, name, width, height, art):
    page = folder / f"{name}.html"
    shot = folder / f"{name}.png"
    page.write_text(
        '<body style="margin:0;background:transparent"><svg xmlns="http://www.w3.org/2000/svg" '
        f'width="{width}" height="{height}" style="display:block"><defs>{DEFS}</defs>{art}</svg>'
    )
    command = [
        browser,
        "--headless",
        "--disable-gpu",
        f"--user-data-dir={folder / name}",
        f"--window-size={max(width, 600)},{max(height, 500)}",
        "--default-background-color=00000000",
        f"--screenshot={shot}",
        page.as_uri(),
    ]
    subprocess.run(command, capture_output=True, timeout=60, check=True)
    picture = Image.open(shot).convert("RGBA").crop((0, 0, width, height))
    picture.save(OUT / f"{name}_2d.png", optimize=True)


def main():
    with (
        tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as folder,
        ThreadPoolExecutor(4) as pool,
    ):
        jobs = [
            pool.submit(draw, sys.argv[1], Path(folder), name, *picture)
            for name, picture in PICTURES.items()
        ]
        for job in jobs:
            job.result()


if __name__ == "__main__":
    main()
