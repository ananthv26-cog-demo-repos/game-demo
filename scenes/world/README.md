# Shared city layer

Instance `sf_world.tscn` **once, at identity** alongside the player, environment and
camera. No autoload or main scene switch. The world follows `target`, else group
`player` (including its `active_vehicle` Node3D metadata), else `focus` in XZ metres.
The atlas preview provides its own camera and light for inspection.

## Coordinates

Project lon/lat to EPSG:26910 in double precision (see `tools/bake_city.py:local`).
At Market & Steuart: X = easting − 553287.75292, Y = NAVD88 − 3.146,
Z = 4183185.00560 − northing. Grid north is −Z. Bounds: X [−8192,1024),
Z [−4096,5120). This covers the four target areas, not the entire peninsula.
Take placed prop Y from `world.ground_height(Vector2(x,z))`. The 4 m grid and
layer-1 Jolt triangles are shared across district seams. Ground outside the coast
is a synthetic −7 m bed, not measured bathymetry. The swimmable volume starts
at −2 m on layer 7; hide the fallback `Bay` mesh when adding custom water.

Inland road corridors are smoothed (6.8 m Gaussian sigma) to ease abrupt
grade changes and suppress station/tunnel pits. This single height field
represents the upper street, not stacked routes. Check bridge, tunnel, pier
and steep hill alignments in Jolt before using them for vehicle routes.

Market crests at 3rd (+10.74 m), falls past 1st (+1.72 m) and ends at Steuart.
Keep the 147 m sightline to `CityData.CLOCK_TOWER` clear across the plaza.
`FERRY_HALL` is a separate centroid ~19 m farther away. The F alignment turns
onto Steuart and Don Chee Way; neither the sightline nor transit is a car route.

## District owners

Edit `districts/<id>/<id>.tscn` only in your own folder. The root is at identity.
`districts.json` defines the four ownership polygons, in XZ. On a shared edge the
first matching polygon wins. These are gameplay regions, not official boundaries.
Roots preload within 640 m and release beyond 900 m. Keep roots light; put
expensive detail in distance-managed children. Save persistent state outside
the district; subscribe to `district_loaded(id, node)` and `district_unloading(id, node)`.
Avoid duplicating shared terrain or painting over the streamed street markings.
Façades, bridge decks, interiors and stalls belong to district scenes.

### Street profiles

After a DataSF city bake, run `uv run tools/bake_markings.py <cache-dir>` with the
same survey vintage. Use a fresh directory to fetch current DataSF inputs.
The OSM build keeps its own coverage mask. The shared ground shader paints
straight blocks and reviewed surface corridors, not extra meshes or colliders.
Short blocks, unreviewed curves, Market and The Embarcadero retain the mask.
The corridor groups in `bake_markings.py` pair surveyed carriageways by CNN
so a tunnel or ramp sharing a junction cannot become a second paint pass.
Missing members or incompatible geometry leave the group masked.
Keep the endpoint pairs in `street_stream.gd`'s `SHAPED_BLOCKS` in sync
with those groups: traffic must clear the crosswalk along the shared block
axis, not just along the last segment of a splayed carriageway.

Each 256 m tile stores a 64 × 64 grid of 1-based block indices. A square
holds four indices inline or a negative texel offset and count into a packed
list after the profiles. Each profile uses two RGBA float texels:
start XZ and unit direction; length,
half-width (negative for one-way), start/end crossing (0 none, 1 parallel,
2 continental, −1 preserve the base mask). Mask-only profiles prevent
side-street curbs from extending across excluded roads.
For shaped blocks the end crossing stores `4 * knot_texel + style`.
The extra texels before the overflow list hold longitudinal station, lateral
centre offset and added half-width in metres, with the count in the first
texel's alpha. The second alpha stores the maximum lateral survey offset
so the old asphalt mask cannot bleed through behind a flared curb.
Interpolate from zero offset and widening at 6.5 m to the
survey stations and back to zero 6.5 m before the far junction. Use the
same chord frame on every tile, including for stripe spacing.
Only confirmed continental intersections get zebra paint.
Other junctions use parallel lines as a gameplay convention, not a signage survey.

The curb is a flush material transition on the Jolt triangles. Mid-block
perpendicular curb spans on Columbus (CNN 4300000), Mission (9115000) and 16th
(725000) measure 18.28, 16.00 and 15.24 m. The simulation compresses those
multi-lane roads to one through lane each way: centres at ±1.85 m, parking
stripe at 3.36 m, parked cars near 4.45 m, arterial curb at 6.05 m. Local
parking streets use 5.85 m (Mason 8830000 measures 11.78 m across).
Divided blocks keep the outer parking strips and add a through lane on
each side, with any remaining space striped as a median.

```gdscript
var world = get_tree().get_first_node_in_group(&"sf_world")
var xz := Vector2(115.31, -118.99)
var cell := Vector2i((xz / 256.0).floor())
for footprint in world.data.footprints_in_cell(cell):
    # ID is a string. Outer ring first; subsequent rings are holes.
    print(footprint.id, footprint.rings[0])
```

The index assigns each polygon by centroid, not coverage. A source ID can have
multiple pieces. The 2010-derived shapes need review against newer construction;
don't infer building heights or door positions. `roads_in(Rect2)` returns entire
street polylines whose bounds touch the window, not lane or traffic permissions.
Road widths and greening on the ground are visual approximations. Minimap:
`points_of_interest()` returns name and XZ position; `district_name_at(xz)`,
`is_map_open()`, and `waypoint` (Vector2.INF if unset) are shared. The atlas owns
M on layer 80. Gate gameplay input while open.

`world.clock` (group `city_clock`) starts Friday 18:00, 60 game seconds per real
second. Monday = 0. To preview Saturday morning call `set_time(5, 9 * 60)`.
Initialize stalls from `market_open()` and connect `market_changed(open)` to
update them; the atlas POI follows the same Saturday [08:00,12:00) rule.
`risk_at(xz)` returns a fictional neighborhood weighting, not individual behavior.

For clock-driven lighting, give SFWorld siblings named `Environment` (a
`WorldEnvironment` using `sf_cyberpunk_environment.tres`) and `Sun` (a
`DirectionalLight3D`). The sky, reflections, sun and fog ease from night to
dawn at 05:00–07:00, then to full daylight by 09:00. The sun drops west from
16:30 to golden hour at 18:00. The warm horizon fades into blue hour by
19:30 and night by 20:00 without changing exposure or wetting the roads.
Applying an explicit environment preset overrides the clock for that sky;
district fixtures still follow city time.

## Offline bake

No network or Python needed to play. From the repo root:

```sh
uv run tools/bake_city.py /path/to/external/cache
uv run tools/bake_parking.py /path/to/external/cache
godot --headless --import --path .
bash tools/run_tests.sh
```

Parking joins the DataSF centerlines to SFMTA supply by CNN (street ID),
widens only the visual road mask under parked rows and writes `parking.sfdata`.
Keep `streets.json` and `counts.json` in the external cache for repeat bakes.
Little-endian 64 m cells (signed i16 X/Z, u16 count) contain 8-byte records:
local u16 X/Z in mm, i16 yaw in 0.0001 radians, u8 model and u8 finish.
Rows sit 4.42–4.49 m off-center. Skip this second bake for OSM.

In free roam, stand by either clear front door and press **F** to steal a
parked hatchback, sedan, SUV or van. A witness or patrol seeing the driver
adds two wanted levels. Stop and press **F** to exit. The car stays where
you leave it for the session; re-entering doesn't report a second theft.

Regenerate after boundary edits. Cache the four original GeoTIFFs and four
GeoJSONs outside the repo; live sources change. See [credits](../../assets/credits/sf_world.md).
The little-endian data file starts with compressed signed centimetres, then a
JSON road/transit network, then sparse signed X/Z cell keys and their footprint
JSON. Each payload is prefixed by raw and compressed u32 lengths, then zlib bytes.
Only requested footprint cells are decompressed. Coverage texture RGB stores
roads, approximate urban density and footprints respectively.

For local OSM testing in a disposable checkout, append
`--osm /path/to/SanFrancisco.osm.pbf` to replace the road and building layers.
This was tested with the [BBBike extract](https://download.bbbike.org/osm/bbbike/SanFrancisco/).
The resulting files are **not** for commit or distribution under project policy.
Use `--output /path/outside/repo` to inspect a bake without replacing the project files.
