extends RefCounted

const CityData := preload("res://scenes/world/city_data.gd")
const TOP := Vector2(-2194.49, -819.92)
const BASE := Vector2(-2049.57, -843.73)
const HYDE := Vector2(-0.163578, -0.98653)
const EAST := Vector2(-HYDE.y, HYDE.x)
const ASPHALT_HALF_WIDTH := 5.65
const MAPS := "res://assets/textures/"
var data: CityData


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


func road(parent: Node3D, curve: Curve2D, brick := false, cable := false) -> void:
	var edges: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var length := curve.get_baked_length()
	var start := 0.0
	if brick:
		# The survey starts on the tracks. Cut the straight approach at Hyde's
		# asphalt edge, with a 2 cm overlap to seal the independently sampled meshes.
		var approach := TOP.direction_to(curve.sample_baked(5))
		start = (ASPHALT_HALF_WIDTH - 0.02) / approach.dot(EAST)
	var steps := ceili((length - start) / (0.55 if brick else 0.65))
	var width := 4 if brick else 12
	var stride := 2 * width + 1
	for i in steps + 1:
		var s := lerpf(start, length, float(i) / steps)
		var center := curve.sample_baked(s)
		var delta := curve.sample_baked(minf(length, s + 2)) - curve.sample_baked(maxf(0, s - 2))
		var side := Vector2(-delta.y, delta.x).normalized()
		if brick:
			# Square the mouth against Hyde, then follow the first bend.
			side = (-HYDE).slerp(side, smoothstep(0, 4, s - start))
		var ease := smoothstep(0, 13, minf(s - start, length - s))
		for j in stride:
			var x := float(j - width) if brick else (j - width) * ASPHALT_HALF_WIDTH / width
			var lateral := clampf(x, -3, 3) if brick else x
			var point := at(center + lateral * side)
			if brick:
				# Lift the outside wheel track out of the hillside; feather into
				# the shared Jolt floor across both junctions.
				point.y = lerpf(point.y, data.height_at(center) + 0.9, 0.64 * ease)
				if abs(x) == 4:
					point.y -= 1.4
			surface.set_uv(Vector2(x, s))
			var lift := 0.025 if brick else lerpf(0.044, 0.015, smoothstep(2.5, 3.5, absf(x)))
			surface.add_vertex(point + Vector3.UP * lift)
			if i > 0 and j > 0:
				var k := i * stride + j
				for index in [k - stride - 1, k - 1, k, k - stride - 1, k, k - stride]:
					surface.add_index(index)
			if brick and absf(x) == 3:
				edges[int(x > 0)].append(point + Vector3.UP * lift)
	surface.generate_normals()
	surface.generate_tangents()
	var road_mesh := MeshInstance3D.new()
	road_mesh.mesh = surface.commit()
	var mat := ShaderMaterial.new()
	mat.shader = preload("avenue.gdshader")
	var maps := MAPS + ("factory_brick/" if brick else "asphalt/")
	mat.set_shader_parameter("diffuse", load(maps + "diff.jpg"))
	mat.set_shader_parameter("bump", load(maps + ("nor_gl.jpg" if brick else "nor_gl.png")))
	mat.set_shader_parameter("arm", load(maps + "arm.jpg"))
	mat.set_shader_parameter("steel", preload("res://assets/textures/metal/metal.jpg"))
	mat.set_shader_parameter("brick", brick)
	mat.set_shader_parameter("cable", cable)
	road_mesh.material_override = mat
	parent.add_child(road_mesh)
	if brick:
		road_mesh.create_trimesh_collision()
		_retaining_curbs(parent, edges, (length - start) / steps)


# Keep the tires on the raised deck. Without a lip, the chassis can balance
# on the vertical brick return with the suspension hanging over the garden.
func _retaining_curbs(parent: Node3D, edges: Array[PackedVector3Array], step: float) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var last := edges[0].size() - 1
	var inset := floori(10.0 / step)
	for side in 2:
		var previous := PackedVector3Array()
		for i in range(inset, last - inset + 1):
			var edge := edges[side][i]
			var across := edge - edges[1 - side][i]
			var run := (mini(i, last - i) - inset) * step
			var taper := smoothstep(0, 3, run)
			var outer := Vector3(across.x, 0, across.z).normalized() * 0.2 * taper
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
	var curb := MeshInstance3D.new()
	curb.name = "RetainingCurbs"
	curb.mesh = surface.commit()
	var concrete := ORMMaterial3D.new()
	concrete.uv1_triplanar = true
	concrete.albedo_texture = preload("res://assets/textures/concrete/diff.jpg")
	concrete.normal_enabled = true
	concrete.normal_texture = preload("res://assets/textures/concrete/nor_gl.png")
	concrete.orm_texture = preload("res://assets/textures/concrete/arm.jpg")
	curb.material_override = concrete
	parent.add_child(curb)
	curb.create_trimesh_collision()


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


func flower_beds(parent: Node3D, curve: Curve2D) -> void:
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
	_planting_surface(parent, soil)


func hyde_park(parent: Node3D) -> void:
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
	_planting_surface(parent, soil)


func _planting_surface(parent: Node3D, soil: SurfaceTool) -> void:
	soil.generate_normals()
	soil.generate_tangents()
	var bed := MeshInstance3D.new()
	bed.mesh = soil.commit()
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = preload("res://assets/textures/forest_ground_04/diff.jpg")
	mat.normal_enabled = true
	mat.normal_texture = preload("res://assets/textures/forest_ground_04/nor_gl.jpg")
	mat.roughness_texture = preload("res://assets/textures/forest_ground_04/arm.jpg")
	mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	mat.metallic_texture = preload("res://assets/textures/interiors/dielectric.png")
	mat.metallic = 1.0
	mat.vertex_color_use_as_albedo = true
	bed.material_override = mat
	parent.add_child(bed)
