extends "res://scenes/world/street_faces.gd"
## Batched shop fittings and residential millwork. Local +Z points at the street;
## keep solid fittings inside the pedestrian survey's 85 cm clearance.
const Marina := preload("marina.gd")
const CHESTNUT := Vector2(-3660.34, -679.94)
const LOMBARD := Vector2(-3639.64, -572.31)
const LIGHT := LETTERS + 28
const BRASS := Color(0.69, 0.39, 0.14)
const SAGE := Color(0.06, 0.18, 0.085)
const BLADES := [11, 11, 2, 3, 1, 5, 6, 7, 11, 0, 10, 3, 4, 5, 6, 7]


class ParkBuilding extends Lot:
	# DataSF building footprints (ynuv-fyni), parcel SF0409002: hgt_median_m.
	const HEIGHTS := {"201006.0149580": 4.25, "201006.0166479": 3.47}
	const FORK := Vector2(-3285.1, -1175.6)
	const WALK := Vector2(-3289.0, -1173.2)


func dress(data: City, lot: Lot) -> void:
	if lot is ParkBuilding:
		_park(data, lot)
		return
	var roads := data.roads_in(lot.bounds.grow(22))
	var ring := lot.ring
	for i in ring.size():
		var a := ring[i]
		var b := ring[i - 1]
		var length := a.distance_to(b)
		if length < 1.25:
			continue
		var axis := a.direction_to(b)
		var facing := -axis.orthogonal()
		var mid := a.lerp(b, 0.5)
		if not _street(mid, facing, roads):
			continue
		_right = Vector3(axis.x, 0, axis.y)
		_out = Vector3(facing.x, 0, facing.y)
		var units := maxi(1, roundi(length / 8.2))
		var width := length / units
		for j in units:
			var start := a + axis * width * j
			var center := start + axis * width * 0.5
			var base := data.height_at(center)
			var slope := maxf(absf(base - data.height_at(start)), absf(base - data.height_at(start + axis * width)))
			if slope > 0.86:
				continue
			_origin = Vector3(start.x, base, start.y)
			var key := lot.key + i * 113 + j * 29
			var grid := (center - CHESTNUT).rotated(Marina.GRID)
			var shop := absf(grid.y) < 23 and grid.x > -600 and grid.x < 360
			var motel := absf((center - LOMBARD).rotated(Marina.GRID).y) < 23
			var cross := absf(grid.x) < 19 and grid.y > 0 and grid.y < 155
			var retail := shop or motel or cross
			var accent: Color = _trim[(key / 5) % 6].srgb_to_linear()
			var top := lot.top - base
			var head := 3.6 + slope
			if width >= 4.0:
				_entry(width, slope, key, accent, lot.tint, retail)
				if retail:
					# Index in street order rather than repeating a random tenant next door.
					var along := grid.x if absf(axis.x) > 0.7 else grid.y
					var slot := posmod(floori(along / 7.5) * 5 + (3 if facing.x + facing.y > 0 else 0), 16)
					# Keep Chestnut's tenant sequence through the Fillmore overlap.
					if not shop and (motel or cross) and width > 7 and key % 4 == 0:
						slot = 9 if motel else 10
					_shop(width, slope, key, slot, accent)
				else:
					_home(width, slope, key, accent)
			else:
				_front(0, -1, width, head + 1, 0.055, PLASTER, lot.tint)
				_front(0.09, 0.68 + slope, width - 0.18, 1.93, 0.08, DISPLAY + key % 8 + (0 if retail else 8), accent)
				_box(0, 0.59 + slope, width, 0.1, 0.23, METAL, IVORY)
			_box(0, head - 0.1, width, 0.16, 0.39, METAL, IVORY)
			_upper(width, head, top, lot.key, lot.tint, accent, key)


func _park(data: City, lot: ParkBuilding) -> void:
	var ring := lot.ring
	for i in ring.size():
		var a := ring[i]
		var b := ring[i - 1]
		var mid := a.lerp(b, 0.5)
		var axis := a.direction_to(b)
		var facing := -axis.orthogonal()
		var width := a.distance_to(b)
		var ground := data.height_at(mid)
		var height := lot.top - ground
		_origin = Vector3(a.x, ground, a.y)
		_right = Vector3(axis.x, 0, axis.y)
		_out = Vector3(facing.x, 0, facing.y)
		_front(0, -0.3, width, height + 0.28, 0.03, PLASTER, lot.tint)
		_box(0, -0.3, width, 0.66, 0.085, BRICK, BRASS)
		_box(-0.14, height - 0.24, width + 0.28, 0.21, 0.26, METAL, SAGE)
		_box(0, height - 0.32, width, 0.08, 0.17, METAL, BRASS)
		var entry := facing.dot(mid.direction_to(ParkBuilding.FORK)) > 0.8
		if entry:
			var x := width * 0.5 - 0.54
			_front(x, -0.05, 1.08, 2.36, 0.10, WOOD, SAGE)
			_box(x + 0.88, 0.94, 0.046, 0.32, 0.17, METAL, BRASS)
			for post: float in [x - 0.16, x + 1.08]:
				_box(post, -0.10, 0.16, 2.51, 0.24, BRICK, BRASS)
			_box(x - 0.35, 2.41, 1.78, 0.13, 0.74, METAL, SAGE)
			if facing.x < -0.8:
				_path(data, ParkBuilding.WALK, mid, 0.04)
			else:
				_path(data, ParkBuilding.FORK, mid, 0.025)
			continue
		var count := maxi(1, roundi(width / 3.0))
		var span := width / count
		for j in count:
			var x := j * span + 0.32
			_front(x, 1.68, span - 0.64, 0.84, 0.06, SHUTTER, SAGE)
			for y: float in [1.59, 2.52]:
				_box(x - 0.08, y, span - 0.48, 0.09, 0.21, METAL, SAGE)
			_box(x + span * 0.5 - 0.36, 1.68, 0.08, 0.84, 0.13, METAL, BRASS)


# Follow the existing terrain collider. The footpath never enters the road network.
func _path(data: City, start: Vector2, end: Vector2, lift: float) -> void:
	var along := start.direction_to(end)
	var across := -along.orthogonal()
	var rows := ceili(start.distance_to(end) / 0.75)
	_right = Vector3.RIGHT
	_out = Vector3.BACK
	for i in rows:
		var a := start.lerp(end, float(i) / rows)
		var b := start.lerp(end, float(i + 1) / rows)
		for j in 2:
			var p := a + across * (j - 1) * 0.8
			var q := p + across * 0.8
			var r := p + (b - a)
			var h := data.height_at(p)
			_origin = Vector3(p.x, h + lift, p.y)
			var u := Vector3(q.x - p.x, data.height_at(q) - h, q.y - p.y)
			var v := Vector3(r.x - p.x, data.height_at(r) - h, r.y - p.y)
			_quad(Vector3.ZERO, u, v, PLASTER, IVORY.lerp(BRASS, 0.15 if j == i % 2 else 0.26))


func _street(mid: Vector2, facing: Vector2, roads: Array[PackedVector2Array]) -> bool:
	for road in roads:
		for i in range(1, road.size()):
			var a := road[i - 1]
			var b := road[i]
			if absf(a.direction_to(b).dot(facing)) > 0.35:
				continue
			var delta := Geometry2D.get_closest_point_to_segment(mid, a, b) - mid
			if delta.length_squared() < 484 and delta.dot(facing) > delta.length() * 0.90:
				return true
	return false


func _entry(w: float, slope: float, key: int, trim: Color, paint: Color, retail: bool) -> void:
	var foot := -0.4 - slope
	var h := 2.66 + slope
	var end := w - 1.86
	var wall := BRICK if key % 5 == 2 else PLASTER
	_front(0, foot, w, h + 1 - foot, 0.035, wall, paint)
	for x in [0.0, end, w - 0.32]:
		_box(x, foot, 0.32, h + 0.29 - foot, 0.42, wall, paint)
		_box(x, foot, 0.32, 0.55 - foot, 0.46, METAL, trim)
	# Pull handles, deep reveals, individual buzzers and an illuminated access reader.
	_front(end + 0.37, foot, 1.11, h - foot, 0.063, GLASS_DOOR if retail else WOOD, trim)
	_box(end + 0.51, 0.89, 0.044, 0.44, 0.16, METAL, BRASS)
	_box(end + 0.32, h - 0.08, 1.22, 0.16, 0.45, METAL, trim)
	_front(end + 0.04, 1.04, 0.24, 0.46, 0.44, METAL, INK)
	for j in 4:
		_front(end + 0.07, 1.09 + j * 0.08, 0.17, 0.035, 0.45, METAL, BRASS)
	_front(end + 0.067, 1.4, 0.18, 0.045, 0.455, LIGHT + key % 4, IVORY)


func _home(w: float, slope: float, key: int, trim: Color) -> void:
	var span := w - 2.18
	if key % 3 == 0 or span > 6.4:
		_front(0.32, -1.4, span, 4 + slope, 0.075, SHUTTER, trim)
		for j in 4:
			_box(0.36 + j * span * 0.25, 1.83 + slope, span * 0.25 - 0.08, 0.32, 0.105, METAL, INK)
		_front(0.4, 2.31 + slope, span - 0.16, 0.035, 0.11, LIGHT + 1, IVORY)
		_box(0.32, 2.54 + slope, span, 0.17, 0.4, METAL, trim)
	else:
		_front(0.32, 0.82 + slope, span, 1.84, 0.14, DISPLAY + 8 + key % 8, trim)
		_box(0.29, 0.74 + slope, span + 0.06, 0.12, 0.49, METAL, IVORY)
		_box(0.29, 2.63 + slope, span + 0.06, 0.12, 0.4, METAL, trim)
	_box(0, 2.82 + slope, w, 0.11, 0.53, METAL, trim)
	for j in 3:
		_box(w - 1.71 + j * 0.52, 2.99 + slope, 0.45, 0.32, 0.16, METAL, BRASS)
		_front(w - 1.65 + j * 0.52, 3.18 + slope, 0.33, 0.04, 0.17, METAL, INK)


func _shop(w: float, slope: float, key: int, slot: int, trim: Color) -> void:
	var span := w - 2.18
	var sill := 0.31 + slope
	_front(0.32, sill, span, 2.35, 0.09, DISPLAY + slot % 8, trim)
	_box(0.32, -1.4, span, 1.4 + sill, 0.38, PLASTER, trim)
	_box(0.32, sill, span, 0.08, 0.5, METAL, BRASS)
	# Merchandise within the display case, behind the mullions.
	if slot % 8 in [0, 1, 3, 4, 7]:
		_box(0.34, sill + 0.51, span - 0.04, 0.07, 0.31, METAL, trim)
		for i in 6:
			var x := 0.58 + span * 0.12 + i * 0.117
			var size := 0.17 + (key + i) % 4 * 0.033
			_box(x, sill + 0.58, 0.08, size, 0.23, METAL, SAGE if i % 2 else BRASS)
			_box(x + 0.02, sill + 0.58 + size, 0.04, 0.08, 0.215, METAL, SAGE)
	var panes := maxi(2, roundi(span / 1.32))
	for i in range(1, panes):
		_box(0.29 + span * i / panes, sill, 0.06, 2.35, 0.37, METAL, trim)
	_box(0.32, sill + 1.89, span, 0.06, 0.39, METAL, trim)
	_box(0, sill + 2.35, w, 0.82, 0.48, METAL, trim)
	var sign := minf(w - 0.15, 6.52)
	_front((w - sign) / 2, sill + 2.37, sign, 0.78, 0.505, LETTERS + slot, trim)
	_front(0, sill + 2.33, w, 0.048, 0.51, LIGHT + slot % 4, IVORY)
	if key % 4 < 2:
		var fabric := CANVAS if key % 2 else STRIPE
		var edge := Vector3(0.1, sill + 2.09, 1.44)
		var u := Vector3.RIGHT * (w - 0.2)
		var v := Vector3(0, 0.28, -1.07)
		_quad(edge, u, v, fabric, trim)
		_quad(edge + v, u, -v, CANVAS, trim)
		_front(0.1, sill + 1.94, w - 0.2, 0.16, 1.44, fabric, trim)
	elif w > 5.4:
		_blade(w - 0.42, sill + 2.57, BLADES[slot])


func _blade(x: float, y: float, slot: int) -> void:
	for lift in [0.24, 3.28]:
		_box(x, y + lift, 0.13, 0.09, 1.2, METAL, INK)
	_offset_box(x, y, 0.13, 3.6, 0.74, 1.5, INK)
	for side: int in [-1, 1]:
		var p := Vector3(x + 0.065 + 0.079 * side, y, 1.1 - side * 0.36)
		_quad(p, Vector3.UP * 3.6, Vector3.BACK * 0.72 * side, LETTERS + 16 + slot, IVORY)
	_front(x, y, 0.13, 3.6, 1.52, LIGHT + slot % 4, IVORY)


func _offset_box(x: float, y: float, w: float, h: float, back: float, front: float, tint: Color) -> void:
	var saved := _origin
	_origin += _out * back
	_box(x, y, w, h, front - back, METAL, tint)
	_quad(Vector3(x + w, y, 0), Vector3.LEFT * w, Vector3.UP * h, METAL, tint)
	_origin = saved


func _upper(w: float, y: float, top: float, key: int, paint: Color, trim: Color, unit: int) -> void:
	var h := top - y
	if w >= 4 and key % 5 < 3:
		var depth := 0.71 + 0.19 * (key % 2)
		var cheek := 0.63 if key % 3 else 0.19
		var span := w * 0.48
		var x := (w - span) * 0.5
		_front(x, y, span, h, depth, BAY, paint)
		_quad(Vector3(x - cheek, y, 0), Vector3(cheek, 0, depth), Vector3.UP * h, SIDE, paint)
		_quad(Vector3(x + span, y, depth), Vector3(cheek, 0, -depth), Vector3.UP * h, SIDE, paint)
		var floors := maxi(1, roundi(h / 3.4))
		for j in floors:
			_box(x - 0.09, y + j * h / floors, span + 0.18, 0.17, depth + 0.14, METAL, IVORY)
		_box(x - 0.12, top - 0.18, span + 0.24, 0.24, depth + 0.24, METAL, trim)
	elif w > 3.4:
		for j in maxi(1, roundi(h / 3.4)):
			var sill := y + j * 3.4 + 0.18
			_box(0.17, sill, w - 0.34, 0.14, 0.92, METAL, trim)
			if (unit + j) % 3 == 0:
				_planter(0.36 + (unit + j) % 2 * (w - 2.4), sill + 0.14)
			_offset_box(0.17, sill + 1.05, w - 0.34, 0.065, 0.81, 0.91, BRASS)
			_offset_box(0.17, sill + 0.64, w - 0.34, 0.035, 0.83, 0.87, trim)
			for i in 7:
				_offset_box(0.17 + i * (w - 0.39) / 6, sill, 0.045, 1.05, 0.83, 0.89, trim)
			if key % 2 == 0:
				_front(0.17, sill + 0.03, w - 0.34, 0.045, 0.94, LIGHT + 1, IVORY)
	_box(0, top - 0.24, w, 0.26, 0.52, METAL, IVORY)
	if key % 4 == 0:
		for i in 3:
			_box(0, top - 0.64 + 0.14 * i, w, 0.05, 0.47, METAL, trim)


func _planter(x: float, y: float) -> void:
	_offset_box(x, y, 1.59, 0.37, 0.35, 0.77, Color(0.43, 0.14, 0.07))
	for i in 24:
		var angle := i * 2.4
		var start := Vector3(x + 0.09 + i * 0.058, y + 0.32, 0.55)
		var rise := Vector3(0.23 * sin(angle), 0.31 + 0.2 * cos(angle), 0.41 * sin(angle * 3))
		var leaf := Vector3(0.11, 0, 0.08 * cos(angle))
		_quad(start, leaf, rise, PLASTER, SAGE.lightened(0.05 * (i % 3)))
