# Walk-in rooms

Instance `bar.tscn`, `shop.tscn`, `lobby.tscn`, `apartment.tscn` or `office.tscn`.
For a named building, inherit one as `<district>_<venue>.tscn`.
Place the origin at sidewalk height, centered on the threshold, with **+Z
facing the street**. Rotate about Y, not scale. Leave a 10 m wide opening
and an empty bay extending 9 m inward and 4 m high. The supplied frontage,
floor slab (20 cm below grade), walls and roof include world collision.
Keep district pavement level across the 2.4 m doorway; do not put building
collision across the bay. The sign projects 17 cm over the pavement.

The layer-2 player preloads furnishings on approach. Layer-7 automatic doors
slide open from either side without consuming input or moving the player.
`Arrival` and `Return` are optional spawn anchors, not teleport destinations.
Use `Inside` (group `indoor_volume`) to detect indoor players, not `Approach`.
The shut door hides the furnishings when no player is inside. Leaving the
approach volume frees them; the solid shell remains.

For a street-facing hillside shop, use `loft_shop.tscn` instead. This variant
is 8.92 m wide, 9 m deep, 3.74 m high. Its window sill is 58 cm high, with
skirting to −55 cm. Level the pavement across the door. The glazing is real:
this shop keeps its room resident with the district, even with no player
nearby. Add `-- --loft` to the preview command to start outside its windows.

- Listen for `room_loaded(room)` / `room_unloading(room)` on the
  `enterable_interior` root. A late subscriber can inspect its `room` property.
  Parent temporary content under that node (group `interior_room`, metadata
  `interior_type`). Keep persistent state outside the streamed subtree.
- The shop and bar have floor-level `Staff`, `Patron1`–`Patron3` and `Counter`
  markers under the room. `Counter` is in `shop_counter`, with `shop_type`
  (`gear` or `bar`) and `shop_name` from the root's `venue_name`. Printed signs
  are static artwork, not generated from the name.

Run `godot --path . res://scenes/interiors/preview.tscn` to walk the row
(WASD, Shift, mouse, Esc releases cursor). From left to right: apartment,
lobby, bar, shop, office. This fixture is independent of the game controller
and does not place venues in the city or implement NPCs, shopping or combat.
