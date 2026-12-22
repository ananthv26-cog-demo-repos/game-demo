extends RefCounted

## Batch repeated architectural details by finish and shape, not by piece.
const MAPS := "res://assets/textures/"
const METAL := "metal"
const STONE := "concrete"
const OAK := "wood_floor"
const WALNUT := "wood_table_001"
const HIDE := "fabric_leather_02"
const LIGHT := "diffuser"
const INK := "393e4d"
const BRASS := "ffc984"
const IVORY := "ffe4bb"

static var materials := {}

var parent: Node3D
var solids := StaticBody3D.new()
var batches := {}


func _init(node: Node3D) -> void:
	parent = node


func _finish_material(key: String) -> StandardMaterial3D:
	var art := key.begins_with("art/")
	var diffuser := key.begins_with(LIGHT + "/")
	var source := STONE if art or diffuser or key == "glass" else key
	var path := MAPS + source + "/"
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.uv1_triplanar = not art
	mat.uv1_world_triplanar = not art
	mat.uv1_scale *= 0.32 if source == OAK else 0.65
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mat.normal_enabled = true
	mat.roughness_texture = preload("res://assets/textures/metal/finishes.png") if source == WALNUT else load(path + "rough.jpg")
	mat.metallic = 1.0
	mat.metallic_texture = load(path + "metal.jpg" if source == METAL else MAPS + "interiors/dielectric.png")
	if source in [STONE, METAL]:
		mat.albedo_texture = load(path + "diff.jpg")
		mat.normal_texture = load(path + "nor_gl.png")
	else:
		mat.albedo_texture = load(path + "diffuse.jpg")
		mat.normal_texture = load(path + "nor_gl.jpg")
	mat.normal_scale = 0.45
	if source in [OAK, WALNUT, HIDE]:
		mat.metallic_specular = 0.28
	if key == "glass":
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.albedo_color = Color(0.53, 0.78, 0.83, 0.16)
		mat.roughness = 0.08
		mat.normal_scale = 0.035
	elif art:
		mat.uv1_scale = Vector3.ONE
		mat.albedo_texture = load(MAPS + "interiors/" + key.get_file() + ".jpg")
		if key == "art/kilim":
			mat.normal_texture = load(MAPS + "interiors/kilim_nor.jpg")
			mat.roughness_texture = load(MAPS + "interiors/kilim_rough.jpg")
			return mat
		mat.emission_enabled = true
		mat.emission_texture = mat.albedo_texture
		mat.emission_energy_multiplier = 0.42 if key in [
			"art/strait", "art/contours", "art/menu", "art/vinyl", "art/luna_menu", "art/luna_xan", "art/dolores"
		] else 1.8
	elif diffuser:
		mat.emission_enabled = true
		mat.emission = Color(key.get_file())
		mat.emission_energy_multiplier = 1.9
	return mat


func part(key: String, pos: Vector3, size: Vector3, tint := "ffffff", shape := "box", angles := Vector3.ZERO) -> void:
	if key == LIGHT:
		key += "/" + tint
	var batch := key + ":" + shape
	if not batches.has(batch):
		batches[batch] = []
	batches[batch].append([Transform3D(Basis.from_euler(angles) * Basis.from_scale(size), pos), Color(tint)])


func block(pos: Vector3, size: Vector3, angles := Vector3.ZERO) -> void:
	var collider := CollisionShape3D.new()
	collider.shape = BoxShape3D.new()
	collider.shape.size = size
	collider.position = pos
	collider.rotation = angles
	solids.add_child(collider)


func solid(key: String, pos: Vector3, size: Vector3, tint := "ffffff") -> void:
	part(key, pos, size, tint)
	block(pos, size)


func finish() -> void:
	if solids.get_child_count():
		parent.add_child(solids)
	else:
		solids.free()
	for batch: String in batches:
		var key := batch.get_slice(":", 0)
		if not materials.has(key):
			materials[key] = _finish_material(key)
		var mesh: PrimitiveMesh
		match batch.get_slice(":", 1):
			"quad": mesh = QuadMesh.new()
			"round", "pot":
				var cylinder := CylinderMesh.new()
				cylinder.height = 1.0
				cylinder.radial_segments = 24
				cylinder.rings = 1
				if batch.ends_with(":pot"):
					cylinder.bottom_radius = 0.33
				mesh = cylinder
			"oval":
				var sphere := SphereMesh.new()
				sphere.radial_segments = 16
				sphere.rings = 8
				mesh = sphere
			_: mesh = BoxMesh.new()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = mesh
		mm.instance_count = batches[batch].size()
		for i in mm.instance_count:
			mm.set_instance_transform(i, batches[batch][i][0])
			mm.set_instance_color(i, batches[batch][i][1])
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = mm
		instance.material_override = materials[key]
		if key == "glass":
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(instance)


func gallery(kind: String, luna: bool) -> String:
	if luna:
		return "art/dolores"
	return "art/contours" if kind == "shop" else "art/strait"


func enclosure(kind: String, loft := false, venue := "", passage := false) -> void:
	# Prewarm room textures before a body can reach the approach volume.
	var luna := venue == "Luna"
	var finishes := [HIDE, gallery(kind, luna)]
	if kind in ["bar", "apartment", "lobby"]:
		finishes.append("art/kilim")
	if kind == "bar":
		finishes.append_array(["art/luna_xan", "art/luna_menu"] if luna else ["art/vinyl", "art/menu"])
	for key in finishes:
		if not materials.has(key):
			materials[key] = _finish_material(key)
	var width := 8.92 if loft else 10.0
	var roof := 0.14 if loft else 0.4
	solids.add_to_group(&"oak_floor")
	solid(OAK, Vector3(0, -0.1, -4.5), Vector3(width, 0.2, 9), "b4b7b9")
	solid(STONE, Vector3(0, 3.6 + roof / 2, -4.5), Vector3(width, roof, 9), "6e7883")
	if passage:
		for side in [-1, 1]:
			solid(STONE, Vector3(side * 3.13, 1.8, -8.9), Vector3(2.66, 3.6, 0.2), "435354")
			part(LIGHT, Vector3(side * 1.82, 1.8, -8.78), Vector3(0.05, 3.6, 0.04), "76ffe8")
	else:
		solid(STONE, Vector3(0, 1.8, -8.9), Vector3(width, 3.6, 0.2), "738583")
	for side in [-1, 1]:
		solid(STONE, Vector3(side * (width / 2 - 0.1), 1.8, -4.5), Vector3(0.2, 3.6, 9), "567080")
		if loft:
			_window(side)
		else:
			solid(WALNUT, Vector3(side * 3.1, 1.8, -0.08), Vector3(3.8, 3.6, 0.16))
			for j in 28:
				part(OAK, Vector3(side * (1.33 + j * 0.13), 1.75, 0.025), Vector3(0.064, 3.5, 0.05))
		part(METAL, Vector3(side * 1.23, 1.4, 0), Vector3(0.09, 2.8, 0.14), BRASS)
		part(LIGHT, Vector3(side * 1.29, 1.4, 0.07), Vector3(0.022, 2.8, 0.02), IVORY)
	solid(METAL, Vector3(0, 3.2, -0.08), Vector3(2.4, 0.8, 0.16), INK)
	part(METAL, Vector3(0, 3.22, 0.08), Vector3(4.62, 0.84, 0.16), BRASS)
	part("art/luna" if luna else "art/" + kind, Vector3(0, 3.22, 0.17), Vector3(4.5, 0.75, 1), "ffffff", "quad")


func _window(side: int) -> void:
	var x := side * 2.83
	block(Vector3(x, 1.525, -0.08), Vector3(3.26, 4.15, 0.16))
	part(WALNUT, Vector3(x, 0.01, -0.08), Vector3(3.26, 1.12, 0.16))
	part(METAL, Vector3(x, 3.2, -0.08), Vector3(3.26, 0.8, 0.16), INK)
	part("glass", Vector3(x, 1.69, -0.08), Vector3(3.18, 2.22, 1), "ffffff", "quad")
	for y in [0.56, 2.42, 2.8]:
		part(METAL, Vector3(x, y, -0.066), Vector3(3.26, 0.06, 0.21), BRASS)
	for dx in [-1.53, -0.54, 0.54, 1.53]:
		part(METAL, Vector3(x + dx, 1.69, -0.065), Vector3(0.084, 2.22, 0.22), INK)
	part(LIGHT, Vector3(x, 2.77, -0.106), Vector3(3.04, 0.03, 0.052), IVORY)


func door_panel(side: float) -> void:
	part(METAL, Vector3.ZERO, Vector3(1.2, 2.8, 0.08), INK)
	part(OAK, Vector3.ZERO, Vector3(1.12, 2.66, 0.09))
	part(METAL, Vector3(-side * 0.48, 0, 0), Vector3(0.12, 2.8, 0.1), BRASS)
	part(LIGHT, Vector3(-side * 0.54, 0, 0), Vector3(0.018, 2.78, 0.11), "68ffea")
	for j in 3:
		part(METAL, Vector3(0, -0.44 + j * 0.14, 0), Vector3(1.1, 0.025, 0.1), BRASS)
