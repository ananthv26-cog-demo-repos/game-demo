extends RefCounted
## One indexed mesh and one set of Jolt shells per survey cell. Only authored sites replace survey lots.
const Tile := preload("res://scenes/world/street_face_tile.gd")
const Faces := preload("res://scenes/world/street_faces.gd")
const Clearance := preload("lane_clearance.gd")
const CityData := preload("res://scenes/world/city_data.gd")
const SITES := ["201006.0002921", "201006.0009179", "201006.0008737", "201006.0013158", "201006.0010378", "201006.0001338"]
const SHELL_INDICES := 1536 * 3
const PAINT := ["ffb789", "db7150", "c4dada", "ffdbac", "82beb9", "dac5ea", "f4cd62", "c3c69d"]
# Baked street profiles (endpoints and half-widths). Corner lots face both curbs.
const EAST := [Vector2(-2245.51, 3284.87), Vector2(-2260.31, 3104.96), 4.0]
const WEST := [Vector2(-2331.74, 3202.27), Vector2(-2338.96, 3111.43), 4.0]
const CROSS := [Vector2(-2376.52, 3205.95), WEST[0], 4.0]
const NORTH := [Vector2(-2346.16, 3023.9), WEST[1], 4.0]
const CONNECTOR := [Vector2(-2300.92, 3427.09), Vector2(-2312.16, 3290.36), 5.85]
const SOUTH := [Vector2(-2350.86, 3516.9), Vector2(-2155.54, 3500.82), 4.0]
const ARTERIAL := [Vector2(-2159.02, 3458.85), Vector2(-2240.02, 3465.32), 6.05]
const REAR_WEST := [Vector2(-2280.71, 3548.86), Vector2(-2347.78, 3554.38), 5.85]
const REAR_EAST := [Vector2(-2152.44, 3538.3), Vector2(-2220.29, 3543.89), 5.85]
const FRONTAGES := {
	"201006.0008473": [EAST], "201006.0006422": [EAST],
	"201006.0135206": [WEST], "201006.0022213": [WEST], "201006.0004749": [WEST],
	"201006.0009225": [CROSS], "201006.0006040": [CROSS, WEST],
	"201006.0002424": [NORTH], "201006.0018285": [CONNECTOR],
	"201006.0003323": [SOUTH, REAR_WEST], "201006.0014425": [SOUTH, REAR_WEST],
	"201006.0019459": [SOUTH, REAR_EAST], "201006.0022543": [SOUTH, REAR_EAST],
	"201006.0162887": [SOUTH], "201006.0158189": [SOUTH], "201006.0147420": [SOUTH],
	"201006.0066786": [SOUTH], "201006.0011260": [SOUTH], "201006.0022223": [SOUTH],
	"201006.0003609": [SOUTH], "201006.0002556": [SOUTH],
	# Intervening fronts must clear the same walking strip between corrected lots.
	"201006.0012984": [EAST], "201006.0006373": [WEST],
	"201006.0148096": [SOUTH], "201006.0011080": [SOUTH, ARTERIAL],
	"201006.0046534": [REAR_WEST], "201006.0097984": [REAR_EAST],
}
const SIDEWALK := 0.20 + 1.50 + 0.20 # Ground shader curb lip, clear path and facade trim.

var frontages: Array[Faces.Lot] = []
var vertices := PackedVector3Array()
var normals := PackedVector3Array()
var tangents := PackedFloat32Array()
var colors := PackedColorArray()
var uv := PackedVector2Array()
var indices := PackedInt32Array()
var mesh: ArrayMesh
var collision: Array[PackedVector3Array] = []


static func material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("frontage.gdshader")
	mat.set_shader_parameter("plaster", preload("res://assets/textures/concrete/diff.jpg"))
	mat.set_shader_parameter("relief", preload("res://assets/textures/concrete/nor_gl.png"))
	mat.set_shader_parameter("arm", preload("res://assets/textures/concrete/arm.jpg"))
	return mat


func build_cell(data: CityData, lots: Array) -> void:
	build(data, lots)
	# The pedestrian court beside Óptica has no street centerline.
	const COURT := Rect2(-2355, 2467, 56, 31)
	for frontage in frontages:
		if not COURT.intersects(frontage.bounds):
			continue
		if frontage.key in ["201006.0001085".hash(), "201006.0001119".hash()]:
			frontage.courtyard = COURT
			var grade := -INF
			for point in frontage.ring:
				grade = maxf(grade, data.height_at(point))
			frontage.court_upper = grade + 3.5


static func _street_outline(id: String, outline: PackedVector2Array) -> PackedVector2Array:
	if not FRONTAGES.has(id):
		return outline
	var adjusted := outline.duplicate()
	for street in FRONTAGES[id]:
		var origin: Vector2 = street[0]
		var normal := origin.direction_to(street[1]).orthogonal()
		if (adjusted[0] - origin).dot(normal) < 0:
			normal = -normal
		var nearest := INF
		var farthest := -INF
		for p in adjusted:
			var distance := (p - origin).dot(normal)
			nearest = minf(nearest, distance)
			farthest = maxf(farthest, distance)
		var inset := maxf(0, street[2] + SIDEWALK - nearest)
		# Keep rear walls fixed. End the taper before the Flor de Sal sign bay.
		var taper := minf(farthest - nearest, 4.15 if id == "201006.0008473" else 8.0)
		for i in adjusted.size():
			var depth := (adjusted[i] - origin).dot(normal) - nearest
			adjusted[i] += normal * inset * maxf(0, 1.0 - depth / taper)
	return adjusted


func build(data: CityData, lots: Array) -> void:
	var shells: Array[Faces.Lot] = []
	var setbacks := {}
	for lot in lots:
		var outline := _street_level(lot.id, lot.rings[0])
		if lot.id in SITES or data.district_at(outline[0]).get("id") != "soma_mission":
			continue
		outline = _street_outline(lot.id, outline)
		var plan := PackedVector2Array()
		var bounds := Rect2(outline[0], Vector2.ZERO)
		for p in outline:
			if not plan.is_empty() and p.distance_squared_to(plan[-1]) < 0.25:
				continue
			plan.append(p)
			bounds = bounds.expand(p)
		if plan.size() < 3 or bounds.get_area() < 18:
			continue
		if plan[-1].distance_to(plan[0]) < 0.5:
			plan.resize(plan.size()-1)
		var plans := [plan] if data.osm else Clearance.fit(plan, bounds, setbacks)
		var key: int = lot.id.hash()
		var color := Color(PAINT[key % PAINT.size()]).srgb_to_linear()
		for part: PackedVector2Array in plans:
			shells.append(Faces.Lot.new(part, bounds, 0, color, key))
	for lot in shells:
		var office := lot.bounds.get_area() > 750 and lot.bounds.position.y < 2900
		lot.tint.a = 1.0 if office else 0.5
		lot.ring = Clearance.separate(lot.ring, setbacks)
		var base := INF
		var grade := -INF
		lot.bounds = Rect2(lot.ring[0], Vector2.ZERO)
		for p in lot.ring:
			var y := data.height_at(p)
			base = minf(base, y)
			grade = maxf(grade, y)
			lot.bounds = lot.bounds.expand(p)
		var stories := 4 + lot.key % 10 if office else 2 + lot.key % 3
		lot.top = grade + 3.5 * stories
		var start := vertices.size()
		extrude(lot.ring, base - 1.5, lot.top, lot.tint)
		if vertices.size() > start:
			frontages.append(lot)


## Everything that can be prepared away from the main thread.
func bake(data: CityData, lots: Array) -> void:
	build_cell(data, lots)
	if vertices.is_empty():
		return
	mesh = _array_mesh()
	# Jolt cooks a shape on the main thread when it enters the world, so keep each one small.
	for start in range(0, indices.size(), SHELL_INDICES):
		collision.append(_faces(start, mini(start + SHELL_INDICES, indices.size())))


static func _street_level(id: String, outline: PackedVector2Array) -> PackedVector2Array:
	# Four survey outlines project into both lanes of the Chispa approach.
	# Cut out the marked 4 m half-road plus 2.25 m of pavement on each side.
	if id not in ["201006.0001867", "201006.0018715", "201006.0147335", "201006.0145029"]:
		return outline
	const START := Vector2(-2243.64, 2411.68)
	const END := Vector2(-2302.13, 2470.63)
	var side := START.direction_to(END).orthogonal() * 6.25
	var street := PackedVector2Array([START + side, END + side, END - side, START - side])
	var parts := Geometry2D.clip_polygons(outline, street)
	return parts[0] if parts.size() == 1 else outline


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
