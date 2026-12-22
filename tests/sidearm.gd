extends SceneTree

var failures := 0
var hits: Array[int] = []


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _button(button: MouseButton, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = down
	root.push_input(event)


func _motion(offset: Vector2, held := false) -> void:
	var event := InputEventMouseMotion.new()
	event.screen_relative = offset
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	root.push_input(event)


func _run() -> void:
	create_timer(20).timeout.connect(func(): quit(1))
	var bay := preload("res://scenes/player/bay_test.tscn").instantiate()
	root.add_child(bay)
	var combat := preload("res://scripts/npc/melee_combat.gd").new()
	combat.npc_health_changed.connect(func(_npc, hp): hits.append(hp))
	bay.add_child(combat)
	var player := bay.get_node("Player")
	var gun := player.get_node("Camera/Sidearm")
	var hud := preload("res://scenes/ui/play_hud.tscn").instantiate()
	bay.add_child(hud)
	var readouts := hud.get_node("Readouts")
	player.position.x = 6
	player.camera.pitch = -2.0
	var cover := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(3, 3, 0.2)
	cover.add_child(shape)
	cover.position = Vector3(6, 0, -2)
	bay.add_child(cover)
	var police := preload("res://scripts/core/wanted/wanted.gd").new()
	bay.add_child(police)
	var witness := preload("res://scripts/npc/resident.gd").new()
	witness.configure(preload("res://scripts/npc/crowd.gd").STREET[0])
	witness.position = Vector3(5, -1.1, 0.5)
	witness.rotation.y = PI
	bay.add_child(witness)
	await _ticks(25)
	for outfit in ["casual", "climbing-suit", "casual"]:
		if player.rig.outfit_id != outfit:
			_check(player.set_outfit(outfit), "switch to " + outfit)
		await _ticks(2)
		var belt := player.rig.skeleton.get_node("Belt") as BoneAttachment3D
		_check(belt.bone_idx == player.rig.skeleton.find_bone("mixamorig_Hips")
				and belt.get_child(0).is_visible_in_tree(), "visible hip holster: " + outfit)
		var mount := player.to_local(belt.get_child(0).global_position) as Vector3
		_check(mount.x > 0 and mount.z > 0.12 and absf(mount.y - 1.0) < 0.12, "rear right belt position")
	_check(readouts.holstered_ammo == 12 and not gun.visible, "start with loaded sidearm and draw hint")
	_button(MOUSE_BUTTON_LEFT, true)
	_button(MOUSE_BUTTON_LEFT, false)
	await _ticks(3)
	_check(player.rig.punch_time > 0 and gun.ammo == 12, "plain click before drawing punches")
	await _ticks(32)
	var camera := player.get_node("Camera") as Camera3D
	_motion(Vector2(100, 500))
	_button(MOUSE_BUTTON_LEFT, true)
	_motion(Vector2(2, 1), true)
	_check(camera.yaw == 0 and camera.pitch == -2, "cursor motion and small tremors leave view alone")
	_motion(Vector2(100, 80), true)
	_button(MOUSE_BUTTON_LEFT, false)
	_motion(Vector2(-400, -500))
	await _ticks(3)
	_check(is_equal_approx(camera.yaw, -0.3) and is_equal_approx(camera.pitch, -8.0)
			and player.rig.punch_time == 0, "drag turns gently without punching; release locks view")
	camera.yaw = 0
	camera.pitch = -2.0
	_button(MOUSE_BUTTON_RIGHT, true)
	await _ticks(15)
	_check(readouts.holstered_ammo == -1 and gun.visible, "sights replace draw hint")
	_check(not player.rig.visible and gun.aiming and player.camera.global_position.is_equal_approx(
		player.global_position + Vector3.UP * 1.65), "on-foot eye, no avatar clipping")
	_button(MOUSE_BUTTON_LEFT, true)
	_button(MOUSE_BUTTON_LEFT, false)
	await _ticks(2)
	_check(gun.ammo == 11 and player.rig.punch_time <= 0, "one tap never punches")
	_check(gun.hud._contact and absf(gun.hud._point.z + 1.9) < 0.02, "shot stops at cover")
	_check(police.level == 1 and witness.state == witness.State.FLEE, "witness reacts even to a miss")
	cover.free()
	var npc := preload("res://scripts/npc/resident.gd").new()
	npc.configure(preload("res://scripts/npc/crowd.gd").STREET[2])
	npc.position = Vector3(6, -1.1, -8)
	bay.add_child(npc)
	await _ticks(18)
	_button(MOUSE_BUTTON_LEFT, true)
	await _ticks(23)
	_button(MOUSE_BUTTON_LEFT, false)
	_check(hits == [60, 20, 0] and npc.state == npc.State.DOWN, "ranged hits share health beyond melee range")
	_check(gun.ammo == 8, "held fire observes cadence")
	var reload_event := InputEventKey.new()
	reload_event.physical_keycode = KEY_R
	reload_event.pressed = true
	root.push_input(reload_event)
	await _ticks(18)
	_check(gun.ammo == 8 and gun.reload_time > 0, "no instant refill")
	_button(MOUSE_BUTTON_LEFT, true)
	_button(MOUSE_BUTTON_LEFT, false)
	await _ticks(60)
	_check(gun.ammo == 12, "recharged without queuing a shot")
	Input.action_press("crouch")
	await _ticks(5)
	_check(absf(player.camera.global_position.y - player.global_position.y - 1.08) < 0.01, "crouch sight")
	Input.action_release("crouch")
	_button(MOUSE_BUTTON_RIGHT, false)
	await _ticks(15)
	_check(not gun.aiming and player.rig.visible and player.camera.position.z > player.position.z + 3, "return to follow")
	_check(readouts.holstered_ammo == 12, "release restores draw hint")
	_button(MOUSE_BUTTON_LEFT, true)
	_button(MOUSE_BUTTON_LEFT, false)
	await _ticks(3)
	_check(player.rig.punch_time > 0 and gun.ammo == 12, "left click punches again")
	await _ticks(32)
	for vertical in [-900, 1800]:
		_button(MOUSE_BUTTON_RIGHT, true)
		_motion(Vector2(0, vertical))
		_button(MOUSE_BUTTON_RIGHT, false)
		var released_pitch: float = camera.pitch
		_button(MOUSE_BUTTON_LEFT, true)
		_motion(Vector2(50, 0), true)
		_button(MOUSE_BUTTON_LEFT, false)
		_check(camera.pitch == released_pitch, "horizontal drag keeps holstered pitch")
	camera.pitch = -2.0
	camera.yaw = 0
	_button(MOUSE_BUTTON_RIGHT, true)
	_button(MOUSE_BUTTON_LEFT, true)
	await _ticks(3)
	player.set_controls_enabled(false)
	await _ticks(18)
	_check(not gun.aiming and gun.ammo == 11 and not gun.get_node("Overlay").visible, "possession cancels held fire")
	_check(readouts.holstered_ammo == -1, "no draw hint without control")
	_button(MOUSE_BUTTON_LEFT, false)
	_button(MOUSE_BUTTON_RIGHT, false)
	player.set_controls_enabled(true)
	_button(MOUSE_BUTTON_RIGHT, true)
	_button(MOUSE_BUTTON_LEFT, true)
	paused = true
	paused = false
	await _ticks(15)
	_check(not gun.aiming and gun.ammo == 11, "opening a menu cancels buffered input")
	witness.temperament = "bold"
	combat.hit_by_shot(witness, witness.global_position + Vector3.UP * 1.1, Vector3.FORWARD)
	_check(witness.state == witness.State.FLEE, "a shot interrupts fighting")
	combat._hit_npc(witness)
	_check(witness.state == witness.State.FIGHT and hits.back() == 35, "a punch restarts retaliation without resetting health")
	witness.punch()
	combat.hit_by_shot(witness, witness.global_position + Vector3(0.22, 1.15, 0), Vector3.FORWARD)
	_check(hits.back() == 15 and witness.state == witness.State.FLEE, "arm shot interrupts the counter")
	witness.free()
	await _ticks(10)
	_button(MOUSE_BUTTON_RIGHT, true)
	for zone in [&"leg", &"torso", &"head"]:
		var target := preload("res://scripts/npc/resident.gd").new()
		target.configure(preload("res://scripts/npc/crowd.gd").STREET[4])
		target.position = player.position + Vector3.FORWARD * 4.0
		bay.add_child(target)
		await _ticks(12)
		var fraction: float = {&"leg": 0.32, &"torso": 0.69, &"head": 0.92}[zone]
		var aim: Vector3 = target.global_position + Vector3.UP * target.get_node("Visual").height * fraction
		player.camera.pitch = rad_to_deg(atan2(aim.y - gun.sight().origin.y, 4.0))
		_button(MOUSE_BUTTON_LEFT, true)
		_button(MOUSE_BUTTON_LEFT, false)
		await _ticks(6)
		_check(gun.hud._confirmed, "ray contacts %s" % zone)
		if zone == &"leg":
			_check(hits.back() == 75 and target.velocity.length() < 2.2 and target.velocity.length() > 0, "limp slows flight")
			await _ticks(305)
			_check(is_equal_approx(target.injury_speed(), 1), "temporary limp expires")
		elif zone == &"torso":
			_check(hits.back() == 60 and target.velocity.is_zero_approx(), "torso stagger stops flight")
			await _ticks(30)
			_check(target.velocity.length() > 3, "flight resumes after stagger")
		else:
			_check(hits.back() == 0 and target.state == target.State.DOWN, "one headshot defeats")
		target.free()
	await _slope_fall(bay, combat, false)
	await _slope_fall(bay, combat, true)
	await _slope_fall(bay, combat, false, true)
	bay.queue_free()
	await process_frame
	await process_frame
	print("First-person sidearm: %d failures" % failures)
	quit(int(failures > 0))


func _slope_fall(bay: Node, combat: Node, transition: bool, blocked := false) -> void:
	var ramp := StaticBody3D.new()
	var slab := CollisionShape3D.new()
	slab.shape = BoxShape3D.new()
	slab.shape.size = Vector3(6, 0.2, 6)
	ramp.add_child(slab)
	ramp.position = Vector3(35 if transition else 25, 2, 0)
	ramp.rotation.x = -atan(0.20 if transition else 0.18)
	bay.add_child(ramp)
	if blocked:
		ramp.position.x = 45
		var bench := CollisionShape3D.new()
		bench.shape = BoxShape3D.new()
		bench.shape.size = Vector3(2.4, 0.9, 0.4)
		bench.position = Vector3(0, 0.55, 1.2)
		ramp.add_child(bench)
	if transition:
		var edge := ramp.to_global(Vector3(0, 0.1, 0.6))
		slab.position.z = -2.4
		var landing := ramp.duplicate() as StaticBody3D
		landing.rotation.x = 0
		landing.position = edge + Vector3(0, -0.1, 5.4)
		bay.add_child(landing)
	var resident := preload("res://scripts/npc/resident.gd").new()
	resident.configure(preload("res://scripts/npc/crowd.gd").STREET[2])
	resident.position = ramp.position + Vector3.UP * 0.16
	bay.add_child(resident)
	await _ticks(15)
	combat.hit_by_shot(resident, resident.global_position + Vector3.UP * 1.6, Vector3.FORWARD)
	await _ticks(55)
	var visual := resident.get_node("Visual")
	var along := Vector3.BACK if transition else ramp.global_basis.z
	if blocked:
		along = ramp.global_basis.x
	_check(visual.global_basis.y.dot(along) > 0.999, "back follows upper surface")
	var rig: Skeleton3D = visual._rig
	for joint in ["Head", "LeftHand", "RightHand", "LeftFoot", "RightFoot"]:
		var bone := rig.get_bone_global_pose(rig.find_bone("mixamorig_" + joint))
		var point := rig.to_global(bone.origin)
		var ray := PhysicsRayQueryParameters3D.create(point + Vector3.UP, point + Vector3.DOWN, 1)
		var hit := rig.get_world_3d().direct_space_state.intersect_ray(ray)
		var clearance: float = hit.normal.dot(point - hit.position)
		var expected := 0.124 if joint.ends_with("Foot") else (0.048 if joint.ends_with("Hand") else 0.09)
		var tolerance := 0.015 if joint == "Head" else 0.008
		_check(absf(clearance - expected) < tolerance, "%s above slope: %.3f m" % [joint, clearance])
