# Lookdev asset credits

The following [Poly Haven](https://polyhaven.com/) assets are licensed under
[CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/).

| Local path | Poly Haven asset ID | Source |
| --- | --- | --- |
| `textures/asphalt/` | `asphalt_02` | [Asphalt 02](https://polyhaven.com/a/asphalt_02) |
| `textures/concrete/` | `concrete_wall_008` | [Concrete Wall 008](https://polyhaven.com/a/concrete_wall_008) |
| `textures/metal/` | `metal_plate_02` | [Metal Plate 02](https://polyhaven.com/a/metal_plate_02) |
| `hdri/sf_night_sky.hdr` | `modern_buildings_night` | [Modern Buildings Night](https://polyhaven.com/a/modern_buildings_night) |

Run `python3 tools/fetch_cc0_assets.py` to fetch the same resolutions and maps.
The asphalt and concrete ARM maps store metallic in their blue channel.

## Bay shoreline (CC0 1.0)

- [Boulder 01](https://polyhaven.com/a/boulder_01): `models/props/boulder_01.glb`
  (geometry repacked from glTF) and `textures/boulder_01/`.
- [Low Tide Rocks](https://polyhaven.com/a/low_tide_rocks): `textures/low_tide_rocks/`.

Both use recompressed 2K Poly Haven diffuse, OpenGL normal and ARM JPEG maps.
The bay maps are original periodic wave noise; ripples packs X/Z slopes in RG
and a curvature mask in B.
