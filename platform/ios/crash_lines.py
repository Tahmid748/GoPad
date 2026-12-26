"""Lists the simulator game's newest crash report: crash_lines.py <output>"""

import glob
import json
import os
import sys

found = glob.glob(os.path.expanduser("~/Library/Logs/DiagnosticReports/Player*.ips"))
lines = ["No crash report"]
if found:
    with open(max(found, key=os.path.getmtime)) as f:
        f.readline()
        report = json.load(f)
    lines = [str(report.get("exception")), str(report.get("termination"))]
    images = report["usedImages"]
    thread = report["threads"][report.get("faultingThread", 0)]
    for frame in thread["frames"][:40]:
        name = images[frame["imageIndex"]].get("name", "?")
        lines.append(f"{name}: {frame.get('symbol', hex(frame['imageOffset']))}")
with open(sys.argv[1], "w") as f:
    f.write("\n".join(lines))
