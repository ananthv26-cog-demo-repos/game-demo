extends SceneTree

const CityData := preload("res://scenes/world/city_data.gd")
const CurbParking := preload("res://scenes/world/curb_parking.gd")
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
	if not world.data.osm:
		await _test_chispa_approach()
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
		await _test_parking()
		_check(await _test_downtown_clearance(), "Downtown clearance sweep completed")
	await _test_teleport()
	var data := world.data
	world.free()
	await _test_terrain(data)
	if not data.osm:
		await _test_terrain_paint(data)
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
		_test_skewed_blocks()
		_test_marina()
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
		var line := image.get_pixelv(address)
		var profile := image.get_pixelv(address + Vector2i.RIGHT)
		var cover_edge := INF
		if profile.a >= 4:
			var direction := Vector2(line.b, line.a)
			var along := direction.dot(point - Vector2(line.r, line.g))
			var knot := int(profile.a) / 4
			var reach := image.get_pixel((knot + 1) % 64, (knot + 1) / 64).a
			var across := absf(direction.cross(point - Vector2(line.r, line.g)))
			cover_edge = maxf(across - profile.g - reach, 3.0 - minf(along, profile.r - along))
			profile.a = int(profile.a) % 4
			var previous := Vector3(6.5, 0, 0)
			for j in int(image.get_pixel(knot % 64, knot / 64).a):
				var sample := image.get_pixel((knot + j) % 64, (knot + j) / 64)
				var current := Vector3(sample.r, sample.g, sample.b)
				if along <= current.x:
					var weight := clampf(inverse_lerp(previous.x, current.x, along), 0, 1)
					var section := previous.lerp(current, weight)
					line.r -= direction.y * section.y
					line.g += direction.x * section.y
					profile.g += section.z
					break
				previous = current
		profiles.append([line, profile, cover_edge])
	return profiles


func _keeps_mask(point: Vector2) -> bool:
	return _street_at(point).is_empty()


func _street_at(point: Vector2) -> Dictionary:
	var mask_dist := INF
	var nearest := INF
	var width := 0.0
	var winner := {}
	var interiors := 0
	for entry in _profiles(point):
		var line: Color = entry[0]
		var profile: Color = entry[1]
		var start := Vector2(line.r, line.g)
		var end := start + Vector2(line.b, line.a) * profile.r
		var dist := point.distance_to(Geometry2D.get_closest_point_to_segment(point, start, end))
		var edge := dist - absf(profile.g)
		if profile.b < 0 and edge < 0:
			mask_dist = minf(mask_dist, dist)
		if profile.b >= 0 and edge < 0:
			interiors += 1
		if profile.b >= 0 and edge < nearest:
			nearest = edge
			width = absf(profile.g)
			var t := Vector2(line.b, line.a).dot(point - start)
			winner = {"edge": edge, "distance": minf(t, profile.r - t),
					"style": profile.b if t < profile.r / 2 else profile.a}
	if nearest >= 3 or (is_finite(mask_dist) and (mask_dist < nearest + width or nearest >= -0.4)):
		return {}
	winner.interiors = interiors
	return winner


func _test_skewed_blocks() -> void:
	const POLK := Vector2(-2379.98, -147.56)
	const CHESTNUT := Vector2(-3660.34, -679.94)
	# Expected left/right curb offsets from the chord, 40 m from each node.
	_test_leg(POLK, Vector2(-2363.02, -45.8), -5.85, 5.85)
	_test_leg(POLK, Vector2(-2397.6, -253.34), -5.85, 5.85)
	_test_leg(POLK, Vector2(-2524.65, -123.56), -6.05, 6.05)
	_test_leg(POLK, Vector2(-2234.05, -165.01), -11.72, 7.92)
	_test_leg(CHESTNUT, Vector2(-3513.32, -704.41), -5.85, 5.85)
	_test_leg(CHESTNUT, Vector2(-3750.55, -664.93), -5.85, 5.85)
	_test_leg(CHESTNUT, Vector2(-3639.64, -572.31), -7.68, 4.42)
	_test_leg(CHESTNUT, Vector2(-3698.48, -881.02), -13.80, 14.18)
	# The raw cover texture still contains both original carriageways here.
	var north := CHESTNUT.direction_to(Vector2(-3698.48, -881.02))
	for side in [-1, 1]:
		var corner := CHESTNUT + north * 8.5 + north.orthogonal() * (float(side) * 13.0)
		var covered := false
		for entry in _profiles(corner):
			if entry[2] < 0:
				covered = true
		var outside := _street_at(corner)
		_check(covered and not outside.is_empty() and outside.edge > 1.6,
			"replace coarse asphalt outside the Fillmore zebra at %s" % corner)
	# Both joins of the streamed lookup must preserve the centre and width.
	for seam in [Vector2(-2304, -160.21), Vector2(-3676.86, -768)]:
		var axis := Vector2.RIGHT if seam.x == -2304 else Vector2.DOWN
		var before := _street_at(seam - axis * 0.01)
		var after := _street_at(seam + axis * 0.01)
		_check(not before.is_empty() and not after.is_empty() and absf(before.edge - after.edge) < 0.03
				and absf(before.distance - after.distance) < 0.03, "continuous paint across %s" % seam)
	_check(_keeps_mask(Vector2(-2223.24, -180.87)), "do not extend Broadway through Larkin")
	_check(_keeps_mask(Vector2(-3722.69, -977.52)), "unreviewed Fillmore split stays masked")
	# On the next split, coarse asphalt reaches beyond the exclusion capsule.
	var split := Vector2(-3699.5, -894.75)
	var cover_edge := INF
	for entry in _profiles(split):
		cover_edge = minf(cover_edge, entry[2])
	_check(cover_edge >= 3.0 and _keeps_mask(split), "no resurfacing beyond the Fillmore block")


func _test_marina() -> void:
	# Surveyed carriageways share a single painted surface, including the
	# split around the harbor entrance and the transition back to two-way.
	for point in [
		Vector2(-4560, -1168), Vector2(-4410, -1194), Vector2(-4225, -1218),
		Vector2(-4100, -1237), Vector2(-4100, -1251), Vector2(-3890, -1272),
		Vector2(-3890, -1286), Vector2(-3683, -1306), Vector2(-3683, -1318),
		Vector2(-3648, -1298), Vector2(-3550, -1222), Vector2(-3550, -1237),
		Vector2(-3380, -1156), Vector2(-3321.5, -1164.5),
		Vector2(-3291.31, -1160.21), Vector2(-3283.3, -1111.5), Vector2(-3277.1, -1073.4),
	]:
		var road := _street_at(point)
		_check(not road.is_empty() and road.interiors == 1 and road.edge < -2.5,
				"one Marina roadway at %s" % point)
	for seam in [Vector2(-4096, -1244), Vector2(-3840, -1287), Vector2(-3584, -1257)]:
		var west := _street_at(seam - Vector2.RIGHT * 0.01)
		var east := _street_at(seam + Vector2.RIGHT * 0.01)
		_check(not west.is_empty() and not east.is_empty() and absf(west.edge - east.edge) < 0.03,
				"Marina tile seam at %s" % seam)
	_check(_keeps_mask(Vector2(-3900, -1360)), "keep harbor access loop open")
	var laguna := Vector2(-3295.03, -1168.73)
	var north_point := Vector2(-3275.32, -1062.9)
	for side: int in [-1, 1]:
		var curb := Vector2(-3283.315, -1111.555) + laguna.direction_to(north_point).orthogonal() * (6.05 * side)
		var road := _street_at(curb)
		_check(not road.is_empty() and absf(road.edge) < 0.12, "Laguna curb through first block")
	var center := Vector2(-3991.8, -1261.91)
	var axis := center.direction_to(Vector2(-3768.6, -1299.26))
	for side in [-1, 1]:
		var edge := _street_at(center + axis * 100 + axis.orthogonal() * (13.04 * side))
		_check(not edge.is_empty() and absf(edge.edge) < 0.05, "curb outside both carriageways")


func _test_leg(node: Vector2, other: Vector2, left: float, right: float) -> void:
	var axis := node.direction_to(other)
	var normal := -axis.orthogonal()
	for offset in [-4, 0, 4]:
		var point := node + axis * 8.5 + normal * float(offset)
		var road := _street_at(point)
		_check(not road.is_empty() and road.interiors == 1 and road.style == 2
				and absf(road.distance - 8.5) < 0.01, "single zebra crossing at %s" % point)
	for side in [-1, 1]:
		var curb := node + axis * 40 + normal * (left if side < 0 else right)
		for delta in [-0.5, 0.0, 0.5]:
			var road := _street_at(curb + normal * float(side * delta))
			_check(not road.is_empty() and absf(road.edge - delta) < 0.05, "curb at %s" % curb)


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
	var dusk_fog := env.volumetric_fog_density
	var fog_light := sun.light_volumetric_fog_energy
	_check(is_zero_approx(sky.get_shader_parameter("night")), "starts at dusk")
	world.clock.set_time(4, 19 * 60)
	var halfway := sun.light_energy
	_check(is_equal_approx(sky.get_shader_parameter("night"), 0.5), "halfway to night")
	_check(is_zero_approx(sun.light_volumetric_fog_energy), "no moving shadow in fog during moon handoff")
	world.clock.set_time(4, 22 * 60)
	_check(is_equal_approx(sky.get_shader_parameter("night"), 1.0), "night sky at 22:00")
	_check(dusk > halfway and halfway > sun.light_energy, "gradual moonlight")
	_check(fog_light > 0.0 and is_equal_approx(sun.light_volumetric_fog_energy, fog_light),
		"moonlight reaches the fog again after sunset")
	_check(lighting.environment == env and env.tonemap_exposure == exposure, "fixed exposure, no resource churn")
	world.clock.set_time(4, 1440)
	_check(is_equal_approx(world.clock.night_fraction(), 1.0), "no midnight flash")
	world.clock.set_time(5, 7 * 60)
	var dawn := sun.light_energy
	_check(is_zero_approx(sky.get_shader_parameter("night")), "morning restores sky")
	world.clock.set_time(5, 8 * 60)
	var morning := sun.light_energy
	for minute in [9 * 60, 12 * 60, 16 * 60 + 20]:
		world.clock.set_time(5, minute)
		_check(sun.light_energy > morning and morning > dawn, "daylight after dawn at minute %d" % minute)
		_check(env.volumetric_fog_density < dusk_fog, "daytime fog lifts at minute %d" % minute)
		_check(sky.get_shader_parameter("daylight") == 1.0, "day sky at minute %d" % minute)
	var afternoon := sun.light_energy
	var day_pitch := sun.rotation.x
	world.clock.set_time(5, 17 * 60 + 15)
	_check(afternoon > sun.light_energy and sun.light_energy > dusk, "gradual sunset before 18:00")
	_check(day_pitch < sun.rotation.x and sky.get_shader_parameter("sunset") > 0.0, "sun drops as sky warms")
	world.clock.set_time(5, 18 * 60)
	_check(is_equal_approx(sun.light_energy, dusk) and is_equal_approx(env.volumetric_fog_density, dusk_fog),
		"returns to the same sunset")
	world.clock.set_time(5, 18 * 60 + 9)
	_check(sun.rotation.x > -0.2 and sun.rotation.x < 0.0 and sun.light_color.r > sun.light_color.b
		and sky.get_shader_parameter("sunset") > 0.9, "low warm sun and sky persist past 18:00")
	_check(env.get_meta(World.Presets.ROAD_WETNESS) == 0.0, "sunset alone is dry")
	world.clock.set_time(5, 19 * 60 + 30)
	_check(is_zero_approx(sky.get_shader_parameter("sunset")) and sun.light_color.b > sun.light_color.r,
		"blue hour follows sunset")
	_check(lighting.environment == env and env.sky.sky_material == sky and env.tonemap_exposure == exposure,
		"day cycle keeps sky and exposure")

	current_scene = lighting
	var lab := root.get_node("TuningLab")
	var hill := preload("res://scenes/world/districts/north_beach_russian_hill/streets.gd").new(world.data)
	var hyde := hill._road_material(false, true)
	for preset in [&"sf_coastal_fog", &"sf_midnight_neon", &"sf_dusk_rain"]:
		_check(lab.apply_tuning({"environment": {"preset": String(preset)}}), "select " + preset)
		world.clock.set_time(5, 9 * 60)
		_check(lighting.environment.get_meta(World.Presets.ROAD_WETNESS) == float(preset == &"sf_dusk_rain"),
			"only explicit rain wets the road: " + preset)
		hill.set_wetness(World.Presets.road_wetness(lighting.environment))
		_check(hyde.get_shader_parameter("wetness") == float(preset == &"sf_dusk_rain"),
			"Hyde changes with the surface streets: " + preset)
		_check(is_equal_approx(sun.light_energy, World.Presets.SUNLIGHT[preset][1])
			and is_equal_approx(lighting.environment.volumetric_fog_density,
				World.Presets.PRESETS[preset].volumetric_fog_density), "clock respects " + preset)
	var lombard := hill._road_material(true, false)
	_check(lombard.get_shader_parameter("wetness") == 1.0, "Lombard streams into rain")
	hill.set_wetness(0.0)
	_check(lombard.get_shader_parameter("wetness") == 0.0 and hyde.get_shader_parameter("wetness") == 0.0,
		"both cached hill decks dry out")
	_check(lab.apply_tuning({"environment": {"preset": "sf_golden_optimism", "fog_density": 0.0012}}),
		"select golden sky with custom fog")
	world.clock.set_time(5, 22 * 60)
	_check(lighting.environment.sky.sky_material is ProceduralSkyMaterial and sun.light_energy > dusk
		and is_equal_approx(lighting.environment.volumetric_fog_density, 0.0012), "explicit golden override at night")
	current_scene = null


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


func _click_at(pixel: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = button
	click.position = pixel
	click.pressed = true
	root.push_input(click, true)
	click.pressed = false
	root.push_input(click, true)


func _test_teleport() -> void:
	# The city bake reserves the Mission EV spawn. Occupy two bays for this test.
	var corner := Vector2(-2173.89, 3278.97)
	var east := corner.direction_to(Vector2(-2088.45, 3271.94))
	var curb := Vector2(-east.y, east.x) * 4.65
	var first_bay := corner + east * 24.5 + curb
	var parking := world.get_node("CurbParking") as CurbParking
	for offset in [0.0, 8.0]:
		parking.add_space(first_bay + east * offset, -Vector2.UP.angle_to(east), 1, 0)
	var player := preload("res://scenes/player/player.tscn").instantiate() as CharacterBody3D
	var start := Vector3(0, 0.1, 0)
	player.position = start
	root.add_child(player)
	var layer := world.get_node("DistrictMap") as CanvasLayer
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	layer.visibility_changed.connect(func(): paused = layer.visible)
	var atlas := layer.get_node("Atlas")
	_press(&"toggle_minimap")
	var travel: Vector2 = atlas._travel_button().get_center()
	_click_at(atlas._project(Vector2(-5000, -3000)))
	_click_at(travel)
	_check(world.is_map_open() and player.position == start and not atlas._travel_error.is_empty(), "reject open water")
	_click_at(travel, MOUSE_BUTTON_RIGHT)
	_check(not world.waypoint.is_finite(), "right click clears pin")
	_click_at(atlas._activity_row(0).get_center())
	_check(world.pinned_activity() == "Chispa" and player.position == start, "pin alone never moves player")
	var car := preload("res://scenes/vehicles/hover_car.tscn").instantiate() as RigidBody3D
	car.owned = true
	root.add_child(car)
	car._enter(player)
	car.linear_velocity = Vector3.RIGHT * 10
	player.velocity = Vector3(3, -10, 0)
	_click_at(travel)
	while atlas._traveling:
		await process_frame
	_check(not world.is_map_open() and not paused, "teleport closes map and resumes play")
	_check(not car.driver and car.freeze and car.linear_velocity.is_zero_approx(), "park abandoned EV")
	_check(not player.has_meta(&"active_vehicle") and player.visible and player.controls_enabled
			and player.camera.current and player.collision_layer == 2, "EV travel restores pedestrian")
	var map := preload("res://scenes/ui/minimap.gd").new()
	map._world = world
	_check(map._bay_occupied(first_bay, east, car), "stream parked cars before arrival")
	var route := map.StreetRoute.new(world.get_node("StreetTraffic").exits, world.data)
	var approach := corner + east * 11
	var occupied := map._bay_occupied.bind(car)
	route.update(approach, world.waypoint, true, east, 0.1, 3.0, occupied)
	_check(not route.path.is_empty(), "find a space beyond parked cars on 16th")
	if not route.path.is_empty():
		var bay_center: Vector2 = route.path[-1] + curb
		_check(east.dot(bay_center - first_bay) > 8, "skip both occupied spaces on 16th")
		_check(not occupied.call(bay_center, east), "selected bay is physically clear")
		route.update(bay_center, world.waypoint, true, east, 0.1, 0.0, occupied)
		_check(route.final_leg, "offer exit in the clear bay")
	map.free()
	car.free()
	_check(world.focus.distance_to(world.waypoint) < 10 and world.pinned_activity() == "Chispa", "arrive near activity")
	_check(player.position.distance_to(Vector3(world.focus.x, world.ground_height(world.focus), world.focus.y)) < 1.5, "focus follows landing")
	_check(player.velocity.length() < 2 and player.test_move(player.transform, Vector3.DOWN * 0.3), "grounded without stale velocity")
	_press(&"toggle_minimap")
	var pin := world.focus
	var obstacle := StaticBody3D.new()
	obstacle.collision_layer = 8
	var body := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2, 2, 4)
	body.shape = box
	obstacle.add_child(body)
	obstacle.position = player.position + Vector3.UP
	root.add_child(obstacle)
	atlas.center = pin
	atlas.zoom = 6
	_click_at(atlas._project(pin))
	_click_at(travel)
	while atlas._traveling:
		await process_frame
	_check(world.waypoint.distance_to(pin) < 0.1 and world.focus.distance_to(pin) > 1.3,
			"ordinary map pin lands clear of traffic without moving pin")
	obstacle.free()
	var bay := preload("res://scenes/water/bay_travel.tscn").instantiate()
	root.add_child(bay)
	var boat: CharacterBody3D = bay.boats[0]
	bay._board(boat)
	boat.speed = 9.0
	_press(&"toggle_minimap")
	_click_at(atlas._project(Vector2(-5000, -3000)))
	_click_at(travel)
	_check(bay.rider == player and bay.active == boat and not player.visible, "water rejection keeps rider aboard")
	_click_at(atlas._project(CityData.CLOCK_TOWER))
	_click_at(travel)
	while atlas._traveling:
		await process_frame
	_check(not bay.rider and not bay.active and is_zero_approx(boat.speed), "stop abandoned launch")
	_check(not player.has_meta(&"active_vehicle") and player.visible and player.controls_enabled
			and player.camera.current and player.collision_layer == 2
			and world.focus.distance_to(CityData.CLOCK_TOWER) < 48, "boat travel restores pedestrian")
	bay.free()
	paused = false
	player.free()


func _test_map() -> void:
	_check(not world.is_map_open(), "closed by default")
	_press(&"toggle_minimap")
	_check(world.is_map_open(), "open with M")
	var atlas := world.get_node("DistrictMap/Atlas")
	var p := CityData.CLOCK_TOWER
	var pixel: Vector2 = atlas._project(p)
	_check(atlas._unproject(pixel).distance_to(p) < 0.01, "projection roundtrip")
	_click_at(pixel)
	_check(world.waypoint == p, "click snaps to landmark")
	world.clock.set_time(Clock.Day.SATURDAY, 540)
	_click_at(atlas._project(CityData.MARKET))
	_check(world.waypoint == CityData.MARKET, "Saturday market wins over nearby Ferry Building")
	_check(world.pinned_activity().is_empty(), "ordinary landmark pins stay separate")
	if not world.data.osm:
		_test_route(atlas)
	_press(&"pause")
	_check(not world.is_map_open(), "Esc closes")


func _test_route(atlas: Control) -> void:
	const Streets := preload("res://scenes/world/districts/north_beach_russian_hill/streets.gd")
	const Route := preload("res://scenes/ui/street_route.gd")
	var click := InputEventMouseButton.new()
	click.pressed = true
	click.button_index = MOUSE_BUTTON_LEFT
	for i in atlas.activities.size():
		click.position = atlas._activity_row(i).get_center()
		root.push_input(click, true)
		if world.pinned_activity() == "Chispa":
			break
	_check(world.pinned_activity() == "Chispa", "activity row selects a named destination")
	var pin := world.waypoint
	var start := Streets.TOP - Streets.EAST * 15
	var route := Route.new(world.get_node("StreetTraffic").exits, world.data)
	route.update(start, pin, false, Streets.EAST, 0.1)
	_check(route.remaining > start.distance_to(pin) and route.remaining < 5000, "walk distance follows streets")
	route.update(start, pin, true, Streets.EAST, 0.1)
	_check(route.turn > 0 and absf(route.turn_distance - 15) < 1, "right onto Hyde before the flowerbeds")
	_check(route.path.has(Streets.TOP) and not route.path.has(Streets.BASE), "avoid crooked block")
	var distance := route.remaining
	route.update(Streets.TOP - Streets.HYDE * 19, pin, true, -Streets.HYDE, 0.1)
	_check(route.remaining < distance - 25 and route.rerouted == 0, "progress past first turn")
	var corner := Vector2(-2148, -541.43)
	var alley := Vector2(-2239.18, -526.2)
	var next_right := Vector2(-2142.8, -509.97)
	_check(not route.path.has(alley) and route.path.has(next_right),
			"drive past the impassable Pacific Print bend to the next right on Hyde")
	for meters in range(-250, 9, 2):
		route.update(corner - Streets.HYDE * meters, pin, true, -Streets.HYDE, 0.1)
	_check(route.rerouted == 0 and route.turn_distance < 25 and route.course.dot(-Streets.HYDE) > 0.9,
			"passing the alley on one-way Hyde is the default route, not a missed turn")
	for meters in range(0, 17, 2):
		route.update(next_right + Streets.EAST * meters, pin, true, Streets.EAST, 0.1)
	_check(route.rerouted > 0 and route.course.dot(Streets.EAST) > 0.9,
			"taking the left instead of the right reroutes forward on the current street")
	var dry := true
	for i in range(1, route.path.size()):
		var a := route.path[i - 1]
		var b := route.path[i]
		for step in ceili(a.distance_to(b) / 4.0):
			dry = dry and world.ground_height(a.move_toward(b, step * 4)) > -2
	_check(dry, "road route stays on land")
	var mission := Vector2(-2173.89, 3278.97)
	var east := mission.direction_to(Vector2(-2088.45, 3271.94))
	var south := Vector2(-east.y, east.x)
	var stop := mission + east * 24.5
	_check(route.path[-1].distance_to(stop) < 0.1, "driving endpoint stays clear of the red curb")
	route.update(alley + Streets.EAST * 20, alley - Streets.HYDE * 20, false, -Streets.EAST, 0.1)
	_check(route.path.has(alley) and route.remaining < 42, "Pacific Print stays walkable")
	var clear_corner := Vector2(-2158.51, -164.6)
	route.update(Vector2(-2146.07, -84.07).lerp(clear_corner, 0.5),
			clear_corner.lerp(Vector2(-2097.49, -173.84), 0.5), true, Streets.HYDE, 0.1)
	_check(route.path.has(clear_corner) and route.remaining < 75, "leave drivable square bends open")
	var right_lane := Vector2(-1774.98, -730.48)
	var approach := Vector2(-1783.65, -782.07).lerp(right_lane, 0.5)
	route.update(approach, pin, true, approach.direction_to(right_lane), 0.1)
	_check(route.path.has(right_lane) and route.turn > 0 and route.course.y > 0.9,
			"keep the southbound Russian Hill turn that fits from the right lane only")
	route.update(Vector2(-2079.2, 3255), pin, false, Vector2.UP, 0.1)
	_check(route.remaining < 110 and route.course.y > 0.9 and route.turn_distance < 17
			and route.path.has(Vector2(-2088.45, 3271.94)), "walk back to 16th via its short crossing")
	route.update(Vector2(-2077.95, 3271.07), pin, false, -east, 0.1)
	_check(route.course.dot(-east) > 0.99 and route.remaining < 92, "straight west to Chispa")
	var steady := true
	for z in range(2650, 2770):
		route.update(Vector2(-2226 + (z - 2650) * 0.08, z), pin, true, south, 0.1)
		steady = steady and route.course.dot(south) > 0.7 and route.turn_distance > 450 \
				and route.remaining < 680 and route.rerouted == 0
	_check(steady, "stay south through the split SoMa junction without a left/right reversal")
	for x in [-2220.0, -2202.0]:
		route.update(Vector2.ZERO, Vector2.INF, false, Vector2.UP, 0)
		var previous := 590.0
		var southbound := true
		for z in range(2743, 2810):
			route.update(Vector2(x, z), pin, true, Vector2.DOWN, 0.1)
			southbound = southbound and route.course.y > 0.75 and route.remaining <= previous \
					and route.rerouted == 0 and route.keep_right == (x > -2210)
			previous = route.remaining
		_check(southbound, "both sides of the divided street progress toward Chispa; keep right on left half")
	route.update(corner - Streets.HYDE * 18, pin, true, Streets.HYDE, 0.1)
	_check(route.course.dot(Streets.HYDE) < -0.65 and not route.keep_right,
			"driving north on one-way Hyde still warns to turn around")
	var mid := Vector2(-793.8, 1073.145)
	var legal := route._driving_start(mid, mid.direction_to(Vector2(-764.08, 1043.2)))
	_check(not legal.is_empty() and legal[2].distance_to(mid) < 0.1,
			"stay on the legal two-way approach instead of snapping to a parallel lane")
	for z in range(3240, 3286):
		route.update(Vector2(-2180.8 + (z - 3279) * 0.08, z), pin, true, south, 0.1)
		steady = steady and route.remaining < 70 and not route.path.is_empty() \
				and route.course.dot(south) > -0.1 and route.turn <= 0
	_check(steady, "keep the left onto 16th from the outer edge of Mission")
	route.update(mission + east * 6 + south * 4, pin, true, east, 0.1)
	_check(route.course.dot(east) > 0.99 and route.remaining < 20, "continue to the curb rather than U-turn")
	route.update(Vector2(-2149.657, 3286.083), pin, true, -east, 0.1)
	_check(not route.final_leg and route.remaining == INF, "no exit prompt on the Luna sidewalk")
	route.update(mission + east * 15 + south * 4.65, pin, true, east, 0.1)
	_check(not route.final_leg, "no exit at the hydrant or red curb")
	route.update(stop + south * 1.85, pin, true, east, 0.1)
	_check(route.curb == Route.Curb.PULL_OVER and not route.final_leg, "leave the travel lane before exiting")
	route.update(stop + south * 4.65, pin, true, -east, 0.1)
	_check(not route.final_leg, "no exit parked against traffic")
	route.update(stop + south * 4.65, pin, true, east.rotated(0.3), 0.1)
	_check(not route.final_leg, "no exit prompt with the nose across the curb")
	route.update(stop + south * 5.2, pin, true, east, 0.1)
	_check(route.curb == Route.Curb.EASE_LEFT, "move away from the curb when parallel but too far right")
	for offset in [4.3, 5.1]:
		route.update(stop + south * offset, pin, true, east.rotated(0.4), 0.1)
		_check(route.curb == Route.Curb.ALIGN, "straighten before moving sideways across either edge")
	route.update(stop + south * 4.65, pin, true, east, 0.1, 3.0)
	_check(route.curb == Route.Curb.BRAKE and not route.final_leg, "brake before offering F")
	for sign in [-1.0, 1.0]:
		route.update(stop + south * 4.65 * sign, pin, true, east * sign, 0.1)
		_check(route.final_leg and not route.arrived and route.path.is_empty(), "stop at the right curb")
	var full := func(_bay: Vector2, _axis: Vector2) -> bool: return true
	var first_taken := func(bay: Vector2, _axis: Vector2) -> bool: return bay.distance_to(stop) < 6
	route.update(stop - east * 13, pin, true, east, 0.1, 3.0, full)
	_check(route.curb == Route.Curb.OCCUPIED and not route.final_leg, "no pull-over into an occupied curb")
	route.update(stop - east * 13, pin, true, east, 0.1, 3.0, first_taken)
	_check(route.path[-1].distance_to(stop + east * 8) < 0.1, "drive to the next clear parking bay")
	route.update(stop + east * 8 + south * 4.65, pin, true, east, 0.1, 0.0, first_taken)
	_check(route.final_leg, "exit at the alternate curb")
	route.update(pin + Vector2.UP * 8, pin, false, Vector2.RIGHT, 0.1)
	_check(not route.arrived and route.course == Vector2.DOWN, "walk from the car to the sidewalk")
	route.update(pin, pin, false, Vector2.RIGHT, 0.1)
	_check(route.arrived and route.course.is_zero_approx(), "arrival stops turn cues")
	route.update(Vector2(500, -1500), pin, false, Vector2.RIGHT, 0.1)
	_check(route.path.is_empty() and route.remaining == INF and not route.arrived, "no shortcut over water")
	route.path = [Vector2(-2800.98, 2983.66), Vector2(-2795.19, 3053.51), Vector2(-2787.14, 3058.81),
			Vector2(-2794.14, 3066.2), Vector2(-2788.13, 3138.63)]
	route._find_turns()
	_check(route._turns.is_empty(), "no turn at either end or apex of a split island")
	route.path = [Vector2(0, 70), Vector2.ZERO, Vector2(21, 0), Vector2(21, -70)]
	route._find_turns()
	_check(route._turns.get(Vector2.ZERO, 0) > 0 and route._turns.get(Vector2(21, 0), 0) < 0,
			"preserve both turns crossing between offset northbound streets")
	click.button_index = MOUSE_BUTTON_RIGHT
	root.push_input(click, true)
	route.update(start, world.waypoint, false, Streets.EAST, 0.1)
	_check(world.pinned_activity().is_empty() and route.path.is_empty(), "clear pin and guidance")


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
	var source: MeshInstance3D = coupe.get_node("Coachwork")
	_check(source.mesh != Hull.body() and source.mesh.get_surface_count() == Hull.body().get_surface_count(),
		"police hull uses a separate copy of the complete shell")
	for i in Hull.body().get_surface_count():
		_check(Hull.body().surface_get_material(i).resource_name not in
			["Rim1", "Rim2", "Disc", "Brake", "Tireside", "Tiretread"], "police hull excludes wheels")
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


func _test_chispa_approach() -> void:
	const Blocks := preload("res://scenes/world/districts/soma_mission/blocks.gd")
	const START := Vector2(-2243.64, 2411.68)
	const END := Vector2(-2302.13, 2470.63)
	# Use the actual cell shell before the ambient fleet streams in.
	var blocks := Blocks.new()
	blocks.build(world.data, world.data.footprints_in_cell(Vector2i(-9, 9)))
	var shell := blocks.shell(Blocks.material())
	root.add_child(shell)
	await physics_frame
	var stream := Traffic.new(world)
	for kind in [0, 1]:
		var pair: Array[Traffic.Driver] = []
		for origin in [START, END]:
			var destination := END if origin == START else START
			for lane: PackedVector2Array in stream.exits[origin]:
				if lane[-1] != destination:
					continue
				var car := Traffic.Driver.new()
				stream._route(car, lane, 0)
				car.setup(kind, Color.WHITE)
				root.add_child(car)
				car.place(world)
				pair.append(car)
		_check(pair.size() == 2, "both directions of the Chispa approach remain routed")
		for tick in 720:
			for car in pair:
				if car.distance < car.stop_line:
					car.advance(world, 1.0 / 60, 8.0)
		for car in pair:
			_check(car.distance >= car.stop_line, "opposing model %d clears Chispa: %s" % [kind, car.xz()])
			car.free()
	# Check all four frontages, including the opposing lane. The wall must
	# remain solid beyond the 4 m half-road and 2 m of clear pavement.
	var along := START.direction_to(END)
	for station: float in [-20.0, -41.0, -61.0, 61.0]:
		var center := START + along * absf(station)
		var origin := Vector3(center.x, world.ground_height(center) + 1.0, center.y)
		var normal := -along.orthogonal() * signf(station)
		var ray := PhysicsRayQueryParameters3D.create(origin, origin + Vector3(normal.x, 0, normal.y) * 7, 1)
		var hit := root.world_3d.direct_space_state.intersect_ray(ray)
		_check(hit.get("collider") == shell and origin.distance_to(hit.position) >= 6.0,
			"solid Chispa frontage behind sidewalk at signed station %s" % station)
	stream.free()
	shell.free()


func _test_stop_offsets(stream: Traffic) -> void:
	var car := Traffic.Driver.new()
	# This bend east of Polk cuts inside the nominal setback by 5 mm.
	var lane := PackedVector2Array([Vector2(-2379.98, -147.56), Vector2(-2367.03, -146.1),
		Vector2(-2310.76, -155.16), Vector2(-2242.9, -160.66), Vector2(-2234.05, -165.01)])
	var west := PackedVector2Array([lane[-1], Vector2(-2243.51, -168.18), Vector2(-2311.67, -162.65),
		Vector2(-2368.3, -153.53), lane[0]])
	_check(lane in stream.exits[lane[0]] and west in stream.exits[west[0]],
		"Broadway traffic takes opposite sides of the divider")
	stream._route(car, lane, 0)
	var stop := car.path.sample_baked(car.yield_at)
	var incoming := lane[-2].direction_to(lane[-1])
	_check((car.junction - stop).dot(incoming) - Vector2(2.4, 1.025).length() > 11.18,
		"angled bumper clears the stop stripe")
	const CHESTNUT := Vector2(-3660.34, -679.94)
	for ends in [[lane[0], lane[-1]], [lane[-1], lane[0]],
			[Vector2(-3698.48, -881.02), CHESTNUT], [Vector2(-3639.64, -572.31), CHESTNUT]]:
		var matched := false
		for approach: PackedVector2Array in stream.exits[ends[0]]:
			if approach[-1] != ends[1]:
				continue
			stream._route(car, approach, 0)
			var axis := approach[0].direction_to(car.junction)
			var setback := (car.junction - car.path.sample_baked(car.yield_at)).dot(axis)
			matched = setback - Vector2(2.4, 1.025).length() > 11.18 and setback < 14.4
		_check(matched, "yield just behind the chord-frame stop bar from %s" % ends[0])
	for route in [
		[Vector2(-3768.6, -1299.26), Vector2(-3608.7, -1276.89), Vector2(-3768.6, -1299.26)],
		[Vector2(-3648.84, -1310.76), Vector2(-3768.6, -1299.26), Vector2(-3608.7, -1276.89)],
		[Vector2(-3275.32, -1062.9), Vector2(-3445.21, -1150.48), Vector2(-3295.03, -1168.73)],
		[Vector2(-3445.21, -1150.48), Vector2(-3275.32, -1062.9), Vector2(-3295.03, -1168.73)],
	]:
		var clear := false
		for approach: PackedVector2Array in stream.exits[route[0]]:
			if approach[-1] == route[1]:
				stream._route(car, approach, 0)
				var axis: Vector2 = route[2].direction_to(car.junction)
				var setback := (car.junction - car.path.sample_baked(car.yield_at)).dot(axis)
				clear = setback > 13.79
		_check(clear, "Marina bumper clears the painted crossing from %s" % route[0])
	stream._route(car, PackedVector2Array([lane[0], lane[-1]]), 0)
	_check(is_equal_approx(car.stop_line - car.yield_at, 6.8), "straight stop unchanged")
	car.free()


func _test_traffic() -> void:
	for kind in 2:
		_test_tires(kind, Vector2(-2175.438, 3282.698), Vector2(0.082, 0.997))
		_test_tires(kind, Vector2(-2160.242, 3275.991), Vector2(-0.997, 0.082))
	world.focus = Vector2(-2379.98, -147.56) # Polk & Broadway
	await physics_frame
	await physics_frame
	var streams := world.get_children().filter(func(child): return child is Traffic)
	_check(streams.size() == 1, "expected one traffic system, found %d" % streams.size())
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
		_check(absf(car.position.y - world.ground_height(car.xz()) - 0.035) < 0.001, "collider datum on grade")
		tilted = tilted or absf(car.basis.z.y) > 0.08
	_check(tilted, "drivers pitch with the hill")
	_check(await _wait_for_district("north_beach_russian_hill/Neighborhood/_hyde"), "Hyde deck loaded")
	_check(await _wait_for_district("north_beach_russian_hill/Neighborhood/_lombard"), "Lombard deck loaded")
	var hill := Vector2(-2203.418, -863.347)
	_check(world.data.pavement_height(hill) > world.ground_height(hill) + 0.04, "raised asphalt at Hyde")
	_test_hyde_deck(hill)
	for kind in 2:
		_test_tires(kind, hill, Vector2(0.163578, 0.98653))
		_test_tires(kind, Vector2(-2208.11, -815.839), Vector2(0.987, -0.16))
		_test_tires(kind, Vector2(-2193.46, -802.97), Vector2(0.164, 0.986))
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
	_test_parallel_routes(stream)
	_test_junction_queue(stream)
	_test_exit_crosswalk(stream)


func _test_exit_crosswalk(stream: Traffic) -> void:
	_check(not stream.curb_clear(Vector2(-926.515, -250.5027)), "diagonal sidewalk ends in traffic")
	_check(stream.curb_clear(Vector2(-1285.45, -660.36)), "Union crossing has a safe waiting area")
	var walker := Traffic.Walker.new()
	walker.configure(preload("res://scripts/npc/crowd.gd").STREET[0])
	world.get_node("FootTraffic").add_child(walker)
	var car := Traffic.Driver.new()
	car.path = Curve2D.new()
	car.path.add_point(Vector2(7, 1.85))
	walker.position = Vector3(9, 0, -2)
	walker.velocity = Vector3(0, 0, 1.3)
	_check(stream._crossing_occupied(car), "anticipate walker approaching far lane")
	walker.collision_layer = 0
	_check(not stream._crossing_occupied(car), "inactive walker does not block the exit")
	walker.collision_layer = 8
	walker.velocity = -walker.velocity
	_check(not stream._crossing_occupied(car), "allow car when walker moves away")
	walker.position = Vector3(9, 0, 4)
	walker.velocity = Vector3.ZERO
	walker._waiting = true
	_check(not stream._crossing_occupied(car), "skewed curb: avoid reciprocal waiting")
	walker._waiting = false
	_check(stream._crossing_occupied(car), "yield as soon as the walker commits")
	walker.free()
	car.free()


func _test_parallel_routes(stream: Traffic) -> void:
	var lane := PackedVector2Array([Vector2(-486.98, 1316.3), Vector2(-439.04, 1363.83)])
	_check(stream._forced_exit(lane) == Vector2(-355.02, 1362.09),
			"parallel lanes still feed a single downstream queue")
	var car := Traffic.Driver.new()
	var previous_seed := stream.rng.seed
	var state := stream.rng.state
	stream.rng.seed = 3
	stream._route(car, lane, 0)
	var expected := car.next_lane
	car.next_lane = lane
	stream.cars.append(car)
	stream.rng.seed = 3
	stream._route(car, lane, 0)
	_check(car.next_lane == expected, "an active car does not count its own provisional route")
	stream.rng.seed = previous_seed
	stream.rng.state = state
	stream.cars.clear()
	car.free()


func _test_junction_queue(stream: Traffic) -> void:
	var straight := 0
	for lane: PackedVector2Array in stream.exits[Vector2(-91.45, 369.73)]:
		if lane[-1] == Vector2(44.77, 504.94):
			straight += 1
	_check(straight == 1, "redundant survey point does not split a queue into two lanes")
	var bend := Vector2(-2208.62, 2836.03)
	var fork := Vector2(-2207.26, 2717.74)
	var approach := PackedVector2Array([Vector2(-2203.64, 2921.63), bend])
	_check(stream._forced_exit(approach) == fork, "exclude U-turns when looking past the bend")
	_check(stream._forced_exit(PackedVector2Array([bend, fork])) == Vector2.INF,
			"fork with alternate exits is not a forced route")
	var leader := Traffic.Driver.new()
	var follower := Traffic.Driver.new()
	var cross := Traffic.Driver.new()
	var downstream := Traffic.Driver.new()
	stream.cars.assign([follower, leader, cross, downstream])
	for car in stream.cars:
		car.incoming_lane = PackedVector2Array([Vector2.LEFT * 50, Vector2.ZERO])
		car.junction = Vector2.ZERO
		car.next_lane = PackedVector2Array([Vector2.ZERO, Vector2.RIGHT * 30])
		car.yield_at = 30
		car.distance = 30
	follower.distance -= 6
	follower.waited = 10
	leader.waited = 5
	cross.incoming_lane = PackedVector2Array([Vector2.UP * 50, Vector2.ZERO])
	cross.next_lane = PackedVector2Array([Vector2.ZERO, Vector2.DOWN * 50])
	downstream.incoming_lane = leader.next_lane
	downstream.junction = leader.next_lane[-1]
	downstream.next_lane = PackedVector2Array([downstream.junction, Vector2.RIGHT * 80])
	_check(stream._traffic_load(downstream.junction) == 3, "count current and committed approaches")
	downstream.distance = 4
	stream._admit(1.0 / 60.0)
	_check(stream.reservations.get(Vector2.ZERO) == cross, "blocked exit lets cross traffic through")
	stream._release(cross)
	# A longer road between the same endpoints is not ahead on this lane.
	cross.incoming_lane = PackedVector2Array([Vector2.LEFT * 50, Vector2.UP * 80, Vector2.ZERO])
	cross.distance = 75
	cross.yield_at = 150
	downstream.distance = 16
	_check(stream._clear_exit(leader), "parallel road does not block the stop line")
	cross.incoming_lane = PackedVector2Array([Vector2.UP * 50, Vector2.ZERO])
	cross.distance = 30
	cross.yield_at = 30
	leader.distance -= 1
	stream._admit(1.0 / 60.0)
	_check(stream.reservations.get(Vector2.ZERO) == leader, "oldest lane head wins, not follower or nearest")
	_check(stream._busy(leader.next_lane), "no replenishment into a stopped queue")
	downstream.yield_at = 10
	downstream.distance = 5
	downstream.speed = 5
	_check(not stream._clear_exit(leader), "moving car can still fill a short block")
	stream.reservations[downstream.junction] = downstream
	_check(stream._clear_exit(leader), "follow once the short block is draining")
	for car in stream.cars:
		stream._release(car)
		car.free()
	stream.cars.clear()


func _test_market_boulevard() -> void:
	# Inspect the submitted boxes before the headless renderer discards instance transforms.
	var anchor := Node3D.new()
	var boulevard = load("res://scenes/world/districts/downtown_embarcadero/boulevard.gd").new(anchor)
	boulevard.build(world)
	var paint: Array[Transform3D] = []
	var rails: Array[Transform3D] = []
	var direction := Vector2(-1360.01, 1367.78).normalized()
	for batch in ["concrete:box", "metal:box"]:
		for piece in boulevard.batches[batch]:
			var box: Transform3D = piece[0]
			if box.origin.length() < 1000:
				continue
			if batch == "concrete:box":
				paint.append(box.affine_inverse())
			elif piece[1] == Color("bec9c5"):
				rails.append(box.affine_inverse())
	anchor.free()
	var ground: ShaderMaterial = world.get_node("Terrain").material
	var axis: Vector2 = ground.get_shader_parameter("market_axis")
	var junctions: Vector3 = ground.get_shader_parameter("market_junctions")
	_check(axis.is_equal_approx(direction), "crossings perpendicular to Market")
	_check(junctions.distance_to(Vector3(1652.12, 1762.46, 1928.85)) < 0.01, "Market crossings on survey nodes")
	var coverage := func(boxes: Array[Transform3D], along: float, across: float) -> int:
		var p := direction * along + direction.orthogonal() * across
		var sample := Vector3(p.x, world.ground_height(p) + 0.005, p.y)
		var hits := 0
		for inverse in boxes:
			if AABB(-Vector3.ONE / 2, Vector3.ONE).has_point(inverse * sample):
				hits += 1
		return hits
	for side: int in [-1, 1]:
		for along in [1035, 1540, 1562, 1580, 1635, 1685, 1730, 1790, 1810, 1850, 1900]:
			_check(coverage.call(paint, along, side * 8.2) == 1, "single Market edge at %d" % along)
		for dash in [1032, 1560, 1572, 1632, 1680, 1740, 1788, 1812, 1896]:
			_check(coverage.call(paint, dash, side * 4.92) == 1 and coverage.call(paint, dash + 6, side * 4.92) == 0,
				"Market dash and gap at %d" % dash)
		for junction: float in [1652.12, 1762.46]:
			for offset in [1.17, 2.61]:
				_check(coverage.call(rails, junction, side * offset) == 1, "rail through %s" % junction)
			_check(coverage.call(paint, junction, side * 8.2) == 0, "open Market junction at %s" % junction)
			for across in [-8.1, -4.92, 0.0, 4.92, 8.1]:
				_check(coverage.call(paint, junction + side * 11, across) == 0
					and coverage.call(paint, junction + side * 12, across) == 0
					and coverage.call(paint, junction + side * 14, across) == 0,
					"no raised geometry over asphalt crossing at %s, offset %s" % [junction, across])


func _test_hyde_deck(hill: Vector2) -> void:
	var zone := world.get_node("Districts/north_beach_russian_hill/Neighborhood/_hyde")
	var samples := 0
	for road in zone.get_children():
		if not road is MeshInstance3D or not road.material_override is ShaderMaterial:
			continue
		if not road.material_override.get_shader_parameter("cable"):
			continue
		for vertex: Vector3 in road.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			var point := Vector2(vertex.x, vertex.z)
			if point.distance_to(hill) < 3:
				_check(absf(world.data.pavement_height(point) - vertex.y) < 0.001, "Hyde mesh vertex height")
				samples += 1
	_check(samples > 0, "sampled the installed Hyde cable deck")


func _test_tires(kind: int, center: Vector2, heading: Vector2) -> void:
	var focus := world.focus
	world.focus = center
	var car := Traffic.Driver.new()
	car.setup(kind, Color.WHITE)
	world.add_child(car)
	car.path = Curve2D.new()
	car.path.add_point(center - heading * 12)
	car.path.add_point(center + heading * 12)
	car.distance = car.path.get_baked_length() * 0.5
	car.place(world)
	var tread: Array[PackedVector3Array] = []
	for node in car.visuals.wheels:
		var wheel := node as MeshInstance3D
		var vertices := PackedVector3Array()
		for s in wheel.mesh.get_surface_count():
			vertices.append_array(wheel.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX])
		tread.append(vertices)
	for travel in [0.0, 0.61, 2.38]:
		for i in 4:
			car.visuals.pose(i, 0, 0, car.wheel_heights[i])
		car.distance = 12 + travel
		car.place(world)
		_check_tread_gaps(car, tread, kind, center, travel, false)
		var previous := car.transform
		previous.origin += previous.basis.z * 0.5
		previous.basis = previous.basis * Basis(Vector3.UP, 0.09 if travel < 1 else -0.09)
		car.visuals.travel(previous, car.transform)
		var rolled := car.visuals.wheels[0].basis
		car._fit_model(world)
		_check(absf(rolled.z.y) > 0.1 and car.visuals.wheels[0].basis.is_equal_approx(rolled),
			"tread fit retains wheel spin")
		for i in 4:
			var caliper := car.visuals.calipers[i]
			if caliper:
				_check(is_equal_approx(caliper.position.y, car.visuals.wheels[i].position.y)
					and caliper.basis.y.is_equal_approx(Vector3.UP), "caliper follows height without rolling")
		_check(absf(car.visuals.wheels[0].basis.x.z) > 0.1 and
			car.visuals.wheels[2].basis.x.is_equal_approx(Vector3.RIGHT),
			"tread fit retains front-only steering")
		_check_tread_gaps(car, tread, kind, center, travel, true)
	car.free()
	world.focus = focus


func _check_tread_gaps(car: Traffic.Driver, tread: Array[PackedVector3Array], kind: int,
		center: Vector2, travel: float, steered: bool) -> void:
	for i in 4:
		var gap := INF
		var pose := car.visuals.wheels[i].global_transform
		for p in tread[i]:
			var q := pose * p
			gap = minf(gap, q.y - world.data.pavement_height(Vector2(q.x, q.z)))
		_check(absf(gap) < 0.001, "model %d at %s + %.2f m, steered=%s, wheel %d: tire gap %.4f m"
			% [kind, center, travel, steered, i, gap])


func _test_downtown_clearance() -> bool:
	world.focus = Vector2(-835, -138)
	const DISTRICT := "downtown_embarcadero"
	if not await _wait_for_district(DISTRICT):
		return false
	var district := world.get_node("Districts/" + DISTRICT)
	await _stream_lots(district, [Vector2i(-4, -1), Vector2i(-3, -1), Vector2i(-3, -2)])
	_sweep_lanes([
		[Vector2(-862.45, -135.35), Vector2(-821.76, -170.51)],
		[Vector2(-867.12, -163.07), Vector2(-821.76, -170.51)],
		[Vector2(-891.97, -36.42), Vector2(-899.48, -88.2)],
		[Vector2(-776.47, -238.18), Vector2(-680.85, -253.8)],
		[Vector2(-680.85, -253.8), Vector2(-632.03, -261.78)],
		[Vector2(-720.77, -218.46), Vector2(-704.66, -119.49)],
		[Vector2(-771.67, -210.04), Vector2(-720.77, -218.46)],
		[Vector2(-765.99, -361.73), Vector2(-774.99, -415.35)],
		[Vector2(-718.64, -319.01), Vector2(-735.9, -421.73)],
	])
	var space := world.get_world_3d().direct_space_state
	# Both sides must still have solid storefronts beyond the curb and sidewalk.
	var corner := Vector2(-827.79, -141.38)
	var axis := corner.direction_to(Vector2(-862.45, -135.35))
	for along in [7.7, 19.0]:
		var p: Vector2 = corner + axis * along
		var start := Vector3(p.x, world.ground_height(p) + 1.2, p.y)
		for side: int in [-1, 1]:
			var end := start + Vector3(-axis.y, 0, axis.x) * (side * 10.0)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(start, end, 1))
			_check(not hit.is_empty() and district.is_ancestor_of(hit.collider)
					and start.distance_to(hit.position) >= 6.0,
				"4 m half-road, 2 m sidewalk and solid facade from %s toward %s" % [start, end])

	world.focus = Vector2(-1859.224, 1655.534)
	await _stream_lots(district, [Vector2i(-8, 6), Vector2i(-7, 6)])
	var west := Vector2(-1928.44, 1664.95)
	var east := Vector2(-1784.07, 1641.4)
	_sweep_lanes([[west, east], [east, west]])
	var center := Geometry2D.get_closest_point_to_segment(Vector2(-1854.25, 1652.05), west, east)
	var north := west.direction_to(east).orthogonal()
	var origin := Vector3(center.x, world.ground_height(center) + 1.2, center.y)
	var target := origin + Vector3(north.x, 0, north.y) * 18
	var wall := space.intersect_ray(PhysicsRayQueryParameters3D.create(origin, target, 1))
	_check(not wall.is_empty() and district.is_ancestor_of(wall.collider)
			and origin.distance_to(wall.position) >= 8.1, "solid plaza structure beyond the sidewalk")
	return true


func _stream_lots(district: Node, cells: Array[Vector2i]) -> void:
	var deadline := Time.get_ticks_msec() + 10000
	var blocks = district.blocks
	for cell in cells:
		# A tile is registered before all of its collider strips are in the tree.
		var solid := func(): return blocks.tiles.has(cell) and not (blocks._tile and blocks._working == cell)
		while not solid.call() and Time.get_ticks_msec() < deadline:
			await process_frame
		_check(solid.call(), "streamed Downtown lots at %s" % cell)
	await physics_frame
	await physics_frame


func _sweep_lanes(pairs: Array) -> void:
	var stream: Traffic = world.get_node("StreetTraffic")
	stream.rng.seed = 2084
	var ev := preload("res://scenes/vehicles/hover_car.tscn").instantiate()
	root.add_child(ev)
	var body: CollisionShape3D = ev.get_node("Body")
	var driver := Traffic.Driver.new()
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = body.shape
	query.collision_mask = 1 # Only static world geometry, not stopped traffic.
	var space := world.get_world_3d().direct_space_state
	for pair in pairs:
		var found := false
		for lane: PackedVector2Array in stream.exits.get(pair[0], []):
			if lane[-1] != pair[1]:
				continue
			found = true
			stream._route(driver, lane, 0.0)
			var length := driver.path.get_baked_length()
			for i in ceili(length * 4) + 1:
				driver.distance = minf(i * 0.25, length)
				driver.place(world)
				query.transform = driver.transform * body.transform
				if not space.intersect_shape(query, 1).is_empty():
					_check(false, "EV blocked at %s on %s" % [driver.xz(), lane])
					break
		_check(found, "retained Downtown traffic lane %s" % [pair])
	driver.free()
	ev.free()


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
	_test_market_boulevard()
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
	await _test_soma_blocks(districts.get_node("soma_mission"))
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
	if not world.data.osm:
		await _test_mission_frontages()


func _test_mission_curbs(district: Node, cells: Array) -> void:
	const Blocks := preload("res://scenes/world/districts/soma_mission/blocks.gd")
	var expected := {}
	# Include the original obstructions even when lane clearance alone handles them.
	for number in [
		"0008473", "0006422", "0135206", "0022213", "0004749", "0009225", "0006040",
		"0002424", "0018285", "0003323", "0014425", "0019459", "0022543", "0162887",
		"0158189", "0147420", "0066786", "0011260", "0022223", "0003609", "0002556",
		"0012984", "0006373", "0148096", "0011080", "0046534", "0097984",
	]:
		var id := "201006." + String(number)
		expected[id.hash()] = id
	var fronts := []
	for cell in cells:
		var tile := district._cells[cell].get_node("StreetFaces") as Blocks.Tile
		for lot in tile._lots:
			if expected.has(lot.key):
				fronts.append(lot)
	_check(fronts.size() == expected.size(), "all Mission storefronts retained")
	for lot: Blocks.Faces.Lot in fronts:
		if lot.key == "201006.0008473".hash():
			var faces := Blocks.Faces.new()
			faces.add_lot(world.data, lot, false)
			var mesh := faces.bake()
			var signed_corner := false
			if not mesh.is_empty():
				for i in mesh[Mesh.ARRAY_VERTEX].size():
					var kind := roundi(mesh[Mesh.ARRAY_COLOR][i].a * 255)
					if kind == Blocks.Faces.LETTERS + 18 and mesh[Mesh.ARRAY_VERTEX][i].z > 3270:
						signed_corner = true
						break
			_check(signed_corner, "Flor de Sal sign retained at the alley entrance")
		var gap := INF
		for i in lot.ring.size():
			var a := lot.ring[i - 1]
			var b := lot.ring[i]
			# Include intersecting streets and the rounded ends of the baked curbs.
			for step in ceili(a.distance_to(b)):
				var point := a.move_toward(b, step)
				for entry in _profiles(point):
					var line: Color = entry[0]
					var profile: Color = entry[1]
					if profile.b < 0:
						continue
					var start := Vector2(line.r, line.g)
					var end := start + Vector2(line.b, line.a) * profile.r
					var pair := Geometry2D.get_closest_points_between_segments(a, b, start, end)
					gap = minf(gap, pair[0].distance_to(pair[1]) - absf(profile.g) - 0.20)
		_check(is_finite(gap) and gap >= 1.69, "Mission curb to wall %.3f m at %s" % [gap, expected[lot.key]])


func _test_mission_turns() -> void:
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.32
	capsule.height = 1.82
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.collision_mask = 1
	var space := world.get_world_3d().direct_space_state
	# Follow the walking strip 0.75 m behind the lip, including both legs of each turn.
	for turn in [
		[Vector2(-2228.50, 3276.45), Vector2(-2241.15, 3277.49), Vector2(-2242.08, 3266.19)],
		[Vector2(-2349.59, 3208.70), Vector2(-2336.28, 3207.61), Vector2(-2335.55, 3216.80)],
		[Vector2(-2337.95, 3186.60), Vector2(-2337.07, 3197.74), Vector2(-2350.42, 3198.84)],
		[Vector2(-2163.97, 3483.82), Vector2(-2162.93, 3496.46), Vector2(-2174.22, 3497.39)],
		[Vector2(-2173.39, 3507.26), Vector2(-2162.11, 3506.33), Vector2(-2161.06, 3519.00)],
	]:
		var corner: Vector2 = turn[1]
		for end: Vector2 in [turn[0], turn[2]]:
			var steps := ceili(corner.distance_to(end) / 0.1)
			for step in steps + 1:
				var p := corner.lerp(end, float(step) / steps)
				query.transform.origin = Vector3(p.x, world.ground_height(p) + 1.02, p.y)
				if not space.intersect_shape(query, 1).is_empty():
					_check(false, "Mission sidewalk blocks player at %s" % p)
					return


func _test_mission_frontages() -> void:
	const CROSSING := Vector2(-2331.74, 3202.27)
	const WEST := Vector2(-2376.52, 3205.95)
	const SOUTH_WEST := Vector2(-2350.86, 3516.9)
	const SOUTH_EAST := Vector2(-2155.54, 3500.82)
	var district := world.get_node("Districts/soma_mission")
	var deadline := Time.get_ticks_msec() + 10000
	const CELLS := [Vector2i(-9, 12), Vector2i(-10, 12), Vector2i(-9, 13), Vector2i(-10, 13)]
	while not district._cells.has_all(CELLS):
		if Time.get_ticks_msec() >= deadline:
			_check(false, "Mission storefronts streamed")
			return
		await process_frame
	await physics_frame
	_test_mission_curbs(district, CELLS)
	_test_mission_turns()
	var stream: Traffic = world.get_node("StreetTraffic")
	var car := Traffic.Driver.new()
	car.setup(1, Color.WHITE)
	car.collision_mask = 1 # Isolate static clearance from live traffic.
	world.add_child(car)
	var state := stream.rng.state
	# Distances along each route where a solid wall borders the walking strip.
	for route in [
		[Vector2(-2245.51, 3284.87), Vector2(-2260.31, 3104.96), [20, 145]],
		[Vector2(-2324.66, 3291.38), CROSSING, [80]],
		[CROSSING, Vector2(-2338.96, 3111.43), [25, 45]],
		[CROSSING, WEST, [15]],
		[WEST, CROSSING, [15]],
		[Vector2(-2346.16, 3023.9), Vector2(-2338.96, 3111.43), [66]],
		[Vector2(-2300.92, 3427.09), Vector2(-2312.16, 3290.36), [3]],
		[SOUTH_WEST, SOUTH_EAST, [15, 47, 62, 111, 125, 140, 148, 165]],
		[SOUTH_EAST, SOUTH_WEST, [15, 54, 105, 165]],
	]:
		stream._route(car, PackedVector2Array([route[0], route[1]]), 0)
		for meter in ceili(car.path.get_baked_length()):
			car.distance = meter
			car.place(world)
			if car.test_move(car.global_transform, -car.basis.z * 1.15, null, 0.001, true):
				_check(false, "Mission storefront blocks coupe at %s" % car.position)
				break
		for meter in route[2]:
			car.distance = meter
			car.place(world)
			_check(car.test_move(car.global_transform, car.basis.x * 6),
				"solid storefront beside coupe at %s" % car.position)
	stream.rng.state = state
	car.free()


func _check_tires(vertices: PackedVector3Array, pose: Transform3D) -> void:
	var gaps := [INF, INF, INF, INF]
	for vertex in vertices:
		var wheel := int(vertex.x > 0) + 2 * int(vertex.z > 0)
		var tire := pose * vertex
		var gap := tire.y - world.ground_height(Vector2(tire.x, tire.z))
		gaps[wheel] = minf(gaps[wheel], gap)
	for gap: float in gaps:
		_check(absf(gap) < 0.025, "all tires on pavement: %.3f m at %s" % [gap, pose.origin])


func _test_parked_hatch(parking: CurbParking) -> void:
	var source := parking.MODELS[0].instantiate()
	var shell := source.get_node_or_null("Coachwork") as MeshInstance3D
	var parked: Mesh = parking._meshes[0]
	if not shell:
		shell = source.find_children("*", "MeshInstance3D", true, false)[0]
	_check(parked != shell.mesh, "parked paint leaves the shared hatchback intact")
	var painted := 0
	for i in shell.mesh.get_surface_count():
		var original := shell.get_active_material(i)
		var material := parked.surface_get_material(i)
		if material is ShaderMaterial:
			painted += 1
			_check(original is StandardMaterial3D and (shell.mesh.get_surface_count() == 1
				or original.resource_name == "Enamel"), "only hatchback paint changes")
		else:
			_check(material == original, "keep original parked trim and lamp emission: " + original.resource_name)
	_check(painted == 1, "one painted hatchback surface")
	if source.has_node("Wheel0"):
		var wheel: MeshInstance3D = source.get_node("Wheel0")
		_check(parked.surface_get_material(parked.get_surface_count() - 1) == wheel.get_active_material(0),
			"wheels keep their original material")
	source.free()


func _test_parking() -> void:
	var parking := world.get_node("CurbParking") as CurbParking
	_test_parked_hatch(parking)
	_test_ev_reservations(parking)
	var tires := {}
	for i in parking.MODELS.size():
		var contact := PackedVector3Array()
		var mesh: Mesh = parking._meshes[i]
		for surface in mesh.get_surface_count():
			for raw: Vector3 in mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
				var vertex := parking._offsets[i] * raw
				if vertex.y < 0.08:
					contact.append(vertex)
		tires[parking._shapes[i]] = contact
	var blocks := {
		Vector2(-2379.98, -147.56): Vector2(-2397.60, -253.34), # Polk
		Vector2(-2177.25, -716.55): Vector2(-2194.49, -819.92), # Hyde
	}
	for start: Vector2 in blocks:
		var north := start.direction_to(blocks[start])
		var length := start.distance_to(blocks[start])
		world.focus = start + north * 50
		await process_frame
		await physics_frame
		await physics_frame
		var space := world.get_world_3d().direct_space_state
		var models := {}
		var sides := Vector2i.ZERO
		var sample := Vector3.ZERO
		var shapes := 0
		var cars := 0
		for tile: StaticBody3D in parking.get_children():
			for row: MultiMeshInstance3D in tile.get_children():
				var batch := row.multimesh
				_check(row.material_override == null, "paint must not replace trim and lights")
				_check(batch.use_custom_data, "per-car paint enabled")
				cars += batch.instance_count
			# Headless MultiMesh reads return identity. Inspect the matching Jolt poses.
			for id in tile.get_shape_owners():
				shapes += 1
				var pose := tile.shape_owner_get_transform(id)
				var shape := tile.shape_owner_get_shape(id, 0) as BoxShape3D
				var base := pose.translated_local(Vector3.DOWN * (shape.size.y / 2 + 0.13))
				var ground := base.origin
				var p := Vector2(ground.x, ground.z)
				var along := (p - start).dot(north)
				var lateral := north.cross(p - start)
				if along < 0 or along > length or absf(lateral) > 7:
					continue
				_check(minf(along, length - along) > 13 and absf(lateral) > 4.2, "clear lanes and junctions")
				var nose := -pose.basis.z
				_check(Vector2(nose.x, nose.z).dot(north) * signf(lateral) > 0.94, "right-hand parking")
				_check(absf(ground.y - world.ground_height(p)) < 0.12, "car on grade")
				_check(absf(pose.basis.x.y) < 0.045, "parked level across curb")
				_check_tires(tires[shape], base)
				sides[int(lateral > 0)] += 1
				models[shape] = true
				sample = pose.origin
		_check(sides.x >= 4 and sides.y >= 4 and models.size() >= 3, "varied occupied curbs")
		_check(parking.get_child_count() <= 49 and cars == shapes, "bounded, one collider per car")
		var ray := PhysicsRayQueryParameters3D.create(sample + Vector3.UP * 2, sample, 1)
		var hit := space.intersect_ray(ray)
		_check(not hit.is_empty() and parking.is_ancestor_of(hit.collider), "parked car blocks movement")
		world.focus = Vector2(400, -3000)
		await process_frame
		await physics_frame
		await physics_frame
		_check(parking.get_child_count() == 0 and space.intersect_ray(ray).is_empty(), "distant parking unloaded")
	await _test_curb_restrictions(parking, tires)


func _test_ev_reservations(parking: CurbParking) -> void:
	const FreeRoam := preload("res://scenes/free_roam.gd")
	const Streets := preload("res://scenes/world/districts/north_beach_russian_hill/streets.gd")
	var starts := [Vector2(-2137.198, 3279.416), Streets.TOP - Streets.EAST * 15]
	for spot: Vector3 in FreeRoam.PARKING.values():
		starts.append(Vector2(spot.x, spot.y))
	# Check the bake itself, even if terrain fitting would skip a car at runtime.
	for start: Vector2 in starts:
		var nearest := INF
		for cell: Vector2i in parking._index:
			var origin := Vector2(cell * parking.CELL)
			if not Rect2(origin, Vector2.ONE * parking.CELL).grow(9).has_point(start):
				continue
			var cursor := parking._index[cell]
			var count := parking._bytes.decode_u16(cursor)
			cursor += 2
			for i in count:
				var offset := Vector2(parking._bytes.decode_u16(cursor), parking._bytes.decode_u16(cursor + 2))
				nearest = minf(nearest, start.distance_to(origin + offset * 0.001))
				cursor += parking.STRIDE
		_check(nearest >= 9, "EV at %s has %.2f m of parking clearance" % [start, nearest])


func _test_curb_restrictions(parking: CurbParking, tires: Dictionary) -> void:
	const Streets := preload("res://scenes/world/districts/north_beach_russian_hill/streets.gd")
	const COLUMBUS := Vector2(-1365.14, -638.78)
	const FRONTAGE := Rect2(31.5, 8, 48, 18)
	const HYDE := Vector2(-2134.09, -457.76)
	const MISSION := Vector2(-2144, 3277)
	const BREAKWATER := Vector2(-6548, -1294)
	for focus in [COLUMBUS, HYDE, MISSION, BREAKWATER]:
		world.focus = focus
		await process_frame
		await process_frame
		var nearby := 0
		var runs := Vector3i.ZERO
		for tile: StaticBody3D in parking.get_children():
			for id in tile.get_shape_owners():
				var pose := tile.shape_owner_get_transform(id)
				var shape := tile.shape_owner_get_shape(id, 0) as BoxShape3D
				var base := pose.translated_local(Vector3.DOWN * (shape.size.y / 2 + 0.13))
				var p := Vector2(base.origin.x, base.origin.z)
				if focus == BREAKWATER:
					_check(p.distance_to(Vector2(-6555, -1301)) >= 9, "West Beach EV exit clear")
					_check(p.distance_to(Vector2(-6505.2, -1285)) >= 9, "Presidio EV exit clear")
					if p.distance_to(focus) <= 20:
						_check(absf(p.y + 1306) >= 4.4 and absf(base.basis.z.x) > 0.99,
								"park parallel and clear of the Breakwater travel lanes")
						_check(p.y < -1301, "off Breakwater promenade")
						_check_tires(tires[shape], base)
						nearby += 1
					continue
				if p.distance_to(focus) > (85 if focus == COLUMBUS else 48):
					continue
				nearby += 1
				if focus == COLUMBUS:
					var delta := p - COLUMBUS
					var local := Vector2(delta.dot(Streets.EAST), -delta.dot(Streets.HYDE))
					_check(not FRONTAGE.grow(2.75).has_point(local), "east lot and ramp clear")
					_check(p.distance_to(Vector2(-1337.82, -647.90)) >= 9, "Union EV approach clear")
				elif focus == MISSION:
					var local := (p - Vector2(-2145.884, 3264.677)).rotated(0.082)
					_check(not Rect2(7.5, 6, 11, 3).has_point(local), "red curb opposite Colibrí clear")
					_check(p.distance_to(Vector2(-2153.51, 3272.79)) >= 9, "Mission EV approach clear")
				else:
					var offset := (p - Streets.TOP).dot(Streets.EAST)
					if absf(offset) > 6:
						continue
					var along := (p - HYDE).dot(Streets.HYDE)
					var run := roundi(along / 19)
					_check(absf(absf(offset) - 4.45) < 0.05, "aligned with Hyde cable-car deck")
					_check(absf(along - run * 19) < 4.5, "clear of Hyde crossings and red curbs")
					_check((offset > 0) == (run == 0), "opposite the side street")
					_check_tires(tires[shape], base)
					if absi(run) <= 1:
						runs[run + 1] += 1
		_check(nearby > 0, "parking streamed near %s" % focus)
		if focus == BREAKWATER:
			_check(nearby >= 2, "two parked cars within 20 m of Breakwater spawn")
		if focus == HYDE:
			_check(runs.x >= 1 and runs.y >= 1 and runs.z >= 1, "all three continuous curbs occupied")


func _test_soma_blocks(district: Node3D) -> void:
	var gradual := true
	var deadline := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline:
		var before := {}
		for cell in district._cells:
			before[cell] = district._cells[cell].get_child_count()
		await process_frame
		for cell in district._cells:
			var added: int = district._cells[cell].get_child_count() - before.get(cell, 0)
			gradual = gradual and (district._distance(cell) < 2 or added <= 1)
		if district._center != Vector2i.MAX and district._pending.is_empty() and district._job == -1 and district._steps.is_empty():
			break
	_check(gradual, "distant blocks add one piece per frame")
	_check(district._cells.size() == 25, "every nearby block streams in")
	var shells := 0
	for cell in district._cells:
		var solid := 0
		var drawn := 0
		for part in district._cells[cell].get_children():
			if part is StaticBody3D:
				var size: int = part.get_child(0).shape.get_faces().size()
				_check(size <= district.Blocks.SHELL_INDICES, "small shell at %s" % cell)
				solid += size
				shells += 1
			elif part is MeshInstance3D and part.name != &"StreetFaces":
				drawn = part.mesh.surface_get_array_index_len(0)
		_check(solid == drawn, "collision matches buildings at %s" % cell)
	_check(shells > 0, "building shells")


func _test_terrain(data: CityData) -> void:
	var terrain := Terrain.new()
	root.add_child(terrain)
	terrain.stream(data, Vector2.ZERO)
	var outer: Vector2i = terrain._pending.back()
	_check(not terrain._tiles.has(outer), "distant geometry does not block the caller")
	var deadline := Time.get_ticks_msec() + 5000
	while not WorkerThreadPool.is_task_completed(terrain._job) and Time.get_ticks_msec() < deadline:
		await process_frame
	terrain.stream(data, Vector2.ZERO)
	_check(terrain._tiles.has(outer), "distant geometry becomes ready")
	if not terrain._tiles.has(outer):
		terrain.free()
		return
	var tile := terrain._tiles[outer]
	_check(not tile.complete() and tile.get_child_count() == 1 and tile.get_child(0) is MeshInstance3D,
		"distant mesh publishes without installing a strip on the same frame")
	deadline = Time.get_ticks_msec() + 5000
	while tile.get_child_count() == 1 and Time.get_ticks_msec() < deadline:
		await process_frame
		terrain.stream(data, Vector2.ZERO)
	_check(not tile.complete() and tile.get_child_count() == 2, "one distant strip and a mesh before collision completion")
	_check(tile.get_child(0) is MeshInstance3D and tile.get_child(1) is CollisionShape3D, "distant mesh publishes before collision completion")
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
	if not data.osm:
		await _test_optica_court(terrain, data)
	terrain.free()


func _test_optica_court(terrain: Terrain, data: CityData) -> void:
	const Blocks := preload("res://scenes/world/districts/soma_mission/blocks.gd")
	const JUNCTION := Vector2(-2302.13, 2470.63)
	var along := Vector2(-2243.64, 2411.68).direction_to(JUNCTION)
	var walk := JUNCTION + along * 8.5
	terrain.stream(data, walk)
	var blocks := Blocks.new()
	blocks.bake(data, data.footprints_in_cell(Vector2i(-10, 9)))
	var wings := 0
	for frontage in blocks.frontages:
		if frontage.courtyard.has_area() and frontage.court_upper < frontage.top:
			wings += 1
	_check(wings == 2, "both Óptica wings have ground-floor court frontage")
	var shell := blocks.shell(Blocks.material())
	root.add_child(shell)
	await physics_frame
	var space := terrain.get_world_3d().direct_space_state
	for offset in range(-9, 10):
		var curb := walk - along.orthogonal() * offset
		_check_ground(space, data, curb)
		var start := Vector3(curb.x, data.height_at(curb) + 1, curb.y)
		var end := start + Vector3(along.x, 0, along.y) * 14
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(start, end, 1))
		_check(hit.is_empty(), "clear view into Óptica court at %s" % curb)
		_check_ground(space, data, curb + along * 14)
	for pair in [[Vector2(-2321, 2490), Vector2(-2321, 2498)],
			[Vector2(-2346, 2482), Vector2(-2356, 2482)]]:
		var y := data.height_at(pair[0]) + 1
		var start := Vector3(pair[0].x, y, pair[0].y)
		var end := Vector3(pair[1].x, y, pair[1].y)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(start, end, 1))
		_check(hit.get("collider") == shell, "solid courtyard wall from %s" % start)
	shell.free()


func _test_terrain_paint(data: CityData) -> void:
	var terrain := Terrain.new()
	var ground := ShaderMaterial.new()
	ground.shader = preload("res://scenes/world/ground.gdshader")
	terrain.material = ground
	root.add_child(terrain)
	var market := Vector2i(-2, 2)
	var focus := Vector2(market * CityData.CELL)
	terrain.stream(data, focus)
	_check(terrain._tiles[market].complete() and _has_street_paint(terrain._tiles[market]),
		"initial Market safety ring binds street paint synchronously")

	for teleport in [false, true]:
		var cell: Vector2i = terrain._pending.back()
		var deadline := Time.get_ticks_msec() + 5000
		while not terrain._tiles.has(cell) and Time.get_ticks_msec() < deadline:
			await process_frame
			terrain.stream(data, focus)
		_check(terrain._tiles.has(cell), "distant painted tile publishes its mesh")
		if not terrain._tiles.has(cell):
			break
		var tile := terrain._tiles[cell]
		_check(not tile.complete() and tile.surface.material_override == ground,
			"distant mesh uses base material while strips are pending")
		if teleport:
			focus = Vector2(cell * CityData.CELL)
			terrain.stream(data, focus)
		else:
			var unpainted_until_complete := true
			while not tile.complete() and Time.get_ticks_msec() < deadline:
				await process_frame
				terrain.stream(data, focus)
				if not tile.complete():
					unpainted_until_complete = unpainted_until_complete and tile.surface.material_override == ground
			_check(unpainted_until_complete, "partly registered tile stays unpainted")
		_check(tile.complete() and _has_street_paint(tile), "final strip binds street paint (teleport: %s)" % teleport)
		var painted := tile.surface.material_override
		terrain.stream(data, focus)
		_check(tile.surface.material_override == painted, "completed tile does not rebind paint")
	terrain.free()


func _has_street_paint(tile: Terrain.Tile) -> bool:
	var ground := tile.surface.material_override as ShaderMaterial
	return ground.get_shader_parameter("streets") is Texture2D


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
