extends SceneTree

const WORLD := preload("res://scenes/world/sf_world.tscn")
const PLAYER := preload("res://scenes/player/player.tscn")
const WALK := preload("res://scenes/world/city_data.gd").BAY_WALK
const PATH := "Districts/golden_gate_marina/PacificHeights"
const MIN_WALK_SPEED := 1.3 # m/s, lower bound in player_test.gd

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		push_error(label)
		failures += 1


func _run() -> void:
	var world := WORLD.instantiate()
	world.focus = WALK
	root.add_child(world)
	_check(world.district_name_at(WALK) == "Pacific Heights", "Neighborhood label")
	_check(world.points_of_interest().any(func(p): return p.position == WALK), "Bay Walk map pin")
	var deadline := Time.get_ticks_msec() + 30000
	while not world.has_node(PATH) and Time.get_ticks_msec() < deadline:
		await process_frame
	var ridge := world.get_node_or_null(PATH)
	if not ridge:
		push_error("Broadway did not stream in")
		quit(1)
		return
	var player := PLAYER.instantiate()
	player.position = Vector3(WALK.x, world.ground_height(WALK) + 0.1, WALK.y)
	root.add_child(player)
	for i in 12:
		await physics_frame

	var terrace := ridge.get_node("Broadway/Belvedere") as Node3D
	await _walk(player, terrace, Vector3(0, 0, -18))
	await _walk(player, terrace, Vector3(3.5, 0, -20))
	await _walk(player, terrace, Vector3(3.5, 0, -29))
	await _walk(player, terrace, Vector3(0, 0, -33))
	await _walk(player, terrace, Vector3(0, 0, -38))
	var coast := ridge.get_parent()
	_check(coast.has_node("Marina") and coast.has_node("Span"), "Waterfront and bridge at the rail")
	var slope := coast.get_node_or_null("CowHollow")
	_check(slope != null and slope.get_child_count() > 0, "Downhill homes are visible")
	if slope:
		await _check_marina_ramp(world, slope)
	var heli := world.get_node("Helicopter")
	heli._process(10.0)
	_check(not heli.visible, "No ambient flight over the gardens")
	world.focus = WALK + Vector2(300, 0)
	heli._start(Vector2.LEFT)
	_check(not heli.visible and not heli._sound.playing, "No crossing pass from outside the gardens")
	world.focus = WALK
	_check(ridge.get_node("Fountain").stream.loop, "Fountain sound loops")
	var lamp := ridge.lamps.front() as OmniLight3D
	var dusk := lamp.light_energy
	world.clock.set_time(4, 22 * 60)
	_check(lamp.light_energy > dusk, "Gate lamps brighten at night")

	for name in ["Moreau", "CasaOro", "Tidewood"]:
		var home := ridge.get_node("Broadway/" + name) as Node3D
		var start := home.to_global(Vector3(0, 0, -7.4))
		start.y = world.ground_height(Vector2(start.x, start.z)) + 0.1
		player.position = start
		player.velocity = Vector3.ZERO
		await _walk(player, home, Vector3(0, 0, -17.6))
		var family := home.get_children().filter(func(n): return n.is_in_group("npc"))
		_check(family.size() >= 2, "Residents at " + name)
		_check(family.any(func(person): return person.can_talk(player)), "Reach a resident at " + name)
		if name == "Tidewood":
			_check(not family[0].interact(player).is_empty(), "Meet Niko")
	var player_id := player.get_instance_id()
	player.free()
	world.focus = WALK + Vector2(0, 750)
	for i in 5:
		await process_frame
	_check(not world.has_node(PATH), "Release the block outside the streaming margin")
	world.focus = WALK
	deadline = Time.get_ticks_msec() + 30000
	while not world.has_node(PATH + "/Broadway/Tidewood/Niko") and Time.get_ticks_msec() < deadline:
		await process_frame
	var niko := world.get_node_or_null(PATH + "/Broadway/Tidewood/Niko")
	_check(niko != null and niko.memory.get(player_id) == "met", "Remember the player after reloading")
	world.free()
	print("Pacific Heights: %d failures" % failures)
	quit(int(failures > 0))


func _check_marina_ramp(world: Node, slope: Node3D) -> void:
	while slope.is_processing():
		await process_frame
	await physics_frame
	var space := slope.get_world_3d().direct_space_state
	# A home six metres off an 8 m side street still has room for a sidewalk.
	var lot := Vector2(-4441.26, -299.55)
	var roof := Vector3(lot.x, world.ground_height(lot) + 30.0, lot.y)
	var home := space.intersect_ray(PhysicsRayQueryParameters3D.create(roof, roof - Vector3.UP * 29, 1))
	_check(not home.is_empty() and slope.is_ancestor_of(home.collider), "Retain narrow street homes")
	# The footprint west of the marina crosses this surveyed ramp twice.
	for i in 24:
		var point := Vector2(-5041.16, -947.78).lerp(Vector2(-5016.53, -944.71), i / 24.0)
		var origin := Vector3(point.x, world.ground_height(point) + 30.0, point.y)
		var ray := PhysicsRayQueryParameters3D.create(origin, origin - Vector3.UP * 29.0, 1)
		var hit := space.intersect_ray(ray)
		_check(hit.is_empty() or not slope.is_ancestor_of(hit.collider), "Keep Marina ramp open")


func _walk(player: CharacterBody3D, lot: Node3D, goal: Vector3) -> void:
	var target := lot.to_global(goal)
	var distance := player.position.distance_to(target)
	var max_ticks := ceili(distance / MIN_WALK_SPEED * Engine.physics_ticks_per_second)
	Input.action_press("move_forward")
	for i in max_ticks:
		var offset := target - player.position
		if offset.length() < 0.3:
			break
		player.camera.yaw = atan2(-offset.x, -offset.z)
		await physics_frame
	Input.action_release("move_forward")
	_check(player.position.distance_to(target) < 0.3, "Walk to %s %s; reached %s" % [
		lot.name, goal, lot.to_local(player.position)])
