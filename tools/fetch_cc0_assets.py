#!/usr/bin/env python3
"""Fetch the pinned Poly Haven CC0 inputs for the SF lookdev scene."""

import hashlib
import json
from pathlib import Path
import sys
from urllib.request import Request, urlopen


ROOT = Path(__file__).resolve().parents[1]
API = "https://api.polyhaven.com/files/"
USER_AGENT = "SF-GTA-Lookdev/1.0 (github.com/ananthv26-cog-demo-repos/game-demo)"
TEXTURES = {
    "asphalt": "asphalt_02",
    "concrete": "concrete_wall_008",
    "metal": "metal_plate_02",
}
SKY = "qwantani_dusk_2_puresky"


def fetch(url):
    return urlopen(Request(url, headers={"User-Agent": USER_AGENT}), timeout=60)


def metadata(asset):
    with fetch(API + asset) as response:
        return {key.lower(): value for key, value in json.load(response).items()}


def download(entry, path):
    def matches(data):
        return len(data) == entry["size"] and hashlib.md5(data).hexdigest() == entry["md5"]

    if not path.is_file() or not matches(path.read_bytes()):
        with fetch(entry["url"]) as response:
            data = response.read()
        if not matches(data):
            raise ValueError(f"Download checksum or size mismatch for {path.name}")
        path.parent.mkdir(parents=True, exist_ok=True)
        temporary = path.with_suffix(path.suffix + ".tmp")
        temporary.write_bytes(data)
        temporary.replace(path)
    print(f"{path.relative_to(ROOT)}: {entry['size']:,} bytes")
    return entry["size"]


def main():
    total = 0
    for material, asset in TEXTURES.items():
        files = metadata(asset)
        maps = [
            ("diffuse", "diff", "2k", "jpg"),
            ("nor_gl", "nor_gl", "1k", "png"),
            ("rough", "rough", "1k" if material == "metal" else "2k", "jpg"),
        ]
        if "metal" in files:
            maps.append(("metal", "metal", "2k", "jpg"))
        elif "arm" in files:
            maps.append(("arm", "arm", "2k", "jpg"))
        for key, name, resolution, extension in maps:
            destination = ROOT / "assets" / "textures" / material / f"{name}.{extension}"
            total += download(files[key][resolution][extension], destination)
    total += download(metadata(SKY)["hdri"]["2k"]["hdr"], ROOT / "assets/hdri/sf_night_sky.hdr")
    print(f"Poly Haven assets: {total / 1_000_000:.2f} MB")


if __name__ == "__main__":
    try:
        main()
    except (OSError, KeyError, ValueError) as error:
        sys.exit(f"Poly Haven fetch failed: {error}")
