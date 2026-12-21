extends Node3D

# Each station describes distance aft, half beam, keel and deck height (metres).
const HULL := [
	Vector4(-3.4, 0.05, 0.52, 0.82), Vector4(-2.7, 0.61, -0.04, 0.77),
	Vector4(-1.6, 1.04, -0.36, 0.67), Vector4(-0.5, 1.16, -0.42, 0.62),
	Vector4(1.6, 1.14, -0.36, 0.57), Vector4(2.9, 0.99, -0.29, 0.48)
]


static func finish(tint: Color, glow := false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = preload("res://assets/textures/metal/diff.jpg")
	mat.albedo_color = tint
	mat.uv1_triplanar = true
	mat.normal_enabled = true
	mat.normal_texture = preload("res://assets/textures/metal/nor_gl.png")
	mat.normal_scale = 0.18
	mat.roughness_texture = preload("res://assets/textures/metal/rough.jpg")
	mat.roughness = 0.46
	mat.metallic_texture = preload("res://assets/textures/metal/metal.jpg")
	mat.metallic = 0.43
	if glow:
		mat.emission_enabled = true
		mat.emission = tint
		mat.emission_energy_multiplier = 4.0
	return mat


func build(livery: Color) -> void:
	var paint := finish(livery)
	var graphite := finish(Color("#253444"))
	var ivory := finish(Color("#ede6d1"))
	var ice := finish(Color("#58e4ff"), true)
	_loft(HULL, paint)
	var seam := []
	for s in HULL:
		seam.append(Vector4(s.x, s.y + 0.016, s.w - 0.18, s.w - 0.11))
	_loft(seam, ivory)
	_loft([Vector4(-1.8, 0.53, 0.61, 0.71), Vector4(-0.84, 0.86, 0.61, 1.34),
		Vector4(0.2, 0.89, 0.56, 1.05), Vector4(1.88, 0.82, 0.54, 0.68)], graphite)
	_loft([Vector4(-1.62, 0.61, 0.78, 0.8), Vector4(-0.85, 0.88, 1.28, 1.39),
		Vector4(0.43, 0.88, 0.88, 1.04), Vector4(1.38, 0.79, 0.69, 0.72)], finish(Color("#4f93a5")))
	for side in [-1, 1]:
		var x: float = side * 0.96
		_loft([Vector4(-1.35, 0.05, 0.62, 0.83), Vector4(0.1, 0.14, 0.59, 0.88),
			Vector4(2.55, 0.1, 0.47, 0.56)], ivory).position.x = x
		var lamp := finish(Color("#ff2c32" if side < 0 else "#00ef92"), true)
		_loft([Vector4(-0.56, 0.04, 0.79, 0.85), Vector4(0.13, 0.06, 0.82, 0.89)], lamp).position.x = x
		for ring in 3:
			var jet := CylinderMesh.new()
			jet.top_radius = [0.235, 0.19, 0.15][ring]
			jet.bottom_radius = jet.top_radius
			jet.height = [0.42, 0.08, 0.06][ring]
			var nozzle := MeshInstance3D.new()
			nozzle.mesh = jet
			nozzle.material_override = ice if ring == 1 else graphite
			add_child(nozzle)
			nozzle.rotation.x = PI / 2
			nozzle.position = Vector3(side * 0.58, 0.23, [2.96, 3.17, 3.21][ring])
	_loft([Vector4(1.46, 0.61, 0.54, 0.73), Vector4(2.65, 0.75, 0.49, 0.57)], graphite)
	for i in 5:
		var z := 1.62 + i * 0.18
		var y := 0.72 - i * 0.024
		_loft([Vector4(z, 0.51, y - 0.03, y), Vector4(z + 0.06, 0.51, y, y + 0.03)], paint)


func _loft(stations: Array, material: Material) -> MeshInstance3D:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var previous := PackedVector3Array()
	for s: Vector4 in stations:
		var section := PackedVector3Array()
		for p in [Vector2(-0.88, 1), Vector2(0.88, 1), Vector2(1, 0.87), Vector2(0.87, 0.32),
				Vector2(0.34, 0), Vector2(-0.34, 0), Vector2(-0.87, 0.32), Vector2(-1, 0.87)]:
			section.append(Vector3(p.x * s.y, lerpf(s.z, s.w, p.y), s.x))
		if not previous.is_empty():
			for a in section.size():
				var b := (a + 1) % section.size()
				for v in [previous[a], previous[b], section[b], section[b], section[a], previous[a]]:
					surface.add_vertex(v)
		if previous.is_empty() or s == stations.back():
			if previous.is_empty():
				section.reverse()
			for i in range(1, section.size() - 1):
				for v in [section[0], section[i], section[i + 1]]:
					surface.add_vertex(v)
			if previous.is_empty():
				section.reverse()
		previous = section
	surface.generate_normals()
	var part := MeshInstance3D.new()
	part.mesh = surface.commit()
	part.material_override = material
	add_child(part)
	return part
