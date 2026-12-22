# /// script
# requires-python = ">=3.10"
# dependencies = ["pyproj==3.7.1"]
# ///
"""uv run tools/bake_traffic.py [DataSF streets JSON] after a city rebake."""
import json
import math
import struct
import sys
import zlib
from collections import defaultdict
from pathlib import Path
from urllib.parse import urlencode
from urllib.request import urlopen

from pyproj import Transformer

CITY = Path(__file__).resolve().parents[1] / "assets/city"
UTM = Transformer.from_crs(4326, 26910, always_xy=True)


def local(lon, lat):
    x, y = UTM.transform(lon, lat)
    return round(x - 553287.75292, 2), round(4183185.00560 - y, 2)


def streets():
    if len(sys.argv) > 1:
        return json.loads(Path(sys.argv[1]).read_bytes())
    query = urlencode({"$select": "streetname,line,layer,classcode,oneway,f_st,t_st",
                       "$where": "active=true", "$limit": 200000})
    with urlopen("https://data.sf.gov/resource/3psu-pn9h.json?" + query) as response:
        return json.load(response)


def survey():
    with (CITY / "city.sfdata").open("rb") as f:
        def unpack():
            _, size = struct.unpack("<II", f.read(8))
            return zlib.decompress(f.read(size))

        heights = unpack()
        roads = json.loads(unpack())["roads"]
    return {tuple(map(tuple, line)) for line in roads}, heights


def on_land(path, heights):
    # Sample both travel lanes on CityData's 4 m grid. Piers without a
    # physical deck fall to the synthetic seabed even on surveyed streets.
    for (x, z), (end_x, end_z) in zip(path, path[1:]):
        dx, dz = end_x - x, end_z - z
        length = math.hypot(dx, dz)
        if not length:
            continue
        steps = math.ceil(length / 2)
        for i in range(steps + 1):
            for side in (-1.85, 1.85):
                col = round((x + dx * i / steps - dz * side / length + 8192) / 4)
                row = round((z + dz * i / steps + dx * side / length + 4096) / 4)
                if not (0 <= col < 2305 and 0 <= row < 2305):
                    return False
                if struct.unpack_from("<h", heights, 2 * (col + row * 2305))[0] <= -200:
                    return False
    return True


def right_offset(path):
    x, z = path[0]
    dx, dz = path[-1][0] - x, path[-1][1] - z
    return sum(dx * (pz - z) - dz * (px - x) for px, pz in path) / len(path)


def lanes():
    roads, heights = survey()
    graph = defaultdict(dict)
    cable = {}
    for row in streets():
        name = row.get("streetname")
        if row["layer"] != "STREETS" or row.get("classcode") not in ("2", "3", "4", "5"):
            continue
        # The world height field represents the surface, not stacked roads.
        if not name or name.endswith(" TUNL") or not row.get("line"):
            continue
        if name in ("MARKET ST", "THE EMBARCADERO"):
            continue
        path = tuple(local(*p) for p in row["line"]["coordinates"])
        if path not in roads or len(path) > 8 or math.dist(path[0], path[-1]) < 1:
            continue
        if not on_land(path, heights):
            continue
        # Double-ended California cars share the cross streets, not auto lanes.
        if name == "CALIFORNIA ST" and path[0][0] > -2425:
            cable[path[0]] = path
            continue
        # The district's Hyde and Mason shuttles return on the same east track.
        east_track = ((name == "HYDE ST" and -1360 < path[0][1] < -300) or
                      (name == "MASON ST" and -920 < path[0][1] < -230))
        # Both halves of divided Broadway are tagged bidirectional. Take
        # the right-hand carriageway each way, independent of survey order.
        if name == "BROADWAY" and row["oneway"] == "B" and path[-1] in graph[path[0]]:
            left, right = sorted((graph[path[0]][path[-1]], path), key=right_offset)
            graph[path[0]][path[-1]] = right
            graph[path[-1]][path[0]] = left[::-1]
            continue
        if row["oneway"] in ("F", "B") and not east_track:
            graph[path[0]][path[-1]] = path
        if row["oneway"] in ("T", "B"):
            graph[path[-1]][path[0]] = path[::-1]

    # Eliminate mid-block survey splits before trimming intersection corners.
    neighbors = defaultdict(set)
    for a, ends in graph.items():
        for b in ends:
            neighbors[a].add(b)
            neighbors[b].add(a)
    paths = set()
    for start, ends in graph.items():
        if len(neighbors[start]) == 2 and start not in cable:
            continue
        for end, path in ends.items():
            prev = start
            while len(neighbors[end]) == 2 and end not in cable:
                dest, = neighbors[end] - {prev}
                if dest not in graph.get(end, {}) or dest in path:
                    break
                path += graph[end][dest][1:]
                prev, end = end, dest
            if math.dist(start, end) > 23:
                paths.add(path)
    return paths, cable


def bake():
    paths, cable = lanes()
    # Every auto must have a legal continuation; prune dead ends recursively.
    while True:
        starts = defaultdict(list)
        for p in paths:
            starts[p[0]].append(p)
        valid = {p for p in paths if any(q[-1] != p[0] for q in starts[p[-1]])}
        if len(valid) == len(paths):
            break
        paths = valid
    track = [max(cable)]
    while track[-1] in cable:
        track.extend(cable[track[-1]][1:])
    assert len(paths) > 1000 and track[-1] == (-2425.53, 471.37)
    data = json.dumps([sorted(paths), track], separators=(",", ":")).encode()
    (CITY / "traffic.sfdata").write_bytes(struct.pack("<I", len(data)) + zlib.compress(data, 9))
    print(len(paths), "directed lanes;", len(track), "California survey points")


if __name__ == "__main__":
    bake()
