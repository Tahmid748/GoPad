# Contributing to GoPad Engine

Thank you for your interest. This page covers bug reports, feature ideas and code.

> [!IMPORTANT]
> Pull requests can't be merged yet. The [contributor agreement](CLA.md) is still a draft, and outside code is accepted only once it is final. Bug reports, ideas and testing on real devices help right now.

## Report a bug

Search the [existing issues](https://github.com/Tahmid748/GoPad/issues) first, then open a [bug report](https://github.com/Tahmid748/GoPad/issues/new?template=bug_report.yml). Steps that reproduce the bug matter most. Report security problems [privately](SECURITY.md).

## Suggest a feature

Open a [feature request](https://github.com/Tahmid748/GoPad/issues/new?template=feature_request.yml) and describe the problem before the solution. Features that work in every Godot project fit better in [Godot itself](https://github.com/godotengine/godot-proposals).

## Set up the project

You need [Godot 4.8](https://godotengine.org/download) (the standard version, not .NET) and Git. No engine build is needed.

```sh
git clone https://github.com/Tahmid748/GoPad.git
cd GoPad
godot --editor --path app -- --gopad-ipad --gopad-projects
```

This opens GoPad Engine in a simulated iPad. Use `--gopad-iphone` for an iPhone. If Godot isn't on your `PATH`, write the path of its executable instead of `godot`.

Then read:

- [Architecture](docs/architecture.md): where everything is, and how to add a block or a node editor
- [Testing](docs/testing.md): the simulator's controls and the tests
- [Building](docs/building.md): the Android and iOS apps, needed only for changes in `platform/`

## Where to start

| Change | Difficulty | Where |
|---|---|---|
| Add a block | Easy | One line in [`block_library.gd`](app/addons/gopad/script/blocks/block_library.gd) |
| Add a device to the simulator | Easy | One line in [`devices.json`](app/addons/gopad/simulator/devices.json) |
| Improve a node's description or its settings | Easy | [`node_descriptions.gd`](app/addons/gopad/scene/node_descriptions.gd), [`property_catalog.gd`](app/addons/gopad/inspector/property_catalog.gd) |
| Add an editor for a kind of node | Medium | Extend [`node_editor.gd`](app/addons/gopad/scene/editors/node_editor.gd) |
| Add a modeling tool | Hard | [`mesh_operations.gd`](app/addons/gopad/modeler/mesh_operations.gd) |

For anything larger, open an issue first, so nobody works on something that can't be merged.

## Code style

GDScript follows Godot's [style guide](https://docs.godotengine.org/en/stable/tutorials/scripting/gdscript/gdscript_styleguide.html), formatted by `gdformat` with lines of up to 100 characters. Python follows `ruff`. [pre-commit](https://pre-commit.com) runs both, and the same checks run on every pull request:

```sh
pipx install pre-commit
pre-commit install
```

- Start each script with a `##` comment that says what it is for.
- Comment on why, not on what the next line does.
- Interface text is short and in plain words. The app is also for people who have never used an engine.
- Every edit goes through the shell's undo functions, so that it can be undone.
- Change the engine patches only for what GDScript can't do.

## Pull requests

- Keep each one to a single topic, on its own branch.
- Write commit titles in the imperative and under 72 characters, like `Add a wait block`.
- Run the [tests](docs/testing.md) for what you changed. Add one for a bug you fixed.
- Include a screenshot or a video if the interface changed.
- Test on a real device if you can, and say which one.
- Say so if you used AI tools, and for what. You are responsible for every line, and need to be able to explain it.

## Licenses

- Name the source and license of any third-party code, art or sound.
- Don't copy code under the GPL or another copyleft license from other projects, including Blender. It could not go into the App Store version.
- [LICENSING.md](LICENSING.md) lists which license covers what.

By taking part, you agree to the [code of conduct](CODE_OF_CONDUCT.md).
