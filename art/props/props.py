"""Builds the scenery of the 3D templates.

Usage: blender --background --python art/props/props.py -- [--preview <image>]

Writes props.glb next to this file. app/tools/build_templates.gd saves each mesh in it to
app/objects/meshes. Colors are stored per vertex, so every prop shares one material.
"""

import math
import random
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Vector, noise

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
from shapes import activate, apply_modifier, blob, chain, fuse, linear, material, smoothstep  # noqa: E402

PREVIEW = sys.argv[sys.argv.index("--preview") + 1] if "--preview" in sys.argv else None

random.seed(3)
bpy.ops.wm.read_factory_settings(use_empty=True)
MATERIAL = material("Prop", "ffffff", 0.9, True)
props = []


def mix(a, b, t):
    t = max(0, min(1, t))
    return [x + (y - x) * t for x, y in zip(a, b)]


def paint(o, color):
    """Colors a mesh with one hex value, or with a function of position and normal."""
    layer = o.data.color_attributes.get("Color")
    if not layer:
        layer = o.data.color_attributes.new("Color", "FLOAT_COLOR", "CORNER")
    solid = linear(color) if isinstance(color, str) else None
    for polygon in o.data.polygons:
        for loop in polygon.loop_indices:
            normal = o.data.corner_normals[loop].vector
            position = o.data.vertices[o.data.loops[loop].vertex_index].co
            layer.data[loop].color = solid or color(position, normal)
    o.data.materials.clear()
    o.data.materials.append(MATERIAL)
    return o


def ramp(low, high, bottom, top, speckle=0.0):
    """A vertical gradient that also follows the light, for a hand-painted look."""
    a, b = linear(low), linear(high)

    def color(p, n):
        t = (p.z - bottom) / (top - bottom) * 0.6 + (n.z + 1) * 0.2
        return mix(a, b, t + noise.noise(p * 4) * speckle)

    return color


def shade(o, smooth):
    for p in o.data.polygons:
        p.use_smooth = smooth
    return o


def box(at, size, color, turn=(0, 0, 0), bevel=0.03):
    bpy.ops.mesh.primitive_cube_add(size=1, location=at, rotation=[math.radians(a) for a in turn])
    o = bpy.context.object
    o.scale = size
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    if bevel:
        apply_modifier(o, "BEVEL", width=bevel, segments=1)
    return paint(shade(o, False), color)


def cylinder(at, bottom, top, height, color, sides=16, bevel=0.0, smooth=False):
    """at is the middle of the base."""
    bpy.ops.mesh.primitive_cone_add(
        vertices=sides,
        radius1=bottom,
        radius2=top,
        depth=height,
        location=Vector(at) + Vector((0, 0, height / 2)),
    )
    o = bpy.context.object
    bpy.ops.object.transform_apply(location=True)
    if bevel:
        apply_modifier(o, "BEVEL", width=bevel, segments=2, limit_method="ANGLE")
    if smooth:
        bpy.ops.object.shade_smooth_by_angle(angle=math.radians(40))
    return paint(o, color)


def lump(at, radius, color, amount=0.12, detail=3, scale=(1, 1, 1), smooth=True):
    """A sphere with bumps."""
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=detail, radius=radius)
    o = bpy.context.object
    seed = Vector((random.random() * 50, 0, 0))
    for v in o.data.vertices:
        v.co *= 1 + noise.noise(v.co * (2.2 / radius) + seed) * amount
        v.co = Vector([a * b for a, b in zip(v.co, scale)]) + Vector(at)
    return paint(shade(o, smooth), color)


def finish(name, pieces):
    activate(pieces[0])
    for o in pieces:
        o.select_set(True)
    if len(pieces) > 1:
        bpy.ops.object.join()
    o = bpy.context.object
    o.name = o.data.name = name
    props.append(o)


# Trees
LEAF_DARK, LEAF_LIGHT = "2f7d4a", "9bd35c"
foliage = ramp(LEAF_DARK, LEAF_LIGHT, -0.6, 0.85, 0.15)
finish(
    "leaves",
    [
        lump((0, 0, 0), 0.62, foliage, 0.16),
        lump((-0.42, 0.14, -0.16), 0.4, foliage, 0.16),
        lump((0.34, -0.3, -0.2), 0.4, foliage, 0.16),
        lump((0.1, 0.36, -0.12), 0.4, foliage, 0.16),
        lump((-0.12, -0.36, 0.08), 0.36, foliage, 0.16),
        lump((-0.05, 0.05, 0.42), 0.4, foliage, 0.16),
    ],
)
bark = ramp("5f3b26", "a8744a", 0, 1.1, 0.25)
trunk = fuse(
    [
        *chain(
            [
                ((0, 0, 0), 0.17),
                ((0.02, 0, 0.35), 0.115),
                ((0, 0.02, 0.8), 0.1),
                ((0, 0, 1.15), 0.09),
            ],
            6,
        ),
        *chain([((0, 0, 0.7), 0.06), ((0.27, -0.03, 1.15), 0.05)], 5),
        *[
            piece
            for a in (0.4, 2.3, 4.2)
            for piece in chain(
                [((0, 0, 0.12), 0.09), ((math.cos(a) * 0.27, math.sin(a) * 0.27, 0), 0.045)], 5
            )
        ],
    ],
    "trunk",
    420,
    4,
    0.03,
)
finish("trunk", [paint(trunk, bark)])


def skirt(radius, height, seed):
    """One layer of a pine: a cone with a drooping, uneven hem."""
    random.seed(seed)
    sides, rows = 18, 4
    mesh = bmesh.new()
    rings = []
    for row in range(1, rows + 1):
        t = row / rows
        ring = []
        for i in range(sides):
            a = math.tau * i / sides
            wave = 1 + (0.13 if i % 2 else -0.05) * t * t + random.uniform(-0.03, 0.03) * t
            r = radius * t**0.85 * wave
            z = height * (1 - t) - (0.07 if i % 2 else 0) * t * t * height
            ring.append(mesh.verts.new((math.cos(a) * r, math.sin(a) * r, z)))
        rings.append(ring)
    tip = mesh.verts.new((0, 0, height))
    low = mesh.verts.new((0, 0, height * 0.18))
    for i in range(sides):
        j = (i + 1) % sides
        mesh.faces.new((rings[0][i], rings[0][j], tip))
        for a, b in zip(rings, rings[1:]):
            mesh.faces.new((b[i], b[j], a[j], a[i]))
        mesh.faces.new((rings[-1][j], rings[-1][i], low))
    data = bpy.data.meshes.new("skirt")
    mesh.to_mesh(data)
    mesh.free()
    o = bpy.data.objects.new("skirt", data)
    bpy.context.scene.collection.objects.link(o)
    a, b, under = linear("23694f"), linear("6cbf74"), linear("1b5443")

    def color(p, n):
        edge = Vector((p.x, p.y)).length / radius
        return under if n.z < -0.2 else mix(a, b, edge * 0.75 + n.z * 0.15)

    return paint(shade(o, True), color)


for name, radius, height, seed in (
    ("pine_a", 0.82, 0.95, 1),
    ("pine_b", 0.64, 0.85, 2),
    ("pine_c", 0.44, 0.78, 3),
):
    finish(name, [skirt(radius, height, seed)])

random.seed(11)
bush = ramp("2f7d4a", "8fcb58", 0, 0.65, 0.2)
pieces = [
    lump((0, 0, 0.28), 0.36, bush, 0.16, 2),
    lump((0.32, 0.08, 0.2), 0.26, bush, 0.16, 2),
    lump((-0.3, -0.06, 0.2), 0.27, bush, 0.16, 2),
]
for a in range(7):
    p = Vector((math.cos(a * 0.9) * 0.34, math.sin(a * 0.9) * 0.3 - 0.04, 0.34 + 0.1 * (a % 3)))
    pieces.append(paint(shade(blob(p, 0.035, 8), True), "ff8f7a"))
for o in pieces[3:]:
    activate(o)
    bpy.ops.object.transform_apply(location=True)
finish("bush", pieces)


# Ground cover, used in large numbers
def tuft(blades, height, seed):
    random.seed(seed)
    mesh = bmesh.new()
    for _ in range(blades):
        a = random.uniform(0, math.tau)
        base = Vector((random.uniform(-0.07, 0.07), random.uniform(-0.07, 0.07), 0))
        side = Vector((math.cos(a), math.sin(a), 0)) * 0.022
        lean = Vector((-math.sin(a), math.cos(a), 0)) * random.uniform(-0.1, 0.1)
        h = height * random.uniform(0.6, 1)
        middle = base + lean * 0.4 + Vector((0, 0, h * 0.55))
        points = [base - side, base + side, middle + side * 0.7, middle - side * 0.7]
        v = [mesh.verts.new(p) for p in points]
        tip = mesh.verts.new(base + lean + Vector((0, 0, h)))
        mesh.faces.new(v)
        mesh.faces.new((v[3], v[2], tip))
    data = bpy.data.meshes.new("tuft")
    mesh.to_mesh(data)
    mesh.free()
    o = bpy.data.objects.new("tuft", data)
    bpy.context.scene.collection.objects.link(o)
    a, b = linear("63ad45"), linear("b4e06a")
    paint(o, lambda p, n: mix(a, b, p.z / height))
    for p in o.data.polygons:
        p.use_smooth = True
    # Lit like the ground below it, so no blade looks dark from behind
    o.data.normals_split_custom_set([(0, 0, 1)] * len(o.data.loops))
    return o


finish("grass", [tuft(6, 0.26, 5)])
for name, petal, heart in (
    ("flower_white", "fdf8ee", "ffc93c"),
    ("flower_purple", "a894f0", "ffe28a"),
):
    pieces = [tuft(2, 0.16, 8), cylinder((0, 0, 0), 0.012, 0.01, 0.24, "5fa848", 4)]
    for i in range(5):
        a = i * math.tau / 5
        o = blob((math.cos(a) * 0.055, math.sin(a) * 0.055, 0.245), (0.042, 0.034, 0.014), 6)
        o.rotation_euler = (0, 0, a)
        activate(o)
        bpy.ops.object.transform_apply(location=True, rotation=True)
        pieces.append(paint(o, petal))
    o = blob((0, 0, 0.255), (0.028, 0.028, 0.02), 6)
    bpy.ops.object.transform_apply(location=True)
    pieces.append(paint(o, heart))
    finish(name, pieces)
cap = ramp("c23c3f", "ff7a62", 0.2, 0.4)
o = blob((0, 0, 0.19), (0.17, 0.17, 0.14), 16)
bpy.ops.object.transform_apply(location=True)
for v in o.data.vertices:
    v.co.z = max(v.co.z, 0.185)
pieces = [
    paint(shade(o, True), cap),
    cylinder((0, 0, 0), 0.06, 0.045, 0.2, "f6ead2", 10, smooth=True),
]
for x, y, z in ((0.0, -0.08, 0.31), (0.09, 0.03, 0.3), (-0.09, 0.04, 0.295), (-0.02, 0.12, 0.275)):
    spot = blob((x, y, z), (0.03, 0.03, 0.014), 8)
    bpy.ops.object.transform_apply(location=True)
    pieces.append(paint(spot, "fff4e4"))
finish("mushroom", pieces)


# Rocks
def rock_color(p, n):
    stone = mix(linear("6f7285"), linear("b9bac6"), n.z * 0.5 + 0.45 + noise.noise(p * 3) * 0.3)
    return mix(
        stone, linear("7fbb55"), smoothstep(0.55, 0.85, n.z + noise.noise(p * 5) * 0.35) * 0.9
    )


random.seed(4)
rock = lump((0, 0, 0), 0.58, "ffffff", 0.7, 2, (1.05, 0.95, 0.78), False)
apply_modifier(rock, "BEVEL", width=0.03, segments=1)
finish("rock", [paint(rock, rock_color)])


# Islands
def island(name, width, depth, floating, path=None, corner=0.32):
    """A flat grassy top with a soft outline, a hanging lip of turf and layered cliffs."""
    sides, rings = 112, 22
    seed = Vector((width * 7.3, depth * 3.1, 0))
    mesh = bmesh.new()
    colors = {}
    grass, sunny = linear("62ad44"), linear("a2d85d")
    sand, soil, rock_dark = linear("d9b981"), linear("a9744d"), linear("6b4a45")

    def outline(a, scale=1.0):
        power = 2 / corner / 2
        c, s = math.cos(a), math.sin(a)
        r = (abs(c) ** (2 * power) + abs(s) ** (2 * power)) ** (-1 / (2 * power))
        wobble = 1 + noise.noise(Vector((c, s, 0)) * 2.4 + seed) * 0.03
        return Vector((c * r * width / 2, s * r * depth / 2, 0)) * scale * wobble

    def ground(p):
        color = mix(
            grass, sunny, 0.5 + noise.noise(p * 0.32 + seed) * 0.75 + noise.noise(p * 1.7) * 0.14
        )
        if path:
            distance = min(
                (p - a.lerp(b, max(0, min(1, (p - a).dot(b - a) / (b - a).length_squared)))).length
                for a, b in zip(path, path[1:])
            )
            distance += noise.noise(p * 1.3) * 0.3
            color = mix(color, sand, smoothstep(1.15, 0.75, distance))
        return color

    def add(p, color):
        v = mesh.verts.new(p)
        colors[v] = color
        return v

    center = add((0, 0, 0), ground(Vector((0, 0, 0))))
    loops = []
    for ring in range(1, rings + 1):
        t = ring / rings
        loops.append(
            [add(p := outline(math.tau * i / sides, t * 0.985), ground(p)) for i in range(sides)]
        )
    edge = []
    for i in range(sides):
        edge.append(
            add(outline(math.tau * i / sides) + Vector((0, 0, -0.1)), mix(sunny, grass, 0.35))
        )
    loops.append(edge)
    lip = []
    for i in range(sides):
        drip = 0.3 + 0.16 * math.sin(i * 1.9) + 0.12 * math.sin(i * 0.77 + 2)
        lip.append(
            add(
                outline(math.tau * i / sides, 0.996) + Vector((0, 0, -drip - 0.08)),
                mix(grass, linear("3f8240"), 0.75),
            )
        )
    loops.append(lip)
    bottom = -4.6 if floating else -2.6
    steps = 7
    for step in range(steps + 1):
        t = step / steps
        z = -0.36 + (bottom + 0.36) * t
        taper = 0.972 - (0.88 * t**1.7 if floating else 0.05 * t)
        loop = []
        for i in range(sides):
            a = math.tau * i / sides
            chunk = noise.cell(Vector((i / 5 + seed.x, step * 0.61, 0))) * 0.055
            p = outline(a, taper * (1 - abs(chunk) * (0.2 + t))) + Vector(
                (0, 0, z + chunk * 0.9 * (step > 0))
            )
            band = mix(soil, rock_dark, t * 0.75 + (0.22 if step % 2 else 0) + chunk * 2.5)
            loop.append(add(p, band))
        loops.append(loop)
    for i in range(sides):
        j = (i + 1) % sides
        mesh.faces.new((center, loops[0][i], loops[0][j]))
        for a, b in zip(loops, loops[1:]):
            mesh.faces.new((a[i], b[i], b[j], a[j]))
    mesh.faces.new(reversed(loops[-1]))
    mesh.verts.index_update()
    by_index = [colors[v] for v in mesh.verts]
    data = bpy.data.meshes.new(name)
    mesh.to_mesh(data)
    mesh.free()
    o = bpy.data.objects.new(name, data)
    bpy.context.scene.collection.objects.link(o)
    layer = data.color_attributes.new("Color", "FLOAT_COLOR", "CORNER")
    for loop in data.loops:
        layer.data[loop.index].color = by_index[loop.vertex_index]
    data.materials.append(MATERIAL)
    for p in data.polygons:
        p.use_smooth = p.center.z > -0.3
    finish(name, [o])


def route(*points):
    # Godot's z is Blender's -y
    return [Vector((x, -z, 0)) for x, z in points]


island(
    "island_home",
    26,
    20,
    False,
    route((0, 6.5), (0, 2), (1.6, -2), (3.2, -6), (5, -7.6), (5, -10)),
    0.27,
)
island("island_meadow", 16, 10, False, route((0, 5.2), (0, 2), (2.4, 0), (6, 0)))
island("island_crystal", 8, 8, True, route((-1.6, 0), (0, -0.4), (0, -4.2)), 0.42)
island("island_finish", 10, 10, True, route((0, 5.2), (0, -0.4)), 0.42)
island("island_start", 12, 9, False, route((-4, 1), (0, 1), (6.2, 0.2)), 0.3)
island("island_step", 2.7, 2.7, True, None, 0.4)
island("island_end", 4.8, 4.8, True, None, 0.42)

# Woodwork
WOOD, PLANK, DARK = "b98452", "d9ab72", "7a4f33"


def grain(color):
    a, b = linear(color), linear(DARK)
    return lambda p, n: mix(
        a, b, 0.1 + max(0, noise.noise(Vector((p.x * 1.5, p.y * 6, p.z * 9)))) * 0.55
    )


random.seed(9)
pieces = [
    box((-0.7, 0, 0.6), (0.13, 0.13, 1.2), grain(DARK), (0, 2, 0)),
    box((0.7, 0, 0.6), (0.13, 0.13, 1.2), grain(DARK), (0, -2, 0)),
]
pieces.append(box((0, -0.06, 1.35), (2.24, 0.12, 1.06), grain(WOOD), (0, 0.6, 0), 0.04))
pieces.append(box((0, -0.12, 1.35), (2.04, 0.08, 0.86), PLANK, (0, 0.6, 0), 0.02))
finish("sign", pieces)
pieces = []
for i, y in enumerate((-0.36, 0, 0.36)):
    pieces.append(
        box((0, y, -0.02 * (i % 2)), (2.7, 0.33, 0.13), grain(WOOD), (0, 0, (-1) ** i * 1.2))
    )
finish("bridge_planks", pieces)
finish(
    "fence_post",
    [
        box((0, 0, 0.55), (0.2, 0.2, 1.1), grain(DARK), bevel=0.04),
        box((0, 0, 1.12), (0.27, 0.27, 0.08), grain(WOOD)),
    ],
)
crate = [box((0, 0, 0), (0.86, 0.86, 0.86), grain(PLANK))]
for a, b in ((-1, -1), (1, -1), (-1, 1), (1, 1)):
    crate.append(box((a * 0.42, b * 0.42, 0), (0.14, 0.14, 0.98), grain(WOOD), bevel=0.02))
    crate.append(box((0, a * 0.42, b * 0.42), (0.98, 0.14, 0.14), grain(WOOD), bevel=0.02))
    crate.append(box((a * 0.42, 0, b * 0.42), (0.14, 0.98, 0.14), grain(WOOD), bevel=0.02))
finish("crate", crate)


# Stonework
def masonry(p, n):
    return mix(linear("8d8fa3"), linear("cfd0da"), 0.35 + n.z * 0.3 + noise.noise(p * 2.5) * 0.45)


def bricks(radius, height, rows, count, at=0.0, color=masonry):
    out = []
    for row in range(rows):
        for i in range(count):
            a = math.tau * (i + 0.5 * (row % 2)) / count
            h = height / rows
            tone = random.uniform(-0.09, 0.09)
            size = (math.tau * radius / count * 0.96, 0.22, h * 0.95)
            o = box(
                (math.cos(a) * radius, math.sin(a) * radius, at + h * (row + 0.5)),
                size,
                color,
                (0, 0, math.degrees(a) + 90),
                0.02,
            )
            for loop in o.data.color_attributes["Color"].data:
                loop.color = [c * (1 + tone * 2) for c in loop.color[:3]] + [1]
            out.append(o)
    return out


slab = [box((0, 0, -0.2), (2.96, 2.76, 0.36), masonry, bevel=0.06)]
for x, y in ((-1.2, -1.1), (1.2, -1.1), (-1.2, 1.1), (1.2, 1.1)):
    slab.append(box((x, y, -0.2), (0.62, 0.62, 0.44), "8f7fe6", bevel=0.05))
slab.append(box((0, 0, -0.02), (1.1, 1.1, 0.06), "ffc93c", (0, 0, 45), 0.02))
finish("platform", slab)
pillar = [
    box(
        (0, 0, 0.35 + i * 0.68),
        (0.7 - i * 0.02, 0.7 - i * 0.02, 0.66),
        masonry,
        (0, 0, (-1) ** i * 2),
        0.05,
    )
    for i in range(4)
]
pillar += [
    box((0, 0, 2.82), (0.94, 0.94, 0.2), masonry, bevel=0.05),
    box((0, 0, 3.0), (0.6, 0.6, 0.18), masonry, bevel=0.05),
]
finish("pillar", pillar)
basin = bricks(1.48, 0.5, 2, 16)
basin += [
    cylinder((0, 0, 0), 1.42, 1.42, 0.3, masonry, 24),
    cylinder((0, 0, 0.2), 0.3, 0.2, 0.95, masonry, 10, 0.02),
]
basin += [cylinder((0, 0, 1.12), 0.2, 0.52, 0.2, masonry, 14, 0.02)]
finish("fountain", basin)
tower = [cylinder((0, 0, -1.8), 1.0, 0.86, 3.6, masonry, 14)]
for z in (-1.75, -0.9, -0.05, 0.8, 1.35):
    r = 1.0 - (z + 1.8) / 3.6 * 0.14
    for i in range(6):
        if random.random() < 0.75:
            a = random.uniform(0, math.tau)
            tower.append(
                box(
                    (math.cos(a) * r, math.sin(a) * r, z + 0.2),
                    (0.42, 0.14, 0.24),
                    masonry,
                    (0, 0, math.degrees(a) + 90),
                    0.03,
                )
            )
for a in (-0.9, 0.9, 2.6):
    at = (math.sin(a) * 0.9, -math.cos(a) * 0.9, 0.55)
    tower.append(box(at, (0.4, 0.2, 0.62), "5e6079", (0, 0, math.degrees(a)), 0.05))
    tower.append(
        box(
            [c * 1.04 for c in at[:2]] + [0.55],
            (0.26, 0.2, 0.46),
            "ffd98a",
            (0, 0, math.degrees(a)),
            0.04,
        )
    )
tower.append(box((0, -0.97, -1.25), (0.72, 0.18, 1.1), "5e6079", bevel=0.08))
tower.append(box((0, -1.02, -1.3), (0.54, 0.16, 0.98), grain(WOOD), bevel=0.06))
finish("tower", tower)
rim = [cylinder((0, 0, -0.15), 0.98, 1.12, 0.3, masonry, 14)]
for i in range(10):
    a = math.tau * i / 10
    rim.append(
        box(
            (math.cos(a) * 1.02, math.sin(a) * 1.02, 0.24),
            (0.32, 0.22, 0.26),
            masonry,
            (0, 0, math.degrees(a) + 90),
        )
    )
finish("rim", rim)
roof_low, roof_high = linear("5a4bb8"), linear("a99bf2")
roof = []
for i in range(5):
    t = i / 5
    layer = cylinder(
        (0, 0, -0.75 + t * 1.6), 1.28 * (1 - t) + 0.02, 1.28 * (1 - t) * 0.62, 0.42, "ffffff", 14
    )
    roof.append(
        paint(layer, lambda p, n, k=i: mix(roof_low, roof_high, 0.15 + k * 0.12 + n.z * 0.5))
    )
roof.append(cylinder((0, 0, 0.8), 0.03, 0.02, 0.7, "e9edf8", 6))
flag = box((0.27, 0, 1.36), (0.5, 0.03, 0.26), "ffc93c", bevel=0.01)
roof.append(flag)
finish("roof", roof)

# Lantern
iron = "3d3f57"
finish(
    "lamp_post",
    [
        cylinder((0, 0, 0), 0.17, 0.12, 0.12, iron, 10, 0.02),
        cylinder((0, 0, 0.1), 0.055, 0.045, 1.12, iron, 8),
        cylinder((0, 0, 1.18), 0.09, 0.17, 0.07, iron, 6),
        cylinder((0, 0, 1.6), 0.25, 0.05, 0.16, iron, 6),
        cylinder((0, 0, 1.75), 0.03, 0.02, 0.07, iron, 6),
        *[
            box((math.cos(a) * 0.155, math.sin(a) * 0.155, 1.42), (0.03, 0.03, 0.38), iron, bevel=0)
            for a in [math.tau * i / 6 for i in range(6)]
        ],
    ],
)

# Coin: a raised rim around the logo's cube
gold = lambda p, n: mix(linear("e8961c"), linear("ffd95a"), 0.5 + n.z * 0.3 + abs(n.y) * 0.4)  # noqa: E731
bpy.ops.mesh.primitive_torus_add(
    major_segments=28, minor_segments=8, major_radius=0.31, minor_radius=0.05
)
o = shade(bpy.context.object, True)
coin = [paint(o, gold), cylinder((0, 0, -0.035), 0.3, 0.3, 0.07, gold, 28)]
for side in (1, -1):
    for k in range(3):
        a = math.radians(30 + 120 * k)
        b, c, d = (a, a + math.radians(60), a + math.radians(120))
        r = 0.17
        z = side * 0.055
        points = [(0, 0), *[(math.cos(x) * r, math.sin(x) * r) for x in (b, c, d)]]
        data = bpy.data.meshes.new("face")
        order = (0, 1, 2, 3) if side > 0 else (3, 2, 1, 0)
        data.from_pydata([(x * 0.93, y * 0.93, z) for x, y in points], [], [order])
        face = bpy.data.objects.new("face", data)
        bpy.context.scene.collection.objects.link(face)
        coin.append(paint(face, ("fff0b0", "f0a52a", "ffcf4a")[k]))
finish("coin", coin)

# Slime
jelly = ramp("6d3fc0", "cda6ff", -0.45, 0.5)
body = blob((0, 0, 0), (0.52, 0.52, 0.5), 28)
for v in body.data.vertices:
    v.co.z = max(v.co.z, -0.44)
    if v.co.z < 0:
        v.co.x *= 1 + 0.12 * (-v.co.z / 0.44)
        v.co.y *= 1 + 0.12 * (-v.co.z / 0.44)
finish("slime", [paint(shade(body, True), jelly)])

# Clouds
for name, seed in (("cloud_a", 1), ("cloud_b", 6)):
    random.seed(seed)
    puffs = [
        blob(
            (
                x * 1.05 - 2.1,
                random.uniform(-0.3, 0.3),
                random.uniform(0, 0.4) + (0.55 if 0 < x < 4 else 0),
            ),
            random.uniform(0.75, 1.25),
        )
        for x in range(5)
    ]
    puffs.append(blob((0.2, 0.2, 1.1), 1.0))
    puffs.append(blob((0, 0, 0), (2.7, 0.95, 0.55)))
    cloud = fuse(puffs, name, 900, 4, 0.12)
    finish(
        name, [paint(cloud, lambda p, n: mix(linear("c3d4f4"), linear("ffffff"), 0.55 + n.z * 0.6))]
    )

for o in props:
    o.location = (0, 0, 0)
activate(props[0])
for o in props:
    o.select_set(True)
bpy.ops.export_scene.gltf(
    filepath=str(HERE / "props.glb"),
    export_format="GLB",
    use_selection=True,
    export_yup=True,
    export_animations=False,
)
for o in props:
    o.data.calc_loop_triangles()
print("TRIANGLES", {o.name: len(o.data.loop_triangles) for o in props})

if PREVIEW:
    scene = bpy.context.scene
    x = y = tallest = 0.0
    for o in sorted(props, key=lambda o: max(o.dimensions)):
        w = max(o.dimensions.x, o.dimensions.y) + 0.5
        k = min(1, 2.4 / w)
        if x + w * k > 16:
            x, y = 0, y + tallest + 0.4
            tallest = 0
        o.scale = (k,) * 3
        low = min(v.co.z for v in o.data.vertices)
        o.location = (x + w * k / 2, y, -low * k)
        x += w * k
        tallest = max(tallest, 2.2)
    camera = bpy.data.objects.new("Camera", bpy.data.cameras.new("Camera"))
    scene.collection.objects.link(camera)
    scene.camera = camera
    camera.data.type = "ORTHO"
    camera.data.ortho_scale = 17.5
    target = Vector((8, y / 2, 0.8))
    camera.location = target + Vector((0, -16, 13))
    camera.rotation_euler = (target - camera.location).to_track_quat("-Z", "Y").to_euler()
    light = bpy.data.lights.new("Sun", "SUN")
    light.energy = 3
    sun = bpy.data.objects.new("Sun", light)
    sun.rotation_euler = (0.75, 0.1, -0.6)
    scene.collection.objects.link(sun)
    world = bpy.data.worlds.new("World")
    scene.world = world
    world.use_nodes = True
    next(n for n in world.node_tree.nodes if n.type == "BACKGROUND").inputs[0].default_value = (
        0.35,
        0.42,
        0.55,
        1,
    )
    scene.view_settings.view_transform = "Standard"
    scene.render.resolution_x, scene.render.resolution_y = 1700, 1100
    scene.render.filepath = PREVIEW
    bpy.ops.render.render(write_still=True)
