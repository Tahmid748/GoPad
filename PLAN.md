# GoPad plan

A touch-first Godot editor for iPad, then iPhone, with a built-in 3D modeller.

Written 2026-12-23. Source findings come from the local 4.7.2 checkout; re-check them after moving to 4.8.

## 1. Where things stand

**Competition**

| App | What it does | Gap we can use |
|---|---|---|
| Xogot | Native Apple UI over the Godot editor, iPad and iPhone. Closed source. Free tier plus paid unlock | No modelling tool found in its public material (not tested hands-on) |
| GoDoEditor | Stock Godot editor on iPad/iPhone. Free with in-app purchases, no public source found. v1.1: landscape only, Compatibility renderer, no export, no step debugging | Desktop UI, limited features |
| [Podot](https://github.com/GzeroOnit/Podot) | Public patches that build the Godot 4.7.2 editor for iPad on GitHub's Macs, to sideload. Its author reports it running on a real iPad; playing a game there is not confirmed yet | Early and stock Godot UI. It shows no license, so learn from it but do not copy its code without permission |

They prove the port is possible and that Apple has approved apps like this. A plain port is not enough to stand out. GoPad's reason to exist is **model, build and play a 3D game on one iPad, by touch and Pencil, in an open-source app**.

**What Godot already gives us**

- iOS platform code, with a Metal driver and Pencil pressure and tilt input.
- Touch settings made for the Android editor: long press as right click, pan and scale gestures, larger gizmo handles, touch action panel.
- An Android editor whose `ANDROID_ENABLED` branches show most places that need an iOS equivalent.
- The Manifold library, already used for CSG and reusable for modelling booleans.

**What blocks an iOS editor**

| Blocker | Evidence | Answer |
|---|---|---|
| Play, project open and restart all start a new process | `create_instance` in `editor_run.cpp`, `project_manager.cpp`, `project_list.cpp`, `main.cpp`. On iOS this falls through to `fork()`, which the sandbox denies | Section 3 |
| Embedded library mode is not enabled for iOS | `"library"` is listed only for Linux, macOS and Windows | Add it if the chosen run design needs it |
| No iOS branches in the editor | Only one Apple embedded check exists in `editor/` | Port the Android branches one by one |
| Files live outside the sandbox | Editor assumes free filesystem access | App Documents folder first, then Files picker with security-scoped bookmarks |
| No downloaded native code | Apple platform rule | No C# and no third-party GDExtension binaries on device. GDScript is unaffected |
| External tools | Blender, FBX2glTF, `ssh`, `codesign` are run as programs | Hide them. glTF and the built-in FBX importer remain |

## 2. Ground rules

- **Open source, sold for convenience:** the public repository is GPL-3.0 and free to build and sideload. The App Store version is paid and offers easy installation and automatic updates, not extra features.
- **MIT where it matters:** parts that end up in people's games are MIT, and so are edits to Godot's own files, so fixes can be offered upstream. See `LICENSING.md`.
- **Contributions:** outside code is merged only under the contributor agreement (`CLA.md`), so the App Store version stays possible. The draft needs a lawyer's review first.
- **Dependencies:** permissive licences only (MIT, BSD, Apache, zlib). Other people's GPL code conflicts with App Store terms, so no code copied from Blender.
- **Signing keys and certificates never go in the repository.**
- **Base:** fork `4.8-stable` when the sideload test starts. Until then, a plugin on stock Godot 4.8. Move to new stable releases only, between phases.
- **Keep the fork small:** new code goes in `modules/gopad_*` and `platform/ios`. Core edits stay minimal and marked, so upgrades stay cheap.
- **UI:** keep Godot's own UI toolkit and reshape it. A SwiftUI rewrite would double the work and could not be tested on Windows. Use native iOS parts only where they clearly win: file picker, share sheet, keyboard bar, Pencil.
- **Projects stay standard Godot projects.** Anything made in GoPad must open in desktop Godot.
- **Windows first where possible:** touch layouts and the modeller are developed and tested in a Windows build with simulated touch. Device time goes to iOS-only work.

### Hardware and accounts

- **No Mac needed to start.** The interface is built and tested on the Windows PC. GitHub's macOS runners (free for public repositories) compile the iOS app, which is then sideloaded from the PC with a tool such as Sideloadly or AltStore.
- **Free Apple ID limits:** sideloaded apps normally expire after 7 days, and the number of app IDs is limited.
- **A real iPad: required** from Phase 2.
- **A Mac, borrowed or rented:** may be needed to track down difficult iPad crashes.
- **Apple Developer Program:** needed for TestFlight and the App Store.

## 3. The key decision: how Play works

This is the largest technical risk. It is settled in Phase 3, after the interface has been tested on the iPad. The interface does not depend on which option wins.

| Option | Pros | Cons |
|---|---|---|
| **A. Bundled app extension** (iOS 26+): game runs in its own process, shown inside the editor through `EXHostViewController` | Game crash does not kill the editor. Matches how Godot already works. Live debugger possible | New API. Memory limit, GPU access, input and audio in the extension are unproven. Sets iPadOS 26 as minimum |
| **B. Swap:** save, shut the editor down, run the game in the same process, then restart the editor | Works on older iPadOS. Simple idea | No live debugging beside the game. Slow return. A crash closes the app. Godot may not restart cleanly after `Main::cleanup()` |
| **C. Several engines in one process**, as Xogot does | Best integration | Xogot had to virtualise every Godot global. Very large, painful to keep updated |

**Recommendation:** prototype A first and B as the fallback. Avoid C.

**A passes if**, on a real iPad and after sideloading, the extension renders a 3D scene with Metal, receives multi-touch, plays audio, connects to the editor's debugger, and has enough memory for a mid-size 3D project.

## 4. Phases

Order: **interface, then sideload test, then mechanics, then modeller.** Do not start a phase until the previous exit check passes.

### Phase 1: Interface, on Windows (in progress)
Built as a plugin inside Godot 4.8 (`app/addons/gopad`), so no engine build is needed yet. The same code goes into the iPad app later.

- **Main screen:** only the scene, a top drop-down, Undo, Play and Add. Everything not needed all the time lives in the drop-down: 3D/2D/Make switch, New scene, Files, Scripts, Save.
- **Nodes:** tucked off the left edge. A button there slides the list in and out. Tapping a node opens its settings, and nodes with a script have a button for it. Add node offers every kind of node, common ones first.
- **Files:** folders and pictures of what is inside. New makes a folder, scene or script. Files can be renamed, moved in groups, copied and deleted, and links between them keep working.
- **Moving:** drag an object to move it. Handles on the selected object lift it, move it sideways, turn it and resize it. No separate tools.
- **2D:** its own view with a dimmed 3D backdrop.
- **Gestures:** drag empty space to orbit, two fingers to pan and pinch, two- and three-finger tap to undo and redo, touch and hold to add.
- **Script:** while typing, only the code and keyboard show. The other tools return when the keyboard closes.
- **Blocks:** scripts can also be built by snapping blocks together. Blocks and Code are two views of the same GDScript file, so nothing is lost by switching.
- **Make:** a place of its own to build a 3D object from shapes, reshape and paint it, and save it to Ready-made.
- **Node editors:** animation, sprite frames, tiles, paths and collision shapes each have a touch editor. Every other node has a plain-word settings page.
- **Play:** the game runs embedded in the same screen. The drop-down switches to 3D or 2D, which pauses the game, and edits reach it live. Going back to Game resumes it. (Windows only for now: on iPad this depends on section 3.)
- **iPad Mode:** `GoPad iPad Mode.exe` shows GoPad inside a chosen iPad model on the PC, with touch and an on-screen keyboard. See `README.md`.
- **Projects:** a full-screen page of pictures. Make a project from a starter, open, rename, copy or delete one, or bring in a normal Godot project. Changing project restarts the editor behind an "Opening" screen.
- **Exit:** you can use every main screen in iPad Mode, and you approve the design.

### Phase 2: Sideload test on the iPad
- First, compile a tiny app on GitHub and sideload it from the PC, to prove the route works.
- Compile the GoPad editor for iOS and fix only what stops it opening.
- Bundle a sample project. Play and changing project are switched off in this build: iOS does not let an app start a second program. GoPad already says so when you tap them.
- Check on the iPad: touch, multi-finger gestures, Pencil, text size, reach, rotation, keyboard and speed.
- Fix the design from what we learn, then repeat.
- **Exit:** the interface feels right on a real iPad.

### Phase 3: Core mechanics
- Prototype Play options A and B, choose one and finish it.
- Projects: switching, import from Files, ZIP import and export.
- Autosave and recovery, hardware keyboard, trackpad, Split View, memory limits.
- **Exit:** build and play a small 3D game entirely on the iPad with no lost work.

### Phase 4: Modeller v1
Detailed in section 5.
- **Exit:** model, colour and place a low-poly prop in a running game, without leaving the app.

### Phase 5: iPad release
- TestFlight, crash reporting with consent, performance pass, onboarding, sample projects.
- App Store submission.
- **Exit:** GoPad is live on iPad.

### Phase 6: iPhone
- Same four modes, with panels that slide up from the bottom one at a time. Portrait for scripting, landscape for building.
- Focus on quick edits, playtesting and simple modelling, not full parity with iPad.
- **Exit:** open an iPad project on iPhone, change it, play it, and send it back intact.

## 5. Modeller

**Version 1 is built** as **Reshape**: pick an object, tap Reshape, then tap faces, edges or points and drag. It is written in GDScript inside the plugin, with C++ kept as an option if an iPad needs the speed. Design, tests and limits are in [MODELLER.md](MODELLER.md).

| Version | Tools |
|---|---|
| v1 (done) | Pull, shrink, move, turn, resize, delete, color, snapping, mirror, matching collision, Save as object, glTF export |
| v2 | Bevel, loop cut, knife, merge, booleans through Manifold, automatic UVs, smooth shading |
| v3 | Pencil sculpting, texture painting, subdivision |
| Later | UV editor, simple rigging and animation |

## 6. Risks

| Risk | Response |
|---|---|
| Neither Play option works well | Accepted: this is found in Phase 3, after the interface is built. The interface work still carries over |
| Sideloading breaks or limits the app extension | Test with a tiny app at the start of Phase 3 |
| App Store rejection under rule 2.5.2 (running code) | Keep all project code visible and editable. Do not sell or host runnable content. A similar coding app reported rejections in 2026, so write clear review notes |
| Users expect to publish from the iPad | Signing an iOS build needs Apple's tools. Ship project ZIP first, investigate Web and PCK export next, consider a cloud build service later |
| Out-of-memory crashes | Test on the oldest supported iPad from Phase 2 |
| Upstream drift | Small fork, stable releases only |
| Scope | iPhone and modeller v2 stay out until the iPad release ships |
| Naming and licence | Include Godot's MIT notice, state GoPad is unofficial, and check the name is free before branding. Get legal advice on the contributor agreement and on copyright in AI-written code before selling |

## 7. Next steps

1. Try GoPad in iPad Mode and adjust the design.
2. Fork Godot 4.8, include the plugin, and move to the sideload test.

## Sources

- [Xogot on the App Store](https://apps.apple.com/us/app/xogot-godot-for-ipad-iphone/id6469385251)
- [Godot showcase: Xogot](https://godotengine.org/article/godot-showcase-xogot/)
- [GoDoEditor on the App Store](https://apps.apple.com/app/id6830226065)
- [Godot 4.8: Compiling for iOS](https://docs.godotengine.org/en/4.8/engine_details/development/compiling/compiling_for_ios.html)
- [Apple: ExtensionFoundation](https://developer.apple.com/documentation/extensionfoundation)
- [Apple: EXHostViewController](https://developer.apple.com/documentation/extensionkit/exhostviewcontroller)
- [Apple forum: apps can host only their own extensions on iOS 26](https://developer.apple.com/forums/thread/802846)
- [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/)
- [Apple forum: 2.5.2 rejection of a coding app](https://developer.apple.com/forums/thread/835555)
- [GitHub Actions billing](https://docs.github.com/en/billing/managing-billing-for-github-actions/about-billing-for-github-actions)
