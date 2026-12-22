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
