#!/bin/sh
# Usage: tools/run_test.sh --gopad-window=x,y,w,h | --gopad-ipad --gopad-screen=N
# Runs on a temporary copy of the project, so your own level is never touched. Silent: no sound is played.
G=${GODOT:-/c/godot/Engine/Godot_v4.8-stable_win64_console.exe}
COPY=$(mktemp -d); trap 'rm -rf "$COPY"' EXIT
cp -r "$(dirname "$0")/.." "$COPY/app"
[ -f "$COPY/app/tools/test_level.tscn" ] && cp "$COPY/app/tools/test_level.tscn" "$COPY/app/island.tscn"
# Results go to a folder of their own (GoPad test, or GoPad test $RUN), so two runs at once do not mix.
NAME="GoPad test${RUN:+ $RUN}"; sed -i "s/^config\/name=.*/config\/name=\"$NAME\"/" "$COPY/app/project.godot"
L="$APPDATA/Godot/app_userdata/$NAME/shots/log.txt"; GP="$(dirname "$L")/godot.log"; mkdir -p "$(dirname "$L")"; echo "NEVER STARTED" > "$L"
# The project test makes projects in the temporary folder and carries on in a second Godot.
KID=""; case " $* " in *" --projects "*) EXTRA="--gopad-home=$(cygpath -m "$COPY/home")"; KID="$APPDATA/Godot/app_userdata/GoPad test kid/shots/log.txt"; rm -f "$KID";; esac
timeout 65 "$G" --editor --audio-driver Dummy --position ${AT:-1265,1865} --path "$(cygpath -m "$COPY/app")" -- --gopad-test "$@" $EXTRA > "$GP" 2>&1
if [ -n "$KID" ]; then for i in $(seq 50); do grep -qE "DONE|TIMED" "$KID" 2>/dev/null && break; sleep 1; done; sleep 2; fi
cat "$L"; [ -n "$KID" ] && cat "$KID"
grep -vE "Unreferenced|string_name.cpp|leaked at exit|Pages in use|paged_allocator" "$GP" | tail -n +4 | head -${LINES_MAX:-40}
