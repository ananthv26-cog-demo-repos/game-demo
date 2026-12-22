extends RefCounted
## One indexed mesh per survey cell. Upper setbacks also form the playable roof terraces.
enum { ROOF, EDWARDIAN, STUCCO, MILL, CLASSICAL, DECO, CURTAIN, SOLAR, TRIM, LANTERN }
const CityData := preload("res://scenes/world/city_data.gd")
const MIN_WINDOW_SPAN := 1.5
const PAINT := [
	[], ["ffdcb3", "c1ded7", "a7c8df", "ead2de", "edbb89"],
	["e99568", "f8d690", "d9ddb3", "f9cfc5", "eff0db"],
	["ffd2aa", "d68d75", "fff6da", "c69e97"],
	["ffecd4", "e6cbb2", "d3c7bd", "fff6df"],
	["bbd3c9", "e7ded1", "dec39b"],
	["91acbf", "c6d4dd", "a8c6c8", "d6b49a"],
	["94d6dd", "abaacf", "88aec7"],
]
const BAY := [0.0, 2.1, 2.9, 4.6, 3.2, 2.4, 1.7, 2.15, 2.0, 1.6]
var vertices := PackedVector3Array()
var normals := PackedVector3Array()
var tangents := PackedFloat32Array()
var colors := PackedColorArray()
var uv := PackedVector2Array()
var parcel := PackedVector2Array()
var indices := PackedInt32Array()
var solid := PackedVector3Array()
var terrain: CityData


static func material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("survey_front.gdshader")
	mat.set_shader_parameter("plaster", preload("res://assets/textures/concrete/diff.jpg"))
	mat.set_shader_parameter("relief", preload("res://assets/textures/concrete/nor_gl.png"))
	mat.set_shader_parameter("arm", preload("res://assets/textures/concrete/arm.jpg"))
	mat.set_shader_parameter("brick", preload("res://assets/textures/factory_brick/diff.jpg"))
	mat.set_shader_parameter("brick_normal", preload("res://assets/textures/factory_brick/nor_gl.jpg"))
	mat.set_shader_parameter("brick_arm", preload("res://assets/textures/factory_brick/arm.jpg"))
	mat.set_shader_parameter("alloy", preload("res://assets/textures/metal/metal.jpg"))
	mat.set_shader_parameter("shops", preload("res://assets/textures/interiors/shops.jpg"))
	mat.set_shader_parameter("rooms", preload("res://assets/textures/interiors/rooms.jpg"))
	return mat


static func paint_for(style: int, key: int) -> Color:
	var palette: Array = PAINT[style]
	return Color(palette[(key >> 4) % palette.size()]).srgb_to_linear()


func building(plan: PackedVector2Array, bottom: float, grade: float, height: float, style: int, key: int,
		shop_tops := PackedFloat32Array()) -> void:
	var color := paint_for(style, key)
	var top := grade + height
	var phase := key % 997
	# Inset rather than scale: survey footprints can be concave or have narrow wings.
	if height > 15 and style in [DECO, SOLAR, CURTAIN]:
		var tiers := 2 if style == DECO or style == SOLAR else 1
		for i in tiers:
			var inset := Geometry2D.offset_polygon(plan, -1.6 - key % 3 * 0.5, Geometry2D.JOIN_MITER)
			if inset.size() != 1 or inset[0].size() < 3:
				break
			var ledge := grade + (top - grade) * (0.44 if style == SOLAR else 0.66)
			_extrude(plan, bottom, grade, ledge, color, style, phase, shop_tops)
			plan = inset[0]
			bottom = ledge
			grade = ledge
	_extrude(plan, bottom, grade, top, color, style, phase, shop_tops)
	if style == SOLAR:
		var lantern := Geometry2D.offset_polygon(plan, -1.1, Geometry2D.JOIN_MITER)
		if lantern.size() == 1:
			_extrude(lantern[0], top, top, top + 2.0 + key % 5, color, LANTERN, phase)


func shell(mat: Material, two_sided := false) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_mask = 0
	if vertices.is_empty():
		return body
	body.add_child(surface(mat))
	var collision := CollisionShape3D.new()
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(solid)
	shape.backface_collision = two_sided
	collision.shape = shape
	body.add_child(collision)
	return body


func surface(mat: Material) -> MeshInstance3D:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_TEX_UV] = uv
	if not parcel.is_empty():
		arrays[Mesh.ARRAY_TEX_UV2] = parcel
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var view := MeshInstance3D.new()
	view.mesh = ArrayMesh.new()
	view.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	view.material_override = mat
	return view


func _extrude(plan: PackedVector2Array, bottom: float, grade: float, top: float, tint: Color, style: int, phase: int,
		shop_tops := PackedFloat32Array()) -> void:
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
		parcel.append(Vector2.ZERO)
		colors.append(Color(0.38, 0.41, 0.46, 0))
	for i in cap:
		solid.append(vertices[start + i])
	var floors := maxf(1, roundf((top - grade) / (4.4 if style == MILL else 3.6)))
	var pitch := (top - grade) / floors
	tint.a = style * 0.1
	var first_shop := phase % 8
	var last_front := plan.size() - 1
	while last_front > 0 and plan[last_front].distance_to(plan[last_front - 1]) < MIN_WINDOW_SPAN:
		last_front -= 1
	for i in plan.size():
		var a := plan[i-1]
		var b := plan[i]
		var length := a.distance_to(b)
		if length < 0.01:
			continue
		var count := maxf(1, roundf(length / BAY[style]))
		# Terraces have no shops.
		var street := floors if bottom < grade else -floors
		if terrain and street > 0 and length >= 2:
			street = maxf(1, roundf((top - terrain.height_at((a + b) * 0.5)) / pitch))
		if street > 0 and not shop_tops.is_empty():
			shop_tops[i] = top - (street - 1) * pitch
		# Keep narrow returns at clipped corners solid instead of squeezing in a window.
		var display_floors := street if length >= MIN_WINDOW_SPAN else 0.0
		var shops := 0
		if display_floors > 0 and style >= MILL and style <= SOLAR:
			shops = int(count) if style == MILL else ceili(count * 0.5)
			# On an 8n+1 loop rotate the last front, so its last arch differs from the first.
			if i == last_front and (first_shop + shops - 1) % 8 == phase % 8:
				first_shop = (first_shop + 4) % 8
		# Store the first shop in the low three bits of each elevation seed.
		var info := Vector2((phase + i * 3) * 8 + first_shop, display_floors)
		first_shop = (first_shop + shops) % 8
		_wall(a, b, bottom, top, top, pitch, count, tint, info)
		# Grip suit rays and Jolt see the building envelope, not individual fins or moldings.
		for j in range(indices.size() - 6, indices.size()):
			solid.append(vertices[indices[j]])
		if length < 3 or top - grade < 5:
			continue
		var front := (b - a).orthogonal().normalized()
		if style in [MILL, CLASSICAL, EDWARDIAN]:
			_ledge(a, b, front, top, 0.44 if style == CLASSICAL else 0.25, tint, info)
		if style == EDWARDIAN and length > 5 and floors >= 2:
			# Three-sided upper bay, leaving the sidewalk and ground-floor doors clear.
			var t := a.direction_to(b)
			var bays := maxi(1, floori(length / 6.8))
			for k in bays:
				var mid := a.lerp(b, (k + 0.5) / bays)
				var bay := [mid - t*1.8, mid - t + front*0.8, mid + t + front*0.8, mid + t*1.8]
				for j in 3:
					_wall(bay[j], bay[j+1], grade + pitch, top, top, pitch, 1, tint, info)
				_cap_bay(bay, top, grade + pitch, tint)
		elif style in [SOLAR, DECO]:
			var stride := 4 if style == SOLAR else 3
			for j in range(1, int(count), stride):
				var base := a.lerp(b, j/count)
				var tip := base + front * (0.72 if style == SOLAR else 0.36)
				var span := a.direction_to(b) * (0.18 if style == SOLAR else 0.42)
				var fin := Color(tint, 0.8)
				var low := grade + pitch * 0.91
				_wall(base, tip, low, top, top, pitch, 1, fin, info)
				_wall(tip, tip + span, low, top, top, pitch, 1, fin, info)
				_wall(tip + span, base + span, low, top, top, pitch, 1, fin, info)


func _wall(a: Vector2, b: Vector2, low: float, high: float, top: float, pitch: float, count: float, tint: Color, info: Vector2) -> void:
	var j := vertices.size()
	var t := a.direction_to(b)
	indices.append_array(PackedInt32Array([j,j+2,j+1, j+2,j+3,j+1]))
	for p in [a, b]:
		for y in [low, high]:
			vertices.append(Vector3(p.x, y, p.y))
			normals.append(Vector3(t.y, 0, -t.x))
			tangents.append_array(PackedFloat32Array([t.x,0,t.y,1]))
			uv.append(Vector2(0 if p == a else count, (top-y)/pitch))
			parcel.append(info)
			colors.append(tint)


func _ledge(a: Vector2, b: Vector2, front: Vector2, y: float, depth: float, tint: Color, info: Vector2) -> void:
	var lip := front * depth
	var edge := Color(tint.lightened(0.2), 0.8)
	_wall(a + lip, b + lip, y-depth, y, y, depth, a.distance_to(b), edge, info)
	_cap_bay([a,a+lip,b+lip,b], y, y-depth, tint)


func _cap_bay(points: Array, top: float, bottom: float, tint: Color) -> void:
	for y in [top, bottom]:
		var j := vertices.size()
		var up: bool = y == top
		for p: Vector2 in points:
			vertices.append(Vector3(p.x, y, p.y))
			normals.append(Vector3.UP if up else Vector3.DOWN)
			tangents.append_array(PackedFloat32Array([1,0,0,-1]))
			uv.append(p * 0.25)
			parcel.append(Vector2.ZERO)
			colors.append(Color(tint, 0))
		for k in [0,1,2, 0,2,3]:
			indices.append(j + (k if up else 3-k))
