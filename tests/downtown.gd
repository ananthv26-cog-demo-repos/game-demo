extends SceneTree

const SF := preload("res://scenes/world/sf_world.tscn")
const Clock := preload("res://scenes/world/city_clock.gd")
const DISTRICT := "Districts/downtown_embarcadero"

var failures := 0


# Keep citywide lookups (including billboard sites) intact in the standalone test.
class DowntownOnly extends "res://scenes/world/sf_world.gd":
	func _stream_district(id: String, distance: float) -> void:
		if id == "downtown_embarcadero":
			super(id, distance)


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failures += 1


func _run() -> void:
	var world := SF.instantiate()
	world.set_script(DowntownOnly)
	root.add_child(world)
	world.clock.seconds_per_second = 0
	world.clock.set_time(Clock.Day.SATURDAY, 719)
	var deadline := Time.get_ticks_msec() + 30000
	var partial := false
	while not world.has_node(DISTRICT + "/Embarcadero") and Time.get_ticks_msec() < deadline:
		await process_frame
		partial = partial or _shows_partial_market(world)
	var plaza := world.get_node_or_null(DISTRICT + "/MarketHours")
	if not plaza:
		push_error("Downtown failed to stream")
		quit(1)
		return
	var district := world.get_node(DISTRICT)
	_check(district.get_parent().get_child_count() == 1, "Only Downtown streams")
	_check(district.has_node("MissionMain"), "Billboards install even in isolated Downtown")
	_check(plaza.has_node("SaturdayStalls"), "Arriving while open")
	while not district.visible and Time.get_ticks_msec() < deadline:
		await process_frame
		partial = partial or _shows_partial_market(world)
	_check(not partial, "Arriving beside an open market never shows it half built")
	_check(district.visible and plaza.get_node("SaturdayStalls").get_child_count() == 120, "Downtown appears with its full market")
	# Let the nearest booths fill with people.
	for i in 60:
		await process_frame
	await _check_conversation(plaza.get_node("SaturdayStalls").find_child("Ana", true, false))
	_check_patrols(district)
	await _check_streaming(world, plaza.get_node("SaturdayStalls"))
	_advance_minute(world.clock)
	_check(not plaza.has_node("SaturdayStalls"), "Noon closing")
	_check(not get_nodes_in_group("npc").filter(district.is_ancestor_of).any(
		func(n): return n.role in ["farmer", "shopper"]),
		"No active market interactions at noon")
	await _check_packing(plaza)
	world.focus = Vector2.ZERO
	var signs := 0
	for node in plaza.get_children():
		if node is MeshInstance3D and node.mesh is TextMesh and "8 AM – NOON" in node.mesh.text:
			signs += 1
	_check(signs == 2, "Hours remain on both faces at noon")
	world.clock.set_time(Clock.Day.SUNDAY, 540)
	_check(not plaza.has_node("SaturdayStalls") and not plaza.has_node("PackingUp"), "No Sunday market or cleanup")
	world.clock.set_time(Clock.Day.SATURDAY, 479)
	_check(not plaza.has_node("SaturdayStalls"), "Not yet open at 07:59")
	await _check_setup(world, plaza)
	_advance_minute(world.clock)
	var market := plaza.get_node("SaturdayStalls")
	_check(market.get_child_count() == 120, "Full Saturday roster opens at 08:00")
	_check(market.is_visible_in_tree() and market.can_process(), "Stands are revealed and solid at 08:00")
	var sections := {"front": 0, "driveway": 0, "bay": 0}
	var crossings := {"promenade": 0, "street": 0, "corner": 0}
	for booth: Node3D in market.get_children():
		var pos := booth.position
		if pos.x > 105:
			sections.driveway += 1
		elif pos.z < -40:
			sections.bay += 1
		else:
			sections.front += 1
			if booth.name.begins_with("Crossing"):
				crossings.promenade += 1
				var walk: Vector3 = plaza.to_local(booth.global_position)
				_check(absf(walk.z) < 4 and absf(walk.x + 13.5) > 4, "Leave room to turn into the market")
				var at := Vector2(walk.x, walk.z)
				var sightline := Geometry2D.get_closest_point_to_segment(at,
					Vector2(0.8, -1.6), Vector2(-13.5, -6))
				_check(at.distance_to(sightline) > 2.4, "See the turn arrow from the old sign edge")
			elif booth.name.begins_with("Steuart"):
				crossings.street += 1
				var at := booth.global_position
				var along := (at.x - at.z) / sqrt(2)
				var across := absf(at.x + at.z) / sqrt(2)
				_check(along > 10 and along < 15 and across > 5 and across < 16,
					"Keep street stalls off the rails and clock axis, facing the junction")
			elif booth.name.begins_with("Corner"):
				crossings.corner += 1
				var at := booth.global_position.rotated(Vector3.UP, -PI / 4)
				_check(at.x > -26 and at.x < -16 and at.z < -14 and at.z > -18,
					"Keep the near pair on the sidewalk before the turn")
			else:
				_check(absf(pos.x) > 18 and pos.z >= 17 and pos.z < 25, "Stay off central approach and road")
	_check(crossings == {"promenade": 8, "street": 6, "corner": 2}, "Stands flank both approaches")
	_check(sections == {"front": 60, "driveway": 24, "bay": 36}, "Saturday footprint")
	_check_approach(district.get_node("FerryPlaza"))
	var roles := {"commuter": 0, "farmer": 0, "shopper": 0}
	var goodbyes := {"commuter": "See you on the boat.", "farmer": "We'll be here next Saturday too.",
		"shopper": "I'll grab one for the ride home."}
	for person in get_nodes_in_group("npc").filter(district.is_ancestor_of):
		if person.role not in roles:
			continue
		roles[person.role] += 1
		var visual: Node = person.get_node_or_null("Visual")
		_check(visual != null and visual.find_child("Skeleton3D", true, false) != null,
			"%s has a rigged model" % person.name)
		_check(person._lines.size() == 2 and person._lines[1] == goodbyes[person.role], "District dialogue for %s" % person.name)
	_check(roles == {"commuter": 16, "farmer": 6, "shopper": 6}, "Street and market crowds spawned")
	var venues := get_nodes_in_group("enterable_interior").filter(world.get_node(DISTRICT).is_ancestor_of)
	_check(venues.size() == 4, "Four walk-in venues")
	for venue in venues:
		await _walk_through(venue)
	world.free()
	await process_frame
	await process_frame
	print("Downtown: %d failures." % failures)
	quit(int(failures > 0))


func _shows_partial_market(world: Node3D) -> bool:
	var district := world.get_node_or_null(DISTRICT) as Node3D
	return district != null and district.is_visible_in_tree() \
		and district.get_node("MarketHours/SaturdayStalls").get_child_count() < 120


func _wait_for_stands(market: Node3D) -> void:
	var built := market.get_child_count()
	for i in 150:
		await process_frame
		_check(market.get_child_count() - built <= 1, "At most one stand is built per frame")
		built = market.get_child_count()
	_check(built == 120, "Every stand is ready within seconds")


func _check_setup(world: Node3D, plaza: Node3D) -> void:
	var setup := plaza.get_node("MarketSetup") as Node3D
	await _wait_for_stands(setup)
	_check(not setup.is_visible_in_tree(), "Stands stay out of sight before opening")
	var booth := setup.get_child(20) as Node3D
	var ray := PhysicsRayQueryParameters3D.create(
		booth.to_global(Vector3(0, 0.5, 4)), booth.to_global(Vector3(0, 0.5, 1.05)), 1)
	_check(world.get_world_3d().direct_space_state.intersect_ray(ray).is_empty(),
		"Hidden stands leave the plaza walkable")
	world.clock.set_time(Clock.Day.FRIDAY, 479)
	_check(not plaza.has_node("MarketSetup"), "Setup only on Saturday")
	world.clock.set_time(Clock.Day.SATURDAY, 479)
	await _wait_for_stands(plaza.get_node("MarketSetup"))


func _check_patrols(district: Node3D) -> void:
	var market := district.get_node("MarketHours/SaturdayStalls")
	for actor in get_nodes_in_group("npc").filter(district.is_ancestor_of):
		if actor.role != "commuter":
			continue
		var start := Vector2(actor.home.x, actor.home.z)
		var end := Vector2(actor.destination.x, actor.destination.z)
		for booth: Node3D in market.get_children():
			var at := Vector2(booth.global_position.x, booth.global_position.z)
			var closest := Geometry2D.get_closest_point_to_segment(at, start, end)
			_check(at.distance_to(closest) > 2.5, booth.name + " overlaps " + actor.name + "'s patrol")


func _check_conversation(vendor: Node3D) -> void:
	var player := Node3D.new()
	player.add_to_group(&"player")
	player.position = vendor.global_position + vendor.get_parent().global_basis.z * 0.75
	root.add_child(player)
	for i in 10:
		await physics_frame
	var caption := vendor.find_children("*", "Label3D", false, false)[0] as Label3D
	_check(caption.visible and "Talk to Ana" in caption.text, "Downtown alone shows the market prompt")
	var action := InputEventAction.new()
	action.action = &"interact"
	action.pressed = true
	root.push_input(action)
	_check(caption.visible and "Golden pears" in caption.text, "Interact reaches the vendor once")
	action.pressed = false
	root.push_input(action)
	player.free()


func _advance_minute(clock: Clock) -> void:
	clock.seconds_per_second = 60.0
	clock._process(1.0)
	clock.seconds_per_second = 0.0


func _check_packing(plaza: Node3D) -> void:
	var packing := plaza.get_node("PackingUp")
	_check(packing.get_child_count() == 120, "No one-frame disappearance at closing")
	var people := packing.find_children("*", "CharacterBody3D", true, false)
	_check(people.size() > 12, "The active pier crowd and orchard crew stay for teardown")
	var starts := people.map(func(n): return n.global_position)
	for i in 120:
		await process_frame
	var moving := 0
	for i in people.size():
		if people[i].global_position.distance_to(starts[i]) > 0.6:
			moving += 1
	_check(moving > 3, "Shoppers disperse under their own power")
	var folding := packing.get_children().filter(func(n): return n.get_node("Counter").scale.y < 1.0)
	_check(not folding.is_empty() and folding.size() < 120, "Staggered packing")
	# Fast-forward the remaining pack-up without changing the city's clock.
	Engine.time_scale = 4.0
	await create_timer(12.0).timeout
	_check(packing.find_children("*", "StaticBody3D", true, false).is_empty(), "All stalls release collision")
	_check(people.any(func(n): return is_instance_valid(n) and n.has_node("HandTruck")),
		"Farmers take their loads with them")
	await create_timer(17.0).timeout
	Engine.time_scale = 1.0
	_check(not plaza.has_node("PackingUp") and not people.any(is_instance_valid),
		"No market subtree or actors remain after packing")


func _check_drive_view(plaza: Node3D, panel: MeshInstance3D) -> void:
	var trees := plaza.find_children("StreetTree*", "MeshInstance3D", false, false)
	_check(trees.size() == 14, "One canopy per promenade tree")
	var start := Vector2(67.947, -28.605)
	var end := Vector2(46.568, -57.448)
	var view := PackedVector2Array([start, Vector2(55.592, -45.387), end])
	var space := plaza.get_world_3d().direct_space_state
	for i in range(ceil(start.distance_to(end) * 8)):
		var at := start.move_toward(end, i / 8.0)
		var ray := PhysicsRayQueryParameters3D.create(Vector3(at.x, 1.45, at.y), panel.global_position, 1)
		if not space.intersect_ray(ray).is_empty():
			_check(false, "Solid object hides the market guide from %s" % at)
			break
	for x in [-panel.mesh.size.x / 2, panel.mesh.size.x / 2]:
		var edge := panel.to_global(Vector3(x, -0.61, 0))
		view.append(Vector2(edge.x, edge.z))
		_check(edge.y > 4, "Drive approach sign clears the canopies")
	# Cover the entire camera sweep, including clearance for wind and lane drift.
	var hull := Geometry2D.offset_polygon(Geometry2D.convex_hull(view), 0.4)[0]
	for tree: MeshInstance3D in trees:
		var bounds := tree.get_aabb()
		var canopy := PackedVector2Array()
		for i in 8:
			var corner := tree.to_global(bounds.get_endpoint(i))
			canopy.append(Vector2(corner.x, corner.z))
		_check(Geometry2D.intersect_polygons(hull, Geometry2D.convex_hull(canopy)).is_empty(),
			"Canopy at %s clears the drive approach" % tree.position)


func _check_approach(plaza: Node3D) -> void:
	var arrows := plaza.find_children("MarketGuide*", "MeshInstance3D", false, false).filter(
		func(sign): return is_equal_approx(absf(sign.basis.z.x), 1.0))
	_check(arrows.size() == 2, "One double-sided banner at the turn")
	if arrows.size() != 2:
		return
	_check(arrows[0].position.distance_to(arrows[1].position) < 0.1, "Turn arrows share the crossing")
	var steuart := plaza.get_node_or_null("SteuartGuide") as MeshInstance3D
	_check(steuart != null, "Named market turn at Steuart")
	if steuart:
		_check(steuart.mesh.size == arrows[0].mesh.size, "Street and plaza guides share a scale")
		for eye in [Vector3(-35, 1.66, 35), Vector3(-18.12, 1.69, 18.12)]:
			var toward: Vector3 = eye.direction_to(steuart.global_position)
			_check(toward.dot(-steuart.global_basis.z) > 0.85 and toward.x + toward.z < -0.1,
				"Steuart guide faces the tracks left of the clock")
	_check_drive_view(plaza, arrows[0])
	var turn: Vector3 = arrows[0].position
	turn.y = 0.65
	var walk := [Vector3(3, 0.65, -6), Vector3(-29, 0.65, -6), turn, Vector3(turn.x, 0.65, -45)]
	var space := plaza.get_world_3d().direct_space_state
	var lane := PhysicsRayQueryParameters3D.create(
		Vector3(-10.6, 1, 15).rotated(Vector3.UP, -PI / 4),
		Vector3(-10.6, 1, 7).rotated(Vector3.UP, -PI / 4), 1)
	_check(space.intersect_ray(lane).is_empty(), "Steuart mast stays outside the curb lane")
	for i in range(1, walk.size()):
		for side in [-0.65, 0.0, 0.65]:
			var offset := Vector3(0, 0, side) if i < 3 else Vector3(side, 0, 0)
			var ray := PhysicsRayQueryParameters3D.create(
				plaza.to_global(walk[i - 1] + offset), plaza.to_global(walk[i] + offset), 1)
			_check(space.intersect_ray(ray).is_empty(), "Walk from the old aisle through the market signs")


func _check_streaming(world: Node3D, market: Node3D) -> void:
	world.focus = Vector2(-35, 35)
	for i in 12:
		await process_frame
	var street := market.get_children().filter(func(n):
		return n.name.begins_with("Steuart") or n.name.begins_with("Corner"))
	_check(street.size() == 8 and street.all(func(n):
		return get_nodes_in_group("npc").filter(n.is_ancestor_of).any(func(person): return person.role == "farmer")),
		"Visible Market Street booths are staffed from the start of the walk")
	var previous: Node3D
	for zone in ["North", "Driveway", "Pier"]:
		var booth := market.find_child(zone + "*", false, false) as Node3D
		world.focus = Vector2(booth.global_position.x, booth.global_position.z)
		# At most one booth populates per frame.
		for i in 42:
			await process_frame
		var farmers := get_nodes_in_group("npc").filter(func(n): return n.role == "farmer")
		_check(farmers.filter(booth.is_ancestor_of).size() == 1, zone + " has exactly one vendor")
		_check(get_nodes_in_group("npc").filter(booth.is_ancestor_of).any(
			func(n): return n.role == "shopper"), zone + " attracts shoppers")
		if previous:
			_check(get_nodes_in_group("npc").filter(previous.is_ancestor_of).is_empty(),
				"Faraway crowds despawn")
		previous = booth


func _walk_through(venue: Node3D) -> void:
	var body := CharacterBody3D.new()
	body.collision_layer = 2
	body.collision_mask = 1
	var collider := CollisionShape3D.new()
	collider.shape = CapsuleShape3D.new()
	collider.shape.radius = 0.3
	collider.shape.height = 1.8
	body.add_child(collider)
	root.add_child(body)
	var start: Vector3 = venue.get_node("Return").global_position + Vector3.UP * 0.94
	body.position = start
	for i in 28:
		await physics_frame
	_check(venue.room and venue.room.visible, "Approach opens " + venue.name)
	var travel: Vector3 = venue.get_node("Arrival").global_position + Vector3.UP * 0.94 - start
	for direction in [1, -1]:
		var hit := body.move_and_collide(travel * direction)
		if hit:
			push_error("%s doorway obstructed at %s by %s" % [venue.name, hit.get_position(), hit.get_collider().get_path()])
			failures += 1
			break
		await physics_frame
	body.free()
