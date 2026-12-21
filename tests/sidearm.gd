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


func _run() -> void:
	create_timer(20).timeout.connect(func(): quit(1))
	var bay := preload("res://scenes/player/bay_test.tscn").instantiate()
	root.add_child(bay)
	var combat := preload("res://scripts/npc/melee_combat.gd").new()
	combat.npc_health_changed.connect(func(_npc, hp): hits.append(hp))
	bay.add_child(combat)
	var player := bay.get_node("Player")
	var gun := player.get_node("Camera/Sidearm")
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
	_button(MOUSE_BUTTON_RIGHT, true)
	await _ticks(15)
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
	_button(MOUSE_BUTTON_LEFT, true)
	_button(MOUSE_BUTTON_LEFT, false)
	await _ticks(3)
	_check(player.rig.punch_time > 0 and gun.ammo == 12, "left click punches again")
	await _ticks(32)
	_button(MOUSE_BUTTON_RIGHT, true)
	_button(MOUSE_BUTTON_LEFT, true)
	await _ticks(3)
	player.set_controls_enabled(false)
	await _ticks(18)
	_check(not gun.aiming and gun.ammo == 11 and not gun.get_node("Overlay").visible, "possession cancels held fire")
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
	await _slope_fall(bay, combat)
	bay.queue_free()
	await process_frame
	await process_frame
	print("First-person sidearm: %d failures" % failures)
	quit(int(failures > 0))


func _slope_fall(bay: Node, combat: Node) -> void:
	var ramp := StaticBody3D.new()
	var slab := CollisionShape3D.new()
	slab.shape = BoxShape3D.new()
	slab.shape.size = Vector3(6, 0.2, 6)
	ramp.add_child(slab)
	ramp.position = Vector3(25, 2, 0)
	ramp.rotation.x = -atan(0.18)
	bay.add_child(ramp)
	var resident := preload("res://scripts/npc/resident.gd").new()
	resident.configure(preload("res://scripts/npc/crowd.gd").STREET[2])
	resident.position = ramp.position + Vector3.UP * 0.16
	bay.add_child(resident)
	await _ticks(15)
	combat.hit_by_shot(resident, resident.global_position + Vector3.UP * 1.6, Vector3.FORWARD)
	await _ticks(45)
	var visual := resident.get_node("Visual")
	_check(visual.global_basis.y.dot(ramp.global_basis.z) > 0.999, "fall follows 18% grade")
	var rig: Skeleton3D = visual._rig
	for joint in ["Head", "LeftHand", "RightHand"]:
		var bone := rig.get_bone_global_pose(rig.find_bone("mixamorig_" + joint))
		var clearance := ramp.to_local(rig.to_global(bone.origin)).y - 0.1
		_check(clearance > 0.08 and clearance < 0.2, "%s above slope: %.3f m" % [joint, clearance])
