"""Builds GoPad's alligator: mesh, rig, animations and the sprite sheet for 2D games.

Usage: blender --background --python art/alligator/alligator.py -- [--preview <folder>]

Writes alligator.blend and alligator.glb next to this file, and alligator_2d.png into
app/objects/pictures. app/tools/make_templates.gd turns the .glb into app/objects/alligator.tscn.
"""

import math
import random
import sys
import tempfile
from array import array
from pathlib import Path

import bpy
from mathutils import Vector

HERE = Path(__file__).resolve().parent
PICTURES = HERE.parent.parent / "app" / "objects" / "pictures"
PREVIEW = Path(sys.argv[sys.argv.index("--preview") + 1]) if "--preview" in sys.argv else None
VOXEL = 0.011
SPRITE = 192

random.seed(7)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.fps = 30


def linear(hexa):
    channels = [int(hexa[i : i + 2], 16) / 255 for i in (0, 2, 4)]
    return [x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in channels] + [1]


SKIN, SKIN_DARK, BELLY = linear("5fae4b"), linear("3d8443"), linear("e6e3a4")


def material(name, hexa, roughness=0.5, vertex_colors=False):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    shader = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    shader.inputs["Base Color"].default_value = linear(hexa)
    shader.inputs["Roughness"].default_value = roughness
    m.diffuse_color = linear(hexa)
    if vertex_colors:
        node = m.node_tree.nodes.new("ShaderNodeVertexColor")
        node.layer_name = "Color"
        m.node_tree.links.new(node.outputs["Color"], shader.inputs["Base Color"])
    return m


SKIN_MATERIAL = material("Skin", "ffffff", 0.55, True)
BLOCK = material("Block", "a596ec", 0.4)
CLOTH = material("Shorts", "34407e", 0.8)
SCARF = material("Scarf", "7460d6", 0.8)
IVORY = material("Ivory", "f7f2e0", 0.35)
EYE = material("Eye", "fdfdf6", 0.15)
IRIS = material("Iris", "e0a92e", 0.2)
BLACK = material("Pupil", "14162a", 0.1)
MOUTH = material("Mouth", "8c3447", 0.7)

parts = []


def activate(o):
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o


def apply_modifier(o, kind, **settings):
    activate(o)
    m = o.modifiers.new(kind, kind)
    for name, value in settings.items():
        setattr(m, name, value)
    bpy.ops.object.modifier_apply(modifier=m.name)


def blob(at, radii, detail=28):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=detail, ring_count=detail // 2, location=at)
    o = bpy.context.object
    o.scale = radii if isinstance(radii, tuple) else (radii,) * 3
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return o


def chain(points, steps=10):
    """Overlapping ellipsoids along a polyline of (position, radii)."""
    out = []
    for (a, ra), (b, rb) in zip(points, points[1:]):
        ra, rb = (Vector(r if isinstance(r, tuple) else (r,) * 3) for r in (ra, rb))
        for i in range(steps + 1):
            t = i / steps
            out.append(blob(Vector(a).lerp(Vector(b), t), tuple(ra.lerp(rb, t))))
    return out


def fuse(objects, name, faces, smooth=10, voxel=VOXEL):
    """Melts overlapping shapes into one smooth surface."""
    activate(objects[0])
    for o in objects:
        o.select_set(True)
    bpy.ops.object.join()
    o = bpy.context.object
    o.name = name
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    apply_modifier(o, "REMESH", mode="VOXEL", voxel_size=voxel)
    apply_modifier(o, "SMOOTH", factor=0.5, iterations=smooth)
    if len(o.data.polygons) * 2 > faces:
        apply_modifier(o, "DECIMATE", ratio=faces / (len(o.data.polygons) * 2))
    for p in o.data.polygons:
        p.use_smooth = True
    return o


def weigh(o, bones):
    """Binds a part to one bone, or to several with a function that returns {bone: weight}."""
    groups = {}
    for v in o.data.vertices:
        weights = {bones: 1.0} if isinstance(bones, str) else bones(v.co)
        for bone, weight in weights.items():
            if weight > 0.01:
                if bone not in groups:
                    groups[bone] = o.vertex_groups.new(name=bone)
                groups[bone].add([v.index], weight, "REPLACE")
    parts.append(o)


def solid(o, mat, bone, bevel=0.0):
    activate(o)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    if bevel:
        apply_modifier(o, "BEVEL", width=bevel, segments=1)
    o.data.materials.clear()
    o.data.materials.append(mat)
    for p in o.data.polygons:
        p.use_smooth = not bevel
    weigh(o, bone)
    return o


def cube(at, size, mat, bone, turn=(0, 0, 0), bevel=0.006):
    bpy.ops.mesh.primitive_cube_add(
        size=size, location=at, rotation=[math.radians(a) for a in turn]
    )
    return solid(bpy.context.object, mat, bone, bevel)


def cone(at, radius, height, direction, mat, bone):
    turn = Vector(direction).to_track_quat("Z", "Y").to_euler()
    bpy.ops.mesh.primitive_cone_add(
        vertices=7, radius1=radius, radius2=radius * 0.12, depth=height, location=at, rotation=turn
    )
    return solid(bpy.context.object, mat, bone)


# Joints. The rig uses them too.
JOINTS = {
    "Root": ((0, 0, 0), ""),
    "Body": ((0, 0, 0.38), "Root"),
    "Head": ((0, 0, 0.84), "Body"),
    "Jaw": ((0, -0.10, 0.93), "Head"),
    "Eyes": ((0, -0.15, 1.17), "Head"),
    "Tail1": ((0, 0.13, 0.42), "Body"),
    "Tail2": ((0, 0.36, 0.28), "Tail1"),
    "Tail3": ((0, 0.58, 0.19), "Tail2"),
}
for s, side in ((1, "L"), (-1, "R")):
    JOINTS["Arm" + side] = ((s * 0.175, 0, 0.72), "Body")
    JOINTS["Hand" + side] = ((s * 0.262, -0.005, 0.56), "Arm" + side)
    JOINTS["Leg" + side] = ((s * 0.105, 0, 0.36), "Root")
    JOINTS["Foot" + side] = ((s * 0.12, 0.01, 0.13), "Leg" + side)

# Bones as line segments, for smooth skin weights: (from, to, thickness)
SEGMENTS = {
    "Body": ((0, 0, 0.42), (0, 0, 0.74), 0.17),
    "Head": ((0, 0, 0.92), (0, -0.4, 1.0), 0.17),
    "Tail1": ((0, 0.2, 0.38), (0, 0.36, 0.28), 0.09),
    "Tail2": ((0, 0.40, 0.26), (0, 0.58, 0.19), 0.07),
    "Tail3": ((0, 0.62, 0.18), (0, 0.86, 0.22), 0.04),
}
for s, side in ((1, "L"), (-1, "R")):
    SEGMENTS["Arm" + side] = ((s * 0.21, 0, 0.66), (s * 0.255, 0, 0.575), 0.05)
    SEGMENTS["Hand" + side] = ((s * 0.27, -0.01, 0.53), (s * 0.30, -0.03, 0.36), 0.05)
    SEGMENTS["Leg" + side] = ((s * 0.11, 0, 0.30), (s * 0.12, 0, 0.18), 0.08)
    SEGMENTS["Foot" + side] = ((s * 0.125, 0, 0.07), (s * 0.13, -0.17, 0.05), 0.06)


def skin_weights(p, only=()):
    distances = {}
    for bone, (a, b, thickness) in SEGMENTS.items():
        if only and bone not in only:
            continue
        if bone[-1] in "LR" and (p.x < 0) == (bone[-1] == "L"):
            continue
        a, b = Vector(a), Vector(b)
        t = max(0, min(1, (p - a).dot(b - a) / (b - a).length_squared))
        distances[bone] = max(0, (p - a.lerp(b, t)).length - thickness)
    # The arms hang close to the hips. Below the armpits a slanted line decides which side is which
    if not only and 0.2 < p.z < 0.62:
        is_arm = abs(p.x) > 0.222 - max(0, p.z - 0.4) * 0.16
        distances = {b: d for b, d in distances.items() if (b[:-1] in ("Arm", "Hand")) == is_arm}
    nearest = min(distances.values())
    weights = {n: max(0, 1 - (d - nearest) / 0.055) ** 2 for n, d in distances.items()}
    total = sum(weights.values())
    return {n: w / total for n, w in weights.items()}


def smoothstep(low, high, x):
    t = max(0, min(1, (x - low) / (high - low)))
    return t * t * (3 - 2 * t)


def tint(o, belly):
    """Vertex colors: a pale underside, and darker bands across the back."""
    layer = o.data.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
    for v in o.data.vertices:
        p, n = v.co, v.normal
        dark = smoothstep(-0.1, 0.7, n.y * 0.7 + n.z * 0.35) * 0.55
        dark += (
            0.35 * smoothstep(0.55, 0.95, math.sin(p.z * 34 + p.y * 22)) * smoothstep(0, 0.5, n.y)
        )
        pale = belly(p, n)
        color = [a + (b - a) * min(1, dark) for a, b in zip(SKIN, SKIN_DARK)]
        layer.data[v.index].color = [a + (b - a) * pale for a, b in zip(color, BELLY)]
    o.data.materials.clear()
    o.data.materials.append(SKIN_MATERIAL)


def body_belly(p, n):
    if p.y > 0.12:  # tail
        return smoothstep(0.35, 0.75, -n.z) * smoothstep(0.9, 0.7, p.y)
    if abs(p.x) > 0.17 or p.z < 0.36:
        return 0
    return (
        smoothstep(0.135, 0.105, abs(p.x)) * smoothstep(0.1, 0.4, -n.y) * smoothstep(1, 0.86, p.z)
    )


# Body
shapes = [
    blob((0, 0.015, 0.50), (0.195, 0.175, 0.20)),
    blob((0, 0.0, 0.66), (0.165, 0.14, 0.16)),
    *chain([((0, 0, 0.74), (0.12, 0.11, 0.1)), ((0, 0, 0.92), (0.115, 0.115, 0.1))], 5),
    *chain(
        [
            ((0, 0.10, 0.44), 0.135),
            ((0, 0.30, 0.31), 0.10),
            ((0, 0.50, 0.21), 0.07),
            ((0, 0.70, 0.17), 0.045),
            ((0, 0.86, 0.21), 0.022),
        ],
        12,
    ),
]
for s in (1, -1):
    shapes += chain(
        [
            ((s * 0.15, 0, 0.725), 0.066),
            ((s * 0.262, -0.005, 0.56), 0.05),
            ((s * 0.292, -0.03, 0.42), 0.046),
        ]
    )
    shapes.append(blob((s * 0.298, -0.035, 0.375), (0.05, 0.062, 0.062)))
    for dy in (-0.045, 0, 0.045):
        shapes += chain(
            [
                ((s * 0.305, -0.035 + dy, 0.35), 0.024),
                ((s * 0.303, -0.045 + dy * 1.2, 0.295), 0.02),
            ],
            5,
        )
    shapes += chain([((s * 0.285, -0.075, 0.385), 0.024), ((s * 0.268, -0.11, 0.35), 0.019)], 5)
    shapes += chain(
        [
            ((s * 0.105, 0.0, 0.36), 0.115),
            ((s * 0.12, -0.02, 0.22), 0.082),
            ((s * 0.122, 0.015, 0.09), 0.066),
        ]
    )
    shapes += chain(
        [((s * 0.123, 0.02, 0.055), 0.058), ((s * 0.13, -0.1, 0.05), (0.082, 0.07, 0.05))]
    )
    for dx in (-0.055, 0, 0.055):
        shapes += chain(
            [((s * 0.13 + dx * 0.8, -0.1, 0.042), 0.036), ((s * 0.13 + dx, -0.185, 0.034), 0.03)], 6
        )
body = fuse(shapes, "Body", 5600)
tint(body, body_belly)
weigh(body, skin_weights)
for s, side in ((1, "L"), (-1, "R")):
    for dy in (-0.045, 0, 0.045):
        cone(
            (s * 0.302, -0.047 + dy * 1.25, 0.272),
            0.014,
            0.034,
            (0, -0.1, -1),
            IVORY,
            "Hand" + side,
        )
    for dx in (-0.055, 0, 0.055):
        cone(
            (s * 0.13 + dx * 1.05, -0.219, 0.028),
            0.018,
            0.044,
            (0, -1, -0.25),
            IVORY,
            "Foot" + side,
        )

# Head: skull and upper jaw in one piece, the lower jaw apart so the mouth can open
skull = [
    blob((0, 0.0, 1.02), (0.215, 0.205, 0.15)),
    *chain(
        [
            ((0, -0.12, 1.02), (0.185, 0.12, 0.115)),
            ((0, -0.33, 0.995), (0.142, 0.09, 0.07)),
            ((0, -0.47, 0.995), (0.135, 0.08, 0.066)),
        ]
    ),
]
for s in (1, -1):
    skull += [
        blob((s * 0.098, -0.095, 1.125), (0.09, 0.105, 0.09)),
        blob((s * 0.055, -0.505, 1.05), (0.036, 0.036, 0.03)),
        blob((s * 0.14, -0.05, 0.96), (0.085, 0.13, 0.085)),
    ]
head = fuse(skull, "Head", 3000, 7, 0.0095)
tint(head, lambda p, n: smoothstep(0.985, 0.94, p.z) * smoothstep(-0.05, -0.2, p.y))
weigh(head, "Head")

jaw = fuse(
    chain(
        [
            ((0, -0.06, 0.93), (0.175, 0.11, 0.07)),
            ((0, -0.31, 0.922), (0.134, 0.09, 0.046)),
            ((0, -0.455, 0.93), (0.122, 0.075, 0.044)),
        ]
    ),
    "Jaw",
    1600,
    6,
    0.0095,
)
tint(jaw, lambda p, n: smoothstep(0.35, -0.25, n.z))
weigh(jaw, "Jaw")
solid(blob((0, -0.27, 0.955), (0.126, 0.235, 0.02), 16), MOUTH, "Jaw")

for s in (1, -1):
    for y, x, size in ((-0.27, 0.146, 0.9), (-0.35, 0.14, 0.7), (-0.44, 0.134, 1.1)):
        cone((s * x, y, 0.953), 0.013 * size, 0.042 * size, (s * 0.15, 0, -1), IVORY, "Head")
    cone((s * 0.06, -0.535, 0.953), 0.012, 0.032, (0, -0.15, -1), IVORY, "Head")
    solid(blob((s * 0.057, -0.533, 1.062), (0.012, 0.01, 0.012), 8), BLACK, "Head")
    look = Vector((s * 0.16, -1, 0.04)).normalized()
    center = Vector((s * 0.1, -0.142, 1.128))
    solid(blob(center, 0.07, 20), EYE, "Eyes")
    iris = blob(center, 0.0715, 28)
    activate(iris)
    bpy.ops.object.transform_apply(location=True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.bisect(plane_co=center + look * 0.052, plane_no=look, clear_inner=True)
    bpy.ops.object.mode_set(mode="OBJECT")
    solid(iris, IRIS, "Eyes")
    pupil = blob(center + look * 0.056, (0.018, 0.0195, 0.037), 14)
    pupil.rotation_euler = (0, 0, s * math.atan(0.16))
    solid(pupil, BLACK, "Eyes")
    solid(blob(center + look * 0.075 + Vector((0.013, 0, 0.018)), 0.009, 8), EYE, "Eyes")
    lid = blob(center, 0.0775, 20)
    activate(lid)
    bpy.ops.object.transform_apply(location=True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.bisect(
        plane_co=center + Vector((0, 0, 0.034)),
        plane_no=(s * 0.06, -0.3, -1),
        clear_outer=True,
        use_fill=True,
    )
    bpy.ops.object.mode_set(mode="OBJECT")
    tint(lid, lambda p, n: 0)
    for p in lid.data.polygons:
        p.use_smooth = True
    weigh(lid, "Head")

# Clothes
shorts = [blob((0, 0.015, 0.47), (0.207, 0.19, 0.13)), blob((0, 0.01, 0.36), (0.13, 0.185, 0.1))]
for s in (1, -1):
    shorts += chain([((s * 0.105, 0, 0.37), 0.13), ((s * 0.122, -0.015, 0.25), 0.108)], 6)
shorts = fuse(shorts, "Shorts", 1800, 5)
activate(shorts)
bpy.ops.object.mode_set(mode="EDIT")
for height, up in ((0.515, 1), (0.215, -1)):
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.bisect(
        plane_co=(0, 0, height), plane_no=(0, 0, up), clear_outer=True, use_fill=True
    )
bpy.ops.object.mode_set(mode="OBJECT")
shorts.data.materials.clear()
shorts.data.materials.append(CLOTH)
weigh(shorts, lambda p: skin_weights(p, ("Body", "LegL", "LegR")))

bpy.ops.mesh.primitive_torus_add(
    major_segments=22,
    minor_segments=8,
    major_radius=0.125,
    minor_radius=0.05,
    location=(0, 0, 0.822),
)
bpy.context.object.scale = (1.08, 1.05, 0.95)
solid(bpy.context.object, SCARF, "Body")
solid(blob((0.075, -0.155, 0.79), (0.045, 0.036, 0.04), 12), SCARF, "Body")
for x, z, turn in ((0.09, 0.715, 14), (0.055, 0.725, -10)):
    bpy.ops.mesh.primitive_cube_add(
        size=1, location=(x, -0.163, z), rotation=(-0.12, math.radians(-turn), 0)
    )
    bpy.context.object.scale = (0.05, 0.018, 0.13)
    solid(bpy.context.object, SCARF, "Body", 0.008)

# The logo's blocks: down the back, and coming loose at the tip of the tail
for at, size, bone in (
    ((0, 0.150, 1.10), 0.095, "Head"),
    ((0, 0.195, 0.99), 0.085, "Head"),
    ((0, 0.150, 0.70), 0.10, "Body"),
    ((0, 0.190, 0.585), 0.115, "Body"),
    ((0, 0.272, 0.455), 0.105, "Tail1"),
    ((0, 0.385, 0.365), 0.092, "Tail1"),
    ((0, 0.49, 0.292), 0.078, "Tail2"),
    ((0, 0.585, 0.247), 0.066, "Tail2"),
    ((0, 0.675, 0.222), 0.056, "Tail3"),
    ((0, 0.76, 0.222), 0.046, "Tail3"),
):
    cube(
        at,
        size,
        BLOCK,
        bone,
        (45 + random.uniform(-9, 9), random.uniform(-9, 9), random.uniform(-9, 9)),
    )
for at, size in (
    ((0.0, 0.885, 0.235), 0.066),
    ((0.055, 0.945, 0.30), 0.05),
    ((-0.05, 0.965, 0.26), 0.042),
    ((-0.01, 1.0, 0.35), 0.034),
    ((0.035, 1.055, 0.28), 0.025),
):
    cube(at, size, BLOCK, "Tail3", [random.uniform(0, 90) for _ in range(3)])

for o in parts:
    o.select_set(True)
bpy.context.view_layer.objects.active = body
bpy.ops.object.join()
alligator = bpy.context.object
alligator.name = alligator.data.name = "Alligator"

# Every bone points up, so X tips forward and back, Z tips sideways and Y turns
armature = bpy.data.armatures.new("Bones")
rig = bpy.data.objects.new("Bones", armature)
scene.collection.objects.link(rig)
activate(rig)
bpy.ops.object.mode_set(mode="EDIT")
for name, (at, parent) in JOINTS.items():
    bone = armature.edit_bones.new(name)
    bone.head = at
    bone.tail = Vector(at) + Vector((0, 0, 0.1))
    bone.roll = 0
    if parent:
        bone.parent = armature.edit_bones[parent]
bpy.ops.object.mode_set(mode="OBJECT")
alligator.parent = rig
alligator.modifiers.new("Bones", "ARMATURE").object = rig

# A pose is {bone: (x, y, z) in degrees}, plus "up" and "side" to move the root, "bob" for the body
# and "eyes" for how far they are open
REST = {"HandL": (-12, 0, 0), "HandR": (-12, 0, 0)}
rig.animation_data_create()
for bone in rig.pose.bones:
    bone.rotation_mode = "XYZ"


def set_pose(pose):
    for bone in rig.pose.bones:
        turn = pose.get(bone.name, REST.get(bone.name, (0, 0, 0)))
        bone.rotation_euler = [math.radians(a) for a in turn]
        bone.location = (0, 0, 0)
        bone.scale = (1, 1, 1)
    rig.pose.bones["Root"].location = (pose.get("side", 0), pose.get("up", 0), 0)
    rig.pose.bones["Body"].location = (0, pose.get("bob", 0), 0)
    rig.pose.bones["Eyes"].scale = (1, pose.get("eyes", 1), 1)


def animate(name, frames):
    action = bpy.data.actions.new(name)
    action.use_fake_user = True
    rig.animation_data.action = action
    for frame, pose in frames.items():
        set_pose(pose)
        for bone in rig.pose.bones:
            for channel in ("rotation_euler", "location", "scale"):
                bone.keyframe_insert(channel, frame=frame)


def mirror(pose):
    out = {}
    for key, value in pose.items():
        if key in ("up", "bob", "eyes"):
            out[key] = value
        elif key == "side":
            out[key] = -value
        else:
            if key[-1] in "LR":
                key = key[:-1] + ("R" if key[-1] == "L" else "L")
            out[key] = (value[0], -value[1], -value[2])
    return out


def tail(a, b, c, lift=0):
    return {"Tail1": (lift, a, 0), "Tail2": (lift, b, 0), "Tail3": (lift, c, 0)}


rest = tail(-6, -8, -10)
breathe = {
    "bob": 0.012,
    "Head": (-2, 0, 2),
    "ArmL": (3, 0, 5),
    "ArmR": (3, 0, -5),
    **tail(6, 9, 12),
}
glance = {"Head": (0, 9, -1), **tail(-6, -9, -12)}
animate(
    "Idle-loop",
    {
        0: rest,
        22: breathe,
        40: glance,
        43: {**glance, "eyes": 0.1},
        46: glance,
        66: breathe,
        88: rest,
    },
)

stride = {
    "Body": (-11, 7, 0),
    "Head": (6, -7, 0),
    "LegL": (-44, 0, 0),
    "FootL": (-6, 0, 0),
    "LegR": (38, 0, 0),
    "FootR": (24, 0, 0),
    "ArmL": (45, 0, 8),
    "HandL": (-40, 0, 0),
    "ArmR": (-45, 0, -8),
    "HandR": (-65, 0, 0),
    "Jaw": (6, 0, 0),
    **tail(16, 14, 10, 8),
}
passing = {
    "up": 0.06,
    "Body": (-11, 0, 0),
    "Head": (7, 0, 0),
    "LegL": (-4, 0, 0),
    "LegR": (-14, 0, 0),
    "FootR": (38, 0, 0),
    "ArmL": (0, 0, 8),
    "HandL": (-50, 0, 0),
    "ArmR": (0, 0, -8),
    "HandR": (-50, 0, 0),
    "Jaw": (3, 0, 0),
    **tail(0, 8, 12, 2),
}
animate("Run-loop", {0: stride, 4: passing, 8: mirror(stride), 12: mirror(passing), 16: stride})

leap = {
    "bob": 0.02,
    "Body": (-5, 0, 0),
    "Head": (-8, 0, 0),
    "Jaw": (12, 0, 0),
    "ArmL": (-20, 0, 112),
    "ArmR": (-20, 0, -112),
    "LegL": (-36, 0, 0),
    "FootL": (15, 0, 0),
    "LegR": (20, 0, 0),
    "FootR": (30, 0, 0),
    **tail(0, 0, 0, -12),
}
animate(
    "Jump",
    {
        0: {
            "bob": -0.05,
            "ArmL": (30, 0, 14),
            "ArmR": (30, 0, -14),
            "LegL": (-12, 0, 0),
            "LegR": (-12, 0, 0),
        },
        4: leap,
        10: {**leap, "ArmL": (-15, 0, 104), "ArmR": (-15, 0, -104), "Jaw": (8, 0, 0)},
    },
)

falling = {
    "Body": (4, 0, 0),
    "Head": (8, 0, 0),
    "Jaw": (14, 0, 0),
    "ArmL": (0, 0, 95),
    "ArmR": (0, 0, -107),
    "LegL": (-16, 0, 6),
    "LegR": (10, 0, -6),
    "FootR": (14, 0, 0),
    "eyes": 1.12,
    **tail(0, 0, 0, 18),
}
flap = {**falling, "ArmL": (0, 0, 107), "ArmR": (0, 0, -95)}
animate("Fall-loop", {0: falling, 5: flap, 10: falling})

wave = {
    "Body": (0, 0, 3),
    "Head": (0, 0, 8),
    "Jaw": (9, 0, 0),
    "ArmR": (0, 0, -108),
    "HandR": (0, 0, 20),
    **tail(12, 14, 16),
}
wave_back = {**wave, "HandR": (0, 0, -28), "Head": (0, 0, 4), **tail(-12, -14, -16)}
animate(
    "Wave",
    {0: rest, 7: wave, 13: wave_back, 19: wave, 22: {**wave, "eyes": 0.1}, 25: wave_back}
    | {31: wave, 37: wave_back, 46: rest},
)

groove = {
    "side": 0.05,
    "Body": (0, 12, 8),
    "Head": (0, -10, -13),
    "Jaw": (10, 0, 0),
    "ArmL": (-15, 0, 108),
    "HandL": (0, 0, -20),
    "ArmR": (-30, 0, -28),
    "HandR": (-80, 0, 0),
    "LegR": (0, 0, -14),
    "FootR": (0, 0, 10),
    **tail(22, 18, 14, 4),
}
hop = {
    "up": 0.09,
    "Head": (-8, 0, 0),
    "Jaw": (4, 0, 0),
    "ArmL": (-20, 0, 72),
    "ArmR": (-20, 0, -72),
    "HandL": (-60, 0, 0),
    "HandR": (-60, 0, 0),
    "LegL": (0, 0, 9),
    "LegR": (0, 0, -9),
    **tail(0, 0, 0, -8),
}
animate("Dance-loop", {0: groove, 5: hop, 10: mirror(groove), 15: hop, 20: groove})

rig.animation_data.action = None
set_pose({"HandL": (0, 0, 0), "HandR": (0, 0, 0)})

activate(alligator)
rig.select_set(True)
bpy.ops.export_scene.gltf(
    filepath=str(HERE / "alligator.glb"),
    export_format="GLB",
    use_selection=True,
    export_animations=True,
    export_animation_mode="ACTIONS",
    export_yup=True,
    export_force_sampling=True,
)
alligator.data.calc_loop_triangles()
print(
    "TRIANGLES",
    len(alligator.data.loop_triangles),
    "BYTES",
    (HERE / "alligator.glb").stat().st_size,
)


def look_at(o, at):
    o.rotation_euler = (Vector(at) - o.location).to_track_quat("-Z", "Y").to_euler()


def add_sun(name, energy, turn, shadow):
    light = bpy.data.lights.new(name, "SUN")
    light.energy = energy
    light.angle = 0.3
    light.use_shadow = shadow
    o = bpy.data.objects.new(name, light)
    o.rotation_euler = turn
    scene.collection.objects.link(o)


camera = bpy.data.objects.new("Camera", bpy.data.cameras.new("Camera"))
scene.collection.objects.link(camera)
scene.camera = camera
add_sun("Sun", 2.6, (0.75, 0.1, -0.6), True)
add_sun("Fill", 0.7, (1.2, 0, 1.0), False)
world = bpy.data.worlds.new("World")
scene.world = world
world.use_nodes = True
background = next(n for n in world.node_tree.nodes if n.type == "BACKGROUND")
background.inputs[0].default_value = (0.42, 0.46, 0.56, 1)
scene.render.film_transparent = True
scene.view_settings.view_transform = "Standard"
scene.render.engine = "BLENDER_EEVEE"
scene.render.image_settings.file_format = "PNG"
scene.render.image_settings.color_mode = "RGBA"


def render(path, action, frame, size):
    rig.animation_data.action = bpy.data.actions[action] if action else None
    scene.frame_set(frame)
    scene.render.resolution_x = scene.render.resolution_y = size
    scene.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)


def frame_camera(at=(1.9, -4.2, 1.6), target=(0, 0.05, 0.68)):
    camera.data.type = "PERSP"
    camera.data.lens = 85
    camera.location = at
    look_at(camera, target)


if PREVIEW:
    views = {
        "front": (0, -4.6, 1.2),
        "three": (2.4, -3.8, 1.5),
        "side": (4.6, 0.2, 1.1),
        "back": (-2.4, 3.8, 1.9),
    }
    for name, at in views.items():
        frame_camera(at)
        render(PREVIEW / f"view_{name}.png", "Idle-loop", 0, 640)
    frame_camera()
    shots = (("Run-loop", 0), ("Run-loop", 4), ("Jump", 6), ("Fall-loop", 0), ("Wave", 10))
    for action, frame in (*shots, ("Dance-loop", 0), ("Dance-loop", 5)):
        render(PREVIEW / f"pose_{action.split('-')[0]}_{frame}.png", action, frame, 420)

# Sprite sheet: a side view turned a little towards the camera, one row for each animation
camera.data.type = "ORTHO"
camera.data.ortho_scale = 1.9
camera.location = (0, -6, 0.82)
look_at(camera, (0, 0, 0.82))
rig.rotation_euler = (0, 0, math.radians(58))
ROWS = [
    ("Idle-loop", [0, 11, 22, 33, 43, 55, 66, 77]),
    ("Run-loop", range(0, 16, 2)),
    ("Jump", [2, 4, 7, 10]),
    ("Fall-loop", [0, 3, 5, 8]),
    ("Dance-loop", [0, 3, 5, 8, 10, 13, 15, 18]),
]
stride_bytes = SPRITE * 8 * 4
sheet = array("f", [0.0]) * (stride_bytes * SPRITE * len(ROWS))
with tempfile.TemporaryDirectory() as folder:
    for row, (action, frames) in enumerate(ROWS):
        for column, frame in enumerate(frames):
            path = Path(folder) / f"{row}_{column}.png"
            render(path, action, frame, SPRITE)
            image = bpy.data.images.load(str(path))
            pixels = array("f", [0.0]) * (SPRITE * SPRITE * 4)
            image.pixels.foreach_get(pixels)
            image.buffers_free()
            for y in range(SPRITE):
                start = ((len(ROWS) - 1 - row) * SPRITE + y) * stride_bytes + column * SPRITE * 4
                sheet[start : start + SPRITE * 4] = pixels[y * SPRITE * 4 : (y + 1) * SPRITE * 4]
image = bpy.data.images.new("Sheet", SPRITE * 8, SPRITE * len(ROWS), alpha=True)
image.pixels.foreach_set(sheet)
image.filepath_raw = str(PICTURES / "alligator_2d.png")
image.file_format = "PNG"
image.save()

rig.rotation_euler = (0, 0, 0)
frame_camera()
rig.animation_data.action = bpy.data.actions["Idle-loop"]
scene.frame_start = 0
scene.frame_end = 88
bpy.ops.wm.save_as_mainfile(filepath=str(HERE / "alligator.blend"), compress=True)
