"""Puts the interesting lines of a log on the build's public page.

There anyone can read them without signing in.
"""

import os
import re
import sys

title, want, *files = sys.argv[1:]
seen, out = set(), []
for f in files:
    try:
        lines = open(f, errors="replace").read().splitlines()
    except OSError:
        continue
    for i, line in enumerate(lines):
        if re.search(want, line) and line not in seen:
            seen.add(line)
            out.append("\n".join(x[:400] for x in lines[i : i + (1 if want == "^(?=.)" else 3)]))
text = "\n".join(out) or "\n".join(
    x[:300] for f in files[-1:] for x in open(f, errors="replace").read().splitlines()[-40:]
)
for n in range(0, min(len(text), 4000 * int(os.environ.get("MOST", 8))), 4000):
    part = text[n : n + 4000].replace("%", "%25").replace("\r", "").replace("\n", "%0A")
    print(f"::error title={title} {n // 4000 + 1}::{part}")
