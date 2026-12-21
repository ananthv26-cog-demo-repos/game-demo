# /// script
# requires-python = ">=3.10"
# dependencies = ["numpy==2.2.6", "shapely==2.1.2", "pyproj==3.7.1", "pillow==11.3.0"]
# ///
"""Run after bake_city.py. SFMTA supply estimates, not individual legal spaces."""
import json
import math
import random
import struct
import sys
import zlib
from collections import defaultdict
from pathlib import Path
from urllib.request import urlretrieve

import numpy as np
import shapely as geo
from PIL import Image, ImageChops, ImageDraw
from pyproj import Transformer

CITY = Path(__file__).resolve().parents[1] / "assets/city"
UTM = Transformer.from_crs(4326, 26910, always_xy=True)
CELL = 64
# Keep the six free-roam EVs and their door landings clear.
RESERVED = [(-6555, -1301), (-6521, -1237), (-4480, -1177),
            (-1337, -643), (-64, 73), (-2153, 3279)]


def records(cache, file, query):
    path = cache / file
    if not path.exists():
        urlretrieve(f"https://data.sf.gov/resource/{query}&$limit=50000", path)
    rows = json.loads(path.read_bytes())
    if len(rows) >= 50000:
        raise ValueError("DataSF response truncated")
    return rows


def unpack(f):
    _, length = struct.unpack("<II", f.read(8))
    return json.loads(zlib.decompress(f.read(length)))


def obstacles():
    with (CITY / "city.sfdata").open("rb") as f:
        _, length = struct.unpack("<II", f.read(8))
        f.seek(length, 1)
        network = unpack(f)
        if network["osm"]:
            raise ValueError("Expected DataSF streets")
        roads = [geo.LineString(path) for path in network["roads"]]
        buildings = []
        while f.read(8):
            for _, rings in unpack(f):
                if len(rings[0]) >= 3:
                    buildings.append(geo.Polygon(rings[0]))
    return geo.STRtree(roads), geo.STRtree(buildings)


def bake(cache):
    counts = {r["cnn"]: int(r["prkg_sply"]) for r in records(
        cache, "counts.json", "9ivs-nf5y.json?$select=cnn,prkg_sply") if r.get("prkg_sply")}
    streets = records(cache, "streets.json",
                      "3psu-pn9h.json?$select=streetname,oneway,layer,classcode,cnn,line&$where=active=true")
    roads, buildings = obstacles()
    cells = defaultdict(bytearray)
    lanes = Image.new("L", (9216, 9216))
    draw = ImageDraw.Draw(lanes)
    for r in sorted(streets, key=lambda row: row["cnn"]):
        supply = counts.get(r["cnn"], 0)
        if (not 0 < supply < 5555 or r["layer"] != "STREETS"
                or r.get("oneway") not in ("B", "T", "F")
                or r["streetname"] in ("MARKET ST", "THE EMBARCADERO")):
            continue
        # Require a straight block matching the game's existing survey.
        coords = r["line"]["coordinates"]
        x, y = UTM.transform(*zip(*coords))
        points = np.round(np.column_stack((np.array(x) - 553287.75292, 4183185.00560 - np.array(y))), 2)
        start, end = points[[0, -1]]
        length = np.linalg.norm(end - start)
        if length < 30 or geo.hausdorff_distance(geo.LineString(points), geo.LineString([start, end])) > 0.25:
            continue
        line = geo.LineString(points)
        hits = roads.query(line)
        match = hits[geo.equals(roads.geometries[hits], line)]
        if len(match) != 1:
            continue
        source = match[0]
        rng = random.Random(r["cnn"])
        along = (end - start) / length
        right = np.array([-along[1], along[0]])
        bays = int((length - 28) / 6.25) + 1
        occupied = min(round(supply * rng.uniform(0.75, 0.97)), 2 * bays)
        slots = rng.sample(range(2 * bays), occupied)
        stagger = min(2.1, (length - 27 - (bays - 1) * 6.25) / 2)
        for slot in slots:
            side = 1 if slot < bays else -1
            forward = along * (side if r["oneway"] == "B" else (1 if r["oneway"] == "F" else -1))
            distance = length / 2 + (slot % bays - (bays - 1) / 2) * 6.25
            distance += side * stagger + rng.uniform(-0.32, 0.32)
            p = start + along * distance + side * right * rng.uniform(4.42, 4.49)
            center = geo.Point(p)
            if any(math.dist(p, q) < 9 for q in RESERVED):
                continue
            if len(buildings.query(center, predicate="dwithin", distance=3)):
                continue
            if any(roads.query(center, predicate="dwithin", distance=13) != source):
                continue
            yaw = math.atan2(-forward[0], -forward[1]) + rng.uniform(-0.013, 0.013)
            model = rng.choices(range(4), weights=[30, 36, 26, 8])[0]
            paint = rng.randrange(4 if model == 3 and rng.random() < 0.65 else 16)
            cell = tuple(np.floor(p / CELL).astype(int))
            local = np.rint((p - np.array(cell) * CELL) * 1000)
            cells[cell] += struct.pack("<HHhBB", *local.astype(int), round(yaw * 10000), model, paint)
            # Extend narrow asphalt masks under both wheels, not the Jolt heightfield.
            draw.line([tuple(q + (8192, 4096)) for q in points], 255, 13)
    with (CITY / "parking.sfdata").open("wb") as out:
        for cell, data in sorted(cells.items()):
            out.write(struct.pack("<hhH", *cell, len(data) // 8))
            out.write(data)
    cover = Image.open(CITY / "cover.png")
    red, green, blue = cover.split()
    mask = ImageChops.lighter(red, lanes.resize(cover.size, Image.Resampling.BOX))
    Image.merge("RGB", (mask, green, blue)).save(CITY / "cover.png")
    print(len(cells), "cells;", sum(map(len, cells.values())) // 8, "parked vehicles")


if __name__ == "__main__":
    bake(Path(sys.argv[1]))
