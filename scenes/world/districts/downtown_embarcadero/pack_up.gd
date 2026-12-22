extends "kit.gd"

const DURATION := 30
const FADE_SECONDS := 0.45


func close(focus: Vector2) -> void:
	var frame := parent.get_node("Frame") as Node3D
	var counter := parent.get_node("Counter") as Node3D
	var rng := RandomNumberGenerator.new()
	rng.seed = 2504 + parent.get_index()
	var delay := rng.randf_range(0.25, 5.5)
	var route := _exit_direction(focus)
	var seller: MarketLocal
	for node in parent.find_children("*", "CharacterBody3D", true, false):
		var person := node as MarketLocal
		if not person or not person.is_in_group("npc"):
			continue
		person.close_market()
		if person.role == "farmer":
			seller = person
		else:
			_depart(person, route, rng.randf_range(0.1, 2.2), rng.randf_range(12, 21))

	# Roll up the price tags and banners before telescoping the frame.
	for label: MeshInstance3D in parent.find_children("*", "MeshInstance3D", true, false):
		if not label.mesh is QuadMesh:
			continue
		var roll := label.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS).set_parallel()
		roll.tween_property(label, "scale:y", 0.001, 0.65).set_delay(delay * 0.18)
		roll.tween_property(label, "position:y", label.mesh.size.y / 2, 0.65).as_relative().set_delay(delay * 0.18)
	for lamp_node in frame.find_children("*", "OmniLight3D", false, false):
		lamp_node.create_tween().tween_property(lamp_node, "light_energy", 0.0, 1.8).set_delay(delay)

	var fold := parent.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS).set_trans(Tween.TRANS_SINE)
	fold.tween_interval(delay)
	fold.tween_callback(_release.bind(counter))
	fold.tween_property(counter, "scale:y", 0.45, 1.6)
	fold.parallel().tween_property(counter, "position:z", -0.35, 1.6)
	fold.tween_callback(_release.bind(frame))
	fold.tween_property(frame, "scale", Vector3(0.27, 0.84, 0.27), 1.4)
	fold.parallel().tween_property(counter, "scale:x", 0.31, 1.4)
	fold.tween_property(frame, "scale:y", 0.14, 1.5)
	fold.parallel().tween_property(counter, "position:z", -1.06, 1.5)
	fold.parallel().tween_property(counter, "position:y", 0.44, 1.5)

	# Only staffed booths roll out. Distant loads wait at the collection point.
	var truck := Node3D.new()
	truck.name = "HandTruck"
	parent.add_child(truck)
	truck.rotation.y = atan2(-route.x, -route.z) - parent.global_rotation.y
	truck.scale.y = 0.001
	_build_truck(truck)
	fold.parallel().tween_property(truck, "scale:y", 1.0, 1.5)
	fold.tween_callback(frame.queue_free)
	fold.tween_callback(counter.queue_free)
	var departure := rng.randf_range(12, 13)
	var travel := rng.randf_range(10, 14)
	if seller:
		fold.tween_callback(seller.collect.bind(truck, route))
		_depart(seller, route, departure, travel)
	_fade(truck, departure + travel)
	truck.create_tween().tween_callback(truck.queue_free).set_delay(departure + travel)


func _exit_direction(focus: Vector2) -> Vector3:
	var row := parent.get_parent() as Node3D
	var observer := row.to_local(Vector3(focus.x, row.global_position.y, focus.y))
	if absf(parent.basis.x.z) > 0.5:
		# Walk inland from the pier, never towards open water.
		if parent.position.z < -50 or parent.position.z >= observer.z:
			return row.global_basis.z
		return -row.global_basis.z
	return row.global_basis.x * (-1 if parent.position.x < observer.x else 1)


func _release(group: Node3D) -> void:
	for body in group.find_children("*", "StaticBody3D", false, false):
		body.free()


func _depart(person: MarketLocal, route: Vector3, delay: float, travel: float) -> void:
	var walk := person.create_tween()
	walk.tween_interval(delay)
	walk.tween_callback(person.leave.bind(route))
	_fade(person, delay + travel)
	walk.tween_interval(travel)
	walk.tween_callback(person.queue_free)


func _fade(node: Node3D, end: float) -> void:
	var fade := node.create_tween().set_parallel()
	for mesh in node.find_children("*", "GeometryInstance3D", true, false):
		fade.tween_property(mesh, "transparency", 1.0, FADE_SECONDS).set_delay(end - FADE_SECONDS)


func _build_truck(truck: Node3D) -> void:
	parent = truck
	part(METAL, Vector3(0, 0.17, 0), Vector3(0.91, 0.075, 0.81), INK)
	for side in [-1, 1]:
		for end in [-1, 1]:
			part(HIDE, Vector3(side * 0.36, 0.09, end * 0.29), Vector3(0.18, 0.065, 0.18),
				"231d22", "round", Vector3(0, 0, PI / 2))
		beam(Vector3(side * 0.32, 0.17, 0.39), Vector3(side * 0.32, 1, 0.47), 0.041)
	part(METAL, Vector3(0, 1, 0.47), Vector3(0.69, 0.046, 0.046), INK)
	part(OAK, Vector3(0, 0.46, 0), Vector3(0.84, 0.51, 0.73), "b49d77")
	for i in 4:
		part(OAK, Vector3(0, 0.26 + i * 0.13, 0), Vector3(0.87, 0.1, 0.76), "d8bd8e")
	part(HIDE, Vector3(0, 0.8, 0), Vector3(0.87, 0.18, 0.7), "445b53")
	for x in [-0.27, 0.27]:
		part(HIDE, Vector3(x, 0.56, 0), Vector3(0.054, 0.68, 0.78), INK)
	finish()
