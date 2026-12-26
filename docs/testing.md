# Testing

## Try it on a computer

The interface runs in the normal [Godot 4.8](https://godotengine.org/download) editor, inside a simulated iPad or iPhone. This is a development tool, not a desktop version of GoPad Engine.

```sh
godot --editor --path app -- --gopad-ipad --gopad-projects
godot --editor --path app -- --gopad-iphone --gopad-projects
```

`--gopad-projects` starts on the Projects screen. New projects go in `Documents/GoPad`. `--gopad-screen=1` picks the monitor, counting from 0.

| On the computer | On the device |
|---|---|
| Click, drag | Tap, drag |
| Click and hold still | Touch and hold |
| Alt + drag | Pinch with two fingers |
| Shift + drag | Slide two fingers, to move the view |
| Alt + click | Two-finger tap (undo) |
| Alt + Shift + click | Three-finger tap (redo) |
| Click a text field | On-screen keyboard |

The bar above the device picks the model and size, rotates it, and switches to your real keyboard. **Real size** makes it about as big on your monitor as in your hands. Drag the device's edge to move the window.

The simulator can't tell you about speed, memory use, Pencil feel or how the system itself behaves. Check those on a real device.

## Tests without a window

These check the block parser, the node settings, the modeling tools and the paint layout. They take about half a minute and also run on every pull request:

```sh
GODOT=/path/to/godot bash app/tests/run_headless.sh
```

## Interface tests

These open the editor in a window and send simulated touches to it. They don't take over your mouse, play no sound, and run on a temporary copy of the project. On Windows, use Git Bash and the Godot console executable.

```sh
export GODOT=/path/to/godot
sh app/tests/run_test.sh --gopad-ipad --files
sh app/tests/run_test.sh --gopad-iphone --iphone
```

The last line says `DONE fails=0` if everything passed. `--files` runs `test_files.gd`, and so on:

| Area | Tests |
|---|---|
| The whole interface | none: leave the test out to run `test_gopad.gd` |
| Projects and templates | `--start` `--projects` `--templates` `--restart` `--loading` `--export` `--exported_games` |
| Files, nodes and settings | `--files` `--settings` `--settings_all` |
| Blocks and code | `--blocks` `--scripts` `--script_colors` `--coding` `--predict` |
| Modeling and painting | `--model` `--make` `--paint` `--paint2` `--collide` |
| Node editors | `--animate` `--animation` `--animation2` `--frames` `--tiles` `--points` `--collision` |
| Running the game | `--console` `--mistake` `--device` |
| Touch | `--touch` `--fingers` `--fingers2` |
| Phones, with `--gopad-iphone` | `--iphone` `--iphone2` |
| Random input for 42 seconds | `"--monkey --seed=1"`: the same seed repeats the same input |

`--exported_games` downloads up to 260 MB of export templates the first time and keeps them in Godot's data folder.

`AT=100,100` sets where the window opens. To run up to three at once, give each a different `RUN=name`. A test that waits on the screen can fail on a busy computer, so run it again alone before you look for a bug.

`--inside` and `--stick` test Play the way the apps do it, and need Godot built with GoPad's patches:

```sh
sh app/tests/run_test.sh --gopad-window=100,100,1180,834 --gopad-inside --inside
sh app/tests/run_test.sh --gopad-window=100,100,1180,834 --gopad-inside --gopad-touch --stick
```

`--model` is written for the iPad's toolbar and has known failures on a simulated iPhone.

## Write a test

Extend a test that is close to what you need, give it a `##` comment with the option that runs it, and name it `test_<option>.gd`. `test_gopad.gd` has the helpers for tapping, dragging, waiting and checking.
