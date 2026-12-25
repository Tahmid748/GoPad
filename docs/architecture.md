# Architecture

GoPad Engine is the Godot editor with a different interface. Godot still loads scenes, runs scripts, imports files and keeps the undo history. The interface is an addon that covers Godot's own and works on the same open scene.

```mermaid
flowchart TB
    subgraph app [Android or iOS app]
        start[First screen and files<br>platform/]
        subgraph godot [Godot 4.8 with engine.patch]
            editor[Godot editor<br>scenes, undo, import]
            addon[GoPad addon<br>app/addons/gopad]
            game[Running game]
        end
    end
    start --> godot
    addon -- edits through undo --> editor
    addon -- starts and updates --> game
```

## Repository

| Folder | Contents |
|---|---|
| `app/` | A Godot project: the addon, the ready-made objects and the templates |
| `app/addons/gopad/` | The interface: everything you see and touch |
| `app/objects/`, `app/scripts/`, `app/templates/` | Objects, scripts and levels that are copied into new projects |
| `app/tests/` | Tests. See [Testing](testing.md) |
| `app/tools/` | `build_templates.gd` generates the template levels |
| `platform/ios/` | `engine.patch`, with the changes to Godot that both apps share, and the iOS app |
| `platform/android/` | `engine.patch`, applied after the one above, and the Android app |
| `platform/common/` | Scripts used by both builds |
| `art/` | Sources of the alligator, the props, the pictures, the sounds and the icon |
| `docs/` | This documentation |

## The addon

`plugin.gd` starts `editor_shell.gd`, the main screen. The shell owns the top drop-down, the bottom bar, the selection and undo, and opens everything else.

| Folder | Contents |
|---|---|
| `scene/` | 3D and 2D viewports, gizmos, and the list of nodes to add |
| `scene/editors/` | Editors for one kind of node: frames, tiles, points, collision shapes |
| `animation/` | The animation timeline |
| `inspector/` | Settings of the selected node |
| `script/` | Script editor, suggestions and, in `blocks/`, the block editor |
| `modeler/` | Reshape and Make and, in `paint/`, Paint. See [Modeler](modeler.md) |
| `run/` | Playing the game, and the two helpers that run inside it |
| `debugger/` | Console, error report, breakpoints and live changes |
| `export/` | Export page and its settings, Godot's exporters and templates, signing, project ZIPs, and handing files to the device |
| `project_manager/` | Projects screen and project settings |
| `file_system/` | File browser, and file operations that keep references intact |
| `gui/` | Theme and shared widgets |
| `simulator/` | The simulated iPad and iPhone |

Each script starts with a comment that says what it does.

## How things work

**Changing the scene.** Every edit goes through `shell.set_prop()`, `shell.commit()` or `shell.ur()`. They use Godot's undo history, and also update the running game. A change made any other way can't be undone.

**Blocks.** A script is always a `.gd` file. `block_parser.gd` turns it into blocks and back, and must return the same text for a script nobody edited. Code it doesn't recognize becomes a gray block that keeps its text.

**Playing.** On a computer, the game is a second process embedded in the window, as in Godot's Game workspace. Android and iOS apps can't rely on that, so `in_process_player.gd` runs the game inside the editor's process. `engine.patch` makes this possible.

**Projects.** Each project contains its own copy of the addon, updated when GoPad Engine opens it. Godot opens one project per run, so changing project restarts the editor. On iOS the app has to close.

**Layout.** Sizes are in points, multiplied by `UI.scale`. The shell sets `UI.phone` and `UI.wide` from the space it has.

## Add something

**A block:** add a line to the list in `script/blocks/block_library.gd`. The same line shows it in the tray and recognizes it in scripts. `test_blocks.gd` checks that it survives the round trip.

**A node editor:** extend `scene/editors/node_editor.gd`, or `docked_editor.gd` for a panel at the bottom, and list it in `scene/editors/node_editor_registry.gd`.

**A setting:** add a row to `inspector/property_catalog.gd`. The comment at its top explains the format.

**A ready-made object:** put its scene in `app/objects/`. It shows up in **Add > Ready-made**.

## Engine patches

The patches stay small, so that moving to a new Godot version stays easy. Change the engine only for what GDScript can't do. To edit a patch, build once, change the code in Godot's folder, and save the result with `git diff`.
