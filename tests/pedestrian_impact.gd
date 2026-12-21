extends SceneTree

enum Obstacle { WALL, POST, SIDE_WALL }

const EV := preload("res://scenes/vehicles/hover_car.tscn")
const Walker := preload("res://scripts/npc/pedestrian.gd")
const Cast := preload("res://scripts/npc/crowd.gd")
const City := preload("res://scenes/world/city_data.gd")
const Terrain := preload("res://scenes/world/terrain.gd")
const Wanted := preload("res://scripts/core/wanted/wanted.gd")
const START := Vector2(-2188.583, -795.5576)
const NORTH := Vector2(-0.164, -0.98646)
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var data := City.new()
	var road := Terrain.new()
	root.add_child(road)
	road.stream(data, START)
	var wanted := Wanted.new()
	root.add_child(wanted)
	var driver := CharacterBody3D.new()
	root.add_child(driver)
	var car := EV.instantiate()
	var forward := Vector3(NORTH.x, 0, NORTH.y).normalized()
	car.position = Vector3(START.x, data.height_at(START) + 0.05, START.y)
	car.basis = Basis.looking_at(forward)
	root.add_child(car)
	var origin: Vector3 = car.position
	var across := Vector3(-NORTH.y, 0, NORTH.x)
	var center := origin + forward * 16.6
	var person := _walker(data, center - across * 2.5, across)
	person.name = "Quinn"
	person.pace = 1.25
	var witness := _walker(data, center - across * 5.5, across)
	witness.pace = 0.0
	car.driver = driver
	car.freeze = false
	Input.action_press("vehicle_accelerate")
	var reacted := false
	for tick in 240:
		await physics_frame
		reacted = reacted or person.state == Walker.State.FLEE
		if tick == 100:
			_check(person.state == Walker.State.ROUTINE, "no premature impact")
	print("Hyde after 4s: ", car.linear_velocity.dot(forward), " m/s, ",
			forward.dot(car.position - origin), " m forward, brake=", car.brake)
	_check(car.throttle == 1 and not car.brake, "full throttle with brakes released")
	_check(forward.dot(car.position - origin) > 38, "EV clears the Hyde crossing")
	_check(car.linear_velocity.dot(forward) > 15, "accelerates after pedestrian contact")
	_check(reacted and person.memory.has(driver.get_instance_id()), "pedestrian reacts and remembers")
	_check(wanted.level == 1, "one witnessed assault, not one per overlap tick")
	_check(person.collision_layer == 8 and car.collision_mask == 15, "collision layers preserved")
	_check(car.get_collision_exceptions().is_empty(), "no lingering pair exceptions")
	Input.action_release("vehicle_accelerate")
	car.driver = null
	car.free()
	person.free()
	witness.free()
	await _reverse(data, driver, wanted, origin, forward, across)
	await _barrier(data, driver, origin, forward, across, 2.77, 0.0)
	await _barrier(data, driver, origin, forward, across, 2.705, 2.0)
	await _barrier(data, driver, origin, forward, across, 2.77, 2.0, Obstacle.POST)
	await _barrier(data, driver, origin, forward, across, 1.16, 2.0, Obstacle.SIDE_WALL)
	# Let the last vehicle audio mix finish, as in vehicle_test.gd.
	OS.delay_msec(120)
	await process_frame
	print("Pedestrian impact: ", "failed" if failed else "passed")
	quit(int(failed))


func _reverse(data: City, driver: CharacterBody3D, wanted: Wanted,
		origin: Vector3, forward: Vector3, across: Vector3) -> void:
	var car := EV.instantiate()
	car.position = origin
	car.basis = Basis.looking_at(forward)
	root.add_child(car)
	var person := _walker(data, origin - forward * 2.6, across)
	person.pace = 0.0
	for tick in 10:
		await physics_frame
	_check(person.state == Walker.State.ROUTINE, "parked car does not shove pedestrians")
	car.driver = driver
	car.freeze = false
	Input.action_press("vehicle_brake")
	for tick in 60:
		await physics_frame
		if person.state == Walker.State.FLEE:
			break
	_check(person.state == Walker.State.FLEE and person.memory.is_empty(),
			"low-speed reverse contact prompts evasion, not assault")
	_check(wanted.level == 1, "no additional heat for a nudge")
	person.free()
	await physics_frame
	await physics_frame
	_check(car.get_collision_exceptions().is_empty(), "unloading a walker clears the exception")
	Input.action_release("vehicle_brake")
	car.driver = null
	car.free()


func _barrier(data: City, driver: CharacterBody3D, origin: Vector3,
		forward: Vector3, across: Vector3, distance: float, yaw: float,
		obstacle := Obstacle.WALL) -> void:
	var car := EV.instantiate()
	car.position = origin
	car.basis = Basis.looking_at(forward)
	root.add_child(car)
	var wall := StaticBody3D.new()
	wall.position = origin + forward * distance
	wall.basis = car.basis
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(5, 4, 0.1)
	if obstacle == Obstacle.POST:
		# With yaw the right corner clears the post, unlike a straight sweep.
		wall.position += across * 1.09
		box.size.x = 0.1
	elif obstacle == Obstacle.SIDE_WALL:
		wall.position = origin + across * distance
		box.size = Vector3(0.1, 4, 9)
	shape.shape = box
	wall.add_child(shape)
	root.add_child(wall)
	var person := _walker(data, origin + forward * 3.18, across)
	person.pace = 0.0
	await physics_frame
	car.driver = driver
	car.freeze = false
	car.linear_velocity = forward * 24
	if obstacle == Obstacle.SIDE_WALL:
		car.linear_velocity -= across * 0.3
	car.angular_velocity = Vector3.UP * yaw
	for tick in 5:
		await physics_frame
	if obstacle != Obstacle.WALL:
		_check(car.linear_velocity.dot(forward) > 15 and person.state == Walker.State.FLEE,
				"turning clear of an obstacle still resolves pedestrian contact")
	else:
		_check(car.linear_velocity.dot(forward) < 1, "solid barrier stops EV")
		_check(person.state == Walker.State.ROUTINE and person.memory.is_empty(),
				"no shove or assault through a solid barrier")
	car.driver = null
	car.free()
	person.free()
	wall.free()


func _walker(data: City, pos: Vector3, across: Vector3) -> Walker:
	var person := Walker.new()
	person.configure(Cast.STREET[0])
	var at := Vector2(pos.x, pos.z)
	person.position = Vector3(pos.x, data.height_at(at) + 0.05, pos.z)
	person.basis = Basis.looking_at(across)
	person.path = PackedVector2Array([at, at + Vector2(across.x, across.z) * 9])
	root.add_child(person)
	person._pause = 0
	return person


func _check(ok: bool, label: String) -> void:
	if not ok:
		push_error(label)
		failed = true
