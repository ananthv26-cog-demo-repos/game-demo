# /// script
# requires-python = ">=3.10"
# dependencies = ["numpy==2.2.6", "shapely==2.1.2", "pillow==11.3.0"]
# ///
"""uv run tools/bake_sidewalks.py after baking the DataSF city archive."""
import json
import math
import random
import struct
import zlib
from collections import defaultdict
from pathlib import Path

from PIL import Image
from shapely import LineString, Point, Polygon, STRtree

CITY = Path(__file__).resolve().parents[1] / "assets/city"
CELL = 80
TREE, LAMP, HYDRANT, RACK, BENCH, DOCK, BINS, PLANTER, SHADE = range(9)
# Half lengths along the street, including space to approach each object.
SPACE = (1.5, 0.6, 0.65, 0.55, 1.12, 0.5, 0.9, 0.8, 1.72)
POLK = LineString([(-2449, -563), (-2380, -148), (-2212, 863), (-2159, 1172)])


def reservations():
    # Authored plazas, venue approaches, Market tram corridor and Marina Boulevard.
    sites = [
        Point(x, z).buffer(radius) for x, z, radius in [
            (0, 0, 210), (-1337, -643, 55), (-981, -875, 45),
            (-2144, 3288, 100), (-2821, 3870, 180), (-959, 1835, 90),
            (-6555, -1301, 210),
        ]
    ]
    sites += [
        LineString([(0, 0), (-1101, 1108)]).buffer(22),
        LineString([(-4660, -1152), (-4160, -1235)]).buffer(70),
        LineString([(-2194, -820), (-2050, -844)]).buffer(33),
    ]
    # Leave gaps around North Beach's individually placed Hyde/Lombard trees and lamps.
    east = complex(0.98653, -0.16358)
    for axis, origin, steps in [
        (-1j * east, -2194.49-819.92j, range(-176, 203, 27)),
        (east, -2049.57-843.73j, range(19, 630, 27)),
    ]:
        for side in (-6.6, 6.6):
            for i in steps:
                for offset in (0, 6):
                    p = origin + axis * complex(i + offset, side)
                    sites.append(Point(p.real, p.imag).buffer(2.5))
    return STRtree(sites)


def unpack(f):
    _, size = struct.unpack("<II", f.read(8))
    return json.loads(zlib.decompress(f.read(size)))


def read_city():
    buildings = []
    with (CITY / "city.sfdata").open("rb") as f:
        _, size = struct.unpack("<II", f.read(8))
        f.seek(size, 1)
        network = unpack(f)
        if network["osm"]:
            raise ValueError("Use the distributable DataSF bake.")
        while f.read(8):
            for _, rings in unpack(f):
                buildings.append(Polygon(rings[0]))
    return STRtree([LineString(line) for line in network["roads"]]), STRtree(buildings)


def pavement(mask, pos):
    # Match ground.gdshader's linear sampling of the red channel (2 m texels).
    u, v = (pos.real + 8192) / 2 - 0.5, (pos.imag + 4096) / 2 - 0.5
    x, z = math.floor(u), math.floor(v)
    if not (0 <= x < 4607 and 0 <= z < 4607):
        return False
    a, b = u - x, v - z
    top = mask[x, z] * (1 - a) + mask[x + 1, z] * a
    bottom = mask[x, z + 1] * (1 - a) + mask[x + 1, z + 1] * a
    return top * (1 - b) + bottom * b < 0.40 * 255


def bake():
    roads, walls = read_city()
    mask = Image.open(CITY / "cover.png").getchannel("R").load()
    reserved = reservations()
    cells = defaultdict(list)
    rng = random.Random(2084)
    for index, road in enumerate(roads.geometries):
        if not 33 < road.length < 320:
            continue
        # Reject ramps, bends, and switchbacks; don't approximate curves by chords.
        start, end = complex(*road.coords[0]), complex(*road.coords[-1])
        if road.length - abs(end - start) > 0.02:
            continue
        along = (end - start) / abs(end - start)
        retail = POLK.distance(road.centroid) < 5
        for side in (-1, 1):
            outward = along * (side * 1j)
            yaw = math.atan2(-outward.real, -outward.imag)
            phase = rng.randrange(4)
            last_seat = -100
            distance = rng.uniform(13, 18)
            while distance < road.length - 13:
                base = start + along * distance
                distance += rng.uniform(6, 9) if retail else rng.uniform(7, 12)
                phase = (phase + 1) % 4
                # 8 m streets and 13 m arterials share the same centerline format.
                # Check the street-facing edge, keeping paired pieces in one row.
                curb = base + outward * 6.4
                for _ in range(5):
                    if pavement(mask, curb - outward * 0.5):
                        break
                    curb += outward * 0.5
                point = Point(curb.real, curb.imag)
                if len(roads.query(point, "dwithin", distance=11)) != 1:
                    continue
                if len(reserved.query(point, "dwithin", distance=2)):
                    continue
                setback = point.distance(walls.geometries[walls.nearest(point)])
                if not 1.62 < setback < 10:
                    continue
                if phase == 0:
                    kind = LAMP
                elif phase == 2 or rng.random() < 0.23:
                    kind = TREE
                else:
                    kind = rng.choice([HYDRANT, PLANTER, BENCH, RACK, DOCK, BINS] if retail
                                      else [HYDRANT, PLANTER, TREE, BENCH, RACK, BINS, DOCK])
                if kind == BENCH and distance - last_seat < 20:
                    kind = RACK
                items = [(curb, kind)]
                if kind == DOCK:
                    items.append((curb + along * 1.1, DOCK))
                elif kind == BENCH and rng.random() < 0.55:
                    items.append((curb + along * 2, PLANTER))
                # Set furniture back against the shop rather than in the walking lane.
                edge = None
                if 2.75 < setback < 6 and rng.random() < (0.82 if retail else 0.27):
                    edge = curb + outward * (setback - 0.54)
                    if kind not in (TREE, BENCH) and distance - last_seat > 20:
                        items.append((edge, rng.choice([SHADE, BENCH])))
                    elif kind != PLANTER:
                        items.append((edge, PLANTER))
                for pos, fixture in items:
                    delta = SPACE[fixture] * along
                    inner = pos - outward * 0.5
                    if not all(pavement(mask, p) for p in (pos, inner - delta, inner, inner + delta)):
                        continue
                    span = LineString([(p.real, p.imag) for p in (pos - delta, pos + delta)])
                    clearance = 0.44 if pos == edge else 1.68
                    if len(walls.query(span, "dwithin", distance=clearance)):
                        continue
                    radius = max(10, abs(pos - base) + 2)
                    if any(other != index for other in roads.query(span, "dwithin", distance=radius)):
                        continue
                    if len(reserved.query(span, "intersects")):
                        continue
                    if fixture in (SHADE, BENCH):
                        last_seat = distance
                    cell = math.floor(pos.real / CELL), math.floor(pos.imag / CELL)
                    cells[cell].append((pos.real, pos.imag, yaw, fixture))

    # Signed cell keys, count, then (world X, Z, yaw, model). Only nearby cells
    # need decoding, and the game never has to walk building polygons.
    with (CITY / "sidewalks.sfdata").open("wb") as f:
        for cell, items in sorted(cells.items()):
            f.write(struct.pack("<hhH", *cell, len(items)))
            for record in items:
                f.write(struct.pack("<fffB", *record))
    print(sum(map(len, cells.values())), "fixtures in", len(cells), "cells")


if __name__ == "__main__":
    bake()
