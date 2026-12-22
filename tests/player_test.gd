extends SceneTree

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _check(condition: bool, label: String) -> void:
	if not condition:
		push_error(label)
		failures += 1


func _run() -> void:
	create_timer(50).timeout.connect(func(): quit(1))
	var bay := preload("res://scenes/player/bay_test.tscn").instantiate()
	root.add_child(bay)
	current_scene = bay
	var player := bay.get_node("Player")
	var camera := player.get_node("Camera") as Camera3D
	var lab := root.get_node("TuningLab")
	await _frames(20)
	_check(player.rig.skeleton != null and player.rig.skeleton.get_bone_count() >= 28
		and player.rig.get_child(0).scene_file_path.ends_with("protagonist_casual.glb"), "streetwear rig")
	_check(player.is_on_floor() and not player.is_swimming(), "dry start")
	camera.apply_camera_tuning({"preset": "shoulder", "pitch": 12.0})
	await _frames(20)
	_check(absf(camera.global_rotation_degrees.x - 12.0) < 0.1, "unobstructed shoulder view looks up")
	camera.apply_camera_tuning({"preset": "follow"})
	var contacts: Node3D = player._contacts
	_check(contacts.is_visible_in_tree() and contacts.get_child_count() == 2, "grounded shoe contacts")
	for outfit in ["climbing-suit", "casual"]:
		_check(player.set_outfit(outfit), "equip " + outfit)
		await _frames(2)
		_check(contacts.get_child_count() == 2 and contacts._skeleton == player.rig.skeleton,
			"outfit rebinds the same pair of contacts")
	var skeleton: Skeleton3D = player.rig.skeleton
	if skeleton:
		var nose := skeleton.get_bone_global_pose(skeleton.find_bone("headfront")).origin
		var head := skeleton.get_bone_global_pose(skeleton.find_bone("mixamorig_Head")).origin
		_check((skeleton.global_basis * (nose - head)).dot(-player.global_basis.z) > 0, "rig faces forward")
	_check(player._footfalls._voices.is_empty(), "idle and outfit changes stay silent")
	await _check_walk(player)
	_check(player._footfalls._voices.size() == 2, "walking reuses two spatial foot sources")
	_check(camera.current and camera.global_position.z > player.position.z + 3, "Phantom follow")
	_check(player.is_physics_interpolated() and not camera.is_physics_interpolated(), "Only the player is smoothed between ticks")
	var opponent := CharacterBody3D.new()
	bay.add_child(opponent)
	opponent.global_position = player.global_position + Vector3.FORWARD
	var heading: float = camera.yaw
	camera.frame_opponent(opponent, 75)
	await _frames(20)
	_check(absf(angle_difference(heading, camera.yaw)) > 0.5, "melee side angle")
	Input.action_press("camera_look_back")
	await _frames(10)
	Input.action_release("camera_look_back")
	await _frames(100)
	_check(absf(angle_difference(heading, camera.yaw)) < 0.01, "rear view preserves orbit recovery")
	opponent.free()
	var physics_rate := Engine.physics_ticks_per_second
	for rate in [120, 30]:
		Engine.physics_ticks_per_second = rate
		await _check_blur(camera, lab)
	Engine.physics_ticks_per_second = physics_rate
	_check(lab.get_state().environment.preset == "sf_golden_optimism", "shoreline lighting state")
	lab.apply_tuning({"environment": {"preset": "sf_dusk_rain"}})
	var sun := bay.get_node("Sun") as DirectionalLight3D
	_check(sun.light_color.b > sun.light_color.r, "dusk changes shoreline sun")
	Input.action_press("jump")
	await _frames(12)
	Input.action_release("jump")
	_check(player.position.y > -0.4, "jump")
	_check(not contacts.visible, "no shoe contacts in flight")
	await _frames(50)
	Input.action_press("crouch")
	await _frames(8)
	_check(player.capsule.shape.height < 1.3, "crouch")
	Input.action_release("crouch")
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await _frames(42)
	_check(player.velocity.z < -6 and camera.fov > 63, "sprint widens lens")
	await _frames(80)
	Input.action_release("sprint")
	Input.action_release("move_forward")
	await _frames(50)
	_check(player.is_swimming() and absf(player.position.y + 3.34) < 0.04, "buoyancy on ramp entry")
	_check(not contacts.visible, "no shoe contacts while swimming")
	var start: Vector3 = player.position
	_check(lab.apply_tuning({"camera": {"preset": "shoulder", "pitch": -15, "yaw": 180,
		"distance": 3, "fov": 58, "shake": 0.8, "motion_blur": 0.4}}), "tune orbit")
	_check(not lab.apply_tuning({"camera": {"pitch": 90}}), "reject invalid pitch")
	await _frames(45)
	_check(camera.global_position.z < start.z - 2 and absf(camera.fov - 58) < 0.1, "live camera orbit")
	_check(camera.motion_blur == 0.4 and camera.shake == 0.8 and camera.trauma == 0, "tuned effects settle")
	Input.action_press("move_forward")
	await _frames(35)
	_check(player.position.z > start.z + 0.7, "camera-relative swimming")
	await _frames(160)
	Input.action_release("move_forward")
	await _frames(20)
	_check(not player.is_swimming() and player.is_on_floor(), "exit via ramp")
	_check(contacts.visible, "contacts return after exiting water")
	player.set_controls_enabled(false)
	_check(not contacts.visible, "no stale contacts during possession")
	start = player.position
	Input.action_press("move_forward")
	await _frames(15)
	_check(player.position == start, "possession locks movement")
	player.position = Vector3(6, -3.34, -13)
	player.set_controls_enabled(true)
	await _frames(60)
	_check(player.is_swimming() and player.is_on_wall(), "dock blocks swimmer")
	Input.action_press("jump")
	await _frames(60)
	Input.action_release("jump")
	Input.action_release("move_forward")
	_check(not player.is_swimming() and player.is_on_floor() and player.position.z > -12, "dock exit")
	bay.free()
	for preset in ["follow", "shoulder", "wide"]:
		await _check_doorway(preset)
	print("Player traversal: %d failures" % failures)
	quit(int(failures != 0))


func _check_doorway(preset: String) -> void:
	var bar := preload("res://scenes/interiors/bar.tscn").instantiate()
	var player := preload("res://scenes/player/player.tscn").instantiate()
	player.position = Vector3(0, 0.02, -1.05)
	bar.add_child(player)
	if preset == "follow":
		var drone := preload("res://scripts/core/traffic/cargo_drone.gd").new(
			Vector3.ZERO, 0.0, Vector3.UP * 10, Vector3.ONE * 10)
		bar.add_child(drone)
		drone.set_physics_process(false)
		drone.position = Vector3(0, 2, 5)
	root.add_child(bar)
	var camera := player.get_node("Camera") as Camera3D
	camera.apply_camera_tuning({"preset": preset})
	await _frames(70)
	if preset == "follow":
		_check(player.cargo.approaching and is_equal_approx(camera.phantom.spring_length, camera.distance),
			"passing cargo does not widen the view in the doorway")
	var closest := INF
	var largest_step := 0.0
	var positions: Array[Vector3] = []
	var lost := 0
	for action in ["move_right", "move_left"]:
		Input.action_press(action)
		for tick in 90:
			await physics_frame
			var head: Vector3 = player.global_position + Vector3.UP * 1.68
			var chest: Vector3 = player.global_position + Vector3.UP * 1.15
			var ahead := chest + Vector3.FORWARD * 3.0
			var ray := PhysicsRayQueryParameters3D.create(camera.global_position, chest, 1)
			ray.hit_from_inside = true
			if not camera.is_position_in_frustum(head) or not camera.is_position_in_frustum(chest) \
					or not camera.is_position_in_frustum(ahead) \
					or not camera.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
				lost += 1
			closest = minf(closest, camera.global_position.distance_to(head))
			# Cover four physics ticks per draw on a busy T4.
			if positions.size() == 4:
				largest_step = maxf(largest_step, camera.global_position.distance_to(positions.pop_front()))
			positions.append(camera.global_position)
		Input.action_release(action)
		if action == "move_right":
			_check(player.position.x > 1.9, "Reached Breakwater planter beside doorway")
	_check(lost == 0 and closest > 1.0, "%s framing: %d lost, %.2f m from head" % [preset, lost, closest])
	_check(largest_step < 0.5, "%s doorway camera step %.2f m" % [preset, largest_step])
	if preset == "follow":
		player.position = Vector3(0.5, 0.02, -1.05)
		camera.pitch = 12.0
		await _frames(70)
		_check(camera.global_rotation_degrees.x > 10.0, "can look up beside an open door")
		camera.pitch = -11.0
		player.position = Vector3(4.5, 0.02, -8.32)
		preload("res://scripts/core/drawn_pose.gd").reset(player)  # as game teleports do
		await _frames(2)
		Input.action_press("camera_look_back")
		await _frames(70)
		Input.action_release("camera_look_back")
		_check(camera.is_position_in_frustum(player.position + Vector3.UP * 1.68)
			and camera.is_position_in_frustum(player.position + Vector3.UP * 1.15),
			"look back in a corner keeps the player in frame")
	bar.free()


func _joint(rig: Skeleton3D, joint: String) -> Vector3:
	return rig.to_global(rig.get_bone_global_pose(rig.find_bone("mixamorig_" + joint)).origin)


func _check_walk(player: CharacterBody3D) -> void:
	var start := player.position
	var grass := preload("res://scenes/world/grass_steps.gd").new()
	player.position.z = 12
	Input.action_press("move_forward")
	await _frames(15)
	for outfit in ["climbing-suit", "casual"]:
		_check(player.set_outfit(outfit), "equip " + outfit)
		var rig: Skeleton3D = player.rig.skeleton
		var from := player.position
		var widest := 0.0
		var forward := [false, false]
		var behind := [false, false]
		var plants := [0, 0]
		var pressed := [false, false]
		var previous := [_joint(rig, "LeftFoot"), _joint(rig, "RightFoot")]
		for tick in Engine.physics_ticks_per_second:
			await physics_frame
			grass.advance(player, 1.0 / Engine.physics_ticks_per_second)
			for slot in 4:
				if grass.steps[slot].w >= 0.99:
					pressed[slot % 2] = true
			for i in 2:
				var side := "Left" if i == 0 else "Right"
				var foot := _joint(rig, side + "Foot")
				var hand := _joint(rig, side + "Hand") - player.position
				widest = maxf(widest, absf(hand.x))
				if hand.z < -0.2 and foot.z > player.position.z + 0.15:
					forward[i] = true
				if hand.z > 0.1 and foot.z < player.position.z - 0.2:
					behind[i] = true
				if foot.y - player.position.y < 0.19 and absf(foot.z - previous[i].z) < 0.005:
					plants[i] += 1
				previous[i] = foot
		_check(from.z - player.position.z > 1.3 and from.z - player.position.z < 1.9, "walking pace")
		_check(widest < 0.36 and not forward.has(false) and not behind.has(false),
			outfit + " wrists stay near the hips and swing opposite the legs")
		_check(mini(plants[0], plants[1]) >= 12, outfit + " both feet plant without skating")
		_check(not pressed.has(false), outfit + " each sole presses the grass")
	var last := grass.steps
	grass.advance(null, 0.25)
	_check(last != grass.steps and grass.steps != Projection.ZERO, "Grass rebounds gradually")
	grass.advance(null, 1.5)
	_check(grass.steps == Projection.ZERO, "Released grass recovers fully")
	player.set_meta(&"active_vehicle", player)
	grass.advance(player, 0.1)
	_check(grass.steps == Projection.ZERO, "Driving doesn't stamp footsteps")
	player.remove_meta(&"active_vehicle")
	await _check_turn(player)
	player.rotation.y = 0
	await _check_stops(player)
	await _check_sprint(player)
	player.position = start
	await _frames(20)


func _check_stops(player: CharacterBody3D) -> void:
	for outfit in ["casual", "climbing-suit"]:
		player.position.z = 12
		_check(player.set_outfit(outfit), "equip " + outfit)
		var rig: Skeleton3D = player.rig.skeleton
		var body := rig.find_children("*", "MeshInstance3D")[0] as MeshInstance3D
		var relax := body.find_blend_shape_by_name("Relax")
		_check(relax >= 0, outfit + " relaxed finger shape")
		if relax < 0:
			continue
		Input.action_press("move_forward")
		await _frames(32)
		var walking := body.get_blend_shape_value(relax)
		_check(walking > 0.5 and walking < 1, outfit + " loose hands in stride")
		Input.action_release("move_forward")
		var last := _joint(rig, "Hips")
		var step := 0.0
		for tick in 24:
			await physics_frame
			var hips := _joint(rig, "Hips")
			step = maxf(step, hips.distance_to(last))
			last = hips
		var feet := [_joint(rig, "LeftFoot"), _joint(rig, "RightFoot")]
		var center: Vector3 = (feet[0] + feet[1]) * 0.5
		_check(step < 0.05 and absf(last.x - center.x) > 0.035, outfit + " settles onto one hip")
		_check(absf(feet[0].z - feet[1].z) > 0.1, outfit + " staggered stance")
		_check(body.get_blend_shape_value(relax) > 0.99, outfit + " fingers open at rest")
		await _frames(45)
		_check(_joint(rig, "LeftFoot").distance_to(feet[0]) < 0.001
			and _joint(rig, "RightFoot").distance_to(feet[1]) < 0.001, outfit + " planted while breathing")
		var walking_mesh := body.mesh
		player.punch()
		await _frames(10)
		_check(body.mesh != walking_mesh and body.mesh.get_aabb().size.x < walking_mesh.get_aabb().size.x
			and _joint(rig, "RightHand").z < player.position.z - 0.35, outfit + " closed punch reaches forward")
		await _frames(13)


func _check_sprint(player: CharacterBody3D) -> void:
	for outfit in ["climbing-suit", "casual"]:
		Input.action_press("move_forward")
		Input.action_press("sprint")
		player.position.z = 12
		_check(player.set_outfit(outfit), "equip " + outfit)
		var grass := preload("res://scenes/world/grass_steps.gd").new()
		for tick in 20:
			await physics_frame
			grass.advance(player, 1.0 / Engine.physics_ticks_per_second)
		var rig: Skeleton3D = player.rig.skeleton
		var body := rig.find_children("*", "MeshInstance3D")[0] as MeshInstance3D
		# The mesh AABB includes the open hand target. Check the grip itself.
		var span := 0.0
		for vertex: Vector3 in body.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			span = maxf(span, absf(vertex.x))
		_check(span < 0.86, outfit + " fingers curl in the imported T-pose")
		var relax := body.find_blend_shape_by_name("Relax")
		_check(relax >= 0 and body.get_blend_shape_value(relax) < 0.4,
			outfit + " hands tighten for the sprint")
		var widest := 0.0
		var lowest := INF
		var drive := [0.0, 0.0]
		var stance := 0.0
		var contacts := 0
		for tick in Engine.physics_ticks_per_second:
			await physics_frame
			var before := grass.steps
			grass.advance(player, 1.0 / Engine.physics_ticks_per_second)
			for slot in 4:
				var old: Vector4 = before[slot]
				var current: Vector4 = grass.steps[slot]
				if current.w > 0 and current.z != old.z:
					_check(old.w == 0, "Sprint never replaces a still-bent footprint")
					contacts += 1
			var hips := _joint(rig, "Hips")
			stance = maxf(stance, _joint(rig, "RightFoot").x - _joint(rig, "LeftFoot").x)
			for i in 2:
				var wrist := _joint(rig, "LeftHand" if i == 0 else "RightHand") - hips
				widest = maxf(widest, absf(wrist.x))
				lowest = minf(lowest, wrist.y)
				drive[i] = maxf(drive[i], wrist.y)
		_check(player.velocity.z < -7 and stance < 0.3, outfit + " narrow sprint stride")
		_check(contacts >= 3, outfit + " sprint leaves successive contacts")
		_check(widest < 0.31 and lowest > 0.06 and minf(drive[0], drive[1]) > 0.3,
			outfit + " sprint wrists drive from waist to chest")
		Input.action_release("sprint")
		Input.action_release("move_forward")
		for tick in 24:
			await physics_frame
			if absf(player.velocity.z) < 0.01:
				break
		var left := _joint(rig, "LeftFoot")
		var right := _joint(rig, "RightFoot")
		await _frames(20)
		var end_left := _joint(rig, "LeftFoot")
		var end_right := _joint(rig, "RightFoot")
		_check(minf(left.distance_to(end_left), right.distance_to(end_right)) < 0.07,
			outfit + " keeps a supporting foot under the body after braking")
		_check(absf(left.z - right.z) < 0.1 or (left.z - right.z) * (end_left.z - end_right.z) > 0,
			outfit + " planted feet do not trade places after sprint")
		# A wall can cut travel to zero in one tick, skipping the walk entirely.
		for stride in 4:
			for tick in 22:
				player.rig.animate(1.0 / 60, 7.5, false, false, true)
			var lead := _joint(rig, "LeftFoot").z - _joint(rig, "RightFoot").z
			player.rig.animate(1.0 / 60, 0, false, false, true)
			var stopped := _joint(rig, "LeftFoot").z - _joint(rig, "RightFoot").z
			_check(absf(lead) < 0.1 or lead * stopped > 0, outfit + " wall stop preserves lead foot")


func _check_turn(player: CharacterBody3D) -> void:
	var rig: Skeleton3D = player.rig.skeleton
	var previous := [_joint(rig, "LeftFoot"), _joint(rig, "RightFoot")]
	var planted := 0
	var clearance := INF
	var lead_height := 0.0
	var anchors := [Vector3.INF, Vector3.INF]
	var slip := 0.0
	var handoff := 0.0
	Input.action_press("move_right")
	for tick in 60:
		if tick == 42:
			Input.action_release("move_forward")
		await physics_frame
		var contact := false
		var gap := 0.0
		for i in 2:
			var side := "Left" if i == 0 else "Right"
			var foot := _joint(rig, side + "Foot")
			var local := player.to_local(foot)
			gap += local.x * (-1 if i == 0 else 1)
			var step := wrapf(player.rig._phase / TAU - (0.25 if i == 0 else -0.25), 0, 1)
			if step < 0.02 or (step >= 0.5 and step < 0.52):
				handoff = maxf(handoff, foot.distance_to(previous[i]))
			if step < 0.12 or step > 0.36:
				anchors[i] = Vector3.INF
			elif anchors[i].is_finite():
				slip = maxf(slip, foot.distance_to(anchors[i]))
			else:
				anchors[i] = foot
			if local.z < -0.22:
				lead_height = maxf(lead_height, local.y)
			if local.y < 0.17 and foot.distance_to(previous[i]) < 0.005:
				contact = true
			previous[i] = foot
		clearance = minf(clearance, gap)
		planted += int(contact)
	_check(clearance > 0.12 and lead_height < 0.2, "low strides do not cross while turning")
	_check(planted >= 35 and slip < 0.005, "support foot holds through the turn")
	_check(handoff < 0.04, "neither foot snaps sideways at heel strike")
	Input.action_release("move_right")
	await _frames(15)
	for side in ["Left", "Right"]:
		var shoulder := _joint(rig, side + "Arm")
		var elbow := _joint(rig, side + "ForeArm")
		var hand := _joint(rig, side + "Hand")
		_check(absf(player.to_local(hand).x) < 0.3, "hands relax at rest")
		_check((elbow - shoulder).angle_to(hand - elbow) > deg_to_rad(12), "elbows stay bent at rest")


func _check_blur(camera: Camera3D, lab: Node) -> void:
	await process_frame
	lab.apply_tuning({"camera": {"yaw": 10, "motion_blur": 1.0}})
	var saw_blur := false
	var last_tick := -1
	var last_visible := false
	for i in 20:
		var tick := Engine.get_physics_frames()
		await process_frame
		if tick == last_tick:
			_check(camera.blur.visible == last_visible, "repeated physics pose retains blur")
		last_tick = tick
		last_visible = camera.blur.visible
		if camera.blur.visible:
			var smear: Vector2 = camera.blur.material.get_shader_parameter("smear")
			saw_blur = saw_blur or absf(smear.x) > 0.01
	_check(saw_blur, "yaw change produces blur on a rendered frame")
	_check(not camera.blur.visible, "blur settles when stationary")
	lab.apply_tuning({"camera": {"yaw": 0, "motion_blur": 0.0}})
	for i in 12:
		await process_frame
		_check(not camera.blur.visible, "zero blur disables effect during turn")
