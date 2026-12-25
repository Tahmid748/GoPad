# Developing GoPad Engine

The apps are Godot 4.8, compiled from source with small patches, with GoPad Engine's interface packed inside. The interface is GDScript, in `app/addons/gopad`. Change the engine only for what GDScript can't do, so that moving to a new Godot stays easy.

| Part | What it is |
|---|---|
| `app/addons/gopad` | The interface: everything you see and touch |
| `ios/engine.patch` | Changes to Godot for both apps: the editor on iOS, and Play inside the app |
| `android/engine.patch` | Changes for Android, on top of the one above |
| `android/app`, `ios/gopad_start.mm` | The app around Godot: first screen, files, loading |

## Build the app

### Android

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
   bash android/build.sh
   ```

   If your Python is called `python3`, put `PYTHON=python3` before `bash`.
6. Copy `android/out/GoPad.apk` to your device and tap it, or run `adb install -r android/out/GoPad.apk`.

**To update:** `git pull`, then `bash android/build.sh app`, which packs the app again without building Godot. If `ios/engine.patch` or anything in `android/` other than `android/app` changed, delete Godot's folder (`GODOT_SRC`, or `android/out/godot`) and do step 5 again.

The APK is signed with your computer's own debug key. Android only updates an app when the key is the same, so keep building on the same computer. An APK from another one won't install over yours, and **removing the app first can remove your projects**.

### iPhone and iPad

`bash ios/build.sh` makes `ios/out/GoPad.ipa` on a Mac with Xcode. GitHub's Macs also build it on every push to `main`: open the run under **Actions** and download **GoPad**. It is not signed, so Sideloadly or a similar app puts it on your device.

An iPad app can't start a second program, so Play runs the game in the same one. Godot can open one project each time the app runs, so to change project, GoPad Engine saves and closes.

## Try it on a PC

For quick checks while you work, without building the app. This is a test tool, not a version of GoPad Engine to use. It runs in the normal [Godot 4.8](https://godotengine.org/download), with a pretend iPad or iPhone around it:

```sh
"$GODOT" --editor --path app -- --gopad-ipad --gopad-projects
"$GODOT" --editor --path app -- --gopad-iphone --gopad-projects
```

`--gopad-projects` starts on the Projects screen. New projects go in `Documents/GoPad`.

| On your PC | On the device |
|---|---|
| Click, drag | One finger: tap, drag |
| Click and hold still | Touch and hold |
| Alt + drag | Pinch with two fingers |
| Shift + drag | Slide two fingers, to move the view |
| Alt + click | Two-finger tap (undo) |
| Alt + Shift + click | Three-finger tap (redo) |
| Tap a text field | On-screen keyboard |

Only the left button works, because an iPad has no right click.

The bar above the iPad picks the model and size, rotates it, and switches to your PC keyboard. **Real size** makes the iPad about as big on your monitor as in your hands. Drag the iPad's edge to move the window; it refits itself to the monitor you drop it on. It opens on your main monitor. Play runs the game inside the iPad, using Godot's own game embedding. While it runs, the drop-down switches between the game, the 3D level and the 2D screen, and your changes reach the running game straight away. The game pauses while you are away from it and resumes when you return.

**What it can't tell you:** speed, memory use, Pencil feel, and how iPadOS itself behaves. Check those on a real iPad.

To add an iPad or iPhone model, add a line to `app/addons/gopad/simulator/devices.json`.

The iPhone starts upright at 200%, because a real-size iPhone is tiny on a monitor.

To try Play the way the apps do it, build Godot with the patch and run `sh app/tests/run_test.sh --gopad-window=100,100,1180,834 --gopad-inside --inside` with `GODOT` set to it.

## Add to it

- **A block:** add a line to `app/addons/gopad/script/blocks/block_library.gd`. That line puts it in the tray and recognises it in existing scripts.
- **A node editor:** extend `editors/editor.gd` and add a line to `editors/list.gd`.

## Where things are

| Path in `app/addons/gopad` | What it does |
|---|---|
| `shell.gd` | Main screen: top drop-down, bottom bar, Add, Play |
| `view.gd`, `view3d.gd`, `view2d.gd` | Touch gestures, 3D view, 2D view |
| `files_panel.gd`, `file_ops.gd` | Files browser; moving, copying and deleting while keeping links between files working |
| `projects_panel.gd`, `project_ops.gd` | Project screen; making, copying, switching projects |
| `node_list.gd`, `node_notes.gd`, `node_start.gd` | Every kind of node, with search; what each is for; how a new one starts |
| `make_panel.gd` | Make: building and saving your own 3D objects |
| `editors/` | Touch editors for animation, frames, tiles, points and shapes |
| `outlines.gd` | Outlines and icons for things you can't see, such as sounds |
| `script_view.gd` | Script editor and its focus mode |
| `predict.gd`, `guess.gd` | Predictions while typing: names from Godot, whole lines from habits |
| `block_view.gd`, `blocks.gd`, `block_list.gd` | Blocks: the screen, turning code into blocks and back, and the list of blocks |
| `settings_panel.gd`, `node_props.gd`, `prop_row.gd`, `color_box.gd` | Simple settings with Godot's color picker, and Godot's full inspector |
| `model/` | Reshape, the built-in modeller. See [MODELLER.md](MODELLER.md) |
| `game_box.gd`, `live.gd` | Embeds the running game; sends level and script changes to it, and listens to its debugger |
| `console.gd`, `pause_panel.gd`, `mistake.gd` | The console, the values while the game waits at a line, and what went wrong |
| `project_page.gd`, `stick.gd` | Project settings; the on-screen stick and Jump button |
| `ui.gd` | Colors, icons and shared controls |
| `ipad/` | `game.gd`, the helper that runs inside every game, on devices too. The rest is the pretend iPad and iPhone for testing on a PC |

`android/` and `ios/` turn all this into the apps. `app/tools/` holds the tests and the scripts that generate the sample level (`make_sample.gd`) and the templates (`make_templates.gd`). `art/` makes the robot, in Blender, and the 2D pictures and sounds. `art/icon/draw.py` draws the icon and logo, and writes them into the apps and GoPad.

## Test

From Git Bash. Set `GODOT` to your Godot console EXE first. Tests send simulated input to GoPad Engine's own window and don't take over your mouse. They run on a temporary copy, so your level is safe, and play no sound. Set `RUN` to a different name for each run if you run several at once.

```sh
AT=100,100 sh app/tests/run_test.sh --gopad-window=100,100,1180,900
AT=100,100 sh app/tests/run_test.sh --gopad-ipad --gopad-screen=0
AT=100,100 sh app/tests/run_test.sh --gopad-ipad --gopad-screen=0 --files
AT=100,100 sh app/tests/run_test.sh --gopad-ipad --gopad-screen=0 --projects
AT=100,100 sh app/tests/run_test.sh --gopad-ipad --gopad-screen=0 --blocks
# also: --model --make --paint --paint2 --animation --animation2 --frames --tiles --points --collision --collide --start --settings --settings_all --predict --mistake --console --device "--model --cuts"
# random taps, drags and typing for 42 seconds, on iPad or iPhone: "--monkey --seed=1" (the same number picks the same device and taps)
AT=100,100 sh app/tests/run_test.sh --gopad-iphone --gopad-screen=0 --iphone # also: --iphone2 "--iphone --play"
"$GODOT" --headless --path app -s res://tests/test_blocks.gd
# also: test_nodes.gd test_shape.gd test_unwrap.gd
```

`AT` is where the window first opens; `--gopad-screen` is the monitor number, starting at 0.
