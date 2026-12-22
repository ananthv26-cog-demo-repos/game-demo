extends RefCounted

const CityData := preload("res://scenes/world/city_data.gd")
const TOP := Vector2(-2194.49, -819.92)
const BASE := Vector2(-2049.57, -843.73)
const HYDE := Vector2(-0.163578, -0.98653)
const EAST := Vector2(-HYDE.y, HYDE.x)
const ASPHALT_HALF_WIDTH := CityData.ASPHALT_HALF_WIDTH
const ASPHALT_DIFF := preload("res://assets/textures/asphalt/diff.jpg")
const ASPHALT_NOR := preload("res://assets/textures/asphalt/nor_gl.png")
const ASPHALT_ARM := preload("res://assets/textures/asphalt/arm.jpg")
const BRICK_DIFF := preload("res://assets/textures/factory_brick/diff.jpg")
const BRICK_NOR := preload("res://assets/textures/factory_brick/nor_gl.jpg")
const BRICK_ARM := preload("res://assets/textures/factory_brick/arm.jpg")
const STEEL_MAP := preload("res://assets/textures/metal/metal.jpg")
var data: CityData
var _road_materials := {}
var _wetness := 0.0
var _planting_material: StandardMaterial3D


func _init(city: CityData) -> void:
	data = city


func crooked() -> Curve2D:
	# DataSF splits Lombard at the mouth of the alley halfway down.
	var bends := PackedVector2Array()
	var lower := PackedVector2Array()
	for path in data.roads_in(Rect2(TOP - Vector2(1, 40), Vector2(148, 70))):
		if path.size() > 8 and path[-1].is_equal_approx(TOP):
			bends = path.duplicate()
		if path.size() > 8 and path[0].is_equal_approx(BASE):
			lower = path.duplicate()
	bends.reverse()
	lower.reverse()
	bends.append_array(lower.slice(1))
	# Round the survey's polyline corners to leave room for a long wheelbase.
	for iteration in 3:
		var rounded := PackedVector2Array([TOP])
		for i in range(1, bends.size()):
			rounded.append(bends[i - 1].lerp(bends[i], 0.25))
			rounded.append(bends[i - 1].lerp(bends[i], 0.75))
		rounded.append(BASE)
		bends = rounded
	var curve := Curve2D.new()
	curve.bake_interval = 0.4
	for point in bends:
		curve.add_point(point)
	return curve


func line(start: Vector2, end: Vector2) -> Curve2D:
	var path := Curve2D.new()
	path.add_point(start)
	path.add_point(end)
	return path


func at(p: Vector2, lift := 0.0) -> Vector3:
	return Vector3(p.x, data.height_at(p) + lift, p.y)


func road_arrays(curve: Curve2D, brick := false, cable := false) -> Dictionary:
	const BIAS_LENGTH := 4.0
	var entrance := CityData.BrickEntry.new() if brick else null
	var biased_rows := PackedVector3Array()
	var edges: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var length := curve.get_baked_length()
	var start := 0.0
	var mouth_north := 0.0
	if brick:
		# The survey starts on the tracks. Cut the straight approach at Hyde's
		# asphalt edge, with a 2 cm overlap to seal the independently sampled meshes.
		var approach := TOP.direction_to(curve.sample_baked(5))
		start = (ASPHALT_HALF_WIDTH - 0.02) / approach.dot(EAST)
		mouth_north = (curve.sample_baked(start) - TOP).dot(HYDE) + 3.0
	# West Lombard's shoulder bridges terrain creases by 16 cm on a 2 m grid.
	var west_approach := not brick and curve.get_point_position(curve.point_count - 1).is_equal_approx(TOP)
	var spacing := 0.55 if brick else (1.0 if west_approach else 2.0)
	var steps := ceili((length - start) / spacing)
	var width := 8 if west_approach else 4
	var stride := 2 * width + 1
	# Save the regular grid before SurfaceTool reorders vertices for normals.
	var heights := PackedFloat32Array()
	for i in steps + 1:
		var s := lerpf(start, length, float(i) / steps)
		var entry := s - start
		var center := curve.sample_baked(s)
		var delta := curve.sample_baked(minf(length, s + 2)) - curve.sample_baked(maxf(0, s - 2))
		var side := Vector2(-delta.y, delta.x).normalized()
		if brick:
			# Square the mouth against Hyde, then follow the first bend.
			side = (-HYDE).slerp(side, smoothstep(0, 4, entry))
		var ease := smoothstep(0, 13, minf(entry, length - s))
		var deck := data.height_at(center) + 0.9 if brick else 0.0
		for j in stride:
			var x := float(j - width) if brick else (j - width) * ASPHALT_HALF_WIDTH / width
			var lateral := clampf(x, -3, 3) if brick else x
			var position := center + lateral * side
			if brick and lateral == -3 and entry < 9:
				# Flare the edge from the mouth until the bend takes over.
				# A straight approach must not leave and re-enter the deck.
				var north := (position - TOP).dot(HYDE)
				position += HYDE * maxf(0, mouth_north + 0.02 * entry - north)
			var point := at(position)
			if brick:
				# At the first bend the inner rows converge. Blend by eastward
				# distance there, not by the much longer centerline distance.
				var rise := (deck - point.y) * ease
				if lateral < 0 and entry < 15:
					var inside := smoothstep(0, 3, -lateral) * (1.0 - smoothstep(7, 15, entry))
					var run := (position - TOP).dot(EAST) - ASPHALT_HALF_WIDTH
					rise = lerpf(rise, 0.9 * smoothstep(0, 16, run), inside)
				point.y += 0.64 * rise
				if abs(x) == 4:
					point.y -= 1.4
			surface.set_uv(Vector2(x, s))
			var lift := 0.025 if brick else CityData.asphalt_lift(x)
			if brick:
				# The asphalt uses terrain collision. Keep the anti-flicker offset
				# visual only at the joint, then blend into the raised deck.
				var bias := lift * (1.0 - smoothstep(0, BIAS_LENGTH, entry))
				# Include the first unbiased row to close the last blended quad.
				if entry < BIAS_LENGTH + spacing:
					biased_rows.append(point + Vector3.UP * lift)
				surface.set_uv2(Vector2(bias, 0))
				lift -= bias
			else:
				heights.append(point.y + lift)
			surface.add_vertex(point + Vector3.UP * lift)
			if i > 0 and j > 0:
				var k := i * stride + j
				for index in [k - stride - 1, k - 1, k, k - stride - 1, k, k - stride]:
					surface.add_index(index)
					# The outermost columns are vertical skirts, not road.
					if k < biased_rows.size() and j > 1 and j < stride - 1:
						entrance.add_vertex(biased_rows[index])
			if brick and absf(x) == 3:
				edges[int(x > 0)].append(point + Vector3.UP * lift)
	surface.generate_normals()
	surface.generate_tangents()
	var road_data := {"deck": surface.commit_to_arrays()}
	if brick:
		road_data["entrance"] = entrance
		road_data["curbs"] = _curb_arrays(edges, (length - start) / steps)
	elif curve.point_count == 2:
		road_data["strip"] = CityData.AsphaltStrip.new(curve.get_point_position(0), curve.get_point_position(1), stride, heights)
	return road_data


func set_wetness(value: float) -> void:
	if _wetness == value:
		return
	_wetness = value
	for mat: ShaderMaterial in _road_materials.values():
		mat.set_shader_parameter("wetness", value)


func _road_material(brick: bool, cable: bool) -> ShaderMaterial:
	var key := (2 if brick else 0) + (1 if cable else 0)
	if _road_materials.has(key):
		return _road_materials[key]
	var mat := ShaderMaterial.new()
	mat.shader = preload("avenue.gdshader")
	mat.set_shader_parameter("diffuse", BRICK_DIFF if brick else ASPHALT_DIFF)
	mat.set_shader_parameter("bump", BRICK_NOR if brick else ASPHALT_NOR)
	mat.set_shader_parameter("arm", BRICK_ARM if brick else ASPHALT_ARM)
	mat.set_shader_parameter("steel", STEEL_MAP)
	mat.set_shader_parameter("finish", preload("res://assets/textures/metal/finishes.png"))
	mat.set_shader_parameter("wetness", _wetness)
	mat.set_shader_parameter("brick", brick)
	mat.set_shader_parameter("cable", cable)
	_road_materials[key] = mat
	return mat


func road_install(parent: Node3D, road_data: Dictionary, brick := false, cable := false) -> void:
	var road_mesh := MeshInstance3D.new()
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, road_data["deck"])
	road_mesh.mesh = mesh
	road_mesh.material_override = _road_material(brick, cable)
	parent.add_child(road_mesh)
	if brick:
		var entrance: CityData.BrickEntry = road_data["entrance"]
		data.brick_entries.append(entrance)
		road_mesh.tree_exiting.connect(func(): data.brick_entries.erase(entrance))
		_solid(road_mesh, road_data["deck"])
		_install_curbs(parent, road_data["curbs"])
	elif road_data.has("strip"):
		var strip: CityData.AsphaltStrip = road_data["strip"]
		data.asphalt_strips.append(strip)
		road_mesh.tree_exiting.connect(func(): data.asphalt_strips.erase(strip))


# Keep the tires on the raised deck. Without a lip, the chassis can balance
# on the vertical brick return with the suspension hanging over the garden.
func _curb_arrays(edges: Array[PackedVector3Array], step: float) -> Array:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var last := edges[0].size() - 1
	var inset := floori(10.0 / step)
	for side in 2:
		# End the left taper before the downhill straight. A car backing
		# around the first bend can otherwise ride up it nose first.
		var first := floori(8.5 / step) if side == 0 else 0
		var previous := PackedVector3Array()
		for i in range(first, last - inset + 1):
			var edge := edges[side][i]
			var across := edge - edges[1 - side][i]
			var run := mini(i - first, last - inset - i) * step
			var taper := smoothstep(0, 3, run)
			# A broad cap on the uphill side supports both front tires if
			# the nose is already over the edge, without lowering the face.
			var width := 0.2
			if side == 0:
				width = lerpf(1.4, width, smoothstep(16, 24, i * step))
			var outer := Vector3(across.x, 0, across.z).normalized() * width * taper
			var top := edge + Vector3.UP * 0.36 * taper
			var row := PackedVector3Array([edge, top, top + outer, edge + outer - Vector3.UP * 1.4])
			if side == 0:
				row.reverse()
			if not previous.is_empty():
				for j in 3:
					if row[j] != row[j + 1]:
						surface.add_vertex(previous[j])
						surface.add_vertex(row[j])
						surface.add_vertex(row[j + 1])
					if previous[j] != previous[j + 1]:
						surface.add_vertex(previous[j])
						surface.add_vertex(row[j + 1])
						surface.add_vertex(previous[j + 1])
			previous = row
	surface.generate_normals()
	surface.index()
	return surface.commit_to_arrays()


func _install_curbs(parent: Node3D, arrays: Array) -> void:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var curb := MeshInstance3D.new()
	curb.name = "RetainingCurbs"
	curb.mesh = mesh
	var concrete := ORMMaterial3D.new()
	concrete.uv1_triplanar = true
	concrete.albedo_texture = preload("res://assets/textures/concrete/diff.jpg")
	concrete.normal_enabled = true
	concrete.normal_texture = preload("res://assets/textures/concrete/nor_gl.png")
	concrete.orm_texture = preload("res://assets/textures/concrete/arm.jpg")
	curb.material_override = concrete
	parent.add_child(curb)
	_solid(curb, arrays)


# `create_trimesh_collision` would read the mesh back from the GPU.
func _solid(visual: MeshInstance3D, arrays: Array) -> void:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var faces := PackedVector3Array()
	for index: int in arrays[Mesh.ARRAY_INDEX]:
		faces.append(points[index])
	var collider := CollisionShape3D.new()
	collider.shape = ConcavePolygonShape3D.new()
	collider.shape.set_faces(faces)
	var body := StaticBody3D.new()
	body.add_child(collider)
	visual.add_child(body)


func road(parent: Node3D, curve: Curve2D, brick := false, cable := false) -> void:
	road_install(parent, road_arrays(curve, brick, cable), brick, cable)


# Low-detail skirt beneath the shared 4 m terrain. From the summit the
# Telegraph Hill sightline is longer than the collision tile radius.
func ridgeline(parent: Node3D, ground: Material) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z in 77:
		for x in 124:
			var p := Vector2(-2750 + 16 * x, -1536 + 16 * z)
			surface.set_uv(p / 4)
			surface.add_vertex(at(p, -3.5))
			if z > 0 and x > 0:
				var k := z * 124 + x
				for i in [k - 125, k - 124, k - 1, k - 124, k, k - 1]:
					surface.add_index(i)
	surface.generate_normals()
	surface.generate_tangents()
	var horizon := MeshInstance3D.new()
	horizon.name = "DistantRidge"
	horizon.mesh = surface.commit()
	horizon.material_override = ground
	horizon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(horizon)


func flower_beds_arrays(curve: Curve2D) -> Array:
	var soil := SurfaceTool.new()
	soil.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 257:
		for j in 49:
			var p := TOP + (9 + i * 0.5) * EAST + (j * 0.5 - 12) * HYDE
			var d := curve.get_closest_point(p).distance_to(p)
			var edge := smoothstep(2.8, 3.7, d)
			soil.set_uv(p / 3.0)
			soil.set_color(Color("987f66").lerp(Color("d3d7a5"), edge))
			soil.add_vertex(at(p, lerpf(-0.32, 0.12, edge)))
			if i > 0 and j > 0:
				var k := i * 49 + j
				for idx in [k - 50, k - 49, k, k - 50, k, k - 1]:
					soil.add_index(idx)
	soil.generate_normals()
	soil.generate_tangents()
	return soil.commit_to_arrays()


func flower_beds(parent: Node3D, curve: Curve2D) -> void:
	planting_install(parent, flower_beds_arrays(curve))


func hyde_park_arrays() -> Array:
	var soil := SurfaceTool.new()
	soil.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 177:
		for j in 57:
			var p := TOP - (98 - i * 0.5) * HYDE - (8.6 + j * 0.5) * EAST
			var edge := smoothstep(0, 3, mini(mini(i, 176 - i), 56 - j))
			var moss := 0.5 + 0.25 * sin(p.x) + 0.25 * cos(p.y * 0.75)
			soil.set_uv(p / 3.0)
			soil.set_color(Color("76713c").lerp(Color("80c644"), moss))
			soil.add_vertex(at(p, lerpf(-0.12, 0.09, edge)))
			if i > 0 and j > 0:
				var k := i * 57 + j
				for idx in [k - 58, k - 57, k, k - 58, k, k - 1]:
					soil.add_index(idx)
	soil.generate_normals()
	soil.generate_tangents()
	return soil.commit_to_arrays()


func hyde_park(parent: Node3D) -> void:
	planting_install(parent, hyde_park_arrays())


func planting_install(parent: Node3D, arrays: Array) -> void:
	var bed := MeshInstance3D.new()
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	bed.mesh = mesh
	if not _planting_material:
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = preload("res://assets/textures/forest_ground_04/diff.jpg")
		mat.normal_enabled = true
		mat.normal_texture = preload("res://assets/textures/forest_ground_04/nor_gl.jpg")
		mat.roughness_texture = preload("res://assets/textures/forest_ground_04/arm.jpg")
		mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		mat.metallic_texture = preload("res://assets/textures/interiors/dielectric.png")
		mat.metallic = 1.0
		mat.vertex_color_use_as_albedo = true
		_planting_material = mat
	bed.material_override = _planting_material
	parent.add_child(bed)
