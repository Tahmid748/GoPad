"""Makes the sound effects of the templates.

Usage: python art/sounds.py
"""

import math
import struct
import wave
from pathlib import Path

OUT = Path(__file__).resolve().parent.parent / "app" / "objects" / "sounds"
RATE = 22050


def sound(name, notes, loud=0.35):
    """Each note is (start, length, from Hz, to Hz, kind)."""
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
    with wave.open(str(OUT / f"{name}.wav"), "wb") as f:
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
