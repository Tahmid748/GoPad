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
xcrun simctl launch "$id" org.gopad.trygame
sleep 40
xcrun simctl io "$id" screenshot --type=png out/shots/player-game.png
if ! xcrun simctl spawn "$id" launchctl list | grep -q org.gopad.trygame; then
	echo "::error::The exported game closed"
	exit 1
fi
xcrun simctl terminate "$id" org.gopad.trygame
sleep 3
xcrun simctl io "$id" screenshot --type=png out/shots/player-home.png
