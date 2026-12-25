"""Draws the pictures and makes the sounds of the 2D and 3D templates: python art/pictures.py <Chrome or another Chromium>. Needs Pillow."""

import math
import os
import random
import struct
import subprocess
import sys
import tempfile
import wave

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "app", "objects", "pictures")
SOUND = os.path.join(HERE, "..", "app", "objects", "sounds")
os.makedirs(OUT, exist_ok=True)
os.makedirs(SOUND, exist_ok=True)
G, GD, GL, D, DD = "#74b84a", "#5a9a3a", "#93d163", "#9a6b45", "#7f5536"


def dirt(x, seed, n=5):
    r = random.Random(seed)
    return "".join(
        f'<rect x="{x + r.randint(6, 48)}" y="{r.randint(22, 52)}" width="{r.choice([7, 10])}" height="6" rx="3" fill="{DD}"/>'
        for _ in range(n)
    )


def tile(i, x):
    o = f'<rect x="{x}" width="64" height="64" fill="{D}"/>' + dirt(x, i)
    if i < 3:  # grass on top
        o += (
            f'<rect x="{x}" width="64" height="20" fill="{G}"/><rect x="{x}" width="64" height="7" fill="{GL}"/>'
            + "".join(f'<path d="M{x + k * 16} 19h16l-8 9z" fill="{G}"/>' for k in range(4))
        )
    if i in (0, 3):
        o += f'<rect x="{x}" y="{28 if i == 0 else 0}" width="5" height="64" fill="{DD}"/>'
    if i in (2, 5):
        o += f'<rect x="{x + 59}" y="{28 if i == 2 else 0}" width="5" height="64" fill="{DD}"/>'
    return o


tiles = "".join(tile(i, i * 64) for i in range(6))
tiles += '<g transform="translate(384 0)"><rect width="64" height="64" fill="#a9a49c"/><path d="M0 32H64M32 0V32M16 32V64M48 32V64" stroke="#8b867e" stroke-width="4"/><rect width="64" height="5" fill="#c4bfb6"/></g>'
tiles += '<g transform="translate(448 0)"><rect width="64" height="22" rx="6" fill="#c98d4e"/><rect width="64" height="7" rx="3" fill="#e0ab6c"/><path d="M21 8V22M43 8V22" stroke="#a06a35" stroke-width="3"/></g>'


def coin(i, x):
    w = [26, 21, 11, 4, 11, 21][i]
    return f'<g transform="translate({x + 32} 32)"><ellipse rx="{w}" ry="26" fill="#e39a1c"/><ellipse rx="{max(w - 5, 2)}" ry="21" fill="#ffc93c"/><ellipse cx="{-w * 0.3:.1f}" cy="-7" rx="{w * 0.16:.1f}" ry="7" fill="#fff0b0"/></g>'


def slime(i, x):
    h = [34, 38, 42, 38][i]
    w = [36, 34, 31, 34][i]
    y = 60 - h
    return f'<g transform="translate({x + 40} 0)"><path d="M{-w} 60C{-w} {y + 4} {-w * 0.55:.0f} {y} 0 {y}S{w} {y + 4} {w} 60Q{w} 63 {w - 4} 63H{-w + 4}Q{-w} 63 {-w} 60Z" fill="#a56bd6"/><ellipse cx="-10" cy="{y + 9}" rx="9" ry="4" fill="#c79bee"/><rect x="4" y="{y + 14}" width="7" height="11" rx="3" fill="#24182e"/><rect x="19" y="{y + 14}" width="7" height="11" rx="3" fill="#24182e"/></g>'


def hills(color, light, seed, w, h, low, high):
    r = random.Random(seed)
    out = ""
    x = -200
    while x < w + 200:
        a = r.randint(low, high)
        b = r.randint(170, 300)
        out += "".join(
            f'<ellipse cx="{x + k}" cy="{h}" rx="{b}" ry="{a}" fill="{color}"/>' for k in (-w, 0, w)
        )
        x += b
    return out


P = {
    "tiles_2d": (512, 64, tiles),
    "coin_2d": (384, 64, "".join(coin(i, i * 64) for i in range(6))),
    "slime_2d": (320, 64, "".join(slime(i, i * 80) for i in range(4))),
    "tree_2d": (
        180,
        230,
        '<path d="M80 226L84 120H98L102 226Z" fill="#8a5a35"/><path d="M90 160L122 128" stroke="#8a5a35" stroke-width="9"/><circle cx="58" cy="104" r="46" fill="#4f9c4b"/><circle cx="122" cy="100" r="48" fill="#4f9c4b"/><circle cx="90" cy="62" r="56" fill="#5aab54"/><circle cx="74" cy="46" r="24" fill="#73c269"/>',
    ),
    "bush_2d": (
        130,
        60,
        '<circle cx="32" cy="38" r="28" fill="#4f9c4b"/><circle cx="96" cy="38" r="28" fill="#4f9c4b"/><circle cx="64" cy="30" r="29" fill="#5aab54"/><circle cx="55" cy="20" r="10" fill="#73c269"/><rect y="59" width="130" height="1" fill="none"/><circle cx="84" cy="30" r="5" fill="#ff7d6b"/><circle cx="38" cy="36" r="5" fill="#ff7d6b"/>',
    ),
    "flower_2d": (
        40,
        50,
        '<path d="M20 50V22" stroke="#4f9c4b" stroke-width="4"/><path d="M20 42q-12 0-13-10q12 0 13 10" fill="#5aab54"/>'
        + "".join(
            f'<circle cx="{20 + 9 * math.cos(a * 1.2566):.1f}" cy="{14 + 9 * math.sin(a * 1.2566):.1f}" r="6.500" fill="#fff"/>'
            for a in range(5)
        )
        + '<circle cx="20" cy="14" r="6" fill="#ffc93c"/>',
    ),
    "sign_2d": (
        230,
        170,
        '<rect x="106" y="90" width="18" height="80" fill="#8a5a35"/><rect x="4" y="4" width="222" height="112" rx="14" fill="#a8713f"/><rect x="11" y="11" width="208" height="98" rx="9" fill="#e6bd86"/>',
    ),
    "flag_2d": (
        110,
        190,
        '<rect x="14" y="6" width="9" height="184" rx="4" fill="#e9edf8"/><circle cx="18.500" cy="8" r="8" fill="#ffc93c"/><path d="M23 18H104L84 45L104 72H23Z" fill="#b9f04c"/><path d="M23 62H96L104 72H23Z" fill="#6f9d1c"/><rect y="180" width="38" height="10" rx="5" fill="#8b867e"/>',
    ),
    "platform_2d": (
        192,
        40,
        '<rect width="192" height="32" rx="12" fill="#3f5be0"/><rect width="192" height="12" rx="6" fill="#7f95ff"/><circle cx="24" cy="20" r="5" fill="#b9f04c"/><circle cx="168" cy="20" r="5" fill="#b9f04c"/>',
    ),
    "spring_2d": (
        72,
        44,
        '<path d="M14 40L58 32L14 24L58 16" fill="none" stroke="#8b867e" stroke-width="6" stroke-linejoin="round"/><rect y="4" width="72" height="13" rx="6" fill="#b9f04c"/><rect x="4" y="36" width="64" height="8" rx="4" fill="#5c6070"/>',
    ),
    "spikes_2d": (
        128,
        36,
        "".join(
            f'<path d="M{k * 32} 36L{k * 32 + 16} 2L{k * 32 + 32} 36Z" fill="#c9ced9"/><path d="M{k * 32 + 16} 2L{k * 32 + 32} 36H{k * 32 + 18}Z" fill="#8f97a8"/>'
            for k in range(4)
        ),
    ),
    "cloud_2d": (
        260,
        110,
        '<g fill="#fff"><circle cx="66" cy="70" r="38"/><circle cx="122" cy="50" r="48"/><circle cx="188" cy="70" r="38"/><rect x="40" y="72" width="178" height="36" rx="18"/></g>',
    ),
    "hills_far_2d": (1600, 460, hills("#a5d8e2", "", 4, 1600, 460, 220, 400)),
    "hills_near_2d": (1600, 340, hills("#86c9a8", "", 9, 1600, 340, 130, 290)),
}
with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as t:
    for name, (w, h, art) in P.items():
        page = os.path.join(t, name + ".html")
        png = os.path.join(t, name + ".png")
        open(page, "w").write(
            f'<body style="margin:0;background:transparent"><svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" style="display:block">{art}</svg>'
        )
        subprocess.run(
            [
                sys.argv[1],
                "--headless",
                "--disable-gpu",
                f"--user-data-dir={t}/me",
                f"--window-size={max(w, 600)},{max(h, 500)}",
                "--default-background-color=00000000",
                f"--screenshot={png}",
                "file:///" + page.replace("\\", "/"),
            ],
            capture_output=True,
            timeout=60,
        )
        Image.open(png).convert("RGBA").crop((0, 0, w, h)).save(
            os.path.join(OUT, name + ".png"), optimize=True
        )

# ---- Sounds ----
RATE = 22050


def sound(name, notes, loud=0.35):  # [(start, length, from Hz, to Hz, kind)]
    n = int(RATE * max(a + b for a, b, *_ in notes)) + 200
    out = [0.0] * n
    for at, long, lo, hi, kind in notes:
        turn = 0.0
        for i in range(int(RATE * long)):
            p = i / (RATE * long)
            turn += (lo + (hi - lo) * p) / RATE
            s = math.sin(turn * math.tau)
            if kind == "bell":
                s = s * 0.7 + math.sin(turn * math.tau * 2) * 0.3
            if kind == "soft":
                s = s * 0.8 + (1 if s > 0 else -1) * 0.08
            out[int(at * RATE) + i] += s * min(p * 40, 1) * (1 - p) ** 1.8
    with wave.open(os.path.join(SOUND, name + ".wav"), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes(
            b"".join(struct.pack("<h", int(max(-1, min(1, x * loud)) * 32767)) for x in out)
        )


sound("coin", [(0, 0.09, 988, 988, "bell"), (0.07, 0.32, 1319, 1319, "bell")])
sound("jump", [(0, 0.2, 300, 640, "soft")])
sound("bounce", [(0, 0.35, 220, 900, "soft")])
sound("oops", [(0, 0.4, 420, 130, "soft")])
sound("hello", [(0, 0.1, 660, 700, "soft"), (0.12, 0.16, 880, 990, "soft")])
sound("click", [(0, 0.12, 520, 380, "soft")])
sound(
    "win",
    [
        (i * 0.13, 0.5 if i == 4 else 0.25, f, f, "bell")
        for i, f in enumerate([523, 659, 784, 1047, 1319])
    ],
)
