extends "cluster.gd"

const GRID := 0.162
const PIER := Vector3(-5200, 0.21, -1120)
const RESCUE := Vector3(-4925, 0.56, -1151)
const GROVES := [
	Vector2(-5500, -987), Vector2(-5445, -991), Vector2(-5340, -1001),
	Vector2(-5280, -973), Vector2(-5237, -1003), Vector2(-5162, -1023),
	Vector2(-5106, -1024), Vector2(-5070, -1037), Vector2(-5045, -1062),
	Vector2(-4990, -1172), Vector2(-4872, -1147), Vector2(-4810, -1182),
	Vector2(-5008, -1062), Vector2(-4910, -1074), Vector2(-4866, -1083),
	Vector2(-5350, -1199), Vector2(-5276, -1210), Vector2(-5159, -1201),
]
@export var soil: ShaderMaterial
@export var station: ShaderMaterial
var _song: AudioStreamPlayer3D
var _inside := false
var _cover: Image
var _strip := 0


func build() -> void:
	var kit := preload("res://assets/models/props/crissy.glb").instantiate()
	station = station.duplicate()
	for part in kit.get_children():
		var mesh: Mesh = part.mesh.duplicate()
		mesh.surface_set_material(0, station)
		meshes[String(part.name)] = mesh
	kit.free()
	_cover = preload("res://assets/city/cover.png").get_image()
	_pier()
	place("Rescue", RESCUE, GRID)
	solid(RESCUE + Vector3.UP * 3, Vector3(36.5, 10, 26.7), GRID)
	for i in range(-2, 3):
		var offset := Vector3(i * 7.2, 8, 0).rotated(Vector3.UP, GRID)
		solid(RESCUE + offset, Vector3(7.2, 9.6 - i * i * 1.5, 27), GRID)
	_trees()


func _sign(kind: String, x: float, z: float, yaw: float) -> void:
	var p := site(x, z)
	place(kind, p, yaw, 1, 170)
	solid(p + Vector3.UP * 1.41, Vector3(3.44, 2.85, 0.17), yaw)


func _pier() -> void:
	_sign("Trail", -5068, -1089, -0.61)
	_sign("Beach", -5124, -1123, 1.14)
	_sign("Listen", -5150, -1117.4, 1.1)
	for x in range(6, 96, 4):
		place("Tread", PIER + Vector3.RIGHT * x)
		if x < 48:
			place("Cable", PIER + Vector3.RIGHT * x)
	solid(PIER + Vector3(50, -0.11, 0), Vector3(92, 0.22, 3))
	for side in [-1, 1]:
		solid(PIER + Vector3(26, 0.51, side * 1.41), Vector3(44, 1.1, 0.16))
		for x in range(5, 48, 2):
			solid(PIER + Vector3(x, -2, side * 1.41), Vector3(0.16, 4, 0.16))
	place("Ear", PIER)
	solid(PIER + Vector3.DOWN * 0.11, Vector3(8, 0.22, 8))
	solid(PIER + Vector3(-3.64, 0.55, 0), Vector3(0.57, 1.1, 8))
	for side in [-1, 1]:
		solid(PIER + Vector3(0, 1.96, 3.62 * side), Vector3(7.4, 4, 0.38))
		solid(PIER + Vector3(-1.2, 0.23, 3.26 * side), Vector3(3.8, 0.46, 0.62))
	solid(PIER + Vector3.UP * 4.76, Vector3(7.2, 0.22, 6.9))
	_song = AudioStreamPlayer3D.new()
	_song.position = PIER + Vector3(-2.9, 1.4, 0)
	_song.stream = preload("res://assets/audio/tide_ear.ogg")
	_song.unit_size = 5
	_song.max_distance = 34
	_song.finished.connect(station.set_shader_parameter.bind("playback", -1.0))
	add_child(_song)
	for point in [Vector2(-5076, -1088), Vector2(-5102, -1116), Vector2(-5142, -1122.4)]:
		furnishing(LAMP, site(point.x, point.y), GRID, Vector3(0.26, 5, 0.26))


func _process(_delta: float) -> void:
	# Build one 80 m strip per frame, well ahead of the player.
	if _cover:
		_bank(-5560 + 80 * _strip)
		_strip += 1
		if _strip == 10:
			flush_batches()
			_cover = null
	var listener := get_tree().get_first_node_in_group(&"player") as Node3D
	var near := (listener != null and not listener.has_meta(&"active_vehicle")
			and listener.global_position.distance_to(PIER) < 2.4)
	if near and not _inside and not _song.playing:
		_song.play()
	if _song.playing:
		station.set_shader_parameter("playback", _song.get_playback_position())
	_inside = near


func _clear(p: Vector2) -> bool:
	var north := -1086.41 - (p.x + 5017.16) * 0.163 - p.y
	if absf(north) < 9:
		return false
	# Leave the Palace and the residential blocks south of the boulevard clear.
	if (north < 0 and p.x > -4840) or (north < -44 and p.x > -5030):
		return false
	if absf(p.y + 1120) < 2.1 and p.x > -5205 and p.x < -5102:
		return false
	if p.y < -1118 and absf(p.x + 5128 + 7 * sin((p.y + 1120) * 0.051)) < 2.2:
		return false
	if p.x > -5106 and p.x < -5068 and p.y > -1123 and p.y < -1081:
		var center := -5072.0 - clampf(-1093 - p.y, 0, 15) * 0.667 - maxf(0, -1108 - p.y) * 1.92
		if absf(p.x - center) < 4:
			return false
	var local := (p - Vector2(RESCUE.x, RESCUE.z)).rotated(GRID)
	if absf(local.x) < 19 and absf(local.y) < 18:
		return false
	var pixel := Vector2i((p + Vector2(8192, 4096)) * 0.5)
	return _cover.get_pixelv(pixel).r < 0.14


func _trees() -> void:
	for center: Vector2 in GROVES:
		for i in 10:
			var point := center + Vector2(rng.randf_range(-26, 26), rng.randf_range(-13, 13))
			if not _clear(point):
				continue
			var p := site(point.x, point.y)
			if p.y < -1.1:
				continue
			var scale_m := rng.randf_range(0.58, 1.05)
			place("Cypress" if i % 3 else "Pine", p, rng.randf() * TAU, scale_m, 365)
			solid(p + Vector3.UP * 2.5, Vector3(0.68 * scale_m, 5.4, 0.68 * scale_m))


func _bank(left: int) -> void:
	# Same 4 m grid and diagonal as Terrain. Keep this skin below the park paving.
	var patch := PlaneMesh.new()
	patch.size = Vector2(80, 336)
	patch.subdivide_width = 19
	patch.subdivide_depth = 83
	var arrays := patch.get_mesh_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for i in points.size():
		var p := points[i] + Vector3(left + 40, 0, -1136)
		points[i] = site(p.x, p.z) + Vector3.UP * 0.021
	for i in range(21, points.size() - 21):
		if i % 21 != 0 and i % 21 != 20:
			normals[i] = (points[i + 21] - points[i - 21]).cross(points[i + 1] - points[i - 1]).normalized()
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	var bank := MeshInstance3D.new()
	bank.mesh = ArrayMesh.new()
	bank.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	bank.material_override = soil
	bank.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(bank)
	for i in 2700:
		var x := left + rng.randf() * 80
		var z := rng.randf_range(-1284, -975)
		if i < 940:
			z = -1086.41 - (x + 5017.16) * 0.163 + rng.randf_range(-29, 29)
		elif i < 1620 and x > -5160 and x < -5000:
			z = rng.randf_range(-1150, -1085)
		if not _clear(Vector2(x, z)):
			continue
		var p := site(x, z)
		var clump := sin(0.34 * x + 0.21 * z) + cos(0.37 * z - 0.12 * x)
		if p.y < -2.19 or clump < -0.58:
			continue
		var yaw := rng.randf() * TAU
		var size := rng.randf_range(0.58, 1.03) + clump * 0.17
		if p.y < -1.28:
			place("Rush", p, yaw, size, 92)
		elif i % 10 == 0:
			place("Bracken", p, yaw, size * 0.79, 78)
		else:
			place("Rye", p, yaw, size, 58)
