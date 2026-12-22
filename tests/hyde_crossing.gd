extends SceneTree
## The same streamed Hyde & Lombard crossing, first yielding then holding W.

const SF := preload("res://scenes/world/sf_world.tscn")
const EV := preload("res://scenes/vehicles/hover_car.tscn")
const Player := preload("res://scenes/player/player.tscn")
const Walker := preload("res://scripts/npc/pedestrian.gd")
const Driver := preload("res://scripts/core/traffic/street_driver.gd")
const Traffic := preload("res://scripts/core/traffic/street_stream.gd")
const JUNCTION := Vector2(-2194.49, -819.92)
const NORTH := Vector2(-0.163578, -0.98653)
const EAST := Vector2(0.98653, -0.163578)
const START := JUNCTION - NORTH * 25 + EAST * 1.85
const IMPACT_TRAFFIC_SEED := 2096
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _replay(false)
	await _replay(true)
	OS.delay_msec(120)
	await process_frame
	print("Hyde crossing: ", "failed" if failed else "passed")
	quit(int(failed))


func _replay(drive: bool) -> void:
	seed(2084)
	var city := SF.instantiate()
	city.focus = START
	root.add_child(city)
	var traffic: Traffic = city.get_node("StreetTraffic")
	# The default stream has already stopped for the walker at impact.
	# Keep it for the yield replay; use a later arrival for the drive.
	if drive:
		traffic.rng.seed = IMPACT_TRAFFIC_SEED
	for tick in 4:
		await physics_frame
	var car := EV.instantiate()
	car.owned = true
	car.position = Vector3(START.x, city.ground_height(START) + 0.06, START.y)
	var grade: float = (city.ground_height(START + NORTH) - city.ground_height(START - NORTH)) * 0.5
	car.basis = Basis.looking_at(Vector3(NORTH.x, grade, NORTH.y))
	car.max_contacts_reported = 16
	car.contact_monitor = true
	root.add_child(car)
	var player := Player.instantiate()
	player.position = car.position - car.basis.x * 1.8 + Vector3.UP * 0.2
	root.add_child(player)
	for tick in 8:
		await physics_frame
	car._enter(player)
	var walker := await _crossing(city.get_node("FootTraffic"))
	_check(is_instance_valid(walker), "pedestrian steps into the south crosswalk")
	if is_instance_valid(walker):
		if drive:
			await _drive(car, walker, traffic)
		else:
			await _yield(car, walker, traffic)
	car.free()
	player.free()
	city.free()
	await process_frame


func _crossing(foot: Node) -> Walker:
	# Match the playtest by pedestrian progress, not loading time or actor name.
	for tick in 1200:
		await physics_frame
		for person: Walker in foot.get_children():
			if person.path.size() != 4:
				continue
			var at := _local(person)
			if absf(at.y + 8.6) < 0.5 and at.x > 3.4 and at.x <= 3.47 and person.waypoint == 2:
				return person
	return null


func _drive(car, walker: Walker, traffic: Traffic) -> void:
	Input.action_press("vehicle_accelerate")
	var contact := false
	var moving_traffic := false
	var brake_ticks := 0
	var traffic_hit := false
	for tick in 240:
		await physics_frame
		if car.brake or car.throttle != 1.0:
			brake_ticks += 1
		for other in car.get_colliding_bodies():
			traffic_hit = traffic_hit or other is Driver
		if not contact and walker.state == Walker.State.FLEE and walker.memory.has(car.driver.get_instance_id()):
			contact = true
			for other in traffic.cars:
				var at := _local(other)
				if at.x < 0 and at.x > -4 and absf(at.y) < 15 and other.speed > 1 and _southbound(other):
					moving_traffic = true
			print("Hyde impact: tick ", tick, ", ", car.linear_velocity.length() * 3.6, " km/h")
	Input.action_release("vehicle_accelerate")
	var speed: float = car.linear_velocity.dot(-car.basis.z)
	print("Hyde at 4 s: ", speed * 3.6, " km/h, north of junction: ", _local(car).y,
			" m, brake or throttle gaps: ", brake_ticks)
	_check(contact and moving_traffic, "real pedestrian impact with moving oncoming traffic")
	_check(not traffic_hit and car.get_collision_exceptions().is_empty(), "clears traffic and releases walker")
	_check(brake_ticks == 0 and speed > 15 and _local(car).y > 10, "held W clears Hyde without braking")


func _yield(car, walker: Walker, traffic: Traffic) -> void:
	var yielding: Driver
	var passed := false
	for tick in 620:
		await physics_frame
		if not is_instance_valid(yielding):
			for other in traffic.cars:
				var at := _local(other)
				if at.y > -8 and at.y < -3 and _southbound(other) and other.speed < 0.3 \
						and absf(at.x - _local(walker).x) < 1:
					yielding = other
					break
		elif _local(yielding).y < -12 and yielding.speed > 1:
			passed = true
		if not car.get_colliding_bodies().is_empty():
			_check(false, "no contact while waiting")
			break
	print("Hyde yield: traffic resumed=", passed, ", pedestrian east offset=", _local(walker).x, " m")
	_check(passed, "oncoming traffic stops for the walker and resumes")
	_check(_local(walker).x < -6 and walker.state == Walker.State.ROUTINE and walker.memory.is_empty(),
			"pedestrian reaches opposite curb unhurt")
	_check(_local(car).y < -24 and car.brake, "EV stays stopped")


func _southbound(other: Driver) -> bool:
	return Vector2(other.basis.z.x, other.basis.z.z).dot(NORTH) > 0.9


func _local(body: Node3D) -> Vector2:
	var p := Vector2(body.position.x, body.position.z) - JUNCTION
	return Vector2(p.dot(EAST), p.dot(NORTH))


func _check(ok: bool, label: String) -> void:
	if not ok:
		failed = true
		push_error("FAIL: " + label)
