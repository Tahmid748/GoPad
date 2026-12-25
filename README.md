<p align="center">
  <img src="docs/images/banner.png" alt="GoPad Engine" width="720">
</p>

<p align="center">
  <b>Make games on your phone or tablet.</b><br>
  An open-source, touch-first game engine for Android, iPhone and iPad, built on <a href="https://godotengine.org">Godot</a> 4.8.
</p>

<p align="center">
  <a href="https://github.com/Tahmid748/GoPad/actions/workflows/checks.yml"><img src="https://github.com/Tahmid748/GoPad/actions/workflows/checks.yml/badge.svg" alt="Checks"></a>
  <a href="https://github.com/Tahmid748/GoPad/actions/workflows/ios.yml"><img src="https://github.com/Tahmid748/GoPad/actions/workflows/ios.yml/badge.svg" alt="iOS build"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-GPL--3.0-7b7598" alt="License: GPL-3.0"></a>
</p>

<p align="center">
  <a href="#install">Install</a> ·
  <a href="docs/manual.md">Manual</a> ·
  <a href="CONTRIBUTING.md">Contribute</a> ·
  <a href="docs/roadmap.md">Roadmap</a> ·
  <a href="CHANGELOG.md">Changelog</a>
</p>

![GoPad Engine on an iPad and an iPhone](docs/images/hero.webp)

> [!WARNING]
> GoPad Engine is pre-alpha. Expect bugs and missing features, and keep copies of projects you care about.

## Features

- **Blocks or code.** Snap blocks together or type GDScript. Both show the same file, so you can switch at any time.
- **3D modeling.** Pull, cut and paint shapes inside your level, then save them as objects to use again.
- **2D and 3D.** Touch editors for animation, sprite frames, tile maps, paths and collision shapes.
- **Play in place.** The game runs inside the app, with an on-screen stick and buttons.
- **Standard Godot projects.** Whatever you make also opens in Godot on a computer.

| Blocks | 2D | 3D modeling |
|---|---|---|
| ![Blocks editor](docs/images/blocks.webp) | ![2D level](docs/images/level_2d.webp) | ![Reshaping a crate](docs/images/reshape.webp) |

## Install

| | You need | How |
|---|---|---|
| **Android** | Android 7 or newer on 64-bit ARM, and a computer | [Build the APK](docs/building.md#android) with one command. There is no APK to download |
| **iPhone and iPad** | iOS or iPadOS 15 or newer, and a computer | Download `GoPad.ipa` from [Releases](https://github.com/Tahmid748/GoPad/releases) and [sideload it](docs/sideloading.md). If there is no release yet, [build it](docs/building.md#iphone-and-ipad) |

With a free Apple ID, a sideloaded app normally stops opening after 7 days, until you install it again.

GoPad Engine is free to build and sideload. A paid App Store version is planned for people who want easy installation and automatic updates. It will have the same features.

## Known limitations

- Exported games can't go on Google Play yet, which wants an AAB file. For the App Store, export an Xcode project and finish it on a Mac.
- Levels can't be changed while the game runs, and breakpoints don't work yet.
- C# isn't supported. Use blocks or GDScript.
- On iPhone and iPad, changing project closes the app. Tap its icon to open the other project.

The [roadmap](docs/roadmap.md) lists what comes next.

## Documentation

| | |
|---|---|
| [Manual](docs/manual.md) | Using the app |
| [Exporting](docs/exporting.md) | Making a game for phones, computers and the web |
| [Sideloading](docs/sideloading.md) | Installing apps on an iPhone or iPad without the App Store |
| [Building](docs/building.md) | Building the Android and iOS apps |
| [Architecture](docs/architecture.md) | How the code is organized, and where to add things |
| [Testing](docs/testing.md) | Trying changes on a computer and running the tests |

## Contributing

[CONTRIBUTING.md](CONTRIBUTING.md) explains how to report a bug, suggest a feature and set up the project. You don't need a device or an engine build: the interface runs in the normal Godot 4.8 editor, inside a simulated iPad or iPhone.

## License

GoPad Engine is licensed under [GPL-3.0](LICENSE). The parts that end up in your games are under [MIT](LICENSE-MIT), so your games are yours to license and sell. See [LICENSING.md](LICENSING.md).

GoPad Engine is not affiliated with or endorsed by the Godot Foundation.
