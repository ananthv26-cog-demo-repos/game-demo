extends "kit.gd"

const Shuttle := preload("ferry_shuttle.gd")
const PATINA := "285854"
const CityData := preload("res://scenes/world/city_data.gd")
const SIXTH := CityData.MARKET_SIXTH
const STOPS := [0, 108, 193, 218, 327, 436, 546, 584, 665, 822, 907, 1008, 1077, 1220, 1375, 1562]
const EDGE := 8.2
const DIVIDER := 4.92

var world: Node3D
var crown: Mesh


func build(city: Node3D) -> void:
	world = city
	crown = _leaves()
	var direction := SIXTH.normalized()
	var across := direction.orthogonal()
	# Round both corners of the F line, leaving the clock approach pedestrian-only.
	var steuart := Vector2(84.53, 87.52)
	var don_chee := Vector2(149.8, 23.74)
	var entry := direction * 18
	var turn := steuart.normalized() * 18
	var exit := steuart + steuart.direction_to(don_chee) * 18
	_market(entry)
	_tracks(entry, turn, Vector2.ZERO)
	_tracks(turn, steuart - turn)
	_tracks(steuart - turn, exit, steuart)
	_tracks(exit, don_chee)
	for distance in range(14, STOPS.back(), 15):
		var near_crossing := false
		for crossing in STOPS:
			if abs(distance - crossing) < 14:
				near_crossing = true
		if near_crossing:
			continue
		for side in [-1, 1]:
			var p: Vector2 = direction * distance + across * side * 11.6
			if distance % 2 and distance < 340:
				street_tree(&"Vase" if side > 0 else &"Compact", ground(p + direction * 6.8), distance * 0.2, 1.0)
			if distance < 450 or distance % 2 == 0:
				palm(p + direction * 3.5 if distance == 164 else p, 8.3 + sin(distance * 0.74 + side) * 2.4)
			if distance % 2 == 0:
				var pos := ground(p + direction * 3)
				part(METAL, pos + Vector3.UP * 4, Vector3(0.19, 8, 0.19), "284d4c", "round")
				beam(pos + Vector3.UP * 7.9, ground(direction * (distance + 3)) + Vector3.UP * 6.7, 0.045)
				part(LIGHT, pos + Vector3.UP * 8.1, Vector3(0.84, 0.52, 0.84), IVORY, "oval")
				if distance < 340:
					lamp(pos + Vector3.UP * 7.4, 12)
					prop("bay_transit_bench", ground(p + direction * 5), -0.785 - side * PI / 2)
					prop("coastal_pocket_planter", ground(p - direction * 1.6))
					prop("curbside_bike_dock" if distance % 4 else "three_stream_recycling_station",
						ground(p - direction * 4), -0.785 - side * PI / 2)
	for distance in [0, 193, 327, 546, 907, 1077]:
		for side in [-1, 1]:
			var at := ground(direction * (distance + 8) + across * side * 9.4)
			prop("san_francisco_street_signal", at, -0.785, 155)
			prop("coastal_pocket_planter", at + Vector3(-2, 0, 2), 0.78)
			if distance == 0:
				part(METAL, at + Vector3.UP * 3.65, Vector3(2.7, 0.5, 0.14), IVORY, "box", Vector3(0, -0.78, 0))
				var plaque := lettering("MARKET  ST" if side > 0 else "STEUART  ST", at + Vector3(-0.07, 3.65, 0.07), 2.37, INK, -0.78)
				plaque.material_override.emission_enabled = false
	# Rows in the Embarcadero median frame the clear route from the street end.
	for i in range(-12, 13):
		if i == 0:
			continue
		var p := Shuttle.MEDIAN + Shuttle.AXIS * (i * 12.0)
		palm(p, 11 + cos(i * 1.75) * 2.1)
		if abs(i) < 5:
			var at := ground(p + Vector2(2.4, 3.25))
			prop("coastal_wayfinder_lamp", at, -0.93)
			lamp(at + Vector3.UP * 3.7, 11, IVORY, 140)
	for i in range(-5, 6):
		if abs(i) < 2:
			continue
		var p := Vector2(81, -84) + Vector2(0.59, 0.81) * (i * 12.0)
		# Leave a full-width gap opposite the marked market crossing.
		var planter := p + Vector2(2, 3)
		if i == -2:
			p -= Vector2(0.59, 0.81) * 2.1
		palm(p, 9 + cos(i * 4.6))
		prop("bay_transit_bench", ground(p + Vector2(-2, -3)), -0.93)
		prop("coastal_pocket_planter", ground(planter), -0.93)
	for side in [-1, 1]:
		# Resume on the plaza side of the Embarcadero, clear of the curb lane.
		for distance in [6, 27, 48, 89, 105, 122]:
			var pole := ground(-direction * distance + across * side * 7.8)
			part(METAL, pole + Vector3.UP * 2.6, Vector3(0.18, 5.2, 0.18), PATINA, "round")
			block(pole + Vector3.UP * 2.6, Vector3(0.2, 5.2, 0.2))
			part(METAL, pole + Vector3.UP * 0.17, Vector3(0.5, 0.42, 0.5), PATINA, "round")
			for y in [4.76, 5.32]:
				part(METAL, pole + Vector3.UP * y, Vector3(0.54, 0.14, 0.54), PATINA, "round")
			part(LIGHT, pole + Vector3.UP * 5.04, Vector3(0.47, 0.54, 0.47), IVORY, "round")
			lamp(pole + Vector3.UP * 4.89, 15, IVORY, 180)
		var p: Vector2 = Vector2(14, -14) + Vector2(9, 9) * side
		prop("waterfront_ferry_wayfinding", ground(p), -0.8)
		var base := ground(p) + Vector3.UP * 2.72
		hologram(base, -0.8, 1.34, false)
		var high := ground(direction * 63 + across * 15 * side)
		beam(high, high + Vector3.UP * 8, 0.32, INK)
		hologram(high + Vector3.UP * 8, -0.785, 4.6, side < 0)
		prop("coastal_transit_shelter", ground(p + Vector2(4, 4) * side), 2.34)
		prop("neighborhood_newsrack", ground(p + Vector2(6, 6) * side), -0.8)
	_waterfront_line()
	finish()
	parent.add_child(Shuttle.new(city))


func _waterfront_line() -> void:
	# Inlaid heads and flangeways, flush through the pedestrian crossing.
	for i in range(Shuttle.NORTH - 6, Shuttle.SOUTH + 6):
		for side in [-1, 1]:
			var a := ground(Shuttle.point(i, side * 0.72))
			var b := ground(Shuttle.point(i + 1, side * 0.72))
			beam(a - Vector3.UP * 0.062, b - Vector3.UP * 0.062, 0.16, "342f2e")
			beam(a - Vector3.UP * 0.01, b - Vector3.UP * 0.01, 0.084, "c2bfb8")
	_ferry_stop(Shuttle.NORTH, "PLAZA NORTH")
	_ferry_stop(Shuttle.PLAZA, "FERRY PLAZA")
	_ferry_stop(Shuttle.SOUTH, "PLAZA SOUTH")


func _ferry_stop(at: float, label: String) -> void:
	var yaw := PI - Shuttle.AXIS.angle()
	for i in range(-5, 5):
		var a := ground(Shuttle.point(at + i, -1.9)) - Vector3.UP * 0.09
		var b := ground(Shuttle.point(at + i + 1, -1.9)) - Vector3.UP * 0.09
		beam(a, b, 0.24, "f8b941", STONE)
	var foot := ground(Shuttle.point(at + 5.5, -2.9))
	var top := foot + Vector3.UP * 3.35
	beam(foot, top, 0.12, PATINA)
	block(foot + Vector3.UP * 1.7, Vector3(0.18, 3.4, 0.18))
	part(METAL, foot + Vector3.UP * 0.19, Vector3(0.32, 0.38, 0.32), PATINA, "round")
	part(METAL, top, Vector3(2.3, 0.88, 0.12), PATINA, "box", Vector3(0, yaw, 0))
	part(LIGHT, top + Vector3.UP * 0.44, Vector3(2.3, 0.045, 0.14), CYAN, "box", Vector3(0, yaw, 0))
	for angle in [yaw, yaw + PI]:
		var face := top + Basis(Vector3.UP, angle).z * 0.078
		lettering(label, face + Vector3.UP * 0.13, 2.02, IVORY, angle)
		lettering("F   /   HERITAGE SHUTTLE", face - Vector3.UP * 0.22, 1.95, AMBER, angle)


func ground(p: Vector2) -> Vector3:
	return Vector3(p.x, world.ground_height(p), p.y)


func _market(entry: Vector2) -> void:
	var direction := SIXTH.normalized()
	var across := direction.orthogonal()
	_tracks(SIXTH, entry)
	var start := entry.length()
	var junctions := CityData.market_junctions()
	for i in 3:
		var junction := junctions[i]
		var end := junction - 15.0
		for side: int in [-1, 1]:
			var edge := across * (side * EDGE)
			_paint(direction * start + edge, direction * end + edge, 0.11, "ffce42")
			# Keep the 3 m dash / 9 m gap phase relative to Steuart, not each block.
			var divider := across * (side * DIVIDER)
			var dash := start + fposmod(23.0 - start, 12.0)
			while dash + 3.0 <= end:
				_paint(direction * dash + divider, direction * (dash + 3.0) + divider, 0.12, IVORY)
				dash += 12.0
		start = junction + 15.0


# Follow the grade in short chords, with paint below the heads of the rails.
func _paint(a: Vector2, b: Vector2, width: float, tint: String) -> void:
	var count := ceili(a.distance_to(b) / 6.0)
	var p := ground(a)
	for i in count:
		var q := ground(a.lerp(b, float(i + 1) / count))
		var basis := Basis.looking_at(q - p)
		part(STONE, (p + q) / 2, Vector3(width, 0.05, p.distance_to(q)), tint, "box", basis.get_euler())
		p = q


func _tracks(a: Vector2, b: Vector2, corner := Vector2.INF) -> void:
	var side := a.direction_to(b).orthogonal()
	var count := ceili(a.distance_to(b) / 6)
	if corner.is_finite():
		count = 32
		side = a.direction_to(corner).orthogonal()
	var p := a
	for i in count:
		var t := float(i + 1) / count
		var q := a.lerp(b, t)
		var next_side := side
		if corner.is_finite():
			var start := a.lerp(corner, t)
			var end := corner.lerp(b, t)
			q = start.lerp(end, t)
			next_side = start.direction_to(end).orthogonal()
		for offset in [-2.61, -1.17, 1.17, 2.61]:
			beam(ground(p + side * offset), ground(q + next_side * offset), 0.094, "bec9c5")
		p = q
		side = next_side


func palm(p: Vector2, h: float) -> void:
	var pos := ground(p)
	part(STONE, pos + Vector3.UP * h / 2, Vector3(0.48, h, 0.48), "765f4b", "round")
	for i in 15:
		part(STONE, pos + Vector3.UP * h * (i + 0.5) / 15, Vector3(0.52, 0.12, 0.52), "594433", "round")
	part(OAK, pos + Vector3.UP * (h - 0.52), Vector3(0.96, 1.73, 0.96), "8e8b41", "oval")
	block(pos + Vector3.UP * h / 2, Vector3(0.5, h, 0.5))
	var fronds := MeshInstance3D.new()
	fronds.mesh = crown
	fronds.position = pos + Vector3.UP * h
	fronds.rotation.y = h
	fronds.scale *= 0.8 + 0.03 * h
	fronds.visibility_range_end = 580
	parent.add_child(fronds)


func _leaves() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var material := _finish_material(OAK)
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(material)
	var rng := RandomNumberGenerator.new()
	rng.seed = 428
	for i in 36:
		var axis := Vector3.FORWARD.rotated(Vector3.UP, i * 2.4)
		var rise := 0.5 + 0.09 * i
		var length := rng.randf_range(2.65, 4.1) - 0.043 * i
		for j in range(1, 31):
			var t := j / 31.0
			var root := axis * length * t + Vector3.UP * (rise * t - 2.2 * t * t)
			var tip := root + axis * 0.11 + Vector3.UP * (rise - 4.4 * t) * 0.04
			for side in [-1, 1]:
				var blade: Vector3 = axis.cross(Vector3.UP) * side * (0.15 + 0.5 * sin(PI * t))
				var color := Color("427437").lerp(Color("bfce54"), rng.randf_range(0.0, 0.68))
				st.set_color(color)
				st.add_vertex(root)
				st.add_vertex(tip)
				st.add_vertex(root + blade + axis * 0.27 - Vector3.UP * rng.randf_range(0.22, 0.55))
	st.generate_normals()
	return st.commit()
