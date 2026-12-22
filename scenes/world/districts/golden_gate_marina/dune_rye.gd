extends RefCounted

var rng := RandomNumberGenerator.new()
var material := ShaderMaterial.new()
var tuft: ArrayMesh


func plant(terrace: Node3D, park: Node3D) -> void:
	rng.seed = 4829
	material.shader = preload("dune_rye.gdshader")
	material.set_shader_parameter("blade", preload("res://assets/textures/presidio/meadow_diff.jpg"))
	material.set_shader_parameter("relief", preload("res://assets/textures/presidio/meadow_nor_gl.jpg"))
	material.set_shader_parameter("arm", preload("res://assets/textures/presidio/meadow_arm.jpg"))
	tuft = _tuft()
	for side in [-1, 1]:
		var bed: Array[Transform3D] = []
		for i in 86:
			var p := Vector3(side * rng.randf_range(2.07, 4.65), .595, rng.randf_range(.4, 1.05))
			bed.append(_root(p, rng.randf_range(.58, 1.37)))
		_patch(terrace, tuft, bed)

	# Leave a clear walk from the EV to West Beach and keep the service lane open.
	for patch in [Vector2(-6566, -1319), Vector2(-6540, -1319), Vector2(-6525, -1319),
			Vector2(-6566, -1330), Vector2(-6550, -1327), Vector2(-6520, -1290)]:
		var field: Array[Transform3D] = []
		for i in 340:
			var radius := rng.randf()
			var point: Vector2 = patch + Vector2.from_angle(rng.randf() * TAU) * radius * Vector2(7, 4)
			if absf(point.x - park.trail_x(point.y)) < 3.2:
				continue
			var p: Vector3 = park.site(point.x, point.y)
			field.append(_root(p, (.99 - .6 * radius) * rng.randf_range(.56, 1.44)))
		_patch(park, tuft, field)


func _root(p: Vector3, size: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * size), p)


func _patch(parent: Node3D, mesh: Mesh, plants: Array[Transform3D]) -> void:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.instance_count = plants.size()
	for i in plants.size():
		batch.set_instance_transform(i, plants[i])
	var field := MultiMeshInstance3D.new()
	field.multimesh = batch
	field.visibility_range_end = 61
	field.visibility_range_end_margin = 7
	field.extra_cull_margin = .35
	parent.add_child(field)


func _tuft() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(material)
	for blade in 25:
		var angle := rng.randf() * TAU
		var out := Vector3(sin(angle), 0, cos(angle))
		var across := out.cross(Vector3.UP)
		var root := out * rng.randf_range(.01, .17)
		var height := rng.randf_range(.24, .67)
		var width := rng.randf_range(.009, .022)
		var bend := rng.randf_range(.08, .44)
		var buff := rng.randf()
		for row in 4:
			var t := row / 3.
			var mid := root + Vector3.UP * (t * height - bend * t * t * .42) + out * bend * t * t
			for edge in 2:
				surface.set_uv(Vector2(float(edge), t))
				surface.set_color(Color(buff, 1, 1))
				surface.add_vertex(mid + across * width * (edge * 2 - 1) * (1. - t * .96))
			if row < 3:
				for index in [0, 1, 2, 2, 1, 3]:
					surface.add_index(blade * 8 + row * 2 + index)
	surface.generate_normals()
	surface.generate_tangents()
	return surface.commit()
