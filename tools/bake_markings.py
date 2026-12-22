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

# Reviewed surface corridors, grouped by DataSF centreline ID. Coincident
# endpoints alone cannot distinguish a divided street from a tunnel or ramp.
CORRIDORS = (
    ("BROADWAY", {"3169101": "B", "3169201": "B"}),
    ("FILLMORE ST", {"5568101": "T", "5568201": "F"}),
    ("FILLMORE ST", {"5567000": "B"}),
    ("MARINA BLVD", {"8701000": "B"}),
    ("MARINA BLVD", {"8702101": "T", "8702201": "F"}),
    ("MARINA BLVD", {"8703101": "T", "8703201": "F", "8703202": "F"}),
    ("MARINA BLVD", {"8704101": "T", "8704201": "F"}),
    ("MARINA BLVD", {"8705101": "T", "8705201": "F"}),
    ("MARINA BLVD", {"8706101": "T", "8706201": "F"}),
    ("MARINA BLVD", {"8707101": "T", "8707201": "F"}),
    ("MARINA BLVD", {"8708101": "T", "8708201": "F"}),
    ("LAGUNA ST", {"7987000": "B"}),
)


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


def harbor_bend(paths):
    # The westbound survey splits at the yacht harbor entrance. Its stations
    # don't line up with the eastbound curve: sample both at every bend.
    east, first, second = paths
    if not np.array_equal(first[-1], second[0]):
        return None
    west = np.vstack((first, second[1:]))
    a, b = east[[0, -1]]
    if not np.array_equal(west[[0, -1]], [a, b]):
        return None
    length = np.linalg.norm(b - a)
    axis = (b - a) / length
    sections = [((path - a) @ axis, (path - a) @ [-axis[1], axis[0]]) for path in (east, west)]
    if any(np.min(np.diff(t)) < 5 or np.max(np.abs(x)) > 33 for t, x in sections):
        return None
    stations = np.unique(np.concatenate([t[1:-1] for t, _ in sections]))
    south, north = [np.interp(stations, t, x) for t, x in sections]
    if np.min(north - south) < 8:
        return None
    knots = list(zip(stations, (north + south) / 2, (north - south) / 2))
    knots.append((length - 6.5, 0, 0))
    return a, b, length, knots


def corridor(paths, marina=False):
    """Fit one cross-section per survey station, in the block's chord frame."""
    a, b = paths[0][[0, -1]]
    length = np.linalg.norm(b - a)
    if length < 30 or len(paths[0]) < 3:
        return None
    axis = (b - a) / length
    stations = []
    for path in paths:
        if path.shape != paths[0].shape or not np.array_equal(path[[0, -1]], [a, b]):
            return None
        along, lateral = (path - a) @ axis, (path - a) @ [-axis[1], axis[0]]
        if np.min(np.diff(along)) < (5 if marina else 8) or np.max(np.abs(lateral)) > 9:
            return None
        stations.append((along[1:-1], lateral[1:-1]))
    along, lateral = np.stack(stations, axis=1)
    if np.ptp(along, axis=0).max() > 1:
        return None
    if len(paths) == 2:
        separation = lateral[0] - lateral[1]
        if np.min(np.abs(separation)) < (6 if marina else 7) or separation.min() < 0 < separation.max():
            return None
    # Leave the perpendicular street and its gutters open. Flare out from
    # that throat to the surveyed carriageways, not two overlapping caps.
    t = along.mean(axis=0).clip(12, length - 12)
    knots = list(zip(t, lateral.mean(axis=0), np.ptp(lateral, axis=0) / 2))
    knots.append((length - 6.5, 0, 0))
    return a, b, length, knots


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
    reviewed = {cnn for _, ids in CORRIDORS for cnn in ids}
    candidates = {}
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
                or length < 23 or geo.covers(transit, line)):
            continue
        if row["cnn"] in reviewed:
            if major and not geo.intersects(transit, line):
                candidates[row["streetname"], row["cnn"], row["oneway"]] = path
            continue
        if geo.hausdorff_distance(line, geo.LineString([a, b])) > 0.25:
            continue
        if row["oneway"] == "T":
            a, b = b, a
        unmarked.pop(key)
        # Fit the simulation's 4.42–4.49 m parking and >=6.50 m walking tracks.
        width = 6.05 if major else 5.85 if row["cnn"] in supply else 4.0
        segments.append((a, b, length, width if row["oneway"] == "B" else -width, []))

    for name, ids in CORRIDORS:
        paths = [candidates.get((name, cnn, direction)) for cnn, direction in ids.items()]
        if any(path is None for path in paths):
            continue
        fit = harbor_bend(paths) if "8703202" in ids else corridor(paths, name == "MARINA BLVD")
        if fit is not None:
            a, b, length, knots = fit
            for path in paths:
                unmarked.pop(tuple(map(tuple, path)))
            segments.append((a, b, length, 6.05, knots))

    def crossing(p):
        if len(names[tuple(p)]) < 2:
            return 0
        return 2 if continental.query(geo.Point(p), predicate="dwithin", distance=2).size else 1

    for a, b, length, width, knots in segments:
        yield a, b, [*a, *((b - a) / length), length, width, crossing(a), crossing(b)], knots

    # A side street's curb must not close off a road that keeps its base mask.
    # Trace bends rather than stretching a straight exclusion across them.
    for path, width in sorted(unmarked.items()):
        points = geo.get_coordinates(geo.LineString(path).simplify(0.25))
        for a, b in zip(points, points[1:]):
            length = np.linalg.norm(b - a)
            if length > 0:
                yield a, b, [*a, *((b - a) / length), length, width, -1, -1], []


def bake(cache):
    cache.mkdir(exist_ok=True, parents=True)
    tiles = defaultdict(list)
    for a, b, record, knots in profiles(cache):
        reach = max((abs(center) + spread for _, center, spread in knots), default=0)
        low = np.floor((np.minimum(a, b) - 12 - reach) / (STEP * SIDE)).astype(int)
        high = np.floor((np.maximum(a, b) + 12 + reach) / (STEP * SIDE)).astype(int)
        for x in range(low[0], high[0] + 1):
            for z in range(low[1], high[1] + 1):
                tiles[x, z].append((record, knots, reach))

    # Expand the shader's 3 m sidewalk reach by a square's half-diagonal.
    # Distance to a segment cannot change by more than that within the square.
    grid = (np.indices((SIDE, SIDE))[::-1].reshape(2, -1).T + 0.5) * STEP
    with (CITY / "markings.sfdata").open("wb") as out:
        for (x, z), rows in sorted(tiles.items()):
            origin = np.array([x, z]) * (STEP * SIDE)
            if not FRAME.covers(geo.Point(origin)):
                continue
            records, curves, reach = zip(*rows)
            lines = np.array(records)
            delta = (grid + origin)[:, None] - lines[:, :2]
            along = (delta * lines[:, 2:4]).sum(axis=2).clip(0, lines[:, 4])
            dist = np.linalg.norm(delta - along[:, :, None] * lines[:, 2:4], axis=2)
            dist -= np.abs(lines[:, 5]) + reach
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
            end = len(grid) + 2 * len(rows)
            first = end + sum(map(len, curves))
            height = (first + extra.sum() + SIDE - 1) // SIDE
            table = np.zeros((height * SIDE, 4), dtype="<f4")
            # Low two bits retain the end crossing; upper bits address the
            # optional knot texels before the overflow lists.
            cursor = end
            for i, knots in enumerate(curves):
                if knots:
                    lines[i, 7] += 4 * cursor
                    table[cursor:cursor + len(knots), :3] = knots
                    table[cursor, 3] = len(knots)
                    table[cursor + 1, 3] = reach[i]
                    cursor += len(knots)
            table[len(grid):end].reshape(-1, 8)[:] = lines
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
