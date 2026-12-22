extends SceneTree

const PassBy := preload("res://scripts/audio/pass_by.gd")
const Traffic := preload("res://scripts/core/traffic/street_stream.gd")
const Driver := preload("res://scripts/core/traffic/street_driver.gd")
const FORK := Vector2(-3991.8, -1261.91)
const WEST := Vector2(-4186.2, -1228.47)
const EAST := Vector2(-3768.6, -1299.26)
const DIAGONAL := Vector2(-3831.67, -1160.97)
const CHISPA := Vector2(-2086.86, 2390.57)

var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _test_pass_by()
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
	var crossing := Vector2(-3975, -1258.2)
	var pedestrian := _pedestrian(city, crossing)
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
	await _test_chispa(city)
	city.free()
	print("Marina and Chispa traffic: ", "failed" if failed else "passed")
	quit(int(failed))


func _test_pass_by() -> void:
	var camera := Camera3D.new()
	root.add_child(camera)
	var environment := Environment.new()
	root.world_3d.environment = environment
	var bus_slot := AudioServer.get_bus_effect_count(0)
	AudioServer.add_bus_effect(0, AudioEffectRecord.new())
	var clips := []
	for kind in 3:
		var car := Driver.new()
		car.setup(kind, Color.WHITE)
		root.add_child(car)
		var roll := car.get_node("Motor") as PassBy
		_check(roll.stream.loop and not clips.has(roll.stream), "distinct continuous rolling sounds")
		clips.append(roll.stream)
		camera.position = Vector3(4, 1.6, 0)
		environment.set_meta(EnvironmentPresets.ROAD_WETNESS, 0.0)
		car.speed = 4.0
		await physics_frame
		await physics_frame
		_check(roll.playing and roll.volume_db < -14, "quiet low-speed rolling")
		if kind == 2:
			_check(not roll.wake, "no tire rush on rails")
		else:
			var slow := roll.volume_linear
			car.speed = 15
			await physics_frame
			_check(roll.volume_linear > slow and roll.volume_db < -13, "bridge speed stays below cap")
			var dry := roll.wake.volume_linear
			environment.set_meta(EnvironmentPresets.ROAD_WETNESS, 1.0)
			await physics_frame
			_check(roll.wake.playing and roll.wake.volume_linear > dry, "wet road raises rear hiss")
			camera.position.x = 24
			await physics_frame
			_check(roll.playing and not roll.wake.playing, "only low layer carries")
		car.speed = 0
		await physics_frame
		_check(not roll.playing and (not roll.wake or not roll.wake.playing), "queue or dwell is silent")
		car.free()
	AudioServer.remove_bus_effect(0, bus_slot)
	root.world_3d.environment = null
	camera.free()


func _pedestrian(city: Traffic.World, crossing: Vector2) -> CharacterBody3D:
	var pedestrian := CharacterBody3D.new()
	pedestrian.collision_layer = 2
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.28
	shape.shape = capsule
	pedestrian.add_child(shape)
	pedestrian.position = Vector3(crossing.x, city.ground_height(crossing) + 1, crossing.y)
	root.add_child(pedestrian)
	return pedestrian


func _test_chispa(city: Traffic.World) -> void:
	city.focus = CHISPA
	var stream := Traffic.new(city)
	stream.last_focus = CHISPA
	stream.refresh = INF
	root.add_child(stream)
	var west := Vector2(-2179.5, 2297.98)
	var north := Vector2(-2144.44, 2158.63)
	var east := Vector2(-2035.37, 2343.54)
	var lead := _driver(stream, Vector2(-2062.85, 2482.65), west, 7, CHISPA)
	var waiting := _driver(stream, north, east, 34, CHISPA)
	var follower := _driver(stream, north, east, 43, CHISPA)
	var exit := CHISPA.direction_to(Vector2(-2107.85, 2372.23))
	var crossing := CHISPA + exit * 14 - exit.orthogonal() * Traffic.LANE_OFFSET
	var pedestrian := _pedestrian(city, crossing)
	var separated := true
	var drained := false
	for tick in 1800:
		await physics_frame
		for car in stream.cars:
			if car.test_move(car.global_transform, Vector3.ZERO, null, 0.01, true):
				separated = false
		if tick == 480:
			_check(lead.junction == west and lead.speed == 0 and lead.xz().distance_to(crossing) < 5
					and stream.reservations.get(CHISPA) == lead and waiting.speed == 0
					and follower.speed == 0, "Chispa exit and queue wait for the pedestrian")
			pedestrian.free()
		if waiting.junction == east and follower.junction == east:
			drained = true
			break
	_check(separated, "no contact on the curved fork")
	_check(drained and lead.xz().distance_to(CHISPA) > 40 and not stream.reservations.has(CHISPA),
			"both approaches and follower drain after the pedestrian clears Chispa")
	stream.free()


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
	_check(turning.junction == DIAGONAL or (stream.reservations.get(FORK) == turning
			and turning.distance > turning.stop_line and turning.speed > 0),
			"east turn follows the diagonal into the junction")
	# The shaped approach can still be rounding the bend at 4 m/s.
	for tick in 120:
		if turning.junction == DIAGONAL:
			break
		await physics_frame
	_check(turning.junction == DIAGONAL, "east turn clears after the player passes")
	ev.free()
	player.free()


func _driver(stream: Traffic, from: Vector2, to: Vector2, gap: float, junction := FORK) -> Driver:
	var car := Driver.new()
	var routes := stream.exits[junction]
	stream.exits[junction] = routes.filter(func(link): return link[-1] == to)
	var lanes := stream.exits[from].filter(func(link): return link[-1] == junction)
	stream._route(car, lanes.front(), 0)
	stream.exits[junction] = routes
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
