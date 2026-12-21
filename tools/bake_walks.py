# /// script
# requires-python = ">=3.10"
# dependencies = ["numpy==2.2.6", "rasterio==1.4.3", "shapely==2.1.2", "pyproj==3.7.1", "pillow==11.3.0", "scipy==1.15.3"]
# ///
"""uv run tools/bake_walks.py <bake_city cache> after a DataSF city bake."""
import argparse
import json
import struct
import zlib
from collections import defaultdict
from pathlib import Path

import numpy as np
import shapely as geo

from bake_city import ROOT, FRAME, city, pack, points

CITY = ROOT / "assets/city"
SHOPS = {"POLK ST", "COLUMBUS AVE", "MARKET ST", "MISSION ST", "GRANT AVE",
         "CHESTNUT ST", "UNION ST", "VALENCIA ST", "HAIGHT ST", "FILLMORE ST"}


def unpack(f):
    _, size = struct.unpack("<II", f.read(8))
    return zlib.decompress(f.read(size))


def buildings():
    lots = []
    with (CITY / "city.sfdata").open("rb") as f:
        unpack(f)
        if json.loads(unpack(f))["osm"]:
            raise ValueError("Expected DataSF city archive")
        while f.read(8):
            for _, rings in json.loads(unpack(f)):
                if len(rings[0]) >= 4:
                    lots.append(geo.Polygon(rings[0]))
    return geo.STRtree(lots)


def bake(cache):
    blocks = buildings()
    # Reserve room for the 36 cm walking lanes and resident collision capsules.
    walkable = FRAME.buffer(-0.7)
    junctions = defaultdict(set)
    segments = {}
    for shape, p in city(cache, "3psu-pn9h"):
        if p["layer"] != "STREETS" or not FRAME.contains(shape):
            continue
        line = points(shape)
        a, b = tuple(line[0]), tuple(line[-1])
        name = p["streetname"]
        for end in (a, b):
            junctions[end].add(name)
        # Don't bridge bends, split carriageways, switchbacks or freeway ramps.
        if not 23 < shape.length < 240 or len(geo.simplify(shape, 0.6).coords) != 2:
            continue
        segments[tuple(sorted((a, b)))] = (name, p["classcode"] != "5")

    cells = defaultdict(list)

    def store(a, b, spacing, wide=False):
        cell = np.floor((a + b) / 512).astype(int)
        cells[f"{cell[0]},{cell[1]}"].append([*np.round(a, 2), *np.round(b, 2), spacing, wide])

    for (a, b), (name, major) in sorted(segments.items()):
        start, end = np.array(a), np.array(b)
        length = np.linalg.norm(end - start)
        along = (end - start) / length
        across = np.array([-along[1], along[0]])
        busy = name in SHOPS
        width = 8.15 if major or busy else 7.5
        for side in (-1, 1):
            best = []
            # Trim projecting bays and try a narrower setback on tight blocks.
            for setback in (width, 6.85 if major else 6.5):
                offset = across * side * setback
                path = geo.LineString([start + along * 11 + offset, end - along * 11 + offset])
                if not blocks.query(path, predicate="dwithin", distance=20).size:
                    continue
                for i in blocks.query(path, predicate="dwithin", distance=0.85):
                    path = path.difference(blocks.geometries[i].buffer(0.85))
                runs = [r for r in geo.get_parts(path.intersection(walkable)) if r.length > 10]
                usable = sum(r.length for r in runs)
                if usable > sum(r.length for r in best) * 1.25:
                    best = runs
                if usable and usable >= length - 23:
                    break
            for run in best:
                wide = run.length >= 24 and not blocks.query(run, predicate="dwithin", distance=1.4).size
                store(*np.array(run.coords)[[0, -1]], 14 if busy else 27 if major else 38, wide)
        for corner, direction in ((a, along), (b, -along)):
            if len(junctions[corner]) < 2:
                continue
            center = corner + direction * 8.5
            for setback in (width, 6.7):
                left, right = center - across * setback, center + across * setback
                approach = direction * 9
                turn = geo.LineString([left + approach, left, right, right + approach])
                if (walkable.covers(turn)
                        and blocks.query(turn, predicate="dwithin", distance=18).size
                        and not blocks.query(turn, predicate="dwithin", distance=0.6).size):
                    # Encode the approach via winding: clockwise from the crossing.
                    store(*(right, left) if corner == a else (left, right), 0)
                    break
    (CITY / "walks.sfdata").write_bytes(pack(cells))
    print(sum(map(len, cells.values())), "sidewalk runs and crossings")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("cache", type=Path)
    bake(parser.parse_args().cache)
