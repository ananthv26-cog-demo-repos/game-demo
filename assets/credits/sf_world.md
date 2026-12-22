## City data

`city/walks.sfdata` uses the same DataSF streets and building footprints
below. Rebuild with `uv run tools/bake_walks.py /path/to/external/cache`
after the city bake. Sidewalk setbacks and crossing placements are inferred,
not surveyed pedestrian rights of way or signal timings.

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

`city/parking.sfdata` and the parking lanes in `city/cover.png` use the above
street centerlines and SFMTA's [On-Street Parking Census](https://data.sf.gov/d/9ivs-nf5y)
([ODC PDDL 1.0](https://opendatacommons.org/licenses/pddl/1-0/)). Counts from
2008–2014 inform game density; positions and occupancy are synthetic.

`city/sidewalks.sfdata` is a local placement layer derived from the same
DataSF streets and footprints, not a survey of individual objects.
Regenerate with `uv run tools/bake_sidewalks.py` after updating the city bake.

No reference photos, third-party tiles or OpenStreetMap database are bundled.
The local traffic graph (`assets/city/traffic.sfdata`) uses the same Public Works
streets and their one-way codes, matched to the baked road vertices. Rebuild
with `uv run tools/bake_traffic.py` after changing the DataSF survey. Direction
and class filters are not a complete model of posted traffic restrictions.
An optional local OpenStreetMap bake uses © OpenStreetMap contributors,
[ODbL](https://www.openstreetmap.org/copyright); do not commit that bake.
