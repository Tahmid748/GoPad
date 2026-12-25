"""Mesh building blocks shared by the Blender scripts in this folder."""

import bpy
from mathutils import Vector


def linear(hexa):
    channels = [int(hexa[i : i + 2], 16) / 255 for i in (0, 2, 4)]
    return [x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in channels] + [1]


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


def fuse(objects, name, faces, smooth=10, voxel=0.011):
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


def smoothstep(low, high, x):
    t = max(0, min(1, (x - low) / (high - low)))
    return t * t * (3 - 2 * t)
