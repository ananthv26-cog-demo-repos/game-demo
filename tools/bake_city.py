# /// script
# requires-python = ">=3.10"
# dependencies = ["numpy==2.2.6", "rasterio==1.4.3", "shapely==2.1.2", "pyproj==3.7.1", "pillow==11.3.0", "scipy==1.15.3", "osmium==4.0.2"]
# ///
"""Offline bake. See scenes/world/README.md for sources, format and usage."""
import argparse
import json
import struct
import zlib
from collections import defaultdict
from pathlib import Path
from urllib.parse import urlencode
from urllib.request import urlretrieve

import numpy as np
import rasterio
import shapely as geo
from PIL import Image, ImageDraw, ImageFilter
from pyproj import Transformer
from rasterio.features import rasterize
from rasterio.merge import merge
from scipy.ndimage import gaussian_filter, grey_closing, maximum_filter, median_filter, minimum_filter

ROOT = Path(__file__).resolve().parents[1]
WEST, NORTH, SIZE = -8192, -4096, 9216
FRAME = geo.box(WEST, NORTH, WEST + SIZE, NORTH + SIZE)
EASTING, NORTHING = 553287.75292, 4183185.00560
UTM = Transformer.from_crs(4326, 26910, always_xy=True)
LAYERS = {
    "3psu-pn9h": ("line,streetname,layer,classcode,cnn", "active=true"),
    "ynuv-fyni": ("shape,hgt_median_m,sf16_bldgid", "within_box(shape,37.83,-122.495,37.74,-122.375)"),
    "e2st-aufe": ("multipolygon", "1=1"),
    "9exe-acju": ("*", "lineabbr='F'"),
}


def local(lon, lat):
    x, y = UTM.transform(lon, lat)
    return x - EASTING, NORTHING - y


def city(cache, layer):
    path = cache / (layer + ".geojson")
    if not path.exists():
        select, where = LAYERS[layer]
        query = urlencode({"$select": select, "$limit": 200000, "$where": where})
        urlretrieve(f"https://data.sf.gov/resource/{layer}.geojson?{query}", path)
    features = json.loads(path.read_bytes())["features"]
    if len(features) == 200000:
        raise ValueError("DataSF result truncated")
    shapes = geo.from_geojson([json.dumps(f["geometry"]) for f in features])
    shapes = geo.transform(shapes, local, interleaved=False)
    for shape, feature in zip(shapes, features):
        if shape is not None and FRAME.intersects(shape):
            yield shape, feature["properties"]


def relief(cache, land):
    files = []
    for tile in ["54y418", "54y419", "55y418", "55y419"]:
        path = cache / (tile + ".tif")
        if not path.exists():
            urlretrieve("https://prd-tnm.s3.amazonaws.com/StagedProducts/Elevation/1m/"
                        f"Projects/CA_SanFrancisco_B23/TIFF/USGS_1M_10_x{tile}_CA_SanFrancisco_B23.tif", path)
        files.append(rasterio.open(path))
    x, y = EASTING + WEST, NORTHING - NORTH
    dem, _ = merge(files, bounds=(x - 1.5, y - SIZE - 1.5, x + SIZE + 1.5, y + 1.5))
    for f in files:
        f.close()
    ground = median_filter(dem[0], size=3)[1:-1:4, 1:-1:4] - 3.146
    coast = rasterize(land, out_shape=ground.shape,
                      transform=rasterio.Affine(4, 0, WEST - 2, 0, 4, NORTH - 2))
    # Flattened water and no-data do not supply bathymetry or pier decks.
    ground = np.where(coast, np.maximum(ground, -1.35), -7)
    return np.rint(ground * 100).astype("<i2")


def round_roads(heights, mask):
    # Suppress DEM pits (station entrances, tunnel crossings) and ease crests
    # over several wheelbases. Blend back to surveyed heights off the road.
    road = np.pad(np.asarray(mask)[::2, ::2] / 255, ((0, 1), (0, 1)))
    weight = gaussian_filter(maximum_filter(road, 5), 0.85)
    land = minimum_filter(heights, 7) > -200
    ground = heights.astype(float)
    closed = grey_closing(ground, 9)
    filled = np.where(closed - ground > 175, closed, ground)
    rounded = gaussian_filter(filled, 1.7)
    return np.rint(ground + weight * land * (rounded - ground)).astype("<i2")


def grade_optica_court(heights):
    # The DEM rises through the open court between the two office wings.
    # Carry the cross street's grade inland with 1% drainage toward the walk.
    z, x = np.ogrid[2456:2536:4, -2376:-2280:4]
    grid = (z - NORTH) // 4, (x - WEST) // 4
    patch = heights[grid]
    junction = np.array([-2302.13, 2470.63])
    approach = junction - [-2243.64, 2411.68]
    ux, uz = approach / np.linalg.norm(approach)
    dx, dz = x - junction[0], z - junction[1]
    depth = ux * dx + uz * dz
    across = -uz * dx + ux * dz
    # Keep the sidewalk plus a triangle of clearance. Feather the cut under
    # the buildings, stopping short of the next street on the west side.
    inset = np.minimum(49 - depth, np.minimum(across + 23, 34 - across))
    weight = np.clip(inset / 7, 0, 1) * np.clip((depth - 14) / 2, 0, 1)
    grade_cm = 1225 + 3.5 * across + (depth - 13)
    heights[grid] = np.rint(patch + weight * np.minimum(grade_cm - patch, 0))


def city_geometry(cache):
    for shape, p in city(cache, "3psu-pn9h"):
        if not p["layer"].startswith(("STREETS", "PARKS", "PRIVATE", "FREEWAYS")):
            continue
        major = p["classcode"] in ("1", "2", "3", "4")
        yield "road", shape, 13 if major else 8
    for shape, p in city(cache, "ynuv-fyni"):
        yield "building", shape, p["sf16_bldgid"]


def osm_geometry(path):
    import osmium

    factory = osmium.geom.GeoJSONFactory()
    processor = osmium.FileProcessor(str(path)).with_locations().with_areas()
    for obj in processor:
        if obj.is_way() and obj.tags.get("highway") in {
            "motorway", "trunk", "primary", "secondary", "tertiary", "residential",
            "unclassified", "living_street", "service"
        } and len(obj.nodes) > 1:
            shape = geo.from_geojson(factory.create_linestring(obj))
            width = 13 if obj.tags["highway"] in ("primary", "secondary", "trunk", "motorway") else 8
            yield "road", geo.transform(shape, local, interleaved=False), width
        elif obj.is_area() and obj.tags.get("building") not in (None, "no"):
            if obj.num_rings()[0] == 0:
                continue
            shape = geo.from_geojson(factory.create_multipolygon(obj))
            yield "building", geo.transform(shape, local, interleaved=False), str(obj.id)


def points(line):
    return np.round(geo.get_coordinates(line), 2).tolist()


def pixels(coords, scale):
    return [((x - WEST) / scale, (z - NORTH) / scale) for x, z in coords]


def pack(data):
    if not isinstance(data, bytes):
        data = json.dumps(data, separators=(",", ":")).encode()
    payload = zlib.compress(data, 9)
    return struct.pack("<II", len(data), len(payload)) + payload


def bake(cache, output, osm):
    cache.mkdir(parents=True, exist_ok=True)
    output.mkdir(parents=True, exist_ok=True)
    heights = relief(cache, [s for s, _ in city(cache, "e2st-aufe")])
    roads, blocks = [], defaultdict(list)
    street = Image.new("L", (SIZE, SIZE))
    houses = Image.new("L", (SIZE // 2, SIZE // 2))
    lines, lots = ImageDraw.Draw(street), ImageDraw.Draw(houses)
    geometry = osm_geometry(osm) if osm else city_geometry(cache)
    for kind, shape, value in geometry:
        if not FRAME.intersects(shape):
            continue
        if kind == "road":
            for line in geo.get_parts(FRAME.intersection(shape)):
                if line.length < 0.1:
                    continue
                coords = points(line)
                roads.append(coords)
                lines.line(pixels(coords, 1), 255, value, joint="curve")
        else:
            for polygon in geo.get_parts(shape):
                rings = [points(r) for r in geo.get_rings(polygon)]
                if not rings:
                    continue
                for i, ring in enumerate(rings):
                    lots.polygon(pixels(ring, 2), 150 if i == 0 else 0)
                x, z = polygon.centroid.coords[0]
                blocks[int(x // 256), int(z // 256)].append([value, rings])
    transit = [points(line) for shape, p in city(cache, "9exe-acju")
               if p["lineabbr"] == "F" and p["direction"] == "I"
               for line in geo.get_parts(shape.intersection(FRAME))]
    mask = street.resize(houses.size, Image.Resampling.BOX)
    heights = round_roads(heights, mask)
    if not osm:
        grade_optica_court(heights)
    with (output / "city.sfdata").open("wb") as f:
        f.write(pack(heights.tobytes()))
        f.write(pack(dict(roads=roads, transit=transit, osm=bool(osm))))
        for cell, records in sorted(blocks.items()):
            f.write(struct.pack("<ii", *cell))
            f.write(pack(records))
    print(len(roads), "street segments;", sum(map(len, blocks.values())), "footprints")
    urban = houses.filter(ImageFilter.GaussianBlur(15)).point(lambda n: min(255, n * 6))
    Image.merge("RGB", (mask, urban, houses)).save(output / "cover.png")
    # CPU foot contacts: one bit per 4 m patch, no render-thread readback.
    soft = np.asarray(mask.resize((SIZE // 4,) * 2)) < 72
    soft &= np.asarray(urban.resize((SIZE // 4,) * 2)) < 128
    (output / "turf.sfdata").write_bytes(pack(np.packbits(soft).tobytes()))
    render_chart(output, heights, street, houses)


def render_chart(output, heights, street, houses):
    size = (SIZE // 3, SIZE // 3)
    coast = Image.fromarray((heights > -200).astype("uint8") * 255).resize(size)
    plate = Image.new("RGB", size)
    draw = ImageDraw.Draw(plate)
    for d in json.loads((ROOT / "scenes/world/districts.json").read_text()):
        xy = pixels(d["boundary"], 3)
        draw.polygon(xy, "#" + d["color"])
        draw.line(xy + xy[:1], "white", 12)
    shore = np.asarray(coast.filter(ImageFilter.FIND_EDGES)) * 0.78
    glow = Image.fromarray(shore.astype("uint8")).filter(ImageFilter.GaussianBlur(12))
    contours = Image.fromarray((heights // 1500).astype("uint8")).resize(size, Image.Resampling.NEAREST)
    topo = np.asarray(contours.filter(ImageFilter.FIND_EDGES)).clip(0, 1)
    ink = np.asarray(street.resize(size)) * 0.56 + np.asarray(houses.resize(size)) * 0.15
    tint = np.asarray(plate) / 255
    light = ink + shore + topo * 32 + np.asarray(glow) * 2.5
    land = np.asarray(coast) / 255
    rgb = (land * 44 + light)[..., None] * tint + light[..., None] * 0.44
    rgb += land[..., None] * [5, 8, 23]
    alpha = np.minimum(255, rgb.max(axis=2) * 12)
    # Fade into the HUD grid beyond the district survey, not a black square.
    edge = np.minimum(np.arange(size[0]), np.arange(size[0])[::-1])
    alpha *= np.clip(np.minimum.outer(edge, edge) / 90, 0, 1)
    rgba = np.dstack((rgb, alpha)).clip(0, 255).astype("uint8")
    Image.fromarray(rgba).save(output / "chart.png")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("cache", type=Path)
    parser.add_argument("--output", type=Path, default=ROOT / "assets/city")
    parser.add_argument("--osm", type=Path, help="Local extract; ODbL, do not commit this bake")
    args = parser.parse_args()
    bake(args.cache, args.output, args.osm)
