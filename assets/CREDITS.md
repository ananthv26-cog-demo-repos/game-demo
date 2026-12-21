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

## City data

`city/{chart.png,cover.png,city.sfdata}` are derived locally with
`tools/bake_city.py` (2026-12-21 snapshot):

- City and County of San Francisco / DataSF, SF Public Works, SF Planning and SFMTA,
  [ODC Public Domain Dedication and License 1.0](https://opendatacommons.org/licenses/pddl/1-0/):
  [streets](https://data.sf.gov/d/3psu-pn9h),
  [building footprints](https://data.sf.gov/d/ynuv-fyni),
  [shoreline-clipped 2020 blocks](https://data.sf.gov/d/e2st-aufe),
  [F alignment](https://data.sf.gov/d/9exe-acju) and
  [tower references](https://data.sf.gov/d/5kya-mfst).
- USGS 3DEP public domain [CA San Francisco B23](https://www.sciencebase.gov/catalog/item/66ce871ad34e98e8a92453cb),
  1 m elevation tiles 10_x54y418, x54y419, x55y418, x55y419 and
  [lidar reference](https://usgs-lidar-public.s3.amazonaws.com/CA_SanFrancisco_1_B23/ept.json)
  for the Ferry clock.

No reference photos, third-party tiles or OpenStreetMap database are bundled.
An optional local OpenStreetMap bake uses © OpenStreetMap contributors,
[ODbL](https://www.openstreetmap.org/copyright); do not commit that bake.

## Residents

`models/characters/local.glb` uses the project's original Meshy casual rig
(`protagonist-casual.glb`, revision 8127d18), with embedded PBR maps reduced
to 1024px for the crowd. No external animation clips are used.
