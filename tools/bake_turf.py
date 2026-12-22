"""Blender 4.3: blender -b -t 6 --python tools/bake_turf.py

Bake curved rye and dry thatch onto the CC0 Leafy Grass soil. The output
is a 5 m repeat, not an in-game mesh. See assets/credits/golden_gate_marina.md.
"""

from pathlib import Path
from tempfile import TemporaryDirectory

import bpy
import numpy as np

ROOT = Path(__file__).resolve().parents[1]
SIZE = 2048
TILE = 5


def blades():
    rng = np.random.default_rng(1419)
    roots = rng.uniform(0, TILE, (19000, 2))
    # Keep large colour swaths out of the repeat; the shader places them in world space.
    vigor = np.clip(rng.normal(0.82, 0.25, len(roots)), 0.18, 1.3)
    tone = np.clip(rng.normal(0.48, 0.19, len(roots)), 0.1, 0.9)
    fans = np.column_stack((roots, vigor, tone, np.arange(len(roots))))
    copies = []
    for dx in [-TILE, 0, TILE]:
        for dy in [-TILE, 0, TILE]:
            shifted = fans + [dx, dy, 0, 0, 0]
            copies.append(shifted[(abs(shifted[:, :2] - TILE / 2) < TILE / 2 + 0.28).all(axis=1)])
    x, y, vigor, tone, ids = np.repeat(np.concatenate(copies), 8, axis=0).T
    # Draw the same blade parameters for copies of a fan across the tile seam.
    params = rng.random((len(fans), 8, 6))[ids[::8].astype(int)].reshape(-1, 6)
    angle, width, length, height, twist, shade = params.T
    angle = angle * 2 * np.pi
    length = (0.048 + length * 0.12) * vigor
    width = 0.0022 + 0.0031 * width
    height = (0.035 + 0.097 * height) * vigor
    rows, colors = [], []
    for t, taper in [(0.0, 0.72), (0.38, 1.0), (0.74, 0.58), (1.0, 0.03)]:
        bend = angle + t * (twist - 0.5)
        reach = length * t**1.45
        z = height * np.sin(t * 2.08)
        for side in [-1, 1]:
            w = width * taper * side
            rows.append(
                np.stack(
                    (
                        x + reach * np.cos(bend) + 0.04 * t * t - w * np.sin(bend),
                        y + reach * np.sin(bend) + w * np.cos(bend),
                        z + w * (twist - 0.5),
                    ),
                    axis=1,
                )
            )
            colors.append(np.clip(tone + 0.42 * (shade - 0.5) + 0.36 * (t - 0.5), 0.04, 0.98))
    mesh = bpy.data.meshes.new("Coastal rye")
    verts = np.stack(rows, axis=1).reshape(-1, 3)
    quads = np.arange(len(x))[:, None, None] * 8 + np.array([0, 2, 4])[None, :, None] + [0, 2, 3, 1]
    mesh.from_pydata(verts.tolist(), [], quads.reshape(-1, 4).tolist())
    attr = mesh.attributes.new("straw", "FLOAT", "POINT")
    attr.data.foreach_set("value", np.stack(colors, axis=1).astype("f").ravel())
    return mesh


def pixels(image):
    rgba = np.empty((SIZE, SIZE, 4), dtype="f")
    image.pixels.foreach_get(rgba.ravel())
    return rgba


def bake():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    mesh = blades()
    scene.collection.objects.link(bpy.data.objects.new("Rye", mesh))
    material = bpy.data.materials.new("Normal XY and straw")
    mesh.materials.append(material)
    material.use_nodes = True
    nodes, link = material.node_tree.nodes, material.node_tree.links.new
    tone = nodes.new("ShaderNodeAttribute")
    tone.attribute_name = "straw"
    normal = nodes.new("ShaderNodeSeparateXYZ")
    link(nodes.new("ShaderNodeNewGeometry").outputs["Normal"], normal.inputs[0])
    packed = nodes.new("ShaderNodeCombineXYZ")
    for i in (0, 1):
        link(normal.outputs[i], packed.inputs[i])
    link(tone.outputs["Fac"], packed.inputs[2])
    emission = nodes.new("ShaderNodeEmission")
    link(packed.outputs[0], emission.inputs[0])
    link(emission.outputs[0], nodes["Material Output"].inputs["Surface"])
    bpy.ops.object.camera_add(location=(TILE / 2, TILE / 2, 2))
    scene.camera = bpy.context.object
    scene.camera.data.type = "ORTHO"
    scene.camera.data.ortho_scale = TILE
    scene.render.engine = "CYCLES"
    scene.render.film_transparent = True
    scene.cycles.samples = 6
    scene.cycles.use_denoising = False
    scene.render.resolution_x = scene.render.resolution_y = SIZE
    scene.render.image_settings.file_format = "OPEN_EXR"
    scene.render.image_settings.color_mode = "RGBA"
    with TemporaryDirectory() as tmp:
        scene.render.filepath = tmp + "/rye.exr"
        bpy.ops.render.render(write_still=True)
        return pixels(bpy.data.images.load(scene.render.filepath))


def composite(rye):
    alpha = rye[:, :, 3:]
    tone = rye[:, :, 2:3] / np.maximum(0.001, alpha)
    # Occlusion from nearby foliage, wrapping the filter at the tile edge.
    density = alpha
    for step in (1, 2, 4, 8):
        for axis in (0, 1):
            density = 0.5 * density + 0.25 * (
                np.roll(density, step, axis) + np.roll(density, -step, axis)
            )
    for suffix in ("diff", "nor_gl", "arm"):
        image = bpy.data.images.load(str(ROOT / f"tools/turf_source/meadow_{suffix}.jpg"))
        image.colorspace_settings.name = "Non-Color"
        rgb = pixels(image)
        base = rgb[:, :, :3]
        if suffix == "diff":
            straw = [0.22, 0.31, 0.18] + tone**1.4 * [0.65, 0.44, 0.32]
            base[:] = base * (1 - alpha) * (1 - 0.34 * density) + straw * alpha
        elif suffix == "nor_gl":
            xy = (base[:, :, :2] - 0.5) * (1 - alpha) * 0.67 + rye[:, :, :2] * 0.38
            base[:, :, :2] = 0.5 + xy
            base[:, :, 2] = 0.5 + np.sqrt(np.maximum(0, 0.25 - (xy * xy).sum(axis=2)))
        else:
            base[:, :, :1] = (base[:, :, :1] * (1 - alpha) + alpha * (0.68 + 0.31 * tone)) * (
                1 - 0.19 * density
            )
            base[:, :, 1:2] = 0.74 + 0.19 * base[:, :, 1:2] - 0.06 * alpha
            base[:, :, 2] = 0
        image.pixels.foreach_set(rgb.ravel())
        image.filepath_raw = str(ROOT / f"assets/textures/presidio/meadow_{suffix}.jpg")
        image.file_format = "JPEG"
        image.save()


composite(bake())
