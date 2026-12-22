extends RefCounted
## One indexed mesh and one Jolt shell per survey cell. Only authored sites replace survey lots.
const Tile := preload("res://scenes/world/street_face_tile.gd")
const Faces := preload("res://scenes/world/street_faces.gd")
const CityData := preload("res://scenes/world/city_data.gd")
const SITES := ["201006.0002921", "201006.0009179", "201006.0008737", "201006.0013158", "201006.0010378", "201006.0001338"]
const PAINT := ["ffb789", "db7150", "c4dada", "ffdbac", "82beb9", "dac5ea", "f4cd62", "c3c69d"]

var frontages: Array[Faces.Lot] = []
var vertices := PackedVector3Array()
var normals := PackedVector3Array()
var tangents := PackedFloat32Array()
var colors := PackedColorArray()
var uv := PackedVector2Array()
var indices := PackedInt32Array()


static func material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("frontage.gdshader")
	mat.set_shader_parameter("plaster", preload("res://assets/textures/concrete/diff.jpg"))
	mat.set_shader_parameter("relief", preload("res://assets/textures/concrete/nor_gl.png"))
	mat.set_shader_parameter("arm", preload("res://assets/textures/concrete/arm.jpg"))
	return mat


func build(data: CityData, lots: Array) -> void:
	for lot in lots:
		var outline: PackedVector2Array = lot.rings[0]
		if lot.id in SITES or data.district_at(outline[0]).get("id") != "soma_mission":
			continue
		var plan := PackedVector2Array()
		var base := INF
		var grade := -INF
		var bounds := Rect2(outline[0], Vector2.ZERO)
		for p in outline:
			if not plan.is_empty() and p.distance_squared_to(plan[-1]) < 0.25:
				continue
			plan.append(p)
			var y := data.height_at(p)
			base = minf(base, y)
			grade = maxf(grade, y)
			bounds = bounds.expand(p)
		if plan.size() < 3 or bounds.get_area() < 18:
			continue
		if plan[-1].distance_to(plan[0]) < 0.5:
			plan.resize(plan.size()-1)
		if lot.id in ["201006.0057388", "201006.0106626", "201006.0048054", "201006.0166657",
				"201006.0094329", "201006.0074531", "201006.0020137"]:
			_set_back_south_frontage(plan)
		var key: int = lot.id.hash()
		var office := bounds.get_area() > 750 and bounds.position.y < 2900
		var stories := 4 + key % 10 if office else 2 + key % 3
		var color := Color(PAINT[key % PAINT.size()]).srgb_to_linear()
		color.a = 1.0 if office else 0.5
		var start := vertices.size()
		var top := grade + 3.5 * stories
		extrude(plan, base - 1.5, top, color)
		if vertices.size() > start:
			frontages.append(Faces.Lot.new(plan, bounds, top, color, key))


func shell(mat: Material) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_mask = 0
	if vertices.size():
		var mesh := surface(mat)
		body.add_child(mesh)
		var collision := CollisionShape3D.new()
		collision.shape = mesh.mesh.create_trimesh_shape()
		body.add_child(collision)
	return body


static func _set_back_south_frontage(plan: PackedVector2Array) -> void:
	const START := Vector2(-2345.77, 2740.09)
	const END := Vector2(-2361.5, 2548.9)
	const SETBACK := 5.85 + 2.25 # Baked parking curb plus sidewalk.
	var normal := -START.direction_to(END).orthogonal()
	var nearest := INF
	for p in plan:
		nearest = minf(nearest, (p - START).dot(normal))
	# Preserve the rear walls and taper the inset through the front bays.
	for i in plan.size():
		var depth := (plan[i] - START).dot(normal) - nearest
		plan[i] += normal * maxf(0, SETBACK - nearest) * maxf(0, 1.0 - depth / 7.0)


func extrude(plan: PackedVector2Array, bottom: float, top: float, color: Color) -> void:
	if Geometry2D.is_polygon_clockwise(plan):
		plan.reverse()
	var cap := Geometry2D.triangulate_polygon(plan)
	if cap.is_empty():
		return
	var start := vertices.size()
	for i in cap:
		indices.append(start + i)
	for p in plan:
		vertices.append(Vector3(p.x, top, p.y))
		normals.append(Vector3.UP)
		tangents.append_array(PackedFloat32Array([1,0,0,-1]))
		uv.append(p * 0.25)
		colors.append(Color(0.38, 0.41, 0.46, 0))
	for i in plan.size():
		var a := plan[i-1]
		var b := plan[i]
		var count := maxf(1, roundf(a.distance_to(b) / 2.65))
		var j := vertices.size()
		var t := (b-a).normalized()
		indices.append_array(PackedInt32Array([j,j+2,j+1, j+2,j+3,j+1]))
		for p in [a, b]:
			for y in [bottom, top]:
				vertices.append(Vector3(p.x, y, p.y))
				normals.append(Vector3(t.y, 0, -t.x))
				tangents.append_array(PackedFloat32Array([t.x,0,t.y,1]))
				uv.append(Vector2(0 if p == a else count, (top-y)/3.5))
				colors.append(color)


func surface(mat: Material) -> MeshInstance3D:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var view := MeshInstance3D.new()
	view.mesh = ArrayMesh.new()
	view.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	view.material_override = mat
	return view
