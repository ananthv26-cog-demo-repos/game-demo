extends "kit.gd"

const LIMESTONE := "fff4dc"
const PATINA := "498787"
const GLAZE := "39586c"

var uplights: Array[SpotLight3D] = []
var hands: Array[Node3D] = []


func build(clock: Node) -> void:
	# Tower axis is the local origin. The long hall sits behind it toward the bay.
	solid(STONE, Vector3(0, -0.5, -24), Vector3(210, 1, 56), "d6b5a2")
	var slope := Vector3(0.055, 0, 0)
	part(STONE, Vector3(0, -0.56, 10), Vector3(210, 0.46, 12.1), "d6b5a2", "box", slope)
	block(Vector3(0, -0.56, 10), Vector3(210, 0.46, 12.1))
	solids.get_child(-1).rotation = slope
	for side in [-1, 1]:
		_wing(side)
		# Shopfronts under the arches, with a continuous open aisle behind them.
		room("bar" if side < 0 else "shop", Vector3(side * 23, 0, 1))
		solid(STONE, Vector3(side * 59.5, 2.5, -3.55), Vector3(63, 5, 9.2), "cdae91")
		solid(STONE, Vector3(side * 17, 2.5, -3.55), Vector3(2, 5, 9.2), LIMESTONE)
		for x in range(32, 90, 6):
			_bay_window(Vector3(side * x, 2.56, 1.1), 4.6, 3.7)
		for x in range(12, 96, 6):
			var column := Vector3(side * x, 5.7, -25)
			part(METAL, column, Vector3(0.54, 11.4, 0.54), PATINA, "round")
			block(column, Vector3(0.54, 11.4, 0.54))
		for i in 3:
			var x: float = side * (18 + i * 36)
			part(METAL, Vector3(x, 18, 3), Vector3(0.12, 8, 0.12), INK, "round")
			part(HIDE, Vector3(x + 1.5, 21, 3), Vector3(3, 1.6, 0.06), "ef6951" if i == 0 else PATINA)
	for side in [-1, 1]:
		prop("waterfront_ferry_wayfinding", Vector3(side * 5, 0, 2))
		prop("coastal_pocket_planter", Vector3(side * 5, 0, 3))
		for i in 5:
			var x: float = side * (20 + i * 18)
			lamp(Vector3(x, 3, 6), 10, IVORY, 185)
			_uplight(Vector3(x, 0.32, 8), 19)
		_uplight(Vector3(side * 4, 16.5, 11), 36)
	for x in [-10, 0, 10]:
		_arch(x, 13, 7.2, 4.3)
		lamp(Vector3(x, 6, 11), 11, AMBER, 180)
	for x in [-15, -5, 5, 15]:
		_uplight(Vector3(x, 0.2, 16), 19)
		solid(STONE, Vector3(x, 5.65, 8), Vector3(1.5, 11.3, 10), LIMESTONE)
		part(STONE, Vector3(x, 6.9, 8), Vector3(1.94, 0.51, 10.7), LIMESTONE)
		for dx in [-0.48, 0.48]:
			part(STONE, Vector3(x + dx, 3.4, 13.05), Vector3(0.53, 6.8, 0.53), LIMESTONE, "round")
	part(STONE, Vector3(0, 13.75, 6), Vector3(32, 4.6, 14), LIMESTONE)
	part(STONE, Vector3(0, 16.1, 6), Vector3(33, 0.55, 15), LIMESTONE)
	part(METAL, Vector3(0, 13.7, 13.05), Vector3(27, 2.5, 0.18), INK)
	lettering("F E R R Y   B U I L D I N G", Vector3(0, 13.7, 13.18), 23)
	# Glazed lantern and exposed steel over the through concourse.
	for side in [-1, 1]:
		part("glass", Vector3(0, 13, -16.5 + side * 4.5), Vector3(201, 0.18, 10.2),
			"ffffff", "box", Vector3(side * 0.45, 0, 0))
		part(METAL, Vector3(0, 10.85, -16.5 + side * 9), Vector3(202, 0.48, 0.6), PATINA)
		for x in range(-100, 101, 5):
			beam(Vector3(x, 10.8, -16.5 + side * 9), Vector3(x, 15.2, -16.5), 0.19, PATINA)
			beam(Vector3(x, 10.8, -16.5 + side * 9), Vector3(x, 10.8, -16.5), 0.16, PATINA)
			beam(Vector3(x, 13, -16.5 + side * 4.5), Vector3(x, 10.8, -16.5), 0.13, PATINA)
	part(METAL, Vector3(0, 11, -34), Vector3(202, 0.46, 17), PATINA)
	for side in [-1, 1]:
		for i in 8:
			var x: float = side * (23 + 9 * i)
			_bay_window(Vector3(x, 2.6, -8.23), 7.8, 3.9)
			part(METAL, Vector3(x, 5, -8.48), Vector3(9, 0.9, 0.72), PATINA)
			part(LIGHT, Vector3(x, 4.53, -8.6), Vector3(7.8, 0.09, 0.18), AMBER)
			if i % 2 == 0:
				prop("coastal_pocket_planter", Vector3(x, 0, -10))
				prop("bay_transit_bench", Vector3(x, 0, -24))
			else:
				prop("three_stream_recycling_station", Vector3(x, 0, -24))
				lamp(Vector3(x, 4, -11), 8)
		for i in range(1, 4):
			lettering(["", "GATE  B", "GATE  C", "GATE  D"][i] if side > 0 else ["", "GATE  E", "GATE  F", "GATE  G"][i],
				Vector3(side * i * 26, 5, -8.92), 4.3, IVORY, PI)
	for x in range(-99, 100, 6):
		part(LIGHT, Vector3(x, 10.65, -16.5), Vector3(3.5, 0.08, 0.22), IVORY)
		if abs(x) > 12:
			prop("bay_transit_bench", Vector3(x, 0, -39), PI)
	for x in range(-102, 25, 3):
		part(METAL, Vector3(x, 0.6, -51.7), Vector3(0.1, 1.2, 0.1), PATINA)
		if x % 15 == 0:
			prop("waterfront_mooring_bollard", Vector3(x, 0, -50.6))
	for y in [0.25, 0.65, 1.18]:
		part(METAL, Vector3(-39, y, -51.7), Vector3(126, 0.07, 0.07), PATINA)
	block(Vector3(-39, 0.6, -51.7), Vector3(126, 1.2, 0.1))
	_tower()
	finish()
	clock.minute_changed.connect(_time)
	_time(clock.weekday, clock.minute)


func _wing(side: int) -> void:
	var center := Vector3(side * 58, 0, 0)
	part(STONE, center + Vector3(0, 9.6, -2), Vector3(85, 10.4, 11.5), LIMESTONE)
	for i in 14:
		var x: float = side * (19 + i * 6)
		_arch(x, 4.2, 3.5, 2.3)
		_bay_window(Vector3(x, 9.4, 3.8), 4.35, 4.15)
		_arch(x, 4.1, 10, 2.18)
		var post := Vector3(x + side * 3, 6.9, 3.5)
		solid(STONE, post, Vector3(1.4, 13.8, 1.4), LIMESTONE)
		for y in [0.5, 3.45, 7, 10, 13.8]:
			part(STONE, Vector3(post.x, y, 3.5), Vector3(1.75, 0.45, 1.9), LIMESTONE)
		part(LIGHT, Vector3(x, 4.45, 3.2), Vector3(2.7, 0.08, 0.2), AMBER)
	for y in [6.4, 13.3, 14.65]:
		part(STONE, center + Vector3(0, y, 4), Vector3(85, 0.47, 1.4), LIMESTONE)
	part(METAL, center + Vector3(0, 15, -1.8), Vector3(86, 0.34, 13), PATINA)


func _bay_window(p: Vector3, w: float, h: float) -> void:
	part(STONE, p, Vector3(w, h, 0.14), GLAZE)
	part(LIGHT, p + Vector3(0, 0.38 * h, 0), Vector3(w, 0.13, 0.17), AMBER)
	for i in range(-2, 3):
		part(STONE, p + Vector3(i * w / 5, 0, 0), Vector3(0.09, h, 0.24), BRASS)
	for i in [-1, 1]:
		part(METAL, p + Vector3(0, h * 0.27 * i, 0.1), Vector3(w, 0.09, 0.12), INK)


func _arch(x: float, z: float, spring: float, r: float) -> void:
	for i in 19:
		var angle := PI * (i + 0.5) / 19
		var p := Vector3(x + cos(angle) * r, spring + sin(angle) * r, z)
		part(STONE, p, Vector3(r * 0.21, r * 0.19, 0.76), LIMESTONE, "box", Vector3(0, 0, angle))
		part(LIGHT, p - Vector3(0, 0, 0.3), Vector3(r * 0.23, r * 0.19, 0.1), AMBER, "box", Vector3(0, 0, angle))


func _tower() -> void:
	part(STONE, Vector3(0, 32.5, 0), Vector3(12.4, 42, 12.4), LIMESTONE)
	for tier in [[51, 14], [53, 13.6], [60, 14], [61, 14.5], [65, 8], [69, 5]]:
		part(STONE, Vector3(0, tier[0], 0), Vector3(tier[1], 0.76, tier[1]), LIMESTONE)
	for side in 4:
		var face := Node3D.new()
		face.rotation.y = side * PI / 2
		parent.add_child(face)
		var trim := preload("kit.gd").new(face)
		for x in [-5.85, 5.85]:
			trim.part(STONE, Vector3(x, 32.4, 6.29), Vector3(0.76, 37, 0.64), LIMESTONE)
		for y in [21, 29, 36]:
			trim.part(METAL, Vector3(0, y, 6.22), Vector3(0.46, 2.4, 0.12), INK)
		for i in range(-5, 6):
			trim.part(METAL, Vector3(i, 52, 6.22), Vector3(0.44, 0.96, 0.1), PATINA)
		for depth in [0, 1]:
			var diameter: float = 8.9 - depth * 0.84
			trim.part(METAL if depth == 0 else LIGHT, Vector3(0, 44, 6.3 + depth * 0.18),
				Vector3(diameter, 0.23, diameter), INK if depth == 0 else IVORY, "round", Vector3(PI / 2, 0, 0))
		for i in 60:
			var a := i * TAU / 60
			trim.part(METAL, Vector3(sin(a) * 3.58, 44 + cos(a) * 3.58, 6.65),
				Vector3(0.27, 0.85, 0.1) if i % 5 == 0 else Vector3(0.09, 0.28, 0.1), INK, "box", Vector3(0, 0, -a))
		trim.finish()
		for length in [2.25, 3.42]:
			var pivot := Node3D.new()
			pivot.position = Vector3(0, 44, 6.82)
			face.add_child(pivot)
			var arm := preload("kit.gd").new(pivot)
			arm.part(METAL, Vector3(0, length * 0.4, 0), Vector3(0.32, length * 1.2, 0.2), INK)
			arm.finish()
			hands.append(pivot)
	for level in 3:
		var r := 5.7 - 1.95 * level
		var y := 56.5 + level * 5
		part(LIGHT, Vector3(0, y, 0), Vector3(r * 1.6, 5.8, r * 1.6), IVORY)
		for i in range(-2, 3):
			for side in [-1, 1]:
				for p in [Vector3(i * r / 2, y, side * r), Vector3(side * r, y, i * r / 2)]:
					part(STONE, p, Vector3(0.82, 6, 0.82), LIMESTONE, "round")
	part(METAL, Vector3(0, 70.5, 0), Vector3(4.7, 3.5, 4.7), PATINA, "oval")
	part(METAL, Vector3(0, 73, 0), Vector3(0.17, 3.36, 0.17), BRASS)
	part(LIGHT, Vector3(0, 74.68, 0), Vector3.ONE * 0.46, AMBER, "oval")


func _uplight(pos: Vector3, reach: float) -> void:
	part(METAL, pos, Vector3(0.47, 0.18, 0.47), INK, "round")
	part(LIGHT, pos + Vector3.UP * 0.1, Vector3(0.32, 0.03, 0.32), AMBER, "round")
	var light := SpotLight3D.new()
	light.position = pos
	light.rotation.x = 1.27
	light.spot_range = reach
	light.spot_angle = 32
	light.spot_attenuation = 0.65
	light.spot_angle_attenuation = 0.55
	light.light_color = Color("ffb368")
	light.distance_fade_enabled = true
	light.distance_fade_begin = 360
	light.distance_fade_length = 90
	parent.add_child(light)
	uplights.append(light)


func _time(_day: int, minute: int) -> void:
	var darkness := smoothstep(300, 420, abs(minute - 720))
	for light in uplights:
		light.light_energy = 11 * darkness
		light.visible = darkness > 0
	for i in hands.size():
		hands[i].rotation.z = -TAU * minute / (720.0 if i % 2 == 0 else 60.0)
