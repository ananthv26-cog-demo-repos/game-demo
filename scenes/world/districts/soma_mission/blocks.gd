extends RefCounted
## One indexed mesh and one set of Jolt shells per survey cell. Only authored sites replace survey lots.
const Tile := preload("res://scenes/world/street_face_tile.gd")
const Faces := preload("res://scenes/world/street_faces.gd")
const CityData := preload("res://scenes/world/city_data.gd")
const SITES := ["201006.0002921", "201006.0009179", "201006.0008737", "201006.0013158", "201006.0010378"]
const SHELL_INDICES := 1536 * 3
const PAINT := ["ffb789", "db7150", "c4dada", "ffdbac", "82beb9", "dac5ea", "f4cd62", "c3c69d"]

var frontages: Array[Faces.Lot] = []
var vertices := PackedVector3Array()
var normals := PackedVector3Array()
var tangents := PackedFloat32Array()
var colors := PackedColorArray()
var uv := PackedVector2Array()
var indices := PackedInt32Array()
var mesh: ArrayMesh
var collision: Array[PackedVector3Array] = []
var stripes: Array[Array] = []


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


## Everything that can be prepared away from the main thread.
func bake(data: CityData, lots: Array, cell: Vector2i) -> void:
	build(data, lots)
	mark_lanes(data, cell)
	if vertices.is_empty():
		return
	mesh = _array_mesh()
	# Jolt cooks a shape on the main thread when it enters the world, so keep each one small.
	for start in range(0, indices.size(), SHELL_INDICES):
		collision.append(_faces(start, mini(start + SHELL_INDICES, indices.size())))


func shell(mat: Material) -> StaticBody3D:
	if vertices.is_empty():
		return _solid(PackedVector3Array())
	var body := _solid(_faces(0, indices.size()))
	body.add_child(surface(mat))
	return body


## Main-thread work for a baked cell, as steps that each fit in one frame.
func steps(parent: Node3D, cell: Vector2i, facade: Material, finish: Material) -> Array[Callable]:
	var result: Array[Callable] = []
	for faces in collision:
		result.append(func(): parent.add_child(_solid(faces)))
	if mesh:
		result.append(func(): parent.add_child(_view(facade)))
	if not frontages.is_empty():
		result.append(func(): parent.add_child(Tile.new(frontages, cell, false, finish)))
	if not stripes.is_empty():
		result.append(paint_lanes.bind(parent))
	return result


func _solid(faces: PackedVector3Array) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_mask = 0
	if not faces.is_empty():
		var shape := CollisionShape3D.new()
		shape.shape = ConcavePolygonShape3D.new()
		shape.shape.set_faces(faces)
		body.add_child(shape)
	return body


func _faces(from: int, to: int) -> PackedVector3Array:
	var faces := PackedVector3Array()
	faces.resize(to - from)
	for i in range(from, to):
		faces[i - from] = vertices[indices[i]]
	return faces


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
	mesh = _array_mesh()
	return _view(mat)


func _view(mat: Material) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.material_override = mat
	return view


func _array_mesh() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return result


func mark_lanes(data: CityData, cell: Vector2i) -> void:
	var area := Rect2(Vector2(cell * CityData.CELL),Vector2.ONE * CityData.CELL)
	for line in data.roads_in(area):
		var a := line[0]
		var b := line[-1]
		var length := a.distance_to(b)
		if length < 45 or length > 225 or not area.has_point((a+b)*0.5):
			continue
		if data.district_at(a).get("id") != "soma_mission":
			continue
		for j in range(1,line.size()):
			a = line[j-1]
			b = line[j]
			var axis := a.direction_to(b)
			length = a.distance_to(b)
			for i in range(16,int(length)-14,7):
				_stripe(data,a+axis*i,axis,2.9,0.14,"ffd264")
			if length > 38:
				for end in [a + axis*10, b - axis*10]:
					for i in range(-3,4):
						_stripe(data,end+axis.orthogonal()*i,axis,2.65,0.5,"f8f2de")


func paint_lanes(parent: Node3D) -> void:
	var paint := preload("res://scenes/interiors/fitout.gd").new(parent)
	for stripe in stripes:
		paint.part.callv(stripe)
	paint.finish()


func _stripe(data: CityData, p: Vector2, axis: Vector2, length: float, width: float, tint: String) -> void:
	var slope := data.height_at(p+axis) - data.height_at(p-axis)
	stripes.append(["concrete",Vector3(p.x,data.height_at(p)+0.028,p.y),Vector3(width,0.016,length),
		tint,"box",Vector3(-atan(slope*0.5),atan2(axis.x,axis.y),0)])
