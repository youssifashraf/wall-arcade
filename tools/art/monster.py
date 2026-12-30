"""Sculpts the Hungry Monster and exports it for Godot.

Run: tools/art-venv/bin/python tools/art/monster.py game/assets/monster.glb

The body is one closed surface. Its mouth is a fixed patch of that surface that
the "open" shape key pulls apart and pushes inwards, so lips, teeth and tongue
move together. Vertex colour: R mouth interior, G fur length, B belly.
UV and UV2.x hold the rest direction, which the fur shader uses to root hairs.
"""

import math
import sys

import bpy
import numpy as np

FACE = 72  # vertices along one edge of the starting cube
MOUTH_X, MOUTH_Z, MOUTH_W, MOUTH_H = 0.0, -0.16, 0.60, 0.17


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def mouth_coords(d):
    mx = (d[:, 0] - MOUTH_X) / MOUTH_W
    # Corners sit higher than the middle: a grin.
    mz = (d[:, 2] - MOUTH_Z - 0.10 * mx**2) / MOUTH_H
    m = np.sqrt(mx**2 + mz**2)
    return mx, mz, np.where(d[:, 1] < 0, m, 9.0)


def shape(d, opened):
    """Position on the body for unit directions d (front is -y, up is z)."""
    d = np.atleast_2d(np.asarray(d, float))
    p = d * np.array([1.0, 0.86, 1.12])
    p[:, 0] *= 1 + 0.16 * smooth(0.5, -0.9, d[:, 2])
    p[:, 1] *= 1 + 0.12 * smooth(0.5, -0.8, d[:, 2])

    mx, mz, m = mouth_coords(d)
    inside = m < 1
    stretch = 2.75 if opened else 0.16
    depth = 0.95 if opened else 0.10
    edge = np.where(inside, 1.0, np.exp(-0.62 * (np.minimum(m, 8) - 1)))
    lift = np.where(inside, mz, mz / np.maximum(m, 1e-6)) * MOUTH_H * (stretch - 1) * edge
    # The jaw drops more than the upper lip rises.
    front = smooth(0.0, -0.25, d[:, 1])
    p[:, 2] += lift * front * np.where(mz < 0, 1.0, 0.80)
    # Sit flat on the ground, whatever the jaw does.
    low = np.minimum(p[:, 2] + 0.80, 0)
    p[:, 2] = np.where(p[:, 2] < -0.80, -0.80 - 0.18 * (1 - np.exp(low / 0.18)), p[:, 2])
    bowl = np.sqrt(np.clip(1 - m**2, 0, 1))
    p[:, 1] += np.where(inside, depth * bowl, 0)
    # Puffy lips.
    lip = np.exp(-(((m - 1.12) / 0.16) ** 2))
    p[:, 1] -= 0.05 * lip
    return p


def cube_sphere(n):
    bpy.ops.mesh.primitive_cube_add(size=2)
    ob = bpy.context.object
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.subdivide(number_cuts=n - 1)
    bpy.ops.object.mode_set(mode="OBJECT")
    co = np.empty(len(ob.data.vertices) * 3)
    ob.data.vertices.foreach_get("co", co)
    c = np.tan(co.reshape(-1, 3) * math.pi / 4)  # evens out the cells
    return ob, c / np.linalg.norm(c, axis=1, keepdims=True)


def set_keys(ob, closed, opened):
    ob.shape_key_add(name="Basis")
    ob.data.shape_keys.key_blocks[0].data.foreach_set("co", closed.ravel())
    ob.data.vertices.foreach_set("co", closed.ravel())
    key = ob.shape_key_add(name="open")
    key.data.foreach_set("co", opened.ravel())
    ob.data.polygons.foreach_set("use_smooth", [True] * len(ob.data.polygons))
    ob.data.update()


def material(ob, name, colour, rough=0.5):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*colour, 1)
    bsdf.inputs["Roughness"].default_value = rough
    ob.data.materials.append(mat)


def make_body():
    ob, d = cube_sphere(FACE)
    ob.name = "Body"
    set_keys(ob, shape(d, False), shape(d, True))
    _, _, m = mouth_coords(d)
    mouth = smooth(1.02, 0.94, m)
    fur = smooth(1.05, 1.5, m) * (0.55 + 0.45 * smooth(-0.8, 0.2, d[:, 2]))
    for ex in (-0.36, 0.36):
        e = np.linalg.norm(d - np.array([ex, -0.80, 0.48]) / np.linalg.norm([ex, -0.80, 0.48]), axis=1)
        fur *= smooth(0.15, 0.25, e)
    belly = smooth(0.75, 0.35, np.hypot(d[:, 0] / 0.9, (d[:, 2] + 0.62) / 0.7)) * (d[:, 1] < 0)
    col = np.column_stack([mouth, fur, belly, np.ones(len(d))])
    ob.data.color_attributes.new("Col", "FLOAT_COLOR", "POINT").data.foreach_set("color", col.ravel())
    loops = np.empty(len(ob.data.loops), int)
    ob.data.loops.foreach_get("vertex_index", loops)
    for name, pair in (("UVMap", d[:, [0, 2]]), ("UV2", np.column_stack([d[:, 1], d[:, 1] * 0]))):
        layer = ob.data.uv_layers.get(name) or ob.data.uv_layers.new(name=name)
        uv = pair[loops] * 0.5 + 0.5
        layer.data.foreach_set("uv", uv.ravel())
    material(ob, "Body", (0.8, 0.1, 0.05))
    return ob


def tube(points, radii, sides=20):
    """A closed tapered tube through points."""
    P, verts, faces = np.asarray(points, float), [], []
    n = len(P)
    T = np.gradient(P, axis=0)
    T /= np.linalg.norm(T, axis=1, keepdims=True)
    side = np.cross(T[0], [0.3, 0.9, 0.1])
    for i in range(n):
        side = side - T[i] * np.dot(side, T[i])
        side /= np.linalg.norm(side)
        up = np.cross(T[i], side)
        for k in range(sides):
            a = 2 * math.pi * k / sides
            verts.append(P[i] + radii[i] * (math.cos(a) * side + math.sin(a) * up))
    for i in range(n - 1):
        for k in range(sides):
            a, b = i * sides + k, i * sides + (k + 1) % sides
            faces.append((a, b, b + sides, a + sides))
    faces.append(tuple(reversed(range(sides))))
    faces.append(tuple(range((n - 1) * sides, n * sides)))
    return np.array(verts), faces


def from_parts(name, parts, colour, rough):
    """Join (closed verts, opened verts, faces) parts into one keyed object."""
    closed, opened, faces, base = [], [], [], 0
    for a, b, f in parts:
        closed.append(a)
        opened.append(b)
        faces += [tuple(i + base for i in poly) for poly in f]
        base += len(a)
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(np.vstack(closed).tolist(), [], faces)
    ob = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(ob)
    set_keys(ob, np.vstack(closed), np.vstack(opened))
    material(ob, name, colour, rough)
    return ob


def lip_direction(mx, upper):
    mz = (1 if upper else -1) * math.sqrt(max(0.0, 1 - mx * mx)) * 0.93
    x = MOUTH_X + mx * 0.93 * MOUTH_W
    z = MOUTH_Z + 0.10 * mx**2 + mz * MOUTH_H
    return np.array([x, -math.sqrt(max(0.0, 1 - x * x - z * z)), z])


def make_teeth():
    parts = []
    for upper, row in (
        (True, [(-0.72, 0.20), (-0.45, 0.30), (-0.16, 0.20), (0.16, 0.20), (0.45, 0.30), (0.72, 0.20)]),
        (False, [(-0.58, 0.20), (-0.28, 0.17), (0.02, 0.15), (0.30, 0.17), (0.60, 0.20)]),
    ):
        for mx, size in row:
            d, way = lip_direction(mx, upper), -1 if upper else 1
            t = np.linspace(0, 1, 9)
            line = np.column_stack([0 * t, -0.05 * np.sin(t * 2.4), way * size * t])
            v, f = tube(line, 0.36 * size * np.sqrt(np.clip(1 - t**1.7, 0.004, 1)))
            root = np.array([0, 0.09, -way * 0.05])
            parts.append((v * [1, 1, 0.25] + shape(d, False)[0] + root + [0, 0.10, 0], v + shape(d, True)[0] + root, f))
    return from_parts("Teeth", parts, (0.95, 0.9, 0.78), 0.25)


def make_tongue():
    s = np.linspace(0, 1, 16)
    width = 0.27 * np.sqrt(np.clip(1 - (2 * np.abs(s - 0.42)) ** 4 * 0.75, 0.02, 1))
    line = np.column_stack([0 * s, 0.10 - 0.72 * s, -0.47 + 0.16 * np.sin(s * 2.6) - 0.10 * s])
    v, f = tube(line, width, 24)
    flat = v.copy()
    mid = np.repeat(line[:, 2], 24)
    flat[:, 2] = mid + (v[:, 2] - mid) * 0.42
    groove = np.exp(-((flat[:, 0] / 0.05) ** 2)) * (v[:, 2] > mid)
    flat[:, 2] -= 0.035 * groove
    shut = flat * [0.8, 0.55, 0.12] + [0, 0.22, -0.13]
    return from_parts("Tongue", [(shut, flat, f)], (0.85, 0.2, 0.28), 0.3)


def make_horns():
    parts = []
    for s in (-1, 1):
        t = np.linspace(0, 1, 40)
        a = 1.5 * t
        line = np.column_stack(
            [s * (0.50 + 0.42 * np.sin(a)), -0.05 - 0.12 * t, 0.80 + 0.62 * (1 - np.cos(a)) + 0.18 * t]
        )
        rad = 0.17 * (1 - t) ** 0.8 * (1 + 0.07 * np.sin(t * 46)) + 0.006
        v, f = tube(line, rad, 24)
        parts.append((v, v.copy(), f))
    return from_parts("Horns", parts, (0.93, 0.82, 0.6), 0.4)


def make_ball(name, colour, rough, scale=(1, 1, 1), n=24):
    ob, d = cube_sphere(n)
    ob.name = name
    ob.data.vertices.foreach_set("co", (d * np.array(scale)).ravel())
    ob.data.polygons.foreach_set("use_smooth", [True] * len(ob.data.polygons))
    ob.data.update()
    material(ob, name, colour, rough)
    return ob


def make_furry(name, scale, at, fur, bend=0.0):
    """A soft furry limb whose origin is its joint, ready to be rotated."""
    ob, d = cube_sphere(20)
    ob.name = name
    p = d * np.array(scale)
    p[:, 2] -= scale[2] * 0.8  # hangs from the joint
    p[:, 0] += bend * (p[:, 2] / scale[2]) ** 2
    ob.data.vertices.foreach_set("co", p.ravel())
    ob.data.polygons.foreach_set("use_smooth", [True] * len(ob.data.polygons))
    col = np.column_stack([0 * d[:, 0], np.full(len(d), fur), 0 * d[:, 0], 0 * d[:, 0] + 1])
    ob.data.color_attributes.new("Col", "FLOAT_COLOR", "POINT").data.foreach_set("color", col.ravel())
    loops = np.empty(len(ob.data.loops), int)
    ob.data.loops.foreach_get("vertex_index", loops)
    # Rest positions are scaled to body size so hairs keep the same thickness.
    q = d * np.array(scale)
    for uv_name, pair in (("UVMap", q[:, [0, 2]]), ("UV2", np.column_stack([q[:, 1], q[:, 1] * 0]))):
        layer = ob.data.uv_layers.get(uv_name) or ob.data.uv_layers.new(name=uv_name)
        layer.data.foreach_set("uv", (pair[loops] * 0.5 + 0.5).ravel())
    ob.data.update()
    material(ob, name, (0.8, 0.1, 0.05))
    ob.location = at
    return ob


def main(path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    make_body()
    make_teeth()
    make_tongue()
    make_horns()
    for s, side in ((-1, "R"), (1, "L")):
        eye = make_ball(f"Eye{side}", (1, 1, 1), 0.08, (0.25, 0.25, 0.25))
        eye.location = (s * 0.34, -0.60, 0.62)
        make_furry(f"Furry_Arm{side}", (0.17, 0.17, 0.42), (s * 1.02, -0.18, 0.05), 0.75, s * 0.12)
        make_furry(f"Furry_Foot{side}", (0.30, 0.42, 0.17), (s * 0.46, -0.52, -0.72), 0.5)
        brow = make_furry(f"Furry_Brow{side}", (0.23, 0.07, 0.055), (s * 0.35, -0.76, 0.95), 0.45)
        brow.rotation_euler = (0.0, s * 0.18, 0.0)
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        export_morph=True,
        export_morph_normal=True,
        export_vertex_color="ACTIVE",
        export_all_vertex_colors=True,
        export_yup=True,
        export_animations=False,
    )
    for ob in bpy.data.objects:
        print(ob.name, len(ob.data.vertices))


if __name__ == "__main__":
    main(sys.argv[1])
