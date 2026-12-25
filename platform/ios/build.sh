#!/bin/bash
# Builds GoPad for iPhone and iPad on a Mac with Xcode, Python and SCons.
#   platform/ios/build.sh           makes platform/ios/out/GoPad.ipa, not signed: Sideloadly signs it with your Apple ID
#   platform/ios/build.sh sim       makes platform/ios/out/GoPad.app for Apple's simulator
set -eo pipefail
GODOT=4.8-stable
here="$(cd "$(dirname "$0")" && pwd)"; repo="$(dirname "$(dirname "$here")")"; out="$here/out"; src="$out/godot"; app="$out/GoPad.app"
mkdir -p "$out"
if [ "$1" = sim ]; then sdk=iphonesimulator; arch=$(uname -m); target=$arch-apple-ios15.0-simulator; more="simulator=yes"; lib=libgodot.ios.editor.$arch.simulator.a # it runs on the Mac's own processor
else sdk=iphoneos; arch=arm64; target=arm64-apple-ios15.0; more=""; lib=libgodot.ios.editor.arm64.a; fi

# Godot itself, with GoPad's changes
if [ ! -d "$src" ]; then
	git clone -q --depth 1 -b $GODOT https://github.com/godotengine/godot.git "$src"
	git -C "$src" apply "$here/engine.patch"
fi
cp "$here/gopad_start.mm" "$here/gopad.h" "$src/platform/ios/"
cd "$src"
scons -k platform=ios target=editor arch=$arch vulkan=no accesskit=no module_camera_enabled=no debug_symbols=no progress=no $more 2>&1 | tee "$out/build.log"
ls -l bin

# Put the parts together into one program
rm -rf "$app"; mkdir -p "$app"
frameworks=""
for f in AudioToolbox AVFAudio AVFoundation CoreAudio CoreFoundation CoreGraphics CoreHaptics CoreMedia CoreMotion CoreText CoreVideo Foundation GameController Metal OpenGLES PhotosUI QuartzCore Security SwiftUI UIKit UniformTypeIdentifiers; do frameworks="$frameworks -framework $f"; done
effects="-Xlinker -weak_framework -Xlinker MetalFX"; if [ "$1" = sim ]; then effects=""; fi # the simulator has none
xcrun -sdk $sdk swiftc -target $target "bin/$lib" -o "$app/GoPad" -lc++ $frameworks $effects -Xlinker -dead_strip 2>&1 | tee "$out/link.log"
xcrun strip -x "$app/GoPad"

# Its settings, icon, licences and the sample project with GoPad in it
cp "$here/Info.plist" "$app/Info.plist"
plutil -replace CFBundleVersion -string "${GITHUB_RUN_NUMBER:-1}" "$app/Info.plist"
if [ "$1" = sim ]; then plutil -replace CFBundleSupportedPlatforms -json '["iPhoneSimulator"]' "$app/Info.plist"; fi
icon() { sips -z $1 $1 "$here/icon.png" --out "$app/$2.png" >/dev/null; }
icon 120 Icon60x60@2x; icon 180 Icon60x60@3x; icon 152 Icon76x76@2x~ipad; icon 167 Icon83.5x83.5@2x~ipad
printf 'APPL????' > "$app/PkgInfo"
mkdir "$app/licences"; cp "$repo/LICENSE" "$app/licences/GoPad.txt"; cp "$repo/LICENSE-MIT" "$app/licences/GoPad parts under MIT.txt"; cp LICENSE.txt "$app/licences/Godot.txt"; cp COPYRIGHT.txt "$app/licences/Godot third parties.txt"
mkdir "$app/sample"; git -C "$repo" archive HEAD:app | tar -x -C "$app/sample"; python3 "$repo/platform/common/create_templates.py" "$app/sample" "$app/new"
mv "$app/sample/addons" "$out/addons"; rm -rf "$app/sample"; mkdir "$app/sample"; mv "$out/addons" "$app/sample/addons"

if [ "$1" != sim ]; then
	cd "$out"; rm -rf Payload GoPad.ipa; mkdir Payload; mv GoPad.app Payload/; zip -qry GoPad.ipa Payload; ls -l GoPad.ipa
fi
