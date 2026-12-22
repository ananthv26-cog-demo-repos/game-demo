"""Build a reusable Golden Gate tower elevation, in metres. Blender 4.3, front = -Y.

uv run --python 3.11 --with bpy==4.3.0 --with 'numpy<2' --with Pillow python -B tools/golden_gate_steel.py
Use --save-blend /tmp/gate.blend for an editable copy. Godot turns one elevation around
for the reverse face and shares both meshes across the two towers.
"""
import sys
from math import cos, pi, sin

import bpy
import numpy as np
from PIL import Image, ImageDraw, ImageFont

from mission_fronts import Batch, ROOT

TEXTURES = ROOT / "assets/textures/presidio"
RED, EDGE, OXIDE, ROOT_COAT = "bc4324", "dc5d32", "802e1e", "642f25"
IRON, BRONZE = "302e2a", "bd914e"
SIDES = (-1, 1)


def foundry_plate():
    image = Image.new("RGB", (768, 1024), "#253531")
    pen = ImageDraw.Draw(image)
    brass = "#edc680"
    for inset, weight in ((12, 12), (32, 3), (45, 3)):
        pen.rectangle((inset, inset, 767-inset, 1023-inset), outline=brass, width=weight)
    for y, size, text in [(140, 74, "GOLDEN GATE"), (219, 59, "B R I D G E"),
                          (784, 45, "SAN FRANCISCO"), (878, 72, "1 9 3 7")]:
        font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", size)
        pen.text((384, y), text, font=font, anchor="mm", fill=brass)
    for y in (296, 715, 953):
        pen.line((103, y, 665, y), fill=brass, width=5)
    for i in range(25):
        a = pi*i/24
        pen.line((384+146*cos(a), 598-146*sin(a), 384+275*cos(a), 598-275*sin(a)),
                 fill="#b38752", width=6)
    pen.pieslice((248, 462, 520, 734), 180, 360, fill=brass)
    for y in (622, 642, 662):
        pen.line([(110+x, y+4*sin(x/13)) for x in range(548)], fill=brass, width=6)
    image.save(TEXTURES / "gate_bronze.png")


def coating():
    """Periodic fields for fading paint, vertical wash and flecks of exposed primer."""
    rng = np.random.default_rng(1937)

    def field(w, h):
        data = np.pad(rng.normal(size=(h, w)).astype("f"), 1, mode="wrap")
        return np.asarray(Image.fromarray(data).resize(
            (1024, 1024), Image.Resampling.BICUBIC, box=(1, 1, w+1, h+1)))

    fade = field(8, 10)*0.55 + field(32, 38)*0.28 + field(128, 144)*0.17
    wash = field(90, 8)*0.52 + field(256, 14)*0.28 + field(512, 23)*0.2
    chip = field(45, 65)*0.32 + field(230, 300)*0.43 + field(1024, 1024)*0.25
    packed = 128 + np.stack((fade, wash, chip), axis=2)*76
    Image.fromarray(np.clip(packed, 0, 255).astype("uint8")).save(
        TEXTURES / "gate_coating.webp", lossless=True)


def portals(frame):
    for side in SIDES:
        x = side*16
        # Match the four setbacks of the existing tower legs.
        for bottom, top, width, z in [(6, 60, 8, 7), (60, 108, 6, 5.5),
                                      (108, 165, 5.15, 4.85), (165, 223, 4.65, 4.325)]:
            for edge in SIDES:
                frame.box(x+edge*width*.43, (bottom+top)/2, z+.285,
                          .56, top-bottom, .087, RED)
                frame.box(x+edge*width*.215, (bottom+top)/2, z+.09,
                          .125, top-bottom, .12, OXIDE)
            frame.box(x, top-.35, z+.325, width+.14, .7, .37, OXIDE)
            frame.box(x, top-.05, z+.42, width+.36, .16, .50, EDGE)
        # Crown ledges under the existing cable saddles.
        for y, w, z in [(221.2, 5.6, 4.94), (222.1, 6, 5.12), (223, 6.4, 5.30)]:
            frame.box(x, y, z, w, .82, z+.02, RED)
            frame.box(x, y+.36, z+.09, w+.14, .14, z+.11, EDGE)

    for y in (15, 38, 58, 98, 126, 154, 182, 211):
        for sign in SIDES:
            frame.box(0, y+sign*2.47, 3.29, 27, .34, .23, OXIDE)
            frame.box(0, y+sign*2.82, 3.57, 27, .14, .19, EDGE)
        for i in range(-6, 7):
            frame.box(i*2, y, 3.32, .13, 5.12, .27, RED)
            frame.box(i*2, y, 3.39, .26, 5.12, .09, RED)
        # Stepped haunches on the two ends of each box girder.
        for side in SIDES:
            for i in range(3):
                frame.box(side*(11.7-i*.42), y, 3.55-i*.08, .34, 5.19, .49-i*.08, EDGE)
            profile = [(0, -2.4), (2.4, -2.4), (2.4, 2.4), (0, 2.4), (-1.8, 0)]
            if side < 0:
                profile = [(-a, b) for a, b in reversed(profile)]
            frame.prism(profile, side*11.4, y, 3.37, .27, OXIDE, 0)
    # Inspection gallery on the first lintel above traffic.
    frame.box(0, 95.08, 4.62, 26, .27, 1.4, OXIDE)
    for y in (95.22, 95.83, 96.37):
        frame.box(0, y, 4.68, 26, .092, .13, EDGE)
    for x in range(-12, 13, 2):
        frame.box(x, 95.79, 4.64, .095, 1.17, .105, RED)
        frame.prism([(-.53, .06), (.53, .06), (0, .86)], x, 94.12, 4.39, 1.31, RED, 0)


def hardware(detail):
    # Rivets, lap splices and service hatches, kept behind the innermost existing flange.
    cap = [(.042*cos(i*pi/3), .042*sin(i*pi/3)) for i in range(6)]
    for side in SIDES:
        x = side*16
        for u in (-2.58, 0, 2.58):
            for i in range(44):
                for dx in (-.124, .124):
                    detail.prism(cap, x+u+dx, 65.3+.205*i, 5.779, .057, RED, 0)
        for y in (65.52, 69.8, 74.08, 78.36):
            for s in SIDES:
                detail.box(x+1.29*s, y, 5.59, 2.15, .39, .12, OXIDE)
                for i in range(10):
                    for dy in (-.108, .108):
                        detail.prism(cap, x+s*(.38+i*.202), y+dy, 5.63, .05, RED, 0)
        # Recessed bronze dedication on the walk side.
        offset = x-1.28*side
        detail.box(offset, 67.72, 5.64, 1.68, 2.17, .17, ROOT_COAT)
        detail.box(offset, 67.72, 5.69, 1.54, 2.02, .08, BRONZE)
        detail.box(offset, 67.72, 5.71, 1.45, 1.93, .04, IRON, 255)
        for s in SIDES:
            for t in SIDES:
                detail.prism(cap, offset+s*.648, 67.72+t*.894, 5.74, .045, BRONZE, 0)
        angle = side*pi/2

        def inner(z, y, front, w, h, d, color):
            detail.box(side*(13-front), y, z, w, h, d, color, angle=angle)

        inner(2.27, 66.82, .053, 1.74, 2.9, .08, ROOT_COAT)
        inner(2.27, 66.82, .112, 1.55, 2.74, .07, IRON)
        inner(2.27, 66.82, .138, 1.49, 2.68, .04, OXIDE)
        inner(2.27, 67.47, .16, 1.05, .64, .033, IRON)
        for i in range(7):
            inner(2.27, 67.19+i*.09, .21, 1.08, .048, .06, RED)
        for y in (65.91, 67.7):
            inner(1.52, y, .2, .17, .21, .08, IRON)
        inner(2.87, 66.58, .22, .094, .36, .1, BRONZE)
        for z in (.65, .85, 3.74, 3.94):
            inner(z, 73, .142, .093, 16, .115, ROOT_COAT)
        for y in (65.9, 68.5, 71.1, 73.7, 76.3, 78.9, 81):
            for z in (.75, 3.84):
                inner(z, y, .176, .46, .082, .19, RED)


if __name__ == "__main__":
    bpy.ops.wm.read_factory_settings(use_empty=True)
    foundry_plate()
    coating()
    frame, detail = Batch(), Batch()
    portals(frame)
    hardware(detail)
    frame.bake("Girders", bevel=True)
    detail.bake("Fasteners")
    if "--save-blend" in sys.argv:
        bpy.ops.wm.save_as_mainfile(filepath=sys.argv[sys.argv.index("--save-blend")+1])
    bpy.ops.export_scene.gltf(filepath=str(ROOT / "assets/models/landmarks/gate_steel.glb"),
                              export_apply=True, export_vertex_color="ACTIVE", export_materials="NONE")
