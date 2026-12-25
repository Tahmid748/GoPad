# The part of an Apple crash report that says where it went wrong.
import json
import sys

text = open(sys.argv[1], errors="replace").read()
report = json.loads(text[text.index("\n") :])
print(report.get("exception"), report.get("asi"))
for thread in report["threads"]:
    if thread.get("triggered"):
        for frame in thread["frames"][:40]:
            print(
                report["usedImages"][frame["imageIndex"]].get("name"),
                frame.get("symbol", "?")[:160],
                frame.get("symbolLocation", ""),
            )
