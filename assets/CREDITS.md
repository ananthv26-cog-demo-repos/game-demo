# Asset credits

See [feature credits](credits/) for additional assets and license notices.
Add new attributions there, not to this page. To read the complete set
from the repository root: `cat assets/CREDITS.md assets/credits/*.md`.

## Lookdev

`textures/metal/finishes.png` is an original seamless Blender data bake
(`tools/bake_finishes.py`): powder-coat roughness, automotive lacquer
roughness and broad wear in the red, green and blue channels respectively.

The following [Poly Haven](https://polyhaven.com/) assets are licensed under
[CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/).

Interior textures are 2K JPEG diffuse, OpenGL normal and roughness maps.
Table albedo was brightened and leather albedo neutralized for tinting.
The prints, woven rug and signs under `textures/interiors/` are original
artwork with rasterized DejaVu lettering. The door slide in
`audio/interior_door.wav` is original synthesized audio.

| Local path | Poly Haven asset ID | Source |
| --- | --- | --- |
| `textures/asphalt/` | `asphalt_02` | [Asphalt 02](https://polyhaven.com/a/asphalt_02) |
| `textures/concrete/` | `concrete_wall_008` | [Concrete Wall 008](https://polyhaven.com/a/concrete_wall_008) |
| `textures/metal/` | `metal_plate_02` | [Metal Plate 02](https://polyhaven.com/a/metal_plate_02) |
| `hdri/sf_night_sky.hdr` | `qwantani_dusk_2_puresky` | [Qwantani Dusk 2 (Pure Sky)](https://polyhaven.com/a/qwantani_dusk_2_puresky) |
| `textures/wood_floor/` | `wood_floor` | [Wood Floor](https://polyhaven.com/a/wood_floor) |
| `textures/wood_table_001/` | `wood_table_001` | [Wood Table 001](https://polyhaven.com/a/wood_table_001) |
| `textures/fabric_leather_02/` | `fabric_leather_02` | [Fabric Leather 02](https://polyhaven.com/a/fabric_leather_02) |

Run `python3 tools/fetch_cc0_assets.py` to fetch the first four sets.
The asphalt and concrete ARM maps store metallic in their blue channel.

## Neighborhood storefronts

Original generated artwork in `textures/interiors/`: `neighborhood.jpg` follows
the first 16 fascia rows in reading order. `shop_walls.jpg` supplies the
returns (barber, brick, books, paneling); `barber_chair.png` is a keyed cutout.

The first 16 rows of `textures/signs/fascias.png` are original shop graphics.
Lettering was rasterized using Roboto (below) and the following
[Google Fonts](https://github.com/google/fonts/tree/main/ofl) families under
the [SIL Open Font License 1.1](https://openfontlicense.org/): Abril Fatface,
Alfa Slab One, Bebas Neue, Black Ops One, Bungee, Courgette, DM Serif Display,
Fugaz One, Italianno, Limelight, Lobster, Monoton, Pacifico and Yesteryear.
No additional font files are shipped.

## City birds

`models/characters/rock_pigeon.glb` and `western_gull.glb` are original lofted
meshes with vertex-colored markings. The feather, normal and ARM maps under
`textures/plumage/` are procedural. `audio/flush.ogg` and `audio/gull.ogg`
are original synthesized wingbeats and calls.

## Crissy Field

`models/props/crissy.glb` and `models/props/torpedo_wharf.glb` are original
Blender geometry with the wood, concrete and Presidio maps credited here.
`textures/presidio/ear.png` uses rasterized DejaVu Sans Bold;
`audio/tide_ear.ogg` is an original synthesized soundscape.

## Street audio

Original lines in `audio/mission/` were performed with [ElevenLabs](https://elevenlabs.io/)
Eleven v3 stock voices, edited and leveled for spatial playback as mono Ogg Vorbis.
Teo (Harry), Lidia (Sarah), Alba (Jessica), Dev (River), Rue (Adam), Inez (Matilda),
Cleo (Laura), Xan (Bella), Bea (Will), Jules (Alice), Mae (Eric), Paz (Lily),
Ben (Chris), Kai (Liam), Lou (Bill), Vic (Roger).

City dialogue in `audio/city/` uses the same ElevenLabs v3 workflow. Street and
venue voices: June (Sarah), Kit (River), Vera (Matilda), Dez (Liam), Lee (Eric),
Sal (Brian), Mina (Jessica), Ren (Roger), Jo (Callum) and Val (Laura).
Passersby keep their actor for sidewalk, doorway, dog-walking and reaction lines.
The same ensemble also voices the Presidio trail, Broadway and Fog Court locals.

The bystander's two-note whistle (`audio/street_cheer.ogg`) is original synthesis.

- `audio/pavement.ogg` and `audio/canopy.ogg` mix original synthesis with
  tracks 1 and 4 respectively from [Rain (loopable)](https://opengameart.org/content/rain-loopable)
  by Ylmir (2016), [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/).
  [Source archive](https://opengameart.org/sites/default/files/Rain%20OGG.zip).
- The bell, bay, music and drone are synthesized. Bell tuning reference:
  [San Francisco Cable Car bell. January 2019](https://freesound.org/people/Halfofthesky/sounds/494804/)
  by Halfofthesky ([CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)).
  No audio from that recording is included.

## Street graphics and HUD

Original sign artwork in `textures/signs/` uses Roboto Black, Medium and
Condensed Bold. The HUD ships the unmodified Black and Medium fonts in
`fonts/roboto/`. [Roboto 2.001047, hinted fonts](https://github.com/googlefonts/roboto/tree/38062f4b4a0be4346d07a928408da21602545e9e/src/hinted)
— Copyright 2015 Google Inc. All Rights Reserved.
[Apache License 2.0](fonts/roboto/LICENSE.txt).

The original Chestnut shop signs also use lettering rasterized from
DejaVu Sans Mono and Liberation Serif Bold. Neither font file is bundled.

## Russian Hill street scene

`models/vehicles/apex_ev.glb` adapts [Car Concept](https://github.com/KhronosGroup/glTF-Sample-Assets/tree/main/Models/CarConcept)
by Eric Chadwick (model and textures), © 2024 Darmstadt Graphics Group GmbH,
[CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Reoriented and
batched the mesh, replaced the original branded plate and tire graphics,
reworked materials and lighting, and added a rear light bar. Further Blender
edits split the wheels and calipers, straightened the front hubs, reshaped
the canopy and rear quarters, and added original aero trim, vents, handles,
lettering and registration plates.
The civilian electric hatchback was also reworked in Blender with independent
round wheels, reshaped roof and shoulders, sill trim, rails, plates and light
guides. Both cars use heated rear glass, original embedded plate atlases
and procedural trim maps. The traffic-only `models/vehicles/autopilot.glb`
is an original Blender roof sensor with a rasterized DejaVu Sans Bold display.

These [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) Poly Haven
models use adapted geometry and repacked PBR textures. The window atlases
are perspective crops of 2K panoramas under the same license.

| Local path | Sources |
| --- | --- |
| `textures/factory_brick/` | [Factory Brick](https://polyhaven.com/a/factory_brick), 2K diffuse, OpenGL normal and packed ARM, JPEG recompression |
| `models/props/lantern.glb` | [Street Lamp 01](https://polyhaven.com/a/street_lamp_01) |
| `models/props/hydrant.glb` | [Fire Hydrant](https://polyhaven.com/a/fire_hydrant) |
| `models/props/fire_escape.glb` | [Modular Fire Escape](https://polyhaven.com/a/modular_fire_escape) |
| `models/props/street_tree.glb` | [Tree Small 02](https://polyhaven.com/a/tree_small_02) leaf PBR maps on four original street-tree profiles and four sign-clearance variants; [bark and leaf atlas](credits/trees.md) |
| `textures/interiors/shops.jpg` | [Warm Bar](https://polyhaven.com/a/warm_bar), [Comfy Cafe](https://polyhaven.com/a/comfy_cafe), [Decor Shop](https://polyhaven.com/a/decor_shop), [Warm Restaurant Night](https://polyhaven.com/a/warm_restaurant_night) |
| `textures/interiors/rooms.jpg` | [Wooden Lounge](https://polyhaven.com/a/wooden_lounge), [Hotel Room](https://polyhaven.com/a/hotel_room), [Gear Store](https://polyhaven.com/a/gear_store), [Comfy Cafe](https://polyhaven.com/a/comfy_cafe) |

## Streamed street markings

Derived from City and County of San Francisco [street centerlines](https://data.sf.gov/d/3psu-pn9h),
[On-Street Parking Census](https://data.sf.gov/d/9ivs-nf5y) and
[Continental Crosswalks](https://data.sf.gov/d/g9zy-srvv), with
[Curbs and Islands](https://data.sf.gov/d/emxt-b6yg) as scale reference
([Open Data Commons PDDL 1.0](https://opendatacommons.org/licenses/pddl/1-0/)).

## Street patrol

The Embarcadero patrol loop is sketched from the City and County of San
Francisco’s [DataSF street centerlines](https://data.sf.gov/d/3psu-pn9h)
(segments 12553102, 12553103 and 12553201; [public domain dedication](https://opendatacommons.org/licenses/pddl/1-0/)).
The rotor and dispatch loops are original synthesized audio. The four mono
loops in `audio/traffic/` are original synthesis by `tools/render_traffic_audio.py`.

## Curb parking

`models/vehicles/curb_{sedan,suv,van}.glb` are original text-generated assets
from the paid [Meshy API](https://docs.meshy.ai/en/api/text-to-3d) (Meshy 7.5,
Meshy 7 textures, [customer-owned](https://help.meshy.ai/en/articles/16102098-can-i-use-meshy-assets-commercially)).
Reoriented, scaled and repacked with embedded 2K albedo and 1K normal and
metallic-roughness maps. See [city data](credits/sf_world.md) for placement.

## Residents

See [resident models and animation credits](credits/residents.md).
