#!/bin/bash
# Makes ios_player.zip: Godot's own iOS game program, built into an app with nothing in it.
# GoPad puts games into it (app/addons/gopad/export/ios_app.gd). Needs a Mac with Xcode.
# build_player.sh        for real devices
# build_player.sh sim    for the simulator
set -e
VERSION=4.8-stable
cd "$(dirname "$0")"
OUT="$PWD/out/player"
WORK="${WORK:-$PWD/out/godot}"
FROM="https://github.com/godotengine/godot/releases/download/$VERSION/Godot_v$VERSION"
SDK=iphoneos
[ "$1" = sim ] && SDK=iphonesimulator

rm -rf "$OUT"
mkdir -p "$OUT" "$WORK"
if [ ! -f "$WORK/ios.zip" ]; then
	curl -sSfL --retry 3 -o "$WORK/godot.zip" "${FROM}_macos.$(uname -m).zip"
	unzip -q "$WORK/godot.zip" -d "$WORK"
	curl -sSfL --retry 3 -o "$WORK/templates.tpz" "${FROM}_export_templates.tpz"
	unzip -qjo "$WORK/templates.tpz" templates/ios.zip -d "$WORK"
	rm "$WORK/templates.tpz"
fi
cp -r player "$OUT/project"
sed -i.bak "s|custom_template/release=.*|custom_template/release=\"$WORK/ios.zip\"|" "$OUT/project/export_presets.cfg"
echo "icons/icon_1024x1024=\"$PWD/icon.png\"" >>"$OUT/project/export_presets.cfg"
mkdir "$OUT/xcode"
"$WORK/Godot.app/Contents/MacOS/Godot" --headless --path "$OUT/project" --export-release iOS "$OUT/xcode/Player.ipa"
xcodebuild -project "$OUT/xcode/Player.xcodeproj" -scheme Player -sdk $SDK -configuration Release \
	-derivedDataPath "$OUT/build" CODE_SIGNING_ALLOWED=NO build >"$OUT/xcode.log" 2>&1 || {
	tail -60 "$OUT/xcode.log"
	exit 1
}

mkdir "$OUT/Payload"
cp -r "$OUT/build/Build/Products/Release-$SDK/Player.app" "$OUT/Payload/"
APP="$OUT/Payload/Player.app"
rm -f "$APP/Player.pck"
plutil -convert xml1 "$APP/Info.plist"
for key in CFBundleIcons "CFBundleIcons~ipad" CFBundleIconName; do # every game brings its own
	plutil -remove "$key" "$APP/Info.plist" || true
done
(cd "$OUT" && zip -qr9 ios_player.zip Payload)
ls -la "$OUT/ios_player.zip" "$APP"
cat "$APP/Info.plist"
