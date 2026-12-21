extends SceneTree

const SF := preload("res://scenes/world/sf_world.tscn")
const Walker := preload("res://scripts/npc/pedestrian.gd")
const Cast := preload("res://scripts/npc/crowd.gd")
const POLK := Vector2(-2379.98, -147.56)
const HYDE := Vector2(-2177.25, -716.55)
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var city := SF.instantiate()
	city.focus = POLK
	root.add_child(city)
	# This test controls the crossing vehicle; live drivers would also block its clear case.
	var drivers := city.get_node_or_null("StreetTraffic")
	if drivers:
		drivers.set_physics_process(false)
	var traffic := city.get_node("FootTraffic")
	await _ticks(90)
	var crossing: Walker
	var moving := 0
	var sides := [0, 0]
	for person: Walker in traffic.get_children():
		_check(person.voice.recordings.has(person._lines[0]) and person.voice.recordings.has(person._lines[1]),
			"walker has both sides of a conversation")
		if person.path.size() == 4:
			crossing = person
		elif not person.portal and person.position.distance_to(person.home) > 0.5:
			moving += 1
			var p := Vector2(person.position.x, person.position.z)
			var lateral := (p - POLK).dot(Vector2(0.986, -0.164))
			if absf(lateral) > 6 and absf(lateral) < 9:
				sides[int(lateral > 0)] += 1
			_check(absf(city.ground_height(p) - person.position.y) < 0.18, "feet follow grade")
	_check(moving >= 10 and sides.min() >= 2, "two-sided Polk foot traffic")
	var owners := get_nodes_in_group(&"dog_walker")
	_check(not owners.is_empty(), "Polk has dog walkers")
	for owner: Walker in owners:
		_check(owner.path.size() == 2 and not owner.portal, "dogs stay on block walks")
		_check(owner.voice.recordings[owner._lines[0]].resource_path.ends_with("_dog.ogg"), "talk about dog")
	_check(traffic.get_child_count() <= traffic.LIMIT, "bounded population")
	_check(crossing != null, "Polk crossing")
	if crossing:
		# Only the scripted vehicle should control when this lane is clear.
		var street := city.get_node("StreetTraffic")
		var mode := street.process_mode
		street.process_mode = Node.PROCESS_MODE_DISABLED
		await _crossing(city, traffic, crossing)
		street.process_mode = mode
	city.focus = HYDE
	await _ticks(90)
	_check(not is_instance_valid(crossing), "old district actors released")
	_check(traffic.get_child_count() >= 10, "Hyde populated")
	var portal := Node3D.new()
	portal.add_to_group(&"enterable_interior")
	portal.position = Vector3(HYDE.x, city.ground_height(HYDE), HYDE.y)
	var walker: Walker = traffic.get_child(0)
	var sidewalk := StaticBody3D.new()
	var surface := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3, 0.2, 3)
	surface.shape = box
	sidewalk.add_child(surface)
	sidewalk.position = walker.position + Vector3.UP * 0.45
	traffic._refresh = 1.0
	city.add_child(sidewalk)
	city.add_child(portal)
	await physics_frame
	_check(walker.position.y >= sidewalk.position.y + 0.09, "walkers clear new pavement on the first tick")
	sidewalk.free()
	await _ticks(145)
	var pair := traffic.get_children().filter(func(p): return p.portal != null)
	_check(pair.size() == 2, "late portal receives a pair")
	if pair.size() == 2:
		_check(pair[0].model_index != pair[1].model_index, "friends have distinct faces")
	for person in pair:
		_check(portal.to_local(person.global_position).x > 1.9, "door landing clear")
		_check(person.voice.recordings[person._lines[0]].resource_path.ends_with("_door.ogg"), "doorway chat")
		_check(person.voice.recordings.has("You still up for coffee?") and
			person.voice.recordings.has("Yeah, give me a minute."), "both sides of ambient chat")
	portal.free()
	await _ticks(65)
	_check(not traffic.get_children().any(func(p): return p.portal != null), "portal unload")
	await _distant_routine(city)
	await _distant_obstacles(city)
	city.free()
	await process_frame
	print("Foot traffic: ", "failed" if failed else "passed")
	quit(int(failed))


func _distant_routine(city: Node3D) -> void:
	var person := Walker.new()
	person.path = PackedVector2Array([HYDE, HYDE + Vector2.RIGHT * 8])
	person.ground_height = city.ground_height
	person.position = Vector3(HYDE.x, city.ground_height(HYDE) + 0.03, HYDE.y)
	person.configure(Cast.STREET[0])
	person.add_to_group(&"dog_walker")
	city.add_child(person)
	var meshes := person.find_children("*", "MeshInstance3D", true, false)
	var shadows := meshes.map(func(mesh): return mesh.cast_shadow)
	person.update_distance(50.0 * 50.0)
	await _ticks(Walker.MOTION_TICKS * 2)
	_check(person.route_motion, "distant grounded block walker uses route placement")
	await _ticks(Walker.MOTION_TICKS)
	var total := 0.0
	var skipped := 0
	for i in Walker.MOTION_TICKS:
		await physics_frame
		total += person.motion_step_delta
		skipped += int(person.motion_step_delta == 0.0)
	_check(skipped == Walker.MOTION_TICKS - 1 and absf(total - Walker.MOTION_TICKS / 60.0) < 0.0001, "distant routine steps accumulate time (skipped %d, dt %.5f)" % [skipped, total])
	var start := person.global_position
	person._pause = 0.0
	await _ticks(12)
	var travel := person.global_position.x - start.x
	_check(absf(travel - person.pace * 12.0 / 60.0) < 0.002, "distant route preserves walking pace (travel %.4f)" % travel)
	var dog := person.get_node("Dog") as Node3D
	var dog_xz := Vector2(dog.global_position.x, dog.global_position.z)
	_check(is_equal_approx(dog.global_position.y, person.route_floor(dog_xz)), "distant dog follows route grade")
	_check(not meshes.is_empty() and meshes.all(func(mesh): return mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF), "distant walker and dog shadows off")
	person.shot_reaction(&"leg", 1.0)
	await _ticks(2)
	_check(not person.route_motion and person._limp < 5.0, "distant injured walker stays on full physics")
	person._limp = 0.0
	person._say(Walker.State.WARN, "", 1.0)
	await _ticks(2)
	_check(is_equal_approx(person.motion_step_delta, 1.0 / 60.0), "distant non-routine walker stays on full physics")
	_check(not person.route_motion and dog.get_node("Leash").visible, "full physics restores dog leash")
	person.update_distance(0.0)
	_check(meshes.map(func(mesh): return mesh.cast_shadow) == shadows, "near walker and dog shadows restored")
	person.state = Walker.State.ROUTINE
	person.ground_height = Callable()
	person.update_distance(50.0 * 50.0)
	await _ticks(2)
	_check(not person.route_motion and is_equal_approx(person.motion_step_delta, 1.0 / 60.0), "missing route height keeps full physics")
	person.free()


func _distant_obstacles(city: Node) -> void:
	var course := Node3D.new()
	course.position = Vector3(HYDE.x, 150, HYDE.y)
	city.add_child(course)
	_obstacle(course, Vector3(0, -0.1, 0), Vector3(10, 0.2, 10))
	var person := Walker.new()
	person.path = PackedVector2Array([HYDE, HYDE + Vector2(0, -3)])
	person.ground_height = func(_xz): return course.position.y
	person.configure(Cast.STREET[0])
	person.add_to_group(&"dog_walker")
	person.position.y = 0.03
	course.add_child(person)
	person.update_distance(50.0 * 50.0)
	await _ticks(12)
	_check(person.route_motion, "obstacle course uses distant route placement")
	var dog := person.get_node("Dog") as Node3D
	dog.global_position = person.global_position
	_obstacle(course, Vector3(-0.60, 0.36, -1.5), Vector3(0.20, 0.72, 4))
	_obstacle(course, Vector3(0, 0.45, -1.4), Vector3(2, 0.90, 0.20))
	person._pause = 0.0
	var nearest := 0.0
	var dog_left := 0.0
	var reversed := false
	for i in 72:
		await physics_frame
		nearest = minf(nearest, person.position.z)
		dog_left = minf(dog_left, dog.global_position.x - course.position.x)
		reversed = reversed or person.direction < 0
	_check(nearest < -0.65 and nearest >= -1.03 and reversed, "distant walker turns rather than entering a world obstacle")
	_check(dog_left < -0.20 and dog_left >= -0.34, "distant dog stays clear of a world obstacle along its flank")
	course.free()


func _obstacle(parent: Node3D, center: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = center
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	parent.add_child(body)


func _crossing(city: Node, traffic: Node, person: Walker) -> void:
	var middle := (person.path[1] + person.path[2]) * 0.5
	var car := CharacterBody3D.new()
	car.collision_layer = 4
	car.position = Vector3(middle.x, city.ground_height(middle) + 0.8, middle.y)
	var body := CollisionShape3D.new()
	body.shape = BoxShape3D.new()
	car.add_child(body)
	city.add_child(car)
	await _ticks(2)
	_check(not person._safe_to_cross(), "vehicle blocks crossing")
	var along := person.path[1].direction_to(person.path[2]).orthogonal()
	car.position += Vector3(along.x, 0, along.y) * 18
	car.velocity = Vector3(-along.x, 0, -along.y) * 8
	await _ticks(2)
	_check(not person._safe_to_cross(), "approaching vehicle blocks crossing")
	car.velocity *= -1
	_check(person._safe_to_cross(), "receding vehicle clears crossing")
	car.free()
	await _ticks(2)
	_check(person._safe_to_cross(), "clear lane releases pedestrian")
	var stepped_off := false
	for i in 870:
		await physics_frame
		if not is_instance_valid(person):
			break
		_check(is_equal_approx(person.motion_step_delta, 1.0 / 60.0), "crossing walker stays on full physics")
		if Vector2(person.position.x, person.position.z).distance_to(middle) < 1:
			stepped_off = true
			break
	_check(stepped_off, "walked through the junction")
	_check(traffic.get_child_count() <= traffic.LIMIT, "no duplicate streaming")


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _check(ok: bool, label: String) -> void:
	if not ok:
		push_error(label)
		failed = true
