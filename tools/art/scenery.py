"""Sculpts the meadow pieces and exports each as its own GLB.

Run: tools/art-venv/bin/python tools/art/scenery.py game/assets/meadow
Vertex colours carry the paint, so the game can tint pieces without textures.
"""

import math
import os
import sys

import bpy  # must come first: it provides bmesh
import bmesh
import numpy as np


def noise3(p, seed=0):
    """Smooth value noise in -1..1."""
    p = np.asarray(p, float) + seed * 17.13
    i = np.floor(p).astype(np.int64)
    f = p - i
    f = f * f * (3 - 2 * f)
    out = np.zeros(len(p))
    for c in range(8):
        o = np.array([c & 1, c >> 1 & 1, c >> 2 & 1])
        k = i + o
        h = (k[:, 0] * 374761393 + k[:, 1] * 668265263 + k[:, 2] * 2147483647) & 0xFFFFFFFF
        h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
        out += ((h ^ (h >> 16)) & 0xFFFF) / 65535 * np.prod(np.where(o, f, 1 - f), axis=1)
    return out * 2 - 1


def fractal(p, seed=0, octaves=4):
    return sum(noise3(np.asarray(p) * 2**k, seed + k) * 0.5**k for k in range(octaves))


def build(name, verts, faces, colours, rough=0.6, closed=True):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(np.asarray(verts).tolist(), [], faces)
    bm = bmesh.new()
    bm.from_mesh(mesh)
    if closed:
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
    col = np.column_stack([np.asarray(colours), np.ones(len(verts))])
    mesh.color_attributes.new("Col", "FLOAT_COLOR", "POINT").data.foreach_set("color", col.ravel())
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    mat.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = rough
    mesh.materials.append(mat)
    ob = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(ob)
    return ob


def lathe(profile, sides=72):
    """Spin a (radius, height) profile around z."""
    profile = np.asarray(profile, float)
    a = np.linspace(0, 2 * math.pi, sides, endpoint=False)
    v = np.stack([np.outer(profile[:, 0], np.cos(a)), np.outer(profile[:, 0], np.sin(a)), np.repeat(profile[:, 1:2], sides, 1)], -1)
    f = [
        (i * sides + k, i * sides + (k + 1) % sides, (i + 1) * sides + (k + 1) % sides, (i + 1) * sides + k)
        for i in range(len(profile) - 1)
        for k in range(sides)
    ]
    return v.reshape(-1, 3), f


def mushroom(seed, cap_colour, height=2.2, width=1.25):
    rng = np.random.default_rng(seed)
    # Stem: a fat bottom, a waist and a flare under the cap.
    t = np.linspace(0, 1, 40)
    stem, sf = lathe(np.column_stack([0.34 - 0.20 * np.sin(t * 2.4) + 0.16 * (1 - t) ** 3, t * height]))
    bend = 0.28 * (stem[:, 2] / height) ** 2
    stem[:, 0] += bend
    stem += 0.02 * noise3(stem * [6, 6, 1.2], seed)[:, None]
    cream = np.array([0.98, 0.90, 0.74])
    sc = cream * (0.72 + 0.28 * np.clip(stem[:, 2:3] / height * 1.4, 0, 1))

    a = np.linspace(0, math.pi / 2, 110)
    top = np.column_stack([width * np.sin(a) ** 0.92, 0.85 * width * np.cos(a) ** 0.85])
    u = np.linspace(1, 0.16, 34)
    under = np.column_stack([width * u, -0.05 - 0.16 * width * np.sin(u * math.pi) * u + 0.14 * (1 - u)])
    cap, cf = lathe(np.vstack([top, under]), 288)
    n_top = len(top) * 288
    ring = np.arctan2(cap[:, 1], cap[:, 0])
    cc = np.tile(np.asarray(cap_colour, float), (len(cap), 1))
    cc *= (0.72 + 0.34 * np.clip(cap[:, 2:3] / (0.85 * width), 0, 1))
    gills = 0.5 + 0.5 * np.cos(ring * 48)
    cc[n_top:] = np.array([1.0, 0.80, 0.62]) * (0.55 + 0.4 * gills[n_top:, None])
    cap[n_top:, 2] -= 0.03 * gills[n_top:]
    # Raised cream spots.
    dirs = cap[:n_top] / np.maximum(np.linalg.norm(cap[:n_top], axis=1, keepdims=True), 1e-6)
    spots = [np.array([0.05, -0.1, 1.0])]
    while len(spots) < 15:
        s = rng.normal(size=3)
        s[2] = abs(s[2]) * 0.8 + 0.12
        s /= np.linalg.norm(s)
        if all(np.dot(s, q / np.linalg.norm(q)) < 0.86 for q in spots):
            spots.append(s)
    for s in spots:
        s = s / np.linalg.norm(s)
        r = rng.uniform(0.13, 0.27)
        d = np.linalg.norm(dirs - s, axis=1) / r
        k = np.clip((1.0 - d) / 0.18, 0, 1)
        k = k * k * (3 - 2 * k)
        cap[:n_top] += dirs * (0.05 * k * np.sqrt(np.clip(1 - 0.6 * d**2, 0, 1)))[:, None]
        cc[:n_top] = cc[:n_top] * (1 - k[:, None]) + np.array([1.0, 0.96, 0.86]) * k[:, None]
    cap += 0.03 * fractal(cap * 1.4, seed)[:, None] * [1, 1, 0.6]
    cap[:, 0] += 0.28
    cap[:, 2] += height - 0.10
    build("Stem", stem, sf, sc, 0.7)
    build("Cap", cap, cf, cc, 0.32)


def rock(seed):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=6, radius=1)
    ob = bpy.context.object
    v = np.empty(len(ob.data.vertices) * 3)
    ob.data.vertices.foreach_get("co", v)
    v = v.reshape(-1, 3)
    faces = [tuple(p.vertices) for p in ob.data.polygons]
    bpy.data.objects.remove(ob)
    rng = np.random.default_rng(seed)
    d = v.copy()
    # Cut flat faces, then roughen: reads as stone rather than a potato.
    for _ in range(14):
        n = rng.normal(size=3)
        n /= np.linalg.norm(n)
        over = np.maximum(d @ n - rng.uniform(0.66, 0.9), 0)
        d -= 0.92 * over[:, None] * n
    d += v * (0.045 * fractal(v * 3, seed, 5))[:, None]
    d *= [1.25, 1.0, 0.78]
    grey = np.array([0.56, 0.55, 0.62]) * (0.82 + 0.25 * fractal(v * 4, seed + 9))[:, None]
    moss = np.clip((v[:, 2] - 0.35 + 0.35 * fractal(v * 3, seed + 3)) * 4, 0, 1)[:, None]
    build("Rock", d, faces, grey * (1 - moss) + np.array([0.36, 0.62, 0.16]) * moss, 0.85)


def flower(petal, centre):
    verts, faces, cols = [], [], []

    def add(v, f, c):
        base = len(verts)
        verts.extend(v)
        faces.extend([tuple(i + base for i in p) for p in f])
        cols.extend(np.tile(c, (len(v), 1)) if np.ndim(c) == 1 else c)

    t = np.linspace(0, 1, 10)
    v, f = lathe(np.column_stack([0.018 - 0.006 * t, t * 0.55]), 8)
    v[:, 0] += 0.06 * (v[:, 2] / 0.55) ** 2
    add(v, f, np.array([0.25, 0.55, 0.12]))
    for k in range(7):
        a = 2 * math.pi * k / 7
        s, w = np.meshgrid(np.linspace(0, 1, 9), np.linspace(-1, 1, 7), indexing="ij")
        width = 0.075 * np.sin(np.clip(s * 0.9 + 0.1, 0, 1) * math.pi) ** 0.6 * (0.5 + 0.7 * s)
        x, y = 0.03 + 0.20 * s, w * width
        z = 0.55 + 0.09 * np.sin(s * 2.2) - 0.05 * s + 0.03 * w**2
        p = np.stack([x * math.cos(a) - y * math.sin(a) + 0.06, x * math.sin(a) + y * math.cos(a), z], -1).reshape(-1, 3)
        quads = [(i * 7 + j, (i + 1) * 7 + j, (i + 1) * 7 + j + 1, i * 7 + j + 1) for i in range(8) for j in range(6)]
        add(p, quads, np.asarray(petal) * (0.65 + 0.4 * s.reshape(-1, 1)))
    b = np.linspace(0, math.pi / 2, 7)
    v, f = lathe(np.column_stack([0.062 * np.cos(b), 0.56 + 0.045 * np.sin(b)]), 16)
    v[:, 0] += 0.06
    add(v, f, np.asarray(centre))
    build("Flower", np.array(verts), faces, np.array(cols), 0.55, closed=False)


def export(folder, name, make, *args, **kw):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    make(*args, **kw)
    bpy.ops.export_scene.gltf(
        filepath=os.path.join(folder, name + ".glb"),
        export_format="GLB",
        export_vertex_color="ACTIVE",
        export_all_vertex_colors=True,
        export_yup=True,
        export_animations=False,
    )


if __name__ == "__main__":
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    export(out, "mushroom_red", mushroom, 1, (0.93, 0.13, 0.08))
    export(out, "mushroom_violet", mushroom, 2, (0.55, 0.20, 0.85), height=1.7, width=0.95)
    export(out, "mushroom_gold", mushroom, 3, (1.0, 0.58, 0.06), height=1.2, width=0.8)
    export(out, "rock_a", rock, 4)
    export(out, "rock_b", rock, 11)
    export(out, "flower_pink", flower, (1.0, 0.35, 0.62), (1.0, 0.80, 0.15))
    export(out, "flower_white", flower, (1.0, 0.97, 0.92), (1.0, 0.72, 0.10))
    export(out, "flower_blue", flower, (0.35, 0.55, 1.0), (1.0, 0.92, 0.45))
