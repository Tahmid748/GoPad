#!/bin/bash
# Builds GoPad for Android on Windows (in Git Bash), Linux or a Mac. Needs Python with SCons, JDK 17, and the Android SDK with
# its command-line tools in ANDROID_HOME. Godot fetches the right NDK itself.
#   platform/android/build.sh            makes platform/android/out/GoPad.apk, for phones and tablets
#   platform/android/build.sh x86_64     makes platform/android/out/GoPad-x86_64.apk, for Android's emulator on a PC
#   platform/android/build.sh app        only packs the app again, with the Godot built before. For changes to GoPad itself
# GODOT_SRC is where Godot's code goes. Windows needs a short path.
set -eo pipefail
GODOT=4.8-stable
here="$(cd "$(dirname "$0")" && pwd)"; repo="$(dirname "$(dirname "$here")")"; out="$here/out"; src="${GODOT_SRC:-$out/godot}"; python="${PYTHON:-python}"
arch=arm64; abi=arm64-v8a; name=GoPad
if [[ " $* " == *" x86_64 "* ]]; then arch=x86_64; abi=x86_64; name=GoPad-x86_64; fi
mkdir -p "$out"

# Godot itself, with GoPad's changes
if [ ! -d "$src" ]; then
	git clone -q --depth 1 -b $GODOT https://github.com/godotengine/godot.git "$src"
	git -C "$src" apply "$repo/platform/ios/engine.patch"
	git -C "$src" apply "$here/engine.patch"
fi
cmp -s "$here/gopad_android.cpp" "$src/platform/android/gopad_android.cpp" || cp "$here/gopad_android.cpp" "$src/platform/android/"
java="$src/platform/android/java"; lib="$java/lib/libs/tools/release/$abi/libgodot_android.so"
if [[ " $* " != *" app "* ]]; then
	(cd "$src" && "$python" -m SCons platform=android target=editor arch=$arch store_release=yes production=yes lto=none debug_symbols=no accesskit=no swappy=no \
		module_camera_enabled=no module_openxr_enabled=no progress=no 2>&1) | tee "$out/build-$arch.log"
fi
[ -f "$lib" ] || { echo "Godot isn't built for $arch yet: run this without \"app\""; exit 1; }

# The app around it
rm -rf "$java/gopad/src"; mkdir -p "$java/gopad"; cp -r "$here/app/." "$java/gopad/"
"$python" "$here/package_addon.py" "$repo" "$java/gopad/src/main/assets/kit.zip"
export GOPAD_ABIS=$abi GOPAD_BUILD="${GOPAD_BUILD:-$(git -C "$repo" rev-list --count HEAD)}"
mkdir -p "$out/bin"; printf '@"%s" -m SCons %%*\r\n' "$python" > "$out/bin/scons.bat"; printf '#!/bin/sh\nexec "%s" -m SCons "$@"\n' "$python" > "$out/bin/scons"; chmod +x "$out/bin/scons"
export PATH="$out/bin:$PATH" # Godot's Gradle project stops if it can't find scons, even when it won't use it
(cd "$java" && ./gradlew --console=plain -q :gopad:assembleRelease -x :lib:compileGodotNativeLibsEditorReleaseArm64)
cp "$java/gopad/build/outputs/apk/release/gopad-release.apk" "$out/$name.apk"; ls -l "$out/$name.apk"
