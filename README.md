# GoPad Engine

An open-source, touch-first Godot editor for iPad, then iPhone. Early prototype. Unofficial, not made by the Godot team.

GoPad Engine currently runs as a plugin inside the normal Godot 4.8 editor on Windows, so you can build and test it without an iPad or a Mac.

The source is free to build and sideload. A paid App Store version is planned for people who want easy installation and automatic updates.

## Try it

1. Get [Godot 4.8](https://godotengine.org/download) (standard version).
2. Run `launcher\build.cmd` to build **GoPad iPad Mode.exe** and **GoPad iPhone Mode.exe**. It uses the compiler that comes with Windows.
3. Open either EXE. It looks for Godot in this folder and the ones above it, in an `Engine` folder in any of those, in the `GODOT` environment variable and in `PATH`. If it finds none, it asks once.

To open GoPad Engine without the iPad or iPhone, open `app` in Godot.

## Projects

Open the drop-down at the top and tap **Projects**. New projects go in `Documents\GoPad`. Each is a normal Godot project with its own copy of GoPad Engine in `addons/gopad`, updated whenever GoPad Engine opens it. The EXEs start on this screen. **Open from this PC** brings in a project made elsewhere, as a copy if you like.

## On a real iPad or iPhone

GitHub's Macs build the app on every push to the `ios` branch (`ios/build.sh` does it on a Mac of your own). It is not signed, so Sideloadly or a similar app puts it on your device with your Apple ID.

- It opens on your projects. They are folders in GoPad Engine's place in the Files app, so you can also put a project there.
- Play runs the game inside GoPad Engine, because an iPad app can't start a second program. This needs a small change to Godot, in `ios/engine.patch`. Two things don't work there yet: changing the level while the game runs, and pausing at a line of code.
- Godot can open one project each time the app runs. To change project, GoPad Engine saves and closes, and opens the other one when you tap its icon.

To try that kind of Play on a PC, build Godot with the patch and run `sh app/tools/run_test.sh --gopad-window=100,100,1180,834 --gopad-inside --inside` with `GODOT` set to it.

## On an Android phone or tablet

`bash android/build.sh` makes `android/out/GoPad.apk` on a Windows, Linux or Mac computer. Copy it to the device and tap it, or run `adb install -r android/out/GoPad.apk`. It needs Android 7 or newer and a 64-bit ARM processor. It is signed with that computer's own debug key, which is fine for testing but not for a store.

It works like the iPad and iPhone app, with the same scripts, the same Play inside GoPad Engine and the same two gaps. What differs:

- Changing project happens straight away, because on Android an app can start its own program again.
- **New project** starts from a robot world in 3D, a robot jump-and-run in 2D, a small island, or nothing. Signs in the first two show what to try, and every script is short and explains itself.
- **Bring one in** on the first screen copies a project from anywhere on the device. Inside a project, pictures and sounds come in through Android's own file picker.
- Android's Back closes what is on top, and ends a running game.
- Your projects also show up as **GoPad Engine** in Android's Files app. Some phones hide that app. Removing GoPad Engine removes them too, unless you tell Android to keep the app's data.

The parts: `android/app` is the app around Godot, `android/engine.patch` goes on top of `ios/engine.patch`, and `android/build.sh app` packs the app again without building Godot.

## iPad Mode

| On your PC | On the iPad |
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

To add an iPad or iPhone model, add a line to `app/addons/gopad/ipad/devices.json`.

## iPhone Mode

The same as iPad Mode, with iPhones: same mouse controls, same bar above it. It starts upright at 200%, because a real-size iPhone is tiny on a monitor. The rotate button turns it, and both ways up have their own layout.

GoPad Engine picks the layout from the space it has, so a real iPhone, iPhone Mode and a very narrow window all get the phone one. iPads keep theirs.

| | Upright | Sideways |
|---|---|---|
| Undo, + | At the bottom, near your thumbs | Undo at the top, + at the bottom |
| Tools for the selected object | A bar with a word under each picture. Slide it if there are more | The same |
| Settings | A sheet from below | A panel on the right |
| Code | Status line under the top bar, sliding row of symbols | One row above the keyboard, to leave room for code |

Buttons stay clear of the Dynamic Island, the notch and the home bar.

## Make, paint and animate

- **Predictions while coding:** names and whole lines appear above the keyboard as you type, and the best one in gray after the cursor. Tap one, or press **Tab** for the gray one. Keep typing to ignore them. They know your nodes, variables, input actions and habits, and work offline.
- **Make a 3D object:** open the drop-down and tap **Make**. Pick a shape and start reshaping it right away. **Arrange** moves whole shapes, **+** adds more, **Paint** colors them. Then save it. It appears in **Add > Ready-made**.
- **Paint:** select a 3D object, tap **Paint** and drag on it. See [MODELLER.md](MODELLER.md#9-painting).
- **Collision:** select a 3D object, tap **Collision** and pick a shape. It goes on the object's body, or on a new StaticBody3D if it has none.

| Button | In Godot |
|---|---|
| Box, Ball, Capsule, Cylinder | Bounding box, sphere, capsule, cylinder |
| Wrapped, Simple wrap | Single convex, simplified convex |
| Pieces | Multiple convex |
| Exact | Trimesh |
| Only notices touches | Area3D instead of StaticBody3D |

- **Node editors:** select a node and tap its button in the bottom bar.

| Node | Button | What you do |
|---|---|---|
| AnimationPlayer | Animate | Move the marker, move the object, and the change is recorded |
| AnimatedSprite2D, AnimatedSprite3D | Frames | Add pictures or cut up a sprite sheet |
| TileMapLayer | Tiles | Paint the level with tiles |
| Paths, polygons, lines, walkable areas | Edit points | Drag the dots |
| CollisionShape2D, CollisionShape3D | Shape | Pick a shape, pull its dots, or fit it to the object |

Every other node has a settings page in plain words. **All settings** opens Godot's full inspector.

To add a node editor, extend `editors/editor.gd` and add a line to `editors/list.gd`.

## Blocks

Every script opens as **Blocks** or **Code**, and you can switch at any time. Both show the same `.gd` file, so games made with blocks are normal GDScript.

- Drag blocks out of the tray and snap them together. Drop a block on the tray to delete it.
- Tap a white space to type a value, or drop a variable, object or sum into it.
- Tap a block to copy it, delete it, add an else, or edit its code.
- Anything Blocks doesn't recognise shows as a gray code block and is kept exactly as written.

To add a block, add a line to `app/addons/gopad/block_list.gd`. That line puts it in the tray and recognises it in existing scripts.

### Find problems

- **Project settings:** in the top drop-down. The name, which scene plays first, screen size and how phones are held, background, smoothness and gravity.
- **Console:** in the top drop-down, and next to **Stop** while a game plays. It lists what the game prints, warnings and errors; tap an error to go to its line. Type `Player.speed` to look up a value, or `Player.speed = 8` to change it.
- **Pause at a line:** tap a line number in the code. When the game gets there it waits, and you see every value. Go on with **Continue**, **Next line**, **Go inside** or **Go out**.
- **Mistakes:** when the game hits one, GoPad Engine says what went wrong and shows the line with its values.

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
| `ipad/` | iPad and iPhone Mode: frame, keyboard, and the helper that runs inside the game |

`launcher/` holds the source of both EXEs. `app/tools/` holds the tests and the scripts that generate the sample level (`make_sample.gd`) and the templates (`make_templates.gd`). `art/` makes the robot, in Blender, and the 2D pictures and sounds. `prototype/` is the older web mock-up.

## Test

From Git Bash. Set `GODOT` to your Godot console EXE first. Tests send simulated input to GoPad Engine's own window and don't take over your mouse. They run on a temporary copy, so your level is safe, and play no sound. Set `RUN` to a different name for each run if you run several at once.

```sh
AT=100,100 sh app/tools/run_test.sh --gopad-window=100,100,1180,900
AT=100,100 sh app/tools/run_test.sh --gopad-ipad --gopad-screen=0
AT=100,100 sh app/tools/run_test.sh --gopad-ipad --gopad-screen=0 --files
AT=100,100 sh app/tools/run_test.sh --gopad-ipad --gopad-screen=0 --projects
AT=100,100 sh app/tools/run_test.sh --gopad-ipad --gopad-screen=0 --blocks
# also: --model --make --paint --paint2 --animation --animation2 --frames --tiles --points --collision --collide --start --settings --settings_all --predict --mistake --console --device "--model --cuts"
# random taps, drags and typing for 42 seconds, on iPad or iPhone: "--monkey --seed=1" (the same number picks the same device and taps)
AT=100,100 sh app/tools/run_test.sh --gopad-iphone --gopad-screen=0 --iphone # also: --iphone2 "--iphone --play"
"$GODOT" --headless --path app -s res://tools/test_blocks.gd
# also: test_nodes.gd test_shape.gd test_unwrap.gd
```

`AT` is where the window first opens; `--gopad-screen` is the monitor number, starting at 0.

## License

GoPad Engine is under [GPL-3.0](LICENSE). The parts that end up in your games are under [MIT](LICENSE-MIT), and games you make with GoPad Engine are yours to license and sell. Details are in [LICENSING.md](LICENSING.md). To contribute, see [CONTRIBUTING.md](CONTRIBUTING.md).
