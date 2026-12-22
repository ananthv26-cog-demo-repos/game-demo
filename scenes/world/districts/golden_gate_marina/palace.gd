extends "cluster.gd"

const PALACE := preload("res://assets/models/landmarks/palace.glb")
const REFLECTED := preload("lagoon.gd").REFLECTED
const STEP := 0.075
const BANK := [
	Vector2(36,-96), Vector2(54,-107), Vector2(83,-105), Vector2(102,-83),
	Vector2(106,-56), Vector2(115,-20), Vector2(118,12), Vector2(115,43),
	Vector2(102,86), Vector2(75,103), Vector2(51,96), Vector2(41,68),
	Vector2(34,36), Vector2(36,22), Vector2(36,-34), Vector2(33,-72)
]
const VISITORS := [
	["Tess", "docent", "steady", 2, "The harp? Right in the middle, under the dome.",
		"We even get a few real swallows in that flock."],
	["Sid", "busker", "bold", 3, "I wrote the last four bars. Listen for the bells.",
		"Play it again. I'll take the harmony."]
]
var shapes := {}
var visitors: Array[Node] = []


func _ready() -> void:
	super()
	for field in get_children():
		if field is MultiMeshInstance3D:
			field.layers |= REFLECTED


func build() -> void:
	var model := PALACE.instantiate()
	var finishes := {}
	for part: MeshInstance3D in model.get_children():
		var key := String(part.name)
		if key.ends_with("Solid") or key == "Ground":
			shapes[key.trim_suffix("Solid")] = part.mesh.create_trimesh_shape()
		if key.ends_with("Solid"):
			continue
		var mesh := part.mesh.duplicate() as ArrayMesh
		for i in mesh.get_surface_count():
			var kind := mesh.surface_get_material(i).resource_name
			if not finishes.has(kind):
				finishes[kind] = _finish(kind)
			mesh.surface_set_material(i, finishes[kind])
		meshes[key] = mesh
	model.free()
	$Lagoon.mesh = meshes.Lagoon
	$SkyHarp.setup(meshes)
	_module("Ground", Vector3.ZERO)
	place("Compass", Vector3.ZERO)
	place("Instrument", Vector3.ZERO)
	solid(Vector3(0, 0.5, 0), Vector3(1.37, 1, 1.37))
	_rotunda()
	_gardens()


func _finish(kind: String) -> Material:
	if kind == "Meadow":
		var lawn := ORMMaterial3D.new()
		lawn.albedo_texture = preload("res://assets/textures/presidio/meadow_diff.jpg")
		lawn.normal_enabled = true
		lawn.normal_texture = preload("res://assets/textures/presidio/meadow_nor_gl.jpg")
		lawn.orm_texture = preload("res://assets/textures/presidio/meadow_arm.jpg")
		lawn.uv1_scale = Vector3.ONE * 0.26
		lawn.vertex_color_use_as_albedo = true
		return lawn
	var stone := ShaderMaterial.new()
	stone.shader = preload("palace.gdshader")
	stone.set_shader_parameter("limestone", preload("res://assets/textures/concrete/diff.jpg"))
	stone.set_shader_parameter("grain", preload("res://assets/textures/concrete/nor_gl.png"))
	stone.set_shader_parameter("arm", preload("res://assets/textures/concrete/arm.jpg"))
	stone.set_shader_parameter("paving", kind == "Paving")
	stone.set_shader_parameter("bronze", kind == "Bronze")
	stone.set_shader_parameter("lit", kind == "Lumen")
	return stone


func _module(key: String, at: Vector3, yaw := 0.0) -> void:
	if key == "Ground":
		var ground := MeshInstance3D.new()
		ground.mesh = meshes.Ground
		ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ground)
	else:
		place(key, at, yaw)
	var collision := CollisionShape3D.new()
	collision.shape = shapes[key]
	collision.position = at
	collision.rotation.y = yaw
	add_child(collision)


func _rotunda() -> void:
	_module("Drum", Vector3.ZERO)
	_module("Cupola", Vector3.ZERO)
	for i in 8:
		var angle := i * TAU / 8
		var radial := Vector3.RIGHT.rotated(Vector3.UP, angle)
		_module("Vault", radial * 19.64, angle)
		var pier := angle + PI / 8
		_module("Pier", Vector3.RIGHT.rotated(Vector3.UP, pier) * 21.3, pier)
		var axis := Vector3.RIGHT.rotated(Vector3.UP, pier)
		_light(axis * 15.35 + Vector3.UP * 3, 18, 4)
		_light(axis * 28 + Vector3.UP * 5, 24, 7)
	_light(Vector3.UP * 26, 25, 8)
	# Two arcades share a centre of curvature with the exhibition hall.
	var centre := Vector3.RIGHT * 56
	for side in [-1, 1]:
		for i in range(4, 17):
			var yaw: float = side * i * STEP
			var point := centre + Vector3.LEFT.rotated(Vector3.UP, yaw) * 95
			_module("Flutes", point, yaw)
			if i % 4 == 0:
				place("Planter", point, yaw)
				_light(point + Vector3(5, 3, 0).rotated(Vector3.UP, yaw), 16, 5)
			if i < 16:
				var mid: float = yaw + side * STEP * 0.5
				_module("Entablature", centre + Vector3.LEFT.rotated(Vector3.UP, mid) * 95, mid)
		for i in range(1, 13):
			var yaw: float = side * i * STEP
			_module("Hall", centre + Vector3.LEFT.rotated(Vector3.UP, yaw) * 122, yaw)


func _light(at: Vector3, radius: float, energy: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.position = at
	lamp.omni_range = radius
	lamp.light_color = Color("ffad60")
	lamp.light_energy = energy
	lamp.light_volumetric_fog_energy = 0.08
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 166
	lamp.distance_fade_length = 38
	add_child(lamp)


func _gardens() -> void:
	var groves := [
		Vector2(-49, 8), Vector2(-48, -22), Vector2(-36, -59), Vector2(-11, -91),
		Vector2(-21, 71), Vector2(-2, 86), Vector2(8, 55), Vector2(9, -55),
		Vector2(24, -27), Vector2(20, 26), Vector2(20, 70), Vector2(18, -67),
		Vector2(37, 100), Vector2(29, -102), Vector2(87, 111), Vector2(109, 99),
		Vector2(120, 81), Vector2(129, 28), Vector2(132, 42), Vector2(117, -65)
	]
	for i in groves.size():
		var p: Vector2 = groves[i]
		var size := rng.randf_range(0.76, 1.24)
		var at := Vector3(p.x, 0, p.y)
		place("Cypress" if i % 3 else "Pine", at, rng.randf() * TAU, size, 335)
		solid(at + Vector3.UP * 3, Vector3(0.74 * size, 6, 0.74 * size))
		for j in 9:
			var offset := Vector3.RIGHT.rotated(Vector3.UP, j * 0.7) * rng.randf_range(1, 3)
			place("Bracken", at + offset, j, rng.randf_range(0.66, 1.06), 85)

	var nursery := preload("res://scenes/props/street_tree.gd").new()
	var trees := [
		Vector2(-49,15), Vector2(-44,-30), Vector2(-41,62), Vector2(-27,-86),
		Vector2(-34,81), Vector2(5,66), Vector2(18,-57), Vector2(24,34),
		Vector2(13,105), Vector2(61,116), Vector2(110,93), Vector2(136,72),
		Vector2(129,37), Vector2(129,16), Vector2(115,-53), Vector2(110,-93),
		Vector2(74,-116), Vector2(3,-110), Vector2(-9,-101), Vector2(-49,-14)
	]
	for i in trees.size():
		var p: Vector2 = trees[i]
		var tree := nursery.create([&"Windswept", &"Vase", &"Spreading"][i % 3])
		tree.position = Vector3(p.x, -0.04, p.y)
		tree.scale = Vector3.ONE * rng.randf_range(1.05, 1.68)
		tree.rotation.y = rng.randf() * TAU
		tree.layers |= REFLECTED
		tree.visibility_range_end = 306
		add_child(tree)
		solid(tree.position + Vector3.UP * 2, Vector3(0.51, 4, 0.51))
		for j in 5:
			var offset := Vector3.RIGHT.rotated(Vector3.UP, j * 1.26) * rng.randf_range(1, 2.1)
			place("Scrub", tree.position + offset, j, rng.randf_range(0.65, 1.14), 121)
	for p in BANK:
		for i in 8:
			var at := Vector3(p.x + rng.randf_range(-1,1), -0.27, p.y + rng.randf_range(-2,2))
			place("Rush", at, i, rng.randf_range(0.7, 1.4), 132)
			if i % 3 == 0:
				place("Stones", at, i, rng.randf_range(0.72, 1.32), 138)
	for p in [Vector2(124,-11), Vector2(125,10), Vector2(29,-19), Vector2(30,15),
			Vector2(-31,-26), Vector2(-31,26)]:
		var yaw := PI / 2 if p.x < 90 else -PI / 2
		furnishing(BENCH, Vector3(p.x, 0, p.y), yaw, Vector3(1.9, 0.83, 0.62))
		for side in [-1, 1]:
			var post := Vector3(p.x, 0, p.y + side * 2)
			place("Beacon", post, 0, 1, 147)
			solid(post + Vector3.UP * 0.53, Vector3(0.3, 1.06, 0.3))
	_notice(Vector3(116, 0, -37), PI / 2)
	_notice(Vector3(39, 0, 113), 0)
	_notice(Vector3(-44, 0, -4), -PI / 2)
	_notice(Vector3(26, 0, 5), PI / 2)


func _notice(at: Vector3, yaw: float) -> void:
	place("Notice", at, yaw, 1, 123)
	solid(at + Vector3.UP * 0.83, Vector3(2.64, 1.67, 0.33), yaw)
	var plaque := Label3D.new()
	plaque.position = at + Vector3(0, 1.04, 0.12).rotated(Vector3.UP, yaw)
	plaque.rotation.y = yaw
	plaque.text = "PALACE OF FINE ARTS\n1915   /   2084\nSKY HARP   ·   ROTUNDA"
	plaque.font = preload("res://assets/fonts/roboto/Roboto-Black.ttf")
	plaque.font_size = 64
	plaque.pixel_size = 0.0031
	plaque.outline_size = 0
	plaque.modulate = Color("ffd58a")
	plaque.visibility_range_end = 48
	add_child(plaque)


func _process(_delta: float) -> void:
	var distance: float = world.focus.distance_to(Vector2(position.x, position.z))
	if distance < 94 and visitors.is_empty():
		for i in VISITORS.size():
			var profile: Array = VISITORS[i]
			var cast: Array = preload("res://scripts/npc/crowd.gd").STREET[profile[3]]
			var guest := preload("res://scripts/npc/resident.gd").new()
			guest.configure(profile.slice(0, 3) + cast.slice(3, -2) + profile.slice(4))
			guest.position = Vector3(25, 0.04, -4) if i == 0 else Vector3(-4, 0.04, 7)
			add_child(guest)
			guest.destination = guest.home + Vector3.RIGHT * 6
			visitors.append(guest)
	elif distance > 125 and not visitors.is_empty():
		for guest in visitors:
			if is_instance_valid(guest):
				guest.queue_free()
		visitors.clear()
