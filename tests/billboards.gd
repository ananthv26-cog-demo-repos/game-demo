extends SceneTree

const SF := preload("res://scenes/world/sf_world.tscn")
const Boards := preload("res://scenes/props/billboards.gd")
var world := SF.instantiate()
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	if not ok:
		failures += 1
		push_error(reason)


func _run() -> void:
	root.add_child(world)
	world.clock.seconds_per_second = 0
	for district in world.data.districts:
		world.focus = district.position
		var path: String = "Districts/" + district.id
		var deadline := Time.get_ticks_msec() + 20000
		while not world.has_node(path) and Time.get_ticks_msec() < deadline:
			await process_frame
		await process_frame
		_check(world.has_node(path), path + " loaded")
		var count := 0
		for site in Boards.POSTERS + Boards.BULLETINS:
			if world.data.district_at(site[1]).id != district.id:
				continue
			count += 1
			var sign := world.get_node_or_null(path + "/" + site[0]) as Node3D
			_check(sign != null, "missing billboard: " + site[0])
			if sign:
				_test_site(sign)
				if site in Boards.POSTERS:
					_check(not _hit_center(sign, 1.7), sign.name + " walk between posts")
					_check(_hit_center(sign, 3.27), sign.name + " cross braces are solid")
		_check(count > 0, "no placements in " + district.id)
		for sign in get_nodes_in_group(&"sf_billboard"):
			var point := Vector2(sign.position.x, sign.position.z)
			_check(world.get_node("Districts").is_ancestor_of(sign), "orphan billboard")
			_check(world.data.district_at(point).id == sign.get_parent().name, "incorrect district")
	world.free()
	_check(get_nodes_in_group(&"sf_billboard").is_empty(), "billboards released with city")
	print("Billboard suite: %d failures." % failures)
	quit(int(failures > 0))


func _hit_center(sign: Node3D, height: float) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(
		sign.to_global(Vector3(0, height, 0.6)), sign.to_global(Vector3(0, height, -0.6)), 1)
	var hit := sign.get_world_3d().direct_space_state.intersect_ray(ray)
	return not hit.is_empty() and sign.is_ancestor_of(hit.collider)


func _test_site(sign: Node3D) -> void:
	var p := Vector2(sign.position.x, sign.position.z)
	_check(is_equal_approx(sign.position.y, world.ground_height(p)), sign.name + " ground contact")
	var faces: Array[MeshInstance3D] = []
	var screens := 0
	for child in sign.get_children():
		if child is MeshInstance3D and child.mesh.size.x > 2:
			faces.append(child)
	_check(faces.size() == 2, sign.name + " has two faces")
	if faces.size() != 2:
		return
	_check(faces[0].basis.z.dot(faces[1].basis.z) < -0.99, sign.name + " opposite directions")
	_check(faces[0].mesh.material != faces[1].mesh.material, sign.name + " distinct ads")
	for face in faces:
		var mat := face.mesh.material as ShaderMaterial
		var art := mat.get_shader_parameter("print_map") as Texture2D
		_check(art != null, sign.name + " print")
		if art:
			var campaign := art.resource_path.get_file().get_basename()
			_check(mat.get_shader_parameter("screen") == (campaign in Boards.SCREENS),
				sign.name + " display type for " + campaign)
			if campaign in Boards.SCREENS:
				screens += 1
	if sign.name == &"FolsomSixth":
		_check(screens == 1, "Folsom mixes a vinyl print and an LED panel")
		_check(sign.get_node("ReverseSpill").light_color == Boards.SCREENS.chorus, "Chorus casts cyan light")
		_check(sign.get_node("Spill").light_color != Boards.SCREENS.chorus, "print stays warm")
	var edge: Vector2 = Vector2(sign.basis.x.x, sign.basis.x.z) * faces[0].mesh.size.x * 0.5
	var distance := INF
	for road in world.roads_in(Rect2(p - Vector2.ONE * 32, Vector2.ONE * 64)):
		for i in range(1, road.size()):
			var pair := Geometry2D.get_closest_points_between_segments(p - edge, p + edge, road[i-1], road[i])
			distance = minf(distance, pair[0].distance_to(pair[1]))
	_check(distance > 7 and distance < 20, sign.name + " roadside clearance")
	world.clock.set_time(0, 12 * 60)
	_check(sign.get_node("Spill").light_energy == 0, sign.name + " daylight")
	_check(sign.get_node("ReverseSpill").light_energy == 0, sign.name + " reverse daylight")
	for face in faces:
		_check(face.mesh.material.get_shader_parameter("night") == 0.0, sign.name + " day material")
	world.clock.set_time(0, 22 * 60)
	_check(sign.get_node("Spill").light_energy > 0, sign.name + " night lighting")
	_check(sign.get_node("ReverseSpill").light_energy > 0, sign.name + " reverse night")
	for face in faces:
		_check(face.mesh.material.get_shader_parameter("night") == 1.0, sign.name + " night material")
