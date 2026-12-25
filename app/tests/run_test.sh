#!/bin/sh
# Runs one interface test in a temporary copy of the project, without sound.
#
# Usage: app/tests/run_test.sh <device> <test>
#   <device>  --gopad-ipad, --gopad-iphone or --gopad-window=x,y,width,height
#   <test>    --files runs test_files.gd, and so on
#
# Environment:
#   GODOT  Godot 4.8 executable (default: godot)
#   AT     window position as x,y
#   RUN    name for this run, so that several can run at once
set -u

GODOT=${GODOT:-godot}
NAME="GoPad test${RUN:+ $RUN}"
MAX_AT_ONCE=3
COPY=$(mktemp -d)
SLOT=""
trap 'rm -rf "$COPY"; [ -n "$SLOT" ] && rm -rf "$SLOT"' EXIT

native_path() {
	if command -v cygpath >/dev/null; then cygpath -m "$1"; else echo "$1"; fi
}

case $(uname) in
	Darwin) USER_DATA="$HOME/Library/Application Support/Godot/app_userdata" ;;
	Linux) USER_DATA="${XDG_DATA_HOME:-$HOME/.local/share}/godot/app_userdata" ;;
	*) USER_DATA="$APPDATA/Godot/app_userdata" ;;
esac
LOG="$USER_DATA/$NAME/shots/log.txt"
OUTPUT="$USER_DATA/$NAME/shots/godot.log"

# Wait for a free slot. One held for over 4 minutes was left behind by a stopped run.
while [ -z "$SLOT" ]; do
	for i in $(seq "$MAX_AT_ONCE"); do
		candidate="${TMPDIR:-/tmp}/gopad_test_slot_$i"
		[ -n "$(find "$candidate" -maxdepth 0 -mmin +4 2>/dev/null)" ] && rm -rf "$candidate"
		if mkdir "$candidate" 2>/dev/null; then
			SLOT=$candidate
			break
		fi
	done
	[ -n "$SLOT" ] || sleep 2
done

cp -r "$(dirname "$0")/.." "$COPY/app"
cp "$COPY/app/templates/island.tscn" "$COPY/app/island.tscn"
sed -i.bak "s/^config\/name=.*/config\/name=\"$NAME\"/" "$COPY/app/project.godot"
mkdir -p "$(dirname "$LOG")"
echo "NEVER STARTED" >"$LOG"

run() {
	timeout "${LIMIT:-65}" "$GODOT" --editor --audio-driver Dummy --position "${AT:-100,100}" \
		--path "$(native_path "$COPY/app")" -- --gopad-test "$@"
}

HOME_ARG="--gopad-home=$(native_path "$COPY/home")"
SECOND_LOG="" # tests that switch projects carry on in a second Godot
case " $* " in
	*" --exported_games "*)
		LIMIT=180
		set -- "$@" "$HOME_ARG"
		;;
	*" --export "*)
		set -- "$@" "$HOME_ARG"
		;;
	*" --start "*)
		set -- "$@" --gopad-projects "$HOME_ARG"
		;;
	*" --projects "* | *" --monkey "*)
		set -- "$@" "$HOME_ARG"
		SECOND_LOG="$USER_DATA/GoPad test kid/shots/log.txt"
		rm -f "$SECOND_LOG"
		;;
	*" --restart "*)
		run "$@" >"$OUTPUT.first" 2>&1
		cat "$LOG" "$OUTPUT.first" | grep -E "FAIL|SCRIPT|HALF"
		set -- "$@" --gopad-projects "$HOME_ARG"
		;;
esac
run "$@" >"$OUTPUT" 2>&1

if [ -n "$SECOND_LOG" ]; then
	for _ in $(seq 50); do
		grep -qE "DONE|TIMED" "$SECOND_LOG" 2>/dev/null && break
		sleep 1
	done
	sleep 2
fi
cat "$LOG"
[ -n "$SECOND_LOG" ] && cat "$SECOND_LOG"
grep -vE "Unreferenced|string_name.cpp|leaked at exit|Pages in use|paged_allocator" "$OUTPUT" |
	tail -n +4 | head -n "${LINES_MAX:-40}"
