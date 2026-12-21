extends SceneTree

const Player := preload("res://scenes/player/player.gd")
var player: Player
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _solid(at: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = at
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.add_child(shape)
	current_scene.add_child(body)
	return body


func _inspection() -> void:
	var street: Node = load("res://scenes/test/lookdev_sf_dusk.tscn").instantiate()
	root.add_child(street)
	current_scene = street
	street.get_node("LookdevCamera").process_mode = Node.PROCESS_MODE_DISABLED
	street.get_node("LookdevHUD").hide()
	street.get_node("LookdevCamera").apply_environment_preset("sf_golden_optimism")
	# West sidewalk and the loft beside the fire escape. Only this frontage is solid.
	var grade: float = street.GRADE
	var ground := _solid(Vector3(-9.3, -14 * grade - 0.07, -14), Vector3(3.6, 0.5, 32))
	ground.rotation.x = -atan(grade)
	var base := -11 * grade + 0.15
	_solid(Vector3(-16.85, base + 7.93, -11), Vector3(12.54, 19.86, 9))
	_solid(Vector3(-11.02, base + 18.0, -11), Vector3(0.88, 0.28, 9))
	for side in [-1, 1]:
		_solid(Vector3(-17.12, base + 18.055, -11 + side * 4.36), Vector3(12, 0.39, 0.22))
	_solid(Vector3(-17.12, base + 18.33, -9), Vector3(1.63, 1.03, 1.82))
	_solid(Vector3(-19.12, base + 18.33, -12.25), Vector3(1.63, 1.03, 1.82))
	player.position = Vector3(-9.15, -14 * grade + 0.25, -14.15)
	player.rotation.y = PI / 2
	var counter := Marker3D.new()
	counter.position = player.position
	counter.add_to_group("shop_counter")
	counter.set_meta("shop_type", "gear")
	counter.set_meta("shop_name", "Hyde Outfitters")
	street.add_child(counter)
	street.add_child(player)
	player.camera.make_current()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	physics_frame.connect(func():
		if player.position.y < counter.position.y - 4:
			player.position = counter.position
			player.velocity = Vector3.ZERO
			player.rotation.y = PI / 2
			player.camera.yaw = player.rotation.y
	)


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _check(ok: bool, label: String) -> void:
	if not ok:
		push_error("%s at %s, velocity %s" % [label, player.position, player.velocity])
		failures += 1


func _run() -> void:
	var economy := root.get_node("Economy")
	economy.save_path = "user://grip_test_%d.cfg" % OS.get_process_id()
	player = preload("res://scenes/player/player.tscn").instantiate()
	if "--play" in OS.get_cmdline_user_args():
		_inspection()
		return
	create_timer(30).timeout.connect(func(): quit(1))
	var world := Node3D.new()
	root.add_child(world)
	current_scene = world
	_solid(Vector3.DOWN, Vector3(30, 2, 30))
	var wall := _solid(Vector3(0, 4, -3), Vector3(6, 8, 6))
	player.position = Vector3(0, 0.02, 1.2)
	current_scene.add_child(player)
	await _frames(6)
	var bag = economy.bag
	_check(not bag.use_item("climbing-suit", player), "unowned gear")
	Input.action_press("move_forward")
	Input.action_press("jump")
	await _frames(65)
	_check(not player.is_climbing() and player.is_on_floor(), "streetwear only jumps")
	_check(bag.acquire("climbing-suit", "gear", false), "buy suit")
	await _frames(10)
	_check(not player.is_climbing(), "ownership alone is not grip")
	_check(bag.use_item("climbing-suit", player), "equip suit")
	await _frames(65)
	_check(player.is_climbing() and player.position.y > 2, "ascend")
	var skeleton: Skeleton3D = player.rig.skeleton
	for side in ["Left", "Right"]:
		var hand := skeleton.find_bone("mixamorig_" + side + "Hand")
		var palm := skeleton.global_transform * skeleton.get_bone_global_pose(hand).origin
		_check(absf(palm.z) < 0.09 and palm.y > player.position.y + 1.1, "hand near facade")
	Input.action_release("move_forward")
	var height := player.position.y
	await _frames(20)
	_check(is_equal_approx(player.position.y, height), "hang without sliding")
	Input.action_press("move_right")
	await _frames(20)
	Input.action_release("move_right")
	_check(player.position.x > 0.6 and player.is_climbing(), "traverse")
	Input.action_press("move_back")
	await _frames(20)
	Input.action_release("move_back")
	_check(player.position.y < height - 0.6, "descend")
	_check(bag.use_item("casual", player), "change on wall")
	await _frames(40)
	_check(not player.is_climbing() and player.is_on_floor(), "loss of permission drops grip")
	bag.use_item("climbing-suit", player)
	Input.action_press("move_forward")
	await _frames(42)
	Input.action_release("jump")
	await _frames(40)
	_check(not player.is_climbing() and player.is_on_floor(), "release to fall")
	var ledge := _solid(Vector3(0, 4.25, 0.75), Vector3(6, 0.5, 1.5))
	Input.action_press("jump")
	await _frames(90)
	_check(player.position.y > 2 and player.position.y < 2.2, "ceiling blocks capsule")
	ledge.free()
	skeleton = player.rig.skeleton
	var pressed_down := false
	for i in 195:
		await physics_frame
		if player.is_climbing() and player.position.y >= 8:
			var wrist := skeleton.find_bone("mixamorig_LeftHand")
			var position := skeleton.global_transform * skeleton.get_bone_global_pose(wrist).origin
			pressed_down = pressed_down or position.y < player.position.y + 0.6
	_check(pressed_down, "lower hands and tuck onto roof")
	_check(player.is_on_floor() and not player.is_climbing() and player.position.z < -0.5
		and absf(player.position.y - 8) < 0.05, "crest onto roof")
	player.position = Vector3(0, 0.1, 0.45)
	wall.collision_layer = 4
	await _frames(30)
	_check(not player.is_climbing(), "vehicle layer cannot grant grip")
	wall.collision_layer = 1
	await _frames(35)
	_check(player.is_climbing(), "regrip")
	player.set_controls_enabled(false)
	_check(not player.is_climbing(), "possession clears grip")
	player.set_controls_enabled(true)
	await _frames(3)
	wall.free()
	await _frames(2)
	_check(not player.is_climbing() and player.velocity.y < 0, "unloaded wall")
	Input.action_release("jump")
	Input.action_release("move_forward")
	current_scene.free()
	print("Wall grip: %d failures" % failures)
	quit(int(failures != 0))
