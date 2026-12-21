extends "res://tests/free_roam.gd"
## Walk from Breakwater, take the first EV and follow the waterfront with normal controls.

const Drive := preload("res://scenes/world/crissy_drive.gd")
const SHOWCASE_TICKS := 600

var showcase := false


func _run() -> void:
	showcase = OS.get_cmdline_user_args().has("--showcase")
	if showcase:
		seed(2084)
	economy = root.get_node("Economy")
	economy.save_path = "user://drive_%d.cfg" % OS.get_process_id()
	game = load("res://scenes/free_roam.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	player = game.get_node("Player")
	while not player.controls_enabled:
		await process_frame
	var apron := game.world.get_node("BreakwaterApron") as MeshInstance3D
	_check(_faces_up(apron.mesh), "plaza paving has no folded or collapsed triangles")
	await _ticks(90)
	var car := game.get_node("WestBeach") as RigidBody3D
	await _walk(Vector2(car.position.x, car.position.z + 1.7))
	_tap("enter_exit_vehicle")
	await _ticks(25)
	if _check(car.driver == player and car.get_node("Chase").current, "entered from plaza"):
		await _follow(car)
	game.queue_free()
	await process_frame
	await process_frame
	if FileAccess.file_exists(economy.save_path):
		DirAccess.remove_absolute(economy.save_path)
	quit(int(failed))


func _faces_up(mesh: Mesh) -> bool:
	var faces := mesh.get_faces()
	for i in range(0, faces.size(), 3):
		var a := faces[i]
		# Godot front faces wind clockwise when viewed from above.
		if (faces[i + 2] - a).cross(faces[i + 1] - a).y <= 0:
			return false
	return not faces.is_empty()


func _follow(car: RigidBody3D) -> void:
	var path := Drive.approach(game.world)
	path.add_point(Vector2(-6510, -1296), Vector2(0, -5), Vector2.ZERO, 0)
	path.add_point(Vector2(-6520, -1306), Vector2.ZERO, Vector2(5, 0), 0)
	path.add_point(Vector2(-6555, -1306), Vector2.ZERO, Vector2.ZERO, 0)
	var traffic: Node = game.world.get_node("StreetTraffic")
	var walkers: Node = game.world.get_node("FootTraffic")
	var camera := car.get_node("Chase") as Camera3D
	var exits: Array = traffic.exits.get(Drive.MARINA, [])
	var park := exits.filter(func(lane): return traffic.park_lanes.has(lane))
	_check(exits.size() > 1 and park.size() == 1 and park[0][-1].x < Drive.MARINA.x,
			"only the westbound park lane uses park spacing at Marina")
	var seen := 0
	var plaza := 0
	var distance := 0.0
	var marina := OS.get_cmdline_user_args().has("--marina")
	var goal := path.get_baked_length() - 10 if marina else 265.0
	var drive_ticks := 26500 if marina else 3300
	var first_frame := Engine.get_process_frames()
	for tick in range(SHOWCASE_TICKS if showcase else drive_ticks):
		var pos := Vector2(car.position.x, car.position.z)
		distance = path.get_closest_offset(pos)
		var speed := car.linear_velocity.length()
		var ahead := path.sample_baked_with_rotation(distance + 6 + speed * 0.35)
		var aim := ahead.origin - ahead.x.orthogonal() * 1.85
		var heading := -Vector2(car.basis.z.x, car.basis.z.z)
		var angle := heading.angle_to(aim - pos)
		var steering := clampf(angle * (1.85 + speed * 0.07) + car.angular_velocity.y * 0.42, -1, 1)
		var target := 6.5 if distance < 85 else 10.5
		# Yield at the T, then leave room for drivers merging into our lane.
		for other in traffic.cars:
			var relative: Vector2 = other.xz() - pos
			if distance > 52 and distance < 73 and other.junction == Drive.SE \
					and other.xz().x < Drive.SE.x and other.xz().distance_to(Drive.SE) < 16:
				target = minf(target, maxf(0, 68 - distance))
			var along := heading.dot(relative)
			if along > 0 and absf(heading.cross(relative)) < 2.6:
				target = minf(target, maxf(0, along - 7))
		_input("vehicle_steer_right", steering)
		_input("vehicle_steer_left", -steering)
		_input("vehicle_accelerate", clampf(target - speed, 0, 1))
		_input("vehicle_brake", 1 if speed > target + 0.7 else 0)
		if tick % 15 == 0 and speed > 2:
			var moving: Array = traffic.cars.filter(func(other): return other.speed > 1 and _visible(camera, other))
			var walking := walkers.get_children().filter(func(p): return not p.portal and p.velocity.length() > 0.5 and _visible(camera, p))
			if moving.size() and walking.size():
				seen += 1
				if distance < 80:
					plaza += 1
		if tick % 300 == 0:
			print("Drive ", tick, " ", pos, " ", distance, "m ", speed, "m/s, ", traffic.cars.size(), " cars, ", walkers.get_child_count(), " walkers; seen ", seen)
		if distance > goal:
			break
		await physics_frame
	for action in ["vehicle_accelerate", "vehicle_brake", "vehicle_steer_left", "vehicle_steer_right"]:
		Input.action_release(action)
	if showcase:
		var frames := Engine.get_process_frames() - first_frame
		_check(frames == SHOWCASE_TICKS, "one 60 FPS showcase frame per physics tick")
		_check(distance > 50 and seen >= 4, "showcase drive has moving traffic and pedestrians in view")
		if not failed:
			print("SHOWCASE_FRAMES ", first_frame, " ", frames)
		return
	_check(distance > goal, "reached Marina Boulevard" if marina else "followed the park road beyond the plaza")
	_check(plaza >= 4 and seen - plaza >= 4, "moving cars and walkers in view at the plaza and on the park road")


func _visible(camera: Camera3D, actor: Node3D) -> bool:
	var point := actor.global_position + Vector3.UP
	return camera.global_position.distance_to(point) < 55 and camera.is_position_in_frustum(point)


func _input(action: String, strength: float) -> void:
	if strength > 0:
		Input.action_press(action, strength)
	else:
		Input.action_release(action)
