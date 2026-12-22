extends SceneTree

const CityData := preload("res://scenes/world/city_data.gd")
const Clock := preload("res://scenes/world/city_clock.gd")
const World := preload("res://scenes/world/sf_world.gd")
const SF := preload("res://scenes/world/sf_world.tscn")
const Terrain := preload("res://scenes/world/terrain.gd")
const Traffic := preload("res://scripts/core/traffic/street_stream.gd")

var world: World
var failures := 0
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var environment := WorldEnvironment.new()
	environment.name = "Environment"
	environment.environment = preload("res://scenes/world/sf_cyberpunk_environment.tres")
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	root.add_child(environment)
	root.add_child(sun)
	world = SF.instantiate()
	root.add_child(world)
	_test_lighting(environment, sun)
	environment.free()
	sun.free()
	_test_data()
	_test_clock()
	_test_map()
	_test_drone_patrols()
	_test_police_response()
	_test_air_patrol()
	await _test_streaming()
	if not world.data.osm:
		await _test_traffic()
	var data := world.data
	world.free()
	await _test_terrain(data)
	print("SF world suite: %d checks, %d failures." % [checks, failures])
	quit(int(failures > 0))


func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + label)


func _test_data() -> void:
	var data := world.data
	_check(get_first_node_in_group(&"sf_world") == world, "world discoverable")
	_check(world.district_name_at(Vector2.ZERO) == "Downtown / Embarcadero", "Steuart origin")
	_check(absf(world.ground_height(Vector2.ZERO)) < 0.1, "Steuart datum")
	_check(absf(world.ground_height(Vector2(-1101, 1108)) - 8.23) < 0.3, "Powell approach")
	_check(absf(world.ground_height(Vector2(-760, 764)) - 10.74) < 0.3, "3rd Street crest")
	_check(absf(world.ground_height(Vector2(-385, 387)) - 1.72) < 0.3, "1st Street descent")
	var drop := world.ground_height(Vector2(-2194, -820)) - world.ground_height(Vector2(-2050, -844))
	_check(absf(drop - 32.8) < 1.0, "Lombard switchbacks")
	_check(world.ground_height(Vector2(-2090, -187)) > 57.0, "Hyde above tunnel")
	_check(world.ground_height(Vector2(-1172, 1172)) > 7.0, "Market above Powell station")
	var north := Vector2(-0.164, -0.986).normalized()
	for start in [Vector2(-1849, -534), Vector2(-1992, -510)]:
		var sharpest := 0.0
		for i in range(1, 55):
			var p: Vector2 = start + north * i
			var before := world.ground_height(p) - world.ground_height(p - north)
			var after := world.ground_height(p + north) - world.ground_height(p)
			sharpest = maxf(sharpest, absf(after - before))
		_check(sharpest < 0.08, "rounded road profile north of %s" % start)
	_check(absf(CityData.CLOCK_TOWER.length() - 147) < 1, "sightline to clock")
	_check(absf(CityData.CLOCK_TOWER.distance_to(CityData.FERRY_HALL) - 19) < 1, "clock not hall centroid")
	var streets := world.roads_in(Rect2(-8, -8, 16, 16))
	_check(not streets.is_empty(), "minimap has local streets")
	if not data.osm:
		var ferry := false
		for footprint in data.footprints_in_cell(Vector2i(0, -1)):
			if footprint.id == "201006.0000058":
				ferry = Geometry2D.is_point_in_polygon(CityData.FERRY_HALL, footprint.rings[0])
		_check(ferry, "DataSF Ferry Building footprint")
		for path in streets:
			for point in path:
				_check(point.distance_to(CityData.CLOCK_TOWER) > 50, "no road to clock from Steuart")
	var turn := false
	for path in data.transit:
		for point in path:
			if point.distance_to(Vector2(85, 88)) < 5:
				turn = true
	_check(turn, "F turns via Don Chee Way")
	var area := 0.0
	for d in data.districts:
		_check(world.district_name_at(d.position) == d.name, d.landmark + " in district")
		for i in d.boundary.size():
			area += d.boundary[i - 1].cross(d.boundary[i]) * 0.5
	_check(is_equal_approx(area, CityData.FRAME.get_area()), "districts cover survey")
	_check(world.get_node("WaterArea").is_in_group(&"swimmable"), "swimming group")
	_check(world.get_node("WaterArea").collision_layer == 64, "water detection layer")
	_check(world.ground_height(Vector2(370, 188)) < -2, "bay below water")
	if not data.osm:
		_test_approach(Vector2(-1604.27, -844.57), Vector2(-1676.03, -906.19), 1)
		_test_approach(Vector2(-2173.89, 3278.97), Vector2(-2088.45, 3271.94), 2)
		# Mission crosses Z=3072 on the next block north.
		_test_approach(Vector2(-2188.77, 3099.07), Vector2(-2203.64, 2921.63), 2)
		_check(_keeps_mask(Vector2(-754, 758)), "no side-street curb across Market at 3rd")
		_check(_keeps_mask(Vector2(39, 39)), "no traffic paint on the Steuart F alignment")
		_check(not _keeps_mask(Vector2(-2124.21, 2734.19)), "parallel road keeps its centreline")
		_check(_keeps_mask(Vector2(-3967.99, 3724.01)), "mask reaches corner of crowded square")
		_check(not _keeps_mask(Vector2(-1584.01, 1024.01)), "crowded junction retains side street")


func _profiles(point: Vector2) -> Array:
	var profiles := []
	var cell := Vector2i((point / CityData.CELL).floor())
	var image: Image = world.get_node("Terrain").street_lookup(cell)
	if not image:
		return profiles
	var square := Vector2i((point - Vector2(cell * CityData.CELL)) / CityData.STEP)
	var indices := image.get_pixelv(square)
	var offset := -int(indices.r)
	for i in (int(indices.g) if offset > 0 else 4):
		if offset > 0 and i % 4 == 0:
			var pos := offset + i / 4
			indices = image.get_pixel(pos % 64, pos / 64)
		var id := int(indices[i % 4]) - 1
		if id < 0:
			break
		var address := Vector2i(2 * (id % 32), 64 + id / 32)
		profiles.append([image.get_pixelv(address), image.get_pixelv(address + Vector2i.RIGHT)])
	return profiles


func _keeps_mask(point: Vector2) -> bool:
	var mask_dist := INF
	var nearest := INF
	var width := 0.0
	for entry in _profiles(point):
		var line: Color = entry[0]
		var profile: Color = entry[1]
		var start := Vector2(line.r, line.g)
		var end := start + Vector2(line.b, line.a) * profile.r
		var dist := point.distance_to(Geometry2D.get_closest_point_to_segment(point, start, end))
		var edge := dist - absf(profile.g)
		if profile.b < 0 and edge < 0:
			mask_dist = minf(mask_dist, dist)
		if profile.b >= 0 and edge < nearest:
			nearest = edge
			width = absf(profile.g)
	return nearest >= 3 or (is_finite(mask_dist) and (mask_dist < nearest + width or nearest >= -0.4))


func _test_approach(node: Vector2, other: Vector2, crossing: int) -> void:
	var axis := node.direction_to(other)
	for along in [8.5, 26.5, 28.0, 40.0]:
		for offset in [-4.45, -1.85, 1.85, 4.45]:
			var point: Vector2 = node + axis * along + axis.orthogonal() * offset
			_check(not _keeps_mask(point), "paint visible at %s" % point)
			var matched := false
			for entry in _profiles(point):
				var line: Color = entry[0]
				var profile: Color = entry[1]
				var start := Vector2(line.r, line.g)
				var direction := Vector2(line.b, line.a)
				var end := start + direction * profile.r
				if minf(start.distance_to(node), end.distance_to(node)) > 0.02:
					continue
				if absf(direction.dot(axis)) < 0.999:
					continue
				var style := profile.b if start.distance_to(node) < 0.02 else profile.a
				matched = (int(style) == crossing and profile.g > 5.5 and profile.g < 6.4
						and absf(absf(direction.cross(point - start)) - absf(offset)) < 0.05)
			_check(matched, "two-way lane, parking and crossing profile at %s" % point)


func _test_drone_patrols() -> void:
	const AirUnit := preload("res://scripts/core/wanted/air_unit.gd")
	var patrols := world.get_node("DronePatrols") as Node3D
	var origin := world.focus
	var previous: Node
	# Step just the patrols so fast travel doesn't launch unrelated district loads.
	for focus in [Vector2(-2170, 3260), Vector2.ZERO, Vector2(-6555, -1301), Vector2(-2194, -820)]:
		world.focus = focus
		patrols._physics_process(1.0 / 60)
		_check(previous == null or previous.is_queued_for_deletion(), "retire distant patrols")
		var count := patrols.get_child_count()
		_check(count > 0 and count <= 5, "bounded patrols without a crime at %s" % focus)
		if count == 0:
			break
		var unit := patrols.get_child(0) as AirUnit
		previous = unit
		_check(unit.motor.playing and unit.motor.stream.loop, "spatial motor follows patrol")
		_check(unit.beam.shadow_enabled and unit.beam.light_volumetric_fog_energy > 0, "searchlight")
		var from := unit.global_position
		var aim := unit.beam.global_basis.z
		for i in 60:
			unit._physics_process(1.0 / 60)
		_check(from.distance_to(unit.global_position) > 1.0, "patrol flies")
		_check(aim.angle_to(unit.beam.global_basis.z) > 0.001, "searchlight sweeps")
		var xz := Vector2(unit.position.x, unit.position.z)
		_check(xz.distance_to(focus) < 85, "local street patrol")
		_check(unit.position.y - world.ground_height(xz) > 8, "clear hills and overhead wires")
		_check(unit.route.sample_baked(0).is_equal_approx(unit.route.sample_baked(unit.route.get_baked_length())),
			"loop closes without teleporting")
	# The alley below Lombard is a surveyed street but narrower than a patrol loop.
	var buildings := 0
	for cell in [Vector2i(-9, -4), Vector2i(-8, -4)]:
		for lot in world.data.footprints_in_cell(cell):
			if lot.id not in ["201006.0045687", "201006.0027966"]:
				continue
			buildings += 1
			for drone: AirUnit in patrols.get_children():
				_check(Geometry2D.intersect_polyline_with_polygon(
					drone.route.get_baked_points(), lot.rings[0]).is_empty(), "avoid walls at " + lot.id)
	if not world.data.osm:
		_check(buildings == 2, "both DataSF alley footprints checked")
	const BROADWAY := Vector2(-4321.45, 168.29)
	world.focus = BROADWAY
	patrols._physics_process(0.0)
	_check(patrols.get_child_count() == 0, "no routine patrols in Pacific Heights")
	# Both endpoints are outside, but the middle of the return lane would enter.
	_check(not patrols._outside_quiet_zone(BROADWAY + Vector2(-80, 252), BROADWAY + Vector2(80, 252)),
		"keep the full turn width clear of Broadway")
	var loops := 0
	for i in 8:
		world.focus = BROADWAY + Vector2.from_angle(i * TAU / 8) * 260
		patrols._physics_process(0.0)
		for drone: AirUnit in patrols.get_children():
			loops += 1
			_check(drone.route.get_closest_point(BROADWAY).distance_to(BROADWAY) >= 250,
				"no part of a baked patrol loop enters the enclave")
	_check(loops > 0, "routine patrols continue outside Pacific Heights")
	world.focus = origin


func _test_police_response() -> void:
	const Director := preload("res://scripts/core/traffic/street_director.gd")
	const Patrols := preload("res://scripts/core/wanted/drone_patrols.gd")
	const STEP := 1.0 / 60
	var air: Patrols = world.get_node("DronePatrols")
	var heat := world.get_node("Wanted") as Director.Wanted
	_check(heat.air == air and get_nodes_in_group(&"wanted") == [heat],
		"district visits have one crime listener linked to street drones")
	var director := Director.new()
	var player := Node3D.new()
	player.add_to_group("player")
	root.add_child(player)
	var origin := world.focus
	for focus: Vector2 in [Vector2(-1337, -643), Vector2(-2153, 3279)]:
		world.focus = focus
		air._physics_process(STEP)
		var local := air.get_child(0) as Patrols.Unit
		var location := local.position
		var incident := Vector2(location.x, location.z) + local.a.direction_to(local.b) * 12
		player.position = Vector3(incident.x, world.ground_height(incident), incident.y)
		var cross_street := local.a.direction_to(local.b).orthogonal() * 65
		var across := location + Vector3(cross_street.x, 0, cross_street.y)
		_check(not local._path.clear(world, location, across), "reject shortcut across surveyed block")
		var count := air.get_child_count()
		call_group(&"wanted", &"report_crime", &"gunshot", player.position + Vector3.UP * 100)
		_check(heat.level == 0 and air.responders.is_empty(), "unwitnessed shot ignored")
		call_group(&"wanted", &"report_crime", &"gunshot", player.position)
		_check(heat.level == 1 and air.responders == [local] and air.get_child_count() == count,
			"one witnessed shot dispatches the street witness once without a replacement")
		if not director.is_inside_tree():
			root.add_child(director)
			_check(director.wanted == heat and get_nodes_in_group(&"wanted") == [heat],
				"free roam shares the district listener without losing active pursuit")
		for tick in 60:
			heat._physics_process(STEP)
			local._physics_process(STEP)
		_check(heat.tracked and local.position.distance_to(player.position) < 10, "witness closes in")
		var seen := heat.last_seen
		player.position += Vector3.RIGHT * 100
		for tick in 370:
			heat._physics_process(STEP)
			local._physics_process(STEP)
		_check(heat.level == 0 and heat.last_seen == seen and local.returning and not heat.tracked,
			"losing sight searches the last known point then recalls the witness")
		player.position = seen
		heat.report_crime(&"assault", seen)
		heat.report_crime(&"vehicle_theft", seen, true)
		var units := air.responders.duplicate()
		_check(units.size() == 3 and units.front() == local, "re-task returning unit and add backup")
		world.focus += Vector2(300, 300)
		air._physics_process(STEP)
		world.focus = focus
		var continuous := true
		var clear := true
		var normalized := true
		var busted := -1
		var travelled := {}
		for tick in 1800:
			heat._physics_process(STEP)
			if heat.notice > 0 and busted < 0:
				busted = tick
			for unit: Patrols.Unit in units:
				var previous := unit.global_position
				unit._physics_process(STEP)
				var p := unit.global_position
				var moved := p.distance_to(previous)
				continuous = continuous and unit.is_inside_tree() and moved < 0.17
				normalized = normalized and absf(unit.basis.determinant() - 1.0) < 0.00001
				if tick % 12 == 0:
					clear = clear and unit._path.clear(world, p, p)
				if busted >= 0 and tick >= busted + 900:
					travelled[unit] = travelled.get(unit, 0.0) + moved
			if busted >= 0 and tick >= busted + 1200:
				break
		_check(busted >= 0 and busted < 600 and heat.fine == 225 and air.responders.is_empty(),
			"bust recalls all units and charges the expected fine")
		_check(continuous and clear, "continuous clear flight through pursuit and recovery")
		_check(normalized, "constant hull scale through turns and patrol rejoin")
		for unit: Patrols.Unit in units:
			var p := Vector2(unit.position.x, unit.position.z)
			_check(not unit.returning and not unit.target.is_finite() and not unit.siren.playing
				and unit.route.get_closest_point(p).distance_to(p) < 0.01 and travelled.get(unit, 0) > 12,
				"same unit still moving on its own patrol loop 20 seconds after arrest")
	# This short Mission block has no eligible long patrol runs in dispatch range.
	var short_block := Vector2(-2753.965, 3367.81)
	player.position = Vector3(short_block.x, world.ground_height(short_block), short_block.y)
	heat.report_crime(&"assault", player.position, true)
	_check(air.responders.size() == 1, "witnessed crime on a short block gets local backup")
	for tick in 600:
		heat._physics_process(STEP)
		for unit in air.responders:
			unit._physics_process(STEP)
	_check(heat.level == 0 and heat.fine == 75, "short-block responder reaches the suspect")
	# At Lombard the survey blocks the entire straight approach to the sidewalk.
	player.position = Vector3(-2183.974, 82.33952, -809.5172)
	heat.report_crime(&"gunshot", player.position, true)
	_check(air.responders.size() == 1, "single dispatch for a witnessed Lombard shot")
	var responder := air.responders.front() as Patrols.Unit
	_check(not responder.can_reach(player.position), "direct approach is blocked at Lombard")
	var safe := true
	var captured := false
	for tick in 900:
		var before := responder.global_position
		heat._physics_process(STEP)
		responder._physics_process(STEP)
		safe = safe and responder._path.clear(world, before, responder.global_position)
		if heat.level == 0:
			captured = heat.notice > 0 and heat.fine == 75
			break
	_check(captured and safe, "flank the corner for a stationary bust without clipping the block")
	world.focus = origin
	director.free()
	player.free()


func _test_skyline() -> void:
	var towers := world.get_node("Supertalls")
	var mist := world.get_node("MarketMist") as FogVolume
	var corridor := AABB(-mist.size * 0.5, mist.size)
	_check(not corridor.has_point(mist.to_local(Vector3(21, 5, -21))), "keep sea-level fog")
	_check(not corridor.has_point(mist.to_local(Vector3(-2144, 100, 3287.6))), "keep Mission haze")
	_check(corridor.has_point(mist.to_local(Vector3(0, 100, 0))), "break up fog above Market")
	var lots := {"Narrows": "201006.0000139", "Nautilus": "201006.0000422", "Tideglass": "201006.0000344"}
	var space := world.get_world_3d().direct_space_state
	for label in lots:
		var body := towers.get_node(label) as StaticBody3D
		var instance := body.get_child(0) as MeshInstance3D
		var bounds := instance.get_aabb()
		_check(bounds.end.y > 450 and bounds.position.y < 0, label + " grounded supertall")
		_check(instance.mesh.get_surface_count() == 1, label + " batched facade")
		# Keep both historic silhouettes clear from the bay and the Lombard crest.
		var site := Vector2(body.position.x, body.position.z)
		var radius := Vector2(bounds.size.x, bounds.size.z).length() * 0.5
		for eye: Vector2 in [Vector2(655, -450), Vector2(-2194, -820)]:
			for landmark in world.points_of_interest():
				if landmark.name not in ["Transamerica Pyramid", "Salesforce Tower"]:
					continue
				var bearing := eye.direction_to(landmark.position)
				var clearance := absf(bearing.angle_to(eye.direction_to(site)))
				var margin := asin(30.0 / eye.distance_to(landmark.position))
				_check(clearance > margin + asin(radius / eye.distance_to(site)),
					"%s clear of %s from %s" % [label, landmark.name, eye])
		var p := body.position + Vector3.UP * 120
		var ray := PhysicsRayQueryParameters3D.create(p - Vector3.RIGHT * 90, p + Vector3.RIGHT * 90, 1)
		_check(space.intersect_ray(ray).get("collider") == body, label + " solid envelope")
		if not world.data.osm:
			var cell := Vector2i((site / CityData.CELL).floor())
			var footprint := PackedVector2Array()
			for lot in world.data.footprints_in_cell(cell):
				if lot.id == lots[label]:
					footprint = lot.rings[0]
			var contained := not footprint.is_empty()
			for v: Vector3 in instance.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
				if v.y < 0:
					var point := body.to_global(v)
					contained = contained and Geometry2D.is_point_in_polygon(Vector2(point.x, point.z), footprint)
			_check(contained, label + " fits inside survey lot")
	var skin := towers.get_node("Narrows").get_child(0).material_override as ShaderMaterial
	world.clock.set_time(1, 720)
	_check(is_zero_approx(skin.get_shader_parameter("night")), "daytime offices")
	world.clock.set_time(1, 1320)
	_check(is_equal_approx(skin.get_shader_parameter("night"), 1.0), "lit offices after dusk")


func _test_lighting(lighting: WorldEnvironment, sun: DirectionalLight3D) -> void:
	var env := lighting.environment
	var sky := env.sky.sky_material as ShaderMaterial
	if not sky:
		_check(false, "clock controls the shared city sky")
		return
	var exposure := env.tonemap_exposure
	var dusk := sun.light_energy
	_check(is_zero_approx(sky.get_shader_parameter("night")), "starts at dusk")
	world.clock.set_time(4, 19 * 60)
	var halfway := sun.light_energy
	_check(is_equal_approx(sky.get_shader_parameter("night"), 0.5), "halfway to night")
	world.clock.set_time(4, 22 * 60)
	_check(is_equal_approx(sky.get_shader_parameter("night"), 1.0), "night sky at 22:00")
	_check(dusk > halfway and halfway > sun.light_energy, "gradual moonlight")
	_check(lighting.environment == env and env.tonemap_exposure == exposure, "fixed exposure, no resource churn")
	world.clock.set_time(4, 1440)
	_check(is_equal_approx(world.clock.night_fraction(), 1.0), "no midnight flash")
	world.clock.set_time(5, 7 * 60)
	_check(is_zero_approx(sky.get_shader_parameter("night")), "morning restores sky")
	World.Presets.apply(lighting, &"sf_golden_optimism", sun)
	world.clock.set_time(5, 22 * 60)
	_check(lighting.environment.sky.sky_material is ProceduralSkyMaterial and sun.light_energy > dusk,
		"explicit preset takes priority over clock")


func _test_clock() -> void:
	var clock := world.clock
	var changes := []
	clock.market_changed.connect(func(open): changes.append(open))
	clock.set_time(Clock.Day.FRIDAY, 8 * 60)
	_check(not clock.market_open(), "not Friday")
	var count := world.points_of_interest().size()
	clock.set_time(Clock.Day.SATURDAY, 479)
	_check(not clock.market_open(), "before Saturday opening")
	clock._process(1.0)
	_check(clock.market_open() and world.points_of_interest().size() == count + 1, "Saturday opening")
	clock.set_time(Clock.Day.SATURDAY, 719)
	_check(clock.market_open(), "until noon")
	clock.set_time(Clock.Day.SATURDAY, 720)
	_check(not clock.market_open() and changes == [true, false], "closes once at noon")
	var soma := Vector2(-810, 1920)
	var daylight := clock.risk_at(soma)
	clock.set_time(Clock.Day.SUNDAY, 1439)
	clock._process(1.0)
	_check(clock.weekday == Clock.Day.MONDAY and clock.minute == 0, "week rollover")
	_check(clock.risk_at(soma) > daylight and daylight > clock.risk_at(Vector2.ZERO), "local risk")


func _press(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	root.push_input(event)
	event.pressed = false
	root.push_input(event)


func _test_map() -> void:
	_check(not world.is_map_open(), "closed by default")
	_press(&"toggle_minimap")
	_check(world.is_map_open(), "open with M")
	var atlas := world.get_node("DistrictMap/Atlas")
	var p := CityData.CLOCK_TOWER
	var pixel: Vector2 = atlas._project(p)
	_check(atlas._unproject(pixel).distance_to(p) < 0.01, "projection roundtrip")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = pixel
	click.pressed = true
	root.push_input(click, true)
	click.pressed = false
	root.push_input(click, true)
	_check(world.waypoint == p, "click snaps to landmark")
	world.clock.set_time(Clock.Day.SATURDAY, 540)
	click.position = atlas._project(CityData.MARKET)
	click.pressed = true
	root.push_input(click, true)
	click.pressed = false
	root.push_input(click, true)
	_check(world.waypoint == CityData.MARKET, "Saturday market wins over nearby Ferry Building")
	_press(&"pause")
	_check(not world.is_map_open(), "Esc closes")


func _test_air_patrol() -> void:
	const Patrol := preload("res://scripts/core/wanted/air_patrol.gd")
	const Hull := preload("res://scripts/core/wanted/cruiser_hull.gd")
	var patrol: Patrol = world.get_node("AirPatrol")
	patrol._process(0)
	var unit := patrol.get_node("FerryPlaza") as Patrol.Cruiser
	_check(unit != null and patrol.get_child_count() == 1, "only local cruiser streams in")
	if not unit:
		return
	_check(not unit.is_in_group("vehicle") and not unit.has_method("can_enter"), "ambient only")
	var origin := unit.position
	unit._process(0.5)
	_check(unit.position.distance_to(origin) > 6.0, "flies without a wanted level")
	unit.distance = unit.route.get_baked_length() - 0.5
	unit._process(1.0 / unit.speed)
	_check(unit.position.distance_to(origin) < 0.6 and unit.basis.is_finite(), "continuous lap wrap")
	var coupe := Hull.Rig.COUPE.instantiate()
	var source: MeshInstance3D = coupe.find_children("*", "MeshInstance3D", true, false)[0]
	_check(source.mesh.get_surface_count() - Hull.body().get_surface_count()
		== Hull.Rig.WHEEL_PARTS.size(), "only police hull loses wheel surfaces")
	coupe.free()
	for id: String in Patrol.CIRCUITS:
		var path := Patrol.circuit(Patrol.CIRCUITS[id])
		var length := path.get_baked_length()
		_check(path.sample_baked(0).distance_to(path.sample_baked(length)) < 0.01, id + " closed circuit")
		var clearance := INF
		for p in path.get_baked_points():
			clearance = minf(clearance, p.y - maxf(-2, world.ground_height(Vector2(p.x, p.z))))
		_check(clearance >= 10, id + " clears terrain and tide")


func _wait_for_district(id: String) -> bool:
	var districts := world.get_node("Districts")
	var deadline := Time.get_ticks_msec() + 10000
	while not districts.has_node(id) and Time.get_ticks_msec() < deadline:
		await process_frame
	return districts.has_node(id)


func _test_stop_offsets(stream: Traffic) -> void:
	var car := Traffic.Driver.new()
	# This bend east of Polk cuts inside the nominal setback by 5 mm.
	var lane := PackedVector2Array([Vector2(-2379.98, -147.56), Vector2(-2367.03, -146.1),
		Vector2(-2310.76, -155.16), Vector2(-2242.9, -160.66), Vector2(-2234.05, -165.01)])
	stream._route(car, lane, 0)
	var stop := car.path.sample_baked(car.yield_at)
	var incoming := lane[-2].direction_to(lane[-1])
	_check((car.junction - stop).dot(incoming) - Vector2(2.4, 1.025).length() > 11.18,
		"angled bumper clears the stop stripe")
	stream._route(car, PackedVector2Array([lane[0], lane[-1]]), 0)
	_check(is_equal_approx(car.stop_line - car.yield_at, 6.8), "straight stop unchanged")
	car.free()


func _test_traffic() -> void:
	world.focus = Vector2(-2379.98, -147.56) # Polk & Broadway
	await physics_frame
	await physics_frame
	var stream: Traffic = world.get_node("StreetTraffic")
	_check(stream.cars.size() >= 12 and not stream.tram, "Polk traffic without cable cars")
	var starts := {}
	for car in stream.cars:
		starts[car] = car.junction
	var crossed := false
	var stopped := false
	var closest_stop := INF
	for i in 360:
		await physics_frame
		for car in stream.cars:
			if starts.has(car) and starts[car] != car.junction:
				crossed = true
			if car.speed < 0.1 and car.stop_line > car.distance and stream.reservations.get(car.junction, car) != car:
				stopped = true
				closest_stop = minf(closest_stop, car.xz().distance_to(car.junction))
	_check(crossed and stopped, "drivers clear junctions and yield to crossing traffic")
	_check(closest_stop - 2.4 > 11.18, "front bumper stays behind the crosswalk stop bar")
	world.focus = Vector2(-2194.49, -819.92) # Hyde & Lombard
	for i in 3:
		await physics_frame
	_check(stream.cars.size() >= 10 and stream.cars.size() <= stream.LIMIT, "bounded hill fleet")
	var tilted := false
	for car in stream.cars:
		_check(car.collision_layer == 8 and car.xz().distance_to(world.focus) < 245, "local NPC")
		_check(absf(car.position.y - world.ground_height(car.xz())) < 0.05, "wheel contact on grade")
		tilted = tilted or absf(car.basis.z.y) > 0.08
	_check(tilted, "drivers pitch with the hill")
	world.focus = Vector2(-2281.14, 447.33) # California & Polk
	for i in 3:
		await physics_frame
	var tram := stream.tram
	_check(tram != null, "California line in service")
	if tram:
		var before := tram.position
		for i in 45:
			await physics_frame
		_check(tram.position.distance_to(before) > 0.5, "California line advances")
	world.focus = Vector2(600, -2200)
	for i in 3:
		await physics_frame
	_check(stream.cars.is_empty() and not stream.tram and stream.reservations.is_empty(), "release at sea")
	_test_stop_offsets(stream)


func _test_streaming() -> void:
	var terrain := world.get_node("Terrain")
	_check(await _wait_for_district("downtown_embarcadero"), "spawn district")
	var slab := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1, 0.1, 1)
	collision.shape = box
	slab.add_child(collision)
	slab.position = Vector3(0, world.ground_height(Vector2(0, 20)) + 0.2, 20)
	world.add_child(slab)
	await physics_frame
	await physics_frame
	var space := world.get_world_3d().direct_space_state
	for x in [-0.1, 0.1, 255.9, 256.1]:
		var y := world.ground_height(Vector2(x, 20))
		var pos := Vector3(x, y, 20)
		var ray := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 0.5, pos - Vector3.UP * 0.5, 1)
		var hit := space.intersect_ray(ray)
		# Districts can add sidewalks and building slabs on the same layer.
		while not hit.is_empty() and not terrain.is_ancestor_of(hit.collider):
			ray.exclude = ray.exclude + [hit.rid]
			hit = space.intersect_ray(ray)
		_check(not hit.is_empty() and absf(hit.position.y - y) < 0.04, "Jolt seam at %s" % x)
	slab.free()
	_test_birds()
	world.focus = Vector2(-2740, -800)
	_check(await _wait_for_district("golden_gate_marina"), "prefetch Marina")
	_check(await _wait_for_district("north_beach_russian_hill"), "prefetch Russian Hill")
	await process_frame
	var districts := world.get_node("Districts")
	_check(not districts.has_node("downtown_embarcadero"), "unload beyond margin")
	_test_skyline()
	world.focus = Vector2(-2170, 3260)
	_check(await _wait_for_district("soma_mission"), "stream south")
	await process_frame
	var bound := false
	for tile in terrain.get_children():
		if tile.position == Vector3(-9, 0, 12) * CityData.CELL:
			for surface in tile.get_children():
				if surface is MeshInstance3D:
					var ground: ShaderMaterial = surface.material_override
					bound = ground.get_shader_parameter("streets") is Texture2D
	_check(bound != world.data.osm, "Mission tile uses street lookup only with DataSF")
	_check(terrain.get_child_count() <= 49, "bounded terrain cache")
	_check(world.has_node("AirPatrol/Sixteenth") and not world.has_node("AirPatrol/FerryPlaza"),
		"cruisers follow district streaming")


func _test_terrain(data: CityData) -> void:
	var terrain := Terrain.new()
	root.add_child(terrain)
	terrain.stream(data, Vector2.ZERO)
	var outer: Vector2i = terrain._pending.back()
	var tile := terrain._tiles[outer]
	_check(not tile.complete() and tile.get_child_count() == 1, "only one distant strip per frame")
	var corner := Vector2(outer * CityData.CELL)
	terrain.stream(data, corner)
	_check(tile.complete(), "teleport finishes a partial tile synchronously")
	for z in range(-1, 2):
		for x in range(-1, 2):
			var cell := outer + Vector2i(x, z)
			_check(terrain._tiles.has(cell) and terrain._tiles[cell].complete(), "safe ring at %s" % cell)
	await physics_frame
	var space := terrain.get_world_3d().direct_space_state
	for x in [-0.1, 0.1]:
		for z in [-0.1, 0.1]:
			_check_ground(space, data, corner + Vector2(x, z))

	# Recenter while distant work is pending. Probe both halves of a nonplanar
	# quad on Russian Hill and every collision strip boundary on that tile.
	terrain.stream(data, Vector2(-2020, -800))
	await physics_frame
	for p in [Vector2(-2019, -799), Vector2(-2017, -797)]:
		_check_ground(space, data, p)
	for z in range(0, CityData.CELL, Terrain.STRIP_ROWS * CityData.STEP):
		for offset in [-0.01, 0.0, 0.01]:
			_check_ground(space, data, Vector2(-2018.5, -1024 + z + offset))
	terrain.free()


func _check_ground(space: PhysicsDirectSpaceState3D, data: CityData, at: Vector2) -> void:
	var p := Vector3(at.x, data.height_at(at), at.y)
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP, p - Vector3.UP, 1))
	_check(not hit.is_empty() and absf(hit.position.y - p.y) < 0.001, "survey contact at %s" % at)


func _test_birds() -> void:
	var birds := world.get_node("Birds")
	var plaza := Vector2(21, -21)
	var pier := Vector2(201, -178)
	var walker := Node3D.new()
	var car := Node3D.new()
	world.add_child(walker)
	world.add_child(car)
	world.target = walker
	walker.position = Vector3(21, 0.6, -15)
	world._process(0)
	birds._physics_process(0.02)
	var flock = birds._active[plaza]
	_check(flock.birds.size() >= 3, "Steuart plaza pigeons")
	for bird in flock.birds:
		var p: Vector3 = bird.position
		_check(absf(p.y - world.ground_height(Vector2(p.x, p.z))) < 0.05, "Feet on grade")
	walker.position.z = -19
	for i in 20:
		birds._physics_process(0.025)
	for bird in flock.birds:
		_check(bird.position.y > bird.home.y + 0.6 and bird.position.z < bird.home.z, "Flush away on foot")
	for i in 180:
		birds._physics_process(0.025)
	_check(flock.birds.all(func(b): return b.position.y > b.home.y + 2), "Circle while occupied")
	walker.position.z = -15
	for i in 210:
		birds._physics_process(0.025)
	_check(flock.birds.all(func(b): return b.position == b.home), "Land when clear")
	car.position = walker.position
	walker.set_meta(&"active_vehicle", car)
	world._process(0)
	birds._physics_process(0.025)
	_check(flock.birds.all(func(b): return b.airborne), "Wider reaction to current vehicle")
	car.position = Vector3(pier.x, 1, pier.y)
	world._process(0)
	birds._physics_process(0.025)
	_check(not birds._active.has(plaza) and flock.is_queued_for_deletion(), "Release plaza flock")
	var gull = birds._active[pier].birds[0]
	var before: Vector3 = gull.position
	birds._physics_process(0.1)
	_check(gull.position.y > 3 and before.distance_to(gull.position) > 0.7, "Gulls over ferry pier")
	world.target = null
	walker.free()
	car.free()
