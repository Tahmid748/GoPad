#!/bin/sh
# Usage: tools/run_test.sh --gopad-window=x,y,w,h | --gopad-ipad --gopad-screen=N
# Runs on a temporary copy of the project, so your own level is never touched. Silent: no sound is played.
G=${GODOT:-/c/godot/Engine/Godot_v4.8-stable_win64_console.exe}
COPY=$(mktemp -d); trap 'rm -rf "$COPY"' EXIT
cp -r "$(dirname "$0")/.." "$COPY/app"
[ -f "$COPY/app/tools/test_level.tscn" ] && cp "$COPY/app/tools/test_level.tscn" "$COPY/app/island.tscn"
# NAME=something keeps two runs at once apart: each gets its own log and screenshots.
N=${NAME:-GoPad}; sed -i "s/^config\/name=.*/config\/name=\"$N\"/" "$COPY/app/project.godot"
L="$APPDATA/Godot/app_userdata/$N/shots/log.txt"; mkdir -p "$(dirname "$L")"; echo "NEVER STARTED" > "$L"
timeout 65 "$G" --editor --audio-driver Dummy --position ${AT:-1265,1865} --path "$(cygpath -m "$COPY/app")" -- --gopad-test "$@" > "$TEMP/gp-$N.log" 2>&1
cat "$L"
grep -vE "Unreferenced|string_name.cpp|leaked at exit|Pages in use|paged_allocator" "$TEMP/gp-$N.log" | tail -n +4 | head -${LINES_MAX:-40}
