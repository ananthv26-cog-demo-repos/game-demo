# Lookdev asset credits

`models/vehicles/apex_ev.glb` adapts [Car Concept](https://github.com/KhronosGroup/glTF-Sample-Assets/tree/main/Models/CarConcept)
by Eric Chadwick (model and textures), © 2024 Darmstadt Graphics Group GmbH,
[CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Reoriented and
batched the mesh, replaced the original branded plate and tire graphics,
reworked materials and lighting, and added a rear light bar.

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

## Street patrol

The Embarcadero patrol loop is sketched from the City and County of San
Francisco’s [DataSF street centerlines](https://data.sf.gov/d/3psu-pn9h)
(segments 12553102, 12553103 and 12553201; [public domain dedication](https://opendatacommons.org/licenses/pddl/1-0/)).
The rotor, traction and dispatch loops are original synthesized audio.

## Residents

`models/characters/local.glb` uses the project's original Meshy casual rig
(`protagonist-casual.glb`, revision 8127d18), with embedded PBR maps reduced
to 1024px for the crowd. No external animation clips are used.
