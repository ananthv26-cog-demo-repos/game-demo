extends SceneTree

const City := preload("res://scenes/world/city_data.gd")
const Blocks := preload("res://scenes/world/districts/downtown_embarcadero/blocks.gd")
const WEST := Vector2(-250, 260)
const EAST := Vector2(-262, 260)
const FAR := Vector2(-2600, -900)

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failures += 1


func _run() -> void:
	var data := City.new()
	var blocks := Blocks.new(data)
	var parent := Node3D.new()
	root.add_child(parent)

	for i in 30:
		blocks.stream(parent, WEST)
		await process_frame
	_check_near(blocks, data, "Arrival")
	await _settle(blocks, parent, WEST)
	await physics_frame
	await physics_frame
	_check_solid(blocks, parent)

	# Crossing a cell adds at most one mesh or collider strip per frame.
	var parts := _parts(parent)
	for i in 600:
		blocks.stream(parent, EAST)
		var now := _parts(parent)
		_check(now - parts <= 1, "Crossing added %d nodes in one frame" % (now - parts))
		parts = now
		await process_frame

	# Leave and return while tiles are still on the worker.
	for i in 40:
		blocks.stream(parent, FAR if i % 2 else WEST)
		await process_frame
	await _settle(blocks, parent, WEST)
	_check_near(blocks, data, "Return")
	_check(parent.get_child_count() == blocks.tiles.values().filter(is_instance_valid).size(),
		"Every tile in the world is tracked")

	blocks.stream(parent, FAR)
	blocks.finish()
	parent.free()
	print("Downtown blocks: %d failures." % failures)
	quit(int(failures > 0))


func _settle(blocks: Blocks, parent: Node3D, focus: Vector2) -> void:
	var deadline := Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < deadline:
		blocks.stream(parent, focus)
		if blocks.pending.is_empty() and not blocks._tile:
			return
		await process_frame
	_check(false, "Tiles never finished streaming")


func _parts(parent: Node3D) -> int:
	var count := 0
	for tile in parent.get_children():
		if not tile.is_queued_for_deletion():
			count += tile.get_child_count()
	return count


func _check_near(blocks: Blocks, data: City, label: String) -> void:
	for x in range(-1, 2):
		for z in range(-1, 2):
			var cell := blocks.center + Vector2i(x, z)
			var tile = blocks.tiles.get(cell)
			_check(data.footprint_record(cell).is_empty() or tile and tile.complete(),
				"%s: tile %s is solid" % [label, cell])


func _check_solid(blocks: Blocks, parent: Node3D) -> void:
	var space := parent.get_world_3d().direct_space_state
	var buildings := 0
	for tile in blocks.tiles.values():
		if not tile or not tile.get_child_count():
			continue
		var faces: PackedVector3Array = tile.get_child(0).mesh.get_faces()
		var solid := 0
		for i in range(1, tile.get_child_count()):
			var strip: int = tile.get_child(i).shape.get_faces().size()
			_check(strip <= Blocks.STRIP * 3, "Strip of %d vertices exceeds the frame budget" % strip)
			solid += strip
		_check(solid == faces.size(), "Colliders cover every visible triangle")
		for i in range(0, faces.size(), 3):
			var middle := (faces[i] + faces[i + 1] + faces[i + 2]) / 3
			var normal := (faces[i + 2] - faces[i]).cross(faces[i + 1] - faces[i])
			if normal.length() < 20 or normal.normalized().y < 0.99:
				continue
			var ray := PhysicsRayQueryParameters3D.create(middle + Vector3.UP, middle + Vector3.DOWN, 1)
			_check(not space.intersect_ray(ray).is_empty(), "Roof at %s is solid" % middle)
			buildings += 1
	_check(buildings > 500, "Rays covered the district's roofs: %d" % buildings)
