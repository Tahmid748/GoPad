# Draws GoPad Engine's icon and logo: a line drawing of an alligator whose back half is still loose 3D cubes.
# Run it with Python and it writes them everywhere they are used: art/icon/out, the Android app and GoPad itself.
# The two PNGs come from Edge or Chrome: python art/icon/draw.py --png "path/to/msedge.exe" (needs Pillow)
import math
import os
import random
import re
import subprocess
import sys

here = os.path.dirname(os.path.abspath(__file__))
out = os.path.join(here, "out")
os.makedirs(out, exist_ok=True)
NAVY, LINE = "#0b1a38", "#f3f1ff"


# ---- The alligator: lines through points; a point with a third value is a sharp corner ----
def F(*pts):
    return [
        (1.169 * p[0] + 56.3, 1.169 * p[1] + 156, *p[2:]) for p in pts
    ]  # the feet were measured on a smaller picture


OUTER = [
    [
        (170, 731),
        (160, 712),
        (158, 690),
        (166, 668),
        (185, 652),
        (205, 645),
        (225, 645),
        (240, 652),
        (262, 654),
        (300, 642),
        (330, 628),
        (352, 615),
        (385, 600),
        (415, 575, 1),
        (440, 571),
        (470, 568),
        (485, 573),
        (520, 573),
        (545, 584),
        (565, 583),
        (582, 593, 1),
        (611, 587, 1),
        (620, 599),
        (640, 604),
        (664, 602, 1),
        (674, 618),
        (690, 628),
        (722, 622, 1),
        (733, 648),
        (748, 657),
        (782, 642, 1),
        (796, 650),
        (822, 638, 1),
        (834, 646),
        (852, 635, 1),
        (864, 645),
        (898, 628, 1),
        (914, 638),
        (945, 626, 1),
        (960, 635),
        (985, 628, 1),
    ],
    [(352, 615, 1), (362, 597), (368, 575), (378, 564), (395, 562), (408, 567), (415, 575, 1)],
    [
        (170, 731),
        (176, 748),
        (200, 763),
        (250, 772),
        (300, 781),
        (350, 793),
        (372, 803),
        (384, 820),
        (390, 836),
        (405, 856),
        (440, 880),
        (480, 897),
        (530, 925),
        (600, 958),
        (670, 982),
        (750, 993),
        (832, 994),
    ],
    F(
        (282, 581),
        (270, 597),
        (260, 620),
        (255, 645),
        (252, 680),
        (250, 697),
        (246, 709),
        (230, 718),
        (210, 726),
        (189, 732, 1),
        (175, 738),
        (160, 751, 1),
        (178, 747),
        (191, 749, 1),
    ),
    F(
        (191, 749, 1),
        (196, 757, 1),
        (184, 766),
        (177, 782, 1),
        (190, 777),
        (204, 775),
        (225, 770),
        (245, 764, 1),
        (244, 776),
        (248, 791, 1),
        (258, 783),
        (268, 777),
        (285, 761),
        (302, 762, 1),
        (318, 772, 1),
        (320, 758),
        (317, 748, 1),
        (321, 738),
        (321, 718),
        (328, 698),
        (340, 676),
        (347, 645),
        (362, 634),
    ),
    [(775, 838), (800, 806), (850, 808), (900, 835), (940, 865), (965, 900), (977, 930), (977, 960)]
    + F(
        (779, 700),
        (765, 725),
        (750, 757),
        (735, 777),
        (727, 792),
        (735, 803),
        (745, 811),
        (752, 829, 1),
        (736, 820, 1),
        (729, 828, 1),
        (734, 842),
        (731, 856, 1),
        (716, 844),
        (700, 833),
        (688, 838),
        (672, 850),
        (660, 867, 1),
        (654, 852),
        (652, 835, 1),
        (638, 840),
        (617, 846),
        (596, 858, 1),
        (600, 840),
        (611, 826, 1),
        (604, 820, 1),
        (590, 820),
        (574, 824, 1),
        (583, 811),
        (598, 801),
        (612, 798),
        (630, 790),
        (645, 778),
        (650, 765),
        (655, 745),
        (664, 725),
        (672, 700),
        (685, 678),
        (700, 663),
        (722, 653),
    ),
    [(775, 838), (762, 868), (764, 902), (775, 920), (800, 929), (830, 944), (856, 962)],
]
INNER = [
    [
        (170, 731),
        (200, 735),
        (220, 743),
        (240, 746),
        (262, 740),
        (285, 739),
        (305, 748),
        (330, 752),
        (352, 748),
        (372, 730),
        (390, 719),
        (415, 724),
        (440, 730),
        (470, 723),
        (495, 705),
        (515, 685),
        (540, 667),
        (562, 660),
        (590, 663),
        (612, 669),
    ],  # mouth
    [
        (372, 789),
        (440, 793),
        (510, 794),
        (560, 785),
        (600, 755),
        (630, 715),
        (642, 685),
        (635, 666),
        (616, 653),
        (590, 647),
    ],  # cheek
    [
        (432, 632),
        (443, 602),
        (460, 584),
        (485, 577),
        (505, 590),
        (525, 604),
        (550, 622),
        (578, 629),
        (597, 624),
        (598, 610),
        (584, 593),
    ],  # brow
    [
        (446, 621, 1),
        (462, 604),
        (482, 593),
        (499, 598),
        (510, 612, 1),
        (492, 628),
        (470, 628),
        (446, 621, 1),
    ],
    [(193, 656), (201, 650), (212, 647)],
]
CLAWS = [
    F((189, 732), (191, 749)),
    F((196, 757), (203, 764), (204, 775)),
    F((245, 764), (255, 761), (264, 777)),
    F((302, 762), (307, 751), (317, 748)),
    F((598, 801), (600, 819)),
    F((611, 826), (619, 834), (617, 846)),
    F((653, 840), (663, 835), (673, 848)),
    F((715, 843), (720, 830), (729, 828)),
    F((736, 820), (745, 811)),
]
TEETH = [
    [(227, 745), (234, 762), (241, 746)],
    [(326, 752), (337, 771), (344, 750)],
    [(379, 724), (386, 738), (391, 720)],
]


def curve(p):  # the same smooth line, as SVG curves
    d = f"M{p[0][0]:.1f} {p[0][1]:.1f}"
    for i in range(len(p) - 1):
        a, b = p[i], p[i + 1]
        o = p[i - 1] if i and len(a) < 3 else a
        n = p[i + 2] if i + 2 < len(p) and len(b) < 3 else b
        d += f"C{a[0] + (b[0] - o[0]) / 6:.1f} {a[1] + (b[1] - o[1]) / 6:.1f} {b[0] - (n[0] - a[0]) / 6:.1f} {b[1] - (n[1] - a[1]) / 6:.1f} {b[0]:.1f} {b[1]:.1f}"
    return d


def lines(group, w):
    return f'<path d="{"".join(map(curve, group))}" stroke-width="{w}"/>'


def disc(x, y, r):
    return f"M{x - r:.1f} {y}A{r:.1f} {r:.1f} 0 1 1 {x + r:.1f} {y}A{r:.1f} {r:.1f} 0 1 1 {x - r:.1f} {y}Z"


def gator(k=1.0, detail=True):  # k: how thick the lines are
    s = lines(OUTER, 9 * k) + lines(INNER if detail else INNER[:2] + INNER[3:4], 7 * k)
    if detail:
        s += lines(CLAWS, 5 * k)
    s += f'<path d="{"".join("M" + " ".join(f"{x},{y}" for x, y in t) for t in TEETH)}" fill="{LINE}" stroke-width="{2 * k}"/>'
    s += f'<path d="{disc(481, 611, 10 + 2 * k)}" fill="{LINE}" stroke="none"/><path d="M482 {603 - k:.1f}V{619 + k:.1f}" stroke="{NAVY}" stroke-width="{4 + k:.1f}"/><path d="M238 661L250 659L256 667L247 674Z" fill="{LINE}" stroke-width="{3 * k}"/>'
    return f'<g fill="none" stroke="{LINE}" stroke-linecap="round" stroke-linejoin="round">{s}</g>'


# ---- The cubes: real ones, turned in 3D, lit from above ----
def turn(ax, ay, az):
    def m(a, i, j):
        r = [[float(p == q) for q in range(3)] for p in range(3)]
        r[i][i] = r[j][j] = math.cos(a)
        r[i][j] = -math.sin(a)
        r[j][i] = math.sin(a)
        return r

    def mul(a, b):
        return [[sum(a[i][k] * b[k][j] for k in range(3)) for j in range(3)] for i in range(3)]

    return mul(m(az, 0, 1), mul(m(ax, 1, 2), m(ay, 0, 2)))


def mix(a, b, t):
    return "#" + "".join(
        f"{round(int(a[i : i + 2], 16) * (1 - t) + int(b[i : i + 2], 16) * t):02x}"
        for i in (1, 3, 5)
    )


def cube(x, y, s, a):
    r = turn(*a)
    h = s / 2
    res = ""

    def at(v):  # y goes down, z comes toward you
        p = [sum(r[i][k] * v[k] for k in range(3)) * h for i in range(3)]
        z = 1 / (1 - p[2] / (s * 5))
        return x + p[0] * z, y + p[1] * z

    for ax in range(3):
        for side in (-1, 1):
            n = [r[i][ax] * side for i in range(3)]
            q = []
            for u, v in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                c = [0, 0, 0]
                c[ax] = side
                c[(ax + 1) % 3] = u
                c[(ax + 2) % 3] = v
                q.append(at(c))
            area = sum(b[0] * c[1] - c[0] * b[1] for b, c in zip(q, q[1:] + q[:1])) * side
            if area <= 0:
                continue
            light = min(max(0.42 - n[1] * 0.55 + n[0] * 0.16 + n[2] * 0.05, 0), 1)
            c = mix("#6a5cc4", "#e4deff", light)
            res += f'<path d="M{" ".join(f"{px:.1f},{py:.1f}" for px, py in q)}Z" fill="{c}" stroke="{c}" stroke-width="1.5" stroke-linejoin="round"/>'
    return res


def swarm(
    big=1.0, gap=1.0, seed=5
):  # close together behind the body, then drifting off along the curl of the tail
    R = random.Random(seed)
    P = [(1030, 805), (1420, 830), (1440, 400), (860, 440)]
    got = []
    for _ in range(12000):
        t = R.random()
        u = 1 - t
        x, y = (
            u**3 * P[0][a] + 3 * u * u * t * P[1][a] + 3 * u * t * t * P[2][a] + t**3 * P[3][a]
            for a in (0, 1)
        )
        w, z = R.uniform(0, math.tau), (175 - 95 * t) * R.random() ** 0.5
        x += math.cos(w) * z
        y += math.sin(w) * z
        s = (74 - 34 * t) * R.uniform(0.82, 1.12) * big
        if x < 1030 + s * 0.35 and y > 560 or y > 985 or x > 1440 or y < 385:
            continue
        if all(math.dist((x, y), q[:2]) > (s + q[2]) * (0.6 + 0.38 * t) * gap for q in got):
            got.append((x, y, s, t))
    for x, y, s in (
        (800, 395, 17),
        (905, 352, 21),
        (1090, 345, 18),
        (1330, 350, 23),
        (1462, 455, 19),
        (1480, 640, 22),
        (1455, 800, 17),
        (1370, 930, 21),
        (1240, 1010, 18),
    ):
        got.append((x, y, s * (big if big > 1 else 1), 1))  # the last few, far off
    return "".join(
        cube(
            x,
            y,
            s,
            (
                -0.55 + R.uniform(-0.45, 0.3) * (0.4 + t),
                0.75 + R.uniform(-1, 1) * (0.35 + 0.9 * t),
                R.uniform(-1, 1) * (0.12 + 0.6 * t),
            ),
        )
        for x, y, s, t in sorted(got, key=lambda q: q[1])
    )


HEAD = [
    (742, 600, 78, (-0.7, 0.5, 0.3)),
    (700, 696, 98, (-0.6, 0.7, 0.1)),
    (805, 690, 76, (-0.5, 0.95, -0.2)),
    (672, 800, 88, (-0.5, 0.6, -0.1)),
    (775, 790, 80, (-0.55, 0.85, 0.2)),
    (700, 900, 74, (-0.45, 0.8, 0.25)),
    (800, 880, 50, (-0.6, 0.5, -0.4)),
    (826, 590, 40, (-0.5, 0.9, 0.5)),
]


def face(k):  # only the head, cut off at the neck
    part = [[p for p in OUTER[0] if p[0] < 670], OUTER[1], OUTER[2][:13]]
    lids = INNER[3][:7]
    return (
        f'<g fill="none" stroke="{LINE}" stroke-linecap="round" stroke-linejoin="round">'
        + lines(part, 9 * k)
        + lines(INNER[:2] + [lids], 7 * k)
        + f'<path d="{disc(480, 612, 13)}" fill="{LINE}" stroke="none"/></g>'
    )


# ---- The name, in the alligator's own lines. y goes up from the line the letters stand on ----
BOWL = [
    (1.5, 1.8),
    (1.5, 3.2),
    (1.8, 3.5),
    (3, 3.5),
    (3.3, 3.2),
    (3.3, 1.8),
    (3, 1.5),
    (1.8, 1.5),
]  # the hole in d, g and o
LETTERS = {  # how wide, the outside, the hole (for i, its dot)
    "G": (
        5.4,
        [
            (1.1, 0),
            (0, 1.1),
            (0, 5.9),
            (1.1, 7),
            (4.3, 7),
            (5.4, 5.9),
            (5.4, 4.8),
            (3.9, 4.8),
            (3.9, 5.5),
            (1.8, 5.5),
            (1.5, 5.2),
            (1.5, 1.8),
            (1.8, 1.5),
            (3.9, 1.5),
            (3.9, 2.4),
            (2.8, 2.4),
            (2.8, 3.8),
            (5.4, 3.8),
            (5.4, 1.1),
            (4.3, 0),
        ],
        [],
    ),
    "o": (
        4.8,
        [(1.1, 0), (0, 1.1), (0, 3.9), (1.1, 5), (3.7, 5), (4.8, 3.9), (4.8, 1.1), (3.7, 0)],
        BOWL,
    ),
    "P": (
        5.2,
        [(0, 0), (0, 7), (4.1, 7), (5.2, 5.9), (5.2, 3.3), (4.1, 2.2), (1.5, 2.2), (1.5, 0)],
        [(1.5, 3.7), (1.5, 5.5), (3.4, 5.5), (3.7, 5.2), (3.7, 4), (3.4, 3.7)],
    ),
    "a": (
        4.8,
        [
            (1.1, 0),
            (0, 1),
            (0, 2.1),
            (1.1, 3.1),
            (3.3, 3.1),
            (3.3, 3.4),
            (3, 3.7),
            (0.5, 3.7),
            (0.5, 5),
            (3.7, 5),
            (4.8, 3.9),
            (4.8, 0),
        ],
        [(1.35, 1.15), (1.35, 1.95), (3.4, 1.95), (3.4, 1.15)],
    ),
    "d": (
        4.8,
        [(1.1, 0), (0, 1.1), (0, 3.9), (1.1, 5), (3.3, 5), (3.3, 7), (4.8, 7), (4.8, 0)],
        BOWL,
    ),
    "E": (
        4.8,
        [
            (0, 0),
            (0, 7),
            (4.8, 7),
            (4.8, 5.5),
            (1.5, 5.5),
            (1.5, 4.25),
            (4.2, 4.25),
            (4.2, 2.75),
            (1.5, 2.75),
            (1.5, 1.5),
            (4.8, 1.5),
            (4.8, 0),
        ],
        [],
    ),
    "n": (
        4.8,
        [
            (0, 0),
            (0, 5),
            (3.7, 5),
            (4.8, 3.9),
            (4.8, 0),
            (3.3, 0),
            (3.3, 3.2),
            (3, 3.5),
            (1.5, 3.5),
            (1.5, 0),
        ],
        [],
    ),
    "g": (
        4.8,
        [
            (1.1, 0),
            (0, 1.1),
            (0, 3.9),
            (1.1, 5),
            (4.8, 5),
            (4.8, -1.2),
            (3.7, -2.3),
            (0.4, -2.3),
            (0.4, -0.9),
            (3, -0.9),
            (3.3, -0.6),
            (3.3, 0),
        ],
        BOWL,
    ),
    "i": (1.5, [(0, 0), (0, 4.6), (1.5, 4.6), (1.5, 0)], [(0, 5.5), (0, 7), (1.5, 7), (1.5, 5.5)]),
    "e": (
        4.8,
        [
            (1.1, 0),
            (0, 1.1),
            (0, 3.9),
            (1.1, 5),
            (3.7, 5),
            (4.8, 3.9),
            (4.8, 1.9),
            (1.5, 1.9),
            (1.5, 1.7),
            (1.8, 1.4),
            (4.4, 1.4),
            (4.4, 0),
        ],
        [(1.5, 3), (1.5, 3.3), (1.8, 3.6), (3, 3.6), (3.3, 3.3), (3.3, 3)],
    ),
}


def soft(p, u):  # the same loop with its corners bent, like the alligator's own lines
    d = ""
    for o, a, b in zip(p[-1:] + p[:-1], p, p[1:] + p[:1]):
        v, w = (o[0] - a[0], o[1] - a[1]), (b[0] - a[0], b[1] - a[1])
        lv, lw = math.hypot(*v), math.hypot(*w)
        cut = min(
            (0.3 if abs(v[0] * w[0] + v[1] * w[1]) < 0.1 * lv * lw else 0.85) * u, lv / 2, lw / 2
        )
        d += f"{'L' if d else 'M'}{a[0] + v[0] / lv * cut:.1f} {a[1] + v[1] / lv * cut:.1f}Q{a[0]:.1f} {a[1]:.1f} {a[0] + w[0] / lw * cut:.1f} {a[1] + w[1] / lw * cut:.1f}"
    return d + "Z"


def word(x, y, u, w=9, gap=0.95):  # u: how big, w: how thick the lines are
    res = ""
    for c in "GoPad Engine":
        if c == " ":
            x += 1.7 * u
            continue
        wide, *loops = LETTERS[c]
        d = "".join(soft([(x + a * u, y - b * u) for a, b in p], u) for p in loops if p)
        res += f'<path d="{d}" fill="none" stroke="{LINE}" stroke-width="{w}" stroke-linejoin="round"/>'
        x += (wide + gap) * u
    return res


def android(w, h, inside, back=""):  # the same picture as an Android vector
    res, now = [], [{}]
    for tag, _ in re.findall(r"<(/?[a-z]+[^>]*?)(/?)>", inside):
        if tag == "/g":
            now.pop()
            res.append("</group>")
            continue
        at = {**now[-1], **dict(re.findall(r'([a-z-]+)="([^"]*)"', tag))}
        if tag.startswith("g"):
            t = at.pop("transform", "")
            now.append(at)
            m = re.search(r"translate\(([-\d.]+) ([-\d.]+)\)", t)
            z = re.search(r"scale\(([-\d.]+)\)", t)
            res.append(
                "<group"
                + (f' android:translateX="{m[1]}" android:translateY="{m[2]}"' if m else "")
                + (f' android:scaleX="{z[1]}" android:scaleY="{z[1]}"' if z else "")
                + ">"
            )
        else:
            a = f'<path android:pathData="{at["d"]}"'
            if at.get("fill", "none") != "none":
                a += f' android:fillColor="{at["fill"]}"'
            if at.get("stroke", "none") != "none":
                a += f' android:strokeColor="{at["stroke"]}" android:strokeWidth="{at["stroke-width"]}" android:strokeLineJoin="round" android:strokeLineCap="round"'
            res.append(a + "/>")
    return (
        f'<?xml version="1.0" encoding="utf-8"?>\n<!-- Made by art/icon/draw.py -->\n<vector xmlns:android="http://schemas.android.com/apk/res/android" android:width="{w}dp" android:height="{h}dp" android:viewportWidth="1024" android:viewportHeight="1024">\n'
        + back
        + "\n".join(res)
        + "\n</vector>\n"
    )


if __name__ == "__main__":

    def save(name, w, h, inside, where=out, back=True, size=""):
        open(os.path.join(where, name + ".svg"), "w", newline="\n").write(
            f'<svg xmlns="http://www.w3.org/2000/svg"{size} viewBox="0 0 {w} {h}">'
            + (f'<rect width="{w}" height="{h}" fill="{NAVY}"/>' if back else "")
            + inside
            + "</svg>"
        )

    fit = '<g transform="translate(-47 -26) scale(.69)">'
    full = fit + swarm(1.12) + gator(1.7) + "</g>"  # on a home screen
    head = (
        '<g transform="translate(-198 -540) scale(1.42)">'
        + face(2.6)
        + "".join(cube(x, y, s, a) for x, y, s, a in sorted(HEAD, key=lambda q: q[1]))
        + "</g>"
    )  # too small to see a whole alligator: its head and a few cubes
    save("icon", 1024, 1024, full)
    save("icon_small", 1024, 1024, head)
    # The name lies over the feet. They go on behind it, whole but dimmer, so they are not cut off and the letters stay easy to read.
    fade = '<linearGradient id="f" gradientUnits="userSpaceOnUse" x1="0" y1="1072" x2="0" y2="1122"><stop stop-color="#fff"/><stop offset="1" stop-color="#6b6b6b"/></linearGradient><mask id="m" maskUnits="userSpaceOnUse" x="0" y="0" width="1600" height="1400"><path d="M0 0H1600V1400H0Z" fill="url(#f)"/></mask>'
    save(
        "logo",
        1520,
        1090,
        '<g transform="translate(-40 -245)">'
        + fade
        + swarm()
        + f'<g mask="url(#m)">{gator()}</g>'
        + word(208, 1196, 19)
        + "</g>",
    )
    name = word(8, 150, 19, 10)
    save("name", 1210, 210, name, back=False)
    app = os.path.join(here, "../../app/addons/gopad/icons")
    res = os.path.join(here, "../../platform/android/app/src/main/res/drawable")
    save("icon", 1024, 1024, head, app, False, size=' width="1024" height="1024"')
    save("name", 1210, 210, name, app, False, ' width="1210" height="210"')

    def write(f, t):
        open(os.path.join(res, f), "w", newline="\n").write(t)

    write(
        "logo.xml",
        android(
            120,
            120,
            head,
            f'<path android:fillColor="{NAVY}" android:pathData="M120 0H904A120 120 0 0 1 1024 120V904A120 120 0 0 1 904 1024H120A120 120 0 0 1 0 904V120A120 120 0 0 1 120 0Z"/>\n',
        ),
    )
    write(
        "icon_front.xml",
        android(108, 108, '<g transform="translate(184 184) scale(.64)">' + full + "</g>"),
    )
    small = "".join(
        f'<img src="icon{"_small" if n < 70 else ""}.svg" style="width:{n}px;border-radius:22.5%;margin-right:34px">'
        for n in (120, 96, 64, 48, 32)
    )
    open(os.path.join(out, "preview.html"), "w").write(
        f'<body style="margin:0;background:#e9edf6;width:1880px;height:980px;position:relative"><img src="icon.svg" style="position:absolute;left:60px;top:60px;width:700px;border-radius:22.5%"><img src="logo.svg" style="position:absolute;left:820px;top:60px;width:1000px;border-radius:12px"><div style="position:absolute;left:60px;top:815px;display:flex;align-items:center">{small}</div></body>'
    )
    if "--png" in sys.argv:
        from PIL import Image

        for f, w, h in (
            ("icon.svg", 1024, 1024),
            ("logo.svg", 1520, 1090),
            ("preview.html", 1880, 980),
        ):
            subprocess.run(
                [
                    sys.argv[sys.argv.index("--png") + 1],
                    "--headless",
                    "--disable-gpu",
                    "--hide-scrollbars",
                    "--mute-audio",
                    "--allow-file-access-from-files",
                    "--user-data-dir=" + os.path.join(out, ".browser"),
                    f"--window-size={w},{h}",
                    "--screenshot=" + os.path.join(out, f.split(".")[0] + ".png"),
                    "file:///" + os.path.join(out, f).replace("\\", "/"),
                ],
                check=True,
                stderr=subprocess.DEVNULL,
            )
        im = Image.open(os.path.join(out, "icon.png")).convert("RGB")
        im.save(os.path.join(here, "../../platform/ios/icon.png"))
        im.resize((144, 144), Image.LANCZOS).save(os.path.join(res, "../mipmap-xxhdpi/icon.png"))
