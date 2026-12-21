# /// script
# requires-python = ">=3.10"
# dependencies = ["numpy==2.2.6", "pyproj==3.7.1", "shapely==2.1.2"]
# ///
"""Bake metre-space street lookups for the shared terrain, after bake_city.py."""
import json
import struct
import sys
import zlib
from collections import defaultdict
from pathlib import Path
from urllib.request import urlretrieve

import numpy as np
import shapely as geo
from pyproj import Transformer

CITY = Path(__file__).resolve().parents[1] / "assets/city"
UTM = Transformer.from_crs(4326, 26910, always_xy=True)
STEP, SIDE = 4, 64  # 256 m terrain tile
FRAME = geo.box(-8192, -4096, 1024, 5120)


def records(cache, file, query):
    path = cache / file
    if not path.exists():
        urlretrieve(f"https://data.sf.gov/resource/{query}&$limit=50000", path)
    rows = json.loads(path.read_bytes())
    if len(rows) >= 50000:
        raise ValueError("DataSF result truncated")
    return rows


def local(coords):
    x, y = UTM.transform(*zip(*coords))
    return np.round(np.column_stack((np.array(x) - 553287.75292, 4183185.00560 - np.array(y))), 2)


def survey():
    with (CITY / "city.sfdata").open("rb") as f:
        _, size = struct.unpack("<II", f.read(8))
        f.seek(size, 1)
        _, size = struct.unpack("<II", f.read(8))
        network = json.loads(zlib.decompress(f.read(size)))
    if network["osm"]:
        raise ValueError("Expected DataSF streets")
    roads = {tuple(map(tuple, path)) for path in network["roads"]}
    return roads, geo.MultiLineString(network["transit"]).buffer(4)


def profiles(cache):
    streets = records(cache, "streets.json",
                      "3psu-pn9h.json?$select=streetname,oneway,layer,classcode,cnn,line&$where=active=true")
    supply = {r["cnn"] for r in records(cache, "counts.json", "9ivs-nf5y.json?$select=cnn,prkg_sply")
              if 0 < int(r.get("prkg_sply") or 0) < 5555}
    crossings = records(cache, "crossings.json", "g9zy-srvv.json?$select=shape,continental")
    continental = geo.STRtree(geo.points(local([r["shape"]["coordinates"] for r in crossings
                                                if r.get("continental") == "YES" and r.get("shape")])))
    network, transit = survey()
    geo.prepare(transit)
    unmarked = dict.fromkeys(network, 4.0)
    names = defaultdict(set)
    segments = []
    for row in sorted(streets, key=lambda r: r["cnn"]):
        path = local(row["line"]["coordinates"])
        key = tuple(map(tuple, path))
        if key not in network:
            continue
        major = row["classcode"] in ("1", "2", "3", "4")
        unmarked[key] = 6.5 if major else 4.0
        if row["layer"] != "STREETS":
            continue
        a, b = path[[0, -1]]
        for p in (a, b):
            names[tuple(p)].add(row["streetname"])
        # Never bridge a switchback, light rail corridor or ramp with a straight stripe.
        length = np.linalg.norm(b - a)
        line = geo.LineString(path)
        if (row.get("oneway") not in ("B", "F", "T") or row["streetname"] in ("MARKET ST", "THE EMBARCADERO")
                or length < 23 or geo.covers(transit, line)
                or geo.hausdorff_distance(line, geo.LineString([a, b])) > 0.25):
            continue
        if row["oneway"] == "T":
            a, b = b, a
        unmarked.pop(key)
        # Fit the simulation's 4.42–4.49 m parking and >=6.50 m walking tracks.
        width = 6.05 if major else 5.85 if row["cnn"] in supply else 4.0
        segments.append((a, b, length, width if row["oneway"] == "B" else -width))

    def crossing(p):
        if len(names[tuple(p)]) < 2:
            return 0
        return 2 if continental.query(geo.Point(p), predicate="dwithin", distance=2).size else 1

    for a, b, length, width in segments:
        yield a, b, [*a, *((b - a) / length), length, width, crossing(a), crossing(b)]

    # A side street's curb must not close off a road that keeps its base mask.
    # Trace bends rather than stretching a straight exclusion across them.
    for path, width in sorted(unmarked.items()):
        points = geo.get_coordinates(geo.LineString(path).simplify(0.25))
        for a, b in zip(points, points[1:]):
            length = np.linalg.norm(b - a)
            if length > 0:
                yield a, b, [*a, *((b - a) / length), length, width, -1, -1]


def bake(cache):
    cache.mkdir(exist_ok=True, parents=True)
    tiles = defaultdict(list)
    for a, b, record in profiles(cache):
        low = np.floor((np.minimum(a, b) - 12) / (STEP * SIDE)).astype(int)
        high = np.floor((np.maximum(a, b) + 12) / (STEP * SIDE)).astype(int)
        for x in range(low[0], high[0] + 1):
            for z in range(low[1], high[1] + 1):
                tiles[x, z].append(record)

    # Expand the shader's 3 m sidewalk reach by a square's half-diagonal.
    # Distance to a segment cannot change by more than that within the square.
    grid = (np.indices((SIDE, SIDE))[::-1].reshape(2, -1).T + 0.5) * STEP
    with (CITY / "markings.sfdata").open("wb") as out:
        for (x, z), rows in sorted(tiles.items()):
            origin = np.array([x, z]) * (STEP * SIDE)
            if not FRAME.covers(geo.Point(origin)):
                continue
            lines = np.array(rows)
            delta = (grid + origin)[:, None] - lines[:, :2]
            along = (delta * lines[:, 2:4]).sum(axis=2).clip(0, lines[:, 4])
            dist = np.linalg.norm(delta - along[:, :, None] * lines[:, 2:4], axis=2)
            dist -= np.abs(lines[:, 5])
            painted = lines[:, 6] >= 0
            if not painted.any():
                continue
            near = dist <= STEP / np.sqrt(2) + 3 * painted
            near &= near[:, painted].any(axis=1, keepdims=True)
            if not near.any():
                continue
            # Four inline indices normally suffice. Crowded squares point to
            # packed overflow texels after the profiles, with no candidate cap.
            counts = near.sum(axis=1)
            extra = np.where(counts > 4, (counts + 3) // 4, 0)
            first = len(grid) + 2 * len(rows)
            height = (first + extra.sum() + SIDE - 1) // SIDE
            table = np.zeros((height * SIDE, 4), dtype="<f4")
            table[len(grid):first].reshape(-1, 8)[:] = lines
            square, profile = np.nonzero(near)
            slot = np.arange(len(square)) - (counts.cumsum() - counts)[square]
            start = first + extra.cumsum() - extra
            address = np.where(extra[square], start[square] + slot // 4, square)
            table[address, slot % 4] = profile + 1
            crowded = np.flatnonzero(extra)
            table[crowded, 0] = -start[crowded]
            table[crowded, 1] = counts[crowded]
            blob = zlib.compress(table.tobytes(), 9)
            out.write(struct.pack("<iiII", x, z, table.nbytes, len(blob)))
            out.write(blob)


if __name__ == "__main__":
    bake(Path(sys.argv[1]))
