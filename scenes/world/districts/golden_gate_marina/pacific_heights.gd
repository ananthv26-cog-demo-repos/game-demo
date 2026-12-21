extends "cluster.gd"
## Local +X follows Broadway downhill. Each lot includes its own graded drive
## and simplified collision, with a shared sidewalk and no cut into the survey.

const Resident := preload("res://scripts/npc/resident.gd")
const FAMILIES := {
	"Moreau": [
		["Ines", "chip designer", "steady", "mina",
			"I sold the fab for nine billion. They still won't let me change the shutters.",
			"My dad painted those. I wouldn't change them either."],
		["Hugo", "conservator", "wary", "sal",
			"Every pane in that dormer came out of a school over in Oakland.",
			"That little wave in the glass? That's how you tell."],
	],
	"CasaOro": [
		["Sol", "founder", "bold", "jo",
			"See that tower? My first server was up there. Nearly cooked the swifts.",
			"Now the swifts have it to themselves."],
		["Cam", "architect", "steady", "dez",
			"We bought the lot next door to keep the view open. Walk all the way out.",
			"Past the fountain. You can see the bay from the rail."],
	],
	"Tidewood": [
		["Niko", "roboticist", "steady", "ren",
			"Our machines tend half the orchards in California. Here I prune by hand.",
			"Look at that camellia. Missed a whole branch."],
		["Ash", "collector", "wary", "lee",
			"That copper used to shine like a penny. Took eighty winters to go green.",
			"They offered to polish it. Imagine."],
	],
}

var _finishes := {}
var _neighbors: Array[Resident] = []


func build() -> void:
	for part: MeshInstance3D in $Broadway.find_children("*", "MeshInstance3D", true, false):
		part.visibility_range_end = 83 if part.name.ends_with("Detail") else 410
		part.visibility_range_end_margin = 6
		for i in part.mesh.get_surface_count():
			var key := part.mesh.surface_get_material(i).resource_name
			if not _finishes.has(key):
				_finishes[key] = _finish(key)
			part.set_surface_override_material(i, _finishes[key])
	for lot in $Broadway.get_children():
		var terrace: bool = lot == $Broadway/Belvedere
		for side in [-1, 1]:
			var gate := Vector3(side * 6.07, 2.68, -11.15) if terrace else Vector3(side * 2.87, 2.68, -10.22)
			_fixture(lot.position + gate)
			if not terrace:
				_tree(lot.position + Vector3(side * 12.9, 0, -22.7), "Cypress", 0.62)
				_tree(lot.position + Vector3(side * 13.7, 0, -34), "Pine", 0.76)
		_fixture(lot.position + Vector3(0, 3.2, -22.2))
		if terrace:
			for x in [-5.96, 5.96]:
				_fixture(lot.position + Vector3(x, 3.22, -31.22))
	_plant_ridge()
	if DisplayServer.get_name() != "headless":
		_cascade()
		$Fountain.play()


func _cascade() -> void:
	var spray := MultiMeshInstance3D.new()
	spray.position = $Broadway/Belvedere.position + Vector3(0, 0, -24)
	spray.multimesh = MultiMesh.new()
	spray.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	spray.multimesh.mesh = QuadMesh.new()
	spray.multimesh.instance_count = 32 * 112
	for i in spray.multimesh.instance_count:
		spray.multimesh.set_instance_transform(i, Transform3D.IDENTITY)
	spray.multimesh.custom_aabb = AABB(Vector3(-2, 0, -2), Vector3(4, 3, 4))
	spray.material_override = _finishes.Water.duplicate()
	spray.material_override.set_shader_parameter("spray", true)
	spray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spray.visibility_range_end = 75
	add_child(spray)


func _finish(key: String) -> Material:
	if key == "Water":
		var water := ShaderMaterial.new()
		water.shader = preload("cascade.gdshader")
		water.set_shader_parameter("albedo", preload("res://assets/textures/bay/albedo.png"))
		water.set_shader_parameter("ripples", preload("res://assets/textures/bay/ripples.png"))
		water.set_shader_parameter("arm", preload("res://assets/textures/bay/arm.png"))
		return water
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.normal_enabled = true
	mat.normal_scale = 0.52
	mat.metallic = 1.0
	mat.metallic_texture = preload("res://assets/textures/interiors/dielectric.png")
	mat.roughness_texture = preload("res://assets/textures/concrete/rough.jpg")
	mat.normal_texture = preload("res://assets/textures/concrete/nor_gl.png")
	mat.albedo_texture = preload("res://assets/textures/concrete/diff.jpg")
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	match key:
		"Inscription":
			mat.emission_enabled = true
			mat.emission = Color("fbd991")
			mat.emission_energy_multiplier = 0.64
		"Room", "Linen":
			mat.albedo_color = Color("67676e")
			mat.albedo_texture = preload("res://assets/textures/interiors/rooms.jpg")
			mat.normal_scale = 0.028
			mat.roughness = 0.16
			mat.emission_enabled = true
			mat.emission_texture = mat.albedo_texture
			mat.emission = Color("ffca8c")
		"Lantern":
			mat.emission_enabled = true
			mat.emission = Color("ffab54")
		"Laurel":
			mat.albedo_texture = preload("res://assets/textures/presidio/meadow_diff.jpg")
			mat.normal_texture = preload("res://assets/textures/presidio/meadow_nor_gl.jpg")
			mat.roughness_texture = preload("res://assets/textures/presidio/meadow_arm.jpg")
			mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		"Bronze":
			mat.albedo_texture = preload("res://assets/textures/metal/diff.jpg")
			mat.normal_texture = preload("res://assets/textures/metal/nor_gl.png")
			mat.roughness_texture = preload("res://assets/textures/metal/rough.jpg")
			mat.metallic_texture = preload("res://assets/textures/metal/metal.jpg")
			mat.roughness = 0.61
		"Walnut":
			mat.albedo_texture = preload("res://assets/textures/wood_table_001/diffuse.jpg")
			mat.normal_texture = preload("res://assets/textures/wood_table_001/nor_gl.jpg")
			mat.roughness_texture = preload("res://assets/textures/wood_table_001/rough.jpg")
	return mat


func _fixture(at: Vector3) -> void:
	var light := OmniLight3D.new()
	light.position = at
	light.light_color = Color("ffd399")
	light.omni_range = 8.2
	light.light_volumetric_fog_energy = 0.08
	light.distance_fade_enabled = true
	light.distance_fade_begin = 55
	light.distance_fade_length = 18
	add_child(light)
	lamps.append(light)


func _light_lamps(_day: int, _minute: int) -> void:
	var night: float = world.clock.night_fraction()
	_finishes.Lantern.emission_energy_multiplier = 1.8 + 4.2 * night
	_finishes.Room.emission_energy_multiplier = 0.26 + 0.95 * night
	_finishes.Linen.emission_energy_multiplier = 0.06 + 0.14 * night
	for light in lamps:
		light.light_energy = 1.1 + 3.7 * night


func _ground(x: float, z: float) -> Vector3:
	var p := to_global(Vector3(x, 0, z))
	return Vector3(x, world.ground_height(Vector2(p.x, p.z)), z)


func _tree(at: Vector3, kind: String, size: float) -> void:
	place(kind, at, rng.randf() * TAU, size, 400)
	solid(at + Vector3.UP * (2.5 * size), Vector3(0.51, 5, 0.51) * size)


func _plant_ridge() -> void:
	# Leave the north sightline and cross streets open.
	for x in range(15, 134, 7):
		_tree(_ground(x, rng.randf_range(14, 19)), "Cypress", rng.randf_range(0.63, 1.04))
		_tree(_ground(x, rng.randf_range(27, 43)), "Pine", rng.randf_range(0.83, 1.3))
		if abs(x - 90) > 18:
			_tree(_ground(x, -49), "Cypress", rng.randf_range(0.63, 0.99))
		for i in range(7):
			var p := _ground(x + i, rng.randf_range(10.6, 13.8))
			place("Bracken", p, rng.randf() * TAU, rng.randf_range(0.72, 1.28), 142)
			place("Scrub", p + Vector3.UP * 0.2, rng.randf() * TAU, 1.3, 122)
	for x in range(15, 134, 6):
		_tree(_ground(x, rng.randf_range(-89, -72)), "Cypress", rng.randf_range(0.68, 1.04))
		var slope := _ground(x, rng.randf_range(-68, -57))
		# Hold the crowns just below eye level on the terrace.
		_tree(slope, "Pine", clampf((rng.randf_range(92.4, 95.0) - slope.y) / 22.0, 0.35, 1.3))
		if x >= 69 and x <= 111:
			var foreground := _ground(x + 3, rng.randf_range(-55, -49))
			_tree(foreground, "Cypress", clampf((94.2 - foreground.y) / 16.0, 0.35, 1.15))
		for i in 4:
			var p := _ground(x + i, rng.randf_range(-45, -42))
			place("Bracken", p, rng.randf() * TAU, 1.55, 125)


func _process(_delta: float) -> void:
	var distance: float = world.focus.distance_to(world.data.BAY_WALK)
	if distance < 95:
		if _neighbors.is_empty():
			_welcome()
	elif distance > 120 and not _neighbors.is_empty():
		for person in _neighbors:
			if is_instance_valid(person):
				person.queue_free()
		_neighbors.clear()


func _welcome() -> void:
	if not world.has_meta("broadway_regulars"):
		world.set_meta("broadway_regulars", {})
	var regulars: Dictionary = world.get_meta("broadway_regulars")
	for house in FAMILIES:
		var lot := $Broadway.get_node(house) as Node3D
		for i in 2:
			var profile: Array = FAMILIES[house][i].duplicate()
			profile[3] = load("res://assets/models/characters/resident_%s.glb" % profile[3])
			var person := Resident.new()
			person.configure(profile)
			person.memory = regulars.get_or_add(person.name, {})
			person.position = Vector3(1.36 if i else -1.36, 0.06, -17.3 - i * 3.5)
			person.rotation.y = 1.15 if i else -1.15
			lot.add_child(person)
			person.destination += global_basis.z * (2.7 if i else -1.8)
			_neighbors.append(person)
