# GoPad modeller plan

Reshape any object right inside your level: tap a face, then pull, shrink, cut or colour it.

This expands section 5 of `PLAN.md`. Work happens on the `3d-modelling` branch while `main` carries on with the rest of GoPad.

## 1. What changes from PLAN.md

| PLAN.md says | Now | Why |
|---|---|---|
| Start in Phase 4 | Start now, on its own branch | Runs alongside the interface work |
| C++ module from the start | GDScript inside the plugin first, C++ only if it proves too slow | The plugin runs on stock Godot, so there is no engine build to wait for |
| `EditableMesh` resource | Plain data stored on the mesh itself | Projects open in desktop Godot with no GoPad script |
| Automatic collision in v2 | Simple version in v1 | Otherwise a reshaped object still collides like its old shape |

Section 5 of `PLAN.md` gets updated when this branch merges, to avoid clashing with edits on `main`.

## 2. How it feels to use

1. Select an object and tap **Reshape**. The rest of the level dims and the camera moves in.
2. Pick **Faces**, **Edges** or **Points** at the top. Faces is the default.
3. Tap to select, tap again to deselect. Selecting several needs no modifier key.
4. Drag the arrow on the selection to move it. The bottom bar shows only the tools that fit the selection.
   Pushing a face in shortens the walls around it. To dig a hole, Shrink first, then push.
5. Tap **Done** to return to the level.

Camera and undo gestures stay as they are now: drag empty space to orbit, two fingers to pan and pinch, two- and three-finger tap to undo and redo. Dragging on the object without touching a handle also orbits, so a missed tap never damages the model.

| Selection | Tools in v1 |
|---|---|
| Face | Pull (extrude), Shrink (inset), Move, Turn, Resize, Mirror (one flat face), Colour, Delete |
| Edge | Pull (extrude), Move, Turn, Resize, Delete |
| Point | Move, Turn, Resize, Delete |
| Nothing | Snap on/off, Export, Save as object |

Deleting a face leaves a hole. Deleting an edge or point closes the gap with one face. Mirror doubles the shape through the face you picked.

Snapping starts on, at 0.1 m (finer for Shrink and for small objects), with a live measurement beside the finger.

**Pulling edges:** pick one or more edges and use **Pull** to grow a new face out of each. The new edge stays picked, so you can pull again to go on. The new wall is thin but shows from both sides. To make it thick, pick one side in **Faces** and pull that. Deleting its free edge takes the wall away.

### Cuts

Cuts give you more points to work with.

- **Swipe:** tap **Cut**, then swipe across the shape. It cuts all the way around. Pick faces first to cut only those. With Snap on, the cut lines up with the shape and the grid. Starting well away from the shape still looks around.
- **From an edge:** pick one and tap **Cut** to cut around from its middle, or **Add point** for a single point. With several edges, their middles are joined.
- **Between points:** pick two on the same face and tap **Cut**.
- **Draw your own:** tap **Cut**, then **Draw**. Tap point by point, or draw freehand. The line may bend and go over edges. Tap **Cut** when it is done, and it runs on to the nearest edge by itself. To cut out an outline, come back to the first point: a new face appears there, ready to pull out or push in. **Take back** removes the last point. Swipe beside the shape, or use two fingers, to move the view while drawing.

The new points are picked for you, ready to move. Deleting a cut's edges takes the cut out again.

### Connecting faces

Pick two faces that do not touch and tap **Connect**. It opens both and joins them with walls: a bridge between two parts, or a tunnel through the shape. For a tunnel, **Shrink** both faces first so walls remain. Flat neighbours, such as the two halves of a cut, become one face again.

Reshape and Make have their own soft light, so no side is dark and the light stays the same from every angle.

## 3. How it works

**Shape data.** Points, plus faces as ordered lists of points, plus one material number per face. Quads and larger faces stay whole. Edges and neighbours are worked out from the faces when needed, which is simpler to keep correct than a stored half-edge structure. UVs are kept per face corner, ready for v2.

**Storage.** The shape data is saved as metadata (`gopad_model`, with a version number) on an ordinary `ArrayMesh`. Each material is one surface, with flat shading.

**Which objects can be reshaped.** Basic shapes (box, ball, cylinder, cone, ramp) get clean quad faces. Other meshes are converted by joining matching points and merging flat neighbouring triangles. Objects with several parts, such as the crate, ask you to tap the part. Vertex colours and smooth shading are not kept. Skinned or animated meshes are refused with a clear message, and so are objects with their own script, such as the player and slimes: their parts belong to the object's file, not the level.

**Shared shapes.** Copies in a level can share one mesh. Reshape makes the selected object's mesh its own first, so other copies never change by surprise.

**Undo.** Every finished drag or tap is one step in Godot's undo history, holding the mesh before and after. A cancelled drag leaves nothing behind.

**Running game.** Each finished change makes a new mesh, so `live.gd` sends it like any other property. The mesh stays embedded in the scene, not in a separate `.res`: live sync sends saved files by path, and the game could then show an old cached copy.

**Collision.** An object with one collision shape gets a new one with every change, as part of the same undo step. Things that stay put get their exact shape, holes included. Things that move get a simple one with dents filled in, because Godot needs that. Parts the old collision didn't cover, such as a tree's leaves, don't count.

**Saving and exporting.** Save as object writes a copy to `objects/`. Export writes a `.glb` to `exports/`, which Godot ignores.

### Files

All new code sits in `app/addons/gopad/model/`, to keep merges with `main` easy.

| File | Job |
|---|---|
| `shape.gd` | Shape data, checks, conversion from meshes, baking to `ArrayMesh` |
| `ops.gd` | Pull, shrink, move, delete, mirror and so on. No interface code |
| `model_view.gd` | Touch, picking, handles and highlights, built on `view3d.gd` |
| `model_bar.gd` | Bottom bar and quick colours. **Any color** opens the same full picker as Settings |
| `share.gd` | Collision, Save as object, Export |
| `tools/test_shape.gd`, `tools/test_model.gd` | Headless tests, touch tests |

Changes to existing files are limited to a **Reshape** button and view switching in `shell.gd`.

## 4. Build order

Each step ends with something that works and is tested.

| Step | Build | Done when |
|---|---|---|
| **1. Shape core** (done) | `shape.gd`: data, checks, basic shapes, conversion, baking, save and load | Every sample object converts and bakes to the same size; saving and reloading gives identical data |
| **2. First pull** (done) | Reshape mode, face selection, Pull, Move, undo, Done | You can build a stepped, blocky shape in iPad Mode. A pointed roof needs step 4 |
| **3. Full face tools** (done) | Shrink, Turn, Resize, Delete, Colour, snapping | You can model and colour a chair |
| **4. Edges and points** (done) | Selection with finger-sized targets, and their tools | You can shape a roof ridge or a rock |
| **5. Finish** (done) | Mirror, collision, glTF export, **Save as object** (adds it to the Add menu) | The exit check below passes |

**Exit check:** in iPad Mode, model, colour and place a low-poly prop while the game runs, walk into it, then open the project in desktop Godot without GoPad and see the same result.

Passed on the PC on 2026-12-23, as separate automated checks: reshaping in iPad Mode while the game runs, a player walking into a reshaped object, and the saved level opened without GoPad. **Not checked:** a real iPad, and a person trying it.

## 5. Tests

- **Every tool:** a closed shape stays closed (except after Delete), no zero-size faces, normals point outwards, and undo restores the exact data.
- **Random runs:** hundreds of random tool sequences with a fixed seed, checked after each step.
- **Touch:** simulated taps and drags through the existing `run_test.sh`, in a window and in iPad Mode.
- **Speed:** a 2,000-face shape should update within 16 ms during a drag on the PC. If it can't, bake only the changed faces, then consider moving `shape.gd` and `ops.gd` to C++. The real limit is set on an iPad.

Run the shape tests without a window: `Godot --headless --path app --script res://tests/test_shape.gd`

Run the touch tests by adding `--model` to any `run_test.sh` command in `DEVELOPING.md`. Tests play no sound. `RUN=3d` in front keeps a run apart from another one going on at the same time.

**Known:** after a test that plays the game, Godot prints `data.tree is null` as it quits. It comes from the engine, nothing fails, and the cause is not found.

**Speed on the PC:** a 2,000-face ball converts in about 90 ms, and one update while dragging adds up to about 26 ms, so the 16 ms goal is met only up to roughly 1,200 faces. Above 2,000, GoPad warns that reshaping may feel slow. Measure on an iPad before deciding on C++.

## 6. Already checked in Godot 4.8

| Question | Result |
|---|---|
| Does metadata on an `ArrayMesh` survive saving inside a scene? | Yes |
| Does glTF export work from a script? | Yes, a two-material mesh exported as `.glb` without errors |
| Can Godot split an L-shaped face into triangles? | Yes, with `Geometry2D.triangulate_polygon` |
| Is GDScript fast enough to build the mesh? | Promising: about 6 ms for 12,000 corners (2,000 quads) on the PC. Splitting and normals were not included |

## 7. Risks

| Risk | Response |
|---|---|
| Fingers are too big for edges and points | Faces first; pick the nearest target within a finger's width; test on the iPad in Phase 2 |
| Conversion makes messy shapes from imported models | v1 promises clean results for basic shapes and simple low-poly meshes only; warn above 2,000 faces |
| GDScript is too slow on an iPad | `shape.gd` and `ops.gd` contain no interface code, so they can move to C++ alone |
| Branches drift apart | Merge `main` into `3d-modelling` after every step |
| Scope grows | Nothing from v2 starts before the v1 exit check passes |

## 8. Later

- **v2:** bevel, loop cut, knife, merge, booleans (Manifold, already in Godot), automatic UVs, smooth shading, exact collision.
- **v3:** Pencil sculpting, subdivision.

## 9. Painting

Select an object, tap **Paint**, drag a finger over it. A finger beside it looks around, also from below; two fingers move and zoom. Colors, eraser, fill, pick, patterns, pictures and sharp pixels sit in the bar.

**How it works.** Every flat patch of the surface gets its own place in one square picture (1024 px; 2048 px for very detailed or large objects), at the same scale everywhere. A round dab is then a plain circle in each patch it reaches, drawn with Godot's own image tools. Patches have a 3 px border that is painted too, so no lines show. A patch is painted only if it faces you and nothing of the same part is in front of the spot. Moves that take too long carry on in the next frame.

**Files.** The picture is a lossless `.res` in `res://textures/`, which desktop Godot opens without GoPad. Its pixels are written when the scene is saved. Every visit to Paint, and every save, starts a new picture, so copies, Ready-made objects and saved scenes never change by surprise. After saving, pictures GoPad made that nothing uses are deleted. Files you added yourself are never touched.

**Undo.** One stroke is one step and keeps only the changed pixels, compressed.

**Reshaping.** Pull stretches the paint at the edge down the new walls. The next visit to Paint gives them places of their own and moves the others without changing a pixel. **Color** in Reshape replaces the paint on those faces.

| File | Job |
|---|---|
| `paint.gd`, `paint_bar.gd` | Fingers, history, the bar |
| `paint_doc.gd` | Places in the picture, dabs, fills, stamps |
| `paint_tips.gd` | Round stamps and patterns |
| `paint_sheet.gd` | Picture files, undo, clearing away |

**Tests:** `res://tests/test_unwrap.gd` without a window, `--paint` and `--paint2` with `run_test.sh`.

**Limits:** bumps and other extra textures on imported models are dropped, because they were laid out for the old picture. Objects with their own shader, animated shapes, and parts that belong to another file (player, slimes) can't be painted. If a small part is in front of a large flat face, paint can reach a little behind it.
