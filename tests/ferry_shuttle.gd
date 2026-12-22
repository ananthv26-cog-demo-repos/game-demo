extends SceneTree

const SF := preload("res://scenes/world/sf_world.tscn")
const Director := preload("res://scripts/core/traffic/street_director.gd")
const Car := preload("res://scripts/core/traffic/traffic_car.gd")
const Shuttle := preload("res://scenes/world/districts/downtown_embarcadero/ferry_shuttle.gd")
const SERVICE := "Districts/downtown_embarcadero/Embarcadero/FerryShuttle"
const MARKET := Vector2(-18.12326, 18.12053)
const WATERFRONT := Vector2(22.80361, -83.55583)

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failures += 1


func _run() -> void:
	var world := SF.instantiate()
	world.focus = MARKET
	root.add_child(world)
	var director := Director.new()
	root.add_child(director)
	world.clock.seconds_per_second = 0
	world.clock.set_time(world.clock.Day.SATURDAY, 719)
	var deadline := Time.get_ticks_msec() + 45000
	while not world.has_node(SERVICE) and Time.get_ticks_msec() < deadline:
		await process_frame
	var shuttle := world.get_node_or_null(SERVICE) as Shuttle
	_check(shuttle != null, "Ferry service loads from Market")
	if shuttle:
		_check_lane(director, shuttle)
		await _check_yield(shuttle)
		await _cycle(shuttle)
	director.free()
	world.free()
	await process_frame
	print("Ferry shuttle: %d failures." % failures)
	quit(int(failures > 0))


func _check_lane(director: Director, shuttle: Shuttle) -> void:
	var cars := director.get_children().filter(func(n): return n is Car)
	_check(not cars.is_empty(), "Waterfront fleet loaded")
	if cars.is_empty():
		return
	var route: Curve3D = cars[0].route
	var closest := INF
	for at in route.get_baked_points():
		var p := Vector2(at.x, at.z)
		closest = minf(closest, p.distance_to(shuttle.path.get_closest_point(p)))
	_check(closest > 4, "Rail and vehicle envelopes clear: %.2f m between centerlines" % closest)


func _pedestrian(shuttle: Shuttle, p: Vector2) -> CharacterBody3D:
	var person := CharacterBody3D.new()
	person.collision_layer = 2
	var body := CollisionShape3D.new()
	body.shape = CapsuleShape3D.new()
	person.add_child(body)
	person.position = Vector3(p.x, shuttle.world.ground_height(p) + 1, p.y)
	root.add_child(person)
	return person


func _check_yield(shuttle: Shuttle) -> void:
	var p := Shuttle.point(Shuttle.NORTH + 15)
	var person := _pedestrian(shuttle, p)
	for i in 6 * 60:
		await physics_frame
	var gap := shuttle.xz().distance_to(p)
	_check(shuttle.speed == 0 and gap > 4.7 and gap < 7 and shuttle.dwell == 0,
		"Yield to a person on the rails without treating it as a stop")
	person.free()


func _cycle(shuttle: Shuttle) -> void:
	var expected := [Shuttle.PLAZA, Shuttle.SOUTH, Shuttle.PLAZA, Shuttle.NORTH]
	var held := 0
	var blocker: CharacterBody3D
	var previous := shuttle.position
	for i in 120 * 60:
		await physics_frame
		if shuttle.position.distance_to(previous) > 0.075:
			_check(false, "No jumping between stops")
			return
		if shuttle.dwell > 0:
			if held == 0:
				_check(shuttle.xz().distance_to(Shuttle.point(expected.front())) < 0.05,
					"Arrive at %s, got %s" % [expected.front(), shuttle.xz()])
				if expected.front() == Shuttle.PLAZA:
					_check_crossing(shuttle)
				if expected.size() == 4:
					blocker = _pedestrian(shuttle, Shuttle.point(Shuttle.PLAZA + 5.2))
			held += 1
			_check(shuttle.speed == 0 and previous == shuttle.position, "Remain still throughout dwell")
		elif blocker:
			for tick in 60:
				await physics_frame
			_check(shuttle.speed == 0 and previous == shuttle.position and shuttle.dwell == 0,
				"Stay stopped after dwell expires while a pedestrian blocks departure")
			blocker.free()
		elif held and shuttle.speed > 0:
			_check(held >= 5 * 60 and held < 7 * 60, "Six-second stop, then resume")
			held = 0
			expected.pop_front()
			if expected.is_empty():
				return
			if expected.size() == 3:
				shuttle.world.focus = WATERFRONT
				shuttle.world.clock.set_time(shuttle.world.clock.Day.SATURDAY, 720)
		previous = shuttle.position
	_check(false, "Did not complete a round trip; stops remaining: %s" % [expected])


func _check_crossing(shuttle: Shuttle) -> void:
	var space := shuttle.get_world_3d().direct_space_state
	for side in [-1.0, 0.0, 1.0]:
		var a := Shuttle.point(side, -8)
		var b := Shuttle.point(side, 3)
		var ray := PhysicsRayQueryParameters3D.create(Vector3(a.x, 1, a.y), Vector3(b.x, 1, b.y), 1 | 8)
		# Check fixed obstacles and the stopped car, not passing pedestrians.
		ray.exclude = get_nodes_in_group("npc").map(func(n): return n.get_rid())
		_check(space.intersect_ray(ray).is_empty(), "Market crossing clear during dwell")
