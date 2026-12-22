extends "cluster.gd"

const FILLMORE := Vector2(-4186.2, -1228.47)
const GRID := 0.165
const EAST := Vector2(cos(GRID), -sin(GRID))
const NORTH := Vector2(-sin(GRID), -cos(GRID))
const LAGUNA := Vector2(-3295.03, -1168.73)
const ART := preload("res://assets/models/landmarks/marina_green.glb")

var rotor := MeshInstance3D.new()
var wind := 0.0
var sails: Array[MeshInstance3D] = []


func build() -> void:
	_art()
	_lawn()
	_boulevard()
	_bay_trail()
	_harbor()
	_wind_garden()


func _art() -> void:
	var kit := ART.instantiate()
	var stone := ShaderMaterial.new()
	stone.shader = preload("../../bay/tidal_stone.gdshader")
	stone.set_shader_parameter("albedo", preload("res://assets/textures/boulder_01/diff.jpg"))
	stone.set_shader_parameter("normal_map", preload("res://assets/textures/boulder_01/nor_gl.jpg"))
	stone.set_shader_parameter("arm", preload("res://assets/textures/boulder_01/arm.jpg"))
	stone.set_shader_parameter("ripples", preload("res://assets/textures/bay/ripples.png"))
	var enamel := {}
	for part in kit.get_children():
		var mesh: ArrayMesh = part.mesh.duplicate()
		meshes[String(part.name)] = mesh
		if part.name == &"Stone":
			mesh.surface_set_material(0, stone)
			continue
		for i in mesh.get_surface_count():
			var code := mesh.surface_get_material(i).resource_name
			if not enamel.has(code):
				enamel[code] = FINISH.finish(Color(code.left(6)), code.ends_with("L"))
			mesh.surface_set_material(i, enamel[code])
	kit.free()


func _site(along: float, north: float) -> Vector3:
	var p := FILLMORE + along * EAST + north * NORTH
	return site(p.x, p.y)


func _lawn() -> void:
	# Same grid and triangle diagonal as Terrain, with no second physics surface.
	var plane := PlaneMesh.new()
	plane.size = Vector2(800, 288)
	plane.subdivide_width = 199
	plane.subdivide_depth = 71
	var arrays := plane.get_mesh_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	for i in points.size():
		var p := points[i] + Vector3(-3808, 0, -1288)
		var delta := Vector2(p.x, p.z) - FILLMORE
		points[i] = site(p.x, p.z) + Vector3.UP * 0.022
		uv[i] = Vector2(delta.dot(EAST), delta.dot(NORTH))
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = uv
	var turf := ShaderMaterial.new()
	turf.shader = preload("green.gdshader")
	turf.set_shader_parameter("meadow", preload("res://assets/textures/presidio/meadow_diff.jpg"))
	turf.set_shader_parameter("meadow_n", preload("res://assets/textures/presidio/meadow_nor_gl.jpg"))
	turf.set_shader_parameter("meadow_arm", preload("res://assets/textures/presidio/meadow_arm.jpg"))
	turf.set_shader_parameter("sand", preload("res://assets/textures/presidio/sand_diff.jpg"))
	turf.set_shader_parameter("sand_n", preload("res://assets/textures/presidio/sand_nor_gl.jpg"))
	turf.set_shader_parameter("sand_arm", preload("res://assets/textures/presidio/sand_arm.jpg"))
	var field := MeshInstance3D.new()
	field.mesh = ArrayMesh.new()
	field.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	field.material_override = turf
	field.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(field)


func _tree(at: Vector3, size: float) -> void:
	place("Cypress", at, rng.randf() * TAU, size, 400)
	solid(at + Vector3.UP * 2.0, Vector3(0.69 * size, 4.4, 0.69 * size))


func _lamp(at: Vector3, yaw: float) -> void:
	furnishing(LAMP, at, yaw, Vector3(0.28, 5.1, 0.28))


func _boulevard() -> void:
	# Keep the sightline from the divided road across the open playing field.
	for along in range(20, 545, 31):
		_lamp(_site(along, 16.4), GRID + PI / 2)
	for along in [16, 32, 48, 123, 137, 184, 224, 262, 311, 326, 364, 395, 458, 478, 518, 530]:
		var p := _site(along, rng.randf_range(24.5, 27.5))
		_tree(p, rng.randf_range(0.54, 0.89))
		for i in 4:
			place("Scrub", _site(along + rng.randf_range(-4, 4), 25), rng.randf() * TAU, 0.73, 94)
	for i in 1100:
		var along := rng.randf_range(14, 548)
		if minf(absf(along - 197), absf(along - 424)) > 2.6:
			place("Grass", _site(along, rng.randf_range(18, 19.7)), rng.randf() * TAU, rng.randf_range(1.3, 2.6), 48)
	var sign := _site(202, 18.6)
	place("Trailhead", sign, GRID - 0.35, 1.0, 180)
	solid(sign + Vector3.UP * 1.5, Vector3(3.3, 3.1, 0.42), GRID - 0.35)
	for x in [43, 172, 218, 284, 406, 448, 510]:
		furnishing(BENCH, _site(x, 19.2), GRID + PI, Vector3(1.9, 0.94, 0.66))
	# A windbreak between the harbor drive and the east basin.
	for p in [Vector2(544, 13), Vector2(578, 11), Vector2(576, -8), Vector2(584, -19),
			Vector2(589, -30), Vector2(594, -12), Vector2(610, -37), Vector2(632, -53)]:
		_tree(_site(p.x, p.y), rng.randf_range(0.7, 1.05))
	for x in [572, 604, 639, 676, 704]:
		_lamp(_site(x, 13), GRID)
		furnishing(BENCH, _site(x + 2.6, 13), GRID + PI, Vector3(1.9, 0.94, 0.66))
	# Follow the diagonal and then the short, two-way block to Fort Mason.
	var bend := Vector2(-3608.7, -1276.89)
	var turn := Vector2(-3445.21, -1150.48)
	for leg in [[bend, turn], [turn, LAGUNA]]:
		var axis: Vector2 = leg[0].direction_to(leg[1])
		for i in range(22, int(leg[0].distance_to(leg[1])) - 12, 16):
			var p: Vector2 = leg[0] + axis * i + axis.orthogonal() * 14
			if leg[0] == turn:
				p -= axis.orthogonal() * 4
			if i % 32 == 22:
				_lamp(site(p.x, p.y), PI / 2 - axis.angle())
			p += axis.orthogonal() * rng.randf_range(3, 5)
			_tree(site(p.x, p.y), rng.randf_range(0.7, 1.07))
	# Face the oncoming driver across the outside of the right-angle turn.
	var corner := LAGUNA + EAST * 10.8
	var base := site(corner.x, corner.y)
	var yaw := GRID - PI / 2
	var marker := MeshInstance3D.new()
	marker.name = "Laguna"
	marker.mesh = meshes.Laguna
	marker.position = base
	marker.rotation.y = yaw
	marker.visibility_range_end = 210
	add_child(marker)
	for side in [-1, 1]:
		solid(base - Vector3(NORTH.x, 0, NORTH.y) * (1.6 * side) + Vector3.UP * 1.5,
				Vector3(0.16, 3.0, 0.16), yaw)
	for distance: int in [19, 49, 79]:
		var p := LAGUNA - NORTH * distance + EAST * 10.6
		_lamp(site(p.x, p.y), yaw)


func _bay_trail() -> void:
	for x in [32, 100, 152, 187, 207, 282, 349, 414, 434, 479, 538]:
		furnishing(BENCH, _site(x, 91), PI + GRID, Vector3(1.9, 0.94, 0.66))
		_lamp(_site(x + 2.8, 91), GRID)
	for i in 2100:
		var x := rng.randf_range(8, 556)
		if minf(absf(x - 197), absf(x - 424)) < 6:
			continue
		var p := _site(x, rng.randf_range(96.4, 101.5))
		if i % 12 == 0:
			place("Bracken", p, rng.randf() * TAU, 0.7, 81)
		else:
			place("Grass", p, rng.randf() * TAU, rng.randf_range(1.7, 3.9), 44)
	# Follow the high-water contour, not a straight line over the variable drop.
	for i in 420:
		var x := 8.0 + i * 1.3
		var depth := 101.0
		while depth < 111 and _site(x, depth).y > -0.5:
			depth += 0.5
		var p := _site(x, depth)
		var size := rng.randf_range(0.94, 1.59)
		place("Stone", p, rng.randf() * TAU, size, 164)
		solid(p + Vector3.UP * size * 0.38, Vector3(1.1, 0.74, 1.1) * size, GRID)
		var low := _site(x, depth + 1.4)
		if low.y < -2.6:
			low = p.lerp(low, inverse_lerp(p.y, low.y, -2.6))
		place("Stone", low, rng.randf() * TAU, rng.randf_range(0.67, 1.34), 110)


func _harbor() -> void:
	# Moorings in both basins flank the long view across the Green.
	for row in [-62, -36, 602, 632, 662, 692]:
		for i in 5:
			var p := _site(row, 38 + 13 * i)
			if p.y >= -3:
				continue
			p.y = -2
			place("Sloop%d" % rng.randi_range(0, 2), p, GRID + PI / 2, 1.0, 520)
			solid(p, Vector3(9.6, 1.8, 3.1), GRID)


func _wind_garden() -> void:
	var base := _site(197, 98.5)
	place("Bearing", base, GRID, 1.0, 260)
	solid(base + Vector3.UP, Vector3(1.66, 2.25, 1.66), GRID)
	rotor.name = "Tidewheel"
	rotor.position = base
	rotor.mesh = meshes.Rotor
	rotor.visibility_range_end = 260
	rotor.physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF  # turned every rendered frame
	add_child(rotor)
	var chimes := AudioStreamPlayer3D.new()
	chimes.stream = preload("res://assets/audio/tidewheel.ogg")
	chimes.position = base + Vector3.UP * 3
	chimes.unit_size = 5
	chimes.max_distance = 39
	chimes.max_db = -5
	add_child(chimes)
	chimes.play()
	for along in [64, 87, 303, 366, 479]:
		var anchor := _site(along, rng.randf_range(39, 60))
		var sail := MeshInstance3D.new()
		sail.mesh = meshes.Kite
		sail.position = anchor + Vector3(12, rng.randf_range(13, 28), 3)
		sail.rotation.y = -1.8
		sail.visibility_range_end = 440
		add_child(sail)
		sail.physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
		sails.append(sail)
		var line := MeshInstance3D.new()
		var cord := CylinderMesh.new()
		var span := sail.position - Vector3.UP * 0.85 - anchor
		cord.top_radius = 0.013
		cord.bottom_radius = 0.013
		cord.height = span.length()
		cord.radial_segments = 5
		cord.material = FINISH.finish(Color("e9dec1"))
		line.mesh = cord
		line.position = anchor + span / 2
		line.quaternion = Quaternion(Vector3.UP, span.normalized())
		line.visibility_range_end = 122
		add_child(line)


func _process(delta: float) -> void:
	wind += delta
	rotor.rotation.y += delta * (0.48 + 0.21 * sin(wind * 0.68))
	for i in sails.size():
		sails[i].rotation.z = 0.24 * sin(wind * 1.68 + i * 2.5)
