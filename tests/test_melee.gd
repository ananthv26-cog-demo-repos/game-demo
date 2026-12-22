extends SceneTree

const Combat := preload("res://scripts/npc/melee_combat.gd")

class Actor extends CharacterBody3D:
	var controls_enabled := true
	var swimming := false
	var hands_free := true
	var retaliates := true
	var fighting := false
	var defeated := false
	var punches := 0
	var impacts: Array[bool] = []
	var incidents: Array[StringName] = []

	func is_swimming() -> bool:
		return swimming

	func set_controls_enabled(enabled: bool) -> void:
		controls_enabled = enabled

	func can_melee() -> bool:
		return hands_free

	func melee_impact(received: bool) -> void:
		impacts.append(received)

	func punch() -> void:
		punches += 1

	func begin_melee_step(_duration: float) -> void:
		pass

	func begin_fight(_player: Node3D) -> bool:
		fighting = retaliates
		return fighting

	func end_fight() -> void:
		fighting = false

	func on_defeated() -> void:
		defeated = true
		fighting = false
		collision_layer = 0
		process_mode = PROCESS_MODE_DISABLED

	func notice(kind: StringName, _at: Vector3, _source: Node, _victim: Node) -> void:
		incidents.append(kind)

class Police extends Node:
	var crimes: Array[StringName] = []

	func report_crime(kind: StringName, _at: Vector3, _witnessed: bool) -> void:
		crimes.append(kind)

var failures := 0
var hits: Array[int] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _check_contact()
	await _check_click_assist()
	var combat := Combat.new()
	combat.npc_health_changed.connect(func(_npc, hp): hits.append(hp))
	var police := Police.new()
	root.add_child(police)
	police.add_to_group(&"wanted")
	_box(Vector3(0, -0.5, 0), Vector3(100, 1, 100))
	var player := _actor(Vector3.ZERO, &"player")
	var npc := _actor(Vector3(0, 0, -1.1), &"npc")
	var other := _actor(Vector3(0, 0, 3.0), &"npc")
	root.add_child(combat)
	await _frames(3)
	player.controls_enabled = false
	_strike()
	await _frames(12)
	player.controls_enabled = true
	player.swimming = true
	_strike()
	await _frames(12)
	player.swimming = false
	player.hands_free = false
	_strike()
	await _frames(12)
	player.hands_free = true
	_check(player.punches == 0, "no attacks when swimming, hanging or controls disabled")
	var wall := _box(Vector3(0, 1, -0.55), Vector3(4, 2, 0.1))
	await physics_frame
	_click()
	await _frames(30)
	_check(hits.is_empty() and player.punches == 1, "wall blocks a nearby target")
	_strike()
	await _frames(1)
	_check(player.punches == 2, "a J tap exactly 0.5 seconds later lands on time")
	await _frames(25)
	_strike()
	await _frames(4)
	_check(player.punches == 2, "buffered input cannot shorten recovery")
	await _frames(2)
	_check(player.punches == 3, "one slightly early press is buffered")
	await _frames(30)
	_check(player.position.z > -0.25, "do not step through a wall")
	wall.free()
	player.position = Vector3.ZERO
	var curb := _box(Vector3(0, 0.25, -0.38), Vector3(2, 0.5, 0.1))
	await physics_frame
	_strike()
	await _frames(32)
	_check(hits.is_empty() and player.position.z > -0.1, "blocked step prevents out-of-reach damage")
	curb.free()
	player.position = Vector3.ZERO
	_strike()
	await _frames(4)
	npc.position.z = -3.0
	other.position.z = -1.1
	await _frames(28)
	_check(hits.is_empty() and player.impacts.is_empty(), "no retarget or impact when a bystander steps in")
	player.position = Vector3.ZERO
	other.position.z = 3.0
	var departing := _actor(Vector3(0, 0, -1.1), &"npc")
	await _frames(2)
	_strike()
	await _frames(4)
	_check(combat._target == departing, "acquire opponent before despawn")
	departing.free()
	await _frames(28)
	_check(hits.is_empty() and combat._target == null, "target can stream out during windup")
	player.position = Vector3.ZERO
	npc.position.z = -1.1
	await _frames(2)
	_strike()
	await _frames(4)
	_check(combat._target == npc, "acquire opponent before sidestep")
	npc.position.x = 0.4
	await _frames(28)
	_check(hits.is_empty(), "a short sidestep evades the fist even inside the initial targeting cone")
	player.position = Vector3.ZERO
	npc.position.x = 0
	other.position = Vector3(0.55, 0, -1.1)
	_strike()
	await _frames(12)
	_strike()
	await _frames(28)
	_check(npc.fighting and not other.fighting and hits == [75], "single closest hit and cooldown")
	_check(player.position.z < -0.3 and npc.position.distance_to(player.position) < 0.8, "close to arm's reach")
	player.position.x = 2.5
	await _frames(30)
	_check(npc.punches == 1 and combat.player_health == 100, "dodge a committed counter")
	player.position.x = 0.0
	other.position = Vector3(3, 0, 0)
	await _frames(88)
	_check(combat.player_health == 80, "opponent retaliates")
	_check(player.impacts == [false, true], "one impact each for the hit and the undodged counter")
	for i in 3:
		_strike()
		await _frames(34)
	_strike()
	await _frames(35)
	_check(hits == [75, 50, 25, 0] and npc.defeated, "defeated NPC cannot be hit again")
	_check(npc.get_node("Visual").rotation.x > 1.5, "defeat pose plays on disabled actor")
	_check(police.crimes == [&"assault", &"killing"], "one crime per incident")
	_check(other.incidents == [&"fight", &"kill"], "nearby NPC notices")
	other.position = Vector3(0, 0, -1)
	other.retaliates = false
	_strike()
	await _frames(75)
	_check(hits.back() == 75 and other.punches == 0, "fleeing NPC does not retaliate")
	other.free()
	await _frames(3)
	var attacker := _actor(Vector3(0, 0, -1), &"npc")
	_strike()
	await _frames(15)
	player.position.x = 11.0
	await _frames(24)
	_check(not attacker.fighting, "escaping ends pursuit")
	attacker.position.x = 11.0
	_strike()
	await _frames(3)
	player.controls_enabled = false
	await _frames(12)
	_check(not attacker.fighting, "switching out of on-foot mode cancels a pending strike")
	player.controls_enabled = true
	_strike()
	for i in 450:
		await physics_frame
		if combat.player_health == 0:
			break
	_check(not player.controls_enabled and not attacker.fighting, "defeat ends fight and disables input")
	await _frames(126)
	_check(player.controls_enabled and combat.player_health == 100 and player.position == Vector3.ZERO,
		"respawn restores spawn transform, controls and health")
	var hill := _box(Vector3(20, 1.5, 0), Vector3(5, 1, 6))
	hill.rotation.x = atan(0.18)
	player.position = Vector3(20, 2.055, 0)
	var uphill := _actor(Vector3(20, 2.487, -2.4), &"npc")
	await _frames(3)
	_strike()
	await _frames(32)
	_check(player.position.y > 2.10 and uphill.fighting, "step into reach on an 18% grade")
	player.position = Vector3(30, 0, 0)
	var barrier := _box(Vector3(30, 0.25, -0.41), Vector3(2, 0.5, 0.3))
	var across := _actor(Vector3(30, 0, -0.82), &"npc")
	await _frames(3)
	_strike()
	await _frames(70)
	_check(across.fighting and combat.player_health == 80, "both sides can strike over a low barrier")
	barrier.free()
	player.position.z = 3.0
	for i in 120:
		await physics_frame
		if across.punches == 2:
			break
	_check(across.punches == 2 and across.position.distance_to(player.position) < 0.76,
		"counter from a close stance when the approach is clear")
	print("Melee suite: %d failures." % failures)
	quit(int(failures != 0))


func _check_click_assist() -> void:
	var floor_body := _box(Vector3(0, -0.5, 0), Vector3(8, 1, 8))
	var player := preload("res://scenes/player/player.tscn").instantiate()
	root.add_child(player)
	player.camera.make_current()
	var combat := Combat.new()
	root.add_child(combat)
	var npc := _actor(Vector3(0, 0, -2.8), &"npc")
	npc.retaliates = false
	var struck: Array[Node] = []
	combat.npc_health_changed.connect(func(actor, _hp): struck.append(actor))
	await _frames(5)
	_click()
	await _frames(32)
	_check(struck.is_empty() and absf(player.position.z) < 0.01, "no lunge at distant pedestrians")

	Input.action_press("move_forward")
	await _frames(8)
	npc.position = player.position + Vector3(1.7, 0, -0.45)
	await physics_frame
	_click()
	await _frames(10)
	_check(struck == [npc], "click while walking turns and steps into an off-center punch")
	var contact: Vector3 = player.position
	await _frames(22)
	Input.action_release("move_forward")
	_check(player.position.distance_to(contact) > 0.3, "walking resumes after contact")
	await _frames(10)
	player.rotation.y = 0
	npc.position = player.position + Vector3.LEFT
	await physics_frame
	_click()
	await _frames(12)
	_check(struck == [npc, npc], "click reaches someone directly beside the player")
	await _frames(20)
	player.rotation.y = 0
	npc.position = player.position + Vector3.BACK * 1.1
	await physics_frame
	_click()
	await _frames(12)
	_check(struck.size() == 3 and player.global_basis.z.z < -0.98, "click turns around to hit someone behind")
	await _frames(20)
	player.global_transform = Transform3D.IDENTITY
	npc.position = Vector3(0, 0, -2.45)
	await physics_frame
	_click()
	await _frames(9)
	_check(struck.size() == 3, "two-step approach does not deal damage early")
	await _frames(9)
	_check(struck.size() == 4 and player.position.distance_to(npc.position) < 0.8,
		"one click closes two steps and lands at arm's reach")
	await _frames(16)
	player.global_transform = Transform3D.IDENTITY
	var walker := _actor(Vector3(2.25, 0, 0), &"npc")
	walker.retaliates = false
	walker.velocity = Vector3.RIGHT * 1.5
	await physics_frame
	_click()
	for i in 18:
		walker.position += walker.velocity / 60.0
		await physics_frame
	_check(struck.back() == walker, "a normal walking pace does not outrun the approach")
	walker.free()
	await _frames(16)
	player.global_transform = Transform3D.IDENTITY
	var stool := _box(Vector3(0, 0.35, 0.65), Vector3(0.45, 0.7, 0.45))
	var blocked := _actor(Vector3(0, 0, 1.45), &"npc")
	var clear := _actor(Vector3(1.7, 0, 0), &"npc")
	await physics_frame
	_click()
	await _frames(15)
	_check(struck.back() == clear, "a nearer person behind a stool does not displace a reachable target")
	combat.free()
	clear.free()
	blocked.free()
	stool.free()
	npc.free()
	player.free()
	floor_body.free()


func _check_contact() -> void:
	var floor_body := _box(Vector3(0, -0.5, 0), Vector3(8, 1, 8))
	var player := preload("res://scenes/player/player.tscn").instantiate()
	root.add_child(player)
	await _frames(4)
	for outfit in ["casual", "climbing-suit"]:
		_check(player.set_outfit(outfit), "load " + outfit)
		var bones: Skeleton3D = player.rig.skeleton
		var body := bones.find_children("*", "MeshInstance3D")[0] as MeshInstance3D
		var original := body.mesh
		for side in ["Right", "Left"]:
			player.punch()
			for frame in 30:
				await physics_frame
				if frame not in [7, 8]:
					continue
				var hand := bones.find_bone("mixamorig_" + side + "Hand")
				var wrist: Vector3 = player.to_local(bones.global_transform * bones.get_bone_global_pose(hand).origin)
				_check(absf(wrist.x) < 0.10 and wrist.z < -0.50 and wrist.y > 1.25,
					"%s %s wrist lines up at contact: %s" % [outfit, side, wrist])
		var bounds := body.mesh.get_aabb()
		for side in ["Right", "Left"]:
			var tip := bones.find_bone("mixamorig_" + side + "HandMiddle4")
			var reach := absf(bones.get_bone_global_rest(tip).origin.x)
			var edge := -bounds.position.x if side == "Right" else bounds.end.x
			_check(edge < reach - 0.02 and bounds.size.x < original.get_aabb().size.x - 0.01,
				"%s %s fingers tuck into guard" % [outfit, side])
		_check(body.mesh.surface_get_material(0) == original.surface_get_material(0), "preserve outfit PBR")
		await _frames(60)
		_check(body.mesh == original, "return to the open hand mesh")
	player.free()
	floor_body.free()


func _actor(at: Vector3, group: StringName) -> Actor:
	var actor := Actor.new()
	actor.position = at
	actor.collision_layer = 2 if group == &"player" else 8
	var visual := Node3D.new()
	visual.name = "Visual"
	actor.add_child(visual)
	root.add_child(actor)
	actor.add_to_group(group)
	_shape(actor, Vector3(0.5, 1.8, 0.5), Vector3.UP * 0.9)
	return actor


func _box(at: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	root.add_child(body)
	body.position = at
	_shape(body, size, Vector3.ZERO)
	return body


func _shape(body: PhysicsBody3D, size: Vector3, at: Vector3) -> void:
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	shape.position = at
	body.add_child(shape)


func _click() -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	root.push_input(click)
	click.pressed = false
	root.push_input(click)


func _strike() -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_J
	event.pressed = true
	root.push_input(event)
	event.pressed = false
	root.push_input(event)


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
