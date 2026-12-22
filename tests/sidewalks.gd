extends SceneTree

const SF := preload("res://scenes/world/sf_world.tscn")
const POLK := Vector2(-2379.98, -147.56)
const HILL := Vector2(-1849, -534)
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		push_error(label)
		failed = true


func _run() -> void:
	var world := SF.instantiate()
	world.focus = POLK
	root.add_child(world)
	if not world.has_node("Sidewalks"):
		push_error("Sidewalk kit failed to load")
		quit(1)
		return
	var stream := world.get_node("Sidewalks")
	var first := []
	for location in [POLK, HILL, Vector2.ZERO, POLK]:
		world.focus = location
		for i in 28:
			await process_frame
		await physics_frame
		await physics_frame
		_check(stream.get_child_count() <= 45, "bounded cache")
		var positions := []
		var kinds := {}
		var batched := 0
		var posts := 0
		var probe := PhysicsPointQueryParameters3D.new()
		probe.collision_mask = 1
		var roads: Array = world.roads_in(Rect2(location - Vector2(110, 110), Vector2(220, 220)))
		for body in stream.find_children("*", "StaticBody3D", true, false):
			_check(body.collision_layer == 1 and body.collision_mask == 0, "world collision")
		for tile in stream.get_children():
			_check(tile is StaticBody3D and tile.find_children("*", "StaticBody3D", true, false).is_empty(), "one collider body per tile")
			var fixtures := 0
			var rendered := 0
			for node in tile.get_children():
				if node is MeshInstance3D and node.mesh == stream._meshes[stream.TREE]:
					probe.position = node.global_transform * Vector3(0.2, 1.5, 0.21)
					var hits := root.world_3d.direct_space_state.intersect_point(probe)
					_check(hits.any(func(hit): return hit.collider == tile), "leaning trunk solid at torso height")
					var gap: float = location.distance_to(Vector2(node.position.x, node.position.z))
					_check((node.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF) == (gap <= stream.SHADOW_RANGE), "tree shadows follow focus")
				if node is MeshInstance3D and node.mesh in stream._meshes:
					rendered += 1
				elif node is MultiMeshInstance3D and node.multimesh.mesh in stream._meshes:
					batched += 1
					rendered += node.multimesh.instance_count
					_check(node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "small batches do not cast shadows")
				if not node is CollisionShape3D:
					continue
				fixtures += 1
				var foot: Vector3 = node.transform * (Vector3.DOWN * node.shape.size.y * 0.5)
				var p := Vector2(foot.x, foot.z)
				_check(p.distance_to(location) < 420, "previous district unloaded")
				if p.distance_to(location) > 100:
					continue
				kinds[node.shape] = true
				_check(absf(foot.y - world.ground_height(p)) < 0.05, "fixture grounded")
				for line: PackedVector2Array in roads:
					for j in range(1, line.size()):
						var nearest := Geometry2D.get_closest_point_to_segment(p, line[j - 1], line[j])
						_check(p.distance_to(nearest) > 6.1, "parking and crossing clear")
				positions.append(p)
			_check(rendered == fixtures, "fixture batching keeps every visible placement")
			posts += tile.get_shape_owners().size() - fixtures
		if location == Vector2.ZERO:
			_check(positions.is_empty(), "Ferry plaza reserved")
		else:
			print(location, ": ", positions.size(), " nearby fixtures")
			_check(positions.size() >= 32 and kinds.size() >= 7, "varied street frontage")
			if location == POLK:
				_check(batched > 0 and posts > 0, "Polk batches props and retains awning posts on tile bodies")
				if first.is_empty():
					first = positions
				else:
					_check(positions == first, "same layout after return")
	world.free()
	quit(int(failed))
