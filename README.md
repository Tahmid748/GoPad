# GoPad Engine

Make games on your phone or tablet. GoPad Engine is an open-source, touch-first game engine for Android, iPhone and iPad, built on [Godot](https://godotengine.org) 4.8.

- **Blocks or code:** snap blocks together or type. Both show the same GDScript file, so you can switch at any time.
- **3D modelling:** shape, paint and animate your own objects in the app.
- **Play right there:** the game runs inside GoPad Engine.
- **Normal Godot projects:** what you make also opens in Godot on a computer.

**Pre-alpha.** Expect bugs and missing parts, and keep copies of projects you care about.

Unofficial: not affiliated with or endorsed by the Godot Foundation.

## Install

There is no release to download yet. When there is, it will be on the [Releases](https://github.com/Tahmid748/GoPad/releases) page. Until then you can [build the app yourself](DEVELOPING.md#build-the-app).

| | File | You need | How |
|---|---|---|---|
| **Android** | `GoPad.apk` | Android 7 or newer, 64-bit ARM | Open the file on your device and allow the install |
| **iPhone, iPad** | `GoPad.ipa` | iOS or iPadOS 15 or newer, and a computer | The file is not signed. Sideloadly or a similar app puts it on your device with your Apple ID. With a free Apple ID it normally stops opening after 7 days, until you install it again |

GoPad Engine is free to build and sideload. A paid App Store version is planned for people who want easy installation and automatic updates. It will have the same features.

## What doesn't work yet

- Changing the level while the game runs.
- Pausing the game at a line of code.
- Exporting a finished game. For now, copy the project to a computer and export it from Godot there.
- C# projects. GoPad Engine uses GDScript.
- On iPhone and iPad, changing project closes the app. Tap its icon and the other project opens.

## Your projects

The app opens on your projects, with three templates ahead of them: a robot world in 3D, a robot jump-and-run in 2D, and a small island. Tap one and give it a name. **New project** has them too, and an empty one. Signs in the two robot games show what to try, and every script is short and explains itself.

| | Android | iPhone, iPad |
|---|---|---|
| Where they are | Under **GoPad Engine** in the Files app. Some phones hide that app | In GoPad Engine's folder in the Files app |
| Bring in a project | **Bring one in** on the first screen | Put its folder there with the Files app |

**Removing the app can remove your projects too**, so copy them somewhere else first.

Each is a normal Godot project with its own copy of GoPad Engine in `addons/gopad`, updated whenever GoPad Engine opens it.

## Phones and tablets

GoPad Engine picks its layout from the space it has. On a phone, both ways up have their own layout:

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

## Blocks

Every script opens as **Blocks** or **Code**, and you can switch at any time. Both show the same `.gd` file, so games made with blocks are normal GDScript.

- Drag blocks out of the tray and snap them together. Drop a block on the tray to delete it.
- Tap a white space to type a value, or drop a variable, object or sum into it.
- Tap a block to copy it, delete it, add an else, or edit its code.
- Anything Blocks doesn't recognise shows as a gray code block and is kept exactly as written.

## Find problems

- **Project settings:** in the top drop-down. The name, which scene plays first, screen size and how phones are held, background, smoothness and gravity.
- **Console:** in the top drop-down, and next to **Stop** while a game plays. It lists what the game prints, warnings and errors; tap an error to go to its line. Type `Player.speed` to look up a value, or `Player.speed = 8` to change it.
- **Pause at a line** (not on phones and tablets yet)**:** tap a line number in the code. When the game gets there it waits, and you see every value. Go on with **Continue**, **Next line**, **Go inside** or **Go out**.
- **Mistakes:** when the game hits one, GoPad Engine says what went wrong and shows the line with its values.

## Build it, change it, test it

See [DEVELOPING.md](DEVELOPING.md). To contribute, see [CONTRIBUTING.md](CONTRIBUTING.md).

## License

GoPad Engine is under [GPL-3.0](LICENSE). The parts that end up in your games are under [MIT](LICENSE-MIT), and games you make with GoPad Engine are yours to license and sell. Details are in [LICENSING.md](LICENSING.md).
