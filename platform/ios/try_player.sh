#!/bin/bash
# Puts the Island into the simulator's player the way GoPad does, and opens it on an iPhone.
# Run build_player.sh sim first.
set -e
cd "$(dirname "$0")"
OUT="$PWD/out/player"
GODOT="${WORK:-$PWD/out/godot}/Godot.app/Contents/MacOS/Godot"
mkdir -p out/shots
exec > >(tee "$OUT/try.log") 2>&1
cp -r ../../app "$OUT/app"
rm -rf "$OUT/app/tests"
sed -i.bak '/^\[editor_plugins\]/,/^enabled/d; /^GoPadPlay=/d' "$OUT/app/project.godot"
# The simulator has no AccessKit (see build_player.sh), and can't run Godot's Mobile renderer.
perl -pi -e 's/^renderer\/rendering_method=.*/renderer\/rendering_method="gl_compatibility"\nrenderer\/rendering_method.mobile="gl_compatibility"/' "$OUT/app/project.godot" # sed on a Mac has no \n
printf '\n[accessibility]\n\ngeneral/accessibility_driver="dummy"\n' >>"$OUT/app/project.godot"
cp player/export_presets.cfg "$OUT/app/"
"$GODOT" --headless --path "$OUT/app" --import >"$OUT/import.log" 2>&1 || true
"$GODOT" --headless --path "$OUT/app" --export-pack iOS "$OUT/game.pck" | tail -5
"$GODOT" --headless --path "$OUT/app" --script "$PWD/pack_game.gd" -- \
	"$OUT/ios_player.zip" "$OUT/game.pck" "$PWD/icon.png" "$OUT/game.ipa"
rm -rf "$OUT/game"
unzip -q "$OUT/game.ipa" -d "$OUT/game"
APP="$OUT/game/Payload/Player.app"
plutil -lint "$APP/Info.plist"
plutil -extract CFBundleDisplayName raw "$APP/Info.plist"
plutil -extract CFBundleIcons json -o - "$APP/Info.plist"
ls -la "$APP"
id=$(xcrun simctl list devices available | grep "iPhone 17 Pro (" | head -1 | grep -oE '[0-9A-F-]{36}')
xcrun simctl boot "$id"
xcrun simctl bootstatus "$id" -b >/dev/null
xcrun simctl install "$id" "$APP"
xcrun simctl io "$id" screenshot --type=png out/shots/player-home.png
xcrun simctl launch --console "$id" org.gopad.trygame >"$OUT/game.log" 2>&1 &
shown=""
for t in $(seq 12); do # GitHub's Macs draw games without a graphics card
	sleep 25
	xcrun simctl io "$id" screenshot --type=png out/shots/player-game.png
	python3 pictures_differ.py out/shots/player-home.png out/shots/player-game.png && shown=1 && break
done
cp out/shots/player-game.png out/shots/player-start.png
for t in $(seq 14); do # from its start picture to the level
	sleep 20
	xcrun simctl io "$id" screenshot --type=png out/shots/player-game.png
	python3 pictures_differ.py out/shots/player-start.png out/shots/player-game.png && break
done
if [ -z "$shown" ] || ! xcrun simctl spawn "$id" launchctl list | grep -q org.gopad.trygame; then
	echo "::error::The exported game closed or never showed"
	sleep 10 # for the crash report
	python3 crash_lines.py "$OUT/crash.log"
	# The same without a game in it, and what both wrote in the system's log
	xcrun simctl install "$id" "$OUT/build/Build/Products/Release-iphonesimulator/Player.app"
	xcrun simctl launch --console-pty "$id" org.gopad.player --verbose >"$OUT/empty.log" 2>&1 &
	sleep 20
	xcrun simctl spawn "$id" launchctl list | grep org.gopad >>"$OUT/crash.log" || echo "The empty one closed too" >>"$OUT/crash.log"
	xcrun simctl spawn "$id" log show --last 9m --style compact --predicate 'process == "Player" AND (sender == "Player" OR messageType == error OR messageType == fault)' |
		cut -c1-260 | tail -70 >"$OUT/system.log"
	xcrun simctl spawn "$id" log show --last 9m --style compact --predicate 'eventMessage CONTAINS "org.gopad" AND eventMessage CONTAINS[c] "exit"' |
		cut -c1-300 | tail -12 >>"$OUT/system.log"
	exit 1
fi
xcrun simctl terminate "$id" org.gopad.trygame
sleep 3
xcrun simctl io "$id" screenshot --type=png out/shots/player-home.png
