extends RefCounted

const Fitout := preload("res://scenes/interiors/fitout.gd")
const Resident := preload("res://scripts/npc/resident.gd")
const LIGHT := "73ffec"
const GOLD := "ffb851"


func build(parent: Node3D, frontages: RefCounted) -> void:
	var bridge := preload("res://assets/models/landmarks/fog_court.glb").instantiate() as Node3D
	bridge.position = Vector3(108, 65.2, 56)
	parent.add_child(bridge)
	var kit := Fitout.new(parent)
	var facade := bridge.get_node("FogCourt") as MeshInstance3D
	var collector := ShaderMaterial.new()
	collector.shader = preload("collector.gdshader")
	collector.set_shader_parameter("steel", preload("res://assets/textures/metal/diff.jpg"))
	collector.set_shader_parameter("bump", preload("res://assets/textures/metal/nor_gl.png"))
	collector.set_shader_parameter("rough", preload("res://assets/textures/metal/rough.jpg"))
	collector.set_shader_parameter("metal", preload("res://assets/textures/metal/metal.jpg"))
	var materials := {"Room": frontages._window(5, false), "Flow": collector}
	for spec in [["Stone", "concrete", "d6cabd"], ["Ivory", "concrete", "fff3d6"],
			["Ink", "metal", "233949"], ["Copper", "metal", "ff7a47"], ["Oak", "wood_floor", "e1a571"],
			["Brass", "metal", "ffbc67"], ["Soil", "concrete", "412714"], ["Glass", "glass", "ffffff"],
			["Amber", "diffuser/" + GOLD, "ffffff"], ["Mint", "diffuser/" + LIGHT, "ffffff"]]:
		var mat := kit._finish_material(spec[1])
		mat.albedo_color *= Color(spec[2])
		materials[spec[0]] = mat
	for i in facade.mesh.get_surface_count():
		facade.set_surface_override_material(i, materials[facade.mesh.surface_get_material(i).resource_name])
	var nursery := preload("res://scenes/props/street_tree.gd").new()
	for x in [103, 113]:
		var tree := nursery.create(&"Vase" if x == 103 else &"Windswept")
		tree.position = Vector3(x, 65.86, 56)
		tree.scale *= 1.34
		parent.add_child(tree)
		kit.block(Vector3(x, 65.69, 56), Vector3(2.54, 0.98, 2.54))
		_glow(parent, Vector3(x, 66.46, 55), GOLD if x == 113 else LIGHT)
	for side in [-1, 1]:
		for i in 4:
			var flowers := preload("res://assets/models/props/coastal_pocket_planter.glb").instantiate() as Node3D
			flowers.position = Vector3(108 + side * 3.5, 69.45, 77 + 4 * i)
			flowers.rotation.y = PI / 2
			flowers.scale *= 1.68
			parent.add_child(flowers)
	var shop := preload("res://scenes/interiors/north_beach_fog_court.tscn").instantiate() as Node3D
	shop.position = Vector3(136, 52.1, 34.5)
	shop.rotation.y = PI / 2
	parent.add_child(shop)
	_person(shop, Vector3(-2.87, 0.05, -3.1), -PI/2, ["Nell", "clerk", "steady",
		preload("res://assets/models/characters/resident_mina.glb"),
		"Chestnut? Through the back. Follow the green lights.", "No, you don’t have to buy anything."])
	_person(shop, Vector3(2.91, 0.05, -5.52), PI, ["Syd", "courier", "restless",
		preload("res://assets/models/characters/resident_lee.glb"),
		"Used to be forty steps up. Now I can roll a cart.", "Fog sails water the trees up there."])
	_sign(parent, kit, Vector3(137.31, 56.64, 34.5), PI/2, "FOG COURT   /   CHESTNUT ST    ↑")
	_sign(parent, kit, Vector3(105.78, 63.28, 34.5), PI/2, "CHESTNUT ST    ←")
	_sign(parent, kit, Vector3(108, 72.52, 91.5), 0, "LEAVENWORTH    ↑")
	_glow(parent, Vector3(137, 55.8, 34.5), LIGHT)
	_glow(parent, Vector3(108, 63, 34.5), LIGHT)
	_glow(parent, Vector3(119, 59.6, 34.5), GOLD, 10)
	_glow(parent, Vector3(108, 66.1, 42), "ffc38c", 9)
	_glow(parent, Vector3(108, 70.5, 56), "e4fffd", 12)
	_glow(parent, Vector3(108, 62.6, 56), "53deff", 13)
	_glow(parent, Vector3(108, 70.4, 72), GOLD, 10)
	_glow(parent, Vector3(108, 72, 90), LIGHT, 9)
	kit.finish()


func _person(shop: Node3D, spot: Vector3, yaw: float, profile: Array) -> void:
	var person := Resident.new()
	person.configure(profile)
	person.position = spot
	person.rotation.y = yaw
	shop.add_child(person)


func _glow(parent: Node3D, pos: Vector3, tint: String, radius := 7.0) -> void:
	var lamp := OmniLight3D.new()
	lamp.position = pos
	lamp.light_color = Color(tint)
	lamp.light_energy = radius * 0.68
	lamp.light_volumetric_fog_energy = 0.25
	lamp.omni_range = radius
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 72
	parent.add_child(lamp)


func _sign(parent: Node3D, kit: Fitout, pos: Vector3, yaw: float, caption: String) -> void:
	var face := Label3D.new()
	face.text = caption
	face.rotation.y = yaw
	face.position = pos
	face.font = preload("res://assets/fonts/roboto/Roboto-Black.ttf")
	face.font_size = 76
	face.outline_size = 0
	face.pixel_size = 0.004
	face.modulate = Color(LIGHT) * 1.7
	face.visibility_range_end = 80
	parent.add_child(face)
	var width := 5.8 if caption.begins_with("FOG") else 3.3
	if yaw == 0:
		width = 5.1
	kit.part("metal", pos - face.basis.z * 0.1, Vector3(width, 0.61, 0.17), "152331", "box", face.rotation)
	var height := 3.0 if yaw == 0 else (0.54 if width > 5 else 2.59)
	for side in [-1, 1]:
		kit.part("metal", pos + face.basis.x * side * (width/2 - 0.2) - Vector3.UP * height * 0.5 - face.basis.z * 0.14,
			Vector3(0.065, height, 0.065), "434340")
