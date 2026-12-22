extends RefCounted
## One visual surface per survey tile. Only the district shells supply collision.
const City := preload("res://scenes/world/city_data.gd")
const IVORY := Color(0.8, 0.71, 0.55)
const INK := Color(0.022, 0.028, 0.033)
# COLOR.a stores the surface treatment, including atlas slots.
enum { PLASTER, BRICK, METAL, SHUTTER, CANVAS, STRIPE, WOOD, GLASS_DOOR,
	FLAT, BAY, LOFT, SIDE, DISPLAY = 16, LETTERS = 32,
	FREIGHT = 64, GHOST = 72, NEON = 80 }

class Lot:
	var ring: PackedVector2Array
	var bounds: Rect2
	var top: float
	var tint: Color
	var key: int
	var freight := false
	# Stop the detail layer below upper stories already modeled by the shell.
	var shell_upper := INF
	var shop_tops := PackedFloat32Array()

	func _init(plan: PackedVector2Array, area: Rect2, roof: float, color: Color, id: int):
		ring = plan
		bounds = area
		top = roof
		tint = color
		key = id


# Keep palette indexing local to each worker (read-only Array access shares scratch storage).
var _trim := [Color("173d3b"), Color("782e26"), Color("263848"), Color("603f34"), Color("364540"), Color("4e273a")]
var _tile := [Color("115658"), Color("933b27"), Color("303744"), Color("506637"), Color("853f39"), Color("214965")]
var _mesh := SurfaceTool.new()
var _count := 0
var _origin: Vector3
var _right: Vector3
var _out: Vector3
var _docks := {}


func _init() -> void:
	_mesh.begin(Mesh.PRIMITIVE_TRIANGLES)


func bake() -> Array:
	return _mesh.commit_to_arrays() if _count else []


static func material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("street_faces.gdshader")
	mat.set_shader_parameter("paint", preload("res://assets/textures/concrete/diff.jpg"))
	mat.set_shader_parameter("relief", preload("res://assets/textures/concrete/nor_gl.png"))
	mat.set_shader_parameter("arm", preload("res://assets/textures/concrete/arm.jpg"))
	mat.set_shader_parameter("brick", preload("res://assets/textures/factory_brick/diff.jpg"))
	mat.set_shader_parameter("brick_normal", preload("res://assets/textures/factory_brick/nor_gl.jpg"))
	mat.set_shader_parameter("brick_arm", preload("res://assets/textures/factory_brick/arm.jpg"))
	mat.set_shader_parameter("steel", preload("res://assets/textures/metal/metal.jpg"))
	mat.set_shader_parameter("rooms", preload("res://assets/textures/interiors/rooms.jpg"))
	mat.set_shader_parameter("shops", preload("res://assets/textures/interiors/shops.jpg"))
	mat.set_shader_parameter("signs", preload("res://assets/textures/signs/fascias.png"))
	mat.set_shader_parameter("freight", preload("res://assets/textures/signs/freight.png"))
	return mat


func add_lot(data: City, lot: Lot, north: bool) -> void:
	var ring := lot.ring
	var roads := data.roads_in(lot.bounds.grow(24))
	for i in ring.size():
		var a := ring[i]
		var b := ring[i - 1]
		var length := a.distance_to(b)
		if length < 1.0:
			continue
		var axis := a.direction_to(b)
		var normal := Vector2(-axis.y, axis.x)
		if not _faces_street((a + b) * 0.5, normal, roads):
			continue
		_right = Vector3(axis.x, 0, axis.y)
		_out = Vector3(normal.x, 0, normal.y)
		var units := maxi(1, roundi(length / (6.4 if north else 8.4)))
		var width := length / units
		for j in units:
			var start := a + axis * width * j
			var base := data.height_at(start + axis * width * 0.5)
			var slope := maxf(absf(base - data.height_at(start)), absf(base - data.height_at(start + axis * width)))
			if lot.top - base < 4.9 or slope > 0.9:
				continue
			_origin = Vector3(start.x, base, start.y)
			var ceiling := lot.shell_upper if lot.shop_tops.is_empty() else lot.shop_tops[i]
			if width < 3.6:
				_facet(width, slope, lot.key, i, north, 0.0 if lot.shop_tops.is_empty() else ceiling - base)
				continue
			_unit(width, lot.top - base, slope, lot.tint, lot.key + i * 137 + j * 47,
				north, ceiling - base, lot.freight)


func _faces_street(center: Vector2, normal: Vector2, roads: Array[PackedVector2Array]) -> bool:
	for road in roads:
		for i in range(1, road.size()):
			var delta := Geometry2D.get_closest_point_to_segment(center, road[i - 1], road[i]) - center
			if delta.length_squared() < 576 and delta.dot(normal) > delta.length() * 0.85:
				return true
	return false


# Some surveys already trace individual bay windows. Keep their upper silhouette.
func _facet(w: float, slope: float, key: int, edge: int, north: bool, ceiling: float) -> void:
	var accent: Color = (_trim[key % 6] if north else _tile[key % 6]).srgb_to_linear()
	var foot := -0.32 - slope
	var sill := 0.53 + slope
	_front(0, foot, w, maxf(3.42, ceiling) - foot, 0.03, PLASTER, accent)
	if w >= 1.15 and (key + edge) % 5 == 0:
		var x := (w - 1.06) * 0.5
		_front(x, foot, 1.06, 2.67 - foot, 0.05, WOOD, accent)
		_box(x + 0.87, 0.94, 0.045, 0.31, 0.11, METAL, IVORY)
	else:
		_front(0.08, sill, w - 0.16, 2.67 - sill, 0.05, DISPLAY + (key + edge) % 16, accent)
		_box(0, sill - 0.1, w, 0.1, 0.16, METAL, IVORY)
	_box(0, 2.67, w, 0.68, 0.12, METAL, accent)
	if w > 1.95 and key % 3 != 0:
		_front(0.07, 2.78, w - 0.14, 0.46, 0.13, LETTERS + key % 16 + (0 if north else 16), accent)
	_box(0, 3.35, w, 0.14, 0.27, METAL, IVORY)


func _unit(w: float, h: float, slope: float, tint: Color, key: int, north: bool,
		shell_upper: float, freight := false) -> void:
	var style := key % 7
	var index := (key / 7) % 6
	var accent: Color = (_trim[index] if north else _tile[index]).srgb_to_linear()
	var upper := minf(h - 1.4, 3.48 + (key % 3) * 0.14 + slope * 0.45)
	var foot := -0.32 - slope
	var shop := style < 4
	var stone := not north and key % 3 != 0
	var wall := BRICK if stone else PLASTER
	var paint := Color(0.78, 0.66, 0.51) if stone else tint.lerp(IVORY, 0.19)
	var reveal := 0.28 if north else 0.41
	_front(0, foot, w, minf(h, maxf(upper, shell_upper)) - foot, 0.026, wall, paint)
	# Raised piers frame the transom and a separate metre-wide entry.
	_box(0, foot, reveal, upper - foot, 0.145, wall, paint)
	_box(w - reveal, foot, reveal, upper - foot, 0.145, wall, paint)
	var left_door := key % 2 == 0
	var door := reveal if left_door else w - reveal - 1.08
	var x := reveal + 1.08 if left_door else reveal
	var span := w - 2 * reveal - 1.08
	var head := 2.68 + slope * 0.35
	_front(door, foot, 1.08, head - foot, 0.045, GLASS_DOOR if shop else WOOD, accent)
	_box(door + (0.86 if left_door else 0.18), 0.91, 0.04, 0.34, 0.105, METAL, IVORY)
	_box(x if left_door else door - 0.09, foot, 0.09, head - foot, 0.13, METAL, accent)
	var dock := -1
	if freight and (style == 4 or style == 5) and span >= 3.8 and slope < 0.48:
		dock = _dock_slot(key)
	if dock >= 0:
		_loading_bay(x, span, foot, head, dock)
	elif style == 5:
		_front(x, foot, span, head - foot, 0.062, SHUTTER, accent)
	else:
		var sill := (0.39 if shop else 0.91) + slope * 0.6
		_front(x, foot, span, sill - foot, 0.08, PLASTER, accent)
		_box(x, sill - 0.09, span, 0.09, 0.165, METAL, IVORY if north else INK)
		_front(x, sill, span, head - sill, 0.055, DISPLAY + (key / 5) % 8 + (0 if shop else 8), accent)
	_box(reveal, head, w - 2 * reveal, upper - head, 0.16, METAL, accent)
	if dock >= 0:
		var fascia := w - reveal * 2.0
		_front(reveal, head, fascia, upper - head, 0.17, GHOST + dock, accent)
		var plate := minf(fascia * 0.61, 4.6)
		var left := reveal + (0.12 if left_door else fascia - plate - 0.12)
		_box(left, head - 0.07, plate, 0.58, 0.25, METAL, INK)
		_front(left, head - 0.07, plate, 0.58, 0.26, NEON + dock, accent)
	if shop:
		var sign_width := minf(w - reveal * 2.0 - 0.14, 5.7)
		_front((w - sign_width) * 0.5, head + 0.07, sign_width, upper - head - 0.14, 0.175, LETTERS + key % 16 + (0 if north else 16), accent)
	if style == 1 or style == 3:
		var canvas := STRIPE if north else CANVAS
		_quad(Vector3(reveal, upper - 0.22, 0.94), Vector3.RIGHT * (w - reveal * 2), Vector3(0, 0.32, -0.88), canvas, accent)
		_front(reveal, upper - 0.38, w - reveal * 2, 0.17, 0.94, canvas, accent)
	_box(0, upper - 0.04, w, 0.16, 0.32, METAL, IVORY if north else accent)
	if is_finite(shell_upper):
		return
	var height := h - upper - 0.12
	if (north or style == 4) and style != 5:
		var side := minf(w * 0.15, 0.65)
		var width := minf(w * 0.53, 2.65)
		var start := (w - width) * 0.5
		var depth := 0.73 if north else 0.49
		_front(start, upper + 0.12, width, height, depth, BAY, paint)
		_quad(Vector3(start - side, upper + 0.12, 0.03), Vector3(side, 0, depth - 0.03), Vector3.UP * height, SIDE, paint)
		_quad(Vector3(start + width, upper + 0.12, depth), Vector3(side, 0, 0.03 - depth), Vector3.UP * height, SIDE, paint)
		_box(start - side, upper, width + 2 * side, 0.15, depth + 0.07, METAL, IVORY)
		_box(start - side, h - 0.22, width + 2 * side, 0.22, depth + 0.09, METAL, accent)
		if start - side > 1.0:
			for offset in [0, w - start + side]:
				_front(offset, upper + 0.12, start - side, height, 0.043, FLAT, paint)
	else:
		_front(0, upper + 0.12, w, height, 0.044, LOFT if stone else FLAT, paint)
	_box(0, h - 0.27, w, 0.27, 0.41, METAL, IVORY if north else INK)


func _dock_slot(key: int) -> int:
	for i in 8:
		var slot := (key + i) % 8
		if not _docks.has(slot):
			_docks[slot] = []
		var nearby := false
		for point: Vector3 in _docks[slot]:
			if _origin.distance_squared_to(point) < 32 * 32:
				nearby = true
				break
		if nearby:
			continue
		_docks[slot].append(_origin)
		return slot
	return -1


func _loading_bay(x: float, span: float, foot: float, head: float, slot: int) -> void:
	_front(x, foot, span, head - foot, 0.062, FREIGHT + slot, INK)
	for rail in [x, x + span - 0.07]:
		_box(rail, foot, 0.07, head - foot, 0.12, METAL, INK)
		_box(rail, 0.21, 0.07, 0.62, 0.19, METAL, IVORY)


func _front(x: float, y: float, w: float, h: float, z: float, kind: int, tint: Color) -> void:
	_quad(Vector3(x, y, z), Vector3.RIGHT * w, Vector3.UP * h, kind, tint)


func _box(x: float, y: float, w: float, h: float, z: float, kind: int, tint: Color) -> void:
	var p := Vector3(x, y, 0)
	var u := Vector3.RIGHT * w
	var v := Vector3.UP * h
	var d := Vector3.BACK * z
	_quad(p + d, u, v, kind, tint)
	_quad(p, d, v, kind, tint)
	_quad(p + u + d, -d, v, kind, tint)
	_quad(p + v + d, u, -d, kind, tint)
	_quad(p, u, d, kind, tint)


func _quad(p: Vector3, u: Vector3, v: Vector3, kind: int, tint: Color) -> void:
	var basis := Basis(_right, Vector3.UP, _out)
	var start := _origin + basis * p
	var a := basis * u
	var b := basis * v
	var size := Vector2(a.length(), b.length())
	_mesh.set_normal(a.cross(b).normalized())
	_mesh.set_tangent(Plane(a.normalized(), 1))
	_mesh.set_color(Color(tint, float(kind) / 255.0))
	_mesh.set_uv2(size)
	for corner in [Vector2.ZERO, Vector2.DOWN, Vector2.ONE, Vector2.RIGHT]:
		_mesh.set_uv(corner * size)
		_mesh.add_vertex(start + a * corner.x + b * corner.y)
	for index in [0, 1, 2, 0, 2, 3]:
		_mesh.add_index(_count + index)
	_count += 4
