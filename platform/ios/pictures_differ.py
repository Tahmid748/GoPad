"""Says whether two pictures of a screen are mostly different: pictures_differ.py <one> <two>"""

import subprocess
import sys


def pixels(name: str) -> bytes:
    small = name + ".bmp"
    command = ["sips", "-s", "format", "bmp", "-Z", "200", name, "--out", small]
    subprocess.run(command, check=True, stdout=subprocess.DEVNULL)
    with open(small, "rb") as f:
        return f.read()[200:]


one, two = pixels(sys.argv[1]), pixels(sys.argv[2])
changed = sum(abs(a - b) > 25 for a, b in zip(one, two, strict=False)) / max(len(one), 1)
print(f"{changed:.0%} of the screen changed")
sys.exit(0 if changed > 0.4 else 1)
