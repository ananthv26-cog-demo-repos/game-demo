extends RefCounted

const Rig := preload("res://scenes/vehicles/ev_rig.gd")
const SCALE := Vector3(1.02, 1.22, 1.18)
const LETTERS := preload("res://assets/textures/signs/air_police.png")
static var _body: ArrayMesh
static var _hardware: ArrayMesh


static func body() -> ArrayMesh:
	if _body:
		return _body
	# Keep imported LODs. Never recolor or remove wheels on the shared EV mesh.
	var source := Rig.COUPE.instantiate()
	var part: MeshInstance3D = source.find_children("*", "MeshInstance3D", true, false)[0]
	_body = part.mesh.duplicate()
	_body.shadow_mesh = null
	source.free()
	for i in range(_body.get_surface_count() - 1, -1, -1):
		var mat := _body.surface_get_material(i) as StandardMaterial3D
		if mat.resource_name in Rig.WHEEL_PARTS:
			_body.surface_remove(i)
		elif mat.resource_name == "California Copper":
			var paint := ShaderMaterial.new()
			paint.shader = preload("res://shaders/air_livery.gdshader")
			paint.set_shader_parameter("paint", mat.albedo_texture)
			paint.set_shader_parameter("relief", mat.normal_texture)
			paint.set_shader_parameter("arm", mat.metallic_texture)
			paint.set_shader_parameter("letters", LETTERS)
			_body.surface_set_material(i, paint)
	return _body


static func hardware() -> ArrayMesh:
	if _hardware:
		return _hardware
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Section rings: radius, height, material band (0 alloy, 1 lift, 2 beacon, 3 stencil, 4 lamp).
	for x in [-1.06, 1.06]:
		for z in [-1.75, 1.55]:
			_loft(surface, Vector3(x, 0, z), Vector2(0.52, 0.56), 1.0, [
				[0.001, 0.13, 0], [0.32, 0.10, 0], [0.44, 0.16, 0], [0.52, 0.16, 1],
				[0.61, 0.025, 0], [0.72, -0.02, 0], [0.87, 0.01, 2], [0.93, 0.10, 0],
				[0.97, 0.16, 0], [1.0, 0.25, 0], [1.0, 0.42, 2], [0.94, 0.53, 0],
				[0.86, 0.57, 0], [0.87, 0.61, 0], [0.77, 0.75, 0], [0.68, 0.84, 0],
				[0.62, 0.86, 0], [0.57, 0.84, 1], [0.001, 0.85, 0],
			])
	_loft(surface, Vector3.ZERO, Vector2(0.85, 2.07), 0.36, [
		[0.001, 0.025, 0], [0.82, 0.025, 3], [0.92, 0.065, 0], [1.0, 0.21, 0],
	])
	_loft(surface, Vector3(0, 0, 0.08), Vector2(0.87, 0.20), 0.4, [
		[0.001, 1.27, 0], [0.84, 1.27, 0], [1.0, 1.48, 0], [1.0, 1.65, 2],
		[0.91, 1.68, 0], [0.001, 1.68, 0],
	])
	_loft(surface, Vector3(0, 0, -1.68), Vector2(0.22, 0.22), 1.0, [
		[0.001, -0.12, 0], [0.64, -0.12, 4], [0.74, -0.11, 0], [1.0, 0.04, 0],
	])
	surface.generate_normals()
	surface.generate_tangents()
	surface.index()
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/air_hardware.gdshader")
	material.set_shader_parameter("metal", preload("res://assets/textures/metal/diff.jpg"))
	material.set_shader_parameter("relief", preload("res://assets/textures/metal/nor_gl.png"))
	material.set_shader_parameter("rough", preload("res://assets/textures/metal/rough.jpg"))
	material.set_shader_parameter("metallic_map", preload("res://assets/textures/metal/metal.jpg"))
	material.set_shader_parameter("letters", LETTERS)
	surface.set_material(material)
	_hardware = surface.commit()
	return _hardware


static func _loft(st: SurfaceTool, origin: Vector3, radii: Vector2, exponent: float, profile: Array) -> void:
	const SIDES := 32
	for j in range(1, profile.size()):
		for i in SIDES:
			for corner in [0, 1, 2, 2, 1, 3]:
				var u := float(i + corner % 2) / SIDES
				var ring: Array = profile[j - 1 if corner < 2 else j]
				var p := Vector2.from_angle(u * TAU)
				p = p.sign() * Vector2(pow(absf(p.x), exponent), pow(absf(p.y), exponent))
				p *= radii * ring[0]
				st.set_uv(Vector2(u * 3.0, ring[0] + ring[1]))
				st.set_uv2(Vector2(profile[j][2], 0))
				st.add_vertex(origin + Vector3(p.x, ring[1], p.y))
