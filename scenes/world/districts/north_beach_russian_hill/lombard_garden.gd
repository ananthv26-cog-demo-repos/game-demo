extends RefCounted
## One rooted, instanced crown per planting, not one instance per leaf.

const Streets := preload("streets.gd")
const CULTIVARS := [Color("aebcff"), Color("f8a4ba"), Color("ffe9ce"), Color("b79be8")]
const LEAF := Vector2.ZERO
const BLOOM := Vector2.RIGHT
const BLADE := Vector2.DOWN
const SAGE := Vector2.ONE
const GOLDEN_ANGLE := 2.399963
var _surface := SurfaceTool.new()
var _vertex_count := 0
var _distant := PackedInt32Array()
var _rng := RandomNumberGenerator.new()


func bake(streets: Streets, path: Curve2D) -> Dictionary:
	_rng.seed = 2084
	var patches := {}
	for side: int in [-1, 1]:
		for i in 126:
			for j in 12:
				var x := 10.0 + i + _rng.randf_range(-0.35, 0.35)
				var z := side * (j + _rng.randf_range(0.15, 0.85))
				var p := Streets.TOP + Streets.EAST * x + Streets.HYDE * z
				var clearance := path.get_closest_point(p).distance_to(p)
				if clearance < 3.72:
					continue
				# Low edging at the brick; group colours in drifts rather than confetti.
				var low := clearance < 4.4 or _rng.randf() < 0.2
				var key := Vector2i(int(x / 24), int(low))
				if not patches.has(key):
					patches[key] = []
				var cultivar := floori(x / 7.0 + z * 0.15 + _rng.randf() * 0.5)
				var scale := _rng.randf_range(0.77, 1.28)
				var basis := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * scale)
				var origin := streets.at(p, 0.06)
				patches[key].append([Transform3D(basis, origin), CULTIVARS[posmod(cultivar, CULTIVARS.size())]])
	return {"patches": patches, "plants": [_hydrangea(), _border()]}


static func install(parent: Node3D, data: Dictionary) -> Mesh:
	var material := ShaderMaterial.new()
	material.shader = preload("lombard.gdshader")
	material.set_shader_parameter("botany", preload("res://assets/textures/lombard/botany.png"))
	material.set_shader_parameter("relief", preload("res://assets/textures/lombard/relief.jpg"))
	material.set_shader_parameter("dielectric", preload("res://assets/textures/interiors/dielectric.png"))
	var meshes: Array[ArrayMesh] = []
	for plant in data.plants:
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, plant.arrays, [], plant.lods)
		mesh.surface_set_material(0, material)
		meshes.append(mesh)
	for key: Vector2i in data.patches:
		var plants: Array = data.patches[key]
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.use_custom_data = true
		batch.mesh = meshes[key.y]
		batch.instance_count = plants.size()
		for i in plants.size():
			batch.set_instance_transform(i, plants[i][0])
			batch.set_instance_custom_data(i, plants[i][1])
		var patch := MultiMeshInstance3D.new()
		patch.name = ("Sage" if key.y else "Hydrangea") + str(key.x)
		patch.multimesh = batch
		patch.extra_cull_margin = 0.04
		patch.visibility_range_end = 165.0
		parent.add_child(patch)
	return meshes[1]


func _begin() -> void:
	_vertex_count = 0
	_distant = PackedInt32Array()
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)


func _finish() -> Dictionary:
	_surface.generate_tangents()
	return {"arrays": _surface.commit_to_arrays(), "lods": {0.035: _distant}}


func _hydrangea() -> Dictionary:
	_begin()
	for i in 8:
		var radial := Vector3.RIGHT.rotated(Vector3.UP, i * GOLDEN_ANGLE)
		var reach := sqrt(i / 8.0)
		var tip := radial * reach * 0.48 + Vector3.UP * (0.88 - reach * 0.36 + _rng.randf_range(-0.1, 0.1))
		var root := radial * reach * 0.16
		var stem := tip - root
		var axis := radial.cross(Vector3.UP)
		_strip(LEAF, root, tip, axis * 0.014, 0.0, 0.52, true)
		_strip(LEAF, root, tip, radial * 0.014, 0.0, 0.52, true)
		for pair in 3:
			var joint := root + stem * (0.27 + 0.29 * pair)
			for side: int in [-1, 1]:
				var dir := radial.rotated(Vector3.UP, side * 0.92 + pair * 1.54 + _rng.randf_range(-0.25, 0.25))
				var end := joint + dir * _rng.randf_range(0.26, 0.37) + Vector3.UP * (pair - 1) * 0.09
				_strip(LEAF, joint, end, dir.cross(Vector3.UP) * 0.20, 0.064, _rng.randf_range(0.48, 1.0))
		if i % 2 == 0:
			_corymb(tip)
	return _finish()


func _corymb(tip: Vector3) -> void:
	# Overlap sprays at different pitches around the flowering stem.
	for i in 10:
		var angle := _rng.randf() * TAU
		var outward := Vector3.UP.rotated(Vector3.RIGHT, sqrt(i / 10.0) * 1.75).rotated(Vector3.UP, i * GOLDEN_ANGLE)
		var across := outward.cross(Vector3.FORWARD).normalized().rotated(outward, angle)
		var centre := tip + outward * _rng.randf_range(0.075, 0.10)
		var span := across.cross(outward) * 0.078
		_strip(BLOOM, centre - span, centre + span, across * 0.16, 0.0, _rng.randf_range(0.68, 1.0))


func _border() -> Dictionary:
	_begin()
	for i in 20:
		var dir := Vector3.RIGHT.rotated(Vector3.UP, GOLDEN_ANGLE * i)
		var root := dir * _rng.randf_range(0.025, 0.15)
		var side := dir.cross(Vector3.UP)
		if i % 5 == 0:
			var tip := root + dir * 0.12 + Vector3.UP * _rng.randf_range(0.52, 0.78)
			_strip(SAGE, root, tip, side * 0.19, 0.0, 1.0)
		else:
			var tip := root + dir * _rng.randf_range(0.14, 0.52) + Vector3.UP * _rng.randf_range(0.14, 0.42)
			_strip(BLADE, root, tip, side * 0.37, 0.13, _rng.randf_range(0.55, 1.0))
	return _finish()


func _strip(tile: Vector2, start: Vector3, end: Vector3, width: Vector3, arch: float, light: float, stem := false) -> void:
	var steps := 2 if arch > 0 else 1
	var first := _vertex_count
	_vertex_count += 2 * (steps + 1)
	# At distance skip subpixel stems and flatten each curved leaf, retaining the cutout.
	if not stem:
		var last := _vertex_count - 2
		_distant.append_array([first, first + 1, last, last, first + 1, last + 1])
	for row in steps + 1:
		var t := float(row) / steps
		var centre := start.lerp(end, t) + Vector3.UP * 4 * arch * t * (1 - t)
		var tangent := end - start + Vector3.UP * 4 * arch * (1 - 2 * t)
		var shade := light * lerpf(0.3, 1.0, smoothstep(0, 0.42, centre.y))
		for col in 2:
			var uv := Vector2(0.496 + col * 0.008, 0.97 - t * 0.08) if stem else Vector2(col, 1.0 - t)
			_surface.set_uv((tile + uv * 0.998 + Vector2.ONE * 0.001) * 0.5)
			_surface.set_normal(tangent.cross(width).normalized())
			_surface.set_color(Color(shade, shade, shade))
			_surface.add_vertex(centre + width * (col - 0.5))
		if row > 0:
			var k := first + row * 2
			for index in [k - 2, k - 1, k, k, k - 1, k + 1]:
				_surface.add_index(index)
