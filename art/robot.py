"""Makes GoPad Engine's robot: blender --background --python art/robot.py -- [preview folder]
Writes art/robot.blend, art/robot.glb (app/tools/make_templates.gd turns it into app/objects/robot.tscn) and the pictures for 2D games in app/objects/pictures/robot_2d.png."""

import math
import os
import sys

import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "app", "objects", "pictures")
SHOW = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else ""
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.fps = 30


# ---- Colors ----
def paint(name, hexa, rough=0.45, glow=0.0):
    c = [int(hexa[i : i + 2], 16) / 255 for i in (0, 2, 4)]
    c = [x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c] + [1]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = c
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = 0
    if glow:
        b.inputs["Emission Color"].default_value = c
        b.inputs["Emission Strength"].default_value = glow
    m.diffuse_color = c
    return m


WHITE, BLUE, NAVY, LIME = (
    paint("White", "f1f4ff"),
    paint("Blue", "3f5be0"),
    paint("Screen", "131a33", 0.25),
    paint("Lime", "b9f04c", 0.5, 0.3),
)

# ---- Parts. Each follows one bone ----
parts = []


def done(o, mat, bone, bevel=0.0, seg=3):
    bpy.context.view_layer.objects.active = o
    o.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    if bevel:
        m = o.modifiers.new("b", "BEVEL")
        m.width = bevel
        m.segments = seg
        m.limit_method = "ANGLE"
        bpy.ops.object.modifier_apply(modifier="b")
    o.data.materials.clear()
    o.data.materials.append(mat)
    for p in o.data.polygons:
        p.use_smooth = True
    m = o.modifiers.new("n", "WEIGHTED_NORMAL")
    m.keep_sharp = True
    bpy.ops.object.modifier_apply(modifier="n")
    g = o.vertex_groups.new(name=bone)
    g.add(range(len(o.data.vertices)), 1, "REPLACE")
    o.select_set(False)
    parts.append(o)


def box(at, size, mat, bone, bevel=0.05, seg=3, turn=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1, location=at, rotation=[math.radians(a) for a in turn])
    o = bpy.context.object
    o.scale = size
    done(o, mat, bone, bevel, seg)


def tube(at, r, h, mat, bone, turn=(0, 0, 0), bevel=0.012, n=20):
    bpy.ops.mesh.primitive_cylinder_add(
        vertices=n, radius=r, depth=h, location=at, rotation=[math.radians(a) for a in turn]
    )
    done(bpy.context.object, mat, bone, bevel, 2)


def ball(at, r, mat, bone, squash=(1, 1, 1)):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=18, ring_count=10, radius=r, location=at)
    o = bpy.context.object
    o.scale = squash
    done(o, mat, bone)


def ring(at, r, thick, mat, bone, turn=(90, 0, 0), squash=(1, 1, 1)):
    bpy.ops.mesh.primitive_torus_add(
        major_segments=24,
        minor_segments=8,
        major_radius=r,
        minor_radius=thick,
        location=at,
        rotation=[math.radians(a) for a in turn],
    )
    bpy.context.object.scale = squash
    done(bpy.context.object, mat, bone)


box((0, 0, 0.53), (0.44, 0.34, 0.40), WHITE, "Body", 0.11, 4)
box((0, 0, 0.36), (0.36, 0.28, 0.12), BLUE, "Body", 0.05)
ring((0, -0.172, 0.56), 0.078, 0.014, BLUE, "Body")
tube((0, -0.172, 0.56), 0.045, 0.02, LIME, "Body", (90, 0, 0), 0.006)
tube((0, 0, 0.76), 0.075, 0.10, BLUE, "Body")
box((0, 0, 1.03), (0.70, 0.52, 0.50), WHITE, "Head", 0.15, 5)
box((0, -0.235, 1.03), (0.56, 0.08, 0.36), NAVY, "Head", 0.035, 4)
for s in (-1, 1):
    side = "L" if s > 0 else "R"
    tube((s * 0.365, 0, 1.03), 0.10, 0.07, BLUE, "Head", (0, 90, 0), 0.02)
    tube((s * 0.405, 0, 1.03), 0.05, 0.03, LIME, "Head", (0, 90, 0), 0.008)
    box((s * 0.125, -0.279, 1.06), (0.082, 0.02, 0.13), LIME, "Eyes", 0.0095, 3)
    # arms
    ball((s * 0.265, 0, 0.66), 0.068, BLUE, "Arm" + side)
    tube((s * 0.275, 0, 0.57), 0.042, 0.16, WHITE, "Arm" + side)
    ball((s * 0.275, 0, 0.485), 0.046, BLUE, "Hand" + side)
    box((s * 0.275, -0.01, 0.41), (0.105, 0.115, 0.13), WHITE, "Hand" + side, 0.04)
    box((s * 0.275, -0.018, 0.335), (0.05, 0.056, 0.10), WHITE, "Hand" + side, 0.02)
    box((s * 0.275 - s * 0.058, -0.03, 0.42), (0.04, 0.05, 0.075), WHITE, "Hand" + side, 0.016)
    # legs
    tube((s * 0.115, 0, 0.245), 0.058, 0.18, NAVY, "Leg" + side)
    box((s * 0.115, -0.035, 0.075), (0.18, 0.27, 0.15), BLUE, "Foot" + side, 0.055)
    box((s * 0.115, -0.035, 0.018), (0.185, 0.275, 0.036), LIME, "Foot" + side, 0.012, 2)
# a smile
for i in range(7):
    a = math.radians(-150 + i * 20)
    ball(
        (math.cos(a) * 0.075, -0.277, 0.985 + math.sin(a) * 0.05), 0.0125, LIME, "Head", (1, 0.7, 1)
    )
tube((0, 0, 1.32), 0.016, 0.13, BLUE, "Antenna", bevel=0, n=10)
ball((0, 0, 1.40), 0.052, LIME, "Antenna")

for o in parts:
    o.select_set(True)
bpy.context.view_layer.objects.active = parts[0]
bpy.ops.object.join()
robot = bpy.context.object
robot.name = "Robot"
robot.data.name = "Robot"

# ---- Bones. All stand upright, so X tips forward and back, Z tips sideways and Y turns ----
data = bpy.data.armatures.new("Bones")
rig = bpy.data.objects.new("Bones", data)
scene.collection.objects.link(rig)
bpy.context.view_layer.objects.active = rig
bpy.ops.object.mode_set(mode="EDIT")


def bone(name, at, up):
    b = data.edit_bones.new(name)
    b.head = at
    b.tail = Vector(at) + Vector((0, 0, 0.1))
    b.roll = 0
    if up:
        b.parent = data.edit_bones[up]


bone("Root", (0, 0, 0), "")
bone("Body", (0, 0, 0.36), "Root")
bone("Head", (0, 0, 0.78), "Body")
bone("Eyes", (0, -0.28, 1.06), "Head")
bone("Antenna", (0, 0, 1.27), "Head")
for s, side in ((1, "L"), (-1, "R")):
    bone("Arm" + side, (s * 0.265, 0, 0.66), "Body")
    bone("Hand" + side, (s * 0.275, 0, 0.485), "Arm" + side)
    bone("Leg" + side, (s * 0.115, 0, 0.32), "Root")
    bone("Foot" + side, (s * 0.115, 0, 0.13), "Leg" + side)
bpy.ops.object.mode_set(mode="OBJECT")
robot.parent = rig
robot.modifiers.new("Bones", "ARMATURE").object = rig

# ---- Moves ----
REST = {"ArmL": (0, 0, 9), "ArmR": (0, 0, -9), "HandL": (-12, 0, 0), "HandR": (-12, 0, 0)}
rig.animation_data_create()
for b in rig.pose.bones:
    b.rotation_mode = "XYZ"


def move(
    name, frames
):  # frames: {frame: {bone: (x, y, z)}}; "up" lifts the body, "eyes" opens them, "side" moves it sideways
    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    rig.animation_data.action = act
    for f, pose in frames.items():
        for b in rig.pose.bones:
            b.rotation_euler = [
                math.radians(a) for a in pose.get(b.name, REST.get(b.name, (0, 0, 0)))
            ]
            b.location = (
                (pose.get("side", 0), pose.get("up", 0), 0)
                if b.name == "Root"
                else (0, pose.get("bob", 0), 0)
                if b.name == "Body"
                else (0, 0, 0)
            )
            b.scale = (1, pose.get("eyes", 1), 1) if b.name == "Eyes" else (1, 1, 1)
            for what in ("rotation_euler", "location", "scale"):
                b.keyframe_insert(what, frame=f)
    return act


def swap(p):  # the same pose, left and right the other way around
    out = {}
    for k, v in p.items():
        if k in ("up", "bob", "eyes"):
            out[k] = v
        elif k == "side":
            out[k] = -v
        else:
            out[
                k[:-1] + {"L": "R", "R": "L"}[k[-1]] if k[-1] in "LR" and k not in ("Root",) else k
            ] = (v[0], -v[1], -v[2])
    return out


base = {}
up = {
    "bob": 0.014,
    "Head": (-2, 0, 2),
    "ArmL": (3, 0, 13),
    "ArmR": (3, 0, -13),
    "Antenna": (4, 0, 5),
}
move(
    "Idle-loop",
    {
        0: base,
        22: up,
        40: {**base, "Head": (0, 6, -1)},
        43: {**base, "Head": (0, 6, -1), "eyes": 0.1},
        46: {**base, "Head": (0, 6, -1)},
        66: up,
        88: base,
    },
)
a = {
    "up": 0.0,
    "Body": (-9, 7, 0),
    "Head": (4, -7, 0),
    "LegL": (-42, 0, 0),
    "FootL": (-8, 0, 0),
    "LegR": (38, 0, 0),
    "FootR": (22, 0, 0),
    "ArmL": (45, 0, 14),
    "HandL": (-35, 0, 0),
    "ArmR": (-50, 0, -14),
    "HandR": (-60, 0, 0),
    "Antenna": (14, 0, 0),
}
b = {
    "up": 0.06,
    "Body": (-9, 0, 0),
    "Head": (5, 0, 0),
    "LegL": (-4, 0, 0),
    "LegR": (-12, 0, 0),
    "FootR": (35, 0, 0),
    "ArmL": (0, 0, 14),
    "HandL": (-50, 0, 0),
    "ArmR": (0, 0, -14),
    "HandR": (-50, 0, 0),
    "Antenna": (-6, 0, 0),
}
move("Run-loop", {0: a, 4: b, 8: swap(a), 12: swap(b), 16: a})
move(
    "Jump",
    {
        0: {
            "bob": -0.05,
            "ArmL": (30, 0, 20),
            "ArmR": (30, 0, -20),
            "LegL": (-12, 0, 0),
            "LegR": (-12, 0, 0),
        },
        4: {
            "bob": 0.02,
            "Body": (-5, 0, 0),
            "Head": (-8, 0, 0),
            "ArmL": (-20, 0, 122),
            "ArmR": (-20, 0, -122),
            "LegL": (-34, 0, 0),
            "FootL": (15, 0, 0),
            "LegR": (20, 0, 0),
            "FootR": (30, 0, 0),
            "Antenna": (0, 0, 0),
        },
        10: {
            "Body": (-3, 0, 0),
            "Head": (-6, 0, 0),
            "ArmL": (-15, 0, 116),
            "ArmR": (-15, 0, -116),
            "LegL": (-28, 0, 0),
            "FootL": (12, 0, 0),
            "LegR": (15, 0, 0),
            "FootR": (24, 0, 0),
        },
    },
)
c = {
    "Body": (4, 0, 0),
    "Head": (8, 0, 0),
    "ArmL": (0, 0, 105),
    "ArmR": (0, 0, -115),
    "LegL": (-16, 0, 6),
    "LegR": (10, 0, -6),
    "FootR": (14, 0, 0),
    "Antenna": (-14, 0, 0),
    "eyes": 1.15,
}
move("Fall-loop", {0: c, 5: {**c, "ArmL": (0, 0, 115), "ArmR": (0, 0, -105)}, 10: c})
w = {"Body": (0, 0, 3), "Head": (0, 0, 9), "ArmR": (0, 0, -112), "HandR": (0, 0, 22), "eyes": 1}
v = {**w, "HandR": (0, 0, -26), "Head": (0, 0, 5), "Antenna": (0, 0, -8)}
move("Wave", {0: base, 7: w, 13: v, 19: w, 22: {**w, "eyes": 0.1}, 25: v, 31: w, 37: v, 46: base})
d = {
    "up": 0,
    "side": 0.05,
    "Body": (0, 12, 8),
    "Head": (0, -10, -14),
    "ArmL": (-15, 0, 116),
    "HandL": (0, 0, -20),
    "ArmR": (-30, 0, -35),
    "HandR": (-80, 0, 0),
    "LegL": (0, 0, 0),
    "LegR": (0, 0, -14),
    "FootR": (0, 0, 10),
    "Antenna": (0, 0, 16),
}
e = {
    "up": 0.09,
    "Body": (0, 0, 0),
    "Head": (-8, 0, 0),
    "ArmL": (-20, 0, 80),
    "ArmR": (-20, 0, -80),
    "HandL": (-60, 0, 0),
    "HandR": (-60, 0, 0),
    "LegL": (0, 0, 9),
    "LegR": (0, 0, -9),
    "Antenna": (-10, 0, 0),
}
move("Dance-loop", {0: d, 5: e, 10: swap(d), 15: e, 20: d})
rig.animation_data.action = None
for b in rig.pose.bones:
    b.rotation_euler = (0, 0, 0)
    b.location = (0, 0, 0)
    b.scale = (1, 1, 1)

os.makedirs(OUT, exist_ok=True)
bpy.ops.object.select_all(action="DESELECT")
robot.select_set(True)
rig.select_set(True)
bpy.ops.export_scene.gltf(
    filepath=os.path.join(HERE, "robot.glb"),
    export_format="GLB",
    use_selection=True,
    export_animations=True,
    export_animation_mode="ACTIONS",
    export_yup=True,
    export_force_sampling=True,
)
print(
    "FACES",
    len(robot.data.polygons),
    "SIZE",
    os.path.getsize(os.path.join(HERE, "robot.glb")),
    [a.name for a in bpy.data.actions],
)


# ---- Pictures ----
def look_at(o, at):
    o.rotation_euler = (Vector(at) - o.location).to_track_quat("-Z", "Y").to_euler()


cam = bpy.data.objects.new("Camera", bpy.data.cameras.new("Camera"))
scene.collection.objects.link(cam)
scene.camera = cam
sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
sun.data.energy = 2.0
sun.data.angle = 0.3
sun.rotation_euler = (0.7, 0.1, -0.6)
scene.collection.objects.link(sun)
fill = bpy.data.objects.new("Fill", bpy.data.lights.new("Fill", "SUN"))
fill.data.energy = 0.6
fill.data.use_shadow = False
fill.rotation_euler = (1.2, 0, 1.0)
scene.collection.objects.link(fill)
world = bpy.data.worlds.new("World")
scene.world = world
world.use_nodes = True
next(n for n in world.node_tree.nodes if n.type == "BACKGROUND").inputs[0].default_value = (
    0.42,
    0.46,
    0.56,
    1,
)
scene.render.film_transparent = True
scene.view_settings.view_transform = "Standard"
scene.render.engine = "BLENDER_EEVEE"
scene.render.image_settings.file_format = "PNG"
scene.render.image_settings.color_mode = "RGBA"


def shot(path, act, frame, size):
    if act:
        rig.animation_data.action = bpy.data.actions[act]
    scene.frame_set(frame)
    scene.render.resolution_x = scene.render.resolution_y = size
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


if SHOW:
    cam.location = (1.6, -4.2, 1.7)
    look_at(cam, (0, 0, 0.72))
    cam.data.lens = 60
    for act, f in (
        ("Idle-loop", 0),
        ("Run-loop", 0),
        ("Run-loop", 4),
        ("Jump", 8),
        ("Fall-loop", 0),
        ("Wave", 10),
        ("Dance-loop", 0),
        ("Dance-loop", 5),
    ):
        shot(os.path.join(SHOW, "r_%s_%d.png" % (act.split("-")[0], f)), act, f, 420)
# Flat ones for 2D games, seen from the side and turned a little to you: one row for each move, 8 across.
import tempfile
from array import array

cam.data.type = "ORTHO"
cam.data.ortho_scale = 1.9
cam.location = (0, -6, 0.82)
look_at(cam, (0, 0, 0.82))
rig.rotation_euler = (0, 0, math.radians(58))
N = 192
ROWS = [
    ("Idle-loop", [0, 11, 22, 33, 43, 55, 66, 77]),
    ("Run-loop", range(0, 16, 2)),
    ("Jump", [2, 4, 7, 10]),
    ("Fall-loop", [0, 3, 5, 8]),
    ("Dance-loop", [0, 3, 5, 8, 10, 13, 15, 18]),
]
sheet = array("f", [0.0]) * (N * 8 * N * len(ROWS) * 4)
with tempfile.TemporaryDirectory() as t:
    for r, (act, frames) in enumerate(ROWS):
        for i, f in enumerate(frames):
            p = os.path.join(t, "%d_%d.png" % (r, i))
            shot(p, act, f, N)
            im = bpy.data.images.load(p)
            px = array("f", [0.0]) * (N * N * 4)
            im.pixels.foreach_get(px)
            im.buffers_free()
            for y in range(N):
                to = ((len(ROWS) - 1 - r) * N + y) * N * 8 * 4 + i * N * 4
                sheet[to : to + N * 4] = px[y * N * 4 : (y + 1) * N * 4]
im = bpy.data.images.new("sheet", N * 8, N * len(ROWS), alpha=True)
im.pixels.foreach_set(sheet)
im.filepath_raw = os.path.join(OUT, "robot_2d.png")
im.file_format = "PNG"
im.save()
rig.rotation_euler = (0, 0, 0)
cam.data.type = "PERSP"
cam.location = (1.6, -4.2, 1.7)
look_at(cam, (0, 0, 0.72))
rig.animation_data.action = bpy.data.actions["Idle-loop"]
scene.frame_start = 0
scene.frame_end = 88
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "robot.blend"), compress=True)
