extends RefCounted
## One visual surface per survey tile. Only the district shells supply collision.
const City := preload("res://scenes/world/city_data.gd")
const IVORY := Color(0.8, 0.71, 0.55)
const INK := Color(0.022, 0.028, 0.033)
# COLOR.a stores the surface treatment, including atlas slots.
enum { PLASTER, BRICK, METAL, SHUTTER, CANVAS, STRIPE, WOOD, GLASS_DOOR,
	FLAT, BAY, LOFT, SIDE, POLE, DISPLAY = 16, LETTERS = 32,
	FREIGHT = 64, GHOST = 72, NEON = 80 }

const BARBER := 12
# Include diagonal sightlines across both sidewalks of a two-lane street.
const SEPARATION := 19.0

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
var _neighbors := {}
var _tile_center: Vector2


func _init(tile_center := Vector2.INF) -> void:
	_tile_center = tile_center
	_mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	_mesh.set_custom_format(0, SurfaceTool.CUSTOM_RGBA8_UNORM)
	_mesh.set_custom(0, Color.TRANSPARENT)


func bake() -> Array:
	return _mesh.commit_to_arrays() if _count else []


static func material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("street_faces.gdshader")
	preload("res://shaders/city_windows.gd").bind_to(mat)
	mat.set_shader_parameter("paint", preload("res://assets/textures/concrete/diff.jpg"))
	mat.set_shader_parameter("relief", preload("res://assets/textures/concrete/nor_gl.png"))
	mat.set_shader_parameter("arm", preload("res://assets/textures/concrete/arm.jpg"))
	mat.set_shader_parameter("brick", preload("res://assets/textures/factory_brick/diff.jpg"))
	mat.set_shader_parameter("brick_normal", preload("res://assets/textures/factory_brick/nor_gl.jpg"))
	mat.set_shader_parameter("brick_arm", preload("res://assets/textures/factory_brick/arm.jpg"))
	mat.set_shader_parameter("steel", preload("res://assets/textures/metal/metal.jpg"))
	mat.set_shader_parameter("businesses", preload("res://assets/textures/interiors/neighborhood.jpg"))
	mat.set_shader_parameter("specialists", preload("res://assets/textures/interiors/soma_shops.webp"))
	mat.set_shader_parameter("shop_walls", preload("res://assets/textures/interiors/shop_walls.jpg"))
	mat.set_shader_parameter("chair", preload("res://assets/textures/interiors/barber_chair.png"))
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
		if length < (0.05 if north else 1.0):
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
			# Surveyed jambs are too narrow for glass. Cover the fallback shell
			# window instead of squeezing a whole interior between adjacent shops.
			var shell_upper := (lot.shell_upper if lot.shop_tops.is_empty() else lot.shop_tops[i]) - base
			if width < 1.0:
				var foot := -0.32 - slope
				var head := shell_upper if is_finite(shell_upper) else 3.48
				_box(0, foot, width, head - foot, 0.075, PLASTER, lot.tint)
				continue
			if width < 3.6:
				_facet(width, slope, lot.key, i, north, shell_upper)
				continue
			_unit(width, lot.top - base, slope, lot.tint, lot.key + i * 137 + j * 47, north, shell_upper, lot.freight)


func _faces_street(center: Vector2, normal: Vector2, roads: Array[PackedVector2Array]) -> bool:
	for road in roads:
		for i in range(1, road.size()):
			var delta := Geometry2D.get_closest_point_to_segment(center, road[i - 1], road[i]) - center
			if delta.length_squared() < 576 and delta.dot(normal) > delta.length() * 0.85:
				return true
	return false


# Reserve names across lots, not just along a single polygon. This index lives
# only for the tile bake, so concurrent workers never race for a name.
func _business(w: float, preferred: int, has_sign: bool) -> int:
	var center := _origin + _right * w * 0.5
	var point := Vector2(center.x, center.z)
	var cell := Vector2i((point / SEPARATION).floor())
	var nearest := PackedFloat32Array()
	nearest.resize(16)
	nearest.fill(INF)
	for x in range(cell.x - 1, cell.x + 2):
		for y in range(cell.y - 1, cell.y + 2):
			for neighbor: Vector3 in _neighbors.get(Vector2i(x, y), []):
				var distance := point.distance_squared_to(Vector2(neighbor.x, neighbor.y))
				var name := int(neighbor.z)
				nearest[name] = minf(nearest[name], distance)
	# Near a streaming seam, adjacent tiles use opposite halves of the catalog.
	# Unsigned windows take the other half so they can't crowd out signs.
	var stride := 1
	var offset := (point - _tile_center).abs()
	if _tile_center.is_finite() and maxf(offset.x, offset.y) >= City.CELL * 0.5 - 2.0 * SEPARATION:
		var tile := Vector2i((_tile_center / City.CELL).floor())
		preferred = (preferred & 14) | ((tile.x + tile.y + int(not has_sign)) & 1)
		stride = 2
	# If every name is taken, maximize separation rather than wrapping to preferred.
	var slot := preferred
	for i in range(1, 16 / stride):
		if nearest[slot] >= SEPARATION * SEPARATION:
			break
		var candidate := (preferred + 5 * stride * i) % 16
		if nearest[candidate] > nearest[slot]:
			slot = candidate
	if not _neighbors.has(cell):
		_neighbors[cell] = []
	_neighbors[cell].append(Vector3(point.x, point.y, slot))
	return slot


# CUSTOM0: panel origin in the room, room width and one-based fascia row.
# A zero row keeps the generic interior on unsigned panels.
func _panel(x: float, y: float, w: float, h: float, z: float, kind: int, tint: Color,
		slot: int, left: float, width: float) -> void:
	if slot >= 0:
		var scale := 12.0 if slot >= 16 else 10.0
		_mesh.set_custom(0, Color((x - left) / scale, (y + 2.0) / 5.0, width / scale, (slot + 1) / 255.0))
	_front(x, y, w, h, z, kind, tint)
	_mesh.set_custom(0, Color.TRANSPARENT)


# Some surveys already trace individual bay windows. Keep their upper silhouette.
func _facet(w: float, slope: float, key: int, edge: int, north: bool, shell_upper: float) -> void:
	var accent: Color = (_trim[key % 6] if north else _tile[key % 6]).srgb_to_linear()
	var foot := -0.32 - slope
	var sill := 0.53 + slope
	var has_sign := w > 1.95 and key % 3 != 0
	var slot := _business(w, key % 16, has_sign) if north else (16 + key % 16 if has_sign else -1)
	var backing := maxf(3.42, shell_upper) if is_finite(shell_upper) else 3.42
	_front(0, foot, w, backing - foot, 0.03, PLASTER, accent)
	if w >= 1.15 and (key + edge) % 5 == 0:
		var x := (w - 1.06) * 0.5
		_panel(x, foot, 1.06, 2.67 - foot, 0.05, WOOD, accent, slot, 0, w)
		_box(x + 0.87, 0.94, 0.045, 0.31, 0.11, METAL, IVORY)
	else:
		var display := DISPLAY if slot >= 0 else DISPLAY + (key + edge) % 16
		_panel(0.08, sill, w - 0.16, 2.67 - sill, 0.05, display, accent, slot, 0, w)
		_box(0, sill - 0.1, w, 0.1, 0.16, METAL, IVORY)
	_box(0, 2.67, w, 0.68, 0.12, METAL, accent)
	if has_sign:
		_front(0.07, 2.78, w - 0.14, 0.46, 0.13, LETTERS + slot, accent)
		if slot == BARBER:
			_barber_pole(0.08)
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
	var slot := _business(w, key % 16, shop) if north else (16 + key % 16 if shop else -1)
	_panel(door, foot, 1.08, head - foot, 0.045, GLASS_DOOR if shop else WOOD, accent, slot, reveal, w - 2 * reveal)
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
		var sill := (0.39 if shop or north else 0.91) + slope * 0.6
		_front(x, foot, span, sill - foot, 0.08, PLASTER, accent)
		_box(x, sill - 0.09, span, 0.09, 0.165, METAL, IVORY if north else INK)
		var display := DISPLAY if slot >= 0 else DISPLAY + (key / 5) % 8 + 8
		_panel(x, sill, span, head - sill, 0.055, display, accent, slot, reveal, w - 2 * reveal)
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
		_front((w - sign_width) * 0.5, head + 0.07, sign_width, upper - head - 0.14, 0.175, LETTERS + slot, accent)
		if slot == BARBER:
			_barber_pole(reveal * 0.5 if left_door else w - reveal * 0.5)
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


func _barber_pole(x: float) -> void:
	# Chrome brackets hold the illuminated drum clear of the glass.
	for y in [1.56, 2.48]:
		_box(x - 0.045, y, 0.09, 0.07, 0.32, METAL, IVORY)
	const SIDES := 12
	var pivot := Vector3(x, 1.5, 0.34)
	for j in SIDES:
		var a := Vector3.BACK.rotated(Vector3.UP, j * TAU / SIDES) * 0.105
		var b := Vector3.BACK.rotated(Vector3.UP, (j + 1) * TAU / SIDES) * 0.105
		_quad(pivot + a, b - a, Vector3.UP * 1.1, POLE, IVORY, j * a.distance_to(b))
		if j % 2 == 0:
			var c := b.rotated(Vector3.UP, TAU / SIDES)
			_quad(pivot, c, a, METAL, IVORY, 0.0, b)
			_quad(pivot + Vector3.UP * 1.1, a, c, METAL, IVORY, 0.0, b)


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


func _quad(p: Vector3, u: Vector3, v: Vector3, kind: int, tint: Color,
		wrap := 0.0, diagonal := u + v) -> void:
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
		_mesh.set_uv(corner * size + Vector2(wrap, 0))
		_mesh.add_vertex(start + (basis * diagonal if corner == Vector2.ONE else a * corner.x + b * corner.y))
	for index in [0, 1, 2, 0, 2, 3]:
		_mesh.add_index(_count + index)
	_count += 4
