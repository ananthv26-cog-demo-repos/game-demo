# Lookdev asset credits

The following [Poly Haven](https://polyhaven.com/) assets are licensed under
[CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/).

| Local path | Poly Haven asset ID | Source |
| --- | --- | --- |
| `textures/asphalt/` | `asphalt_02` | [Asphalt 02](https://polyhaven.com/a/asphalt_02) |
| `textures/concrete/` | `concrete_wall_008` | [Concrete Wall 008](https://polyhaven.com/a/concrete_wall_008) |
| `textures/metal/` | `metal_plate_02` | [Metal Plate 02](https://polyhaven.com/a/metal_plate_02) |
| `hdri/sf_night_sky.hdr` | `modern_buildings_night` | [Modern Buildings Night](https://polyhaven.com/a/modern_buildings_night) |
| `textures/wood_floor/` | `wood_floor` | [Wood Floor](https://polyhaven.com/a/wood_floor) |
| `textures/wood_table_001/` | `wood_table_001` | [Wood Table 001](https://polyhaven.com/a/wood_table_001) |
| `textures/fabric_leather_02/` | `fabric_leather_02` | [Fabric Leather 02](https://polyhaven.com/a/fabric_leather_02) |

Run `python3 tools/fetch_cc0_assets.py` to fetch the same resolutions and maps.
The asphalt and concrete ARM maps store metallic in their blue channel.

The last three sets are separate interior assets: 2K JPG diffuse, OpenGL
normal and roughness. Table albedo was brightened and leather albedo
neutralized for tinting. The prints, woven rug and signs under
`textures/interiors/` are original artwork with rasterized DejaVu lettering.
The door slide in `audio/interior_door.wav` is original synthesized audio.

## Residents

`models/characters/local.glb` uses the project's original Meshy casual rig
(`protagonist-casual.glb`, revision 8127d18), with embedded PBR maps reduced
to 1024px for the crowd. No external animation clips are used.
