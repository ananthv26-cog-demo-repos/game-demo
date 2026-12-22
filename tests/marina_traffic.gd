extends SceneTree

const Traffic := preload("res://scripts/core/traffic/street_stream.gd")
const Driver := preload("res://scripts/core/traffic/street_driver.gd")
const FORK := Vector2(-3991.8, -1261.91)
const WEST := Vector2(-4186.2, -1228.47)
const EAST := Vector2(-3768.6, -1299.26)
const DIAGONAL := Vector2(-3831.67, -1160.97)

var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var city := Traffic.World.new()
	city.focus = FORK
	var stream := Traffic.new(city)
	stream.last_focus = FORK
	stream.refresh = INF # Only the three drivers under test.
	root.add_child(stream)
	var lead := _driver(stream, WEST, EAST, 7)
	var follower := _driver(stream, WEST, EAST, 16)
	var opposing := _driver(stream, DIAGONAL, WEST, 24)

	# Hold the lead driver for a pedestrian just beyond the turn. The
	# diagonal approach must wait outside the exit even after handoff.
	var pedestrian := CharacterBody3D.new()
	pedestrian.collision_layer = 2
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.28
	shape.shape = capsule
	pedestrian.add_child(shape)
	var crossing := Vector2(-3975, -1258.2)
	pedestrian.position = Vector3(crossing.x, city.ground_height(crossing) + 1, crossing.y)
	root.add_child(pedestrian)
	var separated := true
	var held := false
	for tick in 1800:
		await physics_frame
		for car in stream.cars:
			if car.test_move(car.global_transform, Vector3.ZERO, null, 0.01, true):
				separated = false
		if tick == 480:
			held = lead.junction == EAST and stream.reservations.get(FORK) == lead \
					and lead.speed == 0 and lead.xz().x < crossing.x \
					and opposing.speed == 0 and follower.speed == 0
			pedestrian.free()
	_check(held, "queue waits for the pedestrian in the junction exit")
	_check(separated, "no vehicle or pedestrian overlaps")
	_check(lead.xz().x > -3950 and follower.xz().x > -3950 and opposing.xz().x < -4010,
			"both directions and the follower clear Marina Boulevard")
	_check(not stream.reservations.has(FORK), "junction released")
	await _test_player_approach(stream)
	stream.free()
	city.free()
	print("Marina traffic: ", "failed" if failed else "passed")
	quit(int(failed))


func _test_player_approach(stream: Traffic) -> void:
	var diagonal := _driver(stream, DIAGONAL, WEST, 19)
	var turning := _driver(stream, EAST, DIAGONAL, 9)
	var player := Node.new()
	root.add_child(player)
	player.add_to_group(&"player")
	var ev := RigidBody3D.new()
	ev.gravity_scale = 0
	root.add_child(ev)
	player.set_meta(&"active_vehicle", ev)
	var bend := Vector2(-4002.63, -1253.01)
	var heading := bend.direction_to(FORK)
	var lane := bend - heading.orthogonal() * Traffic.LANE_OFFSET
	ev.position = Vector3(lane.x, 0, lane.y)
	ev.linear_velocity = Vector3(heading.x, 0, heading.y) * 10
	_check(stream._player_crossing(diagonal), "player entering the fork on the west bend")
	ev.position = Vector3(-4012, 0, -1249.5)
	ev.linear_velocity = Vector3(10.4, 0, -1.7)
	for tick in 120:
		await physics_frame
	_check(not stream.reservations.has(FORK) and diagonal.speed == 0,
			"diagonal waits for the approaching player")
	_check(turning.speed == 0 and turning.distance <= turning.yield_at + 0.01,
			"east turn cannot bypass the diagonal's yield to the player")
	for tick in 240:
		await physics_frame
	_check(diagonal.distance > diagonal.yield_at, "diagonal proceeds after the player passes")
	for tick in 600:
		await physics_frame
	_check(turning.junction == DIAGONAL, "east turn clears after the player passes")
	ev.free()
	player.free()


func _driver(stream: Traffic, from: Vector2, to: Vector2, gap: float) -> Driver:
	var car := Driver.new()
	var routes := stream.exits[FORK]
	stream.exits[FORK] = routes.filter(func(link): return link[-1] == to)
	var lanes := stream.exits[from].filter(func(link): return link[-1] == FORK)
	stream._route(car, lanes.front(), 0)
	stream.exits[FORK] = routes
	car.distance = car.stop_line - gap
	car.cruise = 10
	car.setup(1, Color.WHITE)
	stream.add_child(car)
	car.place(stream.world)
	stream.cars.append(car)
	return car


func _check(ok: bool, label: String) -> void:
	if not ok:
		failed = true
		push_error(label)
