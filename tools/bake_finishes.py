"""Blender 4.3: blender -b -t 1 -P tools/bake_finishes.py"""
from math import cos, pi, sin
from pathlib import Path

import bpy
from mathutils import noise


SIZE = 512
OUT = Path(__file__).resolve().parents[1] / "assets/textures/metal/finishes.png"


def bake():
    # Sample a torus to match values and slopes across both tile boundaries.
    circle = [(cos(i * 2 * pi / SIZE), sin(i * 2 * pi / SIZE)) for i in range(SIZE)]
    data = []
    for c, s in circle:
        for x, y in circle:
            p = ((1.6 + 0.55 * c) * x, (1.6 + 0.55 * c) * y, 0.55 * s)
            grain = noise.noise(tuple(v * 64 for v in p))
            wear = noise.fractal(p, 1.0, 2.0, 6)
            dust = noise.fractal(tuple(v * 7 for v in p), 0.8, 2.0, 4)
            powder = 0.58 + 0.12 * grain + 0.09 * dust + 0.09 * wear
            lacquer = 0.32 + 0.047 * grain + 0.045 * dust
            data.extend((powder, lacquer, 0.5 + 0.6 * wear, 1.0))
    image = bpy.data.images.new("Finishes", SIZE, SIZE, alpha=False, is_data=True)
    image.pixels.foreach_set(data)
    image.filepath_raw = str(OUT)
    image.file_format = "PNG"
    image.save()


if __name__ == "__main__":
    bake()
