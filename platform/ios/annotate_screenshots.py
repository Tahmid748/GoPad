"""Puts pictures on the build's public page, where anyone can see them without signing in.

A step can post 10 notes of 4 KB, so they are small and in parts.
"""

import base64
import os
import subprocess
import sys

os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), "out", "shots"))
for name in sys.argv[1:]:
    if not os.path.exists(name + ".png"):
        print("no picture", name)
        continue
    for size, quality in [
        (1000, 45),
        (900, 35),
        (800, 30),
        (700, 25),
        (600, 20),
        (500, 15),
        (400, 10),
    ]:
        subprocess.run(
            [
                "sips",
                "-s",
                "format",
                "jpeg",
                "-s",
                "formatOptions",
                str(quality),
                "-Z",
                str(size),
                name + ".png",
                "--out",
                "small.jpg",
            ],
            check=True,
            stdout=subprocess.DEVNULL,
        )
        data = base64.b64encode(open("small.jpg", "rb").read()).decode()
        if len(data) <= 20000:
            break
    for n in range(0, min(len(data), 20000), 4000):
        print(f"::notice title={name} picture {n // 4000 + 1}::{data[n : n + 4000]}")
