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
from shapely.affinity import rotate, translate

CITY = Path(__file__).resolve().parents[1] / "assets/city"
UTM = Transformer.from_crs(4326, 26910, always_xy=True)
CELL = 64
# Keep the six free-roam EVs and their door landings clear.
RESERVED = [(-6555, -1301), (-6521, -1237), (-4463.78, -1176.34),
            (-1337.82, -647.90), (-64, 73), (-2153.51, 3272.79)]
# Mission Print (7.6 m outside the shop) and North Beach visit (15 m west of Hyde).
SCRIPTED_STARTS = [(-2137.198, 3279.416), (-2209.288, -817.466)]
# On foot, at the east end of the Fog Court walk in North Beach.
FOG_COURT = (-2047.685, -809.289)
# The ground shader paints the first 16 m red. Allow half a van plus jitter.
SETBACK = 19.0
PITCH = 6.25
HYDE_TOP = np.array([-2194.49, -819.92])
HYDE_NORTH = np.array([-0.163578, -0.98653])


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
        # Project Aurora's red curb opposite Taller Colibrí onto its parking line.
        red = geo.LineString([(10, 7.5), (16, 7.5)])
        buildings = [translate(rotate(red, -0.082, (0, 0), use_radians=True), -2145.884, 3264.677)]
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
    occupied_cells = defaultdict(list)
    sparse_runs = []
    lanes = Image.new("L", (9216, 9216))
    draw = ImageDraw.Draw(lanes)

    def park(p, forward, rng, *, vehicle=None):
        if any(math.dist(p, q) < 9 for q in RESERVED):
            return False
        if buildings.query(geo.Point(p), predicate="dwithin", distance=3).size:
            return False
        yaw = math.atan2(-forward[0], -forward[1]) + rng.uniform(-0.013, 0.013)
        model = rng.choices(range(4), weights=[30, 36, 26, 8])[0]
        paint = rng.randrange(4 if model == 3 and rng.random() < 0.65 else 16)
        if vehicle is not None:
            model, paint = vehicle
        # Consume the slot's random draws before removing it so the rest of the block stays put.
        if math.dist(p, FOG_COURT) < 3 or any(math.dist(p, q) < 9 for q in SCRIPTED_STARTS):
            return False
        cell = tuple(np.floor(p / CELL).astype(int))
        occupied_cells[cell].append(p)
        local = np.rint((p - np.array(cell) * CELL) * 1000)
        cells[cell] += struct.pack("<HHhBB", *local.astype(int), round(yaw * 10000), model, paint)
        return True

    for r in sorted(streets, key=lambda row: row["cnn"]):
        supply = counts.get(r["cnn"], 0)
        if (not 0 < supply < 5555 or r["layer"] not in ("STREETS", "PARKS_NPS_PRESIDIO")
                or r.get("oneway") not in ("B", "T", "F")
                or r["streetname"] in ("MARKET ST", "THE EMBARCADERO")):
            continue
        # Match the game's existing survey before choosing straight or sparse rows.
        coords = r["line"]["coordinates"]
        x, y = UTM.transform(*zip(*coords))
        points = np.round(np.column_stack((np.array(x) - 553287.75292, 4183185.00560 - np.array(y))), 2)
        start, end = points[[0, -1]]
        length = np.linalg.norm(end - start)
        hyde = r["cnn"] in ("7137000", "7138000")
        if length < 2 * SETBACK and not hyde:
            continue
        line = geo.LineString(points)
        hits = roads.query(line)
        match = hits[geo.equals(roads.geometries[hits], line)]
        if len(match) != 1:
            continue
        source = match[0]
        if r["layer"] != "STREETS" or geo.hausdorff_distance(line, geo.LineString([start, end])) > 0.25:
            if r["classcode"] in ("4", "5"):
                sparse_runs.append((r, points, source, supply))
            continue
        rng = random.Random(r["cnn"])
        along = (end - start) / length
        right = np.array([-along[1], along[0]])
        # Between Union and Green, three alternating T junctions split Hyde
        # into 18–34 m pieces. Only the curb opposite each mouth continues.
        # Project onto the district's straight cable-car deck (streets.gd).
        if hyde:
            # Northbound survey: Russell opens west, Warner and Delgado east.
            runs = [(start, -1), (end, 1)] if r["cnn"] == "7137000" else [(end, -1)]
            east = np.array([-HYDE_NORTH[1], HYDE_NORTH[0]])
            for junction, side in runs:
                distance = (junction - HYDE_TOP) @ HYDE_NORTH
                curb = HYDE_TOP + HYDE_NORTH * distance + east * side * 4.45
                for offset in (-PITCH / 2, PITCH / 2):
                    park(curb + HYDE_NORTH * offset, HYDE_NORTH * side, rng)
            continue
        bays = int((length - 2 * SETBACK) / PITCH) + 1
        occupied = min(round(supply * rng.uniform(0.75, 0.97)), 2 * bays)
        slots = rng.sample(range(2 * bays), occupied)
        stagger = min(2.1, (length - 2 * SETBACK - (bays - 1) * PITCH) / 2)
        for slot in slots:
            side = 1 if slot < bays else -1
            forward = along * (side if r["oneway"] == "B" else (1 if r["oneway"] == "F" else -1))
            distance = length / 2 + (slot % bays - (bays - 1) / 2) * PITCH
            distance += side * stagger + rng.uniform(-0.32, 0.32)
            p = start + along * distance + side * right * rng.uniform(4.42, 4.49)
            center = geo.Point(p)
            if any(roads.query(center, predicate="dwithin", distance=13) != source):
                continue
            if park(p, forward, rng):
                # Extend narrow asphalt masks under both wheels, not the Jolt heightfield.
                draw.line([tuple(q + (8192, 4096)) for q in points], 255, 13)
    # West Beach has no surveyed curb in front of Breakwater. Back into the
    # flat east pull-in, leaving the promenade, foot patrol and west EV exit open.
    rng = random.Random("WestBeach")
    for x, vehicle in [(-6536, (0, 0)), (-6532, (1, 3))]:
        if not park(np.array([x, -1305]), (0, 1), rng, vehicle=vehicle):
            raise ValueError("West Beach pull-in obstructed")
    draw.rectangle([(x + 8192, z + 4096) for x, z in [(-6540, -1309), (-6529, -1299)]], 255)

    # Curved streets can still have long straight stretches. Fill only gaps
    # between existing rows, with the full intersection setback at each bend.
    for r, points, source, supply in sparse_runs:
        rng = random.Random(r["cnn"])
        for start, end in zip(points, points[1:]):
            length = np.linalg.norm(end - start)
            if length < 2 * SETBACK or not supply:
                continue
            along = (end - start) / length
            right = np.array([-along[1], along[0]])
            for distance in np.arange(SETBACK, length - SETBACK, PITCH):
                center = start + along * distance
                x, z = np.floor(center / CELL).astype(int)
                if any(math.dist(center, q) < 38 for i in range(x - 1, x + 2)
                       for j in range(z - 1, z + 2) for q in occupied_cells.get((i, j), ())):
                    continue
                for side in (1, -1):
                    p = center + right * side * 4.45
                    if any(roads.query(geo.Point(p), predicate="dwithin", distance=13) != source):
                        continue
                    direction = side if r["oneway"] == "B" else (1 if r["oneway"] == "F" else -1)
                    if park(p, along * direction, rng, vehicle=(rng.randrange(3), rng.randrange(4))):
                        draw.line([tuple(q + (8192, 4096)) for q in (start, end)], 255, 13)
                        supply -= 1
                        break
                if not supply:
                    break
    with (CITY / "parking.sfdata").open("wb") as out:
        for cell, data in sorted(cells.items()):
            # Keep at least one light-reflecting finish per block-sized cell,
            # without adding lights or changing parked lamp states at night.
            if min(data[7::8]) >= 4:
                data[7] %= 4
            out.write(struct.pack("<hhH", *cell, len(data) // 8))
            out.write(data)
    cover = Image.open(CITY / "cover.png")
    red, green, blue = cover.split()
    # Blue marks surveyed building footprints. Don't extend parking asphalt
    # onto a lot: Cow Hollow drops the entire house if its edge hits a road.
    parking = lanes.resize(cover.size, Image.Resampling.BOX)
    parking.paste(0, mask=blue.point(lambda value: 255 if value else 0))
    mask = ImageChops.lighter(red, parking)
    Image.merge("RGB", (mask, green, blue)).save(CITY / "cover.png")
    print(len(cells), "cells;", sum(map(len, cells.values())) // 8, "parked vehicles")


if __name__ == "__main__":
    bake(Path(sys.argv[1]))
