# Modeler

**Reshape** edits an object in the level, **Make** builds a new one from shapes, and **Paint** colors either.

## Reshape

1. Select an object and tap **Reshape**. The rest of the level dims and the camera moves in.
2. Pick **Faces**, **Edges** or **Points** at the top. Faces is the default.
3. Tap to select, tap again to deselect. Selecting several needs no modifier key.
4. Drag the arrow on the selection to move it. The bottom bar shows only the tools that fit the selection.
   Pushing a face in shortens the walls around it. To dig a hole, Shrink first, then push.
5. Tap **Done** to return to the level.

Camera and undo gestures stay as they are now: drag empty space to orbit, two fingers to pan and pinch, two- and three-finger tap to undo and redo. Dragging on the object without touching a handle also orbits, so a missed tap never damages the model.

| Selection | Tools |
|---|---|
| Face | Pull (extrude), Shrink (inset), Move, Turn, Resize, Mirror (one flat face), Color, Delete |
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

## How it works

**Shape data.** Points, plus faces as ordered lists of points, plus one material number per face. Quads and larger faces stay whole. Edges and neighbours are worked out from the faces when needed, which is simpler to keep correct than a stored half-edge structure. UVs are kept per face corner.

**Storage.** The shape data is saved as metadata (`gopad_model`, with a version number) on an ordinary `ArrayMesh`. Each material is one surface, with flat shading.

**Which objects can be reshaped.** Basic shapes (box, ball, cylinder, cone, ramp) get clean quad faces. Other meshes are converted by joining matching points and merging flat neighbouring triangles. Objects with several parts, such as the crate, ask you to tap the part. Vertex colors and smooth shading are not kept. Skinned or animated meshes are refused with a clear message, and so are objects with their own script, such as the player and slimes: their parts belong to the object's file, not the level.

**Shared shapes.** Copies in a level can share one mesh. Reshape makes the selected object's mesh its own first, so other copies never change by surprise.

**Undo.** Every finished drag or tap is one step in Godot's undo history, holding the mesh before and after. A cancelled drag leaves nothing behind.

**Running game.** Each finished change makes a new mesh, so `live_session.gd` sends it like any other property. The mesh stays embedded in the scene, not in a separate `.res`: live sync sends saved files by path, and the game could then show an old cached copy.

**Collision.** An object with one collision shape gets a new one with every change, as part of the same undo step. Things that stay put get their exact shape, holes included. Things that move get a simple one with dents filled in, because Godot needs that. Parts the old collision didn't cover, such as a tree's leaves, don't count.

**Saving and exporting.** Save as object writes a copy to `objects/`. Export writes a `.glb` to `exports/`, which Godot ignores.

| Script in `modeler/` | Contents |
|---|---|
| `editable_mesh.gd` | Shape data, checks, conversion from meshes and to `ArrayMesh` |
| `mesh_operations.gd` | Pull, shrink, move, delete, mirror and so on. No interface code |
| `knife_tool.gd` | Cuts along a line |
| `model_viewport.gd`, `model_toolbar.gd` | Touch, picking, handles and the bottom bar |
| `collision_builder.gd`, `mesh_export.gd`, `object_library.gd` | Collision, export, and saving as an object |

Every tool must keep a closed shape closed (except Delete), leave no zero-size faces, keep normals pointing outwards, and undo exactly. `test_shape.gd` checks this, also with random sequences of tools.

Shapes above 2,000 faces can feel slow, and GoPad Engine warns about it.

## Paint

Select an object, tap **Paint** and drag a finger over it. A finger beside it looks around; two fingers move and zoom.

**How it works.** Every flat patch of the surface gets its own place in one square picture (1024 px; 2048 px for very detailed or large objects), at the same scale everywhere. A round dab is then a plain circle in each patch it reaches, drawn with Godot's own image tools. Patches have a 3 px border that is painted too, so no lines show. A patch is painted only if it faces you and nothing of the same part is in front of the spot. Moves that take too long carry on in the next frame.

**Files.** The picture is a lossless `.res` in `res://textures/`, which desktop Godot opens without GoPad. Its pixels are written when the scene is saved. Every visit to Paint, and every save, starts a new picture, so copies, Ready-made objects and saved scenes never change by surprise. After saving, pictures GoPad made that nothing uses are deleted. Files you added yourself are never touched.

**Undo.** One stroke is one step and keeps only the changed pixels, compressed.

**Reshaping.** Pull stretches the paint at the edge down the new walls. The next visit to Paint gives them places of their own and moves the others without changing a pixel. **Color** in Reshape replaces the paint on those faces.

| Script in `modeler/paint/` | Contents |
|---|---|
| `paint_editor.gd`, `paint_toolbar.gd` | Touch, history and the bar |
| `paint_document.gd` | Layout of the picture, dabs, fills and stamps |
| `paint_brush.gd` | Colors and patterns |
| `paint_texture.gd` | Picture files, undo and cleaning up |

**Limits:** bumps and other extra textures on imported models are dropped, because they were laid out for the old picture. Objects with their own shader, animated shapes, and parts that belong to another file (player, slimes) can't be painted. If a small part is in front of a large flat face, paint can reach a little behind it.
