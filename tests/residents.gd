extends SceneTree

const Crowd := preload("res://scripts/npc/crowd.gd")
const Local := preload("res://scripts/npc/resident.gd")
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	_box(world, Vector3(0, -0.5, 0), Vector3(80, 1, 80))
	var crowd := Crowd.new()
	world.add_child(crowd)
	var player := Node3D.new()
	player.add_to_group(&"player")
	world.add_child(player)
	var june: Local = crowd.get_node("June")
	var vera: Local = crowd.get_node("Vera")
	var kit: Local = crowd.get_node("Kit")
	player.position = june.position + Vector3.FORWARD * 1.5
	await physics_frame
	await physics_frame
	_check(get_nodes_in_group(&"npc").size() == 5, "street roster")
	_check(june.temperament != kit.temperament and vera.temperament != kit.temperament, "individual traits")
	_check(june.can_witness(player.position), "clear sight")
	_check(not june.can_witness(june.position + Vector3.BACK), "behind")
	_check(not june.can_witness(june.position + 30 * Vector3.FORWARD), "far away")
	var counter := Node3D.new()
	counter.add_to_group(&"shop_counter")
	counter.position = player.position
	world.add_child(counter)
	_check(crowd._nearest(player) == null, "counter takes priority")
	counter.free()
	var action := InputEventAction.new()
	action.action = &"interact"
	action.pressed = true
	crowd._unhandled_input(action)
	_check(june.state == Local.State.TALK and kit.state != Local.State.TALK, "E selects nearest")
	_check("sunrise?" in june.interact(player), "repeat greeting")
	var wall := _box(world, june.position + Vector3(0, 1, -0.8), Vector3(4, 3, 0.1))
	await physics_frame
	_check(not june.can_witness(player.position) and not june.can_talk(player), "wall occludes")
	june.notice(&"theft", player.position, player)
	_check(june.state == Local.State.TALK, "quiet theft muffled by wall")
	june.notice(&"fight", player.position, player)
	_check(june.state == Local.State.LISTEN and june.memory[player.get_instance_id()] == "met", "sound alone cannot identify")
	wall.free()
	await physics_frame
	june.notice(&"theft", player.position, player)
	_check(june.state == Local.State.WARN, "visible theft")
	var reached_end := false
	var lee_reached_end := false
	var dez: Local = crowd.get_node("Dez")
	var lee: Local = crowd.get_node("Lee")
	for i in 1100:
		await physics_frame
		reached_end = reached_end or absf(dez.position.x - dez.destination.x) < 0.2
		lee_reached_end = lee_reached_end or absf(lee.position.x - lee.destination.x) < 0.2
	_check(reached_end and lee_reached_end, "overlapping walks pass without turning back")
	player.position = june.position + Vector3.FORWARD
	_check("take that" in june.interact(player), "remembers after recovery")
	_check(not june.begin_fight(player) and june.state == Local.State.FLEE, "retreat")
	var start := june.position
	for i in 20:
		await physics_frame
	_check(june.position.distance_to(start) > 0.5, "physical retreat")
	_check(vera.begin_fight(player), "combat handoff")
	vera.punch()
	vera.end_fight()
	_check(vera.state == Local.State.RECOVER, "combat recovery")
	vera.begin_fight(player)
	vera.punch()
	for i in 10:
		await physics_frame
	var rig := vera.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var arm := rig.find_bone("mixamorig_RightArm")
	var jab := rig.get_bone_pose_rotation(arm)
	vera.on_defeated()
	_check(not vera.is_in_group(&"npc") and not vera.can_talk(player), "defeat deregisters")
	for i in 36:
		await physics_frame
	_check(jab.angle_to(rig.get_bone_pose_rotation(arm)) > 1.0, "defeat releases mid-punch arm")

	var room := _bar(world)
	await process_frame
	await process_frame
	_check(room.has_node("Sal") and room.has_node("Ren"), "late bar load")
	var jo: Local = room.get_node("Jo")
	player.global_position = jo.global_position + Vector3.FORWARD
	_check("Mina" in jo.interact(player), "friend greeting")
	room.free()
	room = _bar(world)
	await process_frame
	await process_frame
	jo = room.get_node("Jo")
	_check("blackout" in jo.interact(player), "bar memory survives streaming")
	jo.notice(&"fight", player.global_position, player, room.get_node("Mina"))
	_check(jo.state in [Local.State.WARN, Local.State.FLEE], "friend reacts")
	world.free()
	print("Resident suite: %d failures." % failed)
	quit(int(failed > 0))


func _bar(world: Node3D) -> Node3D:
	var room := Node3D.new()
	room.name = "Room"
	room.position.x = 25
	room.set_meta(&"interior_type", "bar")
	room.add_to_group(&"interior_room")
	world.add_child(room)
	for key in Crowd.BAR:
		var marker := Marker3D.new()
		marker.name = key
		marker.position.x = room.get_child_count() * 2
		room.add_child(marker)
	return room


func _box(parent: Node, at: Vector3, size: Vector3) -> Node:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = at
	parent.add_child(body)
	return body


func _check(ok: bool, message: String) -> void:
	if not ok:
		failed += 1
		push_error("FAIL: " + message)
