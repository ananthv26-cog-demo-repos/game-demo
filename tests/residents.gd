extends SceneTree

const Crowd := preload("res://scripts/npc/crowd.gd")
const Local := preload("res://scripts/npc/resident.gd")
const Walker := preload("res://scripts/npc/pedestrian.gd")
const Director := preload("res://scripts/core/traffic/street_director.gd")
class Focus extends Node3D:
	var focus := Vector2.ZERO


var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	_check_cast(world)
	await _check_contacts(world)
	_check_player_faces()
	_box(world, Vector3(0, -0.5, 0), Vector3(80, 1, 80))
	await _check_reversal(world)
	await _check_head_on(world, false)
	await _check_head_on(world, true)
	await _check_glide(world)
	await _check_passing(world)
	await _check_waterfront_yield(world)
	await _check_dog_walk(world)
	var crowd := Crowd.new()
	world.add_child(crowd)
	var player := Node3D.new()
	player.add_to_group(&"player")
	world.add_child(player)
	await _check_social(world, crowd, player)
	var june: Local = crowd.get_node("June")
	var vera: Local = crowd.get_node("Vera")
	var kit: Local = crowd.get_node("Kit")
	player.position = june.position + Vector3.FORWARD * 1.5
	await physics_frame
	await physics_frame
	_check(get_nodes_in_group(&"npc").size() == 5, "street roster")
	_check(not june.has_node("Dog"), "unmarked residents walk alone")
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
	_check(june.voice.stream == preload("res://assets/audio/city/june_meet.ogg"), "first meeting")
	_check("sunrise?" in june.interact(player), "repeat greeting")
	_check(june.voice.stream == preload("res://assets/audio/city/june_back.ogg") and june.panel.visible,
		"second line and subtitle replace introduction")
	var unvoiced := Local.new()
	unvoiced.configure(["June", "shopper", "steady", Crowd.STREET[0][3], "Hello.", "Bye."])
	_check(not unvoiced.voice, "same name without matching script stays unvoiced")
	unvoiced.position.x = 20
	world.add_child(unvoiced)
	unvoiced._say(Local.State.TALK, "Hello.", 3.6)
	var lens := Camera3D.new()
	world.add_child(lens)
	lens.make_current()
	lens.global_position = june.voice.global_position + Vector3.FORWARD * 11.4
	player.position = june.position + Vector3.FORWARD * 5.0
	_check(june.voice.say("You still up for coffee?", false) > 0, "wide camera hears nearby doorway chat")
	player.position = june.position + Vector3.FORWARD * 12.0
	_check(june.voice.say("Yeah, give me a minute.", false) == 0, "distant chat stays silent near camera")
	player.position = june.position + Vector3.FORWARD * 1.5
	await process_frame
	var screen := root.get_visible_rect()
	var edge := Vector2(-4, screen.size.y / 2)
	var anchor := unvoiced.global_position + Vector3.UP * (unvoiced._visual.height + 0.3)
	lens.global_position += anchor - lens.project_position(edge, 4)
	unvoiced._process(0)
	_check(unvoiced._caption.transparency == 0 and screen.has_point(lens.unproject_position(
			unvoiced._caption.global_position)), "reply remains readable as speaker crosses edge")
	unvoiced.free()
	lens.free()
	var wall := _box(world, june.position + Vector3(0, 1, -0.8), Vector3(4, 3, 0.1))
	await physics_frame
	_check(not june.can_witness(player.position) and not june.can_talk(player), "wall occludes")
	june.notice(&"theft", player.position, player)
	_check(june.state == Local.State.TALK, "quiet theft muffled by wall")
	june.notice(&"fight", player.position, player)
	_check(june.state == Local.State.LISTEN and june.memory[player.get_instance_id()] == "met", "sound alone cannot identify")
	_check(june.voice.stream == preload("res://assets/audio/city/june_noise.ogg"), "heard but not seen")
	wall.free()
	await physics_frame
	june.notice(&"theft", player.position, player)
	_check(june.state == Local.State.WARN, "visible theft")
	_check(june.voice.stream == preload("res://assets/audio/city/june_theft.ogg"), "warn a thief")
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
	_check(june.voice.stream == preload("res://assets/audio/city/june_stolen.ogg"), "recognize a thief")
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
	_check(jo.voice.stream == preload("res://assets/audio/city/jo_back.ogg"), "regular remembers player")
	jo.notice(&"fight", player.global_position, player, room.get_node("Mina"))
	_check(jo.state in [Local.State.WARN, Local.State.FLEE], "friend reacts")
	world.free()
	print("Resident suite: %d failures." % failed)
	quit(int(failed > 0))


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _check_foreground(world: Node3D, speaker: Local) -> void:
	var lens := Camera3D.new()
	world.add_child(lens)
	lens.make_current()
	var anchor := speaker.global_position + Vector3.UP * (speaker._visual.height + 0.3)
	lens.global_position = anchor + Vector3(0, -1, 6)
	var passer := Local.new()
	passer.configure(Crowd.STREET[2])
	world.add_child(passer)
	var edge := anchor + Vector3.RIGHT * speaker._caption.get_aabb().size.x * 0.4
	var head := lens.global_position.lerp(edge, 0.5)
	passer.global_position = head - Vector3.UP * (passer._visual.height - 0.12)
	speaker._process(0)
	var bottom := speaker._caption.global_position - Vector3.UP * speaker._caption.get_aabb().size.y * 0.5
	_check(lens.unproject_position(bottom).y < lens.unproject_position(head + Vector3.UP * 0.12).y,
		"full reply clears the nearer walker's head")
	passer.position.x += 3.0
	speaker._process(0)
	_check(speaker._caption.global_position.is_equal_approx(anchor), "caption returns after passerby leaves")
	var screen := root.get_visible_rect()
	var top := Vector2(screen.size.x * 0.5, 4)
	passer.global_position = lens.project_position(top, 2) - Vector3.UP * passer._visual.height
	speaker._process(0)
	var label := lens.unproject_position(speaker._caption.global_position)
	var half_width := speaker._caption.get_aabb().size.x * 0.5
	var side := lens.unproject_position(speaker._caption.global_position + Vector3.RIGHT * half_width)
	var shoulder := lens.unproject_position(passer.global_position + Vector3.RIGHT * 0.3)
	_check(absf(label.x - top.x) > shoulder.x - top.x + side.x - label.x and screen.has_point(side),
		"reply moves beside a nearer walker when no space remains above")
	lens.rotation_degrees.x = 30
	lens.near = 1.2
	lens.global_position = anchor + lens.global_basis.z * 6
	head = lens.project_position(screen.get_center(), 1.6)
	passer.global_position = head - Vector3.UP * passer._visual.height
	speaker._process(0)
	_check(lens.is_position_behind(passer.global_position) and not lens.is_position_behind(head)
		and lens.unproject_position(speaker._caption.global_position).y < screen.get_center().y,
		"visible head clears the reply even with feet behind the near plane")
	lens.rotation_degrees.x = -30
	lens.near = 0.05
	lens.global_position = anchor + lens.global_basis.z * 6
	passer.global_position = lens.to_global(Vector3(2, -1, -0.65))
	speaker._process(0)
	_check(speaker._caption.global_position.is_equal_approx(anchor),
		"offscreen walker with a clipped head leaves the reply in place")
	passer.free()
	lens.free()


func _check_social(world: Node3D, crowd: Crowd, player: Node3D) -> void:
	var portal := Node3D.new()
	portal.position.x = -20
	world.add_child(portal)
	var pair: Array[Walker] = []
	for i in 2:
		var friend := Walker.new()
		var profile: Array = Crowd.STREET[i].slice(0, 4)
		profile.append({"Hello": null, "Hi again": null})
		friend.configure(profile)
		friend.portal = weakref(portal)
		friend.position = Vector3(i * 1.3, 0, 1.4)
		portal.add_child(friend)
		pair.append(friend)
	player.position = portal.position + Vector3(0, 0, 5)
	await _ticks(20)
	_check(pair[0].speaking() and "coffee?" in pair[0]._caption.text, "doorway invitation")
	_check(pair[1].state == Local.State.SOCIAL and not pair[1].speaking()
			and pair[1].voice.stream == null and not pair[1]._caption.visible
			and not pair[1].panel.visible, "quiet listener has no voice or subtitles")
	await _ticks(160)
	_check(pair[1].speaking() and "give me a minute" in pair[1]._caption.text
			and not pair[0].speaking(), "friends take turns")
	_check_foreground(world, pair[1])
	await _ticks(170)
	_check(pair[0].state == Local.State.ROUTINE and pair[1].state == Local.State.ROUTINE,
			"both resume routines without looping")
	# Driving hides the player but keeps their position in sync with the car.
	player.hide()
	player.position = portal.position + Vector3.BACK * 13
	await _ticks(15)
	player.position = portal.position + Vector3.BACK * 5
	await _ticks(15)
	_check(not pair[0].speaking(), "no greeting while driving")
	player.show()
	await _ticks(15)
	_check("last ferry?" in pair[0]._caption.text, "next exchange changes subject")
	await _ticks(160)
	_check("walked home" in pair[1]._caption.text, "ferry answer")
	player.position = pair[0].global_position + Vector3.FORWARD
	await _ticks(10)
	_check(pair[0].panel.visible and "Talk to" in pair[0].subtitle.text, "listener can be approached")
	var action := InputEventAction.new()
	action.action = &"interact"
	action.pressed = true
	crowd._unhandled_input(action)
	_check(pair[0].state == Local.State.TALK and pair[1].state == Local.State.ROUTINE,
			"E interrupts both sides")
	player.position = pair[0].global_position + Vector3.RIGHT
	await _ticks(30)
	_check(-pair[0].global_basis.z.dot(Vector3.RIGHT) > 0.95, "speaker follows listener")
	pair[1].free()
	player.hide()
	player.position = portal.position + Vector3.BACK * 9
	await _ticks(600)
	player.position = pair[0].global_position - pair[0].global_basis.z * 1.6
	player.show()
	await _ticks(15)
	_check("hey again" in pair[0]._caption.text, "recognises a returning player")
	await _ticks(620)
	player.position = pair[0].global_position + Vector3.BACK * 0.7
	await _ticks(24)
	_check(pair[0].state == Local.State.ROUTINE, "no complaint on a brief pass")
	await _ticks(60)
	_check("little room" in pair[0]._caption.text, "objects to sustained crowding")
	portal.free()
	var room := _bar(world)
	room.get_node("Patron1").position = Vector3(-1.6, 0, -4.9)
	room.get_node("Patron3").position = Vector3(-2, 0, -2.6)
	player.position = room.position + Vector3.FORWARD * 0.5
	await _ticks(20)
	var jo: Local = room.get_node("Jo")
	var mina: Local = room.get_node("Mina")
	_check(jo.speaking() and "this song?" in jo._caption.text, "Jo asks about music")
	await _ticks(160)
	_check(mina.speaking() and "last week" in mina._caption.text and jo.memory.is_empty(),
			"Mina answers without advancing the player's introduction")
	room.free()
	await _ticks(10)


func _check_reversal(world: Node3D) -> void:
	var walker := Walker.new()
	walker.configure(Crowd.STREET[3])
	walker._visual.floor_normal = Vector3(0.025, 1, 0.15).normalized()
	walker.path = PackedVector2Array([Vector2.ZERO, Vector2(0, 1.5)])
	walker.pose_interval = 0.11
	world.add_child(walker)
	walker._pause = 0
	for frame in 16:
		await physics_frame
	_check(walker.position.z < 0.01, "turns before walking away")
	var peak := 0.0
	var approach := INF
	for frame in 130:
		await physics_frame
		peak = maxf(peak, walker.velocity.z)
		if walker.position.z > 1.3 and walker.velocity.z > 0:
			approach = minf(approach, walker.velocity.z)
	_check(peak > 1.2 and approach < 0.65, "accelerates and brakes at the sidewalk endpoint")
	_check(walker.direction == -1 and walker.position.z > 1.3, "reaches the endpoint and pauses")
	_check(walker._visual.floor_normal == Vector3.UP, "settles exactly on flat pavement after a hill")
	var pavement := _box(world, walker.position + Vector3.UP * 0.45, Vector3(4, 0.2, 4))
	await physics_frame
	walker.check_pavement()
	for i in 12:
		await physics_frame
	_check(absf(walker.position.y - 0.55) < 0.02, "stands on late-streamed sidewalk")
	pavement.free()
	walker.free()


## Distant walkers solve collisions every few ticks and glide in between.
func _check_glide(world: Node3D) -> void:
	var far := Focus.new()
	far.focus = Vector2(0, 60)
	world.add_child(far)
	await _check_head_on(world, false, far)
	var starts: Array[Walker] = []
	for street: Node3D in [null, far]:
		var walker := Walker.new()
		walker.configure(Crowd.STREET[3])
		walker.street = street
		walker.position = Vector3(-3, 0, 3.0 * starts.size())
		walker.rotation.y = -PI / 2
		walker.path = PackedVector2Array([Vector2(-3, walker.position.z), Vector2(30, walker.position.z)])
		world.add_child(walker)
		walker._pause = 0
		starts.append(walker)
	var solves := 0
	for tick in 240:
		var due := starts[1]._next_solve
		await physics_frame
		solves += int(starts[1]._next_solve != due)
	_check(absf(starts[0].position.x - starts[1].position.x) < 0.15, "distant walkers keep pace")
	_check(solves < 60, "distant walkers skip most collision solves")
	_check(absf(starts[1].position.y - starts[0].position.y) < 0.02, "distant walkers stay on the ground")
	for walker in starts:
		walker.free()
	# Vary the start so contact lands on each tick between solves.
	var planter := _box(world, Vector3(1, 0.4, 5), Vector3(1, 0.8, 12))
	var rows: Array[Walker] = []
	for i in 6:
		var walker := Walker.new()
		walker.configure(Crowd.STREET[3])
		walker.street = far
		walker.position = Vector3(-1.5 - 0.022 * i, 0, 2.0 * i)
		walker.rotation.y = -PI / 2
		walker.path = PackedVector2Array([Vector2(-1.5, 2.0 * i), Vector2(30, 2.0 * i)])
		world.add_child(walker)
		walker._pause = 0
		rows.append(walker)
	var reach := -INF
	for tick in 180:
		await physics_frame
		for walker in rows:
			reach = maxf(reach, walker.position.x + 0.28)
	_check(reach > 0.45, "distant walkers reach the planter")
	_check(reach < 0.505, "distant walkers stay out of the planter (%.3f)" % reach)
	for walker in rows:
		walker.free()
	planter.free()
	far.free()


func _check_head_on(world: Node3D, curb: bool, street: Node3D = null) -> void:
	var walkers: Array[Walker] = []
	for i in 2:
		var walker := Walker.new()
		walker.configure([Crowd.STREET[3], Crowd.BAR.Patron1][i])
		walker.street = street
		var x := -2.5 if i == 0 else 2.5
		walker.position.x = x
		walker.rotation.y = signf(x) * PI / 2
		walker.path = PackedVector2Array([Vector2(x, 0), Vector2(-2 * x, 0)])
		if curb:
			walker._passing.set_sidewalk(walker.path, [PackedVector2Array([Vector2(-10, 6.6), Vector2(10, 6.6)])])
		world.add_child(walker)
		walker._pause = 0
		walkers.append(walker)
	var gap := INF
	var stopped := false
	var furthest := 0.0
	for tick in (340 if curb else 220):
		await physics_frame
		furthest = maxf(furthest, maxf(walkers[0].position.z, walkers[1].position.z))
		gap = minf(gap, walkers[0].position.distance_to(walkers[1].position))
		if tick > 25:
			stopped = stopped or walkers[0].velocity.x < 0.8 or walkers[1].velocity.x > -0.8
	if curb:
		_check(furthest < 0.25 and gap > 0.65, "walkers share a narrow sidewalk")
	else:
		_check(not stopped and gap > 0.72, "walkers give each other room without stopping")
	_check(walkers[0].position.x > 1.5 and walkers[1].position.x < -1.5, "both continue past each other")
	for walker in walkers:
		walker.free()


func _check_passing(world: Node3D) -> void:
	var player := CharacterBody3D.new()
	player.collision_layer = 2
	player.add_to_group(&"player")
	var shape := CollisionShape3D.new()
	shape.shape = CapsuleShape3D.new()
	shape.position.y = 1
	player.add_child(shape)
	world.add_child(player)
	var wall := _box(world, Vector3(0, 1, 0.85), Vector3(10, 2, 0.3))
	var local := Local.new()
	local.configure(Crowd.STREET[0])
	local.position.x = -2.8
	local.rotation.y = -PI / 2
	world.add_child(local)
	local.destination = Vector3(3, 0, 0)
	# The center of the detour fits beside the wall, but the shoulder doesn't.
	await physics_frame
	_check(local._approach(Vector3.RIGHT * 6, 1.05).z < 0, "accounts for shoulder width")
	local._pause = 0
	var passed := false
	for tick in 310:
		await physics_frame
		if absf(local.position.x) < 0.1 and local.position.z < -0.8:
			passed = true
	_check(passed and local.position.x > 1.5, "passes a stationary player on the open side")
	var bystander := player.duplicate() as CharacterBody3D
	bystander.position = Vector3(-1.6, 0, -1.0)
	world.add_child(bystander)
	local.position = Vector3(-2.6, 0, 0)
	local._pause = 1
	wall.position.z = 0.65
	for tick in 8:
		await physics_frame
	_check(is_zero_approx(local._approach(Vector3.RIGHT * 5, 1.05).z), "doesn't swerve into a bystander")
	bystander.free()
	local.free()
	wall.free()
	await _check_curb(world, player)
	player.collision_mask = 13
	await _check_crossing_player(world, player)
	await _check_crossing_priority(world, player)
	(shape.shape as CapsuleShape3D).radius = 0.32
	await _check_crossing_from_rest(world, player, Vector3(0.52, 0, 1.55), Vector3(0.1, 0, -1.647))
	await _check_crossing_from_rest(world, player, Vector3(1.85, 0, 2.2), Vector3(-0.87, 0, -1.4))
	player.free()


func _check_crossing_player(world: Node3D, player: CharacterBody3D) -> void:
	var walker := Walker.new()
	walker.configure(Crowd.STREET[3])
	walker.path = PackedVector2Array([Vector2(-2, 0), Vector2(5, 0)])
	walker.position.x = -2
	walker.rotation.y = -PI / 2
	walker.pace = 1.62
	world.add_child(walker)
	walker._pause = 0
	player.position = Vector3(0, 0, 2.1)
	var gap := INF
	for tick in 240:
		player.velocity = Vector3.FORWARD * 1.65 if tick < 110 else Vector3.ZERO
		player.move_and_slide()
		await physics_frame
		gap = minf(gap, player.position.distance_to(walker.position))
	_check(gap > 0.85 and player.position.z < -0.9, "leaves room for the player to cross to the curb")
	_check(walker.position.x > 1.5, "continues along the sidewalk after the player crosses")
	walker.free()


func _check_crossing_priority(world: Node3D, player: CharacterBody3D) -> void:
	var walker := Local.new()
	walker.configure(Crowd.STREET[0])
	world.add_child(walker)
	player.position = Vector3(1.1, 0, 1.5)
	player.velocity = Vector3(-1, 0, -1.4)
	await physics_frame
	_check(walker._approach(Vector3.RIGHT * 5, 1.62).x > 0,
			"doesn't stop in the path of a player crossing behind")
	var bystander := Local.new()
	bystander.configure(Crowd.STREET[3])
	bystander.position = Vector3(1, 0, -0.6)
	world.add_child(bystander)
	player.position.x = 10
	var crossing := player.duplicate() as CharacterBody3D
	crossing.add_to_group(&"player")
	world.add_child(crossing)
	crossing.position = Vector3(1.8, 0, 1.6)
	crossing.velocity = Vector3.FORWARD * 1.65
	await _ticks(7)
	_check(walker._approach(Vector3.RIGHT * 5, 1.62).is_zero_approx(),
			"yields to a crossing player before passing a nearer bystander")
	crossing.free()
	bystander.free()
	walker.free()


func _check_crossing_from_rest(world: Node3D, player: CharacterBody3D,
		start: Vector3, motion: Vector3) -> void:
	var walker := Walker.new()
	walker.configure(Crowd.STREET[3])
	walker.path = PackedVector2Array([Vector2.ZERO, Vector2(5, 0)])
	walker.rotation.y = -PI / 2
	walker.pace = 1.62
	world.add_child(walker)
	player.position = start
	await physics_frame
	walker._pause = 0
	var contact := false
	for tick in 120:
		player.velocity = motion
		player.move_and_slide()
		for i in player.get_slide_collision_count():
			contact = contact or player.get_slide_collision(i).get_collider() == walker
		await physics_frame
	_check(not contact, "avoids contact when starting from rest with a player at %s" % start)
	walker.free()


func _check_curb(world: Node3D, player: CharacterBody3D) -> void:
	var walker := Walker.new()
	walker.configure(Crowd.STREET[3])
	walker.path = PackedVector2Array([Vector2(-4, 0), Vector2(5, 0)])
	# A painted curb on flat terrain: the floor ray alone sees a clear street.
	walker._passing.set_sidewalk(walker.path, [PackedVector2Array([Vector2(-10, 6.6), Vector2(10, 6.6)])])
	walker.position.x = -4
	walker.rotation.y = -PI / 2
	world.add_child(walker)
	walker._pause = 0
	var wall := _box(world, Vector3(0, 1, -0.85), Vector3(10, 2, 0.3))
	var furthest := 0.0
	for tick in 220:
		await physics_frame
		furthest = maxf(furthest, walker.position.z)
	_check(walker.velocity.length() < 0.05 and walker.direction == 1 and walker.position.x < -0.75
			and walker.position.x > -2.0,
			"waits instead of stepping into traffic or turning back")
	wall.free()
	# An off-center player still leaves room inland, but requires a tighter turn.
	player.position.z = -0.45
	var corner := _box(world, walker.position + Vector3(0.85, 1, -1), Vector3(0.3, 2, 0.2))
	var held := walker.position
	for tick in 25:
		await physics_frame
	_check(walker.position.distance_to(held) < 0.01, "tight turn checks the projecting wall corner")
	corner.free()
	var inside := false
	for tick in 290:
		await physics_frame
		furthest = maxf(furthest, walker.position.z)
		if absf(walker.position.x) < 0.1 and walker.position.z < player.position.z - 0.78:
			inside = true
	_check(furthest < 0.25 and inside and walker.position.x > player.position.x + 1.5,
			"passes on the sidewalk once there is room")
	walker.free()


func _check_waterfront_yield(world: Node3D) -> void:
	var director := Director.new()
	world.add_child(director)
	var route := Curve3D.new()
	route.add_point(Vector3.ZERO)
	route.add_point(Vector3.FORWARD * 30)
	var car := Director.Car.new()
	director.add_child(car)
	director.fleet.fit(car, false)
	car.start(route, 0)
	var walker := Local.new()
	walker.configure(Crowd.STREET[0])
	# Replay the last step into a stopped bumper: 2.5 m half-length + 0.28 m capsule.
	walker.position = Vector3(-1, 0, -2.78)
	director.add_child(walker)
	walker.home = Vector3(-4, 0, -4)
	walker.destination = Vector3(0, 0, -2.5)
	walker._pause = 0
	var contact := false
	var held := true
	for tick in 240:
		await physics_frame
		contact = contact or walker.is_on_wall()
		if walker.position.x > -(1.2 + 0.28):
			held = held and car.distance < 0.01
	_check(contact and held, "traffic yields while the commuter is in front of the bumper")
	_check(walker.position.distance_to(walker.home) < 0.5, "commuter backs out of the lane")
	_check(car.distance > 5, "traffic resumes once the commuter clears")
	director.free()


func _check_dog_walk(world: Node3D) -> void:
	var walker := Local.new()
	walker.configure(Crowd.STREET[3])
	walker.add_to_group(&"dog_walker")
	walker.position.y = 0.05
	world.add_child(walker)
	walker.destination = Vector3(0, 0, -6)
	walker._pause = 0
	var dog := walker.get_node("Dog") as Local.Dog
	_check(not dog.is_in_group(&"npc"), "dog isn't a conversation or melee target")
	for i in 90:
		await physics_frame
	var at_heel := walker.to_local(dog.global_position)
	_check(at_heel.x < -0.5 and at_heel.length() < 1.0, "keeps pace alongside walker")
	_check(absf(dog.global_position.y) < 0.01, "paws follow ground")
	_check(dog._player.current_animation == "Walking", "walking gait")
	var hand := dog._leash.to_global(Vector3.UP * 0.5)
	_check(absf(hand.distance_to(walker._visual.left_grip().origin) - 0.056) < 0.001,
		"lead follows animated hand loop")
	var player := Node3D.new()
	player.position = walker.position + Vector3.FORWARD
	world.add_child(player)
	walker.interact(player)
	for i in 60:
		await physics_frame
	_check(dog._player.current_animation == "Idle", "waits during conversation")
	walker.notice(&"near_miss", player.position, player)
	for i in 65:
		await physics_frame
	_check(dog._player.current_animation == "Running", "runs when walker flees")
	_check(dog.global_position.distance_to(walker.global_position) < 1.2, "stays close after reversal")
	player.free()
	walker.free()
	_check(not is_instance_valid(dog), "dog released with walker")


func _check_cast(world: Node3D) -> void:
	var meshes := {}
	var textures := {}
	for profile in Crowd.STREET + Crowd.BAR.values():
		var person := Local.new()
		person.configure(profile)
		world.add_child(person)
		var visual := person._visual
		var model := visual.get_child(0) as Node3D
		var rig := model.get_node("Armature/Skeleton3D") as Skeleton3D
		var body := rig.get_node("Mesh_0") as MeshInstance3D
		var material := body.get_active_material(0) as StandardMaterial3D
		var label := str(person.name) + ": "
		_check(model.scene_file_path.ends_with("resident_%s.glb" % person.name.to_lower()), label + "identity")
		_check(body.skin != null and material != null and material.albedo_texture != null
			and material.normal_texture != null and material.roughness_texture != null
			and material.metallic_texture != null, label + "skinned PBR model")
		meshes[body.mesh] = true
		textures[material.albedo_texture] = true
		var bounds := body.get_aabb()
		_check(absf(bounds.position.y) < 0.01 and bounds.size.y > 1.5 and bounds.size.y < 2.0,
			label + "feet at origin and life size")
		_check(_separate_feet(body.mesh), label + "no triangles joining the lower legs")
		_check_face(rig, body, label)
		_check_hands(rig, body.mesh, label)
		var foot := rig.find_bone("mixamorig_LeftFoot")
		var rest := rig.get_bone_global_rest(foot).origin
		_check_swing(visual, label)
		_check_stride(visual, label, 1.05, 0.0)
		_check_stride(visual, label, 1.65, 0.18)
		_check_stride(visual, label, 1.38, -0.18)
		visual.floor_normal = Vector3.UP
		for speed in [1.05, 3.8]:
			visual.animate(0.2, speed, false, false)
			var step := rig.get_bone_global_pose(foot).origin
			visual.animate(0.25, speed, false, false)
			_check(step.distance_to(rig.get_bone_global_pose(foot).origin) > 0.05, label + "stride at %s m/s" % speed)
		visual.animate(0.2, 0, true, false)
		_check(rest.is_equal_approx(rig.get_bone_global_pose(foot).origin), label + "stop to talk")
		var fist := rig.find_bone("mixamorig_RightHand")
		visual.animate(0.2, 0, false, true)
		var guard := rig.get_bone_global_pose(fist).origin
		visual.punch()
		visual.animate(0.18, 0, false, true)
		var strike := rig.get_bone_global_pose(fist).origin
		_check((model.basis * (strike - guard)).z < -0.1, label + "forward punch")
		person.free()
	_check(meshes.size() == 9 and textures.size() == 9, "unique meshes and textures for all residents")


func _check_contacts(world: Node3D) -> void:
	var camera := Camera3D.new()
	camera.position = Vector3(0, 2, 4)
	world.add_child(camera)
	var ramp := _box(world, Vector3(0, -0.5, 0), Vector3(6, 1, 16)) as StaticBody3D
	ramp.rotation.x = 0.18
	var person := Local.new()
	person.configure(Crowd.STREET[2])
	person.position.y = 0.1
	world.add_child(person)
	var contacts := person._visual.contacts
	for i in 25:
		await physics_frame
	_check(contacts.visible and contacts.get_child_count() == 2, "standing pair on grade")
	for patch: Decal in contacts.get_children():
		_check(patch.is_visible_in_tree() and patch.global_basis.y.dot(ramp.basis.y) > 0.999,
			"project along the grade normal")
		_check(absf(ramp.to_local(patch.global_position).y - 0.5) < 0.01, "center on pavement")
	var left := contacts.get_child(0) as Decal
	var tracks := preload("res://scenes/world/grass_tracks.gd").new()
	tracks.advance(self, Vector2.ZERO, 0.05)
	var pressed := left.global_position
	_check(tracks.remaining(pressed) > 1.0, "The resident's planted foot presses the grass")
	_check(tracks.remaining(pressed + Vector3.UP) == 0, "No impression on another level")
	tracks.advance(self, Vector2(3, 0), 0.05)
	_check(tracks.remaining(pressed) > 1.0, "Impressions stay in place across streamed cells")
	var planted := left.position
	person._visual.turn_angle = PI / 4.8
	person._visual.animate(0.1, 0, false, false)
	var pivot := left.position
	person._visual.update_contacts()
	_check(pivot.is_equal_approx(left.position) and not pivot.is_equal_approx(planted),
		"standing pivot updates the lifted shoe before walking")
	person._visual.animate(0.1, 0, false, false)
	person._visual._turn("LeftLeg", Vector3(0.25, 0, 0))
	person._visual.update_contacts()
	_check(left.position.distance_to(planted) > 0.05, "dancing updates feet without body travel")
	person._visual._turn("LeftLeg", Vector3.ZERO)
	person.destination = person.home + Vector3.FORWARD * 4
	person._pause = 0.0
	var stride := 0.0
	for i in 80:
		await physics_frame
		for patch: Decal in contacts.get_children():
			stride = maxf(stride, absf(patch.position.z))
	_check(stride > 0.2, "projection follows the stride, not just the body")
	camera.position.z = 40
	await physics_frame
	_check(not contacts.visible, "distant crowd culled")
	camera.position.z = 4
	await physics_frame
	_check(contacts.visible, "nearby contacts restored")
	person.on_defeated()
	_check(not contacts.visible, "no standing contacts during knockdown")
	tracks.advance(self, Vector2.ZERO, 2.0)
	_check(tracks.remaining(pressed) == 0, "The old footprint recovers after the resident leaves")
	tracks.clear()
	person.free()
	ramp.free()
	camera.free()


func _check_swing(visual: Local.Pose, label: String) -> void:
	var rig := visual._rig
	var foot := rig.find_bone("mixamorig_LeftFoot")
	var toe := rig.find_bone("mixamorig_LeftToe_End")
	var hip := rig.find_bone("mixamorig_Hips")
	var rest := rig.get_bone_global_rest(foot)
	var tip := rig.get_bone_global_rest(toe)
	var sole := rest.basis.inverse() * (Vector3.DOWN * rest.origin.y)
	var toe_pad := tip.basis.inverse() * (Vector3.DOWN * tip.origin.y)
	var peak := 0.0
	var low := INF
	var high := -INF
	for frame in 100:
		visual.animate(1.0 / 60, 1.36, false, false)
		if frame < 15:
			continue
		var heel := rig.get_bone_global_pose(foot) * sole
		var forefoot := rig.get_bone_global_pose(toe) * toe_pad
		var pelvis := rig.get_bone_global_pose(hip).origin
		peak = maxf(peak, minf(heel.y, forefoot.y))
		low = minf(low, pelvis.y)
		high = maxf(high, pelvis.y)
	_check(peak > 0.025 and peak < 0.09, label + "swings clear without marching")
	_check(high - low > 0.025 and high - low < 0.06, label + "gentle rise over planted foot")
	visual.animate(0.2, 0, false, false)


func _check_stride(visual: Local.Pose, label: String, speed: float, grade: float) -> void:
	var foot := visual._rig.find_bone("mixamorig_LeftFoot")
	visual.floor_normal = Vector3(0, 1, grade).normalized()
	var plant := Vector3.INF
	var drift := 0.0
	var contacts := 0
	var cycles := 0.0
	var previous := 0.0
	for frame in 120:
		visual.animate(1.0 / 60, speed, false, false)
		var phase := visual._player.current_animation_position / visual._player.current_animation_length
		if frame > 0:
			cycles += fposmod(phase - previous, 1.0)
		previous = phase
		# Left ankle in world space during the flat-foot portion of this clip.
		if frame < 12 or phase < 0.34 or phase > 0.61:
			plant = Vector3.INF
			continue
		var distance := speed * frame / 60
		var at := visual._rig.get_bone_global_pose(foot).origin + Vector3(0, distance * grade, distance)
		if not plant.is_finite():
			plant = at
		drift = maxf(drift, at.distance_to(plant))
		contacts += 1
	_check(contacts > 12 and drift < 0.035, label + "planted ankle on grade %s: %s m" % [grade, drift])
	var cadence := cycles * 120 * 60 / 119
	_check(cadence > 95 and cadence < 140, label + "walking cadence: %s steps/min" % cadence)
	visual.animate(0.2, 0, false, false)


func _separate_feet(mesh: Mesh) -> bool:
	# In bind pose, fused shoes stretch into a sheet when the feet stride apart.
	var faces := mesh.get_faces()
	for i in range(0, faces.size(), 3):
		var a := faces[i]
		if a.y < 0.4 and (a.x * faces[i + 1].x < 0 or a.x * faces[i + 2].x < 0):
			return false
	return not faces.is_empty()


func _check_hands(rig: Skeleton3D, mesh: Mesh, label: String) -> void:
	# In the bind pose the arms extend along X, palms down. There are no
	# articulated fingers, so check the surface rather than the end bone.
	var vertices: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var bounds := mesh.get_aabb()
	for side in ["Left", "Right"]:
		var hand := rig.find_bone("mixamorig_" + side + "Hand")
		var wrist := rig.get_bone_global_rest(hand).origin
		var end_x := bounds.end.x if side == "Left" else bounds.position.x
		var palm := 0.0
		var tips := 0.0
		var palm_count := 0
		var tip_count := 0
		for vertex in vertices:
			var reach := inverse_lerp(wrist.x, end_x, vertex.x)
			if reach > 0.94:
				tips += vertex.y
				tip_count += 1
			elif reach > 0.45 and reach < 0.6 and absf(vertex.z - wrist.z) < 0.04:
				palm += vertex.y
				palm_count += 1
		_check(tip_count > 0 and palm_count > 0 and palm / palm_count - tips / tip_count > 0.03,
			label + side + " fingertips curl toward the palm")


func _check_player_faces() -> void:
	const DIRECTORY := "res://assets/models/characters/"
	var wardrobe: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIRECTORY + "outfits.json"))
	for outfit in wardrobe.outfits:
		var model := (load(DIRECTORY + outfit.file) as PackedScene).instantiate()
		var rig := model.find_children("*", "Skeleton3D")[0] as Skeleton3D
		_check_face(rig, rig.find_children("*", "MeshInstance3D")[0], outfit.id + ": ")
		model.free()


func _check_face(rig: Skeleton3D, body: MeshInstance3D, label: String) -> void:
	var head := rig.find_bone("mixamorig_Head")
	if head == -1 or not body.skin:
		_check(false, label + "missing head or skin")
		return
	var pivot := rig.get_bone_global_rest(head).origin
	var head_binds := {}
	for i in body.skin.get_bind_count():
		var bone := rig.find_bone(body.skin.get_bind_name(i))
		while bone != -1 and bone != head:
			bone = rig.get_bone_parent(bone)
		if bone == head:
			head_binds[i] = true

	# In skeleton space the face points along +Z. Measure from the front of
	# the face, not the pivot: neck depth varies considerably across the cast.
	var arrays := body.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var candidates := PackedInt32Array()
	var front := -INF
	for i in vertices.size():
		var offset := vertices[i] - pivot
		if absf(offset.x) < 0.06 and offset.y > 0.01 and offset.y < 0.15:
			candidates.append(i)
			front = maxf(front, vertices[i].z)
	var samples := 0
	var worst := 0.0
	var stride := 8 if body.mesh.surface_get_format(0) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS else 4
	for i in candidates:
		if vertices[i].z < front - 0.07:
			continue
		samples += 1
		var attached := 0.0
		for slot in range(i * stride, (i + 1) * stride):
			if bones[slot] in head_binds:
				attached += weights[slot]
		worst = maxf(worst, absf(1.0 - attached))
	_check(samples > 0, label + "facial vertices found")
	_check(worst < 0.001, label + "face follows head, not torso (weight error %.4f)" % worst)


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
