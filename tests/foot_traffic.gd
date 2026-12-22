extends SceneTree

const SF := preload("res://scenes/world/sf_world.tscn")
const Walker := preload("res://scripts/npc/pedestrian.gd")
const Traffic := preload("res://scripts/npc/foot_traffic.gd")
const POLK := Vector2(-2379.98, -147.56)
const HYDE := Vector2(-2177.25, -716.55)
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var city := SF.instantiate()
	city.focus = POLK
	root.add_child(city)
	var traffic := city.get_node("FootTraffic")
	for profile in Traffic.Cast.BAR.values():
		for topic in ["ships", "band"]:
			var lines := Traffic.Dialogue.walker(profile[0], topic)
			_check(lines.values()[0].resource_path.ends_with("_" + topic + ".ogg")
				and lines.values()[1].resource_path.ends_with("_" + topic + "_back.ogg"), "night visitor lines")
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
	city.free()
	await process_frame
	print("Foot traffic: ", "failed" if failed else "passed")
	quit(int(failed))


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
