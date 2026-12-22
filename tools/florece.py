"""uv run --python 3.11 --with bpy==4.3.0 --with 'numpy<2' tools/florece.py"""
from math import cos, sin, tau
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

OUT = Path(__file__).resolve().parents[1] / "assets/models/props"
verts, faces, colors = [], [], []
bpy.ops.wm.read_factory_settings(use_empty=True)


def lathe(profile, color, transform=Matrix.Identity(4), steps=32):
    """Closed cross-sections (axial offset, radius), local axis +Z."""
    base = len(verts)
    for row, (z, radius) in enumerate(profile):
        for i in range(steps):
            angle = tau * i / steps
            verts.append(transform @ Vector((cos(angle)*radius, sin(angle)*radius, z)))
            colors.append([*bytes.fromhex(color), 255])
            a = base + row * steps + i
            b = base + row * steps + (i + 1) % steps
            if row:
                faces.append((a - steps, b - steps, b, a))


def part(name):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    paint = mesh.color_attributes.new(name="Color", type="BYTE_COLOR", domain="POINT")
    for vertex, rgb in zip(paint.data, colors):
        vertex.color_srgb = [v / 255 for v in rgb]
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    verts.clear()
    colors.clear()
    faces.clear()


def export(name):
    bpy.ops.export_scene.gltf(filepath=str(OUT / (name + ".glb")), export_materials="NONE",
                              export_vertex_color="ACTIVE", export_all_vertex_colors=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)


def turn(angle, axis):
    return Matrix.Rotation(angle, 4, axis)


shift = Matrix.Translation
scale = lambda x, y, z: Matrix.Diagonal((x, y, z, 1))
front = turn(tau/4, 'X')
brass, ink, jade = "f9af66", "37465a", "2ea49e"
lathe([(0, .42), (.025, .46), (.084, .46), (.095, .44), (.095, 0)], ink, front, 72)
for r, h, c in [(.445, .09, brass), (.392, .1, jade), (.212, .125, brass), (.18, .15, ink)]:
    lathe([(.08, r), (h, r), (h+.01, r-.01), (h+.01, r-.025), (.08, r-.025)], c, front, 72)
for i in range(24):
    spoke = front @ turn(tau*i/24, 'Z')
    leaf = spoke @ shift((.21, 0, .13)) @ turn(1.45, 'Y') @ scale(.48, 1, 1)
    lathe([(0, .013), (.09, .036), (.15, .021), (.18, 0)], brass if i % 3 else jade, leaf, 10)
    lathe([(.09, .012), (.112, .012), (.112, 0)], ink, spoke @ shift((.43, 0, 0)), 6)
part("Housing")
lathe([(.13, .153), (.17, .153), (.194, .126), (.215, 0)], "ffffff", front, 48)
for i in range(12):
    t = front @ turn(tau*i/12, 'Z')
    lathe([(.1, .017), (.115, .017), (.116, 0)], "ffffff", t @ shift((.405, 0, 0)), 12)
part("Glass")
export("florece")


def oval(center, size, color, pitch=0):
    t = shift(center) @ turn(pitch, 'Y') @ scale(*size)
    lathe([(sin(i*tau/32), cos(i*tau/32)) for i in range(-8, 9)], color, t, 24)


def quill(t, length, width, color):
    lathe([(0, .03), (.27, .7), (.68, 1), (.95, .5), (1, 0)], color,
          t @ scale(width, .029, length), 10)


# A stepped gorget and long iridescent tail, like the painted silhouette.
oval((-.16, 0, -.07), (.69, .265, .31), "1468b4", -.53)
oval((.23, 0, .22), (.31, .26, .29), "23efdb")
oval((.32, 0, .08), (.16, .248, .16), "ff367a")
lathe([(0, .043), (.44, .024), (.95, 0)], "ffcc69", shift((.5, 0, .24)) @ turn(1.63, 'Y'))
for side in [-1, 1]:
    oval((.33, side*.25, .27), (.067, .028, .067), "091035")
    oval((.35, side*.276, .29), (.016, .009, .016), "ffffff")
for i in range(-3, 4):
    quill(shift((-.56, i*.034, -.29)) @ turn(-2.13 + i*.071, 'Y'), 1.08, .088, "18ebf5" if i%2 else "7262ff")
part("Body")
for side in [-1, 1]:
    for i in range(15):
        base = shift((-.15, side*.18, .05)) @ turn(-side*.42, 'X') @ turn(.26-i*.112, 'Y')
        quill(base, 1.52-i*.059, .086, ["4dfbe6", "0ab2fa", "a6ffff"][i%3])
        quill(base @ shift((0, side*.04, 0)), .73-i*.027, .055, "2455cc" if i%2 else "ff5991")
    part("NearWing" if side < 0 else "FarWing")
export("sunbird")
