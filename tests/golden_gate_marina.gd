extends SceneTree

const COAST := "Districts/golden_gate_marina/"
var failures := 0
var world := preload("res://scenes/world/sf_world.tscn").instantiate()


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		push_error(label)
		failures += 1


func _section(id: String) -> Node:
	var deadline := Time.get_ticks_msec() + 20000
	while not world.has_node(COAST + id) and Time.get_ticks_msec() < deadline:
		await process_frame
	_check(world.has_node(COAST + id), "Stream " + id)
	return world.get_node_or_null(COAST + id)


func _run() -> void:
	world.focus = Vector2(-6544, -1360)
	root.add_child(world)
	var park := await _section("Presidio")
	var span := await _section("Span")
	if span:
		await physics_frame
		_crossing(span)
		_test_steel(span)
		await _walk_onto_bridge()
		await _follow_walks(span)
	if park:
		_test_grass(park)
		await _visit(park)
	if span:
		await _walks(span)
	world.focus = Vector2(-4420, -1190)
	var marina := await _section("Marina")
	if marina:
		_check_waterfront(marina)
		_test_flats(marina)
		_check(not marina.lamps.is_empty(), "Marina fixtures have lights")
		if not marina.lamps.is_empty():
			var lamp: OmniLight3D = marina.lamps.front()
			world.clock.set_time(4, 19 * 60)
			var twilight := lamp.light_energy
			world.clock.set_time(4, 22 * 60)
			_check(twilight > 0 and lamp.light_energy > twilight, "Streetlights brighten through twilight")
			world.clock.set_time(5, 7 * 60)
			_check(is_zero_approx(lamp.light_energy), "Streetlights turn off at dawn")
	await process_frame
	_check(not world.has_node(COAST + "Presidio"), "Unload distant grove")
	world.focus = Vector2(-4732, -908)
	var palace := await _section("Palace")
	if palace:
		await _palace(palace)
	await _fillmore()
	await _laguna()
	if span:
		await _bridge_traffic(span)
		await _stop_and_take(span, 0, Vector3(110, 52, 1370))
		await _stop_and_take(span, 1, Vector3(0, 72, 0))
	world.free()
	await _bay_walk_atlas()
	if DisplayServer.get_name() == "headless":
		# The mixer releases playing streams in real time, not at fixed simulation FPS.
		OS.delay_msec(120)
		await process_frame
	print("Golden Gate and Marina: %d failures" % failures)
	quit(int(failures > 0))


func _bay_walk_atlas() -> void:
	var walk := preload("res://scenes/world/districts/golden_gate_marina/bay_walk.tscn").instantiate()
	root.add_child(walk)
	var city := walk.get_node("SFWorld")
	var atlas := city.get_node("DistrictMap/Atlas")
	atlas.toggle()
	_check(paused and atlas.can_process(), "Bay Walk pauses gameplay but keeps the atlas interactive")
	city.waypoint = Vector2(-1906.152, -635.7253)
	await atlas._teleport()
	var player := walk.get_node("Player") as CharacterBody3D
	var eyes := player.position + Vector3.UP * 1.5
	var front := Vector3.FORWARD.rotated(Vector3.UP, player.camera.yaw)
	var ray := PhysicsRayQueryParameters3D.create(eyes, eyes + front * 4, 1)
	for i in 60:
		await physics_frame
	_check(not paused and city.focus.distance_to(city.waypoint) < 48
			and player.get_world_3d().direct_space_state.intersect_ray(ray).is_empty(),
			"North Beach landing faces open space, not the pinned wall")
	atlas.toggle()
	city.waypoint = Vector2(-2158.09, 3287.805)
	await atlas._teleport()
	_check(not paused and not city.is_map_open() and city.focus.distance_to(city.waypoint) < 10,
			"Bay Walk reaches Chispa: " + atlas._travel_error)
	walk.free()


func _palace(site: Node3D) -> void:
	await physics_frame
	var space := site.get_world_3d().direct_space_state
	for i in 8:
		var radial := Vector3.RIGHT.rotated(Vector3.UP, i * TAU / 8)
		var start := site.global_position + Vector3.UP
		var passage := PhysicsRayQueryParameters3D.create(start + radial * 2, start + radial * 25, 1)
		_check(space.intersect_ray(passage).is_empty(), "Open vault %d" % i)
		var pier := radial.rotated(Vector3.UP, PI / 8)
		var wall := PhysicsRayQueryParameters3D.create(start + pier * 10, start + pier * 25, 1)
		_check(space.intersect_ray(wall).get("collider") == site, "Solid pier %d" % i)
	var player := preload("res://scenes/player/player.tscn").instantiate()
	player.position = site.to_global(Vector3(-99, 0.3, 0))
	player.rotation.y = -PI / 2
	root.add_child(player)
	Input.action_press("sprint")
	Input.action_press("move_forward")
	for i in 1200:
		await physics_frame
		if site.to_local(player.position).x >= -2.5:
			break
	Input.action_release("move_forward")
	Input.action_release("sprint")
	for i in 22:
		await physics_frame
	var point := site.to_local(player.position)
	_check(point.x > -3 and point.x < -0.8 and player.is_on_floor(),
		"Walk from Palace Drive through the hall to the instrument: %s" % point)
	var harp := site.get_node("SkyHarp")
	await _toggle("interact")
	_check(harp.flock.visible, "Sky harp starts the flock")
	await _toggle("interact")
	_check(not harp.flock.visible, "Sky harp stops the flock")
	player.queue_free()
	await process_frame


func _walks(span: Node3D) -> void:
	var street_models := preload("res://scripts/npc/crowd.gd").STREET.size()
	var traffic := world.get_node("FootTraffic")
	var entrance := Vector3(155.5, 52.4, 1420.8)
	world.clock.set_time(4, 22 * 60)
	for site: Vector3 in [entrance, Vector3(0, 72, 0), Vector3(0, 54, -1280)]:
		var p := span.to_global(site)
		world.focus = Vector2(p.x, p.z)
		for i in 100:
			await physics_frame
		var moving := [0, 0]
		var chatting := 0
		for person in traffic.get_children():
			var local := span.to_local(person.global_position)
			if site.x == 0:
				_check(absf(local.x) > 9.48 and absf(local.x) < 13.15, "Stay on the raised walks")
			_check(absf(local.y - site.y) < 3, "Walk on the deck, not terrain below")
			if person.portal:
				chatting += 1
				_check(person.model_index >= street_models, "Friends use the nightlife cast")
				var spot := Vector2(person.position.x, person.position.z)
				for walker in traffic.get_children():
					if not walker.portal:
						var nearest := Geometry2D.get_closest_point_to_segment(spot, walker.path[0], walker.path[1])
						_check(spot.distance_to(nearest) > 0.56, "Walkers can pass railing visitors")
				_check(person.voice and person.voice.recordings.has_all(person._lines)
					and person._lines[1] in ["Still watching the lights?", "See you at the next show."],
					"Night visitors talk about the ships or the show")
			elif person.position.distance_to(person.home) > 0.5:
				_check(person.model_index < street_models, "Walkers use the street cast")
				moving[int(local.x > 0)] += 1
		_check(moving[0] + moving[1] >= 4, "Walkers near %s" % site)
		if site.x == 0:
			_check(moving.min() > 0, "Both sides populated")
		_check(traffic.get_child_count() <= traffic.LIMIT, "Share the city crowd cap")
		_check(chatting >= 2, "Evening friends gather at the railing")
	world.clock.set_time(5, 6 * 60 + 20)
	for i in 90:
		await physics_frame
	_check(traffic.get_child_count() >= 4, "Bridge remains populated by day")
	_check(not traffic.get_children().any(func(person): return person.portal != null),
			"Night groups resume walking by day")
	world.clock.set_time(5, 12 * 60)
	for i in 90:
		await physics_frame
	_check(traffic.get_child_count() >= 4, "Daytime walkers remain on the same stretch")
	for person in traffic.get_children():
		_check(person.model_index < street_models, "No nightlife cast at noon")


func _fillmore() -> void:
	const CHESTNUT := Vector2(-3660.34, -679.94)
	const LOMBARD := Vector2(-3639.64, -572.31)
	world.focus = CHESTNUT
	var blocks := await _section("CowHollow")
	if not blocks:
		return
	var deadline := Time.get_ticks_msec() + 30000
	while blocks.is_processing() and Time.get_ticks_msec() < deadline:
		await process_frame
	_check(not blocks.is_processing(), "Finish Marina collision tiles")
	var detail: MeshInstance3D
	for tile in blocks.get_children():
		var faces := tile.get_node_or_null("StreetFaces")
		if faces and faces._center.distance_to(CHESTNUT) < 180:
			detail = faces
			break
	while detail and not detail.mesh and Time.get_ticks_msec() < deadline:
		await process_frame
	_check(detail != null and detail.mesh != null, "Stream street detail at Chestnut and Fillmore")
	await physics_frame
	var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state
	var east := Vector2.RIGHT.rotated(-0.165)
	var south := CHESTNUT.direction_to(LOMBARD)
	for point: Vector2 in [CHESTNUT + south * 18, LOMBARD - south * 20]:
		for side in [-1, 1]:
			var lot: Vector2 = point + east * side * 25.0
			var top := Vector3(lot.x, world.ground_height(lot) + 30, lot.y)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(top, top - Vector3.UP * 29, 1))
			_check(not hit.is_empty() and blocks.is_ancestor_of(hit.collider), "Mapped lot at %s" % lot)
	for i in 111:
		var p := CHESTNUT.lerp(LOMBARD, i / 110.0)
		var start := Vector3(p.x, world.ground_height(p) + 1, p.y)
		var across := Vector3(east.x, 0, east.y) * 5.5
		var ray := PhysicsRayQueryParameters3D.create(start - across, start + across, 1)
		var hit := space.intersect_ray(ray)
		_check(hit.is_empty() or not blocks.is_ancestor_of(hit.collider), "Open Fillmore at %s" % p)
	var player := preload("res://scenes/player/player.tscn").instantiate()
	var walk := CHESTNUT - east * 21 - east.orthogonal() * 7.25
	player.position = Vector3(walk.x, world.ground_height(walk) + 0.1, walk.y)
	root.add_child(player)
	player.camera.yaw = atan2(east.x, east.y)
	Input.action_press("move_forward")
	# At 1.65 m/s the 12 m sidewalk walk takes just over seven seconds.
	for i in 9 * Engine.physics_ticks_per_second:
		await physics_frame
	Input.action_release("move_forward")
	var reached := Vector2(player.position.x, player.position.z)
	_check((walk - reached).dot(east) > 12, "Walk past Chestnut storefronts")
	player.free()
	world.focus = CHESTNUT - east * 750
	for i in 3:
		await process_frame
	_check(is_instance_valid(detail) and not detail.mesh, "Release facades independently of shells")


func _laguna() -> void:
	const HEIGHTS := {Vector2(-3275.455, -1179.48): 4.25, Vector2(-3285.53, -1198.08): 3.47}
	const FORK := Vector2(-3285.1, -1175.6)
	world.focus = FORK
	var blocks := await _section("CowHollow")
	if not blocks:
		return
	await physics_frame
	var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state
	for p: Vector2 in HEIGHTS:
		var base := Vector3(p.x, world.ground_height(p), p.y)
		var ray := PhysicsRayQueryParameters3D.create(base + Vector3.UP * 20, base, 1)
		var hit := space.intersect_ray(ray)
		_check(not hit.is_empty() and blocks.is_ancestor_of(hit.collider)
			and absf(hit.position.y - base.y - HEIGHTS[p]) < 0.03, "Laguna park roof at %s" % p)
	for p: Vector2 in [Vector2(-3289, -1173.2), Vector2(-3282.4, -1177.5), Vector2(-3285, -1194.5)]:
		var a := Vector3(FORK.x, world.ground_height(FORK) + 1, FORK.y)
		var b := Vector3(p.x, world.ground_height(p) + 1, p.y)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1))
		_check(hit.is_empty(), "Clear Laguna footpath to %s" % p)


func _test_grass(park: Node) -> void:
	var ground: ShaderMaterial = world.get_node("Terrain").material
	for map in ["meadow", "meadow_n", "meadow_arm"]:
		var texture = ground.get_shader_parameter(map)
		_check(texture is Texture2D and texture == park.soil.get_shader_parameter(map),
			"City and coastal grass share " + map)
	var grove := preload("res://assets/models/props/presidio_grove.glb").instantiate()
	var oats: Mesh = park.meshes["Oats"]
	_check(oats != grove.get_node("Oats").mesh, "Leave the shared grove mesh untouched")
	var material := oats.surface_get_material(0) as ShaderMaterial
	_check(material != null, "Wild oats have a ground-blending material")
	if material:
		for map in ["blades", "blade_normal", "arm", "meadow"]:
			_check(material.get_shader_parameter(map) is Texture2D, "Wild oats bind " + map)
	var fine_grass: Mesh = grove.get_node("Grass").mesh
	var bounce: DirectionalLight3D = park.get_node("UnderstoryBounce")
	_check((bounce.light_cull_mask & 1) == 0, "Sky bounce excludes the city layer")
	var layers := {}
	for field in park.get_children():
		if field is MultiMeshInstance3D and field.multimesh.instance_count > 0:
			layers[field.multimesh.mesh] = field.layers
	for grass in [oats, fine_grass]:
		_check((layers.get(grass, 0) & bounce.light_cull_mask) != 0, "Both grass layers catch sky bounce")
	var rye: Mesh = park.get_node("Bar/Terrace").rye.tuft
	_check(rye != null and park.meshes["BeachRye"] == rye and layers.has(rye),
		"Torpedo Wharf plants rooted West Beach rye")
	var minute: int = world.clock.minute
	world.clock.set_time(4, 12 * 60)
	_check(bounce.visible and bounce.light_energy > 0, "Open canopy shade by day")
	world.clock.set_time(4, 22 * 60)
	_check(not bounce.visible, "No daytime fill at night")
	world.clock.set_time(4, minute)
	grove.free()


func _bridge_traffic(span: Node3D) -> void:
	var traffic := span.get_node("BridgeTraffic")
	var space := span.get_world_3d().direct_space_state
	for site: Vector3 in [Vector3(155, 52, 1420), Vector3(0, 72, 0), Vector3(0, 54, -1280)]:
		var p := span.to_global(site)
		world.focus = Vector2(p.x, p.z)
		world.clock.set_time(4, 22 * 60)
		for i in 30:
			await physics_frame
		var lit := 0
		for lamp: OmniLight3D in traffic.lamps:
			if lamp.visible and lamp.light_energy > 0 and lamp.global_position.distance_to(p) < 35:
				lit += 1
		_check(lit >= 2, "Light the deck at %s" % site)
		for hour: int in [22, 12]:
			world.clock.set_time(4, hour * 60)
			var positions := {}
			for car in traffic.cars:
				positions[car] = car.global_position
			for i in 30:
				await physics_frame
			var moving := [false, false]
			for car in traffic.cars:
				var at: Vector3 = car.global_position
				if positions.has(car) and positions[car].distance_to(at) > 4:
					moving[int(car.direction > 0)] = true
				var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.1, at + Vector3.DOWN * 0.15, 1)
				_check(not space.intersect_ray(ray).is_empty(), "Car follows deck at %s" % at)
				var deck: Vector3 = car.elevated_path.sample_baked(car.distance)
				_check(car.model.global_position.distance_to(deck) < 0.005, "Car model stays on bridge deck")
			_check(moving.all(func(ok): return ok), "Two-way traffic at %s at %d:00" % [site, hour])
		_check(not traffic.lamps.front().visible, "Daylight turns off bridge lamps")
		if site.z > 0:
			var lead: Node3D
			for car in traffic.cars:
				if car.direction > 0 and (not lead or car.distance > lead.distance):
					lead = car
			_check(lead != null, "Southbound traffic reaches the exit")
			if lead:
				var remaining: float = lead.elevated_path.get_baked_length() - lead.distance
				for i in ceili((remaining / lead.cruise + 0.5) * Engine.physics_ticks_per_second):
					await physics_frame
				_check(not is_instance_valid(lead), "Southbound traffic clears the terrain join")


func _stop_and_take(span: Node3D, lane_index: int, site: Vector3) -> void:
	var traffic := span.get_node("BridgeTraffic")
	var lane: Curve3D = traffic.lanes[lane_index]
	var at := lane.get_closest_offset(span.to_global(site))
	var player := preload("res://scenes/player/player.tscn").instantiate()
	player.position = lane.sample_baked(at) + Vector3.UP * 0.15
	root.add_child(player)
	var wanted := preload("res://scripts/core/wanted/wanted.gd").new()
	root.add_child(wanted)
	var cars := world.get_node("StreetCars")
	var driver: CharacterBody3D
	for tick in 420:
		await physics_frame
		for car in traffic.cars:
			if car.elevated_path != lane:
				continue
			var ahead: float = (at - car.distance) * car.direction
			if ahead > 0 and ahead < 40 and car.speed > 8:
				driver = car
		if driver and driver.speed == 0 and driver.global_position.distance_to(player.position) < 5:
			break
	_check(driver and driver.speed == 0, "Moving driver stops for the player at %s" % site)
	if driver and driver.speed == 0:
		var coach := driver.find_child("Coachwork", true, false)
		var door := driver.to_global(Vector3(1.8 if lane_index else -1.8, 0, 0))
		var corner := door - driver.global_basis.z * 3.5
		for goal: Vector3 in [corner, door]:
			Input.action_press("move_forward")
			for tick in 160:
				var delta: Vector3 = goal - player.position
				if Vector2(delta.x, delta.z).length() < 0.2:
					break
				player.camera.yaw = atan2(-delta.x, -delta.z)
				await physics_frame
			Input.action_release("move_forward")
		for tick in 310:
			await physics_frame
		_check(driver.held_at_door and cars._preview and cars._preview.prompt.visible
			and cars.marker == driver.global_position, "Wait through the walk and show the occupied door")
		var use := InputEventAction.new()
		use.action = &"enter_exit_vehicle"
		use.pressed = true
		Input.parse_input_event(use)
		await physics_frame
		use.pressed = false
		Input.parse_input_event(use)
		await physics_frame
		var stolen := wanted.suspect() as RigidBody3D
		_check(stolen and stolen.is_ancestor_of(coach) and not is_instance_valid(driver)
			and wanted.level == 2, "Take the same bridge car, remove traffic source and report theft")
		if stolen:
			Input.action_press("vehicle_accelerate")
			for tick in 75:
				await physics_frame
			Input.action_release("vehicle_accelerate")
			_check(stolen.linear_velocity.length() > 2, "Drive away on the deck")
	player.free()
	wanted.free()


func _test_flats(marina: Node) -> void:
	var kit := preload("res://assets/models/props/marina_kit.glb").instantiate()
	var changed := 0
	for i in 9:
		var key := "Flat%d" % i
		var base: Mesh = kit.get_node(key).mesh
		var flat: Mesh = marina.meshes[key]
		if base == flat:
			continue
		changed += 1
		_check(_street_faces(flat) == _street_faces(base), key + " keeps its original garage")
		_check(flat.get_faces() != base.get_faces(), key + " changes upper-floor geometry")
	_check(changed >= 5 and changed < 9, "Mix rebuilt and original Marina flats")
	kit.free()


func _street_faces(mesh: Mesh) -> PackedVector3Array:
	var result := PackedVector3Array()
	var faces := mesh.get_faces()
	for i in range(0, faces.size(), 3):
		if maxf(faces[i].y, maxf(faces[i + 1].y, faces[i + 2].y)) < 3.2:
			result.append_array(faces.slice(i, i + 3))
	return result


func _test_steel(span: Node3D) -> void:
	var towers := span.find_children("Fasteners", "MeshInstance3D", true, false)
	_check(towers.size() == 4, "Both faces of both towers have close hardware")
	for part: MeshInstance3D in towers:
		var frame := part.get_parent().get_node("Girders") as MeshInstance3D
		_check(part.material_override is ShaderMaterial and part.material_override == frame.material_override,
				"Shared steel finish on hardware and girders")
		_check(part.visibility_range_end > 0 and part.visibility_range_end < frame.visibility_range_end,
				"Drop fine joinery before the tower silhouette")
	var lights: Array = span.get("uplights")
	_check(lights.size() >= 8, "Tower uplights present")
	var day: int = world.clock.weekday
	var minute: int = world.clock.minute
	world.clock.set_time(day, 22 * 60)
	for finish: ShaderMaterial in [span.get("steel"), span.get("joinery")]:
		_check(finish.get_shader_parameter("night") > 0, "Night grade covers both steel finishes")
	for light: SpotLight3D in lights:
		_check(light.visible and light.light_energy > 0, "Illuminate tower steel at night")
	world.clock.set_time(day, 12 * 60)
	for finish: ShaderMaterial in [span.get("steel"), span.get("joinery")]:
		_check(is_zero_approx(finish.get_shader_parameter("night")), "Daytime paint stays ungraded")
	for light: SpotLight3D in lights:
		_check(not light.visible, "No tower lights in daytime")
	world.clock.set_time(day, minute)


func _crossing(span: Node3D) -> void:
	var path := PackedVector3Array([
		Vector3(-7098, 0, -1342), Vector3(-7179, 0, -1433), Vector3(-7218, 0, -1482),
		Vector3(-7244, 0, -1519), Vector3(-7266, 0, -1570), Vector3(-7277, 0, -1610),
		Vector3(-7285, 0, -1662), span.to_global(Vector3(0, 0, 1100)),
		span.to_global(Vector3(0, 0, -1550)),
	])
	var space := span.get_world_3d().direct_space_state
	for side: int in [-1, 1]:
		var height := 52.0
		for i in range(1, path.size()):
			var segment := path[i] - path[i - 1]
			var right := segment.cross(Vector3.UP).normalized()
			for meter in ceili(segment.length()):
				var p := path[i - 1] + segment.normalized() * (meter + 0.37) + right * (side * 4.8)
				var from := p + Vector3.UP * (height + 0.26)
				var ray := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 0.52, 1)
				var hit := space.intersect_ray(ray)
				if hit.is_empty():
					_check(false, "Discontinuous road near %s" % from)
					break
				height = hit.position.y


func _walk_onto_bridge() -> void:
	var player := preload("res://scenes/player/player.tscn").instantiate()
	var forward := Vector3(-0.671, 0, -0.741).normalized()
	var right := forward.cross(Vector3.UP)
	root.add_child(player)
	for side: int in [1, -1]:
		# From the Presidio pavement, cross the deck edge just south of the first rail.
		var rail := Vector3(-7109.625, 52.115, -1373.725) if side == 1 else Vector3(-7128.87, 52.115, -1356.095)
		var outward := right * side
		player.position = rail - forward * 2.0 + outward * 4.4 + Vector3.UP * 0.15
		player.velocity = Vector3.ZERO
		player.camera.yaw = atan2(-forward.x, -forward.z)
		for tick in 25:
			await physics_frame
		var across := "move_left" if side == 1 else "move_right"
		Input.action_press(across)
		for tick in 225:
			await physics_frame
		Input.action_release(across)
		_check((player.position - rail).dot(outward) < -1.0, "Walk across deck edge %d" % side)
		Input.action_press("move_forward")
		for tick in 240:
			await physics_frame
		Input.action_release("move_forward")
		var delta: Vector3 = player.position - rail
		_check(delta.dot(forward) > 4 and delta.y > 0.15 and player.is_on_floor(),
				"Walk onto raised sidewalk %d without jumping" % side)
	player.free()


func _follow_walks(span: Node3D) -> void:
	var player := preload("res://scenes/player/player.tscn").instantiate()
	root.add_child(player)
	# The west bend flares away from a straight chord between approach samples.
	var centerline := Vector3(82.55, 52.85, 1360.15)
	var forward := (span.global_basis * Vector3(-0.714, 0, -1)).normalized()
	var right := forward.cross(Vector3.UP)
	var oblique := forward.rotated(Vector3.UP, deg_to_rad(15))
	player.position = span.to_global(centerline) - right * 1.25
	_check(player.camera.guide_forward(oblique, 0.016).dot(right) > 0, "Guide inward from the outer rail")
	player.position = span.to_global(centerline) + right * 2.25
	_check(player.camera.guide_forward(oblique, 0.016) == oblique, "Do not steer across the road railing")
	var walks := get_nodes_in_group(&"elevated_walk")
	_check(walks.size() == 2, "Both bridge sidewalks have paths")
	for walk: Path3D in walks:
		var curve := walk.curve
		# Both sidewalks bend on the Presidio approach. Start aimed at the rail.
		var start := curve.get_closest_offset(Vector3(40, 54, 1270))
		for sign_z: int in [-1, 1]:
			var center := curve.sample_baked(start)
			var along := walk.global_basis * (curve.sample_baked(start + sign_z * 3) - center)
			player.position = walk.to_global(center) + Vector3.UP * 0.3
			player.velocity = Vector3.ZERO
			player.camera.yaw = atan2(-along.x, -along.z) + sign_z * deg_to_rad(20)
			for i in 30:
				await physics_frame
			Input.action_press("move_forward")
			Input.action_press("sprint")
			var hit_rail := false
			var biggest_turn := 0.0
			for i in 180:
				var previous: float = player.camera.yaw
				await physics_frame
				hit_rail = hit_rail or player.is_on_wall()
				biggest_turn = maxf(biggest_turn, absf(angle_difference(previous, player.camera.yaw)))
			Input.action_release("sprint")
			Input.action_release("move_forward")
			var here := walk.to_local(player.position)
			var finish := curve.get_closest_offset(here)
			var ahead := walk.global_basis * (curve.sample_baked(finish + sign_z * 3) - here)
			_check(not hit_rail and (finish - start) * sign_z > 20 and here.distance_to(curve.sample_baked(finish)) < 0.8,
				"Forward follows the bend without running into the rail")
			_check(biggest_turn < deg_to_rad(3) and -player.camera.global_basis.z.dot(ahead.normalized()) > 0.96,
				"View eases behind the player along the sidewalk")
	player.free()


func _visit(park: Node) -> void:
	var player := preload("res://scenes/player/player.tscn").instantiate()
	var start: Vector2 = park.TRAIL[0]
	player.position = Vector3(start.x, world.ground_height(start) + 0.2, start.y)
	root.add_child(player)
	Input.action_press("sprint")
	Input.action_press("move_forward")
	for point in park.TRAIL.slice(1, -1):
		for i in 1000:
			var delta: Vector2 = point - Vector2(player.position.x, player.position.z)
			if delta.length() < 1:
				break
			player.camera.yaw = atan2(-delta.x, -delta.y)
			await physics_frame
		_check(Vector2(player.position.x, player.position.z).distance_to(point) < 1, "Reach %s" % point)
	player.camera.yaw = 0.0
	for i in 485:
		await physics_frame
	Input.action_release("move_forward")
	_check(player.is_swimming(), "Enter the Bay from the end of the trail")
	Input.action_press("move_back")
	for i in 440:
		await physics_frame
	Input.action_release("move_back")
	Input.action_release("sprint")
	_check(not player.is_swimming() and player.position.z > -1372, "Walk back up the sand shelf")
	_check(park.locals.size() == 3, "Three trail residents")
	for resident in park.locals:
		_check(resident.has_node("Visual") and resident.is_in_group("npc"), "Cast " + resident.name)
		_check(resident.voice and resident.voice.recordings.has_all(resident._lines), "Trail dialogue " + resident.name)
	var terrace := park.get_node("Bar/Terrace")
	var closed_db: float = terrace.music.volume_db
	var closed_light: float = terrace.spill.light_energy
	var closed_filter: float = terrace.music.attenuation_filter_cutoff_hz
	var space: PhysicsDirectSpaceState3D = park.get_world_3d().direct_space_state
	for x in [-3.3, 0, 3.3]:
		var from: Vector3 = terrace.to_global(Vector3(x, 1, .72))
		var ray := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * .9, 1)
		_check(space.intersect_ray(ray).is_empty() == (x == 0), "Solid planters and clear approach")
	var hosts := {"Shop": "Val", "Bar": "Sal", "Office": "Cal"}
	var paving: Array[AABB] = []
	for mesh in park.find_children("*", "MeshInstance3D", true, false):
		var mat = mesh.material_override
		if mat is ShaderMaterial and mat.shader == preload("res://scenes/world/districts/golden_gate_marina/promenade.gdshader"):
			paving.append(mesh.global_transform * mesh.get_aabb())
	for building in hosts:
		var door := park.get_node(building)
		var floor_area := AABB(door.global_position + Vector3(-4.8, -0.001, 0.2), Vector3(9.6, 0.002, 8.6))
		_check(not paving.any(func(box): return box.intersects(floor_area)), "No paving through " + building)
		var approach: Vector3 = door.global_position + Vector3(0, -0.001, -0.1)
		_check(paving.any(func(box): return box.has_point(approach)), "Paving reaches " + building)
		player.position = door.position + Vector3(0, 0.1, -1.4)
		player.velocity = Vector3.ZERO
		for i in 32:
			await physics_frame
		_check(door.has_node("Room") and door.get_node("Room").visible, "Open " + building)
		if building == "Bar":
			_check(terrace.music.volume_db > closed_db and terrace.music.attenuation_filter_cutoff_hz > closed_filter,
					"Open doors let the bar music through")
			_check(terrace.spill.light_energy > closed_light, "Bar light reaches the pavement")
		var host := door.get_node_or_null("Room/" + hosts[building])
		_check(host != null, "Staff " + building)
		if host:
			player.position = host.global_position + Vector3(0.92, 0.08, 0)
			player.velocity = Vector3.ZERO
			for i in 10:
				await physics_frame
			await _toggle("interact")
			_check(host.memory.has(player.get_instance_id()), "Talk to " + host.name)
	_check(is_equal_approx(terrace.music.volume_db, closed_db) and is_equal_approx(terrace.spill.light_energy, closed_light),
			"Music and light settle when the doors close")
	var bay := park.get_node("Launches")
	for boat in bay.boats:
		player.position = boat.global_position + Vector3(-3, 0.86, 0)
		await physics_frame
		await physics_frame
		await _toggle()
		_check(bay.active == boat, "Board " + boat.name)
		var berth: Vector3 = boat.global_position
		Input.action_press("vehicle_accelerate")
		var atlas := world.get_node("DistrictMap/Atlas")
		atlas.toggle()
		for i in 20:
			await physics_frame
		_check(boat.global_position == berth and is_zero_approx(boat.speed), "Atlas blocks throttle")
		atlas.toggle()
		for i in 120:
			await physics_frame
		Input.action_release("vehicle_accelerate")
		_check(berth.distance_to(boat.global_position) > 8, "Clear the dock: " + boat.name)
		Input.action_press("vehicle_handbrake")
		for i in 70:
			await physics_frame
		Input.action_release("vehicle_handbrake")
		await _toggle()
		_check(not bay.active and player.visible, "Disembark " + boat.name)
	player.free()


func _toggle(action := "enter_exit_vehicle") -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	root.push_input(event)
	await physics_frame
	await physics_frame
	event.pressed = false
	root.push_input(event)


func _check_waterfront(marina: Node) -> void:
	var overlays := 0
	for batch in marina.find_children("*", "MultiMeshInstance3D", true, false):
		if batch.multimesh.mesh == marina.meshes.Boulevard:
			overlays += 1
	_check(overlays == int(world.data.osm), "only the mask-only OSM build needs the old paint")
	var wheel := marina.get_node_or_null("Green/Tidewheel") as MeshInstance3D
	_check(wheel != null, "stream the kinetic sculpture with the boulevard")
	if not wheel:
		return
	var green := wheel.get_parent()
	var sign := green.get_node_or_null("Laguna") as MeshInstance3D
	var driver := Vector3(-3354, 5.7, -1159)
	_check(sign != null and sign.basis.z.dot(sign.position.direction_to(driver)) > 0.98
			and sign.visibility_range_end > driver.distance_to(sign.position),
			"Laguna chevrons face eastbound traffic before the bend")
	var approach := Vector3(-3994.0, 1.0, -1273.5)
	var end := wheel.position + Vector3(0.7, 0.8, 4.0)
	var space := wheel.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(approach, end, 1)
	_check(space.intersect_ray(query).is_empty(), "clear trail from the curb to the sculpture")
	_check(wheel.position.distance_to(approach) > 80 and green.lamps.size() > 20,
			"open Green with lights on the perimeter")
