# Building the apps

You only need this to install GoPad Engine on a device, or to change something in `platform/`. To work on the interface, [run it on a computer](testing.md) instead.

The apps are Godot 4.8, compiled from source with small patches, with the interface packed inside.

## Android

Works on Windows, Linux and Mac. The first build compiles all of Godot, so it takes a while.

1. Install these:
   - Git. On Windows, run every command below in Git Bash, which comes with it.
   - Python 3, then `python -m pip install scons`.
   - JDK 17.
   - The Android SDK. The easiest way is [Android Studio](https://developer.android.com/studio): in its SDK Manager, under **SDK Tools**, tick **Android SDK Command-line Tools (latest)**.
2. Tell the build where the SDK is, for example:

   ```sh
   export ANDROID_HOME="$HOME/AppData/Local/Android/Sdk"   # Windows
   export ANDROID_HOME="$HOME/Android/Sdk"                 # Linux
   export ANDROID_HOME="$HOME/Library/Android/sdk"         # Mac
   ```
3. Accept Google's licenses, so the build can fetch the other parts it needs: run `sdkmanager --licenses`, which is in `$ANDROID_HOME/cmdline-tools/latest/bin` (`sdkmanager.bat` on Windows).
4. Get the code with Git, not as a ZIP, because the build takes its version number from Git:

   ```sh
   git clone https://github.com/Tahmid748/GoPad.git
   cd GoPad
   ```
5. Build it:

   ```sh
   export GODOT_SRC=C:/gopad-godot   # Windows only: Godot's code needs a short path there
   bash platform/android/build.sh
   ```

   If your Python is called `python3`, put `PYTHON=python3` before `bash`.
6. Copy `platform/android/out/GoPad.apk` to your device and tap it, or run `adb install -r platform/android/out/GoPad.apk`.

**To update:** `git pull`, then `bash platform/android/build.sh app`, which packs the app again without building Godot. If `platform/ios/engine.patch` or anything in `platform/android/` other than `platform/android/app` changed, delete Godot's folder (`GODOT_SRC`, or `platform/android/out/godot`) and do step 5 again.

The APK is signed with your computer's own debug key. Android only updates an app when the key is the same, so keep building on the same computer. An APK from another one won't install over yours, and **removing the app first can remove your projects**.

## iPhone and iPad

`bash platform/ios/build.sh` makes `platform/ios/out/GoPad.ipa` on a Mac with Xcode. GitHub's Macs also build it on every push to `main`: open the run under **Actions** and download **GoPad**. It is not signed: [sideload it](sideloading.md) to put it on your device.

An iPad app can't start a second program, so Play runs the game in the same one. Godot can open one project each time the app runs, so to change project, GoPad Engine saves and closes.

## The player for exported iOS games

Only Xcode can build an iOS app, so GoPad Engine can't do it on a device. `platform/ios/build_player.sh` builds an empty game once from Godot's official files, and GoPad Engine puts people's games into it. GitHub builds it, tries it in the simulator and publishes it as `ios-player-4.8-stable` when those files change on `main`. A new Godot version needs a new one.
